-- Stash house raids. The server owns all of it: which houses are open, who is inside, whether the dealers are dead, the
-- combination, the package and the pay. Every raid has its own routing bucket, because all houses share one basement.
local core = exports['rsg-core']
local C = Config.Interior
local BUCKET = 7000                    -- plus the number of the house
local CODES = { { 5, 2, 91 }, { 28, 3, 98 }, { 24, 10, 81 }, { 2, 12, 87 }, { 1, 23, 45 }, { 28, 11, 97 }, { 77, 79, 73 }, { 73, 27, 38 }, { 44, 23, 37 }, { 72, 68, 83 } }
local open = {}                        -- [house] = true
local raids = {}                       -- [house] = the raid
local inside = {}                      -- [src] = house
local runs = {}                        -- [src] = a package on its way
local crossing = {}                    -- [src] = house: broke in, is on the way through the door
local cooldown = {}                    -- [citizenid] = time of the last raid
local reopenAt = {}                    -- times at which another house opens
local nextId = 0

local blocked = {}
for _, job in ipairs(Config.BlockedJobs) do blocked[job] = true end

local MODELS = {}
for _, h in ipairs(Config.Houses) do
    for _, g in ipairs(h.guards) do MODELS[joaat(g[1]) & 0xFFFFFFFF] = 1 end
    MODELS[joaat(h.gang) & 0xFFFFFFFF] = 1
    for _, car in ipairs(h.cars) do MODELS[joaat(car) & 0xFFFFFFFF] = 2 end
end

local function fail(err) return { ok = false, err = err } end
local function notify(src, key, kind, icon, ...) core:Notify(src, { description = L(key, ...), type = kind, icon = icon or 'lock' }) end
local function onDuty(src)
    local job = core:GetJob(src)
    return job ~= nil and blocked[job.name] == true
end
-- In handcuffs or in prison (rsg-police).
local function held(src)
    if GetResourceState('rsg-police') ~= 'started' then return false end
    local ok, yes = pcall(function() return exports['rsg-police']:IsCuffed(src) or exports['rsg-police']:IsJailed(src) end)
    return ok and yes == true
end
local function flat(a, b) return #(vector2(a.x, a.y) - vector2(b.x, b.y)) end
local function posOf(src)
    local ped = GetPlayerPed(src)
    if ped and ped ~= 0 then return GetEntityCoords(ped), ped end
end
local function int(v, min, max)
    v = math.tointeger(v)
    return v and v >= min and v <= max and v or nil
end
-- Close enough to a point on the floor or on a wall. The position of a player is about a metre above their feet.
local function near(src, p, dist)
    local pos = posOf(src)
    return pos ~= nil and flat(pos, p) <= dist + 1.5 and math.abs(pos.z - p.z) < 3.0
end
local function grace(src) if GetResourceState('rsg-anticheat') == 'started' then exports['rsg-anticheat']:Grace(src, 12) end end
local function log(on, event, src, title, level, fields)
    if on then core:Log('stashhouse', event, { src = src, title = title, level = level, fields = fields }) end
end

