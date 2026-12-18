-- IG 0.4.12. Retail 26623353. Training and field. Requires the matching thirty-resource IGGallery.
local MT=sdk.typeof("via.motion.Motion")
local AT=sdk.find_type_definition("ace.ACTION_ID")
local PT=sdk.find_type_definition("via.hid.GamePad")
local DT=sdk.find_type_definition("via.hid.GamePadDevice")
local mask={}
for _,f in ipairs(sdk.find_type_definition("via.hid.GamePadButton"):get_fields()) do
    if f:is_static() then
        local name=({LStickPush="L3",RStickPush="R3",RUp="Y",RRight="B",RTrigTop="RB",RTrigBottom="RT",LTrigBottom="LT",RDown="A",RLeft="X",Y="Y",B="B",RB="RB"})[f:get_name()]
        if name then mask[name]=math.tointeger(f:get_data(nil)) end
    end
end
local enabled,hud=true,false
local status,last="Waiting for local hunter","Ready"
local h,mode,expect,queued,pressed,locked,layerRef
local ready,lights,boost,cool,age,seen,second=false,false,0,-1,0,false,false
local frame,prior,mid,cat,idx=0,0,0,0,0
local buttons,filter=0,"HID"
local clearNext=false
local meter={id=0,seq=0,label="Waiting for combo data"}
local function meterReset()
    meter.count,meter.damage,meter.next,meter.retry=nil,nil,nil,nil
    meter.label="Waiting for combo data"
end
local function note(s)
    last=s;log.info("[IG25] "..s)
end
local function idle()
    return cat==1 and (idx==14 or idx==15 or idx==16 or (idx>=152 and idx<=154))
end
local function drawing() return cat==1 and (idx==0 or idx==2) and (mid==0 or mid==1) end
local bank,red,fast=0,false,false
local function sheathed()
    return cat==0 and (bank==0 or bank==1 or bank==200 or bank==201)
        and (idx==1 or idx==8 or idx==9 or idx==11 or idx==12)
end
-- Per action and clip. Generated from observed pairs and matched pre/open/end tracks.
local commonBoost={
    [10002]={0,0,15,908}, -- 1/10, 1/11 use the common sheathe cancel
    [11003]={0,0,15,908},
    [19060]={10,45,65,908}, -- 1/19 and 1/20 share 20/60
    [20060]={10,45,65,908},
    [21063]={15,50,95,908},
    [22062]={10,38,46,908},
    [23061]={10,38,48,908},
}
local boostWindows={
    [36183]={0,15,30,908}, -- P47 both 2/36 and 2/67, same landing motion
    [252]={31,65,93,908}, -- 2/0 @ 20/252
    [1250]={25,40,75,908}, -- 2/1 @ 20/250
    [2259]={40,88,133,908}, -- 2/2 @ 20/259
    [3256]={40,62,110,908}, -- 2/3 @ 20/256
    [4258]={39,71,140,908}, -- 2/4 @ 20/258
    [4262]={20,65,95,908}, -- 2/4 @ 20/262
    [5263]={29,76,103,908}, -- 2/5 @ 20/263
    [6262]={20,65,95,908}, -- 2/6 @ 20/262
    [7264]={60,103,120,908}, -- 2/7 @ 20/264
    [8251]={40,61,107,908}, -- 2/8 @ 20/251
    [10257]={45,68,115,908}, -- 2/10 @ 20/257
    [11260]={49,93,155,908}, -- 2/11 @ 20/260
    [15270]={40,67,75,908}, -- 2/15 @ 20/270
    [17270]={40,67,75,908}, -- 2/17 @ 20/270
    [17271]={26,59,70,908},
    [17272]={26,59,63,908},
    [17273]={30,71,79,908}, -- 2/17 @ 20/273
    [19250]={25,40,75,908},
    [19261]={30,62,95,908}, -- 2/19 @ 20/261
    [19275]={29,65,80,908}, -- 2/19 @ 20/275
    [19276]={30,64,93,908},
    [19278]={15,47,57,908,live="_BATON_MARKING"},
    [19277]={25,55,75,908}, -- 2/19 @ 20/277
    [21268]={99,130,260,908}, -- 2/21 @ 20/268
    [22267]={128,160,286,908}, -- 2/22 @ 20/267
    [23460]={110,140,156,908}, -- 2/23 @ 20/460
    [24461]={50,92,130,908}, -- 2/24 @ 20/461
    [31254]={42,63,97,908}, -- 2/31 @ 20/254
    [37199]={1,10,100,908}, -- 2/37 @ 20/199
    [37200]={0,10,124,908},
    [37201]={0,10,116,908},
    [46359]={40,61,107,908}, -- 2/46 @ 20/359
    [49360]={49,93,155,908}, -- 2/49 @ 20/360
    [51352]={50,90,161,908}, -- 2/51 @ 20/352
    [52358]={70,108,172,908}, -- 2/52 @ 20/358
    [9255]={35,77,101,908}, -- 2/9 @ 20/255
    [14183]={0,15,30,908}, -- 2/14 @ 20/183
    [16270]={40,67,75,908}, -- 2/16 @ 20/270
    [43359]={40,61,107,908}, -- 2/43 @ 20/359
    [46183]={0,15,30,908}, -- 2/46 @ 20/183
    [46354]={30,64,150,908}, -- 2/46 @ 20/354
    [54243]={50,70,140,908}, -- 2/54 @ 20/243
}
-- 2/17 and 2/18 share cBatonMoveAttack. Its neutral clip matches 2/0.
-- 2/19 and 2/20 share cBatonMoveAttack2.
-- Only share the window lookup. Buffered input stays bound to the real ID.
local function weaponWindowKey()
    -- Both marks share the same cancel tracks and the same Beta command branch.
    if idx==33 and mid==357 then return 31254 end
    if idx==17 or idx==18 then return mid==252 and 252 or 17000+mid end
    return (idx==20 and 19 or idx)*1000+mid
end
local function boostWindow()
    if bank~=20 then return end
    if cat==1 then return commonBoost[idx*1000+mid] end
    if cat==2 then return boostWindows[weaponWindowKey()] end
end
-- Keep disjoint windows separate, e.g. 20/264 has a closed gap before F72.
-- P11. Terminal keys use the live Wp10 cancel flag, capped by MOT duration.
local dodgePairs={
    [19060]={{45,60,65,956}},
    [20060]={{45,60,65,956}},
    [21063]={{43,80,95,956}},
    [22062]={{10,46,48,956,live="_FINAL_ATTACK"}},
    [23061]={{10,46,48,956}},
}
local pairWindows={
    [36183]={{0,15,30,956}}, -- P11 on self-jump landing only
    [252]={{30,63,93,956}}, -- P11 2/0 @ 20/252
    [1250]={{18,50,75,956}}, -- P11 2/1 @ 20/250
    [2259]={{19,66,133,956}}, -- P11 2/2 @ 20/259
    [3256]={{40,80,110,956}}, -- P11 2/3 @ 20/256
    [4258]={{49,76,140,956}}, -- P11 2/4 @ 20/258
    [4262]={{20,57,95,956}}, -- P11 2/4 @ 20/262
    [5263]={{29,69,103,956}}, -- P11 2/5 @ 20/263
    [6262]={{20,57,95,956}}, -- P11 2/6 @ 20/262
    [7264]={{32,62,68,956},{72,93,120,956}}, -- P11 2/7 @ 20/264
    [8251]={{30,66,107,956}}, -- P11 2/8 @ 20/251
    [10257]={{45,80,115,956}}, -- P11 2/10 @ 20/257
    [11260]={{50,88,155,956}}, -- P11 2/11 @ 20/260
    [15270]={{35,57,75,956}}, -- P11 2/15 @ 20/270
    [17270]={{35,57,75,956}}, -- P11 2/17 @ 20/270
    [17271]={{15,48,70,956}},
    [17272]={{20,45,63,956}},
    [17273]={{30,69,79,956}}, -- P11 2/17 @ 20/273
    [19250]={{18,50,75,956}},
    [19261]={{29,57,95,956}}, -- P11 2/19 @ 20/261
    [19275]={{29,57,80,956}}, -- P11 2/19 @ 20/275
    [19276]={{30,54,93,956}},
    [19277]={{25,33,35,956},{38,53,75,956}}, -- P11 2/19 @ 20/277
    [19278]={{15,37,47,956}},
    [23460]={{110,140,156,956}}, -- P11 2/23 @ 20/460
    [24461]={{50,92,130,956}}, -- P11 2/24 @ 20/461
    [31254]={{42,70,97,956}}, -- P11 2/31 @ 20/254
    [37199]={{0,10,100,956}}, -- P11 2/37 @ 20/199
    [37200]={{0,10,124,956}},
    [37201]={{0,10,116,956}},
    [46359]={{30,66,107,956}}, -- P11 2/46 @ 20/359
    [49360]={{50,88,155,956}}, -- P11 2/49 @ 20/360
}
local function pairSource()
    if bank~=20 then return end
    if cat==1 then return dodgePairs[idx*1000+mid] end
    if cat==2 then return pairWindows[weaponWindowKey()] end
end
local function holdSource()
    return cat==2 and bank==20 and ((idx==21 and mid==268) or (idx==22 and mid==267) or
        (idx==51 and mid==352) or (idx==52 and mid==358))
end
local function routeSource()
    return boostWindow() or pairSource() or holdSource()
end
local active=false
local cost=200
local gauge,hits,owner,armed=600,0,nil,nil
local gain={limit=24,extensions=0,scars={},seen={},enabled=true}
local function clearGain()
    gain.extensions,gain.scars,gain.seen=0,{},{}
    gain.hitLabel,gain.scarLabel=nil,nil
    gain.key,gain.lastSeq,gain.nextKey=nil,nil,nil
end
local prevIdx,prevClip,spinIntro,hostIndex,lastNativeHold=nil,nil,false,nil,nil
local function host()
    return cat==2 and (mode and idx==hostIndex or not mode and idx==0)
end
local function isHold(n) return n==956 or n==957 end
local function nativeHold()
    if cat~=2 or bank~=20 or frame<0 or frame>=8 then return end
    if idx==22 and mid==267 then return 956 end
    if idx==21 and mid==268 then return 957 end
end
local function lostOpening()
    return frame>=0 and frame<12 and
        ((cat==1 and ((idx==10 and mid==2) or (idx==11 and mid==3))) or
         (cat==2 and idx==23 and mid==460))
end
local function openingTarget(n) return n==908 or isHold(n) end
local recall,shot
local mark={enabled=true}
local pierce={enabled=true,powder=true,burst=true,stack=true,entries=0}
-- The source action ID describes behaviour only. Never send an Ascendance ID to retail.
local flow={nativeHolds=true,smooth=true,run=nil,capable=false,aim=false,
    holds={
        [956]={host=22,intro=267,trigger=80,handoff=82,next=70,order={112,144,271,"pierce"},action="cHoldAttackSuper",direct=2},
        [957]={host=21,intro=268,trigger=75,handoff=75,next=69,order={85,116,243,"pierce"},action="cHoldAttack",direct=1}
    },
    -- P11 checks CHARGE independently of the red-extract Y+B branch.
    chargeOpen={[908]=41,[910]=93,[915]=88,[916]=88,[920]=111,[930]=63,[931]=80,
        [932]=74,[933]=74,[934]=74,[962]=47},
    -- Ground A stays native. Only _PreDodge may displace a pending B.
    preDodge={[908]=41,[910]=67,[915]=32,[916]=32,[920]=66,[930]=35,[931]=50,
        [932]=46,[933]=46,[934]=46,[956]=112,[957]=85,[962]=37},
    parryNames={[0]="NONE","WAIT","HIT","SUCCESS","RECOIL"},
}
-- P18 uses the game's AIM command, not a physical LT requirement for boost.
-- Read sustained aim from the active hunter, including toggle aim.
function flow.aiming()
    return h:get_HunterContext():get_IsAim()==true
end
-- cWp10MoveSlashDirJudge uses the command result at execution, not the
-- starting stick vector. Retail judgeDir2Attack switches reference in aim.
flow.comboCancel=assert(sdk.find_type_definition("app.motion_track.Wp10Cancel"):get_field("CancelIndex_Attack01Combo"))
flow.chargeCancel=assert(sdk.find_type_definition("app.motion_track.Wp10Cancel"):get_field("CancelIndex_Charge"))
flow.dir2=assert(sdk.find_type_definition("app.HunterUtil"):get_method("judgeDir2Attack"))
function flow.slashDirection()
    local ctx=h:get_HunterContext()
    local cmd=ctx:get_CommandResult()
    if not cmd:get_IsEnableLStick() then return 3 end
    local dir=flow.dir2:call(nil,h,ctx:get_IsAim(),cmd:get_ActionInputWorldDir(),
        h:get_SightController():get_CameraLookAtDir(),135.0)
    if dir==0 or dir==1 then return dir+1 end
end
function flow.detect(handler)
    if not handler or handler:get_Hunter()~=h then return false end
    local n=handler:get_ParryState()
    return type(n)=="number" and flow.parryNames[n]~=nil
end
-- MotionConnect rows: start, blend frames, mode, curve [, source, inclusive expiry].
-- 520/<ex> is 20/<900+ex> here. The first row is the target's declared default.
flow.connect={
    [908]={{0,10,1,0},{0,15,2,1,915,-1}},
    [910]={{0,10,1,0},{0,7,2,1,908,64},{3,15,2,1,908,-1}},
    [915]={{0,10,1,0},{10,10,1,0,908,80},{0,10,1,0,908,-1}},
    [916]={{0,10,1,0}},
    [920]={{0,10,1,0},{16,6,2,0,316,-1},{22,10,2,0,317,-1},{70,5,1,0,349,-1},{12,10,1,0,908,80},{0,10,1,0,908,-1},{5,10,5,0,956,-1},{5,10,5,0,957,-1}},
    [923]={{0,10,1,0},{10,12,2,1,956,-1},{10,12,2,1,957,-1},{42,0,1,0,970,-1}},
    [924]={{0,0,1,0}},
    [930]={{0,10,1,0}},
    [931]={{0,10,1,0},{15,5,1,0,971,-1},{15,5,1,0,972,-1}},
    [932]={{0,10,1,0}},
    [933]={{0,10,1,0}},
    [934]={{0,10,1,0}},
    [940]={{0,10,1,0}},
    [941]={{0,10,1,0}},
    [943]={{0,10,1,0}},
    [944]={{0,0,1,0}},
    [946]={{0,10,1,0}},
    [947]={{0,0,1,0}},
    [949]={{0,5,1,0}},
    [950]={{0,0,1,0}},
    [951]={{0,10,1,0}},
    [952]={{0,10,1,0}},
    [953]={{0,0,1,0}},
    [954]={{0,10,1,0}},
    [956]={{0,10,1,0},{11,9,2,2,267,-1}},
    [957]={{0,10,1,0},{11,9,2,2,268,-1}},
    [970]={{5,10,1,0}},
    [971]={{0,6,2,1},{6,6,2,1,956,-1},{6,6,2,1,957,-1}},
    [972]={{0,10,1,0},{0,3,1,0,252,-1}},
}
function flow.blend(n,source,at)
    local rows=flow.connect[n]
    for i=2,#rows do
        local r=rows[i]
        if source==r[5] and (r[6]<0 or at<=r[6]) then return r end
    end
    return rows[1]
end
local function isPierce(n)return n==915 or n==916 end
local feedback={observe=true}
local launches={[940]=941,[943]=944,[946]=947,[949]=950,[952]=953}
-- A callback can fire after changeMotion and before on_frame observes the new clip.
-- Attribute it to the live animation without consuming the first input/physics tick.
function flow.liveFrame()
    if not flow.run or layerRef:get_MotionBankID()~=20 or layerRef:get_MotionID()~=mode then return end
    local f=layerRef:get_Frame()
    if f>=0 and f<1000 then return f end
end
-- Only the windup (2/64) requests boost retention. Both builds consume
-- _ShootTrg and check stamina before requesting the next phase.
function flow.keepsPierce()
    return isPierce(mode) and flow.run.part==64 and flow.liveFrame()~=nil
end
function flow.startBoost()
    gain.limit,gain.extensions=24,0
    boost,cool=gain.limit,1.25
end
function flow.boosting()
    return boost>0 or (mode==920 and flow.liveFrame()~=nil) or flow.keepsPierce()
end
-- P11 uses red extract for Y+B with fewer than three extracts.
local function holdChoice(charged,kept)
    if not charged and not red then return end
    if boost<=0 and not kept and mode~=920 and not flow.keepsPierce() then return end
    return lights and 956 or 957
end
function flow.cancelFlag(field)
    local seq=h:get_field("_HunterMotionSupporter"):getCancelMotionSeq(1)
    return seq and seq:get_type_definition():get_full_name()=="app.motion_track.Wp10Cancel" and
        seq:get_field(field)
end
function flow.windowOpen(w,at)
    return at>=w[1] and at<w[3] and (not w.live or at<w[2] or flow.cancelFlag(w.live))
end
local function chooseHold(edge)
    local n=holdChoice()
    if n then return {edge[1],edge[2],edge[3],n,live=edge.live} end
end
local function feedbackLog(label,at)
    log.info(string.format("[IG25] Feedback %s run=%d ex=%d seq=%d f=%.2f",label,meter.id,mode and mode-900 or 0,meter.seq,at or frame))
end
local function feedbackWarn(tag)
    if feedback[tag] then return end
    feedback[tag]=true;feedbackLog(tag.." unavailable")
end
local function stopSpan(how)
    local first=feedback.firstSlow
    feedback.firstSlow=nil
    if not first then return end
    note(string.format("Stop span run=%d ex=%d first=%d last=%d mode=%s min=%.4f dF=%.2f sampledMs=%.2f",
        first.run,first.ex,first.seq,first.last,how,first.minSpeed,first.lastFrame-first.frame,
        (os.clock()-first.clock)*1000))
end
-- mcHitStop is a hunter mini-component. The game object does not own
-- it as a via.Component. Sample speed independently of request logging.
local function readStop()
    if not feedback.observe or flow.run.noRate then return end
    local ctrl=flow.run.stopControl
    if not ctrl then
        ctrl=h:get_field("_MiniComponents"):get_field("_HitStop")
        assert(ctrl and ctrl:get_Owner()==flow.actor,"missing local hit stop")
        flow.run.stopControl=ctrl
    end
    local speed=ctrl:get_MotionSpeed()
    if type(speed)~="number" or not (speed>=0 and speed<20) then return end
    if speed<0.999 and ctrl:get_HitStopParam() then
        if not feedback.firstSlow then
            feedback.firstSlow={seq=meter.seq,frame=frame,run=meter.id,ex=mode-900,minSpeed=speed,clock=os.clock()}
        end
        feedback.firstSlow.minSpeed=math.min(feedback.firstSlow.minSpeed,speed)
        feedback.firstSlow.last=meter.seq;feedback.firstSlow.lastFrame=frame
        if not feedback.slow or speed<feedback.low-0.02 then
            feedbackLog(string.format("slow %.4f",speed))
            feedback.low=speed
        end
        feedback.slow=true
    elseif feedback.slow then
        stopSpan("resumed")
        feedbackLog("resume");feedback.slow=false;feedback.low=nil
    end
end
-- The native layer owns playback. Only observe WpMain availability during
-- each swing window, without replaying missed cues or using contact counts.
feedback.soundCues={
    [920]={{23,32},{51,63},{74,81}},
    [940]={{14,25}},[943]={{14,25}},[946]={{14,22}},[949]={{14,22}},[952]={{14,22}},
    [941]={{1,15}},[944]={{1,12}},[947]={{1,15}},[953]={{1,15}}
}
function flow.soundTick()
    local cues=feedback.soundCues[mode]
    local run=flow.run
    for _,cue in ipairs(cues) do
        local at=cue[1]
        if frame>=at and frame<cue[2]+1 and (not run.soundAt or run.soundAt<at) then
            run.soundAt=at
            local seq=flow.actor:getComponent(sdk.typeof("app.SoundHunterMotionSequence"))
            local root=seq and seq._Hunter==h and seq._Container
            local main=root and root:getRegisteredContainerById(3080540548) -- SoundContainerId.WpMain
            local reason="container"
            if main then
                reason="unregistered"
                local list=main._TriggerInfoList
                for i=0,list:get_Count()-1 do
                    local info=list:get_Item(i)
                    if (info:get_TriggerId()&0xffffffff)==2187323143 then
                        if info:get_Valid()~=true then reason="invalid"
                        elseif info:get_Mute()~=false then reason="muted"
                        else
                            feedbackLog("sound_ready 2187323143 cue="..at)
                            return
                        end
                        break
                    end
                end
            end
            feedbackLog("sound_missing 2187323143 cue="..at.." reason="..reason)
            return
        end
    end
end
local function feedbackTick()
    if feedback.observe and feedback.soundCues[mode] and not feedback.soundFailed then
        local ok,err=pcall(flow.soundTick)
        if not ok then
            feedback.soundFailed=true;note("Sound feedback unavailable "..tostring(err))
        end
    end
    local ok,err=pcall(readStop)
    if not ok then flow.run.noRate=true;note("Hit stop speed unavailable "..tostring(err)) end
end
-- Two engine entry points can describe one physical effect. Observe both;
-- neither the number of callbacks nor the device setting proves motor output.
function flow.watchPad(method,tag)
    sdk.hook(method,function(args)
        if not (ready and enabled and flow.run) then return end
        local ok,err=pcall(function()
            if sdk.to_managed_object(args[4])~=flow.actor then return end
            local f=flow.liveFrame()
            if not f then return end
            if not feedback.observe then return end
            local pad=sdk.to_managed_object(args[2])
            feedbackLog("pad_request "..tag.." on="..tostring(pad:get_IsVibrationOn()),f)
        end)
        if not ok and not feedback.padError then
            feedback.padError=true;note("Pad observer unavailable "..tostring(err))
        end
    end,function(x)return x end)
