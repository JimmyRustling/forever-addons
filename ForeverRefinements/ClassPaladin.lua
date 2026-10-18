if EUI_CLIENT_BLOCKED then return end
-- Paladin only (F1.4, 2026-10-08; AGENTS.md P8: "class specific files should be class specific").
-- The Judgement Cue, moved out of ClassCues.lua as it was (coverage audit G9). Forever Judgements
-- last 40 s and keep the seal; Holy Strike with Sacred Arbiter refreshes them. Ellesmere's target
-- and plate auras already show the debuff, so this is a lane cue only: expiring, or missing in
-- combat. "Missing" waits until a Judgement of yours has left a debuff this session, or the seal
-- you judged is one that leaves one (a paladin judging Righteousness, Command or Fury, which leave
-- none, is never told to judge). Aura reads can turn secret in combat: the last readable answer is
-- kept, and a Judgement or a refreshing Holy Strike cast counts as the debuff's time on the target
-- (40 s; Justice 10 s) until a readable read says otherwise. It plugs into the
-- class cue engine (ClassCues.lua, C.RegisterFeature): same settings (classCues.judge*), lane
-- (classCueJudgement) and row. Other classes load nothing.
local NS=_G.FHKEllesmereNS
local C=NS and NS.ClassCues
if not C or not C.RegisterFeature then return end
do
    local ok,_,class=pcall(UnitClass,'player')
    if ok and type(class)=='string' and class~='PALADIN' then return end
end
local K=C.kit
local Plain,Number,Now,Known,SpellName=K.Plain,K.Number,K.Now,K.Known,K.SpellName
local Show,Hide,ColourList=K.Show,K.Hide,K.ColourList
-- Forever (foreverdb.net, E1): Judgement 20271 (40 s, keeps the seal); Holy Strike 10333 and
-- Sacred Arbiter 1311087 (Holy Strike refreshes every Judgement on the target).
local SPELL={judgement=20271,holyStrike=10333,sacredArbiter=1311087}
C.PALADIN_SPELL=SPELL
-- The Judgements that leave a debuff on the target (rank 1 IDs; names cover every rank).
-- Righteousness, Command and Fury hit once and leave nothing. PROBE (E3): the debuff names on Forever.
local JUDGEMENT_DEBUFFS={{21183,'Judgement of the Crusader'},{20185,'Judgement of Light'},{20186,'Judgement of Wisdom'},{20184,'Judgement of Justice'}}
C.JUDGEMENT_DEBUFFS=JUDGEMENT_DEBUFFS
local JUDGE_IDS={}
for i,d in ipairs(JUDGEMENT_DEBUFFS) do JUDGE_IDS[i]=d[1] end
local JUDGEMENT_DURATION=40
-- Seal evidence (F8, CLASS_NEEDS_WARRIOR_PALADIN_ROGUE CN-02): in combat the debuff reads come back
-- empty (R3-5), so whether your Judgement leaves a debuff follows the seal you last cast (your own
-- cast events stay readable). Client tables 1.60.1.70291 (reference use): every seal lasts 30 s;
-- Judgement of the Crusader 21183, of Light 20185 and of Wisdom 20186 last 40 s, of Justice 20184
-- 10 s; Righteousness, Command and Fury leave none. judge: the debuff's seconds, or false.
local SEALS={{ids={21082,20162},judge=40},{ids={20165},judge=40},{ids={20166},judge=40},{ids={20164},judge=10},
    {ids={21084,20154},judge=false},{ids={20375},judge=false},{ids={1311649,20163},judge=false}}
C.PALADIN_SEALS=SEALS
local SEAL_DURATION=30
local sealByName={}
local seal={row=nil,at=nil} -- the seal you cast last, and when

