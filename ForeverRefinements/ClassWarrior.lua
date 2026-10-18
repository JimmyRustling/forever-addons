if EUI_CLIENT_BLOCKED then return end
-- Warrior only (F1.4, 2026-10-08; AGENTS.md P8: "class specific files should be class specific").
-- The Stance Mismatch Hint, moved out of ClassCues.lua as it was: the reactive window opened
-- (UNIT_COMBAT dodge / parry / block, or Execute usable: C360-03, target health is secret on Forever) but you
-- are in the wrong stance. It plugs into the class cue engine (ClassCues.lua, C.RegisterFeature):
-- same setting (classCues.stanceHint), lane (classCueStance) and row. Other classes load nothing.
local NS=_G.FHKEllesmereNS
local C=NS and NS.ClassCues
if not C or not C.RegisterFeature then return end
do
    local ok,_,class=pcall(UnitClass,'player')
    if ok and type(class)=='string' and class~='WARRIOR' then return end
end
local K=C.kit
local Read,Number,Now,Known,SpellName=K.Read,K.Number,K.Now,K.Known,K.SpellName
local Show,Hide,ColourList,After=K.Show,K.Hide,K.ColourList,K.After
local SPELL=C.SPELL
local STANCE={battle=2457,defensive=71,berserker=2458}
local function Spell(key) return STANCE[key] or SPELL[key] end

local FORM={battle=17,defensive=18,berserker=19}
-- The stance's form ID. GetShapeshiftFormID is in no Forever API doc or FrameXML file (F8,
-- CLASS_NEEDS_WARRIOR_PALADIN_ROGUE CN-08; F3 allow-list candidate, probe P-W1), so it may be
-- absent: then the stance comes from GetShapeshiftForm and GetShapeshiftFormInfo's spell ID (both
-- used by Forever's FrameXML: PaperDollFrameStats.lua, StanceBar.lua). Unreadable: nil (quiet).
local FORM_OF_SPELL={[STANCE.battle]=FORM.battle,[STANCE.defensive]=FORM.defensive,[STANCE.berserker]=FORM.berserker}
local function FormID()
    local fn=_G.GetShapeshiftFormID
    if type(fn)=='function' then return Read(fn) end
    local i=Read(_G.GetShapeshiftForm)
    if not Number(i) or i<1 then return nil end
    local _,_,_,spell=Read(_G.GetShapeshiftFormInfo,i)
    return Number(spell) and FORM_OF_SPELL[spell] or nil
end
C.WarriorFormID=FormID
local windows={overpower=0,revenge=0}
local defensiveAt,lastForm=nil,nil
-- Revenge advice only for a warrior who used Defensive Stance in the last 5 minutes (S41).
local function NoteForm()
    local form=FormID()
    if not Number(form) then return end
    if form==FORM.defensive or lastForm==FORM.defensive then defensiveAt=Now() end
    lastForm=form
end
C.NoteForm=NoteForm
local stanceToken=0
local STANCE_RULES={
    {key='overpower',stances={[FORM.battle]=true},want='battle',soloFromDefensive=true},
    {key='revenge',stances={[FORM.defensive]=true},want='defensive',recentDefensive=true},
    {key='execute',stances={[FORM.battle]=true,[FORM.berserker]=true},want='battle',soloFromDefensive=true},
}
-- C360-03 (360 review, 2026-10-14): target health is secret on Forever (B9), so the Execute window is the game's own
-- answer: Execute is usable (C_Spell.IsSpellUsable, SpellDocumentation; plain in combat, B9). Read() turns a secret
-- answer into nil, so nothing secret is compared; nil, false or an absent API keep the rule closed.
local function ExecuteUsable()
    local name=SpellName(SPELL.execute)
    return name~=nil and Read(C_Spell and C_Spell.IsSpellUsable,name)==true
end
function C.StanceHint(now)
    local s=K.Cfg()
    if not (K.CuesOn() and s and s.stanceHint and K.Cls()=='WARRIOR') or not K.HostileTarget() then return nil end
    now=now or Now()
    local form=FormID()
    if not Number(form) then return nil end
    if form==FORM.defensive then defensiveAt=now end
    for _,rule in ipairs(STANCE_RULES) do
        local open=rule.key=='execute' and ExecuteUsable() or rule.key~='execute' and windows[rule.key]>now
        -- Never tell a tank to leave Defensive Stance in a group or an instance (S40).
        if open and rule.soloFromDefensive and form==FORM.defensive and not K.Solo() then open=false end
        if open and rule.recentDefensive and not (defensiveAt and now-defensiveAt<=300) then open=false end
        if s[rule.key] and open and not rule.stances[form] and Known(Spell(rule.key)) then return rule.key,rule.want end
    end
end
function C.CheckStance()
    local key,want=C.StanceHint()
    if not key then Hide('classCueStance');return end
    local s=K.Cfg()
    Show('classCueStance',(SpellName(Spell(want)) or want)..' - '..(SpellName(Spell(key)) or key),ColourList(s,'stance'),s.aboveCharacter)
end
local function OpenWindow(key)
    windows[key]=Now()+5
    stanceToken=stanceToken+1
    local token=stanceToken
    After(5.05,function() if token==stanceToken and C.CheckStance then C.CheckStance() end end)
end