end
feedback.padHooks=0
local padOK,padError=pcall(function()
    local td=sdk.find_type_definition("app.AppPadVibrationManager")
    for _,fn in ipairs(td:get_methods()) do
        if fn:get_name()=="requestVibration" and not fn:is_static() then
            local p=fn:get_param_types()
            if #p>=2 and p[2]:get_full_name()=="via.GameObject" then
                local tag
                if #p==2 and p[1]:get_full_name()=="app.motion_track.AppPadVibrationTrack" then
                    tag="track"
                end
                if #p==5 and p[1]:get_full_name()=="System.Guid" then tag="guid" end
                if tag then flow.watchPad(fn,tag);feedback.padHooks=feedback.padHooks+1 end
            end
        end
    end
end)
if not padOK then note("Pad observer unavailable "..tostring(padError)) end
-- Both the attack post-process and the hunter wrapper reach this method.
-- Observe only the final call, never request another stop from the script.
local stopHookOK,stopError=pcall(function()
    local fn=assert(sdk.find_type_definition("app.mcHitStop"):get_method("startHitStop"))
    local args=fn:get_param_types()
    assert(not fn:is_static() and #args==1 and args[1]:get_full_name()=="app.cHitStopParam")
    sdk.hook(fn,function(a)
        if not ready or not enabled or not feedback.observe or not flow.run or feedback.stopError then return end
        local ok,err=pcall(function()
            local ctrl=sdk.to_managed_object(a[2])
            if ctrl:get_Owner()~=flow.actor then return end
            local at=flow.liveFrame()
            if not at then return end
            local param=sdk.to_managed_object(a[3])
            local tag=param:get_field("EnumValue")&0xffffffff
            feedbackLog("stop "..tostring(tag),at)
        end)
        if not ok then feedback.stopError=true;note("Hit stop request unavailable "..tostring(err)) end
    end,function(x)return x end)
end)
if not stopHookOK then note("Hit stop hook unavailable "..tostring(stopError)) end
-- Observe the actual melee result. Do not award a parry just for entering a window.
function flow.observeParryEvent(name,arity)
    local td=sdk.find_type_definition("app.cHunterWeaponHandlingBase")
    local fn=td:get_method(name)
    if not fn or fn:is_static() then return end
    local p=fn:get_param_types()
    if #p~=arity or not p[1]:get_full_name():find("PARRY_STATE",1,true) then return end
    if p[1]:get_field("WAIT"):get_data(nil)~=1 or p[1]:get_field("SUCCESS"):get_data(nil)~=3 or
       p[1]:get_field("RECOIL"):get_data(nil)~=4 or (arity==3 and p[2]:get_full_name()~="via.GameObject") then return end
    sdk.hook(fn,function(args)
        local r=flow.run
        if not owner or not ready or not enabled then return end
        local ok,err=pcall(function()
            if sdk.to_managed_object(args[2])~=owner then return end
            local state=sdk.to_int64(args[3]) & 0xffffffff
            local id=h:get_BaseActionController():get_CurrentActionID()
            if id and sdk.get_native_field(id,AT,"_Category")==2 and sdk.get_native_field(id,AT,"_Index")==50 then
                flow.diveParry=state
                return
            end
            if not r and not (flow.spinFall and flow.spinFall.source==924) then return end
            local at=flow.liveFrame()
            if not r or mode==970 or mode==923 or mode==924 then
                local fall=flow.spinFall
                local action=h:get_BaseActionController():get_CurrentActionID()
                if sdk.get_native_field(action,AT,"_Category")~=2 or
                   sdk.get_native_field(action,AT,"_Index")~=(fall and fall.host or hostIndex) then return end
                if fall then
                    if layerRef:get_MotionBankID()==20 and layerRef:get_MotionID()==fall.clip then fall.riseResult=state end
                    return
                end
                if at then r.riseResult=state end
            end
            if not at then return end
            if not flow.parryNames[state] or state==0 then return end
            -- WAIT carries the other object. The later result has only
            -- a state, so report the last observed WAIT, not a target match.
            if state==1 then
                if name~="onParryHit" then return end
                local other=sdk.to_managed_object(args[4])
                r.wait=string.format(" waitRun=%d waitEX=%d waitF=%.2f waitTag=%s",
                    r.id,mode-900,at,tostring(other and other:get_TagValue()))
            end
            r.lastParry=state
            if state==3 then r.parryWon=true end
            r.parryFresh=true
            note(string.format("Parry event run=%d ex=%d F%.2f event=%s state=%s%s",
               r.id,mode-900,at,name,flow.parryNames[state],r.wait or ""))
            if name=="onParrySuccess" or state>=3 then r.wait=nil end
        end)
        if not ok then note("Parry observer unavailable "..tostring(err)) end
    end,function(ret)return ret end)
    return true
end
for name,arity in pairs({onParryHit=3,onParrySuccess=1}) do
    local ok,result=pcall(flow.observeParryEvent,name,arity)
    flow[name]=ok and result==true
end
-- Retail 2/21 and 2/22 disable their inherited charge update. The source
-- enables it on the next action update after the one-shot HunterBasic marker.
-- Read the field only. get_ActionTrg1 would consume the game's event.
function flow.updateHoldCharge(args,spec)
    local action=sdk.to_managed_object(args[2])
    if action:get_Chara()~=h or action:get_field("_EnableCharge")~=false or h:get_WeaponHandling()~=owner then return end
    local at=flow.liveFrame()
    if not at then return end
    local run=flow.run
    local direct=0
    if mode~=923 and mode~=924 then
        if not run.chargeMarker then
            if at<spec.trigger then return end
            local track=h:get_field("_HunterMotionSupporter"):get_field("_BaseBasicMotionSeq")
            if track:get_field("_ActionTrg1")==true then
                run.chargeMarker=true
                feedbackLog("charge_marker",at)
            end
            return
        end
        direct=spec.direct
    end
    -- Retail owns button state, elapsed time and level changes. It has no
    -- separate IsHoldAddAttackCharge parameter. Do not simulate that flag.
    owner:updateCharge(direct)
    local lv=owner:get_ChargeLv()
    if lv~=run.lastCharge then
        feedbackLog("charge_update direct="..direct.." level="..lv,at)
        run.lastCharge=lv
    end
end
function flow.hookCharge(n,spec)
    local method=assert(sdk.find_type_definition("app.Wp10Action."..spec.action):get_method("doUpdate"))
    assert(method:get_name()=="doUpdate" and not method:is_static() and #method:get_param_types()==0)
    sdk.hook(method,function(args)
        if not ready or not enabled or not flow.capable or spec.chargeError or not flow.run or
           hostIndex~=spec.host or (mode~=n and mode~=923 and mode~=924) then return end
        local ok,err=pcall(flow.updateHoldCharge,args,spec)
        if not ok then
            spec.chargeError=true
            note("Charge update unavailable "..spec.action.." "..tostring(err))
        end
    end,function(ret)return ret end)
end
for n,spec in pairs(flow.holds) do
    local ok,err=pcall(flow.hookCharge,n,spec)
    if not ok then note("Charge hook unavailable "..spec.action.." "..tostring(err)) end
end
-- The retail hosts already call updateCharge. Match 2/68 and 2/61 on
-- that call without advancing charge twice or editing the shared action.
function flow.directCharge(args)
    if not ready or not enabled then return end
    local neutral=mode==910 and hostIndex==0
    if not neutral and not (mark.enabled and hostIndex==31 and (mode==931 or mode==971 or mode==972)) then return end
    if sdk.to_managed_object(args[2])~=owner or (sdk.to_int64(args[3])&0xffffffff)~=1 or
       h:get_WeaponHandling()~=owner or owner:get_Hunter()~=h then return end
    local ctrl=h:get_BaseActionController()
    local id=ctrl and ctrl:get_CurrentActionID()
    if not id or sdk.get_native_field(id,AT,"_Category")~=2 or sdk.get_native_field(id,AT,"_Index")~=hostIndex then return end
    local action=ctrl:get_CurrentAction()
    if not action or action:get_Chara()~=h or action:get_field("_EnableCharge")~=true then return end
    -- MotionConnect advances before the first charge callback of EX31.
    if (mode==971 or mode==972) and flow.readSource(layerRef) then flow.adoptMark(layerRef) end
    local at=flow.liveFrame()
    if not at then return end
    args[3]=sdk.to_ptr(2)
    if not flow.run.directCharge then
        flow.run.directCharge=true
        feedbackLog(neutral and "neutral_charge direct=2" or "mark_charge direct=2",at)
    end
end
do
    local ok,err=pcall(function()
        local fn=assert(sdk.find_type_definition("app.cHunterWp10Handling"):get_method("updateCharge(System.Int32)"))
        local p=fn:get_param_types()
        assert(not fn:is_static() and #p==1 and p[1]:get_full_name()=="System.Int32")
        sdk.hook(fn,flow.directCharge,function(ret)return ret end)
    end)
    if not ok then note("Direct charge hook unavailable "..tostring(err)) end
end
local function impactFields(info,attack)
    if not attack or not feedback.observe then return "" end
    local value=""
    local ok,kind=pcall(function()return attack:get_HitStopTypeFixed()end)
    if ok and type(kind)=="number" then value=value.." stopFixed="..tostring(kind&0xffffffff) end
    local victim=info:get_DamageData()
    if victim and victim:get_type_definition():get_full_name()=="app.cDamageParamEm" then
        local target=victim:get_field("UniqueIndex")
        if type(target)=="number" then value=value.." target="..tostring(target) end
        local a,b=attack:get_field("_IsSensor"),victim:get_field("IsSensorCollision")
        if a==false and b==false then
            -- Snapshot the target-side result now. Do not retain a pooled object or
            -- use a reported damage value to grant gauge or apply another hit.
            value=value.." contact=body"
            local result=victim:get_field("FinalDamage")
            local response=victim:get_field("HitResponse")
            if type(result)=="number" and result>=0 and result<math.huge then
                value=value..string.format(" final=%.9g",result)
            end
            if math.type(response)=="integer" then value=value.." response="..response end
        elseif a==true or b==true then value=value.." contact=sensor" end
    end
    return value
end
-- Same distance convention as IG-Runs19. The first raw delta belongs to the
-- previous sample. Measure movement, never author a world-space teleport.
function flow.travel(obj)
    local transform=obj:get_Transform()
    local pos,axis=transform:get_Position(),transform:get_AxisZ()
    local t=flow.run.travel
    if flow.run.launched and ((prior<5 and frame>=5) or (prior<25 and frame>=25)) then
        local cmd=h:get_HunterContext():get_CommandResult()
        local stick="neutral"
        if cmd:get_IsEnableInputWorldDir() then
            local dir=cmd:get_ActionInputWorldDir()
            stick=("%.3f,%.3f"):format(dir.x,dir.z)
        end
        note(("Air control run=%d F%.2f aim=%s stick=%s axis=%.3f,%.3f"):format(
            flow.run.id,frame,tostring(flow.aiming()),stick,axis.x,axis.z))
        note(("Travel run=%d ex=%d F%.2f offset=%.4f,%.4f,%.4f"):format(
            flow.run.id,mode-900,frame,pos.x-flow.run.startX,pos.y-flow.run.originY,pos.z-flow.run.startZ))
    end
    if not t then
        flow.run.travel={first=frame,n=1,x=pos.x,y=pos.y,z=pos.z,fx=axis.x,fz=axis.z,
            raw=0,world=0,flat=0,rise=0,peak=0,yaw=0}
        return
    end
    local raw=h:get_PrevRawMotionRootDelta()
    local dx,dy,dz=pos.x-t.x,pos.y-t.y,pos.z-t.z
    t.raw=t.raw+math.sqrt(raw.x^2+raw.y^2+raw.z^2)
    t.world=t.world+math.sqrt(dx^2+dy^2+dz^2)
    t.flat=t.flat+math.sqrt(dx^2+dz^2)
    t.rise=t.rise+dy;t.peak=math.max(t.rise,t.peak)
    t.yaw=t.yaw+math.deg(math.atan(t.fz*axis.x-t.fx*axis.z,t.fx*axis.x+t.fz*axis.z))
    t.x,t.y,t.z,t.fx,t.fz=pos.x,pos.y,pos.z,axis.x,axis.z
    t.n=t.n+1
end
local function reset()
    flow.passive=nil
    flow.airAim=nil
    flow.toggleReset()
    flow.spinFall,flow.landFrom,flow.landResult=nil,nil,nil
    if flow.run then
        local run=flow.run
        local t=run.travel
        if t and t.n>1 then
            note(string.format("Travel run=%d ex=%d F%.2f-%.2f samples=%d raw=%.5f world=%.5f flat=%.5f peak=%.4f yaw=%.2f",
                run.id,mode-900,t.first,run.last,t.n,t.raw,t.world,t.flat,t.peak,t.yaw))
        end
        note(string.format("Exit run=%d ex=%d part=%d F%.2f contacts=%d parry=%s lastSignal=%s",
            run.id,mode-900,run.part,run.last,run.contacts,
            run.parryWon and "SUCCESS" or flow.parryNames[run.lastParry] or "unobserved",
            flow.parryNames[run.lastParry] or "unobserved"))
    end
    flow.run=nil
    stopSpan("interrupted")
    feedback.slow,feedback.low=false,nil
    recall,shot=nil,nil
    mark.press,mark.tap=nil,nil
    prevIdx,prevClip,spinIntro,hostIndex=nil,nil,false,nil
    active=false
    mode,expect,queued,pressed=nil,nil,nil,nil
    seen,age,second,prior=false,0,false,0
end
local function leave()
    flow.endEvade(true)
    flow.baseController=nil
    flow.settingClip,flow.settingLevel=nil,nil
    flow.diveParry,flow.prevDiveParry=nil,nil
    flow.passiveArmor,flow.stickInput=nil,nil
    flow.aimCount,flow.inAim=0,false
    flow.insectPass=nil
    flow.flightPending,flow.insectFlight=nil,nil
    flow.resume=true
    flow.redWait=nil
    flow.dust,flow.clouds,flow.ignitions=nil,nil,nil
    flow.capable,flow.owner,flow.actor,flow.aim,flow.dodgeDown=false,nil,nil,false,nil
    flow.yAt,flow.bAt=nil,nil
    pierce.entered,pierce.clip,pierce.lastRequest=nil,nil,nil
    if h then
        if flow.area=="training" then gauge=600 end
        meterReset();clearGain()
    end
    reset();ready,h,locked,clearNext,layerRef=false,nil,false,false,nil
    boost,cool,buttons,lastNativeHold=0,-1,0,nil
    owner,armed,flow.area=nil,nil,nil
end
local function failure(err)
    note("Stopped: "..tostring(err));enabled=false;leave()
end
local function triple(w)
    if not w then return false end
    local ok,v=pcall(function()return w:get_IsTrippleUp()end)
    if ok and v~=nil then return v==true or v==1 end
    local t=w:get_field("TrippleUpTimer")
    if t and type(t)~="number" then t=t:get_field("_Value") end
    return (tonumber(t) or 0)>0
end
function flow.readExtracts()
    lights=triple(owner)
    red=lights
    if not red and owner then
        local ok,value=pcall(function()return owner:get_IsRed()end)
        red=ok and (value==true or value==1)
    end
end
-- 2/66 reserves red once on entry. Only the local handler's native extract
-- updates count, including skill scaling and pauses between motion clips.
do
    local seconds=20.0
    local setter
    local function value(timer) return timer:get_field("_Value") end
    local function set(timer,v) setter:call(timer,v,false) end
    local function reserve()
        local action=h:get_BaseActionController():get_CurrentActionID()
        if not action or sdk.get_native_field(action,AT,"_Category")~=2 or
            sdk.get_native_field(action,AT,"_Index")~=hostIndex or not flow.liveFrame() then return end
        flow.run.riseStart=nil
        if flow.redWait then return end
        local timers=owner:get_field("ExtractTimer")
        local r,w,o=timers:get_element(0),timers:get_element(1),timers:get_element(2)
        local t=owner:get_field("TrippleUpTimer")
        local rv,wv,ov,tv=value(r),value(w),value(o),value(t)
        if rv<=0 then return end
        local full=wv>0 and ov>0
        local wait={red=r,white=w,orange=o,clock=full and t or r,remaining=seconds}
        set(r,seconds)
        if full then
            local carry=math.max(seconds,tv)
            set(o,carry);set(w,carry);set(t,seconds)
            wait.carry=carry
        else
            if ov>0 and ov<seconds then set(o,seconds) end
            if wv>0 and wv<seconds then set(w,seconds) end
        end
        flow.redWait=wait
        note("Red reserve start EX"..(mode-900).." full="..tostring(full))
    end
    local function guard(fn,...)
        local ok,err=pcall(fn,...)
        if not ok then
            flow.redWait,flow.reserveRed=nil,nil
            flow.reserveError="Red reserve unavailable "..tostring(err)
            if ready then note(flow.reserveError) end
        end
    end
    local function receive(args)
        local wait=flow.redWait
        local color=sdk.to_int64(args[3]) & 0xffffffff
        if color==0 then
            -- Retail ignores all extracts while triple is active. Open only
            -- the red slot so the same native pickup refills all four timers.
            if wait.carry then set(wait.red,0.0) end
        elseif wait.carry or not ((color==1 and value(wait.orange)>0) or
                                   (color==2 and value(wait.white)>0)) then return end
        flow.redWait=nil
        note("Red reserve refresh color="..color)
    end
    local function before()
        local wait=flow.redWait
        local v=value(wait.clock)
        if v<=0 or value(wait.red)<=0 then
            flow.redWait=nil;note("Red reserve cleared externally");return
        end
        thread.get_hook_storage().igRedBefore=v
    end
    local function after(v)
        local wait=flow.redWait
        wait.remaining=wait.remaining-(v-value(wait.clock))
        if wait.remaining>0 then return end
        flow.redWait=nil
        -- Retail clears all colors on triple expiry. The source instead
        -- spends red and charges white and orange against the frozen time.
        if wait.carry then set(wait.red,0.0) end
        for _,timer in ipairs({wait.orange,wait.white}) do
            set(timer,math.max(0.0,(wait.carry or value(timer))-seconds))
        end
        note("Red reserve spent white="..value(wait.white).." orange="..value(wait.orange))
    end
    local function mine(args)
        local enter=flow.run and flow.run.riseStart and flow.reserveRed
        if not (flow.redWait or enter) or not ready or not enabled or sdk.to_managed_object(args[2])~=owner then return end
        -- A pickup or timer update can be the first confirmation after changeMotion.
        if enter then enter() end
        return flow.redWait
    end
    guard(function()
        assert(thread and thread.get_hook_storage,"extract timer hook storage")
        local td=sdk.find_type_definition("app.cHunterWp10Handling")
        local update=td:get_method("updateExtractTimer")
        local get=td:get_method("getExtract")
        setter=sdk.find_type_definition("app.cValueHolderF"):get_method("set")
        assert(not setter:is_static() and #setter:get_param_types()==2 and
            setter:get_param_types()[1]:get_full_name()=="System.Single" and
            setter:get_param_types()[2]:get_full_name()=="System.Boolean","extract setter")
        assert(not update:is_static() and #update:get_param_types()==1 and not get:is_static() and
            #get:get_param_types()==1,"extract methods")
        sdk.hook(get,function(args)
            if mine(args) then guard(receive,args) end
        end,function(ret)return ret end)
        sdk.hook(update,function(args)
            if mine(args) then guard(before) end
        end,function(ret)
            if flow.redWait then
                local v=thread.get_hook_storage().igRedBefore
                if v then guard(after,v) end
            end
            return ret
        end)
        function flow.reserveRed()
            guard(reserve)
        end
    end)
end
local function change(layer,n,r)
    local fade=flow.smooth and r[2] or 0
    return layer:call("changeMotion(System.UInt32, System.UInt32, System.Single, System.Single, via.motion.InterpolationMode, via.motion.InterpolationCurve)",
        20,n,r[1]+0.0,fade+0.0,r[3],r[4])~=false,fade
end
local function stop(layer,reason)
    -- Let the native action controller handle release and interruptions.
    reset();note(reason)
end
-- The borrowed action still has the previous move's start direction.
-- Snapshot world input once on entry to 2/66 and let retail rotate the actor.
function flow.startRiseTurn()
    local arg=h:get_HunterContext():get_ActionArg()
    if not arg:get_IsEnableInputWorldDir() then return end
    local dir=arg:get_ActionInputWorldDir()
    local action=h:get_BaseActionController():get_CurrentAction()
    assert(action:get_Chara()==h,"unexpected rise owner")
    action:startAngleYRotToTarget(dir,.4,0,8)
    note(string.format("Rise turn run=%d ex=%d x=%.4f z=%.4f",meter.id,mode-900,dir.x,dir.z))
end
-- 2/66 snapshots ChargeAttackLv once. Further charge updates belong to
-- the next action. Only its temporary hit parameter needs the extra rate.
function flow.riseLevel()
    if flow.evadeBonus and red then return 2 end
    local t=owner:get_ChargeTimer()
    if t>=1.2 then return 2 end
    if t>=.8 then return 1 end
    return owner:get_field("ChargeAttackLv")>0 and 2 or 1
end
local function play(layer,n,entryEdge)
    -- A requested native intro can occupy a frame between the two EX clips.
    -- A borrowed intro alone is not evidence that we branched from that clip.
    local source,at=mode,frame
    if entryEdge then source,at=entryEdge.src,entryEdge.f
    elseif expect then source,at=expect.srcMid,expect.srcFrame
    elseif spinIntro and n==920 then source,at=spinIntro.clip,spinIntro.frame
    elseif mode and mid~=mode then at=flow.run.last end
    local secondMark=n==931 and source~=971 and source~=972
    local newHost=expect~=nil or entryEdge~=nil
    -- Retail has already entered 254. Resolve the link against the actual
    -- source saved with the RT request, including its unrounded frame.
    local linked,connect
    local continuing=n==931 and (source==971 or source==972)
    if n==931 and not continuing then
        if not mode and not entryEdge and not expect then source=mid end
        local support=h:get_field("_HunterMotionSupporter")
        local link=support:findMotionConnectLinkElement(20*4096+931,20*4096+source,at+0.0)
        if link then
            local list=link:get_field("_LinkMotionList")
            if list:get_Count()>0 then
                n=list:get_Item(0):get_field("_MotionID")
                assert(n==971 or n==972,"Unexpected EX31 link")
                linked,connect=link,support:get__MotionConnectSupporter()
            end
        end
    end
    local r=flow.blend(n,source,at)
    if entryEdge and entryEdge.start then
        r={entryEdge.start,r[2],r[3],r[4]}
    end
    local wait,level,result
    if (mode==970 and n==923) or (mode==923 and n==924) then
        wait,level,result=flow.run.wait,flow.run.riseLevel,flow.run.riseResult
    elseif flow.riseRates and (n==970 or n==923) then
        local read,value=pcall(flow.riseLevel)
        if read then level=value
        else flow.riseRates=false;note("Rise charge unavailable "..tostring(value)) end
    end
    flow.settingClip,flow.settingLevel=n,level
    local ok,fade=true,r[2]
    if linked then
        connect:startLinkedMotion(20*4096+931,0,linked)
        note(("Native EX31 link source=%d F%.3f lead=%d"):format(source,at,n))
    elseif not continuing then
        ok,fade=change(layer,n,r)
    end
    flow.settingClip,flow.settingLevel=nil,nil
    if not ok then stop(layer,"Motion refused "..n);return end
    reset();mode=n;hostIndex=idx;meter.id=meter.id+1
    local hold=flow.holds[n]
    local part=hold and hold.host or (isPierce(n) and pierce.entryHook and 64 or 0)
    flow.run={id=meter.id,part=part,hitKeys={},gainKeys={},last=r[1],start=r[1],
        emptySpin=source==920 and hold and boost<=0,
        contacts=0,parry=0,triggered=false,parryFresh=false,wait=wait,riseLevel=level,riseResult=result}
    if flow.capable then
        local read,state=pcall(function()return owner:get_ParryState()end)
        if read and flow.parryNames[state] then
            flow.run.parry=state
            flow.run.parryFresh=state<2
        end
    end
    note("Start 20/"..n.." on "..cat.."/"..idx.." run="..meter.id.." seq="..meter.seq)
    if level and feedback.observe then feedbackLog("rise_level "..level,r[1]) end
    note(string.format("Entry run=%d start=%.2f fade=%d part=%d mode=%d curve=%d source=%s at=%.3f",
        meter.id,r[1],fade,flow.run.part,r[3],r[4],tostring(source),at))
    if secondMark then mark.turnSecond(source==908,newHost) end
    if n==970 or (n==923 and source~=970) then
        flow.run.riseStart=true
        local turned,err=pcall(flow.startRiseTurn)
        if not turned then note("Rise turn unavailable "..tostring(err)) end
    end
end
function flow.adoptMark(l)
    if (mode==971 or mode==972) and host() and bank==20 and mid==931 then
        -- Adopt the running target. Restarting it here would erase elapsed time.
        play(l,931)
    end
end
local function native(layer,c,i,nextClip)
    local entries=pierce.entries
    local a=ValueType.new(AT)
    sdk.set_native_field(a,AT,"_Category",c);sdk.set_native_field(a,AT,"_Index",i)
    local accepted=h:call("changeActionRequest(app.AppActionDef.LAYER, ace.ACTION_ID, System.Boolean)",0,a,false)
    if accepted==false then stop(layer,"Action refused "..c.."/"..i);return end
    local prev=mode
    reset();expect={c,i,nextClip,prev,srcCat=cat,srcIdx=idx,srcBank=bank,srcMid=mid,srcFrame=frame}
    expect.returning=c==1 and i==14 and not nextClip
    if nextClip=="pierce" then expect.entries=entries end
    expect.opening=openingTarget(nextClip)
    note("Requested "..c.."/"..i)
end
-- Retail 2/21 and 2/22 own charge, parry and insect handling. Wait for the
-- paired retail intro before swapping animation. If refused, leave the game alone.
function flow.holdEntry(l,n,charged)
    local hold=flow.holds[n]
    if not hold or not flow.nativeHolds or not flow.capable then return false end
    local kept=mode==920 or flow.keepsPierce()
    native(l,2,hold.host,n)
    if expect then expect.realHold=true;expect.opening=false;expect.charged=charged;expect.kept=kept end
    return true
end
-- The controller may accept the target one update before layer 0 changes.
-- Only the old clip can bridge that gap. A third action interrupts the request.
function flow.waitingForIntro()
    return age<=18 and bank==expect.srcBank and mid==expect.srcMid and
        ((cat==expect.srcCat and idx==expect.srcIdx) or (cat==expect[1] and idx==expect[2]))
end
function flow.awaitHold(l,n)
    local spec=flow.holds[n]
    if age>18 or holdChoice(expect.charged,expect.kept)~=n then
        reset();note("Hold eligibility changed | "..status);return
    end
    if cat==2 and idx==spec.host and bank==20 and mid==spec.intro and frame>=0 and frame<8 then
        play(l,n);return
    end
    if not flow.waitingForIntro() then
        reset();note("Hold request interrupted | "..status)
    end
end
-- The active phase changes without a new motion, run ID or collision instance.
function flow.advance()
    local run,spec=flow.run,flow.holds[mode]
    if not run then return end
    if spec and not run.triggered and frame>=spec.trigger then
        run.triggered=true
        note(string.format("Phase marker run=%d part=%d F%.2f",run.id,run.part,frame))
    end
    if spec and run.triggered and not second and frame>=spec.handoff then
        second=true;run.part=spec.next
        note(string.format("EX%d continuous | run=%d F%.2f part=%d",mode-900,run.id,frame,run.part))
    end
    if flow.capable then
        local ok,state=pcall(function()return owner:get_ParryState()end)
        if ok and flow.parryNames[state] and state~=run.parry then
            if state<2 then run.parryFresh=true end
            if run.parryFresh and state>=2 then
                run.lastParry=state
                if state==3 then run.parryWon=true end
            end
            note(string.format("Parry run=%d ex=%d F%.2f state=%s fresh=%d",run.id,mode-900,frame,
                flow.parryNames[state],run.parryFresh and 1 or 0))
            run.parry=state
        end
    end
    -- The hold's action-speed curve is separate from mcHitStop. Sample only
    -- after a fresh parry signal, including the recovery back to normal speed.
    if feedback.observe and (spec or mode==908) and run.lastParry and not feedback.parryRateError then
        local ok,rate=pcall(function()return h:get_ActionMotionSpeed()end)
        if not ok or type(rate)~="number" or not (rate>=0 and rate<math.huge) then
            feedbackWarn("parryRateError")
        elseif rate~=run.parrySpeed then
            run.parrySpeed=rate
            feedbackLog(string.format("parry_speed %.4f",rate))
        end
    end
    run.last=frame
end
-- Candidate edges. Opening frames are animation frames, not render updates.
-- Each input is checked against the current motion; no recorded combo sequence.
local edges={
 [908]={y={41,59,137,910},b={41,59,137,"spin"},pair={41,94,137,956}},
 [910]={boost={67,115,175,908},pair={46,93,175,956},b={67,115,175,"spin"},y={67,115,175,"second"}},
 [915]={boost={70,105,149,908},pair={70,102,149,956},y={70,105,149,"first"},b={70,105,149,"slash"}},
 [916]={boost={70,105,149,908},pair={70,102,149,956},y={70,105,149,"first"},b={70,105,149,"slash"}},
 [920]={boost={66,101,190,908},pair={66,111,190,956},b={66,98,190,"finish"},y={66,107,190,"first"}},
 [957]={boost={85,116,243,908},pair={80,112,243,"rise"},b={85,112,243,"slash"},y={85,116,243,"first"}},
 [930]={boost={35,56,101,908},pair={35,63,101,956},y={23,53,101,"second"},b={23,53,101,"slash"}},
 [931]={boost={50,70,116,908},pair={50,80,116,956},y={50,75,116,"third"},b={50,70,116,"markB"}},
 [932]={boost={46,67,119,908},pair={46,77,119,956},y={44,77,119,"second"},b={44,77,119,"slash"}},
 [933]={boost={46,67,118,908},pair={46,77,118,956},y={47,77,118,"second"},b={47,77,118,"slash"}},
 [934]={boost={46,67,118,908},pair={46,77,118,956},y={46,77,118,"second"},b={46,77,118,"slash"}},
 [956]={boost={112,144,271,908},pair={80,128,271,"rise"},b={112,135,271,"slash"},y={112,140,271,"first"}},
}
local ends={[962]=67,[908]=137,[910]=175,[915]=149,[916]=149,[920]=190,[956]=271,[957]=243,[930]=101,[931]=116,[932]=119,[933]=118,[934]=118,[924]=60,[970]=44}
-- cBatonSpinSlashSuperSecond has five pairs. Angles are relative to the hunter.
local spinAir={[941]=84,[944]=84,[947]=84,[950]=81,[953]=81}
-- Read the native HunterBasic sequence at the actual sample, including late entries.
-- Do not apply a second rotation on top of the animation's own aim track.
function flow.turnSample()
    local t=flow.run.travel
    local function crossed(f)return prior<f and frame>=f end
    if t.n~=1 and not (
        (mode==920 and (crossed(23) or crossed(51) or crossed(74) or crossed(87)
                        or crossed(116) or crossed(123) or crossed(148))) or
        (mode==923 and (crossed(19) or crossed(53))) or
        (mode==970 and crossed(19)) or
        (mode==924 and (crossed(30) or crossed(60))) or
        (launches[mode] and crossed(44)) or
        (spinAir[mode] and (crossed(13) or crossed(46)))) then return end
    local seq=h:get_field("_HunterMotionSupporter"):get_BaseBasicMotionSeq()
    local sample=string.format("Turn run=%d ex=%d F%.2f speed=%.4f rate=%.4f aimRate=%.4f adjust=%s aimTurn=%s rotator=%s yaw=%.2f",
        flow.run.id,mode-900,frame,seq:get_TurnSpeed(),seq:get_TurnRate(),seq:get_AimTurnRate(),
        tostring(seq:get_AdjustGroundDir()),tostring(h:isEnableAimTurn()),tostring(h:isAngleYRotatorActive()),t.yaw)
    if mode==920 then
        sample=sample..string.format(" actionSpeed=%.4f raw=%.5f world=%.5f",h:get_ActionMotionSpeed(),t.raw,t.world)
    end
    note(sample)
end
for airClip,last in pairs(spinAir) do
    ends[airClip]=last
end
local function flying(n) return n==924 or spinAir[n]~=nil end
-- Retail can go straight to aim walk (1/153) after a return to 1/14.
-- Wait for layer zero to leave the EX clip even when the controller leads.
function flow.confirmReturn()
    if bank~=20 or not idle() or mid<0 or mid>=900 or (idx==14 and mid~=0) then return end
    reset()
    note("Native confirmed "..cat.."/"..idx)
    return true
end
-- 2/62 does not rotate at entry. This in-place transition still has the
-- host's old StartActionInputWorldDir. Snapshot the current world input once.
mark.spinDir=assert(sdk.find_type_definition("ace.AceUtil"):get_method("calcDir4Rad_FBLR"))
local function spinInput()
    local arg=h:get_HunterContext():get_ActionArg()
    if not arg or not arg:get_IsEnableInputWorldDir() then return end
    local d=arg:get_ActionInputWorldDir()
    if d.x*d.x+d.z*d.z>0 then return d end
end
local function spinFinish(l,obj)
    local ok,axis=pcall(spinInput)
    if not ok then axis=nil end
    local n=940
    if axis then
        local yaw=mark.yaw:call(nil,obj:get_Transform():get_AxisZ(),axis)
        local dir=mark.spinDir:call(nil,yaw,math.rad(45),math.rad(135))
        n=assert(({[0]=943,[1]=946,[2]=949,[3]=952})[dir],"Invalid spin direction")
    end
    play(l,n)
    if mode==n then
        if axis then flow.run.axis={x=axis.x,z=axis.z} end
        note(string.format("Spin EX%d dir=%.3f,%.3f source=%s",n-900,axis and axis.x or 0,axis and axis.z or 0,
            not ok and "unavailable" or axis and "world" or "neutral"))
    end
end
-- A directional mark reuses a confirmed 2/31. The stick alone cannot request it.
local markByDirection={[0]=930,[1]=934,[2]=932,[3]=933}
mark.dir4=assert(sdk.find_type_definition("app.HunterUtil"):get_method("judgeDir4Attack"))
local markWindows={
    [14183]={0,15,30,first=true},
    [36183]={0,15,30,first=true},
    [46183]={0,15,30,first=true},
    [7264]={31,93,120,first=true},
    [15270]={35,58,75,first=true},
    [16270]={35,58,75,first=true},
    [17270]={35,58,75,first=true},
    [17271]={30,50,70,first=true},
    [17272]={30,50,63,first=true},
    [17273]={38,58,79,first=true},
    [23460]={110,140,156,first=true},
    [24461]={50,92,130,first=true},
    [962]={37,57,67,live="_BATON_MARKING"},
    [252]={30,60,93}, -- 20/252
    [1250]={32,50,75}, -- 2/1 @ 20/250
    [5263]={29,71,103}, -- 20/263
    [6262]={20,61,95}, -- 2/6 @ 20/262
    [19250]={32,50,75},
    [19261]={25,59,95}, -- 2/19 @ 20/261
    [19275]={45,65,80}, -- 20/275
    [19276]={44,64,93},
    [19278]={27,47,57,live="_BATON_MARKING"},
    [19277]={35,55,75}, -- 20/277
    [31254]={42,58,97}, -- 20/254
    [908]={41,99,137}, -- 520/8
    [930]={35,56,101}, -- 520/30
    [932]={46,67,119}, -- 520/32
    [933]={46,67,118}, -- 520/33
    [934]={46,67,118}, -- 520/34
    [956]={43,58,67}, -- 520/56
    [957]={22,58,67}, -- 520/57
}
local function markWindow()
    if cat~=2 or bank~=20 then return end
    if mode then
        if isHold(mode) and boost<=0 then return end -- P43 is boost-only.
        if mid==mode and seen then return markWindows[mode] end
        return
    end
    return markWindows[weaponWindowKey()]
end
-- A clean RT press and release must share one window. A later, separate
-- button is evaluated in action-tree order when its own window opens.
local function observeTrigger(raw,bits)
    if not mask.RT then return false end
    local down=(raw & mask.RT)~=0
    local held=mark.down
    mark.down=down
    if down~=held and held~=nil and mark.enabled and markWindow() then
        note("RT "..(down and "down" or "up").." | other="..bits.." | "..status)
    end
    if not mark.enabled or expect or ((down or held) and (pressed or queued or bits~=0)) or
       (raw & ((mask.A or 0)|(mask.X or 0)))~=0 then
        mark.press,mark.tap=nil,nil
        return down
    end
    if not down and not held then return false end
    local w=markWindow()
    local f=layerRef and layerRef:get_MotionID()==mid and layerRef:get_Frame()
    if not w or not f or not flow.windowOpen(w,f) then mark.press=nil;return down end
    -- P43 keeps a confirmed pre-input until the window opens.
    local pending=mark.tap
    if down and not held and pending and pending.w==w and pending.src==mid and
       pending.c==idx and f>=pending.f then
        locked=(locked or 0)|mask.RT
        return true
    end
    local sub=h:get_SubActionController():get_CurrentActionID()
    if sdk.get_native_field(sub,AT,"_Category")==2 then
        local i=sdk.get_native_field(sub,AT,"_Index")
        if i==0 or i==1 then mark.press=nil;return down end
    end
    if down and not held then
        mark.tap=nil
        mark.press={w=w,c=idx,f=f}
    elseif not down and held then
        local a=mark.press;mark.press=nil
        if a and a.elapsed and a.w==w and a.c==idx and f>=a.f then
            -- DeltaTime is in 60 Hz units. Include the interval up to release.
            local dt=(a.elapsed+flow.actor:get_Transform():get_DeltaTime())/60
            if dt>0 and dt<=0.2 then
                mark.tap={w=w,c=idx,src=mid,f=f}
                note(string.format("Mark RT release F%.2f held %.3f | %s",f,dt,status))
            end
        end
    end
    return down
end
local function markingTick(l)
    local start=bank==20 and cat==2 and idx==31 and (mid==254 or mid==312) and frame>=0 and frame<8
    local fresh=start and not mark.entered
    mark.entered=start
    local press=mark.press
    if press then
        press.elapsed=press.elapsed and press.elapsed+flow.actor:get_Transform():get_DeltaTime() or 0
    end
    -- P43 precedes P49 on boosted holds and P11 on selected trees. P36 stays below both.
    local other=pressed or queued
    local second=mark.tap and not mark.tap.w.first
    local beforePair=mode==908 or isHold(mode) or not mode and (idx==1 or idx==6 or idx==19 or idx==20)
    if not mark.enabled or (other and not (second and
       (other.key=="y" or other.key=="b" or other.key=="pair" and beforePair))) then
        mark.tap=nil;return
    end
    if expect and not (fresh and expect[2]==31 and not expect[3]) then return end
    local a=mark.tap
    if a then
        if not a.w.first and fresh and mid==254 then
            -- The native action can cross the opening frame between HID and tick.
            if a.f<a.w[2] and l:get_PrevMotionBankID()==20 and l:get_PrevMotionID()==a.src then
                a.f=l:get_PrevFrame()
            end
            if a.f>=a.w[2] and a.f<a.w[3] then
                mark.tap=nil;play(l,931,a);return true
            end
        end
        if a.w~=markWindow() or a.c~=idx or frame<a.f-2 or frame>=a.w[3] then
            mark.tap=nil
        elseif frame>=a.w[2] and flow.windowOpen(a.w,frame) then
            mark.tap=nil
            if a.w.first then native(l,2,31)
            elseif idx==31 then play(l,931) else native(l,2,31,931) end
            return true
        end
    end
    -- A native P36 transition out of an EX still uses the current stick.
    if not fresh then return end
    if mode and not (seen and mid==254 and (mode==910 or mode==915 or mode==916 or
        mode==920 or mode==931 or isHold(mode))) then return end
    -- 312 is the native side-slash bridge. Neutral reaches 254 at F20.
    if mid==312 then
        local prev=l:get_PrevMotionID()
        if l:get_PrevMotionBankID()~=20 or (prev~=256 and prev~=257) then return end
    end
    local ctx=h:get_HunterContext()
    local cmd=ctx:get_CommandResult()
    if not cmd:get_IsEnableInputWorldDir() then return end
    local dir=mark.dir4:call(nil,h,ctx:get_IsAim(),cmd:get_ActionInputWorldDir(),
        h:get_SightController():get_CameraLookAtDir(),45.0,135.0)
    local n=markByDirection[dir]
    if n then
        note("Mark direction EX"..(n-900).." | "..status)
        play(l,n);return true
    end
end
-- Retail 2/54 consumes the marker and checks stamina before the local handoff.
-- The EX selector reads IsArmConst. Do not issue a beta insect action ID.
local function insectForPierce()
    if not owner then return nil,"owner" end
    local bug=owner:get_Insect()
    if not bug or bug:get_IsReserve()~=false then return nil,"reserve" end
    local arm=bug:get_IsArmConst()
    if type(arm)~="boolean" then return nil,"arm" end
    local ctrl=bug:get_ActionController()
    local id=ctrl and ctrl:get_CurrentActionID()
    if not id or sdk.get_native_field(id,AT,"_Category")~=0 then return nil,"controller" end
    local code=sdk.get_native_field(id,AT,"_Index")
    if type(code)~="number" or code==3 or (not arm and code~=7 and code~=10) then return nil,"busy" end
    local holder=bug:get_field("Stamina")
    local value=holder and holder:get_field("_Value")
    if type(value)~="number" or not (value>6 and value<100000) then return nil,"stamina" end
    return arm and 915 or 916,string.format("arm=%s insect=%d stamina=%.2f",tostring(arm),code,value)
end
local function pierceChoice()
    local ok,n,msg=pcall(insectForPierce)
    if ok then return n,msg end
    return nil,"unavailable"
end
-- P25 after a grounded attack, or P50 from the boost opener.
-- Retail must already have chosen its own 2/54. No second request.
pierce.nativeSources={
    [908]=true,[910]=true,[920]=true,[930]=true,[931]=true,
    [932]=true,[933]=true,[934]=true,[956]=true,[957]=true,
}
local function pierceEntry(l)
    local entered=bank==20 and cat==2 and idx==54
    local requested=expect and expect[3]=="pierce"
    -- A second 2/54 can reuse the same controller action. Wait for a new
    -- retail intro, never treat the still-playing source EX as confirmation.
    local fresh=entered and not pierce.entered
    local priorClip=pierce.clip
    pierce.entered,pierce.clip=entered,mid
    if requested then
        fresh=entered and mid~=expect.srcMid and (expect.direct or expect.srcIdx~=54 or expect.entries~=pierce.entries)
    end
    if not fresh or not pierce.enabled then return false end
    if not requested and (boost<=0 or expect or (mode and not pierce.nativeSources[mode])) then return false end
    -- Retail can change the controller before layer zero. Wait for its intro
    -- without sending another 2/54 or deciding which insect clip to use yet.
    if not requested and (mid==priorClip or mid==mode) then
        reset()
        expect={2,54,"pierce",direct=true,srcCat=cat,srcIdx=idx,srcBank=bank,srcMid=mid,srcFrame=frame}
        return true
    end
    if requested and expect.direct and boost<=0 then reset();return true end
    local n,why=pierceChoice()
    if not n or frame<0 or frame>=8 or mid~=243 then
        if requested or mode then reset() end
        note("Pierce native retained "..(not n and why or mid~=243 and "clip" or "late").." | "..status)
        return true
    end
    note("Pierce source "..(requested and not expect.direct and ("EX"..((expect[4] or 908)-900)) or "retail").." "..why.." | "..status)
    play(l,n)
    return true
end
function flow.order()
    if hostIndex==54 and not pierce.entryHook then return end
    if mode==908 and active then return {21,47,137,"pierce"} end
    if isPierce(mode) and (boost>0 or flow.keepsPierce()) then return {39,110,149,"pierce"} end
    local hold=flow.holds[mode]
    if hold and flow.run and flow.run.part==hold.next and boost>0 then return hold.order end
end
-- P20/P21 use normal WALK on execution, including a Y accepted this update.
function flow.walking(beforeClear)
    if beforeClear~=nil then return beforeClear end
    return h:get_HunterContext():get_CommandResult():checkNormalCommand(0)
end
local function route(key)
    if not ready or not enabled or expect or armed==false then return end
    if key=="boost" and (gauge<cost or cool>=0) then return end
    if sheathed() and key~="boost" then return end
    if mode then
        if not seen then return end
        if key=="boost" and not host() then return end
        if key=="groundCharge" then
            -- P49 uses the additional charge after the first half, not
            -- the two distinct BATON_J_HOLD_ATTACK windows for Y+B.
            if isHold(mode) then
                if not red or frame<flow.holds[mode].trigger or frame>=ends[mode] then return end
                return {flow.holds[mode].trigger,mode==956 and 139 or 112,ends[mode],"rise"}
            end
            local open=flow.chargeOpen[mode]
            local target=holdChoice(true)
            if open and target and frame>=0 and frame<ends[mode] and flow.nativeHolds and flow.capable then
                if mode==962 then
                    if frame>=open and frame<57 then return {open,open,57,target} end
                    return
                end
                return {0,open,ends[mode],target}
            end
            return
        end
        if isHold(mode) then
            if key=="pair" and not red then return end
            local pre=mode==956 and 43 or 22
            if frame>=pre and frame<67 then
                if key=="pair" then return {pre,mode==956 and 59 or 60,67,"rise"} end
                if key=="y" then return {pre,59,67,"first"} end
                if key=="b" then return {pre,60,67,boost>0 and "spin" or "slash"} end
            end
        end
        if mode==956 and key=="b" and frame>=112 and frame<271 and lights and flow.aiming() then
            return {112,134,271,"upper"}
        end
        local edge=edges[mode] and edges[mode][key]
        if not edge or not flow.windowOpen(edge,frame) then return end
        if edge[4]==956 then return chooseHold(edge) end
        return edge
    end
    if flow.landFrom then
        local rise=flow.landFrom==924
        if key=="landCharge" and not rise and flow.nativeHolds and flow.capable then
            local target=holdChoice(true)
            if target then return {0,13,30,target} end
            return
        end
        if key=="y" then return {0,12,30,rise and "third" or "second"} end
        if key=="b" then
            if rise and lights and flow.aiming() then return {0,15,30,"upper"} end
            return {0,15,30,rise and "landSpin" or "side"}
        end
        if rise and key=="pair" then return end
    end
    -- Retail neutral and air-landing marks select the first Y attack.
    -- Beta P21 selects the second. P13 also checks back before P15.
    if mark.enabled and cat==2 and bank==20 and weaponWindowKey()==31254 and
       frame>=49 and frame<97 and (key=="y" or key=="b") then
        return {49,70,97,key=="y" and "second" or "slash"}
    end
    if key=="boost" then
        if sheathed() then return {0,0,99999,"sheathed"} end
        if idle() then return {0,0,99999,908} end
        if drawing() and bank==20 then
            if mid==0 then return {0,1,99999,908} end
            -- The retail capture includes a fresh press after _Move opens
            -- (F65.6 in 20/1). Keep the draw tail until its 66-frame end.
            if frame>=15 and frame<66 then return {15,56,66,908} end
            return
        end
        local a=boostWindow()
        if a and flow.windowOpen(a,frame) then return a end
    elseif key=="b" and lights and cat==2 and idx==11 and mid==260 and frame>=70 and frame<155 then
        -- P44 accepts a single B with triple up, regardless of the boost timer.
        return {70,80,155,"nativeFinish"}
    elseif key=="landCharge" and red and cat==2 and bank==20 and frame>=0 then
        -- Both P49 releases use CHARGE, distinct from the earlier Y+B window.
        if idx==51 and mid==352 and frame<161 then return {0,90,161,"landRise"} end
        if idx==52 and mid==358 and frame<172 then return {0,108,172,"landRise"} end
    elseif key=="pair" and red and cat==2 and idx==51 and mid==352 and frame>=49 and frame<161 then
        return {49,84,161,"landRise"}
    elseif key=="pair" and red and cat==2 and idx==52 and mid==358 and frame>=61 and frame<172 then
        return {61,95,172,"landRise"}
    elseif key=="pair" and red and cat==2 and idx==21 and mid==268 then
        if frame>=29 and frame<73 then return {29,66,73,"rise"} end
        if frame>=85 and frame<260 then return {85,118,260,"rise"} end
    elseif key=="pair" and red and cat==2 and idx==22 and mid==267 then
        if frame>=42 and frame<83 then return {42,76,83,"rise"} end
        if frame>=95 and frame<286 then return {95,150,286,"rise"} end
    elseif key=="pair" and holdChoice() then
        if idle() then return {0,0,99999,holdChoice()} end
        local src=pairSource()
        if src then
            for _,a in ipairs(src) do
                if flow.windowOpen(a,frame) then return chooseHold(a) end
            end
        end
    end
end
local function read(dev,k)
    local ok,v=pcall(dev.call,dev,"get_"..k)
    if not ok or v==nil then v=sdk.call_native_func(dev,DT,"get_"..k) end
    return assert(math.tointeger(v))
end
function flow.readSource(layer)
    local ctrl=h:get_BaseActionController()
    flow.baseController=ctrl
    local a=ctrl and ctrl:get_CurrentActionID()
    if not a then return end
    cat,idx=sdk.get_native_field(a,AT,"_Category"),sdk.get_native_field(a,AT,"_Index")
    bank,mid,frame=layer:get_MotionBankID(),layer:get_MotionID(),layer:get_Frame()
    return true
end
function flow.status()
    return string.format("%d/%d  %d/%d  F%.1f  Triple %s  Boost %.1f  Red %s",cat,idx,bank,mid,frame,lights and "ON" or "OFF",math.max(0,boost),red and "ON" or "OFF")
end
-- X618c90_common and X617c40_common share the two sheathe windows.
-- X75c960_common watches wpSub/22 during slinger fire and requests aim idle.
do
    local pending,run,disabled
    local held,keep=false,0
    local groups={[900]=0x1e73a5c2c6d3e,[901]=0x1ec4bab1e43fd,
                  [904]=0x1e5f377b85481,[905]=0x1eefad50898f6}
    local function window()
        if cat~=1 or bank~=20 or frame<0 then return false end
        if idx==157 then return mid==700 and (frame<10 or frame>=75) end
        return frame<15 and ((idx==10 and mid==2) or (idx==11 and mid==3))
    end
    function flow.stickGuide()
        if disabled or not mask.L3 or not mask.R3 or flow.boosting() then return false end
        return flow.passiveWindow()~=nil or (not run and not pending and not expect and not mode
            and gauge>=cost and cool<0 and window())
    end
    function flow.toggleCapture(downMask,raw,command)
        if pending and pending.src==157 and (raw & (mask.L3|mask.R3))~=(mask.L3|mask.R3) then pending=nil end
        if command then return end
        local pair=mask.Y|mask.B
        held=(raw & pair)==pair
        if not held then keep=0
        elseif flow.resume or buttons==-1 then keep=1 end
        if disabled or run or pending or expect or mode or pressed or queued or locked or
           flow.resume or buttons==-1 or not mask.L3 or not mask.R3 then return end
        local full=pair|mask.RB
        local failed=raw==full and gauge<cost
        local sticks=mask.L3|mask.R3
        if not failed and ((raw & sticks)~=sticks or gauge<cost or cool>=0) then return end
        if not flow.readSource(layerRef) or not window() then return end
        if idx==157 then
            -- 6311 checks both held sticks. Allow sustained aim but leave
            -- competing shot, attack and dodge commands to the earlier nodes.
            if failed or (raw~=sticks and (not mask.LT or raw~=(sticks|mask.LT))) then return end
        elseif not failed and (raw~=sticks or (downMask & sticks)~=sticks) then return end
        pending={src=idx,clip=failed and 904 or 900}
    end

    local function owns(s,index,clip)
        local layer=s:getSubMotionLayer(index)
        if not layer:get_TreeEmpty() and layer:get_MotionBankID()==20 and layer:get_MotionID()==clip then
            return layer
        end
    end
    local function spend(reason)
        run.spent=true
        flow.startBoost()
        gauge=math.max(0,gauge-cost)
        note("Boost sub committed "..reason.." gauge="..math.floor(gauge))
    end
    function flow.toggleReset(interrupted)
        local r=run
        if interrupted and r and r.confirmed and r.clip==900 and not r.spent then spend("exit") end
        pending,run=nil,nil
        if not r then return end
        local mgr=sdk.get_managed_singleton("app.PlayerManager")
        local player=mgr and mgr:getMasterPlayer()
        if not player or player:get_Character()~=h then return end
        local s=h:get_field("_HunterMotionSupporter")
        if owns(s,0,r.clip+1) then s:subMotionToEmpty(0) end
        if owns(s,1,r.clip) then s:subMotionToEmpty(1) end
    end

    -- Match the seven-argument submotion constructor's fields explicitly.
    -- The retail .ctor thunk expects a boxed value. Pass an unboxed detail
    -- to the motion supporter and construct only its reference-type rates.
    local function detail(i,clip)
        local td=sdk.find_type_definition("app.HUNTER_MOTION_SUB_SET_DETAIL")
        local data=ValueType.new(td)
        local function set(key,v)
            sdk.set_native_field(data,td,"<"..key..">k__BackingField",v)
        end
        local rate=assert(sdk.create_instance("app.HUNTER_MOVING_BLEND_RATE"))
        rate:call(".ctor(System.Single)",i==0 and 1.0 or 0.0)
        set("SubLayerIndex",i)
        set("MotionGroupSetID",groups[clip])
        set("BlendRate",1.0)
        set("BlendRateMoveSpeed",i==0 and 1.0 or 2.0)
        set("MovingBlendRate",rate)
        set("ObserveActionChange",true)
        set("BlendZeroStartWhenMotionEmpty",true)
        set("Dir",-1)
        set("UseForcedStartBlendRate",i==0)
        set("OverwriteForcedStartBlendRate",1.0)
        local mt=sdk.find_type_definition("ace.MOTION_SET_DETAIL")
        local ft=mt:get_field("StartFrame"):get_type()
        local nt=td:get_field("<MotSetDetail>k__BackingField"):get_type()
        local motion,start,opt=ValueType.new(mt),ValueType.new(ft),ValueType.new(nt)
        sdk.set_native_field(start,ft,"_HasValue",true)
        sdk.set_native_field(start,ft,"_Value",0.0)
        sdk.set_native_field(motion,mt,"StartFrame",start)
        sdk.set_native_field(opt,nt,"_HasValue",true)
        sdk.set_native_field(opt,nt,"_Value",motion)
        set("MotSetDetail",opt)
        return data
    end
    local function free(s,r)
        if r.src==157 then
            -- The two upper trees are 3 and 8. getSubMotionLayer selects
            -- only one family, so its two indices cannot test this gate.
            local motion=flow.actor:getComponent(MT)
            if not motion:getLayer(3):get_TreeEmpty() or not motion:getLayer(8):get_TreeEmpty() then return false end
        end
        return s:getSubMotionLayer(0):get_TreeEmpty() and s:getSubMotionLayer(1):get_TreeEmpty()
    end
    local function start(s,r)
        run=r
        s:startLinkedMotion_HunterSubActionCore(r.upper,nil,false)
        s:startLinkedMotion_HunterSubActionCore(r.full,nil,false)
    end
    local function update(l)
        local s=h:get_field("_HunterMotionSupporter")
        if run then
            local upper,full=owns(s,0,run.clip+1),owns(s,1,run.clip)
            local host=run.slingHost and idx==run.slingHost or not run.slingHost and (idx==14 or idx==15)
            local interrupted=not full or not upper or bank~=20 or cat~=1 or not host or mode or expect
            if not run.confirmed then
                if interrupted then
                    flow.toggleReset();note("Boost sub not confirmed");return
                end
                run.confirmed=true
                if run.clip==900 then
                    cool=1.25
                    if idx==14 and mid==0 then
                        run.base=boost>0 and 902 or 900
                        if not change(l,run.base,{0,10,1,0}) then
                            run.base=nil;note("Boost base refused")
                        end
                    end
                end
                note("Boost sub observed "..run.clip.." base="..tostring(run.base))
            end
            if run.clip==900 and not run.spent then
                if full and full:get_Frame()>=25 then spend("F25")
                elseif interrupted or s:isMotionEnd_HunterSub(0) then spend("exit") end
            end
            if interrupted or s:isMotionEnd_HunterSub(0) then
                local back=not interrupted and run.base and idx==14 and mid==run.base
                flow.toggleReset()
                if back then native(l,1,14);return true end
            end
            return
        end
        if expect and expect.toggle then
            local r=expect.toggle
            if cat~=1 or idx~=expect[2] or bank~=20 or (idx==14 and mid~=0) or (idx==15 and mid==r.srcMid)
                or (idx==152 and mid~=430 and mid~=444 and mid~=445) then
                age=age+1
                if not flow.waitingForIntro() then reset();note("Boost host interrupted") end
                return true
            end
            expect=nil
            if not free(s,r) then note("Boost sub occupied");return true end
            start(s,r)
            return true
        end
        local r=pending
        pending=nil
        if not window() or idx~=r.src or mode or expect or pressed or queued or not free(s,r) then return end
        if r.src==157 and s:isMotionEnd(0) then return end
        if r.clip==900 then
            if gauge<cost or cool>=0 then return end
            for _,flag in ipairs({86,87,100,95,168}) do
                if h:checkHunterContinueFlag(flag) then return end
            end
        elseif gauge>=cost or keep>=1 then return end
        if r.src==157 then
            local blockBase=h:checkHunterContinueFlag(187)
            if h:checkHunterContinueFlag(188) then
                if blockBase then return end
                native(l,1,152)
                return true
            end
            r.slingHost=blockBase and 157 or 152
        end
        r.srcMid=mid
        r.upper,r.full=detail(0,r.clip+1),detail(1,r.clip)
        if r.slingHost==157 then start(s,r);return true end
        local move=r.clip==904 and h:get_HunterContext():get_CommandResult():checkNormalCommand(1)
        native(l,1,r.slingHost or (move and 15 or 14))
        if expect then expect.toggle=r;expect.returning=false end
        return true
    end
    function flow.toggleTick(l,dt)
        if held and keep<1 then keep=string.unpack("f",string.pack("f",keep+dt)) end
        if not run and not pending and not (expect and expect.toggle) then return end
        local ok,consumed=pcall(update,l)
        if ok then return consumed end
        disabled=true
        if expect and expect.toggle then expect=nil end
        flow.toggleReset()
        note("Boost sub unavailable "..tostring(consumed))
    end
end

local function single(x)return (string.unpack("f",string.pack("f",x)))end
-- The original action component is attached only to 2/11, 2/21 and 2/22.
-- Timing is carried by the clip. The landing spin 2/49 also has the key,
-- but its action never evaluates the passive command.
do
    local targets={
        [260]={host=11,open=1,stop=51,phase=37,clip=920},
        [268]={host=21,open=0,stop=29,phase=28,clip=957},
        [267]={host=22,open=0,stop=29,phase=28,clip=956},
    }
    local sticks=mask.L3 and mask.R3 and (mask.L3|mask.R3)
    local held=0
    function flow.passiveWindow()
        local target=targets[mid]
        if target and cat==2 and bank==20 and idx==target.host and frame>=target.open and frame<target.stop and
           not flow.passive and not mode and not expect and boost<=0 and gauge>=cost then return target end
    end
    function flow.passiveInput(downMask,raw,command,new,all)
        local pair=false
        if sticks and not command then
            local down=raw & sticks
            local edge=down & ~held
            if edge~=0 and (raw & all)~=all then
                edge=edge & downMask
                if edge~=0 then
                    -- The second button can join a still-reserved first press.
                    -- The later worker determines when both triggers have fired.
                    local old=flow.stickInput
                    pair=edge==sticks or old and (old.edge|edge)==sticks
                    flow.stickInput={edge=edge,pair=pair,left=single(.3)}
                end
            end
            held=down
        end
        -- 137 (the active chord) takes precedence over 139 and 136.
        local rb=(new & mask.RB)~=0
        if not (rb or pair) or (raw & all)==all or mode or not flow.readSource(layerRef) then return end
        local target=flow.passiveWindow()
        if not target then return end
        if rb then flow.passive={src=mid,f=frame,target=target} end
        locked=(locked or 0)|(rb and mask.RB or sticks)
        return true
    end
end

local function capture(downMask,raw,command)
    flow.toggleCapture(downMask,raw,command)
    local pair=mask.Y|mask.B
    local all=pair|mask.RB
    local bits=raw & all
    -- updateCommand may see the pad already masked by UpdateHID. Only a
    -- fresh face or bumper edge should revisit the buffered route.
    if command and locked and (bits & ~buttons)==0 then return end
    local visible=bits & ~(locked or 0)
    local releaseB=visible==0 and (buttons & ~(locked or 0))==mask.B
    local new=bits & ~buttons
    -- SIDE_2 and Z are dedicated commands even when one mouse button is held.
    if flow.pcFrame and downMask & pair==pair then new=downMask & all end
    -- A held button can span a hit reaction, menu or device disconnect.
    -- Only the native down edges are meaningful on the first sample back.
    if flow.resume or buttons==-1 then
        new=bits & downMask
        flow.resume=nil
    end
    -- An extract can change between on_frame and the next controller edge.
    if new~=0 or releaseB then flow.readExtracts() end
    local now=os.clock()
    flow.aim=mask.LT and (raw & mask.LT)~=0
    local wasDown=flow.dodgeDown
    flow.dodgeDown=mask.A and (raw & mask.A)~=0
    local dodgePressed=wasDown==false and flow.dodgeDown
    local dodgeGround=false
    if dodgePressed and flow.preDodge[mode] then
        local f=flow.liveFrame()
        dodgeGround=f and f<ends[mode] and (f>=flow.preDodge[mode] or (isHold(mode) and f<15))
    end
    if (new & mask.Y)~=0 then flow.yAt=now end
    if (new & mask.B)~=0 then flow.bAt=now end
    local changed=bits~=buttons
    buttons=bits
    if locked then locked=locked & raw;if locked==0 then locked=false end end
    if flow.passiveInput(downMask,raw,command,new,all) then return end
    -- A native dodge or walk can begin between on_frame and UpdateHID.
    -- Resolve the first chord on the current action before masking the pad.
    local rtChanged=mask.RT and mark.down~=((raw & mask.RT)~=0)
    if (flying(mode) or flow.spinFall or flow.landFrom or expect and expect.landFrom) and
       (new~=0 or releaseB or dodgePressed) then
        if not flow.readSource(layerRef) then return end
        flow.syncLand()
        status=flow.status()
        if flying(mode) then flow.observeLift(flow.actor) end
    elseif (not mode or flow.leadHosts[mode]) and (new~=0 or releaseB or dodgePressed or rtChanged or (expect and expect.returning)) then
        if not flow.readSource(layerRef) then return end
        if expect and expect.returning then flow.confirmReturn() end
        if bank~=20 and not sheathed() then return end
        status=flow.status()
        -- MotionConnect may already be in the destination before the next render.
        if flow.leadHosts[mode] then flow.observeLink() end
    end
    if changed and bits~=0 then note((flow.pcFrame and "Keyboard " or "Pad ")..bits.." "..filter.." | "..status) end
    if dodgePressed then
        if not mode and cat==2 and bank==20 then
            dodgeGround=(idx==51 and mid==352 and frame>=70 and frame<161) or
                        (idx==52 and mid==358 and frame>=95 and frame<172)
        end
        if flow.landFrom then flow.cancelLandingB() end
        -- DODGE and ATTACK_SP_02 (RT+A) both clear the stored charge.
        local s=flow.spinFall or flow.run
        if s and s.attack and s.attack.key=="charge" then s.attack=nil end
    end
    if observeTrigger(raw,bits) then
        -- P50 pack 130: RT held with a new Y edge during the EX8 order window.
        -- All other RT combinations, including RT+B and RT+Y+B, stay native.
        local other=new~=0 or (raw & ((mask.A or 0)|(mask.X or 0)))~=0
        if locked and (locked & mask.RT)~=0 and other then locked=false end
        if queued and queued.key~="boost" and (queued.key~="pierce" or other) then queued=nil end
        local order=flow.order()
        if order and pierce.enabled and not locked and not pressed and not queued and not expect and
           bits==mask.Y and new==mask.Y and (raw & ((mask.A or 0)|(mask.X or 0)))==0 and
           seen and host() and mid==mode and layerRef and layerRef:get_MotionID()==mode then
            local f=layerRef:get_Frame()
            if f>=order[1] and f<order[3] then
                local selected,why=pierceChoice()
                if selected then
                    pressed={key="pierce",rule=order,src=mode,c=cat,i=idx,at=f}
                    locked=mask.Y|mask.RT;clearNext=true
                    note("Pierce buffered F"..tostring(f).." "..why)
                else note("Pierce input left native "..why) end
            end
        end
        return
    end
    -- Local upper bound on stale face-button edges. RB itself may remain held.
    local fresh=flow.yAt and flow.bAt and now-flow.yAt<=0.20 and now-flow.bAt<=0.20
    -- An earlier action may still own a held button. Keep fresh chords first,
    -- then judge a new single against the buttons still visible to the game.
    local key
    if bits==all and new~=0 and fresh then key="boost"
    elseif bits==pair and new~=0 and fresh then key="pair"
    elseif visible==mask.Y and new==mask.Y then key="y"
    elseif visible==mask.B and new==mask.B then key="b"
    elseif releaseB and not mode and cat==2 and (idx==51 or idx==52) and not dodgeGround and
           h:checkWeaponContinueFlag(92) and owner:get_ChargeTimer()>=.8 then key="landCharge"
    elseif releaseB and flow.landFrom and not dodgePressed and
           h:checkWeaponContinueFlag(92) and owner:get_ChargeTimer()>=1.2 then key="landCharge"
    elseif releaseB and not dodgeGround and (flow.chargeOpen[mode] or isHold(mode))
       and h:checkWeaponContinueFlag(92) then
        local time=owner:get_ChargeTimer()
        if feedback.observe then feedbackLog(string.format("ground_b_up timer=%.4f",time),layerRef:get_Frame()) end
        if time>=(flow.chargeOpen[mode] and 1.2 or .8) then key="groundCharge" end
    end
    if (key or dodgePressed or releaseB) and flow.airInput(key,dodgePressed,releaseB,new,raw,bits) then return end
    if key and mode then
        if layerRef:get_MotionID()~=mid then return end
        frame=layerRef:get_Frame()
    end
    if queued and key and (queued.tap or queued.markB or queued.key=="pierce") and
       not (queued.released and key==queued.key) then queued=nil end
    if flow.landFrom==924 and key=="pair" then
        if pressed and pressed.key~="boost" then pressed=nil end
        if queued and queued.key~="boost" then queued=nil end
    end
    local e=key and route(key)
    if queued and (queued.charge or queued.waitB) then
        local repeatTap=queued.waitB and queued.released and key==queued.key
        if ((new & mask.B)~=0 and not repeatTap) or dodgeGround then queued=nil end
    end
    if expect and expect.opening and new~=0 and bits~=all then
        note("Opening cancelled by fresh input");reset();return
    end
    if key=="boost" and not e then note("Not accepted | gauge "..math.floor(gauge).." | "..status) end
    -- A successful pre-cancel keeps its opening frame. Repeated edges and
    -- valid lower-priority branches must not also reach the retail host.
    if queued and e then
        local q=queued
        if q.c~=cat or q.i~=idx or q.src~=(mode or mid) or frame+3<q.at or
           frame>=q.rule[3] or not route(q.key) then
            queued=nil
        else
            local keep=key==q.key or q.key=="boost" or (q.key=="pair" and key~="boost")
            if key=="y" and isHold(mode) and q.key=="groundCharge" then
                keep=h:checkWeaponContinueFlag(92)
            end
            if keep then
                locked=(locked or 0)|bits;clearNext=true
                return
            end
        end
    end
    -- A valid chord can finish between the two polls, before on_frame
    -- promotes the first button to the queue.
    if e and (not pressed or key=="boost" or key=="pair" and (pressed.key=="y" or pressed.key=="b")) then
        -- ONCE waits for release while charge is enabled.
        -- P18 is a separate AIM + ATTACK_01 trigger.
        local waitB=mode and key=="b" and e[4]~="upper" and h:checkWeaponContinueFlag(92)
        -- Let the second face button promote an uncommitted single to a chord.
        if not waitB and (key=="y" or key=="b") and (flow.landFrom or
           (not mode and (e[4]=="second" or e[4]=="slash")) or mode and edges[mode] and edges[mode].pair) then
            local open=math.max(e[2],frame+2)
            if open<e[3] then e={e[1],open,e[3],e[4]} end
        end
        pressed={key=key,rule=e,src=mode or mid,c=cat,i=idx,at=frame}
        if waitB then pressed.waitB=true;return end
        if key=="landCharge" then pressed.charge=true;return end
        if key=="groundCharge" then
            pressed.charge=true
            note(string.format("Ground charge release EX%d F%.2f",mode-900,frame))
            return
        end
        if key=="boost" and drawing() then pressed.fromDraw=true end
        if e[4]=="side" or e[4]=="slash" or e[4]=="markB" or e[4]=="landSpin" then
            -- Let the native charge handler see a held B.
            pressed.markB=os.clock()
            return
        end
        if e[4]=="nativeFinish" then
            -- Observe B without suppressing charge, marking, or a later chord.
            pressed.tap=os.clock()
            return
        end
        locked=(locked or 0)|bits;clearNext=true
        note("Accepted "..key.." | "..status)
        if key=="boost" then note("Boost aim="..tostring(flow.aim).." F"..tostring(frame)) end
    end
end
-- Read the Beta melee defaults at UpdateHID. Never write keyboard/mouse
-- state. The attack window and button history are shared with the pad.
do
    local keyboard=sdk.find_type_definition("via.hid.Keyboard")
    local keys=sdk.find_type_definition("via.hid.KeyboardDevice")
    local mouse=sdk.find_type_definition("via.hid.Mouse")
    local buttonsType=sdk.find_type_definition("via.hid.MouseDevice")
    local pair=mask.Y|mask.B
    local wheel=pair|mask.RB
    local toggle=mask.L3|mask.R3
    local function readKeys()
        local ks=sdk.get_native_singleton("via.hid.Keyboard")
        local ms=sdk.get_native_singleton("via.hid.Mouse")
        local k=ks and sdk.call_native_func(ks,keyboard,"get_MergedDevice")
        local m=ms and sdk.call_native_func(ms,mouse,"get_MergedDevice")
        local raw,down=0,0
        local function key(code,bit)
            if sdk.call_native_func(k,keys,"isDown",code) then
                raw=raw|bit
                if sdk.call_native_func(k,keys,"isTrigger",code) then down=down|bit end
            end
        end
        if k then
            key(82,mask.RT)    -- R
            key(32,mask.A)     -- Space
            key(69,mask.X)     -- E
            key(160,mask.RB)   -- Left Shift
        end
        if m then
            local held=sdk.call_native_func(m,buttonsType,"get_Button")
            local edge=sdk.call_native_func(m,buttonsType,"get_ButtonDown")
            local function click(bit,button)
                if held&bit~=0 then raw=raw|button end
                if edge&bit~=0 then down=down|button end
            end
            click(1,mask.Y)
            click(2,mask.B)
            click(32,mask.LT)  -- SIDE_1, native aim
            click(64,pair)     -- SIDE_2
        end
        local physical=raw
        if k then
            key(90,wheel)      -- Z, PC_BOOST_ACTION
            key(71,toggle)     -- G, BOOST_ONOFF
        end
        return raw,down,physical
    end

    local prev,physical,blocked=0,0,0
    local muted=false
    function flow.resetKeys()
        prev,physical,blocked=0,0,0
        flow.pcFrame=false
    end
    function flow.sampleKeys(pad,connected)
        if pad~=0 then
            flow.resetKeys()
            flow.mouseLabels=false
            return
        end
        local raw,down,buttonsNow=readKeys()
        flow.pcFrame=raw~=0 or prev~=0 or not connected
        if not flow.pcFrame then muted=false;return end
        if (raw|prev)~=0 and (not sdk.get_managed_singleton("app.GameInputManager"):isActiveKeyboardInput() or
            sdk.get_managed_singleton("app.GUIManager"):get_IsHighHudInput() or h:checkHunterContinueFlag(92)) then
            muted=true
        end
        if muted then
            muted=raw~=0
            prev,physical,blocked=raw,0,0
            flow.resume=true
            flow.dodgeDown,flow.yAt,flow.bAt=nil,nil,nil
            mark.down,mark.press,mark.tap=nil,nil,nil
            locked,buttons,pressed,clearNext=false,0,nil,false
            return
        end
        if raw~=0 then flow.mouseLabels=true end
        filter="KBM"
        local up=(locked or 0) & ~raw
        capture(down,raw,false)
        blocked=((locked or 0)&buttonsNow)|(up&physical)
        prev,physical=raw,buttonsNow
    end

    -- Only consume the local hunter's accepted PC actions. Leave camera,
    -- movement, aim, inventory, UI and unrelated native commands untouched.
    function flow.filterKeys(op)
        if blocked==0 then return end
        local pc=op:get_CommandController():get_VirtualInputPc()
        if blocked&mask.Y~=0 then pc:clearKey(12) end
        if blocked&mask.B~=0 then pc:clearKey(13) end
        if blocked&pair==pair then pc:clearKey(14) end
        if blocked&mask.RT~=0 then pc:clearKey(15) end
        if blocked&mask.RB~=0 then pc:clearKey(16) end
        if blocked&mask.A~=0 then pc:clearKey(24) end
    end

    -- Keep device API failures local, as with the HUD and vibration callbacks.
    function flow.pcInput(fn,...)
        if flow.keyError then return end
        local ok,err=pcall(fn,...)
        if not ok then
            flow.keyError=tostring(err)
            flow.resetKeys()
            note("Keyboard input disabled "..flow.keyError)
        end
    end
end

local released=0
local function sample(command,op)
    if not ready or not enabled or reframework:is_drawing_ui() then
        flow.resetKeys()
        flow.resume=true
        flow.dodgeDown,flow.yAt,flow.bAt=nil,nil,nil
        mark.down,mark.press,mark.tap=nil,nil,nil
        locked,buttons,pressed,clearNext=false,0,nil,false;return
    end
    local sys=sdk.get_native_singleton("via.hid.GamePad")
    local dev=sys and sdk.call_native_func(sys,PT,"get_MergedDevice")
    local raw=dev and read(dev,"Button") or 0
    if command then
        if flow.pcFrame then flow.pcInput(flow.filterKeys,op);return end
    else
        flow.pcInput(flow.sampleKeys,raw,dev~=nil)
        if flow.pcFrame then return end
    end
    if not dev then flow.dodgeDown,flow.yAt,flow.bAt=nil,nil,nil;mark.down,mark.press,mark.tap=nil,nil,nil;if buttons~=-1 then note("Missing pad");buttons=-1 end;return end
    local downMask=read(dev,"ButtonDown")
    -- The release still belongs to the previous capture, including when
    -- updateCommand reads a fresh copy of the device in this HID update.
    released=released | ((locked or 0) & ~raw)
    capture(downMask,raw,command)
    if not locked and released==0 then return end
    local values={raw,downMask,read(dev,"ButtonUp"),read(dev,"ButtonRepeat")}
    for i,k in ipairs({"Button","ButtonDown","ButtonUp","ButtonRepeat"}) do
        local block=(locked or 0) | (k=="ButtonUp" and released or 0)
        local v=values[i] & ~block
        if v~=values[i] then dev:call("set_"..k,v) end
    end
end
local function guarded(fn,...)
    local ok,e=pcall(fn,...)
    if not ok then failure(e) end
end
local function hook()
    local t=assert(sdk.find_type_definition("app.cHunterOperation"))
    local entry=assert(t:get_method("updateCommand"))
    assert(not entry:is_static())
    local clear=sdk.find_type_definition("app.cPlayerCommandResult"):get_method("clearResult")
    local logged=false
    local canClear=thread and thread.get_hook_storage and clear and not clear:is_static() and #clear:get_param_types()==0
    sdk.hook(entry,function(args)
        if not h or not ready or not enabled then return end
        guarded(function()
            local op=sdk.to_managed_object(args[2])
            if not op or op:get_field("_Character")~=h then return end
            flow.clearedWalk=nil
            filter=canClear and "Command" or "Command (pad only)"
            if not logged then logged=true;note("Local "..filter) end
            sample(true,op)
            if canClear then
                local air=flow.spinFall or (flow.run and flow.run.lift and flow.run)
                if (air or (expect and expect.spinKey) or flow.aimCount>=3) and not reframework:is_drawing_ui() then
                    thread.get_hook_storage().airResult=op:get_field("_CommandResult")
                end
                if mode==923 and (hostIndex==21 or hostIndex==22) and not reframework:is_drawing_ui() then
                    thread.get_hook_storage().riseResult=op:get_field("_CommandResult")
                end
                if mark.tap then thread.get_hook_storage().rtResult=op:get_field("_CommandResult") end
                local edge=pressed or queued
                if mode==931 and hostIndex==31 and edge and edge.rule[4]=="markB"
                   and not reframework:is_drawing_ui() then
                    thread.get_hook_storage().markResult=op:get_field("_CommandResult")
                end
                if clearNext then thread.get_hook_storage().ig02=op:get_field("_CommandResult") end
            end
            clearNext=false
        end)
    end,function(ret)
        if enabled and canClear and h then
            guarded(function()
                local st=thread.get_hook_storage()
                local result=st.ig02;st.ig02=nil
                local air=st.airResult;st.airResult=nil
                if air and flow.readSource(layerRef) and not h:get_Landed() and bank==20 and cat==2 then
                    local fall=flow.spinFall
                    local s=fall or flow.run
                    -- native() clears the run before the retail controller switches.
                    -- The original ground action can still read WALK or Y+B here.
                    local pending=expect and expect.spinKey and cat==expect.srcCat and
                        idx==expect.srcIdx and mid==expect.srcMid
                    if idx==38 and flow.aimCount>=3 and h:get_StandState()==1 and
                       not h:checkHunterContinueFlag(92) and air:checkCancelCommand(63) then
                        -- P33. Keep every other command, including the normal and keep masks.
                        air:get_field("_CommandResultCancel"):call("off(System.Int32)",63)
                    elseif pending or (fall and idx==fall.host and mid==fall.clip) or
                       (not fall and s and s.lift and host() and mid==mode and frame+3>=prior) then
                        -- The borrowed ground action can consume WALK or ATTACK_00_01
                        -- even in flight. Leave normal movement, aim and air commands intact.
                        local walk,pair=air:checkCancelCommand(0),air:checkCancelCommand(26)
                        if walk then air:get_field("_CommandResultCancel"):call("off(System.Int32)",0) end
                        if pair then air:get_field("_CommandResultCancel"):call("off(System.Int32)",26) end
                        if pending then
                            note(("Spin guard %d F%.2f %s walk=%s pair=%s"):format(
                                mid,frame,expect.spinKey,tostring(walk),tostring(pair)))
                        else
                            s.readAir=true
                            if flow.airCommands(s,air) then result=air end
                        end
                    end
                end
                -- Both GROUND checks latch Normal 29 before execution. The same
                -- release must not restart retail 254 after our second mark starts.
                local rt=st.rtResult;st.rtResult=nil
                local tap=mark.tap
                if rt and tap and rt:checkNormalCommand(29) and flow.readSource(layerRef)
                   and cat==2 and bank==20 and idx==tap.c and mid==tap.src
                   and frame>=tap.f and flow.windowOpen(tap.w,frame) then
                    rt:get_field("_CommandResultNormal"):call("off(System.Int32)",29)
                    note("Mark reserved RT | "..flow.status())
                end
                -- The borrowed first mark caches normal B even during pre-input.
                -- EX31 already owns this tap. Keep held B visible for charge.
                local markResult=st.markResult;st.markResult=nil
                if markResult and markResult:checkNormalCommand(24) and flow.readSource(layerRef)
                   and bank==20 and mid==931 and host() then
                    markResult:get_field("_CommandResultNormal"):call("off(System.Int32)",24)
                    note("Second mark reserved B run="..meter.id)
                end
                -- A staggered Y+B can leave ATTACK_00 on the retail hold.
                -- That move has a Y branch to 2/18. EX23 has no such branch.
                local rise=st.riseResult;st.riseResult=nil
                if rise and rise:checkCancelCommand(22) and flow.readSource(layerRef)
                   and bank==20 and mid==923 and host() then
                    rise:get_field("_CommandResultCancel"):call("off(System.Int32)",22)
                    note("Rise removed ATTACK_00 run="..meter.id)
                end
                if result then
                    local edge=pressed or queued
                    if edge and edge.key=="y" then flow.clearedWalk=result:checkNormalCommand(0) end
                    -- Focus belongs to the player, even on a captured attack.
                    local aim,off=result:checkNormalCommand(61),result:checkNormalCommand(66)
                    local aimCancel,offCancel=result:checkCancelCommand(61),result:checkCancelCommand(66)
                    result:call("clearResult")
                    if aim then result:enableNormalCommand(61) end
                    if off then result:enableNormalCommand(66) end
                    if aimCancel then result:enableCancelCommand(61) end
                    if offCancel then result:enableCancelCommand(66) end
                end
            end)
        end
        return ret
    end)
    flow.aimEnabled=canClear
end
local hooked,why=pcall(hook)
if not hooked then note("HID fallback: "..tostring(why)) end
re.on_application_entry("UpdateHID",function()
    clearNext=false
    released=0
    filter="HID"
    guarded(sample)
end)
-- The training panel is an aggregate, including simultaneous hits. It is not a per-hit result.
-- No game objects are cached by this observer. Read only on the local training-area path.
local function comboSample()
    local mgr=sdk.get_managed_singleton("app.GUIManager")
    local guide=mgr and mgr:get_ActionGuide()
    if not guide or not guide:get_IsTrainingArea() then return end
    local history=guide:get_ComboHistoryData()
    if not history then return end
    local ok,current=pcall(function()return history[0]end)
    if not ok or not current then current=history:get_element(0) end
    if not current then return end
    local count=current:get_field("HitCnt")
    local damage=current:get_field("DamageValue")
    if type(count)~="number" or count<0 or count>1000000 or count%1~=0 or
       type(damage)~="number" or damage~=damage or damage<0 or damage>1e10 then return end
    local oldC,oldD=meter.count,meter.damage
    meter.label=string.format("Training total: %d hits, %.2f damage",count,damage)
    if count~=oldC or damage~=oldD then
        local kind=not oldC and "baseline" or (count<oldC or damage<oldD) and "reset" or "change"
        meter.count,meter.damage=count,damage
        log.info(string.format("[IG25] Panel %s n=%d total=%.4f seq=%d run=%d clip=%d f=%.2f",kind,count,damage,meter.seq,mode and meter.id or 0,mid,frame))
    end
    return true
end
local function pollPanel()
    if not ready or not enabled or not h then return end
    local now=os.clock()
    if meter.next and now<meter.next then return end
    local ok,readable=pcall(comboSample)
    if ok and readable then
        meter.next=now+1/30
        meter.retry=false
    else
        meter.next=now+2
        meter.count,meter.damage=nil,nil
        meter.label="Training total unavailable"
        if not meter.retry then
            meter.retry=true
            log.info("[IG25] Panel unavailable "..(ok and "no current data" or tostring(readable)))
        end
    end
end
-- Resource 0. HitInfo._Index is the RCOL entry, not the RSZ object index.
-- Columns: request, base attack, action value, sensor, gauge rate, boost rate, boost attack.
local extraParam={
    [7]={7,26,3,0,0.1,0.2,0},
    [22]={22,22,1,0,0.1,0.2,0},
    [23]={23,48,1,0,0.1,0.2,0},
    [26]={27,5,0,0,0.1,0.2,0},
    [104]={900,10,0,0,0.1,0.2,0},
    [105]={901,38,2,0,0.1,0.2,0},
    [106]={902,24,2,0,0.1,0.2,0},
    [107]={903,56,2,0,0.1,0.2,0},
    [108]={904,42,1,0,0.1,0.2,0},
    [109]={905,63,1,0,0.1,0.2,0},
    [110]={906,16,0,0,0.1,0.2,1},
    [111]={907,18,0,0,0.1,0.2,1},
    [112]={908,20,0,0,0.1,0.2,1},
    [113]={909,43,0,0,0.1,0.2,1},
    [114]={910,10,0,0,0.1,0.2,1},
    [115]={911,12,0,0,0.1,0.2,1},
    [116]={912,14,0,0,0.1,0.2,1},
    [117]={913,18,0,0,0.1,0.2,1},
    [118]={914,29,0,0,0.1,0.2,0},
    [119]={915,18,0,0,0.1,0.2,0},
    [120]={916,16,0,0,0.1,0.2,0},
    [121]={917,12,0,0,0.1,0.2,0},
    [122]={918,25,0,0,0.1,0.2,0},
    [123]={919,32,0,0,0.1,0.2,0},
    [124]={920,3,0,0,0.1,0.2,0},
    [125]={921,4,0,0,0.1,0.2,0},
    [126]={922,4,0,0,0.1,0.2,0},
    [127]={923,5,0,0,0.1,0.2,0},
    [128]={924,18,0,0,0.1,0.2,0},
    [129]={925,18,0,0,0.1,0.2,0},
    [130]={926,18,0,0,0.1,0.2,0},
    [131]={927,18,0,0,0.1,0.2,0},
    [132]={928,24,0,0,0.1,0.2,0},
    [133]={929,24,0,0,0.1,0.2,0},
    [134]={930,35,0,0,0.1,0.2,0},
    [135]={931,16,0,0,0.1,0.2,0},
    [136]={932,21,0,0,0.1,0.2,0},
    [137]={933,48,0,0,0.1,0.2,0},
    [138]={934,24,3,0,0.1,0.2,0},
    [139]={935,15,0,0,0.1,0.2,0},
    [140]={936,18,0,0,0.1,0.2,0},
    [141]={937,35,0,0,0.1,0.2,0},
    [142]={938,22,0,0,0.1,0.2,0},
    [143]={939,36,0,0,0.1,0.2,0},
    [144]={940,0,4,1,0.1,0.2,0},
    [145]={941,23,0,0,0.1,0.2,0},
    [146]={942,35,0,0,0.1,0.2,0},
    [147]={943,32,0,0,0.1,0.2,0},
    [148]={944,12,0,0,0.1,0.2,0},
    [149]={945,23,0,0,0.1,0.2,0},
    [150]={946,10,0,0,0.1,0.2,0},
    [151]={947,14,0,0,0.1,0.2,0},
    [152]={948,10,0,0,0.1,0.2,0},
    [153]={949,14,0,0,0.1,0.2,0},
}
flow.windows={
    [908]={{22,35,906,16.0,0.0,24146},{36,50,907,18.0,0.0,3933786624},{51,65,908,20.0,0.0,3933786624},{76,83,909,43.0,0.0,15061},{22,35,910,10.0,150.0,3933786624},{36,50,911,12.0,75.0,3933786624},{51,65,912,14.0,75.0,3933786624},{76,83,913,18.0,100.0,3933786624}},
    [910]={{20,28,916,16.0,0.0,16322},{40,51,917,12.0,0.0,6566},{52,66,918,25.0,0.0,6566},{83,93,919,32.0,0.0,15055},{21,28,920,3.0,0.0,16322},{41,51,921,4.0,0.0,24146},{54,59,922,4.0,0.0,24146},{84,93,923,5.0,0.0,24146}},
    [915]={{32,48,914,29.0,0.0,24146}},
    [916]={{32,48,914,29.0,0.0,24146}},
    [920]={{23,32,901,38.0,0.0,17094},{51,63,902,24.0,0.0,17089},{74,81,903,56.0,0.0,30010}},
    [923]={{16,25,943,32.0,0.0,16322},{30,41,944,12.0,0.0,16322},{44,53,945,23.0,0.0,16322},{17,26,946,10.0,60.0,31722},{31,40,946,10.0,60.0,31722},{16,28,947,14.0,90.0,31010},{30,42,947,14.0,90.0,31010}},
    [924]={{0,5,915,18.0,0.0,17089},{9,15,925,18.0,0.0,17089},{15,21,926,18.0,0.0,17089},{29,37,927,18.0,0.0,17089},{6,10,928,24.0,0.0,25603},{21,29,929,24.0,0.0,25603},{0,12,948,10.0,60.0,31722},{0,29,949,14.0,90.0,31010},{3,7,924,18.0,0.0,17089}},
    [930]={{37,42,27,5.0,0.0,3933786624}},
    [931]={{26,29,900,10.0,0.0,3933786624},{44,49,941,23.0,0.0,3933786624},{54,60,942,35.0,0.0,3261722752}},
    [932]={{31,39,27,5.0,0.0,3933786624}},
    [933]={{32,42,27,5.0,0.0,3933786624}},
    [934]={{25,33,27,5.0,0.0,3933786624}},
    [940]={{14,25,904,42.0,0.0,17089}},
    [941]={{0,15,905,63.0,0.0,30010}},
    [943]={{14,25,904,42.0,0.0,17089}},
    [944]={{1,12,905,63.0,0.0,30010}},
    [946]={{14,22,904,42.0,0.0,17089}},
    [947]={{0,15,905,63.0,0.0,30010}},
    [949]={{14,22,904,42.0,0.0,17089}},
    [950]={{0,15,905,63.0,0.0,30010}},
    [952]={{14,22,904,42.0,0.0,17089}},
    [953]={{0,15,905,63.0,0.0,30010}},
    [956]={{17,36,930,35.0,0.0,19631},{44,55,931,16.0,0.0,24146},{66,73,932,21.0,0.0,16322},{76,86,932,21.0,0.0,16322},{91,101,932,21.0,0.0,16322},{118,124,933,48.0,0.0,1861},{21,35,938,22.0,60.0,24146},{45,55,938,22.0,60.0,24146},{18,39,939,36.0,90.0,19631},{40,55,939,36.0,90.0,19631}},
    [957]={{19,33,934,24.0,0.0,24146},{44,55,935,15.0,0.0,24146},{68,75,936,18.0,0.0,25603},{91,96,937,35.0,0.0,1861},{20,32,938,22.0,60.0,24146},{44,53,938,22.0,60.0,24146},{18,41,939,36.0,90.0,19631},{42,55,939,36.0,90.0,19631}},
    [970]={{15,25,943,32.0,0.0,16322},{35,43,944,12.0,0.0,16322},{15,23,946,10.0,60.0,31722},{36,42,946,10.0,60.0,31722},{14,26,947,14.0,90.0,31010},{35,44,947,14.0,90.0,31010}},
}
-- Request 939 stays on from F18 to F56 in both holds. The repeated
-- keys change neither the group nor the request. Keep one hit identity.
for _,n in ipairs({956,957}) do
    local spans=flow.windows[n]
    local tail=table.remove(spans)
    local first=spans[#spans]
    assert(first[3]==939 and tail[3]==939 and first[2]+1==tail[1])
    first[2]=tail[2]
end
-- Collision descriptors come from the matching local motion and RCOL audit.
-- Each tuple is first, last, request, original attack, parry parameter, stop ID.
-- Contact classification never activates hitboxes or edits a victim.
function flow.entry(index,raw)
    if not index or index:get_field("_Resource")~=0 or type(raw)~="number" then return end
    local ref=extraParam[index:get_field("_Index")]
    if ref and math.abs(raw-ref[2])<.01 then return ref end
end
function flow.contact(index,raw,current)
    if not current or not flow.windows[mode] then return end
    local ref=flow.entry(index,raw)
    if not ref then return end
    local near
    for _,w in ipairs(flow.windows[mode]) do
        if ref[1]==w[3] and current>=w[1]-2 and current<=w[2]+2 then
            if current>=w[1] and current<w[2]+1 then return w end
            -- F74-75 of EX56 falls between two activations of request 932.
            if near then return false end
            near=w
        end
    end
    return near
end
-- The first entry into 2/61 owns the turn, even when EX71 or EX72 leads.
-- Only a fresh retail action has a matching Start* snapshot. An in-place
-- motion swap still has the previous action's start direction.
mark.yaw=assert(sdk.find_type_definition("via.MathEx"):get_method("diffYaw"))
function mark.turnSecond(primary,fresh)
    local arg=h:get_HunterContext():get_ActionArg()
    if h:get_IsWeaponOn() and arg:get_IsAimAttack() then return end
    local dir
    if fresh then
        if not arg:get_IsEnableStartInputWorldDir() then return end
        dir=primary and arg:get_StartInputWorldDir() or arg:get_StartActionInputWorldDir()
    else
        if not arg:get_IsEnableInputWorldDir() then return end
        dir=primary and arg:get_InputWorldDir() or arg:get_ActionInputWorldDir()
    end
    local axis=flow.actor:get_Transform():get_AxisZ()
    local yaw=single(mark.yaw:call(nil,axis,dir)*57.2957763671875)
    if not primary then
        local angle=math.abs(yaw)
        if angle<10 or angle>160 then return end
        yaw=yaw>0 and 10.0 or -10.0
    end
    h:startAngleYRotator(yaw,.4,0,8,false)
    note(string.format("Mark turn run=%d angle=%.3f primary=%s",meter.id,yaw,tostring(primary)))
end
-- Retail adjusts 7/8/9, 10 and 11 but has no case for GeneralValue1=12.
-- Work only on a new, unchanged attack parameter of this local contact.
function flow.applyRiseRate(info)
    local at=flow.liveFrame()
    if info:getActualAttackOwner()~=flow.actor then return end
    local a=info:get_AttackData()
    if not a or a:get_type_definition():get_full_name()~="app.cAttackParamPl" or
       a:get_field("_WeaponType")~=10 or a:get_field("_IsSensor")~=false then return end
    local obj=info:get_DamageObj()
    if not obj or (obj:get_TagValue() & 0x440000)~=0x40000 then return end
    local victim=info:get_DamageData()
    if not victim or victim:get_type_definition():get_full_name()~="app.cDamageParamEm" or
       victim:get_field("IsSensorCollision")~=false then return end
    local tag=a:get_field("_GeneralValue1")
    if tag~=12 then
        -- Retail has already applied the normal jump/dive factor for this hit.
        -- Only replace that factor while the per-flight success is live.
        local jump=tag==10 or tag==11
        if not flow.evadeBonus or not (jump or tag==7 or tag==9) then return end
        local steps=owner:get_field("_EmStepCount")
        if steps>=2 then return end
        local param=owner:get_field("_ActionParam")
        local first=jump and param:get_EnemyStepJumpAttackRate1() or param:get_EnemyStepDiveAttackRate1()
        local second=jump and param:get_EnemyStepJumpAttackRate2() or param:get_EnemyStepDiveAttackRate2()
        a:set_field("_Attack",single(a:get_field("_Attack")*second/(steps==1 and first or 1)))
        return
    end
    if not at or not flow.run.riseLevel then return end
    local raw=a:get_OriginalAttack()
    -- EX24 includes overlapping tracks. They all use the same rate.
    for _,w in ipairs(flow.windows[mode]) do
        if raw==w[4] and at>=w[1] and at<w[2]+1 then
            local current=a:get_field("_Attack")
            if current~=raw then
                if feedback.observe and not flow.run.adjusted then
                    flow.run.adjusted=true
                    feedbackLog(string.format("rise_skip raw=%.2f current=%.4f",raw,current),at)
                end
                return
            end
            local steps=flow.evadeBonus and 2 or owner:get_field("_EmStepCount")
            local level=flow.run.riseLevel
            local chargeRate=level==2 and (boost>0 and 1 or .95) or .9
            local stepRate=steps>=2 and 1.5 or steps==1 and 1.2 or 1
            local value=single(single(raw*single(chargeRate))*single(stepRate))
            if value~=raw then a:set_field("_Attack",value) end
            if feedback.observe then
                feedbackLog(string.format("rise_attack level=%d steps=%d raw=%.2f attack=%.4f",level,steps,raw,value),at)
            end
            return
        end
    end
end
do
    local ok,err=pcall(function()
        local m=assert(sdk.find_type_definition("app.cHunterWp10Handling"):get_method("doOnHit_AttackPre"))
        local p=m:get_param_types()
        assert(not m:is_static() and #p==3 and p[1]:get_full_name()=="app.HitInfo" and
               p[2]:get_full_name()=="System.Boolean" and p[3]:get_full_name()=="System.Boolean")
        assert(thread.get_hook_storage)
        sdk.hook(m,function(args)
            if ready and enabled and flow.riseRates and (flow.evadeBonus or flow.run and flow.run.riseLevel) and
               sdk.to_managed_object(args[2])==owner then
                local st=thread.get_hook_storage()
                st.igRise,st.igRun=sdk.to_managed_object(args[3]),flow.run
            end
        end,function(ret)
            local st=thread.get_hook_storage()
            local info,run=st.igRise,st.igRun
            st.igRise,st.igRun=nil,nil
            if info and flow.run==run and (sdk.to_int64(ret)&0xffffffff)==0 then
                local applied,why=pcall(flow.applyRiseRate,info)
                if not applied then flow.riseRates=false;note("Rise attack unavailable "..tostring(why)) end
            end
            return ret
        end)
    end)
    flow.riseHook,flow.riseRates=ok,ok
    if not ok then note("Rise attack hook unavailable "..tostring(err)) end
end
function flow.account(info,attack,raw,id,multi,at)
    if not flow.run or not attack or type(id)~="number" or type(multi)~="number" then return end
    local victim=info:get_DamageData()
    if not victim or victim:get_type_definition():get_full_name()~="app.cDamageParamEm" then return end
    if attack:get_field("_WeaponType")~=10 or attack:get_field("_IsSensor")~=false or
       victim:get_field("IsSensorCollision")~=false then return end
    local target=victim:get_field("UniqueIndex")
    local index=info:get_AttackIndex()
    local k=index and index:get_field("_Index")
    if type(k)~="number" or type(target)~="number" then return end
    local w=flow.contact(index,raw,at)
    if w==false then
        if feedback.observe then
            note(string.format("Ambiguous hit run=%d ex=%d F%.2f target=%d hit=%d multi=%d raw=%.3f",
                flow.run.id,mode-900,at,target,id,multi,raw))
        end
        return false
    end
    if not w then return end
    local key=string.format("%d/%d/%d/%d/%d/%d",target,id,multi,k,w[3],w[1])
    local run=flow.run
    local duplicate=run.hitKeys[key]
    if not duplicate then
        run.hitKeys[key]=true
        run.contacts=run.contacts+1
    end
    if feedback.observe then
        local ok,p=pcall(function()return attack:get_field("_ParryDamage")end)
        if not ok or type(p)~="number" then p=nil end
        local stopOK,stop=pcall(function()return attack:get_HitStopTypeFixed()end)
        if not stopOK or type(stop)~="number" or not math.tointeger(stop) then stop=nil end
        if stop then stop=stop&0xffffffff end
        local spec=flow.holds[mode]
        local part=spec and at>=spec.handoff and spec.next or run.part
        note(string.format("Contact run=%d ex=%d part=%d F%.2f target=%d hit=%d multi=%d req=%d span=%d-%d raw=%.3f parry=%s expected=%.1f stop=%s expectedStop=%d parryCheck=%s stopCheck=%s duplicate=%d",
            run.id,mode-900,part,at,target,id,multi,w[3],w[1],w[2],raw,tostring(p),w[5],tostring(stop),w[6],
            p and (math.abs(p-w[5])<.01 and "same" or "different") or "unknown",
            stop and (stop==w[6] and "same" or "different") or "unknown",duplicate and 1 or 0))
    end
    return key
end
local function collisionHint(info,raw)
    local index=info:get_AttackIndex()
    if not index then return "" end
    local k=index:get_field("_Index")
    local resource=index:get_field("_Resource")
    local ref=flow.entry(index,raw)
    local label=" data="..tostring(resource).."/"..tostring(k)
    if not ref then return label end
    return label..string.format(" candidate=%d action=%d sensor=%d boostAttack=%d",ref[1],ref[3],ref[4],ref[7])
end
-- Local IG gauge only. The player damage object is never mutated.
-- IG rank 1. The training target uses the large-enemy factor (1.0).
local function creditHit(info,attack,raw,id,multi,contact,at)
    if (flow.area=="training" and not gain.enabled) or not (type(raw)=="number" and raw>=0 and raw<10000) then return end
    if attack:get_field("_WeaponType")~=10 or attack:get_field("_IsSensor")~=false then return end
    local fixed=attack:get_field("_FixAttack")
    if not (type(fixed)=="number" and fixed>=0 and fixed<10000 and raw+fixed>0) then return end
    local victim=info:get_DamageData()
    if not victim or victim:get_type_definition():get_full_name()~="app.cDamageParamEm" then return end
    if victim:get_field("IsSensorCollision")~=false then return end
    local parts,scar=victim:get_field("IsHitWeakPoint_Parts"),victim:get_field("IsHitWeakPoint_Scar")
    if type(parts)~="boolean" or type(scar)~="boolean" then return end
    local index=info:get_AttackIndex()
    local k=index and index:get_field("_Index")
    local victimID=victim:get_field("UniqueIndex")
    if type(k)~="number" or type(victimID)~="number" or type(id)~="number" or type(multi)~="number" then return end
    -- The weapon callback precedes the native enemy and animal tag checks.
    if victimID==-1 then return end
    local obj=info:get_DamageObj()
    if not obj or (obj:get_TagValue() & 0x440000)~=0x40000 then return end
    -- Event callbacks may be repeated after an action phase changes.
    -- Scope the local gauge to this playback, target, engine hit and actual interval.
    local key=string.format("%d/%d/%d/%d",victimID,id,multi,k)
    if gain.lastSeq~=meter.seq then gain.seen={};gain.lastSeq=meter.seq end
    if contact then
        -- A layer switch can remove the window key between callbacks in
        -- this update. Still admit other positively identified intervals.
        local unlocated=gain.seen[key]=="unlocated"
        gain.seen[key]=true
        local keys=flow.run.gainKeys
        if keys[contact] then return end
        keys[contact],keys[key]=true,true
        if unlocated then return end
    else
        -- An already credited callback can outlive its span. New, resolved
        -- intervals above stay independent even if the engine reuses its ID.
        if at and flow.run.gainKeys[key] then return end
        if gain.seen[key] then return end
        gain.seen[key]="unlocated"
    end
    -- All 154 weapon entries use 0.1. The adjacent 0.2 field is BoostAddDamageRate.
    local rate=0.1
    local weak=parts or scar
    local boosted=boost>0 or mode==920 or flow.keepsPierce()
    local value=(raw+fixed)*rate*0.4*(weak and 1.0 or 0.5)*(boosted and 0.2 or 1.0)
    local old=gauge
    gauge=math.min(600,gauge+value)
    gain.hitLabel=string.format("%s +%.3f",scar and "Wound hit" or weak and "Weak hit" or "Hit",gauge-old)
    gain.hitUntil=os.clock()+1.5
    log.info(string.format("[IG25] Gain hit seq=%d run=%d raw=%.3f fix=%.3f rate=%.2f weak=%d boosted=%d added=%.4f gauge=%.4f part=%d wound=%d",
        meter.seq,at and meter.id or 0,raw,fixed,rate,weak and 1 or 0,boosted and 1 or 0,gauge-old,gauge,
        parts and 1 or 0,scar and 1 or 0))
end
-- A weak hit is not a destroyed raw wound. Await the explicit vitality-zero event.
-- The return value of makeTargetAccessKey and the borrowed hook argument
-- carry the same fields. Only the numeric identity survives the callback.
local function playerKey(key)
    if not key then return end
    local c=key:get_field("Category")
    local i=key:get_field("UniqueIndex")
    if type(c)~="number" or type(i)~="number" or c<0 or c>65535 or i<0 or i>0x7fffffff then return end
    return (i<<32)|c
end
local function refreshKey()
    if not gain.makeKey or (gain.nextKey and meter.seq<gain.nextKey) then return end
    local ok,key=pcall(function()return playerKey(gain.makeKey:call(nil,h))end)
    gain.nextKey=meter.seq+60
    if not ok or key==nil then
        if not gain.warned then note("Raw scar owner unavailable");gain.warned=true end
        gain.key=nil
    else gain.key=key end
end
local function scarEvent(args,keyType)
    if (flow.area=="training" and not gain.enabled) or not enabled or not ready or not owner or not h or gain.key==nil then return end
    local state=sdk.to_int64(args[4])&0xffffffff
    if state~=2 then
        if feedback.observe then note("Scar zero state="..state.." skipped") end
        return
    end
    local attacker=playerKey(sdk.to_valuetype(args[5],keyType))
    if attacker~=gain.key then
        if feedback.observe then note(attacker and "Scar zero other attacker" or "Scar zero unknown attacker") end
        return
    end
    local slot=sdk.to_int64(args[3])&0xffffffff
    if slot>0x7fffffff or slot<0 then return end
    local token=tostring(sdk.to_int64(args[2])).."/"..slot
    for k,at in pairs(gain.scars) do if meter.seq-at>2 then gain.scars[k]=nil end end
    if gain.scars[token] then return end
    gain.scars[token]=meter.seq
    local before,remaining=gauge,math.max(0,boost)
    gauge=math.min(600,gauge+50)
    -- EX20 and the pierce windup request ON_EMPTY. The timer still advances.
    -- Adding ten seconds first pays back time spent past the original limit.
    if flow.boosting() and gain.extensions<3 then
        boost=boost+10
        -- Only the credit in excess of elapsed time grows the gauge's denominator.
        gain.limit=math.max(gain.limit,boost)
        gain.extensions=gain.extensions+1
    end
    local visible=math.max(0,boost)
    gain.scarLabel=string.format("Wound break +%.1f | Boost +%.1fs (%d/3)",gauge-before,visible-remaining,gain.extensions)
    gain.scarUntil=os.clock()+3
    log.info(string.format("[IG25] Gain raw-scar seq=%d run=%d added=%.4f gauge=%.4f seconds=%.4f timer=%.4f extensions=%d",
        meter.seq,mode and meter.id or 0,gauge-before,gauge,visible-remaining,visible,gain.extensions))
end
local function installScar()
    if math.maxinteger<=0x7fffffff then return end
    local t=assert(sdk.find_type_definition("app.EnemyCharacter"))
    local m=assert(t:get_method("evVitalZero_Scar"))
    local p=m:get_param_types()
    assert(not m:is_static() and #p==3 and p[1]:get_full_name()=="System.Int32" and
           p[3]:get_full_name()=="app.TARGET_ACCESS_KEY" and p[2]:get_field("RAW"):get_data(nil)==2)
    local util=assert(sdk.find_type_definition("app.TargetAccessKeyUtil"))
    local key=assert(util:get_method("makeTargetAccessKey(app.CharacterBase)"))
    assert(key:is_static())
    sdk.hook(m,function(args)
        local ok,err=pcall(scarEvent,args,p[3])
        if not ok and not gain.scarError then gain.scarError=true;note("Raw scar event unavailable "..tostring(err)) end
    end,function(ret)return ret end)
    gain.makeKey=key
end
if not pcall(installScar) then note("Raw scar hook unavailable") end
local function hitDescription(ptr,at)
    if not ptr then return "" end
    local info=sdk.to_managed_object(ptr)
    if not info then return "" end
    local id,multi=info:get_HitID(),info:get_MultiHitCount()
    local attack=info:get_AttackData()
    local raw=attack and attack:get_OriginalAttack()
    local ok,hint=pcall(collisionHint,info,raw)
    local captured,impact=pcall(impactFields,info,attack)
    local tracked,contact=pcall(flow.account,info,attack,raw,id,multi,at)
    if not tracked then
        if not gain.accountError then gain.accountError=true;note("Contact fields unavailable | "..tostring(contact)) end
    elseif contact~=false then
        local credited=pcall(creditHit,info,attack,raw,id,multi,contact,at)
        if not credited and not gain.hitError then gain.hitError=true;note("Hit gain fields unavailable") end
    end
    -- Use the live window key. Reconstructing it later from a rounded frame can
    -- select the wrong hit when two consecutive intervals share an attack ID.
    local key=tracked and contact and (" windowKey="..contact) or ""
    return string.format(" hit=%s multi=%s raw=%s",tostring(id),tostring(multi),tostring(raw))..(ok and hint or "")..(captured and impact or "")..key
end
-- Count local attack callbacks for diagnostics. No changes to the hit or damage object.
local okHit=pcall(function()
    local t=sdk.find_type_definition("app.cHunterWp10Handling")
    local m=assert(t:get_method("doOnHit_AttackPost"))
    assert(not m:is_static())
    sdk.hook(m,function(args)
        if not ready or not owner or not enabled then return end
        pcall(function()
            if sdk.to_managed_object(args[2])~=owner then return end
            hits=hits+1
            local at=flow.liveFrame()
            local ok,detail=pcall(hitDescription,args[3],at)
            local label=at and ("EX"..(mode-900)) or ("native"..layerRef:get_MotionID())
            local run=at and meter.id or 0
            log.info(string.format("[IG25] AttackPost %s F%.2f seq=%d run=%d%s",label,at or layerRef:get_Frame(),meter.seq,run,ok and detail or " fields=unavailable"))
        end)
    end,function(ret)return ret end)
end)
if not okHit then note("AttackPost unavailable") end
-- Embedded by kinsect312 at the retail 2/54 hooks. Retain the native marker
-- and stamina gate. Only a local boosted order changes when and where it flies.
local okPierce,orderError=pcall(function()
    local td=assert(sdk.find_type_definition("app.Wp10Action.cInsectAttackPenetrate"))
    local pitch=assert(sdk.find_type_definition("via.MathEx"):get_method("diffPitch"))
    local manager=sdk.find_type_definition("app.AppRaycastManager")
    local current=assert(manager:get_parent_type():get_parent_type():get_parent_type():get_method("get_Instance"))
    local cast=manager:get_method("castRayImmediate")
    assert(cast:get_param_types()[1]:get_full_name()=="app.RAY_CAST_TYPE","Unexpected terrain query")
    local function length(v)
        local x,y,z=single(v.x*v.x),single(v.y*v.y),single(v.z*v.z)
        return single(math.sqrt(single(single(x+y)+z)))
    end
    local function offset(p,v,n)
        return Vector3f.new(p.x+single(v.x*n),p.y+single(v.y*n),p.z+single(v.z*n))
    end
    -- While attached, retail switches to the far sight point at (0,2).
    -- Supply the missing [2,3) interval just for the local short order.
    function flow.shortSight(order)
        if not order.bug:get_IsArmConst() then return end
        local sight=h:get_SightController()
        local distance=sight:get_RayHitDistance()
        if distance<2 or distance>=3 then return end
        local arg=h:get_HunterContext():get_SubActionArg()
        local point=arg:get_StartSightPos()
        order.arg,order.point=arg,arg:get_StartSightPos()
        point:set_field("_Value",sight:get_SightMaxPos())
        arg:set_StartSightPos(point)
    end
    -- The accepted retail order has already clamped the pitch and the
    -- endpoint. Only a terrain hit changes that endpoint for insect 50.
    function flow.shortTarget(bug)
        local arg=h:get_HunterContext():get_SubActionArg()
        local start
        if bug:get_IsArmConst() then
            start=owner:getInsectShootStartPos(arg:get_StartCameraLookAtDir())
        else
            start=bug:get_GameObject():get_Transform():get_Position()
        end
        local target=bug:get_TargetPos()
        assert(target:get_field("_HasValue"),"Missing short kinsect target")
        local v=offset(target:get_field("_Value"),start,-1)
        local size=length(v)
        local inv=size<2^-23 and 1 or single(1/size)
        local axis=Vector3f.new(v.x*inv,v.y*inv,v.z*inv)
        local result=cast:call(current:call(nil),20,offset(start,axis,-.5),offset(start,axis,40),nil)
        local terrain=result and result:get_NumContactPoints()>0
        if terrain then
            local point=offset(result:getContactPoint(0):get_field("Position"),axis,5)
            target:set_field("_Value",point)
            bug:set_TargetPos(target)
            arg:setMarkedWorldPos(point)
        end
        if feedback.observe then
            local point=target:get_field("_Value")
            note(string.format("Sub tornado aim run=%d terrain=%s target=%.3f,%.3f,%.3f",
                               meter.seq,tostring(terrain==true),point.x,point.y,point.z))
        end
    end
    local function lockTarget(action,bug)
        -- Beta snapshots the current action argument again on entering 2/65.
        -- The retail argument's Start fields belong to the earlier windup.
        local arg=h:get_HunterContext():get_ActionArg()
        local sight=h:get_SightController()
        local point,look=arg:get_SightPos(),arg:get_CameraLookAtDir()
        -- Retail 2/54 already rotated on entry. Beta turns again on entering 2/65.
        action:startAngleYRotToTarget(look,.2,0,8)
        if feedback.observe then
            note(string.format("Pierce turn run=%d look=%.3f,%.3f,%.3f",meter.id,look.x,look.y,look.z))
        end
        local distance=sight:get_RayHitDistance()
        if distance>0 and distance<3 then point=offset(point,look,5) end
        local attached=bug:get_IsArmConst()
        local start
        if attached then
            local direction=arg:get_StartCameraLookAtDir()
            direction:set_field("_HasValue",true)
            direction:set_field("_Value",look)
            start=owner:getInsectShootStartPos(direction)
        else
            start=bug:get_GameObject():get_Transform():get_Position()
        end
        local v=offset(point,start,-1)
        if attached then
            local world=flow.actor:get_Transform():get_Position()
            local w=Vector3f.new(point.x-world.x,v.y,point.z-world.z)
            if pitch:call(nil,w,Vector3f.new(0,1,0))<single(-2*math.pi/3) then
                -- The source pitch is relative to +Y. Its -120 degree limit
                -- leaves the horizontal heading and original launch distance.
                local yaw,dist=math.atan(w.x,w.z),length(v)
                local span=math.sqrt(3)*.5*dist
                v=Vector3f.new(math.sin(yaw)*span,-.5*dist,math.cos(yaw)*span)
            else v=w end
        end
        local size=length(v)
        local inv=size<2^-23 and 1 or single(1/size)
        local axis=Vector3f.new(v.x*inv,v.y*inv,v.z*inv)
        local target=offset(start,axis,math.max(size,40))
        local result=cast:call(current:call(nil),20,offset(start,axis,-.5),target,nil)
        local terrain=result and result:get_NumContactPoints()>0
        if terrain then target=offset(result:getContactPoint(0):get_field("Position"),axis,5) end
        arg:setMarkedWorldPos(target)
        if feedback.observe then
            note(string.format("Pierce lock run=%d onArm=%s ray=%.3f length=%.3f terrain=%s target=%.3f,%.3f,%.3f",
                meter.id,tostring(attached),distance,size,tostring(terrain==true),target.x,target.y,target.z))
        end
        return target
    end
    local function marker(action,at)
        local repeatOrder=pierce.lastRequest==meter.id
        note("Pierce native "..(repeatOrder and "repeat" or "request").." run="..meter.id.." F"..tostring(at))
        if repeatOrder then return end
        pierce.lastRequest=meter.id
        if h:checkHunterContinueFlag(187) then
            note("Pierce handoff refused run="..meter.id)
            return
        end
        flow.run.order={action=action,bug=owner:get_Insect(),entry=pierce.entries}
    end
    local function advance(args)
        local run=flow.run
        local order=run.order
        if sdk.to_managed_object(args[2])~=order.action then return end
        local bug=order.bug
        local at=flow.liveFrame()
        if not at or order.entry~=pierce.entries or owner:get_Insect()~=bug or
           bug:get_IsReserve() or bug:get_Hunter()~=h or not bug:get_GameObject() then
            run.order=nil
            note("Pierce handoff interrupted run="..run.id)
            return
        end
        if run.part==64 then
            run.part=65
            order.target=lockTarget(order.action,bug)
            return
        end
        -- Second actual action update after the marker. Do not recheck the
        -- windup's stamina threshold or recalculate the aim at dispatch.
        run.order=nil
        local target=bug:get_TargetPos()
        target:set_field("_HasValue",true)
        target:set_field("_Value",order.target)
        bug:set_TargetPos(target)
        flow.dustRequest()
        order.action:set_field("_IsSuccess",true)
        flow.requestInsect(bug,3)
        note("Pierce command run="..run.id.." F"..tostring(at).." insect=3")
    end
    local enter=assert(td:get_method("doEnter"))
    local update=assert(td:get_method("doUpdate"))
    local fire=assert(td:get_method("doRequestInsectAction"))
    for _,m in ipairs({enter,update,fire}) do assert(not m:is_static() and #m:get_param_types()==0) end
    sdk.hook(enter,function(args)
        if not ready or not enabled or not h then return end
        local action=sdk.to_managed_object(args[2])
        if action and action:get_Chara()==h then pierce.entries=pierce.entries+1 end
    end,function(ret)return ret end)
    sdk.hook(update,function(args)
        if ready and enabled and flow.run and flow.run.order then guarded(function() advance(args) end) end
    end,function(ret)return ret end)
    -- Register the hook which can suppress a request only after both observers.
    sdk.hook(fire,function(args)
        if not ready or not enabled or not isPierce(mode) or hostIndex~=54 then return end
        local action=sdk.to_managed_object(args[2])
        if action:get_Chara()~=h then return end
        local at=flow.liveFrame()
        if not at then return end
        guarded(function() marker(action,at) end)
        return sdk.PreHookResult.SKIP_ORIGINAL
    end,function(ret)return ret end)
    pierce.entryHook=true
end)
local function hasBank(m)
    local td=sdk.find_type_definition("via.motion.Motion")
    for _,fn in ipairs(td:get_methods()) do
        if fn:get_name()=="hasMotion" and not fn:is_static() then
            local p=fn:get_param_types()
            if #p==2 and p[1]:get_full_name()=="System.UInt32" and p[2]:get_full_name()=="System.UInt32" then
                if fn:call(m,20,252)==true then
                    for _,id in ipairs({183,190,900,901,902,903,904,905,908,910,915,916,920,923,924,930,931,932,933,934,940,941,943,944,946,947,949,950,951,952,953,954,956,957,960,961,962,963,964,965,966,967,970,971,972}) do
                        if fn:call(m,20,id)~=true then note("Missing clip 20/"..id);return false end
                    end
                    return true
                end
            end
        end
    end
end
-- No reference kept to the live insect. A void request does not prove a transition.
local recallEnabled=true
local function insectTick()
    if not recallEnabled or not owner or (mode~=908 and mode~=956) then return end
    if not recall and (prior>0 or frame>=10) then return end
    if recall and recall.done then return end
    local tag="Kinsect EX"..(mode-900).." run="..meter.id.." "
    local ok,msg=pcall(function()
        local bug=owner:get_Insect()
        if not bug or bug:get_IsReserve()~=false then return "skip absent/reserve" end
        local arm=bug:get_IsArmConst()
        if arm==true then return recall and "observed attached" or "skip attached" end
        if arm~=false then return "skip unknown" end
        local ctrl=bug:get_ActionController()
        local id=ctrl and ctrl:get_CurrentActionID()
        if not id or sdk.get_native_field(id,AT,"_Category")~=0 then return "skip no action" end
        local current=sdk.get_native_field(id,AT,"_Index")
        if recall then
            if current==recall.target then return "observed return "..current end
            if current~=recall.src then return "observed other "..tostring(current) end
            if meter.seq-recall.seq>=24 then return "unconfirmed "..current end
            return
        end
        if current~=7 and current~=10 then return "skip busy "..tostring(current) end
        -- Only the first half of EX56. A retail 2/22 host owns its own recall.
        if mode==956 and hostIndex==22 then return "skip native hold" end
        local target=mode==908 and 4 or 17
        local a=ValueType.new(AT)
        sdk.set_native_field(a,AT,"_Category",0)
        sdk.set_native_field(a,AT,"_Index",target)
        bug:call("requestChangeAction(ace.ACTION_ID, System.Boolean)",a,false)
        recall={target=target,src=current,seq=meter.seq}
        note(tag.."request "..current.." -> "..target)
    end)
    if not ok or msg then
        recall={done=true}
        note(tag..(ok and msg or "unavailable "..tostring(msg)))
    end
end
-- The three HunterBasic events are already present in the local converted bank.
-- Sample independently of the EX10 command and EX20 joint hooks.
local shots={[910]=13,[920]=29}
shots[915],shots[916]=44,39
shots[931]=48
for i in pairs(spinAir) do shots[i]=0 end
-- Retail lacks bug/49. Give a confirmed local EX15/16 bug/3 flight the
-- tornado update and contact budget. Keep the native dust type and shell resolution.
do
    local function record(s)
        if feedback.observe then log.info("[IG25] Dust "..s.." seq="..meter.seq) end
    end
    local function watch(fn,...)
        if flow.dustError then return end
        local ok,result=pcall(fn,...)
        if ok then return result end
        flow.dustError=tostring(result);flow.dust,flow.clouds,flow.ignitions=nil,nil,nil
        if ready then note("Dust unavailable "..flow.dustError) end
    end
    local function insectAction(bug)
        if not bug or bug:get_IsReserve() or bug:get_Hunter()~=h then return end
        local id=bug:get_ActionController():get_CurrentActionID()
        if id and sdk.get_native_field(id,AT,"_Category")==0 then return sdk.get_native_field(id,AT,"_Index") end
    end
    -- Called only for the first local doRequestInsectAction on EX15/16.
    function flow.dustRequest()
        if flow.dustError then return end
        local bug=owner:get_Insect()
        local code=insectAction(bug)
        if not code or code==3 then return end
        flow.dust={bug=bug,run=meter.id,src=code,active=false,attempts=0,cool=0}
        record("request run="..meter.id.." ex="..(mode-900).." src="..code)
    end
    local function track()
        local r=flow.dust
        if not r then return end
        local bug=owner and owner:get_Insect()
        local code=bug==r.bug and insectAction(bug)
        if not code then flow.dust=nil;return end
        if r.active then
            if code~=3 or bug:get_IsArmConst() then
                record("exit run="..r.run.." insect="..code.." attached="..tostring(bug:get_IsArmConst()))
                flow.dust=nil
            end
        elseif not isPierce(mode) or r.run~=meter.id or not flow.liveFrame() or
               (shot and shot.done and not shot.penetrating) then
            flow.dust=nil
        elseif code==3 then
            if r.action and bug:get_IsArmConst()==false then
                r.active=true;record("flight run="..r.run.." insect=3")
            end
        elseif code~=r.src then flow.dust=nil end
    end
    function flow.dustTick()
        if not ready or not (feedback.observe or pierce.burst or pierce.stack) then flow.clouds=nil end
        if not ready or not pierce.stack then flow.ignitions=nil end
        if not ready then flow.dust=nil;return end
        if flow.dust then watch(track) end
    end
    -- Preserve the original single-precision boundary at 30/60/120 Hz.
    local function insectUpdate(obj)
        local r=flow.dust
        if not r or obj~=r.bug then return end
        track()
        if flow.dust and r.cool>0 then r.cool=single(r.cool-single(obj:get_DeltaTime()*single(1/60))) end
    end
    -- Retail requests createDust synchronously inside a successful 0/9
    -- contact. Keep only its position and owner, never the pooled HitInfo.
    local autoHit,placing
    local function insectHit(obj,args)
        if pierce.stack and obj==owner:get_Insect() and insectAction(obj)==9 then
            local info=sdk.to_managed_object(args[3])
            local target=info:get_DamageOwner()
            if target then
                autoHit={kind=obj:get_DustType(),pos=info:get_Position(),target=target:get_address()}
                thread.get_hook_storage().igAutoDust=true
            end
            return
        end
        if not flow.dust or obj~=flow.dust.bug then return end
        track()
        local r=flow.dust
        if not r or not r.active then return end
        local info=sdk.to_managed_object(args[3])
        if feedback.observe then flow.insectContact(r,"Pierce tornado",info) end
        record("contact run="..r.run.." hit="..info:get_HitID().." multi="..info:get_MultiHitCount())
        if not pierce.powder or r.cool>0 or r.attempts>=3 then return end
        local victim=info:get_DamageData()
        if not victim or victim:get_type_definition():get_full_name()~="app.cDamageParamEm" or
           victim:get_field("IsSensorCollision")~=false or
           victim:get_field("StatusBit"):call("isOn(System.Int32)",0)~=false then return end
        local attack=info:get_AttackData()
        if not attack or attack:get_type_definition():get_full_name()~="app.cAttackParamPl" or
           attack:get_field("_IsSensor")~=false then return end
        local kind=obj:get_DustType()
        if kind<0 or kind>=4 then return end
        r.attempts=r.attempts+1;r.cool=single(.1)
        -- Copy only value types. Give the retail callback first chance to
        -- create dust, then issue at most one request for this contact.
        r.pending={kind=kind,pos=info:get_Position(),rot=obj:get_GameObject():get_Transform():get_Rotation()}
        if pierce.stack then
            local target=info:get_DamageOwner()
            if target then r.pending.target=target:get_address() end
        end
        thread.get_hook_storage().igFlight=r
    end
    local function finishHit()
        local st=thread.get_hook_storage()
        local r=st.igFlight;st.igFlight=nil
        if not r or r~=flow.dust or not r.pending then return end
        local hit=r.pending;r.pending=nil
        track()
        if not pierce.powder or r~=flow.dust then return end
        if hit.target and pierce.stack then
            if flow.mergeDust(hit) then return end
            placing=hit
        end
        owner:createDust(hit.kind,hit.pos,hit.rot)
        placing=nil
        record("attempt run="..r.run.." n="..r.attempts.." kind="..hit.kind)
    end
    local function create(obj,args)
        if obj~=owner then return end
        local kind=sdk.to_int64(args[3])&0xffffffff
        if autoHit and autoHit.kind==kind then
            local hit=autoHit;autoHit=nil
            if flow.mergeDust(hit) then
                record("auto merged kind="..kind)
                return sdk.PreHookResult.SKIP_ORIGINAL
            end
            -- Let the game create exactly this shell. Bind its return by ticket.
            placing=hit
            thread.get_hook_storage().igAutoCreate=true
            record("auto create kind="..kind)
        end
        local r=flow.dust
        if r and r.pending then
            r.pending=nil
            record("native run="..r.run.." n="..r.attempts)
        end
        record("createRequest kind="..kind)
    end
    -- Only match an active, observed parent of the right type. Pooled shell
    -- addresses may be reused. Never associate a cloud with the most recent shot.
    local children={
        [0x8378229e]=0x4d08cb8d,[0xd190cd79]=0xff1515a2,
        [0x51ec2f12]=0x5d5c9bd8,[0xd2770c3a]=0xd6342f83
    }
    -- Weapon.setupShell registers the weapon GameObject, not its hunter.
    local function localWeapon()
        local wp=h:get_Weapon()
        if wp and wp:get_Hunter()==h and not wp:get_IsSubWeapon() and not wp:get_IsReserveWeapon() then return wp end
    end
    local function owned(shell)
        local wp=localWeapon()
        local obj=wp and wp:get_GameObject()
        return obj~=nil and shell:get_ShellOwner()==obj
    end
    -- The beta keeps a batch of directly hit cloud positions. Only these
    -- centers can break a neighbour. A forwarded event never adds a center.
    local function position(shell)
        local obj=shell:get_GameObject()
        local tr=obj and obj:get_Transform()
        return tr and tr:get_Position()
    end
    local function open(shell)
        return shell and shell:isInUse() and not shell:isRequestDestroy() and
            not shell:isPostDestroyRequest() and not shell:isRequestDestroyWait()
    end
    -- Retail has no ActionIntValue. Read it from the matching RCOL entry
    -- before evDmgProcess destroys the parent, even on a non-EX attack.
    local function center(cloud,shell,ptr,st,before)
        local info=sdk.to_managed_object(ptr)
        if not info or info:get_AttackOwner()~=flow.actor or info:getActualAttackOwner()~=flow.actor or not open(shell) then return end
        local attack=info:get_AttackData()
        if not attack or attack:get_type_definition():get_full_name()~="app.cAttackParamPl" or
           attack:get_field("_WeaponType")~=10 then return end
        local sensor=attack:get_field("_IsSensor")
        if before and not sensor then return end
        local index=info:get_AttackIndex()
        local ref=flow.entry(index,attack:get_OriginalAttack())
        local clip=layerRef:get_MotionID()
        if sensor then
            if not ref or ref[1]~=940 or ref[3]~=4 or ref[4]~=1 then return end
            if before then st.igSensor=clip;return end
            record("trigger req=940 clip="..clip)
        elseif not ref or ref[3]<1 or ref[3]>4 or ref[4]~=0 then
            st.igPass="blocked clip="..clip.." index="..tostring(index and index:get_field("_Index"))
            return
        end
        local pos=position(shell)
        if pos then st.igCenter={cloud=cloud,shell=shell,pos=pos,info=info,request=ref[1]} end
    end
    local function square(d)
        d=single(d)
        return single(d*d)
    end
    local function distance2(p,pos)
        local xy=single(square(p.x-pos.x)+square(p.y-pos.y))
        return single(xy+square(p.z-pos.z))
    end
    local function nearby(key,cloud,pos,limit)
        if not cloud.obj or cloud.sent or cloud.direct or cloud.forwarding or cloud.obj:get_IsDestroy() then return end
        local shell=cloud.obj:get_Shell()
        if not open(shell) or shell:get_address()~=key or not owned(shell) or
           (shell:get_NameHash()&0xffffffff)~=cloud.hash then return end
        local p=position(shell)
        if not p then return end
        local d=distance2(p,pos)
        if d<=limit then return shell,d end
    end
    -- Bind by the actual createShell return and unique shooting info. An
    -- unrelated onStart, including a delayed pool allocation, cannot claim it.
    local serial=0
    local function beginCloud(wp,args)
        local hit=placing
        if wp~=localWeapon() or (sdk.to_int64(args[3])&0xffffffff)~=2+2*hit.kind then return end
        local shotInfo=sdk.to_managed_object(args[4])
        if shotInfo then
            thread.get_hook_storage().igCloud={ticket=shotInfo,target=hit.target,kind=hit.kind}
        end
    end
    local function returnedCloud(ret)
        local pending=thread.get_hook_storage().igCloud
        if not pending then return end
        local shell=sdk.to_managed_object(ret)
        if not shell or not owned(shell) or not children[shell:get_NameHash()&0xffffffff] then return end
        local setup=shell:get_Setting()
        if not setup or setup:get_ShootingInfo()~=pending.ticket then return end
        flow.clouds=flow.clouds or {}
        flow.clouds[shell:get_address()]=pending
        record("bound kind="..pending.kind)
    end
    local function refresh(shell)
        local timer=shell:get_field("_LifeTimer")
        if not timer:get_field("_Enabled") or timer:get_field("_IsTimeOut") then return false end
        timer:set_field("_Limit",30.0)
        timer:set_field("_Timer",0.0)
        shell:set_field("_LifeTimer",timer)
        return true
    end
    local function bindCloud(cloud,pending,shell)
        if not pending or not pending.ticket or not pierce.stack then return end
        local setup=shell:get_Setting()
        if not setup or setup:get_ShootingInfo()~=pending.ticket or cloud.obj:get_DustType()~=pending.kind then return end
        local value=cloud.obj:get_DustValue()
        if not (value>0) or not refresh(shell) then record("unbound kind="..pending.kind);return end
        serial=serial+1
        cloud.stack={target=pending.target,kind=pending.kind,value=value,serial=serial,
            level=1,current=1,seq=meter.seq}
        record("stack id="..serial.." level=1 value="..value)
    end
    local function level(s)
        -- A break on the same update reads the last synchronized level.
        if meter.seq~=s.seq then s.seq=meter.seq;s.current=s.level end
        return s.current
    end
    -- Retail can destroy the parent before the ignition component starts.
    -- Snapshot the tier on the creating component, then bind only its return.
    local function beginChild(component,args)
        local parent=component:get_Shell()
        local cloud=parent and flow.clouds[parent:get_address()]
        local s=cloud and cloud.stack
        if not s or not owned(parent) or not parent:isInUse() or
           cloud.obj:get_field("_CallChildShellComponent")~=component or
           cloud.hash~=(parent:get_NameHash()&0xffffffff) then return end
        local ticket=sdk.to_managed_object(args[5])
        if ticket then
            thread.get_hook_storage().igChild={ticket=ticket,hash=children[cloud.hash],serial=s.serial,
                kind=s.kind,value=s.value,level=level(s),forwarded=cloud.forwarding==true}
        end
    end
    local function returnedChild(ret)
        local pending=thread.get_hook_storage().igChild
        if not pending then return end
        local child=sdk.to_managed_object(ret)
        if not child or not owned(child) or (child:get_NameHash()&0xffffffff)~=pending.hash then return end
        local setup=child:get_Setting()
        if not setup or setup:get_ShootingInfo()~=pending.ticket then return end
        flow.ignitions=flow.ignitions or {}
        flow.ignitions[child:get_address()]=pending
        record("child id="..pending.serial.." level="..pending.level)
    end
    function flow.mergeDust(hit)
        if not flow.clouds then return false end
        local nearest,chosen,best
        for key,cloud in pairs(flow.clouds) do
            local s=cloud.stack
            if s and s.target==hit.target and s.kind==hit.kind then
                local shell,d=nearby(key,cloud,hit.pos,4)
                if shell and (not best or d<best or (d==best and s.serial<nearest.serial)) then
                    nearest,chosen,best=s,shell,d
                end
            end
        end
        if not nearest or not refresh(chosen) then return false end
        level(nearest)
        nearest.level=nearest.level+1
        record("merge id="..nearest.serial.." level="..nearest.level.." d2="..best)
        return true
    end
    local params={{40,1},{80,1.8},{130,2.6},{180,3.4},{240,4.2}}
    local attribute={[0]="_BlastDamage","_HealValue","_ParalyseDamage","_PoisonDamage"}
    local function applyTier(contact)
        local s,info=contact.stack,contact.info
        if info:getActualAttackOwner()~=flow.actor then return end
        local a=info:get_AttackData()
        if not a or a:get_type_definition():get_full_name()~="app.cAttackParamPl" then return end
        local field=attribute[s.kind]
        -- Both games' four shell entries have zero base attack. Retail has
        -- just populated the type-specific field from the integer marker.
        if a:get_OriginalAttack()~=0 or a:get_field("_Attack")~=0 or a:get_field(field)~=math.floor(s.value) then
            record("tierSkip id="..s.serial);return
        end
        local power=h:get_HunterStatus():get_AttackPower():get_WeaponAttackPower()
        if not (power>0 and power<math.huge) then return end
        local p=params[math.min(s.level,#params)]
        local add=single(single(power)*p[1]*single(.01))
        local amount=single(single(p[2])*s.value)
        -- Only the current local hit object. Leave fixed attack, condition
        -- enums, shared user data, skill multipliers and health to retail.
        a:set_field("_Attack",add)
        a:set_field(field,amount)
        record(string.format("tier id=%d level=%d kind=%d add=%.4f amount=%.4f",s.serial,s.level,s.kind,add,amount))
    end
    local function neighbor(key,cloud,pos)
        local shell=nearby(key,cloud,pos,16)
        if not shell then return end
        -- Retail requests destruction even when CUSTOM has no child.
        local cc=cloud.obj:get_field("_CallChildShellComponent")
        if not cc or cc:get_IsDestroy() or cc:get_Shell()~=shell then return end
        local groups=cc:get_ChildShellminiParams()
        local custom=assert(sdk.find_type_definition("ace.ShellDef.ShellCallType"):get_field("CUSTOM"):get_data(nil))
        if groups and groups:ContainsKey(custom) and groups:get_Item(custom):get_Count()>0 then return shell end
    end
    local function burst(src)
        local clouds=flow.clouds
        if not clouds or clouds[src.shell:get_address()]~=src.cloud or not src.shell:isRequestDestroy() then return end
        src.cloud.direct=true
        local selected={}
        for key,cloud in pairs(clouds) do
            if cloud~=src.cloud then selected[key]=cloud end
        end
        record("center req="..src.request)
        -- A child can start synchronously. Recheck identity after each call
        -- and never retain the originating HitInfo outside this post-hook.
        for key,cloud in pairs(selected) do
            if clouds==flow.clouds and clouds[key]==cloud and neighbor(key,cloud,src.pos) then
                cloud.forwarding=true
                local result=cloud.obj:evDmgProcess(src.info)
                cloud.forwarding=nil
                cloud.sent=result==0
                record("forward req="..src.request.." result="..tostring(result))
            end
        end
    end
    local function shellEvent(obj,args,label,result)
        local shell=obj:get_Shell()
        if not shell then return end
        local pending
        if flow.clouds and (label=="destroy" or label=="cloud") then
            pending=flow.clouds[shell:get_address()]
            flow.clouds[shell:get_address()]=nil
        end
        if flow.ignitions and (label=="ignite" or label=="childEnd") then
            pending=flow.ignitions[shell:get_address()]
            flow.ignitions[shell:get_address()]=nil
        end
        if not owned(shell) then return end
        if result then
            local st=thread.get_hook_storage()
            if (label=="trigger" or label=="dustPre") and pierce.burst then
                local cloud=flow.clouds and flow.clouds[shell:get_address()]
                if cloud and cloud.obj==obj and cloud.hash==(shell:get_NameHash()&0xffffffff) then
                    if cloud.forwarding then return end
                    if label=="dustPre" then
                        return center(cloud,shell,args[3],st,true)
                    end
                    -- A queued collision can still reach a consumed cloud.
                    if (cloud.direct or cloud.sent) and shell:isRequestDestroy() then
                        st.igPass="consumed"
                    else
                        center(cloud,shell,args[3],st)
                    end
                    if st.igPass then return sdk.PreHookResult.SKIP_ORIGINAL end
                end
            elseif label=="attackPre" and pierce.stack and flow.ignitions then
                local s=flow.ignitions[shell:get_address()]
                if s and s.obj==obj and s.hash==(shell:get_NameHash()&0xffffffff) and shell:isInUse() then
                    st.igTier={stack=s,info=sdk.to_managed_object(args[3])}
                end
            end
            if label~="dustPre" then st.igDust=label end
        elseif label=="cloud" then
            local hash=shell:get_NameHash()&0xffffffff
            if children[hash] then
                flow.clouds=flow.clouds or {}
                local cloud={hash=hash,obj=obj}
                flow.clouds[shell:get_address()]=cloud
                bindCloud(cloud,pending,shell)
            end
            record("cloud hash="..hash)
        elseif label=="ignite" then
            -- An ignition (including a neighbour) consumes a mark strictly
            -- inside the radius. Only clear the local hunter's own mark.
            if pierce.burst then
                local info=owner:get_MarkingShell()
                local mark=info and info:get_Shell()
                if open(mark) then
                    local a,b=position(shell),position(mark)
                    if a and b and distance2(a,b)<16 then
                        owner:clearMarkingShell()
                        record("mark cleared")
                    end
                end
            end
            local parent=shell:get_ParentShell()
            local own=parent~=nil and owned(parent)
            local cloud=own and flow.clouds and flow.clouds[parent:get_address()]
            local hash=cloud and cloud.hash
            local paired=hash and parent:isInUse() and hash==(parent:get_NameHash()&0xffffffff)
                and children[hash]==(shell:get_NameHash()&0xffffffff)
            local forwarded=paired and (cloud.sent or cloud.forwarding)
            -- Recheck the shooting info on start. The pool can reuse this address.
            if pending and pending.ticket and pierce.stack and pending.hash==(shell:get_NameHash()&0xffffffff) then
                local setup=shell:get_Setting()
                if setup and setup:get_ShootingInfo()==pending.ticket then
                    pending.obj,pending.ticket=obj,nil
                    flow.ignitions[shell:get_address()]=pending
                    paired,forwarded=true,pending.forwarded
                    record("linked id="..pending.serial.." level="..pending.level)
                end
            end
            record("ignite localParent="..tostring(own).." paired="..tostring(paired==true)..
                " forwarded="..tostring(forwarded==true))
        else record(label) end
    end
    local function reportResult(ret)
        local st=thread.get_hook_storage()
        if st.igSensor then
            local result=sdk.to_int64(ret)&0xffffffff
            record("pre req=940 clip="..st.igSensor.." result="..result)
            st.igSensor=nil
            if result==2 then return sdk.to_ptr(0) end
            return
        end
        if st.igPass then
            record(st.igPass);st.igPass=nil
            return sdk.to_ptr(2) -- RESULT.PASS, no ignition or destruction
        end
        local label=st.igDust;st.igDust=nil
        local src=st.igCenter;st.igCenter=nil
        local tier=st.igTier;st.igTier=nil
        if not label then return end
        local result=sdk.to_int64(ret)&0xffffffff
        record(label.." result="..result)
        if src and result==0 then burst(src) end
        if tier and result==0 then applyTier(tier) end
    end
    local function hookEvent(class,name,arity,fn,label,result)
        local m=assert(sdk.find_type_definition("app."..class):get_method(name))
        assert(m:get_name()==name and not m:is_static() and #m:get_param_types()==arity,name)
        if arity==1 then assert(m:get_param_types()[1]:get_full_name()=="app.HitInfo",name) end
        if fn==beginCloud then
            local args=m:get_param_types()
            assert(args[1]:get_full_name()=="System.Int32" and args[2]:get_full_name()=="app.cShellShootingInfo",name)
        elseif fn==beginChild then
            local args=m:get_param_types()
            assert(args[3]:get_full_name()=="ace.cShellShootingInfoBase",name)
        end
        sdk.hook(m,function(args)
            if fn==beginChild and not (pierce.stack and flow.clouds) then return end
            if fn==beginCloud and not placing then return end
            if fn==insectHit and ready and enabled and feedback.observe and flow.insectFlight and
               sdk.to_managed_object(args[2])==flow.insectFlight.bug then
                guarded(function()
                    if insectAction(flow.insectFlight.bug)==flow.insectFlight.spec.id then
                        flow.insectContact(flow.insectFlight,flow.insectFlight.spec.label,sdk.to_managed_object(args[3]))
                    end
                end)
            end
            if fn==insectHit and ready and enabled and feedback.observe and flow.insectPass and
               sdk.to_managed_object(args[2])==flow.insectPass.bug then
                guarded(function() flow.insectContact(flow.insectPass,"Kinsect pass",sdk.to_managed_object(args[3])) end)
            end
            if fn==insectUpdate and not flow.dust then return end
            if ready and enabled and owner and flow.actor and not flow.dustError and
               (feedback.observe or pierce.stack or (fn==shellEvent and pierce.burst) or (fn~=shellEvent and pierce.powder)) then
                return watch(fn,sdk.to_managed_object(args[2]),args,label,result)
            end
        end,function(ret)
            if fn==insectHit and thread.get_hook_storage().igAutoDust then
                autoHit=nil
            elseif fn==create and thread.get_hook_storage().igAutoCreate then
                placing=nil
            elseif ready and enabled then
                if fn==insectHit and flow.dust then watch(finishHit)
                elseif fn==beginCloud and placing then watch(returnedCloud,ret)
                elseif fn==beginChild and pierce.stack and flow.clouds then watch(returnedChild,ret)
                elseif result and (feedback.observe or pierce.burst or pierce.stack) then
                    local override=watch(reportResult,ret)
                    if override then return override end
                end
            end
            return ret
        end)
    end
    watch(function()
        assert(thread and thread.get_hook_storage,"hook storage unavailable")
        hookEvent("Wp10Insect","update",0,insectUpdate)
        hookEvent("Wp10Insect","evAttackPostProcess",1,insectHit)
        hookEvent("cHunterWp10Handling","createDust",3,create)
        hookEvent("mcShellPlWp10Dust","onStart",0,shellEvent,"cloud")
        hookEvent("mcShellPlWp10Dust","evDmgPreProcess",1,shellEvent,"dustPre",true)
        hookEvent("mcShellPlWp10Dust","evDmgProcess",1,shellEvent,"trigger",true)
        hookEvent("mcShellPlWp10Dust","onDestroy",0,shellEvent,"destroy")
        hookEvent("mcShellPlWp10DustIgnite","onStart",0,shellEvent,"ignite")
        hookEvent("mcShellPlWp10DustIgnite","evAtkPreProcess",1,shellEvent,"attackPre",true)
        hookEvent("mcShellPlWp10DustIgnite","onDestroy",0,shellEvent,"childEnd")
        hookEvent("Weapon","createShell",3,beginCloud)
        hookEvent("mcShellCallChildShell","createChildShell",4,beginChild)
    end)
end
local function watchShot()
    local at=shots[mode]
    if not at or (shot and shot.done) or frame<at-6 then return end
    local tag="Kinsect EX"..(mode-900).." run="..meter.id.." "
    if not shot then shot={} end
    local ok,state=pcall(function()
        local bug=owner and owner:get_Insect()
        if not bug or bug:get_IsReserve() then return "absent" end
        local ctrl=bug:get_ActionController()
        local id=ctrl and ctrl:get_CurrentActionID()
        if not id then return "unknown" end
        local bc,bi=sdk.get_native_field(id,AT,"_Category"),sdk.get_native_field(id,AT,"_Index")
        local attached=bug:get_IsArmConst()
        if isPierce(mode) and bc==0 and bi==3 and attached==false and not shot.penetrating then
            shot.penetrating=true
            note("Pierce "..(frame<at and "early" or "observed").." bug/3 run="..meter.id.." F"..tostring(frame))
        end
        return string.format("%d/%d arm=%s",bc,bi,tostring(attached))
    end)
    if not ok then state="unavailable" end
    local crossing=frame>=at and not shot.crossed
    if state~=shot.last or crossing then
        note(tag..string.format("F%.2f %s %s",frame,crossing and ("marker "..at) or "sample",state))
        shot.last=state
    end
    if crossing then shot.crossed=true end
    if frame>=at+24 or not ok then
        if isPierce(mode) and not shot.penetrating then
            note("Pierce unconfirmed run="..meter.id.." F"..tostring(frame))
        end
        shot.done=true
    end
end
-- P16 gives the spin to a real 2/11. Both builds use 316 after 263/264
-- and 317 through F85 of 256 or F90 of 257. For the latter pair the game
-- selects a direct 260 after expiry. Trust the observed clip at the switch.
local spinPaths={
    [252]=260,[2259]=260,[3256]=317,[5263]=316,[7264]=316,
    [8251]=260,[9255]=260,[10257]=317,[51352]=260,[52358]=260,
}
local function retailSpin(l,boostAtEntry)
    local src=prevIdx and spinPaths[prevIdx*1000+prevClip]
    local oldIdx,oldClip=prevIdx,prevClip
    prevIdx,prevClip=cat==2 and idx or nil,mid
    -- The two retail side slashes accept B four frames longer. Do not
    -- promote a retail spin if its last source sample was already closed.
    if (idx==3 and mid==256 and frame>=110) or (idx==10 and mid==257 and frame>=115) then prevIdx=nil end
    if mode or expect or pressed or queued or not lights or bank~=20 or cat~=2 or idx~=11 then
        spinIntro=nil;return false
    end
    -- The action controller can lead layer 0. Keep the original source
    -- only while that exact clip is still playing under the spin action.
    if src and mid==oldClip and boostAtEntry then
        spinIntro=spinIntro or {wait=0}
        spinIntro.wait=spinIntro.wait+1
        if spinIntro.wait<=18 then prevIdx=oldIdx else spinIntro=nil end
        return false
    end
    if mid==260 then
        if spinIntro and oldIdx==11 and oldClip==spinIntro.clip then
            local start=flow.blend(920,oldClip,spinIntro.frame)[1]
            if frame>=start-2 and frame<math.min(start+6,28) then
                -- Preserve an already committed spin when the timer runs out in its intro.
                note("EX20 intro "..oldClip.." | "..status)
                play(l,920);return true
            end
        end
        spinIntro=nil
        if (src==260 or src==317) and boostAtEntry and frame>=0 and frame<7 then
            note("EX20 direct from 2/"..oldIdx.."@20/"..oldClip.." | "..status);play(l,920);return true
        end
    elseif mid==316 or mid==317 then
        if src==mid and boostAtEntry and frame>=0 and frame<7 then
            spinIntro={clip=mid,frame=frame}
        elseif spinIntro and spinIntro.clip==mid and frame<=32 then
            spinIntro.frame=frame
            -- 317 ends at F18. Retail 260 enters at F22 with a live hit
            -- already queued, before the next frame callback can replace it.
            if mid==317 and frame>=17 and frame<=18 then
                note("EX20 intro 317 before native hit | "..status)
                play(l,920);return true
            end
        else spinIntro=nil end
    else spinIntro=nil end
    return false
end
-- HunterBasic02 sets BoostTimerDecreaseRate to zero on these bank 20 clips.
local pausedBoost={[461]=130,[468]=91,[660]=175,[663]=52}
local lastGate=nil
-- MotionConnect owns entry, playback and release. Only adopt a link when
-- both the selected retail action and the layer's current motion agree.
flow.leadHosts={
    [960]={[1]=true,[19]=true,[20]=true},[961]={[6]=true},
    [962]={[19]=true,[20]=true},[963]={[19]=true,[20]=true},
    [964]={[19]=true,[20]=true},[965]={[19]=true,[20]=true},
    [966]={[8]=true},[967]={[3]=true,[10]=true}
}
-- The four hit intervals already exist on the animation and the RCOL.
-- Match their retail record indices. Never request a second collision.
extraParam[63]={54,14,0,0,.1,.2,0}
extraParam[64]={55,28,0,0,.1,.2,0}
extraParam[88]={707,3,0,0,.1,.2,0}
extraParam[89]={708,4,0,0,.1,.2,0}
flow.windows[962]={{26,33,54,14,0,32626},{42,50,55,28,0,31722},
    {27,33,707,3,0,32626},{43,50,708,4,0,31722}}
shots[962],shots[963],shots[965]=18,20,13
edges[962]={pair={25,47,57,956},boost={25,57,67,908,live="_BATON_MARKING"}}

function flow.observeLink()
    if flow.leadHosts[mode] and (mid~=mode or not host()) then
        -- EX62 and its 261 continuation belong to one cBatonMoveAttack2.
        -- When layer 0 has already advanced past the terminal key, preserve
        -- only input eligible on both sides of this exact connection.
        local pending,tap,press
        if mode==962 and bank==20 and host() and mid==261 and frame>=70 and frame<95 and
           (queued or mark.tap or mark.press) and layerRef:get_PrevMotionBankID()==20 and
           layerRef:get_PrevMotionID()==962 and layerRef:get_PrevFrame()>=57 and
           flow.cancelFlag("_BATON_MARKING") then
            if queued and queued.src==962 and queued.key=="boost" then
                pending=queued
                pending.rule,pending.src,pending.at=boostWindows[19261],261,frame
            elseif mark.tap and mark.tap.src==962 then
                tap=mark.tap
                tap.w,tap.src,tap.f=markWindows[19261],261,frame
            elseif mark.press and mark.press.w==markWindows[962] then
                press=mark.press
                press.w,press.f=markWindows[19261],frame
            end
        end
        note("Link exit run="..flow.run.id.." "..status)
        reset()
        queued,mark.tap,mark.press=pending,tap,press
    end
    local hosts=flow.leadHosts[mid]
    if not hosts or cat~=2 or not hosts[idx] or mode==mid then return end
    if expect and (expect[1]~=2 or expect[2]~=idx or expect[3]) then return end
    reset()
    mode,hostIndex=mid,idx
    meter.id=meter.id+1
    flow.run={id=meter.id,part=idx,start=0,last=frame,hitKeys={},gainKeys={},contacts=0}
    note("Start 20/"..mid.." on 2/"..idx.." run="..meter.id.." seq="..meter.seq)
end

-- P22. Keep these requests on the observed flight, including its last loop.
local airAttack=assert(sdk.find_type_definition("app.motion_track.Wp10Cancel"):get_field("CancelIndex_AirAttack"))
local function enoughStamina()
    if not flow.stamina then
        for _,m in ipairs(sdk.find_type_definition("app.cHunterStamina"):get_methods()) do
            if m:get_name()=="checkStaminaEnough" and not m:is_static() then
                local a=m:get_param_types()
                if #a==1 and a[1]:get_full_name():find("HunterStaminaUseTrigger",1,true) and
                   a[1]:get_field("BASIC_DODGE"):get_data(nil)==2 then flow.stamina=m;break end
            end
        end
        assert(flow.stamina,"Missing retail BASIC_DODGE check")
    end
    return flow.stamina:call(h:get_HunterStatus():get_Stamina(),2)
end

-- The charge latch clears on a dodge command. A tap yields to a
-- stamina-qualified dodge in P38. Leave the A button for the game.
function flow.cancelLandingB()
    local function loses(input)
        return input and (input.charge or input.markB and enoughStamina())
    end
    if loses(pressed) then pressed=nil end
    if loses(queued) then queued=nil end
end
-- The loops have _All at F0. On EX24 the last F60 keys are still true.
-- Retail Wp10Cancel entry 30 maps 2/38 to cancel bit 20. The game
-- consumes and clears the track's _AIR_DODGE before the frame callback.
flow.airRoutes=assert(sdk.find_type_definition("app.motion_track.Wp10Cancel"):get_field("ActionToCancelIndexTable_Wp10"))
local function permits(kind,s)
    if kind=="evade" then
        return h:checkCancelMotion(flow.airRoutes:get_data(nil):get_element(30),false)
    end
    if kind=="charge" and not (s and s.aim) then
        return h:checkCancelMotion(flow.chargeCancel:get_data(nil),false)
    end
    return h:checkCancelMotion(airAttack:get_data(nil),false)
end

-- Count entries observed on the local base controller. Motion 466 -> 467
-- -> 190 stays one action. A rejected request never reaches this counter.
flow.aimCount=0
function flow.countAim()
    local current=cat==2 and idx==25
    if current or flow.aimCount~=0 then
        if h:get_StandState()~=1 or h:checkHunterContinueFlag(92) then
            flow.aimCount=0
        elseif current and not flow.inAim then
            flow.aimCount=flow.aimCount+1
            note("Air aim entry "..flow.aimCount)
        end
    end
    flow.inAim=current
end

-- 2/25 and 2/26 retain the original jump, hit and landing actions.
-- Their only common loop is 190. A hit blocks the miss branch on 25,
-- but the separate hit action 26 doesn't renew that command flag.
function flow.aimSource()
    if not flow.aimEnabled or mode or expect or flow.spinFall or bank~=20 or cat~=2 or
       not ((idx==25 and (mid==467 or mid==190)) or (idx==26 and (mid==468 or mid==190))) or
       (mid~=190 and frame<50) or h:get_Landed() or h:get_StandState()~=1 or
       (idx==25 and owner:get_field("IsAimAttackHitted")==true) then
        flow.airAim=nil
        return
    end
    local s=flow.airAim
    if not s or s.aim~=idx or (mid~=190 and (s.loop or frame+3<s.last)) then
        s={aim=idx}
        flow.airAim=s
    end
    if mid==190 and not s.loop then
        s.loop=true
        if s.evade then s.evade=0 end
        if s.attack then s.attack.open,s.attack.delay=0,0 end
    end
    s.last=frame
    return s
end

-- P23, P28, P30, P24. In 467, FINAL_ATTACK and CHARGE have exactly
-- AIR_ATTACK's window. Neither exists in 468. In 190, All opens every slot.
function flow.aimInput(s,key,dodge,releaseB,new,raw,bits)
    local open=s.loop and 0 or 65
    local canDive=mid~=468
    local a=s.attack
    if a and a.key=="charge" and (new & mask.B)~=0 then s.attack=nil;a=nil end
    if dodge and (bits & mask.RB)==0 and (raw & (mask.X or 0))==0 and enoughStamina() and
       (frame<open or permits("evade",s)) then
        s.evade=open
        locked=(locked or 0)|mask.A;clearNext=true
    end
    if releaseB and h:checkWeaponContinueFlag(92) and owner:get_ChargeTimer()>=.8 then
        if a and a.wait then s.attack=nil;a=nil end
        if dodge or not canDive then return end
        key="charge"
    elseif key=="pair" then
        if not red or not canDive then return end
    elseif key~="y" and key~="b" then return end
    if frame>=open and not permits(key,s) then return end
    local wait=key=="b" and h:checkWeaponContinueFlag(92)
    if not a or (a.key~="pair" and (key=="pair" or key=="charge" or (key=="y" and a.key=="b"))) then
        local delay=(key=="y" or key=="b") and not wait and 2 or 0
        s.attack={key=key,open=open,at=frame,delay=delay,wait=wait}
    end
    if not wait and key~="charge" then locked=(locked or 0)|bits;clearNext=true end
end

function flow.airInput(key,dodge,releaseB,new,raw,bits)
    local aim=flow.aimSource()
    if dodge and (aim or flying(mode) or flow.spinFall or cat==2 and (idx==25 or idx==26)) then
        note(("Air A clip=%d F%.2f action=%d/%d"):format(mid,frame,cat,idx))
    end
    if aim then
        flow.aimInput(aim,key,dodge,releaseB,new,raw,bits)
        return true
    end
    local fall=flow.spinFall
    local s=fall or flow.run
    if not s then return false end
    local rise=mode==924
    -- EX24 can be sampled before the first gravity update. Only buffer here.
    local preLift=rise and not s.lift and
        ((dodge and frame<8) or ((key=="y" or key=="b") and frame<26))
    if not (fall or s.lift or preLift) then return false end
    if cat~=2 or bank~=20 or h:get_Landed()~=false or
        (fall and (idx~=fall.host or mid~=fall.clip)) or
        (not fall and (not host() or mid~=mode or frame+3<prior)) then return true end
    if s.attack and s.attack.key=="charge" and (new & mask.B)~=0 then s.attack=nil end
    if dodge and (bits & mask.RB)==0 and (raw & (mask.X or 0))==0 and
       (fall or rise or frame>=20) and enoughStamina() then
        local open=fall and 0 or rise and 8 or 35
        if frame<open or permits("evade") then
            s.evade=open
            locked=(locked or 0)|mask.A;clearNext=true
        end
    end
    if releaseB and h:checkWeaponContinueFlag(92) and owner:get_ChargeTimer()>=.8 then
        if s.attack and s.attack.key=="b" then s.attack=nil end
        if dodge then return true end
        key="charge"
    elseif key=="pair" then
        if not red or (not fall and frame<20) then return true end
    elseif key=="y" or key=="b" then
        if not fall and not rise and frame<20 then return true end
    else return true end

    local open=fall and 0 or rise and (key=="charge" and 50 or 26) or 35
    if frame>=open and not permits(key) then return true end
    local a=s.attack
    local wait=key=="b" and h:checkWeaponContinueFlag(92)
    -- P23 before P24 before P30. An unreleased B is not an ONCE_AIR command.
    if not a or (a.key~="pair" and (key=="pair" or key=="charge" or a.wait or
       (key=="b" and a.key=="y") or (key=="y" and a.key=="charge" and frame<a.open))) then
        local delay=(key=="y" or key=="b") and not wait and 2 or 0
        s.attack={key=key,open=open,at=frame,delay=delay,wait=wait}
        if key=="pair" then note(("Air dive buffered clip=%d F%.2f open=%d"):format(mid,frame,open)) end
    end
    if not wait and key~="charge" then locked=(locked or 0)|bits;clearNext=true end
    return true
end

-- P22 after dodge, dive, B and Y. The borrowed ground actions would read
-- a ground mark here. Read the player's resolved commands before clearResult.
function flow.airCommands(s,result)
    s.airNext=nil
    local index=airAttack:get_data(nil)
    local open=h:checkCancelMotion(index,false)
    if not open and not h:checkPreCancelMotion(index) then
        s.airRT=nil
        return
    end
    if open and result:checkCancelCommand(59) then
        s.airNext=30
        return true
    end
    if mark.enabled then
        local rt=s.airRT
        if not rt then rt={time=0};s.airRT=rt end
        local held=result:checkKeepCommand(57)
        if held then
            if rt.up then
                rt.time=single(rt.time+single(flow.actor:get_Transform():get_DeltaTime()*single(1/60)))
            end
        else rt.up=true end
        local valid=rt.time>0 and rt.time<=.2
        if valid then h:onWeaponContinueFlag(96) end
        local released=valid and result:checkNormalCommand(29)
        if released then rt.pending=true end
        if not held then rt.time=0 end
        if rt.pending and open then
            s.airNext=32
            -- A buffered release was already consumed on the earlier tick.
            return released or result:checkCancelCommand(63)
        end
        if released then return true end
    end
    -- Retail's AIR block checks AIM_SP_B directly. Its flag table contains
    -- no WP10_DISABLE_AIR_AIM_ATTACK entry corresponding to Beta 231.
    if open and not s.aim and flow.aimCount<3 and result:checkCancelCommand(63) then
        s.airNext=25
        return true
    end
end

-- P22 is shared by the spin and ordinary fall. Keep the input kind
-- only for a real spin departure, never for a rise, an aim or a landing.
local function requestAir(l,i,key)
    local spin=spinAir[mode] or (flow.spinFall and spinAir[flow.spinFall.source])
    native(l,2,i)
    if spin and expect then expect.spinKey=key end
end

local function follow(l,s)
    -- The first confirmed airborne sample and the HID-only path can
    -- reach the frame update without a preceding airborne command hook.
    if not s.readAir then flow.airCommands(s,h:get_HunterContext():get_CommandResult()) end
    s.readAir=nil
    local a=s.attack
    if s.aim and a and ((a.key=="pair" and not red) or
       (a.key=="charge" and not h:checkWeaponContinueFlag(92))) then
        s.attack=nil;a=nil
    end
    local dive=s.aim and a and (a.key=="pair" or a.key=="charge") and permits(a.key,s)
    if s.evade and frame>=s.evade and not dive then
        s.evade=nil
        if permits("evade",s) and enoughStamina() then requestAir(l,38,"evade");return true end
    end
    if not a then
        if s.airNext then requestAir(l,s.airNext,"air");return true end
        return
    end
    if a.wait then
        local held=buttons & ~(locked or 0)
        if held==mask.B then return end
        if held~=0 then s.attack=nil;return end
        a.wait=false
    end
    local elapsed=frame-a.at
    if elapsed<0 then elapsed=elapsed+(mid==190 and 52 or 30) end
    if frame<a.open or elapsed<a.delay then return end
    s.attack=nil
    local k=a.key
    if not permits(k,s) or (k=="pair" and not red) or
       (k=="charge" and not h:checkWeaponContinueFlag(92)) then return end
    if k=="y" then requestAir(l,lights and 48 or 47,k)
    elseif k=="b" then requestAir(l,lights and 45 or 44,k)
    else requestAir(l,50,k) end
    return true
end

-- Both original actions (2/62 and 2/66) select Wp10 viewpoint 4.
-- Replace just the local host's EACH_ACTION request. Appending a second
-- request can consume one of four slots. A sequence track would raise priority.
do
    local function register()
        local entry=assert(sdk.find_type_definition("app.cHunterCameraRequest"):get_method(
            "requestActionAttachParam(app.WeaponDef.TYPE, System.Guid, app.CameraDef.ATTACH_PARAM_USER, System.Boolean)"))
        local catalog=assert(sdk.find_type_definition("app.CameraUtil"):get_method(
            "getWeaponAttachParamAsset(app.WeaponDef.TYPE)"))
        local submit=assert(sdk.find_type_definition("app.HunterCharacter"):get_method(
            "requestCameraAttachParam(app.user_data.CameraAttachParam, System.Int32, app.CameraDef.ATTACH_PARAM_USER)"))
        assert(not entry:is_static() and catalog:is_static() and not submit:is_static())
        local function replace(args,fall)
            if (sdk.to_int64(args[3])&0xffffffff)~=10 or (sdk.to_int64(args[5])&0xffffffff)~=1 or
               sdk.to_managed_object(args[2])~=h:get_HunterContext():get_CameraRequest() then return end
            local id=h:get_BaseActionController():get_CurrentActionID()
            local clip=fall and fall.clip or mode
            if sdk.get_native_field(id,AT,"_Category")~=2 or
               sdk.get_native_field(id,AT,"_Index")~=(fall and fall.host or hostIndex) or
               layerRef:get_MotionBankID()~=20 or layerRef:get_MotionID()~=clip then return end
            local asset=assert(catalog:call(nil,10),"Missing Wp10 camera table")
            local run=fall or flow.run
            if not run.viewChecked then
                local view=asset:getViewpointParam(4)
                local offset=view:get_AttachOffset()
                assert(view:get_Fov()==52 and math.abs(offset.x-.4)<.001 and offset.y==1.5 and offset.z==5,
                    "Unexpected Wp10 viewpoint 4")
                run.viewChecked=true
                if feedback.observe then log.info("[IG25] Air camera 20/"..clip.." view=4 user=1") end
            end
            submit:call(h,asset,4,1)
            return sdk.PreHookResult.SKIP_ORIGINAL
        end
        local active=true
        sdk.hook(entry,function(args)
            if not active or not ready or not enabled or
               not (flow.spinFall or mode==970 or mode==923 or launches[mode] or flying(mode)) or
               reframework:is_drawing_ui() then return end
            local ok,result=pcall(replace,args,flow.spinFall)
            if ok then return result end
            active=false
            note("Air camera disabled "..tostring(result))
        end,function(ret)return ret end)
    end
    local ok,err=pcall(register)
    if not ok then note("Air camera unavailable "..tostring(err)) end
end

-- cBatonJHoldAttackLand reads the previous action's final parry callback.
-- A polled parry state, an earlier success or a spin landing cannot qualify.
local function riseResult()
    if mode==924 and flow.run.lift then return flow.run.riseResult end
    if flow.spinFall then return flow.spinFall.riseResult end
    if expect then return expect.riseResult end
    return flow.landResult
end

if flow.onParryHit and flow.onParrySuccess then
    local method=assert(sdk.find_type_definition("app.Wp10Action.cSelfJumpLand"):get_method("doUpdate"))
    assert(not method:is_static() and #method:get_param_types()==0)
    local flag=sdk.find_type_definition("app.HunterDef.STATUS_FLAG"):get_field("HYPER_ARMOR"):get_data(nil)
    assert(flag==8,"Unexpected retail landing status flag")
    sdk.hook(method,function(args)
        if not ready or not enabled or riseResult()~=3 or reframework:is_drawing_ui() then return end
        local action=sdk.to_managed_object(args[2])
        if action:get_Chara()~=h or h:get_WeaponHandling()~=owner then return end
        local id=h:get_BaseActionController():get_CurrentActionID()
        if sdk.get_native_field(id,AT,"_Category")==2 and sdk.get_native_field(id,AT,"_Index")==36 and
           layerRef:get_MotionBankID()==20 and layerRef:get_MotionID()==183 then
            -- Shared continue flags age out through cHunterStatus.update.
            h:onHunterStatusFlag(flag)
        end
    end,function(ret)return ret end)
end

-- EX24 and the five spin finishes can only follow a real change of height.
-- Confirm world height independently of the takeoff request.
flow.connect[190]={{0,10,1,0}}
local function requestLand(l,source)
    local result=riseResult()
    native(l,2,36)
    if expect then
        expect.landFrom,expect.riseResult=source,result
        h:get_HunterContext():get_NextActionArg():setMarkedWorldPos(h:get_GroundInfo():get_field("Pos"))
    end
end

-- Both the pad hook and the frame update can see the landing first.
function flow.syncLand()
    local fall=flow.spinFall
    local source=fall and fall.source or (expect and expect.landFrom) or
        (flow.run and flow.run.lift and mode)
    local landing=bank==20 and cat==2 and idx==36
    if not landing or mid~=183 then flow.landResult=nil end
    if flow.landFrom and (not landing or mid~=183 or frame>=30) then flow.landFrom=nil end
    if not source or not landing then return end
    local result=riseResult()
    if mid==183 then
        reset()
        flow.landResult=result
        if frame>=0 and frame<30 then flow.landFrom=source end
        note("Native confirmed 2/36 from EX"..(source-900).." F"..frame)
    elseif not expect and mid==(fall and fall.clip or mode) then
        -- The controller may switch before layer 0. Never ask it to land twice.
        reset()
        expect={2,36,srcCat=2,srcIdx=36,srcBank=20,srcMid=mid,landFrom=source,riseResult=result}
    end
end

function flow.observeLift(obj)
    if not flying(mode) or not host() or bank~=20 or mid~=mode or frame+3<prior then return end
    local run=flow.run
    if not run.originY then return end
    local landed=h:get_Landed()
    -- Earlier ground traces reached a 0.05 peak even with Landed temporarily false.
    if not run.lift and landed==false and obj:get_Transform():get_Position().y-run.originY>0.05 then
        run.lift=true
        note((mode==924 and "Rise" or "Spin").." airborne EX"..(mode-900).." F"..frame)
    end
    if not run.lift then return end
    return landed
end

function flow.spinAirTick(l,obj)
    flow.syncLand()
    local fall=flow.spinFall
    if fall then
        if cat~=2 or idx~=fall.host or bank~=20 or mid~=fall.clip then
            stop(l,"Air loop interrupted | "..status)
        elseif h:get_Landed() then
            requestLand(l,fall.source)
        else
            follow(l,fall)
        end
        return true
    end
    local landed=flow.observeLift(obj)
    if landed==nil then return end
    if landed and frame>=(mode==924 and 30 or 13) then
        requestLand(l,mode)
        return true
    end
    if not landed and follow(l,flow.run) then return true end
    if not landed and seen and h:get_field("_HunterMotionSupporter"):isMotionEnd(0) then
        local loop=({[924]=190,[941]=190,[944]=190,[947]=190,[950]=951,[953]=954})[mode]
        if not change(l,loop,flow.blend(loop,mode,frame)) then
            stop(l,"Air loop refused")
            return true
        end
        if l:get_MotionID()==loop and l:get_Frame()>0 then l:set_Frame(0.0) end
        note((mode==924 and "Rise" or "Spin").." loop EX"..(mode-900).." -> 20/"..loop)
        local source,a,result,rt=mode,flow.run.attack,riseResult(),flow.run.airRT
        if a then
            a.delay=math.max(0,a.delay-(frame-a.at))
            a.at,a.open=0,0
        end
        reset()
        flow.spinFall={clip=loop,source=source,host=idx,attack=a,riseResult=result,airRT=rt}
        return true
    end
end

-- Keep the global timer and armor independent of action-local success.
do
    local armor=sdk.find_type_definition("app.HunterDef.STATUS_FLAG"):get_field("HYPER_ARMOR"):get_data(nil)
    assert(armor==8,"Unexpected retail passive status flag")
    function flow.passiveUpdate(layer,dt)
        local input=flow.stickInput
        if input then
            -- cLaggedKey tests the timer before decrementing. Releasing the
            -- button after its trigger is reserved does not cancel that trigger.
            if input.left<=0 then
                flow.stickInput=nil
                local target=flow.passiveWindow()
                local chord=mask.RB|mask.Y|mask.B
                if input.pair and target and (buttons & chord)~=chord then
                    flow.passive={src=mid,f=frame,target=target}
                end
            else
                input.left=single(input.left-dt)
            end
        end
        if flow.passiveArmor then
            h:onHunterStatusFlag(armor)
            local left=single(flow.passiveArmor-dt)
            flow.passiveArmor=left>=0 and left or nil
        end
        local s=flow.passive
        if not s then return end
        local target=s.target
        if bank~=20 or cat~=2 or idx~=target.host or mid~=s.src or frame<s.f then
            flow.passive=nil
            return
        end
        if not s.spent then
            s.spent=true
            flow.startBoost()
            gauge=gauge-cost
            flow.passiveArmor=single(3/60)
            h:onHunterStatusFlag(armor)
            note(string.format("Passive boost 2/%d at 20/%d F%.3f gauge=%.2f",idx,mid,s.f,gauge))
        end
        s.f=frame
        if frame<target.phase then return end
        -- Only the spin copies the previous frame. The two hold transitions
        -- select the existing 267/268 blend rows with their own F11 start.
        if target.clip==920 then s.start=layer:get_PrevFrame() end
        play(layer,target.clip,s)
        return true
    end
end

-- cAirDodge.doEnter calls beginDodgeNoHit(WP10_AIR_DODGE). Retail
-- creates common sensor 88 only with one of the three dodge skills.
do
    local pending,disabled
    local function owned(s)
        local setup=s.shell:get_Setting()
        return setup and setup:get_ShootingInfo()==s.ticket
    end
    local function release(s)
        if s.manual and s.shell:isInUse() and not s.shell:isRequestDestroy() and owned(s) then
            local reason=sdk.find_type_definition("ace.ShellDef.ShellDestroyRequestType"):get_field("LIFESPAN")
            s.shell:requestDestroy(reason:get_data(nil))
        end
    end
    function flow.endEvade(clear)
        local s=flow.evade
        flow.evade=nil
        if clear then flow.evadeBonus=nil end
        if s then
            local ok,err=pcall(release,s)
            if not ok then disabled=true;note("Air dodge release failed "..tostring(err)) end
        end
    end
    local function isolate(fn,...)
        local ok,err=pcall(fn,...)
        if not ok then
            disabled,pending=true,nil
            flow.endEvade(true)
            note("Perfect air dodge disabled "..tostring(err))
        end
    end
    local function setup(part)
        if part:get_field("_Hunter")==h and part:get_ParamMikiri():get_MikiriType()==6 then
            pending.part=part
        end
    end
    local function begin()
        local skill=h:get_HunterSkill()
        local duration=skill:getDodgeNoHitTime(11)
        assert(duration>0,"Invalid WP10_AIR_DODGE duration")
        if boost>0 then duration=duration*1.5 end
        local s=pending
        if not s.part then
            -- Native skill gate in beginDodgeNoHit. Never duplicate a native
            -- sensor when the game suppressed it or setup was not observed.
            if skill:checkSkillActive(116) or skill:checkSkillActive(218) or skill:checkSkillActive(219) then
                note("Air dodge native sensor not observed")
                return
            end
            local info=sdk.create_instance("app.cShellShootingInfo"):add_ref()
            info:call(".ctor()")
            local pos=info:get_StartPos()
            pos:set_field("_HasValue",true)
            pos:set_field("_Value",flow.actor:get_Transform():get_Position())
            info:set_StartPos(pos)
            local shell=h:createShell(88,info,nil)
            if not shell then note("Air dodge sensor unavailable");return end
            s.manual,s.shell,s.ticket=true,shell,info
            flow.evade=s
            assert(s.part and s.part:get_Shell()==shell,"Missing SKILL_115 setup")
        else
            s.shell=s.part:get_Shell()
            s.ticket=assert(s.shell:get_Setting():get_ShootingInfo())
            flow.evade=s
        end
        -- Retail's own create callback sets this same timer. The component
        -- supplies NO_HIT and expires itself. Do not extend any other timer.
        s.part:setLifeTimerLimit(duration)
        note(("Air dodge sensor %s %.4fs"):format(s.manual and "common" or "native",duration))
    end
    local function vibrate()
        local guid=ValueType.new(sdk.find_type_definition("System.Guid"))
        guid:write_dword(0,4009080684)
        guid:write_dword(4,1259802196)
        guid:write_dword(8,2796665530)
        guid:write_dword(12,97094928)
        local pos=ValueType.new(sdk.find_type_definition("System.Nullable`1<via.vec3>"))
        pos:set_field("_HasValue",false)
        sdk.get_managed_singleton("app.AppPadVibrationManager"):call(
            "requestVibration(System.Guid, via.GameObject, ace.cJointHash, System.Nullable`1<via.vec3>, System.Boolean)",
            guid,nil,nil,pos,false)
    end
    local function contact(args)
        local s=flow.evade
        if s.won or not ready or not enabled or sdk.to_managed_object(args[2])~=h then return end
        -- Retail requests destruction before calling doHitMikiri.
        local id=flow.baseController:get_CurrentActionID()
        if sdk.get_native_field(id,AT,"_Category")~=2 or sdk.get_native_field(id,AT,"_Index")~=38 or
           h:get_WeaponHandling()~=owner or h:get_StandState()~=1 or h:checkHunterContinueFlag(92) or
           sdk.to_managed_object(args[3]):get_DamageObj()~=s.shell:get_GameObject() or not owned(s) then return end
        s.won,flow.evadeBonus=true,true
        h:startHyperArmorTimer(.5)
        note("Perfect air dodge")
        if vibrate then
            local ok,err=pcall(vibrate)
            if not ok then
                vibrate=nil
                note("Air dodge vibration disabled "..tostring(err))
            end
        end
    end
    isolate(function()
        local hunter=sdk.find_type_definition("app.HunterCharacter")
        local mikiri=sdk.find_type_definition("app.mcShellPlMikiri")
        sdk.hook(assert(mikiri:get_method("onSetup")),function(args)
            if pending then thread.get_hook_storage().igSensor=sdk.to_managed_object(args[2]) end
        end,function(ret)
            if pending then isolate(setup,thread.get_hook_storage().igSensor) end
            return ret
        end)
        sdk.hook(assert(hunter:get_method("doHitMikiri")),function(args)
            if flow.evade then isolate(contact,args) end
        end,function(ret)return ret end)
        sdk.hook(assert(hunter:get_method("beginDodgeNoHit")),function(args)
            if ready and enabled and not disabled and (sdk.to_int64(args[3])&0xffffffff)==11 and
               sdk.to_managed_object(args[2])==h and not reframework:is_drawing_ui() then
                flow.endEvade(false)
                pending={}
                thread.get_hook_storage().igAirDodge=true
            end
        end,function(ret)
            if pending and thread.get_hook_storage().igAirDodge then
                isolate(begin)
                pending=nil
            end
            return ret
        end)
    end)
end

-- Check the area, not whether the current animation can be cancelled.
-- This also admits a sheathed field start before combat has begun.
function flow.playArea(hunter)
    if not hunter or not hunter:get_IsSetUp() then return end
    local sk=hunter:get_ASkillController()
    if not sk then return end
    if sk:get_IsInTrainingArea() then return "training" end
    if not hunter:get_IsInLifeArea() and not hunter:get_IsInAllTent() and
       not hunter:isDisabledWpAction() then return "field" end
end

local function tick()
    local beforeClear=flow.clearedWalk
    flow.clearedWalk=nil
    ready=false
    local mgr=sdk.get_managed_singleton("app.PlayerManager")
    local p=mgr and mgr:getMasterPlayer()
    local hunter=p and p:get_Character()
    local area=flow.playArea(hunter)
    local w=area and hunter:get_Weapon()
    if not w or w._WpType~=10 then
        if h then leave() end
        status=area and "Insect Glaive required" or "Waiting for training or field"
        return
    end
    if h~=hunter or flow.area~=area then
        leave()
        h,flow.area=hunter,area
        if area=="training" then gauge=600 end
    end
    local obj=p:get_Object()
    flow.actor=obj
    local m=obj and obj:getComponent(MT)
    local l=m and m:getLayer(0)
    if not l or not flow.readSource(l) then leave();return end
    if flow.aimEnabled then flow.countAim() end
    if not enabled or reframework:is_drawing_ui() then
        flow.endEvade(true)
        flow.passiveArmor,flow.stickInput=nil,nil
        flow.diveParry,flow.prevDiveParry=nil,nil
        if mode then stop(l,"Paused") end
        if not enabled then leave() else reset();buttons,locked,clearNext=0,false,false end
        status=enabled and "Close REFramework to play" or "Disabled";return
    end
    if not mask.RB or not mask.Y or not mask.B then status="Missing pad masks";return end
    local now=os.clock()
    -- The hunter's transform supplies game time in 60 Hz units. A hit stop
    -- can freeze the attack frame while the boost timer keeps running.
    local dt=single(obj:get_Transform():get_DeltaTime()*single(1/60))
    -- Sample 9572 enters 317 with boost still ON and zero time remaining.
    local boostAtEntry=boost>0
    local keeping=mode==920 or flow.keepsPierce()
    -- 9720: the hold starts in ON_EMPTY. 9721: switch OFF. Recovery
    -- begins on the next update that actually starts in OFF (9722).
    local wasOff=boost<=0 and not keeping and not (flow.run and flow.run.emptySpin)
    if flow.run and flow.run.emptySpin and seen then flow.run.emptySpin=nil end
    owner=h:get_WeaponHandling()
    if flow.evade or flow.evadeBonus then
        -- Keep the bonus through the two landing actions that admit landRise.
        local landing=cat==2 and (idx==51 or idx==52)
        if owner~=flow.owner or bank~=20 or h:checkHunterContinueFlag(92) or
           (not landing and h:get_StandState()~=1) then
            flow.endEvade(true)
        elseif cat~=2 or idx~=38 then
            flow.endEvade(false)
        end
    end
    local stopped=bank==20 and pausedBoost[mid]
    -- cAimAttack and its airborne subclass pause only after a qualifying hit.
    local aimHit=bank==20 and cat==2 and ((idx==23 and mid==460) or (idx==25 and (mid==466 or mid==467)))
        and owner:get_field("IsAimAttackHitted")==true
    if mode~=908 and not aimHit and not (stopped and frame>=0 and frame<=stopped) then
        boost=boost-dt
        if not keeping and not (spinIntro and spinIntro.clip) and not (expect and expect[3]==920) then
            boost=math.max(0,boost)
        end
    end
    cool=cool-dt
    if area=="training" and fast and cool<0 and not mode and not expect and gauge<600 then
        gauge=600;note("Practice refill")
    elseif wasOff and gauge<600 and not expect and mode~=908 and not spinIntro then
        -- Only the OFF state recharges.
        -- Retail CONTINUE_FLAG values differ from the beta indices.
        local combat=h:checkHunterContinueFlag(257) and not h:checkHunterContinueFlag(283)
        -- The 1.05 angry-boss modifier also requires an eligible enemy.
        -- A training target and a hunter flag alone do not establish that.
        gauge=math.min(600,gauge+(combat and 4 or 1)*dt)
    end
    if bank~=20 and not sheathed() then
        flow.toggleReset(true)
        pierce.entered,pierce.clip=nil,nil
        prevIdx,prevClip,spinIntro=nil,nil,false
        if mode or expect or pressed or queued or flow.spinFall or flow.landFrom or flow.landResult then reset();note("Other state "..cat.."/"..idx.." bank "..bank) end
        status="Waiting for IG idle | bank "..tostring(bank)
        locked=false;clearNext=false;return
    end
    if bank==20 and armed==nil then
        local tested,ok=pcall(hasBank,m)
        if tested and ok==false then
            armed=false;note("Incomplete bank. Disable and verify PAK")
        else
            armed=true;note(tested and ok and "20/908 present" or "Motion probe unavailable; verify deployment manifest")
        end
    end
    if armed==false then
        reset();locked,clearNext=false,false;status="Missing IG25 resource";return
    end
    if owner~=flow.owner then
        flow.redWait=nil
        flow.dust,flow.clouds,flow.ignitions=nil,nil,nil
        flow.owner=owner
        flow.diveParry,flow.prevDiveParry=nil,nil
        local ok,available=pcall(flow.detect,owner)
        flow.capable=ok and available or false
        note("Native hold support "..tostring(flow.capable))
    end
    flow.readExtracts()
    status=flow.status()
    if bank==20 then
        local focus=flow.aiming()
        if flow.lastFocus~=focus then
            flow.lastFocus=focus
            note(("Focus %s seq=%d run=%d | %s"):format(tostring(focus),meter.seq,flow.run and flow.run.id or 0,status))
        end
    end
    refreshKey()
    ready=true;layerRef=l
    if flow.passiveUpdate(l,dt) then return end
    if flow.toggleTick(l,dt) or flow.spinAirTick(l,obj) then return end
    local aim=flow.aimSource()
    if aim then follow(l,aim);return end
    flow.observeLink()
    flow.adoptMark(l)
    -- A native charge release has its own eligibility checks. Only take over a
    -- fresh 2/21 or 2/22 entry. No second input and no simulated charge timer.
    local enteredHold=nativeHold()
    local freshHold=enteredHold and enteredHold~=lastNativeHold
    lastNativeHold=enteredHold
    if pierceEntry(l) then return end
    if freshHold and not flow.passive and not expect and boost>0 and
       (not mode and not pressed and not queued or
        flow.chargeOpen[mode] and (not pressed or pressed.charge) and (not queued or queued.waitB or queued.charge)) then
        note("Native hold EX"..(enteredHold-900).." | "..status)
        play(l,enteredHold);return
    end
    if markingTick(l) then return end
    if not flow.passive and retailSpin(l,boostAtEntry) then return end
    age=age+1
    if expect then
        local c,i,n,prev=table.unpack(expect,1,4)
        if expect.landFrom then
            if not flow.waitingForIntro() then
                reset();note("Land request interrupted | "..status)
            end
            return
        end
        if expect.realHold then flow.awaitHold(l,n);return end
        if n=="pierce" then
            if not flow.waitingForIntro() then
                reset();note("Pierce request interrupted | "..status)
            end
            return
        end
        if n==931 then
            if age<=18 and bank==20 and cat==2 and idx==31 and mid==254 and frame>=0 and frame<8 then play(l,n);return end
            if not flow.waitingForIntro() then
                reset();note("Mark request interrupted | "..status)
            end
            return
        end
        if n==920 then
            if not lights or age>18 then reset();note("Spin expired | "..status);return end
            if bank==20 and cat==2 and idx==11 and mid==260 and frame>=0 and frame<8 then
                play(l,920);return
            end
            if not flow.waitingForIntro() then
                -- Leave a different native action or unexpected intro untouched.
                reset();note("Spin interrupted | "..status)
            end
            return
        end
        if expect.opening then
            if isHold(n) then
                local entered=nativeHold()
                if entered and boost>0 then play(l,entered);return end
                n=holdChoice()
                if not n then reset();note("Hold expired | "..status);return end
            end
            if host() and mid==252 and frame<12 and (expect.srcCat~=0 or h:get_IsWeaponOn()) then
                if expect.srcCat==0 then note("Sheathed host | "..status) end
                play(l,n);return
            end
            -- Run, dash and their stop clips can exchange places between
            -- input and confirmation. A different action still interrupts.
            local source=expect.srcCat==0 and sheathed() or
                cat==expect.srcCat and idx==expect.srcIdx and mid==expect.srcMid
            if expect.recenter then
                if idle() then
                    note("Ready again | "..status)
                    native(l,2,0,n)
                    if expect then expect.pass=2 end
                    return
                end
            elseif lostOpening() and age<=10 and (not source or expect.pass) then
                local pass=expect.pass or 0
                if pass==0 then
                    note("Delayed conflict | "..status)
                    native(l,2,0,n)
                    if expect then expect.pass=1 end
                elseif pass==1 and age>=2 then
                    note("Recenter once | "..status)
                    native(l,1,14,n)
                    if expect then expect.recenter=true end
                elseif pass==2 then
                    reset();note("Host preempted again | "..status)
                end
                return
            end
            if not idle() and not host() and not lostOpening() and not source then
                reset();note("Opening interrupted | "..status);return
            end
            if age>18 then reset();note("Action timeout | "..status) end
            return
        end
        if expect.returning then
            if flow.confirmReturn() then return end
        elseif c==cat and i==idx then
            if n then play(l,n);return
            else reset();note("Native confirmed "..c.."/"..i);return end
        end
        -- Accepted spin dives sometimes reached cFall instead of 2/50.
        -- A controller change can lead layer 0. Only carry across that
        -- specific transition, and never replay from another fall.
        if expect.spinKey and age<=18 then
            local k=expect.spinKey
            local fall=cat==1 and idx==43
            if not h:get_Landed() and bank==20 then
                -- One airborne update of idle, walk or ground Y+B can precede cFall.
                -- Do not issue a request from any of these ground actions.
                if age==1 and ((cat==1 and ((idx==14 and mid==0) or (idx==15 and mid==33) or
                   (idx==153 and mid==443))) or (k=="pair" and cat==2 and idx==22 and mid==267)) then return end
                if mid==expect.srcMid and (fall or (cat==expect.srcCat and idx==expect.srcIdx)) then return end
                if fall and mid==90 and
                   (k~="pair" or red) and (k~="charge" or h:checkWeaponContinueFlag(92)) and
                   (k~="evade" or enoughStamina()) and permits(k) then
                    note(("Spin carry %d F%.2f %s -> 2/%d | %s"):format(
                        expect.srcMid,expect.srcFrame,k,i,status))
                    native(l,2,i)
                    return
                end
            end
            reset();note("Spin follow interrupted | "..status);return
        end
        if age>18 then
            reset();note("Action timeout | "..status)
        end
        return
    end
    local clipEnding=false
    if mode then
        if not host() then
            reset();note("Native interruption | "..status);return
        end
        if mid~=mode then
            if seen or age>=4 then reset();note("Clip interrupted | "..status) end
            return
        end
        if not seen then
            local start=flow.run.start
            if frame<start then
                local priorFrame=frame
                l:set_Frame(start+0.0)
                frame=l:get_Frame()
                note(string.format("Entry seek run=%d from=%.3f target=%.3f actual=%.3f",flow.run.id,priorFrame,start,frame))
            end
            seen=true;note("Observed "..mode.." F"..tostring(frame))
            if flow.run.riseStart and flow.reserveRed then flow.reserveRed() end
        end
        if frame+3<prior or age>900 then stop(l,"Clip end");return end
        flow.advance()
        if feedback.observe and not feedback.pathError and
           (flow.leadHosts[mode] or mode==920 or mode==923 or mode==970 or launches[mode] or flying(mode) or mode==971 or mode==972 or mode==931) then
            local ok,err=pcall(flow.travel,obj)
            if not ok then
                feedback.pathError=true;flow.run.travel=nil;note("Travel unavailable "..tostring(err))
            elseif not feedback.turnError then
                local sampled,reason=pcall(flow.turnSample)
                if not sampled then feedback.turnError=true;note("Turn unavailable "..tostring(reason)) end
            end
        end
        insectTick()
        watchShot()
        if mode==908 then
            for _,f in ipairs({22,36,51,76}) do
                if prior<f and frame>=f then note("EX8 window "..f.." | AttackPost total "..hits) end
            end
            -- Session 19 already shows the debit at F1. A request, the
            -- borrowed 2/0 intro or a stalled F0 is not a confirmed start.
            if not active and frame>0 then
                active=true;flow.startBoost();gauge=math.max(0,gauge-cost)
                note("EX8 progress F"..tostring(frame).." | boost active | gauge "..math.floor(gauge))
            end
            if not active and age>90 then stop(l,"EX8 stalled");return end
            if prior<60 and frame>=60 then note("EX8 reached F60") end
        end
        -- Linked leads advance in MotionConnect. The EX23 end belongs to doUpdate.
        if launches[mode] then
            clipEnding=frame>=44
        elseif isHold(mode) then
            clipEnding=h:get_field("_HunterMotionSupporter"):isMotionEnd(0)
        elseif mode~=923 and mode~=971 and mode~=972 and not flow.leadHosts[mode] then
            clipEnding=frame>=ends[mode]
        end
        feedbackTick()
        prior=frame
    end
    if pressed then
        local e=pressed;pressed=nil
        if not mode and e.key=="pair" and isHold(e.rule[4]) and nativeHold() and boost>0 then
            play(l,nativeHold());return
        end
        if not mode and not e.fromDraw and openingTarget(e.rule[4]) and e.at>=e.rule[2] and lostOpening() then
            native(l,2,0,e.rule[4]);return
        end
        if not mode and e.rule[4]=="sheathed" then
            if not (sheathed() or drawing() or idle()) then return end
            note("Sheathed input | "..status)
            native(l,2,0,908)
            return
        end
        if mode or idle() or routeSource() or (drawing() and e.key=="boost") then
            queued=e
        end
    end
    if queued then
        if not mode and isHold(queued.rule[4]) and nativeHold() and boost>0 then play(l,nativeHold());return end
        if queued.fromDraw then
            if not idle() and (not drawing() or bank~=20) then queued=nil;return end
            if drawing() and frame<(mid==1 and 56 or 1) then
                queued.wait=(queued.wait or 0)+1
                if queued.wait>180 or (buttons~=0 and not locked) then queued=nil end
                return
            end
            -- Draw has finished or just crossed the current clip's release.
            -- Never carry the F56 requirement into 20/0 or a fresh attack.
            queued.rule={0,0,99999,908}
        end
        local e=queued.rule
        local open,target=e[2],e[4]
        if isHold(target) then target=holdChoice(queued.charge) end
        local bound=queued.c==2 or (queued.c==1 and commonBoost[queued.i*1000+queued.src])
        local changed=bound and (queued.c~=cat or queued.i~=idx or queued.src~=mid or frame+3<queued.at
            or (not mode and frame<e[1]))
        local canDraw=drawing() and queued.key=="boost" and bank==20 and (mid==0 or frame>=56)
        local held=buttons & ~(locked or 0)
        if (queued.markB or queued.waitB) and not queued.released then
            if held~=0 and held~=mask.B or (queued.markB and now-queued.markB>0.2) then target=nil
            elseif held==0 then queued.released=true end
        end
        if queued.charge and not h:checkWeaponContinueFlag(92) then target=nil end
        -- P16 and P12 use the same ONCE input. Check boost again at execution.
        if target=="spin" and isHold(mode) and boost<=0 then target="slash" end
        -- P18 precedes P12/P13. A confirmed tap can acquire aim during pre-input.
        if target=="landSpin" and lights and flow.aiming() then target="upper" end
        if target=="slash" and mode==956 and queued.at>=112 and lights and flow.aiming() then
            target="upper";open=math.max(134,queued.at+2)
        end
        if queued.tap then
            if changed or not lights or frame>=e[3] or bank~=20 or cat~=2 or idx~=11 or mid~=260 then
                queued=nil
            elseif not queued.released then
                if held~=0 and held~=mask.B or frame-queued.at>12 or now-queued.tap>0.20 then queued=nil
                elseif held==0 then queued.released=true end
            end
            if queued and queued.released and frame>=e[2] then
                note("Spin triple tap | "..status);spinFinish(l,obj)
            end
            return
        end
        if (not mode and not idle() and not routeSource() and not canDraw)
            or changed or frame>=e[3] or not target
            or ((target=="rise" or target=="landRise") and not red) or (target==908 and gauge<cost) then
            queued=nil
        elseif frame>=open and (not e.live or flow.cancelFlag(e.live)) and (not (queued.markB or queued.waitB) or queued.released) and
           (not queued.charge or queued.key=="landCharge" or h:checkCancelMotion(flow.chargeCancel:get_data(nil),false)) and
           (target~="slash" or h:checkCancelMotion(flow.comboCancel:get_data(nil),false)) then
            if target=="slash" or target=="landSpin" then
                local dir=flow.slashDirection()
                if not dir then queued=nil;note("No slash direction | "..status);return end
                -- P12 and P13 test back before P15. The two pierce states
                -- only have P15 (both moving cases request 2/8), then P17.
                if dir==2 and not isPierce(mode) then target="back"
                elseif target=="landSpin" then target="spin"
                elseif dir==1 or dir==2 then target="front"
                else target="side" end
                note("Slash dir="..dir.." target="..target.." | "..status)
            end
            local charged=queued.charge
            queued=nil
            if target=="pierce" then
                local selected,why=pierceChoice()
                if selected and flow.order() and host() and pierce.enabled then
                    native(l,2,54,"pierce")
                else note("Pierce cancelled "..tostring(why)) end
            elseif target=="landRise" then play(l,970)
            elseif target=="rise" then play(l,923)
            elseif target=="first" then
                -- P20 tests WALK at execution. Early boost holds go straight to P3.
                local walk=mode==920 or isPierce(mode) or
                    (isHold(mode) and (boost<=0 or flow.run.part==flow.holds[mode].next))
                if walk and flow.walking(beforeClear) then
                    native(l,2,lights and 18 or 17)
                else native(l,2,lights and 5 or 0) end
            elseif target=="second" then
                if flow.walking(beforeClear) then native(l,2,lights and 20 or 19)
                else native(l,2,lights and 6 or 1) end
            elseif target=="third" then native(l,2,lights and 7 or 2)
            elseif target=="front" then native(l,2,8)
            elseif target=="back" then native(l,2,9)
            elseif target=="side" then native(l,2,lights and 10 or 3)
            elseif target=="markB" then
                if lights then spinFinish(l,obj) else native(l,2,4) end
            elseif target=="upper" then
                if lights and flow.aiming() then native(l,2,12)
                else note("Upper cancelled | "..status) end
            elseif target=="finish" then
                -- EX20 ends at P44. Only EX31 can continue into P16 here.
                if lights then spinFinish(l,obj) end
            elseif target=="spin" then
                if lights and boost>0 then
                    -- Let the retail spin own its own native pass event, not the first Y attack.
                    if cat==2 and idx==11 then play(l,920) else native(l,2,11,920) end
                else native(l,2,lights and 11 or 4) end
            elseif isHold(target) and flow.holdEntry(l,target,charged) then return
            -- Leave the retail charge action before another boost. Its parry
            -- state resets on entry, not when layer 0 changes animation.
            elseif target==908 and cat==2 and (idx==21 or idx==22 or mode==962) then native(l,2,0,908)
            elseif not mode and host() and openingTarget(target) then play(l,target)
            elseif not mode then native(l,2,0,target)
            else play(l,target) end
            return
        end
    end
    -- The retail W19 branch owns movement and aim walk.
    if mode and clipEnding and not flow.run.lift then
        if mode==970 then play(l,923)
        elseif launches[mode] then
            local axis=flow.run.axis
            local origin=h:get_Landed() and obj:get_Transform():get_Position()
            play(l,launches[mode])
            if mode then
                -- The new ID can still be paired with the old clip's end frame.
                if l:get_MotionID()==mode and l:get_Frame()>0 then l:set_Frame(0.0) end
                if origin then
                    flow.run.originY,flow.run.axis=origin.y,axis
                    flow.run.startX,flow.run.startZ=origin.x,origin.z
                end
            end
        elseif host() then native(l,1,14)
        else stop(l,"Ready") end
    end
end
-- The source renews a loop on each update. Retail creates a new container
-- for every request, so keep one handle per flight and finish only that handle.
do
    local managerType=assert(sdk.typeof("via.effect.script.ObjectEffectManager2"))
    local flight,handle
    local function finish()
        if not handle then return end
        handle:finishAll()
        if feedback.observe then note("Kinsect light finish run="..flight.run) end
        flight,handle=nil,nil
    end
    function flow.insectLight(r)
        if flight==r then return end
        finish()
        assert(re.on_script_reset,"Kinsect light requires a script reset callback")
        local manager=assert(r.bug:get_GameObject():getComponent(managerType),"Missing kinsect effect manager")
        assert(manager:hasStandardDataElement(10,1,-1),"Missing kinsect light 10/1")
        handle=assert(manager:call("requestEffectFromFsm(System.UInt32, System.UInt32, System.Int32)",10,1,-1),
                      "Kinsect light request failed")
        flight=r
        if feedback.observe then note("Kinsect light start run="..r.run.." effect=10/1") end
    end
    function flow.checkInsectLight()
        if not flight then return end
        if ready and enabled and (flight==flow.dust or
           (flight==flow.insectFlight and flight.id==12 and not flight.recover)) then return end
        finish()
    end
    if re.on_script_reset then re.on_script_reset(function()
        flow.endEvade(true)
        finish()
    end) end
end
-- Embedded in IG 0.4.12. Requires the two bank-0 lists and insect RCOL.
-- Keep the retail controller. Its pass instances are reused by ordinary moves.
do
    local pass="app.Wp10InsectAction."
    local neutral={clip=910,host=0,at=13,id=25,class=pass.."cPassUpperL",base=3,motion=116,attack=103,z=3.0}
    local spin={clip=920,host=11,at=29,id=32,class=pass.."cPassAround",base=4,motion=114,attack=100,z=5.32}
    local function isID(id,category,index)
        return id and sdk.get_native_field(id,AT,"_Category")==category and sdk.get_native_field(id,AT,"_Index")==index
    end
    local function source(spec)
        if not ready or not enabled or mode~=spec.clip or hostIndex~=spec.host or flow.run.passIssued then return end
        local at=flow.liveFrame()
        if not at or at<spec.at or h:get_WeaponHandling()~=owner or owner:get_Hunter()~=h then return end
        local ctrl=h:get_BaseActionController()
        if not isID(ctrl:get_CurrentActionID(),2,spec.host) then return end
        return ctrl:get_CurrentAction(),at
    end
    local function localBug(bug)
        return bug and bug==owner:get_Insect() and not bug:get_IsReserve() and bug:get_Hunter()==h
    end
    function flow.requestInsect(bug,index)
        local id=ValueType.new(AT)
        sdk.set_native_field(id,AT,"_Category",0)
        sdk.set_native_field(id,AT,"_Index",index)
        bug:call("requestChangeAction(ace.ACTION_ID, System.Boolean)",id,false)
    end
    local function arm(bug,spec,at)
        local motion=bug:get_MotionComponent()
        assert(motion:call("hasMotion(System.UInt32, System.UInt32)",0,spec.motion)==true,
            "Missing kinsect motion 0/"..spec.motion)
        flow.run.passIssued=true
        flow.run.passPending={bug=bug,spec=spec,run=meter.id}
        feedbackLog("insect_request host="..spec.id.." motion="..spec.motion,at)
    end
    -- The hold and landing actions both delegate to cWp10BatonAttackBase.
    -- Consume the end of the windup before execAction records the whole action as ended.
    function flow.finishRise(ret)
        local st=thread.get_hook_storage()
        local run=st.igRiseRun
        if not run or run~=flow.run or (sdk.to_int64(ret)&0xffffffff)~=1 then return end
        local ctrl=flow.baseController
        if not ready or not enabled or reframework:is_drawing_ui() or h:get_WeaponHandling()~=owner or
           flow.playArea(h)~=flow.area or ctrl:get_field("_ChangeActionRequest") or ctrl:get_field("_EndActionRequest") or
           not flow.readSource(layerRef) or not host() or bank~=20 or mid~=923 or
           not layerRef:get_StateEndOrNextEndOfMotion() or not h:get_Landed() then return end
        local origin=flow.actor:get_Transform():get_Position()
        run.last=frame
        play(layerRef,924)
        if mode~=924 then return end
        -- Session 0.3.61 recorded the windup clock on the new motion ID.
        if layerRef:get_MotionID()==924 and layerRef:get_Frame()>0 then layerRef:set_Frame(0.0) end
        flow.run.originY,flow.run.startX,flow.run.startZ=origin.y,origin.x,origin.z
        flow.run.riseSource=run.id
        st.igResult=0
        note(("Rise END -> EX24 run=%d source=%d F%.3f"):format(meter.id,run.id,frame))
    end
    local function shoot(args,storage)
        if ready and enabled and mode==923 and
           flow.baseController:get_CurrentAction()==sdk.to_managed_object(args[2]) then
            storage.igRiseRun=flow.run
        end
        local action,at=source(neutral)
        if not action or action~=sdk.to_managed_object(args[2]) then return end
        local track=h:get_field("_HunterMotionSupporter"):get_field("_BaseBasicMotionSeq")
        if not track:get_field("_ShootTrg") then return end
        local bug=owner:get_Insect()
        if not localBug(bug) or not bug:get_GameObject() then return end
        arm(bug,neutral,at)
        -- The dedicated Beta action consumes the bit before its shared update.
        track:set_field("_ShootTrg",false)
        flow.requestInsect(bug,neutral.id)
    end
    local function joint(args)
        local action,at=source(spin)
        if not action or action:get_field("_InsectFightTogetherType")~=13 then return end
        local bug=sdk.to_managed_object(args[2])
        if not localBug(bug) or not isID(sdk.to_valuetype(args[3],AT),0,spin.id) then return end
        -- The native pass already includes the stamina, timing, mirror and speed.
        arm(bug,spin,at)
    end
    local function restore()
        local st=thread.get_hook_storage()
        local saved=st.igPass
        if not saved then return end
        saved.action:set_field("_AttackType",saved.attack)
        if saved.motion then
            saved.action:set_field("_MotionSetID",saved.motion)
            saved.action:set_field("_MoveDistZ",saved.z)
        end
        st.igPass=nil
    end
    local function overlay(action,spec,enter)
        local saved={action=action,attack=action:get_field("_AttackType")}
        assert(saved.attack==spec.base,"Kinsect pass type changed")
        if enter then
            saved.motion=action:get_field("_MotionSetID")
            saved.z=action:get_field("_MoveDistZ")
        end
        thread.get_hook_storage().igPass=saved
        action:set_field("_AttackType",spec.attack)
        if enter then
            action:set_field("_MotionSetID",spec.motion)
            action:set_field("_MoveDistZ",spec.z)
        end
    end
    local function enter(args)
        if not ready or not enabled or not flow.run then return end
        local pending=flow.run.passPending
        if not pending then return end
        local action=sdk.to_managed_object(args[2])
        local bug,spec=pending.bug,pending.spec
        if action:get_Insect()~=bug then return end
        flow.run.passPending=nil
        if not localBug(bug) or action:get_Hunter()~=h or action:get_type_definition():get_full_name()~=spec.class then return end
        overlay(action,spec,true)
        if spec==neutral then
            local before=bug:get_ExtraStockNum()
            bug:addExtraStockNum()
            feedbackLog("insect_capacity before="..before.." after="..bug:get_ExtraStockNum()..
                " latched="..tostring(bug:get_IsAddingExtraStock()))
        end
        pending.action=action
        flow.insectPass=pending
        feedbackLog("insect_enter host="..spec.id.." motion="..spec.motion.." attack="..spec.attack.." z="..spec.z)
    end
    local function update(args)
        local flight=flow.insectPass
        if not flight or not ready or not enabled or sdk.to_managed_object(args[2])~=flight.action then return end
        if localBug(flight.bug) then overlay(flight.action,flight.spec,false) end
    end
    -- The attack application and the resulting hit can outlive the hunter's run.
    -- Keep the initiating run number, never charge them to a later baton swing.
    local function setInsectMotion(bug,mid,frames,kind)
        local mot=bug:get_InsectMotion()
        if mot:getCurrentMotIndex()==mid then return end
        local d=ValueType.new(sdk.find_type_definition("ace.MOTION_SET_DETAIL"))
        for key,value in pairs({StartFrame=0,InterpolationFrame=frames,InterpolationMode=kind,InterpolationCurve=0}) do
            local part=d:get_field(key)
            part:set_field("_HasValue",true)
            part:set_field("_Value",value)
            d:set_field(key,part)
        end
        mot:get_field("_MotSpt"):setMotionEx(mid,0,d)
        bug:get_MotionComponent():getLayer(0):set_Speed(1)
        return true
    end
    -- P25 SHORT has its own sub-action. Let the local hunter choose the aim,
    -- validate stamina and issue the order once. The controller copies the ID.
    local function shortOrder(args)
        if not flow.shortTarget or not ready or not enabled or not pierce.enabled or
           (boost<=0 and not (mode==920 and flow.liveFrame()) and not flow.keepsPierce()) then return end
        local action=sdk.to_managed_object(args[2])
        if action:get_Chara()~=h or h:get_WeaponHandling()~=owner then return end
        local bug=owner:get_Insect()
        if not localBug(bug) then return end
        local id=action:get_field("_InsectAction")
        assert(isID(id,0,2),"Unexpected short kinsect order")
        local host=ValueType.new(AT)
        sdk.set_native_field(host,AT,"_Category",0)
        sdk.set_native_field(host,AT,"_Index",3)
        local order={action=action,bug=bug,id=id}
        thread.get_hook_storage().igShort=order
        flow.shortSight(order)
        action:set_field("_InsectAction",host)
    end
    local short={id=3,original=1,attack=104,label="Sub tornado",start=7,finish=8,inFrames=0,outFrames=5,outMode=1}
    local dive={id=12,original=2,attack=105,label="Boost dive",start=111,finish=112,inFrames=10,outFrames=60,outMode=2}
    local function queuedInsect(bug,index)
        local ctrl=bug:get_ActionController()
        if not ctrl:get_field("_ChangeActionRequest") then return false end
        local id=ctrl:get_field("_NextActionID")
        if sdk.get_native_field(id,AT,"_Category")<0 or sdk.get_native_field(id,AT,"_Index")<0 then
            id=ctrl:get_CurrentActionID()
        end
        return isID(id,0,index)
    end
    local function queueFlight(bug,spec)
        flow.flightPending={bug=bug,run=meter.seq,spec=spec,id=spec.id}
        if feedback.observe then note(spec.label.." queued run="..meter.seq) end
    end
    local function afterShort()
        local st=thread.get_hook_storage()
        local order=st.igShort
        if not order then return end
        st.igShort=nil
        order.action:set_field("_InsectAction",order.id)
        if order.arg then order.arg:set_StartSightPos(order.point) end
        if order.action:get_field("_IsEnableInsectAction") and queuedInsect(order.bug,short.id) then
            flow.shortTarget(order.bug)
            queueFlight(order.bug,short)
        end
    end
    -- 350 has no retail consumer. The two landing clips already consume
    -- their own signal and order 12, so observe only the accepted request.
    local function shootDive(args,storage)
        if not ready or not enabled then return end
        local action=sdk.to_managed_object(args[2])
        if action:get_Chara()~=h or h:get_WeaponHandling()~=owner then return end
        local ctrl=h:get_BaseActionController()
        if ctrl:get_CurrentAction()~=action or layerRef:get_MotionBankID()~=20 then return end
        local clip=layerRef:get_MotionID()
        local host=({[350]=50,[352]=51,[358]=52})[clip]
        if not host or not isID(ctrl:get_CurrentActionID(),2,host) then return end
        local track=h:get_field("_HunterMotionSupporter"):get_field("_BaseBasicMotionSeq")
        if not track:get_field("_ShootTrg") then return end
        if clip==350 then track:set_field("_ShootTrg",false) end
        local bug=owner:get_Insect()
        if not localBug(bug) or not bug:get_GameObject() or
           not isID(bug:get_ActionController():get_CurrentActionID(),0,11) then return end
        if clip==350 then
            if queuedInsect(bug,dive.id) then return end
            flow.requestInsect(bug,dive.id)
        end
        if boost>0 then storage.igDive=bug end
    end
    local function afterDive()
        local st=thread.get_hook_storage()
        local bug=st.igDive
        if not bug then return end
        st.igDive=nil
        if queuedInsect(bug,dive.id) then queueFlight(bug,dive) end
    end
    local function replaceFlight(args)
        if flow.autoRecover(args) then return 0 end
        if flow.flightPending and sdk.to_managed_object(args[2])==flow.flightPending.bug then
            flow.flightPending=nil
        end
    end
    local function flightCurrent(r)
        return localBug(r.bug) and isID(r.bug:get_ActionController():get_CurrentActionID(),0,r.id)
    end
    function flow.flightTick()
        local r=flow.flightPending
        if r and (not ready or not localBug(r.bug) or not queuedInsect(r.bug,r.id)) then flow.flightPending=nil end
        r=flow.insectFlight
        if r and (not ready or not flightCurrent(r)) then
            flow.insectFlight=nil
            if feedback.observe then note(r.spec.label.." exit run="..r.run) end
        end
    end
    local function flightEnter(action,spec)
        local bug=action:get_Insect()
        if flow.insectFlight and bug==flow.insectFlight.bug then flow.insectFlight=nil end
        local r=flow.flightPending
        if not r or bug~=r.bug then return end
        flow.flightPending=nil
        if r.spec~=spec or action:get_Hunter()~=h or not flightCurrent(r) then return end
        flow.dust=nil
        r.action=action
        flow.insectFlight=r
        r.entering=true
        if spec==dive then bug:addExtraStockNum() end
        if feedback.observe then note(spec.label.." enter run="..r.run.." insect="..spec.id) end
        return true
    end
    local function diveEnter(args)
        if ready and enabled and (flow.flightPending or flow.insectFlight) then
            flightEnter(sdk.to_managed_object(args[2]),dive)
        end
    end
    local function flightUpdate(args)
        local r=flow.insectFlight
        if not r or not ready or not enabled or sdk.to_managed_object(args[2])~=r.action then return end
        if r.id~=r.spec.id or not flightCurrent(r) then flow.insectFlight=nil;return end
        if r.spec==dive then flow.insectLight(r) end
        r.updating=true
    end
    local function endFlightCall()
        local r=flow.insectFlight
        if r then r.entering,r.updating=nil,nil end
    end
    local function flightReset(args)
        if flow.autoRequest(args) then return end
        local r=flow.insectFlight
        if not r or not r.entering or sdk.to_managed_object(args[2])~=r.bug or
           (sdk.to_int64(args[3])&0xffffffff)~=r.spec.original then return end
        args[3]=sdk.to_ptr(r.spec.attack)
        if feedback.observe then note(r.spec.label.." reset run="..r.run.." attack="..r.spec.attack) end
    end
    local function flightActive(args)
        local r=flow.insectFlight
        if not r or not r.updating or sdk.to_managed_object(args[2])~=r.bug or
           (sdk.to_int64(args[3])&0xffffffff)~=r.spec.original then return end
        args[3]=sdk.to_ptr(r.spec.attack)
        thread.get_hook_storage().igMulti=r.bug
        if feedback.observe and not r.logged then
            r.logged=true
            note(r.spec.label.." active run="..r.run.." attack="..r.spec.attack)
        end
        return true
    end
    -- Only the exact 12 -> 7 and 12 -> 8 -> 7 paths keep the final animation.
    local function diveRecovery(args)
        local r=flow.insectFlight
        if not r or r.spec~=dive or not ready or not enabled then return end
        local action=sdk.to_managed_object(args[2])
        if action:get_Insect()~=r.bug or action:get_Hunter()~=h or not localBug(r.bug) then return end
        local ctrl=r.bug:get_ActionController()
        if not isID(ctrl:get_PrevActionID(),0,r.id) then flow.insectFlight=nil;return end
        local current=ctrl:get_CurrentActionID()
        if r.id==12 and isID(current,0,8) then r.id=8
        elseif isID(current,0,7) then r.recover=action
        else flow.insectFlight=nil end
    end
    local function afterIdle()
        local r=flow.insectFlight
        if not r or not r.recover then return end
        -- Retail tests >3 after adding game delta. Beta tests >0 in this path.
        r.recover:set_field("_IdleTimer",3.0)
        flow.insectFlight=nil
        if feedback.observe then note("Boost dive return run="..r.run.." from="..r.id) end
    end
    local function flightMotion(args)
        local r=flow.insectFlight
        if not r or not (r.entering or r.updating or r.recover) or
           sdk.to_managed_object(args[2])~=r.bug:get_InsectMotion() or (sdk.to_int64(args[3])&0xffffffff)~=0 then return end
        local mid=sdk.to_int64(args[4])&0xffffffff
        if r.recover then
            if mid~=0 then return end
            r.recover:set_field("_IsOtherMotPlaying",true)
            return 0
        end
        if mid~=(r.entering and 7 or 8) then return end
        local spec=r.spec
        mid=r.entering and spec.start or spec.finish
        local blend=r.entering and spec.inFrames or spec.outFrames
        if setInsectMotion(r.bug,mid,blend,r.entering and 1 or spec.outMode) and feedback.observe then
            note(spec.label.." motion run="..r.run.." clip="..mid.." blend="..blend)
        end
        return 0
    end
    local function activate(args)
        if flow.autoRequest(args) or flightActive(args) then return end
        local flight=flow.insectPass
        if not flight or not ready or not enabled or
           sdk.to_managed_object(args[2])~=flight.bug then return end
        local id=sdk.to_int64(args[3])&0xffffffff
        if id==flight.spec.attack then thread.get_hook_storage().igMulti=flight.bug end
        if not feedback.observe then return end
        local layer=flight.bug:get_MotionComponent():getLayer(0)
        local bank,clip=layer:get_MotionBankID(),layer:get_MotionID()
        if flight.lastID==id and flight.bank==bank and flight.clip==clip then return end
        flight.lastID,flight.bank,flight.clip=id,bank,clip
        note(string.format("Kinsect pass active run=%d motion=%d/%d F%.2f attack=%d",
            flight.run,bank,clip,layer:get_Frame(),id))
    end
    local function afterActivate()
        local st=thread.get_hook_storage()
        if not st.igMulti then return end
        -- Retail omits the extra ID range that sets MULTI_HIT_ACTION after the request.
        st.igMulti:onInsectActionFlag(4)
        st.igMulti=nil
    end
    function flow.insectContact(flight,label,hit)
        local index=hit:get_AttackIndex()
        if not index then return end
        local attack=hit:get_AttackData()
        if not attack then return end
        note(string.format("%s callback run=%d hit=%d multi=%d data=%d/%d raw=%.3f",
            label,flight.run,hit:get_HitID(),hit:get_MultiHitCount(),index:get_field("_Resource"),
            index:get_field("_Index"),attack:get_OriginalAttack()))
    end
    local function finish(args)
        local flight=flow.insectPass
        if flight and flight.action==sdk.to_managed_object(args[2]) then
            flow.insectPass=nil
            note("Kinsect pass exit run="..flight.run.." motion="..flight.spec.motion)
        end
    end
    -- EX15/16 share the accepted local order and the powder lifetime. The
    -- controller still owns entering, exiting and updating the insect itself.
    local function tornadoEnter(args)
        if ready and enabled and (flow.flightPending or flow.insectFlight) and
           flightEnter(sdk.to_managed_object(args[2]),short) then return end
        local r=flow.dust
        if not ready or not enabled or not r then return end
        local action=sdk.to_managed_object(args[2])
        local bug=r.bug
        if action:get_Insect()~=bug then return end
        if r.action or not localBug(bug) or action:get_Hunter()~=h or r.run~=meter.id or
           not isPierce(mode) or not flow.liveFrame() then
            flow.dust=nil
            return
        end
        local motion=bug:get_MotionComponent()
        for i=110,112 do
            assert(motion:call("hasMotion(System.UInt32, System.UInt32)",0,i)==true,"Missing kinsect motion 0/"..i)
        end
        action:setMotion(110)
        r.action,r.phase=action,0
        bug:resetHitID(101)
        bug:addExtraStockNum()
        if feedback.observe then note("Pierce tornado enter run="..r.run.." motion=110 attack=101") end
        return 0
    end
    local function tornadoUpdate(args)
        if flow.insectFlight and flow.insectFlight.spec==short then
            flightUpdate(args)
            return
        end
        local r=flow.dust
        if not ready or not enabled or not r or not r.action or sdk.to_managed_object(args[2])~=r.action then return end
        local bug=r.bug
        if not localBug(bug) or not isID(bug:get_ActionController():get_CurrentActionID(),0,3) then
            flow.dust=nil
            return
        end
        flow.insectLight(r)
        local nextID
        if bug:get_field("Stamina"):get_field("_Value")<=0 then
            nextID=4
        else
            bug:onInsectActionFlag(1)
            bug:requestActiveAttackCol(101)
            bug:onInsectActionFlag(4)
            local target=bug:get_TargetPos()
            if target:get_field("_HasValue") then
                local pos=target:get_field("_Value")
                bug:moveToPos(pos,bug:getGrowParam_Speed(),r.phase~=0)
                bug:enableCheckHitTerrain(true)
                if bug:get_IsHittedTerrain() then
                    bug:clearHoverTimer()
                    nextID=8
                else
                    if bug:checkArrive(pos,10) and r.phase~=2 then
                        setInsectMotion(bug,112,60,2)
                        r.phase=2
                    end
                    if bug:checkArrive(pos,.1) then
                        bug:clearHoverTimer()
                        bug:setMovedVelocity()
                        nextID=7
                    end
                end
            end
            if not nextID and r.phase==0 and bug:get_InsectMotion():isMotionEnd() then
                r.action:setMotion(111)
                r.phase=1
            end
            if feedback.observe and r.logged~=r.phase then
                r.logged=r.phase
                local layer=bug:get_MotionComponent():getLayer(0)
                note(string.format("Pierce tornado run=%d phase=%d motion=%d/%d F%.2f attack=101",
                    r.run,r.phase,layer:get_MotionBankID(),layer:get_MotionID(),layer:get_Frame()))
            end
        end
        if not nextID then return 0 end
        flow.requestInsect(bug,nextID)
        if feedback.observe then note("Pierce tornado exit request run="..r.run.." insect="..nextID) end
        return 1
    end
    local function bind(cls,name,n,pre,post)
        local method=assert(sdk.find_type_definition(cls):get_method(name))
        assert(not method:is_static() and #method:get_param_types()==n,name)
        sdk.hook(method,function(args)
            -- A nested kinsect request can change the current hook context.
            local storage=thread.get_hook_storage()
            local ok,result=pcall(pre,args,storage)
            if not ok then
                if post==restore then restore() end
                failure(result)
            elseif result~=nil then
                storage.igResult=result
                return sdk.PreHookResult.SKIP_ORIGINAL
            end
        end,function(ret)
            local storage=thread.get_hook_storage()
            if post then guarded(post,ret) end
            local result=storage.igResult
            if result~=nil then return sdk.to_ptr(result) end
            return ret
        end)
    end
    do
        -- The source reads the same four globals in cWander and on a 0/9 hit.
        -- Leave the shared GLOBAL untouched so other insects keep retail timing.
        local autoDelay={[0]=2.0,4.0,3.0,1.0}
        local function autoParam(bug,index)
            if not ready or not enabled or h:get_WeaponHandling()~=owner or not localBug(bug) then return end
            if index then
                local ctrl=bug:get_ActionController()
                if not isID(ctrl:get_CurrentActionID(),0,index) then return end
                if index==8 and not isID(ctrl:get_PrevActionID(),0,9) then return end
            end
            local col=bug:get_field("_Components"):get_field("_RequestSetCol")
            if col and col:hasRequestSet(0,102) then return autoDelay[bug:get_DustType()] end
        end
        local function wander(args,st)
            local action=sdk.to_managed_object(args[2])
            local delay=autoParam(action:get_Insect())
            if delay then st.igWander=action;st.igDelay=delay end
        end
        local function afterWander()
            local st=thread.get_hook_storage()
            if st.igWander then st.igWander:set_field("_DelayTimer",st.igDelay) end
        end
        -- In the source an expired mark cancels the chase before the hitbox opens.
        local function autoUpdate(args)
            local bug=sdk.to_managed_object(args[2]):get_Insect()
            if autoParam(bug,9) and not owner:isMarkingShellEnable() then
                flow.requestInsect(bug,4)
                return 1
            end
        end
        -- Retail HIT and source AUTO_ATTACK_HIT play motion 0/5 and return to
        -- WANDER while marked. Only the latter goes BACK instead of AIR_IDLE on loss.
        function flow.autoRecover(args)
            local bug=sdk.to_managed_object(args[2])
            if autoParam(bug,8) and isID(sdk.to_valuetype(args[3],AT),0,7) and not owner:isMarkingShellEnable() then
                flow.requestInsect(bug,4)
                return true
            end
        end
        function flow.autoRequest(args)
            if (sdk.to_int64(args[3])&0xffffffff)==0 and autoParam(sdk.to_managed_object(args[2]),9) then
                args[3]=sdk.to_ptr(102)
                return true
            end
        end
        local function autoContact(args,st)
            local rate=autoParam(sdk.to_managed_object(args[2]),9)
            if not rate then return end
            local info=sdk.to_managed_object(args[3])
            local index=info:get_AttackIndex()
            if index and index:get_field("_Resource")==0 and index:get_field("_Index")==14 then
                st.igAutoInfo=info;st.igAutoRate=rate
            end
        end
        local function afterAuto(ret)
            local st=thread.get_hook_storage()
            if not st.igAutoInfo or (sdk.to_int64(ret)&0xffffffff)~=0 then return end
            local a=st.igAutoInfo:get_AttackData()
            if not a or a:get_type_definition():get_full_name()~="app.cAttackParamPl" or a:get_OriginalAttack()~=40 then return end
            -- Retail has already applied the insect's power and sever modifier.
            local base=a:get_field("_Attack")
            local value=single(base*st.igAutoRate)
            a:set_field("_Attack",value)
            if feedback.observe then
                note(("Kinsect auto attack=102 base=%.3f rate=%d value=%.3f"):format(base,st.igAutoRate,value))
            end
        end
        bind(pass.."cWander","doEnter",0,wander,afterWander)
        bind(pass.."cAutoAttack","doUpdate",0,autoUpdate)
        bind("app.Wp10Insect","evAttackPreProcess",1,autoContact,afterAuto)

    end
    -- HunterCharacter applies these to layer zero on a base or all-layer pass.
    -- The manager clears non-sticky filters before the next update.
    local filterType=assert(sdk.find_type_definition("app.MOTION_SEQUENCE_FILTER_ID"))
    local function filterID(page,bit)
        local id=ValueType.new(filterType)
        sdk.set_native_field(id,filterType,"PageNo",page)
        sdk.set_native_field(id,filterType,"FilterNo",bit)
        return id
    end
    local boostIDs={filterID(0,26),filterID(1,26),filterID(2,26)}
    local secondCharge=filterID(0,3)
    local boostedClip={[188]=true,[189]=true,[191]=true,[192]=true,[344]=true,[348]=true,[350]=true,
        [910]=true,[920]=true,[923]=true,[924]=true,[970]=true,
        [940]=true,[941]=true,[943]=true,[944]=true,[946]=true,[947]=true,
        [949]=true,[950]=true,[952]=true,[953]=true,[956]=true}
    local function applyMotionFilters(args)
        if not ready or not enabled or sdk.to_managed_object(args[2])~=h then return end
        local layer=sdk.to_int64(args[3])&0xffffffff
        if layer>0 and layer<0x80000000 then return end
        if h:get_WeaponHandling()~=owner then return end
        -- The sequence can be evaluated inside changeMotion, before play
        -- publishes its new run. Use the exact target during this call.
        local clip,level=flow.settingClip,flow.settingLevel
        if not clip then
            if layerRef:get_MotionBankID()~=20 then return end
            clip=layerRef:get_MotionID()
            if clip==mode then level=flow.run.riseLevel end
        end
        if not boostedClip[clip] then return end
        if boost>0 or (mode==920 and flow.liveFrame()) then
            for _,id in ipairs(boostIDs) do h:addMotionSequenceFilter(id,false,0) end
        end
        if level==2 then
            h:addMotionSequenceFilter(secondCharge,false,0)
        end
    end
    do
        -- Only this table places the native dodge check immediately after
        -- the dive. P23 is also called from other, unrelated action tables.
        local function entry(cls,name)
            local method=assert(sdk.find_type_definition(cls):get_method(name))
            local args=method:get_param_types()
            assert(not method:is_static() and #args==2 and
                   args[1]:get_full_name()=="ace.btable.cCommandWork" and
                   args[2]:get_full_name()=="ace.btable.cOperatorWork",name)
            return method
        end
        local jump=entry("app.Wp10_Export","table_20641528_9e20_1435_0ec8_55a0c62400fc")
        local pack="app.Wp10_Pack_Export"
        local dive=entry(pack,"table_b1c300de_b884_4b2b_bbd5_03fe29a3ca6f")
        local dodge=entry(pack,"table_bcd94b6f_e651_4bb6_b4ab_2e229347c988")
        local current
        sdk.hook(jump,function(args)
            if not ready or not enabled or reframework:is_drawing_ui() then return end
            guarded(function()
                local command=sdk.to_managed_object(args[3])
                if command:get_Character()~=h then return end
                current={command=command,operator=sdk.to_managed_object(args[4])}
                thread.get_hook_storage().igJump=current
            end)
        end,function(ret)
            if current==thread.get_hook_storage().igJump then current=nil end
            return ret
        end)
        sdk.hook(dive,function(args)
            if not current then return end
            guarded(function()
                if sdk.to_managed_object(args[3])~=current.command or
                   sdk.to_managed_object(args[4])~=current.operator then return end
                current.pack=sdk.to_managed_object(args[2])
                thread.get_hook_storage().igDodge=current
                current=nil
            end)
        end,function(ret)
            local work=thread.get_hook_storage().igDodge
            if not work or sdk.to_int64(ret)&0xff~=0 then return ret end
            -- Pass through prepare and normal execution alike. The game
            -- registers the command, checks stamina and issues 2/38 itself.
            guarded(function()
                if dodge:call(work.pack,work.command,work.operator) then ret=sdk.to_ptr(1) end
            end)
            return ret
        end)
    end
    -- Transfer only the final result of the immediately preceding dive.
    bind("app.cHunterWeaponHandlingBase","doBaseActionEnter",1,function(args)
        if ready and enabled and sdk.to_managed_object(args[2])==owner then
            flow.prevDiveParry,flow.diveParry=flow.diveParry,nil
        end
    end)
    bind("app.HunterCharacter","applyMotionFilter",1,applyMotionFilters)
    bind(pass.."cPassBase","doEnter",0,enter,restore)
    bind(pass.."cPassBase","doUpdate",0,update,restore)
    bind(pass.."cPassBase","exit",0,finish)
    bind("app.Wp10SubAction.cInsectAttack","doEnter",0,shortOrder,afterShort)
    bind("app.Wp10Insect","requestChangeAction",2,replaceFlight)
    bind("app.Wp10Insect","resetHitID",1,flightReset)
    bind("app.Wp10Insect.cWp10InsectMotionSupporter","setMotion",2,flightMotion)
    bind("app.Wp10Action.cBatonJDiveAttack","doUpdate",0,shootDive,afterDive)
    bind("app.Wp10Action.cBatonJDiveAttackLand","doUpdate",0,shootDive,afterDive)
    bind(pass.."cDiveAttack","doEnter",0,diveEnter,endFlightCall)
    bind(pass.."cDiveAttack","doUpdate",0,flightUpdate,endFlightCall)
    bind(pass.."cHit","doEnter",0,diveRecovery,flow.checkInsectLight)
    bind(pass.."cAirIdle","doEnter",0,diveRecovery,function()
        afterIdle()
        flow.checkInsectLight()
    end)
    bind(pass.."cAttackPenetrate","doEnter",0,tornadoEnter,endFlightCall)
    bind(pass.."cAttackPenetrate","doUpdate",0,tornadoUpdate,endFlightCall)
    bind("app.Wp10Insect","requestActiveAttackCol",1,activate,afterActivate)
    bind("app.Wp10Insect","requestChangePassAction",7,joint)
    bind("app.Wp10Action.cWp10BatonAttackBase","doUpdate",0,shoot,flow.finishRise)
end

-- One impulse per second clip, after the controller has resolved interruptions
-- and before updateCore checks the stand state. Only the local base layer owns it.
do
    local jumps={
        [924]={0.0,5.0,3.8,5.0},
        [941]={0.0,6.5,0.0,6.5},
        [944]={0.0,5.5,3.0,6.5},
        [947]={0.0,5.5,3.0,6.5},
        [950]={-1.0,6.5,3.0,8.0},
        [953]={1.0,6.5,3.0,8.0}
    }
    local function update()
        local fall=flow.spinFall
        local r=fall or flow.run
        local id=h:get_BaseActionController():get_CurrentActionID()
        if not id or sdk.get_native_field(id,AT,"_Category")~=2 or
           sdk.get_native_field(id,AT,"_Index")~=(fall and fall.host or hostIndex) or
           layerRef:get_MotionBankID()~=20 or layerRef:get_MotionID()~=(fall and fall.clip or mode) or
           flow.playArea(h)~=flow.area or h:get_WeaponHandling()~=owner then return end
        if fall or r.launched then
            h:toFly()
            return
        end
        if not r.originY then return end
        local axis=r.axis or flow.actor:get_Transform():get_AxisZ()
        local x,z=axis.x,axis.z
        local length=math.sqrt(x*x+z*z)
        assert(length>0 and length<math.huge,"Invalid jump heading")
        local j=jumps[mode]
        -- The previous implementation reused a managed parameter between
        -- attacks. Build, verify and consume this one in the same call.
        local param=assert(sdk.create_instance("app.cGravityJumpParam"))
        param:call(".ctor")
        param:set_field("_JumpVelocity",Vector3f.new(j[1],j[2],j[3]))
        param:set_field("_Gravity",j[4])
        param:set_field("_GravityRate",1.0)
        local v=param:get_field("_JumpVelocity")
        assert(v.x==j[1] and v.y==j[2] and math.abs(v.z-j[3])<0.0001 and
            param:get_field("_Gravity")==j[4] and param:get_field("_GravityRate")==1,"Jump parameter mismatch")
        r.launched=true
        h:toFly()
        h:call("shootBodyHunterAxis(app.cGravityJumpParam, via.vec3, System.Single)",param,Vector3f.new(x,0.0,z),-1.0)
        local speed=h:get_GravityVelocity()
        local timer=h:get_LandIgnoreTimer()
        local vx,vz=(j[1]*z+j[3]*x)/length,(j[3]*z-j[1]*x)/length
        -- The fourth old launch read back 141.42 horizontally. Reject a bad
        -- write here before the next gravity step can move the player.
        if not (math.abs(speed.x-vx)<0.001 and math.abs(speed.y-j[2])<0.001 and
                math.abs(speed.z-vz)<0.001 and timer>0) then
            h:get_field("_GravityController"):clearVelocity()
            stop(layerRef,("Jump velocity mismatch EX%d actual=%.4f,%.4f,%.4f timer=%.4f"):format(
                mode-900,speed.x,speed.y,speed.z,timer))
            return
        end
        if mode==924 then h:toFly() end
        note(("EX%d lift request y=%.4f v=%.4f,%.4f,%.4f timer=%.4f"):format(
            mode-900,r.originY,speed.x,speed.y,speed.z,timer))
    end
    -- execAction can switch hosts before the action update. Read the resulting
    -- action and motion together, including the second clip of the dive.
    local special={[908]=true,[923]=true,[924]=true,[956]=true,[957]=true,[970]=true}
    local nativeGuard={[267]=22,[268]=21,[350]=50,[351]=50,[352]=51,[358]=52}
    local armor=sdk.find_type_definition("app.HunterDef.STATUS_FLAG"):get_field("HYPER_ARMOR"):get_data(nil)
    assert(armor==8)
    local function defense(ctrl)
        local id=ctrl:get_CurrentActionID()
        if not id or sdk.get_native_field(id,AT,"_Category")~=2 or layerRef:get_MotionBankID()~=20 then return end
        local index=sdk.get_native_field(id,AT,"_Index")
        local clip=layerRef:get_MotionID()
        local fall=flow.spinFall
        if nativeGuard[clip]~=index and
           not (special[clip] and clip==mode and index==hostIndex) and
           not (fall and fall.source==924 and clip==fall.clip and index==fall.host) then return end
        if h:get_WeaponHandling()~=owner or flow.playArea(h)~=flow.area then return end

        -- cHunterStatus.update clears this nullable value. Retail applies it
        -- only with HYPER_ARMOR and gives the parry rate precedence.
        local status=h:get_HunterStatus()
        local rate=status:get_OverwriteHyperArmorDamageReduceRate()
        rate:set_field("_HasValue",true)
        rate:set_field("_Value",0.30)
        status:set_OverwriteHyperArmorDamageReduceRate(rate)
        if (clip==352 or clip==358) and flow.onParryHit and flow.onParrySuccess and flow.prevDiveParry==3 then
            h:onHunterStatusFlag(armor)
        end
    end

    local exec=assert(sdk.find_type_definition("ace.cActionController"):get_method("execAction"))
    assert(not exec:is_static() and #exec:get_param_types()==0)
    sdk.hook(exec,function(args)
        if not ready or not enabled or sdk.to_managed_object(args[2])~=flow.baseController then return end
        local st=thread.get_hook_storage()
        st.igBase=flow.baseController
        if mode==923 then st.igWindup=flow.run.id end
        if flying(mode) or flow.spinFall then st.igTakeoff=flow.spinFall or flow.run end
    end,function(ret)
        if not ready or not enabled then return ret end
        local st=thread.get_hook_storage()
        if not st.igBase or st.igBase~=flow.baseController or reframework:is_drawing_ui() then return ret end
        guarded(defense,st.igBase)
        if ready and (flying(mode) or flow.spinFall) and
           (st.igTakeoff==(flow.spinFall or flow.run) or
            mode==924 and st.igWindup and st.igWindup==flow.run.riseSource) then
            guarded(update)
        end
        return ret
    end)
end
-- Reuse the existing action-name text. Do not alter HUD visibility, input
-- graphics, action IDs, equipment, or the training damage history.
do
    local text={
        [12374]={"ブースト相殺大車輪", "Boosted Offset Spiral", "Spirale neutralisante d'ignition", "Spirale di reazione accelerata", "Boost: Gegenstoß-Spirale", "Espiral interceptora ignificada", "Сверхпарирующая спираль", "Wzmocniona przełamująca spirala", "Espiral Inibidora Ignescente", "부스트 상쇄대차륜", "增威消打大車輪", "增幅抵消大车轮", "دوران حلزوني مبطِل معزز", "Espiral compensada igniciada", "กงล้อปัดป้องเสริมพลัง"},
        [13536]={"猟虫連斬", "Kinsect Slash Combo", "Combo Attaque kinsecte", "Combo fendente kinsetto", "Kinsektenhieb-Combo", "Combo de tajo de kinsecto", "Комбо с ударом кинсекта", "Kombinacja cięć kinsekta", "Combo de Corte Kinseto", "사냥벌레 연참", "獵蟲連斬", "猎虫连斩", "ضربات متتالية لضربة كينسيكت", "Combo de tajo de kinsecto", "คอมโบฟันคินเซ็กต์"},
        [11141]={"操虫 【エキス採取】", "Kinsect: Harvest Extract", "Kinsecte : Extraction", "Kinsetto: estrazione", "Kinsekt: Extraktsammlung", "Kinsecto: Extracción", "Кинсект: сбор экстракта", "Kinsekt: zebranie ekstraktu", "Kinseto: Colher Extrato", "조충【진액 채취】", "操蟲【採集精華】", "操虫 【采集精华】", "حشرات كينسيكت: استخلاص الحصاد", "Kinsecto: Extracción", "คินเซ็กต์: เก็บสารสกัด"},
        [10456]={"飛円斬り", "Tornado Slash", "Tornade", "Fendente ciclone", "Tornadohieb", "Tajo remolino", "Удар-торнадо", "Cięcie tornada", "Corte Tornado", "비원베기", "飛圓斬", "飞圆斩", "ضربة قاطعة عاصفة", "Tajo remolino", "ฟันพายุหมุน"},
        [15894]={"飛天翔突", "Rising Leaping Strike", "Saut perçant ascendant", "Colpo in salto ascendente", "Aufsteigender Sturzschlag", "Ataque en salto ascendente", "Восходящий удар в прыжке", "Atak w górę z wyskoku", "Salto Perfurante Ascendente", "비천상돌", "飛天翔突", "飞天翔突", "ضربة واثبة لأعلى", "Ataque en salto ascendente", "ทะยานฟ้าจู่โจม"},
        [14422]={"飛天翔突", "Rising Leaping Strike", "Saut perçant ascendant", "Colpo in salto ascendente", "Aufsteigender Sturzschlag", "Ataque en salto ascendente", "Восходящий удар в прыжке", "Atak w górę z wyskoku", "Salto Perfurante Ascendente", "비천상돌", "飛天翔突", "飞天翔突", "ضربة واثبة لأعلى", "Ataque en salto ascendente", "ทะยานฟ้าจู่โจม"},
        [25885]={"操虫 【印当てⅠ】", "Kinsect: Mark Target I", "Kinsecte : Marquage de cible I", "Kinsetto: marchia bersaglio I", "Kinsekt: Ziel markieren I", "Kinsecto: Marcar objetivo I", "Кинсект: отметка цели I", "Kinsekt: oznaczenie celu I", "Kinseto: Marcar Alvo I", "조충【마크 명중Ⅰ】", "操蟲【標上印記Ⅰ】", "操虫 【虫印标记Ⅰ】", "حشرات كينسيكت: تحديد الهدف 1", "Kinsecto: Marcar objetivo I", "คินเซ็กต์: ชี้เป้า I"},
        [30212]={"操虫 【印当てⅡ】", "Kinsect: Mark Target II", "Kinsecte : Marquage de cible II", "Kinsetto: marchia bersaglio II", "Kinsekt: Ziel markieren II", "Kinsecto: Marcar objetivo II", "Кинсект: отметка цели II", "Kinsekt: oznaczenie celu II", "Kinseto: Marcar Alvo II", "조충【마크 명중Ⅱ】", "操蟲【標上印記Ⅱ】", "操虫 【虫印标记Ⅱ】", "حشرات كينسيكت: تحديد الهدف 2", "Kinsecto: Marcar objetivo II", "คินเซ็กต์: ชี้เป้า II"},
        [18386]={"飛円反転斬", "Inverted Tornado Slash", "Tornade inversée", "Fendente ciclone invertito", "Invertierter Tornadohieb", "Tajo remolino inverso", "Обратный удар-торнадо", "Odwrócone cięcie tornada", "Corte Tornado Invertido", "비원반전참", "飛圓反旋斬", "飞圆反旋斩", "ضربة قاطعة عاصفة معكوسة", "Tajo remolino invertido", "ฟันพายุหมุนหวนกลับ"},
        [30312]={"強化急襲斬り", "Strong Descending Slash", "Attaque descendante puissante", "Fendente calante forte", "Starker Sinkender Hieb", "Tajo descendente fuerte", "Мощный нисходящий удар", "Silne opadające cięcie", "Corte Descendente Forte", "강화 급습 베기", "強化急襲斬", "强化急袭斩", "ضربة قاطعة قوية لأسفل", "Tajo descendente fuerte", "หมุนตัวฟันลงรุนแรง"},
        [5083]={"急襲斬り", "Descending Slash", "Attaque descendante", "Fendente calante", "Sinkender Hieb", "Tajo descendente", "Нисходящий удар", "Opadające cięcie", "Corte Descendente", "급습 베기", "急襲斬", "急袭斩", "ضربة قاطعة لأسفل", "Tajo descendente", "หมุนตัวฟันลง"},
        [9764]={"移動連斬", "Sidestep Slash Combo", "Combo Attaque surprise", "Combo taglio laterale", "Seitwärtsschritthieb-Combo", "Combo de tajo con paso lateral", "Комбо ударов с шагом в сторону", "Kombinacja cięć z uskokiem", "Combo de Corte Avançado Lateral", "이동 연참", "移動連斬", "移动连斩", "مزيج ضربة قاطعة مع خطوة جانبية", "Combo de tajo con paso lateral", "คอมโบฟันหลบฉาก"},
    }
    local actions={
        [908]=12374,[910]=13536,[915]=11141,[916]=11141,[920]=10456,
        [930]=25885,[931]=30212,[932]=25885,[933]=25885,[934]=25885,
        [956]=30312,[957]=5083,[962]=9764,[971]=30212,[972]=30212
    }
    for launch,air in pairs(launches) do actions[launch],actions[air]=18386,18386 end
    local language=assert(sdk.find_type_definition("app.OptionUtil"):get_method("getTextLanguage()"))
    -- The retail signal has no Gauge_RED. Attach one independent text element
    -- to it so its parent still owns visibility, layout and HUD scaling.
    local template,timer,screenId,failed
    local function detach()
        template=nil
        if timer then
            timer:remove()
            timer,screenId=nil,nil
        end
    end
    if re.on_script_reset then re.on_script_reset(detach) end
    local function updateTimer(ptr)
        local wait=flow.redWait
        if not (ready and enabled and wait) then detach();return end
        local screen=sdk.to_managed_object(ptr)
        if screen:get_field("_WeaponHandling")~=owner then return end
        local id=screen:get_address()
        if timer and screenId~=id then detach();return end
        if not timer then
            if not template then return end
            local signal=screen:get_field("_GUI"):get_View()
            for part in ("RootWindow/PNL_All/PNL_Scale/PNL_Pat00/PNL_Signal/PNL_Signal1"):gmatch("[^/]+") do
                signal=assert(signal:call("getObject(System.String)",part),part)
            end
            timer=assert(template:duplicate("IGGround_RedSeconds"))
            template=nil
            screenId=id
            if timer:get_Parent() then timer:remove() end
            timer:set_ControlPoint(5)
            timer:set_PageAlignment(5)
            timer:set_LetterAlignment(5)
            timer:set_Position(Vector3f.new(0,32,0))
            local size=timer:get_FontSize()
            size.w,size.h=20,20
            timer:set_FontSize(size)
            assert(signal:addChild(timer),"Cannot attach red timer")
            timer:set_Visible(true)
        end
        timer:set_Message(("%.1fs"):format(wait.remaining))
    end
    function flow.redPanel(ptr)
        if failed or not (flow.redWait or timer or template) then return end
        local ok,err=pcall(updateTimer,ptr)
        if not ok then
            failed=true
            log.info("[IG25] Red HUD disabled "..tostring(err))
            detach()
        end
    end
    local last,original,shown
    local function update(panel)
        local parts=panel:get_field("_PlayerActionViewParts")
        if not parts then return end
        local label=parts:get_field("_Name")
        if not label then return end
        if flow.redWait and not timer and not failed then template=label end
        local id=label:get_address()
        local current=label:get_Message()
        if last~=id or current~=shown then
            -- The game has redrawn this field. Never restore over its new text.
            last,original,shown=nil,nil,nil
        end
        local action
        if ready and enabled and seen and bank==20 and mode==mid and parts:get_IsVisibleActionName() then
            action=actions[mode]
            if mode==923 or mode==924 or mode==970 then action=boost>0 and 14422 or 15894 end
        end
        if action then
            local lang=language:call(nil)
            if lang<0 or lang>=15 then return end
            local name=text[action][lang+1]
            local b=not queued and lights and route("b")
            local pair=not queued and route("pair")
            if b and (b[4]=="finish" or b[4]=="markB") then
                name=name..(flow.mouseLabels and (lang==11 and " → 右键 " or " → RMB ") or " → B ")..text[18386][lang+1]
            elseif pair then
                local target=pair[4]
                local nextName=target=="rise" and (boost>0 and 14422 or 15894) or actions[target]
                if nextName then name=name..(flow.mouseLabels and (lang==11 and " → 左键+右键 " or " → LMB+RMB ") or " → Y+B ")..text[nextName][lang+1] end
            end
            if current~=name then
                if not last then last,original=id,current end
                label:set_Message(name)
                shown=name
                if flow.run and not flow.run.guideShown then
                    flow.run.guideShown=true
                    note(("Action guide %d clip=%d lang=%d"):format(action,mode,lang))
                end
            end
        elseif last then
            label:set_Message(original)
            last,original,shown=nil,nil,nil
        end
    end
    -- Keep a UI binding failure isolated from the weapon controller.
    local running=true
    local method=assert(sdk.find_type_definition("app.GUI020014"):get_method("guiHudUpdate"))
    sdk.hook(method,function(args)
        local needsLabel=flow.redWait and not timer and not failed
        if running and (last or (ready and enabled and (mode or needsLabel))) then
            thread.get_hook_storage().igGuide=args[2]
        end
    end,function(ret)
        local storage=thread.get_hook_storage()
        local ptr=storage.igGuide
        storage.igGuide=nil
        if ptr then
            local ok,err=pcall(update,sdk.to_managed_object(ptr))
            if not ok then
                running=false
                log.info("[IG25] Native action-name binding disabled: "..tostring(err))
            end
        end
        return ret
    end)
end
-- GUI025000 has no retail controller. Drive its native view from the same
-- gauge and timer as the weapon. GUI020027 is the retail kinsect HUD.
flow.boostHud=true
function flow.bindBoostPanel()
    local visible,object,gui,params,phase,prior,extensions,hit,scar,drawValues
    local go=assert(sdk.find_type_definition("via.GameObject"))
    local create=assert(go:get_method("create(System.String)"))
    local destroy=assert(go:get_method("destroy(via.GameObject)"))
    local function clear()
        if object and object:get_Valid() then destroy:call(nil,object) end
        object,gui,params,phase,drawValues=nil,nil,nil,nil,nil
    end
    -- GUI025000's delayed values and controller guides belong to this panel.
    -- Combat always consumes the underlying gauge and remaining time.
    local function child(node,path)
        for part in path:gmatch("[^/]+") do
            node=assert(node:call("getObject(System.String)",part),"Missing boost control "..part)
        end
        return node
    end

    local function bindKeys(view)
        local guides=child(view,"RootWindow/PNL_All/PNL_Scale/PNL_Pat00/PNL_Guide")
        local padIcons=assert(sdk.find_type_definition("app.GUIIconPad.ICON"))
        local keyIcons=assert(sdk.find_type_definition("app.GUIIconMkb.ICON"))
        local device=assert(sdk.find_type_definition("ace.GUIDef.INPUT_DEVICE"))
        local pad=device:get_field("PAD"):get_data(nil)
        local keyboard=device:get_field("KEYBOARD"):get_data(nil)
        local mouse=device:get_field("MOUSE"):get_data(nil)
        local function show(item,on)
            item:set_Visible(on)
            item:set_ForceInvisible(not on)
        end
        local function row(n,buttons,names,key)
            local group="PNL_Guide0"..n
            local panel=child(guides,group.."/"..group.."_LChange")
            show(child(panel,"PNL_Text0"..n),false)
            local keys=child(panel,"PNL_GuideButtons0"..buttons)
            local slots={}
            for i,label in ipairs(names) do
                local slot=child(keys,"PNL_ref_Key_S0"..(i-1))
                local icon=child(slot,"PNL_Icon00")
                show(child(icon,"tex_on00"),false)
                local t={slot=slot,texture=child(icon,"tex_key00"),pad=padIcons:get_field(label):get_data(nil)}
                if i==1 then
                    t.keyboard=keyIcons:get_field(key):get_data(nil)
                else
                    t.plus=child(keys,i==2 and "PNL_ref_Key_S_add" or "PNL_ref_Key_S_add1")
                    local symbols=child(t.plus,"PNL_Icon00")
                    show(child(symbols,"tex_plus"),true)
                    show(child(symbols,"txt_or"),false)
                    show(child(symbols,"tex_twoway"),false)
                end
                slots[i]=t
            end
            return function(controller,seq)
                for i,t in ipairs(slots) do
                    show(t.slot,controller or i==1)
                    if t.plus then show(t.plus,controller) end
                    if controller or i==1 then
                        t.texture:set_UVSequenceNo(seq)
                        t.texture:set_UVPatternNo(controller and t.pad or t.keyboard)
                    end
                end
            end
        end
        local activate=row(0,0,{"L3","R3"},"KB_G")
        local attack=row(1,2,{"R1","R_UP","R_RIGHT"},"KB_Z")
        local sequence,lastDevice,on,action
        return function()
            local manager=assert(sdk.get_managed_singleton("app.GUIManager"))
            local input=manager:get_LastInputDeviceIgnoreMouseMove()
            local controller=input==pad
            local available=controller or input==keyboard or input==mouse
            if available then
                local seq=manager:convertFuncToIconUVSequence(input)
                if seq~=sequence or input~=lastDevice then
                    activate(controller,seq)
                    attack(controller,seq)
                    sequence,lastDevice=seq,input
                end
            end
            local sticks=available and flow.stickGuide()
            local wheel=available and route("boost")~=nil
            if on~=sticks then
                params.State_Guide00:set_ValueState(sticks and "FADE_IN" or "FADE_OUT")
                on=sticks
            end
            if action~=wheel then
                params.State_Guide01:set_ValueState(wheel and "FADE_IN" or "FADE_OUT")
                action=wheel
            end
        end
    end

    local function bindValues()
        local delay=assert(params.Time_Gauge:get_ValueFloat())
        local function slider(value)
            local native=assert(sdk.create_instance("app.WeaponGUIHudBase.cGaugeValue"))
            native:call(".ctor")
            native:init(delay,value)
            return native
        end
        local energy=slider(gauge)
        local function percent()
            return 100*math.max(0,boost)/gain.limit
        end
        local time=slider(percent())
        local view=assert(gui:get_View())
        local root="RootWindow/PNL_All/PNL_Scale/PNL_Pat00/"
        local consume=child(view,params.Path_State_Consume:get_ValueString())
        local recovery=child(view,root.."PNL_GaugeAll/PNL_GaugeMain/PNL_GaugeParts00/PNL_GaugeMain00/PNL_BoostHeal")
        local extension=child(view,root.."PNL_Symbol/PNL_TimerHeal")
        local function pulse(control,state,clip)
            if clip=="HEAL" and control:get_PlayState()~="DEFAULT" then return end
            control:set_PlayFrame(0.0)
            state:set_ValueState(clip)
        end
        local drawKeys
        local function keys()
            if not drawKeys then drawKeys=bindKeys(view) end
            drawKeys()
        end
        return function()
            local dt=flow.actor:get_Transform():get_DeltaTime()/60
            energy:setTargetValue(gauge)
            time:setTargetValue(percent())
            energy:update(dt)
            time:update(dt)
            local timer=time:get_Value()
            params.Gauge_Current:set_ValueFloat(energy:get_Value())
            params.Gauge_Timer:set_ValueFloat(timer)
            local nextPhase=flow.boosting() and "BOOST" or gauge>=cost and "ACTIVE" or "CHARGE"
            if phase then
                if gauge<prior then pulse(consume,params.State_Consume,"CONSUME") end
                if gain.extensions>extensions then pulse(extension,params.State_TimerHeal,"HEAL") end
                if gauge>prior and (hit~=gain.hitUntil or scar~=gain.scarUntil) then
                    pulse(recovery,params.State_GaugeHeal,"HEAL")
                end
            end
            if phase~=nextPhase then
                params.State_GaugeMode:set_ValueState(phase and "TO"..nextPhase or nextPhase)
                phase=nextPhase
                log.info(("[IG25] Boost HUD %s gauge=%.2f timer=%.2f"):format(phase,gauge,timer))
            end
            prior,extensions,hit,scar=gauge,gain.extensions,gain.hitUntil,gain.scarUntil
            if keys then
                local ok,result=pcall(keys)
                if not ok then
                    log.info("[IG25] Boost guides disabled "..tostring(result))
                    params.State_Guide00:set_ValueState("DISABLE")
                    params.State_Guide01:set_ValueState("DISABLE")
                    keys=nil
                end
            end
        end
    end

    local function update()
        local show=visible and flow.boostHud and enabled and ready
        visible=false
        if object and not object:get_Valid() then clear() end
        if not show then
            if object then
                if not h or not enabled or not flow.boostHud then clear()
                else object:set_DrawSelf(false) end
            end
            return
        end
        if not object then
            local resource=assert(sdk.create_resource("via.gui.GUIResource","GUI/ui020000/ui025000/ui025000.gui"),
                                  "IGBoostHUD.pak missing GUI025000")
            local holder=assert(resource:create_holder("via.gui.GUIResourceHolder"))
            object=assert(create:call(nil,"IGGround_BoostHUD"))
            object:set_DrawSelf(false)
            gui=assert(object:call("createComponent(System.Type)",sdk.typeof("via.gui.GUI")))
            gui:set_RenderOutputID(1)
            gui:set_RenderTargetClear(true)
            gui:set_Asset(holder)
            log.info("[IG25] Boost HUD loading GUI025000")
        end
        if not gui:get_Ready() then return end
        if not params then
            params={}
            for _,name in ipairs({"Gauge_Max","Gauge_Threshold","Gauge_Current","Gauge_Timer",
                    "State_GaugeMode","State_All","State_Guide00","State_Guide01",
                    "State_GaugeHeal","State_TimerHeal","State_Consume","Num_AddTimer","Time_Gauge","Path_State_Consume"}) do
                params[name]=assert(gui:call("findParameterVariable(System.String)",name),name)
            end
            params.Gauge_Max:set_ValueFloat(600)
            params.Gauge_Threshold:set_ValueFloat(cost)
            -- IG has one main timer. Do not show the authoring preview's two
            -- secondary timers or its unbound action-guide button placeholders.
            params.Num_AddTimer:set_ValueUnsignedInt(0)
            params.State_Guide00:set_ValueState("DISABLE")
            params.State_Guide01:set_ValueState("DISABLE")
            params.State_All:set_ValueState("SELECT")
            drawValues=bindValues()
            log.info("[IG25] Boost HUD bound GUI025000")
        end
        drawValues()
        object:set_DrawSelf(true)
    end
    re.on_script_reset(clear)
    local fn=assert(sdk.find_type_definition("app.GUI020027"):get_method("weaponGUIHudVisibleUpdate"))
    sdk.hook(fn,function(args) visible=true;flow.redPanel(args[2]) end,function(ret) return ret end)
    re.on_pre_application_entry("UpdateBehavior",function()
        if flow.boostHudError then return end
        local ok,why=pcall(update)
        if not ok then
            flow.boostHudError=tostring(why)
            log.info("[IG25] Boost HUD disabled "..flow.boostHudError)
            clear()
        end
    end)
end
do
    local ok,why=pcall(flow.bindBoostPanel)
    if not ok then
        flow.boostHudError=tostring(why)
        log.info("[IG25] Boost HUD disabled "..flow.boostHudError)
    end
end
re.on_frame(function()
    meter.seq=meter.seq+1
    guarded(tick)
    flow.dustTick()
    guarded(flow.flightTick)
    guarded(flow.checkInsectLight)
    if flow.area=="training" then pollPanel() end
    local gate=ready and ("armed "..flow.area) or status
    if gate~=lastGate then
        lastGate=gate
        log.info("[IG25] Gate "..gate.." | "..status)
    end
    if ready and enabled and hud and draw and draw.text then
        local prompt=mode and ("EX "..(mode-900).."  "..math.floor(frame).."f") or "RB+Y+B"
        if flying(mode) then prompt=prompt..(flow.run.lift and "  Air" or flow.run.launched and "  Takeoff" or "  Ground only") end
        if queued and queued.waitB and not queued.released then
            prompt=prompt.."  B held"
        elseif queued and queued.key=="groundCharge" then
            prompt=prompt..(queued.rule[4]=="rise" and "  queued rise" or "  queued hold")
        elseif queued then
            prompt=prompt.."  queued "..queued.key
        elseif mode and seen and edges[mode] then
            local hints={}
            for _,key in ipairs({"y","b","pair","boost"}) do
                if route(key) then hints[#hints+1]=({y="Y",b="B",pair="Y+B",boost="RB+Y+B"})[key] end
            end
            if #hints>0 then prompt=prompt.."  > "..table.concat(hints," / ") end
        elseif not mode and not expect then
            if route("pair") then prompt=prompt.." / Y+B" end
            if route("b") then prompt=prompt.." / tap B" end
        end
        if not mode and not expect and cool>=0 then prompt=string.format("Boost cooldown %.1fs",cool)
        elseif sheathed() and not expect and gauge>=cost then prompt="Sheathed: RB+Y+B"
        elseif not mode and not expect and gauge<cost then
            prompt=route("pair") and "Y+B | Boost needs 200" or "Boost needs 200"
        end
        local order=flow.order()
        if pierce.enabled and order and seen and mask.RT and frame>=order[1] and frame<order[3] and not queued and not expect then
            prompt=prompt.." | RT+Y"
        end
        local window=mark.enabled and mask.RT and markWindow()
        if window and frame>=window[1] and frame<window[3] and not queued and not expect then
            prompt=prompt..(mark.tap and " | RT queued" or " | tap RT")
        end
        if flow.passiveWindow() then prompt=prompt.." | RB boost" end
        if flow.mouseLabels then
            prompt=prompt:gsub("RB%+Y%+B","Z"):gsub("Y%+B","LMB+RMB"):gsub("RT%+Y","R+LMB")
                :gsub("%f[%w]RT%f[%W]","R"):gsub("RB boost","Shift / G boost")
                :gsub("%f[%w]Y%f[%W]","LMB"):gsub("%f[%w]B%f[%W]","RMB")
        end
        local extract=lights and "Triple ON" or red and "Red ON" or "Triple OFF"
        if flow.redWait then extract=extract..string.format(" | Red %.1fs",flow.redWait.remaining) end
        if flow.run and flow.run.lastParry then
            prompt=prompt.." | "..(flow.run.parryWon and "SUCCESS" or flow.parryNames[flow.run.lastParry])
        end
        pcall(draw.text,string.format("IG 0.4.12 | Gauge %d/600 (%d) | %s | %s | Boost %.1fs",math.floor(gauge),math.floor(gauge/cost),prompt,extract,math.max(0,boost)),32,115,0xFFFFFFFF)
        if flow.area=="field" or gain.enabled then
            local now=os.clock()
            if gain.hitLabel and now<gain.hitUntil then pcall(draw.text,gain.hitLabel,32,141,0xFFFFFFFF) end
            if gain.scarLabel and now<gain.scarUntil then pcall(draw.text,gain.scarLabel,32,166,0xFFFFFFFF) end
        end
    end
end)
re.on_draw_ui(function()
    if imgui.tree_node("IG Ascend 0.4.12") then
        local _,v=imgui.checkbox("Enable controller and keyboard/mouse routes",enabled);enabled=v
        if flow.keyError then imgui.text("Keyboard/mouse disabled. See log.")
        else imgui.text("Z: boost action   G: activate boost   R: mark   LMB+RMB / Mouse 5: dual attack") end
        _,flow.nativeHolds=imgui.checkbox("Use retail hold actions",flow.nativeHolds)
        if flow.riseHook then _,flow.riseRates=imgui.checkbox("Rising attack charge and step rates",flow.riseRates) end
        _,flow.smooth=imgui.checkbox("Source motion blends",flow.smooth)
        imgui.text("IGGallery uses native weapon effects, camera and vibration tracks")
        _,feedback.observe=imgui.checkbox("Log hit feedback",feedback.observe)
        if not feedback.observe and feedback.slow then
            stopSpan("disabled");feedback.slow=false;feedback.low=nil
        end
        _,pierce.enabled=imgui.checkbox("Boosted pierce (tornado)",pierce.enabled)
        if flow.dustError then imgui.text("Kinsect dust unavailable. See log.")
        else _,pierce.powder=imgui.checkbox("Boosted pierce dust (retail clouds)",pierce.powder) end
        if not flow.dustError then _,pierce.burst=imgui.checkbox("Nearby dust ignition and local hit rules",pierce.burst) end
        if not flow.dustError then _,pierce.stack=imgui.checkbox("Kinsect dust levels (auto and pierce)",pierce.stack) end
        _,mark.enabled=imgui.checkbox("Directional marking and RT follow-up",mark.enabled)
        _,flow.boostHud=imgui.checkbox("Native boost gauge",flow.boostHud)
        if flow.boostHudError then imgui.text("Boost HUD unavailable. See log.") end
        _,hud=imgui.checkbox("IG debug text",hud)
        _,recallEnabled=imgui.checkbox("Kinsect recall (idle only)",recallEnabled)
        if flow.area=="training" then
            _,gain.enabled=imgui.checkbox("Training meter: hit and raw wound gains",gain.enabled)
            _,fast=imgui.checkbox("Practice: refill after recovery",fast)
        end
        imgui.text(status);imgui.text(filter.." | "..last)
        imgui.text("RB+Y+B: boost. Boosted Y+B: red EX57, triple EX56.")
        imgui.text("Mid-action boost during spin or charged slash | RB or L3+R3")
        imgui.text("Cost 200 per charge | "..math.floor(gauge).." / 600 | AttackPost "..hits)
        if flow.area=="training" and imgui.button("Refill training gauge") and not mode and not expect then gauge=600;note("Manual refill") end
        imgui.text(string.format("Gauge %.3f | extensions %d/3 | wound source %s",gauge,gain.extensions,gain.key and "ready" or "unavailable"))
        if flow.area=="training" then
            imgui.text(meter.label)
            imgui.text("Panel totals include other hits. No scripted damage.")
        end
        imgui.tree_pop()
    end
end)
note("0.4.12 ready | training + field | Y "..tostring(mask.Y).." B "..tostring(mask.B).." RB "..tostring(mask.RB).." RT "..tostring(mask.RT))
if flow.dustError then note("Dust unavailable "..flow.dustError) end
if flow.reserveError then note(flow.reserveError) end
if not mask.RT then note("RT unavailable") end
log.info("[IG25] Feedback ready nativeTracks=true stop="..tostring(stopHookOK))
note("Support holdEvents="..tostring(flow.onParryHit).."/"..tostring(flow.onParrySuccess)..
    " flight=rise+spin padHooks="..feedback.padHooks)
if not okPierce then note("Pierce order unavailable "..tostring(orderError)) end
log.info("[IG25] Meter sources hit="..(okHit and "ready" or "unavailable").." raw-scar="..(gain.makeKey and "ready" or "unavailable"))