local judge={expires=nil,token=0,timerAt=nil,cast=nil,dur=JUDGEMENT_DURATION}
local judgeLeaves=nil -- true: your Judgements leave a debuff; false: the last one left none; nil: not seen
local judgeNames={}
local function RefreshJudgeNames()
    for i=#judgeNames,1,-1 do judgeNames[i]=nil end
    local seen={}
    for _,d in ipairs(JUDGEMENT_DEBUFFS) do
        for _,n in ipairs({SpellName(d[1]) or false,d[2]}) do
            if n and not seen[n] then seen[n]=true;judgeNames[#judgeNames+1]=n end
        end
    end
    for k in pairs(sealByName) do sealByName[k]=nil end
    for _,row in ipairs(SEALS) do
        for _,id in ipairs(row.ids) do local n=SpellName(id);if n then sealByName[n]=row end end
    end
end
C.JudgeNames=function() if not judgeNames[1] then RefreshJudgeNames() end return judgeNames end
local function ReadJudge()
    local get=C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
    if type(get)~='function' or not K.HostileTarget() then return end
    if not judgeNames[1] then RefreshJudgeNames() end
    local best=false
    for _,name in ipairs(judgeNames) do
        local ok,a=pcall(get,'target',name,'HARMFUL|PLAYER')
        if not ok or not Plain(a) then return end
        if type(a)=='table' then
            local exp=a.expirationTime
            -- SC6C-5: an unreadable (secret) or missing expiry is unknown, never 'never expires': keep the estimate.
            if not Number(exp) then return end
            exp=exp>0 and exp or math.huge
            if not best or exp>best then best=exp end
        end
    end
    -- R3-5: while the client restricts auras, nothing is unknown, not missing.
    if not best and K.AuraHidden(JUDGE_IDS) then return end
    judge.expires=best
    if best then judgeLeaves=true
    elseif judge.cast and Now()-judge.cast<=1.5 then judgeLeaves=false end
end
function C.JudgeState(now)
    local s=K.Cfg()
    if not (K.CuesOn() and s and s.judge and K.Cls()=='PALADIN') or not Known(SPELL.judgement) then return nil end
    if not K.InCombat() or not K.HostileTarget() then return nil end
    now=now or Now()
    local missing=s.judgeMissing and judgeLeaves==true and 'missing' or nil
    if judge.expires==false then return missing end
    if not Number(judge.expires) then return nil end
    if judge.expires<=now then return missing end
    if judge.expires-now<=s.judgeWarn then return 'expiring',judge.expires end
    return nil,judge.expires
end
function C.CheckJudge()
    local now,s=Now(),K.Cfg()
    ReadJudge()
    local state,expires=C.JudgeState(now)
    K.BoundaryTimer(judge,expires,s.judgeWarn,now,function() C.CheckJudge() end,'JudgeTimers')
    local name=SpellName(SPELL.judgement) or 'Judgement'
    if state=='missing' then Show('classCueJudgement',name,ColourList(s,'judge'),false)
    elseif state=='expiring' then Show('classCueJudgement',name..' Expiring',ColourList(s,'judge'),false)
    else Hide('classCueJudgement') end
end
-- Casts: a seal is remembered; a Judgement (and a Holy Strike with Sacred Arbiter on a judged
-- target) restarts the debuff's time (40 s; Justice 10 s).
local function JudgeCast(name)
    local now=Now()
    if not judgeNames[1] then RefreshJudgeNames() end
    local row=sealByName[name]
    if row then seal.row,seal.at=row,now;return false end
    if name==SpellName(SPELL.judgement) then
        judge.cast=now
        -- The seal you judged (cast within its 30 s) settles whether a debuff is left.
        if seal.row and seal.at and now-seal.at<=SEAL_DURATION then
            judgeLeaves=seal.row.judge~=false
            judge.dur=seal.row.judge or JUDGEMENT_DURATION
        end
        judge.expires=judgeLeaves==true and now+judge.dur or nil
        return true
    end
    if name==SpellName(SPELL.holyStrike) and Known(SPELL.sacredArbiter) and Number(judge.expires) and judge.expires>now and judge.expires<math.huge then
        judge.expires=now+judge.dur
        return true
    end
end
C.JudgeCast=JudgeCast
C.PaladinSeal=function() return seal end
local function ForgetJudge() judge.expires=nil;judge.cast=nil;judge.dur=JUDGEMENT_DURATION end
C.Judge=function() return judge,judgeLeaves end
C.SetJudgeLeaves=function(v) judgeLeaves=v end

C.RegisterFeature({name='judge',lanes={'classCueJudgement'},marks={target=true,auraTarget=true},
    Wanted=function(s,cls) return cls=='PALADIN' and s.judge end,
    Events=function(E,U)
        E('PLAYER_TARGET_CHANGED','PLAYER_REGEN_DISABLED','PLAYER_REGEN_ENABLED','SPELLS_CHANGED')
        U('UNIT_AURA','target');U('UNIT_SPELLCAST_SUCCEEDED','player')
    end,
    Sync=function(active)
        if not active then Hide('classCueJudgement');judge.token=judge.token+1;judge.timerAt=nil;ForgetJudge();seal.row,seal.at=nil,nil end
    end,
    Check=function() C.CheckJudge() end,
    OnCast=function(name)
        local s=K.Cfg()
        if K.CuesOn() and K.Cls()=='PALADIN' and s and s.judge and JudgeCast(name) then C.Mark('judge') end
    end,
    OnTarget=ForgetJudge,
    OnSpells=RefreshJudgeNames})
C.LANE_PREVIEWS.classCueJudgement={id=SPELL.judgement,name='Judgement',colour='judge'}

-------------------------------------------------------------------------------
-- Undead And Demon Glow (PAL-NEW-1, F8.PAL1, scopes/PAL-NEW-1-undead-demon-glow.md). Exorcism 879 and Holy
-- Wrath 2812 hit only Undead or Demon targets, Turn Undead 2878 only Undead (client tables 1.60.1.70291,
-- reference use); the game's usable state ignores the creature type, so the buttons look usable on every mob.
-- While your hostile living target reads Undead (6) or Demon (3), each ticked spell you know and can cast
-- glows on Ellesmere's action buttons through the class cue engine's reactive glow set (ClassCues.lua
-- f.Glow) and its look (the Glow Style row). Its own switch (classCues.undeadGlow), never the shared
-- reactive key (PAL1R-2). The type comes from UnitCreatureType, read once per target; a secret, failed or
-- identity-restricted read is unknown and stays dark (probe B7/B9, 70338: plain in and out of combat for
-- NPCs). The cooldown is not read: the button's own swipe shows it, as the reactive glows (D4, PAL1R-7).
-- Ellesmere's Bar Glows "Glow When Usable" (9.4.1 at 8badaf1e, UR-4) lights a usable spell on any target,
-- so it cannot say "this target"; this glow keeps that gap.
-------------------------------------------------------------------------------
local DEMON,UNDEAD=3,6
local UNDEAD_SPELLS={
    {key='undeadExorcism',id=879,label='Exorcism',types={[DEMON]=true,[UNDEAD]=true}},
    {key='undeadTurn',id=2878,label='Turn Undead',types={[UNDEAD]=true}},
    {key='undeadWrath',id=2812,label='Holy Wrath',types={[DEMON]=true,[UNDEAD]=true}},
}
C.PALADIN_UNDEAD=UNDEAD_SPELLS
-- Paladin keys in the shared classCues table, added here so other classes never carry or reset them.
do
    local D=C.SPEC.classCues.DEFAULTS
    D.undeadGlow=false
    for _,u in ipairs(UNDEAD_SPELLS) do D[u.key]=true end
end
C.STYLE_MASTERS.PALADIN={{key='undeadGlow',label='Undead And Demon Glow'}}
local creature={id=nil,read=false} -- the target's creature type (read once per target)
local undeadPreview={on=false,token=0}
-- 3 (Demon), 6 (Undead), another number, or nil (unknown: no hostile living target, secret or restricted).
local function TargetType()
    if creature.read then return creature.id end
    if not K.HostileTarget() then return nil end
    local S=C_Secrets
    if type(S)=='table' and K.Read(S.ShouldUnitIdentityBeSecret,'target')==true then return nil end
    local _,id=K.Read(_G.UnitCreatureType,'target')
    if not Number(id) then return nil end
    creature.id,creature.read=id,true
    return id
end
C.PaladinTargetType=TargetType
local function UndeadGlow(live,s)
    if undeadPreview.on then
        local n=SpellName(UNDEAD_SPELLS[1].id)
        if n then live[n]=true end
        return
    end
    if not (s and s.undeadGlow) or not K.HostileTarget() then return end
    local t=TargetType()
    if not t then return end
    local usable=C_Spell and C_Spell.IsSpellUsable
    for _,u in ipairs(UNDEAD_SPELLS) do
        if s[u.key] and u.types[t] then
            local n=SpellName(u.id)
            if n and Known(u.id) and K.Read(usable,n)==true then live[n]=true end
        end
    end
end
local function EndUndeadPreview()
    if not undeadPreview.on then return end
    undeadPreview.on=false;undeadPreview.token=undeadPreview.token+1
    C.CheckReactive()
end
C.RegisterFeature({name='undead',lanes={},marks={target=true,health=true},
    Wanted=function(s,cls) return cls=='PALADIN' and s.undeadGlow end,
    Events=function(E,U) E('PLAYER_TARGET_CHANGED','SPELL_UPDATE_USABLE','SPELLS_CHANGED');U('UNIT_HEALTH','target') end,
    Sync=function(active)
        creature.id,creature.read=nil,false
        if undeadPreview.on then undeadPreview.on=false;undeadPreview.token=undeadPreview.token+1 end
    end,
    -- A target death (UNIT_HEALTH) or a usable change re-checks the glow set. Once this target reads neither Undead
    -- nor Demon nothing of ours can light on it, so its health changes rebuild nothing until the target changes
    -- (RP-B10-03; OnTarget clears the read, and a target change re-checks through the engine's own reactive mark).
    Check=function()
        if creature.read and creature.id~=UNDEAD and creature.id~=DEMON and not undeadPreview.on then return end
        C.CheckReactive()
    end,
    Glow=UndeadGlow,
    OnTarget=function() creature.id,creature.read=nil,false end,
    State=function(t) t.undead={type=creature.id,read=creature.read,preview=undeadPreview.on} end})

-- Paladin > Class Kit > CLASS CUES: Undead And Demon Glow (paired with Judgement Cue; ClassCues.lua builds the row).
function NS.EllesmereUndeadGlowRow()
    local function S() return NS.EllesmereClassCueSettings() end
    local Set=C.Setter('classCues')
    local function Off() return not S().undeadGlow end
    local rows={}
    for _,u in ipairs(UNDEAD_SPELLS) do
        local name=SpellName(u.id) or u.label
        rows[#rows+1]={type='toggle',label=name,
            tooltip=name..(u.types[DEMON] and ' glows on Undead and Demon targets.' or ' glows on Undead targets.'),
            disabled=u.key=='undeadWrath' and function() return not Known(u.id) end or nil,
            disabledTooltip=u.key=='undeadWrath' and ('This option requires '..name..' to be learned.') or nil,
            get=function() return S()[u.key] end,set=function(v) Set(u.key,v==true) end}
    end
    local cfg={type='toggle',text='Undead And Demon Glow',
        tooltip='While your target is Undead or a Demon, Exorcism, Turn Undead (Undead only) and Holy Wrath glow on your action bars when you can cast them. The game shows them as usable on every target. Unknown creature types stay dark.',
        getValue=function() return S().undeadGlow end,setValue=function(v) Set('undeadGlow',v==true) end}
    cfg.cog={title='Undead And Demon Glow',disabled=Off,disabledTooltip='Undead And Demon Glow',rows=rows}
    cfg.preview={tip='Preview the glow on Exorcism',duration=3,disabled=Off,disabledTooltip='Undead And Demon Glow',
        show=function()
            undeadPreview.on=true;undeadPreview.token=undeadPreview.token+1
            local token=undeadPreview.token
            C.CheckReactive()
            K.After(3,function() if token==undeadPreview.token then EndUndeadPreview() end end)
        end,
        hide=EndUndeadPreview}
    return cfg
end

-- Warnings > CLASS CUES (paladin): Judgement Cue.
function NS.EllesmereJudgementCueRow()
    local name=SpellName(SPELL.judgement) or 'Judgement'
    local Set=C.Setter('classCues')
    return C.LaneCueRow('Judgement Cue','judge','classCueJudgement',
        'In combat: your '..name..' on your target is about to run out (Forever Judgements last 40 seconds; Holy Strike with Sacred Arbiter refreshes them), or has run out. Counts the Judgements that leave a debuff: Crusader, Light, Wisdom and Justice.',
        C.Swatch('classCues','judge','Judgement Color'),
        {C.Slider('Judgement Warn At (sec)','judgeWarn',1,'Warns when your Judgement on the target has this many seconds left.'),
         {type='toggle',label='Cue When Missing',tooltip='Also cues in combat when your target carries none of your Judgements, once one of yours has left a debuff (judging Righteousness or Command never asks).',
            get=function() return NS.EllesmereClassCueSettings().judgeMissing end,set=function(v) Set('judgeMissing',v) end}})
end
