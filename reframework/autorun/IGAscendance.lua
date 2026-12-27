-- IG Ascendance | Insect Glaive, retail build 26623353.
-- One session per script load. Module factories close over this table, never a previous hunter.
-- category/actionIndex identify the controller action. bank/clip/frame identify the animation.
-- mode is the active custom move. expect tracks a requested action until the controller confirms it.
-- pressed is the latest input. queued retains an accepted input until its window opens.
local ig = {
    version = "0.6.0-dev.7",
    actions = {},
    combat = {},
    ui = {},
    enabled = true,
    debugText = false,
    status = "Waiting for local hunter",
    last = "Ready",
    ready = false,
    triple = false,
    red = false,
    autoRefill = false,
    recallEnabled = true,
    frame = 0,
    prior = 0,
    clip = 0,
    category = 0,
    actionIndex = 0,
    bank = 0,
    age = 0,
    seen = false,
    second = false,
    active = false,
    spinIntro = false,
    buttons = 0,
    inputSource = "HID",
    claimed = 0,
    boost = 0,
    cool = -1,
    gauge = 600,
    hits = 0,
    cost = 200,
    meter = { id = 0, seq = 0, label = "Waiting for combo data" },
    gain = { limit = 24, extensions = 0, scars = {}, seen = {}, enabled = true },
    mark = { enabled = true },
    pierce = { enabled = true, powder = true, burst = true, stack = true, entries = 0 },
    feedback = { observe = false },
    mask = {},
    actionType = sdk.find_type_definition("ace.ACTION_ID"),
    nativeHolds = true,
    smooth = true,
    capable = false,
    aim = false,
}
local actions, combat, ui = ig.actions, ig.combat, ig.ui
local AT, mask, meter, gain = ig.actionType, ig.mask, ig.meter, ig.gain
local feedback, mark, pierce, cost = ig.feedback, ig.mark, ig.pierce, ig.cost
local MT = sdk.typeof("via.motion.Motion")
local PT = sdk.find_type_definition("via.hid.GamePad")
local DT = sdk.find_type_definition("via.hid.GamePadDevice")
for _, f in ipairs(sdk.find_type_definition("via.hid.GamePadButton"):get_fields()) do
    if f:is_static() then
        local name = ({
            LStickPush = "L3",
            RStickPush = "R3",
            RUp = "Y",
            RRight = "B",
            RTrigTop = "RB",
            RTrigBottom = "RT",
            LTrigBottom = "LT",
            RDown = "A",
            RLeft = "X",
            Y = "Y",
            B = "B",
            RB = "RB",
        })[f:get_name()]
        if name then mask[name] = math.tointeger(f:get_data(nil)) end
    end
end

local function meterReset()
    meter.count, meter.damage, meter.next, meter.retry = nil, nil, nil, nil
    meter.label = "Waiting for combo data"
end

local function note(s)
    ig.last = s
    log.info("[IG25] " .. s)
end

local function clearGain()
    gain.extensions, gain.scars, gain.seen = 0, {}, {}
    gain.hitLabel, gain.scarLabel = nil, nil
    gain.key, gain.lastSeq, gain.nextKey = nil, nil, nil
end

local function single(x) return (string.unpack("f", string.pack("f", x))) end

function ig.reset()
    ig.passive = nil
    ig.airAim = nil
    ig.toggleReset()
    ig.spinFall, ig.landFrom, ig.landResult = nil, nil, nil
    if ig.run then
        local run = ig.run
        local t = run.travel
        if t and t.n > 1 then
            note(
                string.format(
                    "Travel run=%d ex=%d F%.2f-%.2f samples=%d raw=%.5f world=%.5f flat=%.5f peak=%.4f yaw=%.2f",
                    run.id,
                    ig.mode - 900,
                    t.first,
                    run.last,
                    t.n,
                    t.raw,
                    t.world,
                    t.flat,
                    t.peak,
                    t.yaw
                )
            )
        end
        note(
            string.format(
                "Exit run=%d ex=%d part=%d F%.2f contacts=%d parry=%s lastSignal=%s",
                run.id,
                ig.mode - 900,
                run.part,
                run.last,
                run.contacts,
                run.parryWon and "SUCCESS" or ig.parryNames[run.lastParry] or "unobserved",
                ig.parryNames[run.lastParry] or "unobserved"
            )
        )
    end
    ig.run = nil
    ui.stopSpan("interrupted")
    feedback.slow, feedback.low = false, nil
    ig.recall, ig.shot = nil, nil
    mark.press, mark.tap = nil, nil
    ig.prevIdx, ig.prevClip, ig.spinIntro, ig.hostIndex = nil, nil, false, nil
    ig.active = false
    ig.mode, ig.expect, ig.queued, ig.pressed = nil, nil, nil, nil
    ig.seen, ig.age, ig.second, ig.prior = false, 0, false, 0
end

local function leave()
    combat.endEvade(true)
    ig.baseController, ig.baseControllerPtr = nil, nil
    ig.settingClip, ig.settingLevel = nil, nil
    ig.diveParry, ig.prevDiveParry = nil, nil
    ig.passiveArmor, ig.stickInput = nil, nil
    ig.aimCount, ig.inAim = 0, false
    ig.insectPass = nil
    ig.flightPending, ig.insectFlight = nil, nil
    ig.resume = true
    ig.redWait = nil
    ig.dustOwner, ig.dust, ig.clouds, ig.ignitions = nil, nil, nil, nil
    ig.capable, ig.boundWeapon, ig.actor, ig.aim, ig.dodgeDown = false, nil, nil, false, nil
    ig.yAt, ig.bAt = nil, nil
    pierce.entered, pierce.clip, pierce.lastRequest = nil, nil, nil
    if ig.hunter then
        if ig.area == "training" then ig.gauge = 600 end
        meterReset()
        clearGain()
    end
    ig.reset()
    ig.ready, ig.hunter, ig.locked, ig.claimed, ig.layerRef = false, nil, false, 0, nil
    ig.boost, ig.cool, ig.buttons, ig.lastNativeHold = 0, -1, 0, nil
    ig.weapon, ig.armed, ig.area = nil, nil, nil
end

function ig.failure(err)
    note("Stopped: " .. tostring(err))
    ig.enabled = false
    leave()
end

local function guarded(fn, ...)
    local ok, e = pcall(fn, ...)
    if not ok then ig.failure(e) end
end
ig.note, ig.single, ig.guarded = note, single, guarded

-- Read hunter state and capture input
local function read(dev, k)
    local ok, v = pcall(dev.call, dev, "get_" .. k)
    if not ok or v == nil then v = sdk.call_native_func(dev, DT, "get_" .. k) end
    return assert(math.tointeger(v))
end

function ig.readSource(layer)
    local ctrl = ig.hunter:get_BaseActionController()
    if ctrl ~= ig.baseController then
        ig.baseController = ctrl
        ig.baseControllerPtr = ctrl and sdk.to_ptr(ctrl)
    end
    local a = ctrl and ctrl:get_CurrentActionID()
    if not a then return end
    ig.category, ig.actionIndex = sdk.get_native_field(a, AT, "_Category"), sdk.get_native_field(a, AT, "_Index")
    ig.bank, ig.clip, ig.frame = layer:get_MotionBankID(), layer:get_MotionID(), layer:get_Frame()
    return true
end

function ig.describeAction()
    return string.format(
        "%d/%d  %d/%d  F%.1f  Triple %s  Boost %.1f  Red %s",
        ig.category,
        ig.actionIndex,
        ig.bank,
        ig.clip,
        ig.frame,
        ig.triple and "ON" or "OFF",
        math.max(0, ig.boost),
        ig.red and "ON" or "OFF"
    )
