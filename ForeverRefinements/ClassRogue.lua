if EUI_CLIENT_BLOCKED then return end
-- Rogue only (F1.4, 2026-10-08; AGENTS.md P8: "class specific files should be class specific").
-- The finisher buff cues, moved out of ClassCues.lua as they were: Slice and Dice and Forever's
-- Venom (coverage audit G5), one engine. Aura reads can turn secret in combat: the last readable
-- answer is kept, and your own finisher cast counts as the buff up (F8 CN-01, below). They plug
-- into the class cue engine (ClassCues.lua, C.RegisterFeature): same
-- settings (classCues.snd*, classCues.venom*), lanes (classCueSnD, classCueVenom) and rows.
-- Other classes load nothing.
local NS=_G.FHKEllesmereNS
local C=NS and NS.ClassCues
if not C or not C.RegisterFeature then return end
do
    local ok,_,class=pcall(UnitClass,'player')
    if ok and type(class)=='string' and class~='ROGUE' then return end
end
local K=C.kit
local Plain,Number,Read,Now,Known,SpellName=K.Plain,K.Number,K.Read,K.Now,K.Known,K.SpellName
local Show,Hide,ColourList=K.Show,K.Hide,K.ColourList
-- Slice and Dice 5171; Forever (foreverdb.net, E1): Venom 1310703 (rogue finisher, +30% poison
-- damage, 9-21 s by combo points). Rank 1 IDs; names cover every rank.
local SPELL={snd=5171,venom=1310703}
C.ROGUE_SPELL=SPELL
-- Cast evidence (F8, CLASS_NEEDS_WARRIOR_PALADIN_ROGUE CN-01): in combat the buff reads come back
-- empty (R3-5), so your own finisher cast counts as the buff up for its known duration. Client
-- tables 1.60.1.70291 (reference use): Slice and Dice 5171 / 6774 and Venom 1310703 share duration
-- index 185: 6 s plus 3 s per combo point, at most 21 s. Improved Slice and Dice (14165, 3 ranks,
-- +15% Slice and Dice duration each; Venom is outside its spell mask) makes the end an upper bound
-- (x1.45): past it the buff is gone, but no "expiring" is guessed. A readable read wins.
local function Duration(cp) return math.min(21,6+3*cp) end
C.FinisherDuration=Duration
local IMPROVED_SND=14165

local snd={expires=nil,token=0,timerAt=nil,soft=false} -- expires: number, false (missing) or nil (unknown)
local venom={expires=nil,token=0,timerAt=nil,soft=false}
local lastCP=nil -- the combo points last seen above 0 (a finisher spends them before its cast event)
-- One row per finisher: its spell, lane key, settings keys, color key, fallback name and timer counter.
local FINISHERS={
    snd={state=snd,spell='snd',lane='classCueSnD',on='snd',warn='sndWarn',points='sndPoints',colour='snd',name='Slice and Dice',timers='SnDTimers'},
    venom={state=venom,spell='venom',lane='classCueVenom',on='venom',warn='venomWarn',points='venomPoints',colour='venom',name='Venom',timers='VenomTimers'},
}
C.FINISHERS=FINISHERS
local function ComboPoints()
    local cp=Read(_G.GetComboPoints,'player','target')
    if not Number(cp) then cp=Read(_G.UnitPower,'player',Enum and Enum.PowerType and Enum.PowerType.ComboPoints or 4) end
    return Number(cp) and cp or nil
end
local function ReadFinisher(f)
    local st=f.state
    local name=SpellName(SPELL[f.spell])
    local get=C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
    if not name or type(get)~='function' then return end
    local ok,a=pcall(get,'player',name,'HELPFUL|PLAYER')
    if not ok or not Plain(a) then return end
    -- R3-5: while the client restricts auras, nothing is unknown, not missing.
    if a==nil then if not K.AuraHidden(SPELL[f.spell]) then st.expires=false;st.soft=false end;return end
    if type(a)~='table' then return end
    local exp=a.expirationTime
    -- SC6C-5: 0 is an aura that never runs out; an unreadable (secret) or missing expiry is unknown, never
    -- 'never expires': the cast-based estimate (FinisherCast) stays.
    if not Number(exp) then return end
    st.expires=exp>0 and exp or math.huge
    st.soft=false
end
local function NoteCombo()
    local cp=ComboPoints()
    if cp and cp>0 then lastCP=cp end
end
-- Your own finisher cast: up for its duration by the combo points it spent (unknown without them).
local function FinisherCast(f)
    local st=f.state
    local cp=ComboPoints()
    if not cp or cp<1 then cp=lastCP end
    lastCP=nil
    if not cp then st.expires=nil;st.soft=false;return end
    local d=Duration(cp)
    st.soft=f.spell=='snd' and Known(IMPROVED_SND) or false
    if st.soft then d=d*1.45 end
    st.expires=Now()+d
end
C.FinisherCast=function(key) FinisherCast(FINISHERS[key]) end
local function FinisherState(key,now)
    local f,s=FINISHERS[key],K.Cfg()
    local st=f.state
    if not (K.CuesOn() and s and s[f.on] and K.Cls()=='ROGUE') or not Known(SPELL[f.spell]) then return nil end
    if not K.InCombat() or not K.HostileTarget() then return nil end
    local cp=ComboPoints()
    if not cp or cp<s[f.points] then return nil end
    -- A target about to die needs no finisher buff (S42; only when health is readable).
    local hp=K.TargetHealth()
    if hp and hp<.35 then return nil end
    now=now or Now()
    if st.expires==false then return 'missing' end
    if not Number(st.expires) then return nil end
    if st.expires<=now then return 'missing' end
    -- An upper-bound end (Improved Slice and Dice) only times "missing".
    if st.soft then return nil,st.expires end
    if st.expires-now<=s[f.warn] then return 'expiring',st.expires end
    return nil,st.expires
