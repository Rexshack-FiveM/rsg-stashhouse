-- The dealers in the house and the gang that comes after the package. One player's game makes them, the server checks and removes them.
local group = select(2, AddRelationshipGroup('RSG_STASH_GANG'))
SetRelationshipBetweenGroups(1, group, group) -- they do not shoot each other
SetRelationshipBetweenGroups(5, group, `PLAYER`)
SetRelationshipBetweenGroups(5, `PLAYER`, group)

local function arm(ped, cfg)
    SetEntityAsMissionEntity(ped, true, true)
    SetPedRelationshipGroupHash(ped, group)
    SetPedDropsWeaponsWhenDead(ped, false)
    SetPedMoney(ped, 0)
    SetPedMaxHealth(ped, 200)
    SetEntityHealth(ped, cfg.health)
    SetPedSuffersCriticalHits(ped, true)
    GiveWeaponToPed(ped, joaat(cfg.weapons[math.random(#cfg.weapons)]), 250, false, true)
    SetPedAccuracy(ped, cfg.accuracy)
    SetPedCombatAttributes(ped, 5, true)  -- fights armed people
    SetPedCombatAttributes(ped, 46, true) -- never gives up
    SetPedFleeAttributes(ped, 0, false)
end

local function netOf(ent)
    local tries = 0
    while not NetworkGetEntityIsNetworked(ent) and tries < 40 do NetworkRegisterEntityAsNetworked(ent) Wait(25) tries = tries + 1 end
    return NetworkGetNetworkIdFromEntity(ent)
end

local function entity(net)
    if net and NetworkDoesNetworkIdExist(net) then
        local ent = NetworkGetEntityFromNetworkId(net)
        if ent ~= 0 and DoesEntityExist(ent) then return ent end
    end
end

-- Tells the server what was made. Nothing stays behind when it does not take them.
local function report(name, id, ents)
    local nets = {}
    for i, e in ipairs(ents) do nets[i] = netOf(e) end
    Wait(300)
    if #ents > 0 and Callback.await(name, id, nets) then return true end
    for _, e in ipairs(ents) do if DoesEntityExist(e) then DeleteEntity(e) end end
    return false
end

---------------------------------------------------------------- inside
RegisterNetEvent('rsg-stashhouse:client:host', function(d)
    local s = Stash.scene
    if not s or s.house ~= d.house then return end
    local ents = {}
    for i = 1, d.count do
        local g = Config.Houses[d.house].guards[i]
        local model = Stash.model(g[1])
        local p = g[2]
        local ped = model and Stash.scene == s and CreatePed(26, model, p.x, p.y, p.z, p.w, true, true) or 0
        if ped ~= 0 then
            ents[#ents + 1] = ped
            arm(ped, Config.Guards)
            SetPedCombatMovement(ped, i % 2 + 1) -- half of them hold their ground, the others come closer
            SetPedCombatRange(ped, 0)
            TaskStartScenarioInPlace(ped, g[3], 0, true)
            SetModelAsNoLongerNeeded(model)
        end
    end
    report('guards', d.id, ents)
end)

-- The nearest player who is on their feet, as seen from a dealer.
local function target(ped)
    local pos, best, gap = GetEntityCoords(ped), nil, nil
    for _, id in ipairs(GetActivePlayers()) do
        local p = GetPlayerPed(id)
        local d = p ~= 0 and not IsPedDeadOrDying(p, true) and #(GetEntityCoords(p) - pos)
        if d and d < 60.0 and (not gap or d < gap) then best, gap = p, d end
    end
    return best
end

CreateThread(function()
    local since
    while true do
        Wait(1000)
        local r = Stash.scene and Stash.raid
        if r and r.nets and r.stage == 'guards' then
            since = since or GetGameTimer()
            if GetGameTimer() - since >= Config.Guards.seconds * 1000 then
                for _, net in ipairs(r.nets) do
                    local ped = entity(net)
                    if ped and not IsPedDeadOrDying(ped, true) and NetworkHasControlOfEntity(ped) and not IsPedInCombat(ped, 0) then
                        SetPedRelationshipGroupHash(ped, group)
                        local t = target(ped)
                        if t then ClearPedTasks(ped) TaskCombatPed(ped, t, 0, 16) end
                    end
                end
            end
        else
            since = nil
        end
    end
end)

---------------------------------------------------------------- outside
-- A road out of sight, not too close and not too far away.
local function road(ped, skip)
    local a = math.rad(GetEntityHeading(ped))
    local pos = GetEntityCoords(ped)
    local bx, by = pos.x + math.sin(a) * 110.0, pos.y - math.cos(a) * 110.0 -- behind the player
    for n = 1, 25 do
        local ok, at, heading = GetNthClosestVehicleNodeWithHeading(bx, by, pos.z, n + skip, 1, 3.0, 0)
        local d = ok and #(at - pos)
        if d and d > 60.0 and d < 250.0 and not IsSphereVisible(at.x, at.y, at.z, 4.0) then return at, heading end
    end
end

RegisterNetEvent('rsg-stashhouse:client:chase', function(d)
    local def, ents, peds = Config.Houses[d.house], {}, {}
    local gang = Stash.model(def.gang)
    if not gang then return end
    for i = 1, math.min(Config.Chase.cars, #def.cars) do
        local model = Stash.model(def.cars[i])
        local at, heading = road(PlayerPedId(), (i - 1) * 4)
        local car = model and at and Stash.run and CreateVehicle(model, at.x, at.y, at.z + 0.5, heading, true, true) or 0
        if car ~= 0 then
            ents[#ents + 1] = car
            SetEntityAsMissionEntity(car, true, true)
            SetVehicleOnGroundProperly(car)
            SetVehicleEngineOn(car, true, true, false)
            for seat = -1, IsThisModelABike(model) and -1 or 0 do
                local ped = CreatePedInsideVehicle(car, 26, gang, seat, true, true)
                if ped ~= 0 then
                    ents[#ents + 1], peds[#peds + 1] = ped, ped
                    arm(ped, Config.Chase)
                    SetPedCombatAttributes(ped, 1, true) -- uses vehicles
                    SetPedCombatAttributes(ped, 2, true) -- shoots from them
                end
            end
            SetModelAsNoLongerNeeded(model)
        end
    end
    SetModelAsNoLongerNeeded(gang)
    if not report('chase', d.id, ents) then return end
    if #peds > 0 then Stash.notify('chase', 'warn') end
    while Stash.run and Stash.run.id == d.id do
        for _, ped in ipairs(peds) do
            if DoesEntityExist(ped) and not IsPedDeadOrDying(ped, true) and NetworkHasControlOfEntity(ped) and not IsPedInCombat(ped, 0) then
                TaskCombatPed(ped, PlayerPedId(), 0, 16)
            end
        end
        Wait(2000)
    end
end)
