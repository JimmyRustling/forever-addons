if EUI_CLIENT_BLOCKED then return end
-- Hunter Auras (patch 2 B5, agent J, 2026-10-07). Player: "100% coverage of all hunter requirements
-- within wow forever, custom logic for auras on an individual aura basis, hook in the glow,
-- highlight and pushed".
--
-- A movable icon group (Unlock Mode: Hunter Auras) for the Forever procs and talent buffs that no
-- Ellesmere display covers, each with its own settings: show (off by default), show while active /
-- while missing / both, custom icon, size, glow (Ellesmere glow styles: while active, while
-- missing, or below N seconds), sound on gain and on fade, timer and stack text, only in combat,
-- priority, and "mine only".
--
-- Trimmed to the gap (audit A8 = D18, Batch 2b P6, 2026-10-07; overlap is obsolete, PLAN rule 1):
-- plain buffs (Rapid Fire, the aspects, Deterrence, Feign Death, Furious Howl) are Ellesmere's
-- Player Aura Bars and Cooldown Manager; debuffs on the target are the unit frame and nameplate
-- auras; pet auras are our own Pet Auras (PetElements.lua). What stays:
--   * Forever procs whose buff shares the talent's name (Rapid Killing, Resourcefulness) are
--     matched by name with the passive talent's ID excluded, so the passive never reads as the
--     proc. The proc aura IDs are known from the 70245 client tables (F1.9: Rapid Killing 415407,
--     Resourcefulness 1242688); whether the server applies them waits for probe P7, so the name
--     match stays until then. F4.H3 LW-1: while auras are restricted (combat), C_Secrets is asked
--     about those proc IDs (procs below), not the passive. Sniper Shot's shots left.
--   * Talent buffs (Lone Wolf): "missing" only once the talent is learned, which no Ellesmere
--     display can say.
-- H-RET-1 (F4.H3r, 2026-10-11): every hunter aura is secret to addons in combat on Forever
-- (ingame/FDK_ALL_2026-10-11_B6.md s3), so the entries with nothing to show out of combat are
-- retired: Deadly Aspects, Expose Prey, Rapid Recuperation, Strider Kick (Blizzard's Cooldown Manager
-- tracked buffs) and Trueshot Aura (the Trueshot Aura Cue is its one Companion owner). Rapid Killing
-- and Resourcefulness are kept for their out-of-combat window, Lone Wolf as a passive, Sniper Shot
-- for its cast path.
-- Saved settings of the retired auras stay in the profile, unread. Ellesmere's own aura displays
-- stay as they are; nothing of theirs is read, hooked or replaced.
--
-- Reading (Forever: secret values, no combat log): C_UnitAuras.GetAuraDataBySpellName (names
-- cover every rank); only when that read is the excluded passive talent is the buff list walked
-- for a second aura of the same name (one guarded pass). Any secret or erroring answer, and an
-- empty answer while the client restricts auras (R3-5), is "unknown" and changes nothing on
-- screen. Events through the Bootstrap kit's hub (key 'hunterAuras', the player's UNIT_AURA),
-- only while an aura is shown; the 0.1 s countdown runs on the kit's shared timer only while a
-- shown icon counts down. Hunters only: no other class has a feature here, so other classes load
-- nothing (C34).
--
-- Sources for the catalogue: foreverdb.net/class/Hunter/talents and /class/Hunter/changes (read
-- 2026-10-07). Entries marked probe are to confirm in game.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
do
    local ok,_,class=pcall(UnitClass,'player')
    if ok and type(class)=='string' and class~='HUNTER' then return end
end
local HA={}
NS.HunterAuras=HA

local function Plain(v) return not (issecretvalue and issecretvalue(v)) end
local function Num(v) return Plain(v) and type(v)=='number' and v==v and v>-math.huge and v<math.huge end
local function Str(v) return Plain(v) and type(v)=='string' and v~='' end
local function Tbl(v) return Plain(v) and type(v)=='table' end
local function Read(fn,...)
    if type(fn)~='function' then return end
    local ok,a,b,c=pcall(fn,...)
    if ok and Plain(a) then return a,Plain(b) and b or nil,Plain(c) and c or nil end
end
local function Now() local n=Read(_G.GetTime);return Num(n) and n or 0 end
local function SpellName(id)
    if not Num(id) then return nil end
    local n=Read(C_Spell and C_Spell.GetSpellName,id)
    return Str(n) and n or nil
end
local function SpellIcon(id)
    if not Num(id) then return nil end
    local t=Read(C_Spell and C_Spell.GetSpellTexture,id)
    return (Num(t) or Str(t)) and t or nil
end
-- Any rank (F4.SC-09): the kit's NS.SpellKnown.
local function Known(id) return NS.SpellKnown(id) end
local function Class() local _,c=Read(_G.UnitClass,'player');return c end
local function Blank() return EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''} end
local function Prebuild() return type(EUI.IsSearchPrebuild)=='function' and EUI.IsSearchPrebuild() or false end