end
-- X618c90_common and X617c40_common share the two sheathe windows.
-- X75c960_common watches wpSub/22 during slinger fire and requests aim idle.
do
    local pending, run, disabled
    local held, keep = false, 0
    local groups = { [900] = 0x1e73a5c2c6d3e, [901] = 0x1ec4bab1e43fd, [904] = 0x1e5f377b85481, [905] = 0x1eefad50898f6 }
    local function window()
        if ig.category ~= 1 or ig.bank ~= 20 or ig.frame < 0 then return false end
        if ig.actionIndex == 157 then return ig.clip == 700 and (ig.frame < 10 or ig.frame >= 75) end
        return ig.frame < 15 and ((ig.actionIndex == 10 and ig.clip == 2) or (ig.actionIndex == 11 and ig.clip == 3))
    end
    function ig.stickGuide()
        if disabled or not mask.L3 or not mask.R3 or combat.boosting() then return false end
        return ig.passiveWindow() ~= nil
            or (not run and not pending and not ig.expect and not ig.mode and ig.gauge >= cost and ig.cool < 0 and window())
    end
    function ig.toggleCapture(downMask, raw, command)
        if pending and pending.src == 157 and (raw & (mask.L3 | mask.R3)) ~= (mask.L3 | mask.R3) then pending = nil end
        if command then return end
        local pair = mask.Y | mask.B
        held = (raw & pair) == pair
        if not held then
            keep = 0
        elseif ig.resume or ig.buttons == -1 then
            keep = 1
        end
        if
            disabled
            or run
            or pending
            or ig.expect
            or ig.mode
            or ig.pressed
            or ig.queued
            or ig.locked
            or ig.resume
            or ig.buttons == -1
            or not mask.L3
            or not mask.R3
        then
            return
        end
        local full = pair | mask.RB
        local failed = raw == full and ig.gauge < cost
        local sticks = mask.L3 | mask.R3
        if not failed and ((raw & sticks) ~= sticks or ig.gauge < cost or ig.cool >= 0) then return end
        if not ig.readSource(ig.layerRef) or not window() then return end
        if ig.actionIndex == 157 then
            -- 6311 checks both held sticks. Allow sustained aim but leave
            -- competing shot, attack and dodge commands to the earlier nodes.
            if failed or (raw ~= sticks and (not mask.LT or raw ~= (sticks | mask.LT))) then return end
        elseif not failed and (raw ~= sticks or (downMask & sticks) ~= sticks) then
            return
        end
        pending = { src = ig.actionIndex, clip = failed and 904 or 900 }
    end

    local function owns(s, index, clip)
        local layer = s:getSubMotionLayer(index)
        if not layer:get_TreeEmpty() and layer:get_MotionBankID() == 20 and layer:get_MotionID() == clip then return layer end
    end
    local function spend(reason)
        run.spent = true
        combat.startBoost()
        ig.gauge = math.max(0, ig.gauge - cost)
        note("Boost sub committed " .. reason .. " gauge=" .. math.floor(ig.gauge))
    end
    function ig.toggleReset(interrupted)
        local r = run
        if interrupted and r and r.confirmed and r.clip == 900 and not r.spent then spend("exit") end
        pending, run = nil, nil
        if not r then return end
        local mgr = sdk.get_managed_singleton("app.PlayerManager")
        local player = mgr and mgr:getMasterPlayer()
        if not player or player:get_Character() ~= ig.hunter then return end
        local s = ig.hunter:get_field("_HunterMotionSupporter")
        if owns(s, 0, r.clip + 1) then s:subMotionToEmpty(0) end
        if owns(s, 1, r.clip) then s:subMotionToEmpty(1) end
    end

    -- Match the seven-argument submotion constructor's fields explicitly.
    -- The retail .ctor thunk expects a boxed value. Pass an unboxed detail
    -- to the motion supporter and construct only its reference-type rates.
    local function detail(i, clip)
        local td = sdk.find_type_definition("app.HUNTER_MOTION_SUB_SET_DETAIL")
        local data = ValueType.new(td)
        local function set(key, v) sdk.set_native_field(data, td, "<" .. key .. ">k__BackingField", v) end
        local rate = assert(sdk.create_instance("app.HUNTER_MOVING_BLEND_RATE"))
        rate:call(".ctor(System.Single)", i == 0 and 1.0 or 0.0)
        set("SubLayerIndex", i)
        set("MotionGroupSetID", groups[clip])
        set("BlendRate", 1.0)
        set("BlendRateMoveSpeed", i == 0 and 1.0 or 2.0)
        set("MovingBlendRate", rate)
        set("ObserveActionChange", true)
        set("BlendZeroStartWhenMotionEmpty", true)
        set("Dir", -1)
        set("UseForcedStartBlendRate", i == 0)
        set("OverwriteForcedStartBlendRate", 1.0)
        local mt = sdk.find_type_definition("ace.MOTION_SET_DETAIL")
        local ft = mt:get_field("StartFrame"):get_type()
        local nt = td:get_field("<MotSetDetail>k__BackingField"):get_type()
        local motion, start, opt = ValueType.new(mt), ValueType.new(ft), ValueType.new(nt)
        sdk.set_native_field(start, ft, "_HasValue", true)
        sdk.set_native_field(start, ft, "_Value", 0.0)
        sdk.set_native_field(motion, mt, "StartFrame", start)
        sdk.set_native_field(opt, nt, "_HasValue", true)
        sdk.set_native_field(opt, nt, "_Value", motion)
        set("MotSetDetail", opt)
        return data
    end
    local function free(s, r)
        if r.src == 157 then
            -- The two upper trees are 3 and 8. getSubMotionLayer selects
            -- only one family, so its two indices cannot test this gate.
            local motion = ig.actor:getComponent(MT)
            if not motion:getLayer(3):get_TreeEmpty() or not motion:getLayer(8):get_TreeEmpty() then return false end
        end
        return s:getSubMotionLayer(0):get_TreeEmpty() and s:getSubMotionLayer(1):get_TreeEmpty()
    end
    local function start(s, r)
        run = r
        s:startLinkedMotion_HunterSubActionCore(r.upper, nil, false)
        s:startLinkedMotion_HunterSubActionCore(r.full, nil, false)
    end
    local function update(layer)
        local s = ig.hunter:get_field("_HunterMotionSupporter")
        if run then
            local upper, full = owns(s, 0, run.clip + 1), owns(s, 1, run.clip)
            local host = run.slingHost and ig.actionIndex == run.slingHost
                or not run.slingHost and (ig.actionIndex == 14 or ig.actionIndex == 15)
            local interrupted = not full or not upper or ig.bank ~= 20 or ig.category ~= 1 or not host or ig.mode or ig.expect
            if not run.confirmed then
                if interrupted then
                    ig.toggleReset()
                    note("Boost sub not confirmed")
                    return
                end
                run.confirmed = true
                if run.clip == 900 then
                    ig.cool = 1.25
                    if ig.actionIndex == 14 and ig.clip == 0 then
                        run.base = ig.boost > 0 and 902 or 900
                        if not actions.changeMotion(layer, run.base, { 0, 10, 1, 0 }) then
                            run.base = nil
                            note("Boost base refused")
                        end
                    end
                end
                note("Boost sub observed " .. run.clip .. " base=" .. tostring(run.base))
            end
            if run.clip == 900 and not run.spent then
                if full and full:get_Frame() >= 25 then
                    spend("F25")
                elseif interrupted or s:isMotionEnd_HunterSub(0) then
                    spend("exit")
                end
            end
            if interrupted or s:isMotionEnd_HunterSub(0) then
                local back = not interrupted and run.base and ig.actionIndex == 14 and ig.clip == run.base
                ig.toggleReset()
                if back then
                    actions.requestNative(layer, 1, 14)
                    return true
                end
            end
            return
        end
        if ig.expect and ig.expect.toggle then
            local r = ig.expect.toggle
            if
                ig.category ~= 1
                or ig.actionIndex ~= ig.expect[2]
                or ig.bank ~= 20
                or (ig.actionIndex == 14 and ig.clip ~= 0)
                or (ig.actionIndex == 15 and ig.clip == r.srcMid)
                or (ig.actionIndex == 152 and ig.clip ~= 430 and ig.clip ~= 444 and ig.clip ~= 445)
            then
                ig.age = ig.age + 1
                if not actions.waitingForIntro() then
                    ig.reset()
                    note("Boost host interrupted")
                end
                return true
            end
            ig.expect = nil
            if not free(s, r) then
                note("Boost sub occupied")
                return true
            end
            start(s, r)
            return true
        end
        local r = pending
        pending = nil
        if not window() or ig.actionIndex ~= r.src or ig.mode or ig.expect or ig.pressed or ig.queued or not free(s, r) then
            return
        end
        if r.src == 157 and s:isMotionEnd(0) then return end
        if r.clip == 900 then
            if ig.gauge < cost or ig.cool >= 0 then return end
            for _, flag in ipairs({ 86, 87, 100, 95, 168 }) do
                if ig.hunter:checkHunterContinueFlag(flag) then return end
            end
        elseif ig.gauge >= cost or keep >= 1 then
            return
        end
        if r.src == 157 then
            local blockBase = ig.hunter:checkHunterContinueFlag(187)
            if ig.hunter:checkHunterContinueFlag(188) then
                if blockBase then return end
                actions.requestNative(layer, 1, 152)
                return true
            end
            r.slingHost = blockBase and 157 or 152
        end
        r.srcMid = ig.clip
        r.upper, r.full = detail(0, r.clip + 1), detail(1, r.clip)
        if r.slingHost == 157 then
            start(s, r)
            return true
        end
        local move = r.clip == 904 and ig.hunter:get_HunterContext():get_CommandResult():checkNormalCommand(1)
        actions.requestNative(layer, 1, r.slingHost or (move and 15 or 14))
        if ig.expect then
            ig.expect.toggle = r
            ig.expect.returning = false
        end
        return true
    end
    function ig.toggleTick(layer, dt)
        if held and keep < 1 then keep = string.unpack("f", string.pack("f", keep + dt)) end
        if not run and not pending and not (ig.expect and ig.expect.toggle) then return end
        local ok, consumed = pcall(update, layer)
        if ok then return consumed end
        disabled = true
        if ig.expect and ig.expect.toggle then ig.expect = nil end
        ig.toggleReset()
        note("Boost sub unavailable " .. tostring(consumed))
    end
