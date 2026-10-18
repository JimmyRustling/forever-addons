if EUI_CLIENT_BLOCKED then return end
-- Class Buff Bar (build plan row A, 2026-10-06; CLASS_KITS engine E2), stripped by F4.CUT-1 (cut list K5,
-- audit-2026-10-17/F4_CUT_LIST.md, approved by the player 2026-10-17) to the buffs whose cue matters in a fight, beside
-- ToppedOff Forever (CHARTER s3 step 3: it owns the out-of-combat self and group buff reminders with click-to-cast) and
-- Ellesmere's Missing Buffs: paladin seals (NO SEAL in melee) and Righteous Fury; priest Inner Fire (charges); shaman
-- shields (charges); warrior Battle Shout; warlock Soul Link (cut list K19, merged here). Mages and druids have no bar.
-- Rank-aware by name: one aura read by name covers every rank, and the buttons cast by name, so the highest learned rank
-- is used. Secure buttons: attributes, size, anchors and show/hide change out of combat only (queued for
-- PLAYER_REGEN_ENABLED).
-- Forever data (wago.tools DB2 build 1.60.1.70205, E1): seals 30 s; Inner Fire 10 min with 20 charges;
-- Righteous Fury 30 min; Lightning / Water Shield 3 charges, Earth Shield 6 or 9; Battle Shout 180 s.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
local B={}
NS.ClassBuffs=B

-------------------------------------------------------------------------------
-- Data. Group: key, label (options), abr (Ellesmere AuraBuff Reminders' raid-buff key: the
-- Forever raid buffs it reminds the caster about in instances), noun (cue text; else the spell name), grace (seconds a
-- dropped buff stays quiet: a seal recast or swapped (on Forever Judgement does not consume it)), exclusive (one
-- active at a time), when (cue timing: always / rest = out of combat / combat / melee =
-- in combat while auto-attacking), long (the expiring cue applies), lowKey (low-charge
-- threshold setting), fury, needsPet (wanted only while a pet of a family in pets is out and alive; else quiet), cueTip.
-- Entry: ids (rank IDs, base first; the name comes from the first), name (fallback), any (another
-- caster's copy counts), cancel (right click cancels it), auraIds (SD-01R: every rank's aura id, so the client's own aura
-- slot can match the buff in combat; the aura id equals the cast id, DB2 70450; only seals, Inner Fire and the shields).
-- F4.CUT-1 (cut list K5, K21): the auras, blessings, Salvation, Fortitude, Divine Spirit, Shadowform, Fear Ward, racial,
-- armor, Arcane Intellect, Mark and Thorns groups are gone, and with them the group versions (alt), the blessing choice,
-- the resistance auras, the druid caster forms, superseded ranks, former names and the Missing Buffs stand-down (STRIP
-- S19, only those families used it).
-------------------------------------------------------------------------------
-- Not on Forever (coverage audit W9/W12): Earth Shield (a Season of Discovery leftover).
B.GROUPS={
    PALADIN={
        {key='seal',label='Seals',noun='SEAL',exclusive=true,when='melee',grace=1.6,castDuration=30,entries={
            {key='righteousness',ids={21084,20154},name='Seal of Righteousness',auraIds={21084,20154,20287,20288,20289,20290,20291,20292,20293}},
            {key='crusader',ids={21082,20162},name='Seal of the Crusader',auraIds={21082,20162,20305,20306,20307,20308}},
            {key='command',ids={20375},name='Seal of Command',auraIds={20375,20915,20918,20919,20920}},
            {key='fury',ids={1311649,20163},name='Seal of Fury',auraIds={1311649,1311656,20163,20419,20421,20422,20423}},
            {key='wisdom',ids={20166},name='Seal of Wisdom',auraIds={20166,20356,20357}},
            {key='light',ids={20165},name='Seal of Light',auraIds={20165,20347,20348,20349}},
            {key='justice',ids={20164},name='Seal of Justice',auraIds={20164}}}},
        {key='fury',label='Righteous Fury',when='always',fury=true,entries={
            {key='fury',ids={25780},name='Righteous Fury',cancel=true}}},
    },
    PRIEST={
        {key='innerFire',label='Inner Fire',when='always',long=true,lowKey='lowInnerFire',entries={
            {key='innerFire',ids={588},name='Inner Fire',auraIds={588,7128,602,1006,10951,10952}}}},
    },
    WARLOCK={
        -- Soul Link (WLK-NEW-2, F8.WLK2): Demonology tier 5 on Forever (19028; its aura 25228 "Soul Link"
        -- is applied through the demon, so another caster's filter is used: only your own link can be on
        -- you). Wanted only while an Imp (23), Voidwalker (16), Succubus (17), Incubus (302) or Felhunter
        -- (15) is out (CreatureFamily, client tables 1.60.1.70291); a summon drops it. Probe P-WLK-1 owed.
        {key='link',label='Soul Link',when='rest',needsPet=true,pets={23,16,17,302,15},
            cueTip='Warns in the lane when Soul Link is missing while your Imp, Voidwalker, Succubus, Incubus or Felhunter is out.',entries={
            {key='link',ids={19028},name='Soul Link',any=true}}},
    },
    SHAMAN={
        {key='shield',label='Shields',noun='SHIELD',exclusive=true,when='rest',long=true,lowKey='lowShield',entries={
            {key='lightning',ids={324},name='Lightning Shield',auraIds={324,325,905,945,8134,10431,10432}},
            {key='water',ids={408510},name='Water Shield',auraIds={408510}}}},
    },
    WARRIOR={
        -- castDuration (F8 WPR CN-04): every Battle Shout rank lasts 180 s (client tables 1.60.1.70291,
        -- duration index 25), so a recast in combat counts as up (cast evidence, below).
        {key='shout',label='Battle Shout',when='combat',abr='bshout',castDuration=180,entries={
            {key='shout',ids={6673},name='Battle Shout',any=true}}},
    },
}
for _,list in pairs(B.GROUPS) do for _,g in ipairs(list) do
    g.cueKey,g.showKey,g.cueToggle='classBuffs_'..g.key,'show_'..g.key,'cue_'..g.key
    if g.pets then local set={};for _,id in ipairs(g.pets) do set[id]=true end;g.petSet=set end
    for _,e in ipairs(g.entries) do
        if e.auraIds then
            local set={};for _,id in ipairs(e.auraIds) do set[id]=true end
            e.auraSet,e.charged=set,g.lowKey~=nil
        end
    end
end end

-------------------------------------------------------------------------------
-- Settings.
-------------------------------------------------------------------------------
local DEFAULTS={enabled=false,size=30,spacing=4,orientation='horizontal',visibility='always',timers=true,charges=true,
    dim=true,pulse=true,cues=false,expiry=120,sound='none',
    fury='ignore',lowInnerFire=5,lowShield=0,quietResting=true,sealCritical=false,leaveRaidBuffs=true}
local CHOICES={orientation={horizontal=true,vertical=true},visibility={always=true,combat=true,mouseover=true,missing=true},
    sound={none=true,raid=true,alarm=true,ready=true,tick=true},
    fury={ignore=true,wanted=true,unwanted=true}}
