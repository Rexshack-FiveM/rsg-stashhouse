-- The doors, the map, the panel and what the other files share. The server decides everything that matters.
Stash = { raid = nil, run = nil, scene = nil, busy = false } -- raid: as the server sees it; run: a package on its way; scene: the basement
local houses, blips, zones = {}, {}, {}
local spots = {} -- [name] = { pos, radius, dist, label, prompt, icon, can, act }
local panelOn, dial = false, nil

function Stash.notify(key, kind, ...) exports['rsg-core']:Notify({ description = L(key, ...), type = kind, icon = 'lock' }) end

function Stash.help(key)
    BeginTextCommandDisplayHelp('STRING')
    AddTextComponentSubstringPlayerName(L(key))
    EndTextCommandDisplayHelp(0, false, true, -1)
end

-- Calls the server and shows what went wrong. Returns the answer, or nil.
function Stash.call(name, ...)
    local res = Callback.await(name, ...)
    if res and res.ok then return res end
    Stash.notify(res and res.err or 'err_generic', 'error', res and res.arg)
end

local function load(request, loaded, name, ms)
    local limit = GetGameTimer() + (ms or 8000)
    request(name)
    while not loaded(name) and GetGameTimer() < limit do Wait(10) end
    return loaded(name)
end
function Stash.model(name)
    local hash = type(name) == 'string' and joaat(name) or name
    if not IsModelInCdimage(hash) then return end
    return load(RequestModel, HasModelLoaded, hash) and hash or nil
end
function Stash.dict(name) return load(RequestAnimDict, HasAnimDictLoaded, name, 4000) end

function Stash.dead() return IsEntityDead(PlayerPedId()) end