end

-- The original action component is attached only to 2/11, 2/21 and 2/22.
-- Timing is carried by the clip. The landing spin 2/49 also has the key,
-- but its action never evaluates the passive command.
do
    local targets = {
        [260] = { host = 11, open = 1, stop = 51, phase = 37, clip = 920 },
        [268] = { host = 21, open = 0, stop = 29, phase = 28, clip = 957 },
        [267] = { host = 22, open = 0, stop = 29, phase = 28, clip = 956 },
    }
    local sticks = mask.L3 and mask.R3 and (mask.L3 | mask.R3)
    local held = 0
    function ig.passiveWindow()
        local target = targets[ig.clip]
        if
            target
            and ig.category == 2
            and ig.bank == 20
            and ig.actionIndex == target.host
            and ig.frame >= target.open
            and ig.frame < target.stop
            and not ig.passive
            and not ig.mode
            and not ig.expect
            and ig.boost <= 0
            and ig.gauge >= cost
        then
            return target
        end
    end
    function ig.passiveInput(downMask, raw, command, new, all)
        local pair = false
        if sticks and not command then
            local down = raw & sticks
            local edge = down & ~held
            if edge ~= 0 and (raw & all) ~= all then
                edge = edge & downMask
                if edge ~= 0 then
                    -- The second button can join a still-reserved first press.
                    -- The later worker determines when both triggers have fired.
                    local old = ig.stickInput
                    pair = edge == sticks or old and (old.edge | edge) == sticks
                    ig.stickInput = { edge = edge, pair = pair, left = single(0.3) }
                end
            end
            held = down
        end
        -- 137 (the active chord) takes precedence over 139 and 136.
        local rb = (new & mask.RB) ~= 0
        if not (rb or pair) or (raw & all) == all or ig.mode or not ig.readSource(ig.layerRef) then return end
        local target = ig.passiveWindow()
        if not target then return end
        if rb then ig.passive = { src = ig.clip, f = ig.frame, target = target } end
        ig.locked = (ig.locked or 0) | (rb and mask.RB or sticks)
        return true
    end
end

-- Hold the physical buttons until release. Consume their resolved commands
-- only on the update that accepted them, including simultaneous air inputs.
function ig.claim(buttons)
    ig.locked = (ig.locked or 0) | buttons
    ig.claimed = ig.claimed | buttons
end

