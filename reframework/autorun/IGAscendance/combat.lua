-- Weapon resources, combat events and kinsect behavior.
return function(ig)
    local actions, combat, ui = ig.actions, ig.combat, ig.ui
    local AT, mask, meter, gain = ig.actionType, ig.mask, ig.meter, ig.gain
    local feedback, mark, pierce, cost = ig.feedback, ig.mark, ig.pierce, ig.cost
    local note, single, guarded = ig.note, ig.single, ig.guarded

    -- Boost timer, extracts and hit accounting
    function combat.startBoost()
        gain.limit, gain.extensions = 24, 0
        ig.boost, ig.cool = gain.limit, 1.25
    end

    -- MotionConnect can switch layer 0 before the next frame callback adopts the target.
    local function linkedSpin()
        return ig.spinIntro and ig.spinIntro.clip and ig.layerRef:get_MotionBankID() == 20 and ig.layerRef:get_MotionID() == 920
    end

    function combat.boosting()
        return ig.boost > 0 or (ig.mode == 920 and actions.liveFrame() ~= nil) or linkedSpin() or actions.keepsPierce()
    end
    -- HunterBasic02 sets BoostTimerDecreaseRate to zero on these bank 20 clips.
    local pausedBoost = { [461] = 130, [468] = 91, [660] = 175, [663] = 52 }

    function combat.updateBoost(dt, area)
        -- A spin can start with Boost active and zero time remaining.
        local boostAtEntry = ig.boost > 0
        local keeping = ig.mode == 920 or actions.keepsPierce()
        -- Gauge recovery starts on the first update that begins outside Boost.
        local wasOff = ig.boost <= 0 and not keeping and not (ig.run and ig.run.emptySpin)
        if ig.run and ig.run.emptySpin and ig.seen then ig.run.emptySpin = nil end
        ig.weapon = ig.hunter:get_WeaponHandling()
        if ig.evade or ig.evadeBonus then
            -- updateEnemyStepCount keeps the bonus through the successful
            -- dodge itself, advancing slash landing, and both dive landings.
            local landing = ig.category == 2 and (ig.actionIndex == 49 or ig.actionIndex == 51 or ig.actionIndex == 52)
            local won = ig.category == 2 and ig.actionIndex == 38 and ig.evade and ig.evade.won
            if
                ig.weapon ~= ig.boundWeapon
                or ig.bank ~= 20
                or ig.hunter:checkHunterContinueFlag(92)
                or (not landing and not won and ig.hunter:get_StandState() ~= 1)
            then
                combat.endEvade(true)
            elseif ig.category ~= 2 or ig.actionIndex ~= 38 then
                combat.endEvade(false)
            end
        end
        local stopped = ig.bank == 20 and pausedBoost[ig.clip]
        -- cAimAttack and its airborne subclass pause only after a qualifying hit.
        local aimHit = ig.bank == 20
            and ig.category == 2
            and ((ig.actionIndex == 23 and ig.clip == 460) or (ig.actionIndex == 25 and (ig.clip == 466 or ig.clip == 467)))
            and ig.weapon:get_field("IsAimAttackHitted") == true
        if ig.mode ~= 908 and not aimHit and not (stopped and ig.frame >= 0 and ig.frame <= stopped) then
            ig.boost = ig.boost - dt
            if not keeping and not (ig.spinIntro and ig.spinIntro.clip) and not (ig.expect and ig.expect[3] == 920) then
                ig.boost = math.max(0, ig.boost)
            end
        end
        ig.cool = ig.cool - dt
        if area == "training" and ig.autoRefill and ig.cool < 0 and not ig.mode and not ig.expect and ig.gauge < 600 then
            ig.gauge = 600
            note("Practice refill")
        elseif wasOff and ig.gauge < 600 and not ig.expect and ig.mode ~= 908 and not ig.spinIntro then
            -- Only the OFF state recharges.
            -- Retail CONTINUE_FLAG values differ from the beta indices.
            local inCombat = ig.hunter:checkHunterContinueFlag(257) and not ig.hunter:checkHunterContinueFlag(283)
            -- The 1.05 angry-boss modifier also requires an eligible enemy.
            -- A training target and a hunter flag alone do not establish that.
            ig.gauge = math.min(600, ig.gauge + (inCombat and 4 or 1) * dt)
        end
        return boostAtEntry
    end

    local function triple(w)
        if not w then return false end
        local ok, v = pcall(function() return w:get_IsTrippleUp() end)
        if ok and v ~= nil then return v == true or v == 1 end
        local t = w:get_field("TrippleUpTimer")
        if t and type(t) ~= "number" then t = t:get_field("_Value") end
        return (tonumber(t) or 0) > 0
    end

    function combat.readExtracts()
        ig.triple = triple(ig.weapon)
        ig.red = ig.triple
        if not ig.red and ig.weapon then
            local ok, value = pcall(function() return ig.weapon:get_IsRed() end)
            ig.red = ok and (value == true or value == 1)
        end
    end
    -- 2/66 reserves red once on entry. Only the local handler's native extract
    -- updates count, including skill scaling and pauses between motion clips.
    local redDuration = 20.0
    function combat.bindExtracts()
        local setter
        local function value(timer) return timer:get_field("_Value") end
        local function set(timer, v) setter:call(timer, v, false) end
        local function reserve()
            local action = ig.hunter:get_BaseActionController():get_CurrentActionID()
            if
                not action
                or sdk.get_native_field(action, AT, "_Category") ~= 2
                or sdk.get_native_field(action, AT, "_Index") ~= ig.hostIndex
                or not actions.liveFrame()
            then
                return
            end
            ig.run.riseStart = nil
            if ig.redWait then return end
            local timers = ig.weapon:get_field("ExtractTimer")
            local r, w, o = timers:get_element(0), timers:get_element(1), timers:get_element(2)
            local t = ig.weapon:get_field("TrippleUpTimer")
            local rv, wv, ov, tv = value(r), value(w), value(o), value(t)
            if rv <= 0 then return end
            local full = wv > 0 and ov > 0
            local wait = { red = r, white = w, orange = o, clock = full and t or r, remaining = redDuration }
            set(r, redDuration)
            if full then
                local carry = math.max(redDuration, tv)
                set(o, carry)
                set(w, carry)
                set(t, redDuration)
                wait.carry = carry
            else
                if ov > 0 and ov < redDuration then set(o, redDuration) end
                if wv > 0 and wv < redDuration then set(w, redDuration) end
            end
            ig.redWait = wait
            note("Red reserve start EX" .. (ig.mode - 900) .. " full=" .. tostring(full))
        end
        local function guard(fn, ...)
            local ok, err = pcall(fn, ...)
            if not ok then
                ig.redWait, combat.reserveRed = nil, nil
                ig.reserveError = "Red reserve unavailable " .. tostring(err)
                if ig.ready then note(ig.reserveError) end
            end
        end
        local function receive(args)
            local wait = ig.redWait
            local color = sdk.to_int64(args[3]) & 0xffffffff
            if color == 0 then
                -- Retail ignores all extracts while triple is active. Open only
                -- the red slot so the same native pickup refills all four timers.
                if wait.carry then set(wait.red, 0.0) end
            elseif wait.carry or not ((color == 1 and value(wait.orange) > 0) or (color == 2 and value(wait.white) > 0)) then
                return
            end
            ig.redWait = nil
            note("Red reserve refresh color=" .. color)
        end
        local function before()
            local wait = ig.redWait
            local v = value(wait.clock)
            if v <= 0 or value(wait.red) <= 0 then
                ig.redWait = nil
                note("Red reserve cleared externally")
                return
            end
            thread.get_hook_storage().igRedBefore = v
        end
        local function after(v)
            local wait = ig.redWait
            wait.remaining = wait.remaining - (v - value(wait.clock))
            if wait.remaining > 0 then return end
            wait.spent = true
            ig.redWait = nil
            -- Retail clears all colors on triple expiry. The source instead
            -- spends red and charges white and orange against the frozen time.
            if wait.carry then set(wait.red, 0.0) end
            for _, timer in ipairs({ wait.orange, wait.white }) do
                set(timer, math.max(0.0, (wait.carry or value(timer)) - redDuration))
            end
            note("Red reserve spent white=" .. value(wait.white) .. " orange=" .. value(wait.orange))
        end
        local function mine(args)
            local enter = ig.run and ig.run.riseStart and combat.reserveRed
            if not (ig.redWait or enter) or not ig.ready or not ig.enabled or sdk.to_managed_object(args[2]) ~= ig.weapon then
                return
            end
            -- A pickup or timer update can be the first confirmation after changeMotion.
            if enter then enter() end
            return ig.redWait
        end
        guard(function()
            assert(thread and thread.get_hook_storage, "extract timer hook storage")
            local td = sdk.find_type_definition("app.cHunterWp10Handling")
            local update = td:get_method("updateExtractTimer")
            local get = td:get_method("getExtract")
            setter = sdk.find_type_definition("app.cValueHolderF"):get_method("set")
            assert(
                not setter:is_static()
                    and #setter:get_param_types() == 2
                    and setter:get_param_types()[1]:get_full_name() == "System.Single"
                    and setter:get_param_types()[2]:get_full_name() == "System.Boolean",
                "extract setter"
            )
            assert(
                not update:is_static()
                    and #update:get_param_types() == 1
                    and not get:is_static()
                    and #get:get_param_types() == 1,
                "extract methods"
            )
            sdk.hook(get, function(args)
                if mine(args) then guard(receive, args) end
            end, function(ret) return ret end)
            sdk.hook(update, function(args)
                if mine(args) then guard(before) end
            end, function(ret)
                if ig.redWait then
                    local v = thread.get_hook_storage().igRedBefore
                    if v then guard(after, v) end
                end
                return ret
            end)
            function combat.reserveRed() guard(reserve) end
        end)
    end
    -- MotionConnect can enter EX23 before on_frame adopts it. Both contact
    -- callbacks need the live clip while the charge and result still belong to EX70.
    local function contactFrame()
        if ig.mode == 970 and ig.layerRef:get_MotionBankID() == 20 and ig.layerRef:get_MotionID() == 923 then
            return ig.layerRef:get_Frame(), 923
        end
        return actions.liveFrame(), ig.mode
    end
    -- Observe the actual melee result. Do not award a parry just for entering a window.
    local function observeParryEvent(name, arity)
        local td = sdk.find_type_definition("app.cHunterWeaponHandlingBase")
        local fn = td:get_method(name)
        if not fn or fn:is_static() then return end
        local p = fn:get_param_types()
        if #p ~= arity or not p[1]:get_full_name():find("PARRY_STATE", 1, true) then return end
        if
            p[1]:get_field("WAIT"):get_data(nil) ~= 1
            or p[1]:get_field("SUCCESS"):get_data(nil) ~= 3
            or p[1]:get_field("RECOIL"):get_data(nil) ~= 4
            or (arity == 3 and p[2]:get_full_name() ~= "via.GameObject")
        then
            return
        end
        sdk.hook(fn, function(args)
            local r = ig.run
            if not ig.weapon or not ig.ready or not ig.enabled then return end
            local ok, err = pcall(function()
                if sdk.to_managed_object(args[2]) ~= ig.weapon then return end
                local state = sdk.to_int64(args[3]) & 0xffffffff
                local id = ig.hunter:get_BaseActionController():get_CurrentActionID()
                local index = id and sdk.get_native_field(id, AT, "_Category") == 2 and sdk.get_native_field(id, AT, "_Index")
                local at, clip = contactFrame()
                if index == 50 or not at then
                    local fall = ig.spinFall
                    local layer = ig.layerRef
                    if index == 50 then
                        ig.diveParry = state
                    elseif fall and fall.source == 924 and index == fall.host
                        and layer:get_MotionBankID() == 20 and layer:get_MotionID() == fall.clip then
                        fall.riseResult = state
                    end
                    if index and state > 0 then
                        note(("Parry event 2/%d %d/%d F%.2f event=%s state=%s seq=%d"):format(
                            index, layer:get_MotionBankID(), layer:get_MotionID(), layer:get_Frame(),
                            name, ig.parryNames[state] or state, meter.seq
                        ))
                    end
                    return
                end
                if clip == 970 or clip == 923 or clip == 924 then
                    if index ~= ig.hostIndex then return end
                    r.riseResult = state
                end
                if not ig.parryNames[state] or state == 0 then return end
                -- WAIT carries the other object. The later result has only
                -- a state, so report the last observed WAIT, not a target match.
                if state == 1 then
                    if name ~= "onParryHit" then return end
                    local other = sdk.to_managed_object(args[4])
                    r.wait = string.format(
                        " waitRun=%d waitEX=%d waitF=%.2f waitTag=%s",
                        r.id,
                        clip - 900,
                        at,
                        tostring(other and other:get_TagValue())
                    )
                end
                r.lastParry = state
                if state == 3 then r.parryWon = true end
                r.parryFresh = true
                note(
                    string.format(
                        "Parry event run=%d ex=%d F%.2f event=%s state=%s%s",
                        r.id,
                        clip - 900,
                        at,
                        name,
                        ig.parryNames[state],
                        r.wait or ""
                    )
                )
                if name == "onParrySuccess" or state >= 3 then r.wait = nil end
            end)
            if not ok then note("Parry observer unavailable " .. tostring(err)) end
        end, function(ret) return ret end)
        return true
    end

    function combat.bindParry()
        for name, arity in pairs({ onParryHit = 3, onParrySuccess = 1 }) do
            local ok, result = pcall(observeParryEvent, name, arity)
            ig[name] = ok and result == true
        end
    end

    local function impactFields(info, attack)
        if not attack then return "" end
        local value = ""
        local ok, kind = pcall(function() return attack:get_HitStopTypeFixed() end)
        if ok and type(kind) == "number" then value = value .. " stopFixed=" .. tostring(kind & 0xffffffff) end
        local victim = info:get_DamageData()
        if victim and victim:get_type_definition():get_full_name() == "app.cDamageParamEm" then
            local target = victim:get_field("UniqueIndex")
            if type(target) == "number" then value = value .. " target=" .. tostring(target) end
            local a, b = attack:get_field("_IsSensor"), victim:get_field("IsSensorCollision")
            if a == false and b == false then
                -- Snapshot the target-side result now. Do not retain a pooled object or
                -- use a reported damage value to grant gauge or apply another hit.
                value = value .. " contact=body"
                local result = victim:get_field("FinalDamage")
                local response = victim:get_field("HitResponse")
                if type(result) == "number" and result >= 0 and result < math.huge then
                    value = value .. string.format(" final=%.9g", result)
                end
                if math.type(response) == "integer" then value = value .. " response=" .. response end
            elseif a == true or b == true then
                value = value .. " contact=sensor"
            end
        end
        return value
    end
    -- Resource 0. HitInfo._Index is the RCOL entry, not the RSZ object index.
    -- Columns: request, base attack, action value, sensor, gauge rate, boost rate, boost attack.
    local extraParam = {
        [7] = { 7, 26, 3, 0, 0.1, 0.2, 0 },
        [22] = { 22, 22, 1, 0, 0.1, 0.2, 0 },
        [23] = { 23, 48, 1, 0, 0.1, 0.2, 0 },
        [26] = { 27, 5, 0, 0, 0.1, 0.2, 0 },
        [104] = { 900, 10, 0, 0, 0.1, 0.2, 0 },
        [105] = { 901, 38, 2, 0, 0.1, 0.2, 0 },
        [106] = { 902, 24, 2, 0, 0.1, 0.2, 0 },
        [107] = { 903, 56, 2, 0, 0.1, 0.2, 0 },
        [108] = { 904, 42, 1, 0, 0.1, 0.2, 0 },
        [109] = { 905, 63, 1, 0, 0.1, 0.2, 0 },
        [110] = { 906, 16, 0, 0, 0.1, 0.2, 1 },
        [111] = { 907, 18, 0, 0, 0.1, 0.2, 1 },
        [112] = { 908, 20, 0, 0, 0.1, 0.2, 1 },
        [113] = { 909, 43, 0, 0, 0.1, 0.2, 1 },
        [114] = { 910, 10, 0, 0, 0.1, 0.2, 1 },
        [115] = { 911, 12, 0, 0, 0.1, 0.2, 1 },
        [116] = { 912, 14, 0, 0, 0.1, 0.2, 1 },
        [117] = { 913, 18, 0, 0, 0.1, 0.2, 1 },
        [118] = { 914, 29, 0, 0, 0.1, 0.2, 0 },
        [119] = { 915, 18, 0, 0, 0.1, 0.2, 0 },
        [120] = { 916, 16, 0, 0, 0.1, 0.2, 0 },
        [121] = { 917, 12, 0, 0, 0.1, 0.2, 0 },
        [122] = { 918, 25, 0, 0, 0.1, 0.2, 0 },
        [123] = { 919, 32, 0, 0, 0.1, 0.2, 0 },
        [124] = { 920, 3, 0, 0, 0.1, 0.2, 0 },
        [125] = { 921, 4, 0, 0, 0.1, 0.2, 0 },
        [126] = { 922, 4, 0, 0, 0.1, 0.2, 0 },
        [127] = { 923, 5, 0, 0, 0.1, 0.2, 0 },
        [128] = { 924, 18, 0, 0, 0.1, 0.2, 0 },
        [129] = { 925, 18, 0, 0, 0.1, 0.2, 0 },
        [130] = { 926, 18, 0, 0, 0.1, 0.2, 0 },
        [131] = { 927, 18, 0, 0, 0.1, 0.2, 0 },
        [132] = { 928, 24, 0, 0, 0.1, 0.2, 0 },
        [133] = { 929, 24, 0, 0, 0.1, 0.2, 0 },
        [134] = { 930, 35, 0, 0, 0.1, 0.2, 0 },
        [135] = { 931, 16, 0, 0, 0.1, 0.2, 0 },
        [136] = { 932, 21, 0, 0, 0.1, 0.2, 0 },
        [137] = { 933, 48, 0, 0, 0.1, 0.2, 0 },
        [138] = { 934, 24, 3, 0, 0.1, 0.2, 0 },
        [139] = { 935, 15, 0, 0, 0.1, 0.2, 0 },
        [140] = { 936, 18, 0, 0, 0.1, 0.2, 0 },
        [141] = { 937, 35, 0, 0, 0.1, 0.2, 0 },
        [142] = { 938, 22, 0, 0, 0.1, 0.2, 0 },
        [143] = { 939, 36, 0, 0, 0.1, 0.2, 0 },
        [144] = { 940, 0, 4, 1, 0.1, 0.2, 0 },
        [145] = { 941, 23, 0, 0, 0.1, 0.2, 0 },
        [146] = { 942, 35, 0, 0, 0.1, 0.2, 0 },
        [147] = { 943, 32, 0, 0, 0.1, 0.2, 0 },
        [148] = { 944, 12, 0, 0, 0.1, 0.2, 0 },
        [149] = { 945, 23, 0, 0, 0.1, 0.2, 0 },
        [150] = { 946, 10, 0, 0, 0.1, 0.2, 0 },
        [151] = { 947, 14, 0, 0, 0.1, 0.2, 0 },
        [152] = { 948, 10, 0, 0, 0.1, 0.2, 0 },
        [153] = { 949, 14, 0, 0, 0.1, 0.2, 0 },
    }
    ig.windows = {
        [908] = {
            { 22, 35, 906, 16.0, 0.0, 24146 },
            { 36, 50, 907, 18.0, 0.0, 3933786624 },
            { 51, 65, 908, 20.0, 0.0, 3933786624 },
            { 76, 83, 909, 43.0, 0.0, 15061 },
            { 22, 35, 910, 10.0, 150.0, 3933786624 },
            { 36, 50, 911, 12.0, 75.0, 3933786624 },
            { 51, 65, 912, 14.0, 75.0, 3933786624 },
            { 76, 83, 913, 18.0, 100.0, 3933786624 },
        },
        [910] = {
            { 20, 28, 916, 16.0, 0.0, 16322 },
            { 40, 51, 917, 12.0, 0.0, 6566 },
            { 52, 66, 918, 25.0, 0.0, 6566 },
            { 83, 93, 919, 32.0, 0.0, 15055 },
            { 21, 28, 920, 3.0, 0.0, 16322 },
            { 41, 51, 921, 4.0, 0.0, 24146 },
            { 54, 59, 922, 4.0, 0.0, 24146 },
            { 84, 93, 923, 5.0, 0.0, 24146 },
        },
        [915] = { { 32, 48, 914, 29.0, 0.0, 24146 } },
        [916] = { { 32, 48, 914, 29.0, 0.0, 24146 } },
        [920] = { { 23, 32, 901, 38.0, 0.0, 17094 }, { 51, 63, 902, 24.0, 0.0, 17089 }, { 74, 81, 903, 56.0, 0.0, 30010 } },
        [923] = {
            { 16, 25, 943, 32.0, 0.0, 16322 },
            { 30, 41, 944, 12.0, 0.0, 16322 },
            { 44, 53, 945, 23.0, 0.0, 16322 },
            { 17, 26, 946, 10.0, 60.0, 31722 },
            { 31, 40, 946, 10.0, 60.0, 31722 },
            { 16, 28, 947, 14.0, 90.0, 31010 },
            { 30, 42, 947, 14.0, 90.0, 31010 },
        },
        [924] = {
            { 0, 5, 915, 18.0, 0.0, 17089 },
            { 9, 15, 925, 18.0, 0.0, 17089 },
            { 15, 21, 926, 18.0, 0.0, 17089 },
            { 29, 37, 927, 18.0, 0.0, 17089 },
            { 6, 10, 928, 24.0, 0.0, 25603 },
            { 21, 29, 929, 24.0, 0.0, 25603 },
            { 0, 12, 948, 10.0, 60.0, 31722 },
            { 0, 29, 949, 14.0, 90.0, 31010 },
            { 3, 7, 924, 18.0, 0.0, 17089 },
        },
        [930] = { { 37, 42, 27, 5.0, 0.0, 3933786624 } },
        [931] = {
            { 26, 29, 900, 10.0, 0.0, 3933786624 },
            { 44, 49, 941, 23.0, 0.0, 3933786624 },
            {
                54,
                60,
                942,
                35.0,
                0.0,
                3261722752,
            },
        },
        [932] = { { 31, 39, 27, 5.0, 0.0, 3933786624 } },
        [933] = { { 32, 42, 27, 5.0, 0.0, 3933786624 } },
        [934] = { { 25, 33, 27, 5.0, 0.0, 3933786624 } },
        [940] = { { 14, 25, 904, 42.0, 0.0, 17089 } },
        [941] = { { 0, 15, 905, 63.0, 0.0, 30010 } },
        [943] = { { 14, 25, 904, 42.0, 0.0, 17089 } },
        [944] = { { 1, 12, 905, 63.0, 0.0, 30010 } },
        [946] = { { 14, 22, 904, 42.0, 0.0, 17089 } },
        [947] = { { 0, 15, 905, 63.0, 0.0, 30010 } },
        [949] = { { 14, 22, 904, 42.0, 0.0, 17089 } },
        [950] = { { 0, 15, 905, 63.0, 0.0, 30010 } },
        [952] = { { 14, 22, 904, 42.0, 0.0, 17089 } },
        [953] = { { 0, 15, 905, 63.0, 0.0, 30010 } },
        [956] = {
            { 17, 36, 930, 35.0, 0.0, 19631 },
            { 44, 55, 931, 16.0, 0.0, 24146 },
            { 66, 73, 932, 21.0, 0.0, 16322 },
            { 76, 86, 932, 21.0, 0.0, 16322 },
            { 91, 101, 932, 21.0, 0.0, 16322 },
            { 118, 124, 933, 48.0, 0.0, 1861 },
            { 21, 35, 938, 22.0, 60.0, 24146 },
            { 45, 55, 938, 22.0, 60.0, 24146 },
            { 18, 39, 939, 36.0, 90.0, 19631 },
            { 40, 55, 939, 36.0, 90.0, 19631 },
        },
        [957] = {
            { 19, 33, 934, 24.0, 0.0, 24146 },
            { 44, 55, 935, 15.0, 0.0, 24146 },
            { 68, 75, 936, 18.0, 0.0, 25603 },
            { 91, 96, 937, 35.0, 0.0, 1861 },
            { 20, 32, 938, 22.0, 60.0, 24146 },
            { 44, 53, 938, 22.0, 60.0, 24146 },
            { 18, 41, 939, 36.0, 90.0, 19631 },
            { 42, 55, 939, 36.0, 90.0, 19631 },
        },
        [970] = {
            { 15, 25, 943, 32.0, 0.0, 16322 },
            { 35, 43, 944, 12.0, 0.0, 16322 },
            { 15, 23, 946, 10.0, 60.0, 31722 },
            { 36, 42, 946, 10.0, 60.0, 31722 },
            { 14, 26, 947, 14.0, 90.0, 31010 },
            { 35, 44, 947, 14.0, 90.0, 31010 },
        },
    }
    -- Request 939 stays on from F18 to F56 in both holds. The repeated
    -- keys change neither the group nor the request. Keep one hit identity.
    for _, n in ipairs({ 956, 957 }) do
        local spans = ig.windows[n]
        local tail = table.remove(spans)
        local first = spans[#spans]
        assert(first[3] == 939 and tail[3] == 939 and first[2] + 1 == tail[1])
        first[2] = tail[2]
    end
    -- The four hit intervals already exist on the animation and the RCOL.
    -- Match their retail record indices. Never request a second collision.
    extraParam[63] = { 54, 14, 0, 0, 0.1, 0.2, 0 }
    extraParam[64] = { 55, 28, 0, 0, 0.1, 0.2, 0 }
    extraParam[88] = { 707, 3, 0, 0, 0.1, 0.2, 0 }
    extraParam[89] = { 708, 4, 0, 0, 0.1, 0.2, 0 }
    ig.windows[962] = {
        { 26, 33, 54, 14, 0, 32626 },
        { 42, 50, 55, 28, 0, 31722 },
        { 27, 33, 707, 3, 0, 32626 },
        {
            43,
            50,
            708,
            4,
            0,
            31722,
        },
    }
    -- Collision descriptors come from the matching local motion and RCOL audit.
    -- Each tuple is first, last, request, original attack, parry parameter, stop ID.
    -- Contact classification never activates hitboxes or edits a victim.
    local function lookupContact(index, raw)
        if not index or index:get_field("_Resource") ~= 0 or type(raw) ~= "number" then return end
        local ref = extraParam[index:get_field("_Index")]
        if ref and math.abs(raw - ref[2]) < 0.01 then return ref end
    end

    local function matchContact(index, raw, current)
        if not current or not ig.windows[ig.mode] then return end
        local ref = lookupContact(index, raw)
        if not ref then return end
        local near
        for _, w in ipairs(ig.windows[ig.mode]) do
            if ref[1] == w[3] and current >= w[1] - 2 and current <= w[2] + 2 then
                if current >= w[1] and current < w[2] + 1 then return w end
                -- F74-75 of EX56 falls between two activations of request 932.
                if near then return false end
                near = w
            end
        end
        return near
    end
    -- The first entry into 2/61 owns the turn, even when EX71 or EX72 leads.
    -- Only a fresh retail action has a matching Start* snapshot. An in-place
    -- motion swap still has the previous action's start direction.
    mark.yaw = assert(sdk.find_type_definition("via.MathEx"):get_method("diffYaw"))

    function mark.turnSecond(primary, fresh)
        local arg = ig.hunter:get_HunterContext():get_ActionArg()
        if ig.hunter:get_IsWeaponOn() and arg:get_IsAimAttack() then return end
        local dir
        if fresh then
            if not arg:get_IsEnableStartInputWorldDir() then return end
            dir = primary and arg:get_StartInputWorldDir() or arg:get_StartActionInputWorldDir()
        else
            if not arg:get_IsEnableInputWorldDir() then return end
            dir = primary and arg:get_InputWorldDir() or arg:get_ActionInputWorldDir()
        end
        local axis = ig.actor:get_Transform():get_AxisZ()
        local yaw = single(mark.yaw:call(nil, axis, dir) * 57.2957763671875)
        if not primary then
            local angle = math.abs(yaw)
            if angle < 10 or angle > 160 then return end
            yaw = yaw > 0 and 10.0 or -10.0
        end
        ig.hunter:startAngleYRotator(yaw, 0.4, 0, 8, false)
        note(string.format("Mark turn run=%d angle=%.3f primary=%s", meter.id, yaw, tostring(primary)))
    end
    -- Retail adjusts 7/8/9, 10 and 11 but has no case for GeneralValue1=12.
    -- Work only on a new, unchanged attack parameter of this local contact.
    local function applyRiseRate(info)
        if info:getActualAttackOwner() ~= ig.actor then return end
        local a = info:get_AttackData()
        if
            not a
            or a:get_type_definition():get_full_name() ~= "app.cAttackParamPl"
            or a:get_field("_WeaponType") ~= 10
            or a:get_field("_IsSensor") ~= false
        then
            return
        end
        local obj = info:get_DamageObj()
        if not obj or (obj:get_TagValue() & 0x440000) ~= 0x40000 then return end
        local victim = info:get_DamageData()
        if
            not victim
            or victim:get_type_definition():get_full_name() ~= "app.cDamageParamEm"
            or victim:get_field("IsSensorCollision") ~= false
        then
            return
        end
        local tag = a:get_field("_GeneralValue1")
        if tag ~= 12 then
            -- Retail has already applied the normal jump/dive factor for this hit.
            -- Only replace that factor while the per-flight success is live.
            local jump = tag == 10 or tag == 11
            if not ig.evadeBonus or not (jump or tag == 7 or tag == 9) then return end
            local steps = ig.weapon:get_field("_EmStepCount")
            if steps >= 2 then return end
            local param = ig.weapon:get_field("_ActionParam")
            local first = jump and param:get_EnemyStepJumpAttackRate1() or param:get_EnemyStepDiveAttackRate1()
            local second = jump and param:get_EnemyStepJumpAttackRate2() or param:get_EnemyStepDiveAttackRate2()
            a:set_field("_Attack", single(a:get_field("_Attack") * second / (steps == 1 and first or 1)))
            return
        end
        local at, clip = contactFrame()
        if not at or not ig.run.riseLevel then return end
        local raw = a:get_OriginalAttack()
        -- EX24 includes overlapping tracks. They all use the same rate.
        for _, w in ipairs(ig.windows[clip]) do
            if raw == w[4] and at >= w[1] and at < w[2] + 1 then
                local current = a:get_field("_Attack")
                if current ~= raw then
                    if feedback.observe and not ig.run.adjusted then
                        ig.run.adjusted = true
                        ui.feedbackLog(string.format("rise_skip raw=%.2f current=%.4f", raw, current), at)
                    end
                    return
                end
                local steps = ig.evadeBonus and 2 or ig.weapon:get_field("_EmStepCount")
                local level = ig.run.riseLevel
                local chargeRate = level == 2 and (ig.boost > 0 and 1 or 0.95) or 0.9
                local stepRate = steps >= 2 and 1.5 or steps == 1 and 1.2 or 1
                local value = single(single(raw * single(chargeRate)) * single(stepRate))
                if value ~= raw then a:set_field("_Attack", value) end
                if feedback.observe then
                    ui.feedbackLog(
                        string.format("rise_attack level=%d steps=%d raw=%.2f attack=%.4f", level, steps, raw, value),
                        at
                    )
                end
                return
            end
        end
    end

    function combat.bindRiseRates()
        local ok, err = pcall(function()
            local m = assert(sdk.find_type_definition("app.cHunterWp10Handling"):get_method("doOnHit_AttackPre"))
            local p = m:get_param_types()
            assert(
                not m:is_static()
                    and #p == 3
                    and p[1]:get_full_name() == "app.HitInfo"
                    and p[2]:get_full_name() == "System.Boolean"
                    and p[3]:get_full_name() == "System.Boolean"
            )
            assert(thread.get_hook_storage)
            sdk.hook(m, function(args)
                if
                    ig.ready
                    and ig.enabled
                    and ig.riseRates
                    and (ig.evadeBonus or ig.run and ig.run.riseLevel)
                    and sdk.to_managed_object(args[2]) == ig.weapon
                then
                    local st = thread.get_hook_storage()
                    st.igRise, st.igRun = sdk.to_managed_object(args[3]), ig.run
                end
            end, function(ret)
                local st = thread.get_hook_storage()
                local info, run = st.igRise, st.igRun
                st.igRise, st.igRun = nil, nil
                if info and ig.run == run and (sdk.to_int64(ret) & 0xffffffff) == 0 then
                    local applied, why = pcall(applyRiseRate, info)
                    if not applied then
                        ig.riseRates = false
                        note("Rise attack unavailable " .. tostring(why))
                    end
                end
                return ret
            end)
        end)
        ig.riseHook, ig.riseRates = ok, ok
        if not ok then note("Rise attack hook unavailable " .. tostring(err)) end
    end

    local function recordContact(info, attack, raw, id, multi, at)
        if not ig.run or not attack or type(id) ~= "number" or type(multi) ~= "number" then return end
        local victim = info:get_DamageData()
        if not victim or victim:get_type_definition():get_full_name() ~= "app.cDamageParamEm" then return end
        if
            attack:get_field("_WeaponType") ~= 10
            or attack:get_field("_IsSensor") ~= false
            or victim:get_field("IsSensorCollision") ~= false
        then
            return
        end
        local target = victim:get_field("UniqueIndex")
        local index = info:get_AttackIndex()
        local k = index and index:get_field("_Index")
        if type(k) ~= "number" or type(target) ~= "number" then return end
        local w = matchContact(index, raw, at)
        if w == false then
            if feedback.observe then
                note(
                    string.format(
                        "Ambiguous hit run=%d ex=%d F%.2f target=%d hit=%d multi=%d raw=%.3f",
                        ig.run.id,
                        ig.mode - 900,
                        at,
                        target,
                        id,
                        multi,
                        raw
                    )
                )
            end
            return false
        end
        if not w then return end
        local key = string.format("%d/%d/%d/%d/%d/%d", target, id, multi, k, w[3], w[1])
        local run = ig.run
        local duplicate = run.hitKeys[key]
        if not duplicate then
            run.hitKeys[key] = true
            run.contacts = run.contacts + 1
        end
        if feedback.observe then
            local ok, p = pcall(function() return attack:get_field("_ParryDamage") end)
            if not ok or type(p) ~= "number" then p = nil end
            local stopOK, stop = pcall(function() return attack:get_HitStopTypeFixed() end)
            if not stopOK or type(stop) ~= "number" or not math.tointeger(stop) then stop = nil end
            if stop then stop = stop & 0xffffffff end
            local spec = ig.holds[ig.mode]
            local part = spec and at >= spec.handoff and spec.next or run.part
            note(
                string.format(
                    "Contact run=%d ex=%d part=%d F%.2f target=%d hit=%d multi=%d req=%d span=%d-%d raw=%.3f parry=%s expected=%.1f stop=%s expectedStop=%d parryCheck=%s stopCheck=%s duplicate=%d",
                    run.id,
                    ig.mode - 900,
                    part,
                    at,
                    target,
                    id,
                    multi,
                    w[3],
                    w[1],
                    w[2],
                    raw,
                    tostring(p),
                    w[5],
                    tostring(stop),
                    w[6],
                    p and (math.abs(p - w[5]) < 0.01 and "same" or "different") or "unknown",
                    stop and (stop == w[6] and "same" or "different") or "unknown",
                    duplicate and 1 or 0
                )
            )
        end
        return key
    end

    local function collisionHint(info, raw)
        local index = info:get_AttackIndex()
        if not index then return "" end
        local k = index:get_field("_Index")
        local resource = index:get_field("_Resource")
        local ref = lookupContact(index, raw)
        local label = " data=" .. tostring(resource) .. "/" .. tostring(k)
        if not ref then return label end
        return label .. string.format(" candidate=%d action=%d sensor=%d boostAttack=%d", ref[1], ref[3], ref[4], ref[7])
    end
    -- Local IG gauge only. The player damage object is never mutated.
    -- IG rank 1. The training target uses the large-enemy factor (1.0).
    local function creditHit(info, attack, raw, id, multi, contact, at)
        if (ig.area == "training" and not gain.enabled) or not (type(raw) == "number" and raw >= 0 and raw < 10000) then
            return
        end
        if attack:get_field("_WeaponType") ~= 10 or attack:get_field("_IsSensor") ~= false then return end
        local fixed = attack:get_field("_FixAttack")
        if not (type(fixed) == "number" and fixed >= 0 and fixed < 10000 and raw + fixed > 0) then return end
        local victim = info:get_DamageData()
        if not victim or victim:get_type_definition():get_full_name() ~= "app.cDamageParamEm" then return end
        if victim:get_field("IsSensorCollision") ~= false then return end
        local parts, scar = victim:get_field("IsHitWeakPoint_Parts"), victim:get_field("IsHitWeakPoint_Scar")
        if type(parts) ~= "boolean" or type(scar) ~= "boolean" then return end
        local index = info:get_AttackIndex()
        local k = index and index:get_field("_Index")
        local victimID = victim:get_field("UniqueIndex")
        if type(k) ~= "number" or type(victimID) ~= "number" or type(id) ~= "number" or type(multi) ~= "number" then return end
        -- The weapon callback precedes the native enemy and animal tag checks.
        if victimID == -1 then return end
        local obj = info:get_DamageObj()
        if not obj or (obj:get_TagValue() & 0x440000) ~= 0x40000 then return end
        -- Event callbacks may be repeated after an action phase changes.
        -- Scope the local gauge to this playback, target, engine hit and actual interval.
        local key = string.format("%d/%d/%d/%d", victimID, id, multi, k)
        if gain.lastSeq ~= meter.seq then
            gain.seen = {}
            gain.lastSeq = meter.seq
        end
        if contact then
            -- A layer switch can remove the window key between callbacks in
            -- this update. Still admit other positively identified intervals.
            local unlocated = gain.seen[key] == "unlocated"
            gain.seen[key] = true
            local keys = ig.run.gainKeys
            if keys[contact] then return end
            keys[contact], keys[key] = true, true
            if unlocated then return end
        else
            -- An already credited callback can outlive its span. New, resolved
            -- intervals above stay independent even if the engine reuses its ID.
            if at and ig.run.gainKeys[key] then return end
            if gain.seen[key] then return end
            gain.seen[key] = "unlocated"
        end
        -- All 154 weapon entries use 0.1. The adjacent 0.2 field is BoostAddDamageRate.
        local rate = 0.1
        local weak = parts or scar
        local boosted = ig.mode == 920 or combat.boosting()
        local value = (raw + fixed) * rate * 0.4 * (weak and 1.0 or 0.5) * (boosted and 0.2 or 1.0)
        local old = ig.gauge
        ig.gauge = math.min(600, ig.gauge + value)
        gain.hitLabel = string.format("%s +%.3f", scar and "Wound hit" or weak and "Weak hit" or "Hit", ig.gauge - old)
        gain.hitUntil = os.clock() + 1.5
        if not feedback.observe then return end
        log.info(
            string.format(
                "[IG25] Gain hit seq=%d run=%d raw=%.3f fix=%.3f rate=%.2f weak=%d boosted=%d added=%.4f gauge=%.4f part=%d wound=%d",
                meter.seq,
                at and meter.id or 0,
                raw,
                fixed,
                rate,
                weak and 1 or 0,
                boosted and 1 or 0,
                ig.gauge - old,
                ig.gauge,
                parts and 1 or 0,
                scar and 1 or 0
            )
        )
    end
    -- A weak hit is not a destroyed raw wound. Await the explicit vitality-zero event.
    -- The return value of makeTargetAccessKey and the borrowed hook argument
    -- carry the same fields. Only the numeric identity survives the callback.
    local function playerKey(key)
        if not key then return end
        local c = key:get_field("Category")
        local i = key:get_field("UniqueIndex")
        if type(c) ~= "number" or type(i) ~= "number" or c < 0 or c > 65535 or i < 0 or i > 0x7fffffff then return end
        return (i << 32) | c
    end

    function combat.refreshKey()
        if not gain.makeKey or (gain.nextKey and meter.seq < gain.nextKey) then return end
        local ok, key = pcall(function() return playerKey(gain.makeKey:call(nil, ig.hunter)) end)
        gain.nextKey = meter.seq + 60
        if not ok or key == nil then
            if not gain.warned then
                note("Raw scar owner unavailable")
                gain.warned = true
            end
            gain.key = nil
        else
            gain.key = key
        end
    end

    local function scarEvent(args, keyType)
        if
            (ig.area == "training" and not gain.enabled)
            or not ig.enabled
            or not ig.ready
            or not ig.weapon
            or not ig.hunter
            or gain.key == nil
        then
            return
        end
        local state = sdk.to_int64(args[4]) & 0xffffffff
        if state ~= 2 then
            if feedback.observe then note("Scar zero state=" .. state .. " skipped") end
            return
        end
        local attacker = playerKey(sdk.to_valuetype(args[5], keyType))
        if attacker ~= gain.key then
            if feedback.observe then note(attacker and "Scar zero other attacker" or "Scar zero unknown attacker") end
            return
        end
        local slot = sdk.to_int64(args[3]) & 0xffffffff
        if slot > 0x7fffffff or slot < 0 then return end
        local token = tostring(sdk.to_int64(args[2])) .. "/" .. slot
        for k, at in pairs(gain.scars) do
            if meter.seq - at > 2 then gain.scars[k] = nil end
        end
        if gain.scars[token] then return end
        gain.scars[token] = meter.seq
        local before, remaining = ig.gauge, math.max(0, ig.boost)
        ig.gauge = math.min(600, ig.gauge + 50)
        -- EX20 and the pierce windup request ON_EMPTY. The timer still advances.
        -- Adding ten seconds first pays back time spent past the original limit.
        if combat.boosting() and gain.extensions < 3 then
            ig.boost = ig.boost + 10
            -- Only the credit in excess of elapsed time grows the gauge's denominator.
            gain.limit = math.max(gain.limit, ig.boost)
            gain.extensions = gain.extensions + 1
        end
        local visible = math.max(0, ig.boost)
        gain.scarLabel =
            string.format("Wound break +%.1f | Boost +%.1fs (%d/3)", ig.gauge - before, visible - remaining, gain.extensions)
        gain.scarUntil = os.clock() + 3
        log.info(
            string.format(
                "[IG25] Gain raw-scar seq=%d run=%d added=%.4f gauge=%.4f seconds=%.4f timer=%.4f extensions=%d",
                meter.seq,
                ig.mode and meter.id or 0,
                ig.gauge - before,
                ig.gauge,
                visible - remaining,
                visible,
                gain.extensions
            )
        )
    end

    local function installScar()
        if math.maxinteger <= 0x7fffffff then return end
        local t = assert(sdk.find_type_definition("app.EnemyCharacter"))
        local m = assert(t:get_method("evVitalZero_Scar"))
        local p = m:get_param_types()
        assert(
            not m:is_static()
                and #p == 3
                and p[1]:get_full_name() == "System.Int32"
                and p[3]:get_full_name() == "app.TARGET_ACCESS_KEY"
                and p[2]:get_field("RAW"):get_data(nil) == 2
        )
        local util = assert(sdk.find_type_definition("app.TargetAccessKeyUtil"))
        local key = assert(util:get_method("makeTargetAccessKey(app.CharacterBase)"))
        assert(key:is_static())
        sdk.hook(m, function(args)
            local ok, err = pcall(scarEvent, args, p[3])
            if not ok and not gain.scarError then
                gain.scarError = true
                note("Raw scar event unavailable " .. tostring(err))
            end
        end, function(ret) return ret end)
        gain.makeKey = key
    end

    local function hitDescription(ptr, at)
        if not ptr then return "" end
        local info = sdk.to_managed_object(ptr)
        if not info then return "" end
        local id, multi = info:get_HitID(), info:get_MultiHitCount()
        local attack = info:get_AttackData()
        local raw = attack and attack:get_OriginalAttack()
        local tracked, contact = pcall(recordContact, info, attack, raw, id, multi, at)
        if not tracked then
            if not gain.accountError then
                gain.accountError = true
                note("Contact fields unavailable | " .. tostring(contact))
            end
        elseif contact ~= false then
            local credited = pcall(creditHit, info, attack, raw, id, multi, contact, at)
            if not credited and not gain.hitError then
                gain.hitError = true
                note("Hit gain fields unavailable")
            end
        end
        if not feedback.observe then return end
        local ok, hint = pcall(collisionHint, info, raw)
        local captured, impact = pcall(impactFields, info, attack)
        -- Use the live window key. Reconstructing it later from a rounded frame can
        -- select the wrong hit when two consecutive intervals share an attack ID.
        local key = tracked and contact and (" windowKey=" .. contact) or ""
        return string.format(" hit=%s multi=%s raw=%s", tostring(id), tostring(multi), tostring(raw))
            .. (ok and hint or "")
            .. (captured and impact or "")
            .. key
    end
    -- Count local attack callbacks for diagnostics. No changes to the hit or damage object.
    function combat.bindHits()
        if not pcall(installScar) then note("Raw scar hook unavailable") end
        local okHit = pcall(function()
            local t = sdk.find_type_definition("app.cHunterWp10Handling")
            local m = assert(t:get_method("doOnHit_AttackPost"))
            assert(not m:is_static())
            sdk.hook(m, function(args)
                if not ig.ready or not ig.weapon or not ig.enabled then return end
                pcall(function()
                    if sdk.to_managed_object(args[2]) ~= ig.weapon then return end
                    ig.hits = ig.hits + 1
                    local at = actions.liveFrame()
                    local ok, detail = pcall(hitDescription, args[3], at)
                    if ok and not feedback.observe then return end
                    local label = at and ("EX" .. (ig.mode - 900)) or ("native" .. ig.layerRef:get_MotionID())
                    local run = at and meter.id or 0
                    log.info(
                        string.format(
                            "[IG25] AttackPost %s F%.2f seq=%d run=%d%s",
                            label,
                            at or ig.layerRef:get_Frame(),
                            meter.seq,
                            run,
                            ok and detail or (" fields=unavailable " .. tostring(detail))
                        )
                    )
                end)
            end, function(ret) return ret end)
        end)
        if not okHit then note("AttackPost unavailable") end
        combat.okHit = okHit
    end

    -- Kinsect orders and dust
    function combat.bindOrders()
        -- Embedded by kinsect312 at the retail 2/54 hooks. Retain the native marker
        -- and stamina gate. Only a local boosted order changes when and where it flies.
        local okPierce, orderError = pcall(function()
            local td = assert(sdk.find_type_definition("app.Wp10Action.cInsectAttackPenetrate"))
            local pitch = assert(sdk.find_type_definition("via.MathEx"):get_method("diffPitch"))
            local manager = sdk.find_type_definition("app.AppRaycastManager")
            local current = assert(manager:get_parent_type():get_parent_type():get_parent_type():get_method("get_Instance"))
            local cast = manager:get_method("castRayImmediate")
            assert(cast:get_param_types()[1]:get_full_name() == "app.RAY_CAST_TYPE", "Unexpected terrain query")
            local function length(v)
                local x, y, z = single(v.x * v.x), single(v.y * v.y), single(v.z * v.z)
                return single(math.sqrt(single(single(x + y) + z)))
            end
            local function offset(p, v, n)
                return Vector3f.new(p.x + single(v.x * n), p.y + single(v.y * n), p.z + single(v.z * n))
            end
            -- While attached, retail switches to the far sight point at (0,2).
            -- Supply the missing [2,3) interval just for the local short order.
            function combat.shortSight(order)
                if not order.bug:get_IsArmConst() then return end
                local sight = ig.hunter:get_SightController()
                local distance = sight:get_RayHitDistance()
                if distance < 2 or distance >= 3 then return end
                local arg = ig.hunter:get_HunterContext():get_SubActionArg()
                local point = arg:get_StartSightPos()
                order.arg, order.point = arg, arg:get_StartSightPos()
                point:set_field("_Value", sight:get_SightMaxPos())
                arg:set_StartSightPos(point)
            end
            -- The accepted retail order has already clamped the pitch and the
            -- endpoint. Only a terrain hit changes that endpoint for insect 50.
            function combat.shortTarget(bug)
                local arg = ig.hunter:get_HunterContext():get_SubActionArg()
                local start
                if bug:get_IsArmConst() then
                    start = ig.weapon:getInsectShootStartPos(arg:get_StartCameraLookAtDir())
                else
                    start = bug:get_GameObject():get_Transform():get_Position()
                end
                local target = bug:get_TargetPos()
                assert(target:get_field("_HasValue"), "Missing short kinsect target")
                local v = offset(target:get_field("_Value"), start, -1)
                local size = length(v)
                local inv = size < 2 ^ -23 and 1 or single(1 / size)
                local axis = Vector3f.new(v.x * inv, v.y * inv, v.z * inv)
                local result = cast:call(current:call(nil), 20, offset(start, axis, -0.5), offset(start, axis, 40), nil)
                local terrain = result and result:get_NumContactPoints() > 0
                if terrain then
                    local point = offset(result:getContactPoint(0):get_field("Position"), axis, 5)
                    target:set_field("_Value", point)
                    bug:set_TargetPos(target)
                    arg:setMarkedWorldPos(point)
                end
                if feedback.observe then
                    local point = target:get_field("_Value")
                    note(
                        string.format(
                            "Sub tornado aim run=%d terrain=%s target=%.3f,%.3f,%.3f",
                            meter.seq,
                            tostring(terrain == true),
                            point.x,
                            point.y,
                            point.z
                        )
                    )
                end
            end
            local function lockTarget(action, bug)
                -- Beta snapshots the current action argument again on entering 2/65.
                -- The retail argument's Start fields belong to the earlier windup.
                local arg = ig.hunter:get_HunterContext():get_ActionArg()
                local sight = ig.hunter:get_SightController()
                local point, look = arg:get_SightPos(), arg:get_CameraLookAtDir()
                -- Retail 2/54 already rotated on entry. Beta turns again on entering 2/65.
                action:startAngleYRotToTarget(look, 0.2, 0, 8)
                if feedback.observe then
                    note(string.format("Pierce turn run=%d look=%.3f,%.3f,%.3f", meter.id, look.x, look.y, look.z))
                end
                local distance = sight:get_RayHitDistance()
                if distance > 0 and distance < 3 then point = offset(point, look, 5) end
                local attached = bug:get_IsArmConst()
                local start
                if attached then
                    local direction = arg:get_StartCameraLookAtDir()
                    direction:set_field("_HasValue", true)
                    direction:set_field("_Value", look)
                    start = ig.weapon:getInsectShootStartPos(direction)
                else
                    start = bug:get_GameObject():get_Transform():get_Position()
                end
                local v = offset(point, start, -1)
                if attached then
                    local world = ig.actor:get_Transform():get_Position()
                    local w = Vector3f.new(point.x - world.x, v.y, point.z - world.z)
                    if pitch:call(nil, w, Vector3f.new(0, 1, 0)) < single(-2 * math.pi / 3) then
                        -- The source pitch is relative to +Y. Its -120 degree limit
                        -- leaves the horizontal heading and original launch distance.
                        local yaw, dist = math.atan(w.x, w.z), length(v)
                        local span = math.sqrt(3) * 0.5 * dist
                        v = Vector3f.new(math.sin(yaw) * span, -0.5 * dist, math.cos(yaw) * span)
                    else
                        v = w
                    end
                end
                local size = length(v)
                local inv = size < 2 ^ -23 and 1 or single(1 / size)
                local axis = Vector3f.new(v.x * inv, v.y * inv, v.z * inv)
                local target = offset(start, axis, math.max(size, 40))
                local result = cast:call(current:call(nil), 20, offset(start, axis, -0.5), target, nil)
                local terrain = result and result:get_NumContactPoints() > 0
                if terrain then target = offset(result:getContactPoint(0):get_field("Position"), axis, 5) end
                arg:setMarkedWorldPos(target)
                if feedback.observe then
                    note(
                        string.format(
                            "Pierce lock run=%d onArm=%s ray=%.3f length=%.3f terrain=%s target=%.3f,%.3f,%.3f",
                            meter.id,
                            tostring(attached),
                            distance,
                            size,
                            tostring(terrain == true),
                            target.x,
                            target.y,
                            target.z
                        )
                    )
                end
                return target
            end
            local function marker(action, at)
                local repeatOrder = pierce.lastRequest == meter.id
                note("Pierce native " .. (repeatOrder and "repeat" or "request") .. " run=" .. meter.id .. " F" .. tostring(at))
                if repeatOrder then return end
                pierce.lastRequest = meter.id
                if ig.hunter:checkHunterContinueFlag(187) then
                    note("Pierce handoff refused run=" .. meter.id)
                    return
                end
                ig.run.order = { action = action, bug = ig.weapon:get_Insect(), entry = pierce.entries }
            end
            local function advance(args)
                local run = ig.run
                local order = run.order
                if sdk.to_managed_object(args[2]) ~= order.action then return end
                local bug = order.bug
                local at = actions.liveFrame()
                if
                    not at
                    or order.entry ~= pierce.entries
                    or ig.weapon:get_Insect() ~= bug
                    or bug:get_IsReserve()
                    or bug:get_Hunter() ~= ig.hunter
                    or not bug:get_GameObject()
                then
                    run.order = nil
                    note("Pierce handoff interrupted run=" .. run.id)
                    return
                end
                if run.part == 64 then
                    run.part = 65
                    order.target = lockTarget(order.action, bug)
                    return
                end
                -- Second actual action update after the marker. Do not recheck the
                -- windup's stamina threshold or recalculate the aim at dispatch.
                run.order = nil
                local target = bug:get_TargetPos()
                target:set_field("_HasValue", true)
                target:set_field("_Value", order.target)
                bug:set_TargetPos(target)
                combat.dustRequest()
                order.action:set_field("_IsSuccess", true)
                combat.requestInsect(bug, 3)
                note("Pierce command run=" .. run.id .. " F" .. tostring(at) .. " insect=3")
            end
            local enter = assert(td:get_method("doEnter"))
            local update = assert(td:get_method("doUpdate"))
            local fire = assert(td:get_method("doRequestInsectAction"))
            for _, m in ipairs({ enter, update, fire }) do
                assert(not m:is_static() and #m:get_param_types() == 0)
            end
            sdk.hook(enter, function(args)
                if not ig.ready or not ig.enabled or not ig.hunter then return end
                local action = sdk.to_managed_object(args[2])
                if action and action:get_Chara() == ig.hunter then pierce.entries = pierce.entries + 1 end
            end, function(ret) return ret end)
            sdk.hook(update, function(args)
                if ig.ready and ig.enabled and ig.run and ig.run.order then guarded(function() advance(args) end) end
            end, function(ret) return ret end)
            -- Register the hook which can suppress a request only after both observers.
            sdk.hook(fire, function(args)
                if not ig.ready or not ig.enabled or not actions.isPierce(ig.mode) or ig.hostIndex ~= 54 then return end
                local action = sdk.to_managed_object(args[2])
                if action:get_Chara() ~= ig.hunter then return end
                local at = actions.liveFrame()
                if not at then return end
                guarded(function() marker(action, at) end)
                return sdk.PreHookResult.SKIP_ORIGINAL
            end, function(ret) return ret end)
            pierce.entryHook = true
        end)
        combat.okPierce, combat.orderError = okPierce, orderError
    end
    -- No reference kept to the live insect. A void request does not prove a transition.
    function combat.updateKinsect()
        if not ig.recallEnabled or not ig.weapon or (ig.mode ~= 908 and ig.mode ~= 956) then return end
        if not ig.recall and (ig.prior > 0 or ig.frame >= 10) then return end
        if ig.recall and ig.recall.done then return end
        local tag = "Kinsect EX" .. (ig.mode - 900) .. " run=" .. meter.id .. " "
        local ok, msg = pcall(function()
            local bug = ig.weapon:get_Insect()
            if not bug or bug:get_IsReserve() ~= false then return "skip absent/reserve" end
            local arm = bug:get_IsArmConst()
            if arm == true then return ig.recall and "observed attached" or "skip attached" end
            if arm ~= false then return "skip unknown" end
            local ctrl = bug:get_ActionController()
            local id = ctrl and ctrl:get_CurrentActionID()
            if not id or sdk.get_native_field(id, AT, "_Category") ~= 0 then return "skip no action" end
            local current = sdk.get_native_field(id, AT, "_Index")
            if ig.recall then
                if current == ig.recall.target then return "observed return " .. current end
                if current ~= ig.recall.src then return "observed other " .. tostring(current) end
                if meter.seq - ig.recall.seq >= 24 then return "unconfirmed " .. current end
                return
            end
            if current ~= 7 and current ~= 10 then return "skip busy " .. tostring(current) end
            -- Only the first half of EX56. A retail 2/22 host owns its own recall.
            if ig.mode == 956 and ig.hostIndex == 22 then return "skip native hold" end
            local target = ig.mode == 908 and 4 or 17
            local a = ValueType.new(AT)
            sdk.set_native_field(a, AT, "_Category", 0)
            sdk.set_native_field(a, AT, "_Index", target)
            bug:call("requestChangeAction(ace.ACTION_ID, System.Boolean)", a, false)
            ig.recall = { target = target, src = current, seq = meter.seq }
            note(tag .. "request " .. current .. " -> " .. target)
        end)
        if not ok or msg then
            ig.recall = { done = true }
            note(tag .. (ok and msg or "unavailable " .. tostring(msg)))
        end
    end
    -- The three HunterBasic events are already present in the local converted bank.
    -- Sample independently of the EX10 command and EX20 joint hooks.
    local shots = { [910] = 13, [920] = 29 }
    shots[915], shots[916] = 44, 39
    shots[931] = 48
    for i in pairs(actions.spinAir) do
        shots[i] = 0
    end
    shots[962], shots[963], shots[965] = 18, 20, 13
    -- Retail lacks bug/49. Give a confirmed local EX15/16 bug/3 flight the
    -- tornado update and contact budget. Keep the native dust type and shell resolution.
    function combat.bindDust()
        local autoHit, placing
        local function record(s)
            if feedback.observe then log.info("[IG25] Dust " .. s .. " seq=" .. meter.seq) end
        end
        local function watch(fn, ...)
            if ig.dustError then return end
            local ok, result = pcall(fn, ...)
            if ok then return result end
            ig.dustError = tostring(result)
            autoHit, placing = nil, nil
            ig.dust, ig.clouds, ig.ignitions = nil, nil, nil
            if ig.dustOwner then note("Dust unavailable " .. ig.dustError) end
        end
        local function insectAction(bug)
            if not bug or bug:get_IsReserve() or bug:get_Hunter() ~= ig.hunter then return end
            local id = bug:get_ActionController():get_CurrentActionID()
            if id and sdk.get_native_field(id, AT, "_Category") == 0 then return sdk.get_native_field(id, AT, "_Index") end
        end
        -- Called only for the first local doRequestInsectAction on EX15/16.
        function combat.dustRequest()
            if ig.dustError then return end
            local bug = ig.weapon:get_Insect()
            local code = insectAction(bug)
            if not code or code == 3 then return end
            ig.dust = { bug = bug, run = meter.id, src = code, active = false, attempts = 0, cool = 0 }
            record("request run=" .. meter.id .. " ex=" .. (ig.mode - 900) .. " src=" .. code)
        end
        local function track()
            local r = ig.dust
            if not r then return end
            local bug = ig.weapon and ig.weapon:get_Insect()
            local code = bug == r.bug and insectAction(bug)
            if not code then
                ig.dust = nil
                return
            end
            if r.active then
                if code ~= 3 or bug:get_IsArmConst() then
                    record("exit run=" .. r.run .. " insect=" .. code .. " attached=" .. tostring(bug:get_IsArmConst()))
                    ig.dust = nil
                end
            elseif
                not actions.isPierce(ig.mode)
                or r.run ~= meter.id
                or not actions.liveFrame()
                or (ig.shot and ig.shot.done and not ig.shot.penetrating)
            then
                ig.dust = nil
            elseif code == 3 then
                if r.action and bug:get_IsArmConst() == false then
                    r.active = true
                    record("flight run=" .. r.run .. " insect=3")
                end
            elseif code ~= r.src then
                ig.dust = nil
            end
        end
        -- Preserve the original single-precision boundary at 30/60/120 Hz.
        local function insectUpdate(obj)
            local r = ig.dust
            if not r or obj ~= r.bug then return end
            track()
            if ig.dust and r.cool > 0 then r.cool = single(r.cool - single(obj:get_DeltaTime() * single(1 / 60))) end
        end
        -- HitInfo belongs to this evAttackPostProcess callback. Pass it only
        -- to the synchronous createShell call, never to a delayed onStart.
        local function insectHit(obj, args)
            if obj == ig.weapon:get_Insect() and insectAction(obj) == 9 then
                local info = sdk.to_managed_object(args[3])
                local target = info:get_DamageOwner()
                if target then
                    autoHit = { kind = obj:get_DustType(), pos = info:get_Position(), target = target:get_address(), info = info }
                    thread.get_hook_storage().igAutoDust = true
                end
                return
            end
            if not ig.dust or obj ~= ig.dust.bug then return end
            track()
            local r = ig.dust
            if not r or not r.active then return end
            local info = sdk.to_managed_object(args[3])
            if feedback.observe then combat.insectContact(r, "Pierce tornado", info) end
            record("contact run=" .. r.run .. " hit=" .. info:get_HitID() .. " multi=" .. info:get_MultiHitCount())
            if not pierce.powder or r.cool > 0 or r.attempts >= 3 then return end
            local victim = info:get_DamageData()
            if
                not victim
                or victim:get_type_definition():get_full_name() ~= "app.cDamageParamEm"
                or victim:get_field("IsSensorCollision") ~= false
                or victim:get_field("StatusBit"):call("isOn(System.Int32)", 0) ~= false
            then
                return
            end
            local attack = info:get_AttackData()
            if
                not attack
                or attack:get_type_definition():get_full_name() ~= "app.cAttackParamPl"
                or attack:get_field("_IsSensor") ~= false
            then
                return
            end
            local kind = obj:get_DustType()
            if kind < 0 or kind >= 4 then return end
            r.attempts = r.attempts + 1
            r.cool = single(0.1)
            local target = info:get_DamageOwner()
            r.pending = {
                kind = kind,
                pos = info:get_Position(),
                rot = obj:get_GameObject():get_Transform():get_Rotation(),
                target = target and target:get_address(),
                info = info,
            }
            thread.get_hook_storage().igFlight = r
        end
        local function finishHit()
            local st = thread.get_hook_storage()
            local r = st.igFlight
            st.igFlight = nil
            if not r or r ~= ig.dust or not r.pending then return end
            local hit = r.pending
            r.pending = nil
            track()
            if not pierce.powder or r ~= ig.dust then return end
            if hit.target then
                if pierce.stack and combat.mergeDust(hit) then return end
                placing = hit
            end
            ig.weapon:createDust(hit.kind, hit.pos, hit.rot)
            placing = nil
            record("attempt run=" .. r.run .. " n=" .. r.attempts .. " kind=" .. hit.kind)
        end
        local function create(obj, args)
            if obj ~= ig.weapon then return end
            local kind = sdk.to_int64(args[3]) & 0xffffffff
            local r = ig.dust
            local hit = autoHit or (r and r.pending)
            if hit and hit.kind == kind then
                local source = autoHit and "auto" or "native"
                if autoHit then
                    autoHit = nil
                else
                    r.pending = nil
                    record("native run=" .. r.run .. " n=" .. r.attempts)
                end
                if hit.target and pierce.stack and combat.mergeDust(hit) then
                    record(source .. " merged kind=" .. kind)
                    return sdk.PreHookResult.SKIP_ORIGINAL
                end
                if hit.target then
                    placing = hit
                    thread.get_hook_storage().igDustCreate = true
                end
                record(source .. " create kind=" .. kind)
            end
            record("createRequest kind=" .. kind)
        end
        -- Only match an active, observed parent of the right type. Pooled shell
        -- addresses may be reused. Never associate a cloud with the most recent shot.
        local children = {
            [0x8378229e] = 0x4d08cb8d,
            [0xd190cd79] = 0xff1515a2,
            [0x51ec2f12] = 0x5d5c9bd8,
            [0xd2770c3a] = 0xd6342f83,
        }
        -- Weapon.setupShell registers the weapon GameObject, not its hunter.
        local function localWeapon()
            local wp = ig.hunter:get_Weapon()
            if wp and wp:get_Hunter() == ig.hunter and not wp:get_IsSubWeapon() and not wp:get_IsReserveWeapon() then
                return wp
            end
        end
        local function owned(shell)
            local wp = localWeapon()
            local obj = wp and wp:get_GameObject()
            return obj ~= nil and shell:get_ShellOwner() == obj
        end
        -- The beta keeps a batch of directly hit cloud positions. Only these
        -- centers can break a neighbour. A forwarded event never adds a center.
        local function position(shell)
            local obj = shell:get_GameObject()
            local tr = obj and obj:get_Transform()
            return tr and tr:get_Position()
        end
        local function open(shell)
            return shell
                and shell:isInUse()
                and not shell:isRequestDestroy()
                and not shell:isPostDestroyRequest()
                and not shell:isRequestDestroyWait()
        end
        -- The beta stops accepting new hits at 30s, then keeps the shell
        -- alive for 5s. The area burst still sees it during that interval.
        local lifetime = 30
        local function expired(s)
            if not s.expired and s.shell:get_field("_LifeTimer"):get_field("_Timer") >= lifetime then
                s.expired = true
                s.shell:get_field("_CallEffectComponent"):finishLoopCommonEffect(1) -- BODY_LOOP
                record("expired id=" .. s.serial)
            end
            return s.expired
        end
        local function updateClouds()
            for _, cloud in pairs(ig.clouds) do
                local s = cloud.stack
                if s and not s.expired and not cloud.direct and not cloud.sent then expired(s) end
            end
        end
        function combat.dustTick()
            if not ig.ready then ig.dust = nil end
            if not ig.dustOwner then return end
            if not ig.ready and reframework:is_drawing_ui() then
                ig.clouds, ig.ignitions = nil, nil
                return
            end
            if not (feedback.observe or pierce.burst or pierce.stack) then ig.clouds = nil end
            if not pierce.stack then ig.ignitions = nil end
            if ig.dust then watch(track) end
            if ig.clouds and pierce.stack then watch(updateClouds) end
        end
        -- The attack object identifies a player/weapon collision. The owner
        -- identifies the hunter. A projectile can have a hunter as its owner.
        local function center(cloud, shell, ptr, st, before)
            local info = sdk.to_managed_object(ptr)
            local obj = info:get_AttackObj()
            if not obj or obj:get_TagValue() & 0x210000 == 0 then
                st.igPass = "non-weapon"
                st.igReject = before
                return
            end
            local attack = info:get_AttackData()
            local player = attack and attack:get_type_definition():get_full_name() == "app.cAttackParamPl"
            local sensor = player and attack:get_field("_IsSensor")
            if before and not sensor then return end
            local index = info:get_AttackIndex()
            -- Retail has no ActionIntValue. Use the original collision entry,
            -- including when the hunter has already changed motions.
            local ref = player and attack:get_field("_WeaponType") == 10 and lookupContact(index, attack:get_OriginalAttack())
            local clip = ig.layerRef:get_MotionID()
            if not ref or ref[3] < 1 or ref[3] > 4 or ref[4] ~= (sensor and 1 or 0) or (sensor and ref[3] ~= 4) then
                st.igPass = "blocked clip=" .. clip .. " index=" .. tostring(index and index:get_field("_Index"))
                return
            end
            local owner = info:get_AttackOwner()
            if not owner or owner:get_TagValue() & 0x10000 == 0 then
                st.igPass = "non-hunter"
                return
            end
            if sensor then
                if before then
                    st.igSensor = clip
                    return
                end
                record("trigger req=940 clip=" .. clip)
            end
            if info:getActualAttackOwner() ~= ig.actor then return end
            local pos = position(shell)
            if pos then st.igCenter = { cloud = cloud, shell = shell, pos = pos, info = info, request = ref[1] } end
        end
        local function square(d)
            d = single(d)
            return single(d * d)
        end
        local function distance2(p, pos)
            local xy = single(square(p.x - pos.x) + square(p.y - pos.y))
            return single(xy + square(p.z - pos.z))
        end
        local function nearby(key, cloud, pos, limit)
            if not cloud.obj or cloud.sent or cloud.direct or cloud.forwarding or cloud.obj:get_IsDestroy() then return end
            local shell = cloud.obj:get_Shell()
            if
                not open(shell)
                or shell:get_address() ~= key
                or not owned(shell)
                or (shell:get_NameHash() & 0xffffffff) ~= cloud.hash
            then
                return
            end
            local p = position(shell)
            if not p then return end
            local d = distance2(p, pos)
            if d <= limit then return shell, d end
        end
        -- Bind by the actual createShell return and unique shooting info. An
        -- unrelated onStart, including a delayed pool allocation, cannot claim it.
        local serial = 0
        local function beginCloud(wp, args)
            local hit = placing
            if wp ~= localWeapon() or (sdk.to_int64(args[3]) & 0xffffffff) ~= 2 + 2 * hit.kind then return end
            local shotInfo = sdk.to_managed_object(args[4])
            if shotInfo then thread.get_hook_storage().igCloud = { ticket = shotInfo, target = hit.target, kind = hit.kind } end
        end
        local function returnedCloud(ret)
            local pending = thread.get_hook_storage().igCloud
            if not pending then return end
            local shell = sdk.to_managed_object(ret)
            if not shell or not owned(shell) or not children[shell:get_NameHash() & 0xffffffff] then return end
            local setup = shell:get_Setting()
            if not setup or setup:get_ShootingInfo() ~= pending.ticket then return end
            -- IGGallery gives each parent the same MeshAttach as a marking
            -- hit. Let the engine follow the surface and update the collider.
            local parts = shell:get_field("_MiniCompUpdator"):get_field("_MiniComponentsList")
            local items, mesh = parts:get_field("_Array")
            for i = 0, parts:get_field("_Count") - 1 do
                local part = items:get_element(i)
                if part and part:get_type_definition():get_full_name() == "app.mcShellMeshAttach" then
                    mesh = part
                    break
                end
            end
            assert(mesh, "Missing powder MeshAttach. Update IGGallery.pak and restart the game.")
            mesh:setupManualMeshConst(placing.info)
            if feedback.observe then record("mesh kind=" .. pending.kind .. " setup=" .. tostring(mesh:get_IsSetupSuccessed())) end
            if not pierce.stack then return end
            ig.clouds = ig.clouds or {}
            ig.clouds[shell:get_address()] = pending
            record("bound kind=" .. pending.kind)
        end
        local function refresh(shell)
            local timer = shell:get_field("_LifeTimer")
            if not timer:get_field("_Enabled") or timer:get_field("_IsTimeOut") then return false end
            timer:set_field("_Limit", lifetime + 5)
            timer:set_field("_Timer", 0.0)
            shell:set_field("_LifeTimer", timer)
            return true
        end
        local function bindCloud(cloud, pending, shell)
            if not pending or not pending.ticket or not pierce.stack then return end
            local setup = shell:get_Setting()
            if not setup or setup:get_ShootingInfo() ~= pending.ticket or cloud.obj:get_DustType() ~= pending.kind then
                return
            end
            local value = cloud.obj:get_DustValue()
            if not (value > 0) or not refresh(shell) then
                record("unbound kind=" .. pending.kind)
                return
            end
            serial = serial + 1
            cloud.stack = {
                shell = shell,
                target = pending.target,
                kind = pending.kind,
                value = value,
                serial = serial,
                level = 1,
                current = 1,
                seq = meter.seq,
            }
            record("stack id=" .. serial .. " level=1 value=" .. value)
        end
        local function level(s)
            -- A break on the same update reads the last synchronized level.
            if meter.seq ~= s.seq then
                s.seq = meter.seq
                s.current = s.level
            end
            return s.current
        end
        -- Retail can destroy the parent before the ignition component starts.
        -- Snapshot the tier on the creating component, then bind only its return.
        local function beginChild(component, args)
            local parent = component:get_Shell()
            local cloud = parent and ig.clouds[parent:get_address()]
            local s = cloud and cloud.stack
            if
                not s
                or not owned(parent)
                or not parent:isInUse()
                or cloud.obj:get_field("_CallChildShellComponent") ~= component
                or cloud.hash ~= (parent:get_NameHash() & 0xffffffff)
            then
                return
            end
            local ticket = sdk.to_managed_object(args[5])
            if ticket then
                thread.get_hook_storage().igChild = {
                    ticket = ticket,
                    hash = children[cloud.hash],
                    serial = s.serial,
                    kind = s.kind,
                    value = s.value,
                    level = level(s),
                    forwarded = cloud.forwarding == true,
                }
            end
        end
        local function returnedChild(ret)
            local pending = thread.get_hook_storage().igChild
            if not pending then return end
            local child = sdk.to_managed_object(ret)
            if not child or not owned(child) or (child:get_NameHash() & 0xffffffff) ~= pending.hash then return end
            local setup = child:get_Setting()
            if not setup or setup:get_ShootingInfo() ~= pending.ticket then return end
            ig.ignitions = ig.ignitions or {}
            ig.ignitions[child:get_address()] = pending
            record("child id=" .. pending.serial .. " level=" .. pending.level)
        end
        function combat.mergeDust(hit)
            if not ig.clouds then return false end
            local nearest, chosen, best
            for key, cloud in pairs(ig.clouds) do
                local s = cloud.stack
                if s and s.target == hit.target and s.kind == hit.kind then
                    local shell, d = nearby(key, cloud, hit.pos, 4)
                    if shell and not expired(s) and (not best or d < best or (d == best and s.serial < nearest.serial)) then
                        nearest, chosen, best = s, shell, d
                    end
                end
            end
            if not nearest or not refresh(chosen) then return false end
            level(nearest)
            nearest.level = nearest.level + 1
            record("merge id=" .. nearest.serial .. " level=" .. nearest.level .. " d2=" .. best)
            return true
        end
        local params = { { 40, 1 }, { 80, 1.8 }, { 130, 2.6 }, { 180, 3.4 }, { 240, 4.2 } }
        local attribute = { [0] = "_BlastDamage", "_HealValue", "_ParalyseDamage", "_PoisonDamage" }
        local function applyTier(contact)
            local s, info = contact.stack, contact.info
            if info:getActualAttackOwner() ~= ig.actor then return end
            local a = info:get_AttackData()
            if not a or a:get_type_definition():get_full_name() ~= "app.cAttackParamPl" then return end
            local field = attribute[s.kind]
            -- Both games' four shell entries have zero base attack. Retail has
            -- just populated the type-specific field from the integer marker.
            if a:get_OriginalAttack() ~= 0 or a:get_field("_Attack") ~= 0 or a:get_field(field) ~= math.floor(s.value) then
                record("tierSkip id=" .. s.serial)
                return
            end
            local power = ig.hunter:get_HunterStatus():get_AttackPower():get_WeaponAttackPower()
            if not (power > 0 and power < math.huge) then return end
            local p = params[math.min(s.level, #params)]
            local add = single(single(power) * p[1] * single(0.01))
            local amount = single(single(p[2]) * s.value)
            -- Only the current local hit object. Leave fixed attack, condition
            -- enums, shared user data, skill multipliers and health to retail.
            a:set_field("_Attack", add)
            a:set_field(field, amount)
            record(string.format("tier id=%d level=%d kind=%d add=%.4f amount=%.4f", s.serial, s.level, s.kind, add, amount))
        end
        local function neighbor(key, cloud, pos)
            local shell = nearby(key, cloud, pos, 16)
            if not shell then return end
            -- Retail requests destruction even when CUSTOM has no child.
            local cc = cloud.obj:get_field("_CallChildShellComponent")
            if not cc or cc:get_IsDestroy() or cc:get_Shell() ~= shell then return end
            local groups = cc:get_ChildShellminiParams()
            local custom = assert(sdk.find_type_definition("ace.ShellDef.ShellCallType"):get_field("CUSTOM"):get_data(nil))
            if groups and groups:ContainsKey(custom) and groups:get_Item(custom):get_Count() > 0 then return shell end
        end
        local function burst(src)
            local clouds = ig.clouds
            if not clouds or clouds[src.shell:get_address()] ~= src.cloud or not src.shell:isRequestDestroy() then return end
            src.cloud.direct = true
            local selected = {}
            for key, cloud in pairs(clouds) do
                if cloud ~= src.cloud then selected[key] = cloud end
            end
            record("center req=" .. src.request)
            -- A child can start synchronously. Recheck identity after each call
            -- and never retain the originating HitInfo outside this post-hook.
            for key, cloud in pairs(selected) do
                if clouds == ig.clouds and clouds[key] == cloud and neighbor(key, cloud, src.pos) then
                    cloud.forwarding = true
                    local result = cloud.obj:evDmgProcess(src.info)
                    cloud.forwarding = nil
                    cloud.sent = result == 0
                    record("forward req=" .. src.request .. " result=" .. tostring(result))
                end
            end
        end
        local function shellEvent(obj, args, label, result)
            local shell = obj:get_Shell()
            if not shell then return end
            local pending
            if ig.clouds and (label == "destroy" or label == "cloud") then
                pending = ig.clouds[shell:get_address()]
                ig.clouds[shell:get_address()] = nil
            end
            if ig.ignitions and (label == "ignite" or label == "childEnd") then
                pending = ig.ignitions[shell:get_address()]
                ig.ignitions[shell:get_address()] = nil
            end
            if not owned(shell) then return end
            if result then
                local st = thread.get_hook_storage()
                if label == "trigger" or label == "dustPre" then
                    local cloud = ig.clouds and ig.clouds[shell:get_address()]
                    if cloud and cloud.obj == obj and cloud.hash == (shell:get_NameHash() & 0xffffffff) then
                        if cloud.forwarding then return end
                        local before = label == "dustPre"
                        if cloud.stack and expired(cloud.stack) then
                            st.igPass, st.igReject = "expired", before
                        elseif not pierce.burst then
                            return
                        elseif not open(shell) then
                            st.igPass = "consumed"
                        else
                            center(cloud, shell, args[3], st, before)
                        end
                        if st.igPass then return sdk.PreHookResult.SKIP_ORIGINAL end
                    end
                elseif label == "attackPre" and pierce.stack and ig.ignitions then
                    local s = ig.ignitions[shell:get_address()]
                    if s and s.obj == obj and s.hash == (shell:get_NameHash() & 0xffffffff) and shell:isInUse() then
                        st.igTier = { stack = s, info = sdk.to_managed_object(args[3]) }
                    end
                end
                if label ~= "dustPre" then st.igDust = label end
            elseif label == "cloud" then
                local hash = shell:get_NameHash() & 0xffffffff
                if children[hash] then
                    ig.clouds = ig.clouds or {}
                    local cloud = { hash = hash, obj = obj }
                    ig.clouds[shell:get_address()] = cloud
                    bindCloud(cloud, pending, shell)
                end
                record("cloud hash=" .. hash)
            elseif label == "ignite" then
                -- An ignition (including a neighbour) consumes a mark strictly
                -- inside the radius. Only clear the local hunter's own mark.
                if pierce.burst then
                    local info = ig.weapon:get_MarkingShell()
                    local mark = info and info:get_Shell()
                    if open(mark) then
                        local a, b = position(shell), position(mark)
                        if a and b and distance2(a, b) < 16 then
                            ig.weapon:clearMarkingShell()
                            record("mark cleared")
                        end
                    end
                end
                local parent = shell:get_ParentShell()
                local own = parent ~= nil and owned(parent)
                local cloud = own and ig.clouds and ig.clouds[parent:get_address()]
                local hash = cloud and cloud.hash
                local paired = hash
                    and parent:isInUse()
                    and hash == (parent:get_NameHash() & 0xffffffff)
                    and children[hash] == (shell:get_NameHash() & 0xffffffff)
                local forwarded = paired and (cloud.sent or cloud.forwarding)
                -- Recheck the shooting info on start. The pool can reuse this address.
                if pending and pending.ticket and pierce.stack and pending.hash == (shell:get_NameHash() & 0xffffffff) then
                    local setup = shell:get_Setting()
                    if setup and setup:get_ShootingInfo() == pending.ticket then
                        pending.obj, pending.ticket = obj, nil
                        ig.ignitions[shell:get_address()] = pending
                        paired, forwarded = true, pending.forwarded
                        record("linked id=" .. pending.serial .. " level=" .. pending.level)
                    end
                end
                record(
                    "ignite localParent="
                        .. tostring(own)
                        .. " paired="
                        .. tostring(paired == true)
                        .. " forwarded="
                        .. tostring(forwarded == true)
                )
            else
                record(label)
            end
        end
        local function reportResult(ret)
            local st = thread.get_hook_storage()
            if st.igSensor then
                local result = sdk.to_int64(ret) & 0xffffffff
                record("pre req=940 clip=" .. st.igSensor .. " result=" .. result)
                st.igSensor = nil
                if result == 2 then return sdk.to_ptr(0) end
                return
            end
            if st.igPass then
                record(st.igPass)
                st.igPass = nil
                return sdk.to_ptr(st.igReject and 1 or 2) -- FAILURE in pre, otherwise PASS
            end
            local label = st.igDust
            st.igDust = nil
            local src = st.igCenter
            st.igCenter = nil
            local tier = st.igTier
            st.igTier = nil
            if not label then return end
            local result = sdk.to_int64(ret) & 0xffffffff
            record(label .. " result=" .. result)
            if src and result == 0 then burst(src) end
            if tier and result == 0 then applyTier(tier) end
        end
        local function hookEvent(class, name, arity, fn, label, result)
            -- Keep destruction, child pairing and hit resolution together during reactions.
            local shellHook = fn == shellEvent or fn == beginChild
            local function active()
                return ig.enabled and (ig.ready or (shellHook and (ig.clouds or ig.ignitions)))
            end
            local m = assert(sdk.find_type_definition("app." .. class):get_method(name))
            assert(m:get_name() == name and not m:is_static() and #m:get_param_types() == arity, name)
            if arity == 1 then assert(m:get_param_types()[1]:get_full_name() == "app.HitInfo", name) end
            if fn == beginCloud then
                local args = m:get_param_types()
                assert(args[1]:get_full_name() == "System.Int32" and args[2]:get_full_name() == "app.cShellShootingInfo", name)
            elseif fn == beginChild then
                local args = m:get_param_types()
                assert(args[3]:get_full_name() == "ace.cShellShootingInfoBase", name)
            end
            sdk.hook(m, function(args)
                if fn == beginChild and not (pierce.stack and ig.clouds) then return end
                if fn == beginCloud and not placing then return end
                if
                    fn == insectHit
                    and ig.ready
                    and ig.enabled
                    and feedback.observe
                    and ig.insectFlight
                    and sdk.to_managed_object(args[2]) == ig.insectFlight.bug
                then
                    guarded(function()
                        if insectAction(ig.insectFlight.bug) == ig.insectFlight.spec.id then
                            combat.insectContact(ig.insectFlight, ig.insectFlight.spec.label, sdk.to_managed_object(args[3]))
                        end
                    end)
                end
                if
                    fn == insectHit
                    and ig.ready
                    and ig.enabled
                    and feedback.observe
                    and ig.insectPass
                    and sdk.to_managed_object(args[2]) == ig.insectPass.bug
                then
                    guarded(function() combat.insectContact(ig.insectPass, "Kinsect pass", sdk.to_managed_object(args[3])) end)
                end
                if fn == insectUpdate and not ig.dust then return end
                if
                    active()
                    and ig.weapon
                    and ig.actor
                    and not ig.dustError
                    and (
                        feedback.observe
                        or fn == insectHit
                        or fn == create
                        or fn == beginCloud
                        or pierce.stack
                        or (fn == shellEvent and pierce.burst)
                        or (fn ~= shellEvent and pierce.powder)
                    )
                then
                    return watch(fn, sdk.to_managed_object(args[2]), args, label, result)
                end
            end, function(ret)
                if fn == insectHit and thread.get_hook_storage().igAutoDust then
                    autoHit = nil
                elseif fn == create and thread.get_hook_storage().igDustCreate then
                    placing = nil
                elseif active() then
                    if fn == insectHit and ig.dust then
                        watch(finishHit)
                    elseif fn == beginCloud and placing then
                        watch(returnedCloud, ret)
                    elseif fn == beginChild and pierce.stack and ig.clouds then
                        watch(returnedChild, ret)
                    elseif result and (feedback.observe or pierce.burst or pierce.stack) then
                        local override = watch(reportResult, ret)
                        if override then return override end
                    end
                end
                return ret
            end)
        end
        watch(function()
            assert(thread and thread.get_hook_storage, "hook storage unavailable")
            hookEvent("Wp10Insect", "update", 0, insectUpdate)
            hookEvent("Wp10Insect", "evAttackPostProcess", 1, insectHit)
            hookEvent("cHunterWp10Handling", "createDust", 3, create)
            hookEvent("mcShellPlWp10Dust", "onStart", 0, shellEvent, "cloud")
            hookEvent("mcShellPlWp10Dust", "evDmgPreProcess", 1, shellEvent, "dustPre", true)
            hookEvent("mcShellPlWp10Dust", "evDmgProcess", 1, shellEvent, "trigger", true)
            hookEvent("mcShellPlWp10Dust", "onDestroy", 0, shellEvent, "destroy")
            hookEvent("mcShellPlWp10DustIgnite", "onStart", 0, shellEvent, "ignite")
            hookEvent("mcShellPlWp10DustIgnite", "evAtkPreProcess", 1, shellEvent, "attackPre", true)
            hookEvent("mcShellPlWp10DustIgnite", "onDestroy", 0, shellEvent, "childEnd")
            hookEvent("Weapon", "createShell", 3, beginCloud)
            hookEvent("mcShellCallChildShell", "createChildShell", 4, beginChild)
        end)
    end

    function combat.watchShot()
        local at = shots[ig.mode]
        if not at or (ig.shot and ig.shot.done) or ig.frame < at - 6 then return end
        local tag = "Kinsect EX" .. (ig.mode - 900) .. " run=" .. meter.id .. " "
        if not ig.shot then ig.shot = {} end
        local ok, state = pcall(function()
            local bug = ig.weapon and ig.weapon:get_Insect()
            if not bug or bug:get_IsReserve() then return "absent" end
            local ctrl = bug:get_ActionController()
            local id = ctrl and ctrl:get_CurrentActionID()
            if not id then return "unknown" end
            local bc, bi = sdk.get_native_field(id, AT, "_Category"), sdk.get_native_field(id, AT, "_Index")
            local attached = bug:get_IsArmConst()
            if actions.isPierce(ig.mode) and bc == 0 and bi == 3 and attached == false and not ig.shot.penetrating then
                ig.shot.penetrating = true
                note(
                    "Pierce "
                        .. (ig.frame < at and "early" or "observed")
                        .. " bug/3 run="
                        .. meter.id
                        .. " F"
                        .. tostring(ig.frame)
                )
            end
            return string.format("%d/%d arm=%s", bc, bi, tostring(attached))
        end)
        if not ok then state = "unavailable" end
        local crossing = ig.frame >= at and not ig.shot.crossed
        if state ~= ig.shot.last or crossing then
            note(tag .. string.format("F%.2f %s %s", ig.frame, crossing and ("marker " .. at) or "sample", state))
            ig.shot.last = state
        end
        if crossing then ig.shot.crossed = true end
        if ig.frame >= at + 24 or not ok then
            if actions.isPierce(ig.mode) and not ig.shot.penetrating then
                note("Pierce unconfirmed run=" .. meter.id .. " F" .. tostring(ig.frame))
            end
            ig.shot.done = true
        end
    end

    -- Boost activation and midair evasion

    -- Keep the global timer and armor independent of action-local success.
    do
        local armor = sdk.find_type_definition("app.HunterDef.STATUS_FLAG"):get_field("HYPER_ARMOR"):get_data(nil)
        assert(armor == 8, "Unexpected retail passive status flag")
        function combat.passiveUpdate(layer, dt)
            local input = ig.stickInput
            if input then
                -- cLaggedKey tests the timer before decrementing. Releasing the
                -- button after its trigger is reserved does not cancel that trigger.
                if input.left <= 0 then
                    ig.stickInput = nil
                    local target = ig.passiveWindow()
                    local chord = mask.RB | mask.Y | mask.B
                    if input.pair and target and (ig.buttons & chord) ~= chord then
                        ig.passive = { src = ig.clip, f = ig.frame, target = target }
                    end
                else
                    input.left = single(input.left - dt)
                end
            end
            if ig.passiveArmor then
                ig.hunter:onHunterStatusFlag(armor)
                local left = single(ig.passiveArmor - dt)
                ig.passiveArmor = left >= 0 and left or nil
            end
            local s = ig.passive
            if not s then return end
            local target = s.target
            if ig.bank ~= 20 or ig.category ~= 2 or ig.actionIndex ~= target.host or ig.clip ~= s.src or ig.frame < s.f then
                ig.passive = nil
                return
            end
            if not s.spent then
                s.spent = true
                combat.startBoost()
                ig.gauge = ig.gauge - cost
                ig.passiveArmor = single(3 / 60)
                ig.hunter:onHunterStatusFlag(armor)
                note(string.format("Passive boost 2/%d at 20/%d F%.3f gauge=%.2f", ig.actionIndex, ig.clip, s.f, ig.gauge))
            end
            s.f = ig.frame
            if ig.frame < target.phase then return end
            -- Only the spin copies the previous frame. The two hold transitions
            -- select the existing 267/268 blend rows with their own F11 start.
            if target.clip == 920 then s.start = layer:get_PrevFrame() end
            actions.play(layer, target.clip, s)
            return true
        end
    end

    -- Ascendance starts Dodge Slash evasion before the inherited attack entry.
    -- Retail has no type 19. MAX explicitly skips the Bubble Dance count, and
    -- the native timer and dodge-skill receiver share this one duration query.
    function combat.bindDodgeSlash()
        local begin = assert(sdk.find_type_definition("app.HunterCharacter"):get_method("beginDodgeNoHit"))
        local types = begin:get_param_types()
        local skipCount = types[1]:get_field("MAX"):get_data(nil)
        local empty = ValueType.new(types[2])
        empty:set_field("_HasValue", false)
        local pending
        local skill = sdk.find_type_definition("app.cHunterSkill")
        sdk.hook(assert(skill:get_method("getDodgeNoHitTime")), function(args)
            if
                pending
                and (sdk.to_int64(args[3]) & 0xffffffff) == skipCount
                and sdk.to_managed_object(args[2]) == pending
            then
                thread.get_hook_storage().igSlashTime = sdk.float_to_ptr((20 + 3 * pending:getSkillDodgeNoHitLv()) / 60)
                pending = nil
                return sdk.PreHookResult.SKIP_ORIGINAL
            end
        end, function(ret)
            return thread.get_hook_storage().igSlashTime or ret
        end)
        local base = sdk.find_type_definition("app.Wp10Action.cWp10BatonAttackBase")
        sdk.hook(assert(base:get_method("doEnter")), function(args)
            if not ig.ready or not ig.enabled or reframework:is_drawing_ui() then return end
            local action = sdk.to_managed_object(args[2])
            if action:get_Chara() ~= ig.hunter then return end
            if action:get_type_definition():get_full_name() ~= "app.Wp10Action.cBatonBSlash" then return end
            pending = ig.hunter:get_HunterSkill()
            local ok, err = pcall(begin.call, begin, ig.hunter, skipCount, empty)
            local missed = pending ~= nil
            pending = nil
            if not ok then
                note("Dodge Slash evasion failed " .. tostring(err))
            elseif missed then
                note("Dodge Slash duration query missing")
            end
        end, function(ret) return ret end)
    end

    -- Retail still handles beginDodgeNoHit(11) and any ordinary dodge skills.
    -- The extra receiver belongs to the local weapon, never the hunter pool.
    function combat.bindEvade()
        local disabled
        local function owned(s, shell)
            local setup = shell:get_Setting()
            return setup and setup:get_ShootingInfo() == s.ticket
        end
        local function release(s)
            -- The native component can expire before the action exits.
            local shell = s.shell
            if shell and shell:get_Valid() and shell:isInUse() and not shell:isRequestDestroy() and owned(s, shell) then
                local reason = sdk.find_type_definition("ace.ShellDef.ShellDestroyRequestType"):get_field("LIFESPAN")
                shell:requestDestroy(reason:get_data(nil))
            end
            if s.handler == ig.hunter:get_WeaponHandling() then s.handler:resetMikiriCashInfo() end
        end
        function combat.endEvade(clear)
            local s = ig.evade
            ig.evade = nil
            if clear then ig.evadeBonus = nil end
            if s then
                local ok, err = pcall(release, s)
                if not ok then
                    disabled = true
                    note("Air dodge release failed " .. tostring(err))
                end
            end
        end
        local function isolate(fn, ...)
            local ok, err = pcall(fn, ...)
            if not ok then
                disabled = true
                combat.endEvade(true)
                note("Perfect air dodge disabled " .. tostring(err))
            end
        end
        local function enter(action)
            if action:get_Chara() ~= ig.hunter then return end
            -- The original doEnter finishes by writing a zero landing delay.
            ig.hunter:set_field("_LandIgnoreTimer", single(0.2))
            if disabled then return end
            local wp = ig.hunter:get_Weapon()
            local list = wp:get_field("_ShellCreateController"):get_ShellList()
            local package = list:getShellPackage(10)
            assert(package and (package:get_ShellNameHash() & 0xffffffff) == 0x4d1899e4
                and package:get_AttackCollisionID() == 6, "Missing WP10 air dodge in IGGallery.pak")
            ig.weapon:resetMikiriCashInfo()
            ig.evade = { action = action, handler = ig.weapon }
        end
        local rates = { [0] = 1, 1.05, 1.10, 1.15, 1.20, 1.25 }
        local function setLifetime(shell)
            local skill = ig.hunter:get_HunterSkill()
            local rate = single(rates[skill:getSkillDodgeNoHitLv()])
            local prepare = ig.hunter:get_field("_HunterComp"):get_field("Prepare")
            local active = prepare:get_ActiveSkillController()
            if active and active:call("isWearActiveMantle(app.HunterDef.ACTIVE_SKILL)", 3) then
                rate = rate * single(1.2)
            end
            if ig.boost > 0 then rate = rate * 1.5 end
            -- Only this instance's TIMER changes. Both skill sensors and the
            -- shared parameter object retain their original lifetimes.
            local timer = shell:get_field("_LifeTimer")
            local duration = single(timer:get_field("_Limit") * rate)
            timer:set_field("_Limit", duration)
            shell:set_field("_LifeTimer", timer)
            note(("Air dodge sensor WP10 %.4fs"):format(duration))
        end
        local function begin(s)
            if ig.hunter:get_WeaponHandling() ~= s.handler then
                combat.endEvade(true)
                return
            end
            if s.action:get_field("_Phase") ~= 0 then return end
            -- MOT 71-74 raise this once at F0. The getter consumes the event.
            local track = ig.hunter:get_field("_HunterMotionSupporter"):get_BaseBasicMotionSeq()
            if not track:get_ActionTrg3() then return end
            local info = sdk.create_instance("app.cShellShootingInfo"):add_ref()
            info:call(".ctor()")
            local transform = ig.actor:get_Transform()
            local pos, rot = info:get_StartPos(), info:get_StartRot()
            pos:set_field("_HasValue", true)
            pos:set_field("_Value", transform:get_Position())
            rot:set_field("_HasValue", true)
            rot:set_field("_Value", transform:get_Rotation())
            info:set_StartPos(pos)
            info:set_StartRot(rot)
            local shell = s.handler:createShell(10, info, nil)
            s.ticket = info
            ig.hunter:onHunterContinueFlag(0)
            if shell and shell:get_Valid() then
                assert(owned(s, shell), "WP10 air dodge ticket mismatch")
                s.shell = shell
                setLifetime(shell)
            else
                note("WP10 air dodge no immediate receiver")
            end
        end
        -- Retail skips Weapon.evShell_PostShoot on a deferred creation.
        -- The pool activates that receiver after setup, before its first hit.
        local function delayed(s, ptr)
            local shell = sdk.to_managed_object(ptr)
            if not shell or not shell:get_Valid() or not owned(s, shell) then return end
            local owner = shell:get_ShellOwner()
            local wp = ig.hunter:get_Weapon()
            if not wp or owner ~= wp:get_GameObject() or ig.hunter:get_WeaponHandling() ~= s.handler
                or ig.baseController:get_CurrentAction() ~= s.action then return end
            s.shell = shell
            setLifetime(shell)
            wp:evShell_PostShoot(shell)
            local controller = wp:get_field("_ShellCreateController")
            shell:set_field("IsMasterShell", controller:getMaster(shell, owner))
            note("WP10 air dodge deferred receiver bound")
        end
        local function vibrate()
            local guid = ValueType.new(sdk.find_type_definition("System.Guid"))
            guid:write_dword(0, 4009080684)
            guid:write_dword(4, 1259802196)
            guid:write_dword(8, 2796665530)
            guid:write_dword(12, 97094928)
            local pos = ValueType.new(sdk.find_type_definition("System.Nullable`1<via.vec3>"))
            pos:set_field("_HasValue", false)
            sdk.get_managed_singleton("app.AppPadVibrationManager"):call(
                "requestVibration(System.Guid, via.GameObject, ace.cJointHash, System.Nullable`1<via.vec3>, System.Boolean)",
                guid,
                nil,
                nil,
                pos,
                false
            )
        end
        local function contact(args)
            local s = ig.evade
            -- Weapon hit handling requests destruction before doHitMikiri.
            -- Observe the matching receiver before native skill deduplication.
            if sdk.to_managed_object(args[2]) ~= ig.hunter
                or not s.shell:get_Valid()
                or sdk.to_managed_object(args[3]):get_DamageObj() ~= s.shell:get_GameObject()
                or not owned(s, s.shell)
                or s.shell:get_field("_LifeTimer"):get_field("_IsTimeOut")
                or ig.baseController:get_CurrentAction() ~= s.action
                or ig.hunter:get_WeaponHandling() ~= s.handler
                or ig.hunter:get_StandState() ~= 1
                or ig.hunter:checkHunterContinueFlag(92)
            then
                return
            end
            s.won, ig.evadeBonus = true, true
            ig.hunter:startHyperArmorTimer(0.5)
            note("Perfect air dodge")
            if vibrate then
                local ok, err = pcall(vibrate)
                if not ok then
                    vibrate = nil
                    note("Air dodge vibration disabled " .. tostring(err))
                end
            end
        end
        isolate(function()
            local dodge = sdk.find_type_definition("app.Wp10Action.cAirDodge")
            sdk.hook(assert(dodge:get_method("doEnter")), function(args)
                if ig.ready and ig.enabled and not reframework:is_drawing_ui() then
                    thread.get_hook_storage().igAirLaunch = sdk.to_managed_object(args[2])
                end
            end, function(ret)
                local action = thread.get_hook_storage().igAirLaunch
                if action then isolate(enter, action) end
                return ret
            end)
            sdk.hook(assert(dodge:get_method("doUpdate")), function(args)
                local s = ig.evade
                if s and not s.ticket and sdk.to_managed_object(args[2]) == s.action then
                    thread.get_hook_storage().igAirDodge = s
                end
            end, function(ret)
                local s = thread.get_hook_storage().igAirDodge
                if s and s == ig.evade then isolate(begin, s) end
                return ret
            end)
            local pool = sdk.find_type_definition("ace.ShellPoolManagerBase")
            sdk.hook(assert(pool:get_method("activateShell")), function(args)
                local s = ig.evade
                if s and s.ticket and not s.shell and ig.ready and ig.enabled then isolate(delayed, s, args[3]) end
            end, function(ret) return ret end)
            -- cAirDodge inherits exit. Release before another action starts,
            -- including consecutive air dodges with the same action ID.
            local base = sdk.find_type_definition("app.cCharacterActionBase")
            sdk.hook(assert(base:get_method("exit")), function(args)
                if ig.evade and sdk.to_managed_object(args[2]) == ig.evade.action then combat.endEvade(false) end
            end, function(ret) return ret end)
            local hunter = sdk.find_type_definition("app.HunterCharacter")
            sdk.hook(assert(hunter:get_method("doHitMikiri")), function(args)
                local s = ig.evade
                if s and s.shell and not s.won and ig.ready and ig.enabled then isolate(contact, args) end
            end, function(ret) return ret end)
        end)
    end

    -- Kinsect flight, contact and recall

    -- The source renews a loop on each update. Retail creates a new container
    -- for every request, so keep one handle per flight and finish only that handle.
    function combat.bindEffects()
        local managerType = assert(sdk.typeof("via.effect.script.ObjectEffectManager2"))
        local function request(owner, group, id)
            assert(re.on_script_reset, "Loop effects require a script reset callback")
            local manager = owner:get_GameObject():getComponent(managerType)
            assert(manager:hasStandardDataElement(group, id, -1), "Missing IGGallery effect")
            return assert(manager:call("requestEffectFromFsm(System.UInt32, System.UInt32, System.Int32)", group, id, -1))
        end
        local function play(owner, group, id)
            local ok, effect = pcall(request, owner, group, id)
            if ok then return effect end
            note(("Effect %d/%d unavailable %s"):format(group, id, tostring(effect)))
        end
        local function stop(effect)
            if not effect then return end
            local ok, err = pcall(effect.finishAll, effect)
            if not ok then note("Effect finish failed " .. tostring(err)) end
        end

        local flight, handle
        local function finish()
            stop(handle)
            if handle and feedback.observe then note("Kinsect light finish run=" .. flight.run) end
            flight, handle = nil, nil
        end
        function combat.insectLight(r)
            if flight == r then return end
            finish()
            flight = r
            handle = play(r.bug, 10, 1)
            if not handle then return end
            ui.playEffectSound(3768910015)
            if feedback.observe then note("Kinsect light start run=" .. r.run .. " effect=10/1") end
        end
        function combat.checkInsectLight()
            if not flight then return end
            if
                ig.ready
                and ig.enabled
                and (flight == ig.dust or (flight == ig.insectFlight and flight.id == 12 and not flight.recover))
            then
                return
            end
            finish()
        end
        -- The weapon owns 550. Its loop and end burst use separate groups.
        -- A red pickup or a weapon change cancels the loop without spending red.
        local reserve, weapon, glow, remaining
        function combat.updateEffects()
            combat.checkInsectLight()
            local active = ig.ready and ig.enabled
            local wait = active and ig.redWait
            if reserve and (wait ~= reserve or weapon ~= ig.dustOwner) then
                stop(glow)
                if active and reserve.spent and weapon == ig.dustOwner and play(weapon, 90, 13) then
                    ui.playEffectSound(3379961174)
                end
                reserve, weapon, glow, remaining = nil, nil, nil, nil
            end
            if not wait then return end
            if not reserve then
                reserve, weapon = wait, ig.dustOwner
                glow = play(weapon, 90, 12)
                if glow and feedback.observe then ui.feedbackLog("red_effect 90/12") end
            end
            if glow and remaining ~= wait.remaining then
                remaining = wait.remaining
                -- The HUD shows time left. ExtractAmount tracks the fraction spent.
                local ok, err = pcall(
                    glow.call, glow, "setExternParameter(System.String, System.Single)",
                    "ExtractAmount", single(1.0 - remaining / redDuration)
                )
                if not ok then
                    stop(glow)
                    glow = nil
                    note("ExtractAmount unavailable " .. tostring(err))
                end
            end
        end
        if re.on_script_reset then
            re.on_script_reset(function()
                combat.endEvade(true)
                finish()
                stop(glow)
                reserve, weapon, glow, remaining = nil, nil, nil, nil
            end)
        end
    end
    -- Keep the retail controller. Its pass instances are reused by ordinary moves.
    function combat.bindKinsect()
        local pass = "app.Wp10InsectAction."
        local neutral = {
            clip = 910,
            host = 0,
            at = 13,
            id = 25,
            class = pass .. "cPassUpperL",
            base = 3,
            motion = 116,
            attack = 103,
            z = 3.0,
        }
        local spin = {
            clip = 920,
            host = 11,
            at = 29,
            id = 32,
            class = pass .. "cPassAround",
            base = 4,
            motion = 114,
            attack = 100,
            z = 5.32,
        }
        local function isID(id, category, index)
            return id
                and sdk.get_native_field(id, AT, "_Category") == category
                and sdk.get_native_field(id, AT, "_Index") == index
        end
        local function source(spec)
            if not ig.ready or not ig.enabled or ig.mode ~= spec.clip or ig.hostIndex ~= spec.host or ig.run.passIssued then
                return
            end
            local at = actions.liveFrame()
            if not at or at < spec.at or ig.hunter:get_WeaponHandling() ~= ig.weapon or ig.weapon:get_Hunter() ~= ig.hunter then
                return
            end
            local ctrl = ig.hunter:get_BaseActionController()
            if not isID(ctrl:get_CurrentActionID(), 2, spec.host) then return end
            return ctrl:get_CurrentAction(), at
        end
        local function localBug(bug)
            return bug and bug == ig.weapon:get_Insect() and not bug:get_IsReserve() and bug:get_Hunter() == ig.hunter
        end
        function combat.requestInsect(bug, index)
            local id = ValueType.new(AT)
            sdk.set_native_field(id, AT, "_Category", 0)
            sdk.set_native_field(id, AT, "_Index", index)
            bug:call("requestChangeAction(ace.ACTION_ID, System.Boolean)", id, false)
        end
        local function arm(bug, spec, at)
            local motion = bug:get_MotionComponent()
            assert(
                motion:call("hasMotion(System.UInt32, System.UInt32)", 0, spec.motion) == true,
                "Missing kinsect motion 0/" .. spec.motion
            )
            ig.run.passIssued = true
            ig.run.passPending = { bug = bug, spec = spec, run = meter.id }
            ui.feedbackLog("insect_request host=" .. spec.id .. " motion=" .. spec.motion, at)
        end
        -- Hold, landing, spin and marking hosts delegate to cWp10BatonAttackBase.
        -- Consume the end of the windup before execAction records the whole action as ended.
        function combat.finishWindup(ret)
            local st = thread.get_hook_storage()
            local run = st.igWindupRun
            if not run or run ~= ig.run or (sdk.to_int64(ret) & 0xffffffff) ~= 1 then return end
            local nextClip = ig.mode == 923 and 924 or actions.launches[ig.mode]
            local ctrl = ig.baseController
            if
                not nextClip
                or not ig.ready
                or not ig.enabled
                or reframework:is_drawing_ui()
                or ig.hunter:get_WeaponHandling() ~= ig.weapon
                or ig.playArea(ig.hunter) ~= ig.area
                or ctrl:get_field("_ChangeActionRequest")
                or ctrl:get_field("_EndActionRequest")
                or not ig.readSource(ig.layerRef)
                or not actions.isHost()
                or ig.bank ~= 20
                or ig.clip ~= ig.mode
                or not ig.layerRef:get_StateEndOrNextEndOfMotion()
                or not ig.hunter:get_Landed()
            then
                return
            end
            local origin = ig.actor:get_Transform():get_Position()
            run.last = ig.frame
            actions.play(ig.layerRef, nextClip)
            if ig.mode ~= nextClip then return end
            -- The old motion clock can survive the ID change for one update.
            if ig.layerRef:get_MotionID() == nextClip and ig.layerRef:get_Frame() > 0 then ig.layerRef:set_Frame(0.0) end
            ig.run.originY, ig.run.startX, ig.run.startZ = origin.y, origin.x, origin.z
            ig.run.launchSource, ig.run.axis = run.id, run.axis
            st.igResult = 0
            note(("%s END -> EX%d run=%d source=%d F%.3f"):format(
                nextClip == 924 and "Rise" or "Spin", nextClip - 900, meter.id, run.id, ig.frame
            ))
        end
        local function shoot(args, storage)
            if
                ig.ready
                and ig.enabled
                and (ig.mode == 923 or actions.launches[ig.mode])
                and ig.baseController:get_CurrentAction() == sdk.to_managed_object(args[2])
            then
                storage.igWindupRun = ig.run
            end
            local action, at = source(neutral)
            if not action or action ~= sdk.to_managed_object(args[2]) then return end
            local track = ig.hunter:get_field("_HunterMotionSupporter"):get_field("_BaseBasicMotionSeq")
            if not track:get_field("_ShootTrg") then return end
            local bug = ig.weapon:get_Insect()
            if not localBug(bug) or not bug:get_GameObject() then return end
            arm(bug, neutral, at)
            -- The dedicated Beta action consumes the bit before its shared update.
            track:set_field("_ShootTrg", false)
            combat.requestInsect(bug, neutral.id)
        end
        local function joint(args)
            local action, at = source(spin)
            if not action or action:get_field("_InsectFightTogetherType") ~= 13 then return end
            local bug = sdk.to_managed_object(args[2])
            if not localBug(bug) or not isID(sdk.to_valuetype(args[3], AT), 0, spin.id) then return end
            -- The native pass already includes the stamina, timing, mirror and speed.
            arm(bug, spin, at)
        end
        local function restore()
            local st = thread.get_hook_storage()
            local saved = st.igPass
            if not saved then return end
            saved.action:set_field("_AttackType", saved.attack)
            if saved.motion then
                saved.action:set_field("_MotionSetID", saved.motion)
                saved.action:set_field("_MoveDistZ", saved.z)
            end
            st.igPass = nil
        end
        local function overlay(action, spec, enter)
            local saved = { action = action, attack = action:get_field("_AttackType") }
            assert(saved.attack == spec.base, "Kinsect pass type changed")
            if enter then
                saved.motion = action:get_field("_MotionSetID")
                saved.z = action:get_field("_MoveDistZ")
            end
            thread.get_hook_storage().igPass = saved
            action:set_field("_AttackType", spec.attack)
            if enter then
                action:set_field("_MotionSetID", spec.motion)
                action:set_field("_MoveDistZ", spec.z)
            end
        end
        local function enter(args)
            if not ig.ready or not ig.enabled or not ig.run then return end
            local pending = ig.run.passPending
            if not pending then return end
            local action = sdk.to_managed_object(args[2])
            local bug, spec = pending.bug, pending.spec
            if action:get_Insect() ~= bug then return end
            ig.run.passPending = nil
            if
                not localBug(bug)
                or action:get_Hunter() ~= ig.hunter
                or action:get_type_definition():get_full_name() ~= spec.class
            then
                return
            end
            overlay(action, spec, true)
            if spec == neutral then
                local before = bug:get_ExtraStockNum()
                bug:addExtraStockNum()
                ui.feedbackLog(
                    "insect_capacity before="
                        .. before
                        .. " after="
                        .. bug:get_ExtraStockNum()
                        .. " latched="
                        .. tostring(bug:get_IsAddingExtraStock())
                )
            end
            pending.action = action
            ig.insectPass = pending
            ui.feedbackLog(
                "insect_enter host=" .. spec.id .. " motion=" .. spec.motion .. " attack=" .. spec.attack .. " z=" .. spec.z
            )
        end
        local function update(args)
            local flight = ig.insectPass
            if not flight or not ig.ready or not ig.enabled or sdk.to_managed_object(args[2]) ~= flight.action then return end
            if localBug(flight.bug) then overlay(flight.action, flight.spec, false) end
        end
        -- The attack application and the resulting hit can outlive the hunter's run.
        -- Keep the initiating run number, never charge them to a later baton swing.
        local function setInsectMotion(bug, mid, frames, kind)
            local mot = bug:get_InsectMotion()
            if mot:getCurrentMotIndex() == mid then return end
            local d = ValueType.new(sdk.find_type_definition("ace.MOTION_SET_DETAIL"))
            for key, value in pairs({
                StartFrame = 0,
                InterpolationFrame = frames,
                InterpolationMode = kind,
                InterpolationCurve = 0,
            }) do
                local part = d:get_field(key)
                part:set_field("_HasValue", true)
                part:set_field("_Value", value)
                d:set_field(key, part)
            end
            mot:get_field("_MotSpt"):setMotionEx(mid, 0, d)
            bug:get_MotionComponent():getLayer(0):set_Speed(1)
            return true
        end
        -- P25 SHORT has its own sub-action. Let the local hunter choose the aim,
        -- validate stamina and issue the order once. The controller copies the ID.
        local function shortOrder(args)
            if
                not combat.shortTarget
                or not ig.ready
                or not ig.enabled
                or not pierce.enabled
                or not combat.boosting()
            then
                return
            end
            local action = sdk.to_managed_object(args[2])
            if action:get_Chara() ~= ig.hunter or ig.hunter:get_WeaponHandling() ~= ig.weapon then return end
            local bug = ig.weapon:get_Insect()
            if not localBug(bug) then return end
            local id = action:get_field("_InsectAction")
            assert(isID(id, 0, 2), "Unexpected short kinsect order")
            local host = ValueType.new(AT)
            sdk.set_native_field(host, AT, "_Category", 0)
            sdk.set_native_field(host, AT, "_Index", 3)
            local order = { action = action, bug = bug, id = id }
            thread.get_hook_storage().igShort = order
            combat.shortSight(order)
            action:set_field("_InsectAction", host)
        end
        local short = {
            id = 3,
            original = 1,
            attack = 104,
            label = "Sub tornado",
            start = 7,
            finish = 8,
            inFrames = 0,
            outFrames = 5,
            outMode = 1,
        }
        local dive = {
            id = 12,
            original = 2,
            attack = 105,
            label = "Boost dive",
            start = 111,
            finish = 112,
            inFrames = 10,
            outFrames = 60,
            outMode = 2,
        }
        local function queuedInsect(bug, index)
            local ctrl = bug:get_ActionController()
            if not ctrl:get_field("_ChangeActionRequest") then return false end
            local id = ctrl:get_field("_NextActionID")
            if sdk.get_native_field(id, AT, "_Category") < 0 or sdk.get_native_field(id, AT, "_Index") < 0 then
                id = ctrl:get_CurrentActionID()
            end
            return isID(id, 0, index)
        end
        local function queueFlight(bug, spec)
            ig.flightPending = { bug = bug, run = meter.seq, spec = spec, id = spec.id }
            if feedback.observe then note(spec.label .. " queued run=" .. meter.seq) end
        end
        local function afterShort()
            local st = thread.get_hook_storage()
            local order = st.igShort
            if not order then return end
            st.igShort = nil
            order.action:set_field("_InsectAction", order.id)
            if order.arg then order.arg:set_StartSightPos(order.point) end
            if order.action:get_field("_IsEnableInsectAction") and queuedInsect(order.bug, short.id) then
                combat.shortTarget(order.bug)
                queueFlight(order.bug, short)
            end
        end
        -- 350 has no retail consumer. The two landing clips already consume
        -- their own signal and order 12, so observe only the accepted request.
        local function shootDive(args, storage)
            if not ig.ready or not ig.enabled then return end
            local action = sdk.to_managed_object(args[2])
            if action:get_Chara() ~= ig.hunter or ig.hunter:get_WeaponHandling() ~= ig.weapon then return end
            local ctrl = ig.hunter:get_BaseActionController()
            if ctrl:get_CurrentAction() ~= action or ig.layerRef:get_MotionBankID() ~= 20 then return end
            local clip = ig.layerRef:get_MotionID()
            local host = ({ [350] = 50, [352] = 51, [358] = 52 })[clip]
            if not host or not isID(ctrl:get_CurrentActionID(), 2, host) then return end
            local track = ig.hunter:get_field("_HunterMotionSupporter"):get_field("_BaseBasicMotionSeq")
            if not track:get_field("_ShootTrg") then return end
            if clip == 350 then track:set_field("_ShootTrg", false) end
            local bug = ig.weapon:get_Insect()
            if
                not localBug(bug)
                or not bug:get_GameObject()
                or not isID(bug:get_ActionController():get_CurrentActionID(), 0, 11)
            then
                return
            end
            if clip == 350 then
                if queuedInsect(bug, dive.id) then return end
                combat.requestInsect(bug, dive.id)
            end
            if ig.boost > 0 then storage.igDive = bug end
        end
        local function afterDive()
            local st = thread.get_hook_storage()
            local bug = st.igDive
            if not bug then return end
            st.igDive = nil
            if queuedInsect(bug, dive.id) then queueFlight(bug, dive) end
        end
        local function replaceFlight(args)
            if combat.autoRecover(args) then return 0 end
            if ig.flightPending and sdk.to_managed_object(args[2]) == ig.flightPending.bug then ig.flightPending = nil end
        end
        local function flightCurrent(r)
            return localBug(r.bug) and isID(r.bug:get_ActionController():get_CurrentActionID(), 0, r.id)
        end
        function combat.flightTick()
            local r = ig.flightPending
            if r and (not ig.ready or not localBug(r.bug) or not queuedInsect(r.bug, r.id)) then ig.flightPending = nil end
            r = ig.insectFlight
            if r and (not ig.ready or not flightCurrent(r)) then
                ig.insectFlight = nil
                if feedback.observe then note(r.spec.label .. " exit run=" .. r.run) end
            end
        end
        local function flightEnter(action, spec)
            local bug = action:get_Insect()
            if ig.insectFlight and bug == ig.insectFlight.bug then ig.insectFlight = nil end
            local r = ig.flightPending
            if not r or bug ~= r.bug then return end
            ig.flightPending = nil
            if r.spec ~= spec or action:get_Hunter() ~= ig.hunter or not flightCurrent(r) then return end
            ig.dust = nil
            r.action = action
            ig.insectFlight = r
            r.entering = true
            if spec == dive then bug:addExtraStockNum() end
            if feedback.observe then note(spec.label .. " enter run=" .. r.run .. " insect=" .. spec.id) end
            return true
        end
        local function diveEnter(args)
            if ig.ready and ig.enabled and (ig.flightPending or ig.insectFlight) then
                flightEnter(sdk.to_managed_object(args[2]), dive)
            end
        end
        local function flightUpdate(args)
            local r = ig.insectFlight
            if not r or not ig.ready or not ig.enabled or sdk.to_managed_object(args[2]) ~= r.action then return end
            if r.id ~= r.spec.id or not flightCurrent(r) then
                ig.insectFlight = nil
                return
            end
            if r.spec == dive then combat.insectLight(r) end
            r.updating = true
        end
        local function endFlightCall()
            local r = ig.insectFlight
            if r then
                r.entering, r.updating = nil, nil
            end
        end
        local function flightReset(args)
            if combat.autoRequest(args) then return end
            local r = ig.insectFlight
            if
                not r
                or not r.entering
                or sdk.to_managed_object(args[2]) ~= r.bug
                or (sdk.to_int64(args[3]) & 0xffffffff) ~= r.spec.original
            then
                return
            end
            args[3] = sdk.to_ptr(r.spec.attack)
            if feedback.observe then note(r.spec.label .. " reset run=" .. r.run .. " attack=" .. r.spec.attack) end
        end
        local function flightActive(args)
            local r = ig.insectFlight
            if
                not r
                or not r.updating
                or sdk.to_managed_object(args[2]) ~= r.bug
                or (sdk.to_int64(args[3]) & 0xffffffff) ~= r.spec.original
            then
                return
            end
            args[3] = sdk.to_ptr(r.spec.attack)
            thread.get_hook_storage().igMulti = r.bug
            if feedback.observe and not r.logged then
                r.logged = true
                note(r.spec.label .. " active run=" .. r.run .. " attack=" .. r.spec.attack)
            end
            return true
        end
        -- Only the exact 12 -> 7 and 12 -> 8 -> 7 paths keep the final animation.
        local function diveRecovery(args)
            local r = ig.insectFlight
            if not r or r.spec ~= dive or not ig.ready or not ig.enabled then return end
            local action = sdk.to_managed_object(args[2])
            if action:get_Insect() ~= r.bug or action:get_Hunter() ~= ig.hunter or not localBug(r.bug) then return end
            local ctrl = r.bug:get_ActionController()
            if not isID(ctrl:get_PrevActionID(), 0, r.id) then
                ig.insectFlight = nil
                return
            end
            local current = ctrl:get_CurrentActionID()
            if r.id == 12 and isID(current, 0, 8) then
                r.id = 8
            elseif isID(current, 0, 7) then
                r.recover = action
            else
                ig.insectFlight = nil
            end
        end
        local function afterIdle()
            local r = ig.insectFlight
            if not r or not r.recover then return end
            -- Retail tests >3 after adding game delta. Beta tests >0 in this path.
            r.recover:set_field("_IdleTimer", 3.0)
            ig.insectFlight = nil
            if feedback.observe then note("Boost dive return run=" .. r.run .. " from=" .. r.id) end
        end
        local function flightMotion(args)
            local r = ig.insectFlight
            if
                not r
                or not (r.entering or r.updating or r.recover)
                or sdk.to_managed_object(args[2]) ~= r.bug:get_InsectMotion()
                or (sdk.to_int64(args[3]) & 0xffffffff) ~= 0
            then
                return
            end
            local mid = sdk.to_int64(args[4]) & 0xffffffff
            if r.recover then
                if mid ~= 0 then return end
                r.recover:set_field("_IsOtherMotPlaying", true)
                return 0
            end
            if mid ~= (r.entering and 7 or 8) then return end
            local spec = r.spec
            mid = r.entering and spec.start or spec.finish
            local blend = r.entering and spec.inFrames or spec.outFrames
            if setInsectMotion(r.bug, mid, blend, r.entering and 1 or spec.outMode) and feedback.observe then
                note(spec.label .. " motion run=" .. r.run .. " clip=" .. mid .. " blend=" .. blend)
            end
            return 0
        end
        local function activate(args)
            if combat.autoRequest(args) or flightActive(args) then return end
            local flight = ig.insectPass
            if not flight or not ig.ready or not ig.enabled or sdk.to_managed_object(args[2]) ~= flight.bug then return end
            local id = sdk.to_int64(args[3]) & 0xffffffff
            if id == flight.spec.attack then thread.get_hook_storage().igMulti = flight.bug end
            if not feedback.observe then return end
            local layer = flight.bug:get_MotionComponent():getLayer(0)
            local bank, clip = layer:get_MotionBankID(), layer:get_MotionID()
            if flight.lastID == id and flight.bank == bank and flight.clip == clip then return end
            flight.lastID, flight.bank, flight.clip = id, bank, clip
            note(
                string.format(
                    "Kinsect pass active run=%d motion=%d/%d F%.2f attack=%d",
                    flight.run,
                    bank,
                    clip,
                    layer:get_Frame(),
                    id
                )
            )
        end
        local function afterActivate()
            local st = thread.get_hook_storage()
            if not st.igMulti then return end
            -- Retail omits the extra ID range that sets MULTI_HIT_ACTION after the request.
            st.igMulti:onInsectActionFlag(4)
            st.igMulti = nil
        end
        function combat.insectContact(flight, label, hit)
            local index = hit:get_AttackIndex()
            if not index then return end
            local attack = hit:get_AttackData()
            if not attack then return end
            note(
                string.format(
                    "%s callback run=%d hit=%d multi=%d data=%d/%d raw=%.3f",
                    label,
                    flight.run,
                    hit:get_HitID(),
                    hit:get_MultiHitCount(),
                    index:get_field("_Resource"),
                    index:get_field("_Index"),
                    attack:get_OriginalAttack()
                )
            )
        end
        local function finish(args)
            local flight = ig.insectPass
            if flight and flight.action == sdk.to_managed_object(args[2]) then
                ig.insectPass = nil
                note("Kinsect pass exit run=" .. flight.run .. " motion=" .. flight.spec.motion)
            end
        end
        -- EX15/16 share the accepted local order and the powder lifetime. The
        -- controller still owns entering, exiting and updating the insect itself.
        local function tornadoEnter(args)
            if
                ig.ready
                and ig.enabled
                and (ig.flightPending or ig.insectFlight)
                and flightEnter(sdk.to_managed_object(args[2]), short)
            then
                return
            end
            local r = ig.dust
            if not ig.ready or not ig.enabled or not r then return end
            local action = sdk.to_managed_object(args[2])
            local bug = r.bug
            if action:get_Insect() ~= bug then return end
            if
                r.action
                or not localBug(bug)
                or action:get_Hunter() ~= ig.hunter
                or r.run ~= meter.id
                or not actions.isPierce(ig.mode)
                or not actions.liveFrame()
            then
                ig.dust = nil
                return
            end
            local motion = bug:get_MotionComponent()
            for i = 110, 112 do
                assert(motion:call("hasMotion(System.UInt32, System.UInt32)", 0, i) == true, "Missing kinsect motion 0/" .. i)
            end
            action:setMotion(110)
            r.action, r.phase = action, 0
            bug:resetHitID(101)
            bug:addExtraStockNum()
            if feedback.observe then note("Pierce tornado enter run=" .. r.run .. " motion=110 attack=101") end
            return 0
        end
        local function tornadoUpdate(args)
            if ig.insectFlight and ig.insectFlight.spec == short then
                flightUpdate(args)
                return
            end
            local r = ig.dust
            if not ig.ready or not ig.enabled or not r or not r.action or sdk.to_managed_object(args[2]) ~= r.action then
                return
            end
            local bug = r.bug
            if not localBug(bug) or not isID(bug:get_ActionController():get_CurrentActionID(), 0, 3) then
                ig.dust = nil
                return
            end
            combat.insectLight(r)
            local nextID
            if bug:get_field("Stamina"):get_field("_Value") <= 0 then
                nextID = 4
            else
                bug:onInsectActionFlag(1)
                bug:requestActiveAttackCol(101)
                bug:onInsectActionFlag(4)
                local target = bug:get_TargetPos()
                if target:get_field("_HasValue") then
                    local pos = target:get_field("_Value")
                    bug:moveToPos(pos, bug:getGrowParam_Speed(), r.phase ~= 0)
                    bug:enableCheckHitTerrain(true)
                    if bug:get_IsHittedTerrain() then
                        bug:clearHoverTimer()
                        nextID = 8
                    else
                        if bug:checkArrive(pos, 10) and r.phase ~= 2 then
                            setInsectMotion(bug, 112, 60, 2)
                            r.phase = 2
                        end
                        if bug:checkArrive(pos, 0.1) then
                            bug:clearHoverTimer()
                            bug:setMovedVelocity()
                            nextID = 7
                        end
                    end
                end
                if not nextID and r.phase == 0 and bug:get_InsectMotion():isMotionEnd() then
                    r.action:setMotion(111)
                    r.phase = 1
                end
                if feedback.observe and r.logged ~= r.phase then
                    r.logged = r.phase
                    local layer = bug:get_MotionComponent():getLayer(0)
                    note(
                        string.format(
                            "Pierce tornado run=%d phase=%d motion=%d/%d F%.2f attack=101",
                            r.run,
                            r.phase,
                            layer:get_MotionBankID(),
                            layer:get_MotionID(),
                            layer:get_Frame()
                        )
                    )
                end
            end
            if not nextID then return 0 end
            combat.requestInsect(bug, nextID)
            if feedback.observe then note("Pierce tornado exit request run=" .. r.run .. " insect=" .. nextID) end
            return 1
        end
        local function bind(cls, name, n, pre, post)
            local method = assert(sdk.find_type_definition(cls):get_method(name))
            assert(not method:is_static() and #method:get_param_types() == n, name)
            sdk.hook(method, function(args)
                -- A nested kinsect request can change the current hook context.
                local storage = thread.get_hook_storage()
                local ok, result = pcall(pre, args, storage)
                if not ok then
                    if post == restore then restore() end
                    ig.failure(result)
                elseif result ~= nil then
                    storage.igResult = result
                    return sdk.PreHookResult.SKIP_ORIGINAL
                end
            end, function(ret)
                local storage = thread.get_hook_storage()
                if post then guarded(post, ret) end
                local result = storage.igResult
                if result ~= nil then return sdk.to_ptr(result) end
                return ret
            end)
        end
        do
            -- The source reads the same four globals in cWander and on a 0/9 hit.
            -- Leave the shared GLOBAL untouched so other insects keep retail timing.
            local autoDelay = { [0] = 2.0, 4.0, 3.0, 1.0 }
            local function autoParam(bug, index)
                if not ig.ready or not ig.enabled or ig.hunter:get_WeaponHandling() ~= ig.weapon or not localBug(bug) then
                    return
                end
                if index then
                    local ctrl = bug:get_ActionController()
                    if not isID(ctrl:get_CurrentActionID(), 0, index) then return end
                    if index == 8 and not isID(ctrl:get_PrevActionID(), 0, 9) then return end
                end
                local col = bug:get_field("_Components"):get_field("_RequestSetCol")
                if col and col:hasRequestSet(0, 102) then return autoDelay[bug:get_DustType()] end
            end
            local function wander(args, st)
                local action = sdk.to_managed_object(args[2])
                local delay = autoParam(action:get_Insect())
                if delay then
                    st.igWander = action
                    st.igDelay = delay
                end
            end
            local function afterWander()
                local st = thread.get_hook_storage()
                if st.igWander then st.igWander:set_field("_DelayTimer", st.igDelay) end
            end
            -- In the source an expired mark cancels the chase before the hitbox opens.
            local function autoUpdate(args)
                local bug = sdk.to_managed_object(args[2]):get_Insect()
                if autoParam(bug, 9) and not ig.weapon:isMarkingShellEnable() then
                    combat.requestInsect(bug, 4)
                    return 1
                end
            end
            -- Retail HIT and source AUTO_ATTACK_HIT play motion 0/5 and return to
            -- WANDER while marked. Only the latter goes BACK instead of AIR_IDLE on loss.
            function combat.autoRecover(args)
                local bug = sdk.to_managed_object(args[2])
                if autoParam(bug, 8) and isID(sdk.to_valuetype(args[3], AT), 0, 7) and not ig.weapon:isMarkingShellEnable() then
                    combat.requestInsect(bug, 4)
                    return true
                end
            end
            function combat.autoRequest(args)
                if (sdk.to_int64(args[3]) & 0xffffffff) == 0 and autoParam(sdk.to_managed_object(args[2]), 9) then
                    args[3] = sdk.to_ptr(102)
                    return true
                end
            end
            local function autoContact(args, st)
                local rate = autoParam(sdk.to_managed_object(args[2]), 9)
                if not rate then return end
                local info = sdk.to_managed_object(args[3])
                local index = info:get_AttackIndex()
                if index and index:get_field("_Resource") == 0 and index:get_field("_Index") == 14 then
                    st.igAutoInfo = info
                    st.igAutoRate = rate
                end
            end
            local function afterAuto(ret)
                local st = thread.get_hook_storage()
                if not st.igAutoInfo or (sdk.to_int64(ret) & 0xffffffff) ~= 0 then return end
                local a = st.igAutoInfo:get_AttackData()
                if not a or a:get_type_definition():get_full_name() ~= "app.cAttackParamPl" or a:get_OriginalAttack() ~= 40 then
                    return
                end
                -- Retail has already applied the insect's power and sever modifier.
                local base = a:get_field("_Attack")
                local value = single(base * st.igAutoRate)
                a:set_field("_Attack", value)
                if feedback.observe then
                    note(("Kinsect auto attack=102 base=%.3f rate=%d value=%.3f"):format(base, st.igAutoRate, value))
                end
            end
            bind(pass .. "cWander", "doEnter", 0, wander, afterWander)
            bind(pass .. "cAutoAttack", "doUpdate", 0, autoUpdate)
            bind("app.Wp10Insect", "evAttackPreProcess", 1, autoContact, afterAuto)
        end
        -- HunterCharacter applies these to layer zero on a base or all-layer pass.
        -- The manager clears non-sticky filters before the next update.
        local filterType = assert(sdk.find_type_definition("app.MOTION_SEQUENCE_FILTER_ID"))
        local function filterID(page, bit)
            local id = ValueType.new(filterType)
            sdk.set_native_field(id, filterType, "PageNo", page)
            sdk.set_native_field(id, filterType, "FilterNo", bit)
            return id
        end
        local boostIDs = { filterID(0, 26), filterID(1, 26), filterID(2, 26) }
        local secondCharge = filterID(0, 3)
        local boostedClip = {
            [188] = true,
            [189] = true,
            [191] = true,
            [192] = true,
            [344] = true,
            [348] = true,
            [350] = true,
            [910] = true,
            [920] = true,
            [923] = true,
            [924] = true,
            [970] = true,
            [940] = true,
            [941] = true,
            [943] = true,
            [944] = true,
            [946] = true,
            [947] = true,
            [949] = true,
            [950] = true,
            [952] = true,
            [953] = true,
            [956] = true,
        }
        local function applyMotionFilters(args)
            if not ig.ready or not ig.enabled or sdk.to_managed_object(args[2]) ~= ig.hunter then return end
            local layer = sdk.to_int64(args[3]) & 0xffffffff
            if layer > 0 and layer < 0x80000000 then return end
            if ig.hunter:get_WeaponHandling() ~= ig.weapon then return end
            -- The sequence can be evaluated inside changeMotion, before play
            -- publishes its new run. Use the exact target during this call.
            local clip, level = ig.settingClip, ig.settingLevel
            if not clip then
                if ig.layerRef:get_MotionBankID() ~= 20 then return end
                clip = ig.layerRef:get_MotionID()
                if clip == ig.mode or (clip == 923 and ig.mode == 970) then level = ig.run.riseLevel end
            end
            if not boostedClip[clip] then return end
            if ig.boost > 0 or (clip == 920 and (ig.mode == 920 or (ig.spinIntro and ig.spinIntro.clip))) then
                for _, id in ipairs(boostIDs) do
                    ig.hunter:addMotionSequenceFilter(id, false, 0)
                end
            end
            if level == 2 then ig.hunter:addMotionSequenceFilter(secondCharge, false, 0) end
        end
        do
            -- Only this table places the native dodge check immediately after
            -- the dive. P23 is also called from other, unrelated action tables.
            local function entry(cls, name)
                local method = assert(sdk.find_type_definition(cls):get_method(name))
                local args = method:get_param_types()
                assert(
                    not method:is_static()
                        and #args == 2
                        and args[1]:get_full_name() == "ace.btable.cCommandWork"
                        and args[2]:get_full_name() == "ace.btable.cOperatorWork",
                    name
                )
                return method
            end
            local jump = entry("app.Wp10_Export", "table_20641528_9e20_1435_0ec8_55a0c62400fc")
            local pack = "app.Wp10_Pack_Export"
            local dive = entry(pack, "table_b1c300de_b884_4b2b_bbd5_03fe29a3ca6f")
            local dodge = entry(pack, "table_bcd94b6f_e651_4bb6_b4ab_2e229347c988")
            -- Ground focus strike checks WALK first. Ascendance then runs P28
            -- before P38 on a miss. The retail pack already implements P28,
            -- including command registration, stamina and the AIR_DODGE slot.
            local focus = entry("app.Wp10_Export", "table_e524853b_ed29_76d8_0a81_b2ec4486e05b")
            local ground = entry(pack, "table_c3b2c288_81c4_420c_bef4_cf2fb6c6ffe7")
            local focusCommand, focusOperator
            sdk.hook(focus, function(args)
                if not ig.ready or not ig.enabled or reframework:is_drawing_ui() then return end
                guarded(function()
                    local command = sdk.to_managed_object(args[3])
                    if command:get_Character() ~= ig.hunter then return end
                    local operator = sdk.to_managed_object(args[4])
                    -- The hit variant shares this table. Only NORMAL has a
                    -- current action to check. PREPARE registers the command.
                    if operator:get_ExecuteMode() == 0 then
                        local id = ig.baseController:get_CurrentActionID()
                        if sdk.get_native_field(id, AT, "_Category") ~= 2
                            or sdk.get_native_field(id, AT, "_Index") ~= 23
                            or ig.weapon:get_field("IsAimAttackHitted")
                        then
                            return
                        end
                    end
                    focusCommand, focusOperator = command, operator
                    thread.get_hook_storage().igFocusCommand = command
                end)
            end, function(ret)
                if focusCommand == thread.get_hook_storage().igFocusCommand then
                    focusCommand, focusOperator = nil, nil
                end
                return ret
            end)
            sdk.hook(ground, function(args)
                if not focusCommand then return end
                local matched
                guarded(function()
                    if sdk.to_managed_object(args[3]) ~= focusCommand or sdk.to_managed_object(args[4]) ~= focusOperator then return end
                    matched = dodge:call(sdk.to_managed_object(args[2]), focusCommand, focusOperator)
                end)
                if matched then
                    thread.get_hook_storage().igFocusDodge = true
                    return sdk.PreHookResult.SKIP_ORIGINAL
                end
            end, function(ret)
                if focusCommand and thread.get_hook_storage().igFocusDodge then return sdk.to_ptr(1) end
                return ret
            end)
            local current
            sdk.hook(jump, function(args)
                if not ig.ready or not ig.enabled or reframework:is_drawing_ui() then return end
                guarded(function()
                    local command = sdk.to_managed_object(args[3])
                    if command:get_Character() ~= ig.hunter then return end
                    current = { command = command, operator = sdk.to_managed_object(args[4]) }
                    thread.get_hook_storage().igJump = current
                end)
            end, function(ret)
                if current == thread.get_hook_storage().igJump then current = nil end
                return ret
            end)
            sdk.hook(dive, function(args)
                if not current then return end
                guarded(function()
                    if
                        sdk.to_managed_object(args[3]) ~= current.command
                        or sdk.to_managed_object(args[4]) ~= current.operator
                    then
                        return
                    end
                    current.pack = sdk.to_managed_object(args[2])
                    thread.get_hook_storage().igDodge = current
                    current = nil
                end)
            end, function(ret)
                local work = thread.get_hook_storage().igDodge
                if not work or sdk.to_int64(ret) & 0xff ~= 0 then return ret end
                -- Pass through prepare and normal execution alike. The game
                -- registers the command, checks stamina and issues 2/38 itself.
                guarded(function()
                    if dodge:call(work.pack, work.command, work.operator) then ret = sdk.to_ptr(1) end
                end)
                return ret
            end)
        end
        -- Transfer only the final result of the immediately preceding dive.
        bind("app.cHunterWeaponHandlingBase", "doBaseActionEnter", 1, function(args)
            if ig.ready and ig.enabled and sdk.to_managed_object(args[2]) == ig.weapon then
                ig.prevDiveParry, ig.diveParry = ig.diveParry, nil
            end
        end)
        bind("app.HunterCharacter", "applyMotionFilter", 1, applyMotionFilters)
        bind(pass .. "cPassBase", "doEnter", 0, enter, restore)
        bind(pass .. "cPassBase", "doUpdate", 0, update, restore)
        bind(pass .. "cPassBase", "exit", 0, finish)
        bind("app.Wp10SubAction.cInsectAttack", "doEnter", 0, shortOrder, afterShort)
        bind("app.Wp10Insect", "requestChangeAction", 2, replaceFlight)
        bind("app.Wp10Insect", "resetHitID", 1, flightReset)
        bind("app.Wp10Insect.cWp10InsectMotionSupporter", "setMotion", 2, flightMotion)
        bind("app.Wp10Action.cBatonJDiveAttack", "doUpdate", 0, shootDive, afterDive)
        bind("app.Wp10Action.cBatonJDiveAttackLand", "doUpdate", 0, shootDive, afterDive)
        bind(pass .. "cDiveAttack", "doEnter", 0, diveEnter, endFlightCall)
        bind(pass .. "cDiveAttack", "doUpdate", 0, flightUpdate, endFlightCall)
        bind(pass .. "cHit", "doEnter", 0, diveRecovery, combat.checkInsectLight)
        bind(pass .. "cAirIdle", "doEnter", 0, diveRecovery, function()
            afterIdle()
            combat.checkInsectLight()
        end)
        bind(pass .. "cAttackPenetrate", "doEnter", 0, tornadoEnter, endFlightCall)
        bind(pass .. "cAttackPenetrate", "doUpdate", 0, tornadoUpdate, endFlightCall)
        bind("app.Wp10Insect", "requestActiveAttackCol", 1, activate, afterActivate)
        bind("app.Wp10Insect", "requestChangePassAction", 7, joint)
        bind("app.Wp10Action.cWp10BatonAttackBase", "doUpdate", 0, shoot, combat.finishWindup)
    end
end