---------------------------------------------------------------- panel
local function carriedAway()
    local d = Config.Houses[Stash.run.house].door
    local p = GetEntityCoords(PlayerPedId())
    return math.max(0, math.ceil(Config.EscapeDistance - #(vector2(p.x, p.y) - vector2(d.x, d.y))))
end

function Stash.panel()
    local r = Stash.raid
    if IsPauseMenuActive() or not (r and Stash.scene or Stash.run) then
        if panelOn then SendNUIMessage({ action = 'hide' }) panelOn = false end
        return
    end
    panelOn = true
    local d = { action = 'panel', position = Config.PanelPosition, title = L('panel_title'), rows = {} }
    if Stash.run then
        d.status = L('stage_run')
        d.rows[1] = { L('panel_away'), carriedAway() .. ' m' }
    else
        local mine = r.taken == GetPlayerServerId(PlayerId())
        d.status = L(r.stage == 'leave' and (mine and 'stage_leave' or 'stage_cover') or r.stage == 'safe' and r.open and 'stage_pickup' or 'stage_' .. r.stage)
        if r.stage == 'guards' then d.rows[1] = { L('panel_guards'), tostring(r.left) } end
        if r.code and not r.open then d.code = { label = L('panel_code'), numbers = r.code } end
        if dial then d.dial = { numbers = dial.numbers, at = dial.at, state = dial.state, up = L('dial_turn'), side = L('dial_side'), enter = L('dial_enter'), quit = L('dial_quit'), wrong = L('err_code') } end
    end
    SendNUIMessage(d)
end
function Stash.dial(d) dial = d Stash.panel() end

CreateThread(function()
    while true do
        Wait(500)
        if panelOn or Stash.raid or Stash.run then Stash.panel() end
    end
end)

---------------------------------------------------------------- spots: rsg-target, or a prompt and the E key
local function useTarget() return Config.UseTarget and GetResourceState('rsg-target') == 'started' end

local function addZone(name)
    local s = spots[name]
    if not useTarget() or not s then return end
    zones[name] = exports['rsg-target']:addSphereZone({ coords = s.pos, radius = s.radius, name = 'rsg-stashhouse:' .. name, options = {
        { name = 'stash_' .. name, label = L(s.label), icon = s.icon, distance = s.dist, canInteract = function() return not Stash.busy and s.can() end, onSelect = function() s.act() end },
    } })
end
local function removeZone(name)
    if zones[name] and GetResourceState('rsg-target') == 'started' then exports['rsg-target']:removeZone(zones[name]) end
    zones[name] = nil
end
function Stash.addSpot(name, spot) removeZone(name) spots[name] = spot addZone(name) end
function Stash.removeSpot(name) removeZone(name) spots[name] = nil end

AddEventHandler('onClientResourceStart', function(res)
    if res ~= 'rsg-target' then return end
    zones = {}
    for name in pairs(spots) do addZone(name) end
end)

CreateThread(function()
    while true do
        local wait = 700
        if not useTarget() and not Stash.busy and not Stash.dead() then
            local pos, best, gap = GetEntityCoords(PlayerPedId()), nil, nil
            for _, s in pairs(spots) do
                local d = #(pos - s.pos)
                if d < s.dist + 0.7 and (not gap or d < gap) and s.can() then best, gap = s, d end
            end
            if best then
                wait = 0
                Stash.help(best.prompt)
                if IsControlJustPressed(0, 38) then CreateThread(best.act) Wait(500) end
            end
        end
        Wait(wait)
    end
end)

---------------------------------------------------------------- the door
local KICK = 'anim@scripted@player@freemode@ig6_stash_entry@door_trans@hinge_l@'

local function kick(def)
    local ped, k = PlayerPedId(), def.kick
    SetCurrentPedWeapon(ped, `WEAPON_UNARMED`, true)
    if not Stash.dict(KICK) then return end
    local scene = CreateSynchronizedScene(k.x, k.y, k.z, 0.0, 0.0, k.w, 2)
    TaskSynchronizedScene(ped, scene, KICK, 'kick_player1', 4.0, -4.0, 0, 0, 1000.0, 0)
    PlaySoundFrontend(-1, def.sound, 'GTAO_XM3_FRM_IG6_STASH_ENTRY_Door_Breach_Kick', true)
    local limit = GetGameTimer() + 4000
    while GetGameTimer() < limit do
        Wait(0)
        if IsSynchronizedSceneRunning(scene) and GetSynchronizedScenePhase(scene) > 0.6 then break end
        if IsEntityDead(ped) then break end
    end
    RemoveAnimDict(KICK)
end

local function fade(out)
    if out then DoScreenFadeOut(400) else DoScreenFadeIn(600) end
    local limit = GetGameTimer() + 1500
    while GetGameTimer() < limit and not (out and IsScreenFadedOut() or not out and IsScreenFadedIn()) do Wait(0) end
end
Stash.fade = fade

local function breakIn(house)
    if Stash.busy or Stash.scene or Stash.dead() then return end
    Stash.busy = true
    local ok, err = pcall(function()
        if not Stash.call('breach', house) then return end
        kick(Config.Houses[house])
        fade(true)
        ClearPedTasksImmediately(PlayerPedId())
        local res = Stash.call('cross')
        if res then Stash.enter(res.raid) end
    end)
    Stash.busy = false
    if not ok then print(('^1[rsg-stashhouse] %s^0'):format(err)) end
    if IsScreenFadedOut() or IsScreenFadingOut() then fade(false) end
end

---------------------------------------------------------------- the map
local function setHouses(list)
    houses = {}
    for _, i in ipairs(list or {}) do houses[i] = true end
end
RegisterNetEvent('rsg-stashhouse:client:houses', setHouses)

RegisterNetEvent('rsg-stashhouse:client:waypoint', function(house)
    local d = Config.Houses[house] and Config.Houses[house].door
    if d then SetNewWaypoint(d.x, d.y) end
end)

local function removeBlip(i)
    if blips[i] and DoesBlipExist(blips[i]) then RemoveBlip(blips[i]) end
    blips[i] = nil
end

CreateThread(function()
    for i, h in ipairs(Config.Houses) do
        Stash.addSpot('door' .. i, { pos = vector3(h.door.x, h.door.y, h.door.z + 1.0), radius = 1.3, dist = Config.DoorDistance, label = 'target_door', prompt = 'prompt_door',
            icon = 'fa-solid fa-door-open', act = function() breakIn(i) end,
            can = function() return houses[i] == true and not Stash.scene and not Stash.run and not IsPedInAnyVehicle(PlayerPedId(), false) end })
    end
    local list
    repeat list = Callback.await('houses') if not list then Wait(5000) end until list
    setHouses(list)
    while true do
        local pos, hide = GetEntityCoords(PlayerPedId()), not Config.BlipRange or Stash.scene ~= nil or not exports['rsg-core']:GetPlayerData()
        for i, h in ipairs(Config.Houses) do
            local show = not hide and houses[i] and #(pos - vector3(h.door.x, h.door.y, h.door.z)) < Config.BlipRange
            if not show then removeBlip(i)
            elseif not blips[i] then
                local b = AddBlipForCoord(h.door.x, h.door.y, h.door.z)
                SetBlipSprite(b, Config.Blip.sprite)
                SetBlipColour(b, Config.Blip.colour)
                SetBlipScale(b, Config.Blip.scale)
                SetBlipAsShortRange(b, true)
                BeginTextCommandSetBlipName('STRING')
                AddTextComponentSubstringPlayerName(L('blip_house'))
                EndTextCommandSetBlipName(b)
                blips[i] = b
            end
        end
        Wait(1500)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for i in pairs(blips) do removeBlip(i) end
    for name in pairs(zones) do removeZone(name) end
end)