end
local function CheckFinisher(key)
    local f,s=FINISHERS[key],K.Cfg()
    local now=Now()
    NoteCombo()
    ReadFinisher(f)
    local state,expires=FinisherState(key,now)
    K.BoundaryTimer(f.state,expires,s[f.warn],now,f.check,f.timers)
    local name=SpellName(SPELL[f.spell]) or f.name
    if state=='missing' then Show(f.lane,name,ColourList(s,f.colour),false)
    elseif state=='expiring' then Show(f.lane,name..' Expiring',ColourList(s,f.colour),false)
    else Hide(f.lane) end
end
function C.SnDState(now) return FinisherState('snd',now) end
function C.VenomState(now) return FinisherState('venom',now) end
function C.CheckSnD() CheckFinisher('snd') end
function C.CheckVenom() CheckFinisher('venom') end
FINISHERS.snd.check=function() C.CheckSnD() end
FINISHERS.venom.check=function() C.CheckVenom() end

local MARKS={target=true,health=true,auraPlayer=true,combo=true}
local function Events(E,U)
    E('PLAYER_TARGET_CHANGED','PLAYER_REGEN_DISABLED','PLAYER_REGEN_ENABLED','SPELLS_CHANGED')
    U('UNIT_AURA','player');U('UNIT_POWER_FREQUENT','player');U('UNIT_SPELLCAST_SUCCEEDED','player');U('UNIT_HEALTH','target')
end
C.RegisterFeature({name='snd',lanes={'classCueSnD'},marks=MARKS,previewKey='classCueSnD',
    Wanted=function(s,cls) return cls=='ROGUE' and s.snd end,
    Events=Events,
    Sync=function(active,cuesOn)
        if not cuesOn then snd.token=snd.token+1;snd.timerAt=nil;snd.expires=nil;snd.soft=false;lastCP=nil end
        if not active then Hide('classCueSnD') end
    end,
    Check=function() C.CheckSnD() end,
    OnCast=function(name) if name==SpellName(SPELL.snd) then FinisherCast(FINISHERS.snd);C.Mark('snd') end end,
    Preview=function(s) if C.Class()=='ROGUE' then Show('classCueSnD',SpellName(SPELL.snd) or 'Slice and Dice',ColourList(s,'snd'),false) end end,
    State=function(t) t.snd=snd end})
C.RegisterFeature({name='venom',lanes={'classCueVenom'},marks=MARKS,
    Wanted=function(s,cls) return cls=='ROGUE' and s.venom end,
    Events=Events,
    Sync=function(active)
        if not active then Hide('classCueVenom');venom.token=venom.token+1;venom.timerAt=nil;venom.expires=nil;venom.soft=false end
    end,
    Check=function() C.CheckVenom() end,
    OnCast=function(name) if name==SpellName(SPELL.venom) then FinisherCast(FINISHERS.venom);C.Mark('venom') end end})
C.LANE_PREVIEWS.classCueVenom={id=SPELL.venom,name='Venom',colour='venom'}

-- Warnings > CLASS CUES (rogue): Slice And Dice Cue | Venom Cue. Toggle: the section's toggle builder.
function NS.EllesmereSnDCueRow(Toggle)
    local function S() return NS.EllesmereClassCueSettings() end
    local Set=C.Setter('classCues')
    local sndRow=Toggle('Slice And Dice Cue','snd','In combat with a target and enough combo points: Slice and Dice missing, or about to run out. Quiet on a target under 35% health.')
    sndRow.swatches={C.Swatch('classCues','snd','Slice And Dice Color')}
    sndRow.cog={title='Slice And Dice',disabled=function() return not S().snd end,disabledTooltip='Slice And Dice Cue',rows={
        {type='slider',label='Expiring At (sec)',min=1,max=10,step=1,get=function() return S().sndWarn end,set=function(v) Set('sndWarn',v) end},
        {type='slider',label='Minimum Combo Points',min=1,max=5,step=1,get=function() return S().sndPoints end,set=function(v) Set('sndPoints',v) end}}}
    if NS.AttachEllesmereWarningOverrides then NS.AttachEllesmereWarningOverrides(sndRow,'classCueSnD',function() return S().snd==true end) end
    return sndRow
end
function NS.EllesmereVenomCueRow()
    local venomName=SpellName(SPELL.venom) or 'Venom'
    return C.LaneCueRow('Venom Cue','venom','classCueVenom',
        'In combat with a target and enough combo points: '..venomName..' (Forever\'s poison finisher, +30% poison damage) missing, or about to run out. Only once you know '..venomName..'. Quiet on a target under 35% health.',
        C.Swatch('classCues','venom','Venom Color'),
        {C.Slider('Venom Expiring At (sec)','venomWarn',1,'Warns when '..venomName..' has this many seconds left.'),
         C.Slider('Venom Minimum Combo Points','venomPoints',1,'Asks for '..venomName..' only with at least this many combo points.')})
end