---------------------------------------------------------------- houses
-- Clients also hear about houses being raided, so that friends and medics can still go in.
local function houseList()
    local list = {}
    for i in ipairs(Config.Houses) do if open[i] or raids[i] then list[#list + 1] = i end end
    return list
end
local function sendHouses(src) TriggerClientEvent('rsg-stashhouse:client:houses', src or -1, houseList()) end

local function openOne(last)
    local free = {}
    for i in ipairs(Config.Houses) do if not open[i] and not raids[i] and i ~= last then free[#free + 1] = i end end
    if #free > 0 then open[free[math.random(#free)]] = true end
end

---------------------------------------------------------------- raids
local function remove(ents) for _, e in ipairs(ents or {}) do if DoesEntityExist(e) then DeleteEntity(e) end end end

local function info(r)
    return { id = r.id, house = r.house, stage = r.stage, left = r.left, nets = r.nets, code = r.known and CODES[r.code] or nil,
        note = r.code, spot = r.spot, open = r.opened, taken = r.opened and r.carrier or nil }
end
local function sync(r) for src in pairs(r.members) do TriggerClientEvent('rsg-stashhouse:client:raid', src, info(r)) end end
local function tell(r, key, kind) for src in pairs(r.members) do notify(src, key, kind) end end

local function closeRaid(r)
    if raids[r.house] ~= r then return end
    raids[r.house] = nil
    remove(r.ents)
    if r.robbed then
        reopenAt[#reopenAt + 1] = { at = os.time() + Config.ReopenMinutes * 60, last = r.house }
        open[r.house] = nil
    end
    sendHouses()
end

local function alive(r)
    local n = 0
    for _, e in ipairs(r.ents or {}) do if DoesEntityExist(e) and GetEntityHealth(e) > 100 then n = n + 1 end end
    return n
end

-- One player inside makes the dealers with their game.
local function askHost(r)
    if r.nets or r.left == 0 then return end
    for src in pairs(r.members) do
        if core:IsDead(src) == false then
            r.host, r.hostAt = src, os.time()
            TriggerClientEvent('rsg-stashhouse:client:host', src, { id = r.id, house = r.house, count = r.left })
            return
        end
    end
end

-- Takes the player off the raid. how: 'door' (walked out), 'out' (put outside by the server) or nil (they are elsewhere already).
local function leave(src, how)
    local house = inside[src]
    if not house then return end
    inside[src] = nil
    local r = raids[house]
    if GetPlayerRoutingBucket(src) == BUCKET + house then SetPlayerRoutingBucket(src, 0) end
    if how then grace(src) end
    if how ~= 'door' then TriggerClientEvent('rsg-stashhouse:client:left', src, how == 'out' and house or nil) end
    if not r then return end
    r.members[src] = nil
    if r.host == src then r.host = nil end
    if r.carrier == src and how ~= 'door' then r.carrier = nil end -- the package stays in the house
    if next(r.members) then return sync(r) end
    r.emptyAt = os.time()
    if r.nets then -- nobody is left whose game could run the dealers: they are made again for the next visitor
        r.left = alive(r)
        remove(r.ents)
        r.ents, r.nets = nil, nil
        if r.left == 0 and r.stage == 'guards' then r.stage = 'search' end
    end
end

-- Step 1: the door. Starts a raid, or joins the one that is going on.
Callback.register('breach', function(src, house)
    house = int(house, 1, #Config.Houses)
    local cid = core:GetCitizenId(src)
    if not house or not cid or core:IsDead(src) or inside[src] then return fail('err_generic') end
    if held(src) then return fail('err_cuffed') end
    if runs[src] then return fail('err_carrying') end
    local def, r, now = Config.Houses[house], raids[house], os.time()
    local _, ped = posOf(src)
    if not ped or GetPlayerRoutingBucket(src) ~= 0 or not near(src, def.door, Config.DoorDistance) or GetVehiclePedIsIn(ped, false) ~= 0 then return fail('err_door') end
    if not r then
        if not open[house] then return fail('err_closed') end
        if onDuty(src) then return fail('err_job') end
        local wait = (cooldown[cid] or 0) + Config.PlayerCooldown * 60 - now
        if wait > 0 then return { ok = false, err = 'err_cooldown', arg = math.ceil(wait / 60) } end
        cooldown[cid] = now
        nextId = nextId + 1
        r = { id = nextId, house = house, stage = 'guards', left = math.max(1, math.min(Config.Guards.count, #def.guards)), code = math.random(#CODES),
            spot = math.random(#def.notes), members = {}, startedAt = now, emptyAt = now }
        raids[house] = r
        SetRoutingBucketPopulationEnabled(BUCKET + house, false)
        if Config.PoliceAlert then core:NotifyJob(Config.PoliceJob, { description = L('police_alert', def.name), type = 'warn', icon = 'shield' }) end
        log(Config.LogBreakIn, 'breakin', src, 'Stash house broken into', 'warn', { { name = 'House', value = ('%d, %s'):format(house, def.name) } })
    end
    crossing[src] = { house = house, id = r.id, at = now }
    return { ok = true }
end)

-- Step 2: the screen is black, the player moves to the basement.
Callback.register('cross', function(src)
    local c = crossing[src]
    crossing[src] = nil
    local r = c and raids[c.house]
    if not r or r.id ~= c.id or os.time() - c.at > 20 or inside[src] or core:IsDead(src) ~= false then return fail('err_generic') end
    if GetPlayerRoutingBucket(src) ~= 0 or not near(src, Config.Houses[c.house].door, Config.DoorDistance + 2.0) then return fail('err_door') end
    grace(src)
    SetPlayerRoutingBucket(src, BUCKET + c.house)
    inside[src] = c.house
    r.members[src], r.emptyAt = os.time(), nil
    return { ok = true, raid = info(r) }
end)

-- The basement stands on the player's screen. Now somebody can make the dealers.
Callback.register('ready', function(src)
    local r = raids[inside[src] or 0]
    if not r then return false end
    if not r.host then askHost(r) end
    sync(r)
    return true
end)

-- Entities a client made: only ones it owns, of the right kind, in the right world and near the place are taken.
local function takeEntities(src, nets, max, bucket, at, range)
    if type(nets) ~= 'table' or #nets < 1 or #nets > max then return end
    local ents, list, seen = {}, {}, {}
    for i = 1, #nets do
        local net, ent, tries = int(nets[i], 1, 65535), nil, 0
        if not net or seen[net] then return end
        seen[net] = true
        repeat
            ent = NetworkGetEntityFromNetworkId(net)
            if ent and ent ~= 0 and DoesEntityExist(ent) then break end
            tries = tries + 1
            Wait(100)
        until tries > 30
        if not ent or ent == 0 or not DoesEntityExist(ent) or NetworkGetEntityOwner(ent) ~= src then return end
        local kind = MODELS[GetEntityModel(ent) & 0xFFFFFFFF]
        if not kind or kind ~= GetEntityType(ent) or (kind == 1 and IsPedAPlayer(ent)) then return end
        if GetEntityRoutingBucket(ent) ~= bucket or #(GetEntityCoords(ent) - at) > range then return end
        ents[i], list[i] = ent, net
    end
    return ents, list
end

Callback.register('guards', function(src, id, nets)
    local house = inside[src]
    local r = raids[house or 0]
    if not r or r.id ~= id or r.host ~= src or r.nets then return false end
    local ents, list = takeEntities(src, nets, 5, BUCKET + house, C.centre, 40.0)
    if not ents or #ents ~= r.left or raids[house] ~= r or r.host ~= src or r.nets then return false end
    r.ents, r.nets, r.madeAt = ents, list, os.time()
    sync(r)
    return true
end)

-- The raid of a player who is on their feet inside, or nil.
local function raidOf(src)
    local r = raids[inside[src] or 0]
    if r and core:IsDead(src) == false and GetPlayerRoutingBucket(src) == BUCKET + r.house then return r end
end

Callback.register('note', function(src)
    local r = raidOf(src)
    if not r or r.stage ~= 'search' then return fail(r and r.stage == 'guards' and 'err_guards' or 'err_generic') end
    if not near(src, Config.Houses[r.house].notes[r.spot][1], Config.Reach) then return fail('err_generic') end
    r.known, r.stage = true, 'safe'
    sync(r)
    tell(r, 'code_found', 'success')
    return { ok = true }
end)

local function takePackage(src, r)
    r.carrier, r.stage = src, 'leave'
    sync(r)
    notify(src, 'package_taken', 'success', 'star')
    return { ok = true }
end

Callback.register('safe', function(src, a, b, c)
    local r = raidOf(src)
    if not r or r.stage == 'guards' then return fail('err_guards') end
    if onDuty(src) then return fail('err_job') end
    if r.opened or not near(src, Config.Houses[r.house].safe, Config.Reach) then return fail('err_generic') end
    local code, now = CODES[r.code], GetGameTimer()
    if r.triedAt and now - r.triedAt < 1000 then return fail('err_code') end
    r.triedAt = now
    if a ~= code[1] or b ~= code[2] or c ~= code[3] then return fail('err_code') end
    r.opened = true
    return takePackage(src, r)
end)

-- Whoever had the package was knocked out: somebody else picks it up at the safe.
Callback.register('take', function(src)
    local r = raidOf(src)
    if not r or not r.opened or r.carrier or r.robbed or not near(src, Config.Houses[r.house].safe, Config.Reach) then return fail('err_generic') end
    if onDuty(src) then return fail('err_job') end
    return takePackage(src, r)
end)

Callback.register('leave', function(src)
    local house = inside[src]
    local r = raids[house or 0]
    if not house or core:IsDead(src) or not near(src, C.exit, Config.Reach) then return fail('err_generic') end
    if held(src) then return fail('err_cuffed') end
    if r and onDuty(src) then -- whoever is cuffed and next to the officer comes along
        local pos, along = posOf(src), {}
        for other in pairs(r.members) do
            local p = other ~= src and held(other) and posOf(other)
            if p and pos and #(p - pos) < 5.0 then along[#along + 1] = other end
        end
        for _, other in ipairs(along) do leave(other, 'out') end
    end
    local carries = r and r.carrier == src and not r.robbed
    if carries then r.robbed = true end
    leave(src, 'door')
    if carries then
        open[house] = nil
        runs[src] = { house = house, id = r.id, at = os.time(), chase = Config.Chase.enabled and 'due' or nil }
        TriggerClientEvent('rsg-stashhouse:client:run', src, { id = r.id, house = house })
    end
    if r and r.robbed and not next(r.members) then closeRaid(r) end
    return { ok = true }
end)

---------------------------------------------------------------- the way home
local function endRun(src, delay)
    local run = runs[src]
    if not run then return end
    runs[src] = nil
    TriggerClientEvent('rsg-stashhouse:client:run', src, nil)
    if run.ents then SetTimeout(delay or 0, function() remove(run.ents) end) end
    return run
end

local function lose(src, key)
    local run = endRun(src, 15000)
    if not run then return end
    notify(src, key, 'error')
    log(Config.LogLost, 'lost', src, 'Stash house package lost', 'info', { { name = 'House', value = Config.Houses[run.house].name }, { name = 'Why', value = key } })
end

local function reputation(src)
    if type(Config.Reputation) ~= 'table' or GetResourceState('rsg-reputation') ~= 'started' then return end
    CreateThread(function()
        for track, points in pairs(Config.Reputation) do
            local ok, err = pcall(function()
                if points > 0 then exports['rsg-reputation']:Add(src, track, points, 'crime_stashhouse')
                elseif points < 0 then exports['rsg-reputation']:Remove(src, track, -points, 'crime_stashhouse') end
            end)
            if not ok then print(('^1[rsg-stashhouse] reputation failed: %s^0'):format(err)) end
        end
    end)
end

local function pay(src)
    local run = endRun(src, 20000) -- before paying, so a package is never paid twice
    if not run then return end
    local sum = math.floor(Economy.Price('fare', math.random(Config.Pay.min, Config.Pay.max)))
    if sum > 0 and not core:AddMoney(src, Config.PayTo, sum, 'crime:stashhouse') then
        sum = 0
        notify(src, 'err_generic', 'error')
    else
        notify(src, 'paid', 'success', 'money', sum)
    end
    local got = {}
    if GetResourceState('rsg-inventory') == 'started' then
        local function give(it)
            local n = math.random(it.min, it.max)
            if exports['rsg-inventory']:AddItem(src, it.name, n) then got[#got + 1] = ('%dx %s'):format(n, it.name) end
        end
        for _, it in ipairs(Config.Items) do if math.random(100) <= it.chance then give(it) end end
        if #Config.Goods > 0 then give(Config.Goods[math.random(#Config.Goods)]) end
    end
    if #got > 0 then notify(src, 'paid_items', 'info', 'star') end
    reputation(src)
    log(Config.LogPaid, 'paid', src, 'Stash house robbed', 'success', { { name = 'House', value = ('%d, %s'):format(run.house, Config.Houses[run.house].name) },
        { name = 'Paid', value = '$' .. sum }, { name = 'Items', value = #got > 0 and table.concat(got, ', ') or '-' } })
end

Callback.register('chase', function(src, id, nets)
    local run, pos = runs[src], posOf(src)
    if not run or run.id ~= id or run.chase ~= 'asked' or not pos then return false end
    run.chase = 'made'
    local ents = takeEntities(src, nets, 6, 0, pos, 400.0)
    if not ents then return false end
    if runs[src] ~= run then remove(ents) return false end
    run.ents = ents
    return true
end)

---------------------------------------------------------------- once a second
local function tickRaid(r, now)
    if now - r.startedAt > Config.RaidMinutes * 60 then
        local list = {}
        for src in pairs(r.members) do list[#list + 1] = src end
        for _, src in ipairs(list) do
            notify(src, 'time_up', 'warn')
            leave(src, 'out')
        end
        return closeRaid(r)
    end
    if not next(r.members) then
        -- Somebody may be on the way through the door right now.
        if now - r.emptyAt > (r.robbed and 25 or Config.EmptySeconds) then closeRaid(r) end
        return
    end
    for src, since in pairs(r.members) do
        local pos = posOf(src)
        -- Moved away by staff or another script. The way in takes a few seconds, so not at once.
        if pos and now - since > 15 and #(pos - C.centre) > 60.0 then return leave(src) end
    end
    if r.carrier and not r.robbed and core:IsDead(r.carrier) ~= false then
        r.carrier, r.stage = nil, 'safe'
        sync(r)
        tell(r, 'package_dropped', 'warn')
    end
    if r.stage ~= 'guards' then return end
    if not r.nets then
        if not r.host or core:IsDead(r.host) ~= false or now - r.hostAt > 25 then askHost(r) end
        return
    end
    if now - r.madeAt < 5 then return end -- their health has to reach the server first
    local left = alive(r)
    if left == r.left then return end
    r.left = left
    if left == 0 then
        r.stage = 'search'
        tell(r, 'guards_down', 'success')
    end
    sync(r)
end

local function tickRun(src, run, now)
    if core:IsDead(src) ~= false then return lose(src, 'lost_dead') end
    local pos, took = posOf(src), now - run.at
    if not pos then return end
    if took > Config.EscapeMinutes * 60 then return lose(src, 'lost_time') end
    if run.chase == 'due' and took >= Config.Chase.delay then
        run.chase = 'asked'
        TriggerClientEvent('rsg-stashhouse:client:chase', src, { id = run.id, house = run.house })
    end
    local away = flat(pos, Config.Houses[run.house].door)
    if away >= Config.EscapeDistance and took >= away / 70 and GetPlayerRoutingBucket(src) == 0 then pay(src) end
end

local function guarded(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then print(('^1[rsg-stashhouse] %s^0'):format(tostring(err))) end
end

CreateThread(function()
    for _ = 1, math.min(Config.OpenHouses, #Config.Houses) do openOne() end
    sendHouses()
    while true do
        Wait(1000)
        local now, list = os.time(), {}
        for _, r in pairs(raids) do list[#list + 1] = r end
        for _, r in ipairs(list) do if raids[r.house] == r then guarded(tickRaid, r, now) end end
        list = {}
        for src in pairs(runs) do list[#list + 1] = src end
        for _, src in ipairs(list) do if runs[src] then guarded(tickRun, src, runs[src], now) end end
        for i = #reopenAt, 1, -1 do
            if now >= reopenAt[i].at then
                openOne(table.remove(reopenAt, i).last)
                sendHouses()
            end
        end
    end
end)

Callback.register('houses', function() return houseList() end)

-- Staff: /stashhouse <1-25>
if Config.TestCommand then
    RegisterCommand(Config.TestCommand, function(src, args)
        if src == 0 then return print('Use this command in game.') end
        if not IsPlayerAceAllowed(src, Config.Ace) then return notify(src, 'err_access', 'error') end
        local house = int(tonumber(args[1]), 1, #Config.Houses)
        if not house then return notify(src, 'usage', 'info', 'info', Config.TestCommand) end
        open[house] = true
        local cid = core:GetCitizenId(src)
        if cid then cooldown[cid] = nil end
        sendHouses()
        TriggerClientEvent('rsg-stashhouse:client:waypoint', src, house)
        notify(src, 'house_opened', 'success', 'info', house, Config.Houses[house].name)
        log(Config.LogAdmin, 'admin', src, 'Stash house opened by staff', 'admin', { { name = 'House', value = ('%d, %s'):format(house, Config.Houses[house].name) } })
    end, false)
end

---------------------------------------------------------------- coming and going
AddEventHandler('rsg-core:server:respawned', function(src) leave(src) end) -- rsg-core moves them to the hospital
local function gone(src)
    crossing[src] = nil
    leave(src)
    endRun(src)
end
AddEventHandler('rsg-core:server:playerUnloaded', gone)
AddEventHandler('playerDropped', function() gone(source) end)
AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for src in pairs(inside) do
        grace(src)
        SetPlayerRoutingBucket(src, 0) -- the client puts itself outside when its half stops
    end
    for _, r in pairs(raids) do remove(r.ents) end
    for _, run in pairs(runs) do remove(run.ents) end
end)

exports('IsInside', function(src) return inside[tonumber(src)] end)           -- number of the house, or nil
exports('IsCarrying', function(src) return runs[tonumber(src)] ~= nil end)    -- has a package outside
exports('GetOpenHouses', houseList)