-- F4.CUT-1 (cut list K5, K21): the keys of the groups and rows the strip removed, dropped from a saved table (recorded in
-- the CHANGELOG; idempotent, so no version flag).
local RETIRED={'blessing','allBlessings','resistAuras','formsHide'}
for _,k in ipairs({'aura','blessing','salvation','fortitude','spirit','shadowform','fearWard','racial','armor','intellect','mark','thorns'}) do
    RETIRED[#RETIRED+1]='show_'..k;RETIRED[#RETIRED+1]='cue_'..k
end
B.RETIRED=RETIRED
local LIMITS={size={20,48},spacing={0,12},expiry={0,600},lowInnerFire={0,19},lowShield={0,8}}
-- The switches and the position Reset Class Buff Bar keeps (with every show_ and cue_ key; F4.R360-RESETS).
local KEEP_ON_RESET={enabled=true,position=true,timers=true,charges=true,cues=true,leaveRaidBuffs=true,quietResting=true,
    sealCritical=true,fury=true}
-- Defaults (P4; WLK2R-2 / PRI1R-1, F8 2026-10-11): the groups below are the ones that shipped ON
-- under the bar's master, and they keep it. Every group added later (Soul Link, ...)
-- starts OFF for every player, buttons and cue. Optional groups that already started off stay off:
-- Battle Shout cue (rage), Righteous Fury button (its cue is the Wanted / Unwanted choice). The shield
-- Low cue is 0 (off) by default: many levellers skip Lightning Shield (S34).
local SHOW_ON={seal=true,innerFire=true,shield=true,shout=true}
local CUE_ON={seal=true,innerFire=true,shield=true}
for _,list in pairs(B.GROUPS) do for _,g in ipairs(list) do
    DEFAULTS['show_'..g.key]=SHOW_ON[g.key]==true
    if not g.fury then DEFAULTS['cue_'..g.key]=CUE_ON[g.key]==true end
end end
B.DEFAULTS=DEFAULTS
-- F8.BUG2: every class on a profile shares the classBuffs table. KeyOwner(k): the classes whose CLASS BUFFS rows show
-- key k, or nil for a key every class with a bar shows; the class row Reset (Profiles.lua) clears only its own.
local CLASS_KEYS={fury='PALADIN',sealCritical='PALADIN',lowInnerFire='PRIEST',lowShield='SHAMAN'}
local owners
function B.KeyOwner(k)
    if not owners then
        owners={}
        local function Add(key,class) local o=owners[key] or {};owners[key]=o;o[class]=true end
        for key,class in pairs(CLASS_KEYS) do Add(key,class) end
        for class,list in pairs(B.GROUPS) do for _,g in ipairs(list) do
            Add(g.showKey,class);Add(g.cueToggle,class)
            if g.abr then Add('leaveRaidBuffs',class) end
        end end
    end
    return owners[k]
end
local POINTS={CENTER=true,TOP=true,BOTTOM=true,LEFT=true,RIGHT=true,TOPLEFT=true,TOPRIGHT=true,BOTTOMLEFT=true,BOTTOMRIGHT=true}
local function Plain(v) return not (issecretvalue and issecretvalue(v)) end
local function Number(v) return Plain(v) and type(v)=='number' and v==v and v>-math.huge and v<math.huge end
local function Text(v) return Plain(v) and type(v)=='string' and v~='' end
local function Table(v) return Plain(v) and type(v)=='table' end
local function Read(fn,...)
    if type(fn)~='function' then return end
    local ok,a,b,c,d=pcall(fn,...)
    if ok and Plain(a) then return a,Plain(b) and b or nil,Plain(c) and c or nil,Plain(d) and d or nil end
end
local function Yes(v) return Plain(v) and v==true end
local function OutsideCombat() local v=Read(_G.InCombatLockdown);return Plain(v) and v==false end
local function Now() local n=Read(_G.GetTime);return Number(n) and n or 0 end
local function Valid(k,v)
    local d=DEFAULTS[k]
    if type(d)=='boolean' then return Plain(v) and type(v)=='boolean' end
    if LIMITS[k] then return Number(v) and v>=LIMITS[k][1] and v<=LIMITS[k][2] end
    if CHOICES[k] then return Text(v) and CHOICES[k][v]==true end
    return false
end
-- PAL-NEW-2: a saved Salvation preference moves to the Salvation group, before the accessor below would reset it
-- silently. F4.RF-MIG: a profile migration on the runner (Bootstrap.lua 2b), which runs it on every store before any
-- read. RT-B13-03: its record keeps what it replaced (the runner's stamp, store._migrations['classBuffs.salvation'], is
-- this restore point: blessing = 'salvation' and the old Salvation Buttons and Salvation Cue), so the X branch of the
-- scope can give the choice back. It sits outside classBuffs because the Class Buff Bar and class row Resets clear
-- every key in that table but the switches; no Reset clears a stamp. F4.CUT-1 retired Salvation: the RETIRED keys are
-- dropped at the next read below, so the record is all that stays (shipped ids are permanent, SET-04).
NS.RegisterMigration{id='classBuffs.salvation',scope='profile',run=function(data)
    local s=data.classBuffs
    if not Table(s) or s.blessing~='salvation' then return end
    local before={blessing='salvation',show_salvation=s.show_salvation,cue_salvation=s.cue_salvation}
    s.blessing,s.show_salvation=nil,true
    local cue=s.cue_blessing
    if not Valid('cue_blessing',cue) then cue=DEFAULTS.cue_blessing end
    s.cue_salvation=cue
    return before
end}
function NS.EllesmereClassBuffSettings()
    if not Table(FHKEllesmereDB) then FHKEllesmereDB={} end
    local s=FHKEllesmereDB.classBuffs
    if not Table(s) then s={};FHKEllesmereDB.classBuffs=s end
    for _,k in ipairs(RETIRED) do s[k]=nil end
    for k,v in pairs(DEFAULTS) do if not Valid(k,s[k]) then s[k]=v end end
    if s.colors~=nil and not Table(s.colors) then s.colors=nil end
    if s.position~=nil and not Table(s.position) then s.position=nil end
    -- Missing Buff Glow (patch 2 B6, agent M): None until a style is picked; set once, so a chosen
    -- Match Action Bars (stateGlowMatch=nil) sticks.
    if s.stateGlowType==nil then s.stateGlowMatch=false;s.stateGlowType=0 end
    return s
end

-------------------------------------------------------------------------------
-- Spells: names, icons, learned state (refreshed on SPELLS_CHANGED, out of the paint path).
-------------------------------------------------------------------------------
local function Class() local _,c=Read(_G.UnitClass,'player');return Text(c) and c or nil end
B.Class=Class
-- Any rank (F4.SC-09): the kit's NS.SpellKnown.
local function Known(id) return NS.SpellKnown(id) end
local function SpellName(id)
    local n=Read(C_Spell and C_Spell.GetSpellName,id)
    return Text(n) and n or nil
end
local info,auras,lastActive={},{},{}
B.info,B.auras=info,auras
function B.RefreshKnown(class)
    class=class or Class()
    local list=class and B.GROUPS[class]
    if not list then return end
    for _,g in ipairs(list) do
        for _,e in ipairs(g.entries) do
            local i=info[e] or {};info[e]=i
            i.name=SpellName(e.ids[1]) or e.name
            local spell=Read(C_Spell and C_Spell.GetSpellInfo,i.name)
            local id=Table(spell) and Number(spell.spellID) and spell.spellID or nil
            local learned=Known(id)
            for _,rank in ipairs(e.ids) do if learned then break end;learned=Known(rank) end
            -- A passive spell has nothing to cast (Omen of Clarity is passive on some builds).
            if learned and Yes(Read(C_Spell and C_Spell.IsSpellPassive,id or e.ids[1])) then learned=false end
            i.known=learned
            local icon=Table(spell) and spell.iconID or nil
            if not (Number(icon) or Text(icon)) then icon=Read(C_Spell and C_Spell.GetSpellTexture,id or e.ids[1]) end
            i.icon=(Number(icon) or Text(icon)) and icon or nil
        end
    end
end

-------------------------------------------------------------------------------
-- Aura reads. A restricted or failed read is "unknown", never "missing"; in combat the last
-- known state is kept. With C_Secrets.ShouldAurasBeSecret() nothing is read at all.
-------------------------------------------------------------------------------
local combatFlag,melee=nil,false
local function InCombat()
    if combatFlag~=nil then return combatFlag end
    return Yes(Read(_G.InCombatLockdown))
end
local function AurasSecret()
    local fn=C_Secrets and C_Secrets.ShouldAurasBeSecret
    if type(fn)~='function' then return false end
    local ok,v=pcall(fn)
    if not ok or not Plain(v) then return true end
    return v==true
end
-- SD-01R (scope scopes/SD-01R-class-buffs-live-in-combat.md): in combat the client's own aura slot (NS.NativeAuras, a
-- Blizzard container on the entry's button) draws the time and the charges, while every Lua aura read is empty. The
-- probes that settle what the live client does are switches here, each nil (unknown), true (the probe confirmed it) or
-- false (the probe refuted it); the lead flips them from the probe answers:
--   ids      P-SD01R-2: the live aura's spellId equals an id in the entry's auraIds. nil: an entry's slot is trusted after
--            one out-of-combat read whose aura spellId is in its list (until then the slot stays disabled, nothing of
--            ours is blanked and nothing is greyed); true: trusted from the start; false: no slot at all.
--   count    P-SD01R-1: AuraData.applications carries the charges (Inner Fire is an aura of type 674 since 70450). nil: the
--            charges show in combat after one out-of-combat read showed applications above 1 (until then time and
--            presence only); true: shown from the start; false: the count never shows from the slot.
--   alpha    P-SD01R-4: SetAlpha(0) on a bound font string holds. false: a row the player turned off hides that entry's
--            slot instead, until the next reload (the button's own text then shows as before).
--   rebind   P-SD01R-3: a formatter's SetBreakpoints applies only after the count is bound again. true: bind again.
B.PROBES={ids=nil,count=nil,alpha=nil,rebind=nil}
local slots,byKey,trust={},{},{} -- entry -> slot record; owner key -> record; entry -> {ids=,count=} confirmed live
local ConfirmSlot -- (e): queue one apply for the entry's slot, defined with the slots below
local function Find(name,filter)
    local fn=C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
    if type(fn)~='function' or not name then return false end
    local ok,a=pcall(fn,'player',name,filter)
    if not ok or not Plain(a) then return false end
    if a==nil then return true,nil end
    if type(a)~='table' then return false end
    return true,a
end
function B.ReadAura(e)
    local i=info[e]
    if not i then return end
    local st=auras[e] or {};auras[e]=st
    local filter=e.any and 'HELPFUL' or 'HELPFUL|PLAYER'
    local ok,a=Find(i.name,filter)
    if not ok then
        if not (InCombat() and st.state) then st.state,st.expires,st.charges='unknown',nil,nil end
        return
    end
    if not a then st.state,st.expires,st.charges='missing',nil,nil;return end
    st.state='active'
    -- SD-01R: a plain read (out of combat) that shows the slot's ids and count field are the live ones.
    if e.auraSet then
        local t=trust[e]
        if not t then t={};trust[e]=t end
        local sid,ap=a.spellId,a.applications
        local changed=false
        if not t.ids and Number(sid) and e.auraSet[sid] then t.ids=true;changed=true end
        if e.charged and not t.count and Number(ap) and ap>1 then t.count=true;changed=true end
        if changed then ConfirmSlot(e) end
    end
    local x=a.expirationTime
    st.expires=Number(x) and x>0 and x or nil
    local c=a.applications
    if not (Number(c) and c>0) then c=a.charges end
    st.charges=Number(c) and c>0 and c or nil
end
local groups -- the player's class groups while enabled
local cfg
-- A group whose Buttons row and cue are both off costs nothing (PRI1R-3): no aura read, no timer edge.
local function Wanted(g,s)
    s=s or cfg
    if not s then return false end
    if s[g.showKey]==true then return true end
    if s.cues~=true then return false end
    if g.fury then return s.fury~='ignore' end
    return s[g.cueToggle]==true
end
B.Wanted=Wanted
function B.RefreshAuras()
    if not groups or AurasSecret() then return end
    for _,g in ipairs(groups) do if Wanted(g) then
        local active
        for _,e in ipairs(g.entries) do
            if info[e] and info[e].known then
                B.ReadAura(e)
                if auras[e].state=='active' and not active then active=e end
            end
        end
        if active then lastActive[g.key]=active end
    end end
end
-- A buff cannot outlast its expiration: past it, a kept (unreadable) state reads missing.
local function Effective(e,now)
    local st=auras[e]
    if not st or not st.state then return 'unknown' end
    if st.state=='active' and st.expires and st.expires<=now then return 'missing' end
    return st.state
end
B.Effective=Effective

-------------------------------------------------------------------------------
-- Rules (pure on info/auras/settings): what a group needs and which button it points at.
-------------------------------------------------------------------------------
-- F8 (CLASS_NEEDS_SHAMAN_DRUID SD-02): while the client restricts auras (combat, R3-5) the
-- charges of Lightning / Water Shield and Inner Fire cannot be read, and hits take them: the
-- count shows '?' and no Low cue is guessed until a readable read (set in B.Update).
local chargesUnknown=false
local hasLow=false
function B.Evaluate(g,now,s)
    s=s or cfg
    if g.fury then
        local e=g.entries[1]
        if not (info[e] and info[e].known) then return end
        local st=Effective(e,now)
        if s.fury=='wanted' and st=='missing' then return 'missing',e end
        if s.fury=='unwanted' and st=='active' then return 'unwanted',e end
        return nil,e
    end
    local active,first,unknown
    for _,e in ipairs(g.entries) do
        local i=info[e]
        if i and i.known then
            if not first then first=e end
            local st=Effective(e,now)
            if st=='active' then active=active or e elseif st=='unknown' then unknown=true end
        end
    end
    if not first and not active then return end
    if not active then
        if unknown then return end
        local last=lastActive[g.key]
        if not (last and info[last] and info[last].known) then last=first end
        return 'missing',last
    end
    local st=auras[active]
    if g.long and s.expiry>0 and st.expires and st.expires-now<=s.expiry then return 'expiring',active,st.expires-now end
    -- SD-02: while auras are restricted the kept count is stale (hits take charges): no low guess.
    if g.lowKey and not chargesUnknown and s[g.lowKey]>0 and st.charges and st.charges<=s[g.lowKey] then return 'low',active,st.charges end
    return nil,active
end
-- Which buttons the bar shows, in order (pure; testable).
function B.Buttons(class,s)
    s=s or NS.EllesmereClassBuffSettings()
    local out={}
    for _,g in ipairs(B.GROUPS[class] or {}) do if s[g.showKey] then
        for _,e in ipairs(g.entries) do
            local i=info[e]
            if i and i.known then out[#out+1]={group=g,entry=e} end
        end
    end end
    return out
end
-- Dead, ghost, taxi, vehicle or mounted: the shared away policy for missing self-buffs (S2).
local function Blocked() return Read(NS.EllesmereAway,'buff')~=nil end
-- Quiet While Resting (S32): a city or inn, never inside an instance.
local function Resting()
    return cfg.quietResting and Yes(Read(_G.IsResting)) and not Yes(Read(_G.IsInInstance)) or false
end
-- Leave Raid Buffs To Ellesmere (suite review SQ-7, coexistence rule 2). Ellesmere's AuraBuff
-- Reminders (9.3.9) reminds the caster about Fortitude, Arcane Intellect, Mark of the Wild and
-- Battle Shout in instances (EABR.CollectForeverRaidBuffs). Read-only, from its Lite db
-- (EllesmereUI.Lite._dbRegistry, folder EllesmereUIAuraBuffReminders, db.profile):
-- display.remindersEnabled, raidBuffs.enabled[key] and raidBuffs.whereToShow, bucketed like
-- EABR.CurrentWhereBucket. Any read that fails means "not covered", so our cue stays.
-- G360-01 (360 review, 2026-10-14): Ellesmere's Forever raid buffs test absence only (its expiry thresholds are
-- retail-only; EllesmereUIAuraBuffReminders.lua at 8badaf1e), so only our "missing" cue stands down there. The
-- expiring and low cues stay.
local ABR='EllesmereUIAuraBuffReminders'
local INSTANCE={party=true,raid=true,scenario=true,arena=true,pvp=true}
local function AbrBucket(kind,d)
    if kind=='party' then
        if d==23 or d==8 then return 'dungeon_mythic' end
        if d==1 or d==2 or d==205 then return 'dungeon_nonmythic' end
        if d==24 then return 'timewalking' end
    elseif kind=='raid' then
        if d==16 or d==233 then return 'raid_mythic' end
        if d==15 or d==6 then return 'raid_heroic' end
        if d==14 or d==3 or d==4 or d==5 or d==17 or d==7 or d==9 or d==148 then return 'raid_normal_lfr' end
        if d==33 then return 'timewalking' end
    elseif kind=='scenario' and d==208 then return 'delve' end
end
local function AbrCovers(key,combat)
    local lite=EUI.Lite
    local reg=Table(lite) and NS.EUIField(lite,'_dbRegistry')
    if not Table(reg) then return false end
    if type(EUI.IsModuleAddonLoaded)=='function' and not Yes(Read(EUI.IsModuleAddonLoaded,ABR)) then return false end
    local p
    for _,db in ipairs(reg) do if Table(db) and db.folder==ABR then p=db.profile end end
    if not Table(p) then return false end
    if Table(p.display) and p.display.remindersEnabled==false then return false end
    local rb=p.raidBuffs
    if not (Table(rb) and Table(rb.enabled) and rb.enabled[key]==true) then return false end
    local _,kind,d=Read(_G.GetInstanceInfo)
    if not (Text(kind) and INSTANCE[kind]) then return false end
    local w=rb.whereToShow
    if w~=nil and not Table(w) then return false end
    if w then
        if w.in_combat==false and combat then return false end
        local bucket=AbrBucket(kind,Number(d) and d or 0)
        if bucket and w[bucket]==false then return false end
    end
    return true
end
function B.EllesmereCovers(key,combat)
    local ok,covered=pcall(AbrCovers,key,combat)
    return ok and covered==true
end
-- needsPet groups (Soul Link, WLK-NEW-2): a pet of the group's families is out and alive. Read on a
-- sync, UNIT_PET, a world entry or spell change and combat end, and cached, so the paint, the
-- attention check and the cue agree (WLK2R-4). Unreadable (a secret or missing family): no
-- qualifying pet, so the group stays quiet, never "missing".
local petOK={}
local function PetQualifies(g)
    if not Yes(Read(_G.UnitExists,'pet')) or Yes(Read(_G.UnitIsDead,'pet')) then return false end
    local _,family=Read(_G.UnitCreatureFamily,'pet')
    return Number(family) and g.petSet and g.petSet[family]==true or false
end
function B.RefreshPet()
    for g in pairs(petOK) do petOK[g]=nil end
    if not groups then return end
    for _,g in ipairs(groups) do if g.needsPet and Wanted(g) then petOK[g]=PetQualifies(g) end end
end
local function PetOut(g) return not g.needsPet or petOK[g]==true end
B.PetOut=PetOut
-- Cue timing per group.
function B.CueAllowed(g,combat,autoAttack,pet)
    if g.needsPet and pet~=true then return false end
    if g.when=='rest' then return not combat end
    if g.when=='combat' then return combat end
    if g.when=='melee' then return combat and autoAttack end
    return true
end

-------------------------------------------------------------------------------
-- Frames.
-------------------------------------------------------------------------------
local holder
local buttons,list={},{}
local driver=CreateFrame('Frame')
local enabled,pending,epoch,queued,dirtyKnown=false,false,0,false,false
local petWatch=false -- UNIT_PET registered: a needsPet group's row is on (WLK-NEW-2)
local ticker,edgeAt,previewUntil
local needOf,targetOf,shownCues={},{},{}
local myClass
local function Font(fs,size)
    local path=Read(EUI.GetFontPath,'extras')
    fs:SetFont(Text(path) and path or 'Fonts\\FRIZQT__.TTF',size,'OUTLINE')
end
local function Color(key)
    local c=cfg and Table(cfg.colors) and cfg.colors[key]
    if Table(c) and Number(c[1]) and c[1]>=0 and c[1]<=1 and Number(c[2]) and c[2]>=0 and c[2]<=1 and Number(c[3]) and c[3]>=0 and c[3]<=1 then
        return c[1],c[2],c[3]
    end
    local C=NS.Colours or {}
    c=key=='active' and (C.happy or {.30,.85,.30}) or key=='missing' and (C.caution or {1,.82,0})
        or key=='expiring' and (C.worry or {1,.5,.25}) or (C.neutral or {.62,.66,.70})
    return c[1],c[2],c[3]
end
B.Color=Color
local function SetBorder(border,r,g,b,a) if border and type(border.SetColor)=='function' then border:SetColor(r,g,b,a) end end
local function Position()
    if not holder or not OutsideCombat() then pending=true;return end
    local p=NS.EllesmereClassBuffSettings().position
    local valid=Table(p) and Text(p.point) and POINTS[p.point] and Text(p.relPoint) and POINTS[p.relPoint] and Number(p.x) and Number(p.y)
    holder:ClearAllPoints()
    holder:SetPoint(valid and p.point or 'CENTER',UIParent,valid and p.relPoint or 'CENTER',valid and p.x or 0,valid and p.y or -240)
end
local function Hover(frame)
    frame:HookScript('OnEnter',function() if cfg and cfg.visibility=='mouseover' and holder then holder:SetAlpha(1) end end)
    frame:HookScript('OnLeave',function()
        if cfg and cfg.visibility=='mouseover' and holder and not holder:IsMouseOver() then holder:SetAlpha(0) end
    end)
end
local function Build()
    if holder then return end
    holder=CreateFrame('Frame','FHKEllesmereClassBuffs',UIParent,'SecureHandlerStateTemplate')
    holder:SetSize(30,30);holder:SetFrameStrata('MEDIUM');holder:EnableMouse(true);Hover(holder)
    if EUI.MakeUnlockElement and EUI.RegisterUnlockElements then
        EUI:RegisterUnlockElements({EUI.MakeUnlockElement({key='FHKEllesmereClassBuffs',label='Class Buffs',group='Unit Frames',order=622,noResize=true,
            getFrame=function() return holder end,getSize=function() return holder:GetWidth(),holder:GetHeight() end,
            isHidden=function() return not enabled end,
            savePos=function(_,point,relPoint,x,y)
                if Text(point) and POINTS[point] and Text(relPoint) and POINTS[relPoint] and Number(x) and Number(y) then
                    NS.EllesmereClassBuffSettings().position={point=point,relPoint=relPoint,x=x,y=y};Position()
                end
            end,
            loadPos=function() return NS.EllesmereClassBuffSettings().position end,
            clearPos=function() NS.EllesmereClassBuffSettings().position=nil;Position() end,applyPos=Position
        })},'ForeverRefinements')
    end
end
local function Button(i)
    if buttons[i] then return buttons[i] end
    local b=CreateFrame('Button','FHKEllesmereClassBuffButton'..i,holder,'SecureActionButtonTemplate')
    b:RegisterForClicks('AnyUp');b:SetAttribute('useOnKeyDown',false) -- act on the release (F1R-13, see AspectBar.lua)
    b.icon=b:CreateTexture(nil,'ARTWORK');b.icon:SetAllPoints(b);b.icon:SetTexCoord(.08,.92,.08,.92)
    b.border=Read(EUI.MakeBorder,b,0,0,0,1)
    b.edge=CreateFrame('Frame',nil,b);b.edge:SetPoint('TOPLEFT',b,'TOPLEFT',-2,2);b.edge:SetPoint('BOTTOMRIGHT',b,'BOTTOMRIGHT',2,-2)
    b.edge:EnableMouse(false);b.edgeBorder=Read(EUI.MakeBorder,b.edge,1,1,1,1);b.edge:SetAlpha(0)
    local g=b.edge:CreateAnimationGroup();local a=g:CreateAnimation('Alpha')
    a:SetFromAlpha(1);a:SetToAlpha(.35);a:SetDuration(.45);a:SetSmoothing('IN_OUT');g:SetToFinalAlpha(false);b.pulse=g
    b.timer=b:CreateFontString(nil,'OVERLAY');Font(b.timer,10);b.timer:SetPoint('BOTTOM',b,'BOTTOM',0,2)
    b.count=b:CreateFontString(nil,'OVERLAY');Font(b.count,10);b.count:SetPoint('TOPRIGHT',b,'TOPRIGHT',-1,-2)
    b.timerText,b.countText='',''
    -- The glow host is made here, out of combat, so a glow in combat only shows or hides it.
    if NS.EllesmereGlowHost then NS.EllesmereGlowHost(b) end
    b:HookScript('OnEnter',function(self)
        local i=self.entry and info[self.entry]
        if i and GameTooltip then
            GameTooltip:SetOwner(self,'ANCHOR_RIGHT')
            GameTooltip:SetText(i.name..(self.entry.cancel and '\nLeft: cast. Right: cancel.' or '\nClick: cast on yourself (highest rank).'),1,1,1,1,true)
            GameTooltip:Show()
        end
    end)
    b:HookScript('OnLeave',function() if GameTooltip then GameTooltip:Hide() end end)
    Hover(b)
    buttons[i]=b
    return b
end
local function Attributes(b,e)
    local name=info[e].name
    b:SetAttribute('type','macro');b:SetAttribute('macrotext','/cast [@player] '..name)
    if e.cancel then b:SetAttribute('type2','macro');b:SetAttribute('macrotext2','/cancelaura '..name)
    else b:SetAttribute('type2',nil);b:SetAttribute('macrotext2',nil) end
end
local function VisibilityDriver()
    return cfg.visibility=='combat' and '[combat] show; hide' or 'show'
end
-------------------------------------------------------------------------------
-- SD-01R: the live aura slots (the time and charges in combat). One NS.NativeAuras container per shown entry that has
-- auraIds, parented to the entry's button; the client binds the aura to our icon, count and time regions in its own
-- secure code, so nothing here ever reads an aura or a bound region. Everything that touches the bound regions after
-- the build is one function per entry (ApplySlot) queued through NS.NativeAuras.WhenUnrestricted, so a second change
-- under the same key replaces the first and nothing is lost (SRF-1).
-------------------------------------------------------------------------------
local function IdsOK(e)
    local p=B.PROBES.ids
    if p~=nil then return p==true end
    local t=trust[e];return t~=nil and t.ids==true
end
local function CountOK(e)
    local p=B.PROBES.count
    if p~=nil then return p==true end
    local t=trust[e];return t~=nil and t.count==true
end
-- The slot draws this entry's buff now: built, its ids trusted and not hidden by the P-SD01R-4 fallback.
local function SlotLive(e)
    local s=slots[e]
    return s~=nil and s.active==true and s.h~=nil and s.h.ready==true and not s.hidden and IdsOK(e)
end
B.SlotLive=SlotLive
-- Our own count is blank while the slot draws it (one owner per value).
local function SlotCount(e) return SlotLive(e) and e.charged==true and CountOK(e) and cfg.charges==true end
local function Hex(c) return string.format('%02x',math.floor(math.max(0,math.min(1,c))*255+.5)) end
-- Counts at or below the Low value in the warning colour, higher ones plain (the font string's own colour).
function B.CountBreakpoints(g,s)
    s=s or cfg
    local low=g.lowKey and s[g.lowKey] or 0
    if Number(low) and low>0 then
        local r,gg,b=Color('expiring')
        return {{threshold=0,format='|cff'..Hex(r)..Hex(gg)..Hex(b)..'%d|r'},{threshold=low+1,format='%d'}}
    end
    return {{threshold=0,format='%d'}}
end
local function Call(obj,method,...)
    if obj==nil then return false end
    local f=obj[method]
    if type(f)~='function' then return false end
    return (pcall(f,obj,...))
end
local function SecondsFormatter()
    local su,en=C_StringUtil,Enum
    local make=type(su)=='table' and su.CreateSecondsFormatter
    local f=type(make)=='function' and Read(make) or nil
    if f==nil then return nil end
    if type(en)=='table' then
        if type(en.SecondsFormatterAbbreviation)=='table' then Call(f,'SetDefaultAbbreviation',en.SecondsFormatterAbbreviation.OneLetter) end
        if type(en.SecondsFormatterRounding)=='table' then Call(f,'SetRounding',en.SecondsFormatterRounding.RoundUp) end
    end
    Call(f,'SetDesiredUnitCount',1)
    return f
end
local TEXT_FLAGS={default='OUTLINE',outline='OUTLINE',thick='THICKOUTLINE',none='',shadow=''}
-- Write-only styling of a bound font string (a bound region reads back nothing).
local function SlotText(fs,sb,point,x,y,st)
    local path=Read(EUI.GetFontPath,'extras')
    fs:SetFont(Text(path) and path or 'Fonts\\FRIZQT__.TTF',st and Number(st.size) and st.size or 10,st and TEXT_FLAGS[st.outline] or 'OUTLINE')
    fs:ClearAllPoints();fs:SetPoint(point,sb,point,x+(st and Number(st.x) and st.x or 0),y+(st and Number(st.y) and st.y or 0))
    local r,g,b=1,1,1
    if st and st.color=='custom' and Table(st.rgb) then r,g,b=st.rgb[1],st.rgb[2],st.rgb[3]
    elseif st and st.color=='class' then
        local colors=rawget(_G,'RAID_CLASS_COLORS')
        local cc=Table(colors) and colors[myClass]
        if Table(cc) and Number(cc.r) then r,g,b=cc.r,cc.g,cc.b end
    end
    if fs.SetTextColor then fs:SetTextColor(r,g,b,1) end
end
-- Runs inside initializeFrame (NS.NativeAuras rule 3, one stable function for every owner key): our own icon, count and
-- time regions on the slot button, fonts set before the bindings, the formatters as our own objects. The helper anchored
-- the slot SetAllPoints(container) first and turns its mouse off after this.
local function SlotBuild(sb,h)
    local s=byKey[h.key]
    if not s then return end
    s.sb=sb
    s.icon=sb:CreateTexture(nil,'ARTWORK');s.icon:SetAllPoints(sb);s.icon:SetTexCoord(.08,.92,.08,.92)
    sb:SetIcon(s.icon)
    s.timer=sb:CreateFontString(nil,'OVERLAY');Font(s.timer,10);s.timer:SetPoint('BOTTOM',sb,'BOTTOM',0,2)
    local tf=SecondsFormatter()
    sb:SetDurationText(s.timer,tf and {textFormatter=tf} or nil)
    if s.e.charged then
        s.count=sb:CreateFontString(nil,'OVERLAY');Font(s.count,10);s.count:SetPoint('TOPRIGHT',sb,'TOPRIGHT',-1,-2)
        local su=C_StringUtil
        local make=type(su)=='table' and su.CreateNumericRuleFormatter
        s.fmt=type(make)=='function' and Read(make) or nil
        if s.fmt then Call(s.fmt,'SetBreakpoints',B.CountBreakpoints(s.g)) end
        sb:SetApplicationCount(s.count,s.fmt and {formatter=s.fmt} or nil)
    end
end
-- Every setting that reaches the bound regions, applied together (the helper runs it only while unrestricted).
local function ApplySlot(s)
    local h,e=s.h,s.e
    if not (cfg and s.active and h and h.ready and s.timer) then return end
    local p=B.PROBES
    local timersOn=cfg.timers==true
    local countOn=s.count~=nil and cfg.charges==true and CountOK(e)
    if p.alpha==false then
        -- P-SD01R-4 refuted: a row turned off hides this entry's slot until the next reload; the button's own text shows.
        if not timersOn or (s.count and not countOn) then s.hidden=true end
        h:SetEnabled(IdsOK(e) and not s.hidden)
    else
        h:SetEnabled(IdsOK(e))
        s.timer:SetAlpha(timersOn and 1 or 0)
        if s.count then s.count:SetAlpha(countOn and 1 or 0) end
    end
    local z=NS.EllesmereIconStyle and NS.EllesmereIconStyle(cfg).zoom
    if Number(z) then s.icon:SetTexCoord(z,1-z,z,1-z) end
    SlotText(s.timer,s.sb,'BOTTOM',0,2,NS.EllesmereTextStyle and NS.EllesmereTextStyle(cfg,'timer',10))
    if s.count then
        SlotText(s.count,s.sb,'TOPRIGHT',-1,-2,NS.EllesmereTextStyle and NS.EllesmereTextStyle(cfg,'count',10))
        if s.fmt then
            Call(s.fmt,'SetBreakpoints',B.CountBreakpoints(s.g))
            if p.rebind==true then Call(s.sb,'SetApplicationCount',s.count,{formatter=s.fmt}) end
        end
    end
end
function ConfirmSlot(e)
    local s=slots[e]
    if s and s.active and NS.NativeAuras then NS.NativeAuras.WhenUnrestricted(s.key,s.apply) end
end
-- Out of combat only (Layout): one slot per shown entry with auraIds while Buff Timers or Buff Charges is on; every other
-- one is released, so a bar that is off, or has both rows off, holds no live container.
function B.SyncSlots()
    local want=false
    if cfg and cfg.enabled==true and (cfg.timers or cfg.charges) and B.PROBES.ids~=false then
        for _,it in ipairs(list) do if it.entry.auraIds then want=true;break end end
    end
    local A=NS.NativeAuras
    local go=want and A~=nil and A.Available()
    local keep={}
    if go then
        for i,it in ipairs(list) do
            local e,g,btn=it.entry,it.group,buttons[i]
            if e.auraIds and btn then
                local s=slots[e]
                if not s then
                    s={e=e,g=g,key='classBuffs:'..myClass..':'..g.key..':'..e.key}
                    s.apply=function() ApplySlot(s) end
                    slots[e],byKey[s.key]=s,s
                end
                s.btn=btn
                local h=A.Acquire(s.key,{unit='player',filter='HELPFUL|PLAYER',spellIDs=e.auraIds,parent=btn,size={cfg.size,cfg.size},build=SlotBuild})
                s.h,s.active=h,h~=nil
                if h then keep[e]=true;A.WhenUnrestricted(s.key,s.apply) end
            end
        end
    end
    for e,s in pairs(slots) do
        if s.active and not keep[e] then s.active=false;if s.h then s.h:Release() end end
    end
end
function B.Layout()
    if not holder or not cfg or not OutsideCombat() then pending=true;return end
    pending=false
    list=B.Buttons(myClass,cfg)
    local size,gap,horizontal=cfg.size,cfg.spacing,cfg.orientation=='horizontal'
    for i,it in ipairs(list) do
        local b=Button(i);b.entry,b.group=it.entry,it.group;Attributes(b,it.entry)
        b:SetSize(size,size);b.icon:SetTexture(info[it.entry].icon)
        b:ClearAllPoints()
        b:SetPoint('TOPLEFT',holder,'TOPLEFT',horizontal and (i-1)*(size+gap) or 0,horizontal and 0 or -(i-1)*(size+gap))
        b:Show()
    end
    for i=#list+1,#buttons do buttons[i].entry,buttons[i].group=nil,nil;buttons[i]:Hide() end
    local long=math.max(1,#list)*size+math.max(0,#list-1)*gap
    holder:SetSize(horizontal and long or size,horizontal and size or long)
    if cfg.visibility=='missing' then
        -- Only When Missing: shown and hidden out of combat by the rules (B.Update).
        if type(UnregisterStateDriver)=='function' then UnregisterStateDriver(holder,'visibility') end
    elseif type(RegisterStateDriver)=='function' then RegisterStateDriver(holder,'visibility',#list>0 and VisibilityDriver() or 'hide')
    elseif #list>0 then holder:Show() else holder:Hide() end
    holder:SetAlpha(cfg.visibility=='mouseover' and 0 or 1)
    if NS.ApplyEllesmereIconStyle then local st=NS.EllesmereIconStyle(cfg);for _,b in ipairs(buttons) do NS.ApplyEllesmereIconStyle(b,st) end end
    if NS.ApplyEllesmereTextStyle then local ts,cs=NS.EllesmereTextStyle(cfg,'timer',10),NS.EllesmereTextStyle(cfg,'count',10)
        for _,b in ipairs(buttons) do NS.ApplyEllesmereTextStyle(b.timer,ts);NS.ApplyEllesmereTextStyle(b.count,cs) end
    end
    -- Pushed / Highlight Type (Ellesmere's action bar choices; default Match Action Bars).
    if NS.ApplyEllesmereButtonFeel then for _,b in ipairs(buttons) do NS.ApplyEllesmereButtonFeel(b,cfg) end end
    for _,b in ipairs(buttons) do b.glowSig=nil end
    B.SyncSlots()
    Position()
end
local function Edge(b,on,r,g,bl)
    local reduced=NS.EllesmereReduceMotion and NS.EllesmereReduceMotion() or not cfg.pulse
    if on then SetBorder(b.edgeBorder,r,g,bl,1) end
    local sig=on and (reduced and 'still' or 'pulse') or 'off'
    if b.edgeSig==sig then return end
    b.edgeSig=sig;b.pulse:Stop()
    b.edge:SetAlpha(on and 1 or 0)
    -- L360-04 (360 review, 2026-10-14): one pulse, then the edge holds, as the Aspect bar's action edge does
    -- (DESIGN_DECISIONS: motion carries state; only danger loops).
    if on and not reduced then b.pulse:SetLooping('NONE');b.pulse:Play() end
end
local function Clock(t)
    if t>=5400 then return string.format('%dh',math.floor(t/3600+.5)) end
    if t>=60 then return string.format('%dm',math.ceil(t/60)) end
    return string.format('%d',math.max(0,math.ceil(t)))
end
B.Clock=Clock
local function SetText(fs,field,b,value)
    if b[field]~=value then b[field]=value;fs:SetText(value) end
end
-- Returns whether a seconds countdown is visible (the ticker runs only then) and, for minute
-- countdowns, when the next minute label changes (one timer, no ticker).
local function Paint(now)
    local tick,textEdge=false,nil
    for _,b in ipairs(buttons) do
        local e,g=b.entry,b.group
        if e and b:IsShown() then
            local st=Effective(e,now)
            local a=auras[e]
            local need,target=needOf[g],targetOf[g]
            local pointed=target==e
            -- SD-01R: with a live slot the client draws the buff's time and charges in combat; our border and edge go neutral
            -- there (they never claim "active" over a grey icon), and our own icon greys when the pointed buff drops.
            local live=SlotLive(e)
            local fight=live and InCombat()
            local r,gg,bl,alpha=0,0,0,1
            if st=='active' then
                if pointed and (need=='expiring' or need=='low') then r,gg,bl=Color('expiring')
                elseif pointed and need=='unwanted' then r,gg,bl=Color('missing')
                else r,gg,bl=Color('active') end
            elseif st=='unknown' then r,gg,bl=Color('unknown');alpha=.8
            elseif pointed and need=='missing' then r,gg,bl=Color('missing')
            elseif g.exclusive and cfg.dim then alpha=.55 end
            if not PetOut(g) then alpha=math.min(alpha,.4) end
            if fight then r,gg,bl=Color('unknown') end
            SetBorder(b.border,r,gg,bl,1);b:SetAlpha(alpha)
            local grey=fight and pointed and cfg.dim==true
            if b.greyed~=grey then
                b.greyed=grey
                if type(b.icon.SetDesaturated)=='function' then b.icon:SetDesaturated(grey) end
            end
            local loud=pointed and (need=='missing' or need=='unwanted') and not fight
            if loud then local cr,cg,cb=Color('missing');Edge(b,true,cr,cg,cb) else Edge(b,false) end
            -- Missing Buff Glow: the button the bar points at while its buff is missing, expiring or low.
            local glow=pointed and (need=='missing' or need=='unwanted' or need=='expiring' or need=='low') or false
            local sig=glow and 'on' or 'off'
            if NS.ApplyEllesmereGlow and b.glowSig~=sig then b.glowSig=sig;NS.ApplyEllesmereGlow(b,cfg,'stateGlow',cfg.size,cfg.size,glow,'icon') end
            local timer=''
            if cfg.timers and not live then
                if st=='active' and a and a.expires then
                    local left=a.expires-now;timer=Clock(left)
                    if left<61 then tick=true else
                        local edge=now+left-60*(math.ceil(left/60)-1)
                        if not textEdge or edge<textEdge then textEdge=edge end
                    end
                elseif st=='unknown' then timer='' end -- unknown is quiet (player 2026-10-11)
            end
            SetText(b.timer,'timerText',b,timer)
            local count=''
            if cfg.charges and st=='active' and a and a.charges and not SlotCount(e) then count=(chargesUnknown and g.lowKey) and '' or tostring(a.charges) end -- unknown is quiet (player 2026-10-11)
            SetText(b.count,'countText',b,count)
        end
    end
    return tick,textEdge
end
local cueColour={}
-- The module sound rides on the lane (S1): None falls back to the lane's own sound, and only the
-- first new cue of a refresh carries it. Returns whether this cue was new.
local function ShowCue(key,text,colourKey,critical,sound)
    local r,g,b=Color(colourKey)
    local c=cueColour[key] or {};cueColour[key]=c;c[1],c[2],c[3]=r,g,b
    local new=not shownCues[key]
    if NS.ShowEllesmereWarning then NS.ShowEllesmereWarning(key,text,c,false,critical,new and sound or nil) end
    shownCues[key]=text
    return new
end
local function HideCue(key)
    if shownCues[key] then shownCues[key]=nil;if NS.HideEllesmereWarning then NS.HideEllesmereWarning(key) end end
end
local function HideCues() for key in pairs(shownCues) do HideCue(key) end end
local function Upper(e) local i=info[e];return string.upper(i and i.name or e.name) end
function B.CueText(g,need,e,s)
    s=s or cfg
    if need=='missing' then
        if g.noun then return 'NO '..g.noun end
        return 'NO '..Upper(e)
    elseif need=='expiring' then return Upper(e)..' EXPIRING'
    elseif need=='low' then return Upper(e)..' LOW'
    elseif need=='unwanted' then return Upper(e)..' ON' end
end
local function Ticker(on)
    if on and not ticker and C_Timer and type(C_Timer.NewTicker)=='function' then
        ticker=C_Timer.NewTicker(.5,function() if enabled then B.Update() else B.StopTicker() end end)
    elseif not on and ticker then ticker:Cancel();ticker=nil end
end
function B.StopTicker() Ticker(false) end
-- With no seconds countdown, one timer wakes the bar at the next edge: a minute label, an
-- expiring threshold or an expiration.
local graceUntil,wasActive={},{}
local function Schedule(now,textEdge)
    local nextEdge=textEdge
    for _,stop in pairs(graceUntil) do if stop>now and (not nextEdge or stop<nextEdge) then nextEdge=stop end end
    for _,g in ipairs(groups) do if Wanted(g) then for _,e in ipairs(g.entries) do
        local a=auras[e]
        if a and a.state=='active' and a.expires and info[e] and info[e].known then
            local edges=g.long and cfg.expiry>0 and a.expires-cfg.expiry or nil
            if edges and edges>now and (not nextEdge or edges<nextEdge) then nextEdge=edges end
            if a.expires>now and (not nextEdge or a.expires<nextEdge) then nextEdge=a.expires end
        end
    end end end
    if ticker or not nextEdge or not (C_Timer and type(C_Timer.After)=='function') then edgeAt=nil;return end
    if edgeAt==nextEdge then return end
    edgeAt=nextEdge;local token=epoch
    C_Timer.After(nextEdge-now+.05,function() if token==epoch and edgeAt==nextEdge and enabled then edgeAt=nil;B.Update() end end)
end
function B.Update(now)
    if not enabled or not groups then return end
    now=now or Now()
    local combat,blocked,resting=InCombat(),Blocked(),Resting()
    chargesUnknown=hasLow and AurasSecret() or false
    local attention=false
    local sound=cfg.sound~='none' and cfg.sound or nil
    for _,g in ipairs(groups) do
        local need,e=B.Evaluate(g,now,cfg)
        local pet=PetOut(g)
        if not pet then need=nil end -- needsPet with no qualifying pet out: quiet (WLK-NEW-2)
        needOf[g],targetOf[g]=need,e
        -- Grace: a buff that just dropped (read, or past its kept expiration) stays quiet a moment.
        local up=need~='missing' and e~=nil and Effective(e,now)=='active'
        if g.grace and wasActive[g.key] and not up then graceUntil[g.key]=now+g.grace end
        wasActive[g.key]=up
        local stop=graceUntil[g.key]
        if stop and now>=stop then graceUntil[g.key],stop=nil,nil end
        local allowed=need and not blocked and not stop and not (resting and (g.when=='rest' or g.when=='always'))
            and B.CueAllowed(g,combat,melee,pet)
        if need and not blocked and cfg[g.showKey] and (g.when=='rest' or g.when=='always') then attention=true end
        local cueOn=cfg.cues and (g.fury and cfg.fury~='ignore' or cfg[g.cueToggle])
        if allowed and cueOn and need=='missing' and g.abr and cfg.leaveRaidBuffs and B.EllesmereCovers(g.abr,combat) then allowed=false end
        if allowed and cueOn then
            local critical=g.key=='seal' and cfg.sealCritical and need=='missing'
            if ShowCue(g.cueKey,B.CueText(g,need,e,cfg),(need=='expiring' or need=='low') and 'expiring' or 'missing',critical,sound) then sound=nil end
        else HideCue(g.cueKey) end
    end
    local previewing=previewUntil and now<previewUntil
    if holder and cfg.visibility=='missing' then
        if OutsideCombat() then
            if (attention or previewing) and #list>0 then holder:Show() else holder:Hide() end
        else pending=true end
    end
    local tick,textEdge=false,nil
    if holder then tick,textEdge=Paint(now) end
    Ticker(tick)
    Schedule(now,textEdge)
end

-------------------------------------------------------------------------------
-- Events: coalesced (one refresh per frame), registered only while the bar is on.
-------------------------------------------------------------------------------
local function Flush()
    if not queued then return end
    queued=false
    if not enabled then return end
    if dirtyKnown then dirtyKnown=false;B.RefreshKnown(myClass);B.RefreshPet();B.Layout() end
    B.RefreshAuras();B.Update()
end
local function Queue(known)
    if known then dirtyKnown=true end
    if queued then return end
    queued=true
    if C_Timer and type(C_Timer.After)=='function' then C_Timer.After(0,Flush) else Flush() end
end
B.Queue=Queue
-- Judgement's name (every rank shares it). On Forever Judgement does not consume the seal (coverage
-- audit W8); the short grace after it stays as a harmless guard for an aura update in flight.
local judgement
-- Cast evidence (review R1-4): with aura reads restricted in combat, a seal the player casts
-- would never show. A successful cast of a known seal counts as that seal up for its 30 s
-- (and the others gone) until a readable aura event says otherwise. Every group with a
-- castDuration works this way (seals; Battle Shout 180 s, F8 WPR CN-04).
function B.CastEvidence(name)
    if not groups then return false end
    for _,g in ipairs(groups) do if g.castDuration then
        local hit
        for _,e in ipairs(g.entries) do local i=info[e];if i and i.known and i.name==name then hit=e end end
        if hit then
            if not AurasSecret() and Find(name,'HELPFUL|PLAYER') then return false end
            local now=Now()
            for _,e in ipairs(g.entries) do
                local st=auras[e] or {};auras[e]=st
                if e==hit then st.state,st.expires,st.charges='active',now+g.castDuration,nil
                elseif st.state=='active' then st.state,st.expires,st.charges='missing',nil,nil end
            end
            lastActive[g.key]=hit
            return true
        end
    end end
    return false
end
function B.OnEvent(_,event,unit,_,spellID)
    if event=='PLAYER_REGEN_DISABLED' then combatFlag=true
    elseif event=='PLAYER_REGEN_ENABLED' then combatFlag=false
    elseif event=='PLAYER_ENTERING_WORLD' then combatFlag=nil end
    if not enabled then
        if event=='PLAYER_REGEN_ENABLED' and pending then NS.SyncEllesmereClassBuffs() end
        return
    end
    if event=='UNIT_AURA' then if unit=='player' then Queue(false) end;return end
    -- A summon, dismiss or demon death (needsPet groups, WLK-NEW-2): one pet read, then a refresh.
    if event=='UNIT_PET' then if unit=='player' then B.RefreshPet();Queue(false) end;return end
    if event=='SPELLS_CHANGED' or event=='LEARNED_SPELL_IN_SKILL_LINE' or event=='PLAYER_ENTERING_WORLD' then Queue(true);return end
    if event=='PLAYER_REGEN_ENABLED' then
        melee=false
        if pending then B.Layout() end
        if petWatch then B.RefreshPet() end
        Queue(false);return
    end
    if event=='UNIT_SPELLCAST_SUCCEEDED' then
        if unit~='player' or not Number(spellID) then return end
        local name=SpellName(spellID)
        if not name then return end
        if name==judgement then graceUntil.seal=Now()+1.6
        elseif not B.CastEvidence(name) then return end
    end
    if event=='PLAYER_ENTER_COMBAT' then melee=true elseif event=='PLAYER_LEAVE_COMBAT' then melee=false end
    B.Update()
end
driver:SetScript('OnEvent',B.OnEvent)
local EVENTS={'PLAYER_ENTERING_WORLD','PLAYER_REGEN_ENABLED','PLAYER_REGEN_DISABLED','SPELLS_CHANGED','LEARNED_SPELL_IN_SKILL_LINE',
    'PLAYER_DEAD','PLAYER_ALIVE','PLAYER_UNGHOST','PLAYER_MOUNT_DISPLAY_CHANGED','PLAYER_CONTROL_LOST','PLAYER_CONTROL_GAINED','PLAYER_UPDATE_RESTING'}
local function Register(event)
    if not C_EventUtils or Yes(Read(C_EventUtils.IsEventValid,event)) then driver:RegisterEvent(event) end
end
function B.State() return {holder=holder,buttons=buttons,list=list,driver=driver,enabled=enabled,pending=pending,ticker=ticker,cues=shownCues,slots=slots} end
function NS.SyncEllesmereClassBuffs()
    cfg=NS.EllesmereClassBuffSettings()
    local class=Class()
    local list_=class and B.GROUPS[class]
    epoch=epoch+1;queued=false;dirtyKnown=false;edgeAt=nil
    -- A changed option ends the preview (polish round 2026-10-06).
    if previewUntil then previewUntil=nil;if NS.HideEllesmereWarning then NS.HideEllesmereWarning('classBuffsPreview') end end
    for k in pairs(graceUntil) do graceUntil[k]=nil end
    for k in pairs(wasActive) do wasActive[k]=nil end
    -- Re-read combat (review R1-5): the regen events were not watched while the bar was off.
    combatFlag=nil
    driver:UnregisterAllEvents()
    Ticker(false)
    petWatch=false
    if not (cfg.enabled==true and list_) then
        enabled,groups=false,nil
        B.RefreshPet()
        HideCues()
        if holder and OutsideCombat() then
            pending=false
            B.SyncSlots()
            if type(UnregisterStateDriver)=='function' then UnregisterStateDriver(holder,'visibility') end
            holder:Hide()
        elseif holder then pending=true;driver:RegisterEvent('PLAYER_REGEN_ENABLED') end
        return
    end
    -- The secure holder cannot be created in combat: wait for it to end.
    if not holder and not OutsideCombat() then enabled=false;pending=true;driver:RegisterEvent('PLAYER_REGEN_ENABLED');return end
    enabled,groups,myClass=true,list_,class
    hasLow,chargesUnknown=false,false
    local castEvidence=false
    for _,g in ipairs(list_) do if g.lowKey then hasLow=true end;if g.castDuration then castEvidence=true end end
    Build()
    melee=Yes(Read(C_Spell and C_Spell.IsCurrentSpell,6603))
    for _,event in ipairs(EVENTS) do Register(event) end
    if class=='PALADIN' then
        Register('PLAYER_ENTER_COMBAT');Register('PLAYER_LEAVE_COMBAT')
        judgement=SpellName(20271)
    end
    -- Your own casts: seal and Battle Shout cast evidence, Judgement's seal grace.
    if (class=='PALADIN' or castEvidence) and driver.RegisterUnitEvent then driver:RegisterUnitEvent('UNIT_SPELLCAST_SUCCEEDED','player') end
    -- Forms: a shaman's Ghost Wolf (the shared away rule, SD-05).
    if class=='SHAMAN' then Register('UPDATE_SHAPESHIFT_FORM') end
    if driver.RegisterUnitEvent then driver:RegisterUnitEvent('UNIT_AURA','player') else driver:RegisterEvent('UNIT_AURA') end
    -- The player's pet (Soul Link, WLK-NEW-2): only while a needsPet group's Buttons row or cue is on.
    for _,g in ipairs(list_) do if g.needsPet and Wanted(g) then petWatch=true end end
    if petWatch then
        if driver.RegisterUnitEvent then driver:RegisterUnitEvent('UNIT_PET','player') else Register('UNIT_PET') end
    end
    B.RefreshKnown(class);B.RefreshPet();B.RefreshAuras();B.Layout();B.Update()
end
-- The eye's off switch.
function NS.EndEllesmereClassBuffsPreview()
    if not previewUntil then return end
    previewUntil=nil
    if NS.HideEllesmereWarning then NS.HideEllesmereWarning('classBuffsPreview') end
    if enabled and holder then B.Layout();B.Update() end
end
-- Preview (eye): the bar and a sample cue for three seconds.
function NS.PreviewEllesmereClassBuffs()
    if not enabled or not holder then return end
    previewUntil=Now()+3
    if OutsideCombat() then holder:Show();holder:SetAlpha(1) end
    local g=groups[1]
    local r,gg,b=Color('missing')
    if NS.ShowEllesmereWarning then NS.ShowEllesmereWarning('classBuffsPreview',g.noun and 'NO '..g.noun or 'NO '..string.upper(g.label),{r,gg,b},false,false) end
    local token=epoch
    if C_Timer and type(C_Timer.After)=='function' then C_Timer.After(3.05,function()
        previewUntil=nil
        if NS.HideEllesmereWarning then NS.HideEllesmereWarning('classBuffsPreview') end
        if token==epoch and enabled then B.Layout();B.Update() end
    end) end
end

-- Live page preview (Class Kit tab header, patch 2 agent M): your class's buttons as configured, with
-- sample states: active with a timer, missing (edge and glow color), expiring. Nothing live is touched.
-- FDK-7 part 2 (batch-2 /fdk all B2-5): one box and up to four icons for every build, made once; a build
-- moves the box to the newest host (a page rebuild, or a header Ellesmere detached, cf. RU-01) and repaints.
local pv -- {box, icons}
local function PreviewIcon(box)
    local f=CreateFrame('Frame',nil,box)
    f.icon=f:CreateTexture(nil,'ARTWORK');f.icon:SetAllPoints(f);f.icon:SetTexCoord(.08,.92,.08,.92)
    f.border=Read(EUI.MakeBorder,f,0,0,0,1)
    local fs=f:CreateFontString(nil,'OVERLAY')
    local path=Read(EUI.GetFontPath,'extras')
    fs:SetFont(Text(path) and path or 'Fonts\\FRIZQT__.TTF',10,'OUTLINE');fs:SetPoint('BOTTOM',f,'BOTTOM',0,2)
    f.timer=fs
    local cs=f:CreateFontString(nil,'OVERLAY')
    cs:SetFont(Text(path) and path or 'Fonts\\FRIZQT__.TTF',10,'OUTLINE');cs:SetPoint('TOPRIGHT',f,'TOPRIGHT',-1,-2)
    f.count=cs
    return f
end
-- Click-to-scroll (G-NEW-7 5.3): the icons lead to the master row on the Class Kit tab.
local PREVIEW_MAP={classBuffs={'CLASS BUFFS','Class Buff Bar'}}
local STATES={{'active','28m'},{'missing',''},{'expiring','2m'},{'active','59m'}}
function NS.BuildEllesmereClassBuffsPreview(parent,width)
    if type(parent)~='table' or not parent.CreateFontString then return 0 end
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then return 0 end
    local list=B.GROUPS[Class() or '']
    if not list then return 0 end
    local owner=NS.PreviewOwner and NS.PreviewOwner('classBuffs','icons',PREVIEW_MAP)
    if owner then NS.PreviewPaintBegin(owner,parent) end
    local s=NS.EllesmereClassBuffSettings()
    local st=NS.EllesmereIconStyle and NS.EllesmereIconStyle(s)
    if not pv then pv={box=CreateFrame('Frame',nil,parent),icons={}}
    elseif pv.box:GetParent()~=parent then pv.box:SetParent(parent) end
    local box=pv.box
    local picks,states,groupOf={},{},{}
    -- A group whose Buttons row is off is not on the bar, so not in the header (Soul Link appears once its
    -- Buttons row is on: WLK-NEW-2).
    for _,g in ipairs(list) do if s[g.showKey]~=false then for _,e in ipairs(g.entries) do
        if #picks<4 then picks[#picks+1]=e;states[#picks]=STATES[#picks];groupOf[e]=g end
    end end end
    -- SD-01R (N8): a bar with a live aura slot (priest, shaman, paladin) also shows the two in-combat looks as samples:
    -- the count (a seal's time) in the warning color, and the grey icon of a buff that dropped. Samples, no setting.
    local liveE
    for _,e in ipairs(picks) do if e.auraIds then liveE=e;break end end
    if liveE and B.PROBES.ids~=false and NS.NativeAuras and NS.NativeAuras.Available() then
        while #picks>2 do picks[#picks]=nil;states[#states]=nil end
        local low=liveE.charged and groupOf[liveE].lowKey and s[groupOf[liveE].lowKey] or 0
        picks[#picks+1]=liveE;states[#picks]={'expiring',liveE.charged and '' or '9',liveE.charged and tostring(Number(low) and low>0 and low or 1) or nil}
        picks[#picks+1]=liveE;states[#picks]={'unknown','',nil,true}
    end
    local horizontal=s.orientation~='vertical'
    for i,e in ipairs(picks) do
        local state=states[i]
        local saved=cfg;cfg=s;local r,g,b=Color(state[1]);cfg=saved
        local icon=Read(C_Spell and C_Spell.GetSpellTexture,e.ids[1])
        local f=pv.icons[i] or PreviewIcon(box);pv.icons[i]=f
        f:SetSize(s.size,s.size)
        if type(f.icon.SetDesaturated)=='function' then f.icon:SetDesaturated(state[4]==true) end
        f.icon:SetTexture((Number(icon) or Text(icon)) and icon or 'Interface\\Icons\\INV_Misc_QuestionMark')
        if st and NS.ApplyEllesmereIconStyle then NS.ApplyEllesmereIconStyle(f,st) end
        if f.border and type(f.border.SetColor)=='function' then f.border:SetColor(r,g,b,1) end
        f:ClearAllPoints()
        f:SetPoint('TOPLEFT',box,'TOPLEFT',horizontal and (i-1)*(s.size+s.spacing) or 0,horizontal and 0 or -(i-1)*(s.size+s.spacing))
        local t=f.timer
        if s.timers and state[2]~='' then
            t:SetText(state[2])
            if NS.ApplyEllesmereTextStyle and NS.EllesmereTextStyle then NS.ApplyEllesmereTextStyle(t,NS.EllesmereTextStyle(s,'timer',10)) end
            t:Show()
        else t:Hide() end
        local c=f.count
        if s.charges and state[3] then
            c:SetText(state[3]);c:SetTextColor(r,g,b,1)
            if NS.ApplyEllesmereTextStyle and NS.EllesmereTextStyle then NS.ApplyEllesmereTextStyle(c,NS.EllesmereTextStyle(s,'count',10)) end
            c:Show()
        else c:Hide() end
        f:SetAlpha(1)
        f:Show()
    end
    for i=#picks+1,#pv.icons do pv.icons[i]:Hide() end
    local n=math.max(1,#picks)
    local long=n*s.size+(n-1)*s.spacing
    local w,h=horizontal and long or s.size,horizontal and s.size or long
    box:SetSize(w,h);box:ClearAllPoints();box:SetPoint('CENTER',parent,'CENTER',0,0);box:Show()
    if owner then NS.PreviewHit(owner,box,'classBuffs');NS.PreviewPaintEnd(owner) end
    return h+20,w
end

-------------------------------------------------------------------------------
-- Options: Unit Frames > CLASS BUFFS. A class without data gets no rows.
-------------------------------------------------------------------------------
-- Hover tooltips for rows that had none (player, 2026-10-06), see NS.EllesmereTipRows.
local TIPS={['Dim Inactive Buffs']='Buffs that are not on you are dimmed.',
    ['Pulse Missing Buffs']='The icon of a missing buff pulses once, then keeps its edge.',
    function(key)
        local name=key:match('^(.+) Buttons?$');if name then return 'Puts '..name..' on the bar as a button that casts it.' end
        name=key:match('^(.+) Cue$');if name then return 'Warns in the lane when '..name..' is missing or about to run out.' end
    end}
-- Leave Raid Buffs To Ellesmere: what Ellesmere reminds for this class (G360-01; the Missing Buffs part, STRIP S19, left
-- with the families that used it, F4.CUT-1).
function B.LeaveTip(mine)
    local abr={}
    for _,g in ipairs(mine) do if g.abr then abr[#abr+1]=g.label end end
    return 'Ellesmere already reminds you when a buff is missing, in instances by its AuraBuff Reminders ('..table.concat(abr,', ')
        ..'), so our missing cue stays quiet there. Ellesmere does not warn before it runs out: our button and the highlight stay.'
end
local LIVE_TIPS={PALADIN={timers=" Your seal's time also shows in combat.",charges=''},
    PRIEST={timers=" Inner Fire's time also shows in combat.",charges=" Inner Fire's charges also show in combat."},
    SHAMAN={timers=" Your shield's time also shows in combat.",charges=" Your shield's charges also show in combat."}}
function NS.AddEllesmereClassBuffsOptions(Row)
    if NS.EllesmereTipRows then Row=NS.EllesmereTipRows(Row,TIPS) end
    if NS.EllesmereAutoDependsOn then Row=NS.EllesmereAutoDependsOn(Row) end
    local class=Class()
    local mine=class and B.GROUPS[class]
    if not mine then return end
    local blank=function() return EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''} end
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then
        local labels={'Class Buff Bar','Class Buff Bar Visibility','Buff Timers','Buff Charges','Missing / Expiring Cues','Cue Sound',
            'Expiring Warning Time','Quiet While Resting'}
        for _,g in ipairs(mine) do if g.abr then labels[#labels+1]='Leave Raid Buffs To Ellesmere';break end end
        for _,g in ipairs(mine) do
            labels[#labels+1]=g.label..(g.fury and ' Button' or ' Buttons')
            labels[#labels+1]=g.fury and 'Righteous Fury Cue' or g.label..' Cue'
        end
        if class=='PALADIN' then labels[#labels+1]='Seal Cue Above Character' end
        if class=='PRIEST' then labels[#labels+1]='Inner Fire Low Charges' end
        if class=='SHAMAN' then labels[#labels+1]='Shield Low Charges' end
        labels[#labels+1]='Class Buff Border Size';labels[#labels+1]='Class Buff Icon Zoom';labels[#labels+1]='Class Buff Edge Size';labels[#labels+1]='Buff Timer Text Color';labels[#labels+1]='Buff Charges Text Color'
        labels[#labels+1]='Class Buff Border Style';labels[#labels+1]='Class Buff Opacity %';labels[#labels+1]='Class Buff Frame Strata';labels[#labels+1]='Show Class Buff Tooltip On Hover'
        labels[#labels+1]='Missing Buff Glow';labels[#labels+1]='Pushed Type';labels[#labels+1]='Highlight Type'
        labels[#labels+1]='Class Buff Buttons Interactions Color';labels[#labels+1]='Class Colored Class Buff Buttons Interactions'
        labels[#labels+1]='Reset Class Buff Colors';labels[#labels+1]='Reset Class Buff Bar'
        for i=1,#labels,2 do Row({type='label',text=labels[i]},labels[i+1] and {type='label',text=labels[i+1]} or blank()) end
        return
    end
    local function Settings() return NS.EllesmereClassBuffSettings() end
    local function Off() return not Settings().enabled end
    local function NoCues() return Off() or not Settings().cues end
    local function Set(k,v)
        if not Valid(k,v) then return end
        Settings()[k]=v;NS.SyncEllesmereClassBuffs()
    end
    local MASTER='Class Buff Bar'
    local switches={} -- the switch rows Reset Class Buff Bar keeps (resetKeeps; F4.R360-RESETS)
    local function Toggle(text,k,tip,disabled,disabledTip)
        switches[#switches+1]=text
        return {type='toggle',text=text,tooltip=tip,disabled=disabled or Off,disabledTooltip=disabledTip or MASTER,
            getValue=function() return Settings()[k] end,setValue=function(v) Set(k,v) end}
    end
    local function Slider(text,k,min,max,step,tip,disabled,disabledTip)
        return {type='slider',text=text,tooltip=tip,min=min,max=max,step=step,disabled=disabled or Off,disabledTooltip=disabledTip or MASTER,
            getValue=function() return Settings()[k] end,setValue=function(v) Set(k,v) end}
    end
    local function Drop(text,k,values,order,tip,disabled,disabledTip)
        return {type='dropdown',text=text,tooltip=tip,values=values,order=order,disabled=disabled or Off,disabledTooltip=disabledTip or MASTER,
            getValue=function() return Settings()[k] end,setValue=function(v) Set(k,v) end}
    end
    local function Swatch(key,text)
        return {tooltip=text,hasAlpha=false,getValue=function()
            local saved=cfg;cfg=Settings();local r,g,b=Color(key);cfg=saved;return r,g,b,1
        end,setValue=function(r,g,b)
            if not Number(r) or not Number(g) or not Number(b) or r<0 or r>1 or g<0 or g>1 or b<0 or b>1 then return end
            local s=Settings();s.colors=Table(s.colors) and s.colors or {};s.colors[key]={r,g,b};NS.SyncEllesmereClassBuffs()
        end}
    end
    local bar=Toggle(MASTER,'enabled','One button per self-buff you know, cast by name so your highest rank is used. The buff that is up is highlighted; a missing one gets the missing color.')
    bar.disabled,bar.disabledTooltip=nil,nil
    bar.swatches={Swatch('active','Active Buff Color'),Swatch('missing','Missing Buff Color'),Swatch('expiring','Expiring Buff Color')}
    bar.preview={tip='Preview the bar and a cue',show=NS.PreviewEllesmereClassBuffs,hide=NS.EndEllesmereClassBuffsPreview,duration=3,disabled=Off,disabledTooltip=MASTER}
    local cogRows={
        {type='slider',label='Icon Size',min=20,max=48,step=1,get=function() return Settings().size end,set=function(v) Set('size',v) end},
        {type='slider',label='Spacing',min=0,max=12,step=1,get=function() return Settings().spacing end,set=function(v) Set('spacing',v) end},
        {type='dropdown',label='Orientation',values={horizontal='Horizontal',vertical='Vertical'},order={'horizontal','vertical'},
            get=function() return Settings().orientation end,set=function(v) Set('orientation',v) end},
        {type='toggle',label='Dim Inactive Buffs',get=function() return Settings().dim end,set=function(v) Set('dim',v) end},
        {type='toggle',label='Pulse Missing Buffs',get=function() return Settings().pulse end,set=function(v) Set('pulse',v) end}}
    bar.cog={title='Class Buff Bar Layout',disabled=Off,disabledTooltip=MASTER,rows=cogRows}
    Row(bar,Drop('Class Buff Bar Visibility','visibility',{always='Always',combat='In Combat',mouseover='Mouseover',missing='Only When Missing'},
        {'always','combat','mouseover','missing'},'Only When Missing shows the bar out of combat while a buff is missing or expiring; it does not change in combat.'))
    -- SD-01R: each row says only its own part, per class, and only while the client's aura slot can draw it.
    local live=LIVE_TIPS[class]
    local slotOn=live and B.PROBES.ids~=false and NS.NativeAuras and NS.NativeAuras.Available()
    Row(Toggle('Buff Timers','timers','Time left on each buff that is up.'..(slotOn and live.timers or '')),
        Toggle('Buff Charges','charges','Charges left (Inner Fire, shields).'..(slotOn and B.PROBES.count~=false and live.charges or '')))
    local soundDrop=Drop('Cue Sound','sound',{none='None',raid='Raid Warning',alarm='Alarm',ready='Ready Check',tick='Tick'},{'none','raid','alarm','ready','tick'},
        'Played when a class buff cue appears, in place of the lane sound. None keeps the lane sound.',NoCues,'Missing / Expiring Cues')
    soundDrop.setValue=function(v)
        Set('sound',v)
        if Valid('sound',v) and v~='none' and NS.PlayEllesmereCueSound then NS.PlayEllesmereCueSound(v,'classBuffsSoundPreview') end
    end
    Row(Toggle('Missing / Expiring Cues','cues','Missing, expiring and low-charge warnings in the warning lane. Most buffs warn out of combat; seals only while you melee in combat.'),soundDrop)
    local leaveRow
    for _,g in ipairs(mine) do if g.abr then
        leaveRow=Toggle('Leave Raid Buffs To Ellesmere','leaveRaidBuffs',B.LeaveTip(mine),NoCues,'Missing / Expiring Cues');break
    end end
    local extra=blank()
    if class=='PRIEST' then extra=Slider('Inner Fire Low Charges','lowInnerFire',0,19,1,'Warn when Inner Fire has this many charges or fewer (Forever: 20). 0 is off.',NoCues,'Missing / Expiring Cues')
    elseif class=='SHAMAN' then extra=Slider('Shield Low Charges','lowShield',0,8,1,'Warn when your shield has this many charges or fewer. 0 is off.',NoCues,'Missing / Expiring Cues')
    elseif class=='PALADIN' and leaveRow then extra=leaveRow end -- the paladin's next row holds Seal Cue Above Character
    Row(Slider('Expiring Warning Time','expiry',0,600,15,'Seconds left on a long buff (10 minutes or more) when the expiring cue starts. 0 is off.',NoCues,'Missing / Expiring Cues'),extra)
    Row(Toggle('Quiet While Resting','quietResting','No buff cues in a city or inn. They return when you leave or enter an instance.',NoCues,'Missing / Expiring Cues'),
        class=='PALADIN' and Toggle('Seal Cue Above Character','sealCritical','NO SEAL in the combat lane above your character. It waits 1.6 seconds after a seal drops, so a recast or a swap stays quiet.',NoCues,'Missing / Expiring Cues')
        or leaveRow or blank())
    for _,g in ipairs(mine) do
        if g.fury then
            switches[#switches+1]='Righteous Fury Cue'
            Row(Toggle('Righteous Fury Button','show_fury','Left click casts Righteous Fury; right click cancels it.'),
                Drop('Righteous Fury Cue','fury',{ignore='Ignore',wanted='Wanted',unwanted='Unwanted'},{'ignore','wanted','unwanted'},
                    'Wanted: warn while it is missing (tanking). Unwanted: warn while it is on.',NoCues,'Missing / Expiring Cues'))
        else
            Row(Toggle(g.label..' Buttons','show_'..g.key),Toggle(g.label..' Cue','cue_'..g.key,g.cueTip,NoCues,'Missing / Expiring Cues'))
        end
    end
    -- Missing Buff Glow and the buttons' pushed / highlight art (patch 2 B6, agent M).
    local glowRow=NS.EllesmereGlowRow and NS.EllesmereGlowRow('Missing Buff',Settings,NS.SyncEllesmereClassBuffs,{prefix='stateGlow',disabled=Off,why=MASTER,
        tooltip='A glow on the button the bar points at while that buff is missing, expiring or low on charges. None by default.'})
    if glowRow then Row(glowRow,blank()) end
    if NS.EllesmereButtonFeelRows then NS.EllesmereButtonFeelRows(Row,'Class Buff Buttons',Settings,NS.SyncEllesmereClassBuffs,{disabled=Off,why=MASTER}) end
    if NS.EllesmereIconStyleRows then NS.EllesmereIconStyleRows(Row,'Class Buff',Settings,NS.SyncEllesmereClassBuffs,{edge=true,color=false,tooltip=true,disabled=Off,why='Class Buff Bar'}) end
    if NS.EllesmereTextStyleRow then Row(NS.EllesmereTextStyleRow('Buff Timer',Settings,'timer',10,NS.SyncEllesmereClassBuffs,{disabled=Off,why='Class Buff Bar'}),
        NS.EllesmereTextStyleRow('Buff Charges',Settings,'count',10,NS.SyncEllesmereClassBuffs,{disabled=Off,why='Class Buff Bar'})) end
    Row({type='label',text='Move the bar in Unlock Mode: Class Buffs'},blank())
    -- N34 (SC6C-2): each Reset asks first and sits alone on its row.
    local function Reset(name,fn,tip,keeps)
        local r=NS.EllesmereSectionReset and NS.EllesmereSectionReset(name,fn,tip,keeps) or {type='button',text='Reset '..name,tooltip=tip,onClick=fn,resetKeeps=keeps}
        r.solo=true
        Row(r,blank())
    end
    Reset('Class Buff Colors',function() Settings().colors=nil;NS.SyncEllesmereClassBuffs() end,'Puts the class buff bar colors back to their defaults.')
    -- Every switch (the bar, which buttons, timers, charges and cues show, the Righteous Fury cue mode) and the position stay
    -- (AGENTS P4, F4.R360-RESETS); the look, the layout cog, the thresholds, the sound and the colors come back.
    Reset('Class Buff Bar',function()
        local s=Settings()
        for k in pairs(s) do if not (KEEP_ON_RESET[k] or type(k)=='string' and (k:find('^show_') or k:find('^cue_'))) then s[k]=nil end end
        NS.SyncEllesmereClassBuffs()
    end,'Restores the Class Buff Bar look, layout, visibility, thresholds, sound and colors. Which buttons, timers, charges and cues show, and where you moved the bar, stay as they are.',switches)
end

local boot=CreateFrame('Frame')
boot:RegisterEvent('PLAYER_LOGIN')
boot:SetScript('OnEvent',function(self) self:UnregisterAllEvents();NS.SyncEllesmereClassBuffs() end)
