-- Native gauges and guides, feedback, and REFramework controls.
return function(ig)
    local actions, combat, ui = ig.actions, ig.combat, ig.ui
    local AT, mask, meter, gain = ig.actionType, ig.mask, ig.meter, ig.gain
    local feedback, mark, pierce, cost = ig.feedback, ig.mark, ig.pierce, ig.cost
    local note = ig.note

    -- Hit stop, sound and vibration
    function ui.feedbackLog(label, at)
        log.info(
            string.format(
                "[IG25] Feedback %s run=%d ex=%d seq=%d f=%.2f",
                label,
                meter.id,
                ig.mode and ig.mode - 900 or 0,
                meter.seq,
                at or ig.frame
            )
        )
    end

    function ui.feedbackWarn(tag)
        if feedback[tag] then return end
        feedback[tag] = true
        ui.feedbackLog(tag .. " unavailable")
    end

    function ui.stopSpan(how)
        local first = feedback.firstSlow
        feedback.firstSlow = nil
        if not first then return end
        note(
            string.format(
                "Stop span run=%d ex=%d first=%d last=%d mode=%s min=%.4f dF=%.2f sampledMs=%.2f",
                first.run,
                first.ex,
                first.seq,
                first.last,
                how,
                first.minSpeed,
                first.lastFrame - first.frame,
                (os.clock() - first.clock) * 1000
            )
        )
    end
    -- mcHitStop is a hunter mini-component. The game object does not own
    -- it as a via.Component. Sample speed independently of request logging.
    local function readStop()
        if ig.run.noRate then return end
        local ctrl = ig.run.stopControl
        if not ctrl then
            ctrl = ig.hunter:get_field("_MiniComponents"):get_field("_HitStop")
            assert(ctrl and ctrl:get_Owner() == ig.actor, "missing local hit stop")
            ig.run.stopControl = ctrl
        end
        local speed = ctrl:get_MotionSpeed()
        if type(speed) ~= "number" or not (speed >= 0 and speed < 20) then return end
        if speed < 0.999 and ctrl:get_HitStopParam() then
            if not feedback.firstSlow then
                feedback.firstSlow = {
                    seq = meter.seq,
                    frame = ig.frame,
                    run = meter.id,
                    ex = ig.mode - 900,
                    minSpeed = speed,
                    clock = os.clock(),
                }
            end
            feedback.firstSlow.minSpeed = math.min(feedback.firstSlow.minSpeed, speed)
            feedback.firstSlow.last = meter.seq
            feedback.firstSlow.lastFrame = ig.frame
            if not feedback.slow or speed < feedback.low - 0.02 then
                ui.feedbackLog(string.format("slow %.4f", speed))
                feedback.low = speed
            end
            feedback.slow = true
        elseif feedback.slow then
            ui.stopSpan("resumed")
            ui.feedbackLog("resume")
            feedback.slow = false
            feedback.low = nil
        end
    end
    -- The native layer owns playback. Only observe WpMain availability during
    -- each swing window, without replaying missed cues or using contact counts.
    feedback.soundCues = {
        [920] = { { 23, 32 }, { 51, 63 }, { 74, 81 } },
        [940] = { { 14, 25 } },
        [943] = { { 14, 25 } },
        [946] = { { 14, 22 } },
        [949] = { { 14, 22 } },
        [952] = { { 14, 22 } },
        [941] = { { 1, 15 } },
        [944] = { { 1, 12 } },
        [947] = { { 1, 15 } },
        [953] = { { 1, 15 } },
    }

    local function soundTick()
        local cues = feedback.soundCues[ig.mode]
        local run = ig.run
        for _, cue in ipairs(cues) do
            local at = cue[1]
            if ig.frame >= at and ig.frame < cue[2] + 1 and (not run.soundAt or run.soundAt < at) then
                run.soundAt = at
                local seq = ig.actor:getComponent(sdk.typeof("app.SoundHunterMotionSequence"))
                local root = seq and seq._Hunter == ig.hunter and seq._Container
                local main = root and root:getRegisteredContainerById(3080540548) -- SoundContainerId.WpMain
                local reason = "container"
                if main then
                    reason = "unregistered"
                    local list = main._TriggerInfoList
                    for i = 0, list:get_Count() - 1 do
                        local info = list:get_Item(i)
                        if (info:get_TriggerId() & 0xffffffff) == 2187323143 then
                            if info:get_Valid() ~= true then
                                reason = "invalid"
                            elseif info:get_Mute() ~= false then
                                reason = "muted"
                            else
                                ui.feedbackLog("sound_ready 2187323143 cue=" .. at)
                                return
                            end
                            break
                        end
                    end
                end
                ui.feedbackLog("sound_missing 2187323143 cue=" .. at .. " reason=" .. reason)
                return
            end
        end
    end

    -- These are effect events absent from the native motion sound tracks.
    -- A failed sound request must not stop the action or cancel the kinsect order.
    function ui.playEffectSound(id)
        local ok, err = pcall(ig.hunter.call, ig.hunter, "callSoundTrigger(System.UInt32)", id)
        if not ok then
            note("Effect sound unavailable " .. id .. " " .. tostring(err))
        elseif feedback.observe then
            ui.feedbackLog("effect_sound " .. id, ig.frame)
        end
    end

    local effectCues = {
        [908] = { { 21, 450462149 }, { 81, 2623210041 } },
        [920] = { { 35, 2521727347 } },
        [924] = { { 5, 2228559161 } },
        [956] = { { 0, 450462149 } },
    }

    function ui.updateFeedback()
        local cues = effectCues[ig.mode]
        if cues then
            local run = ig.run
            for i = (run.effectCue or 0) + 1, #cues do
                if ig.frame < cues[i][1] then break end
                run.effectCue = i
                if ig.mode ~= 920 or combat.boosting() then ui.playEffectSound(cues[i][2]) end
            end
        end
        if not feedback.observe then return end
        if feedback.soundCues[ig.mode] and not feedback.soundFailed then
            local ok, err = pcall(soundTick)
            if not ok then
                feedback.soundFailed = true
                note("Sound feedback unavailable " .. tostring(err))
            end
        end
        local ok, err = pcall(readStop)
        if not ok then
            ig.run.noRate = true
            note("Hit stop speed unavailable " .. tostring(err))
        end
    end
    -- Two engine entry points can describe one physical effect. Observe both;
    -- neither the number of callbacks nor the device setting proves motor output.
    local function watchPad(method, tag)
        sdk.hook(method, function(args)
            if not (feedback.observe and ig.ready and ig.enabled and ig.run) then return end
            local ok, err = pcall(function()
                if sdk.to_managed_object(args[4]) ~= ig.actor then return end
                local f = actions.liveFrame()
                if not f then return end
                local pad = sdk.to_managed_object(args[2])
                ui.feedbackLog("pad_request " .. tag .. " on=" .. tostring(pad:get_IsVibrationOn()), f)
            end)
            if not ok and not feedback.padError then
                feedback.padError = true
                note("Pad observer unavailable " .. tostring(err))
            end
        end, function(x) return x end)
    end

    function ui.bindFeedback()
        feedback.padHooks = 0
        local padOK, padError = pcall(function()
            local td = sdk.find_type_definition("app.AppPadVibrationManager")
            for _, fn in ipairs(td:get_methods()) do
                if fn:get_name() == "requestVibration" and not fn:is_static() then
                    local p = fn:get_param_types()
                    if #p >= 2 and p[2]:get_full_name() == "via.GameObject" then
                        local tag
                        if #p == 2 and p[1]:get_full_name() == "app.motion_track.AppPadVibrationTrack" then tag = "track" end
                        if #p == 5 and p[1]:get_full_name() == "System.Guid" then tag = "guid" end
                        if tag then
                            watchPad(fn, tag)
                            feedback.padHooks = feedback.padHooks + 1
                        end
                    end
                end
            end
        end)
        if not padOK then note("Pad observer unavailable " .. tostring(padError)) end
        -- Both the attack post-process and the hunter wrapper reach this method.
        -- Observe only the final call, never request another stop from the script.
        local stopHookOK, stopError = pcall(function()
            local fn = assert(sdk.find_type_definition("app.mcHitStop"):get_method("startHitStop"))
            local args = fn:get_param_types()
            assert(not fn:is_static() and #args == 1 and args[1]:get_full_name() == "app.cHitStopParam")
            sdk.hook(fn, function(a)
                if not ig.ready or not ig.enabled or not feedback.observe or not ig.run or feedback.stopError then return end
                local ok, err = pcall(function()
                    local ctrl = sdk.to_managed_object(a[2])
                    if ctrl:get_Owner() ~= ig.actor then return end
                    local at = actions.liveFrame()
                    if not at then return end
                    local param = sdk.to_managed_object(a[3])
                    local tag = param:get_field("EnumValue") & 0xffffffff
                    ui.feedbackLog("stop " .. tostring(tag), at)
                end)
                if not ok then
                    feedback.stopError = true
                    note("Hit stop request unavailable " .. tostring(err))
                end
            end, function(x) return x end)
        end)
        if not stopHookOK then note("Hit stop hook unavailable " .. tostring(stopError)) end
        ui.stopHookOK = stopHookOK
    end
    -- Both original actions (2/62 and 2/66) select Wp10 viewpoint 4.
    -- Replace just the local host's EACH_ACTION request. Appending a second
    -- request can consume one of four slots. A sequence track would raise priority.
    function ui.bindCamera()
        local function register()
            local entry = assert(
                sdk.find_type_definition("app.cHunterCameraRequest"):get_method(
                    "requestActionAttachParam(app.WeaponDef.TYPE, System.Guid, app.CameraDef.ATTACH_PARAM_USER, System.Boolean)"
                )
            )
            local catalog =
                assert(sdk.find_type_definition("app.CameraUtil"):get_method("getWeaponAttachParamAsset(app.WeaponDef.TYPE)"))
            local submit = assert(
                sdk.find_type_definition("app.HunterCharacter"):get_method(
                    "requestCameraAttachParam(app.user_data.CameraAttachParam, System.Int32, app.CameraDef.ATTACH_PARAM_USER)"
                )
            )
            assert(not entry:is_static() and catalog:is_static() and not submit:is_static())
            local function replace(args, fall)
                if
                    (sdk.to_int64(args[3]) & 0xffffffff) ~= 10
                    or (sdk.to_int64(args[5]) & 0xffffffff) ~= 1
                    or sdk.to_managed_object(args[2]) ~= ig.hunter:get_HunterContext():get_CameraRequest()
                then
                    return
                end
                local id = ig.hunter:get_BaseActionController():get_CurrentActionID()
                local clip = fall and fall.clip or ig.mode
                if
                    sdk.get_native_field(id, AT, "_Category") ~= 2
                    or sdk.get_native_field(id, AT, "_Index") ~= (fall and fall.host or ig.hostIndex)
                    or ig.layerRef:get_MotionBankID() ~= 20
                    or ig.layerRef:get_MotionID() ~= clip
                then
                    return
                end
                local asset = assert(catalog:call(nil, 10), "Missing Wp10 camera table")
                local run = fall or ig.run
                if not run.viewChecked then
                    local view = asset:getViewpointParam(4)
                    local offset = view:get_AttachOffset()
                    assert(
                        view:get_Fov() == 52 and math.abs(offset.x - 0.4) < 0.001 and offset.y == 1.5 and offset.z == 5,
                        "Unexpected Wp10 viewpoint 4"
                    )
                    run.viewChecked = true
                    if feedback.observe then log.info("[IG25] Air camera 20/" .. clip .. " view=4 user=1") end
                end
                submit:call(ig.hunter, asset, 4, 1)
                return sdk.PreHookResult.SKIP_ORIGINAL
            end
            local active = true
            sdk.hook(entry, function(args)
                if
                    not active
                    or not ig.ready
                    or not ig.enabled
                    or not (ig.spinFall or ig.mode == 970 or ig.mode == 923 or actions.launches[ig.mode] or actions.flying(
                        ig.mode
                    ))
                    or reframework:is_drawing_ui()
                then
                    return
                end
                local ok, result = pcall(replace, args, ig.spinFall)
                if ok then return result end
                active = false
                note("Air camera disabled " .. tostring(result))
            end, function(ret) return ret end)
        end
        local ok, err = pcall(register)
        if not ok then note("Air camera unavailable " .. tostring(err)) end
    end

    -- Training readout and native HUD

    -- The training panel is an aggregate, including simultaneous hits. It is not a per-hit result.
    -- No game objects are cached by this observer. Read only on the local training-area path.
    local function comboSample()
        local mgr = sdk.get_managed_singleton("app.GUIManager")
        local guide = mgr and mgr:get_ActionGuide()
        if not guide or not guide:get_IsTrainingArea() then return end
        local history = guide:get_ComboHistoryData()
        if not history then return end
        local ok, current = pcall(function() return history[0] end)
        if not ok or not current then current = history:get_element(0) end
        if not current then return end
        local count = current:get_field("HitCnt")
        local damage = current:get_field("DamageValue")
        if
            type(count) ~= "number"
            or count < 0
            or count > 1000000
            or count % 1 ~= 0
            or type(damage) ~= "number"
            or damage ~= damage
            or damage < 0
            or damage > 1e10
        then
            return
        end
        local oldC, oldD = meter.count, meter.damage
        if count ~= oldC or damage ~= oldD then
            local kind = not oldC and "baseline" or (count < oldC or damage < oldD) and "reset" or "change"
            meter.count, meter.damage = count, damage
            meter.label = string.format("Training total: %d hits, %.2f damage", count, damage)
            if not feedback.observe then return true end
            log.info(
                string.format(
                    "[IG25] Panel %s n=%d total=%.4f seq=%d run=%d clip=%d f=%.2f",
                    kind,
                    count,
                    damage,
                    meter.seq,
                    ig.mode and meter.id or 0,
                    ig.clip,
                    ig.frame
                )
            )
        end
        return true
    end

    function ui.pollPanel()
        if not ig.ready or not ig.enabled or not ig.hunter then return end
        local now = os.clock()
        if meter.next and now < meter.next then return end
        local ok, readable = pcall(comboSample)
        if ok and readable then
            meter.next = now + 1 / 30
            meter.retry = false
        else
            meter.next = now + 2
            meter.count, meter.damage = nil, nil
            meter.label = "Training total unavailable"
            if not meter.retry then
                meter.retry = true
                log.info("[IG25] Panel unavailable " .. (ok and "no current data" or tostring(readable)))
            end
        end
    end
    -- Retail app.GUIID.ID values. Resolve the current owner on each use,
    -- since the game replaces these screens when the HUD is rebuilt.
    local function hudPanel(id)
        local manager = sdk.get_managed_singleton("app.GUIManager")
        local hud = manager and manager:get_HudDisplayManager()
        local control = hud and hud:findDisplayControl(id)
        return control and control:get_Owner(), manager
    end

    -- The 16 unused WP10 guide slots (DUMMY_05..20) are defined in IGBoostHUD.
    -- These are display IDs only. Never write them to the hunter or action tree.
    local wheel, combo, pierceGuide, tornado = 29853, 26175, 22333, 20200
    local rise, boostedRise, markOne, markTwo = 26994, 13914, 27493, 23779
    local reverse, strongHold, hold, sidestep = 8255, 25327, 329, 7989
    local releaseRise, releaseBoostRise, releaseStrong, releaseHold = 22105, 10300, 18738, 14270
    local clips = {
        [908] = wheel, [910] = combo, [915] = pierceGuide, [916] = pierceGuide, [920] = tornado,
        [930] = markOne, [932] = markOne, [933] = markOne, [934] = markOne,
        [931] = markTwo, [971] = markTwo, [972] = markTwo, [962] = sidestep,
    }
    for launch, air in pairs(actions.launches) do clips[launch], clips[air] = reverse, reverse end

    local function currentGuide()
        local n = ig.mode
        if not n or not ig.seen or ig.bank ~= 20 or ig.clip ~= n then return end
        local run = ig.run
        if n == 923 or n == 924 or n == 970 then
            if run.guideCharge then return run.guideBoost and releaseBoostRise or releaseRise end
            return run.guideBoost and boostedRise or rise
        end
        if n == 956 then return run.guideCharge and releaseStrong or strongHold end
        if n == 957 then return run.guideCharge and releaseHold or hold end
        return clips[n]
    end

    -- Resolve through the game's own WP10 table. Let it allocate the button
    -- arrays for each hint so masking cannot change an older training entry.
    local function bindTransitions()
        local getter = assert(sdk.find_type_definition("app.GUIActionGuideParamGetter"))
        local always = assert(getter:get_method("getTransitionActionsAlways_ROD"))
        local controller = assert(sdk.find_type_definition("app.cGUIActionGuideController"))
        local method = assert(controller:get_method("updateActionGuideViewParam"))
        local query
        local function guideRow(id)
            if not query then
                query = sdk.create_instance("app.ACTION_GUIDE_PL_PARAM"):add_ref()
                query:set_field("WeaponType", 10)
                query:set_field("IsWeaponOnAction", true)
            end
            query:set_field("ActionGuideID", id)
            local row = always:call(nil, query):call("Get", 0)
            assert(row and row:get_field("ActionGuideID") == id, "Missing WP10 guide " .. id .. " in IGBoostHUD.pak")
            return row
        end

        -- Signed WP10_Fixed values from the retail action guide.
        local first = { -116916480, 378074688 }
        local second = { -1983561600, -1722159104 }
        local third = { 2014867968, 45022504 }
        local side = { -2131028480, 642398208 }
        local airY = { -2129387136, -1429459328 }
        local airB = { 239722048, -192643760 }
        local dive = { 10491, 31550 }
        local finish, spin, upper = 2066406784, -587319424, 1212529024
        local airDodge, airMark, airShot, normalMark = 632633472, 289965312, 1666986368, 569344320
        local forward, back, moveY, airFocus = 1401028864, -1195963904, -448700960, -1898602624
        local yNames = { first = first, second = second, third = third }
        local function update(self)
            local pl = self:get_CurrentActionGuideParam()
            local custom = currentGuide()
            if ig.mode and not custom then return end
            local sheathed = actions.sheathed()
            if not sheathed and (ig.bank ~= 20 or pl:get_field("WeaponType") ~= 10) then return end
            local rows = pl:get_field("TransitionActionParams")
            if not rows then return end
            local level = ig.triple and 2 or 1
            local hints, replace = {}, {}
            local function add(id)
                if not replace[id] then
                    hints[#hints + 1] = id
                    replace[id] = true
                end
            end

            local airborne = actions.flying(ig.mode) or ig.spinFall or ig.airAim
            local training = custom and self:isDisplayTrainingGuide()
            local showMove, showDirection, showFocus
            if airborne then
                local attack, evade, canDive, canMark, open = actions.airGuide()
                if attack then
                    add(airY[level])
                    add(airB[level])
                    if canDive then add(dive[level]) end
                end
                if canMark then add(airMark) end
                if open then add(airShot) end
                showFocus = training and open and not ig.airAim and ig.aimCount < 3
                if evade then add(airDodge) end
            elseif not ig.queued and not ig.expect then
                local y = actions.route("y")
                if y then
                    local name = yNames[y[4]]
                    if y[4] == 910 then add(combo) elseif name then add(name[level]) end
                    showMove = training and y[4] == "first" and (
                        ig.mode == 920
                        or actions.isHold(ig.mode) and (ig.boost <= 0 or ig.run.part == ig.holds[ig.mode].next)
                    )
                end
                local b = actions.route("b")
                if b then
                    local dest = b[4]
                    if actions.canUpper(b) then
                        add(upper)
                    elseif dest == "nativeFinish" or dest == "finish" or dest == "markB" then
                        if ig.triple then add(reverse) elseif dest == "markB" then add(finish) end
                    elseif dest == "spin" or dest == "landSpin" then
                        add(ig.triple and (ig.boost > 0 and tornado or spin) or finish)
                    elseif dest == "slash" or dest == "side" then
                        add(side[level])
                        showDirection = training and actions.isHold(ig.mode) and dest == "slash"
                    end
                end
                local pair = actions.route("pair")
                if pair then
                    if pair[4] == "rise" or pair[4] == "landRise" then
                        add(ig.boost > 0 and boostedRise or rise)
                    elseif actions.isHold(pair[4]) then
                        add(pair[4] == 956 and strongHold or hold)
                    end
                    replace[17182], replace[30256] = true, true -- retail direct Y+B
                end
                local tap = mark.enabled and actions.markWindow()
                if tap and actions.windowOpen(tap, ig.frame) then
                    add(tap.first and markOne or markTwo)
                    replace[normalMark] = true
                end
                local order = pierce.enabled and actions.order()
                if order and actions.windowOpen(order, ig.frame) and actions.pierceChoice() then add(pierceGuide) end
                if actions.route("boost") then add(wheel) end
            end
            if not custom and #hints == 0 then return end

            -- Keep unrelated retail hints, including training-only rows. For
            -- custom clips the carrier's ground moves would advertise false routes.
            local size = rows:call("GetLength", 0)
            local oldCount, nextRows = 0, {}
            for i, id in ipairs(hints) do
                local view = guideRow(id)
                view:set_field("ViewType", 1)
                nextRows[i] = view
            end
            -- Append ONLY_TRAINING_GUIDE rows after the visible button list.
            -- Retail's always entry for the forward slash is the draw attack
            -- (Y). The directional follow-up uses B and the forward stick.
            if showMove then
                local move = guideRow(moveY)
                move:set_field("ViewType", 2)
                nextRows[#nextRows + 1] = move
            end
            if showDirection then
                local f, b = guideRow(side[level]), guideRow(back)
                f:set_field("ActionName", guideRow(forward):get_field("ActionName"))
                f:set_field("ActionGuideID", forward)
                f:set_field("LStickType", 2)
                f:set_field("ViewType", 2)
                b:set_field("ViewType", 2)
                nextRows[#nextRows + 1] = f
                nextRows[#nextRows + 1] = b
            end
            if showFocus then
                local focus = guideRow(airFocus)
                focus:set_field("ViewType", 2)
                nextRows[#nextRows + 1] = focus
            end
            for i = 0, size - 1 do
                local view = rows:call("Get", i)
                if not view then break end
                oldCount = i + 1
                if not custom and not airborne and not replace[view:get_field("ActionGuideID")] then
                    nextRows[#nextRows + 1] = view
                end
            end
            assert(#nextRows <= size, "WP10 guide exceeds transition capacity")
            if custom then
                local current = guideRow(custom)
                pl:set_field("ActionName", current:get_field("ActionName"))
                pl:set_field("ActionGuideID", custom)
                pl:set_field("IsInvisible", false)
                pl:set_field("IsTrainingInvisible", false)
                pl:set_field("IsComboEnd", false)
                pl:set_field("IsContinueBeforeActionName", false)
            end
            for i = 1, math.max(oldCount, #nextRows) do rows:call("Set", i - 1, nextRows[i]) end
            if custom and not ig.run.guideShown then
                ig.run.guideShown = true
                note(("WP10 guide clip=%d id=%d rows=%d training=%s"):format(
                    ig.mode, custom, #nextRows, tostring(self:get_IsTrainingComboDisplay())))
            end
        end
        local active = true
        sdk.hook(method, function(args)
            if not active or not ig.enabled or not ig.ready or ig.armed == false then return end
            local ok, err = pcall(update, sdk.to_managed_object(args[2]))
            if not ok then
                active = false
                log.info("[IG25] WP10 operation guide disabled: " .. tostring(err))
            end
        end, function(retval) return retval end)
    end

    -- GUI010202 reads the two columns as a flat list. Insert after the
    -- weapon-specific action, before the first ranged-control section.
    local function bindKeyboardMenu()
        local gui = assert(sdk.find_type_definition("app.GUI010202"))
        local config = assert(sdk.find_type_definition("app.savedata.cKeyboardConfig"))
        local rowType = assert(sdk.find_type_definition("app.cKeyboardConfigTable.KeyConfigListData"))
        local copy = assert(sdk.find_type_definition("System.Array"):get_method(
            "Copy(System.Array, System.Int32, System.Array, System.Int32, System.Int32)"))
        local language = assert(sdk.find_type_definition("app.OptionUtil"):get_method("getTextLanguage()"))
        local bindings = ig.bindings
        local insert, count = 24, 127
        local labels = {
            [0] = { "ブースト発動アクション", "ブースト発動" },
            [1] = { "Boost Action", "Activate Boost" },
            [10] = { "增幅發動動作", "增幅發動" },
            [11] = { "增幅发动动作", "增幅发动" },
        }
        local fields = { "MainKey", "SubKey" }
        local slots = { "spiral", "spiralAlt", "boost", "boostAlt" }
        local menu, profiles
        local function after(ret) return ret end

        -- Both editor buffers are private to the screen. Keep references to
        -- the original entries so edits to the 127 normal rows stay native.
        local function project(array, element, length)
            local rows = sdk.create_managed_array(element, length):add_ref()
            copy:call(nil, array, 0, rows, 0, insert)
            copy:call(nil, array, insert, rows, insert + 2, count - insert)
            return rows
        end
        local function editor(object, keys)
            local original = object:get_KeyData()
            local n = original:get_size()
            assert(n == 130, "Unexpected keyboard profile size")
            local rows = project(original, "app.savedata.cKeyboardConfigData", n)
            rows:call("Set", 129, original:get_element(129))
            for i = 0, 1 do
                local pair = sdk.create_instance("app.savedata.cKeyboardConfigData")
                pair:set_field("MainKey", keys[slots[i * 2 + 1]])
                pair:set_field("SubKey", keys[slots[i * 2 + 2]])
                rows:call("Set", insert + i, pair)
            end
            return { object = object, original = original:add_ref(), rows = rows }
        end
        local function resize(screen, n)
            local input = screen:get_field("_KeyListInput")
            -- GUI010202 uses a fluent grid. The regular scroll-grid getter
            -- returns Uint2.Zero here. Retail always supplies two key columns.
            local size = ValueType.new(sdk.find_type_definition("via.Uint2"))
            size:set_field("x", 2)
            size:set_field("y", n)
            screen:set_field("_KeyListCount", n)
            input:call("changeItemNumFluent(via.Uint2, System.Boolean)", size, true)
            input:requestSelectIndex(0, -1)
            screen:setKeyListText(0)
            screen:setButtonIcon()
            screen:setListType()
        end
        local function detach(redraw)
            if not menu then return end
            local m = menu
            menu = nil
            m.now.object:set_field("_KeyData", m.now.original)
            m.edit.object:set_field("_KeyData", m.edit.original)
            m.screen:set_field("_KeyListArray", m.original)
            m.screen:set_field("_KeyListCount", count)
            if redraw then resize(m.screen, count) end
        end
        local function attach(screen)
            if not profiles then profiles = bindings.profiles():get_KeyCon() end
            local profile = screen:get_field("_SettingIndex")
            if profile ~= 1 and profile ~= 13 then return end
            local original = screen:get_field("_KeyListArray")
            assert(original:get_size() == count and screen:get_field("_KeyListType") == 1, "Unexpected melee list")
            local rows = project(original, rowType, count + 2)
            for i = 0, 1 do
                local row = ValueType.new(rowType)
                row:set_field("<_MainKey>k__BackingField", bindings.defaults[slots[2 * i + 1]])
                row:set_field("<_SubKey>k__BackingField", -1)
                row:set_field("<_Must>k__BackingField", 1) -- NON, either slot can be empty
                rows:call("Set", insert + i, row)
            end
            local keys = bindings.layout(profile)
            menu = {
                screen = screen, profile = profile, original = original, rows = rows,
                now = editor(screen:get_field("_KeyNow"), keys),
                edit = editor(screen:get_field("_KeyChange"), keys),
                labels = labels[language:call(nil)] or labels[1],
            }
            screen:set_field("_KeyListArray", rows)
            resize(screen, count + 2)
            local actual = screen:get_field("_KeyListGrid"):get_ItemCount()
            local x, y = actual:get_field("x"), actual:get_field("y")
            assert(x == 2 and y == count + 2, ("Unexpected keyboard grid %dx%d"):format(x, y))
            log.info(("[IG25] Native Boost bindings ready for layout %d grid=%dx%d"):format(profile, x, y))
        end

        -- Only these UI methods index the two buffers in display order.
        -- The buffers are always in retail order during copyFrom and saving.
        local function enterRows(args)
            if not menu or sdk.to_managed_object(args[2]) ~= menu.screen then return end
            if menu.edit.object:get_KeyData() == menu.edit.rows then return end
            thread.get_hook_storage().projected = menu
            menu.edit.object:set_field("_KeyData", menu.edit.rows)
            menu.now.object:set_field("_KeyData", menu.now.rows)
        end
        local function exitRows(ret)
            local m = thread.get_hook_storage().projected
            if m then
                m.edit.object:set_field("_KeyData", m.edit.original)
                m.now.object:set_field("_KeyData", m.now.original)
            end
            return ret
        end
        for _, name in ipairs({ "executeChange", "callback_KeyListOther", "checkChangeKeyConfig", "callback_KeyListCancel" }) do
            sdk.hook(assert(gui:get_method(name)), enterRows, exitRows)
        end

        -- The dialog copies the edit into the confirmed buffer first.
        -- Discard goes in the opposite direction. Neither operation persists
        -- the new keys until the game's final profile copy succeeds.
        local function readBoost(rows)
            local keys = {}
            for i, name in ipairs(slots) do
                keys[name] = rows:get_element(insert + (i - 1) // 2):get_field(fields[(i - 1) % 2 + 1])
            end
            return keys
        end
        local function writeBoost(rows, keys)
            for i, name in ipairs(slots) do
                rows:get_element(insert + (i - 1) // 2):set_field(fields[(i - 1) % 2 + 1], keys[name])
            end
        end
        sdk.hook(assert(config:get_method("copyFrom")), function(args)
            if not profiles then return end
            local target, source = sdk.to_managed_object(args[2]), sdk.to_managed_object(args[3])
            local op = thread.get_hook_storage()
            if menu and target == menu.now.object and source == menu.edit.object then
                op.buffer, op.keys = menu.now.rows, readBoost(menu.edit.rows)
            elseif menu and target == menu.edit.object and source == menu.now.object then
                op.buffer, op.keys = menu.edit.rows, readBoost(menu.now.rows)
            elseif menu and source == menu.now.object and target == profiles:get_element(menu.profile) then
                op.profile, op.keys = menu.profile, readBoost(menu.now.rows)
            elseif target == profiles:get_element(13) and source ~= target then
                -- Creating or overwriting the IG preset from another melee layout.
                op.profile, op.keys = 13, bindings.layout(1)
            elseif target == profiles:get_element(1) and source == profiles:get_element(13) then
                op.profile, op.keys = 1, bindings.layout(13)
            end
        end, function(ret)
            local op = thread.get_hook_storage()
            if sdk.to_int64(ret) & 1 ~= 0 then
                if op.buffer then writeBoost(op.buffer, op.keys) end
                if op.profile then bindings.save(op.profile, op.keys) end
            end
            return ret
        end)

        -- Retail looks single-key defaults up by position. Read from the
        -- displayed row so resetting a later key still targets the right action.
        sdk.hook(assert(config:get_method("initDefaultKey")), function(args)
            if not menu or sdk.to_managed_object(args[2]) ~= menu.edit.object then return end
            local index = sdk.to_int64(args[4]) & 0xffffffff
            if index < insert then return end
            local field = sdk.to_int64(args[5]) & 1 ~= 0 and "MainKey" or "SubKey"
            local value = menu.rows:call("Get", index):get_field("<_" .. field .. ">k__BackingField")
            menu.edit.rows:get_element(index):set_field(field, value)
            return sdk.PreHookResult.SKIP_ORIGINAL
        end, after)
        sdk.hook(assert(config:get_method("initDefaultData")), function(args)
            if not profiles then return end
            local target = sdk.to_managed_object(args[2])
            if menu and target == menu.edit.object then
                writeBoost(menu.edit.rows, bindings.defaults)
            elseif target == profiles:get_element(13) then
                bindings.save(13, bindings.defaults)
            end
        end, after)

        local function cell(m, index)
            local item = m.screen:get_field("_KeyListInput"):getItemFromListIndex(index, -1)
            if item then return item:call("getObject(System.String)", "PNL_FluentSize") end
        end
        sdk.hook(assert(gui:get_method("setKeyListText")), function(args)
            if menu and sdk.to_managed_object(args[2]) == menu.screen then thread.get_hook_storage().text = menu end
        end, function(ret)
            local m = thread.get_hook_storage().text
            if m then
                for i, label in ipairs(m.labels) do
                    local panel = cell(m, (insert + i - 1) * 2)
                    if panel then
                        local info = panel:call("getObject(System.String)", "PNL_Info")
                        info:call("getObject(System.String)", "txt_action"):set_Message(label)
                    end
                end
            end
            return ret
        end)

        -- Z and G also have non-combat uses in retail. Only compare Boost
        -- against melee controls and the other Boost slots. Let the native
        -- conflict/error UI process actual duplicates, including secondary keys.
        sdk.hook(assert(gui:get_method("setButtonIcon")), function(args)
            local m = menu
            if not m or sdk.to_managed_object(args[2]) ~= m.screen then return end
            local seen, hide = {}, {}
            local function mark(pair)
                for _, field in ipairs(fields) do
                    local key = pair:get_field(field)
                    seen[key] = (seen[key] or 0) + 1
                end
            end
            for i = 0, insert + 1 do mark(m.edit.rows:get_element(i)) end
            -- Weapon change and the two field commands precede the attacks in Ascendance.
            mark(m.edit.original:get_element(39))
            mark(m.edit.original:get_element(125))
            mark(m.edit.original:get_element(126))
            for i = 0, 3 do
                local pair = m.edit.rows:get_element(insert + i // 2)
                local field = fields[i % 2 + 1]
                local key = pair:get_field(field)
                if key ~= -1 and seen[key] == 1 then
                    hide[#hide + 1] = { pair = pair, field = field, key = key, index = insert * 2 + i }
                end
            end
            enterRows(args)
            thread.get_hook_storage().hidden = hide
            for _, h in ipairs(hide) do h.pair:set_field(h.field, -1) end
        end, function(ret)
            exitRows(ret)
            local hide = thread.get_hook_storage().hidden
            if not hide then return ret end
            for _, h in ipairs(hide) do h.pair:set_field(h.field, h.key) end
            for _, h in ipairs(hide) do
                local panel = cell(menu, h.index)
                if panel then
                    for _, name in ipairs({ "PNL_Input", "PNL_ref_Key_S00", "PNL_Icon00", "tex_key00" }) do
                        panel = panel:call("getObject(System.String)", name)
                    end
                    panel:set_UVSequenceNo(0)
                    panel:set_UVPatternNo(h.pair:call("convertInputToIcon", h.key))
                    panel:set_ForceInvisible(false)
                    panel:set_Visible(true)
                end
            end
            return ret
        end)
        local function leave(args)
            if menu and sdk.to_managed_object(args[2]) == menu.screen then detach(false) end
        end
        sdk.hook(assert(gui:get_method("callback_MysetListSelect")), leave, after)
        sdk.hook(assert(gui:get_method("onClose")), function(args)
            leave(args)
            if profiles and profiles:get_element(13):get_field("SortID") == -1 then bindings.save(13, nil) end
            profiles = nil
            bindings.invalidate()
        end, after)
        re.on_script_reset(function() detach(true) end)
        sdk.hook(assert(gui:get_method("setKeyList")), function(args)
            leave(args)
            thread.get_hook_storage().list = sdk.to_managed_object(args[2])
        end, function(ret)
            local ok, err = pcall(attach, thread.get_hook_storage().list)
            if not ok then
                detach(true)
                bindings.error = "Keyboard menu: " .. tostring(err)
                log.info("[IG25] " .. bindings.error)
            end
            return ret
        end)
    end

    function ui.bindGuides()
        if ig.bindings.config then
            local bound, reason = pcall(bindKeyboardMenu)
            if not bound then
                ig.bindings.error = "Keyboard menu: " .. tostring(reason)
                log.info("[IG25] " .. ig.bindings.error)
            end
        end
        local ok, err = pcall(bindTransitions)
        if not ok then log.info("[IG25] WP10 operation guide unavailable: " .. tostring(err)) end
        -- GUI020027's red reservation, adapted from LumineBot/Ascendance
        -- wp10_extract_hud.lua. The hunter's extract timer remains authoritative.
        local redScreen, failed
        local function updateTimer(screen, wait)
            if screen:getHunterCharacter() ~= ig.hunter then return end
            local gauge = screen:call("getParameterVariable(System.String)", "Gauge_RED")
            assert(gauge and gauge:IsValid(), "Missing GUI020027 Gauge_RED")
            local remaining = wait and wait.remaining or 0
            gauge:set_ValueFloat(100 * remaining / 20) -- BatonJHoldAttackConsumeTimerRed
            local triple = screen:get_field("_StateTrippleBonus")
            local soon = triple:get_field("_StateSoon")
            local current = soon:getValue()
            local enabled = triple:get_field("_Enabled")
            if wait and enabled then
                if current ~= "SOON_RED" then soon:setValue("SOON_RED") end
            elseif current == "SOON_RED" then
                soon:setValue(enabled and triple:get_field("_RemainingTime") <= 10 and "SOON" or "DEFAULT")
            end
            local id = wait and screen:get_address() or nil
            if redScreen ~= id then
                redScreen = id
                log.info(("[IG25] Red HUD Gauge_RED remaining=%.2f"):format(remaining))
            end
        end
        function ui.redPanel(screen)
            if failed or not screen or not (ig.redWait or redScreen) then return end
            local ok, err = pcall(updateTimer, screen, ig.redWait)
            if not ok then
                failed = true
                log.info("[IG25] Red HUD disabled " .. tostring(err))
            end
        end
        re.on_script_reset(function()
            if redScreen then
                local screen = hudPanel(71)
                if screen and screen:get_address() == redScreen then updateTimer(screen, nil) end
            end
        end)
    end
    -- GUI025000 has no retail controller. Drive its native view from the same
    -- gauge and timer as the weapon. GUI020027 is the retail kinsect HUD.
    ig.boostHud = true

    local function bindBoostPanel()
        local object, gui, params, phase, prior, extensions, hit, scar, drawValues
        local elapsed, retry, hidden, itemBar
        local go = assert(sdk.find_type_definition("via.GameObject"))
        local create = assert(go:get_method("create(System.String)"))
        local destroy = assert(go:get_method("destroy(via.GameObject)"))
        -- Preload once. A local holder can expire between set_Asset calls
        -- when the weapon HUD closes before the first view is ready.
        local resource = assert(
            sdk.create_resource("via.gui.GUIResource", "GUI/ui020000/ui025000/ui025000.gui"),
            "IGBoostHUD.pak missing GUI025000"
        )
        local holder = assert(resource:create_holder_global("via.gui.GUIResourceHolder"))
        local function clear()
            if object and object:get_Valid() then destroy:call(nil, object) end
            object, gui, params, phase, drawValues = nil, nil, nil, nil, nil
        end
        -- GUI025000's delayed values and controller guides belong to this panel.
        -- Combat always consumes the underlying gauge and remaining time.
        local function child(node, path)
            for part in path:gmatch("[^/]+") do
                node = assert(node:call("getObject(System.String)", part), "Missing boost control " .. part)
            end
            return node
        end

        local function bindKeys(view)
            local guides = child(view, "RootWindow/PNL_All/PNL_Scale/PNL_Pat00/PNL_Guide")
            local padIcons = assert(sdk.find_type_definition("app.GUIIconPad.ICON"))
            -- Use the game's keyboard layout converter on a private object.
            local keyIcons = assert(sdk.create_instance("app.savedata.cKeyboardConfigData")):add_ref()
            local bindings = ig.bindings
            local device = assert(sdk.find_type_definition("ace.GUIDef.INPUT_DEVICE"))
            local pad = device:get_field("PAD"):get_data(nil)
            local keyboard = device:get_field("KEYBOARD"):get_data(nil)
            local mouse = device:get_field("MOUSE"):get_data(nil)
            local function show(item, on)
                item:set_Visible(on)
                item:set_ForceInvisible(not on)
            end
            local function row(n, buttons, names, key)
                local group = "PNL_Guide0" .. n
                local panel = child(guides, group .. "/" .. group .. "_LChange")
                show(child(panel, "PNL_Text0" .. n), false)
                local keys = child(panel, "PNL_GuideButtons0" .. buttons)
                local slots = {}
                for i, label in ipairs(names) do
                    local slot = child(keys, "PNL_ref_Key_S0" .. (i - 1))
                    local icon = child(slot, "PNL_Icon00")
                    show(child(icon, "tex_on00"), false)
                    local t = { slot = slot, texture = child(icon, "tex_key00"), button = label }
                    if i > 1 then
                        t.plus = child(keys, i == 2 and "PNL_ref_Key_S_add" or "PNL_ref_Key_S_add1")
                        local symbols = child(t.plus, "PNL_Icon00")
                        show(child(symbols, "tex_plus"), true)
                        show(child(symbols, "txt_or"), false)
                        show(child(symbols, "tex_twoway"), false)
                    end
                    slots[i] = t
                end
                return function(controller, seq)
                    local index = bindings.icons[key]
                    local pattern = not controller and index and keyIcons:call("convertInputToIcon", index)
                    for i, t in ipairs(slots) do
                        local name = key == "boost" and t.button or bindings.pad[t.button]
                        local visible = (controller and name ~= nil) or (i == 1 and index ~= nil and not controller)
                        show(t.slot, visible)
                        if t.plus then show(t.plus, controller) end
                        if visible then
                            t.texture:set_UVSequenceNo(seq)
                            t.texture:set_UVPatternNo(controller and padIcons:get_field(name):get_data(nil) or pattern)
                        end
                    end
                end
            end
            local activate = row(0, 0, { "L3", "R3" }, "boost")
            local attack = row(1, 2, { "RB", "Y", "B" }, "spiral")
            local sequence, lastDevice, lastMap, on, action
            return function(expanded)
                local manager = assert(sdk.get_managed_singleton("app.GUIManager"))
                local input = manager:get_LastInputDeviceIgnoreMouseMove()
                local controller = input == pad
                local available = ig.ready and expanded and (controller or input == keyboard or input == mouse)
                if available then
                    local seq = manager:convertFuncToIconUVSequence(input)
                    local map = controller and bindings.pad or bindings.icons
                    if seq ~= sequence or input ~= lastDevice or map ~= lastMap then
                        activate(controller, seq)
                        attack(controller, seq)
                        sequence, lastDevice, lastMap = seq, input, map
                    end
                end
                local sticks = available and (controller or bindings.icons.boost ~= nil) and ig.stickGuide()
                local canWheel = (controller and bindings.pad.RB and bindings.pad.Y and bindings.pad.B)
                    or (not controller and bindings.icons.spiral)
                local wheel = available and canWheel and not itemBar and actions.route("boost") ~= nil
                if on ~= sticks then
                    params.State_Guide00:set_ValueState(sticks and "FADE_IN" or "FADE_OUT")
                    on = sticks
                end
                if action ~= wheel then
                    params.State_Guide01:set_ValueState(wheel and "FADE_IN" or "FADE_OUT")
                    action = wheel
                end
            end
        end

        local function bindValues()
            local delay = assert(params.Time_Gauge:get_ValueFloat())
            local function slider(value)
                local native = assert(sdk.create_instance_global("app.WeaponGUIHudBase.cGaugeValue"))
                native:call(".ctor")
                native:init(delay, value)
                return native
            end
            local energy = slider(0.0)
            local function percent() return 100 * math.max(0, ig.boost) / gain.limit end
            local time = slider(percent())
            local view = assert(gui:get_View())
            local root = "RootWindow/PNL_All/PNL_Scale/PNL_Pat00/"
            -- GUI025000 binds both layouts to Gauge_Max and Gauge_Current.
            -- Let each five-frame transition reach its resting state.
            local layout = child(view, params.Path_State_All:get_ValueString())
            local guide = child(view, params.Path_State_L1ON:get_ValueString())
            local lastLayout
            local function expand(panel, state, open)
                local current = panel:get_PlayState()
                if panel == layout and current ~= lastLayout and (current == "DEFAULT" or current == "SELECT") then
                    lastLayout = current
                    log.info("[IG25] Boost HUD layout=" .. current .. " bank=" .. ig.bank)
                end
                if current == (open and "DEFAULT" or "SELECT") then
                    state:set_ValueState(open and "FOCUS" or "UNFOCUS")
                end
            end
            -- In GUI025000 the frame and base tracks take capacity, not stock.
            -- At frame 600 they retain three outlines even when the gauge is empty.
            local main = root .. "PNL_GaugeAll/PNL_GaugeMain/"
            local base = child(view, main .. "PNL_Gbase")
            local frame = child(view, main .. "PNL_Eframe")
            local fill = child(view, main .. "PNL_GaugeParts00")
            local full = child(view, main .. "PNL_GaugeParts01")
            -- REFramework passes Lua integers as integer bits even to System.Single.
            local capacity = 600.0
            params.Gauge_Max:set_ValueFloat(capacity)
            params.Gauge_Threshold:set_ValueFloat(cost + 0.0)
            base:set_PlayFrame(capacity)
            frame:set_PlayFrame(capacity)
            local stock, current, timer, target
            local consume = child(view, params.Path_State_Consume:get_ValueString())
            local recovery = child(view, root .. "PNL_GaugeAll/PNL_GaugeMain/PNL_GaugeParts00/PNL_GaugeMain00/PNL_BoostHeal")
            local extension = child(view, root .. "PNL_Symbol/PNL_TimerHeal")
            local function pulse(control, state, clip)
                if clip == "HEAL" and control:get_PlayState() ~= "DEFAULT" then return end
                control:set_PlayFrame(0.0)
                state:set_ValueState(clip)
            end
            local drawKeys
            local function keys(expanded)
                if not drawKeys then drawKeys = bindKeys(view) end
                drawKeys(expanded)
            end
            return function(reopened, screen)
                -- Share the kinsect HUD's native open/close timer.
                local manager = screen:get_field("_GaugeOpenManager")
                local boosted = combat.boosting()
                local expanded = boosted or ig.hunter:get_IsCombat() or manager:get_field("_IsOpenGaugeEx")
                expand(layout, params.State_All, expanded)
                expand(guide, params.State_L1ON, manager:get_field("_IsOpenGauge"))
                -- Compare with the same single-precision value the native slider returns.
                -- Keep updating until interpolation finishes, including during hit stop.
                if not phase or ig.gauge ~= prior then
                    target = ig.single(ig.gauge)
                    energy:setTargetValue(target)
                end
                local remaining = percent()
                if reopened or current ~= target or timer ~= remaining then
                    local dt = ig.actor:get_Transform():get_DeltaTime() / 60
                    if reopened or current ~= target then
                        energy:update(dt)
                        current = energy:get_Value()
                        params.Gauge_Current:set_ValueFloat(current)
                        fill:set_PlayFrame(current)
                        full:set_PlayFrame(current)
                        local count = math.floor(current / cost)
                        if stock ~= count then
                            stock = count
                            log.info(("[IG25] Boost HUD slots=%d/%d value=%.2f"):format(stock, capacity // cost, current))
                        end
                    end
                    if reopened or timer ~= remaining then
                        time:setTargetValue(remaining)
                        time:update(dt)
                        timer = time:get_Value()
                        params.Gauge_Timer:set_ValueFloat(timer)
                    end
                end
                local nextPhase = boosted and "BOOST" or ig.gauge >= cost and "ACTIVE" or "CHARGE"
                if phase then
                    if ig.gauge < prior then pulse(consume, params.State_Consume, "CONSUME") end
                    if gain.extensions > extensions then pulse(extension, params.State_TimerHeal, "HEAL") end
                    if ig.gauge > prior and (hit ~= gain.hitUntil or scar ~= gain.scarUntil) then
                        pulse(recovery, params.State_GaugeHeal, "HEAL")
                    end
                end
                if phase ~= nextPhase then
                    params.State_GaugeMode:set_ValueState(phase and "TO" .. nextPhase or nextPhase)
                    phase = nextPhase
                    log.info(("[IG25] Boost HUD %s gauge=%.2f timer=%.2f"):format(phase, ig.gauge, timer))
                end
                prior, extensions, hit, scar = ig.gauge, gain.extensions, gain.hitUntil, gain.scarUntil
                if keys then
                    local ok, result = pcall(keys, expanded)
                    if not ok then
                        log.info("[IG25] Boost guides disabled " .. tostring(result))
                        params.State_Guide00:set_ValueState("DISABLE")
                        params.State_Guide01:set_ValueState("DISABLE")
                        keys = nil
                    end
                end
            end
        end

        local function update(screen, manager)
            if object and not object:get_Valid() then clear() end
            -- GUI025000 closes for UI020600 or the fully expanded item bar.
            -- The regular item bar only hides the Boost Action prompt.
            if screen and ig.boostHud then
                local guide = manager:get_ActionGuide()
                itemBar = guide and guide:get_IsOpenItemSlider()
                if not guide or manager:isOpenGUI(101) or (itemBar and guide:get_IsAllOpenItemSlider()) then
                    screen = nil
                end
            end
            if not screen or not ig.boostHud then
                if object then
                    if not ig.hunter or not ig.enabled or not ig.boostHud then
                        clear()
                    elseif not hidden then
                        object:set_DrawSelf(false)
                        hidden = true
                    end
                end
                return
            end
            if not object then
                object = assert(create:call(nil, "IGAscendance_BoostHUD")):add_ref()
                object:set_UpdateSelf(true)
                gui = assert(object:call("createComponent(System.Type)", sdk.typeof("via.gui.GUI")))
                gui:set_Enabled(true)
                gui:set_RenderOutputID(1)
                gui:set_RenderTargetClear(true)
                gui:set_Asset(holder)
                elapsed, retry = 0, 0
                log.info("[IG25] Boost HUD loading GUI025000 asset=" .. tostring(gui:get_AssetPath()))
            end
            -- The source prefab enables drawing while the view is loading.
            -- Reopen it here too if the kinsect panel was hidden during load.
            if not params or hidden then object:set_DrawSelf(true) end
            if not gui:get_Ready() then
                -- On a cold load set_Asset can return before the view exists.
                -- Rebind the same holder as in LumineBot/Ascendance hud.lua.
                local dt = ig.actor:get_Transform():get_DeltaTime() / 60
                elapsed, retry = elapsed + dt, retry + dt
                assert(elapsed <= 20, "GUI025000 did not become ready")
                if retry >= 0.25 then
                    if elapsed == retry then log.info("[IG25] Boost HUD waiting for GUI025000") end
                    retry = 0
                    gui:set_Asset(holder)
                end
                return
            end
            if not params then
                params = {}
                for _, name in ipairs({
                    "Gauge_Max",
                    "Gauge_Threshold",
                    "Gauge_Current",
                    "Gauge_Timer",
                    "State_GaugeMode",
                    "State_All",
                    "Path_State_All",
                    "State_L1ON",
                    "Path_State_L1ON",
                    "State_Guide00",
                    "State_Guide01",
                    "State_GaugeHeal",
                    "State_TimerHeal",
                    "State_Consume",
                    "Num_AddTimer",
                    "Time_Gauge",
                    "Path_State_Consume",
                }) do
                    params[name] = assert(gui:call("findParameterVariable(System.String)", name), name)
                end
                params.Gauge_Current:set_ValueFloat(0.0)
                -- IG has one main timer. Do not show the authoring preview's two
                -- secondary timers or its unbound action-guide button placeholders.
                params.Num_AddTimer:set_ValueUnsignedInt(0)
                params.State_Guide00:set_ValueState("DISABLE")
                params.State_Guide01:set_ValueState("DISABLE")
                drawValues = bindValues()
                log.info("[IG25] Boost HUD bound GUI025000")
            end
            drawValues(hidden, screen)
            hidden = false
        end
        re.on_script_reset(clear)
        return function(screen, manager)
            local ok, why = pcall(update, screen, manager)
            if not ok then
                ig.boostHudError = tostring(why)
                log.info("[IG25] Boost HUD disabled " .. ig.boostHudError)
                clear()
            end
        end
    end

    function ui.bindGauge()
        local ok, drawGauge = pcall(bindBoostPanel)
        if not ok then
            ig.boostHudError = tostring(drawGauge)
            log.info("[IG25] Boost HUD disabled " .. ig.boostHudError)
        end
        local state
        local function kinsectPanel()
            -- readHunter keeps the local IG owner while action input is suspended.
            -- GUI025000 has its own visibility, independent of UI020027 opening.
            if not ig.hunter or not ig.enabled or ig.armed == false or reframework:is_drawing_ui() or state == "error" then return end
            local screen, manager = hudPanel(71) -- UI020027, kinsect
            local open = screen and screen:get_IsVisible()
            local visible = screen and screen:isHudVisible()
            local nextState = not screen and "missing" or not visible and "hidden" or open and "visible" or "closed"
            if state ~= nextState then
                state = nextState
                log.info("[IG25] Kinsect HUD " .. state)
            end
            if visible then return screen, manager, open end
        end
        -- A registered virtual method hook doesn't guarantee a visible-update
        -- callback. Read the live HUD after the game updates its controls.
        re.on_application_entry("UpdateBehavior", function()
            local read, screen, manager, open = pcall(kinsectPanel)
            if not read then
                log.info("[IG25] Kinsect HUD unavailable " .. tostring(screen))
                state, screen = "error", nil
            end
            if ig.ready and open then ui.redPanel(screen) end
            if not ig.boostHudError then drawGauge(screen, manager) end
        end)
        log.info("[IG25] HUD manager binding ready")
    end

    -- Optional diagnostics and REFramework settings
    local padNames = { R_UP = "Y", R_RIGHT = "B", R_DOWN = "A", R_LEFT = "X", R1 = "RB", R2 = "RT", L1 = "LB", L2 = "LT" }
    local function padText(text)
        return (text:gsub("%f[%w]%u+%f[%W]", function(key)
            local name = ig.bindings.pad[key]
            return padNames[name] or name
        end))
    end
    function ui.drawDebug()
        if ig.ready and ig.enabled and ig.debugText and draw and draw.text then
            local prompt = ig.mode and ("EX " .. (ig.mode - 900) .. "  " .. math.floor(ig.frame) .. "f") or "RB+Y+B"
            if actions.flying(ig.mode) then
                prompt = prompt .. (ig.run.lift and "  Air" or ig.run.launched and "  Takeoff" or "  Ground only")
            end
            if ig.queued and ig.queued.waitB and not ig.queued.released then
                prompt = prompt .. "  B held"
            elseif ig.queued and ig.queued.key == "groundCharge" then
                prompt = prompt .. (ig.queued.rule[4] == "rise" and "  queued rise" or "  queued hold")
            elseif ig.queued then
                prompt = prompt .. "  queued " .. ig.queued.key
            elseif ig.mode and ig.seen and actions.edges[ig.mode] then
                local hints = {}
                for _, key in ipairs({ "y", "b", "pair", "boost" }) do
                    if actions.route(key) then
                        hints[#hints + 1] = ({ y = "Y", b = "B", pair = "Y+B", boost = "RB+Y+B" })[key]
                    end
                end
                if #hints > 0 then prompt = prompt .. "  > " .. table.concat(hints, " / ") end
            elseif not ig.mode and not ig.expect then
                if actions.route("pair") then prompt = prompt .. " / Y+B" end
                if actions.route("b") then prompt = prompt .. " / tap B" end
            end
            if not ig.mode and not ig.expect and ig.cool >= 0 then
                prompt = string.format("Boost cooldown %.1fs", ig.cool)
            elseif actions.sheathed() and not ig.expect and ig.gauge >= cost then
                prompt = "Sheathed: RB+Y+B"
            elseif not ig.mode and not ig.expect and ig.gauge < cost then
                prompt = actions.route("pair") and "Y+B | Boost needs 200" or "Boost needs 200"
            end
            local order = actions.order()
            if
                pierce.enabled
                and order
                and ig.seen
                and mask.RT
                and ig.frame >= order[1]
                and ig.frame < order[3]
                and not ig.queued
                and not ig.expect
            then
                prompt = prompt .. " | RT+Y"
            end
            local window = mark.enabled and mask.RT and actions.markWindow()
            if window and ig.frame >= window[1] and ig.frame < window[3] and not ig.queued and not ig.expect then
                prompt = prompt .. (mark.tap and " | RT queued" or " | tap RT")
            end
            if ig.passiveWindow() then prompt = prompt .. " | RB boost" end
            if ig.mouseLabels then
                local names = ig.bindings.labels
                local y, b, rt, rb = names[12] or "-", names[13] or "-", names[15] or "-", names[16] or "-"
                local pair = names[14] or (y .. "+" .. b)
                -- Substitute once so assigning e.g. B to Y cannot rewrite the result.
                prompt = prompt:gsub("RB%+Y%+B", "SPIRAL"):gsub("Y%+B", "PAIR"):gsub("RT%+Y", "ORDER")
                prompt = prompt:gsub("%f[%w]%u+%f[%W]", {
                    SPIRAL = names.spiral or (rb .. "+" .. pair), PAIR = pair, ORDER = names[17] or (rt .. "+" .. y),
                    RT = rt, RB = names.boost and (rb .. " / " .. names.boost) or rb, Y = y, B = b,
                })
            else
                prompt = padText(prompt)
            end
            local extract = ig.triple and "Triple ON" or ig.red and "Red ON" or "Triple OFF"
            if ig.redWait then extract = extract .. string.format(" | Red %.1fs", ig.redWait.remaining) end
            if ig.run and ig.run.lastParry then
                prompt = prompt .. " | " .. (ig.run.parryWon and "SUCCESS" or ig.parryNames[ig.run.lastParry])
            end
            pcall(
                draw.text,
                string.format(
                    "IG " .. ig.version .. " | Gauge %d/600 (%d) | %s | %s | Boost %.1fs",
                    math.floor(ig.gauge),
                    math.floor(ig.gauge / cost),
                    prompt,
                    extract,
                    math.max(0, ig.boost)
                ),
                32,
                115,
                0xFFFFFFFF
            )
            if ig.area == "field" or gain.enabled then
                local now = os.clock()
                if gain.hitLabel and now < gain.hitUntil then pcall(draw.text, gain.hitLabel, 32, 141, 0xFFFFFFFF) end
                if gain.scarLabel and now < gain.scarUntil then pcall(draw.text, gain.scarLabel, 32, 166, 0xFFFFFFFF) end
            end
        end
    end

    function ui.drawMenu()
        if imgui.tree_node("IG Ascendance " .. ig.version) then
            local _, v = imgui.checkbox("Enable controller and keyboard/mouse routes", ig.enabled)
            ig.enabled = v
            if ig.keyError then imgui.text("Keyboard/mouse disabled. See log.") end
            if imgui.tree_node("Key bindings") then
                local bindings = ig.bindings
                imgui.text("Edit these controls in the game's keyboard settings.")
                if next(bindings.labels) then
                    local function show(action, id)
                        imgui.text(action .. "  " .. (bindings.labels[id] or "Unbound"))
                    end
                    show("Attack 1", 12)
                    show("Attack 2", 13)
                    show("Dual attack", 14)
                    show("Mark", 15)
                    show("Mid-action boost", 16)
                    show("Kinsect attack shortcut", 17)
                    show("Kinsect recall shortcut", 18)
                    show("Vault shortcut", 19)
                    show("Sheathe", 23)
                    show("Evade", 24)
                    show("Focus", 35)
                    show("Focus toggle", 37)
                else
                    imgui.text("Equip the Insect Glaive and close the menu to read the active layout.")
                end
                if bindings.labels.spiral then imgui.text("Boost Action  " .. bindings.labels.spiral) end
                if bindings.labels.boost then imgui.text("Activate Boost  " .. bindings.labels.boost) end
                if bindings.error then imgui.text(bindings.error) end
                if bindings.conflicts and bindings.conflicts ~= "" then
                    imgui.text("Game controls take priority. Inactive Boost keys: " .. bindings.conflicts)
                end
                imgui.tree_pop()
            end
            _, ig.nativeHolds = imgui.checkbox("Use retail hold actions", ig.nativeHolds)
            if ig.riseHook then
                _, ig.riseRates = imgui.checkbox("Rising attack charge and step rates", ig.riseRates)
            end
            _, ig.smooth = imgui.checkbox("Source motion blends", ig.smooth)
            imgui.text("IGGallery uses native weapon effects, camera and vibration tracks")
            _, feedback.observe = imgui.checkbox("Log hit feedback", feedback.observe)
            if not feedback.observe and feedback.slow then
                ui.stopSpan("disabled")
                feedback.slow = false
                feedback.low = nil
            end
            _, pierce.enabled = imgui.checkbox("Boosted pierce (tornado)", pierce.enabled)
            if ig.dustError then
                imgui.text("Kinsect dust unavailable. See log.")
            else
                _, pierce.powder = imgui.checkbox("Boosted pierce dust (retail clouds)", pierce.powder)
            end
            if not ig.dustError then
                _, pierce.burst = imgui.checkbox("Nearby dust ignition and local hit rules", pierce.burst)
            end
            if not ig.dustError then
                _, pierce.stack = imgui.checkbox("Kinsect dust levels (auto and pierce)", pierce.stack)
            end
            _, mark.enabled = imgui.checkbox(padText("Directional marking and RT follow-up"), mark.enabled)
            _, ig.boostHud = imgui.checkbox("Native boost gauge", ig.boostHud)
            if ig.boostHudError then imgui.text("Boost HUD unavailable. See log.") end
            _, ig.debugText = imgui.checkbox("IG debug text", ig.debugText)
            _, ig.recallEnabled = imgui.checkbox("Kinsect recall (idle only)", ig.recallEnabled)
            if ig.area == "training" then
                _, gain.enabled = imgui.checkbox("Training meter: hit and raw wound gains", gain.enabled)
                _, ig.autoRefill = imgui.checkbox("Practice: refill after recovery", ig.autoRefill)
            end
            imgui.text(ig.status)
            imgui.text(ig.inputSource .. " | " .. ig.last)
            imgui.text(padText("RB+Y+B: boost. Boosted Y+B: red EX57, triple EX56."))
            imgui.text(padText("Mid-action boost during spin or charged slash | RB or L3+R3"))
            imgui.text("Cost 200 per charge | " .. math.floor(ig.gauge) .. " / 600 | AttackPost " .. ig.hits)
            if ig.area == "training" and imgui.button("Refill training gauge") and not ig.mode and not ig.expect then
                ig.gauge = 600
                note("Manual refill")
            end
            imgui.text(
                string.format(
                    "Gauge %.3f | extensions %d/3 | wound source %s",
                    ig.gauge,
                    gain.extensions,
                    gain.key and "ready" or "unavailable"
                )
            )
            if ig.area == "training" then
                imgui.text(meter.label)
                imgui.text("Panel totals include other hits. No scripted damage.")
            end
            imgui.tree_pop()
        end
    end
end