-------------------------------------------------------------------------------
-- Catalogue: one entry per aura, all on the player. ids: spells whose names match (every rank
-- shares the name). exclude: aura spell IDs that never count (the passive talent of a proc that
-- shares its name). talent: NS.HunterTalents key; learn: spell that must be known. mine: only auras
-- you applied. Order here is the default priority. Each entry keeps its two filter strings.
-------------------------------------------------------------------------------
local CATALOGUE,BY_KEY={},{}
local function Add(unit,key,label,ids,o)
    o=o or {}
    local e={key=key,label=label,unit=unit,ids=type(ids)=='table' and ids or {ids},name=o.name,talent=o.talent,learn=o.learn,
        exclude=o.exclude,procs=o.procs,mine=o.mine==true,harmful=unit=='target' or o.harmful==true,kind=o.kind or 'buff',src=o.src,probe=o.probe,
        tip=o.tip}
    local base=e.harmful and 'HARMFUL' or 'HELPFUL'
    e.filterAll,e.filterMine=base,base..'|PLAYER'
    CATALOGUE[#CATALOGUE+1]=e;e.index=#CATALOGUE;BY_KEY[key]=e
end
HA.CATALOGUE,HA.BY_KEY=CATALOGUE,BY_KEY
local TALENTS='foreverdb.net/class/Hunter/talents'
local CHANGES='foreverdb.net/class/Hunter/changes'
-- Your procs. procs (F4.H3 LW-1): the proc aura IDs C_Secrets is asked about while auras are
-- restricted. References (looked up one by one, no data bundled): Wowhead Forever
-- www.wowhead.com/forever/spell=<id> and foreverdb.net/spell/<id>, with the 70245/70291 client tables
-- (coverage/CLASS_MECHANICS.md procs table): Rapid Killing 415407 (20 s), Resourcefulness 1242688 (30 s);
-- Sniper Shot 1310687, rank 2 1310785, rank 3 1310786 (10 s, 3 charges).
Add('player','rapidKilling','Rapid Killing',{415405},{talent='rapidKilling',exclude={[415405]=true},procs={415407},kind='proc',src=TALENTS..' (415405)',
    probe='proc buff ID; the passive talent must not read as the proc (/fhkrapid)',tip='The Rapid Killing proc: your next Shot deals more damage (10% per talent rank). Out of combat: in combat your auras are hidden from addons, so it keeps its last state until its known end.'})
Add('player','sniperShot','Sniper Shot',{1310687},{talent='sniperShot',procs={1310687,1310785,1310786},kind='proc',src=TALENTS..' (1310687)',
    probe='stacks or charges = shots left',tip='Sniper Shot: your next 3 Shots reach 10 yards further for 10 seconds. The stack text is the shots left.'})
Add('player','resourcefulness','Resourcefulness',{440529},{talent='resourcefulness',exclude={[440529]=true},procs={1242688},kind='proc',src=CHANGES..' (440529)',
    probe='mana regeneration proc name',tip='Resourcefulness: its mana regeneration proc. Out of combat: in combat your auras are hidden from addons, so it keeps its last state until its known end.'})
-- Your talent buffs.
Add('player','loneWolf','Lone Wolf',{415370},{talent='loneWolf',src=TALENTS..' (415370)',probe='whether the passive shows as an aura',
    tip='Lone Wolf: +20% damage while you have no pet out.'})

-------------------------------------------------------------------------------
-- Settings: the group (FHKEllesmereDB.hunterAuras, per Ellesmere profile) and one table per
-- aura in .auras[key]. The group is validated once per profile revision (C27, NS.Settings), each
-- aura table once when first read (and again after a profile switch hands a new one).
-------------------------------------------------------------------------------
local DEFAULTS={enabled=false,size=32,spacing=4,orientation='horizontal',grow='forward',swipe=true,tooltip=false,strata='MEDIUM',
    hideStacksBelow=2,glowCombatOnly=false,missingAlpha=60,missingDesaturate=true,alpha=100}
local CHOICES={orientation={horizontal=true,vertical=true},grow={forward=true,reverse=true},strata={LOW=true,MEDIUM=true,HIGH=true,DIALOG=true}}
local LIMITS={size={16,64},spacing={0,20},hideStacksBelow={1,5},missingAlpha={10,100},alpha={10,100}}
local AURA_DEFAULTS={show=false,mode='active',size=0,glowWhen='none',glowLow=5,soundGain='none',soundFade='none',timer=true,stacks=true,combat=false}
local AURA_CHOICES={mode={active=true,missing=true,both=true},glowWhen={none=true,active=true,missing=true,low=true}}
local AURA_LIMITS={size={0,64},glowLow={1,30},order={1,99}}
HA.DEFAULTS,HA.AURA_DEFAULTS=DEFAULTS,AURA_DEFAULTS
local function Validate(s)
    for k,l in pairs(LIMITS) do local x=rawget(s,k);if x~=nil and (not Num(x) or x<l[1] or x>l[2]) then s[k]=nil end end
    for k,c in pairs(CHOICES) do local x=rawget(s,k);if x~=nil and (not Str(x) or not c[x]) then s[k]=nil end end
    if not Tbl(rawget(s,'auras')) then s.auras={} end
end
function NS.EllesmereHunterAuraSettings() return NS.Settings('hunterAuras',DEFAULTS,Validate) end
local Settings=NS.EllesmereHunterAuraSettings
-- The Sniper Shot count lives with the Range Indicator it draws on (its table, its section reset and
-- the Resource Bars row Reset): sniperShots (toggle), sniperGlow* (glow), texts.sniper (text style).
local function RangeSettings()
    local s=NS.EllesmereIndicatorSettings and NS.EllesmereIndicatorSettings('range')
    if not Tbl(s) then return {} end
    -- Sniper Shot Glow: None until a style is picked; set once, so Match Action Bars (unset Match) stays.
    if s.sniperGlowType==nil then s.sniperGlowMatch=false;s.sniperGlowType=0 end
    return s
end
HA.RangeSettings=RangeSettings
local function SniperOn() return RangeSettings().sniperShots==true end
-- G-NEW-33 2.4 (G33R-4): the range block is Sniper Shot's home while Sniper Shot Shots Left and the Range Indicator
-- are on; the group's Sniper Shot entry then draws nothing (icon, preview, sounds) and keeps its saved choice (HA.Shown).
function HA.SniperHome() local r=RangeSettings();return r.sniperShots==true and r.enabled==true end
-- Talent gate (parity agent Q): with the toggle on, nothing reads or registers until Sniper Shot
-- reads as learned. Set by the sync; the talent watcher below re-syncs on a change.
local sniperLive=false
-- F4.H3 LW-3: the Sniper Shot state is tracked (aura reads plus the player's own casts) while the count
-- is live or the Hunter Auras group shows the Sniper Shot icon, with the talent learned; the range bonus reads it then.
local sniperTrack=false
-- Sniper Shot learned, as read by the last sync while the count or the icon wants it (the talent watcher compares it).
local sniperKnown=false
-- A sound choice: none, the lane's base sounds, or Ellesmere's alert sounds ('eui:<key>').
local BASE_SOUNDS={none='None',raid='Raid Warning',alarm='Alarm',ready='Ready Check',tick='Soft Tick'}
local BASE_SOUND_ORDER={'none','raid','alarm','ready','tick'}
local soundValues,soundOrder
local function SoundChoices()
    if soundValues then return soundValues,soundOrder end
    soundValues,soundOrder={},{}
    for _,k in ipairs(BASE_SOUND_ORDER) do soundValues[k]=BASE_SOUNDS[k];soundOrder[#soundOrder+1]=k end
    if type(EUI.BuildAlertSoundTables)=='function' then
        local ok,paths,names,order=pcall(EUI.BuildAlertSoundTables)
        if ok and type(paths)=='table' and type(names)=='table' and type(order)=='table' then
            for _,k in ipairs(order) do
                if k~='none' and type(paths[k])=='string' and type(names[k])=='string' then soundValues['eui:'..k]=names[k];soundOrder[#soundOrder+1]='eui:'..k end
            end
        end
    end
    return soundValues,soundOrder
end
local function ValidSound(v) return Str(v) and (BASE_SOUNDS[v]~=nil or (v:sub(1,4)=='eui:' and SoundChoices()[v]~=nil)) end
-- One aura's table (created on first write). Wrong values are dropped back to the default, once
-- per table: the setters below only ever write valid values.
local checked=setmetatable({},{__mode='k'})
local function CheckAura(a)
    for k,v in pairs(AURA_DEFAULTS) do
        local x=rawget(a,k)
        if x~=nil then
            local bad
            if type(v)=='boolean' then bad=type(x)~='boolean'
            elseif AURA_LIMITS[k] then bad=not Num(x) or x<AURA_LIMITS[k][1] or x>AURA_LIMITS[k][2]
            elseif AURA_CHOICES[k] then bad=not Str(x) or not AURA_CHOICES[k][x]
            elseif k=='soundGain' or k=='soundFade' then bad=not ValidSound(x) end
            if bad then a[k]=nil end
        end
    end
    if a.order~=nil and (not Num(a.order) or a.order<1 or a.order>99) then a.order=nil end
    if a.mine~=nil and type(a.mine)~='boolean' then a.mine=nil end
    if a.icon~=nil and not (Num(a.icon) or Str(a.icon)) then a.icon=nil end
    checked[a]=true
end
function HA.AuraSettings(key,create)
    local s=Settings()
    local a=s.auras[key]
    if not Tbl(a) then
        if not create then return nil end
        a={};s.auras[key]=a
    end
    if not checked[a] then CheckAura(a) end
    return a
end
-- A field with its default (never creates the table).
local function AuraGet(key,field)
    local a=HA.AuraSettings(key,false)
    local v=a and a[field]
    if v~=nil then return v end
    if field=='order' then local e=BY_KEY[key];return e and math.min(99,e.index) or 99 end
    if field=='mine' then local e=BY_KEY[key];return e and e.mine or false end
    return AURA_DEFAULTS[field]
end
HA.AuraGet=AuraGet
-- Show This Aura as it acts now (G-NEW-33): the saved choice, but never for an entry that stands down.
function HA.Shown(key) return AuraGet(key,'show') and not (key=='sniperShot' and HA.SniperHome()) end

-------------------------------------------------------------------------------
-- Reading one aura.
-------------------------------------------------------------------------------
local nameCache={}
local function Names(e)
    local n=nameCache[e.key]
    if n then return n end
    n={}
    for _,id in ipairs(e.ids) do local s=SpellName(id);if s then n[#n+1]=s end end
    if #n==0 and e.name then n[1]=e.name end
    nameCache[e.key]=n
    return n
end
HA.Names=Names
-- Fills st from an aura table (st reused: no table per read).
local function Pack(a,st)
    st.active=true
    st.expires=Num(a.expirationTime) and a.expirationTime>0 and a.expirationTime or nil
    st.duration=Num(a.duration) and a.duration>0 and a.duration or nil
    local n=Num(a.applications) and a.applications or 0
    if n<=0 and Num(a.charges) then n=a.charges end
    st.stacks=n>0 and n or nil
    st.icon=(Num(a.icon) or Str(a.icon)) and a.icon or nil
    st.spellId=Num(a.spellId) and a.spellId or nil
    st.cast=nil
    return st
end
local function Inactive(st)
    st.active=false;st.expires,st.duration,st.stacks,st.icon,st.spellId,st.cast=nil,nil,nil,nil,nil,nil
    return st
end
-- R3-5 (/fdk all, live 70338): in combat the client restricts auras for addon code. A by-name read
-- then returns nothing for a restricted aura (RequiresNonSecretAura), so nothing is "unknown", not
-- "inactive", while C_Secrets.ShouldAurasBeSecret() holds, unless every counted spell of the entry
-- is flagged readable (ShouldSpellAuraBeSecret). No C_Secrets: no restriction.
-- F4.H3 LW-1: the counted spells of a proc entry are its proc aura IDs (e.procs), not the excluded
-- passive. withPassive: the passive shares the proc's name, so a hidden passive could hide a by-name
-- answer; an empty read is trusted only when the passive is flagged readable too.
local function AuraHidden(e,withPassive)
    local S=C_Secrets
    if not Tbl(S) or type(S.ShouldAurasBeSecret)~='function' or Read(S.ShouldAurasBeSecret)==false then return false end
    local one,checked=S.ShouldSpellAuraBeSecret,false
    if type(one)~='function' then return true end
    local procs,exclude=e.procs,e.exclude
    if procs then
        for i=1,#procs do if Read(one,procs[i])~=false then return true end end
        checked=#procs>0
        if withPassive and exclude then for id in pairs(exclude) do if Read(one,id)~=false then return true end end end
    else
        for _,id in ipairs(e.ids) do
            if not (exclude and exclude[id]) then
                if Read(one,id)~=false then return true end
                checked=true
            end
        end
    end
    return not checked
end
HA.AuraHidden=AuraHidden
-- A second aura of one of these names that is not the excluded passive (one pass, no pcall per index).
-- R3-5: a by-index read raises an error in combat on a restricted aura; hiddenAt
-- (C_Secrets.ShouldUnitAuraIndexBeSecret) names those slots, which stay unread and leave the
-- answer unknown unless a readable slot holds the aura. LW-1: when every proc ID is flagged
-- readable (procsReadable), a hidden slot cannot hold the proc, so the answer is "not there".
-- RP-03 (readiness F1-B6 PERF): the walk is one bounded scan per filter, shared by every passive entry
-- of one Refresh (one UNIT_AURA), instead of one walk per entry. A scan keeps per slot: hidden, or the
-- aura table the client built; and why it stopped ('end': an empty slot or slot 40; 'unknown': a secret
-- answer or an error). Its tables are made once per filter and reused (no allocation per event).
-- Outside a Refresh (another element asking through HA.Read) each read scans afresh, as before.
local scans,scanGen,sharing={},0,false
local function Walk(sc,byIndex,unit,filter,hiddenAt)
    local hid,aur=sc.hidden,sc.aura
    for i=1,40 do
        local hidden=hiddenAt and hiddenAt(unit,i,filter)
        if hiddenAt and not (Plain(hidden) and hidden==false) then hid[i]=true;aur[i]=false;sc.n=i
        else
            local a=byIndex(unit,i,filter)
            if not Plain(a) then return end -- stop stays 'unknown'
            if type(a)~='table' then break end
            hid[i]=false;aur[i]=a;sc.n=i
        end
    end
    sc.stop='end'
end
local function Scan(byIndex,unit,filter,hiddenAt)
    local sc=scans[filter]
    if not sc then sc={hidden={},aura={},n=0};scans[filter]=sc end
    if sharing and sc.gen==scanGen and sc.unit==unit and sc.byIndex==byIndex and sc.hiddenAt==hiddenAt then return sc end
    for i=1,sc.n do sc.aura[i]=false end
    sc.gen,sc.unit,sc.byIndex,sc.hiddenAt,sc.n,sc.stop=scanGen,unit,byIndex,hiddenAt,0,'unknown'
    pcall(Walk,sc,byIndex,unit,filter,hiddenAt) -- an error leaves stop 'unknown' after the slots read
    return sc
end
-- One entry's answer from a scan: the same result the per-entry walk gave (a matching readable slot
-- before the stop wins; then a secret or error stop is unknown; hidden slots are unknown unless every
-- proc ID is flagged readable).
local function SecondByName(sc,names,exclude,procsReadable)
    local unknown=false
    local hid,aur=sc.hidden,sc.aura
    for i=1,sc.n do
        if hid[i] then unknown=true
        else
            local a=aur[i]
            if Plain(a.name) and not (Num(a.spellId) and exclude[a.spellId]) then
                for j=1,#names do if a.name==names[j] then return a end end
            end
        end
    end
    if sc.stop~='end' then return nil end
    if unknown and not procsReadable then return nil end
    return false
end
HA.Scans=function() return scans end
-- Reads entry e into st. Returns st, or nil when unreadable (st untouched).
local function ReadInto(e,st)
    local names=Names(e)
    if #names==0 then return nil end
    local filter=AuraGet(e.key,'mine') and e.filterMine or e.filterAll
    local api=C_UnitAuras
    local get=api and api.GetAuraDataBySpellName
    if type(get)~='function' then return nil end
    local passive=false
    for _,name in ipairs(names) do
        local ok,a=pcall(get,e.unit,name,filter)
        if not ok or not Plain(a) then return nil end
        if type(a)=='table' then
            if not (e.exclude and Num(a.spellId) and e.exclude[a.spellId]) then return Pack(a,st) end
            passive=true -- the passive talent itself: a proc of the same name may sit behind it
        end
    end
    if passive and type(api.GetAuraDataByIndex)=='function' then
        local hiddenAt=C_Secrets and C_Secrets.ShouldUnitAuraIndexBeSecret
        local procsReadable=not AuraHidden(e)
        if type(hiddenAt)~='function' then hiddenAt=nil;if not procsReadable then return nil end end
        local ok,a=pcall(SecondByName,Scan(api.GetAuraDataByIndex,e.unit,filter,hiddenAt),names,e.exclude,e.procs~=nil and procsReadable)
        if not ok or a==nil then return nil end
        if a then return Pack(a,st) end
    elseif AuraHidden(e,true) then return nil end
    return Inactive(st)
end
HA.ReadInto=ReadInto
-- Returns {active=true, expires, duration, stacks, icon} / {active=false} / nil (unreadable).
function HA.Read(e)
    if type(e)=='string' then e=BY_KEY[e] end
    if not e then return nil end
    sharing=false -- a read outside a Refresh scans afresh
    return ReadInto(e,{})
end
-- true / false / nil (cannot tell).
function HA.Learned(e)
    if type(e)=='string' then e=BY_KEY[e] end
    if not e then return nil end
    local T=NS.HunterTalents
    if e.talent and T and type(T.Has)=='function' then
        local ok,v=pcall(T.Has,e.talent)
        if ok and (v==true or v==false) then return v end
    end
    local id=e.learn or (e.talent and T and type(T.list)=='table' and T.list[e.talent]) or (not e.talent and e.ids[1])
    if Num(id) then return Known(id) end
    return nil
end
-- Other elements may ask through this (true / false, and the state).
function NS.EllesmereHunterAuraActive(key)
    local st=HA.Read(key)
    return st and st.active or false,st
end

-------------------------------------------------------------------------------
-- Runtime state.
-------------------------------------------------------------------------------
local enabled,groupOn,holder,cfg=false,false,nil,nil
local icons,states,shown,items={}, {}, {}, {}
local NO_GLOW={}
local SAMPLE={active=true,expires=0,duration=10,stacks=3}
local combatFlag=nil
local previewUntil,previewToken=nil,0
local KEY,TICK_JOB='hunterAuras','hunterAuras.tick'
local function InCombat()
    if combatFlag~=nil then return combatFlag end
    return Read(_G.InCombatLockdown)==true
end
local function Font(fs,size)
    local path=Read(EUI.GetFontPath,'extras')
    fs:SetFont(Str(path) and path or 'Fonts\\FRIZQT__.TTF',size,'OUTLINE')
end
local POINTS={CENTER=true,TOP=true,BOTTOM=true,LEFT=true,RIGHT=true,TOPLEFT=true,TOPRIGHT=true,BOTTOMLEFT=true,BOTTOMRIGHT=true}
local function Position()
    if not holder then return end
    local p=Settings().position
    local valid=Tbl(p) and Str(p.point) and POINTS[p.point] and Str(p.relPoint) and POINTS[p.relPoint] and Num(p.x) and Num(p.y)
    holder:ClearAllPoints()
    holder:SetPoint(valid and p.point or 'CENTER',UIParent,valid and p.relPoint or 'CENTER',valid and p.x or 0,valid and p.y or -120)
end
HA.Position=Position
local function MakeIcon(parent)
    local f=CreateFrame('Frame',nil,parent)
    f:SetSize(32,32)
    f.icon=f:CreateTexture(nil,'ARTWORK');f.icon:SetAllPoints(f);f.icon:SetTexCoord(.08,.92,.08,.92)
    f.border=Read(EUI.MakeBorder,f,0,0,0,1)
    f.swipe=CreateFrame('Cooldown',nil,f,'CooldownFrameTemplate')
    f.swipe:ClearAllPoints();f.swipe:SetAllPoints(f)
    if f.swipe.SetHideCountdownNumbers then f.swipe:SetHideCountdownNumbers(true) end
    if f.swipe.SetReverse then f.swipe:SetReverse(true) end
    f.texts=CreateFrame('Frame',nil,f);f.texts:SetAllPoints(f)
    if f.texts.SetFrameLevel and f.GetFrameLevel then f.texts:SetFrameLevel((f:GetFrameLevel() or 1)+3) end
    f.timer=f.texts:CreateFontString(nil,'OVERLAY');Font(f.timer,12);f.timer:SetPoint('CENTER',f,'CENTER',0,0)
    f.stacks=f.texts:CreateFontString(nil,'OVERLAY');Font(f.stacks,11);f.stacks:SetPoint('BOTTOMRIGHT',f,'BOTTOMRIGHT',-1,2)
    f:SetScript('OnEnter',function(self)
        local e=self.entry
        if not (e and cfg and cfg.tooltip and GameTooltip) then return end
        GameTooltip:SetOwner(self,'ANCHOR_RIGHT')
        GameTooltip:SetText(e.label,1,1,1)
        if e.tip then GameTooltip:AddLine(e.tip,.8,.8,.8,true) end
        GameTooltip:Show()
    end)
    f:SetScript('OnLeave',function() if GameTooltip then GameTooltip:Hide() end end)
    return f
end
HA.MakeIcon=MakeIcon
local function Build()
    if holder then return end
    holder=CreateFrame('Frame','FHKEllesmereHunterAuras',UIParent)
    holder:SetSize(32,32);holder:SetFrameStrata('MEDIUM')
    if holder.EnableMouse then holder:EnableMouse(false) end
    Position()
    if EUI.MakeUnlockElement and EUI.RegisterUnlockElements then
        pcall(EUI.RegisterUnlockElements,EUI,{EUI.MakeUnlockElement({key='FHKEllesmereHunterAuras',label='Hunter Auras',group='Unit Frames',order=623,noResize=true,
            getFrame=function() return holder end,getSize=function() return holder:GetWidth(),holder:GetHeight() end,
            isHidden=function() return not groupOn end,
            savePos=function(_,point,relPoint,x,y)
                if Str(point) and POINTS[point] and Str(relPoint) and POINTS[relPoint] and Num(x) and Num(y) then Settings().position={point=point,relPoint=relPoint,x=x,y=y};Position() end
            end,
            loadPos=function() return Settings().position end,
            clearPos=function() Settings().position=nil;Position() end,applyPos=Position})},'ForeverRefinements')
    end
end
local function Icon(i)
    if not icons[i] then icons[i]=MakeIcon(holder) end
    return icons[i]
end
-- Timer text: minutes, whole seconds, tenths under 3 seconds.
function HA.TimeText(left)
    if not Num(left) or left<=0 then return '' end
    if left>=60 then return math.ceil(left/60)..'m' end
    if left>=3 then return tostring(math.ceil(left)) end
    return ('%.1f'):format(left)
end
-- P360-12: a number that changes exactly when HA.TimeText's text does (minutes negative, whole seconds,
-- the time itself under 3 s where tenths show; 0 for no text). The timer is redrawn only when it
-- changes, so the 0.1 s tick builds no string while the text stands.
local function TimerKey(left)
    if not Num(left) or left<=0 then return 0 end
    if left>=60 then return -math.ceil(left/60) end
    if left>=3 then return math.ceil(left) end
    return left
end
local function PaintTimer(f,left) -- left nil: no timer text
    local key=left and TimerKey(left) or 0
    if f.timerKey==key then return end
    f.timerKey=key
    f.timer:SetText(key==0 and '' or HA.TimeText(left))
end
local function IconTexture(e,st)
    local custom=AuraGet(e.key,'icon')
    if Num(custom) then local t=SpellIcon(custom);if t then return t end end
    if Str(custom) then return custom end
    if st and st.icon then return st.icon end
    for _,id in ipairs(e.ids) do local t=SpellIcon(id);if t then return t end end
    return 134400 -- the question mark icon
end
HA.IconTexture=IconTexture
-- Should this aura's icon show now? Returns 'active', 'missing' or nil.
function HA.Want(e,st,combat)
    if not HA.Shown(e.key) then return nil end
    if AuraGet(e.key,'combat') and not combat then return nil end
    local mode=AuraGet(e.key,'mode')
    if st and st.active then return mode~='missing' and 'active' or nil end
    if st and st.active==false and mode~='active' and HA.Learned(e)==true then return 'missing' end
    return nil
end
local function GlowOn(e,kind,st,now,combat)
    local when=AuraGet(e.key,'glowWhen')
    if when=='none' or (cfg and cfg.glowCombatOnly and not combat) then return false end
    if when=='active' then return kind=='active' end
    if when=='missing' then return kind=='missing' end
    if when=='low' then return kind=='active' and st and st.expires and st.expires-now<=AuraGet(e.key,'glowLow') or false end
    return false
end
HA.GlowOn=GlowOn
-- Paint one icon from an entry, its state and its kind ('active', 'missing' or 'sample').
local function PaintIcon(f,e,st,kind,now,combat,s)
    f.entry=e
    local size=AuraGet(e.key,'size');size=(Num(size) and size>0) and size or s.size
    f:SetSize(size,size)
    f.icon:SetTexture(IconTexture(e,st))
    local missing=kind=='missing'
    if f.icon.SetDesaturated then f.icon:SetDesaturated(missing and s.missingDesaturate or false) end
    f:SetAlpha(missing and s.missingAlpha/100 or 1)
    if NS.ApplyEllesmereIconStyle then NS.ApplyEllesmereIconStyle(f,NS.EllesmereIconStyle(s)) end
    if NS.ApplyEllesmereTextStyle then
        NS.ApplyEllesmereTextStyle(f.timer,NS.EllesmereTextStyle(s,'timer',12))
        NS.ApplyEllesmereTextStyle(f.stacks,NS.EllesmereTextStyle(s,'stacks',11))
    end
    local stacks=st and st.stacks
    f.stacks:SetText((AuraGet(e.key,'stacks') and Num(stacks) and stacks>=s.hideStacksBelow) and tostring(stacks) or '')
    local timed=st and st.expires and AuraGet(e.key,'timer')
    PaintTimer(f,timed and st.expires-now or nil)
    if s.swipe and st and st.expires and st.duration and not missing then f.swipe:SetCooldown(st.expires-st.duration,st.duration);f.swipe:Show()
    elseif f.swipe.Clear then f.swipe:Clear() end
    if f.EnableMouse then f:EnableMouse(s.tooltip==true) end
    local glow=kind=='sample' and AuraGet(e.key,'glowWhen')~='none' or GlowOn(e,kind,st,now,combat)
    -- Repaint the glow only on a change of aura, state or size (no signature string per paint, C28).
    if (f.glowSig~=e.key or f.glowOn~=glow or f.glowSize~=size) and NS.ApplyEllesmereGlow then
        f.glowSig,f.glowOn,f.glowSize=e.key,glow,size
        NS.ApplyEllesmereGlow(f,glow and HA.AuraSettings(e.key,true) or NO_GLOW,'glow',size,size,glow,'icon')
    end
    f:Show()
end
local function Tick() HA.Tick() end
local Sound
-- F4.H3 LW-2: an aura's end time is known, so a state past it is over, whether or not a read can
-- tell (in combat it often cannot): it turns inactive and the shown icon plays its fade sound.
-- Returns changed (a state ended) and pending (a tracked state still has an end time ahead).
-- Early consumption stays unknown until a readable answer.
function HA.ExpireStates(now)
    local changed,pending=false,false
    for i=1,#CATALOGUE do
        local e=CATALOGUE[i]
        local st=states[e.key]
        if st and st.active and st.expires then
            if st.expires<=now then
                Inactive(st);changed=true
                if groupOn and HA.Shown(e.key) then Sound(e,false) end
            elseif groupOn and HA.Shown(e.key) or e.key=='sniperShot' then pending=true end
        end
    end
    return changed,pending
end
-- The countdown on the kit's shared 0.1 s timer, only while a shown icon counts down.
local function Ticker(on)
    if on then if not NS.DriverHas(TICK_JOB) then NS.Driver(TICK_JOB,Tick,.1) end
    else NS.Driver(TICK_JOB,nil) end
end
HA.Ticking=function() return NS.DriverHas(TICK_JOB) end
local function Order(a,b)
    local oa,ob=AuraGet(a.e.key,'order'),AuraGet(b.e.key,'order')
    if oa~=ob then return oa<ob end
    return a.e.index<b.e.index
end
-- Adds one entry to the layout list, reusing its item table (C28). File level, so Layout builds no
-- closure per call (RF-CLASS-18, F4.RF-QW3).
local function Put(e,kind,st)
    local n=#shown+1
    local item=items[n] or {};items[n]=item
    item.e,item.kind,item.st=e,kind,st
    shown[n]=item
end
-- Lays out the icons that should show now.
function HA.Layout()
    if not enabled or not cfg then return end
    if not groupOn or not holder then
        if holder then holder:Hide() end
        Ticker(HA.SniperActive())
        return
    end
    local s=cfg
    local now,combat=Now(),InCombat()
    local _,pending=HA.ExpireStates(now)
    -- One list and one item per catalogue entry, reused on every layout (C28).
    local list=shown
    for i=#list,1,-1 do list[i]=nil end
    local preview=previewUntil and now<previewUntil
    if preview then
        for _,e in ipairs(CATALOGUE) do if HA.Shown(e.key) then Put(e,'sample') end end
        if #list==0 then for i=1,math.min(5,#CATALOGUE) do Put(CATALOGUE[i],'sample') end end
    else
        for _,e in ipairs(CATALOGUE) do
            local st=states[e.key]
            local kind=HA.Want(e,st,combat)
            if kind then Put(e,kind,st) end
        end
    end
    table.sort(list,Order)
    local vis=true
    if NS.EllesmereVisibility and not preview then vis=NS.EllesmereVisibility(s) end
    local gap,offset,cross=s.spacing,0,0
    local horizontal=s.orientation=='horizontal'
    local sign=s.grow=='reverse' and -1 or 1
    local anchor=horizontal and (sign>0 and 'LEFT' or 'RIGHT') or (sign>0 and 'TOP' or 'BOTTOM')
    local counting=false
    for i,item in ipairs(list) do
        local f=Icon(i)
        local st=item.st
        if item.kind=='sample' then st=SAMPLE;SAMPLE.expires=now+8 end
        PaintIcon(f,item.e,st,item.kind,now,combat,s)
        local size=f:GetWidth()
        f:ClearAllPoints()
        if horizontal then f:SetPoint(anchor,holder,anchor,sign*offset,0) else f:SetPoint(anchor,holder,anchor,0,-sign*offset) end
        offset=offset+size+gap;cross=math.max(cross,size)
        if st and st.expires and (AuraGet(item.e.key,'timer') or AuraGet(item.e.key,'glowWhen')=='low') then counting=true end
    end
    for i=#list+1,#icons do
        local f=icons[i]
        if f.glowSig and NS.ApplyEllesmereGlow then NS.ApplyEllesmereGlow(f,NO_GLOW,'glow',1,1,false) end
        f.glowSig=nil;f.entry=nil;f:Hide()
    end
    local long=math.max(s.size,offset-gap)
    cross=math.max(cross,s.size)
    holder:SetSize(horizontal and long or cross,horizontal and cross or long)
    holder:SetFrameStrata(s.strata)
    local alpha=s.alpha/100
    if vis==false then holder:Hide()
    else
        holder:SetAlpha(vis=='mouseover' and (holder.IsMouseOver and holder:IsMouseOver() and alpha or 0) or alpha)
        holder:SetShown(#list>0)
    end
    if HA.SniperActive() then counting=true end
    -- LW-2: the countdown also runs while a shown aura has an end time ahead, to end it on time.
    Ticker(counting and #list>0 or pending or HA.SniperActive())
end
function HA.Tick()
    if not enabled then Ticker(false);return end
    local now,combat=Now(),InCombat()
    local changed,any=HA.ExpireStates(now)
    if changed then
        HA.Layout()
        if sniperLive then NS.PaintEllesmereSniperShots() end
        return
    end
    for i,item in ipairs(shown) do
        local f=icons[i]
        local st=item.kind=='sample' and nil or item.st
        if f and st and st.expires then
            any=true
            PaintTimer(f,AuraGet(item.e.key,'timer') and st.expires-now or nil)
            if AuraGet(item.e.key,'glowWhen')=='low' then
                local glow=GlowOn(item.e,item.kind,st,now,combat)
                local w=f:GetWidth()
                if (f.glowSig~=item.e.key or f.glowOn~=glow or f.glowSize~=w) and NS.ApplyEllesmereGlow then
                    f.glowSig,f.glowOn,f.glowSize=item.e.key,glow,w
                    NS.ApplyEllesmereGlow(f,HA.AuraSettings(item.e.key,true),'glow',w,f:GetHeight(),glow,'icon')
                end
            end
        end
    end
    if HA.SniperActive() then any=true;NS.PaintEllesmereSniperShots(true) end
    if not any and not (previewUntil and now<previewUntil) then Ticker(false) end
end

-------------------------------------------------------------------------------
-- Sounds on gain and fade (shown auras only; never on a target or pet change).
-------------------------------------------------------------------------------
function Sound(e,gained) -- the local declared above HA.ExpireStates
    local choice=AuraGet(e.key,gained and 'soundGain' or 'soundFade')
    if choice=='none' or not ValidSound(choice) then return end
    if NS.PlayEllesmereCueSound then NS.PlayEllesmereCueSound(choice,'aura:'..e.key..(gained and ':gain' or ':fade')) end
end
HA.Sound=Sound
-------------------------------------------------------------------------------
-- Sniper Shot shots left (coverage gap 4): from the buff's stacks or charges when the client
-- gives them, else 3 minus the Shots cast since it was gained. PROBE (E3): which it is.
-- F4.H3 LW-3: while auras are restricted (combat, R3-5) the buff cannot be read, but the player's own
-- casts can (B3-18: 433 casts, 0 secret; the Aspect Element does the same, AspectBar.lua). A Sniper
-- Shot cast success (any rank) is then the gain: active for its known 10 s, 3 Shots, ended early when
-- the 3 are cast. The next readable aura answer replaces it.
-------------------------------------------------------------------------------
local SHOT_IDS={3044,19434,2643,5116,19503,20736,19801,1310687,1310785}
local SNIPER_IDS={[1310687]=true,[1310785]=true,[1310786]=true}
local SNIPER_DURATION,SNIPER_SHOTS=10,3
local shotNames
local sniperGainedAt,sniperUsed=nil,0
local function ShotNames()
    if shotNames then return shotNames end
    shotNames={}
    for _,id in ipairs(SHOT_IDS) do local n=SpellName(id);if n then shotNames[n]=id end end
    return shotNames
end
function HA.SniperShots()
    local st=states.sniperShot
    if not (st and st.active) then return nil end
    if st.expires and st.expires<=Now() then Inactive(st);return nil end
    local left=Num(st.stacks) and st.stacks or math.max(0,SNIPER_SHOTS-sniperUsed)
    return left,st.expires
end
function HA.SniperActive()
    local st=states.sniperShot
    return enabled and sniperLive and st and st.active or false
end
function HA.SniperLive() return sniperLive end
function HA.OnShotCast(spellID)
    if not Num(spellID) or not sniperGainedAt then return end
    local name=SpellName(spellID)
    -- The Sniper Shot cast itself applies the buff: it is not one of the 3.
    if name and ShotNames()[name] and not SNIPER_IDS[spellID] and Now()-sniperGainedAt>.2 then
        sniperUsed=sniperUsed+1
        local st=states.sniperShot
        if st and st.cast then
            if sniperUsed>=SNIPER_SHOTS then Inactive(st) else st.stacks=SNIPER_SHOTS-sniperUsed end
            return true
        end
    end
end
-- The cast as the gain while the buff is unreadable (stacks = the shots left, counted down by
-- HA.OnShotCast above). Returns true when the state changed.
function HA.OnSniperCast(spellID)
    if not (sniperTrack and Num(spellID) and SNIPER_IDS[spellID]) then return false end
    local e=BY_KEY.sniperShot
    if not AuraHidden(e) then return false end -- readable: the aura read (UNIT_AURA) is the answer
    local st=states.sniperShot
    if not st then st={};states.sniperShot=st end
    local now,before=Now(),st.active
    st.active,st.expires,st.duration,st.stacks,st.icon,st.spellId,st.cast=true,now+SNIPER_DURATION,SNIPER_DURATION,SNIPER_SHOTS,nil,spellID,true
    sniperGainedAt,sniperUsed=now,0
    if not before and groupOn and HA.Shown(e.key) then Sound(e,true) end
    return true
end
-- For the range bonus (RangeBackend.lua): tracked, active (shots left), shots left. Not tracked: false.
function NS.EllesmereSniperShotState()
    if not (enabled and sniperTrack) then return false end
    local left=HA.SniperShots()
    return true,left~=nil and left>0,left
end
local sniperHost,sniperText
local sniperPreviewUntil,sniperPreviewToken=nil,0
-- RP-07 (readiness F1-B6 PERF): what the last paint showed. The 0.1 s tick (tick true) repaints only when the
-- shots left or the displayed time changes; every other caller (sync, events, preview) paints in full.
local paintedLeft,paintedTime=nil,nil
function NS.PaintEllesmereSniperShots(tick)
    local range=rawget(_G,'FHKEllesmereRange')
    local left,expires
    local r=RangeSettings()
    if enabled and sniperLive and r.sniperShots==true and Class()=='HUNTER' then left,expires=HA.SniperShots() end
    -- The eye: a sample (3 shots, 10 seconds) while the toggle is on, talent or not.
    if sniperPreviewUntil and Now()<sniperPreviewUntil and r.sniperShots==true then left,expires=3,Now()+10 end
    if not range then return end
    local t=left and Num(expires) and HA.TimeText(expires-Now()) or ''
    if tick==true and sniperHost and left==paintedLeft and t==paintedTime then return end
    if not sniperHost then
        if not left then return end
        sniperHost=CreateFrame('Frame',nil,range);sniperHost:SetAllPoints(range)
        if sniperHost.SetFrameLevel and range.GetFrameLevel then sniperHost:SetFrameLevel((range:GetFrameLevel() or 1)+2) end
        sniperText=sniperHost:CreateFontString(nil,'OVERLAY');Font(sniperText,11)
        sniperText:SetPoint('BOTTOM',range,'TOP',0,2)
    end
    if NS.ApplyEllesmereTextStyle then NS.ApplyEllesmereTextStyle(sniperText,NS.EllesmereTextStyle(r,'sniper',11)) end
    -- Its Colours token (Sniper Shot Color); the text style's Custom / Class Color wins over it.
    local c=NS.Colours and (NS.Colours.sniperShot or NS.Colours.shoot) or {.25,.84,.66}
    if left then
        sniperText:SetText('Sniper '..left..(t~='' and (' - '..t) or ''))
        sniperText:SetTextColor(c[1],c[2],c[3],1)
        sniperHost:SetAlpha((Num(r.sniperAlpha) and r.sniperAlpha>=10 and r.sniperAlpha<=100 and r.sniperAlpha or 100)/100)
        sniperHost:Show()
    else sniperText:SetText('');sniperHost:Hide() end
    local w,h=range.GetWidth and range:GetWidth() or 260,range.GetHeight and range:GetHeight() or 22
    if NS.ApplyEllesmereGlow then NS.ApplyEllesmereGlow(sniperHost,r,'sniperGlow',w,h,left~=nil and left>0,'bar',{r=c[1],g=c[2],b=c[3]}) end
    paintedLeft,paintedTime=left,t
end
-- The eye (parity agent Q): the range indicator's own preview plus a sample count for 5 seconds.
-- A changed option (the sync) or the eye ends it.
function NS.PreviewEllesmereSniperShots()
    if not SniperOn() or Class()~='HUNTER' then return end
    sniperPreviewToken=sniperPreviewToken+1;local token=sniperPreviewToken
    sniperPreviewUntil=Now()+5
    if NS.SetEllesmerePreviewScenario then NS.SetEllesmerePreviewScenario('inrange') end
    NS.PaintEllesmereSniperShots()
    if C_Timer and C_Timer.After then C_Timer.After(5.05,function() if token==sniperPreviewToken then NS.EndEllesmereSniperPreview() end end) end
end
function NS.EndEllesmereSniperPreview()
    if not sniperPreviewUntil then return end
    sniperPreviewUntil=nil;sniperPreviewToken=sniperPreviewToken+1
    if NS.SetEllesmerePreviewScenario then NS.SetEllesmerePreviewScenario(nil) end
    NS.PaintEllesmereSniperShots()
end

-------------------------------------------------------------------------------
-- Events (Bootstrap kit hub, key 'hunterAuras'): the player's auras, combat and the spellbook,
-- only while an aura or the Sniper Shot count is shown.
-------------------------------------------------------------------------------
local function AnyShown()
    for _,e in ipairs(CATALOGUE) do if HA.Shown(e.key) then return true end end
    return false
end
-- Re-reads the shown auras into their reused state tables; silent skips the gain and fade sounds.
-- A spare state table for an entry with none yet: kept while its read is unknown, so an unknown read
-- allocates nothing (RP-03); replaced only when an entry takes it.
local spare={}
function HA.Refresh(silent)
    scanGen=scanGen+1;sharing=true -- RP-03: one scan per filter for this pass
    for _,e in ipairs(CATALOGUE) do
        if (groupOn and HA.Shown(e.key)) or (e.key=='sniperShot' and sniperTrack) then
            local was=states[e.key]
            local before=was and was.active
            local st=ReadInto(e,was or spare)
            if st then
                if st==spare then spare={} end
                if e.key=='sniperShot' and st.active and not before then sniperGainedAt,sniperUsed=Now(),0 end
                if not silent and groupOn and HA.Shown(e.key) and before~=nil and before~=st.active then Sound(e,st.active) end
                states[e.key]=st
            end
        end
    end
    sharing=false
end
function HA.OnEvent(_,event,unit,_,spellID)
    if event=='PLAYER_REGEN_DISABLED' then combatFlag=true elseif event=='PLAYER_REGEN_ENABLED' then combatFlag=false end
    if event=='UNIT_AURA' then
        if not (Plain(unit) and unit=='player') then return end
        HA.Refresh()
        if sniperLive then NS.PaintEllesmereSniperShots() end
    elseif event=='UNIT_SPELLCAST_SUCCEEDED' then
        if Plain(unit) and unit=='player' then
            local gained=HA.OnSniperCast(spellID)
            local used=HA.OnShotCast(spellID)
            NS.PaintEllesmereSniperShots()
            if not (gained or used) then return end -- a changed state lays out (icon, countdown job)
        else return end
    elseif event=='PLAYER_REGEN_ENABLED' then
        -- Combat over: re-read once, so a state kept or derived while auras were restricted is replaced.
        HA.Refresh()
        if sniperLive then NS.PaintEllesmereSniperShots() end
    elseif event=='SPELLS_CHANGED' or event=='PLAYER_ENTERING_WORLD' then
        nameCache={};shotNames=nil
        HA.Refresh(true)
    end
    HA.Layout()
end
-- The hub calls fn(event, ...): the same handler without the frame argument.
local function OnHub(event,...) HA.OnEvent(nil,event,...) end
local visRegistered,mouseoverRegistered=false,false
local function ClearStates()
    for k in pairs(states) do states[k]=nil end
    for i=#shown,1,-1 do shown[i]=nil end
end
function NS.SyncEllesmereHunterAuras()
    local s=Settings()
    cfg=s
    nameCache={};shotNames=nil
    if previewUntil then previewUntil=nil;previewToken=previewToken+1 end
    NS.OffAll(KEY)
    local hunter=Class()=='HUNTER'
    groupOn=s.enabled==true and hunter
    if sniperPreviewUntil then sniperPreviewUntil=nil;sniperPreviewToken=sniperPreviewToken+1;if NS.SetEllesmerePreviewScenario then NS.SetEllesmerePreviewScenario(nil) end end
    -- PERF note (readiness F1-B6): the casts are heard only with Sniper Shot learned, for the count and the icon alike.
    sniperKnown=hunter and (SniperOn() or (groupOn and AuraGet('sniperShot','show')==true)) and HA.Learned('sniperShot')==true
    sniperLive=sniperKnown and SniperOn()
    sniperTrack=sniperKnown
    enabled=hunter and (groupOn or sniperLive)
    if not enabled then
        Ticker(false)
        if holder then
            for _,f in ipairs(icons) do
                if f.glowSig and NS.ApplyEllesmereGlow then NS.ApplyEllesmereGlow(f,NO_GLOW,'glow',1,1,false) end
                f.glowSig=nil;f:Hide()
            end
            holder:Hide()
        end
        ClearStates()
        NS.PaintEllesmereSniperShots()
        return
    end
    combatFlag=nil
    if groupOn then Build() elseif holder then holder:Hide() end
    for _,event in ipairs({'PLAYER_ENTERING_WORLD','PLAYER_REGEN_ENABLED','PLAYER_REGEN_DISABLED','SPELLS_CHANGED'}) do NS.On(event,KEY,OnHub) end
    if (groupOn and AnyShown()) or sniperLive then NS.On('UNIT_AURA',KEY,OnHub,'player') end
    if sniperTrack then NS.On('UNIT_SPELLCAST_SUCCEEDED',KEY,OnHub,'player') end
    -- Ellesmere's visibility dispatcher re-runs the layout on its own state edges (public API).
    if groupOn and not visRegistered and type(EUI.RegisterVisibilityUpdater)=='function' then
        visRegistered=true;EUI.RegisterVisibilityUpdater(function() if enabled then HA.Layout() end end)
    end
    if groupOn and not mouseoverRegistered and type(EUI.RegisterMouseoverTarget)=='function' and NS.EllesmereVisibility and NS.EllesmereVisibility(s)=='mouseover' then
        mouseoverRegistered=true
        EUI.RegisterMouseoverTarget(holder,function() return groupOn and cfg and NS.EllesmereVisibility(cfg)=='mouseover' end,
            function() return cfg and cfg.alpha/100 or 1 end)
    end
    for _,f in ipairs(icons) do f.glowSig=nil end
    if holder and not groupOn then holder:Hide() end
    ClearStates()
    HA.Refresh(true)
    Position();HA.Layout();NS.PaintEllesmereSniperShots()
end
-- A talent change can open or close the Sniper Shot gate: re-sync then (a table lookup otherwise).
if NS.HunterTalents and NS.HunterTalents.OnChange then NS.HunterTalents.OnChange(function()
    if Class()=='HUNTER' and (SniperOn() or (groupOn and AuraGet('sniperShot','show')==true)) and (HA.Learned('sniperShot')==true)~=sniperKnown then NS.SyncEllesmereHunterAuras()
    elseif enabled then HA.Layout() end
end) end
function HA.State() return {holder=holder,icons=icons,shown=shown,states=states,enabled=enabled,groupOn=groupOn,key=KEY} end

-- Preview (eye): every shown aura (or the first five) as samples for 3 seconds. A changed
-- option ends it (the sync above), and it never brings back a group that was turned off.
function NS.PreviewEllesmereHunterAuras()
    if not groupOn then return end
    previewUntil=Now()+3;previewToken=previewToken+1
    local token=previewToken
    HA.Layout()
    if C_Timer and C_Timer.After then C_Timer.After(3.05,function()
        if token~=previewToken then return end
        previewUntil=nil;if enabled then HA.Layout() end
    end) end
end
function NS.EndEllesmereHunterAuraPreview()
    if not previewUntil then return end
    previewUntil=nil;previewToken=previewToken+1
    if enabled then HA.Layout() end
end
-- Live page preview (Hunter > Auras header): the group as configured, with sample data.
-- Returns the height, the width and the box; box.Repaint() repaints in place and returns the
-- height (agent T, 2026-10-07: the tab header draws it and repaints it
-- on every page refresh). Alone (embedded not set) it registers its own page refresh.
-- Click-to-scroll (G-NEW-7 5.3): the icons (dimmed while off) lead to the group's master row.
local PREVIEW_MAP={hunterAuras={'HUNTER AURAS','Hunter Auras'}}
-- FDK-7 (batch-2 /fdk all B2-5): one box and one icon pool for every build. A page rebuild hands the
-- builder a new host frame (the side-by-side header makes a new cell; Ellesmere detaches a header's
-- children before it rebuilds it, cf. RU-01), so the box moves to the newest host instead of a new box
-- and five new icons being made per rebuild.
local pvBox,pvPool,pvHost,pvLimit,pvOwner,pvW=nil,{},nil,600,nil,1
local function PvPaint()
    local box,pool,owner=pvBox,pvPool,pvOwner
    if not box then return 0 end
    if owner then NS.PreviewPaintBegin(owner,pvHost) end
    local s=Settings()
    local list={}
    for _,e in ipairs(CATALOGUE) do if HA.Shown(e.key) then list[#list+1]=e end end
    if #list==0 then for i=1,math.min(5,#CATALOGUE) do list[i]=CATALOGUE[i] end end
    local now=Now()
    local x,maxH,n=0,0,0
    for i,e in ipairs(list) do
        local f=pool[i] or MakeIcon(box);pool[i]=f
        SAMPLE.expires=now+8;PaintIcon(f,e,SAMPLE,'sample',now,true,s)
        local size=f:GetWidth()
        if x+size>pvLimit and i>1 then break end
        n=i
        f:ClearAllPoints();f:SetPoint('LEFT',box,'LEFT',x,0)
        x=x+size+s.spacing;maxH=math.max(maxH,size)
    end
    for i=n+1,#pool do
        local f=pool[i]
        if f.glowSig and NS.ApplyEllesmereGlow then NS.ApplyEllesmereGlow(f,NO_GLOW,'glow',1,1,false) end
        f.glowSig=nil;f:Hide()
    end
    pvW=math.max(1,x-s.spacing)
    box:SetSize(pvW,math.max(1,maxH))
    -- The group's Opacity; a group that is off reads as off.
    box:SetAlpha(s.alpha/100*(s.enabled and 1 or .4))
    if owner then NS.PreviewHit(owner,box,'hunterAuras');NS.PreviewPaintEnd(owner) end
    return maxH+20
end
function NS.BuildEllesmereHunterAuraPreview(header,width,embedded)
    if Prebuild() or type(header)~='table' then return 0 end
    local box=pvBox
    if not box then box=CreateFrame('Frame',nil,header);pvBox=box;box.Repaint=PvPaint
    elseif box:GetParent()~=header then box:SetParent(header) end
    box:Show()
    pvHost,pvLimit=header,Num(width) and width>0 and width-40 or 600
    pvOwner=NS.PreviewOwner and NS.PreviewOwner('hunterAuras','icons',PREVIEW_MAP)
    local h=PvPaint()
    box:ClearAllPoints();box:SetPoint('CENTER',header,'CENTER',0,0)
    if not embedded and type(EUI.RegisterWidgetRefresh)=='function' then pcall(EUI.RegisterWidgetRefresh,function() pcall(PvPaint) end) end
    return h,pvW,box
end

-------------------------------------------------------------------------------
-- Options: Hunter > Auras (HUNTER AURAS, AURA ICON LOOK, AURA SETTINGS). The group's ICON DISPLAY and EXTRAS rows, then an
-- aura picker with the picked aura's own rows (Ellesmere's Unit Frames picker pattern) and
-- "Apply to: All | Multiple" on the shared settings (EllesmereUI.BuildSyncIcon).
-------------------------------------------------------------------------------
-- The picked aura is options state for this character (rawset: not a profile key).
local function Picked()
    local db=FHKEllesmereDB
    local k=Tbl(db) and rawget(db,'hunterAuraPicked')
    return (Str(k) and BY_KEY[k]) and k or CATALOGUE[1].key
end
-- F2.FDK16-2 (selftest, /fdk all 2026-10-16): "Choose Aura..." ('none') clears the pick again, back to the group rows.
local function SetPicked(k)
    if not Tbl(FHKEllesmereDB) then return end
    if BY_KEY[k] then rawset(FHKEllesmereDB,'hunterAuraPicked',k) elseif k=='none' then rawset(FHKEllesmereDB,'hunterAuraPicked',nil) end
end
-- The aura the player picked, or nil before the first pick (agent T, 2026-10-07: the per-aura
-- rows wait for a pick, so the Auras tab opens on the group settings only).
local function PickedOrNil()
    local db=FHKEllesmereDB
    local k=Tbl(db) and rawget(db,'hunterAuraPicked')
    return (Str(k) and BY_KEY[k]) and k or nil
end
HA.Picked,HA.SetPicked,HA.PickedOrNil=Picked,SetPicked,PickedOrNil
local UNIT_LABEL={player='You',target='Target',pet='Pet'}
local function PickValues()
    local values,order={},{}
    for _,e in ipairs(CATALOGUE) do values[e.key]=e.label..' ('..UNIT_LABEL[e.unit]..')';order[#order+1]=e.key end
    values._menuOpts={searchable=true,maxHeight=420}
    return values,order
end
-- Copies one aura's settings onto another (its priority stays).
function HA.CopySettings(from,to)
    local src=HA.AuraSettings(from,false)
    local dst=HA.AuraSettings(to,true)
    if not dst then return end
    local order=dst.order
    for k in pairs(dst) do dst[k]=nil end
    if src then for k,v in pairs(src) do if k~='order' then dst[k]=type(v)=='table' and {unpack(v)} or v end end end
    dst.order=order
end
local function UnitKeys(unit)
    local keys,labels={},{}
    for _,e in ipairs(CATALOGUE) do if e.unit==unit then keys[#keys+1]=e.key;labels[e.key]=e.label end end
    return keys,labels
end
-- Section Resets (H-41, F5.N34b): one per section, confirmed, alone on the section's last row; each keeps
-- which features are on and the group position (VA-6, N34).
local function SectionReset(name,fn,tip,keeps)
    local r=NS.EllesmereSectionReset and NS.EllesmereSectionReset(name,fn,tip,keeps) or {type='button',text='Reset '..name,tooltip=tip,onClick=fn,resetKeeps=keeps}
    r.solo=true
    return r
end
local LOOK_KEYS={'borderSize','borderColor','iconZoom','edgeSize','borderStyle','iconAlpha','iconStrata','iconTooltip'}
-- HUNTER AURAS: the group keys of DEFAULTS but the switches (AGENTS P4, F4.R360-RESETS), and the visibility row's keys
-- (vis*).
local GROUP_SWITCHES={enabled=true,swipe=true,tooltip=true,glowCombatOnly=true}
function HA.ResetGroup()
    local s=Settings()
    local drop={}
    for k in pairs(s) do if type(k)=='string' and ((DEFAULTS[k]~=nil and not GROUP_SWITCHES[k]) or k:find('^vis')) then drop[#drop+1]=k end end
    for _,k in ipairs(drop) do s[k]=nil end
    NS.InvalidateSettings('hunterAuras');NS.SyncEllesmereHunterAuras()
end
-- AURA ICON LOOK: the icon kit's keys and the timer and stacks text styles.
function HA.ResetLook()
    local s=Settings()
    for _,k in ipairs(LOOK_KEYS) do s[k]=nil end
    if Tbl(s.texts) then s.texts.timer,s.texts.stacks=nil,nil end
    NS.InvalidateSettings('hunterAuras');NS.SyncEllesmereHunterAuras()
end
-- AURA PICKER: the picked aura's entry back to its defaults; Show This Aura stays (H41R-3).
function HA.ResetAura(key)
    local s=Settings()
    if not BY_KEY[key] or not Tbl(s.auras) then return end
    local a=s.auras[key]
    local show=Tbl(a) and a.show or nil
    s.auras[key]=show~=nil and {show=show} or nil
    NS.SyncEllesmereHunterAuras()
end
-- part (agent T, 2026-10-07; player: "Aura seems busy"): 'group' (the toggle, display and
-- extras), 'look' (icon border, zoom and texts) or 'aura' (the picker and the picked aura's rows),
-- each its own section on Hunter > Auras; nil builds all three in that order.
function NS.AddEllesmereHunterAuraOptions(Row,part)
    local class=Class()
    if class~=nil and class~='HUNTER' then return end
    local function Want(p) return part==nil or part==p end
    local function Sync() NS.SyncEllesmereHunterAuras() end
    local function Off() return not Settings().enabled end
    local function SetGroup(k,v)
        if LIMITS[k] then if not Num(v) or v<LIMITS[k][1] or v>LIMITS[k][2] then return end
        elseif CHOICES[k] then if not Str(v) or not CHOICES[k][v] then return end
        elseif type(DEFAULTS[k])=='boolean' then if type(v)~='boolean' then return end end
        Settings()[k]=v;Sync()
    end
    local why='Hunter Auras'
    local function GToggle(text,k,tip) return {type='toggle',text=text,tooltip=tip,disabled=Off,disabledTooltip=why,getValue=function() return Settings()[k] end,setValue=function(v) SetGroup(k,v) end} end
    local function GSlider(text,k,step,tip) local l=LIMITS[k];return {type='slider',text=text,min=l[1],max=l[2],step=step,tooltip=tip,disabled=Off,disabledTooltip=why,getValue=function() return Settings()[k] end,setValue=function(v) SetGroup(k,v) end} end
    local function GDrop(text,k,values,order,tip) return {type='dropdown',text=text,values=values,order=order,tooltip=tip,disabled=Off,disabledTooltip=why,getValue=function() return Settings()[k] end,setValue=function(v) SetGroup(k,v) end} end
    local element={type='toggle',text='Hunter Auras',
        tooltip='Icons for the Forever hunter procs and talent buffs you pick below, each with its own icon, glow, sound and timer, and a cue while a learned talent buff is missing. Your other buffs are on Ellesmere\'s Player Aura Bars, your debuffs on the target frame and nameplates, your pet\'s auras under Pet Auras. Move the group in Unlock Mode (Hunter Auras).',
        getValue=function() return Settings().enabled end,
        setValue=NS.EllesmereSectionToggle and NS.EllesmereSectionToggle(function(v) SetGroup('enabled',v==true) end) or function(v) SetGroup('enabled',v==true) end}
    element.preview={tip='Preview the aura icons',show=NS.PreviewEllesmereHunterAuras,hide=NS.EndEllesmereHunterAuraPreview,duration=3,disabled=Off,disabledTooltip=why}
    if Want('group') then Row(element,Blank()) end
    if not Settings().enabled and not Prebuild() then return end
    if Want('group') then
        -- ICON DISPLAY. Visibility is Ellesmere's own checklist row (RenderSection swaps a left half).
        local vis=NS.EllesmereVisibilityRow and NS.EllesmereVisibilityRow('Hunter Auras',Settings,Sync,{disabled=Off,why=why,
            tooltip='When the aura icons show: always, in or out of combat, on mouseover, or never.'})
        Row(vis or GSlider('Icon Spacing','spacing',1,'Gap between aura icons, in pixels.'),
            GSlider('Icon Size','size',1,'Width and height of each aura icon, in pixels. An aura can override it.'))
        Row(vis and GSlider('Icon Spacing','spacing',1,'Gap between aura icons, in pixels.') or Blank(),
            GDrop('Orientation','orientation',{horizontal='Horizontal',vertical='Vertical'},{'horizontal','vertical'},'Lay the icons out in a row or a column.'))
        Row(GDrop('Grow Direction','grow',{forward='Right / Down',reverse='Left / Up'},{'forward','reverse'},'Which way new icons are added from the group\'s anchor.'),
            GSlider('Hide Stacks Below','hideStacksBelow',1,'Stack counts under this number are not shown (2 hides a single stack).'))
        -- EXTRAS
        Row(GToggle('Show Duration Swipe','swipe','A clock swipe over each icon shows the time left.'),
            GToggle('Show Tooltip On Hover','tooltip','Hovering an icon names the aura. Off keeps the icons click-through.'))
        Row(GDrop('Hunter Aura Strata','strata',{LOW='Low',MEDIUM='Medium',HIGH='High',DIALOG='Dialog'},{'LOW','MEDIUM','HIGH','DIALOG'},'Which layer the icons draw on, above or below other frames.'),
            GToggle('Glows Only In Combat','glowCombatOnly','Aura glows show only while you are in combat.'))
        Row(GSlider('Hunter Aura Opacity %','alpha',5,'How opaque the aura icons are. 100 is fully solid.'),
            GSlider('Missing Opacity %','missingAlpha',5,'How opaque an icon is while its aura is missing.'))
        Row(GToggle('Gray Missing Auras','missingDesaturate','An aura shown while missing is grayed out.'),Blank())
        -- H-41 (F5.N34b): the section's one Reset, alone on its last row; the master, the look and the auras stay.
        Row(SectionReset('Hunter Auras',HA.ResetGroup,'Restores the group\'s display, visibility, opacity, strata and Gray Missing Auras. Hunter Auras, Show Duration Swipe, Show Tooltip On Hover and Glows Only In Combat stay on or off; the icon look, every aura and the position keep theirs.',
            {'Hunter Auras','Show Duration Swipe','Show Tooltip On Hover','Glows Only In Combat'}),Blank())
    end
    if Want('look') then
        -- The look every aura icon shares: border, zoom, opacity and the timer and stack texts.
        if NS.EllesmereIconStyleRows then NS.EllesmereIconStyleRows(Row,'Hunter Aura',Settings,Sync,{disabled=Off,why=why}) end
        if NS.EllesmereTextStyleRow then
            Row(NS.EllesmereTextStyleRow('Aura Timer',Settings,'timer',12,Sync,{disabled=Off,why=why}),
                NS.EllesmereTextStyleRow('Aura Stacks',Settings,'stacks',11,Sync,{disabled=Off,why=why}))
        end
        Row(SectionReset('Aura Icon Look',HA.ResetLook,'Restores the aura icon border, zoom and the timer and stacks texts.',{}),Blank())
    end
    if not Want('aura') then return end
    -- The picked aura's own rows, once an aura is picked.
    local values,order=PickValues()
    local copyValues,copyOrder={none='Choose Aura...'},{'none'}
    for _,k in ipairs(order) do copyValues[k]=values[k];copyOrder[#copyOrder+1]=k end
    copyValues._menuOpts={searchable=true,maxHeight=420}
    values.none='Choose Aura...';table.insert(order,1,'none')
    local pick={type='dropdown',text='Aura',values=values,order=order,disabled=Off,disabledTooltip=why,
        tooltip='Pick an aura to set up. Its own settings then show below: show it, when, its icon, size, glow, sounds and texts.',
        getValue=function() return PickedOrNil() or 'none' end,
        setValue=NS.EllesmereSectionToggle and NS.EllesmereSectionToggle(function(v) SetPicked(v) end) or function(v) SetPicked(v) end}
    local function NoPick() return Off() or PickedOrNil()==nil end
    local copy={type='dropdown',text='Apply All Settings From',values=copyValues,order=copyOrder,disabled=NoPick,disabledTooltip=function() return Off() and why or 'Aura' end,
        tooltip='Copies every setting of the chosen aura onto the picked one (its priority stays).',
        getValue=function()
            local db=FHKEllesmereDB
            local k=Tbl(db) and rawget(db,'hunterAuraCopyFrom')
            return (Str(k) and BY_KEY[k]) and k or 'none'
        end,
        setValue=function(v)
            if not BY_KEY[v] then if Tbl(FHKEllesmereDB) then rawset(FHKEllesmereDB,'hunterAuraCopyFrom',nil) end return end
            if Tbl(FHKEllesmereDB) then rawset(FHKEllesmereDB,'hunterAuraCopyFrom',v) end
            if v~=Picked() then HA.CopySettings(v,Picked());Sync() end
        end}
    Row(pick,copy)
    if PickedOrNil()==nil and not Prebuild() then return end
    local key=Picked()
    local e=BY_KEY[key]
    local function A() return HA.AuraSettings(Picked(),true) end
    local function Get(k) return AuraGet(Picked(),k) end
    local function SetA(k,v)
        local a=A();if not a then return end
        if AURA_LIMITS[k] then if not Num(v) or v<AURA_LIMITS[k][1] or v>AURA_LIMITS[k][2] then return end
        elseif AURA_CHOICES[k] then if not Str(v) or not AURA_CHOICES[k][v] then return end
        elseif type(AURA_DEFAULTS[k])=='boolean' or k=='mine' then if type(v)~='boolean' then return end
        elseif k=='soundGain' or k=='soundFade' then if not ValidSound(v) then return end end
        a[k]=v;Sync()
    end
    -- G-NEW-33 (G33R-4): Sniper Shot's entry greys while the range block shows it (HA.SniperHome); the choice stays.
    local HOME='This option requires Sniper Shot Shots Left to be disabled'
    local function Home() return Picked()=='sniperShot' and HA.SniperHome() end
    local function ShowOff() return Off() or Home() end
    local function ShowWhy() return Off() and why or HOME end
    local function AuraOff() return ShowOff() or not Get('show') end
    local function AuraWhy() return ShowOff() and ShowWhy() or 'Show This Aura' end
    local auraTip=(e and e.tip or '')..(e and e.probe and (' To confirm in game: '..e.probe..'.') or '')
    local show={type='toggle',text='Show This Aura',tooltip='Shows the picked aura in the group. '..auraTip,disabled=ShowOff,disabledTooltip=ShowWhy,
        getValue=function() return Get('show') end,
        setValue=NS.EllesmereSectionToggle and NS.EllesmereSectionToggle(function(v) SetA('show',v==true) end) or function(v) SetA('show',v==true) end}
    local mode={type='dropdown',text='Show When',values={active='Active',missing='Missing',both='Active Or Missing'},order={'active','missing','both'},
        tooltip='Active: while the aura is up. Missing: while it is not (only once you know the spell, and for target or pet auras only with a living target or pet). Missing icons are grayed.',
        disabled=AuraOff,disabledTooltip=AuraWhy,getValue=function() return Get('mode') end,setValue=function(v) SetA('mode',v) end}
    Row(show,mode)
    if not Get('show') and not Prebuild() then return end
    Row({type='input',text='Custom Icon',tooltip='A spell ID (its icon) or a texture path. Empty uses the aura\'s own icon.',disabled=AuraOff,disabledTooltip=AuraWhy,
            getValue=function() local v=Get('icon');return v~=nil and tostring(v) or '' end,
            setValue=function(text)
                local a=A();if not a then return end
                if type(text)~='string' then return end
                text=text:gsub('^%s+',''):gsub('%s+$','')
                if text=='' then a.icon=nil elseif text:match('^%d+$') then a.icon=tonumber(text) else a.icon=text end
                Sync()
            end},
        {type='slider',text='Aura Icon Size',min=0,max=64,step=1,tooltip='This aura\'s icon size in pixels. 0 uses the group\'s Icon Size.',disabled=AuraOff,disabledTooltip=AuraWhy,
            getValue=function() return Get('size') end,setValue=function(v) SetA('size',v) end})
    local glowWhen={type='dropdown',text='Glow When',values={none='Never',active='While Active',missing='While Missing',low='Below Time Left'},order={'none','active','missing','low'},
        tooltip='When this icon glows. Below Time Left glows while the aura has less time left than the cog\'s seconds (a sting or Mark about to fall off).',
        disabled=AuraOff,disabledTooltip=AuraWhy,getValue=function() return Get('glowWhen') end,setValue=function(v) SetA('glowWhen',v) end}
    glowWhen.cog={title='Glow Time Left',disabled=function() return AuraOff() or Get('glowWhen')~='low' end,disabledTooltip='Glow When: Below Time Left',rows={
        {type='slider',label='Seconds Left',min=1,max=30,step=1,tooltip='Glow while the aura has this many seconds or fewer left.',get=function() return Get('glowLow') end,set=function(v) SetA('glowLow',v) end}}}
    local glowStyle=NS.EllesmereGlowRow and NS.EllesmereGlowRow('Aura',function() return HA.AuraSettings(Picked(),true) end,Sync,
        {prefix='glow',disabled=function() return AuraOff() or Get('glowWhen')=='none' end,why='Glow When'})
    if glowStyle then glowStyle.text='Aura Glow Style' end
    local glowRow=Row(glowWhen,glowStyle or Blank())
    local sv,so=SoundChoices()
    local gain={type='dropdown',text='Sound On Gain',values=sv,order=so,tooltip='Plays when this aura appears (never on a target or pet change).',
        disabled=AuraOff,disabledTooltip=AuraWhy,getValue=function() return Get('soundGain') end,setValue=function(v) SetA('soundGain',v) end}
    local fade={type='dropdown',text='Sound On Fade',values=sv,order=so,tooltip='Plays when this aura ends or is removed.',
        disabled=AuraOff,disabledTooltip=AuraWhy,getValue=function() return Get('soundFade') end,setValue=function(v) SetA('soundFade',v) end}
    local soundRow=Row(gain,fade)
    local timerRow=Row({type='toggle',text='Show Timer',tooltip='The time left on the icon.',disabled=AuraOff,disabledTooltip=AuraWhy,getValue=function() return Get('timer') end,setValue=function(v) SetA('timer',v==true) end},
        {type='toggle',text='Show Stacks',tooltip='The stack count on the icon (for Sniper Shot: the shots left).',disabled=AuraOff,disabledTooltip=AuraWhy,getValue=function() return Get('stacks') end,setValue=function(v) SetA('stacks',v==true) end})
    local combatRow=Row({type='toggle',text='Only In Combat',tooltip='This aura\'s icon shows only while you are in combat.',disabled=AuraOff,disabledTooltip=AuraWhy,getValue=function() return Get('combat') end,setValue=function(v) SetA('combat',v==true) end},
        {type='slider',text='Priority',min=1,max=99,step=1,tooltip='Icons are ordered by priority, lowest first.',disabled=AuraOff,disabledTooltip=AuraWhy,getValue=function() return Get('order') end,setValue=function(v) SetA('order',v) end})
    Row({type='toggle',text='Mine Only',tooltip='Counts only the aura you or your pet applied, not another player\'s.',disabled=AuraOff,disabledTooltip=AuraWhy,
            getValue=function() return Get('mine') end,setValue=function(v) SetA('mine',v==true) end},Blank())
    -- H-41 (H41R-3): the picked aura only (the picker shows one aura at a time); Show This Aura stays.
    Row(SectionReset('Picked Aura',function() HA.ResetAura(Picked()) end,'Restores the picked aura\'s settings to their defaults. Show This Aura stays on or off; other auras keep theirs.',{'Show This Aura'}),Blank())
    -- Apply to: All | Multiple, among the auras of the same unit (Ellesmere's public sync icon).
    if not Prebuild() and type(EUI.BuildSyncIcon)=='function' and e then
        local keys,labels=UnitKeys(e.unit)
        local function Attach(row,side,fields,label)
            local region=type(row)=='table' and row[side]
            if not region then return end
            local function Apply(list)
                local src=HA.AuraSettings(Picked(),true)
                for _,k in ipairs(list) do
                    if k~=Picked() and BY_KEY[k] then
                        local dst=HA.AuraSettings(k,true)
                        for _,f in ipairs(fields) do dst[f]=src[f] end
                    end
                end
                Sync();if EUI.RefreshPage then pcall(EUI.RefreshPage,EUI) end
            end
            pcall(EUI.BuildSyncIcon,{region=region,tooltip='Apply '..label..' to all '..UNIT_LABEL[e.unit]:lower()..' auras',
                isSynced=function()
                    for _,k in ipairs(keys) do for _,f in ipairs(fields) do if AuraGet(k,f)~=AuraGet(Picked(),f) then return false end end end
                    return true
                end,
                onClick=function() Apply(keys) end,
                multiApply={elementKeys=keys,elementLabels=labels,getCurrentKey=Picked,onApply=function(checked) Apply(type(checked)=='table' and checked or {}) end}})
        end
        Attach(glowRow,'_leftRegion',{'glowWhen','glowLow'},'Glow When')
        Attach(soundRow,'_leftRegion',{'soundGain'},'Sound On Gain')
        Attach(soundRow,'_rightRegion',{'soundFade'},'Sound On Fade')
        Attach(timerRow,'_leftRegion',{'timer'},'Show Timer')
        Attach(timerRow,'_rightRegion',{'stacks'},'Show Stacks')
        Attach(combatRow,'_leftRegion',{'combat'},'Only In Combat')
    end
end
-- Range Indicator rows (Resource Bars > RANGE INDICATOR), called by RangeIntegration's builder.
function NS.AddEllesmereSniperRangeRows(Row)
    local class=Class()
    if class~=nil and class~='HUNTER' then return end
    local function Sync() NS.SyncEllesmereHunterAuras() end
    local function Off() return not SniperOn() end
    local sniper={type='toggle',text='Sniper Shot Shots Left',
        tooltip='With the Sniper Shot talent: the shots left (3, 2, 1) and the seconds left above the range indicator while Sniper Shot\'s extra 10 yards are up.',
        getValue=function() return SniperOn() end,setValue=function(v) RangeSettings().sniperShots=v==true;Sync() end}
    -- Its Colours token as the inline swatch, and the eye (parity agent Q).
    if NS.EllesmereColorSwatch then
        local sw=NS.EllesmereColorSwatch('sniperShot','Sniper Shot Color')
        local put=sw.setValue
        sw.setValue=function(...) put(...);NS.PaintEllesmereSniperShots() end
        sniper.swatches={sw}
    end
    sniper.preview={tip='Preview the Sniper Shot count on the range indicator',duration=5,show=NS.PreviewEllesmereSniperShots,hide=NS.EndEllesmereSniperPreview,
        disabled=Off,disabledTooltip='Sniper Shot Shots Left'}
    local C=NS.Colours and NS.Colours.sniperShot or {.25,.84,.66}
    local glow=NS.EllesmereGlowRow and NS.EllesmereGlowRow('Sniper Shot',RangeSettings,Sync,{prefix='sniperGlow',host='bar',disabled=Off,why='Sniper Shot Shots Left',
        defaultColor={r=C[1],g=C[2],b=C[3]},
        tooltip='A glow on the range indicator while Sniper Shot is up. None by default. Its color starts as the Sniper Shot color.'})
    Row(sniper,glow or Blank())
    local alpha={type='slider',text='Sniper Shot Opacity',min=10,max=100,step=1,disabled=Off,disabledTooltip='Sniper Shot Shots Left',
        tooltip='How strong the Sniper Shot count is, in percent.',
        getValue=function() local v=RangeSettings().sniperAlpha;return Num(v) and v>=10 and v<=100 and v or 100 end,
        setValue=function(v) if Num(v) and v>=10 and v<=100 then RangeSettings().sniperAlpha=v;Sync() end end}
    -- "Sniper Text Color" (agent S, 2026-10-07): "Sniper Shot Text Color" was cut off beside its swatch, move and cog.
    if NS.EllesmereTextStyleRow then Row(NS.EllesmereTextStyleRow('Sniper',RangeSettings,'sniper',11,Sync,{disabled=Off,why='Sniper Shot Shots Left'}),alpha)
    else Row(alpha,Blank()) end
    -- LT-053 (F4.RR-14, RT-04): a confirmed section Reset, alone on its row, like every other Reset.
    Row(SectionReset('Sniper Shot',function()
            local s=RangeSettings()
            local drop={}
            for k in pairs(s) do if type(k)=='string' and k:sub(1,10)=='sniperGlow' then drop[#drop+1]=k end end
            for _,k in ipairs(drop) do s[k]=nil end
            s.sniperAlpha=nil
            if Tbl(s.texts) then s.texts.sniper=nil end
            local saved=FHKEllesmereDB.hunterColors
            if Tbl(saved) then saved.sniperShot=nil end
            if NS.ApplyEllesmereHunterColours then NS.ApplyEllesmereHunterColours() end
            RangeSettings();Sync()
        end,'Puts the Sniper Shot color, glow, text and opacity back to their defaults. Sniper Shot Shots Left stays on or off.',{'Sniper Shot Shots Left'}),Blank())
end

NS.On('PLAYER_LOGIN','hunterAuras.boot',function() NS.Off('PLAYER_LOGIN','hunterAuras.boot');NS.SyncEllesmereHunterAuras() end)