local function capture(downMask, raw, command)
    ig.toggleCapture(downMask, raw, command)
    local pair = mask.Y | mask.B
    local all = pair | mask.RB
    local bits = raw & all
    -- updateCommand may see the pad already masked by UpdateHID. Only a
    -- fresh face or bumper edge should revisit the buffered route.
    if command and ig.locked and (bits & ~ig.buttons) == 0 then return end
    local visible = bits & ~(ig.locked or 0)
    local releaseB = visible == 0 and (ig.buttons & ~(ig.locked or 0)) == mask.B
    local new = bits & ~ig.buttons
    -- A dedicated chord can start while one of its component keys is held.
    if ig.pcFrame and downMask & mask.Y ~= 0 and downMask & (mask.B | mask.RT) ~= 0 then
        new = downMask & all
    end
    -- A held button can span a hit reaction, menu or device disconnect.
    -- Only the native down edges are meaningful on the first sample back.
    if ig.resume or ig.buttons == -1 then
        new = bits & downMask
        ig.resume = nil
    end
    -- An extract can change between on_frame and the next controller edge.
    if new ~= 0 or releaseB then combat.readExtracts() end
    local now = os.clock()
    ig.aim = mask.LT and (raw & mask.LT) ~= 0
    local wasDown = ig.dodgeDown
    ig.dodgeDown = mask.A and (raw & mask.A) ~= 0
    local dodgePressed = wasDown == false and ig.dodgeDown
    local dodgeGround = false
    if dodgePressed and ig.preDodge[ig.mode] then
        local f = actions.liveFrame()
        dodgeGround = f and f < actions.ends[ig.mode] and (f >= ig.preDodge[ig.mode] or (actions.isHold(ig.mode) and f < 15))
    end
    if (new & mask.Y) ~= 0 then ig.yAt = now end
    if (new & mask.B) ~= 0 then ig.bAt = now end
    local changed = bits ~= ig.buttons
    ig.buttons = bits
    if ig.locked then
        ig.locked = ig.locked & raw
        if ig.locked == 0 then ig.locked = false end
    end
    if ig.passiveInput(downMask, raw, command, new, all) then return end
    -- A native dodge or walk can begin between on_frame and UpdateHID.
    -- Resolve the first chord on the current action before masking the pad.
    local rtChanged = mask.RT and mark.down ~= ((raw & mask.RT) ~= 0)
    if
        (actions.flying(ig.mode) or ig.spinFall or ig.landFrom or ig.expect and ig.expect.landFrom)
        and (new ~= 0 or releaseB or dodgePressed)
    then
        if not ig.readSource(ig.layerRef) then return end
        actions.syncLand()
        ig.status = ig.describeAction()
        if actions.flying(ig.mode) then actions.observeLift(ig.actor) end
    elseif new ~= 0 or releaseB or dodgePressed or rtChanged or (ig.expect and ig.expect.returning) then
        -- Match the live cancel flags to the current clip and segment at input time.
        if not ig.readSource(ig.layerRef) then return end
        if ig.expect and ig.expect.returning then actions.confirmReturn() end
        if ig.bank ~= 20 and not actions.sheathed() then return end
        ig.status = ig.describeAction()
        -- MotionConnect may already be in the destination before the next render.
        if ig.leadHosts[ig.mode] then actions.observeLink() end
    end
    if changed and bits ~= 0 then
        note((ig.pcFrame and "Keyboard " or "Pad ") .. bits .. " " .. ig.inputSource .. " | " .. ig.status)
    end
    if dodgePressed then
        if not ig.mode and ig.category == 2 and ig.bank == 20 then
            dodgeGround = (ig.actionIndex == 51 and ig.clip == 352 and ig.frame >= 70 and ig.frame < 161)
                or (ig.actionIndex == 52 and ig.clip == 358 and ig.frame >= 95 and ig.frame < 172)
        end
        if ig.landFrom then actions.cancelLandingB() end
        -- DODGE and ATTACK_SP_02 (RT+A) both clear the stored charge.
        local s = ig.spinFall or ig.run
        if s and s.attack and s.attack.key == "charge" then s.attack = nil end
    end
    if actions.observeTrigger(raw, bits) then
        -- P50 pack 130: RT held with a new Y edge during the EX8 order window.
        -- All other RT combinations, including RT+B and RT+Y+B, stay native.
        local other = new ~= 0 or (raw & ((mask.A or 0) | (mask.X or 0))) ~= 0
        if ig.locked and (ig.locked & mask.RT) ~= 0 and other then ig.locked = false end
        if ig.queued and ig.queued.key ~= "boost" and (ig.queued.key ~= "pierce" or other) then ig.queued = nil end
        local order = actions.order()
        if
            order
            and pierce.enabled
            and not ig.locked
            and not ig.pressed
            and not ig.queued
            and not ig.expect
            and bits == mask.Y
            and new == mask.Y
            and (raw & ((mask.A or 0) | (mask.X or 0))) == 0
        then
            local f = ig.frame
            if actions.windowOpen(order, f) then
                local selected, why = actions.pierceChoice()
                if selected then
                    ig.pressed = { key = "pierce", rule = order, src = ig.mode, c = ig.category, i = ig.actionIndex, at = f }
                    ig.claim(mask.Y | mask.RT)
                    note("Pierce buffered F" .. tostring(f) .. " " .. why)
                else
                    note("Pierce input left native " .. why)
                end
            end
        end
        return
    end
    -- Local upper bound on stale face-button edges. RB itself may remain held.
    local fresh = ig.yAt and ig.bAt and now - ig.yAt <= 0.20 and now - ig.bAt <= 0.20
    -- An earlier action may still own a held button. Keep fresh chords first,
    -- then judge a new single against the buttons still visible to the game.
    local key
    if bits == all and new ~= 0 and fresh then
        key = "boost"
    elseif bits == pair and new ~= 0 and fresh then
        key = "pair"
    elseif visible == mask.Y and new == mask.Y then
        key, bits = "y", visible
    elseif visible == mask.B and new == mask.B then
        key, bits = "b", visible
    elseif
        releaseB
        and not ig.mode
        and ig.category == 2
        and (ig.actionIndex == 51 or ig.actionIndex == 52)
        and not dodgeGround
        and ig.hunter:checkWeaponContinueFlag(92)
        and ig.weapon:get_ChargeTimer() >= 0.8
    then
        key = "landCharge"
    elseif
        releaseB
        and ig.landFrom
        and not dodgePressed
        and ig.hunter:checkWeaponContinueFlag(92)
        and ig.weapon:get_ChargeTimer() >= 1.2
    then
        key = "landCharge"
    elseif
        releaseB
        and not dodgeGround
        and (ig.chargeOpen[ig.mode] or actions.isHold(ig.mode))
        and ig.hunter:checkWeaponContinueFlag(92)
    then
        local time = ig.weapon:get_ChargeTimer()
        if feedback.observe then ui.feedbackLog(string.format("ground_b_up timer=%.4f", time), ig.layerRef:get_Frame()) end
        if time >= (ig.chargeOpen[ig.mode] and 1.2 or 0.8) then key = "groundCharge" end
    end
    if (key or dodgePressed or releaseB) and actions.airInput(key, dodgePressed, releaseB, new, raw, bits) then return end
    if
        ig.queued
        and key
        and (ig.queued.tap or ig.queued.markB or ig.queued.key == "pierce")
        and not (ig.queued.released and key == ig.queued.key)
    then
        ig.queued = nil
    end
    if ig.landFrom == 924 and key == "pair" then
        if ig.pressed and ig.pressed.key ~= "boost" then ig.pressed = nil end
        if ig.queued and ig.queued.key ~= "boost" then ig.queued = nil end
    end
    local e, ready
    if key then e, ready = actions.route(key) end
    if ig.queued and (ig.queued.charge or ig.queued.waitB) then
        local repeatTap = ig.queued.waitB and ig.queued.released and key == ig.queued.key
        if ((new & mask.B) ~= 0 and not repeatTap) or dodgeGround then ig.queued = nil end
    end
    if ig.expect and ig.expect.opening and new ~= 0 and bits ~= all then
        note("Opening cancelled by fresh input")
        ig.reset()
        return
    end
    if key == "boost" and not e then
        note(("Not accepted | gauge %d cool %.2f pending %s | %s"):format(
            math.floor(ig.gauge), ig.cool, tostring(ig.expect ~= nil), ig.status
        ))
    end
    -- Keep the original segment and chord deadline. Repeated edges and
    -- valid lower-priority branches must not also reach the retail host.
    if ig.queued and e then
        local q = ig.queued
        if
            q.c ~= ig.category
            or q.i ~= ig.actionIndex
            or q.src ~= (ig.mode or ig.clip)
            or ig.frame + 3 < q.at
            or ig.frame >= q.rule[3]
            or (not q.rule.markGate and not actions.route(q.key))
        then
            ig.queued = nil
        else
            local keep = key == q.key or q.key == "boost" or (q.key == "pair" and key ~= "boost")
            if key == "y" and actions.isHold(ig.mode) and q.key == "groundCharge" then
                keep = ig.hunter:checkWeaponContinueFlag(92)
            end
            if keep then
                ig.claim(bits)
                return
            end
        end
    end
    -- A valid chord can finish between the two polls, before on_frame
    -- promotes the first button to the queue.
    if e and (not ig.pressed or key == "boost" or key == "pair" and (ig.pressed.key == "y" or ig.pressed.key == "b")) then
        -- P18 uses the B trigger. Track the same press for ONCE if aim changes.
        local aimTrigger = actions.canUpper(e)
        local waitB = ig.mode and key == "b" and ig.hunter:checkWeaponContinueFlag(92)
        -- The pad can complete Y+B with RB last. Reuse the two-frame
        -- chord delay only where the higher-priority follow-up is legal.
        local mayBoost = key == "pair" and not ig.pcFrame and ig.category == 2 and actions.route("boost")
        local mayPair = (not waitB or aimTrigger)
            and (key == "y" or key == "b")
            and (
                ig.landFrom
                or (not ig.mode and (e[4] == "second" or e[4] == "slash"))
                or ig.mode and actions.edges[ig.mode] and actions.edges[ig.mode].pair
            )
        ig.pressed = { key = key, rule = e, src = ig.mode or ig.clip, c = ig.category, i = ig.actionIndex, at = ig.frame }
        ig.pressed.openAtPress = ready
        -- A chord delay is independent of the engine's changing permission.
        if (mayBoost or mayPair or e.upper) and ig.frame + 2 < e[3] then
            ig.pressed.chordUntil = ig.frame + 2
        end
        ig.pressed.aimTrigger = aimTrigger
        if waitB then
            -- P49 precedes P18. The native charge handler must see B through release.
            ig.pressed.waitB = true
            return
        end
        if key == "landCharge" then
            ig.pressed.charge = true
            return
        end
        if key == "groundCharge" then
            ig.pressed.charge = true
            note(string.format("Ground charge release EX%d F%.2f", ig.mode - 900, ig.frame))
            return
        end
        if key == "boost" and actions.drawing() then ig.pressed.fromDraw = true end
        if e[4] == "side" or e[4] == "slash" or e[4] == "markB" or e[4] == "landSpin" then
            ig.pressed.markB = now
            if not aimTrigger then return end
        end
        if e[4] == "nativeFinish" then
            -- Observe B without suppressing charge, marking, or a later chord.
            ig.pressed.tap = os.clock()
            return
        end
        ig.claim(bits)
        note("Accepted " .. key .. " | " .. ig.status)
        if key == "boost" then
            note(("Boost aim=%s F%.2f pre=%d open=%d end=%d"):format(tostring(ig.aim), ig.frame, e[1], e[2], e[3]))
        end
    end
