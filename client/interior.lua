-- The basement: its look, the things in it, and the way in and out. Nothing here is networked; every player inside builds their own.
local I = Config.Interior
local IPL = 'reh_int_placement_sum2_interior_1_dlc_int_04_sum2_milo_' -- rsg-ipl loads it too
local AUDIO = 'DLC_CM2022_Stash_House_Interior_Scene'

local function look(style)
    local id = GetInteriorAtCoords(I.centre.x, I.centre.y, I.centre.z)
    if id == 0 then return end
    for i = 1, 5 do
        if i == style then ActivateInteriorEntitySet(id, 'entity_set_style_' .. i) else DeactivateInteriorEntitySet(id, 'entity_set_style_' .. i) end
    end
    RefreshInterior(id)
    return id
end

local function place(name, pos, rot)
    local model = Stash.model(name)
    if not model then return end
    local obj = CreateObjectNoOffset(model, pos.x, pos.y, pos.z, false, false, false)
    SetModelAsNoLongerNeeded(model)
    if obj == 0 then return end
    SetEntityRotation(obj, rot.x, rot.y, rot.z, 2, true)
    FreezeEntityPosition(obj, true)
    SetEntityInvincible(obj, true)
    return obj
end
Stash.place = place

local function clear()
    local s = Stash.scene
    Stash.scene = nil
    for _, name in ipairs({ 'note', 'safe', 'take', 'exit' }) do Stash.removeSpot(name) end
    if not s then return end
    for _, o in ipairs(s.objects) do if DoesEntityExist(o) then DeleteEntity(o) end end
    if IsAudioSceneActive(AUDIO) then StopAudioScene(AUDIO) end
    look(5) -- the look rsg-ipl gives it
end

-- The safe is shown open once the server says so.
function Stash.showSafe(isOpen)
    local s = Stash.scene
    if not s or not s.safe then return end
    SetEntityVisible(s.safe, not isOpen, false)
    SetEntityCollision(s.safe, not isOpen, true)
    if s.safeOpen then
        SetEntityVisible(s.safeOpen, isOpen, false)
        SetEntityCollision(s.safeOpen, isOpen, true)
    end
end

local function walkOut()
    if Stash.busy or not Stash.scene then return end
    Stash.busy = true
    local ok, err = pcall(function()
        local house = Stash.scene.house
        Stash.fade(true)
        if not Stash.call('leave') then return end
        Stash.outside(house)
    end)
    Stash.busy = false
    if not ok then print(('^1[rsg-stashhouse] %s^0'):format(err)) end
    Stash.fade(false)
end

-- Puts the player on the doorstep, a step away from the door.
function Stash.outside(house)
    local d = Config.Houses[house].door
    clear()
    Stash.raid = nil
    local ped, a = PlayerPedId(), math.rad(d.w)
    local x, y = d.x - math.sin(a) * 0.8, d.y + math.cos(a) * 0.8
    RequestCollisionAtCoord(x, y, d.z)
    SetEntityCoords(ped, x, y, d.z, false, false, false, false)
    SetEntityHeading(ped, d.w)
    FreezeEntityPosition(ped, true)
    local limit = GetGameTimer() + 5000
    while not HasCollisionLoadedAroundEntity(ped) and GetGameTimer() < limit do Wait(50) end
    FreezeEntityPosition(ped, false)
end

local function readNote()
    if Stash.busy then return end
    Stash.busy = true
    local ped, dict = PlayerPedId(), 'amb@prop_human_parking_meter@male@base'
    if Stash.dict(dict) then TaskPlayAnim(ped, dict, 'base', 4.0, -4.0, 1500, 49, 0.0, false, false, false) end
    Wait(1200)
    Stash.call('note')
    Stash.busy = false
end

