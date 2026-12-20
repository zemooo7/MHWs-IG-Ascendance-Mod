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

    function ui.updateFeedback()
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

    -- Reuse the existing action-name text. Do not alter HUD visibility, input
    -- graphics, action IDs, equipment, or the training damage history.
    function ui.bindGuides()
        local text = {
            [12374] = {
                "ブースト相殺大車輪",
                "Boosted Offset Spiral",
                "Spirale neutralisante d'ignition",
                "Spirale di reazione accelerata",
                "Boost: Gegenstoß-Spirale",
                "Espiral interceptora ignificada",
                "Сверхпарирующая спираль",
                "Wzmocniona przełamująca spirala",
                "Espiral Inibidora Ignescente",
                "부스트 상쇄대차륜",
                "增威消打大車輪",
                "增幅抵消大车轮",
                "دوران حلزوني مبطِل معزز",
                "Espiral compensada igniciada",
                "กงล้อปัดป้องเสริมพลัง",
            },
            [13536] = {
                "猟虫連斬",
                "Kinsect Slash Combo",
                "Combo Attaque kinsecte",
                "Combo fendente kinsetto",
                "Kinsektenhieb-Combo",
                "Combo de tajo de kinsecto",
                "Комбо с ударом кинсекта",
                "Kombinacja cięć kinsekta",
                "Combo de Corte Kinseto",
                "사냥벌레 연참",
                "獵蟲連斬",
                "猎虫连斩",
                "ضربات متتالية لضربة كينسيكت",
                "Combo de tajo de kinsecto",
                "คอมโบฟันคินเซ็กต์",
            },
            [11141] = {
                "操虫 【エキス採取】",
                "Kinsect: Harvest Extract",
                "Kinsecte : Extraction",
                "Kinsetto: estrazione",
                "Kinsekt: Extraktsammlung",
                "Kinsecto: Extracción",
                "Кинсект: сбор экстракта",
                "Kinsekt: zebranie ekstraktu",
                "Kinseto: Colher Extrato",
                "조충【진액 채취】",
                "操蟲【採集精華】",
                "操虫 【采集精华】",
                "حشرات كينسيكت: استخلاص الحصاد",
                "Kinsecto: Extracción",
                "คินเซ็กต์: เก็บสารสกัด",
            },
            [10456] = {
                "飛円斬り",
                "Tornado Slash",
                "Tornade",
                "Fendente ciclone",
                "Tornadohieb",
                "Tajo remolino",
                "Удар-торнадо",
                "Cięcie tornada",
                "Corte Tornado",
                "비원베기",
                "飛圓斬",
                "飞圆斩",
                "ضربة قاطعة عاصفة",
                "Tajo remolino",
                "ฟันพายุหมุน",
            },
            [15894] = {
                "飛天翔突",
                "Rising Leaping Strike",
                "Saut perçant ascendant",
                "Colpo in salto ascendente",
                "Aufsteigender Sturzschlag",
                "Ataque en salto ascendente",
                "Восходящий удар в прыжке",
                "Atak w górę z wyskoku",
                "Salto Perfurante Ascendente",
                "비천상돌",
                "飛天翔突",
                "飞天翔突",
                "ضربة واثبة لأعلى",
                "Ataque en salto ascendente",
                "ทะยานฟ้าจู่โจม",
            },
            [14422] = {
                "飛天翔突",
                "Rising Leaping Strike",
                "Saut perçant ascendant",
                "Colpo in salto ascendente",
                "Aufsteigender Sturzschlag",
                "Ataque en salto ascendente",
                "Восходящий удар в прыжке",
                "Atak w górę z wyskoku",
                "Salto Perfurante Ascendente",
                "비천상돌",
                "飛天翔突",
                "飞天翔突",
                "ضربة واثبة لأعلى",
                "Ataque en salto ascendente",
                "ทะยานฟ้าจู่โจม",
            },
            [25885] = {
                "操虫 【印当てⅠ】",
                "Kinsect: Mark Target I",
                "Kinsecte : Marquage de cible I",
                "Kinsetto: marchia bersaglio I",
                "Kinsekt: Ziel markieren I",
                "Kinsecto: Marcar objetivo I",
                "Кинсект: отметка цели I",
                "Kinsekt: oznaczenie celu I",
                "Kinseto: Marcar Alvo I",
                "조충【마크 명중Ⅰ】",
                "操蟲【標上印記Ⅰ】",
                "操虫 【虫印标记Ⅰ】",
                "حشرات كينسيكت: تحديد الهدف 1",
                "Kinsecto: Marcar objetivo I",
                "คินเซ็กต์: ชี้เป้า I",
            },
            [30212] = {
                "操虫 【印当てⅡ】",
                "Kinsect: Mark Target II",
                "Kinsecte : Marquage de cible II",
                "Kinsetto: marchia bersaglio II",
                "Kinsekt: Ziel markieren II",
                "Kinsecto: Marcar objetivo II",
                "Кинсект: отметка цели II",
                "Kinsekt: oznaczenie celu II",
                "Kinseto: Marcar Alvo II",
                "조충【마크 명중Ⅱ】",
                "操蟲【標上印記Ⅱ】",
                "操虫 【虫印标记Ⅱ】",
                "حشرات كينسيكت: تحديد الهدف 2",
                "Kinsecto: Marcar objetivo II",
                "คินเซ็กต์: ชี้เป้า II",
            },
            [18386] = {
                "飛円反転斬",
                "Inverted Tornado Slash",
                "Tornade inversée",
                "Fendente ciclone invertito",
                "Invertierter Tornadohieb",
                "Tajo remolino inverso",
                "Обратный удар-торнадо",
                "Odwrócone cięcie tornada",
                "Corte Tornado Invertido",
                "비원반전참",
                "飛圓反旋斬",
                "飞圆反旋斩",
                "ضربة قاطعة عاصفة معكوسة",
                "Tajo remolino invertido",
                "ฟันพายุหมุนหวนกลับ",
            },
            [30312] = {
                "強化急襲斬り",
                "Strong Descending Slash",
                "Attaque descendante puissante",
                "Fendente calante forte",
                "Starker Sinkender Hieb",
                "Tajo descendente fuerte",
                "Мощный нисходящий удар",
                "Silne opadające cięcie",
                "Corte Descendente Forte",
                "강화 급습 베기",
                "強化急襲斬",
                "强化急袭斩",
                "ضربة قاطعة قوية لأسفل",
                "Tajo descendente fuerte",
                "หมุนตัวฟันลงรุนแรง",
            },
            [5083] = {
                "急襲斬り",
                "Descending Slash",
                "Attaque descendante",
                "Fendente calante",
                "Sinkender Hieb",
                "Tajo descendente",
                "Нисходящий удар",
                "Opadające cięcie",
                "Corte Descendente",
                "급습 베기",
                "急襲斬",
                "急袭斩",
                "ضربة قاطعة لأسفل",
                "Tajo descendente",
                "หมุนตัวฟันลง",
            },
            [9764] = {
                "移動連斬",
                "Sidestep Slash Combo",
                "Combo Attaque surprise",
                "Combo taglio laterale",
                "Seitwärtsschritthieb-Combo",
                "Combo de tajo con paso lateral",
                "Комбо ударов с шагом в сторону",
                "Kombinacja cięć z uskokiem",
                "Combo de Corte Avançado Lateral",
                "이동 연참",
                "移動連斬",
                "移动连斩",
                "مزيج ضربة قاطعة مع خطوة جانبية",
                "Combo de tajo con paso lateral",
                "คอมโบฟันหลบฉาก",
            },
        }
        local guideIds = {
            [908] = 12374,
            [910] = 13536,
            [915] = 11141,
            [916] = 11141,
            [920] = 10456,
            [930] = 25885,
            [931] = 30212,
            [932] = 25885,
            [933] = 25885,
            [934] = 25885,
            [956] = 30312,
            [957] = 5083,
            [962] = 9764,
            [971] = 30212,
            [972] = 30212,
        }
        for launch, air in pairs(actions.launches) do
            guideIds[launch], guideIds[air] = 18386, 18386
        end
        local language = assert(sdk.find_type_definition("app.OptionUtil"):get_method("getTextLanguage()"))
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
        local last, original, shown, guideState, previousState
        local function update()
            local panel = hudPanel(59) -- UI020014, action guide
            local parts = panel and panel:get_field("_PlayerActionViewParts")
            local label = parts and parts:get_field("_Name")
            local visible = label and panel:get_IsVisible() and panel:isHudVisible()
            local listed = visible and parts:get_IsVisibleActionName()
            local state = listed and "listed" or visible and "unlisted" or label and "hidden" or panel and "no label" or "missing"
            if guideState ~= state then
                guideState = state
                log.info("[IG25] Action HUD " .. state)
            end
            if not label then
                last, original, shown, previousState = nil, nil, nil, nil
                return
            end
            local id = label:get_address()
            local current = label:get_Message()
            if last ~= id or current ~= shown then
                -- The game has redrawn this field. Never restore over its new text.
                last, original, shown, previousState = nil, nil, nil, nil
            end
            local action
            if visible and ig.ready and ig.enabled and ig.seen and ig.bank == 20 and ig.mode == ig.clip then
                action = guideIds[ig.mode]
                if ig.mode == 923 or ig.mode == 924 or ig.mode == 970 then action = ig.boost > 0 and 14422 or 15894 end
            end
            if action then
                local lang = language:call(nil)
                if lang < 0 or lang >= 15 then return end
                -- Custom clips don't have retail action IDs. Use the game's
                -- unlisted-name animation while the guide itself is visible.
                if not listed then
                    local skill = parts:get_field("_SkillName")
                    local currentState = skill:get_PlayState()
                    if currentState ~= "FOCUS_UNLISTED" then
                        previousState = currentState
                        skill:set_PlayState("FOCUS_UNLISTED")
                    end
                end
                local name = text[action][lang + 1]
                local y = not ig.queued and ig.mode == 908 and actions.route("y")
                local b = not ig.queued and ig.triple and actions.route("b")
                local pair = not ig.queued and actions.route("pair")
                if y and (not pair or ig.frame < pair[2]) then
                    name = name
                        .. (ig.mouseLabels and (lang == 11 and " → 左键 " or " → LMB ") or " → Y ")
                        .. text[guideIds[y[4]]][lang + 1]
                elseif b and (b[4] == "finish" or b[4] == "markB") then
                    name = name
                        .. (ig.mouseLabels and (lang == 11 and " → 右键 " or " → RMB ") or " → B ")
                        .. text[18386][lang + 1]
                elseif pair then
                    local target = pair[4]
                    local nextName = target == "rise" and (ig.boost > 0 and 14422 or 15894) or guideIds[target]
                    if nextName then
                        name = name
                            .. (ig.mouseLabels and (lang == 11 and " → 左键+右键 " or " → LMB+RMB ") or " → Y+B ")
                            .. text[nextName][lang + 1]
                    end
                end
                if current ~= name then
                    if not last then
                        last, original = id, current
                    end
                    label:set_Message(name)
                    shown = name
                    if ig.run and not ig.run.guideShown then
                        ig.run.guideShown = true
                        note(("Action guide %d clip=%d lang=%d"):format(action, ig.mode, lang))
                    end
                end
            elseif last then
                label:set_Message(original)
                if previousState and not listed then
                    local skill = parts:get_field("_SkillName")
                    if skill:get_PlayState() == "FOCUS_UNLISTED" then skill:set_PlayState(previousState) end
                end
                last, original, shown, previousState = nil, nil, nil, nil
            end
        end
        -- Keep a UI binding failure isolated from the weapon controller.
        local running = true
        function ui.updateGuide()
            if running and (last or (ig.ready and ig.enabled and ig.mode)) then
                local ok, err = pcall(update)
                if not ok then
                    running = false
                    log.info("[IG25] Native action-name binding disabled: " .. tostring(err))
                end
            end
        end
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
            local keyIcons = assert(sdk.find_type_definition("app.GUIIconMkb.ICON"))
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
                    local t = { slot = slot, texture = child(icon, "tex_key00"), pad = padIcons:get_field(label):get_data(nil) }
                    if i == 1 then
                        t.keyboard = keyIcons:get_field(key):get_data(nil)
                    else
                        t.plus = child(keys, i == 2 and "PNL_ref_Key_S_add" or "PNL_ref_Key_S_add1")
                        local symbols = child(t.plus, "PNL_Icon00")
                        show(child(symbols, "tex_plus"), true)
                        show(child(symbols, "txt_or"), false)
                        show(child(symbols, "tex_twoway"), false)
                    end
                    slots[i] = t
                end
                return function(controller, seq)
                    for i, t in ipairs(slots) do
                        show(t.slot, controller or i == 1)
                        if t.plus then show(t.plus, controller) end
                        if controller or i == 1 then
                            t.texture:set_UVSequenceNo(seq)
                            t.texture:set_UVPatternNo(controller and t.pad or t.keyboard)
                        end
                    end
                end
            end
            local activate = row(0, 0, { "L3", "R3" }, "KB_G")
            local attack = row(1, 2, { "R1", "R_UP", "R_RIGHT" }, "KB_Z")
            local sequence, lastDevice, on, action
            return function(expanded)
                local manager = assert(sdk.get_managed_singleton("app.GUIManager"))
                local input = manager:get_LastInputDeviceIgnoreMouseMove()
                local controller = input == pad
                local available = ig.ready and expanded and (controller or input == keyboard or input == mouse)
                if available then
                    local seq = manager:convertFuncToIconUVSequence(input)
                    if seq ~= sequence or input ~= lastDevice then
                        activate(controller, seq)
                        attack(controller, seq)
                        sequence, lastDevice = seq, input
                    end
                end
                local sticks = available and ig.stickGuide()
                local wheel = available and not itemBar and actions.route("boost") ~= nil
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
            ui.updateGuide()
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
                prompt = prompt
                    :gsub("RB%+Y%+B", "Z")
                    :gsub("Y%+B", "LMB+RMB")
                    :gsub("RT%+Y", "R+LMB")
                    :gsub("%f[%w]RT%f[%W]", "R")
                    :gsub("RB boost", "Shift / G boost")
                    :gsub("%f[%w]Y%f[%W]", "LMB")
                    :gsub("%f[%w]B%f[%W]", "RMB")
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
            if ig.keyError then
                imgui.text("Keyboard/mouse disabled. See log.")
            else
                imgui.text("Z: boost action   G: activate boost   R: mark   LMB+RMB / Mouse 5: dual attack")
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
            _, mark.enabled = imgui.checkbox("Directional marking and RT follow-up", mark.enabled)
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
            imgui.text("RB+Y+B: boost. Boosted Y+B: red EX57, triple EX56.")
            imgui.text("Mid-action boost during spin or charged slash | RB or L3+R3")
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
