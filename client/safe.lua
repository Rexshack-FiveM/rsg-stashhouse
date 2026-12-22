-- Cracking the safe: the game's own animations, camera and display on the safe. The panel shows the same numbers, so it can be
-- done without them too.
local DICT = 'anim@scripted@player@freemode@ig5_safe_crack@male@'
local TARGET = 'xm3_safe_01a'
local NOTES = { '05_02_91', '28_03_98', '24_10_81', '02_12_87', '01_23_45', '28_11_97', '77_79_73', '73_27_38', '44_23_37', '72_68_83' }

function Stash.noteModel(i) return 'xm3_prop_xm3_code_' .. NOTES[i] end

local function sound(name) PlaySoundFrontend(-1, name, 'Safe_Minigame_Sounds', true) end

---------------------------------------------------------------- the display on the safe
local Display = {}
Display.__index = Display

local function newDisplay(model)
    local d = setmetatable({ movie = RequestScaleformMovie('DIGITAL_SAFE_DISPLAY') }, Display)
    local limit = GetGameTimer() + 3000
    while not HasScaleformMovieLoaded(d.movie) and GetGameTimer() < limit do Wait(10) end
    if not HasScaleformMovieLoaded(d.movie) then return d end
    if not IsNamedRendertargetRegistered(TARGET) then RegisterNamedRendertarget(TARGET, false) end
    if not IsNamedRendertargetLinked(model) then LinkNamedRendertarget(model) end
    if IsNamedRendertargetRegistered(TARGET) then d.id = GetNamedRendertargetRenderId(TARGET) end
    return d
end
function Display:send(method, ...)
    if not self.id then return end
    BeginScaleformMovieMethod(self.movie, method)
    for _, v in ipairs({ ... }) do ScaleformMovieMethodAddParamInt(v) end
    EndScaleformMovieMethod()
end
function Display:draw()
    if not self.id then return end
    SetTextRenderId(self.id)
    SetScriptGfxDrawOrder(4)
    SetScriptGfxDrawBehindPausemenu(true)
    DrawScaleformMovie(self.movie, 0.205, 0.17, 0.4, 0.4, 255, 255, 255, 255, 0)
    SetTextRenderId(GetDefaultScriptRendertargetRenderId())
end
function Display:close()
    if IsNamedRendertargetRegistered(TARGET) then ReleaseNamedRendertarget(TARGET) end
    SetScaleformMovieAsNoLongerNeeded(self.movie)
end

