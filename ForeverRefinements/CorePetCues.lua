if EUI_CLIENT_BLOCKED then return end
-- Pet cues for every class with a pet (Core pet support; NEEDS H-20 and WLK-09). Moved out of
-- HunterCues.lua (audit Batch 2b P6, 2026-10-07; player: "class specific files should be class
-- specific"): HunterCues.lua now loads for hunters only, and a warlock's demon keeps its cue here.
--   Pet Idle: in combat with a hostile target, your living pet has had no target for the time set
--   in the cog (1.5 s by default). Quiet while the pet is on Passive on purpose (Pet On Passive
--   covers that). H-RET-1 (F4.H3r): no own crowd control guard (the target's auras are secret in combat).
-- The saved table keeps its name (FHKEllesmereDB.hunterCues: Pet Idle has always lived there), so no
-- saved choice moves; this file owns its one accessor, shared with HunterCues.lua. The hunter-only keys in
-- DEFAULTS are inert data for a warlock.
-- Entry points kept for their callers (Profiles.lua Resync, the option rows, Companion's restyle):
-- NS.SyncEllesmereHunterCues runs this file's sync and then, on a hunter, HunterCues'; the options
-- page's PET CUES / HUNTER CUES section calls NS.AddEllesmereHunterCueOptions (rows built here for a
-- warlock, by HunterCues for a hunter). Runtime on the Bootstrap kit: events through the hub (key
-- 'petCues'), the 0.5 s check on the kit's shared timer in combat only, nothing while it is off.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
do
    local ok,_,class=pcall(UnitClass,'player')
    if ok and type(class)=='string' and class~='HUNTER' and class~='WARLOCK' then return end
end
local P={}
NS.PetCues=P

-------------------------------------------------------------------------------
-- The shared settings table (FHKEllesmereDB.hunterCues).
-------------------------------------------------------------------------------
-- Not Shooting (review H4) and the other hunter cues are off by default; hold times (review C6)
-- live in the cogs; the defaults are the former fixed values.
local DEFAULTS={feign=false,feignWarn=300,growl=false,growlSolo=true,tracking=false,trackingClick=false,beastTooltip=false,
    petIdle=false,reactive=false,huntersMark=false,trueshot=false,rapidKilling=false,
    notShooting=false,notShootingDelay=2,feignResistHold=2.5,petIdleDelay=1.5,
    stopMark=false,stopMarkPulse=true,stopMarkSize=24} -- H-RET-1A: hunter-only keys, inert for a warlock
local LIMITS={feignWarn={60,330},notShootingDelay={1,6},feignResistHold={1,6},petIdleDelay={.5,5},stopMarkSize={16,40}}
P.DEFAULTS,P.LIMITS=DEFAULTS,LIMITS
-- Mongoose Bite / Counterattack Glow starts off for everyone (style guide section 0; audit D9, 2026-10-07;
-- F1.2). A value already saved is kept.
-- Validated once per profile revision (C27): defaults read through the kit's metatable; a
-- corrupted value (a wrong type or an out-of-range number) falls back to its default.
local function Validate(s)
    local reactive=rawget(s,'reactive')
    if reactive~=nil and type(reactive)~='boolean' then s.reactive=nil end
    for _,k in ipairs({'stopMark','stopMarkPulse'}) do
        local v=rawget(s,k)
        if v~=nil and type(v)~='boolean' then s[k]=nil end
    end
    for k,l in pairs(LIMITS) do
        local cur=rawget(s,k)
        if cur~=nil and (type(cur)~='number' or cur~=cur or cur<l[1] or cur>l[2]) then s[k]=nil end
    end
end
function NS.EllesmereHunterCueSettings() return NS.Settings('hunterCues',DEFAULTS,Validate) end

-------------------------------------------------------------------------------
-- Pet Idle.
-------------------------------------------------------------------------------
local function Plain(v) return not (issecretvalue and issecretvalue(v)) end
local function Read(fn,...)
    if type(fn)~='function' then return end
    local ok,a,b=pcall(fn,...)
    if ok and Plain(a) then return a,Plain(b) and b or nil end
end
local function Class() local _,c=Read(_G.UnitClass,'player');return c end
local function PetClass() local c=Class();return c=='HUNTER' or c=='WARLOCK' end
-- PLAYER_REGEN_DISABLED fires before InCombatLockdown turns true, so the events set this flag
-- (otherwise the check never started on entering combat).
local combatFlag=nil
local function InCombat()
    if combatFlag~=nil then return combatFlag end
    return Read(_G.InCombatLockdown)~=false
end
-- Away policy (review S2/S17): 'act' cues are quiet while dead, on a taxi, in a vehicle or mounted.
local function Away()
    local fn=NS.EllesmereAway
    if type(fn)=='function' then
        local ok,v=pcall(fn,'act')
        if ok then return v~=nil end
    end
    return Read(_G.UnitIsDeadOrGhost,'player')==true or Read(_G.UnitOnTaxi,'player')==true or
        Read(_G.UnitHasVehicleUI,'player')==true or Read(_G.IsMounted)==true
end
local C=NS.Colours or {}
local AMBER=C.caution or {1,.82,0}
local function Show(key,text,colour,critical) if NS.ShowEllesmereWarning then NS.ShowEllesmereWarning(key,text,colour,false,critical) end end
local function Hide(key) if NS.HideEllesmereWarning then NS.HideEllesmereWarning(key) end end
local function HostileTarget()
    return Read(_G.UnitCanAttack,'player','target')==true and Read(_G.UnitIsDead,'target')==false
end
local idleSince=nil
function P.CheckPetIdle(now)
    local s=NS.EllesmereHunterCueSettings()
    now=now or (GetTime and GetTime() or 0)
    if not s.petIdle or not PetClass() or not InCombat() or not HostileTarget() or Read(_G.UnitExists,'pet')~=true or
        Read(_G.UnitIsDeadOrGhost,'pet')~=false or Away() or (NS.EllesmerePetPassive and NS.EllesmerePetPassive()==true) then idleSince=nil;Hide('petIdle');return end
    if Read(_G.UnitExists,'pettarget')==false then
        idleSince=idleSince or now
        if now-idleSince>=s.petIdleDelay then Show('petIdle','Pet Idle - Send It In',AMBER,true) end
    else idleSince=nil;Hide('petIdle') end
end
local KEY,JOB='petCues','petCues.idle'
local function Check() P.CheckPetIdle() end
local function Tick(on)
    if on then if not NS.DriverHas(JOB) then NS.Driver(JOB,Check,.5) end
    else NS.Driver(JOB,nil) end
end
P.Ticking=function() return NS.DriverHas(JOB) end
function P.OnEvent(_,event)
    if event=='PLAYER_REGEN_DISABLED' then combatFlag=true elseif event=='PLAYER_REGEN_ENABLED' then combatFlag=false end
    Tick(InCombat())
    P.CheckPetIdle()
end
local function OnHub(event,...) P.OnEvent(nil,event,...) end
local listening=false
function P.Sync()
    local s=NS.EllesmereHunterCueSettings()
    NS.OffAll(KEY)
    combatFlag=nil
    listening=s.petIdle==true and PetClass()
    if not listening then Tick(false);idleSince=nil;Hide('petIdle');return end
    for _,event in ipairs({'PLAYER_ENTERING_WORLD','PLAYER_REGEN_ENABLED','PLAYER_REGEN_DISABLED','PLAYER_TARGET_CHANGED'}) do NS.On(event,KEY,OnHub) end
    NS.On('UNIT_TARGET',KEY,OnHub,'pet');NS.On('UNIT_PET',KEY,OnHub,'player')
    Tick(InCombat())
    P.CheckPetIdle()
end
P.Listening=function() return listening end
-- The entry point every caller uses: the pet cue, then the hunter cues on a hunter.
function NS.SyncEllesmereHunterCues()
    P.Sync()
    local H=NS.HunterCues
    if type(H)=='table' and type(H.Sync)=='function' then H.Sync() end
end

-------------------------------------------------------------------------------
-- Preview and the option row.
-------------------------------------------------------------------------------
local previewToken,previewing=0,false
function P.EndPreview()
    if not previewing then return end
    previewing=false;previewToken=previewToken+1;Hide('petIdle')
end
function P.Preview()
    previewToken=previewToken+1;previewing=true
    local token=previewToken
    Show('petIdle','Pet Idle - Send It In (Preview)',AMBER,true)
    if C_Timer and C_Timer.After then
        C_Timer.After(3,function()
            if token~=previewToken then return end
            previewing=false;Hide('petIdle')
            if listening then P.CheckPetIdle() end
        end)
    end
end
-- The Pet Idle toggle with its cog, eye and lane / sound rows. s: the live settings view; set(key, v)
-- writes and re-syncs (the caller's, so a hunter's page ends its own previews too).
function P.IdleRow(s,set)
    local l=LIMITS.petIdleDelay
    local idle={type='toggle',text='Pet Idle Cue',tooltip='In combat with a hostile target: your pet has had no target for the time set in the cog (1.5 seconds by default).',
        getValue=function() return s.petIdle end,setValue=function(v) set('petIdle',v) end}
    idle.cog={title='Pet Idle Cue',disabled=function() return not s.petIdle end,disabledTooltip='Pet Idle Cue',rows={
        {type='slider',label='Idle Before Cue (sec)',min=l[1],max=l[2],step=.5,tooltip='How long your pet has no target before the cue shows.',
            get=function() return s.petIdleDelay end,set=function(v) if type(v)=='number' and v>=l[1] and v<=l[2] then s.petIdleDelay=v end end}}}
    idle.preview={tip='Preview the cue',duration=3,show=P.Preview,hide=P.EndPreview,disabled=function() return not s.petIdle end,disabledTooltip=idle.text}
    if NS.AttachEllesmereWarningOverrides then NS.AttachEllesmereWarningOverrides(idle,'petIdle',function() return s.petIdle==true end) end
    return idle
end
local function LiveTable(get)
    if NS.EllesmereLiveSettings then return NS.EllesmereLiveSettings(get) end
    return setmetatable({},{__index=function(_,k) return get()[k] end,__newindex=function(_,k,v) get()[k]=v end})
end
-- A cue section's Reset (D8 / H-41, F1.11): its cog values back to their defaults and each cue's
-- lane and sound back to Automatic / Lane Default. Which cues are on stays as it is. The kit's
-- settings cache validates once per table, so it is invalidated before the next read (as F1.1).
function P.ResetCueSection(cogKeys,cueKeys)
    local raw=NS.EllesmereHunterCueSettings()
    for _,k in ipairs(cogKeys) do raw[k]=nil end
    if NS.SetEllesmereWarningOverride then
        for _,k in ipairs(cueKeys) do NS.SetEllesmereWarningOverride(k,'lane','auto');NS.SetEllesmereWarningOverride(k,'sound','default') end
    end
    if NS.InvalidateSettings then NS.InvalidateSettings('hunterCues') end
    P.EndPreview();NS.EllesmereHunterCueSettings();NS.SyncEllesmereHunterCues()
end
local function SectionReset(name,fn,tip,keeps)
    if NS.EllesmereSectionReset then return NS.EllesmereSectionReset(name,fn,tip,keeps) end
    return {type='button',text='Reset '..name,tooltip=tip,onClick=fn,resetKeeps=keeps}
end
P.SectionReset=SectionReset
-- The options page's cue section: a hunter gets HunterCues' rows (the Pet Idle row among them), a
-- warlock PET CUES: Pet Idle Cue on its own row (solo: the options kit keeps its blank half), then the
-- section Reset alone on the last row (N34; F5.N34a, as H-NEW-3 revision 4 specifies).
function NS.AddEllesmereHunterCueOptions(Row)
    local H=NS.HunterCues
    if type(H)=='table' and type(H.AddOptions)=='function' then return H.AddOptions(Row) end
    if Class()~='WARLOCK' then return end
    local s=LiveTable(NS.EllesmereHunterCueSettings)
    local function Blank() return EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''} end
    local idle=P.IdleRow(s,function(key,v) P.EndPreview();s[key]=v;NS.SyncEllesmereHunterCues() end)
    idle.solo=true
    Row(idle,Blank())
    Row(SectionReset('Pet Cues',function() P.ResetCueSection({'petIdleDelay'},{'petIdle'}) end,
        'Restores the Pet Idle Cue delay, lane and sound. Whether it is on stays as it is.',{'Pet Idle Cue'}),Blank())
end

NS.On('PLAYER_LOGIN','petCues.boot',function() NS.Off('PLAYER_LOGIN','petCues.boot');NS.SyncEllesmereHunterCues() end)
