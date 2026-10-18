if EUI_CLIENT_BLOCKED then return end
-- Class cues (Core: the engine and the cues several classes share; CLASS_KITS_2026-10-06.md engines
-- E5, E6, E7). F1.4 (2026-10-08, AGENTS.md P8): the cues of one class live in that class's file and
-- plug in through C.RegisterFeature: the warrior stance hint (ClassWarrior.lua), Slice and Dice and
-- Venom (ClassRogue.lua), the Judgement cue (ClassPaladin.lua). Same settings keys and rows.
-- Player, 2026-10-06: "a behind target indicator ... similar to our range indicator it should
-- show when infront when behind the target with two colours". Forever has no facing API for
-- NPCs, so the Behind indicator is evidence-based:
--   FRONT   the target is targeting you (mobs face what they attack), or "must be behind" fired;
--   BEHIND  a behind-only ability (Backstab, Ambush, Garrote, Shred, Ravage) just succeeded;
--   LIKELY  optional: the target attacks someone else;
--   neutral otherwise. Evidence holds for a set time and resets on target / target's target change.
-- Also: state cues from UI_ERROR_MESSAGE (matched by GetGameMessageInfo names, then by the
-- client's own GlobalStrings text), a stealth / Prowl opener cue, reactive ability glows
-- (Overpower, Revenge, Execute, Victory Rush, Riposte) in Ellesmere's proc glow style, the Forever
-- proc glows, and an energy tick spark.
-- Every feature is off by default, class gated, registers events only while on, coalesces its
-- checks (C_Timer.After(0)) and runs a timer only while something counts down. Nothing is cast.
-- Runtime (audit Batch 2b P6, 2026-10-07): events through the Bootstrap kit's hub (key 'classCues'),
-- the melee and opener polls and the energy spark on the kit's shared timers, settings validated
-- once (NS.Settings), the reactive and proc glows on the shared button glow path (ActionButtons.lua).
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
-- Published as NS.ClassCues only at the end, once C.kit is set (F8.RR-01, readiness F1 SAFE RS-04): a load
-- error in between leaves no half engine for the class files, which return on a missing NS.ClassCues.
local C={}

-------------------------------------------------------------------------------
-- Guarded reads.
-------------------------------------------------------------------------------
local function Plain(v) return not (issecretvalue and issecretvalue(v)) end
local function Number(v) return Plain(v) and type(v)=='number' and v==v and v>-math.huge and v<math.huge end
local function Text(v) return Plain(v) and type(v)=='string' and v~='' end
local function Table(v) return Plain(v) and type(v)=='table' end
local function Read(fn,...)
    if type(fn)~='function' then return end
    local ok,a,b,c,d=pcall(fn,...)
    if ok and Plain(a) then return a,Plain(b) and b or nil,Plain(c) and c or nil,Plain(d) and d or nil end
end
-- R3-5 (/fdk all, live 70338): in combat the client restricts auras for addon code. A by-name read
-- then returns nothing for a restricted aura (RequiresNonSecretAura), so nothing is "unknown", not
-- "missing", while C_Secrets.ShouldAurasBeSecret() holds, unless the spell (an id, or every id of
-- a list) is flagged readable (ShouldSpellAuraBeSecret). No C_Secrets: no restriction.
local function AuraHidden(ids)
    local S=C_Secrets
    if type(S)~='table' or type(S.ShouldAurasBeSecret)~='function' or Read(S.ShouldAurasBeSecret)==false then return false end
    local one=S.ShouldSpellAuraBeSecret
    if type(ids)=='number' then return Read(one,ids)~=false end
    if type(ids)~='table' or type(one)~='function' then return true end
    for i=1,#ids do if Read(one,ids[i])~=false then return true end end
    return #ids==0
end
local function Now() local n=Read(_G.GetTime);return Number(n) and n or 0 end
local function Class() local _,c=Read(_G.UnitClass,'player');return c end
C.Class=Class
local function SpellName(id)
    if not Number(id) then return end
    local n=Read(C_Spell and C_Spell.GetSpellName,id)
    return Text(n) and n or nil
end
local function SpellIcon(id) local t=Read(C_Spell and C_Spell.GetSpellTexture,id);return (Number(t) or Text(t)) and t or nil end
-- Any rank (F4.SC-09): the kit's NS.SpellKnown (C_Spell.GetSpellInfo(name) gives the highest learned rank).
local function Known(id) return NS.SpellKnown(id) end
C.Known=Known
local function Yes(v) return Plain(v) and v==true end
local function HostileTarget()
    return Yes(Read(_G.UnitExists,'target')) and Yes(Read(_G.UnitCanAttack,'player','target')) and Read(_G.UnitIsDead,'target')==false
end
local combatFlag
local function InCombat()
    if combatFlag~=nil then return combatFlag end
    return Yes(Read(_G.UnitAffectingCombat,'player')) or Yes(Read(_G.InCombatLockdown))
end
local function After(delay,fn) if C_Timer and C_Timer.After then C_Timer.After(delay,fn) return true end end
-- Target health fraction, only when readable (UnitHealth may return secrets).
local function TargetHealth()
    local hp,max=Read(_G.UnitHealth,'target'),Read(_G.UnitHealthMax,'target')
    if Number(hp) and Number(max) and max>0 and hp>0 then return hp/max end
end
-- Solo: readably not in a group and not in an instance (unreadable counts as grouped).
local function Solo()
    local inside=Read(_G.IsInInstance)
    return Read(_G.IsInGroup)==false and inside==false
end

-------------------------------------------------------------------------------
-- Settings: three profile keys, validated on every read.
-------------------------------------------------------------------------------
local SOUNDS={none=true,raid=true,alarm=true,ready=true,tick=true}
local SOUND_VALUES={none='None',raid='Raid Warning',alarm='Alarm',ready='Ready Check',tick='Tick'}
local SOUND_ORDER={'none','raid','alarm','ready','tick'}
local SPEC={
    behindIndicator={
        DEFAULTS={enabled=false,likely=false,hold=3,sound='none',text=true,shape='block',width=60,height=16,opacity=.95,fontSize=11,
            meleeOnly=false,combatOnly=false,labelBehind='BEHIND',labelFront='FRONT',labelLikely='LIKELY',labelNeutral='',
            -- Style kit (polish round 2026-10-06); defaults are the old look: no border, theme outline.
            borderSize=0,outline='theme'},
        CHOICES={sound=SOUNDS,shape={block=true,bar=true,text=true},outline={theme=true,outline=true,thick=true,none=true}},
        LIMITS={hold={1,10},width={16,200},height={4,40},opacity={.1,1},fontSize={8,20},borderSize={0,4}}},
    classCues={
        DEFAULTS={stealth=false,stance=false,form=false,behindError=false,hold=1.5,sound='none',aboveCharacter=false,
            opener=false,openerRogue='garrote',openerDruid='ravage',
            reactive=false,overpower=true,revenge=true,execute=true,victoryRush=true,riposte=true,stanceHint=false,
            snd=false,sndWarn=3,sndPoints=2,
            -- Forever Proc Glow (matrix X02 / coverage gap G6, agent M): off; each proc on once it is.
            procGlow=false,cutthroat=true,maelstrom=true,maelstromStacks=5,heatingUp=true,heatingUpStacks=3,fingersOfFrost=true,
            missileBarrage=true,nightfall=true,decimation=true,infusionOfLight=true,eclipse=true,
            -- Venom Cue (coverage audit G5, agent R): the Slice and Dice engine for Forever's Venom.
            venom=false,venomWarn=3,venomPoints=2,
            -- Judgement Cue (coverage audit G9, agent R): your Judgement on your target, paladin only.
            judge=false,judgeWarn=5,judgeMissing=true},
        CHOICES={sound=SOUNDS,openerRogue={garrote=true,cheap=true},openerDruid={ravage=true,pounce=true}},
        LIMITS={hold={.5,5},sndWarn={1,10},sndPoints={1,5},maelstromStacks={1,5},heatingUpStacks={1,3},
            venomWarn={1,10},venomPoints={1,5},judgeWarn={1,15}}},
    energyTick={
        DEFAULTS={enabled=false,place='power',width=2,opacity=1,barWidth=120,barHeight=6,borderSize=0,barOpacity=.8},
        CHOICES={place={power=true,standalone=true}},
        LIMITS={width={1,6},opacity={.1,1},barWidth={40,300},barHeight={2,20},borderSize={0,4},barOpacity={0,1}}},
}
local POINTS={CENTER=true,TOP=true,BOTTOM=true,LEFT=true,RIGHT=true,TOPLEFT=true,TOPRIGHT=true,BOTTOMLEFT=true,BOTTOMRIGHT=true}
local function ValidLabel(x) return Plain(x) and type(x)=='string' and #x<=24 and not x:find('|',1,true) end
local function ValidColour(c) return Table(c) and Number(c[1]) and Number(c[2]) and Number(c[3]) and c[1]>=0 and c[1]<=1 and c[2]>=0 and c[2]<=1 and c[3]>=0 and c[3]<=1 end
local function ValidPosition(p) return Table(p) and Text(p.point) and POINTS[p.point] and Text(p.relPoint) and POINTS[p.relPoint] and Number(p.x) and Number(p.y) end
-- Validated once per profile revision (C27, NS.Settings): defaults read through the kit's
-- metatable; a wrong type, an out-of-range number, an unknown choice or a bad label drops back to
-- its default.
local VALIDATORS={}
for key,spec in pairs(SPEC) do
    VALIDATORS[key]=function(s)
        for k,v in pairs(spec.DEFAULTS) do
            local x=rawget(s,k)
            if x~=nil then
                local bad
                if spec.LIMITS[k] then bad=not Number(x) or x<spec.LIMITS[k][1] or x>spec.LIMITS[k][2]
                elseif spec.CHOICES[k] then bad=not Text(x) or not spec.CHOICES[k][x]
                elseif type(v)=='string' then bad=not ValidLabel(x)
                elseif type(v)=='boolean' then bad=not Plain(x) end
                if bad then s[k]=nil end
            end
        end
        if s.colors~=nil and not Table(s.colors) then s.colors=nil end
        if s.position~=nil and not ValidPosition(s.position) then s.position=nil end
        -- In Front Glow (patch 2 B6, agent M): None until a style is picked; set once, so a chosen
        -- Match Action Bars (frontGlowMatch=nil) sticks.
        if key=='behindIndicator' and s.frontGlowType==nil then s.frontGlowMatch=false;s.frontGlowType=0 end
    end
end
local function Settings(key) return NS.Settings(key,SPEC[key].DEFAULTS,VALIDATORS[key]) end
function NS.EllesmereBehindSettings() return Settings('behindIndicator') end
function NS.EllesmereClassCueSettings() return Settings('classCues') end
function NS.EllesmereEnergyTickSettings() return Settings('energyTick') end
C.SPEC=SPEC

-- Colours: per-element overrides, else the NS.Colours token, else the shipped value.
local TOKEN={behind='behind',front='front',neutral='neutral',likely='neutral',tick='text',cue='caution',opener='behind',snd='caution',stance='caution',venom='caution',judge='caution'}
local FALLBACK={behind={254/255,243/255,103/255},front={1,.3,.25},neutral={.62,.66,.70},tick={.96,.945,.925},caution={1,.82,0},text={.96,.945,.925}}
local function Colour(s,key)
    local c=Table(s) and Table(s.colors) and s.colors[key]
    if ValidColour(c) then return c[1],c[2],c[3] end
    local token=TOKEN[key] or key
    c=NS.Colours and NS.Colours[token]
    if not ValidColour(c) then c=FALLBACK[token] or FALLBACK.neutral end
    return c[1],c[2],c[3]
end
C.Colour=Colour
local function ColourList(s,key) local r,g,b=Colour(s,key);return {r,g,b} end

local CLASS={behind={ROGUE=true,DRUID=true},tick={ROGUE=true,DRUID=true},
    cues={ROGUE=true,DRUID=true,WARRIOR=true,MAGE=true,SHAMAN=true,WARLOCK=true,PALADIN=true}}
C.CLASS=CLASS

-------------------------------------------------------------------------------
-- Spells (rank 1 IDs; names cover every rank). Victory Rush 402927 is Forever's.
-------------------------------------------------------------------------------
-- The spells of the shared cues (behind, openers, reactive glows). A class file adds its own
-- cues' spells in its own table (F1.4).
local SPELL={backstab=53,ambush=8676,garrote=703,shred=5221,ravage=6785,cheap=1833,pounce=9005,
    overpower=7384,revenge=6572,execute=5308,victoryRush=402927,riposte=14251}
C.SPELL=SPELL
local BEHIND_ONLY={backstab=true,ambush=true,garrote=true,shred=true,ravage=true}
-- Dirty Deeds (coverage audit W11, foreverdb.net/class/Rogue/changes): on Forever, Garrote no
-- longer needs you behind once the talent is learned, so a landed Garrote is no evidence and the
-- opener may pick it from the front. Read by the Classic talent spell IDs (rank 1 and 2) and,
-- through Known, by name for any other rank. PROBE (E3): confirm Forever keeps these IDs.
local DIRTY_DEEDS={14082,14083}
local dirtyDeeds=false
local function BehindOnly(key) return BEHIND_ONLY[key]==true and not (key=='garrote' and dirtyDeeds) end
C.BehindOnly=BehindOnly
-- Stuns and incapacitates (any caster): a held target keeps you targeted but cannot turn, so
-- "it targets you" no longer means In Front (lead review: Gouge or Cheap Shot, step behind, Backstab).
local HOLDS={1776,1833,408,6770,2094,9005,5211,853,20066,12809,7922,20253,24394,20549,6358,19503,3355,118,2637,9484,5530}
local behindNames,holdNames={},{}
local function RefreshNames()
    for k in pairs(behindNames) do behindNames[k]=nil end
    dirtyDeeds=false
    for _,id in ipairs(DIRTY_DEEDS) do if Known(id) then dirtyDeeds=true end end
    for key in pairs(BEHIND_ONLY) do local n=BehindOnly(key) and SpellName(SPELL[key]);if n then behindNames[n]=true end end
    for i=#holdNames,1,-1 do holdNames[i]=nil end
    local seen={}
    for _,id in ipairs(HOLDS) do local n=SpellName(id);if n and not seen[n] then seen[n]=true;holdNames[#holdNames+1]=n end end
end

-------------------------------------------------------------------------------
-- State
-------------------------------------------------------------------------------
local KEY='classCues'
local MELEE_JOB,OPENER_JOB,SPARK_JOB='classCues.melee','classCues.opener','classCues.spark'
local cls,bcfg,ccfg,tcfg
local on={behind=false,cues=false,tick=false}
local evidence={kind=nil,untilTime=0,token=0}
local lastState,previewState,previewToken=nil,nil,0
local block
local Show,Hide

-------------------------------------------------------------------------------
-- Class features (F1.4, AGENTS.md P8): a class file registers each cue of its own class here, so
-- this engine holds no single-class mechanic. A feature f:
--   name                    its dirty key; lanes: its warning lane keys (hidden while it is off)
--   Wanted(s, cls)          true while the player has it on (s: the classCues settings)
--   Events(E, U)            the events it needs while on (E(event...), U(unitEvent, unit...))
--   Sync(active, cuesOn)    after every sync: clear what an off feature left
--   Check()                 its lane check (a flush, while the class cues are on)
--   marks                   the shared event kinds that re-check it: target, health, auraPlayer,
--                           auraTarget, combo, form, usable (SPELL_UPDATE_USABLE; every other event re-checks everything)
--   OnCast(name), OnCombat(unit, action, kind), OnTarget(), OnForm(), OnSpells()   optional
--                           (OnSpells also runs on TRAIT_CONFIG_UPDATED, a talent change)
--   Glow(live, s)           optional: adds spell names to the reactive glow set while it is on
--   Preview(s) and previewKey   optional: its line in the class cue preview
-------------------------------------------------------------------------------
local FEATURES={}
C.FEATURES=FEATURES
function C.RegisterFeature(f) FEATURES[#FEATURES+1]=f;return f end
-- One lane cue's own eye (Venom, Judgement): lane key -> {id=spell, name=fallback, colour=key}.
local LANE_PREVIEWS={}
C.LANE_PREVIEWS=LANE_PREVIEWS

-------------------------------------------------------------------------------
-- 1. Behind indicator.
-------------------------------------------------------------------------------
local function TargetOnYou() return Read(_G.UnitIsUnit,'targettarget','player') end
-- true: the target is stunned or incapacitated; false: readable and free; nil: unknown (secret).
-- Cached (review R1-7): recomputed only after a target UNIT_AURA, a target change or a name refresh.
local held,heldDirty=nil,true
local function ReadHeld()
    local get=C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
    if type(get)~='function' then return nil end
    for _,name in ipairs(holdNames) do
        local ok,a=pcall(get,'target',name,'HARMFUL')
        if not ok or not Plain(a) then return nil end
        if type(a)=='table' then return true end
    end
    if AuraHidden(HOLDS) then return nil end
    return false
end
local function TargetHeld()
    if heldDirty then held=ReadHeld();heldDirty=false end
    return held
end
local function HeldChanged() heldDirty=true end
C.TargetHeld=TargetHeld
-- nil: hidden (no hostile living target); else 'front' / 'behind' / 'likely' / 'neutral'.
function C.BehindState(now)
    if not HostileTarget() then return nil end
    now=now or Now()
    local onYou=TargetOnYou()
    -- Fresh evidence wins: a landed Backstab proves Behind, the must-be-behind error In Front.
    if evidence.kind and now<evidence.untilTime then return evidence.kind end
    if onYou==true then
        -- A held target cannot turn to face you; unknown hold keeps the old answer.
        if TargetHeld()==true then return 'neutral' end
        return 'front'
    end
    local s=bcfg or NS.EllesmereBehindSettings()
    if s.likely and onYou==false and Yes(Read(_G.UnitExists,'targettarget')) then return 'likely' end
    return 'neutral'
end
local function ClearEvidence() evidence.kind=nil;evidence.untilTime=0;evidence.token=evidence.token+1 end
local PaintBehind
local function Evidence(kind)
    local s=bcfg or NS.EllesmereBehindSettings()
    evidence.kind=kind;evidence.untilTime=Now()+s.hold;evidence.token=evidence.token+1
    local token=evidence.token
    After(s.hold+.05,function() if token==evidence.token then evidence.kind=nil;if PaintBehind then PaintBehind() end end end)
end
C.Evidence=Evidence
local function InMelee()
    local get=NS.GetEllesmereRangeSample or NS.GetEllesmereRange
    local r=Read(get,'target')
    local state=Table(r) and Plain(r.state) and r.state or nil
    -- Unreadable range never hides the indicator.
    if state==nil or state=='unknown' then return true end
    return state=='melee'
end
local function Font(fs,size)
    local path=Read(EUI.GetFontPath,'extras')
    fs:SetFont(Text(path) and path or 'Fonts\\FRIZQT__.TTF',size,'OUTLINE')
    if NS.ApplyEllesmereCueText then NS.ApplyEllesmereCueText(fs,'world') end
end
-- An outline the player chose (Text Outline in the cog) goes on a second label the theme's
-- cue-text pass never touches; Theme Outline keeps the old themed label.
local OUTLINE_FLAGS={outline='OUTLINE',thick='THICKOUTLINE',none=''}
local function BehindLabel(s)
    if not block then return end
    local own=OUTLINE_FLAGS[s.outline]
    if own then
        local path=Read(EUI.GetFontPath,'extras')
        block.plain:SetFont(Text(path) and path or 'Fonts\\FRIZQT__.TTF',s.fontSize,own)
        block.text:SetText('');block.text:Hide()
        return block.plain
    end
    block.plain:SetText('');block.plain:Hide()
    return block.text
end
C.BehindLabel=function() return BehindLabel(NS.EllesmereBehindSettings()) end
local function PositionBehind()
    if not block then return end
    local p=NS.EllesmereBehindSettings().position
    block:ClearAllPoints()
    if ValidPosition(p) then block:SetPoint(p.point,UIParent,p.relPoint,p.x,p.y)
    elseif _G.FHKEllesmereRange then block:SetPoint('TOP',_G.FHKEllesmereRange,'BOTTOM',0,-4)
    else block:SetPoint('CENTER',UIParent,'CENTER',0,-170) end
end
-- Bar kit (Kit v2, patch 2 agent M): today's look comes from Border Size until the kit's rows are used.
local function BehindBarDefaults(s) return {borderSize=s.borderSize} end
local function TickBarDefaults(s) return {borderSize=s.borderSize,bgColor={r=.07,g=.08,b=.11},bgAlpha=s.barOpacity} end
C.BehindBarDefaults,C.TickBarDefaults=BehindBarDefaults,TickBarDefaults
-- A texture the kit cannot set itself (the block and the track are plain textures, not status bars).
local function KitTexture(tex,st,r,g,b,a)
    if not (tex and st) then return end
    if st.textureSet and st.path then tex:SetTexture(st.path);if r then tex:SetVertexColor(r,g,b,a) end
    elseif tex.fhkKitTextured then tex:SetColorTexture(1,1,1,1) end
    tex.fhkKitTextured=st.textureSet and st.path and true or nil
end
local function LayoutBehind()
    if not block then return end
    local s=NS.EllesmereBehindSettings()
    block:SetSize(s.width,s.height)
    block.fill:ClearAllPoints()
    if s.shape=='bar' then
        block.fill:SetPoint('BOTTOMLEFT',block,'BOTTOMLEFT',0,0);block.fill:SetPoint('BOTTOMRIGHT',block,'BOTTOMRIGHT',0,0)
        block.fill:SetHeight(math.max(2,math.floor(s.height/4)))
    else block.fill:SetAllPoints(block) end
    Font(block.text,s.fontSize)
    BehindLabel(s)
    local st=NS.EllesmereBarStyle and NS.EllesmereBarStyle(s,BehindBarDefaults(s))
    if st and NS.ApplyEllesmereBarStyle then NS.ApplyEllesmereBarStyle(block,st,{border=block.border});KitTexture(block.fill,st)
    elseif NS.ApplyEllesmereIconStyle then NS.ApplyEllesmereIconStyle(block,{border=s.borderSize}) end
    block.glowSig=nil
    PositionBehind()
end
local function BuildBehind()
    if block then return end
    block=CreateFrame('Frame','FHKEllesmereBehind',UIParent)
    block:SetFrameStrata('MEDIUM')
    block.fill=block:CreateTexture(nil,'ARTWORK')
    block.fill:SetColorTexture(1,1,1,1)
    block.text=block:CreateFontString(nil,'OVERLAY')
    block.text:SetPoint('CENTER',block,'CENTER',0,0)
    block.plain=block:CreateFontString(nil,'OVERLAY')
    block.plain:SetPoint('CENTER',block,'CENTER',0,0);block.plain:Hide()
    -- Border Size (style kit): Ellesmere's pixel border, hidden at 0 (the old look).
    block.border=EUI.MakeBorder and Read(EUI.MakeBorder,block,0,0,0,1) or nil
    block:Hide()
    if EUI.MakeUnlockElement and EUI.RegisterUnlockElements then
        EUI:RegisterUnlockElements({EUI.MakeUnlockElement({key='FHKEllesmereBehind',label='Behind Indicator',group='Resource & Cast Bars',order=531,noResize=true,
            getFrame=function() return block end,getSize=function() return block:GetWidth(),block:GetHeight() end,
            isHidden=function() return not on.behind end,
            savePos=function(_,point,relPoint,x,y)
                local p={point=point,relPoint=relPoint,x=x,y=y}
                if ValidPosition(p) then NS.EllesmereBehindSettings().position=p;PositionBehind() end
            end,
            loadPos=function() return NS.EllesmereBehindSettings().position end,
            clearPos=function() NS.EllesmereBehindSettings().position=nil;PositionBehind() end,applyPos=PositionBehind})},'ForeverRefinements')
    end
    LayoutBehind()
end
local LABEL_KEY={behind='labelBehind',front='labelFront',likely='labelLikely',neutral='labelNeutral'}
PaintBehind=function()
    if not block then return end
    local s=NS.EllesmereBehindSettings()
    local state=previewState
    if not state and on.behind then
        state=C.BehindState()
        if state and s.combatOnly and not InCombat() then state=nil end
        if state and s.meleeOnly and not InMelee() then state=nil end
        if state=='front' and lastState~='front' and s.sound~='none' and NS.PlayEllesmereCueSound then NS.PlayEllesmereCueSound(s.sound,'classCuesFront') end
        lastState=state
    end
    -- In Front Glow: Ellesmere's glow on the block while it reads In Front.
    local glow=state=='front'
    if NS.ApplyEllesmereGlow and block.glowSig~=glow then block.glowSig=glow;NS.ApplyEllesmereGlow(block,s,'frontGlow',s.width,s.height,glow,'bar') end
    if not state then block:Hide();return end
    local r,g,b=Colour(s,state)
    if s.shape=='text' then block.fill:Hide() else block.fill:Show();block.fill:SetVertexColor(r,g,b,s.opacity) end
    local label=s[LABEL_KEY[state]] or ''
    local fs=BehindLabel(s)
    if s.text and label~='' then
        fs:SetText(label)
        if s.shape=='block' then fs:SetTextColor(1,1,1,1) else fs:SetTextColor(r,g,b,1) end
        fs:Show()
    else fs:SetText('');fs:Hide() end
    block:Show()
end
C.PaintBehind=function() PaintBehind() end
local function MeleePoll() PaintBehind() end
local function MeleeTicker(want)
    if want then if not NS.DriverHas(MELEE_JOB) then NS.Driver(MELEE_JOB,MeleePoll,.25) end
    else NS.Driver(MELEE_JOB,nil) end
end
function NS.PreviewEllesmereBehind()
    if not block then BuildBehind() end
    previewToken=previewToken+1
    local token=previewToken
    previewState='behind';PaintBehind()
    After(1.5,function() if token==previewToken then previewState='front';PaintBehind() end end)
    After(3,function() if token==previewToken then previewState=nil;PaintBehind() end end)
end

-------------------------------------------------------------------------------
-- 2. State cues from UI_ERROR_MESSAGE. Names from GetGameMessageInfo (errorName) first, the
-- LE_GAME_ERR_* index next, then the client's own GlobalStrings text (with %s as a capture).
-------------------------------------------------------------------------------
local ERRORS={
    {kind='stealth',classes={ROGUE=true,DRUID=true},keys={'SPELL_FAILED_ONLY_STEALTHED'}},
    {kind='behind',classes={ROGUE=true,DRUID=true},keys={'SPELL_FAILED_NOT_BEHIND','SPELL_FAILED_UNIT_NOT_BEHIND'}},
    {kind='stance',classes={WARRIOR=true},keys={'SPELL_FAILED_ONLY_SHAPESHIFT','ERR_SPELL_FAILED_SHAPESHIFT_FORM_S'}},
    {kind='form',classes={DRUID=true},keys={'SPELL_FAILED_NOT_SHAPESHIFT','ERR_NOT_WHILE_SHAPESHIFTED','ERR_NO_ITEMS_WHILE_SHAPESHIFTED',
        'ERR_CANT_INTERACT_SHAPESHIFTED','ERR_MOUNT_SHAPESHIFTED','ERR_TAXIPLAYERSHAPESHIFTED','ERR_SPELL_FAILED_SHAPESHIFT_FORM_S'}},
    {kind='formNeeded',classes={DRUID=true},keys={'SPELL_FAILED_ONLY_SHAPESHIFT'}},
}
C.ERRORS=ERRORS
local patterns={}
local function Pattern(fmt)
    local p=patterns[fmt]
    if p==nil then
        p=fmt:gsub('%%%d?%$?[sd]','\1'):gsub('[%^%$%(%)%%%.%[%]%*%+%-%?]','%%%0'):gsub('\1','(.+)')
        p='^'..p..'$';patterns[fmt]=p
    end
    return p
end
local function TextMatch(key,message)
    for _,name in ipairs({key,'ERR_'..key}) do
        local text=_G[name]
        if Text(text) then
            if message==text then return true end
            if text:find('%',1,true) then local cap=message:match(Pattern(text));if cap then return true,cap end end
        end
    end
end
function C.ClassifyError(id,message,class)
    if not Plain(id) or not Plain(message) then return end
    local errName=Number(id) and Read(_G.GetGameMessageInfo,id) or nil
    if not Text(errName) then errName=nil end
    message=Text(message) and message or nil
    for _,e in ipairs(ERRORS) do
        if e.classes[class] then
            for _,key in ipairs(e.keys) do
                local errKey=key:find('^ERR_') and key or ('ERR_'..key)
                local hit=errName and (errName==key or errName==errKey)
                local le=_G['LE_GAME_'..errKey]
                if not hit and Number(id) and Number(le) and le==id then hit=true end
                local textHit,cap
                if message then textHit,cap=TextMatch(key,message) end
                if hit or textHit then return e.kind,cap,key end
            end
        end
    end
end
local stateToken=0
-- One shapeshift string, two meanings (review R1-3, probe): "can't while in X" is LEAVE FORM for
-- druids; for warriors it names the stance you are in, so it shows WRONG STANCE without the capture.
local NOT_WHILE_KEY='ERR_SPELL_FAILED_SHAPESHIFT_FORM_S'
local function StateCue(kind,cap,key)
    if kind=='stance' and key==NOT_WHILE_KEY then cap=nil end
    local s=ccfg
    local text
    if kind=='stealth' then if not s.stealth then return end;text=cls=='DRUID' and 'PROWL FIRST' or 'STEALTH FIRST'
    elseif kind=='behind' then if not s.behindError then return end;text='GET BEHIND'
    elseif kind=='stance' then if not s.stance then return end;text=Text(cap) and cap:sub(1,40):upper() or 'WRONG STANCE'
    elseif kind=='form' then if not s.form then return end;text='LEAVE FORM'
    elseif kind=='formNeeded' then if not s.form then return end;text=Text(cap) and cap:sub(1,40):upper() or 'WRONG FORM' end
    if not text then return end
    Show('classCueState',text,ColourList(s,'cue'),s.aboveCharacter,s.sound~='none' and s.sound or nil)
    stateToken=stateToken+1
    local token=stateToken
    if not After(s.hold,function() if token==stateToken then Hide('classCueState') end end) then Hide('classCueState') end
end
C.StateCue=StateCue

-------------------------------------------------------------------------------
-- 3. Stealth / Prowl opener.
-------------------------------------------------------------------------------
local function MainHandDagger()
    local id=Read(_G.GetInventoryItemID,'player',16)
    if not Number(id) then return false end
    local info=C_Item and C_Item.GetItemInfoInstant
    if type(info)~='function' then return false end
    local ok,_,_,_,_,_,classID,subclassID=pcall(info,id)
    return ok and Number(classID) and Number(subclassID) and classID==2 and subclassID==15 or false
end
C.MainHandDagger=MainHandDagger
-- Within reach: melee, or a readable distance under 10 yd (shared range reader). Unknown is quiet.
-- Second return: true when the range could not be read at all.
local function OpenerRange()
    local r=Read(NS.GetEllesmereRangeSample or NS.GetEllesmereRange,'target')
    if not Table(r) or not Plain(r.state) or r.state=='unknown' then return false,true end
    if r.state=='melee' then return true,false end
    if r.state~='distance' or not Number(r.distance) then return false,true end
    return r.distance<10,false
end
C.OpenerRange=OpenerRange
function C.Opener()
    local s=ccfg or NS.EllesmereClassCueSettings()
    if not s.opener or Read(_G.IsStealthed)~=true or not HostileTarget() then return nil end
    local near,unknown=OpenerRange()
    if not near then return nil,true,unknown end
    local front=TargetOnYou()==true or on.behind and C.BehindState()=='front'
    local order
    if cls=='ROGUE' then
        order={}
        if MainHandDagger() then order[1]='ambush' end
        if s.openerRogue=='cheap' then order[#order+1]='cheap';order[#order+1]='garrote'
        else order[#order+1]='garrote';order[#order+1]='cheap' end
    elseif cls=='DRUID' then
        order=s.openerDruid=='pounce' and {'pounce','ravage'} or {'ravage','pounce'}
    else return nil end
    for _,key in ipairs(order) do
        if not (front and BehindOnly(key)) and Known(SPELL[key]) then return key end
    end
end
-- Range has no event: a 0.25 s poll runs only while stealthed with a hostile target out of reach.
local function OpenerCheck() C.CheckOpener() end
local function OpenerPoll(want)
    if want then if not NS.DriverHas(OPENER_JOB) then NS.Driver(OPENER_JOB,OpenerCheck,.25) end
    else NS.Driver(OPENER_JOB,nil) end
end
C.OpenerPoll=function() return NS.DriverHas(OPENER_JOB) end
-- Unreadable range (review R1-17): give up polling after 8 tries (2 s) until the next stealth,
-- target or equipment event; the cue stays quiet.
local openerTries=0
C.ResetOpenerTries=function() openerTries=0 end
function C.CheckOpener()
    local key,far,unknown=nil,false,false
    if on.cues then key,far,unknown=C.Opener() end
    if far and unknown then openerTries=openerTries+1 elseif far then openerTries=0 end
    OpenerPoll(far==true and openerTries<8)
    if not key then Hide('classCueOpener');return end
    local id=SPELL[key]
    local icon=SpellIcon(id)
    Show('classCueOpener',(icon and ('|T'..icon..':0|t ') or '')..(SpellName(id) or key),ColourList(ccfg,'opener'),false)
end

-------------------------------------------------------------------------------
-- 4. Reactive ability glows (HunterCues pattern: Ellesmere's own proc glow engine and style).
-------------------------------------------------------------------------------
local REACTIVE={WARRIOR={'overpower','revenge','execute','victoryRush'},ROGUE={'riposte'}}
C.REACTIVE=REACTIVE
-- Forever Proc Glow (matrix X02 / coverage gap G6, agent M, 2026-10-07). Talents from
-- foreverdb.net/class/<Class>/changes (E1): Cutthroat 462708 (Backstab: next Ambush within 10 s
-- needs no Stealth), Maelstrom Weapon 408498 (stacks to 5: faster, cheaper Lightning Bolt),
-- Heating Up 400624 (stacks to 3: faster Pyroblast), Fingers of Frost 400647 (next 2 spells as if
-- frozen), Missile Barrage 400588 (faster, free Arcane Missiles), Nightfall 18094 (Shadow Trance:
-- instant Shadow Bolt), Decimation 440870 (faster, shard-free Soul Fire), Infusion of Light 426065
-- (faster Holy Light), Eclipse 408248 (Wrath stores up to 4 charges: faster Starfire).
-- auras: the proc buff's own spell IDs (F8, CLASS_NEEDS_* CN-02 / SD-01 / WPR CN-03; client tables
-- 1.60.1.70291 SpellName / SpellMisc, reference use): Cutthroat 462707 (10 s), Maelstrom Weapon
-- 408505, Heating Up 400625, Fingers of Frost 400669 / 400670, Missile Barrage 400589, Shadow Trance
-- 17941, Decimation 440873, Infusion of Light 437063 (15 s), Eclipse 408255. They are read by ID
-- (C_UnitAuras.GetPlayerAuraBySpellID), so the talent's same-named passive is never taken for the
-- proc; without that API, by name (every name listed is tried). A talent only shows its buff when
-- learned, so no talent gate is needed. Cutthroat also counts when Ambush is usable out of Stealth.
-- Fingers of Frost lights Ice Lance 1312002 (MAG-NEW-1: Forever's talent rank 1; 30455, the TBC
-- Ice Lance, is not in the client; the by-name fallback in Known finds the trained rank, also
-- 400640 and 1240044-1240047).
local PROCS={
    ROGUE={{key='cutthroat',label='Cutthroat',buffs={'Cutthroat'},auras={462707},spells={8676},unstealthed=8676}},
    SHAMAN={{key='maelstrom',label='Maelstrom Weapon',buffs={'Maelstrom Weapon'},auras={408505},stacks='maelstromStacks',spells={403},
        route0={test='ratio',ref=331,per=.2,tol=.02,dark=true}}},
    MAGE={{key='heatingUp',label='Heating Up',buffs={'Heating Up'},auras={400625},stacks='heatingUpStacks',spells={11366},
        route0={test='ratio',ref=133,per=.25,tol=.02,dark=true}},
        {key='fingersOfFrost',label='Fingers Of Frost',buffs={'Fingers of Frost'},auras={400669,400670},spells={1312002},
        tooltip='Fingers Of Frost lights Ice Lance. Out of combat only.'},
        {key='missileBarrage',label='Missile Barrage',buffs={'Missile Barrage'},auras={400589},spells={5143},route0={test='free',dark=true}}},
    WARLOCK={{key='nightfall',label='Nightfall',buffs={'Shadow Trance','Nightfall'},auras={17941},spells={686},route0={test='instant',dark=true}},
        {key='decimation',label='Decimation',buffs={'Decimation'},auras={440873},spells={6353},route0={test='ratio',ref=348,drop=.1,dark=true}}},
    PALADIN={{key='infusionOfLight',label='Infusion Of Light',buffs={'Infusion of Light'},auras={437063},spells={635},route0={test='flat',ref=19750,dark=true}}},
    DRUID={{key='eclipse',label='Eclipse',buffs={'Eclipse','Eclipse (Lunar)','Lunar Eclipse'},auras={408255},spells={2912},route0={test='ratio',ref=5176,drop=.1,dark=true}}},
}
C.PROCS=PROCS
local function Stacks(a) local n=a.applications;return Number(n) and n>0 and n or 1 end
-- The proc's stacks when its buff is on you (0 when not, nil when unknown). R3-5 / LW-1: while the
-- client restricts auras, an empty read is unknown unless every proc ID is flagged readable
-- (ShouldSpellAuraBeSecret false); a secret answer is unknown.
local function ProcStacks(p)
    local hidden=AuraHidden(p.auras or {})
    local byId=C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID
    if p.auras and type(byId)=='function' then
        for _,id in ipairs(p.auras) do
            local ok,a=pcall(byId,id)
            if ok and not Plain(a) then return nil end
            if ok and type(a)=='table' then return Stacks(a) end
        end
        if hidden then return nil end
        return 0
    end
    local fn=C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
    if type(fn)~='function' then return nil end
    for _,name in ipairs(p.buffs) do
        local ok,a=pcall(fn,'player',name,'HELPFUL')
        if ok and not Plain(a) then return nil end
        if ok and type(a)=='table' then return Stacks(a) end
    end
    if hidden then return nil end
    return 0
end
C.ProcStacks=ProcStacks
-- Route 0 (CN-02R, SECRET_ROUTES T31): in combat the proc aura is secret, but a modifier proc changes the lit spell's
-- own plain cast time or cost. A PROCS row with route0={test,ref,per|drop,tol,unit,nilFree,dark} reads them when the
-- by-name aura read says unknown. Tests: 'instant' (castTime 0), 'free' (cost 0), 'ratio' (lit/ref cast time below the
-- cached base ratio, haste safe), 'flat' (lit minus ref x base ratio, needs unit). The unit of castTime is undocumented,
-- so no test is written in seconds. dark=true: the row is shipped off and unreachable until SR-P3 confirms it (BWR-20).
-- The base values are cached out of combat while the proc is absent (G18R-4); reads run at most once per 0.1 s per proc,
-- the catch-up is one reused Driver job (BWC-17).
local ROUTE0_FLOOR,ROUTE0_JOB=.1,'classCues.route0'
local r0={at={},ans={},cast={},cost={},ratio={}}
local function CastTime(id)
    local i=Read(C_Spell and C_Spell.GetSpellInfo,id)
    if Table(i) then local t=i.castTime;if Number(t) and t>=0 then return t end end
end
-- cost, or nil; second value true when the client says "no resource costs" (nil or empty list).
local function Cost(id)
    local fn=C_Spell and C_Spell.GetSpellPowerCost
    if type(fn)~='function' then return end
    local ok,list=pcall(fn,id)
    if not ok or not Plain(list) then return end
    if list==nil or (type(list)=='table' and list[1]==nil) then return nil,true end
    local e=type(list)=='table' and list[1]
    if Table(e) and Number(e.cost) and e.cost>=0 then return e.cost end
end
local function Route0Live(p) return p.route0~=nil and not p.route0.dark end
-- True while Forever Proc Glow and a live route-0 proc switch are on: the one extra event is wanted.
function C.Route0Wanted(s)
    local list=s and s.procGlow and PROCS[cls]
    if list then for _,p in ipairs(list) do if s[p.key] and Route0Live(p) then return true end end end
    return false
end
local function ReadBase(p)
    local r,id=p.route0,p.spells[1]
    if r.test=='instant' then local t=CastTime(id);r0.cast[p.key]=t and t>0 and t or nil
    elseif r.test=='free' then local c=Cost(id);r0.cost[p.key]=c and c>0 and c or nil
    else
        local lit,ref=CastTime(id),CastTime(r.ref)
        r0.ratio[p.key]=lit and ref and ref>0 and lit>0 and lit/ref or nil
    end
end
-- Out of combat, only while the by-name read says the proc is absent.
function C.Route0Refresh()
    if not C.Route0Wanted(ccfg) or InCombat() then return end
    for _,p in ipairs(PROCS[cls]) do if ccfg[p.key] and Route0Live(p) and ProcStacks(p)==0 then ReadBase(p) end end
end
-- true (up), false (not up), nil (unknown).
local function Route0Read(p,s)
    local r,id=p.route0,p.spells[1]
    if r.test=='instant' then
        local base,t=r0.cast[p.key],CastTime(id)
        if base and t then return t==0 end
    elseif r.test=='free' then
        local base=r0.cost[p.key]
        if base then
            local c,none=Cost(id)
            if c then return c==0 end
            if none and r.nilFree then return true end
        end
    else
        local base,lit,ref=r0.ratio[p.key],CastTime(id),CastTime(r.ref)
        if base and lit and ref and ref>0 then
            if r.test=='flat' then
                if Number(r.unit) and r.unit>0 then return lit-ref*base<=-.9*r.unit end
            else
                local drop=r.per and r.per*(s[p.stacks] or 1) or r.drop
                if Number(drop) then return lit/ref<=base*(1-drop)+(r.tol or 0) end
            end
        end
    end
end
local function Route0CatchUp() NS.Driver(ROUTE0_JOB,nil);C.Mark('reactive') end
local function Route0Up(p,s)
    if not Route0Live(p) then return nil end
    local now,at=Now(),r0.at[p.key]
    if at and now-at<ROUTE0_FLOOR then
        if not NS.DriverHas(ROUTE0_JOB) then NS.Driver(ROUTE0_JOB,Route0CatchUp,ROUTE0_FLOOR) end
        return r0.ans[p.key]
    end
    r0.at[p.key]=now
    local v=Route0Read(p,s)
    r0.ans[p.key]=v
    return v
end
-- Settings changed or the engine went off: nothing carries over (the floor, the pending catch-up).
local function Route0Reset()
    if NS.DriverHas(ROUTE0_JOB) then NS.Driver(ROUTE0_JOB,nil) end
    for k in pairs(r0.at) do r0.at[k]=nil;r0.ans[k]=nil end
end
-- The glows on Ellesmere's own buttons through the shared button glow path (ActionButtons.lua,
-- audit A41). The prefix 'reactiveGlow' follows the action bars' proc glow by default (Match) or the
-- player's own style from the glow row; with the action bars' proc glow off, Ellesmere's default
-- proc look shows (fallback). The spell -> buttons map lives there and rebuilds after a slot,
-- page, bonus bar, stance or spellbook change.
local GLOW='classReactive'
NS.RegisterEllesmereButtonGlow(GLOW,{settings=function() return NS.EllesmereClassCueSettings() end,prefix='reactiveGlow',fallback=true,priority=20})
local live={}
-- Glow contributors (F8.PAL1, CN-09): a class feature with f.Glow(live, s) adds spell names to this
-- glow set while its own switch is on (f.on); it never rides on the shared reactive key (PAL1R-2).
local function Contributors()
    if not on.cues then return false end
    for _,f in ipairs(FEATURES) do if f.on and f.Glow then return true end end
    return false
end
-- Glows from a class file that share the reactive glow style (C.STYLE_MASTERS[class] = {{key, label}}):
-- the style row is then live while any of them is on (PAL1R-1).
C.STYLE_MASTERS={}
function C.ReactiveLive()
    for k in pairs(live) do live[k]=nil end
    local s=ccfg
    local reactive=s and s.reactive and REACTIVE[cls]
    local procs=s and s.procGlow and PROCS[cls]
    local contrib=Contributors()
    if not (on.cues and (reactive or procs or contrib)) then return live end
    local usable=C_Spell and C_Spell.IsSpellUsable
    if reactive then for _,key in ipairs(reactive) do
        if s[key] then
            local name=SpellName(SPELL[key])
            if name and Known(SPELL[key]) and Read(usable,name)==true then live[name]=true end
        end
    end end
    if procs then for _,p in ipairs(procs) do
        if s[p.key] then
            local stacks=ProcStacks(p)
            local up=Number(stacks) and stacks>=(p.stacks and s[p.stacks] or 1)
            -- Unknown (secret in combat): route 0 reads the spell's own cast time or cost (dark rows return nil).
            if stacks==nil and p.route0 then up=Route0Up(p,s)==true end
            -- Cutthroat: Ambush usable while you are not stealthed is the proc itself.
            if not up and p.unstealthed and Read(_G.IsStealthed)==false then
                local n=SpellName(p.unstealthed);up=n~=nil and Known(p.unstealthed) and Read(usable,n)==true
            end
            if up then for _,id in ipairs(p.spells) do local n=SpellName(id);if n and Known(id) then live[n]=true end end end
        end
    end end
    if contrib then for _,f in ipairs(FEATURES) do if f.on and f.Glow then f.Glow(live,s) end end end
    return live
end
-- restyle: a changed glow style redraws what is lit.
function C.CheckReactive(restyle)
    C.ReactiveLive()
    local s=ccfg
    local watch=on.cues and s and ((s.reactive and REACTIVE[cls]) or (s.procGlow and PROCS[cls]) or Contributors()) and true or false
    NS.SetEllesmereButtonGlow(GLOW,watch and live or nil,restyle)
end
C.Glowing=function() return NS.EllesmereButtonGlowsLit() end

-------------------------------------------------------------------------------
-- 5. Timed lane cues of the class files (F1.4: the stance hint, Slice and Dice, Venom and the
-- Judgement cue moved to ClassWarrior.lua, ClassRogue.lua and ClassPaladin.lua).
-------------------------------------------------------------------------------
-- One timer to the next boundary (warn window, then expiry); no ticker. A new timer only when
-- that boundary moves (review R1-2): health and combo point events reuse the pending one.
local function BoundaryTimer(st,expires,warn,now,check,counter)
    local at
    if Number(expires) and expires<math.huge then at=expires-now>warn and expires-warn or expires end
    if at==st.timerAt then return end
    st.token=st.token+1;st.timerAt=at
    if not at then return end
    local token=st.token
    if After(at-now+.05,function() if token==st.token then st.timerAt=nil;check() end end) then C[counter]=(C[counter] or 0)+1 end
end

-------------------------------------------------------------------------------
-- 6. Energy tick spark (probe first): ticks are +20 energy every 2 s (+40 under Adrenaline
-- Rush); the next one is predicted from the last seen. The spark moves only while energy is
-- below maximum.
-------------------------------------------------------------------------------
local ENERGY=Enum and Enum.PowerType and Enum.PowerType.Energy or 3
local tick={last=nil,energy=nil,max=nil}
local spark,tickBar
local previewTickUntil=0
local function NearCadence(now)
    if not tick.last then return false end
    local phase=(now-tick.last)%2
    return phase<=.35 or phase>=1.65
end
function C.OnEnergy(now)
    now=now or Now()
    local e,m=Read(_G.UnitPower,'player',ENERGY),Read(_G.UnitPowerMax,'player',ENERGY)
    if not Number(e) or not Number(m) then return end
    local prev=tick.energy
    tick.energy,tick.max=e,m
    if prev and e>prev then
        local d=e-prev
        -- Natural ticks are exactly 20 (40 with Adrenaline Rush); a smaller one at the cap or
        -- any gain on the 2 s cadence also counts. Other gains (Relentless Strikes, Thistle Tea) do not.
        if d==20 or d==40 or (d<=45 and NearCadence(now)) then tick.last=now end
    end
end
C.Tick=tick
local function TickPosition()
    if not tickBar then return end
    local p=NS.EllesmereEnergyTickSettings().position
    tickBar:ClearAllPoints()
    if ValidPosition(p) then tickBar:SetPoint(p.point,UIParent,p.relPoint,p.x,p.y)
    elseif _G.ERB_PrimaryBar then tickBar:SetPoint('TOP',_G.ERB_PrimaryBar,'BOTTOM',0,-3)
    else tickBar:SetPoint('CENTER',UIParent,'CENTER',0,-200) end
end
local function BuildTickBar()
    if tickBar then return tickBar end
    tickBar=CreateFrame('Frame','FHKEllesmereEnergyTick',UIParent)
    tickBar:SetFrameStrata('MEDIUM')
    tickBar.bg=tickBar:CreateTexture(nil,'BACKGROUND');tickBar.bg:SetAllPoints(tickBar);tickBar.bg:SetColorTexture(.07,.08,.11,.8)
    tickBar.border=EUI.MakeBorder and Read(EUI.MakeBorder,tickBar,0,0,0,1) or nil
    tickBar:Hide()
    if EUI.MakeUnlockElement and EUI.RegisterUnlockElements then
        EUI:RegisterUnlockElements({EUI.MakeUnlockElement({key='FHKEllesmereEnergyTick',label='Energy Tick',group='Resource & Cast Bars',order=532,noResize=true,
            getFrame=function() return tickBar end,getSize=function() return tickBar:GetWidth(),tickBar:GetHeight() end,
            isHidden=function() return not (on.tick and tcfg and tcfg.place=='standalone') end,
            savePos=function(_,point,relPoint,x,y)
                local p={point=point,relPoint=relPoint,x=x,y=y}
                if ValidPosition(p) then NS.EllesmereEnergyTickSettings().position=p;TickPosition() end
            end,
            loadPos=function() return NS.EllesmereEnergyTickSettings().position end,
            clearPos=function() NS.EllesmereEnergyTickSettings().position=nil;TickPosition() end,applyPos=TickPosition})},'ForeverRefinements')
    end
    return tickBar
end
-- The host: Ellesmere's power bar (a plain frame, ERB_PrimaryBar) or our own tick bar.
local function TickHost()
    local s=NS.EllesmereEnergyTickSettings()
    local bar=_G.ERB_PrimaryBar
    -- Ellesmere's power bar turned off (hidden): the spark uses its own bar (review R1-16).
    if s.place=='power' and Table(bar) and type(bar.GetWidth)=='function' and Read(bar.IsVisible or bar.IsShown,bar)==true then return bar,true end
    return BuildTickBar(),false
end
C.TickHost=TickHost
local SparkUpdate
local function SparkVisible(now)
    if now<previewTickUntil then return true end
    if not on.tick or not tick.last then return false end
    if Read(_G.UnitPowerType,'player')~=ENERGY then return false end
    return Number(tick.energy) and Number(tick.max) and tick.energy<tick.max or false
end
local function LayoutSpark()
    local host,native=TickHost()
    local s=NS.EllesmereEnergyTickSettings()
    if not native then
        host:SetSize(s.barWidth,s.barHeight);TickPosition()
        -- Style kit: the own tick bar's track opacity and pixel border (0 = none, the old look).
        local st=NS.EllesmereBarStyle and NS.EllesmereBarStyle(s,TickBarDefaults(s))
        if st and NS.ApplyEllesmereBarStyle then
            NS.ApplyEllesmereBarStyle(host,st,{border=host.border,bg=host.bg})
            if host.bg then KitTexture(host.bg,st,st.bg[1],st.bg[2],st.bg[3],st.bg[4]) end
        else
            if host.bg then host.bg:SetColorTexture(.07,.08,.11,s.barOpacity) end
            if NS.ApplyEllesmereIconStyle then NS.ApplyEllesmereIconStyle(host,{border=s.borderSize}) end
        end
    end
    if tickBar and native then tickBar:Hide() end
    if not spark then
        spark=CreateFrame('Frame',nil,host)
        spark.line=spark:CreateTexture(nil,'OVERLAY')
        spark.line:SetColorTexture(1,1,1,1)
    elseif spark:GetParent()~=host then spark:SetParent(host) end
    spark:SetAllPoints(host)
    if Read(host.GetFrameLevel,host) then spark:SetFrameLevel((Read(host.GetFrameLevel,host) or 1)+5) end
    spark.host,spark.native=host,native
    local r,g,b=Colour(s,'tick')
    spark.line:SetVertexColor(r,g,b,s.opacity)
    local w,h=Read(host.GetWidth,host),Read(host.GetHeight,host)
    spark.vertical=Number(w) and Number(h) and h>w or false
    if spark.vertical then spark.line:SetSize(Number(w) and w or 6,s.width) else spark.line:SetSize(s.width,Number(h) and h or 6) end
end
local function PaintSpark(now)
    if not spark then return end
    local host=spark.host
    local w,h=Read(host.GetWidth,host),Read(host.GetHeight,host)
    local frac=now<previewTickUntil and ((now%2)/2) or ((now-tick.last)%2)/2
    if spark.vertical then
        if Number(h) then spark.line:SetPoint('CENTER',spark,'BOTTOM',0,frac*h) end
    elseif Number(w) then spark.line:SetPoint('CENTER',spark,'LEFT',frac*w,0) end
end
C.PaintSpark=PaintSpark
-- The spark moves on the kit's per-frame driver (one shared OnUpdate), only while it shows.
SparkUpdate=function()
    local now=Now()
    if not SparkVisible(now) then C.RefreshSpark();return end
    PaintSpark(now)
end
function C.RefreshSpark()
    local now=Now()
    local visible=SparkVisible(now)
    if not visible then
        NS.Driver(SPARK_JOB,nil)
        if spark then spark:Hide() end
        if tickBar then tickBar:Hide() end
        return false
    end
    if not spark or spark.host~=(TickHost()) then LayoutSpark() end
    if not spark.native then spark.host:Show() end
    spark:Show();PaintSpark(now)
    if not NS.DriverHas(SPARK_JOB) then NS.Driver(SPARK_JOB,SparkUpdate) end
    return true
end
C.SparkMoving=function() return NS.DriverHas(SPARK_JOB) end
function NS.PreviewEllesmereEnergyTick()
    previewTickUntil=Now()+4
    LayoutSpark();C.RefreshSpark()
    After(4.05,function() C.RefreshSpark() end)
end

-------------------------------------------------------------------------------
-- Lane helpers and preview.
-------------------------------------------------------------------------------
local LANE_KEYS={'classCueState','classCueOpener'} -- and each class feature's own lanes
-- Lane cues are act-now: quiet while dead, on a taxi, in a vehicle or mounted (shared away policy).
-- The module sound rides with the cue (6th argument); nil keeps the lane's default sound.
Show=function(key,text,colour,critical,sound)
    if NS.EllesmereAway and NS.EllesmereAway('act') then Hide(key);return end
    if NS.ShowEllesmereWarning then NS.ShowEllesmereWarning(key,text,colour,false,critical==true,sound) end
end
Hide=function(key) if NS.HideEllesmereWarning then NS.HideEllesmereWarning(key) end end
local cuePreviewToken,cuePreviewing=0,false
function NS.PreviewEllesmereClassCues()
    local s=NS.EllesmereClassCueSettings()
    local c=Class()
    local text=c=='WARRIOR' and 'BATTLE STANCE' or c=='DRUID' and 'PROWL FIRST' or 'STEALTH FIRST'
    Show('classCueState',text,ColourList(s,'cue'),s.aboveCharacter)
    for _,f in ipairs(FEATURES) do if f.Preview then f.Preview(s) end end
    cuePreviewToken=cuePreviewToken+1;cuePreviewing=true
    local token=cuePreviewToken
    After(3,function() if token==cuePreviewToken then cuePreviewing=false;C.HidePreviewLanes();C.Flush(true) end end)
end
-- The class cue preview's lanes: the state cue and each feature's preview line.
function C.HidePreviewLanes()
    Hide('classCueState')
    for _,f in ipairs(FEATURES) do if f.previewKey then Hide(f.previewKey) end end
end
-- One lane cue's own eye (Venom, Judgement): its text in its color for 3 s, then the live state.
local lanePreview={key=nil,token=0}
local function EndLanePreview()
    if not lanePreview.key then return end
    local key=lanePreview.key
    lanePreview.key=nil;lanePreview.token=lanePreview.token+1
    Hide(key);C.Flush(true)
end
function C.PreviewLane(key)
    local p=LANE_PREVIEWS[key]
    if not p then return end
    EndLanePreview()
    local s=NS.EllesmereClassCueSettings()
    Show(key,(SpellName(p.id) or p.name)..' Expiring',ColourList(s,p.colour),false)
    lanePreview.key=key;lanePreview.token=lanePreview.token+1
    local token=lanePreview.token
    After(3,function() if token==lanePreview.token then EndLanePreview() end end)
end
C.EndLanePreview=EndLanePreview
C.LanePreview=function() return lanePreview.key end

-------------------------------------------------------------------------------
-- Events: coalesced; only what the enabled features need.
-------------------------------------------------------------------------------
local dirty={}
local scheduled=false
function C.Flush(all)
    scheduled=false
    if all then
        dirty.behind,dirty.opener,dirty.reactive=true,true,true
        for _,f in ipairs(FEATURES) do dirty[f.name]=true end
    end
    if dirty.behind then dirty.behind=nil;if on.behind then PaintBehind();MeleeTicker(bcfg.meleeOnly and HostileTarget()) end end
    if dirty.opener then dirty.opener=nil;if on.cues then C.CheckOpener() end end
    if dirty.reactive then dirty.reactive=nil;C.CheckReactive() end
    for _,f in ipairs(FEATURES) do
        if dirty[f.name] then dirty[f.name]=nil;if on.cues then f.Check() end end
    end
end
-- One shared function for every coalesced flush (readiness PERF RP-5, F1R-04): no closure per schedule.
local function FlushLater() C.Flush() end
local function Schedule()
    if scheduled then return end
    scheduled=true
    if not After(0,FlushLater) then C.Flush() end
end
local function Mark(...)
    for i=1,select('#',...) do dirty[select(i,...)]=true end
    Schedule()
end
C.Mark=Mark
-- The class features that a shared event kind re-checks (f.marks), with the engine's own keys.
local function MarkKind(kind,...)
    for _,f in ipairs(FEATURES) do if f.marks and f.marks[kind] then dirty[f.name]=true end end
    Mark(...)
end
local function MarkAll()
    for _,f in ipairs(FEATURES) do dirty[f.name]=true end
    Mark('behind','opener','reactive')
end
function C.OnEvent(_,event,a,b,c)
    if event=='UI_ERROR_MESSAGE' then
        local kind,cap,key=C.ClassifyError(a,b,cls)
        if not kind then return end
        if kind=='behind' and on.behind and HostileTarget() then Evidence('front');Mark('behind','opener') end
        if on.cues then StateCue(kind,cap,key) end
        return
    end
    if event=='UNIT_SPELLCAST_SUCCEEDED' then
        if a~='player' or not Number(c) then return end
        local name=SpellName(c)
        if on.behind and name and behindNames[name] then Evidence('behind');Mark('behind','opener') end
        if name then for _,f in ipairs(FEATURES) do if f.OnCast then f.OnCast(name) end end end
        return
    end
    if event=='UNIT_POWER_FREQUENT' then
        if a~='player' then return end
        if b=='ENERGY' and on.tick then C.OnEnergy();C.RefreshSpark() end
        if b=='COMBO_POINTS' then MarkKind('combo') end
        return
    end
    if event=='UNIT_MAXPOWER' or event=='UNIT_DISPLAYPOWER' then if on.tick then C.OnEnergy();C.RefreshSpark() end;return end
    if event=='UNIT_COMBAT' then
        for _,f in ipairs(FEATURES) do if f.OnCombat then f.OnCombat(a,b,c) end end
        return
    end
    -- The flag is kept only while REGEN_DISABLED is registered too (Route 0 registers ENABLED alone).
    if event=='PLAYER_REGEN_DISABLED' then combatFlag=true elseif event=='PLAYER_REGEN_ENABLED' and combatFlag~=nil then combatFlag=false end
    if event=='PLAYER_REGEN_ENABLED' then C.Route0Refresh() end
    if event=='PLAYER_TARGET_CHANGED' then
        HeldChanged();openerTries=0
        ClearEvidence()
        for _,f in ipairs(FEATURES) do if f.OnTarget then f.OnTarget() end end
        MarkAll();return
    end
    if event=='UNIT_TARGET' then if a=='target' then ClearEvidence();Mark('behind','opener') end;return end
    if event=='UNIT_HEALTH' then MarkKind('health','behind','opener');return end
    if event=='UNIT_AURA' then if a=='target' then HeldChanged();MarkKind('auraTarget','behind') else MarkKind('auraPlayer','reactive') end;return end
    if event=='UPDATE_STEALTH' or event=='PLAYER_EQUIPMENT_CHANGED' then openerTries=0;Mark('opener','reactive');return end
    if event=='SPELL_UPDATE_USABLE' then MarkKind('usable','reactive');return end
    if event=='UPDATE_SHAPESHIFT_FORM' then
        for _,f in ipairs(FEATURES) do if f.OnForm then f.OnForm() end end
        if on.tick then C.OnEnergy();C.RefreshSpark() end
        MarkKind('form','reactive');return
    end
    -- A talent change (Traits) refreshes like a spellbook change (F8.DRU1: the Furor rank).
    if event=='SPELLS_CHANGED' or event=='TRAIT_CONFIG_UPDATED' then
        RefreshNames()
        for _,f in ipairs(FEATURES) do if f.OnSpells then f.OnSpells() end end
        HeldChanged();C.Route0Refresh()
    end
    if event=='PLAYER_ENTERING_WORLD' then RefreshNames();HeldChanged();if on.behind then PositionBehind() end;if on.tick then C.OnEnergy();C.RefreshSpark() end end
    MarkAll()
end
-- The hub calls fn(event, ...): the same handler without the frame argument.
local function OnHub(event,...) C.OnEvent(nil,event,...) end

-- Every eye on these pages ends when an option changes (polish round 2026-10-06).
local function EndPreviews()
    if previewState then previewToken=previewToken+1;previewState=nil;if block then block:Hide() end end
    previewTickUntil=0
    if cuePreviewing then cuePreviewing=false;cuePreviewToken=cuePreviewToken+1;C.HidePreviewLanes() end
    if lanePreview.key then Hide(lanePreview.key);lanePreview.key=nil;lanePreview.token=lanePreview.token+1 end
end
C.EndPreviews=EndPreviews
-- The eyes' off switches, one per element.
function NS.EndEllesmereBehindPreview()
    if not previewState then return end
    previewToken=previewToken+1;previewState=nil;PaintBehind()
end
function NS.EndEllesmereEnergyTickPreview() if previewTickUntil>0 then previewTickUntil=0;C.RefreshSpark() end end
function NS.EndEllesmereClassCuesPreview()
    if not cuePreviewing then return end
    cuePreviewing=false;cuePreviewToken=cuePreviewToken+1;C.HidePreviewLanes();C.Flush(true)
end
local function Sync()
    EndPreviews()
    cls=Class()
    bcfg,ccfg,tcfg=NS.EllesmereBehindSettings(),NS.EllesmereClassCueSettings(),NS.EllesmereEnergyTickSettings()
    on.behind=bcfg.enabled and CLASS.behind[cls] or false
    on.tick=tcfg.enabled and CLASS.tick[cls] or false
    local s=ccfg
    local rogue,druid,warrior=cls=='ROGUE',cls=='DRUID',cls=='WARRIOR'
    local state=(rogue or druid) and (s.stealth or s.behindError) or warrior and s.stance or druid and s.form
    local opener=(rogue or druid) and s.opener
    local procs=s.procGlow and PROCS[cls]~=nil
    local reactive=(s.reactive and REACTIVE[cls]~=nil) or procs
    -- The class files' cues (F1.4): each says whether the player has it on.
    local features=false
    for _,f in ipairs(FEATURES) do f.on=f.Wanted(s,cls) and true or false;if f.on then features=true end end
    on.cues=(state or opener or reactive or features) and true or false
    NS.OffAll(KEY)
    Route0Reset()
    combatFlag=nil
    -- Off: nothing left behind.
    if not on.behind then
        ClearEvidence();MeleeTicker(false);lastState=nil
        if block and not previewState then block:Hide() end
    end
    if not on.tick then tick.last,tick.energy,tick.max=nil,nil,nil end
    if not on.cues then
        for _,k in ipairs(LANE_KEYS) do Hide(k) end
        for _,f in ipairs(FEATURES) do for _,k in ipairs(f.lanes) do Hide(k) end end
        stateToken=stateToken+1
    end
    if not on.cues or not opener then Hide('classCueOpener');OpenerPoll(false) end
    for _,f in ipairs(FEATURES) do f.Sync(on.cues and f.on,on.cues) end
    if not on.behind and not on.cues and not on.tick then
        C.CheckReactive(true);C.RefreshSpark();return
    end
    local events,units={},{}
    local function E(...) for i=1,select('#',...) do events[select(i,...)]=true end end
    local function U(event,...) units[event]=units[event] or {};for i=1,select('#',...) do units[event][select(i,...)]=true end end
    E('PLAYER_ENTERING_WORLD')
    if on.behind then
        BuildBehind();LayoutBehind()
        E('PLAYER_TARGET_CHANGED','UI_ERROR_MESSAGE','PLAYER_REGEN_DISABLED','PLAYER_REGEN_ENABLED','SPELLS_CHANGED') -- talents (Dirty Deeds)
        U('UNIT_TARGET','target');U('UNIT_SPELLCAST_SUCCEEDED','player');U('UNIT_HEALTH','target');U('UNIT_AURA','target')
    end
    if state then E('UI_ERROR_MESSAGE') end
    if opener then E('UPDATE_STEALTH','PLAYER_TARGET_CHANGED','PLAYER_EQUIPMENT_CHANGED','SPELLS_CHANGED');U('UNIT_TARGET','target');U('UNIT_HEALTH','target') end
    -- The action bar slot, page and bonus bar events belong to the shared button glow path.
    if reactive then E('SPELL_UPDATE_USABLE','SPELLS_CHANGED','UPDATE_SHAPESHIFT_FORM','PLAYER_TARGET_CHANGED') end
    if procs then U('UNIT_AURA','player');E('UPDATE_STEALTH');if C.Route0Wanted(s) then E('PLAYER_REGEN_ENABLED') end end
    for _,f in ipairs(FEATURES) do if on.cues and f.on then f.Events(E,U) end end
    if on.tick then E('UPDATE_SHAPESHIFT_FORM');U('UNIT_POWER_FREQUENT','player');U('UNIT_MAXPOWER','player');U('UNIT_DISPLAYPOWER','player') end
    for event in pairs(events) do NS.On(event,KEY,OnHub) end
    -- At most two units per event (the hub's unit sets), always in one order.
    for event,set in pairs(units) do
        local list={}
        for unit in pairs(set) do list[#list+1]=unit end
        table.sort(list)
        NS.On(event,KEY,OnHub,list[1],list[2])
    end
    RefreshNames();HeldChanged()
    -- The combat flag is only kept while the regen events that maintain it are registered.
    combatFlag=nil
    if events.PLAYER_REGEN_DISABLED then combatFlag=InCombat() end
    if on.tick then
        if spark then LayoutSpark() end
        C.OnEnergy()
    end
    C.RefreshSpark()
    C.Route0Refresh()
    C.CheckReactive(true) -- a changed glow style redraws
    C.Flush(true)
end
C.Sync=Sync
C.State=function()
    local t={key=KEY,block=block,spark=spark,tickBar=tickBar,on=on,evidence=evidence,meleeTicker=NS.DriverHas(MELEE_JOB)}
    for _,f in ipairs(FEATURES) do if f.State then f.State(t) end end
    return t
end
function NS.SyncEllesmereClassCues() Sync() end
NS.SyncEllesmereBehind=NS.SyncEllesmereClassCues
NS.SyncEllesmereEnergyTick=NS.SyncEllesmereClassCues

-------------------------------------------------------------------------------
-- Options.
-------------------------------------------------------------------------------
local function Setter(key,after)
    return function(k,v)
        local spec=SPEC[key]
        local d=spec.DEFAULTS[k]
        if spec.LIMITS[k] then if not Number(v) or v<spec.LIMITS[k][1] or v>spec.LIMITS[k][2] then return end
        elseif spec.CHOICES[k] then if not Text(v) or not spec.CHOICES[k][v] then return end
        elseif type(d)=='boolean' then if not Plain(v) or type(v)~='boolean' then return end
        elseif type(d)=='string' then
            if not Plain(v) or type(v)~='string' then return end
            v=v:gsub('|',''):gsub('^%s+',''):gsub('%s+$',''):sub(1,24)
        else return end
        Settings(key)[k]=v
        if after then after() end
        Sync()
    end
end
local function Swatch(key,colourKey,tooltip,after)
    return {tooltip=tooltip,hasAlpha=false,getValue=function() local r,g,b=Colour(Settings(key),colourKey);return r,g,b,1 end,
        setValue=function(r,g,b)
            local c={r,g,b}
            if not ValidColour(c) then return end
            local s=Settings(key);s.colors=Table(s.colors) and s.colors or {};s.colors[colourKey]=c
            if after then after() end
        end}
end
local function Blank() return EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''} end
-- N34 (SC6C-2): a section Reset asks first (NS.EllesmereSectionReset) and the row kit keeps it alone on its row.
local function SoloReset(name,fn,tip,keeps)
    local r=NS.EllesmereSectionReset and NS.EllesmereSectionReset(name,fn,tip,keeps) or {type='button',text='Reset '..name,tooltip=tip,onClick=fn,resetKeeps=keeps}
    r.solo=true
    return r
end
-- The Cast Bar kit's keys (Kit v2) on the Behind and Energy Tick tables; a section Reset clears them.
local BAR_KIT_KEYS={'barBorderStyle','barBorderSize','barBorderColor','texture','fillCustom','fillColor','fillAlpha','bgColor','bgAlpha','smooth'}
-- F8.BUG1 (SHA1R-4 / PAL1R-4): every class on a profile shares the classCues table, so a class's Reset
-- touches only the keys its own CLASS CUES section shows. OWNER[key]: the classes whose section shows it
-- (the colors share these names: cue, opener, snd, venom, stance, judge); a key not listed (the shared glow
-- style, the paladin's own keys, which only a paladin's defaults carry) is every class's.
local OWNER={}
local function Own(classes,keys) for _,k in ipairs(keys) do OWNER[k]=classes end end
Own({ROGUE=true,DRUID=true},{'stealth','behindError','opener'})
Own({ROGUE=true,DRUID=true,WARRIOR=true},{'hold','sound','aboveCharacter','cue'})
Own({ROGUE=true,WARRIOR=true},{'reactive'})
Own({ROGUE=true},{'openerRogue','riposte','snd','sndWarn','sndPoints','venom','venomWarn','venomPoints'})
Own({DRUID=true},{'form','openerDruid'})
Own({WARRIOR=true},{'stance','overpower','revenge','execute','victoryRush','stanceHint'})
Own({PALADIN=true},{'judge','judgeWarn','judgeMissing'})
OWNER.procGlow={}
for c,list in pairs(PROCS) do
    OWNER.procGlow[c]=true
    for _,p in ipairs(list) do OWNER[p.key]={[c]=true};if p.stacks then OWNER[p.stacks]={[c]=true} end end
end
C.CUE_OWNER=OWNER
local function Mine(k,class) local o=OWNER[k];return o==nil or o[class]==true end
-- class (classCues only): reset that class's keys and colors; nil: every key (the other tables).
local function ResetColours(s,class)
    if not class or not Table(s.colors) then s.colors=nil;return end
    for k in pairs(s.colors) do if Mine(k,class) then s.colors[k]=nil end end
end
local function ResetKeys(key,keep,class)
    local s=Settings(key)
    if key~='classCues' then for _,k in ipairs(BAR_KIT_KEYS) do s[k]=nil end end
    for k,v in pairs(SPEC[key].DEFAULTS) do if not keep[k] and (not class or Mine(k,class)) then s[k]=v end end
    -- Glow choices go back to their defaults too (the set-once default refills them).
    for k in pairs(s) do if type(k)=='string' and SPEC[key].DEFAULTS[k]==nil and k:find('Glow%u') and not keep[k] then s[k]=nil end end
    -- The Unlock Mode position stays (AGENTS P4, F4.R360-RESETS).
    ResetColours(s,class)
    -- The kit's settings cache validates once per table: validate again so the set-once glow defaults refill.
    if NS.InvalidateSettings then NS.InvalidateSettings(key) end
end

-- Resource Bars > BEHIND INDICATOR (rogue, druid).
-- Hover tooltips for rows that had none (player, 2026-10-06), see NS.EllesmereTipRows.
local TIPS={Shape='Color Block fills the indicator, Bar Under Text draws a strip under the word, Text Only shows just the word.',
    ['Sound When In Front']='Plays when the indicator turns to In Front.',
    ['Only In Combat']='Shows only while you are in combat.',
    ['Behind Indicator Text']='Shows a word on the indicator (BEHIND, FRONT, LIKELY). Change the words in the cog.',
    ['Behind Label']='The word shown while you are behind. Empty shows none.',['In Front Label']='The word shown while you are in front. Empty shows none.',
    ['Likely Behind Label']='The word shown while you are probably behind. Empty shows none.',['Unknown Label']='The word shown while it is not known. Empty shows none.',
    ['Text Outline']='Theme Outline follows the theme preset; the others set this text\'s own outline.',
    ['Spark Width']='Width of the spark line, in pixels.',['Spark Opacity %']='How opaque the spark is.',
    ['Tick Bar Width']='Width of the own tick bar, used when Ellesmere\'s power bar is off or Own Tick Bar is chosen.',
    ['Tick Bar Height']='Height of the own tick bar.',['Tick Bar Opacity %']='How opaque the own tick bar\'s track is.',
    ['Opener Without A Dagger']='The opener named when your main hand is not a dagger.',
    ['Preferred Opener']='The opener named from Prowl: Ravage (from behind only) or Pounce.',
    ['Expiring At (sec)']='Warns when Slice and Dice has this many seconds left.',
    ['Minimum Combo Points']='Asks for Slice and Dice only with at least this many combo points.',
    ['State Cue Sound']='The sound a state cue plays when it appears.',
    function(key,owner) if owner=='Reactive Ability Glow' then return key..' glows while it can be cast.' end end}
function NS.AddEllesmereBehindOptions(Row)
    if NS.EllesmereTipRows then Row=NS.EllesmereTipRows(Row,TIPS) end
    if NS.EllesmereAutoDependsOn then Row=NS.EllesmereAutoDependsOn(Row) end
    local class=Class()
    if not CLASS.behind[class] then return end
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then
        Row({type='label',text='Behind Indicator'},{type='label',text='Likely Behind'})
        Row({type='label',text='Evidence Hold (sec)'},{type='label',text='Sound When In Front'})
        Row({type='label',text='Only In Melee Range'},{type='label',text='Only In Combat'})
        Row({type='label',text='Behind Indicator Text'},{type='label',text='Behind Border Size'})
        Row({type='label',text='Behind Border Style'},{type='label',text='Behind Background Opacity %'})
        Row({type='label',text='Behind Bar Texture'},{type='label',text=''})
        Row({type='label',text='In Front Glow'},{type='label',text=''})
        Row({type='label',text='Reset Behind Colors'},{type='label',text='Reset Behind Indicator'})
        return
    end
    local function S() return NS.EllesmereBehindSettings() end
    local Set=Setter('behindIndicator',function() if block then LayoutBehind() end end)
    local function Off() return not S().enabled end
    local repaint=function() if block then PaintBehind() end end
    local behindSpell=SpellName(class=='DRUID' and SPELL.shred or SPELL.backstab) or (class=='DRUID' and 'Shred' or 'Backstab')
    local main={type='toggle',text='Behind Indicator',
        tooltip='A block under the range indicator. In Front: your target is attacking you (mobs face what they attack) or the game said you must be behind. Behind: '..behindSpell..' or another behind-only ability just landed. Unknown otherwise. Forever has no facing API, so this follows that evidence.',
        getValue=function() return S().enabled end,setValue=function(v) Set('enabled',v) end}
    main.swatches={Swatch('behindIndicator','behind','Behind Color',repaint),Swatch('behindIndicator','front','In Front Color',repaint),
        Swatch('behindIndicator','neutral','Unknown Color',repaint),Swatch('behindIndicator','likely','Likely Behind Color',repaint)}
    main.preview={tip='Preview Behind, then In Front',show=NS.PreviewEllesmereBehind,hide=NS.EndEllesmereBehindPreview,duration=3,disabled=Off,disabledTooltip='Behind Indicator'}
    main.cog={title='Behind Indicator Layout',disabled=Off,disabledTooltip='Behind Indicator',rows={
        {type='dropdown',label='Shape',values={block='Color Block',bar='Bar Under Text',text='Text Only'},order={'block','bar','text'},
            get=function() return S().shape end,set=function(v) Set('shape',v) end},
        {type='slider',label='Width',min=16,max=200,step=1,get=function() return S().width end,set=function(v) Set('width',v) end},
        {type='slider',label='Height',min=4,max=40,step=1,get=function() return S().height end,set=function(v) Set('height',v) end},
        {type='slider',label='Opacity %',min=10,max=100,step=5,get=function() return math.floor(S().opacity*100+.5) end,
            set=function(v) if Number(v) then Set('opacity',v/100) end end},
        {type='slider',label='Font Size',min=8,max=20,step=1,get=function() return S().fontSize end,set=function(v) Set('fontSize',v) end}}}
    Row(main,{type='toggle',text='Likely Behind',disabled=Off,disabledTooltip='Behind Indicator',
        tooltip='While your target attacks someone else, the indicator says Likely: it is probably facing them.',
        getValue=function() return S().likely end,setValue=function(v) Set('likely',v) end})
    Row({type='slider',text='Evidence Hold (sec)',min=1,max=10,step=.5,disabled=Off,disabledTooltip='Behind Indicator',
        tooltip='How long a landed behind-only ability or a "must be behind" error keeps the indicator on Behind or In Front.',
        getValue=function() return S().hold end,setValue=function(v) Set('hold',v) end},
        {type='dropdown',text='Sound When In Front',values=SOUND_VALUES,order=SOUND_ORDER,disabled=Off,disabledTooltip='Behind Indicator',
        getValue=function() return S().sound end,
        setValue=function(v) Set('sound',v);if NS.PlayEllesmereCueSound then NS.PlayEllesmereCueSound(v,'classCuesFrontPreview') end end})
    Row({type='toggle',text='Only In Melee Range',disabled=Off,disabledTooltip='Behind Indicator',
        tooltip='Shows only while your target is in melee range (an unreadable range still shows it).',
        getValue=function() return S().meleeOnly end,setValue=function(v) Set('meleeOnly',v) end},
        {type='toggle',text='Only In Combat',disabled=Off,disabledTooltip='Behind Indicator',
        getValue=function() return S().combatOnly end,setValue=function(v) Set('combatOnly',v) end})
    local text={type='toggle',text='Behind Indicator Text',disabled=Off,disabledTooltip='Behind Indicator',
        getValue=function() return S().text end,setValue=function(v) Set('text',v) end}
    local function Label(label,k) return {type='input',label=label,get=function() return S()[k] end,set=function(v) Set(k,v) end} end
    text.cog={title='Behind Indicator Text',disabled=function() return Off() or not S().text end,disabledTooltip='Behind Indicator Text',rows={
        Label('Behind Label','labelBehind'),Label('In Front Label','labelFront'),Label('Likely Behind Label','labelLikely'),Label('Unknown Label','labelNeutral')}}
    text.cog.rows[#text.cog.rows+1]={type='dropdown',label='Text Outline',values={theme='Theme Outline',outline='Outline',thick='Thick Outline',none='None'},
        order={'theme','outline','thick','none'},get=function() return S().outline end,set=function(v) Set('outline',v) end}
    -- Cast Bar kit rows (Kit v2, patch 2 agent M): Border Style | Border Size (color), Background,
    -- Texture. Older cores: the plain Border Size slider. Move the indicator in Unlock Mode.
    if NS.EllesmereBarStyleRows then
        Row(text,Blank())
        local live=setmetatable({},{__index=function(_,k) return BehindBarDefaults(S())[k] end})
        NS.EllesmereBarStyleRows(Row,'Behind',S,function() if block then LayoutBehind();PaintBehind() end end,{defaults=live,fill=false,smooth=false,disabled=Off,why='Behind Indicator'})
    else
        Row(text,{type='slider',text='Behind Border Size',min=0,max=4,step=1,disabled=Off,disabledTooltip='Behind Indicator',
            tooltip='Border thickness in pixels. 0 hides the border. Move the indicator in Unlock Mode: Behind Indicator.',
            getValue=function() return S().borderSize end,setValue=function(v) Set('borderSize',v) end})
    end
    -- In Front Glow (patch 2 B6, agent M).
    local glow=NS.EllesmereGlowRow and NS.EllesmereGlowRow('In Front',S,function() if block then LayoutBehind();PaintBehind() end end,{prefix='frontGlow',host='bar',disabled=Off,why='Behind Indicator',
        tooltip='A glow on the indicator while it reads In Front. None by default.'})
    if glow then Row(glow,Blank()) end
    Row(SoloReset('Behind Colors',function() S().colors=nil;repaint() end,'Restores the Behind, In Front, Unknown and Likely colors.'),Blank())
    -- F4.R360-RESETS (AGENTS P4): the switches and the Unlock Mode position stay.
    local behindReset=SoloReset('Behind Indicator',function() ResetKeys('behindIndicator',{enabled=true,likely=true,meleeOnly=true,combatOnly=true,text=true});if block then LayoutBehind() end;Sync() end,
        'Restores the Behind Indicator look, timing, sound, labels and colors. Behind Indicator, Likely Behind, Only In Melee Range, Only In Combat, Behind Indicator Text and the position stay.')
    behindReset.resetKeeps={'Behind Indicator','Likely Behind','Only In Melee Range','Only In Combat','Behind Indicator Text'}
    Row(behindReset,Blank())
end

-- Resource Bars > ENERGY TICK (rogue, druid in Cat Form).
function NS.AddEllesmereEnergyTickOptions(Row)
    if NS.EllesmereTipRows then Row=NS.EllesmereTipRows(Row,TIPS) end
    if NS.EllesmereAutoDependsOn then Row=NS.EllesmereAutoDependsOn(Row) end
    if not CLASS.tick[Class()] then return end
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then
        Row({type='label',text='Energy Tick Spark'},{type='label',text='Energy Tick Placement'})
        Row({type='label',text='Tick Bar Border Size'},{type='label',text='Reset Energy Tick'})
        Row({type='label',text='Tick Bar Border Style'},{type='label',text='Tick Bar Background Opacity %'})
        Row({type='label',text='Tick Bar Bar Texture'},{type='label',text=''})
        return
    end
    local function S() return NS.EllesmereEnergyTickSettings() end
    local Set=Setter('energyTick',function() if spark then LayoutSpark() end end)
    local function Off() return not S().enabled end
    local main={type='toggle',text='Energy Tick Spark',
        tooltip='Energy comes in ticks of 20 every 2 seconds. A spark sweeps across the energy bar to the next tick, while your energy is below full. Learned from your own ticks: it starts after the first one.',
        getValue=function() return S().enabled end,setValue=function(v) Set('enabled',v) end}
    main.swatches={Swatch('energyTick','tick','Spark Color',function() if spark then LayoutSpark() end end)}
    main.preview={tip='Preview the spark',show=NS.PreviewEllesmereEnergyTick,hide=NS.EndEllesmereEnergyTickPreview,duration=4,disabled=Off,disabledTooltip='Energy Tick Spark'}
    main.cog={title='Energy Tick Spark',disabled=Off,disabledTooltip='Energy Tick Spark',rows={
        {type='slider',label='Spark Width',min=1,max=6,step=1,get=function() return S().width end,set=function(v) Set('width',v) end},
        {type='slider',label='Spark Opacity %',min=10,max=100,step=5,get=function() return math.floor(S().opacity*100+.5) end,
            set=function(v) if Number(v) then Set('opacity',v/100) end end},
        {type='slider',label='Tick Bar Width',min=40,max=300,step=1,get=function() return S().barWidth end,set=function(v) Set('barWidth',v) end},
        {type='slider',label='Tick Bar Height',min=2,max=20,step=1,get=function() return S().barHeight end,set=function(v) Set('barHeight',v) end},
        not NS.EllesmereBarStyleRows and {type='slider',label='Tick Bar Opacity %',min=0,max=100,step=5,get=function() return math.floor(S().barOpacity*100+.5) end,
            set=function(v) if Number(v) then Set('barOpacity',v/100) end end} or nil}}
    Row(main,{type='dropdown',text='Energy Tick Placement',values={power='On The Power Bar',standalone='Own Tick Bar'},order={'power','standalone'},
        disabled=Off,disabledTooltip='Energy Tick Spark',
        tooltip='On The Power Bar draws over Ellesmere\'s power bar (its own tick bar when that bar is off). Own Tick Bar moves in Unlock Mode: Energy Tick.',
        getValue=function() return S().place end,setValue=function(v) Set('place',v) end})
    -- Cast Bar kit rows for the own tick bar (Kit v2, patch 2 agent M); older cores: Border Size only.
    -- N34: confirmed, alone on the last row, never packed beside a lone Energy Tick Spark (RU-B11-01, SC6C-2).
    local reset=SoloReset('Energy Tick',function() ResetKeys('energyTick',{enabled=true});if spark then LayoutSpark() end;Sync() end,
        'Restores the spark and tick bar look. Energy Tick Spark and the tick bar position stay; ticks are learned from your own energy gains.')
    reset.resetKeeps={'Energy Tick Spark'}
    if NS.EllesmereBarStyleRows then
        local live=setmetatable({},{__index=function(_,k) return TickBarDefaults(S())[k] end})
        NS.EllesmereBarStyleRows(Row,'Tick Bar',S,function() if spark then LayoutSpark() end end,{defaults=live,fill=false,smooth=false,disabled=Off,why='Energy Tick Spark'})
        Row(reset,Blank())
    else
        Row({type='slider',text='Tick Bar Border Size',min=0,max=4,step=1,disabled=Off,disabledTooltip='Energy Tick Spark',
            tooltip='Border thickness of the own tick bar in pixels. 0 hides the border.',
            getValue=function() return S().borderSize end,setValue=function(v) Set('borderSize',v) end},Blank())
        Row(reset,Blank())
    end
end

-- Forever Proc Glow rows (agent M): the toggle with one switch per proc in its cog (stack counts
-- where a proc stacks), and, when withStyle, the glow style row (the reactive glows' prefix).
function NS.AddEllesmereProcGlowRows(Row,withStyle)
    local list=PROCS[Class() or '']
    if not list then return end
    local function S() return NS.EllesmereClassCueSettings() end
    local Set=Setter('classCues')
    local names,live0={},false
    for _,p in ipairs(list) do names[#names+1]=p.label;if Route0Live(p) then live0=true end end
    local main={type='toggle',text='Forever Proc Glow',
        tooltip='While a Forever proc is up, the ability it empowers glows on your action bars ('..table.concat(names,', ')..'). '..(live0 and 'Out of combat it reads your buffs; in a fight it reads the spell\'s own cast time and cost, so only talents you have can light it. Off by default.' or 'Read from your buffs, so only talents you have can light it. Off by default.'),
        getValue=function() return S().procGlow end,setValue=function(v) Set('procGlow',v) end}
    local rows={}
    for _,p in ipairs(list) do
        local spell=SpellName(p.spells[1])
        rows[#rows+1]={type='toggle',label=p.label,tooltip=p.tooltip or (p.label..' lights '..(spell or 'its spell')..'.'),get=function() return S()[p.key] end,set=function(v) Set(p.key,v) end}
        if p.stacks then
            local l=SPEC.classCues.LIMITS[p.stacks]
            rows[#rows+1]={type='slider',label=p.label..' Stacks',min=l[1],max=l[2],step=1,tooltip='Glows from this many stacks.',
                get=function() return S()[p.stacks] end,set=function(v) Set(p.stacks,v) end}
        end
    end
    main.cog={title='Forever Proc Glow',disabled=function() return not S().procGlow end,disabledTooltip='Forever Proc Glow',rows=rows}
    -- Other glows of this class on the same style (C.STYLE_MASTERS): the row is "Glow Style", greyed only
    -- while every one of them is off, and its reason names them all (PAL1R-1).
    local masters=withStyle and C.STYLE_MASTERS[Class() or ''] or nil
    local why,also='Forever Proc Glow',''
    if masters then for _,m in ipairs(masters) do why=why..' or '..m.label;also=also..' and '..m.label end end
    local function StyleOff()
        local s=S()
        if s.procGlow then return false end
        if masters then for _,m in ipairs(masters) do if s[m.key] then return false end end end
        return true
    end
    local style=withStyle and NS.EllesmereGlowRow and NS.EllesmereGlowRow('Forever Proc',NS.EllesmereClassCueSettings,Sync,{prefix='reactiveGlow',
        disabled=StyleOff,why=why,
        tooltip=masters and ('The glow of Forever Proc Glow'..also..'. Match Action Bars follows the Ellesmere action bars proc glow.')
            or 'The glow on the empowered ability. Match Action Bars follows the Ellesmere action bars proc glow.'})
    if style then style.text=masters and 'Glow Style' or style.text..' Style' end
    Row(main,style or Blank())
end

-- Lane cue rows (Venom, Judgement; agent R): toggle, color swatch, timing in the cog with the lane
-- and sound (NS.AttachEllesmereWarningOverrides, the Hunter Cues pattern) and a preview eye.
local function LaneCueRow(text,k,lane,tooltip,swatch,rows)
    local function S() return NS.EllesmereClassCueSettings() end
    local Set=Setter('classCues')
    local function Off() return not S()[k] end
    local cfg={type='toggle',text=text,tooltip=tooltip,getValue=function() return S()[k] end,setValue=function(v) Set(k,v) end}
    cfg.swatches={swatch}
    cfg.cog={title=text,disabled=Off,disabledTooltip=text,rows=rows}
    if NS.AttachEllesmereWarningOverrides then NS.AttachEllesmereWarningOverrides(cfg,lane,function() return S()[k]==true end) end
    cfg.preview={tip='Preview the '..text,duration=3,disabled=Off,disabledTooltip=text,
        show=function() C.PreviewLane(lane) end,hide=EndLanePreview}
    return cfg
end
local function Slider(label,k,step,tooltip)
    local l=SPEC.classCues.LIMITS[k]
    local Set=Setter('classCues')
    return {type='slider',label=label,min=l[1],max=l[2],step=step,tooltip=tooltip,
        get=function() return NS.EllesmereClassCueSettings()[k] end,set=function(v) Set(k,v) end}
end
-- The row tools the class files build their cue rows with (F1.4): NS.EllesmereVenomCueRow and
-- NS.EllesmereSnDCueRow (ClassRogue.lua), NS.EllesmereJudgementCueRow (ClassPaladin.lua),
-- NS.EllesmereStanceHintRow (ClassWarrior.lua).
C.LaneCueRow,C.Slider,C.Setter,C.Swatch=LaneCueRow,Slider,Setter,Swatch

-- Reset Class Cues, one confirmed Reset for the section (F8.BUG1, F8.RR-06): only this class's keys and
-- colors (OWNER); which cues are on stays (the false-default switches, Above Character In Combat too: AGENTS P4,
-- F4.R360-RESETS).
-- extra: a class file's own section part (the shaman's Totems Left Behind) reset with it; keeps: the
-- switch rows it leaves (resetKeeps).
local function ClassCueReset(class,tip,keeps,extra)
    local function Reset()
        local keep={}
        for k,v in pairs(SPEC.classCues.DEFAULTS) do if v==false then keep[k]=true end end
        ResetKeys('classCues',keep,class)
        if extra then extra() end
        Sync()
    end
    return SoloReset('Class Cues',Reset,tip,keeps)
end
C.ClassCueReset=ClassCueReset
-- Warnings > CLASS CUES (rogue, druid, warrior; the proc glow for mage, shaman, warlock, paladin).
function NS.AddEllesmereClassCueOptions(Row)
    if NS.EllesmereTipRows then Row=NS.EllesmereTipRows(Row,TIPS) end
    if NS.EllesmereAutoDependsOn then Row=NS.EllesmereAutoDependsOn(Row) end
    local class=Class()
    if not CLASS.cues[class] then return end
    local rogue,druid,warrior=class=='ROGUE',class=='DRUID',class=='WARRIOR'
    local procList=PROCS[class]
    -- Mage, shaman, warlock and paladin: only the Forever Proc Glow rows.
    if not (rogue or druid or warrior) then
        local paladin=class=='PALADIN'
        -- Undead And Demon Glow (paladin, F8.PAL1): ClassPaladin.lua; it fills Judgement Cue's blank half (D3).
        local undead=paladin and NS.EllesmereUndeadGlowRow~=nil
        if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then
            Row({type='label',text='Forever Proc Glow'},{type='label',text=C.STYLE_MASTERS[class] and 'Glow Style' or 'Forever Proc Glow Style'})
            if NS.EllesmereTotemsBehindRows then NS.EllesmereTotemsBehindRows(Row) end -- shaman: ClassShaman.lua (F8.SHA1)
            if paladin then Row({type='label',text='Judgement Cue'},{type='label',text=undead and 'Undead And Demon Glow' or ''}) end
            Row({type='label',text='Reset Class Cues'},{type='label',text=''})
            return
        end
        NS.AddEllesmereProcGlowRows(Row,true)
        local keeps={'Forever Proc Glow'}
        -- Totems Left Behind (shaman, F8.SHA1): its rows in ClassShaman.lua; Reset Class Cues resets it too
        -- (scope SHA-NEW-1 rows: "the new keys join it"; F8.RR-06), through the function its rows return.
        local totems,totemKeeps
        if NS.EllesmereTotemsBehindRows then totems,totemKeeps=NS.EllesmereTotemsBehindRows(Row) end
        for _,label in ipairs(type(totemKeeps)=='table' and totemKeeps or {}) do keeps[#keeps+1]=label end
        if paladin then
            local glow=undead and NS.EllesmereUndeadGlowRow() or nil
            local judge=NS.EllesmereJudgementCueRow and NS.EllesmereJudgementCueRow() or nil
            if glow or judge then Row(judge or glow,judge and glow or Blank()) end
            if judge then keeps[#keeps+1]='Judgement Cue' end
            if glow then keeps[#keeps+1]='Undead And Demon Glow' end
        end
        local tip=paladin and 'Restores the proc glow, Undead And Demon Glow and Judgement Cue settings and colors. Which of them are on stays as it is.'
            or totems and 'Restores the proc glow and Totems Left Behind settings: the Re-Drop Warning, the lane and sound, the glow styles and the color. Which of them are on stays as it is.'
            or 'Restores the proc glow settings. Whether the glow is on stays as it is.'
        Row(ClassCueReset(class,tip,keeps,type(totems)=='function' and totems or nil),Blank())
        return
    end
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then
        Row({type='label',text='Forever Proc Glow'},{type='label',text='Forever Proc Glow Style'})
        if rogue then Row({type='label',text='Stealth First Cue'},{type='label',text='Must Be Behind Cue'})
            Row({type='label',text='Stealth Opener Cue'},{type='label',text='Riposte Glow'})
            Row({type='label',text='Slice And Dice Cue'},{type='label',text='Venom Cue'})
            Row({type='label',text='Cue Hold (sec)'},{type='label',text=''})
        elseif druid then Row({type='label',text='Prowl First Cue'},{type='label',text='Leave Form Cue'})
            Row({type='label',text='Must Be Behind Cue'},{type='label',text='Prowl Opener Cue'})
        else Row({type='label',text='Wrong Stance Cue'},{type='label',text='Reactive Ability Glow'})
            Row({type='label',text='Stance Mismatch Hint'},{type='label',text='Cue Hold (sec)'}) end
        return
    end
    local function S() return NS.EllesmereClassCueSettings() end
    local Set=Setter('classCues')
    local function Toggle(text,k,tooltip,disabled,disabledTooltip)
        return {type='toggle',text=text,tooltip=tooltip,disabled=disabled,disabledTooltip=disabledTooltip,
            getValue=function() return S()[k] end,setValue=function(v) Set(k,v) end}
    end
    local function NoState()
        local s=S()
        if warrior then return not s.stance end
        return not (s.stealth or s.behindError or druid and s.form)
    end
    local stealthText=druid and 'Prowl First Cue' or 'Stealth First Cue'
    local stateCue=warrior and Toggle('Wrong Stance Cue','stance','When an ability fails because of your stance, the lane names the stance it needs (for example BATTLE STANCE).')
        or Toggle(stealthText,'stealth','When an ability fails because it needs '..(druid and 'Prowl' or 'Stealth')..', the warning lane says '..(druid and 'PROWL FIRST' or 'STEALTH FIRST')..'.')
    stateCue.swatches={Swatch('classCues','cue','State Cue Color')}
    stateCue.preview={tip='Preview the class cues',show=NS.PreviewEllesmereClassCues,hide=NS.EndEllesmereClassCuesPreview,duration=3}
    local behindCue=Toggle('Must Be Behind Cue','behindError','When an ability fails because you are not behind your target, the lane says GET BEHIND (the Behind Indicator also turns In Front).')
    if rogue then
        Row(stateCue,behindCue)
        local opener=Toggle('Stealth Opener Cue','opener','While stealthed with a hostile target in melee or within 10 yards: Ambush with a dagger in your main hand, else your chosen opener. In front of the target, behind-only openers are skipped.')
        opener.swatches={Swatch('classCues','opener','Opener Color')}
        opener.cog={title='Stealth Opener',disabled=function() return not S().opener end,disabledTooltip='Stealth Opener Cue',rows={
            {type='dropdown',label='Opener Without A Dagger',values={garrote=SpellName(SPELL.garrote) or 'Garrote',cheap=SpellName(SPELL.cheap) or 'Cheap Shot'},order={'garrote','cheap'},
                get=function() return S().openerRogue end,set=function(v) Set('openerRogue',v) end}}}
        local riposte=Toggle('Riposte Glow','reactive','While Riposte can be cast (after a parry), its action buttons glow like a proc, using your Action Bars Proc Glow style and color.')
        Row(opener,riposte)
        local glowRow=NS.EllesmereGlowRow and NS.EllesmereGlowRow('Riposte',NS.EllesmereClassCueSettings,Sync,{prefix='reactiveGlow',disabled=function() return not (S().reactive or S().procGlow) end,why='Riposte Glow'})
        if glowRow then glowRow.text=glowRow.text..' Style';Row(glowRow,Blank()) end
        NS.AddEllesmereProcGlowRows(Row,false)
        -- Slice and Dice and Venom: ClassRogue.lua (F1.4).
        if NS.EllesmereSnDCueRow and NS.EllesmereVenomCueRow then Row(NS.EllesmereSnDCueRow(Toggle),NS.EllesmereVenomCueRow()) end
    elseif druid then
        Row(stateCue,Toggle('Leave Form Cue','form','When something fails because you are shapeshifted, the lane says LEAVE FORM; when it needs a form, it names the form.'))
        local opener=Toggle('Prowl Opener Cue','opener','While in Prowl with a hostile target in melee or within 10 yards: Ravage or Pounce. In front of the target, Ravage (behind only) is skipped.')
        opener.swatches={Swatch('classCues','opener','Opener Color')}
        opener.cog={title='Prowl Opener',disabled=function() return not S().opener end,disabledTooltip='Prowl Opener Cue',rows={
            {type='dropdown',label='Preferred Opener',values={ravage=SpellName(SPELL.ravage) or 'Ravage',pounce=SpellName(SPELL.pounce) or 'Pounce'},order={'ravage','pounce'},
                get=function() return S().openerDruid end,set=function(v) Set('openerDruid',v) end}}}
        Row(behindCue,opener)
        NS.AddEllesmereProcGlowRows(Row,true)
    else
        local reactive=Toggle('Reactive Ability Glow','reactive','While Overpower, Revenge, Execute or Victory Rush can be cast, its action buttons glow like a proc, using your Action Bars Proc Glow style and color.')
        local function Sub(label,k) return {type='toggle',label=label,get=function() return S()[k] end,set=function(v) Set(k,v) end} end
        reactive.cog={title='Reactive Ability Glow',disabled=function() return not S().reactive end,disabledTooltip='Reactive Ability Glow',rows={
            Sub(SpellName(SPELL.overpower) or 'Overpower','overpower'),Sub(SpellName(SPELL.revenge) or 'Revenge','revenge'),
            Sub(SpellName(SPELL.execute) or 'Execute','execute'),Sub(SpellName(SPELL.victoryRush) or 'Victory Rush','victoryRush')}}
        Row(stateCue,reactive)
        local glowRow=NS.EllesmereGlowRow and NS.EllesmereGlowRow('Reactive Ability',NS.EllesmereClassCueSettings,Sync,{prefix='reactiveGlow',disabled=function() return not S().reactive end,why='Reactive Ability Glow'})
        if glowRow then glowRow.text=glowRow.text..' Style';Row(glowRow,Blank()) end
        -- The stance hint: ClassWarrior.lua (F1.4).
        if NS.EllesmereStanceHintRow then Row(NS.EllesmereStanceHintRow(Toggle),Blank()) end
    end
    Row({type='slider',text='Cue Hold (sec)',min=.5,max=5,step=.5,disabled=NoState,disabledTooltip=warrior and 'Wrong Stance Cue' or stealthText,
        tooltip='How long a state cue stays in the warning lane.',getValue=function() return S().hold end,setValue=function(v) Set('hold',v) end},
        {type='dropdown',text='State Cue Sound',values=SOUND_VALUES,order=SOUND_ORDER,disabled=NoState,disabledTooltip=warrior and 'Wrong Stance Cue' or stealthText,
        getValue=function() return S().sound end,
        setValue=function(v) Set('sound',v);if NS.PlayEllesmereCueSound then NS.PlayEllesmereCueSound(v,'classCuesStatePreview') end end})
    Row(Toggle('Above Character In Combat','aboveCharacter','State cues and the stance hint go above your character in combat, like other act-now warnings.'),Blank())
    Row(SoloReset('Class Cue Colors',function() ResetColours(S(),class) end,'Puts the class cue colors back to their defaults.'),Blank())
    local keeps=rogue and {stealthText,'Must Be Behind Cue','Stealth Opener Cue','Riposte Glow','Forever Proc Glow','Slice And Dice Cue','Venom Cue'}
        or druid and {stealthText,'Leave Form Cue','Must Be Behind Cue','Prowl Opener Cue','Forever Proc Glow'}
        or {'Wrong Stance Cue','Reactive Ability Glow','Stance Mismatch Hint'}
    keeps[#keeps+1]='Above Character In Combat'
    Row(ClassCueReset(class,'Restores the class cue settings. Which cues are on and Above Character In Combat stay as they are.',keeps),Blank())
end

-- The engine's guarded reads and lane tools for the class files (F1.4). Cfg / Cls: the classCues
-- settings and the class as of the last sync; CuesOn: the class cues are listening.
C.kit={Plain=Plain,Number=Number,Text=Text,Table=Table,Read=Read,Now=Now,SpellName=SpellName,Known=Known,Yes=Yes,
    HostileTarget=HostileTarget,InCombat=InCombat,TargetHealth=TargetHealth,Solo=Solo,After=After,
    ColourList=ColourList,BoundaryTimer=BoundaryTimer,AuraHidden=AuraHidden,
    Show=function(...) return Show(...) end,Hide=function(...) return Hide(...) end,
    Cfg=function() return ccfg end,Cls=function() return cls end,CuesOn=function() return on.cues end}
NS.ClassCues=C

NS.On('PLAYER_LOGIN','classCues.boot',function() NS.Off('PLAYER_LOGIN','classCues.boot');Sync() end)