---------------------------------------------------------------- the crack
local function run(s, def)
    local ped, at = PlayerPedId(), def.safe
    local stand = GetOffsetFromEntityInWorldCoords(s.safe, 0.0, -0.8, 0.0)
    SetCurrentPedWeapon(ped, `WEAPON_UNARMED`, true)
    TaskGoStraightToCoord(ped, stand.x, stand.y, stand.z, 1.0, 2500, at.w, 0.05)
    local limit = GetGameTimer() + 2500
    while GetGameTimer() < limit and #(GetEntityCoords(ped).xy - stand.xy) > 0.15 do Wait(50) end

    local animated = Stash.dict(DICT)
    local display = newDisplay(joaat('xm3_prop_xm3_safe_01a'))
    local pack = Stash.place('xm3_prop_xm3_package_01a', vector3(at.x, at.y, at.z), vector3(0.0, 0.0, at.w))
    if pack then
        s.objects[#s.objects + 1] = pack
        SetEntityVisible(pack, false, false)
        SetEntityCollision(pack, false, false)
    end
    local cam = animated and CreateCamera(`DEFAULT_ANIMATED_CAMERA`, true) or nil
    local scene, clip

    -- Starts a part of the animation: the player, the safe, the camera and, at the end, the package.
    local function play(name)
        clip = name
        if not animated then return end
        scene = CreateSynchronizedScene(at.x, at.y, at.z, 0.0, 0.0, at.w, 2)
        TaskSynchronizedScene(ped, scene, DICT, name .. '_player', 2.0, -4.0, 0, 0, 1000.0, 0)
        PlaySynchronizedEntityAnim(s.safe, scene, name .. '_safe', DICT, 2.0, -4.0, 0, 1000.0)
        if pack and (name == 'door_open' or name == 'success_with_stack_bonds') then
            SetEntityVisible(pack, true, false)
            PlaySynchronizedEntityAnim(pack, scene, name .. '_cash_bond', DICT, 2.0, -4.0, 0, 1000.0)
        end
        PlaySynchronizedCamAnim(cam, scene, name .. '_cam', DICT)
        SetSynchronizedSceneLooped(scene, name == 'idle')
    end
    local function phase() return animated and IsSynchronizedSceneRunning(scene) and GetSynchronizedScenePhase(scene) or 1.0 end

    local numbers, sel, state = { 0, 0, 0 }, 1, 'input'
    local function show() Stash.dial({ numbers = numbers, at = sel, state = state }) end
    -- One frame: keys off, display drawn. False when it has to stop.
    local function frame()
        Wait(0)
        DisableAllControlActions(0)
        EnableControlAction(0, 249, true) -- push to talk
        display:draw()
        return Stash.scene == s and not Stash.dead() and not IsPedRagdoll(ped) and #(GetEntityCoords(ped) - vector3(at.x, at.y, at.z)) < 6.0
    end
    -- Waits for a part to end; never longer than the animation can take.
    local function finish(name, till)
        play(name)
        local stop = GetGameTimer() + (animated and math.floor(GetAnimDuration(DICT, name .. '_player') * 1000) + 500 or 0)
        while GetGameTimer() < stop and phase() < (till or 0.95) do if not frame() then return false end end
        return true
    end

    if cam then RenderScriptCams(true, true, 1000, true, false) end
    display:send('SET_STATE', 1)
    for i = 0, 2 do display:send('SET_VALUE', i, 0) end
    display:send('SET_CURSOR_POSITION', 0)
    show()
    local alive = finish('enter')
    if alive then play('idle') end

    local held, answer, value = 0, nil, 0.0
    local function turn(step)
        value = value + step
        local n = math.floor(value + 0.5)
        if n > 99 then n, value = 0, 0.0 elseif n < 0 then n, value = 99, 99.0 end
        if n == numbers[sel] then return end
        numbers[sel] = n
        display:send('SET_VALUE', sel - 1, n)
        sound(step > 0 and 'Input_Code_Up' or 'Input_Code_Down')
        local part = step > 0 and 'input_safe_code_right' or 'input_safe_code_left'
        if clip ~= part then play(part) end
        show()
    end

    while alive do
        alive = frame()
        if not alive then break end
        if state == 'input' then
            local dir = (IsDisabledControlPressed(0, 232) and 1 or 0) - (IsDisabledControlPressed(0, 233) and 1 or 0)
            if IsDisabledControlJustPressed(0, 232) or IsDisabledControlJustPressed(0, 233) then
                held, value = 0, numbers[sel] + 0.0
                turn(dir)
            elseif dir ~= 0 then -- holding the key turns faster and faster
                held = held + GetFrameTime()
                if held > 0.35 then turn(dir * math.min(30.0, 6.0 + held * 8.0) * GetFrameTime()) end
            elseif clip ~= 'idle' and phase() > 0.75 then
                play('idle')
            end
            local side = (IsDisabledControlJustPressed(0, 235) and 1 or 0) - (IsDisabledControlJustPressed(0, 234) and 1 or 0)
            if side ~= 0 then
                sel = math.max(1, math.min(3, sel + side))
                value = numbers[sel] + 0.0
                display:send('SET_CURSOR_POSITION', sel - 1)
                show()
            end
            if IsDisabledControlJustPressed(0, 237) or IsDisabledControlJustPressed(0, 201) then
                state, answer = 'wait', nil
                show()
                CreateThread(function()
                    local res = Callback.await('safe', numbers[1], numbers[2], numbers[3])
                    answer = res and res.ok and 'ok' or res and res.err or 'err_generic'
                end)
            elseif IsDisabledControlJustPressed(0, 238) or IsDisabledControlJustPressed(0, 202) or Stash.raid and Stash.raid.open then
                break
            end
        elseif answer == 'ok' then
            state = 'right'
            show()
            display:send('SET_STATE', 3)
            sound('Input_Code_Enter_Correct_Final')
            if finish('door_open', 0.9) and finish('success_with_stack_bonds', 0.75) then Stash.showSafe(true) end
            break
        elseif answer then
            state = 'wrong'
            show()
            display:send('SET_STATE', 2)
            sound('Input_Code_Enter_Wrong')
            if answer ~= 'err_code' then Stash.notify(answer, 'error') end
            if not finish('fail') then break end
            state, answer = 'input', nil
            display:send('SET_STATE', 1)
            play('idle')
            show()
        end
    end
    if Stash.scene == s and animated and not IsEntityDead(ped) and state == 'input' then finish('exit') end

    if cam then
        RenderScriptCams(false, true, 1000, true, false)
        DestroyCam(cam, false)
    end
    display:close()
    if pack and DoesEntityExist(pack) then DeleteEntity(pack) end
    if DoesEntityExist(s.safe) then StopSynchronizedEntityAnim(s.safe, 0.0, true) end
    if not IsEntityDead(ped) then ClearPedTasks(ped) end
    if animated then RemoveAnimDict(DICT) end
end

function Stash.crack()
    local s = Stash.scene
    if Stash.busy or not s or not s.safe then return end
    Stash.busy, s.cracking = true, true
    local ok, err = pcall(run, s, Config.Houses[s.house])
    Stash.busy, s.cracking = false, nil
    Stash.dial(nil)
    if not ok then
        print(('^1[rsg-stashhouse] %s^0'):format(err))
        RenderScriptCams(false, false, 0, true, false)
        ClearPedTasks(PlayerPedId())
    end
    if Stash.raid and Stash.raid.open then Stash.showSafe(true) end
end
