if EUI_CLIENT_BLOCKED then return end
-- Shaman only (F8.SHA1, scopes/SHA-NEW-1-totems-left-behind.md; AGENTS.md P8: "class specific files should be
-- class specific"). Totems Left Behind: out of combat, one lane line while a buff totem of yours is still down but
-- its aura is no longer on you (Forever buff totems last 5 minutes and reach 30 yd): "STRENGTH OF EARTH BEHIND",
-- or "TOTEMS BEHIND" for two or more, after a 2 s debounce (no flicker at the edge of the reach). An optional
-- Re-Drop Warning names a buff totem you are in reach of with less than the set seconds left, and an optional
-- glow lights Totemic Recall while a totem is behind and Recall can be cast. Totem slots read secret in combat
-- (R3-11, SD-09), so the cue is quiet in combat and reads afresh after it (lead verification 2026-10-11: out of
-- combat only). A secret or failed read is unknown: quiet, never "behind". Its own settings key (totemsBehind),
-- glow owner (classTotemRecall) and Glow Style row (SHA1R-1, SHA1R-2), reset by Reset Class Cues; Grounding Totem is
-- left out until probe P-SHA1-2 (SHA1R-3). It plugs into the class cue engine (ClassCues.lua,
-- C.RegisterFeature) and registers nothing while off. Other classes load nothing.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
local C=NS and NS.ClassCues
if not EUI or not C or not C.RegisterFeature then return end
do
    local ok,_,class=pcall(UnitClass,'player')
    if ok and type(class)=='string' and class~='SHAMAN' then return end
end
local K=C.kit
local Number,Now,Known,SpellName=K.Number,K.Now,K.Known,K.SpellName
local NAME='Totems Left Behind'
local LANE='classCueTotems'
local TOKEN='totemsBehind'
local GLOW='classTotemRecall'
local DEBOUNCE=2
local RECALL=36936 -- Totemic Recall (level 20; refunds 25% of the totems' mana, SpellEffect 36936)
-- The buff totems and the party aura each keeps on you (client tables 1.60.1.70291 SpellName / SpellEffect,
-- reference use; scope s4): the summon spell's rank 1, its aura (first rank) and the aura's name as a fallback.
-- A slot's totem is matched by its spell or that spell's name (every rank shares it); the aura is read by
-- name, so one read covers every rank. Windfury Totem (32) is latent at the beta cap of 30. Attack and pulse
-- totems (Searing, Magma, Stoneclaw, Earthbind, Tremor, the cleansing totems, Sentry) keep no aura on you and
-- are never cued; Grounding Totem waits for P-SHA1-2; Grace of Air and Windwall wait for their aura check.
local TOTEMS={
    {summon=8071,aura=8072,name='Stoneskin'},
    {summon=8075,aura=8076,name='Strength of Earth'},
    {summon=5394,aura=5672,name='Healing Stream'},
    {summon=8181,aura=8182,name='Frost Resistance'},
    {summon=5675,aura=5677,name='Mana Spring'},
    {summon=8227,aura=8230,name='Flametongue Totem'},
    {summon=8184,aura=8185,name='Fire Resistance'},
    {summon=10595,aura=10596,name='Nature Resistance'},
    {summon=8512,aura=8515,name='Windfury Totem'},
}
C.SHAMAN_TOTEMS=TOTEMS
local DEFAULTS={enabled=false,recallGlow=false,redrop=0}
local REDROP_MAX,REDROP_STEP=120,5

local function Validate(t)
    for _,k in ipairs({'enabled','recallGlow'}) do
        local v=rawget(t,k)
        if v~=nil and (NS.IsSecret(v) or type(v)~='boolean') then t[k]=nil end
    end
    local r=rawget(t,'redrop')
    if r~=nil and (NS.IsSecret(r) or type(r)~='number' or r~=r or r<0 or r>REDROP_MAX or r%REDROP_STEP~=0) then t.redrop=nil end
end
-- Reading never creates the profile table (zero cost while off); create=true for a setter.
local function Settings(create)
    if not create then
        local db=_G.FHKEllesmereDB
        if type(db)~='table' or type(db.totemsBehind)~='table' then return DEFAULTS end
    end
    return NS.Settings('totemsBehind',DEFAULTS,Validate)
end
local shipped
do
    local c=NS.Colours and NS.Colours[TOKEN]
    shipped=type(c)=='table' and {c[1],c[2],c[3]} or {1,.82,0}
end
local function Token()
    local saved=type(_G.FHKEllesmereDB)=='table' and _G.FHKEllesmereDB.hunterColors
    local own=type(saved)=='table' and saved[TOKEN]
    if type(own)=='table' and Number(own[1]) and Number(own[2]) and Number(own[3]) then return own end
    return shipped
end

-- The totem rows by summon spell and by its name, and the aura names (refreshed on a spellbook change).
local bySpell,byName={},{}
local function RefreshNames()
    for k in pairs(byName) do byName[k]=nil end
    for _,row in ipairs(TOTEMS) do
        bySpell[row.summon]=row
        local n=SpellName(row.summon)
        if n then byName[n]=row end
        row.auraName=SpellName(row.aura) or row.name
        -- The lane texts, built here so a check allocates none.
        row.behindText=row.auraName:upper()..' BEHIND'
        row.expiringText=row.auraName:upper()..' EXPIRING'
    end
end
local function RowFor(spellID)
    local row=bySpell[spellID]
    if row then return row end
    local n=SpellName(spellID)
    return n and byName[n] or nil
end
-- One slot: 'behind' (your buff totem is down, its aura is not on you), 'near' (its aura is on you; with its
-- expiry when readable), 'none' (no buff totem there), or nil (unknown: a secret, failed or missing read).
local function ReadSlot(slot)
    local fn=_G.GetTotemInfo
    if type(fn)~='function' then return nil end
    local ok,have,_,start,duration,_,_,spellID=pcall(fn,slot)
    if not ok or NS.IsSecret(have) or NS.IsSecret(spellID) then return nil end
    if have~=true then return 'none' end
    if not Number(spellID) then return nil end
    local row=RowFor(spellID)
    if not row then return 'none' end
    local get=C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
    if type(get)~='function' then return nil end
    local okA,a=pcall(get,'player',row.auraName or row.name,'HELPFUL')
    if not okA or NS.IsSecret(a) then return nil end
    if a==nil then
        -- An empty read while the client restricts auras is unknown, unless the aura is flagged readable.
        if K.AuraHidden(row.aura) then return nil end
        return 'behind',row
    end
    local expires
    if Number(start) and Number(duration) and duration>0 and start>0 then expires=start+duration end
    return 'near',row,expires
end

-- State (never saved).
local active=false
local since,sinceRow={},{}            -- slot -> when it was first seen behind, and its totem
local debounce={token=0,at=nil}
local redrop={token=0,timerAt=nil}
local shown=nil                       -- the lane text on screen
local lit,glowNames=false,{}
local state={behind=0,first=nil,redrop=nil,unknown=0,combat=false,lit=false,text=nil}
local preview={on=false,token=0}
-- F8.RR-03 (readiness F1-B7b GAP RG-4): on Forever, Totemic Recall's own button sits on Blizzard's call totem bar
-- (MultiCastRecallSpellButton, FrameXML Blizzard_ActionBar/Shared/MultiCastActionBarFrame.xml:314, spell
-- TOTEM_MULTI_CAST_RECALL_SPELLS[1] = 36936; Ellesmere's Call Totem Bar reskins it). It is no action button, so the
-- shared glow path never sees it: the same glow (style, then Ellesmere's proc look) on the kit's glow host over it
-- (NS.EllesmereGlowHost, a mouse-transparent child made out of combat on the first glow). The button itself is
-- never changed: no hook, script, attribute, point, size or alpha.
local barLit=false
local function BarGlow(on)
    local btn=_G.MultiCastRecallSpellButton
    if type(btn)~='table' or type(btn.GetWidth)~='function' or not NS.EllesmereGlowHost then return end
    local G=EUI.Glows
    if not on then
        if not barLit then return end
        barLit=false
        if NS.ApplyEllesmereGlow then NS.ApplyEllesmereGlow(btn,Settings(),'glow',1,1,false) end
        if type(G)=='table' and type(G.StopAllGlows)=='function' then pcall(G.StopAllGlows,NS.EllesmereGlowHost(btn)) end
        return
    end
    if barLit or K.InCombat() then return end
    local okW,w=pcall(btn.GetWidth,btn)
    local okH,h=pcall(btn.GetHeight,btn)
    w=okW and Number(w) and w>0 and w or 30
    h=okH and Number(h) and h>0 and h or 30
    local drawn=NS.ApplyEllesmereGlow and NS.ApplyEllesmereGlow(btn,Settings(),'glow',w,h,true) or false
    if not drawn and type(G)=='table' and type(G.StartGlow)=='function' then
        drawn=(pcall(G.StartGlow,NS.EllesmereGlowHost(btn),6,w,1,.788,.137,nil,h)) -- Ellesmere's default proc look
    end
    barLit=drawn==true
end
local function Glow(on)
    on=on==true
    if on==lit then return end
    lit=on
    for k in pairs(glowNames) do glowNames[k]=nil end
    if on then
        local n=SpellName(RECALL)
        if n then glowNames[n]=true end
        NS.SetEllesmereButtonGlow(GLOW,glowNames)
    else NS.SetEllesmereButtonGlow(GLOW,nil) end
    BarGlow(on)
end
-- Shown on every check while it holds (the lane's away rule may have hidden it meanwhile).
local function Lane(text)
    if preview.on then return end
    if text then shown=text;K.Show(LANE,text,Token(),false)
    elseif shown then shown=nil;K.Hide(LANE) end
end
local Check
local function CheckLater() if Check then C.Mark('totems') end end
-- Quiet: the lane and the glow off, the debounce and the expiry timer dropped (combat, or the feature off).
-- Already quiet: returns at once (aura events keep coming in combat).
local function Quiet()
    if not shown and not lit and not debounce.at and not redrop.timerAt and next(since)==nil then return end
    for k in pairs(since) do since[k]=nil;sinceRow[k]=nil end
    debounce.token=debounce.token+1;debounce.at=nil
    K.BoundaryTimer(redrop,nil,0,Now(),CheckLater,'TotemTimers')
    state.behind,state.first,state.redrop,state.text=0,nil,nil,nil
    Lane(nil);Glow(false)
end
local function Debounce(at,now)
    if debounce.at and debounce.at<=at then return end
    debounce.token=debounce.token+1;debounce.at=at
    local token=debounce.token
    K.After(at-now+.05,function() if token==debounce.token then debounce.at=nil;CheckLater() end end)
end
Check=function()
    if not active then return end
    local s=Settings()
    state.combat=K.InCombat()
    if state.combat then Quiet();return end
    local now=Now()
    local n,first,unknown,wait=0,nil,0,nil
    local soon,soonRow
    for slot=1,4 do
        local what,row,expires=ReadSlot(slot)
        if what=='behind' then
            if sinceRow[slot]~=row then since[slot]=now;sinceRow[slot]=row end
            local at=since[slot]+DEBOUNCE
            if now>=at then n=n+1;first=first or row elseif not wait or at<wait then wait=at end
        elseif what==nil then
            unknown=unknown+1 -- keeps its debounce, never counts as behind
        else
            since[slot]=nil;sinceRow[slot]=nil
            if what=='near' and expires and (not soon or expires<soon) then soon,soonRow=expires,row end
        end
    end
    if wait then Debounce(wait,now) end
    local warn=s.redrop
    local re=nil
    if warn>0 and soon then
        if soon-now<=warn and soon>now then re=soonRow end
        K.BoundaryTimer(redrop,soon,warn,now,CheckLater,'TotemTimers')
    else K.BoundaryTimer(redrop,nil,warn,now,CheckLater,'TotemTimers') end
    state.behind,state.first,state.redrop,state.unknown=n,first and first.auraName or nil,re and re.auraName or nil,unknown
    local text
    if n>=2 then text='TOTEMS BEHIND'
    elseif n==1 then text=first.behindText
    elseif re then text=re.expiringText end
    state.text=text
    Lane(text)
    local name=SpellName(RECALL)
    Glow(s.recallGlow==true and n>0 and name~=nil and Known(RECALL) and K.Read(C_Spell and C_Spell.IsSpellUsable,name)==true)
    state.lit=lit
end

-- The glow on Ellesmere's action buttons through the shared button glow path (ActionButtons.lua): its own owner
-- and style (prefix 'glow' on totemsBehind; Match Action Bars by default, Ellesmere's proc look as the fallback).
NS.RegisterEllesmereButtonGlow(GLOW,{settings=function() return Settings() end,prefix='glow',fallback=true,priority=20})

C.RegisterFeature({name='totems',lanes={LANE},marks={auraPlayer=true},
    Wanted=function(_,cls) return cls=='SHAMAN' and Settings().enabled==true end,
    Events=function(E,U)
        E('PLAYER_TOTEM_UPDATE','PLAYER_REGEN_DISABLED','PLAYER_REGEN_ENABLED','SPELLS_CHANGED')
        U('UNIT_AURA','player')
    end,
    Sync=function(on)
        active=on==true
        if active then RefreshNames() else Quiet() end
        -- A changed glow style redraws what is lit.
        if lit then NS.SetEllesmereButtonGlow(GLOW,glowNames,true);BarGlow(false);BarGlow(true) end
    end,
    Check=function() Check() end,
    -- Only while on (F8.RR-05, readiness F1-B7b PERF RP-B7b-03): Sync(true) refreshes the names on turn-on.
    OnSpells=function() if active then RefreshNames() end end,
    State=function(t)
        t.totems=state
        state.active,state.job=active,debounce.at~=nil or redrop.timerAt~=nil
    end})
NS.TotemsLeftBehind={Check=function() return Check() end,State=function() state.active=active;return state end,Settings=Settings,Token=Token,ReadSlot=ReadSlot}

-- The eye (SHA1R-6): its own lane sample for 3 s, then the live state.
local function EndPreview()
    if not preview.on then return end
    preview.on=false;preview.token=preview.token+1
    K.Hide(LANE);shown=nil
    C.Mark('totems')
end
local function Preview()
    preview.on=true;preview.token=preview.token+1
    local token=preview.token
    local row=TOTEMS[2]
    K.Show(LANE,(SpellName(row.aura) or row.name):upper()..' BEHIND',Token(),false)
    K.After(3,function() if token==preview.token then EndPreview() end end)
end

-- Shaman > Class Kit > CLASS CUES: Totems Left Behind | Totemic Recall Glow; Totemic Recall Glow Style (ClassCues.lua
-- calls this after the Forever Proc Glow rows). Returns its reset and the two switch rows it keeps: the section's
-- one Reset Class Cues runs it (scope SHA-NEW-1 rows: "the new keys join it"; F8.RR-06, readiness F1-B7b UI RU-B7b-6).
function NS.EllesmereTotemsBehindRows(Row)
    local blank=EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then
        Row({type='label',text=NAME},{type='label',text='Totemic Recall Glow'})
        Row({type='label',text='Totemic Recall Glow Style'},blank)
        return
    end
    local function Off() return Settings().enabled~=true end
    local function NoRecall() return not Known(RECALL) end
    local function Put(k,v)
        Settings(true)[k]=v
        EndPreview()
        if NS.SyncEllesmereClassCues then NS.SyncEllesmereClassCues() end
    end
    local master={type='toggle',text=NAME,
        tooltip='Out of combat: when a buff totem of yours is still down but its effect no longer reaches you, the warning lane names it (for example STRENGTH OF EARTH BEHIND), so you can recall or drop it again before the next pull. Quiet in combat.',
        getValue=function() return Settings().enabled==true end,setValue=function(v) Put('enabled',v==true) end}
    local sw=NS.EllesmereColorSwatch and NS.EllesmereColorSwatch(TOKEN,NAME..' Color')
    if sw then
        local set=sw.setValue
        sw.getValue=function() local c=Token();return c[1],c[2],c[3],1 end
        sw.setValue=function(...) set(...);shown=nil;C.Mark('totems') end
        sw.disabled=Off;sw.disabledTooltip=NAME
        master.swatches={sw}
    end
    master.cog={title=NAME,disabled=Off,disabledTooltip=NAME,rows={
        {type='slider',label='Re-Drop Warning (sec)',min=0,max=REDROP_MAX,step=REDROP_STEP,
            tooltip='Also names a buff totem you are in reach of when it has this many seconds left, out of combat. 0 turns this off.',
            get=function() return Settings().redrop end,
            set=function(v)
                v=NS.SafeNumber(v)
                if v and v>=0 and v<=REDROP_MAX then Put('redrop',math.floor(v/REDROP_STEP+.5)*REDROP_STEP) end
            end}}}
    if NS.AttachEllesmereWarningOverrides then NS.AttachEllesmereWarningOverrides(master,LANE,function() return Settings().enabled==true end) end
    master.preview={tip='Preview the '..NAME..' cue',duration=3,disabled=Off,disabledTooltip=NAME,show=Preview,hide=EndPreview}
    local recall={type='toggle',text='Totemic Recall Glow',
        tooltip='While a totem is behind, your Totemic Recall buttons glow, so you can take the totems back with part of their mana.',
        disabled=function() return Off() or NoRecall() end,
        disabledTooltip=function() if Off() then return NAME end return 'This option requires Totemic Recall (learned at level 20).' end,
        getValue=function() return Settings().recallGlow==true end,setValue=function(v) Put('recallGlow',v==true) end}
    Row(master,recall)
    local function GlowOff() local s=Settings();return s.enabled~=true or s.recallGlow~=true end
    local style=NS.EllesmereGlowRow and NS.EllesmereGlowRow('Totemic Recall',function() return Settings(true) end,function() if NS.SyncEllesmereClassCues then NS.SyncEllesmereClassCues() end end,
        {prefix='glow',disabled=GlowOff,why='Totemic Recall Glow',
        tooltip='The glow on Totemic Recall. Match Action Bars follows the Ellesmere action bars proc glow.'})
    if style then style.text=style.text..' Style' end
    local function Reset()
        local s=Settings(true)
        for k in pairs(s) do if k~='enabled' and k~='recallGlow' then s[k]=nil end end
        local saved=type(_G.FHKEllesmereDB)=='table' and _G.FHKEllesmereDB.hunterColors
        if type(saved)=='table' then saved[TOKEN]=nil end
        if NS.SetEllesmereWarningOverride then NS.SetEllesmereWarningOverride(LANE,'lane','auto');NS.SetEllesmereWarningOverride(LANE,'sound','default') end
        if NS.InvalidateSettings then NS.InvalidateSettings('totemsBehind') end
        shown=nil
    end
    Row(style or blank,blank)
    return Reset,{NAME,'Totemic Recall Glow'}
end