-- Called with a black screen, after the server moved the player to the world of this raid.
function Stash.enter(raid)
    local def, ped = Config.Houses[raid.house], PlayerPedId()
    local s = { house = raid.house, objects = {} }
    Stash.raid, Stash.scene = raid, s
    RequestIpl(IPL)
    FreezeEntityPosition(ped, true)
    SetEntityCoords(ped, I.entry.x, I.entry.y, I.entry.z, false, false, false, false)
    SetEntityHeading(ped, I.entry.w)
    SetGameplayCamRelativeHeading(0.0)
    local limit, id = GetGameTimer() + 10000, 0
    repeat
        id = look(def.style) or 0
        Wait(100)
    until id ~= 0 or GetGameTimer() > limit
    while id ~= 0 and not IsInteriorReady(id) and GetGameTimer() < limit do Wait(50) end
    while not HasCollisionLoadedAroundEntity(ped) and GetGameTimer() < limit do Wait(50) end

    local function add(name, pos, rot)
        if Stash.scene ~= s then return end -- put outside meanwhile
        local obj = place(name, pos, rot)
        if obj then s.objects[#s.objects + 1] = obj end
        return obj
    end
    for _, p in ipairs(Props[raid.house]) do add(p[1], p[2], p[3]) end
    local at = vector3(def.safe.x, def.safe.y, def.safe.z)
    local rot = vector3(0.0, 0.0, def.safe.w)
    s.safe, s.safeOpen = add('xm3_prop_xm3_safe_01a', at, rot), add('xm3_prop_xm3_safe_01b', at, rot)
    Stash.showSafe(raid.open == true)
    local note = def.notes[raid.spot]
    add(Stash.noteModel(raid.note), note[1], note[2])
    if Stash.scene ~= s then
        for _, o in ipairs(s.objects) do if DoesEntityExist(o) then DeleteEntity(o) end end
        FreezeEntityPosition(ped, false)
        return
    end

    local function stage(...)
        local r = Stash.raid
        if not r then return false end
        for _, name in ipairs({ ... }) do if r.stage == name then return true end end
        return false
    end
    local reach = Config.Reach
    Stash.addSpot('note', { pos = note[1], radius = 0.5, dist = reach, label = 'target_note', prompt = 'prompt_note', icon = 'fa-solid fa-note-sticky',
        can = function() return stage('search') end, act = readNote })
    local face = vector3(at.x, at.y, at.z + 0.6)
    Stash.addSpot('safe', { pos = face, radius = 0.9, dist = reach, label = 'target_safe', prompt = 'prompt_safe', icon = 'fa-solid fa-vault',
        can = function() return stage('search', 'safe') and not Stash.raid.open end, act = function() Stash.crack() end })
    Stash.addSpot('take', { pos = face, radius = 0.9, dist = reach, label = 'target_take', prompt = 'prompt_take', icon = 'fa-solid fa-hand',
        can = function() return stage('safe') and Stash.raid.open == true end, act = function() Stash.call('take') end })
    Stash.addSpot('exit', { pos = vector3(I.exit.x, I.exit.y, I.exit.z + 1.0), radius = 1.0, dist = reach, label = 'target_exit', prompt = 'prompt_exit', icon = 'fa-solid fa-door-open',
        can = function() return Stash.scene ~= nil end, act = walkOut })

    StartAudioScene(AUDIO)
    FreezeEntityPosition(ped, false)
    CreateThread(function() Callback.await('ready') end)
    Stash.fade(false)
end

RegisterNetEvent('rsg-stashhouse:client:raid', function(r)
    if not Stash.scene or Stash.scene.house ~= r.house then return end
    Stash.raid = r
    if r.open and not Stash.scene.cracking then Stash.showSafe(true) end
    Stash.panel()
end)

-- The server took the player off the raid. house: put them on its doorstep; nil: they are somewhere else already.
RegisterNetEvent('rsg-stashhouse:client:left', function(house)
    if house and Config.Houses[house] then
        Stash.fade(true)
        Stash.outside(house)
        Stash.fade(false)
    else
        clear()
        Stash.raid = nil
    end
    Stash.panel()
end)

RegisterNetEvent('rsg-stashhouse:client:run', function(run) Stash.run = run Stash.panel() end)

-- Back at the character screen.
AddEventHandler('rsg-core:client:dataChanged', function(data)
    if data then return end
    clear()
    Stash.raid, Stash.run = nil, nil
    Stash.panel()
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() or not Stash.scene then return end
    local d, ped = Config.Houses[Stash.scene.house].door, PlayerPedId()
    clear()
    FreezeEntityPosition(ped, false)
    SetEntityCoords(ped, d.x, d.y, d.z, false, false, false, false)
    DoScreenFadeIn(500)
end)