end
-- Retail exposes the selected layout as command -> ACE key pairs. Resolve
-- both slots when the game replaces its arrays, then sample at UpdateHID.
local released = 0
local bindings = { names = { "Unbound" }, labels = {}, icons = {}, pad = {} }
ig.bindings = bindings
do
    local keyboard = sdk.find_type_definition("via.hid.Keyboard")
    local keys = sdk.find_type_definition("via.hid.KeyboardDevice")
    local mouse = sdk.find_type_definition("via.hid.Mouse")
    local buttonsType = sdk.find_type_definition("via.hid.MouseDevice")
    local pair = mask.Y | mask.B
    local wheel = pair | mask.RB
    local toggle = mask.L3 | mask.R3
    local commands = {
        [12] = mask.Y, [13] = mask.B, [14] = pair, [15] = mask.RT, [16] = mask.RB,
        [17] = mask.RT | mask.Y, [18] = mask.RT | mask.B, [19] = mask.RT | mask.A,
        [20] = mask.RT | pair, [23] = mask.X, [24] = mask.A, [35] = mask.LT,
    }
    local consume = { 12, 13, 14, 15, 16, 17, 24 }
    local gamepad = { [0] = "Y", [1] = "B", [2] = "RT", [3] = "RB", [6] = "X", [7] = "A", [18] = "LT" }
    local padNames = {
        [0] = "AR_UP", "AR_DOWN", "AR_LEFT", "AR_RIGHT", "R_UP", "R_DOWN", "R_LEFT", "R_RIGHT",
        "L1", "L2", "L3", "R1", "R2", "R3", "TOUCH", "OPTION", "TOUCH",
    }
    -- ACE puts L3 before R1. via.hid puts both stick clicks after R2.
    local padBits = { [10] = mask.L3, [11] = mask.RB, [12] = mask.RT }
    local hid = {}
    -- Translate ace.ACE_MKB_KEY.INDEX to via.hid codes.
    local function key(name, code)
        local index = #bindings.names - 1
        bindings.names[index + 2] = name
        hid[index] = code
    end
    for i, name in ipairs({ "LMB", "RMB", "MMB", "Wheel Up", "Wheel Down", "Mouse 4", "Mouse 5" }) do
        key(name, 1 << (i - 1))
    end
    for i = 0, 25 do key(string.char(65 + i), 65 + i) end
    for i = 0, 9 do key(tostring(i), 48 + i) end
    for i = 0, 9 do key("Num " .. i, 96 + i) end
    for i = 1, 12 do key("F" .. i, 111 + i) end
    for _, info in ipairs({
        { "Enter", 13 }, { "Tab", 9 }, { "Space", 32 }, { "Backspace", 8 },
        { "L Shift", 160 }, { "R Shift", 161 }, { "L Ctrl", 162 }, { "R Ctrl", 163 },
        { "L Alt", 164 }, { "R Alt", 165 }, { "Up", 38 }, { "Down", 40 },
        { "Left", 37 }, { "Right", 39 }, { "Esc", 27 }, { "Caps Lock", 20 },
        { "Scroll Lock", 145 }, { "Pause", 19 }, { "Insert", 45 }, { "Delete", 46 },
        { "Home", 36 }, { "End", 35 }, { "Page Up", 33 }, { "Page Down", 34 },
        { "Menu", 93 }, { "Num *", 106 }, { "Num +", 107 }, { "Num -", 109 },
        { "Num .", 110 }, { "Num /", 111 }, { "Num Enter", 146 }, { ";", 186 },
        { "=", 187 }, { ",", 188 }, { "-", 189 }, { ".", 190 }, { "/", 191 },
        { "\x60", 192 }, { "[", 219 }, { "]", 221 }, { "'", 222 },
    }) do key(info[1], info[2]) end

    local pcArray, padArray, pcMap, padMap
    local prev, blocked, heldCommands = 0, 0, 0
    local muted = false
    function ig.resetKeys()
        prev, blocked, heldCommands = 0, 0, 0
        ig.pcFrame = false
    end
    local function clearInput()
        ig.resetKeys()
        released, ig.resume = 0, true
        ig.dodgeDown, ig.yAt, ig.bAt = nil, nil, nil
        mark.down, mark.press, mark.tap = nil, nil, nil
        ig.stickInput = nil
        -- Losing the device or handing input to the UI is not a B release.
        -- Keep completed taps that are waiting only for a cancel window.
        local q = ig.queued
        if q and not q.released and (q.tap or q.markB or q.waitB) then ig.queued = nil end
        local air = ig.airAim or ig.spinFall or ig.run
        if air then
            if air.attack and air.attack.wait then air.attack = nil end
            if air.airRT and not air.airRT.pending then air.airRT = nil end
        end
        ig.locked, ig.buttons, ig.pressed, ig.claimed = false, 0, nil, 0
    end
    ig.clearInput = clearInput

    -- Only PC_BOOST_ACTION and BOOST_ONOFF are missing from retail.
    -- Keep their values outside the fixed-size game save, including the
    -- optional weapon-specific layout (WEAPON_START + WP10 = 13).
    local path = "IGAscendance.json"
    local defaults = { spiral = 32, spiralAlt = -1, boost = 13, boostAlt = -1 }
    local slots = { "spiral", "spiralAlt", "boost", "boostAlt" }
    local function validate(config)
        local used = {}
        for _, slot in ipairs(slots) do
            local index = type(config) == "table" and config[slot]
            if type(index) ~= "number" or not bindings.names[index + 2] then return "Invalid binding for " .. slot end
            if index ~= -1 then
                if used[index] then return bindings.names[index + 2] .. " is already assigned." end
                used[index] = true
            end
        end
    end
    local config = json.load_file(path)
    if config == nil then config = defaults end
    bindings.defaults = defaults
    bindings.error = validate(config)
    if not bindings.error and config.glaive ~= nil then bindings.error = validate(config.glaive) end
    if not bindings.error then bindings.config = config end

    function bindings.layout(profile)
        local keys = bindings.config
        if profile == 13 and keys.glaive then return keys.glaive end
        return keys
    end

    function bindings.profiles()
        local save = sdk.get_managed_singleton("app.SaveDataManager"):get_SystemSaveData()
        return save:get_SystemCommon():get_KeyConfigKeyboard()
    end
    function bindings.invalidate()
        pcArray, pcMap = nil, nil
    end

    local function mapPC(array)
        local labels, reserved, map, patterns = {}, {}, {}, {}
        local function add(index, id, bits)
            local name = bindings.names[index + 2]
            labels[id] = labels[id] and (labels[id] .. " / " .. name) or name
            if not patterns[id] then patterns[id] = index end
            if bits then map[#map + 1] = { id = id, bits = bits, code = hid[index], mouse = index < 7 } end
        end
        for i = 0, array:get_size() - 1 do
            local row = array:get_element(i)
            local id, index = row:get_field("_InputIndex"), row:get_field("_KeyIndex")
            -- Movement, attacks, evasion and Focus share the melee layout.
            -- Ranged aim (36) belongs to the gunner layout.
            local melee = (id >= 0 and id <= 37 and id ~= 36) or id == 48 or id == 60 or id == 69 or id == 70
            if melee and hid[index] then
                reserved[index] = true
                if commands[id] or id == 37 then add(index, id, commands[id]) end
            end
        end
        local conflicts = {}
        if bindings.config then
            local profile = bindings.profiles():getSettingIndex()
            local layout = bindings.layout(profile)
            for _, slot in ipairs(slots) do
                local index = layout[slot]
                if reserved[index] then
                    conflicts[#conflicts + 1] = bindings.names[index + 2]
                elseif index ~= -1 then
                    local spiral = slot == "spiral" or slot == "spiralAlt"
                    add(index, spiral and "spiral" or "boost", spiral and wheel or toggle)
                end
            end
        end
        bindings.conflicts = table.concat(conflicts, ", ")
        note(("Melee keys Y=%s B=%s RT=%s recall=%s spiral=%s boost=%s"):format(
            labels[12] or "-", labels[13] or "-", labels[15] or "-", labels[18] or "-", labels.spiral or "-", labels.boost or "-"
        ))
        bindings.labels, bindings.icons = labels, patterns
        pcMap, pcArray = map, array
        clearInput()
    end
    function bindings.save(profile, keys)
        local before = bindings.config
        if profile == 13 then before = before.glaive end
        if before == keys then return end
        local changed = not keys or not before
        if keys then
            bindings.error = validate(keys)
            if bindings.error then
                note(bindings.error)
                return
            end
        end
        local nextConfig = {}
        for _, slot in ipairs(slots) do
            changed = changed or before[slot] ~= keys[slot]
            nextConfig[slot] = profile == 13 and bindings.config[slot] or keys[slot]
        end
        if not changed then return end
        if profile == 1 then
            nextConfig.glaive = bindings.config.glaive
        elseif keys then
            nextConfig.glaive = {}
            for _, slot in ipairs(slots) do nextConfig.glaive[slot] = keys[slot] end
        end
        if not json.dump_file(path, nextConfig) then
            bindings.error = "Could not save reframework/data/" .. path
            note(bindings.error)
            return
        end
        bindings.config, bindings.error = nextConfig, nil
        bindings.invalidate()
    end

    local function mapPad(array)
        local map, labels = {}, {}
        for i = 0, array:get_size() - 1 do
            local row = array:get_element(i)
            local name, index = gamepad[row:get_field("_InputIndex")], row:get_field("_KeyIndex")
            if name and padNames[index] then
                local bit = padBits[index] or (1 << index)
                map[#map + 1] = { physical = bit, logical = mask[name] }
                if not labels[name] then labels[name] = padNames[index] end
            end
        end
        bindings.pad, padMap, padArray = labels, map, array
        note(("Controller Y=%s B=%s RT=%s RB=%s"):format(labels.Y or "-", labels.B or "-", labels.RT or "-", labels.RB or "-"))
        clearInput()
    end
    function bindings.translate(bits, toPhysical)
        if bits == 0 then return 0 end
        local result = bits & toggle
        for _, button in ipairs(padMap) do
            if toPhysical then
                if bits & button.logical ~= 0 then result = result | button.physical end
            elseif bits & button.physical ~= 0 then
                result = result | button.logical
            end
        end
        return result
    end

    local function readKeys()
        local ks = sdk.get_native_singleton("via.hid.Keyboard")
        local ms = sdk.get_native_singleton("via.hid.Mouse")
        local k = ks and sdk.call_native_func(ks, keyboard, "get_MergedDevice")
        local m = ms and sdk.call_native_func(ms, mouse, "get_MergedDevice")
        local held = m and sdk.call_native_func(m, buttonsType, "get_Button") or 0
        local edge = m and sdk.call_native_func(m, buttonsType, "get_ButtonDown") or 0
        local raw, down, active = 0, 0, 0
        for _, bind in ipairs(pcMap) do
            local pressed, trigger
            if bind.mouse then
                pressed, trigger = held & bind.code ~= 0, edge & bind.code ~= 0
            elseif k then
                pressed = sdk.call_native_func(k, keys, "isDown", bind.code)
                trigger = pressed and sdk.call_native_func(k, keys, "isTrigger", bind.code)
            end
            if pressed then
                raw = raw | bind.bits
                if type(bind.id) == "number" then active = active | (1 << bind.id) end
            end
            if trigger then down = down | bind.bits end
        end
        return raw, down, active
    end

    local function refreshPC(manager)
        local pc = manager:get_PcPlayerInput():get_field("_GameKeyInfoMKBArray")
        if pc ~= pcArray then
            if pc then
                mapPC(pc)
            else
                pcArray, pcMap, bindings.labels, bindings.icons, bindings.conflicts = nil, nil, {}, {}, nil
                clearInput()
            end
        end
    end

    function bindings.refreshPad(manager)
        local pad = manager:get_PlayerInput():get_field("_GameKeyInfoArray")
        if pad ~= padArray then
            if pad then
                mapPad(pad)
            else
                padArray, padMap, bindings.pad = nil, nil, {}
                clearInput()
            end
        end
    end

    function ig.sampleKeys(manager, pad, connected)
        refreshPC(manager)
        if pad ~= 0 or not pcMap then
            ig.resetKeys()
            if pad ~= 0 then ig.mouseLabels = false end
            return
        end
        local raw, down, active = readKeys()
        ig.pcFrame = raw ~= 0 or prev ~= 0 or not connected
        if not ig.pcFrame then
            muted = false
            return
        end
        if
            (raw | prev) ~= 0
            and (
                not manager:isActiveKeyboardInput()
                or sdk.get_managed_singleton("app.GUIManager"):get_IsHighHudInput()
                or ig.hunter:checkHunterContinueFlag(92)
            )
        then
            muted = true
        end
        if muted then
            -- Holding Focus alone must not block the next attack after input resumes.
            muted = (raw & ~mask.LT) ~= 0
            clearInput()
            ig.pcFrame, prev = true, raw
            return
        end
        if raw ~= 0 then ig.mouseLabels = true end
        ig.inputSource = "KBM"
        capture(down, raw, false)
        -- Suppress only the command that supplied the accepted chord, including
        -- its release. Recall, vault and RT+Y+B always stay with the game.
        local accepted = 0
        if ig.locked then
            for _, id in ipairs(consume) do
                if ig.locked & commands[id] == commands[id] then accepted = accepted | (active & (1 << id)) end
            end
        end
        blocked = accepted | (heldCommands & ~active)
        prev, heldCommands = raw, accepted
    end

    function ig.filterKeys(op)
        if blocked == 0 then return end
        local pc = op:get_CommandController():get_VirtualInputPc()
        for _, id in ipairs(consume) do
            if blocked & (1 << id) ~= 0 then pc:clearKey(id) end
        end
    end

    -- A keyboard device API failure must not take the controller offline.
    function ig.pcInput(fn, ...)
        if ig.keyError then return end
        local ok, err = pcall(fn, ...)
        if not ok then
            ig.keyError = tostring(err)
            clearInput()
            note("Keyboard input disabled " .. ig.keyError)
        end
    end
end

local function sample(command, op)
    if not ig.ready or not ig.enabled or reframework:is_drawing_ui() then
        ig.clearInput()
        return
    end
    local sys = sdk.get_native_singleton("via.hid.GamePad")
    local dev = sys and sdk.call_native_func(sys, PT, "get_MergedDevice")
    local raw = dev and read(dev, "Button") or 0
    if command then
        if ig.pcFrame then
            ig.pcInput(ig.filterKeys, op)
            return
        end
    else
        local manager = sdk.get_managed_singleton("app.GameInputManager")
        bindings.refreshPad(manager)
        ig.pcInput(ig.sampleKeys, manager, raw, dev ~= nil)
        if ig.pcFrame then return end
    end
    if not dev then
        ig.dodgeDown, ig.yAt, ig.bAt = nil, nil, nil
        mark.down, mark.press, mark.tap = nil, nil, nil
        if ig.buttons ~= -1 then
            note("Missing pad")
            ig.buttons = -1
        end
        return
    end
    if not next(bindings.pad) then return end
    local downMask = read(dev, "ButtonDown")
    local logical = bindings.translate(raw, false)
    -- The release still belongs to the previous capture, including when
    -- updateCommand reads a fresh copy of the device in this HID update.
    released = released | ((ig.locked or 0) & ~logical)
    capture(bindings.translate(downMask, false), logical, command)
    if not ig.locked and released == 0 then return end
    local locked = bindings.translate(ig.locked or 0, true)
    local up = bindings.translate(released, true)
    local values = { raw, downMask, read(dev, "ButtonUp"), read(dev, "ButtonRepeat") }
    for i, k in ipairs({ "Button", "ButtonDown", "ButtonUp", "ButtonRepeat" }) do
        local block = locked | (k == "ButtonUp" and up or 0)
        local v = values[i] & ~block
        if v ~= values[i] then dev:call("set_" .. k, v) end
    end
end

local function consumeComboCommand(result, cmd)
    local normal, cancel = result:checkNormalCommand(cmd), result:checkCancelCommand(cmd)
    if normal then result:get_field("_CommandResultNormal"):call("off(System.Int32)", cmd) end
    if cancel then result:get_field("_CommandResultCancel"):call("off(System.Int32)", cmd) end
    if feedback.observe and (normal or cancel) then note(("Combo consumed cmd=%d | %s"):format(cmd, ig.describeAction())) end
    return normal or cancel
end

local function hook()
    local t = assert(sdk.find_type_definition("app.cHunterOperation"))
    local entry = assert(t:get_method("updateCommand"))
    assert(not entry:is_static())
    local logged = false
    -- Beta groups 1/2/5 put BOOST_ACTION_SINGLE ahead of Y, B, Y+B,
    -- focus strike and the two RB sheathe commands.
    local boostConflicts = { 22, 24, 26, 63, 20, 21 }
    local canFilter = thread and thread.get_hook_storage ~= nil
    sdk.hook(entry, function(args)
        if not ig.hunter or not ig.ready or not ig.enabled then return end
        guarded(function()
            local op = sdk.to_managed_object(args[2])
            if not op or op:get_field("_Character") ~= ig.hunter then return end
            ig.inputSource = canFilter and "Command" or "Command (pad only)"
            if not logged then
                logged = true
                note("Local " .. ig.inputSource)
            end
            sample(true, op)
            if canFilter then
                local air = ig.spinFall or (ig.run and ig.run.lift and ig.run)
                if (air or (ig.expect and ig.expect.spinKey) or ig.aimCount >= 3) and not reframework:is_drawing_ui() then
                    thread.get_hook_storage().airResult = op:get_field("_CommandResult")
                end
                local edge = ig.pressed or ig.queued
                local landing = (ig.mode == 970 or ig.mode == 923) and (ig.hostIndex == 51 or ig.hostIndex == 52)
                local hold = ig.mode == 923 and (ig.hostIndex == 21 or ig.hostIndex == 22)
                local pair = edge and edge.key == "pair" and edge.rule[4] == "landRise"
                if (landing or hold or pair) and not reframework:is_drawing_ui() then
                    thread.get_hook_storage().riseResult = op:get_field("_CommandResult")
                end
                if mark.tap then thread.get_hook_storage().rtResult = op:get_field("_CommandResult") end
                if
                    ig.mode == 931
                    and ig.hostIndex == 31
                    and edge
                    and edge.rule[4] == "markB"
                    and not reframework:is_drawing_ui()
                then
                    thread.get_hook_storage().markResult = op:get_field("_CommandResult")
                end
                -- P50 and P5 own Y through the action change. The retail host
                -- can see the command again after the initial HID capture.
                local y = edge and edge.key == "y" and (edge.src == 908 or edge.src == 931)
                local pending = ig.expect
                local third = pending and pending.srcMid == 931 and pending[1] == 2
                    and (pending[2] == 7 or pending[2] == 2)
                local neutral = ig.mode == 910 and ig.run.last < actions.edges[910].y[1]
                if (y or third or neutral) and not reframework:is_drawing_ui() then
                    thread.get_hook_storage().comboResult = op:get_field("_CommandResult")
                end
                if edge and edge.key == "boost" and (edge.c == 2 or ig.claimed ~= 0) and not reframework:is_drawing_ui() then
                    thread.get_hook_storage().boostResult = op:get_field("_CommandResult")
                elseif ig.claimed ~= 0 and not y then
                    local st = thread.get_hook_storage()
                    st.claimResult, st.claimed = op:get_field("_CommandResult"), ig.claimed
                end
            end
            ig.claimed = 0
        end)
    end, function(ret)
        if ig.enabled and canFilter and ig.hunter then
            guarded(function()
                local st = thread.get_hook_storage()
                local result, claimed = st.claimResult, st.claimed
                st.claimResult, st.claimed = nil, nil
                local combo = st.comboResult
                st.comboResult = nil
                if combo and ig.readSource(ig.layerRef) and ig.bank == 20 and ig.category == 2 then
                    local pending = ig.expect
                    if ig.mode == 910 and actions.isHost() and (ig.clip == 910 or (not ig.seen and ig.clip == 908)) then
                        -- EX10 reuses the wheel's host. The new motion ID precedes
                        -- its frame counter, so use the blend entry until observed.
                        local at = ig.seen and ig.frame or ig.run.start
                        local windows = actions.edges[910]
                        if at < windows.y[1] then consumeComboCommand(combo, 22) end
                        if at < windows.pair[1] then consumeComboCommand(combo, 26) end
                    elseif (ig.clip == ig.mode and actions.isHost() and actions.route("y"))
                        or (pending and ig.clip == pending.srcMid and ig.actionIndex == pending.srcIdx)
                    then
                        consumeComboCommand(combo, 22)
                    end
                end
                local air = st.airResult
                st.airResult = nil
                if air and ig.readSource(ig.layerRef) and not ig.hunter:get_Landed() and ig.bank == 20 and ig.category == 2 then
                    local fall = ig.spinFall
                    local s = fall or ig.run
                    -- native() clears the run before the retail controller switches.
                    -- The original ground action can still read WALK or Y+B here.
                    local pending = ig.expect
                        and ig.expect.spinKey
                        and ig.category == ig.expect.srcCat
                        and ig.actionIndex == ig.expect.srcIdx
                        and ig.clip == ig.expect.srcMid
                    if
                        ig.actionIndex == 38
                        and ig.aimCount >= 3
                        and ig.hunter:get_StandState() == 1
                        and not ig.hunter:checkHunterContinueFlag(92)
                        and air:checkCancelCommand(63)
                    then
                        -- P33. Keep every other command, including the normal and keep masks.
                        air:get_field("_CommandResultCancel"):call("off(System.Int32)", 63)
                    elseif
                        pending
                        or (fall and ig.actionIndex == fall.host and ig.clip == fall.clip)
                        or (not fall and s and s.lift and actions.isHost() and ig.clip == ig.mode and ig.frame + 3 >= ig.prior)
                    then
                        -- The borrowed ground action can consume WALK or ATTACK_00_01
                        -- even in flight. Leave normal movement, aim and air commands intact.
                        local walk, pair = air:checkCancelCommand(0), air:checkCancelCommand(26)
                        if walk then air:get_field("_CommandResultCancel"):call("off(System.Int32)", 0) end
                        if pair then air:get_field("_CommandResultCancel"):call("off(System.Int32)", 26) end
                        if pending then
                            note(
                                ("Spin guard %d F%.2f %s walk=%s pair=%s"):format(
                                    ig.clip,
                                    ig.frame,
                                    ig.expect.spinKey,
                                    tostring(walk),
                                    tostring(pair)
                                )
                            )
                        else
                            s.readAir = true
                            local normal, cancel = actions.airCommands(s, air)
                            if normal then air:get_field("_CommandResultNormal"):call("off(System.Int32)", normal) end
                            if cancel then air:get_field("_CommandResultCancel"):call("off(System.Int32)", cancel) end
                        end
                    end
                end
                -- Both GROUND checks latch Normal 29 before execution. The same
                -- release must not restart retail 254 after our second mark starts.
                local rt = st.rtResult
                st.rtResult = nil
                local tap = mark.tap
                if
                    rt
                    and tap
                    and rt:checkNormalCommand(29)
                    and ig.readSource(ig.layerRef)
                    and ig.category == 2
                    and ig.bank == 20
                    and ig.actionIndex == tap.c
                    and ig.clip == tap.src
                    and ig.frame >= tap.f
                    and actions.windowOpen(tap.w, ig.frame)
                then
                    rt:get_field("_CommandResultNormal"):call("off(System.Int32)", 29)
                    note("Mark reserved RT | " .. ig.describeAction())
                end
                -- The borrowed first mark caches normal B even during pre-input.
                -- EX31 already owns this tap. Keep held B visible for charge.
                local queued = ig.pressed or ig.queued
                local markResult = st.markResult
                st.markResult = nil
                if
                    markResult
                    and queued and queued.rule[4] == "markB"
                    and markResult:checkNormalCommand(24)
                    and ig.readSource(ig.layerRef)
                    and ig.bank == 20
                    and ig.clip == 931
                    and actions.isHost()
                    and actions.windowOpen(queued.rule, ig.frame)
                then
                    markResult:get_field("_CommandResultNormal"):call("off(System.Int32)", 24)
                    note("Second mark reserved B run=" .. meter.id)
                end
                -- A staggered Y+B can leave ATTACK_00 on the retail host.
                -- Dive landings also latch normal Y for 2/7 before EX70 starts.
                local rise = st.riseResult
                st.riseResult = nil
                if rise and ig.readSource(ig.layerRef) and ig.bank == 20 then
                    local pending = queued and queued.rule[4] == "landRise" and queued.key == "pair"
                        and ig.actionIndex == queued.i and ig.clip == queued.src
                        and ig.frame + 3 >= queued.at and actions.route("pair")
                    local linked = ig.mode == 970 and ig.clip == 923
                    if pending or ((ig.clip == ig.mode or linked) and actions.isHost()) then
                        local landing = ig.actionIndex == 51 or ig.actionIndex == 52
                        local normal, cancel = landing and rise:checkNormalCommand(22), rise:checkCancelCommand(22)
                        if normal then rise:get_field("_CommandResultNormal"):call("off(System.Int32)", 22) end
                        if cancel then rise:get_field("_CommandResultCancel"):call("off(System.Int32)", 22) end
                        if normal or cancel then note("Rise removed ATTACK_00 | " .. ig.describeAction()) end
                    end
                end
                -- The native attack window can open before the wheel. Reserve
                -- only the conflicting bits until this source yields the action.
                local boost = st.boostResult
                st.boostResult = nil
                if
                    boost
                    and queued
                    and queued.key == "boost"
                    and ig.readSource(ig.layerRef)
                    and (ig.bank == 20 or actions.sheathed())
                    and ig.category == queued.c
                    and ig.actionIndex == queued.i
                    and ig.clip == queued.src
                    and ig.frame + 3 >= queued.at
                    and actions.route("boost")
                then
                    for _, cmd in ipairs(boostConflicts) do
                        if consumeComboCommand(boost, cmd) and feedback.observe and not queued.conflict then
                            queued.conflict = cmd
                            note(("Boost reserved over cmd=%d F%.2f open=%d"):format(cmd, ig.frame, queued.rule[2]))
                        end
                    end
                end
                if result then
                    -- WP10 uses 22/24 for Y/B and 26 for the chord. P50 uses 31
                    -- with the same Y edge. Only an accepted air evade owns 7.
                    local y, b = claimed & mask.Y ~= 0, claimed & mask.B ~= 0
                    if y then consumeComboCommand(result, 22) end
                    if b then consumeComboCommand(result, 24) end
                    if y and b then consumeComboCommand(result, 26) end
                    if mask.RT and claimed & mask.RT ~= 0 then consumeComboCommand(result, 31) end
                    if mask.A and claimed & mask.A ~= 0 then consumeComboCommand(result, 7) end
                end
            end)
        end
        return ret
    end)
    ig.aimEnabled = canFilter
end

local function hasBank(m)
    local td = sdk.find_type_definition("via.motion.Motion")
    for _, fn in ipairs(td:get_methods()) do
        if fn:get_name() == "hasMotion" and not fn:is_static() then
            local p = fn:get_param_types()
            if #p == 2 and p[1]:get_full_name() == "System.UInt32" and p[2]:get_full_name() == "System.UInt32" then
                if fn:call(m, 20, 252) == true then
                    for _, id in ipairs({
                        183,
                        190,
                        900,
                        901,
                        902,
                        903,
                        904,
                        905,
                        908,
                        910,
                        915,
                        916,
                        920,
                        923,
                        924,
                        930,
                        931,
                        932,
                        933,
                        934,
                        940,
                        941,
                        943,
                        944,
                        946,
                        947,
                        949,
                        950,
                        951,
                        952,
                        953,
                        954,
                        956,
                        957,
                        960,
                        961,
                        962,
                        963,
                        964,
                        965,
                        966,
                        967,
                        970,
                        971,
                        972,
                    }) do
                        if fn:call(m, 20, id) ~= true then
                            note("Missing clip 20/" .. id)
                            return false
                        end
                    end
                    return true
                end
            end
        end
    end
end

-- Frame update

-- Check the area, not whether the current animation can be cancelled.
-- This also admits a sheathed field start before combat has begun.
function ig.playArea(hunter)
    if not hunter or not hunter:get_IsSetUp() then return end
    local sk = hunter:get_ASkillController()
    if not sk then return end
    if sk:get_IsInTrainingArea() then return "training" end
    if not hunter:get_IsInLifeArea() and not hunter:get_IsInAllTent() and not hunter:isDisabledWpAction() then
        return "field"
    end
end

local function readHunter()
    local manager = sdk.get_managed_singleton("app.PlayerManager")
    local player = manager and manager:getMasterPlayer()
    local hunter = player and player:get_Character()
    local area = ig.playArea(hunter)
    local weapon = area and hunter:get_Weapon()
    if not weapon or weapon._WpType ~= 10 then
        if ig.hunter then leave() end
        ig.status = area and "Insect Glaive required" or "Waiting for training or field"
        return
    end
    if ig.hunter ~= hunter or ig.area ~= area then
        leave()
        ig.hunter, ig.area = hunter, area
        if area == "training" then ig.gauge = 600 end
    end
    local actor = player:get_Object()
    ig.actor = actor
    local motion = actor and actor:getComponent(MT)
    local layer = motion and motion:getLayer(0)
    if not layer or not ig.readSource(layer) then
        leave()
        return
    end
    if ig.aimEnabled then actions.countAim() end
    return motion, layer, weapon
end

local function motionReady(motion)
    if ig.bank ~= 20 and not actions.sheathed() then
        ig.toggleReset(true)
        pierce.entered, pierce.clip = nil, nil
        ig.prevIdx, ig.prevClip, ig.spinIntro = nil, nil, false
        if ig.mode or ig.expect or ig.pressed or ig.queued or ig.spinFall or ig.landFrom or ig.landResult then
            ig.reset()
            note("Other state " .. ig.category .. "/" .. ig.actionIndex .. " bank " .. ig.bank)
        end
        ig.status = "Waiting for IG idle | bank " .. tostring(ig.bank)
        ig.locked = false
        ig.claimed = 0
        return
    end
    if ig.bank == 20 and ig.armed == nil then
        local tested, ok = pcall(hasBank, motion)
        if tested and ok == false then
            ig.armed = false
            note("Incomplete bank. Disable and verify PAK")
        else
            ig.armed = true
            note(tested and ok and "20/908 present" or "Motion probe unavailable; verify deployment manifest")
        end
    end
    if ig.armed == false then
        ig.reset()
        ig.locked, ig.claimed = false, 0
        ig.status = "Missing IGGallery resource"
        return
    end
    return true
end

local function tick()
    ig.ready = false
    local motion, layer, weapon = readHunter()
    if not layer then return end
    if not ig.enabled or reframework:is_drawing_ui() then
        combat.endEvade(true)
        ig.passiveArmor, ig.stickInput = nil, nil
        ig.diveParry, ig.prevDiveParry = nil, nil
        if ig.mode then actions.stop(layer, "Paused") end
        if not ig.enabled then
            leave()
        else
            ig.reset()
            ig.buttons, ig.locked, ig.claimed = 0, false, 0
        end
        ig.status = ig.enabled and "Close REFramework to play" or "Disabled"
        return
    end
    if not mask.RB or not mask.Y or not mask.B then
        ig.status = "Missing pad masks"
        return
    end
    local now = os.clock()
    -- The hunter's transform supplies game time in 60 Hz units. A hit stop
    -- can freeze the attack frame while the boost timer keeps running.
    local dt = single(ig.actor:get_Transform():get_DeltaTime() * single(1 / 60))
    local boostAtEntry = combat.updateBoost(dt, ig.area)
    -- A reaction can interrupt the hunter while the same weapon's powder is live.
    if ig.dustOwner ~= weapon or ig.weapon ~= ig.boundWeapon then
        ig.dustOwner = weapon
        ig.dust, ig.clouds, ig.ignitions = nil, nil, nil
    end
    ig.layerRef = layer
    if not motionReady(motion) then return end
    if ig.weapon ~= ig.boundWeapon then
        ig.redWait = nil
        ig.boundWeapon = ig.weapon
        ig.diveParry, ig.prevDiveParry = nil, nil
        local ok, available = pcall(actions.detect, ig.weapon)
        ig.capable = ok and available or false
        note("Native hold support " .. tostring(ig.capable))
    end
    combat.readExtracts()
    ig.status = ig.describeAction()
    if ig.bank == 20 then
        local focus = actions.aiming()
        if ig.lastFocus ~= focus then
            ig.lastFocus = focus
            note(("Focus %s seq=%d run=%d | %s"):format(tostring(focus), meter.seq, ig.run and ig.run.id or 0, ig.status))
        end
    end
    combat.refreshKey()
    ig.ready = true
    actions.update(layer, ig.actor, dt, now, boostAtEntry)
end

-- Build the three modules before installing any hooks.
require("IGAscendance.actions")(ig)
require("IGAscendance.combat")(ig)
require("IGAscendance.ui")(ig)

-- Keep registration order stable for hooks that share an engine update.
ui.bindFeedback()
combat.bindParry()
actions.bindCharge()
combat.bindExtracts()

local hooked, why = pcall(hook)
if not hooked then note("HID fallback: " .. tostring(why)) end

re.on_application_entry("UpdateHID", function()
    ig.claimed = 0
    released = 0
    ig.inputSource = "HID"
    guarded(sample)
end)

combat.bindRiseRates()
combat.bindHits()
combat.bindOrders()
combat.bindDust()
ui.bindCamera()
actions.bindLanding()
combat.bindDodgeSlash()
combat.bindEvade()
combat.bindEffects()
combat.bindKinsect()
actions.bindLaunch()
ui.bindGuides()
ui.bindGauge()

local lastGate

re.on_frame(function()
    meter.seq = meter.seq + 1
    guarded(tick)
    combat.dustTick()
    guarded(combat.flightTick)
    guarded(combat.updateEffects)
    if ig.area == "training" then ui.pollPanel() end
    local gate = ig.ready and ("armed " .. ig.area) or ig.status
    if gate ~= lastGate then
        lastGate = gate
        log.info("[IG25] Gate " .. gate .. " | " .. ig.status)
    end
    ui.drawDebug()
end)

re.on_draw_ui(ui.drawMenu)

note(
    ig.version
        .. " ready | training + field | Y "
        .. tostring(mask.Y)
        .. " B "
        .. tostring(mask.B)
        .. " RB "
        .. tostring(mask.RB)
        .. " RT "
        .. tostring(mask.RT)
)
if ig.dustError then note("Dust unavailable " .. ig.dustError) end
if ig.reserveError then note(ig.reserveError) end
if not mask.RT then note("RT unavailable") end
log.info("[IG25] Feedback ready nativeTracks=true stop=" .. tostring(ui.stopHookOK))
note(
    "Support holdEvents="
        .. tostring(ig.onParryHit)
        .. "/"
        .. tostring(ig.onParrySuccess)
        .. " flight=rise+spin padHooks="
        .. feedback.padHooks
)
if not combat.okPierce then note("Pierce order unavailable " .. tostring(combat.orderError)) end
log.info(
    "[IG25] Meter sources hit="
        .. (combat.okHit and "ready" or "unavailable")
        .. " raw-scar="
        .. (gain.makeKey and "ready" or "unavailable")
)