C.RegisterFeature({name='stance',lanes={'classCueStance'},marks={target=true,form=true,usable=true},
    Wanted=function(s,cls) return cls=='WARRIOR' and s.stanceHint end,
    Events=function(E,U) E('UPDATE_SHAPESHIFT_FORM','PLAYER_TARGET_CHANGED','SPELL_UPDATE_USABLE');U('UNIT_COMBAT','player','target') end,
    Sync=function(active)
        if not active then Hide('classCueStance');windows.overpower,windows.revenge=0,0 else NoteForm() end
    end,
    Check=function() C.CheckStance() end,
    OnCombat=function(unit,action,kind)
        local s=K.Cfg()
        if not (K.CuesOn() and s and s.stanceHint) or not K.Plain(action) or not K.Plain(kind) then return end
        -- UNIT_COMBAT names no attacker (review R1-9, probe): only while you auto-attack the target.
        if unit=='target' and action=='DODGE' then if Read(C_Spell and C_Spell.IsCurrentSpell,6603)==true then OpenWindow('overpower');C.Mark('stance') end
        elseif unit=='player' and (action=='DODGE' or action=='PARRY' or action=='BLOCK' or kind=='BLOCK') then OpenWindow('revenge');C.Mark('stance') end
    end,
    OnTarget=function() windows.overpower=0 end,
    OnForm=function() local s=K.Cfg();if K.CuesOn() and s and s.stanceHint then NoteForm() end end,
    State=function(t) t.windows=windows end})

-- Warnings > CLASS CUES > Stance Mismatch Hint (Toggle: the section's own toggle builder).
function NS.EllesmereStanceHintRow(Toggle)
    local hint=Toggle('Stance Mismatch Hint','stanceHint','After your target dodges (Overpower) or you dodge, parry or block (Revenge, only if you used Defensive Stance in the last 5 minutes), or while Execute can be used on your target: names the stance you need. Never asks you to leave Defensive Stance in a group or an instance.')
    hint.swatches={C.Swatch('classCues','stance','Stance Hint Color')}
    hint.tooltip=hint.tooltip..' Dodges come from the game\'s combat text events.'
    return hint
end

-- Charge Range Band (WAR-NEW-1, F8.WAR1; scopes/WAR-NEW-1-charge-range-band.md). Out of combat the Range Indicator
-- reads CHARGE while Charge (100, ranks 6178 and 11578: 8-25 yd) would land on the target, and TOO CLOSE inside its
-- 8 yd minimum; it plugs into RangeIntegration.lua's band registration (Core). Charge known (any rank),
-- C_Spell.IsSpellInRange and C_Spell.IsSpellUsable (SpellDocumentation) decide; a nil, secret or unusable answer
-- keeps the normal reading (D1: unusable = base state, until probe P-W2 settles stance usability). Too Close needs
-- the range check's "no" and a reading inside 10 yd that is not Melee: an exact distance under 8, or Ellesmere's
-- item ladder 5-10 bracket. In combat the band is quiet (Intercept is phase 2, D3). Default off (chargeBand).
if NS.RegisterEllesmereRangeBand then
    local CHARGE,MIN=100,8
    local DASH='\226\128\147'
    local chargeName
    local function Secret(v) return issecretvalue and issecretvalue(v) end
    local function Classify(sample,high,exact)
        if not NS.InCombat or NS.InCombat() or not Known(CHARGE) then return end
        local api=C_Spell
        if type(api)~='table' or type(api.IsSpellInRange)~='function' or type(api.IsSpellUsable)~='function' then return end
        chargeName=chargeName or SpellName(CHARGE)
        if not chargeName then return end
        local inRange=api.IsSpellInRange(chargeName,'target')
        if Secret(inRange) or type(inRange)~='boolean' then return end
        local usable=api.IsSpellUsable(chargeName)
        if Secret(usable) or usable~=true then return end
        if inRange then sample.band='charge'
        elseif sample.state~='melee' and (Number(exact) and exact<MIN or Number(high) and high<=10) then sample.band='tooclose' end
    end
    local TIP='Off hides the range indicator while your target is in this bracket. Only the range indicator shows it; plates and unit frames keep their range color.\n\nThe swatch is this bracket\'s color on the range indicator.'
    NS.RegisterEllesmereRangeBand({setting='chargeBand',Classify=Classify,
        master={text='Charge Band',note='Warrior: out of combat, from Charge',
            tooltip='Out of combat, the range indicator reads CHARGE while Charge would reach your target, and TOO CLOSE inside its 8 yard minimum. In combat, or when the game gives no answer, it keeps its normal reading.'},
        brackets={
            {key='tooclose',name='Too Close',token='rangeTooClose',label='TOO CLOSE',like='deadzone',fallback={1,.82,0},tooltip=TIP,
                preview={state='distance',title='Distance',bracket='5'..DASH..'10 yd',minimum=0,maximum=5,distance=5,band='tooclose'}},
            {key='charge',name='Charge',token='rangeCharge',label='CHARGE',like='shoot',fallback={.25,.84,.66},tooltip=TIP,
                preview={state='distance',title='Distance',bracket='15'..DASH..'20 yd',minimum=0,maximum=5,distance=15,band='charge'}}}})
    -- The dev kit and the tests: what the band reads now for the target (nil while off or quiet).
    function NS.ChargeBandState()
        local get=NS.GetEllesmereRangeSample or NS.GetEllesmereRange
        local sample=NS.EllesmereRangeBandOn and NS.EllesmereRangeBandOn() and get and get('target')
        return type(sample)=='table' and sample.band or nil
    end
end
