-- Motion windows, follow-up selection and grounded / aerial transitions.
return function(ig)
    local actions, combat, ui = ig.actions, ig.combat, ig.ui
    local AT, mask, meter = ig.actionType, ig.mask, ig.meter
    local feedback, mark, pierce, cost = ig.feedback, ig.mark, ig.pierce, ig.cost
    local note, single, guarded = ig.note, ig.single, ig.guarded

    -- Move windows and motion transitions
    local function idle()
        return ig.category == 1
            and (
                ig.actionIndex == 14
                or ig.actionIndex == 15
                or ig.actionIndex == 16
                or (ig.actionIndex >= 152 and ig.actionIndex <= 154)
            )
    end

    function actions.drawing()
        return ig.category == 1 and (ig.actionIndex == 0 or ig.actionIndex == 2) and (ig.clip == 0 or ig.clip == 1)
    end

    function actions.sheathed()
        return ig.category == 0
            and (ig.bank == 0 or ig.bank == 1 or ig.bank == 200 or ig.bank == 201)
            and (
                ig.actionIndex == 1
                or ig.actionIndex == 8
                or ig.actionIndex == 9
                or ig.actionIndex == 11
                or ig.actionIndex == 12
            )
    end
    -- Per action and clip. Generated from observed pairs and matched pre/open/end tracks.
    local commonBoost = {
        [10002] = { 0, 0, 15, 908 }, -- 1/10, 1/11 use the common sheathe cancel
        [11003] = { 0, 0, 15, 908 },
        [19060] = { 10, 45, 65, 908 }, -- 1/19 and 1/20 share 20/60
        [20060] = { 10, 45, 65, 908 },
        [21063] = { 15, 50, 95, 908 },
        [22062] = { 10, 38, 46, 908 },
        [23061] = { 10, 38, 48, 908 },
    }
    local boostWindows = {
        [36183] = { 0, 15, 30, 908 }, -- P47 both 2/36 and 2/67, same landing motion
        [252] = { 31, 65, 93, 908 }, -- 2/0 @ 20/252
        [1250] = { 25, 40, 75, 908 }, -- 2/1 @ 20/250
        [2259] = { 40, 88, 133, 908 }, -- 2/2 @ 20/259
        [3256] = { 40, 62, 110, 908 }, -- 2/3 @ 20/256
        [4258] = { 39, 71, 140, 908 }, -- 2/4 @ 20/258
        [4262] = { 20, 65, 95, 908 }, -- 2/4 @ 20/262
        [5263] = { 29, 76, 103, 908 }, -- 2/5 @ 20/263
        [6262] = { 20, 65, 95, 908 }, -- 2/6 @ 20/262
        [7264] = { 60, 103, 120, 908 }, -- 2/7 @ 20/264
        [8251] = { 40, 61, 107, 908 }, -- 2/8 @ 20/251
        [10257] = { 45, 68, 115, 908 }, -- 2/10 @ 20/257
        [11260] = { 49, 93, 155, 908 }, -- 2/11 @ 20/260
        [15270] = { 40, 67, 75, 908 }, -- 2/15 @ 20/270
        [17270] = { 40, 67, 75, 908 }, -- 2/17 @ 20/270
        [17271] = { 26, 59, 70, 908 },
        [17272] = { 26, 59, 63, 908 },
        [17273] = { 30, 71, 79, 908 }, -- 2/17 @ 20/273
        [19250] = { 25, 40, 75, 908 },
        [19261] = { 30, 62, 95, 908 }, -- 2/19 @ 20/261
        [19275] = { 29, 65, 80, 908 }, -- 2/19 @ 20/275
        [19276] = { 30, 64, 93, 908 },
        [19278] = { 15, 47, 57, 908, markGate = true },
        [19277] = { 25, 55, 75, 908 }, -- 2/19 @ 20/277
        [21268] = { 99, 130, 260, 908 }, -- 2/21 @ 20/268
        [22267] = { 128, 160, 286, 908 }, -- 2/22 @ 20/267
        [23460] = { 110, 140, 156, 908 }, -- 2/23 @ 20/460
        [24461] = { 50, 92, 130, 908 }, -- 2/24 @ 20/461
        [27462] = { 10, 30, 95, 908, transition = true }, -- cAimAttackHitToRun uses PreAll / All
        [31254] = { 42, 63, 97, 908 }, -- 2/31 @ 20/254
        [37199] = { 1, 10, 100, 908 }, -- 2/37 @ 20/199
        [37200] = { 0, 10, 124, 908 },
        [37201] = { 0, 10, 116, 908 },
        [46359] = { 40, 61, 107, 908 }, -- 2/46 @ 20/359
        [49360] = { 49, 93, 155, 908 }, -- 2/49 @ 20/360
        [51352] = { 50, 90, 161, 908 }, -- 2/51 @ 20/352
        [52358] = { 70, 108, 172, 908 }, -- 2/52 @ 20/358
        [9255] = { 35, 77, 101, 908 }, -- 2/9 @ 20/255
        [14183] = { 0, 15, 30, 908 }, -- 2/14 @ 20/183
        [16270] = { 40, 67, 75, 908 }, -- 2/16 @ 20/270
        [43359] = { 40, 61, 107, 908 }, -- 2/43 @ 20/359
        [46183] = { 0, 15, 30, 908 }, -- 2/46 @ 20/183
        [46354] = { 30, 64, 150, 908 }, -- 2/46 @ 20/354
        [54243] = { 50, 70, 140, 908 }, -- 2/54 @ 20/243
        [55064] = { 0, 20, 61, 908, transition = true }, -- cDodgeToMove
        [56065] = { 0, 30, 69, 908, transition = true }, -- cDodgeTurn180ToMove
    }
    -- 2/17 and 2/18 share cBatonMoveAttack. Its neutral clip matches 2/0.
    -- 2/19 and 2/20 share cBatonMoveAttack2.
    -- Only share the window lookup. Buffered input stays bound to the real ID.
    local function weaponWindowKey()
        -- Both marks share the same cancel tracks and the same Beta command branch.
        if ig.actionIndex == 33 and ig.clip == 357 then return 31254 end
        if ig.actionIndex == 17 or ig.actionIndex == 18 then return ig.clip == 252 and 252 or 17000 + ig.clip end
        return (ig.actionIndex == 20 and 19 or ig.actionIndex) * 1000 + ig.clip
    end

    local function boostWindow()
        if ig.bank ~= 20 then return end
        if ig.category == 1 then return commonBoost[ig.actionIndex * 1000 + ig.clip] end
        if ig.category == 2 then return boostWindows[weaponWindowKey()] end
    end
    -- Keep disjoint windows separate, e.g. 20/264 has a closed gap before F72.
    -- Slots in the retail ActionToCancelIndexTable_Wp10, not bit numbers.
    local Y, B, UPPER, FINAL, MARK, ORDER = 0, 11, 12, 20, 26, 39
    local dodgePairs = {
        [19060] = { { 45, 60, 65, 956 } },
        [20060] = { { 45, 60, 65, 956 } },
        [21063] = { { 43, 80, 95, 956 } },
        [22062] = { { 10, 46, 48, 956 } },
        [23061] = { { 10, 46, 48, 956 } },
    }
    local pairWindows = {
        [36183] = { { 0, 15, 30, 956 } }, -- P11 on self-jump landing only
        [252] = { { 30, 63, 93, 956 } }, -- P11 2/0 @ 20/252
        [1250] = { { 18, 50, 75, 956 } }, -- P11 2/1 @ 20/250
        [2259] = { { 19, 66, 133, 956 } }, -- P11 2/2 @ 20/259
        [3256] = { { 40, 80, 110, 956 } }, -- P11 2/3 @ 20/256
        [4258] = { { 49, 76, 140, 956 } }, -- P11 2/4 @ 20/258
        [4262] = { { 20, 57, 95, 956 } }, -- P11 2/4 @ 20/262
        [5263] = { { 29, 69, 103, 956 } }, -- P11 2/5 @ 20/263
        [6262] = { { 20, 57, 95, 956 } }, -- P11 2/6 @ 20/262
        [7264] = { { 32, 62, 68, 956 }, { 72, 93, 120, 956 } }, -- P11 2/7 @ 20/264
        [8251] = { { 30, 66, 107, 956 } }, -- P11 2/8 @ 20/251
        [10257] = { { 45, 80, 115, 956 } }, -- P11 2/10 @ 20/257
        [11260] = { { 50, 88, 155, 956 } }, -- P11 2/11 @ 20/260
        [15270] = { { 35, 57, 75, 956 } }, -- P11 2/15 @ 20/270
        [17270] = { { 35, 57, 75, 956 } }, -- P11 2/17 @ 20/270
        [17271] = { { 15, 48, 70, 956 } },
        [17272] = { { 20, 45, 63, 956 } },
        [17273] = { { 30, 69, 79, 956 } }, -- P11 2/17 @ 20/273
        [19250] = { { 18, 50, 75, 956 } },
        [19261] = { { 29, 57, 95, 956 } }, -- P11 2/19 @ 20/261
        [19275] = { { 29, 57, 80, 956 } }, -- P11 2/19 @ 20/275
        [19276] = { { 30, 54, 93, 956 } },
        [19277] = { { 25, 33, 35, 956 }, { 38, 53, 75, 956 } }, -- P11 2/19 @ 20/277
        [19278] = { { 15, 37, 47, 956 } },
        [23460] = { { 110, 140, 156, 956 } }, -- P11 2/23 @ 20/460
        [24461] = { { 50, 92, 130, 956 } }, -- P11 2/24 @ 20/461
        [31254] = { { 42, 70, 97, 956 } }, -- P11 2/31 @ 20/254
        [37199] = { { 0, 10, 100, 956 } }, -- P11 2/37 @ 20/199
        [37200] = { { 0, 10, 124, 956 } },
        [37201] = { { 0, 10, 116, 956 } },
        [46359] = { { 30, 66, 107, 956 } }, -- P11 2/46 @ 20/359
        [49360] = { { 50, 88, 155, 956 } }, -- P11 2/49 @ 20/360
    }

    local function pairSource()
        if ig.bank ~= 20 then return end
        if ig.category == 1 then return dodgePairs[ig.actionIndex * 1000 + ig.clip] end
        if ig.category == 2 then return pairWindows[weaponWindowKey()] end
    end

    local function holdSource()
        return ig.category == 2
            and ig.bank == 20
            and (
                (ig.actionIndex == 21 and ig.clip == 268)
                or (ig.actionIndex == 22 and ig.clip == 267)
                or (ig.actionIndex == 51 and ig.clip == 352)
                or (ig.actionIndex == 52 and ig.clip == 358)
            )
    end

    local function routeSource() return boostWindow() or pairSource() or holdSource() end

    function actions.isHost()
        return ig.category == 2 and (ig.mode and ig.actionIndex == ig.hostIndex or not ig.mode and ig.actionIndex == 0)
    end

    function actions.isHold(n) return n == 956 or n == 957 end

    local function nativeHold()
        if ig.category ~= 2 or ig.bank ~= 20 or ig.frame < 0 or ig.frame >= 8 then return end
        if ig.actionIndex == 22 and ig.clip == 267 then return 956 end
        if ig.actionIndex == 21 and ig.clip == 268 then return 957 end
    end

    local function lostOpening()
        return ig.frame >= 0
            and ig.frame < 12
            and (
                (ig.category == 1 and ((ig.actionIndex == 10 and ig.clip == 2) or (ig.actionIndex == 11 and ig.clip == 3)))
                or (ig.category == 2 and ig.actionIndex == 23 and ig.clip == 460)
            )
    end

    local function openingTarget(n) return n == 908 or actions.isHold(n) end
    -- The source action ID describes behaviour only. Never send an Ascendance ID to retail.
    ig.holds = {
        [956] = {
            host = 22,
            intro = 267,
            trigger = 80,
            handoff = 82,
            next = 70,
            order = { 112, 144, 271, "pierce", slot = ORDER },
            action = "cHoldAttackSuper",
            direct = 2,
        },
        [957] = {
            host = 21,
            intro = 268,
            trigger = 75,
            handoff = 75,
            next = 69,
            order = { 85, 116, 243, "pierce", slot = ORDER },
            action = "cHoldAttack",
            direct = 1,
        },
    }
    -- P11 checks CHARGE independently of the red-extract Y+B branch.
    ig.chargeOpen = {
        [908] = 41,
        [910] = 93,
        [915] = 88,
        [916] = 88,
        [920] = 111,
        [930] = 63,
        [931] = 80,
        [932] = 74,
        [933] = 74,
        [934] = 74,
        [962] = 47,
    }
    -- Ground A stays native. Only _PreDodge may displace a pending B.
    ig.preDodge = {
        [908] = 41,
        [910] = 67,
        [915] = 32,
        [916] = 32,
        [920] = 66,
        [930] = 35,
        [931] = 50,
        [932] = 46,
        [933] = 46,
        [934] = 46,
        [956] = 112,
        [957] = 85,
        [962] = 37,
    }
    ig.parryNames = { [0] = "NONE", "WAIT", "HIT", "SUCCESS", "RECOIL" }
    -- P18 uses the game's AIM command, not a physical LT requirement for boost.
    -- Read sustained aim from the active hunter, including toggle aim.
    function actions.aiming() return ig.hunter:get_HunterContext():get_IsAim() == true end
    function actions.canUpper(edge) return edge.upper and ig.triple and actions.aiming() end
    local cancelType = assert(sdk.find_type_definition("app.motion_track.Wp10Cancel"))
    local cancelRoutes = assert(cancelType:get_field("ActionToCancelIndexTable_Wp10"))
    ig.chargeCancel = assert(cancelType:get_field("CancelIndex_Charge"))

    -- cWp10MoveSlashDirJudge uses the command result at execution, not the
    -- starting stick vector. Retail judgeDir2Attack switches reference in aim.
    ig.dir2 = assert(sdk.find_type_definition("app.HunterUtil"):get_method("judgeDir2Attack"))

    local function slashDirection()
        local ctx = ig.hunter:get_HunterContext()
        local cmd = ctx:get_CommandResult()
        if not cmd:get_IsEnableLStick() then return 3 end
        local dir = ig.dir2:call(
            nil,
            ig.hunter,
            ctx:get_IsAim(),
            cmd:get_ActionInputWorldDir(),
            ig.hunter:get_SightController():get_CameraLookAtDir(),
            135.0
        )
        if dir == 0 or dir == 1 then return dir + 1 end
    end

    function actions.detect(handler)
        if not handler or handler:get_Hunter() ~= ig.hunter then return false end
        local n = handler:get_ParryState()
        return type(n) == "number" and ig.parryNames[n] ~= nil
    end
    -- MotionConnect rows: start, blend frames, mode, curve [, source, inclusive expiry].
    -- 520/<ex> is 20/<900+ex> here. The first row is the target's declared default.
    ig.connect = {
        [908] = { { 0, 10, 1, 0 }, { 0, 15, 2, 1, 915, -1 } },
        [910] = { { 0, 10, 1, 0 }, { 0, 7, 2, 1, 908, 64 }, { 3, 15, 2, 1, 908, -1 } },
        [915] = { { 0, 10, 1, 0 }, { 10, 10, 1, 0, 908, 80 }, { 0, 10, 1, 0, 908, -1 } },
        [916] = { { 0, 10, 1, 0 } },
        [920] = {
            { 0, 10, 1, 0 },
            { 16, 6, 2, 0, 316, -1 },
            { 22, 10, 2, 0, 317, -1 },
            { 70, 5, 1, 0, 349, -1 },
            { 12, 10, 1, 0, 908, 80 },
            { 0, 10, 1, 0, 908, -1 },
            { 5, 10, 5, 0, 956, -1 },
            { 5, 10, 5, 0, 957, -1 },
        },
        [923] = { { 0, 10, 1, 0 }, { 10, 12, 2, 1, 956, -1 }, { 10, 12, 2, 1, 957, -1 }, { 42, 0, 1, 0, 970, -1 } },
        [924] = { { 0, 0, 1, 0 } },
        [930] = { { 0, 10, 1, 0 } },
        [931] = { { 0, 10, 1, 0 }, { 15, 5, 1, 0, 971, -1 }, { 15, 5, 1, 0, 972, -1 } },
        [932] = { { 0, 10, 1, 0 } },
        [933] = { { 0, 10, 1, 0 } },
        [934] = { { 0, 10, 1, 0 } },
        [940] = { { 0, 10, 1, 0 } },
        [941] = { { 0, 10, 1, 0 } },
        [943] = { { 0, 10, 1, 0 } },
        [944] = { { 0, 0, 1, 0 } },
        [946] = { { 0, 10, 1, 0 } },
        [947] = { { 0, 0, 1, 0 } },
        [949] = { { 0, 5, 1, 0 } },
        [950] = { { 0, 0, 1, 0 } },
        [951] = { { 0, 10, 1, 0 } },
        [952] = { { 0, 10, 1, 0 } },
        [953] = { { 0, 0, 1, 0 } },
        [954] = { { 0, 10, 1, 0 } },
        [956] = { { 0, 10, 1, 0 }, { 11, 9, 2, 2, 267, -1 } },
        [957] = { { 0, 10, 1, 0 }, { 11, 9, 2, 2, 268, -1 } },
        [970] = { { 5, 10, 1, 0 } },
        [971] = { { 0, 6, 2, 1 }, { 6, 6, 2, 1, 956, -1 }, { 6, 6, 2, 1, 957, -1 } },
        [972] = { { 0, 10, 1, 0 }, { 0, 3, 1, 0, 252, -1 } },
    }

    local function blend(n, source, at)
        local rows = ig.connect[n]
        for i = 2, #rows do
            local r = rows[i]
            if source == r[5] and (r[6] < 0 or at <= r[6]) then return r end
        end
        return rows[1]
    end

    function actions.isPierce(n) return n == 915 or n == 916 end
    actions.launches = { [940] = 941, [943] = 944, [946] = 947, [949] = 950, [952] = 953 }
    -- A callback can fire after changeMotion and before on_frame observes the new clip.
    -- Attribute it to the live animation without consuming the first input/physics tick.
    function actions.liveFrame()
        if not ig.run or ig.layerRef:get_MotionBankID() ~= 20 or ig.layerRef:get_MotionID() ~= ig.mode then return end
        local f = ig.layerRef:get_Frame()
        if f >= 0 and f < 1000 then return f end
    end
    -- Only the windup (2/64) requests boost retention. Both builds consume
    -- _ShootTrg and check stamina before requesting the next phase.
    function actions.keepsPierce() return actions.isPierce(ig.mode) and ig.run.part == 64 and actions.liveFrame() ~= nil end
    -- P11 uses red extract for Y+B with fewer than three extracts.
    local function holdChoice(charged, kept)
        if not charged and not ig.red then return end
        if ig.boost <= 0 and not kept and ig.mode ~= 920 and not actions.keepsPierce() then return end
        return ig.triple and 956 or 957
    end

    -- EX62 and 278 share the host marking gate, not the second-mark timing.
    local function markGateOpen()
        return ig.hunter:checkCancelMotion(cancelRoutes:get_data(nil):get_element(MARK), false)
    end

    -- Return (can retain, can execute). Track bytes are cleared when the engine
    -- transfers them to its cancel flags. A terminal true key can outlive the
    -- segment, so always expire at its boundary, even on a skipped update.
    function actions.windowOpen(w, at, upper, buffered)
        if at < 0 or at >= w[3] then return false, false end
        local slot = upper and w.upper or w.slot
        if slot or w.charge then
            local index
            if w.charge then
                if at < w[1] then return false, false end
                index = ig.chargeCancel:get_data(nil)
            else
                index = cancelRoutes:get_data(nil):get_element(slot)
            end
            local open = ig.hunter:checkCancelMotion(index, false)
            -- Where no pre-charge track exists, the charge latch owns the release.
            if w.charge and not w.preCharge then return true, open end
            return open or ig.hunter:checkPreCancelMotion(index), open
        end
        -- Ascendance-only routes have no equivalent retail cancel slot.
        if at < w[1] then return false, false end
        if at < w[2] then return true, false end
        local open = not w.markGate or markGateOpen()
        -- On the 962 -> 261 link the host gate can close before the handoff.
        -- It blocks a new command, but does not discard one already buffered.
        return open or buffered == true, open
    end

    local function candidate(edge)
        local keep, ready = actions.windowOpen(edge, ig.frame, actions.canUpper(edge))
        if keep then return edge, ready end
    end

    -- Charge, facing and root motion

    -- Retail 2/21 and 2/22 disable their inherited charge update. The source
    -- enables it on the next action update after the one-shot HunterBasic marker.
    -- Read the field only. get_ActionTrg1 would consume the game's event.
    local function updateHoldCharge(args, spec)
        local action = sdk.to_managed_object(args[2])
        if
            action:get_Chara() ~= ig.hunter
            or action:get_field("_EnableCharge") ~= false
            or ig.hunter:get_WeaponHandling() ~= ig.weapon
        then
            return
        end
        local at = actions.liveFrame()
        if not at then return end
        local run = ig.run
        local direct = 0
        if ig.mode ~= 923 and ig.mode ~= 924 then
            if not run.chargeMarker then
                if at < spec.trigger then return end
                local track = ig.hunter:get_field("_HunterMotionSupporter"):get_field("_BaseBasicMotionSeq")
                if track:get_field("_ActionTrg1") == true then
                    run.chargeMarker = true
                    ui.feedbackLog("charge_marker", at)
                end
                return
            end
            direct = spec.direct
        end
        -- Retail owns button state, elapsed time and level changes. It has no
        -- separate IsHoldAddAttackCharge parameter. Do not simulate that flag.
        ig.weapon:updateCharge(direct)
        local lv = ig.weapon:get_ChargeLv()
        if lv ~= run.lastCharge then
            ui.feedbackLog("charge_update direct=" .. direct .. " level=" .. lv, at)
            run.lastCharge = lv
        end
    end

    local function hookCharge(n, spec)
        local method = assert(sdk.find_type_definition("app.Wp10Action." .. spec.action):get_method("doUpdate"))
        assert(method:get_name() == "doUpdate" and not method:is_static() and #method:get_param_types() == 0)
        sdk.hook(method, function(args)
            if
                not ig.ready
                or not ig.enabled
                or not ig.capable
                or spec.chargeError
                or not ig.run
                or ig.hostIndex ~= spec.host
                or (ig.mode ~= n and ig.mode ~= 923 and ig.mode ~= 924)
            then
                return
            end
            local ok, err = pcall(updateHoldCharge, args, spec)
            if not ok then
                spec.chargeError = true
                note("Charge update unavailable " .. spec.action .. " " .. tostring(err))
            end
        end, function(ret) return ret end)
    end
    -- The retail hosts already call updateCharge. Match 2/68 and 2/61 on
    -- that call without advancing charge twice or editing the shared action.
    local function directCharge(args)
        if not ig.ready or not ig.enabled then return end
        local air = ig.evadeBonus and ig.hunter:get_StandState() == 1 and not ig.hunter:checkHunterContinueFlag(92)
        local neutral = ig.mode == 910 and ig.hostIndex == 0
        if
            not air
            and not neutral
            and not (mark.enabled and ig.hostIndex == 31 and (ig.mode == 931 or ig.mode == 971 or ig.mode == 972))
        then
            return
        end
        if
            sdk.to_managed_object(args[2]) ~= ig.weapon
            or ig.hunter:get_WeaponHandling() ~= ig.weapon
            or ig.weapon:get_Hunter() ~= ig.hunter
        then
            return
        end
        -- Retail checks red extract itself, but only counts actual vaults.
        -- A successful air dodge also grants level 2, even on updateCharge(0).
        if air then
            args[3] = sdk.to_ptr(2)
            return
        end
        if (sdk.to_int64(args[3]) & 0xffffffff) ~= 1 then return end
        local ctrl = ig.hunter:get_BaseActionController()
        local id = ctrl and ctrl:get_CurrentActionID()
        if
            not id
            or sdk.get_native_field(id, AT, "_Category") ~= 2
            or sdk.get_native_field(id, AT, "_Index") ~= ig.hostIndex
        then
            return
        end
        local action = ctrl:get_CurrentAction()
        if not action or action:get_Chara() ~= ig.hunter or action:get_field("_EnableCharge") ~= true then return end
        -- MotionConnect advances before the first charge callback of EX31.
        if (ig.mode == 971 or ig.mode == 972) and ig.readSource(ig.layerRef) then actions.adoptMark(ig.layerRef) end
        local at = actions.liveFrame()
        if not at then return end
        args[3] = sdk.to_ptr(2)
        if not ig.run.directCharge then
            ig.run.directCharge = true
            ui.feedbackLog(neutral and "neutral_charge direct=2" or "mark_charge direct=2", at)
        end
    end

    function actions.bindCharge()
        for n, spec in pairs(ig.holds) do
            local ok, err = pcall(hookCharge, n, spec)
            if not ok then note("Charge hook unavailable " .. spec.action .. " " .. tostring(err)) end
        end
        do
            local ok, err = pcall(function()
                local fn = assert(sdk.find_type_definition("app.cHunterWp10Handling"):get_method("updateCharge(System.Int32)"))
                local p = fn:get_param_types()
                assert(not fn:is_static() and #p == 1 and p[1]:get_full_name() == "System.Int32")
                sdk.hook(fn, directCharge, function(ret) return ret end)
            end)
            if not ok then note("Direct charge hook unavailable " .. tostring(err)) end
        end
    end
    -- Same distance convention as IG-Runs19. The first raw delta belongs to the
    -- previous sample. Measure movement, never author a world-space teleport.
    local function travel(obj)
        local transform = obj:get_Transform()
        local pos, axis = transform:get_Position(), transform:get_AxisZ()
        local t = ig.run.travel
        if ig.run.launched and ((ig.prior < 5 and ig.frame >= 5) or (ig.prior < 25 and ig.frame >= 25)) then
            local cmd = ig.hunter:get_HunterContext():get_CommandResult()
            local stick = "neutral"
            if cmd:get_IsEnableInputWorldDir() then
                local dir = cmd:get_ActionInputWorldDir()
                stick = ("%.3f,%.3f"):format(dir.x, dir.z)
            end
            note(
                ("Air control run=%d F%.2f aim=%s stick=%s axis=%.3f,%.3f"):format(
                    ig.run.id,
                    ig.frame,
                    tostring(actions.aiming()),
                    stick,
                    axis.x,
                    axis.z
                )
            )
            note(
                ("Travel run=%d ex=%d F%.2f offset=%.4f,%.4f,%.4f"):format(
                    ig.run.id,
                    ig.mode - 900,
                    ig.frame,
                    pos.x - ig.run.startX,
                    pos.y - ig.run.originY,
                    pos.z - ig.run.startZ
                )
            )
        end
        if not t then
            ig.run.travel = {
                first = ig.frame,
                n = 1,
                x = pos.x,
                y = pos.y,
                z = pos.z,
                fx = axis.x,
                fz = axis.z,
                raw = 0,
                world = 0,
                flat = 0,
                rise = 0,
                peak = 0,
                yaw = 0,
            }
            return
        end
        local raw = ig.hunter:get_PrevRawMotionRootDelta()
        local dx, dy, dz = pos.x - t.x, pos.y - t.y, pos.z - t.z
        t.raw = t.raw + math.sqrt(raw.x ^ 2 + raw.y ^ 2 + raw.z ^ 2)
        t.world = t.world + math.sqrt(dx ^ 2 + dy ^ 2 + dz ^ 2)
        t.flat = t.flat + math.sqrt(dx ^ 2 + dz ^ 2)
        t.rise = t.rise + dy
        t.peak = math.max(t.rise, t.peak)
        t.yaw = t.yaw + math.deg(math.atan(t.fz * axis.x - t.fx * axis.z, t.fx * axis.x + t.fz * axis.z))
        t.x, t.y, t.z, t.fx, t.fz = pos.x, pos.y, pos.z, axis.x, axis.z
        t.n = t.n + 1
    end

    -- Action requests and handoffs
    function actions.changeMotion(layer, n, r)
        local fade = ig.smooth and r[2] or 0
        return layer:call(
            "changeMotion(System.UInt32, System.UInt32, System.Single, System.Single, via.motion.InterpolationMode, via.motion.InterpolationCurve)",
            20,
            n,
            r[1] + 0.0,
            fade + 0.0,
            r[3],
            r[4]
        ) ~= false,
            fade
    end

    function actions.stop(layer, reason)
        -- Let the native action controller handle release and interruptions.
        ig.reset()
        note(reason)
    end
    -- The borrowed action still has the previous move's start direction.
    -- Snapshot world input once on entry to 2/66 and let retail rotate the actor.
    local function startRiseTurn()
        local arg = ig.hunter:get_HunterContext():get_ActionArg()
        if not arg:get_IsEnableInputWorldDir() then return end
        local dir = arg:get_ActionInputWorldDir()
        local action = ig.hunter:get_BaseActionController():get_CurrentAction()
        assert(action:get_Chara() == ig.hunter, "unexpected rise owner")
        action:startAngleYRotToTarget(dir, 0.4, 0, 8)
        note(string.format("Rise turn run=%d ex=%d x=%.4f z=%.4f", meter.id, ig.mode - 900, dir.x, dir.z))
    end
    -- 2/66 snapshots ChargeAttackLv once. Further charge updates belong to
    -- the next action. Only its temporary hit parameter needs the extra rate.
    local function riseLevel()
        local t = ig.weapon:get_ChargeTimer()
        if t >= 1.2 then return 2 end
        if t >= 0.8 then return 1 end
        return ig.weapon:get_field("ChargeAttackLv") > 0 and 2 or 1
    end

    function actions.play(layer, n, entryEdge, guideCharge)
        -- A requested native intro can occupy a frame between the two EX clips.
        -- A borrowed intro alone is not evidence that we branched from that clip.
        local source, at = ig.mode, ig.frame
        if entryEdge then
            source, at = entryEdge.src, entryEdge.f
        elseif ig.expect then
            source, at = ig.expect.srcMid, ig.expect.srcFrame
        elseif ig.spinIntro and n == 920 then
            source, at = ig.spinIntro.clip, ig.spinIntro.frame
        elseif ig.mode and ig.clip ~= ig.mode then
            at = ig.run.last
        end
        local secondMark = n == 931 and source ~= 971 and source ~= 972
        local newHost = ig.expect ~= nil or entryEdge ~= nil
        -- Resolve from the live landing or the exact source saved before RT entered 254.
        local linked, connect, destination
        local landing = n == 923 and not ig.mode and (ig.clip == 352 or ig.clip == 358)
        local continuing = (n == 931 and (source == 971 or source == 972))
            or (n == 923 and source == 970)
            or (n == 920 and ig.clip == 920 and ig.spinIntro and ig.spinIntro.clip ~= nil)
        if secondMark or landing then
            if not ig.mode and not entryEdge and not ig.expect then source = ig.clip end
            local support = ig.hunter:get_field("_HunterMotionSupporter")
            destination = 20 * 4096 + n
            local link = support:findMotionConnectLinkElement(destination, 20 * 4096 + source, at + 0.0)
            if link then
                local list = link:get_field("_LinkMotionList")
                if list:get_Count() > 0 then
                    n = list:get_Item(0):get_field("_MotionID")
                    assert((landing and n == 970) or (secondMark and (n == 971 or n == 972)), "Unexpected IG link")
                    linked, connect = link, support:get__MotionConnectSupporter()
                end
            end
            assert(not landing or linked, "Missing EX23 landing link in IGGallery.pak")
        end
        local r = blend(n, source, at)
        if entryEdge and entryEdge.start then r = { entryEdge.start, r[2], r[3], r[4] } end
        local wait, level, result
        local guideBoost = ig.boost > 0
        if (ig.mode == 970 and n == 923) or (ig.mode == 923 and n == 924) then
            wait, level, result = ig.run.wait, ig.run.riseLevel, ig.run.riseResult
            guideCharge, guideBoost = ig.run.guideCharge, ig.run.guideBoost
        elseif ig.riseRates and (n == 970 or n == 923) then
            local read, value = pcall(riseLevel)
            if read then
                level = value
            else
                ig.riseRates = false
                note("Rise charge unavailable " .. tostring(value))
            end
        end
        ig.settingClip, ig.settingLevel = n, level
        local ok, fade = true, r[2]
        if linked then
            connect:startLinkedMotion(destination, 0, linked)
            note(("Native EX%d link source=%d F%.3f lead=%d"):format(destination % 4096 - 900, source, at, n))
        elseif not continuing then
            ok, fade = actions.changeMotion(layer, n, r)
        end
        ig.settingClip, ig.settingLevel = nil, nil
        if not ok then
            actions.stop(layer, "Motion refused " .. n)
            return
        end
        ig.reset()
        ig.mode = n
        ig.hostIndex = ig.actionIndex
        meter.id = meter.id + 1
        local hold = ig.holds[n]
        local part = hold and hold.host or (actions.isPierce(n) and pierce.entryHook and 64 or 0)
        ig.run = {
            id = meter.id,
            part = part,
            hitKeys = {},
            gainKeys = {},
            last = r[1],
            start = r[1],
            emptySpin = source == 920 and hold and ig.boost <= 0,
            contacts = 0,
            parry = 0,
            triggered = false,
            parryFresh = false,
            wait = wait,
            riseLevel = level,
            riseResult = result,
            guideCharge = guideCharge,
            guideBoost = guideBoost,
        }
        if ig.capable then
            local read, state = pcall(function() return ig.weapon:get_ParryState() end)
            if read and ig.parryNames[state] then
                ig.run.parry = state
                ig.run.parryFresh = state < 2
            end
        end
        note("Start 20/" .. n .. " on " .. ig.category .. "/" .. ig.actionIndex .. " run=" .. meter.id .. " seq=" .. meter.seq)
        if level and feedback.observe then ui.feedbackLog("rise_level " .. level, r[1]) end
        note(
            string.format(
                "Entry run=%d start=%.2f fade=%d part=%d mode=%d curve=%d source=%s at=%.3f",
                meter.id,
                r[1],
                fade,
                ig.run.part,
                r[3],
                r[4],
                tostring(source),
                at
            )
        )
        if secondMark then mark.turnSecond(source == 908, newHost) end
        if n == 970 or (n == 923 and source ~= 970) then
            ig.run.riseStart = true
            local turned, err = pcall(startRiseTurn)
            if not turned then note("Rise turn unavailable " .. tostring(err)) end
        end
    end

    function actions.adoptMark(layer)
        if (ig.mode == 971 or ig.mode == 972) and actions.isHost() and ig.bank == 20 and ig.clip == 931 then
            -- Adopt the running target. Restarting it here would erase elapsed time.
            actions.play(layer, 931)
        end
    end

    function actions.requestNative(layer, c, i, nextClip)
        local entries = pierce.entries
        local a = ValueType.new(AT)
        sdk.set_native_field(a, AT, "_Category", c)
        sdk.set_native_field(a, AT, "_Index", i)
        local accepted =
            ig.hunter:call("changeActionRequest(app.AppActionDef.LAYER, ace.ACTION_ID, System.Boolean)", 0, a, false)
        if accepted == false then
            actions.stop(layer, "Action refused " .. c .. "/" .. i)
            return
        end
        local prev = ig.mode
        ig.reset()
        ig.expect = {
            c,
            i,
            nextClip,
            prev,
            srcCat = ig.category,
            srcIdx = ig.actionIndex,
            srcBank = ig.bank,
            srcMid = ig.clip,
            srcFrame = ig.frame,
        }
        ig.expect.returning = c == 1 and i == 14 and not nextClip
        if nextClip == "pierce" then ig.expect.entries = entries end
        ig.expect.opening = openingTarget(nextClip)
        note("Requested " .. c .. "/" .. i)
    end
    -- Retail 2/21 and 2/22 own charge, parry and insect handling. Wait for the
    -- paired retail intro before swapping animation. If refused, leave the game alone.
    local function holdEntry(layer, n, charged)
        local hold = ig.holds[n]
        if not hold or not ig.nativeHolds or not ig.capable then return false end
        local kept = ig.mode == 920 or actions.keepsPierce()
        actions.requestNative(layer, 2, hold.host, n)
        if ig.expect then
            ig.expect.realHold = true
            ig.expect.opening = false
            ig.expect.charged = charged
            ig.expect.kept = kept
        end
        return true
    end
    -- The controller may accept the target one update before layer 0 changes.
    -- Only the old clip can bridge that gap. A third action interrupts the request.
    function actions.waitingForIntro()
        return ig.age <= 18
            and ig.bank == ig.expect.srcBank
            and ig.clip == ig.expect.srcMid
            and (
                (ig.category == ig.expect.srcCat and ig.actionIndex == ig.expect.srcIdx)
                or (ig.category == ig.expect[1] and ig.actionIndex == ig.expect[2])
            )
    end

    local function awaitHold(layer, n)
        local spec = ig.holds[n]
        if ig.age > 18 or holdChoice(ig.expect.charged, ig.expect.kept) ~= n then
            ig.reset()
            note("Hold eligibility changed | " .. ig.status)
            return
        end
        if
            ig.category == 2
            and ig.actionIndex == spec.host
            and ig.bank == 20
            and ig.clip == spec.intro
            and ig.frame >= 0
            and ig.frame < 8
        then
            actions.play(layer, n, nil, ig.expect.charged)
            return
        end
        if not actions.waitingForIntro() then
            ig.reset()
            note("Hold request interrupted | " .. ig.status)
        end
    end
    -- The active phase changes without a new motion, run ID or collision instance.
    local function advance()
        local run, spec = ig.run, ig.holds[ig.mode]
        if not run then return end
        if spec and not run.triggered and ig.frame >= spec.trigger then
            run.triggered = true
            note(string.format("Phase marker run=%d part=%d F%.2f", run.id, run.part, ig.frame))
        end
        if spec and run.triggered and not ig.second and ig.frame >= spec.handoff then
            ig.second = true
            run.part = spec.next
            note(string.format("EX%d continuous | run=%d F%.2f part=%d", ig.mode - 900, run.id, ig.frame, run.part))
        end
        if ig.capable then
            local ok, state = pcall(function() return ig.weapon:get_ParryState() end)
            if ok and ig.parryNames[state] and state ~= run.parry then
                if state < 2 then run.parryFresh = true end
                if run.parryFresh and state >= 2 then
                    run.lastParry = state
                    if state == 3 then run.parryWon = true end
                end
                note(
                    string.format(
                        "Parry run=%d ex=%d F%.2f state=%s fresh=%d",
                        run.id,
                        ig.mode - 900,
                        ig.frame,
                        ig.parryNames[state],
                        run.parryFresh and 1 or 0
                    )
                )
                run.parry = state
            end
        end
        -- The hold's action-speed curve is separate from mcHitStop. Sample only
        -- after a fresh parry signal, including the recovery back to normal speed.
        if feedback.observe and (spec or ig.mode == 908) and run.lastParry and not feedback.parryRateError then
            local ok, rate = pcall(function() return ig.hunter:get_ActionMotionSpeed() end)
            if not ok or type(rate) ~= "number" or not (rate >= 0 and rate < math.huge) then
                ui.feedbackWarn("parryRateError")
            elseif rate ~= run.parrySpeed then
                run.parrySpeed = rate
                ui.feedbackLog(string.format("parry_speed %.4f", rate))
            end
        end
        run.last = ig.frame
    end
    -- Candidate edges. Opening frames are animation frames, not render updates.
    -- Each input is checked against the current motion; no recorded combo sequence.
    actions.edges = {
        [908] = { y = { 41, 59, 137, 910 }, b = { 41, 59, 137, "spin" }, pair = { 41, 94, 137, 956 } },
        [910] = {
            boost = { 67, 115, 175, 908 },
            pair = { 46, 93, 175, 956 },
            b = { 67, 115, 175, "spin" },
            y = {
                67,
                115,
                175,
                "second",
            },
        },
        [915] = {
            boost = { 70, 105, 149, 908 },
            pair = { 70, 102, 149, 956 },
            y = { 70, 105, 149, "first" },
            b = {
                70,
                105,
                149,
                "slash",
            },
        },
        [916] = {
            boost = { 70, 105, 149, 908 },
            pair = { 70, 102, 149, 956 },
            y = { 70, 105, 149, "first" },
            b = {
                70,
                105,
                149,
                "slash",
            },
        },
        [920] = {
            boost = { 66, 101, 190, 908 },
            pair = { 66, 111, 190, 956 },
            b = { 66, 98, 190, "finish" },
            y = {
                66,
                107,
                190,
                "first",
            },
        },
        [957] = {
            boost = { 85, 116, 243, 908 },
            pair = { 80, 112, 243, "rise" },
            b = { 85, 112, 243, "slash" },
            y = {
                85,
                116,
                243,
                "first",
            },
        },
        [930] = {
            boost = { 35, 56, 101, 908 },
            pair = { 35, 63, 101, 956 },
            y = { 23, 53, 101, "second" },
            b = {
                23,
                53,
                101,
                "slash",
            },
        },
        [931] = {
            boost = { 50, 70, 116, 908 },
            pair = { 50, 80, 116, 956 },
            y = { 50, 75, 116, "third" },
            b = {
                50,
                70,
                116,
                "markB",
            },
        },
        [932] = {
            boost = { 46, 67, 119, 908 },
            pair = { 46, 77, 119, 956 },
            y = { 44, 77, 119, "second" },
            b = {
                44,
                77,
                119,
                "slash",
            },
        },
        [933] = {
            boost = { 46, 67, 118, 908 },
            pair = { 46, 77, 118, 956 },
            y = { 47, 77, 118, "second" },
            b = {
                47,
                77,
                118,
                "slash",
            },
        },
        [934] = {
            boost = { 46, 67, 118, 908 },
            pair = { 46, 77, 118, 956 },
            y = { 46, 77, 118, "second" },
            b = {
                46,
                77,
                118,
                "slash",
            },
        },
        [956] = {
            boost = { 112, 144, 271, 908 },
            pair = { 80, 128, 271, "rise" },
            b = { 112, 135, 271, "slash", upper = UPPER },
            y = {
                112,
                140,
                271,
                "first",
            },
        },
    }
    actions.ends = {
        [962] = 67,
        [908] = 137,
        [910] = 175,
        [915] = 149,
        [916] = 149,
        [920] = 190,
        [956] = 271,
        [957] = 243,
        [930] = 101,
        [931] = 116,
        [932] = 119,
        [933] = 118,
        [934] = 118,
        [924] = 60,
    }
    -- cBatonSpinSlashSuperSecond has five pairs. Angles are relative to the hunter.
    actions.spinAir = { [941] = 84, [944] = 84, [947] = 84, [950] = 81, [953] = 81 }
    actions.edges[962] = { pair = { 25, 47, 57, 956 }, boost = { 25, 57, 67, 908, markGate = true } }
    -- Early hold attacks and the late P18 branch are distinct from regular B.
    -- The retail hosts cannot dispatch P50's Kinsect Combo or P44's
    -- reverse spin. Use the source motion windows for these two inputs.
    for clip, edges in pairs(actions.edges) do
        if edges.y and clip ~= 908 then edges.y.slot = Y end
        if edges.b and clip ~= 920 then edges.b.slot = B end
    end

    -- Read the native HunterBasic sequence at the actual sample, including late entries.
    -- Do not apply a second rotation on top of the animation's own aim track.
    local function turnSample()
        local t = ig.run.travel
        local function crossed(f) return ig.prior < f and ig.frame >= f end
        if
            t.n ~= 1
            and not (
                (
                    ig.mode == 920
                    and (
                        crossed(23)
                        or crossed(51)
                        or crossed(74)
                        or crossed(87)
                        or crossed(116)
                        or crossed(123)
                        or crossed(148)
                    )
                )
                or (ig.mode == 923 and (crossed(19) or crossed(53)))
                or (ig.mode == 970 and crossed(19))
                or (ig.mode == 924 and (crossed(30) or crossed(60)))
                or (actions.launches[ig.mode] and crossed(44))
                or (actions.spinAir[ig.mode] and (crossed(13) or crossed(46)))
            )
        then
            return
        end
        local seq = ig.hunter:get_field("_HunterMotionSupporter"):get_BaseBasicMotionSeq()
        local sample = string.format(
            "Turn run=%d ex=%d F%.2f speed=%.4f rate=%.4f aimRate=%.4f adjust=%s aimTurn=%s rotator=%s yaw=%.2f",
            ig.run.id,
            ig.mode - 900,
            ig.frame,
            seq:get_TurnSpeed(),
            seq:get_TurnRate(),
            seq:get_AimTurnRate(),
            tostring(seq:get_AdjustGroundDir()),
            tostring(ig.hunter:isEnableAimTurn()),
            tostring(ig.hunter:isAngleYRotatorActive()),
            t.yaw
        )
        if ig.mode == 920 then
            sample = sample
                .. string.format(" actionSpeed=%.4f raw=%.5f world=%.5f", ig.hunter:get_ActionMotionSpeed(), t.raw, t.world)
        end
        note(sample)
    end
    for airClip, last in pairs(actions.spinAir) do
        actions.ends[airClip] = last
    end

    function actions.flying(n) return n == 924 or actions.spinAir[n] ~= nil end
    -- Retail can go straight to aim walk (1/153) after a return to 1/14.
    -- Wait for layer zero to leave the EX clip even when the controller leads.
    function actions.confirmReturn()
        if ig.bank ~= 20 or not idle() or ig.clip < 0 or ig.clip >= 900 or (ig.actionIndex == 14 and ig.clip ~= 0) then
            return
        end
        ig.reset()
        note("Native confirmed " .. ig.category .. "/" .. ig.actionIndex)
        return true
    end
    -- 2/62 does not rotate at entry. This in-place transition still has the
    -- host's old StartActionInputWorldDir. Snapshot the current world input once.
    mark.spinDir = assert(sdk.find_type_definition("ace.AceUtil"):get_method("calcDir4Rad_FBLR"))

    local function spinInput()
        local arg = ig.hunter:get_HunterContext():get_ActionArg()
        if not arg or not arg:get_IsEnableInputWorldDir() then return end
        local d = arg:get_ActionInputWorldDir()
        if d.x * d.x + d.z * d.z > 0 then return d end
    end

    local function spinFinish(layer, obj)
        local ok, axis = pcall(spinInput)
        if not ok then axis = nil end
        local n = 940
        if axis then
            local yaw = mark.yaw:call(nil, obj:get_Transform():get_AxisZ(), axis)
            local dir = mark.spinDir:call(nil, yaw, math.rad(45), math.rad(135))
            n = assert(({ [0] = 943, [1] = 946, [2] = 949, [3] = 952 })[dir], "Invalid spin direction")
        end
        actions.play(layer, n)
        if ig.mode == n then
            if axis then ig.run.axis = { x = axis.x, z = axis.z } end
            note(
                string.format(
                    "Spin EX%d dir=%.3f,%.3f source=%s",
                    n - 900,
                    axis and axis.x or 0,
                    axis and axis.z or 0,
                    not ok and "unavailable" or axis and "world" or "neutral"
                )
            )
        end
    end
    -- A directional mark reuses a confirmed 2/31. The stick alone cannot request it.

    -- Directional marks and follow-ups

    local markByDirection = { [0] = 930, [1] = 934, [2] = 932, [3] = 933 }
    mark.dir4 = assert(sdk.find_type_definition("app.HunterUtil"):get_method("judgeDir4Attack"))
    local markWindows = {
        [14183] = { 0, 15, 30, first = true },
        [36183] = { 0, 15, 30, first = true },
        [46183] = { 0, 15, 30, first = true },
        [7264] = { 31, 93, 120, first = true },
        [15270] = { 35, 58, 75, first = true },
        [16270] = { 35, 58, 75, first = true },
        [17270] = { 35, 58, 75, first = true },
        [17271] = { 30, 50, 70, first = true },
        [17272] = { 30, 50, 63, first = true },
        [17273] = { 38, 58, 79, first = true },
        [23460] = { 110, 140, 156, first = true },
        [24461] = { 50, 92, 130, first = true },
        [962] = { 37, 57, 67, markGate = true },
        [252] = { 30, 60, 93 }, -- 20/252
        [1250] = { 32, 50, 75 }, -- 2/1 @ 20/250
        [5263] = { 29, 71, 103 }, -- 20/263
        [6262] = { 20, 61, 95 }, -- 2/6 @ 20/262
        [19250] = { 32, 50, 75 },
        [19261] = { 25, 59, 95 }, -- 2/19 @ 20/261
        [19275] = { 45, 65, 80 }, -- 20/275
        [19276] = { 44, 64, 93 },
        [19278] = { 27, 47, 57, markGate = true },
        [19277] = { 35, 55, 75 }, -- 20/277
        [31254] = { 42, 58, 97 }, -- 20/254
        [908] = { 41, 99, 137 }, -- 520/8
        [930] = { 35, 56, 101 }, -- 520/30
        [932] = { 46, 67, 119 }, -- 520/32
        [933] = { 46, 67, 118 }, -- 520/33
        [934] = { 46, 67, 118 }, -- 520/34
        [956] = { 43, 58, 67 }, -- 520/56
        [957] = { 22, 58, 67 }, -- 520/57
    }

    for _, w in pairs(markWindows) do
        if w.first then w.slot = MARK end
    end

    function actions.markWindow()
        if ig.category ~= 2 or ig.bank ~= 20 then return end
        if ig.mode then
            if actions.isHold(ig.mode) and ig.boost <= 0 then return end -- P43 is boost-only.
            if ig.clip == ig.mode and ig.seen and actions.isHost() then return markWindows[ig.mode] end
            return
        end
        return markWindows[weaponWindowKey()]
    end
    -- A clean RT press and release must share one window. A later, separate
    -- button is evaluated in action-tree order when its own window opens.
    function actions.observeTrigger(raw, bits)
        if not mask.RT then return false end
        local down = (raw & mask.RT) ~= 0
        local held = mark.down
        mark.down = down
        if down ~= held and held ~= nil and mark.enabled and actions.markWindow() then
            note("RT " .. (down and "down" or "up") .. " | other=" .. bits .. " | " .. ig.status)
        end
        if
            not mark.enabled
            or ig.expect
            or ((down or held) and (ig.pressed or ig.queued or bits ~= 0))
            or (raw & ((mask.A or 0) | (mask.X or 0))) ~= 0
        then
            mark.press, mark.tap = nil, nil
            return down
        end
        if not down and not held then return false end
        local w = actions.markWindow()
        local f = ig.layerRef and ig.layerRef:get_MotionID() == ig.clip and ig.layerRef:get_Frame()
        if not w or not f or not actions.windowOpen(w, f) then
            mark.press = nil
            return down
        end
        -- P43 keeps a confirmed pre-input until the window opens.
        local pending = mark.tap
        if
            down
            and not held
            and pending
            and pending.w == w
            and pending.src == ig.clip
            and pending.c == ig.actionIndex
            and f >= pending.f
        then
            ig.locked = (ig.locked or 0) | mask.RT
            return true
        end
        local sub = ig.hunter:get_SubActionController():get_CurrentActionID()
        if sdk.get_native_field(sub, AT, "_Category") == 2 then
            local i = sdk.get_native_field(sub, AT, "_Index")
            if i == 0 or i == 1 then
                mark.press = nil
                return down
            end
        end
        if down and not held then
            mark.tap = nil
            mark.press = { w = w, c = ig.actionIndex, f = f }
        elseif not down and held then
            local a = mark.press
            mark.press = nil
            if a and a.elapsed and a.w == w and a.c == ig.actionIndex and f >= a.f then
                -- DeltaTime is in 60 Hz units. Include the interval up to release.
                local dt = (a.elapsed + ig.actor:get_Transform():get_DeltaTime()) / 60
                if dt > 0 and dt <= 0.2 then
                    mark.tap = { w = w, c = ig.actionIndex, src = ig.clip, f = f }
                    note(string.format("Mark RT release F%.2f held %.3f | %s", f, dt, ig.status))
                end
            end
        end
        return down
    end

    local function markingTick(layer)
        local start = ig.bank == 20
            and ig.category == 2
            and ig.actionIndex == 31
            and (ig.clip == 254 or ig.clip == 312)
            and ig.frame >= 0
            and ig.frame < 8
        local fresh = start and not mark.entered
        mark.entered = start
        local press = mark.press
        if press then
            if press.w.first and (press.c ~= ig.actionIndex or press.w ~= actions.markWindow()
                or ig.frame < press.f - 2 or not actions.windowOpen(press.w, ig.frame)) then
                mark.press = nil
            else
                press.elapsed = press.elapsed and press.elapsed + ig.actor:get_Transform():get_DeltaTime() or 0
            end
        end
        -- P43 precedes P49 on boosted holds and P11 on selected trees. P36 stays below both.
        local other = ig.pressed or ig.queued
        local second = mark.tap and not mark.tap.w.first
        local beforePair = ig.mode == 908
            or actions.isHold(ig.mode)
            or not ig.mode and (ig.actionIndex == 1 or ig.actionIndex == 6 or ig.actionIndex == 19 or ig.actionIndex == 20)
        if
            not mark.enabled
            or (other and not (second and (other.key == "y" or other.key == "b" or other.key == "pair" and beforePair)))
        then
            mark.tap = nil
            return
        end
        if ig.expect and not (fresh and ig.expect[2] == 31 and not ig.expect[3]) then return end
        local a = mark.tap
        if a then
            if not a.w.first and fresh and ig.clip == 254 then
                -- The native action can cross the opening frame between HID and tick.
                if a.f < a.w[2] and layer:get_PrevMotionBankID() == 20 and layer:get_PrevMotionID() == a.src then
                    a.f = layer:get_PrevFrame()
                end
                if a.f >= a.w[2] and a.f < a.w[3] then
                    mark.tap = nil
                    actions.play(layer, 931, a)
                    return true
                end
            end
            local keep, ready
            if a.w == actions.markWindow() and a.c == ig.actionIndex and a.src == ig.clip and ig.frame >= a.f - 2 then
                keep, ready = actions.windowOpen(a.w, ig.frame, false, true)
            end
            if not keep then
                mark.tap = nil
            elseif ready then
                mark.tap = nil
                if a.w.first then
                    actions.requestNative(layer, 2, 31)
                elseif ig.actionIndex == 31 then
                    actions.play(layer, 931)
                else
                    actions.requestNative(layer, 2, 31, 931)
                end
                return true
            end
        end
        -- A native P36 transition out of an EX still uses the current stick.
        if not fresh then return end
        if
            ig.mode
            and not (
                ig.seen
                and ig.clip == 254
                and (
                    ig.mode == 910
                    or ig.mode == 915
                    or ig.mode == 916
                    or ig.mode == 920
                    or ig.mode == 931
                    or actions.isHold(ig.mode)
                )
            )
        then
            return
        end
        -- 312 is the native side-slash bridge. Neutral reaches 254 at F20.
        if ig.clip == 312 then
            local prev = layer:get_PrevMotionID()
            if layer:get_PrevMotionBankID() ~= 20 or (prev ~= 256 and prev ~= 257) then return end
        end
        local ctx = ig.hunter:get_HunterContext()
        local cmd = ctx:get_CommandResult()
        if not cmd:get_IsEnableInputWorldDir() then return end
        local dir = mark.dir4:call(
            nil,
            ig.hunter,
            ctx:get_IsAim(),
            cmd:get_ActionInputWorldDir(),
            ig.hunter:get_SightController():get_CameraLookAtDir(),
            45.0,
            135.0
        )
        local n = markByDirection[dir]
        if n then
            note("Mark direction EX" .. (n - 900) .. " | " .. ig.status)
            actions.play(layer, n)
            return true
        end
    end
    -- Retail 2/54 consumes the marker and checks stamina before the local handoff.
    -- The EX selector reads IsArmConst. Do not issue a beta insect action ID.
    local function insectForPierce()
        if not ig.weapon then return nil, "owner" end
        local bug = ig.weapon:get_Insect()
        if not bug or bug:get_IsReserve() ~= false then return nil, "reserve" end
        local arm = bug:get_IsArmConst()
        if type(arm) ~= "boolean" then return nil, "arm" end
        local ctrl = bug:get_ActionController()
        local id = ctrl and ctrl:get_CurrentActionID()
        if not id or sdk.get_native_field(id, AT, "_Category") ~= 0 then return nil, "controller" end
        local code = sdk.get_native_field(id, AT, "_Index")
        if type(code) ~= "number" or code == 3 or (not arm and code ~= 7 and code ~= 10) then return nil, "busy" end
        local holder = bug:get_field("Stamina")
        local value = holder and holder:get_field("_Value")
        if type(value) ~= "number" or not (value > 6 and value < 100000) then return nil, "stamina" end
        return arm and 915 or 916, string.format("arm=%s insect=%d stamina=%.2f", tostring(arm), code, value)
    end

    function actions.pierceChoice()
        local ok, n, msg = pcall(insectForPierce)
        if ok then return n, msg end
        return nil, "unavailable"
    end
    -- P25 after a grounded attack, or P50 from the boost opener.
    -- Retail must already have chosen its own 2/54. No second request.
    pierce.nativeSources = {
        [908] = true,
        [910] = true,
        [920] = true,
        [930] = true,
        [931] = true,
        [932] = true,
        [933] = true,
        [934] = true,
        [956] = true,
        [957] = true,
    }

    local function pierceEntry(l)
        local entered = ig.bank == 20 and ig.category == 2 and ig.actionIndex == 54
        local requested = ig.expect and ig.expect[3] == "pierce"
        -- A second 2/54 can reuse the same controller action. Wait for a new
        -- retail intro, never treat the still-playing source EX as confirmation.
        local fresh = entered and not pierce.entered
        local priorClip = pierce.clip
        pierce.entered, pierce.clip = entered, ig.clip
        if requested then
            fresh = entered
                and ig.clip ~= ig.expect.srcMid
                and (ig.expect.direct or ig.expect.srcIdx ~= 54 or ig.expect.entries ~= pierce.entries)
        end
        if not fresh or not pierce.enabled then return false end
        if not requested and (ig.boost <= 0 or ig.expect or (ig.mode and not pierce.nativeSources[ig.mode])) then
            return false
        end
        -- Retail can change the controller before layer zero. Wait for its intro
        -- without sending another 2/54 or deciding which insect clip to use yet.
        if not requested and (ig.clip == priorClip or ig.clip == ig.mode) then
            ig.reset()
            ig.expect = {
                2,
                54,
                "pierce",
                direct = true,
                srcCat = ig.category,
                srcIdx = ig.actionIndex,
                srcBank = ig.bank,
                srcMid = ig.clip,
                srcFrame = ig.frame,
            }
            return true
        end
        if requested and ig.expect.direct and ig.boost <= 0 then
            ig.reset()
            return true
        end
        local n, why = actions.pierceChoice()
        if not n or ig.frame < 0 or ig.frame >= 8 or ig.clip ~= 243 then
            if requested or ig.mode then ig.reset() end
            note("Pierce native retained " .. (not n and why or ig.clip ~= 243 and "clip" or "late") .. " | " .. ig.status)
            return true
        end
        note(
            "Pierce source "
                .. (requested and not ig.expect.direct and ("EX" .. ((ig.expect[4] or 908) - 900)) or "retail")
                .. " "
                .. why
                .. " | "
                .. ig.status
        )
        actions.play(l, n)
        return true
    end

    function actions.order()
        if not ig.seen or ig.clip ~= ig.mode or not actions.isHost() then return end
        if ig.hostIndex == 54 and not pierce.entryHook then return end
        if ig.mode == 908 and ig.active then return { 21, 47, 137, "pierce", slot = ORDER } end
        if actions.isPierce(ig.mode) and (ig.boost > 0 or actions.keepsPierce()) then return { 39, 110, 149, "pierce", slot = ORDER } end
        local hold = ig.holds[ig.mode]
        if hold and ig.run and ig.run.part == hold.next and ig.boost > 0 then return hold.order end
    end
    -- P20/P21 use normal WALK on execution, including a Y accepted this update.
    local function walking()
        return ig.hunter:get_HunterContext():get_CommandResult():checkNormalCommand(0)
    end

    function actions.route(key)
        if not ig.ready or not ig.enabled or ig.expect or ig.armed == false then return end
        if key == "boost" and (ig.gauge < cost or ig.cool >= 0) then return end
        if actions.sheathed() and key ~= "boost" then return end
        if ig.mode then
            if not ig.seen or ig.clip ~= ig.mode or not actions.isHost() then return end
            if key == "groundCharge" then
                -- P49 uses the additional charge after the first half, not
                -- the two distinct BATON_J_HOLD_ATTACK windows for Y+B.
                if actions.isHold(ig.mode) then
                    if not ig.red or ig.frame < ig.holds[ig.mode].trigger or ig.frame >= actions.ends[ig.mode] then return end
                    return candidate({ ig.holds[ig.mode].trigger, ig.mode == 956 and 139 or 112,
                        actions.ends[ig.mode], "rise", charge = true, preCharge = ig.mode == 956 })
                end
                local open = ig.chargeOpen[ig.mode]
                local target = holdChoice(true)
                if open and target and ig.frame >= 0 and ig.frame < actions.ends[ig.mode] and ig.nativeHolds and ig.capable then
                    if ig.mode == 962 then
                        if ig.frame >= open and ig.frame < 57 then return candidate({ open, open, 57, target, charge = true }) end
                        return
                    end
                    return candidate({ 0, open, actions.ends[ig.mode], target, charge = true,
                        preCharge = actions.isPierce(ig.mode) })
                end
                return
            end
            if actions.isHold(ig.mode) then
                if key == "pair" and not ig.red then return end
                local pre = ig.mode == 956 and 43 or 22
                if ig.frame < 67 then
                    if key == "pair" then return candidate({ pre, ig.mode == 956 and 59 or 60, 67, "rise" }) end
                    if key == "y" then return candidate({ pre, 59, 67, "first", slot = Y }) end
                    if key == "b" then return candidate({ pre, 60, 67, ig.boost > 0 and "spin" or "slash", slot = B }) end
                end
            end
            local edge = actions.edges[ig.mode] and actions.edges[ig.mode][key]
            if not edge then return end
            if edge[4] == 956 then
                local n = holdChoice()
                if n then return candidate({ edge[1], edge[2], edge[3], n, slot = FINAL }) end
                return
            end
            return candidate(edge)
        end
        if ig.landFrom then
            local rise = ig.landFrom == 924
            if key == "landCharge" and not rise and ig.nativeHolds and ig.capable then
                local target = holdChoice(true)
                if target then return candidate({ 0, 13, 30, target, charge = true }) end
                return
            end
            if key == "y" then return candidate({ 0, 12, 30, rise and "third" or "second", slot = Y }) end
            if key == "b" then
                if rise then return candidate({ 0, 15, 30, "landSpin", upper = B, slot = B }) end
                return candidate({ 0, 15, 30, "side", slot = B })
            end
            if rise and key == "pair" then return end
        end
        -- Retail neutral and air-landing marks select the first Y attack.
        -- Beta P21 selects the second. P13 also checks back before P15.
        if
            mark.enabled
            and ig.category == 2
            and ig.bank == 20
            and weaponWindowKey() == 31254
            and (key == "y" or key == "b")
        then
            return candidate({ 49, 70, 97, key == "y" and "second" or "slash", slot = key == "y" and Y or B })
        end
        if key == "boost" then
            if actions.sheathed() then return { 0, 0, 99999, "sheathed" } end
            if idle() then return { 0, 0, 99999, 908 }, true end
            if actions.drawing() and ig.bank == 20 then
                if ig.clip == 0 then return { 0, 1, 99999, 908 } end
                -- The retail capture includes a fresh press after _Move opens
                -- (F65.6 in 20/1). Keep the draw tail until its 66-frame end.
                if ig.frame >= 15 and ig.frame < 66 then return { 15, 56, 66, 908 } end
                return
            end
            local a = boostWindow()
            if a then return candidate(a) end
        elseif
            key == "b"
            and ig.triple
            and ig.category == 2
            and ig.actionIndex == 11
            and ig.clip == 260
        then
            -- P44 accepts a single B with triple up, regardless of the boost timer.
            return candidate({ 70, 80, 155, "nativeFinish", slot = B })
        elseif key == "landCharge" and ig.red and ig.category == 2 and ig.bank == 20 and ig.frame >= 0 then
            -- Both P49 releases use CHARGE, distinct from the earlier Y+B window.
            if ig.actionIndex == 51 and ig.clip == 352 and ig.frame < 161 then return candidate({ 0, 90, 161, "landRise", charge = true }) end
            if ig.actionIndex == 52 and ig.clip == 358 and ig.frame < 172 then return candidate({ 0, 108, 172, "landRise", charge = true }) end
        elseif
            key == "pair"
            and ig.red
            and ig.category == 2
            and ig.actionIndex == 51
            and ig.clip == 352
            and ig.frame >= 49
            and ig.frame < 161
        then
            return { 49, 84, 161, "landRise" }
        elseif
            key == "pair"
            and ig.red
            and ig.category == 2
            and ig.actionIndex == 52
            and ig.clip == 358
            and ig.frame >= 61
            and ig.frame < 172
        then
            return { 61, 95, 172, "landRise" }
        elseif key == "pair" and ig.red and ig.category == 2 and ig.actionIndex == 21 and ig.clip == 268 then
            if ig.frame >= 29 and ig.frame < 73 then return { 29, 66, 73, "rise" } end
            if ig.frame >= 85 and ig.frame < 260 then return { 85, 118, 260, "rise" } end
        elseif key == "pair" and ig.red and ig.category == 2 and ig.actionIndex == 22 and ig.clip == 267 then
            if ig.frame >= 42 and ig.frame < 83 then return { 42, 76, 83, "rise" } end
            if ig.frame >= 95 and ig.frame < 286 then return { 95, 150, 286, "rise" } end
        elseif key == "pair" and holdChoice() then
            if idle() then return { 0, 0, 99999, holdChoice() }, true end
            local src = pairSource()
            if src then
                for i, a in ipairs(src) do
                    if ig.frame < a[3] then
                        if i > 1 and ig.frame < a[1] then return end
                        return candidate({ a[1], a[2], a[3], holdChoice(), slot = FINAL })
                    end
                end
            end
        end
    end
    -- P16 gives the spin to a real 2/11. Both builds use 316 after 263/264
    -- and 317 through F85 of 256 or F90 of 257. For the latter pair the game
    -- selects a direct 260 after expiry. Trust the observed clip at the switch.
    local spinPaths = {
        [252] = 260,
        [2259] = 260,
        [3256] = 317,
        [5263] = 316,
        [7264] = 316,
        [8251] = 260,
        [9255] = 260,
        [10257] = 317,
        [51352] = 260,
        [52358] = 260,
    }

    local function retailSpin(l, boostAtEntry)
        local src = ig.prevIdx and spinPaths[ig.prevIdx * 1000 + ig.prevClip]
        local oldIdx, oldClip = ig.prevIdx, ig.prevClip
        ig.prevIdx, ig.prevClip = ig.category == 2 and ig.actionIndex or nil, ig.clip
        -- The two retail side slashes accept B four frames longer. Do not
        -- promote a retail spin if its last source sample was already closed.
        if
            (ig.actionIndex == 3 and ig.clip == 256 and ig.frame >= 110)
            or (ig.actionIndex == 10 and ig.clip == 257 and ig.frame >= 115)
        then
            ig.prevIdx = nil
        end
        if ig.spinIntro and ig.spinIntro.clip and ig.bank == 20 and ig.category == 2 and ig.actionIndex == 11 then
            if ig.clip == ig.spinIntro.clip then
                ig.spinIntro.frame = ig.frame
                return false
            end
            if ig.clip == 920 then
                -- The linked clip is already live. Process this frame so the next
                -- input sample can release a charge held through the transition.
                actions.play(l, 920)
                return false
            end
            ig.spinIntro = nil
            return false
        end
        if ig.expect or not ig.triple or ig.bank ~= 20 or ig.category ~= 2 or ig.actionIndex ~= 11 then
            ig.spinIntro = nil
            return false
        end
        -- On B release retail can enter 2/11 before the queued EX8/EX10
        -- follow-up runs. Use the confirmed spin once, within its source window.
        local b = actions.edges[ig.mode] and actions.edges[ig.mode].b
        if b and b[4] == "spin" and oldClip == ig.mode and ig.clip == 260 and ig.run.last >= b[2] and ig.run.last < b[3] then
            src = 260
        elseif ig.mode or ig.pressed or ig.queued then
            ig.spinIntro = nil
            return false
        end
        -- The action controller can lead layer 0. Keep the original source
        -- only while that exact clip is still playing under the spin action.
        if src and ig.clip == oldClip and boostAtEntry then
            ig.spinIntro = ig.spinIntro or { wait = 0 }
            ig.spinIntro.wait = ig.spinIntro.wait + 1
            if ig.spinIntro.wait <= 18 then
                ig.prevIdx = oldIdx
            else
                ig.spinIntro = nil
            end
            return false
        end
        if ig.clip == 260 then
            ig.spinIntro = nil
            if (src == 260 or src == 317) and boostAtEntry and ig.frame >= 0 and ig.frame < 7 then
                note("EX20 direct from 2/" .. oldIdx .. "@20/" .. oldClip .. " | " .. ig.status)
                actions.play(l, 920)
                return true
            end
        elseif ig.clip == 316 or ig.clip == 317 then
            ig.spinIntro = nil
            if src ~= ig.clip or not boostAtEntry then return false end
            -- 260 and 920 have identical single-step links, including expiry.
            -- Keep the live step and let updateLinkedMotion start 920 at its own frame.
            local connect = ig.hunter:get_field("_HunterMotionSupporter"):get__MotionConnectSupporter()
            local work = connect:get_field("_LayerCoordinator"):call("get_Item(System.Int32)", 0):get_LinkCtrlWork()
            if work:get_field("_TargetMotionSetID") == 20 * 4096 + 260
                and work:get_field("_FromMotionSetID") == 20 * 4096 + oldClip
                and work:get_field("_LinkElement") then
                work:set_field("_TargetMotionSetID", 20 * 4096 + 920)
                ig.spinIntro = { clip = ig.clip, frame = ig.frame }
                note(("Native EX20 link source=%d lead=%d"):format(oldClip, ig.clip))
            end
        else
            ig.spinIntro = nil
        end
        return false
    end
    -- MotionConnect owns entry, playback and release. Only adopt a link when
    -- both the selected retail action and the layer's current motion agree.
    ig.leadHosts = {
        [960] = { [1] = true, [19] = true, [20] = true },
        [961] = { [6] = true },
        [962] = { [19] = true, [20] = true },
        [963] = { [19] = true, [20] = true },
        [964] = { [19] = true, [20] = true },
        [965] = { [19] = true, [20] = true },
        [966] = { [8] = true },
        [967] = { [3] = true, [10] = true },
    }

    function actions.observeLink()
        if ig.leadHosts[ig.mode] and (ig.clip ~= ig.mode or not actions.isHost()) then
            -- EX62 and its 261 continuation belong to one cBatonMoveAttack2.
            -- When layer 0 has already advanced past the terminal key, preserve
            -- only input eligible on both sides of this exact connection.
            local pending, tap, press
            if
                ig.mode == 962
                and ig.bank == 20
                and actions.isHost()
                and ig.clip == 261
                and ig.frame >= 70
                and ig.frame < 95
                and (ig.queued or mark.tap or mark.press)
                and ig.layerRef:get_PrevMotionBankID() == 20
                and ig.layerRef:get_PrevMotionID() == 962
                and ig.layerRef:get_PrevFrame() >= 57
                and markGateOpen()
            then
                if ig.queued and ig.queued.src == 962 and ig.queued.key == "boost" then
                    pending = ig.queued
                    pending.rule, pending.src, pending.at = boostWindows[19261], 261, ig.frame
                elseif mark.tap and mark.tap.src == 962 then
                    tap = mark.tap
                    tap.w, tap.src, tap.f = markWindows[19261], 261, ig.frame
                elseif mark.press and mark.press.w == markWindows[962] then
                    press = mark.press
                    press.w, press.f = markWindows[19261], ig.frame
                end
            end
            note("Link exit run=" .. ig.run.id .. " " .. ig.status)
            ig.reset()
            ig.queued, mark.tap, mark.press = pending, tap, press
        end
        local hosts = ig.leadHosts[ig.clip]
        if not hosts or ig.category ~= 2 or not hosts[ig.actionIndex] or ig.mode == ig.clip then return end
        if ig.expect and (ig.expect[1] ~= 2 or ig.expect[2] ~= ig.actionIndex or ig.expect[3]) then return end
        ig.reset()
        ig.mode, ig.hostIndex = ig.clip, ig.actionIndex
        meter.id = meter.id + 1
        ig.run = { id = meter.id, part = ig.actionIndex, start = 0, last = ig.frame, hitKeys = {}, gainKeys = {}, contacts = 0 }
        note("Start 20/" .. ig.clip .. " on 2/" .. ig.actionIndex .. " run=" .. meter.id .. " seq=" .. meter.seq)
    end

    -- Airborne commands and landing

    -- P22. Keep these requests on the observed flight, including its last loop.
    local airAttack = assert(sdk.find_type_definition("app.motion_track.Wp10Cancel"):get_field("CancelIndex_AirAttack"))

    local function enoughStamina()
        if not ig.stamina then
            for _, m in ipairs(sdk.find_type_definition("app.cHunterStamina"):get_methods()) do
                if m:get_name() == "checkStaminaEnough" and not m:is_static() then
                    local a = m:get_param_types()
                    if
                        #a == 1
                        and a[1]:get_full_name():find("HunterStaminaUseTrigger", 1, true)
                        and a[1]:get_field("BASIC_DODGE"):get_data(nil) == 2
                    then
                        ig.stamina = m
                        break
                    end
                end
            end
            assert(ig.stamina, "Missing retail BASIC_DODGE check")
        end
        return ig.stamina:call(ig.hunter:get_HunterStatus():get_Stamina(), 2)
    end

    -- The charge latch clears on a dodge command. A tap yields to a
    -- stamina-qualified dodge in P38. Leave the A button for the game.
    function actions.cancelLandingB()
        local function loses(input) return input and (input.charge or input.markB and enoughStamina()) end
        if loses(ig.pressed) then ig.pressed = nil end
        if loses(ig.queued) then ig.queued = nil end
    end
    -- The loops have _All at F0. On EX24 the last F60 keys are still true.
    -- Retail Wp10Cancel entry 30 maps 2/38 to cancel bit 20. The game
    -- consumes and clears the track's _AIR_DODGE before the frame callback.

    local function permits(kind, s)
        -- On 467/468 AIR_ATTACK and AIR_DODGE have identical keys. Retail
        -- reports the dodge slot closed even after the shared window opens.
        if kind == "evade" and ig.clip ~= 467 and ig.clip ~= 468 then
            return ig.hunter:checkCancelMotion(cancelRoutes:get_data(nil):get_element(30), false)
        end
        if kind == "charge" and not (s and s.aim) then
            -- EX24 and the five spin clips use CHARGE and Pre_CHARGE.
            -- Read both stages from the same slot, including during hitstop.
            local index = ig.chargeCancel:get_data(nil)
            local open = ig.hunter:checkCancelMotion(index, false)
            return open, not open and ig.hunter:checkPreCancelMotion(index)
        end
        return ig.hunter:checkCancelMotion(airAttack:get_data(nil), false)
    end

    -- Count entries observed on the local base controller. Motion 466 -> 467
    -- -> 190 stays one action. A rejected request never reaches this counter.
    ig.aimCount = 0

    function actions.countAim()
        local current = ig.category == 2 and ig.actionIndex == 25
        if current or ig.aimCount ~= 0 then
            if ig.hunter:get_StandState() ~= 1 or ig.hunter:checkHunterContinueFlag(92) then
                ig.aimCount = 0
            elseif current and not ig.inAim then
                ig.aimCount = ig.aimCount + 1
                note("Air aim entry " .. ig.aimCount)
            end
        end
        ig.inAim = current
    end

    -- 2/25 and 2/26 retain the original jump, hit and landing actions.
    -- Their only common loop is 190. A hit blocks the miss branch on 25,
    -- but the separate hit action 26 doesn't renew that command flag.
    local function aimSource()
        if
            not ig.aimEnabled
            or ig.mode
            or ig.expect
            or ig.spinFall
            or ig.bank ~= 20
            or ig.category ~= 2
            or not ((ig.actionIndex == 25 and (ig.clip == 467 or ig.clip == 190)) or (ig.actionIndex == 26 and (ig.clip == 468 or ig.clip == 190)))
            or (ig.clip ~= 190 and ig.frame < 50)
            or ig.hunter:get_Landed()
            or ig.hunter:get_StandState() ~= 1
            or (ig.actionIndex == 25 and ig.weapon:get_field("IsAimAttackHitted") == true)
        then
            ig.airAim = nil
            return
        end
        local s = ig.airAim
        if not s or s.aim ~= ig.actionIndex or (ig.clip ~= 190 and (s.loop or ig.frame + 3 < s.last)) then
            s = { aim = ig.actionIndex }
            ig.airAim = s
        end
        if ig.clip == 190 and not s.loop then
            s.loop = true
            if s.evade then s.evade = 0 end
            if s.attack then
                s.attack.open, s.attack.delay = 0, 0
            end
        end
        s.last = ig.frame
        return s
    end

    -- Both focus strike clips share the attack and evade pre-input window.
    -- F65 can arrive before the live cancel bit, even on the first press.
    local function canBufferAim(s)
        return s.aim and not s.loop and ig.hunter:checkPreCancelMotion(airAttack:get_data(nil))
    end

    -- Read the same cancel slots as airInput without consuming any commands.
    function actions.airGuide()
        local s = ig.spinFall or ig.airAim or (actions.flying(ig.mode) and ig.run)
        if not s or ig.hunter:get_Landed() then return end
        local rise = ig.mode == 924
        if not (s.aim or ig.spinFall or s.lift or rise) then return end
        local frame = ig.frame
        local loop = ig.spinFall or s.loop
        local open = permits("y", s)
        local pre = not open and ig.hunter:checkPreCancelMotion(airAttack:get_data(nil))
        local buffer = s.aim and not loop and (frame < 65 or pre)
        local attack = buffer or open
        local evade = buffer or permits("evade", s)
        if not (s.aim or loop) then
            if not rise and frame < 20 then return end
            attack = frame < (rise and 26 or 35) or attack
            evade = frame < (rise and 8 or 35) or evade
        end
        local dive = attack and ig.red and ig.clip ~= 468 and (s.aim or loop or frame >= 20)
        -- RT accepts a pre-input. The shot and focus strike require the live slot.
        return attack, evade and enoughStamina(), dive, mark.enabled and (open or pre), open
    end

    -- P23, P28, P30, P24. In 467, FINAL_ATTACK and CHARGE have exactly
    -- AIR_ATTACK's window. Neither exists in 468. In 190, All opens every slot.
    local function aimInput(s, key, dodge, releaseB, new, raw, bits)
        local open = s.loop and 0 or 65
        local canDive = ig.clip ~= 468
        local a = s.attack
        if a and a.key == "charge" and (new & mask.B) ~= 0 then
            s.attack = nil
            a = nil
        end
        if
            dodge
            and (raw & mask.RB) == 0
            and (raw & (mask.X or 0)) == 0
            and enoughStamina()
            and (ig.frame < open or permits("evade", s) or canBufferAim(s))
        then
            s.evade = open
            ig.claim(mask.A)
        end
        if releaseB and ig.hunter:checkWeaponContinueFlag(92) and ig.weapon:get_ChargeTimer() >= 0.8 then
            if a and a.wait then
                s.attack = nil
                a = nil
            end
            if dodge or not canDive then return end
            key = "charge"
        elseif key == "pair" then
            if not ig.red or not canDive then return end
        elseif key ~= "y" and key ~= "b" then
            return
        end
        if ig.frame >= open and not permits(key, s) and not canBufferAim(s) then return end
        local wait = key == "b" and ig.hunter:checkWeaponContinueFlag(92)
        if not a or (a.key ~= "pair" and (key == "pair" or key == "charge" or (key == "y" and a.key == "b"))) then
            local delay = (key == "y" or key == "b") and not wait and 2 or 0
            s.attack = { key = key, open = open, at = ig.frame, delay = delay, wait = wait }
        end
        if not wait and key ~= "charge" then
            ig.claim(bits)
        end
    end

    function actions.airInput(key, dodge, releaseB, new, raw, bits)
        local aim = aimSource()
        if
            dodge
            and (
                aim
                or actions.flying(ig.mode)
                or ig.spinFall
                or ig.category == 2 and (ig.actionIndex == 25 or ig.actionIndex == 26)
            )
        then
            note(("Air A clip=%d F%.2f action=%d/%d"):format(ig.clip, ig.frame, ig.category, ig.actionIndex))
        end
        if aim then
            aimInput(aim, key, dodge, releaseB, new, raw, bits)
            return true
        end
        local fall = ig.spinFall
        local s = fall or ig.run
        if not s then return false end
        local rise = ig.mode == 924
        -- EX24 can be sampled before the first gravity update. Only buffer here.
        local preLift = rise and not s.lift and ((dodge and ig.frame < 8) or ((key == "y" or key == "b") and ig.frame < 26))
        if not (fall or s.lift or preLift) then return false end
        if
            ig.category ~= 2
            or ig.bank ~= 20
            or ig.hunter:get_Landed() ~= false
            or (fall and (ig.actionIndex ~= fall.host or ig.clip ~= fall.clip))
            or (not fall and (not actions.isHost() or ig.clip ~= ig.mode or ig.frame + 3 < ig.prior))
        then
            return true
        end
        if s.attack and s.attack.key == "charge" and (new & mask.B) ~= 0 then s.attack = nil end
        if
            dodge
            and (raw & mask.RB) == 0
            and (raw & (mask.X or 0)) == 0
            and (fall or rise or ig.frame >= 20)
            and enoughStamina()
        then
            local open = fall and 0 or rise and 8 or 35
            if ig.frame < open or permits("evade") then
                s.evade = open
                ig.claim(mask.A)
            end
        end
        if releaseB and ig.hunter:checkWeaponContinueFlag(92) and ig.weapon:get_ChargeTimer() >= 0.8 then
            if s.attack and s.attack.key == "b" then s.attack = nil end
            if dodge then return true end
            key = "charge"
        elseif key == "pair" then
            if not ig.red or (not fall and ig.frame < 20) then return true end
        elseif key == "y" or key == "b" then
            if not fall and not rise and ig.frame < 20 then return true end
        else
            return true
        end

        local open = (fall or key == "charge") and 0 or rise and 26 or 35
        if ig.frame >= open then
            local ready, pre = permits(key)
            if not ready and not pre then return true end
        end
        local a = s.attack
        local wait = key == "b" and ig.hunter:checkWeaponContinueFlag(92)
        -- P23 before P24 before P30. An unreleased B is not an ONCE_AIR command.
        if
            not a
            or (
                a.key ~= "pair"
                and (
                    key == "pair"
                    or key == "charge"
                    or a.wait
                    or (key == "b" and a.key == "y")
                    or (key == "y" and a.key == "charge" and not permits("charge"))
                )
            )
        then
            local delay = (key == "y" or key == "b") and not wait and 2 or 0
            s.attack = { key = key, open = open, at = ig.frame, delay = delay, wait = wait }
            if key == "pair" then note(("Air dive buffered clip=%d F%.2f open=%d"):format(ig.clip, ig.frame, open)) end
        end
        if not wait and key ~= "charge" then
            ig.claim(bits)
        end
        return true
    end

    -- P22 after dodge, dive, B and Y. The borrowed ground actions would read
    -- a ground mark here. Return only the normal and cancel commands used.
    function actions.airCommands(s, result)
        s.airNext = nil
        if ig.resume then return end
        local index = airAttack:get_data(nil)
        local open = ig.hunter:checkCancelMotion(index, false)
        if not open and not ig.hunter:checkPreCancelMotion(index) then
            s.airRT = nil
            return
        end
        if open and result:checkCancelCommand(59) then
            s.airNext = 30
            return nil, 59
        end
        if mark.enabled then
            local rt = s.airRT
            if not rt then
                rt = { time = 0 }
                s.airRT = rt
            end
            local held = result:checkKeepCommand(57)
            if held then
                if rt.up then rt.time = single(rt.time + single(ig.actor:get_Transform():get_DeltaTime() * single(1 / 60))) end
            else
                rt.up = true
            end
            local valid = rt.time > 0 and rt.time <= 0.2
            if valid then ig.hunter:onWeaponContinueFlag(96) end
            local released = valid and result:checkNormalCommand(29)
            if released then rt.pending = true end
            if not held then rt.time = 0 end
            if rt.pending and open then
                s.airNext = 32
                -- A buffered release was already consumed on the earlier tick.
                return released and 29, result:checkCancelCommand(63) and 63
            end
            if released then return 29 end
        end
        -- Retail's AIR block checks AIM_SP_B directly. Its flag table contains
        -- no WP10_DISABLE_AIR_AIM_ATTACK entry corresponding to Beta 231.
        if open and not s.aim and ig.aimCount < 3 and result:checkCancelCommand(63) then
            s.airNext = 25
            return nil, 63
        end
    end

    -- P22 is shared by the spin and ordinary fall. Keep the input kind
    -- only for a real spin departure, never for a rise, an aim or a landing.
    local function requestAir(layer, i, key)
        local spin = actions.spinAir[ig.mode] or (ig.spinFall and actions.spinAir[ig.spinFall.source])
        actions.requestNative(layer, 2, i)
        if spin and ig.expect then ig.expect.spinKey = key end
    end

    local function follow(layer, s)
        -- The first confirmed airborne sample and the HID-only path can
        -- reach the frame update without a preceding airborne command hook.
        if not s.readAir then actions.airCommands(s, ig.hunter:get_HunterContext():get_CommandResult()) end
        s.readAir = nil
        local a = s.attack
        if
            s.aim
            and a
            and ((a.key == "pair" and not ig.red) or (a.key == "charge" and not ig.hunter:checkWeaponContinueFlag(92)))
        then
            s.attack = nil
            a = nil
        end
        local dive = s.aim and a and (a.key == "pair" or a.key == "charge") and permits(a.key, s)
        if s.evade and ig.frame >= s.evade and not dive then
            local allowed = permits("evade", s)
            if allowed or not canBufferAim(s) then s.evade = nil end
            if allowed and enoughStamina() then
                requestAir(layer, 38, "evade")
                return true
            end
        end
        if not a then
            if s.airNext then
                requestAir(layer, s.airNext, "air")
                return true
            end
            return
        end
        if a.wait then
            local held = ig.buttons & ~(ig.locked or 0)
            if held == mask.B then return end
            if held ~= 0 then
                s.attack = nil
                return
            end
            a.wait = false
        end
        local elapsed = ig.frame - a.at
        if elapsed < 0 then elapsed = elapsed + (ig.clip == 190 and 52 or 30) end
        if ig.frame < a.open or elapsed < a.delay then return end
        local k = a.key
        local ready, pre = permits(k, s)
        if not ready then
            if not pre and not canBufferAim(s) then s.attack = nil end
            return
        end
        s.attack = nil
        if (k == "pair" and not ig.red) or (k == "charge" and not ig.hunter:checkWeaponContinueFlag(92)) then return end
        if k == "y" then
            requestAir(layer, ig.triple and 48 or 47, k)
        elseif k == "b" then
            requestAir(layer, ig.triple and 45 or 44, k)
        else
            requestAir(layer, 50, k)
        end
        return true
    end

    -- cBatonJHoldAttackLand reads the previous action's final parry callback.
    -- A polled parry state, an earlier success or a spin landing cannot qualify.
    local function riseResult()
        if ig.mode == 924 and ig.run.lift then return ig.run.riseResult end
        if ig.spinFall then return ig.spinFall.riseResult end
        if ig.expect then return ig.expect.riseResult end
        return ig.landResult
    end

    function actions.bindLanding()
        if ig.onParryHit and ig.onParrySuccess then
            local method = assert(sdk.find_type_definition("app.Wp10Action.cSelfJumpLand"):get_method("doUpdate"))
            assert(not method:is_static() and #method:get_param_types() == 0)
            local flag = sdk.find_type_definition("app.HunterDef.STATUS_FLAG"):get_field("HYPER_ARMOR"):get_data(nil)
            assert(flag == 8, "Unexpected retail landing status flag")
            sdk.hook(method, function(args)
                if not ig.ready or not ig.enabled or riseResult() ~= 3 or reframework:is_drawing_ui() then return end
                local action = sdk.to_managed_object(args[2])
                if action:get_Chara() ~= ig.hunter or ig.hunter:get_WeaponHandling() ~= ig.weapon then return end
                local id = ig.hunter:get_BaseActionController():get_CurrentActionID()
                if
                    sdk.get_native_field(id, AT, "_Category") == 2
                    and sdk.get_native_field(id, AT, "_Index") == 36
                    and ig.layerRef:get_MotionBankID() == 20
                    and ig.layerRef:get_MotionID() == 183
                then
                    -- Shared continue flags age out through cHunterStatus.update.
                    ig.hunter:onHunterStatusFlag(flag)
                end
            end, function(ret) return ret end)
        end
    end
    -- EX24 and the five spin finishes can only follow a real change of height.
    -- Confirm world height independently of the takeoff request.
    ig.connect[190] = { { 0, 10, 1, 0 } }

    local function requestLand(layer, source)
        local result = riseResult()
        actions.requestNative(layer, 2, 36)
        if ig.expect then
            ig.expect.landFrom, ig.expect.riseResult = source, result
            ig.hunter:get_HunterContext():get_NextActionArg():setMarkedWorldPos(ig.hunter:get_GroundInfo():get_field("Pos"))
        end
    end

    -- Both the pad hook and the frame update can see the landing first.
    function actions.syncLand()
        local fall = ig.spinFall
        local source = fall and fall.source or (ig.expect and ig.expect.landFrom) or (ig.run and ig.run.lift and ig.mode)
        local landing = ig.bank == 20 and ig.category == 2 and ig.actionIndex == 36
        if not landing or ig.clip ~= 183 then ig.landResult = nil end
        if ig.landFrom and (not landing or ig.clip ~= 183 or ig.frame >= 30) then ig.landFrom = nil end
        if not source or not landing then return end
        local result = riseResult()
        if ig.clip == 183 then
            ig.reset()
            ig.landResult = result
            if ig.frame >= 0 and ig.frame < 30 then ig.landFrom = source end
            note("Native confirmed 2/36 from EX" .. (source - 900) .. " F" .. ig.frame)
        elseif not ig.expect and ig.clip == (fall and fall.clip or ig.mode) then
            -- The controller may switch before layer 0. Never ask it to land twice.
            ig.reset()
            ig.expect =
                { 2, 36, srcCat = 2, srcIdx = 36, srcBank = 20, srcMid = ig.clip, landFrom = source, riseResult = result }
        end
    end

    function actions.observeLift(obj)
        if
            not actions.flying(ig.mode)
            or not actions.isHost()
            or ig.bank ~= 20
            or ig.clip ~= ig.mode
            or ig.frame + 3 < ig.prior
        then
            return
        end
        local run = ig.run
        if not run.originY then return end
        local landed = ig.hunter:get_Landed()
        -- Earlier ground traces reached a 0.05 peak even with Landed temporarily false.
        if not run.lift and landed == false and obj:get_Transform():get_Position().y - run.originY > 0.05 then
            run.lift = true
            note((ig.mode == 924 and "Rise" or "Spin") .. " airborne EX" .. (ig.mode - 900) .. " F" .. ig.frame)
        end
        if not run.lift then return end
        return landed
    end

    local function spinAirTick(layer, obj)
        actions.syncLand()
        local fall = ig.spinFall
        if fall then
            if ig.category ~= 2 or ig.actionIndex ~= fall.host or ig.bank ~= 20 or ig.clip ~= fall.clip then
                actions.stop(layer, "Air loop interrupted | " .. ig.status)
            elseif ig.hunter:get_Landed() then
                requestLand(layer, fall.source)
            else
                follow(layer, fall)
            end
            return true
        end
        local landed = actions.observeLift(obj)
        if landed == nil then return end
        if landed and ig.frame >= (ig.mode == 924 and 30 or 13) then
            requestLand(layer, ig.mode)
            return true
        end
        if not landed and follow(layer, ig.run) then return true end
        if not landed and ig.seen and ig.hunter:get_field("_HunterMotionSupporter"):isMotionEnd(0) then
            local loop = ({ [924] = 190, [941] = 190, [944] = 190, [947] = 190, [950] = 951, [953] = 954 })[ig.mode]
            if not actions.changeMotion(layer, loop, blend(loop, ig.mode, ig.frame)) then
                actions.stop(layer, "Air loop refused")
                return true
            end
            if layer:get_MotionID() == loop and layer:get_Frame() > 0 then layer:set_Frame(0.0) end
            note((ig.mode == 924 and "Rise" or "Spin") .. " loop EX" .. (ig.mode - 900) .. " -> 20/" .. loop)
            local source, a, result, rt = ig.mode, ig.run.attack, riseResult(), ig.run.airRT
            if a then
                a.delay = math.max(0, a.delay - (ig.frame - a.at))
                a.at, a.open = 0, 0
            end
            ig.reset()
            ig.spinFall = { clip = loop, source = source, host = ig.actionIndex, attack = a, riseResult = result, airRT = rt }
            return true
        end
    end

    -- One impulse per second clip, after the controller has resolved interruptions
    -- and before updateCore checks the stand state. Only the local base layer owns it.
    function actions.bindLaunch()
        local jumps = {
            [924] = { 0.0, 5.0, 3.8, 5.0 },
            [941] = { 0.0, 6.5, 0.0, 6.5 },
            [944] = { 0.0, 5.5, 3.0, 6.5 },
            [947] = { 0.0, 5.5, 3.0, 6.5 },
            [950] = { -1.0, 6.5, 3.0, 8.0 },
            [953] = { 1.0, 6.5, 3.0, 8.0 },
        }
        local function update()
            local fall = ig.spinFall
            local r = fall or ig.run
            local id = ig.hunter:get_BaseActionController():get_CurrentActionID()
            if
                not id
                or sdk.get_native_field(id, AT, "_Category") ~= 2
                or sdk.get_native_field(id, AT, "_Index") ~= (fall and fall.host or ig.hostIndex)
                or ig.layerRef:get_MotionBankID() ~= 20
                or ig.layerRef:get_MotionID() ~= (fall and fall.clip or ig.mode)
                or ig.playArea(ig.hunter) ~= ig.area
                or ig.hunter:get_WeaponHandling() ~= ig.weapon
            then
                return
            end
            if fall or r.launched then
                ig.hunter:toFly()
                return
            end
            if not r.originY then return end
            local axis = r.axis or ig.actor:get_Transform():get_AxisZ()
            local x, z = axis.x, axis.z
            local length = math.sqrt(x * x + z * z)
            assert(length > 0 and length < math.huge, "Invalid jump heading")
            local j = jumps[ig.mode]
            -- The previous implementation reused a managed parameter between
            -- attacks. Build, verify and consume this one in the same call.
            local param = assert(sdk.create_instance("app.cGravityJumpParam"))
            param:call(".ctor")
            param:set_field("_JumpVelocity", Vector3f.new(j[1], j[2], j[3]))
            param:set_field("_Gravity", j[4])
            param:set_field("_GravityRate", 1.0)
            local v = param:get_field("_JumpVelocity")
            assert(
                v.x == j[1]
                    and v.y == j[2]
                    and math.abs(v.z - j[3]) < 0.0001
                    and param:get_field("_Gravity") == j[4]
                    and param:get_field("_GravityRate") == 1,
                "Jump parameter mismatch"
            )
            r.launched = true
            ig.hunter:toFly()
            ig.hunter:call(
                "shootBodyHunterAxis(app.cGravityJumpParam, via.vec3, System.Single)",
                param,
                Vector3f.new(x, 0.0, z),
                -1.0
            )
            local speed = ig.hunter:get_GravityVelocity()
            local timer = ig.hunter:get_LandIgnoreTimer()
            local vx, vz = (j[1] * z + j[3] * x) / length, (j[3] * z - j[1] * x) / length
            -- The fourth old launch read back 141.42 horizontally. Reject a bad
            -- write here before the next gravity step can move the player.
            if
                not (
                    math.abs(speed.x - vx) < 0.001
                    and math.abs(speed.y - j[2]) < 0.001
                    and math.abs(speed.z - vz) < 0.001
                    and timer > 0
                )
            then
                ig.hunter:get_field("_GravityController"):clearVelocity()
                actions.stop(
                    ig.layerRef,
                    ("Jump velocity mismatch EX%d actual=%.4f,%.4f,%.4f timer=%.4f"):format(
                        ig.mode - 900,
                        speed.x,
                        speed.y,
                        speed.z,
                        timer
                    )
                )
                return
            end
            if ig.mode == 924 then ig.hunter:toFly() end
            note(
                ("EX%d lift request y=%.4f v=%.4f,%.4f,%.4f timer=%.4f"):format(
                    ig.mode - 900,
                    r.originY,
                    speed.x,
                    speed.y,
                    speed.z,
                    timer
                )
            )
        end
        -- execAction can switch hosts before the action update. Read the resulting
        -- action and motion together, including the second clip of the dive.
        local nativeGuard = { [267] = 22, [268] = 21, [350] = 50, [351] = 50, [352] = 51, [358] = 52 }
        local armor = sdk.find_type_definition("app.HunterDef.STATUS_FLAG"):get_field("HYPER_ARMOR"):get_data(nil)
        assert(armor == 8)
        -- HunterBasic._HyperArmor, exclusive ends. EX70 has a gap before the second hit.
        local armorFrames = {
            [267] = { 31, 39 }, [268] = { 31, 39 }, [350] = { 28, 37 },
            [908] = { 0, 84 }, [923] = { 16, 41 }, [924] = { 0, 21 },
            [956] = { 15, 51 }, [957] = { 16, 54 }, [970] = { 14, 27, 35, 45 },
        }
        local function defense(ctrl, incoming)
            local id = ctrl:get_CurrentActionID()
            if not id or sdk.get_native_field(id, AT, "_Category") ~= 2 or ig.layerRef:get_MotionBankID() ~= 20 then return end
            local index = sdk.get_native_field(id, AT, "_Index")
            local clip = ig.layerRef:get_MotionID()
            local fall, window = ig.spinFall, armorFrames[clip]
            local jumpLand = incoming and index == 36 and clip == 183
            local active = window and clip >= 900 and clip == ig.mode and index == ig.hostIndex
            local falling = fall and fall.source == 924 and clip == fall.clip and index == fall.host
            if not jumpLand and not active and not falling and nativeGuard[clip] ~= index then return end
            if ig.hunter:get_WeaponHandling() ~= ig.weapon or ig.playArea(ig.hunter) ~= ig.area then return end
            local diveLand = (clip == 352 or clip == 358) and ig.onParryHit and ig.onParrySuccess and ig.prevDiveParry == 3
            if incoming then
                local frame = ig.layerRef:get_Frame()
                if jumpLand then
                    if not (ig.onParryHit and ig.onParrySuccess and riseResult() == 3) then return end
                elseif window then
                    local first = frame >= window[1] and frame < window[2]
                    local second = window[3] and frame >= window[3] and frame < window[4]
                    if not first and not second then return end
                elseif not diveLand then
                    return
                end
                if not ig.hunter:checkHunterStatusFlag(armor) then
                    ig.hunter:onHunterStatusFlag(armor)
                    note(("Armor before damage 2/%d 20/%d F%.2f seq=%d"):format(index, clip, frame, meter.seq))
                end
                if jumpLand then return end -- cSelfJumpLand keeps the native damage rate.
            end

            -- cHunterStatus.update clears this nullable value. Retail applies it
            -- only with HYPER_ARMOR and gives the parry rate precedence.
            local status = ig.hunter:get_HunterStatus()
            local rate = status:get_OverwriteHyperArmorDamageReduceRate()
            rate:set_field("_HasValue", true)
            rate:set_field("_Value", 0.30)
            status:set_OverwriteHyperArmorDamageReduceRate(rate)
            if diveLand and not incoming then ig.hunter:onHunterStatusFlag(armor) end
        end

        -- A hit can arrive after the motion advances but before its status track
        -- runs. Check the live frame before retail queues damage. Keep its result.
        local hit = assert(sdk.find_type_definition("app.HunterCharacter"):get_method("evHit_Damage"))
        assert(not hit:is_static() and #hit:get_param_types() == 1)
        sdk.hook(hit, function(args)
            if not ig.ready or not ig.enabled or args[2] ~= sdk.to_ptr(ig.hunter) then return end
            if not reframework:is_drawing_ui() then guarded(defense, ig.baseController, true) end
        end, function(ret) return ret end)

        local exec = assert(sdk.find_type_definition("ace.cActionController"):get_method("execAction"))
        assert(not exec:is_static() and #exec:get_param_types() == 0)
        -- execAction also runs for unrelated actors. Filter before wrapping any object in Lua.
        sdk.hook(exec, function(args)
            if not ig.ready or not ig.enabled or args[2] ~= ig.baseControllerPtr then return end
            local st = thread.get_hook_storage()
            st.igBase = ig.baseController
            if ig.mode == 923 or actions.launches[ig.mode] then st.igWindup = ig.run.id end
            if actions.flying(ig.mode) or ig.spinFall then st.igTakeoff = ig.spinFall or ig.run end
        end, function(ret)
            if not ig.ready or not ig.enabled then return ret end
            local st = thread.get_hook_storage()
            if not st.igBase or st.igBase ~= ig.baseController or reframework:is_drawing_ui() then return ret end
            guarded(defense, st.igBase)
            if
                ig.ready
                and (actions.flying(ig.mode) or ig.spinFall)
                and (
                    st.igTakeoff == (ig.spinFall or ig.run)
                    or st.igWindup and ig.run and st.igWindup == ig.run.launchSource
                )
            then
                guarded(update)
            end
            return ret
        end)
    end

    -- Wait for the native controller before committing the requested motion.
    local function awaitHost(l)
        local c, i, n = table.unpack(ig.expect, 1, 3)
        if ig.expect.landFrom then
            if not actions.waitingForIntro() then
                ig.reset()
                note("Land request interrupted | " .. ig.status)
            end
            return
        end
        if ig.expect.realHold then
            awaitHold(l, n)
            return
        end
        if n == "pierce" then
            if not actions.waitingForIntro() then
                ig.reset()
                note("Pierce request interrupted | " .. ig.status)
            end
            return
        end
        if n == 931 then
            if
                ig.age <= 18
                and ig.bank == 20
                and ig.category == 2
                and ig.actionIndex == 31
                and ig.clip == 254
                and ig.frame >= 0
                and ig.frame < 8
            then
                actions.play(l, n)
                return
            end
            if not actions.waitingForIntro() then
                ig.reset()
                note("Mark request interrupted | " .. ig.status)
            end
            return
        end
        if n == 920 then
            if not ig.triple or ig.age > 18 then
                ig.reset()
                note("Spin expired | " .. ig.status)
                return
            end
            if
                ig.bank == 20
                and ig.category == 2
                and ig.actionIndex == 11
                and ig.clip == 260
                and ig.frame >= 0
                and ig.frame < 8
            then
                actions.play(l, 920)
                return
            end
            if not actions.waitingForIntro() then
                -- Leave a different native action or unexpected intro untouched.
                ig.reset()
                note("Spin interrupted | " .. ig.status)
            end
            return
        end
        if ig.expect.opening then
            if actions.isHold(n) then
                local entered = nativeHold()
                if entered and ig.boost > 0 then
                    actions.play(l, entered)
                    return
                end
                n = holdChoice()
                if not n then
                    ig.reset()
                    note("Hold expired | " .. ig.status)
                    return
                end
            end
            if
                actions.isHost()
                and ig.clip == 252
                and ig.frame < 12
                and (ig.expect.srcCat ~= 0 or ig.hunter:get_IsWeaponOn())
            then
                if ig.expect.srcCat == 0 then note("Sheathed host | " .. ig.status) end
                actions.play(l, n)
                return
            end
            if ig.expect.transition then
                if not actions.waitingForIntro() then
                    ig.reset()
                    note("Boost transition interrupted | " .. ig.status)
                end
                return
            end
            -- Run, dash and their stop clips can exchange places between
            -- input and confirmation. A different action still interrupts.
            local source = ig.expect.srcCat == 0 and actions.sheathed()
                or ig.category == ig.expect.srcCat and ig.actionIndex == ig.expect.srcIdx and ig.clip == ig.expect.srcMid
            if ig.expect.recenter then
                if idle() then
                    note("Ready again | " .. ig.status)
                    actions.requestNative(l, 2, 0, n)
                    if ig.expect then ig.expect.pass = 2 end
                    return
                end
            elseif lostOpening() and ig.age <= 10 and (not source or ig.expect.pass) then
                local pass = ig.expect.pass or 0
                if pass == 0 then
                    note("Delayed conflict | " .. ig.status)
                    actions.requestNative(l, 2, 0, n)
                    if ig.expect then ig.expect.pass = 1 end
                elseif pass == 1 and ig.age >= 2 then
                    note("Recenter once | " .. ig.status)
                    actions.requestNative(l, 1, 14, n)
                    if ig.expect then ig.expect.recenter = true end
                elseif pass == 2 then
                    ig.reset()
                    note("Host preempted again | " .. ig.status)
                end
                return
            end
            if not idle() and not actions.isHost() and not lostOpening() and not source then
                ig.reset()
                note("Opening interrupted | " .. ig.status)
                return
            end
            if ig.age > 18 then
                ig.reset()
                note("Action timeout | " .. ig.status)
            end
            return
        end
        if ig.expect.returning then
            if actions.confirmReturn() then return end
        elseif c == ig.category and i == ig.actionIndex then
            if n then
                actions.play(l, n)
                return
            else
                ig.reset()
                note("Native confirmed " .. c .. "/" .. i)
                return
            end
        end
        -- Accepted spin dives sometimes reached cFall instead of 2/50.
        -- A controller change can lead layer 0. Only carry across that
        -- specific transition, and never replay from another fall.
        if ig.expect.spinKey and ig.age <= 18 then
            local k = ig.expect.spinKey
            local fall = ig.category == 1 and ig.actionIndex == 43
            if not ig.hunter:get_Landed() and ig.bank == 20 then
                -- One airborne update of idle, walk or ground Y+B can precede cFall.
                -- Do not issue a request from any of these ground actions.
                if
                    ig.age == 1
                    and (
                        (
                            ig.category == 1
                            and (
                                (ig.actionIndex == 14 and ig.clip == 0)
                                or (ig.actionIndex == 15 and ig.clip == 33)
                                or (ig.actionIndex == 153 and ig.clip == 443)
                            )
                        )
                        or (k == "pair" and ig.category == 2 and ig.actionIndex == 22 and ig.clip == 267)
                    )
                then
                    return
                end
                if
                    ig.clip == ig.expect.srcMid
                    and (fall or (ig.category == ig.expect.srcCat and ig.actionIndex == ig.expect.srcIdx))
                then
                    return
                end
                if
                    fall
                    and ig.clip == 90
                    and (k ~= "pair" or ig.red)
                    and (k ~= "charge" or ig.hunter:checkWeaponContinueFlag(92))
                    and (k ~= "evade" or enoughStamina())
                    and permits(k)
                then
                    note(("Spin carry %d F%.2f %s -> 2/%d | %s"):format(ig.expect.srcMid, ig.expect.srcFrame, k, i, ig.status))
                    actions.requestNative(l, 2, i)
                    return
                end
            end
            ig.reset()
            note("Spin follow interrupted | " .. ig.status)
            return
        end
        if ig.age > 18 then
            ig.reset()
            note("Action timeout | " .. ig.status)
        end
        return
    end

    -- An interrupted clip stops the frame before input or landing decisions.
    local function updateClip(layer, obj)
        local clipEnding = false
        if not actions.isHost() then
            ig.reset()
            note("Native interruption | " .. ig.status)
            return
        end
        if ig.clip ~= ig.mode then
            if ig.seen or ig.age >= 4 then
                ig.reset()
                note("Clip interrupted | " .. ig.status)
            end
            return
        end
        if not ig.seen then
            local start = ig.run.start
            if ig.frame < start then
                local priorFrame = ig.frame
                layer:set_Frame(start + 0.0)
                ig.frame = layer:get_Frame()
                note(
                    string.format("Entry seek run=%d from=%.3f target=%.3f actual=%.3f", ig.run.id, priorFrame, start, ig.frame)
                )
            end
            ig.seen = true
            note("Observed " .. ig.mode .. " F" .. tostring(ig.frame))
            if ig.run.riseStart and combat.reserveRed then combat.reserveRed() end
        end
        if ig.frame + 3 < ig.prior or ig.age > 900 then
            actions.stop(layer, "Clip end")
            return
        end
        advance()
        if
            feedback.observe
            and not feedback.pathError
            and (
                ig.leadHosts[ig.mode]
                or ig.mode == 920
                or ig.mode == 923
                or ig.mode == 970
                or actions.launches[ig.mode]
                or actions.flying(ig.mode)
                or ig.mode == 971
                or ig.mode == 972
                or ig.mode == 931
            )
        then
            local ok, err = pcall(travel, obj)
            if not ok then
                feedback.pathError = true
                ig.run.travel = nil
                note("Travel unavailable " .. tostring(err))
            elseif not feedback.turnError then
                local sampled, reason = pcall(turnSample)
                if not sampled then
                    feedback.turnError = true
                    note("Turn unavailable " .. tostring(reason))
                end
            end
        end
        combat.updateKinsect()
        combat.watchShot()
        if ig.mode == 908 then
            for _, f in ipairs({ 22, 36, 51, 76 }) do
                if ig.prior < f and ig.frame >= f then note("EX8 window " .. f .. " | AttackPost total " .. ig.hits) end
            end
            -- Session 19 already shows the debit at F1. A request, the
            -- borrowed 2/0 intro or a stalled F0 is not a confirmed start.
            if not ig.active and ig.frame > 0 then
                ig.active = true
                combat.startBoost()
                ig.gauge = math.max(0, ig.gauge - cost)
                note("EX8 progress F" .. tostring(ig.frame) .. " | boost active | gauge " .. math.floor(ig.gauge))
            end
            if not ig.active and ig.age > 90 then
                actions.stop(layer, "EX8 stalled")
                return
            end
            if ig.prior < 60 and ig.frame >= 60 then note("EX8 reached F60") end
        end
        -- MotionConnect owns linked leads. doUpdate owns both launch windups.
        if actions.isHold(ig.mode) then
            clipEnding = ig.hunter:get_field("_HunterMotionSupporter"):isMotionEnd(0)
        elseif not actions.launches[ig.mode] and ig.mode ~= 923 and ig.mode ~= 970
            and ig.mode ~= 971 and ig.mode ~= 972 and not ig.leadHosts[ig.mode] then
            clipEnding = ig.frame >= actions.ends[ig.mode]
        end
        ui.updateFeedback()
        ig.prior = ig.frame
        return true, clipEnding
    end
    local function executeFollowUp(l, obj, target)
        if target == "slash" or target == "landSpin" then
            local dir = slashDirection()
            if not dir then
                ig.queued = nil
                note("No slash direction | " .. ig.status)
                return
            end
            -- P12 and P13 test back before P15. The two pierce states
            -- only have P15 (both moving cases request 2/8), then P17.
            if dir == 2 and not actions.isPierce(ig.mode) then
                target = "back"
            elseif target == "landSpin" then
                target = "spin"
            elseif dir == 1 or dir == 2 then
                target = "front"
            else
                target = "side"
            end
            note("Slash dir=" .. dir .. " target=" .. target .. " | " .. ig.status)
        end
        local charged, transition = ig.queued.charge, ig.queued.rule.transition
        ig.queued = nil
        if target == "pierce" then
            local selected, why = actions.pierceChoice()
            if selected and actions.order() and actions.isHost() and pierce.enabled then
                actions.requestNative(l, 2, 54, "pierce")
            else
                note("Pierce cancelled " .. tostring(why))
            end
        elseif target == "landRise" or target == "rise" then
            actions.play(l, 923, nil, charged)
        elseif target == "first" then
            -- P20 tests WALK at execution. Early boost holds go straight to P3.
            local walk = ig.mode == 920
                or actions.isPierce(ig.mode)
                or (actions.isHold(ig.mode) and (ig.boost <= 0 or ig.run.part == ig.holds[ig.mode].next))
            if walk and walking() then
                actions.requestNative(l, 2, ig.triple and 18 or 17)
            else
                actions.requestNative(l, 2, ig.triple and 5 or 0)
            end
        elseif target == "second" then
            if walking() then
                actions.requestNative(l, 2, ig.triple and 20 or 19)
            else
                actions.requestNative(l, 2, ig.triple and 6 or 1)
            end
        elseif target == "third" then
            actions.requestNative(l, 2, ig.triple and 7 or 2)
        elseif target == "front" then
            actions.requestNative(l, 2, 8)
        elseif target == "back" then
            actions.requestNative(l, 2, 9)
        elseif target == "side" then
            actions.requestNative(l, 2, ig.triple and 10 or 3)
        elseif target == "markB" then
            if ig.triple then
                spinFinish(l, obj)
            else
                actions.requestNative(l, 2, 4)
            end
        elseif target == "upper" then
            actions.requestNative(l, 2, 12)
        elseif target == "finish" then
            -- EX20 ends at P44. Only EX31 can continue into P16 here.
            if ig.triple then spinFinish(l, obj) end
        elseif target == "spin" then
            if ig.triple and ig.boost > 0 then
                -- Let the retail spin own its own native pass event, not the first Y attack.
                if ig.category == 2 and ig.actionIndex == 11 then
                    actions.play(l, 920)
                else
                    actions.requestNative(l, 2, 11, 920)
                end
            else
                actions.requestNative(l, 2, ig.triple and 11 or 4)
            end
        elseif actions.isHold(target) and holdEntry(l, target, charged) then
            return
            -- Leave the retail charge action before another boost. Its parry
            -- state resets on entry, not when layer 0 changes animation.
        elseif target == 908 and ig.category == 2 and (ig.actionIndex == 21 or ig.actionIndex == 22 or ig.mode == 962) then
            actions.requestNative(l, 2, 0, 908)
        elseif not ig.mode and actions.isHost() and openingTarget(target) then
            actions.play(l, target)
        elseif not ig.mode then
            actions.requestNative(l, 2, 0, target)
            if ig.expect then ig.expect.transition = transition end
        else
            actions.play(l, target)
        end
    end

    -- A consumed command ends this update, even when it cancels instead of playing.
    local function dispatchQueued(layer, obj, now)
        if not ig.mode and actions.isHold(ig.queued.rule[4]) and nativeHold() and ig.boost > 0 then
            actions.play(layer, nativeHold())
            return true
        end
        if ig.queued.fromDraw then
            if not idle() and (not actions.drawing() or ig.bank ~= 20) then
                ig.queued = nil
                return true
            end
            if actions.drawing() and ig.frame < (ig.clip == 1 and 56 or 1) then
                ig.queued.wait = (ig.queued.wait or 0) + 1
                if ig.queued.wait > 180 or (ig.buttons ~= 0 and not ig.locked) then ig.queued = nil end
                return true
            end
            -- Draw has finished or just crossed the current clip's release.
            -- Never carry the F56 requirement into 20/0 or a fresh attack.
            ig.queued.rule = { 0, 0, 99999, 908 }
        end
        local e = ig.queued.rule
        local target = e[4]
        if actions.isHold(target) then target = holdChoice(ig.queued.charge) end
        local bound = ig.queued.c == 2 or (ig.queued.c == 1 and commonBoost[ig.queued.i * 1000 + ig.queued.src])
        local changed = bound
            and (
                ig.bank ~= 20
                or ig.queued.c ~= ig.category
                or ig.queued.i ~= ig.actionIndex
                or ig.queued.src ~= ig.clip
                or ig.frame + 3 < ig.queued.at
            )
        local canDraw = actions.drawing() and ig.queued.key == "boost" and ig.bank == 20 and (ig.clip == 0 or ig.frame >= 56)
        local held = ig.buttons & ~(ig.locked or 0)
        -- When P18 masks B, ONCE still needs the actual release.
        if ig.queued.aimTrigger then held = held | (ig.buttons & mask.B) end
        local upper = actions.canUpper(e)
        if (ig.queued.markB or ig.queued.waitB) and not ig.queued.released then
            if held ~= 0 and held ~= mask.B then
                target = nil
            elseif ig.queued.markB and now - ig.queued.markB > 0.2 then
                if not (upper and ig.queued.aimTrigger) then target = nil end
            elseif held == 0 then
                ig.queued.released = true
            end
        end
        if ig.queued.charge and not ig.hunter:checkWeaponContinueFlag(92) then target = nil end
        -- P16 and P12 use the same ONCE input. Check boost again at execution.
        if target == "spin" and actions.isHold(ig.mode) and ig.boost <= 0 then target = "slash" end
        -- Select P18 before P12 (EX56) or P13/P16 (rise landing) at execution.
        if target and upper and (ig.queued.aimTrigger or ig.queued.released) then
            target = "upper"
        end
        local keep, ready
        if not changed then keep, ready = actions.windowOpen(e, ig.frame, target == "upper", true) end
        local delay = ig.queued.chordUntil
        if delay and ig.frame < delay then ready = false end
        if ig.queued.tap then
            if
                changed
                or not ig.triple
                or not keep
                or ig.bank ~= 20
                or ig.category ~= 2
                or ig.actionIndex ~= 11
                or ig.clip ~= 260
            then
                ig.queued = nil
            elseif not ig.queued.released then
                if held ~= 0 and held ~= mask.B or ig.frame - ig.queued.at > 12 or now - ig.queued.tap > 0.20 then
                    ig.queued = nil
                elseif held == 0 then
                    ig.queued.released = true
                end
            end
            if ig.queued and ig.queued.released and ready then
                note("Spin triple tap | " .. ig.status)
                spinFinish(layer, obj)
            end
            return true
        end
        if
            (not ig.mode and not idle() and not routeSource() and not canDraw)
            or changed
            or not keep
            or not target
            or ((target == "rise" or target == "landRise") and not ig.red)
            or (target == 908 and ig.gauge < cost)
        then
            if ig.queued.key == "boost" then
                note(("Boost dropped from %d/%d clip=%d F%.2f open=%d gauge=%d | %s"):format(
                    ig.queued.c, ig.queued.i, ig.queued.src, ig.queued.at, e[2], math.floor(ig.gauge), ig.status
                ))
            end
            ig.queued = nil
        elseif
            ready
            and (target == "upper" or not (ig.queued.markB or ig.queued.waitB) or ig.queued.released)
        then
            executeFollowUp(layer, obj, target)
            return true
        end
    end

    function actions.update(layer, obj, dt, now, boostAtEntry)
        if combat.passiveUpdate(layer, dt) then return end
        if ig.toggleTick(layer, dt) or spinAirTick(layer, obj) then return end
        local aim = aimSource()
        if aim then
            follow(layer, aim)
            return
        end
        actions.observeLink()
        actions.adoptMark(layer)
        if ig.mode == 970 and ig.bank == 20 and ig.clip == 923 and actions.isHost() then
            actions.play(layer, 923)
        end
        -- A native charge release has its own eligibility checks. Only take over a
        -- fresh 2/21 or 2/22 entry. No second input and no simulated charge timer.
        local enteredHold = nativeHold()
        local freshHold = enteredHold and enteredHold ~= ig.lastNativeHold
        ig.lastNativeHold = enteredHold
        if pierceEntry(layer) then return end
        if
            freshHold
            and not ig.passive
            and not ig.expect
            and ig.boost > 0
            and (
                not ig.mode and not ig.pressed and not ig.queued
                or ig.chargeOpen[ig.mode]
                    and (not ig.pressed or ig.pressed.charge)
                    and (not ig.queued or ig.queued.waitB or ig.queued.charge)
            )
        then
            note("Native hold EX" .. (enteredHold - 900) .. " | " .. ig.status)
            actions.play(layer, enteredHold, nil, true)
            return
        end
        if markingTick(layer) then return end
        if not ig.passive and retailSpin(layer, boostAtEntry) then return end
        ig.age = ig.age + 1
        if ig.expect then return awaitHost(layer) end

        local clipEnding = false
        if ig.mode then
            local playing
            playing, clipEnding = updateClip(layer, obj)
            if not playing then return end
        end
        if ig.pressed then
            local e = ig.pressed
            ig.pressed = nil
            if not ig.mode and e.key == "pair" and actions.isHold(e.rule[4]) and nativeHold() and ig.boost > 0 then
                actions.play(layer, nativeHold())
                return
            end
            -- P47 belongs to the movement transition. A new action cancels it.
            if not ig.mode and not e.fromDraw and not e.rule.transition
                and openingTarget(e.rule[4]) and e.openAtPress and not e.chordUntil and lostOpening() then
                actions.requestNative(layer, 2, 0, e.rule[4])
                return
            end
            if not ig.mode and e.rule[4] == "sheathed" then
                if not (actions.sheathed() or actions.drawing() or idle()) then return end
                note("Sheathed input | " .. ig.status)
                actions.requestNative(layer, 2, 0, 908)
                return
            end
            if ig.mode or idle() or routeSource() or (actions.drawing() and e.key == "boost") then ig.queued = e end
        end
        if ig.queued and dispatchQueued(layer, obj, now) then return end
        -- The retail W19 branch owns movement and aim walk.
        if ig.mode and clipEnding and not ig.run.lift then
            if actions.isHost() then
                actions.requestNative(layer, 1, 14)
            else
                actions.stop(layer, "Ready")
            end
        end
    end
end
