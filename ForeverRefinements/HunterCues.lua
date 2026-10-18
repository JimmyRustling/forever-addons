if EUI_CLIENT_BLOCKED then return end
-- Hunter cues, plan 10.3 items 6-10. Every cue is opt-in (off by default), registers its
-- events only while on, and shows in the shared warning lane (Warnings.lua), so they look,
-- stack and move like every other companion warning. Advisory only: nothing is cast.
--   7 Feign Death: Resisted (cast succeeded but you are not feigning; Forever exposes no
--     combat-log reader, so this reads UnitIsFeignDeath), and a countdown before Forever's
--     6-minute Feign Death kills you.
--   8 Growl: on in a group (it pulls threat from the tank), or off while solo.
--   9 Tracking: with Improved Tracking (+1 % damage to the tracked type per rank, 5 ranks on
--     Forever), name the Track spell that matches your target, out of combat.
--  10 Beast tooltip: family, attack speed and whether its level allows taming (Forever: no
--     taming above your level). There is no tameability API, so it only speaks to level.
-- Priority 2/3 additions (same rules):
--   Reactive Strikes (player: "they're procs, give them the spell highlight"): while Mongoose
--     Bite (after a dodge) or Counterattack (after a parry) is usable, their action buttons
--     glow with Ellesmere's own Proc Glow style and colour (EllesmereUI.Glows; Ellesmere only
--     glows spells Blizzard's IsSpellOverlayed reports, which Classic reactive skills never are).
--   Hunter's Mark: an elite, rare-elite or boss target without your Hunter's Mark (out of combat:
--     the target's auras are secret to addons in combat on Forever).
--   Trueshot Aura: learned (talent) but not on you, out of combat.
--   Rapid Killing: the talent's proc is up (your next Shot hits harder); out of combat only, for
--     the same reason.
-- Unreadable or restricted answers always stay quiet.
-- H-RET-1 (F4.H3r, 2026-10-11): Stop Attack On Your CC and Trap Broken are retired. Both read your
-- own crowd control on the target, which is secret to addons in combat, the only time they could
-- act (ingame/FDK_ALL_2026-10-11_B6.md s3). Their saved keys stay in the profile, unread.
-- The Pet Idle Cue serves warlocks too: it lives in CorePetCues.lua, which also owns the shared
-- settings table (FHKEllesmereDB.hunterCues, NS.EllesmereHunterCueSettings) and the entry points
-- NS.SyncEllesmereHunterCues and NS.AddEllesmereHunterCueOptions (they run H.Sync / H.AddOptions here).
-- Runtime (audit Batch 2b P6, 2026-10-07): events through the Bootstrap kit's hub (key
-- 'hunterCues', nothing while every cue is off), the 1 s Feign Death and 0.5 s Not Shooting checks
-- on the kit's shared timers, settings validated once (NS.Settings), the reactive glow on the shared
-- button glow path (ActionButtons.lua). Hunters only: other classes load nothing (C34).
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS or not NS.PetCues then return end
do
    local ok,_,class=pcall(UnitClass,'player')
    if ok and type(class)=='string' and class~='HUNTER' then return end
end
local H={}
NS.HunterCues=H
-- Shared cooldown groups (G-NEW-17, F4.G17; scope s4.2) for the Core Shared Cooldown Split
-- (CoreSharedCooldownSplit.lua, loaded earlier). In each group every member shares one cooldown category and has
-- no cooldown of its own, so a cast of either locks both for the same time (client tables at 1.60.1.70291:
-- SpellCategories Category, SpellCooldowns RecoveryTime 0; ForeverDB spell 1293241 "shares its cooldown with
-- Arcane Shot"). Every rank id; the Cooldown Manager rows use rank 1. Hydra Shot 1293020 (category 1173) is left
-- out: no trainer or Cooldown Manager row at 70291.
if NS.RegisterSharedCooldownGroups then
    NS.RegisterSharedCooldownGroups({
        {{3044,14281,14282,14283,14284,14285,14286,14287},{1293241,1293525,1293526,1293527}}, -- Arcane Shot / Summon Hawk (1173)
        {{19434,20900,20901,20902,20903,20904},{2643}},                                       -- Aimed Shot / Multi-Shot (2)
        {{13795,14302,14303,14304,14305},{13813,14316,14317}},                                -- Immolation / Explosive Trap (411)
        {{1499,14310,14311},{13809}},                                                         -- Freezing / Frost Trap (2183)
    })
end
-- (end of the shared cooldown groups)
local FEIGN_DEATH,FEIGN_LIMIT=5384,360
local LIMITS=NS.PetCues.LIMITS
local function Plain(v) return not (issecretvalue and issecretvalue(v)) end
local function Public(v) if Plain(v) then return v end end
local function Read(fn,...)
    if type(fn)~='function' then return end
    local ok,a,b,c,d,e,f,g,h,i=pcall(fn,...)
    if ok then return Public(a),Public(b),Public(c),Public(d),Public(e),Public(f),Public(g),Public(h),Public(i) end
end
-- R3-5 (/fdk all, live 70338): in combat the client restricts auras for addon code; a by-name read
-- returns nothing for a restricted aura (RequiresNonSecretAura). So nothing is "unknown", not
-- "absent", while C_Secrets.ShouldAurasBeSecret() holds and the spell's aura (id) is not flagged
-- readable (ShouldSpellAuraBeSecret). No C_Secrets: no restriction.
local function AuraHidden(id)
    local S=C_Secrets
    if type(S)~='table' or type(S.ShouldAurasBeSecret)~='function' or Read(S.ShouldAurasBeSecret)==false then return false end
    return not (id and Read(S.ShouldSpellAuraBeSecret,id)==false)
end
local function Aura(unit,name,filter,id)
    local get=C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
    if not name or type(get)~='function' then return nil,false end
    local ok,value=pcall(get,unit,name,filter)
    if not ok or not Plain(value) then return nil,false end
    if value==nil then return nil,not AuraHidden(id) end
    return value,type(value)=='table'
end
local function Num(v) return Plain(v) and type(v)=='number' and v==v end
-- PLAYER_REGEN_DISABLED fires before InCombatLockdown turns true, so the events set this flag
-- (otherwise the Pet Idle ticker never started on entering combat).
local combatFlag=nil
local function InCombat()
    if combatFlag~=nil then return combatFlag end
    return Read(_G.InCombatLockdown)~=false
end
local function Hunter() return select(2,Read(_G.UnitClass,'player'))=='HUNTER' end
-- Away policy (review S2/S17): Bootstrap's NS.EllesmereAway(kind) when present; 'act' and
-- 'buff' cues are quiet while dead, on a taxi, in a vehicle or mounted.
local function Away(kind)
    local fn=NS.EllesmereAway
    if type(fn)=='function' then
        local ok,v=pcall(fn,kind)
        if ok then return v~=nil end
    end
    -- Same rule as Bootstrap: an unreadable state is not a reason.
    return Read(_G.UnitIsDeadOrGhost,'player')==true or Read(_G.UnitOnTaxi,'player')==true or
        Read(_G.UnitHasVehicleUI,'player')==true or Read(_G.IsMounted)==true
end
local HUNTER_KEYS={'feign','feignResist','growl','tracking','huntersMark','trueshot','rapidKilling','notShooting'}
local function SpellName(id)
    local name=C_Spell and Read(C_Spell.GetSpellName,id)
    return type(name)=='string' and name or nil
end
-- Any rank (F4.SC-09): the kit's NS.SpellKnown (Hunter's Mark 1130 counts a later rank).
local function Known(id) return NS.SpellKnown(id) end
local C=NS.Colours or {}
local RED,AMBER=C.alert or {1,.27,.27},C.caution or {1,.82,0}
local function Show(key,text,colour,critical) if NS.ShowEllesmereWarning then NS.ShowEllesmereWarning(key,text,colour,false,critical) end end
local function Hide(key) if NS.HideEllesmereWarning then NS.HideEllesmereWarning(key) end end
-- Auto Shot on (START/STOP_AUTOREPEAT_SPELL), read by the Not Shooting Cue.
local shooting=false

-------------------------------------------------------------------------------
-- 7. Feign Death: resisted, and the 6-minute countdown.
-------------------------------------------------------------------------------
local feignAt,resistToken=nil,0
local FEIGN_JOB,COMBAT_JOB='hunterCues.feign','hunterCues.combat'
local function FeignTick() H.CheckFeign() end
local function Feigning() return Read(_G.UnitIsFeignDeath,'player') end
function H.CheckFeign(now)
    local s=NS.EllesmereHunterCueSettings()
    now=now or (GetTime and GetTime() or 0)
    local feigning=s.feign and Feigning()==true
    if feigning and not feignAt then feignAt=now end
    if not feigning then
        feignAt=nil
        NS.Driver(FEIGN_JOB,nil)
        Hide('feign')
        if not s.feign then resistToken=resistToken+1;Hide('feignResist') end
        return
    end
    -- The countdown's 1 s tick on the kit's shared timer, only while feigning.
    if not NS.DriverHas(FEIGN_JOB) then NS.Driver(FEIGN_JOB,FeignTick,1) end
    local elapsed=now-feignAt
    local warn=Num(s.feignWarn) and s.feignWarn or 300
    if elapsed>=warn then
        local left=math.max(0,math.floor(FEIGN_LIMIT-elapsed+.5))
        Show('feign','Cancel Feign Death ('..left..'s)',left<=30 and RED or AMBER,true)
    else Hide('feign') end
end
function H.FeignCast()
    local s=NS.EllesmereHunterCueSettings()
    if not s.feign then return end
    resistToken=resistToken+1
    local token=resistToken
    -- Feign Death applies at once; a moment later a resisted cast is still not feigning.
    C_Timer.After(.3,function()
        if token~=resistToken or not NS.EllesmereHunterCueSettings().feign or not Hunter() then return end
        if Feigning()==false and Read(_G.UnitIsDeadOrGhost,'player')==false then
            Show('feignResist','Feign Death Resisted',RED,true)
            C_Timer.After(NS.EllesmereHunterCueSettings().feignResistHold,function() if token==resistToken then Hide('feignResist') end end)
        end
    end)
end

-------------------------------------------------------------------------------
-- 8. Growl autocast for the group.
-------------------------------------------------------------------------------
local GROWL=2649
function H.GrowlAutocast()
    local name=SpellName(GROWL)
    for i=1,(_G.NUM_PET_ACTION_SLOTS or 10) do
        local slotName,_,_,_,allowed,enabled,spellID=Read(_G.GetPetActionInfo,i)
        local isGrowl=Num(spellID) and SpellName(spellID)==name or slotName==name
        if name and isGrowl and allowed==true and type(enabled)=='boolean' then return enabled end
    end
end
function H.TankPresent()
    local inside,kind=Read(_G.IsInInstance)
    if inside==true and (kind=='party' or kind=='raid') then return true end
    local raid=Read(_G.IsInRaid)==true
    local n=Read(_G.GetNumGroupMembers)
    for i=1,(type(n)=='number' and math.min(n,40) or 0) do
        local unit=raid and ('raid'..i) or (i<n and ('party'..i) or nil)
        if unit and Read(_G.UnitGroupRolesAssigned,unit)=='TANK' then return true end
    end
    return false
end
function H.CheckGrowl()
    local s=NS.EllesmereHunterCueSettings()
    if not s.growl or InCombat() or Read(_G.UnitExists,'pet')~=true or Read(_G.UnitIsDeadOrGhost,'pet')~=false or Away('buff') then Hide('growl');return end
    local on=H.GrowlAutocast()
    local grouped=Read(_G.IsInGroup)
    if type(grouped)~='boolean' then Hide('growl');return end
    -- Growl only fights a tank (review 2026-10-06): a two-player levelling group with no tank
    -- needs the pet to keep threat, so the reminder waits for a dungeon or a tank in the group.
    if grouped and not H.TankPresent() then grouped=false;if on==false then Hide('growl');return end end
    if on==true and grouped then Show('growl','Growl Is On - Turn It Off In A Group',AMBER)
    elseif on==false and not grouped and s.growlSolo then Show('growl','Growl Is Off - Turn It On Solo',AMBER)
    else Hide('growl') end
end

-------------------------------------------------------------------------------
-- 9. Tracking for Improved Tracking.
-------------------------------------------------------------------------------
-- Creature type ID (UnitCreatureType's second return) -> Track spell.
local TRACK={[1]=1494,[2]=19879,[3]=19878,[4]=19880,[5]=19882,[6]=19884,[7]=19883}
function H.ActiveTracking()
    local M=C_Minimap
    local n=M and Read(M.GetNumTrackingTypes)
    if not Num(n) then return nil,nil,false end
    for i=1,n do
        local info=Read(M.GetTrackingInfo,i)
        if type(info)~='table' or not Plain(info.type) or not Plain(info.active) then return nil,nil,false end
        if info.type=='spell' and info.active==true then
            if not Num(info.spellID) then return nil,nil,false end
            return info.spellID,Public(info.texture),true
        end
    end
    return nil,nil,true
end
-- The bonus in the cue (F19-06, F1.11): 1 % per Improved Tracking rank, shown only when a talent
-- reader gave the rank. "Spell known" proves a rank, not which one, so no number then: never a guess.
function H.TrackingBonus()
    local T=NS.HunterTalents
    if not T then return '' end
    local rank=Read(T.Rank,'improvedTracking')
    local method=Read(T.Method,'improvedTracking')
    if Num(rank) and rank>0 and (method=='talent tree' or method=='talent window') then return ' (+'..rank..'%)' end
    return ''
end
function H.CheckTracking()
    local s=NS.EllesmereHunterCueSettings()
    local T=NS.HunterTalents
    if not s.tracking or InCombat() or Away('buff') or not (T and Read(T.Has,'improvedTracking')==true) or
        Read(_G.UnitCanAttack,'player','target')~=true or Read(_G.UnitIsDead,'target')~=false then Hide('tracking');H.ArmTrackingClick(nil);return end
    local _,typeID=Read(_G.UnitCreatureType,'target')
    local want=Num(typeID) and TRACK[typeID]
    if not want or not Known(want) then Hide('tracking');H.ArmTrackingClick(nil);return end
    local active,_,readable=H.ActiveTracking()
    if not readable or active==want then Hide('tracking');H.ArmTrackingClick(nil);return end
    local icon=C_Spell and Read(C_Spell.GetSpellTexture,want)
    local name=SpellName(want) or 'Track'
    Show('tracking',(icon and ('|T'..icon..':0|t ') or '')..name..H.TrackingBonus(),AMBER)
    H.ArmTrackingClick(SpellName(want))
end

-- Click To Switch (coverage gap 7, agent J): out of combat, a click on the Tracking Cue casts the
-- Track spell it names. A secure spell button over the cue's lane row (SecureActionButtonTemplate:
-- the click is the player's own); its state driver hides it in combat, and it is disarmed (hidden)
-- whenever the cue goes, so nothing invisible ever takes clicks.
-- C45 (audit 2026-10-07): the button is never anchored to the lane row. A frame a protected frame
-- is anchored to becomes protected, and the lane re-lays its rows in combat whenever a warning
-- comes or goes. The button sits on UIParent at the row's screen rectangle instead, placed out of
-- combat only: when it is armed, and after each lane layout out of combat (Warnings.lua's layout
-- listener). In combat it is hidden; a change in combat waits for combat to end (NS.AfterCombat).
local trackButton
local function RowRect(row)
    if type(row)~='table' or type(row.GetRect)~='function' then return nil end
    local ok,l,b,w,h=pcall(row.GetRect,row)
    if not ok or not Num(l) or not Num(b) or not Num(w) or not Num(h) or w<=0 or h<=0 then return nil end
    local scale=1
    if type(row.GetEffectiveScale)=='function' and UIParent and type(UIParent.GetEffectiveScale)=='function' then
        local okR,rs=pcall(row.GetEffectiveScale,row)
        local okP,ps=pcall(UIParent.GetEffectiveScale,UIParent)
        if okR and okP and Num(rs) and Num(ps) and ps>0 then scale=rs/ps end
    end
    return l*scale,b*scale,w*scale,h*scale
end
H.RowRect=RowRect
-- Places the armed button over the cue's row (out of combat; nothing in combat).
function H.PlaceTrackingClick()
    if not (trackButton and trackButton.spell) or NS.InCombat() then return false end
    local l,b,w,h=RowRect(NS.EllesmereWarningRow and NS.EllesmereWarningRow('tracking'))
    if not l then trackButton:EnableMouse(false);return false end -- unplaceable: it takes no clicks
    trackButton:ClearAllPoints()
    trackButton:SetPoint('BOTTOMLEFT',UIParent,'BOTTOMLEFT',l,b)
    trackButton:SetSize(w,h)
    trackButton:EnableMouse(true)
    return true
end
local function Disarm()
    if not trackButton then return end
    if type(UnregisterStateDriver)=='function' then UnregisterStateDriver(trackButton,'visibility') end
    trackButton:Hide();trackButton.spell=nil
    if NS.OnEllesmereWarningLayout then NS.OnEllesmereWarningLayout('trackingClick',nil) end
end
function H.ArmTrackingClick(spell)
    local s=NS.EllesmereHunterCueSettings()
    local locked=Read(_G.InCombatLockdown)~=false
    local row=spell and NS.EllesmereWarningRow and NS.EllesmereWarningRow('tracking')
    if locked then
        -- In combat the button stays hidden (state driver); the cue is checked again after combat.
        if trackButton and trackButton.spell then NS.AfterCombat('hunterCues.tracking',function() H.CheckTracking() end) end
        return
    end
    if not (spell and s.trackingClick and row) then Disarm();return end
    if not trackButton then
        trackButton=CreateFrame('Button','FHKEllesmereTrackingClick',UIParent,'SecureActionButtonTemplate')
        trackButton:RegisterForClicks('AnyUp');trackButton:SetAttribute('useOnKeyDown',false) -- act on the release (F1R-13, see AspectBar.lua)
        trackButton:SetScript('OnEnter',function(self)
            if GameTooltip and self.spell then GameTooltip:SetOwner(self,'ANCHOR_BOTTOM');GameTooltip:SetText('Click: '..self.spell,1,1,1);GameTooltip:Show() end
        end)
        trackButton:SetScript('OnLeave',function() if GameTooltip then GameTooltip:Hide() end end)
    end
    trackButton.spell=spell
    trackButton:SetAttribute('type','spell');trackButton:SetAttribute('spell',spell)
    trackButton:SetFrameStrata('HIGH')
    H.PlaceTrackingClick()
    if NS.OnEllesmereWarningLayout then NS.OnEllesmereWarningLayout('trackingClick',H.PlaceTrackingClick) end
    if NS.ApplyEllesmereButtonFeel then NS.ApplyEllesmereButtonFeel(trackButton,s) end
    if type(RegisterStateDriver)=='function' then RegisterStateDriver(trackButton,'visibility','[combat] hide; show') end
    trackButton:Show()
end
H.TrackingButton=function() return trackButton end

-------------------------------------------------------------------------------
-- 10. Beast tooltip.
-------------------------------------------------------------------------------
local TAME_BEAST=1515
-- What each tameable family teaches and eats on Forever (foreverdb.net/pets, read 2026-10-07; stated
-- as facts, no data copied). Fox and the new family abilities are Forever only. English family names
-- (UnitCreatureFamily); other locales simply get no second line.
H.FAMILY={Bat={'Sonic Blast','Fungus, Fruit'},Bear={'Swipe','Meat, Fish, Cheese, Bread, Fungus, Fruit'},
    ['Bird of Prey']={'Mine!','Meat'},Owl={'Mine!','Meat'},Boar={'Charge','Meat, Fish, Cheese, Bread, Fungus, Fruit'},
    ['Carrion Bird']={'Demoralizing Screech','Meat, Fish'},Cat={'Prowl','Meat, Fish'},['Core Hound']={'Lava Breath','Meat'},
    Crab={'Pinch','Fish, Bread, Fungus, Fruit'},Crocolisk={'Dismember','Meat, Fish'},Fox={"Trickster's Dance",'Meat'},
    Gorilla={'Thunderstomp','Fungus, Fruit'},Hyena={'Tendon Rip','Meat, Fruit'},Raptor={'Savage Rend','Meat'},
    Scorpid={'Scorpid Poison','Meat'},Spider={'Web','Meat'},Tallstrider={'Dust Cloud','Cheese, Fungus, Fruit'},
    Turtle={'Shell Shield','Fish, Fungus, Fruit, Raw Fish'},['Wind Serpent']={'Lightning Breath','Fish, Cheese, Bread'},
    Wolf={'Furious Howl','Meat'}}
-- The second tooltip line: 'Teaches: <ability> - Eats: <diet>', or nil.
function H.FamilyLine(unit)
    if Read(_G.UnitExists,unit)~=true or Read(_G.UnitPlayerControlled,unit)~=false then return end
    local _,typeID=Read(_G.UnitCreatureType,unit)
    if typeID~=1 then return end
    local family=Read(_G.UnitCreatureFamily,unit)
    local f=type(family)=='string' and H.FAMILY[family]
    if not f then return end
    return 'Teaches: '..f[1]..' - Eats: '..f[2]
end
function H.BeastLine(unit)
    if Read(_G.UnitExists,unit)~=true or Read(_G.UnitPlayerControlled,unit)~=false then return end
    local _,typeID=Read(_G.UnitCreatureType,unit)
    if typeID~=1 then return end
    local parts={}
    local family=Read(_G.UnitCreatureFamily,unit)
    if type(family)=='string' then parts[#parts+1]=family end
    local speed=Read(_G.UnitAttackSpeed,unit)
    if Num(speed) and speed>0 then
        local text=('attack speed %.2f'):format(speed)
        -- Fast in the caution token (G-NEW-32 VC-9: modules read semantic tokens; follows a player's Caution color).
        local g=C.caution or AMBER
        parts[#parts+1]=speed<=1.5 and (('|cff%02x%02x%02x'):format(math.floor(g[1]*255+.5),math.floor(g[2]*255+.5),math.floor(g[3]*255+.5))..text..' (fast)|r') or text
    end
    local level,mine=Read(_G.UnitLevel,unit),Read(_G.UnitLevel,'player')
    local r,g,b=.75,.75,.75
    if Num(level) and Num(mine) then
        if level<0 or level>mine then parts[#parts+1]='tame: too high';r,g,b=1,.3,.25
        elseif Known(TAME_BEAST) then parts[#parts+1]='tame: level OK';r,g,b=.3,.85,.3
        else parts[#parts+1]='tame: level OK (learn Tame Beast)' end
    end
    if #parts==0 then return end
    return table.concat(parts,' - '),r,g,b
end
local tooltipHooked=false
local function HookTooltip()
    if tooltipHooked then return end
    local api=TooltipDataProcessor
    if not (api and type(api.AddTooltipPostCall)=='function' and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Unit) then return end
    tooltipHooked=pcall(api.AddTooltipPostCall,Enum.TooltipDataType.Unit,function(tooltip)
        if not NS.EllesmereHunterCueSettings().beastTooltip or not Hunter() then return end
        if not (tooltip and tooltip.GetUnit and tooltip.AddLine) then return end
        local _,unit=Read(tooltip.GetUnit,tooltip)
        if type(unit)~='string' then return end
        local text,r,g,b=H.BeastLine(unit)
        if text then tooltip:AddLine(text,r,g,b) end
        local family=H.FamilyLine(unit)
        if family then tooltip:AddLine(family,.85,.78,.55) end
    end)
end

-------------------------------------------------------------------------------
-- Not Shooting and Reactive Strikes (Not Shooting on a combat-only half-second check).
-------------------------------------------------------------------------------
local function HostileTarget()
    return Read(_G.UnitCanAttack,'player','target')==true and Read(_G.UnitIsDead,'target')==false
end
-- Not Shooting (review H4). Range comes from the shared range reader (cached 0.05 s);
-- Auto Shot from START/STOP_AUTOREPEAT_SPELL and C_Spell.IsCurrentSpell(75). Any unknown
-- answer stays quiet. Never while feigning or casting. H-RET-1 (RET-2): no own crowd control
-- guard: the target's auras are secret in combat, the only time the cue runs, so it never acted.
local AUTO_SHOT=75
local notShootSince=nil
local function AutoShotState()
    if shooting then return true end
    local fn=C_Spell and C_Spell.IsCurrentSpell
    if type(fn)~='function' then return nil end
    local ok,v=pcall(fn,AUTO_SHOT)
    if not ok or not Plain(v) or type(v)~='boolean' then return nil end
    return v
end
-- A cast or channel in progress (or an unreadable answer) counts as busy.
local function Busy(fn)
    if type(fn)~='function' then return false end
    local ok,name=pcall(fn,'player')
    return not ok or not Plain(name) or name~=nil
end
local function Casting() return Busy(_G.UnitCastingInfo) or Busy(_G.UnitChannelInfo) end
function H.InShootRange()
    local get=NS.GetUnitRange
    if type(get)~='function' then return nil end
    local ok,r=pcall(get,'target')
    if not ok or type(r)~='table' or not Plain(r.state) or type(r.state)~='string' then return nil end
    return r.state=='shoot'
end
function H.CheckNotShooting(now)
    local s=NS.EllesmereHunterCueSettings()
    now=now or (GetTime and GetTime() or 0)
    local quiet=not s.notShooting or not Hunter() or not InCombat() or not HostileTarget() or not Known(AUTO_SHOT) or
        Away('act') or Feigning()~=false
    if not quiet then quiet=AutoShotState()~=false or H.InShootRange()~=true or Casting() end
    if quiet then notShootSince=nil;Hide('notShooting');return end
    notShootSince=notShootSince or now
    if now-notShootSince>=s.notShootingDelay then Show('notShooting','Not Shooting - Start Auto Shot',AMBER,true) end
end
local REACTIVE={1495,19306} -- Mongoose Bite, Counterattack
-- The glow on Ellesmere's own buttons through the shared button glow path (ActionButtons.lua,
-- audit A41). The prefix 'reactiveGlow' follows the action bars' proc glow by default (Match) or
-- the player's own style from the glow row; with the action bars' proc glow off, Ellesmere's
-- default proc look shows (fallback).
local GLOW='hunterReactive'
NS.RegisterEllesmereButtonGlow(GLOW,{settings=NS.EllesmereHunterCueSettings,prefix='reactiveGlow',fallback=true,priority=10})
local live={} -- usable reactive spell names, reused
function H.CheckReactive(restyle)
    local s=NS.EllesmereHunterCueSettings()
    for k in pairs(live) do live[k]=nil end
    local on=s.reactive==true and Hunter()
    if on then
        local usable=C_Spell and C_Spell.IsSpellUsable
        for _,id in ipairs(REACTIVE) do
            local name=SpellName(id)
            if name and Known(id) and Read(usable,name)==true then live[name]=true end
        end
    end
    NS.SetEllesmereButtonGlow(GLOW,on and live or nil,restyle)
end
H.Glowing=function() return NS.EllesmereButtonGlowsLit() end
local function CombatCheck() H.CheckNotShooting() end
local function CombatTick(on)
    if on then if not NS.DriverHas(COMBAT_JOB) then NS.Driver(COMBAT_JOB,CombatCheck,.5) end
    else NS.Driver(COMBAT_JOB,nil) end
end
H.CombatTick=CombatTick

-------------------------------------------------------------------------------
-- Hunter's Mark, Trueshot Aura, Rapid Killing.
-------------------------------------------------------------------------------
local BIG={elite=true,rareelite=true,worldboss=true}
-- G-NEW-33 2.4 (G33R-6): Next Shot's Mark-first pick is the Mark's home while the advisor and its centre icon are
-- on (HunterNextShot.lua X.MarkHome); the cue stays quiet then and keeps its saved choice.
function H.MarkHome()
    local X=NS.NextShot
    return type(X)=='table' and type(X.MarkHome)=='function' and X.MarkHome()==true
end
function H.CheckMark()
    local s=NS.EllesmereHunterCueSettings()
    if not s.huntersMark or H.MarkHome() or not HostileTarget() or not Known(1130) or Away('act') then Hide('huntersMark');return end
    local class=Read(_G.UnitClassification,'target')
    if not class or not BIG[class] then Hide('huntersMark');return end
    local name=SpellName(1130)
    -- Any hunter's Mark counts (review S16): never ask to overwrite a partner's.
    local mark,readable=Aura('target',name,'HARMFUL',1130)
    if readable and mark==nil then Show('huntersMark',name,AMBER) else Hide('huntersMark') end
end
local function PlayerAura(id)
    local name=SpellName(id)
    if not name then return nil end
    local aura,readable=Aura('player',name,'HELPFUL',id)
    if not readable then return nil end
    return type(aura)=='table'
end
-- Rapid Killing (coverage audit W2/W3, 2026-10-06). 415405 is the TALENT; the proc is a separate
-- buff of the same name, 415407 in the 70245 client tables (F1.9; next ranged shot +20 %, 20 s, one
-- charge). Its trigger is server-side, so whether 415407 lands after a kill waits for probe P7;
-- until then the read stays by name. So the proc is any helpful player aura with that name whose
-- spellId is not the talent's: the passive talent showing as a buff can never hold the cue up.
-- Without an index reader, a name match counts unless it is readably the talent itself.
local RAPID_TALENT=415405
-- C29 (audit 2026-10-07): one aura read by name first. Only when that read is the passive talent
-- itself is the buff list walked for a second aura of the same name: one guarded pass, no pcall
-- per index. R3-5 (live 70338): in combat a by-index read raises an error for addon code on a
-- restricted aura; hiddenAt (C_Secrets.ShouldUnitAuraIndexBeSecret) names those slots, which are
-- skipped unread and leave the answer unknown unless a readable slot holds the proc.
local function SecondRapidKilling(byIndex,name,hiddenAt)
    local unknown=false
    for i=1,40 do
        local hidden=hiddenAt and hiddenAt('player',i,'HELPFUL')
        if hiddenAt and not (Plain(hidden) and hidden==false) then unknown=true
        else
            local a=byIndex('player',i,'HELPFUL')
            if not Plain(a) then return nil end
            if type(a)~='table' then break end
            if Plain(a.name) and a.name==name and not (Plain(a.spellId) and a.spellId==RAPID_TALENT) then return true end
        end
    end
    if unknown then return nil end
    return false
end
function H.RapidKillingProc()
    local name=SpellName(RAPID_TALENT)
    if not name then return nil end
    local aura,readable=Aura('player',name,'HELPFUL')
    if not readable then return nil end
    if type(aura)~='table' then return false end
    if not (Plain(aura.spellId) and aura.spellId==RAPID_TALENT) then return true end
    local byIndex=C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if type(byIndex)~='function' then return false end
    local hiddenAt=C_Secrets and C_Secrets.ShouldUnitAuraIndexBeSecret
    if type(hiddenAt)~='function' then hiddenAt=nil;if AuraHidden() then return nil end end
    local ok,v=pcall(SecondRapidKilling,byIndex,name,hiddenAt)
    if ok then return v end
    return nil
end
-- D10 probe (audit 2026-10-07; Wowhead Forever lists the talent's damage as a server-side script
-- with no proc spell): /fhkrapid after a kill prints every helpful aura named Rapid Killing with its
-- spell ID, and the talent rank. Reads only.
function H.RapidKillingProbe()
    local name=SpellName(RAPID_TALENT) or 'Rapid Killing'
    local T=NS.HunterTalents
    local found=0
    local byIndex=C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    local hiddenAt=C_Secrets and C_Secrets.ShouldUnitAuraIndexBeSecret
    for i=1,40 do
        -- R3-5: a restricted slot would raise in combat; it and the rest stay unread.
        if type(hiddenAt)=='function' and Read(hiddenAt,'player',i,'HELPFUL')~=false then
            print('FHK Rapid Killing probe: auras from '..i..' on are restricted (secret), not read');break
        end
        local ok,a=pcall(byIndex,'player',i,'HELPFUL')
        if not ok or type(a)~='table' then break end
        if not Plain(a.name) then print('FHK Rapid Killing probe: aura '..i..' is restricted (secret)')
        elseif a.name==name then found=found+1;print('FHK Rapid Killing probe: '..name..' spell '..tostring(Plain(a.spellId) and a.spellId or 'SECRET')) end
    end
    print(('FHK Rapid Killing probe: talent rank %s, %d aura(s) named %s, cue reads %s.'):format(tostring(T and Read(T.Rank,'rapidKilling')),found,name,tostring(H.RapidKillingProc())))
    return found
end
if type(SlashCmdList)=='table' then SLASH_FHKRAPIDKILLING1='/fhkrapid';SlashCmdList.FHKRAPIDKILLING=function() H.RapidKillingProbe() end end
-- 10% per talent rank on Forever (2 ranks); no number when the rank cannot be read.
function H.RapidKillingBonus()
    local T=NS.HunterTalents
    local rank=T and Read(T.Rank,'rapidKilling')
    if Num(rank) and rank>0 then return 'Next Shot +'..(rank*10)..'%' end
    return 'Next Shot Hits Harder'
end
function H.CheckBuffs()
    local s=NS.EllesmereHunterCueSettings()
    local T=NS.HunterTalents
    if s.trueshot and not InCombat() and not Away('buff') and T and Read(T.Has,'trueshotAura')==true and PlayerAura(1299346)==false then
        Show('trueshot',SpellName(1299346) or 'Trueshot Aura',AMBER)
    else Hide('trueshot') end
    if s.rapidKilling and T and Read(T.Has,'rapidKilling')==true and H.RapidKillingProc()==true then
        local accent=EUI.GetAccentColor and {EUI.GetAccentColor()} or AMBER
        Show('rapidKilling',(SpellName(415405) or 'Rapid Killing')..' - '..H.RapidKillingBonus(),accent)
    else Hide('rapidKilling') end
end

-------------------------------------------------------------------------------
-- Stop Attacking Mark (H-RET-1A, ROADMAP F4.H3rA, scope scopes/H-RET-1A-stop-attacking-mark.md Revision 3; Tier A).
-- While your Freezing Trap or Scatter Shot holds your target, a mark with the spell's own icon sits on Ellesmere's
-- target frame; if you Auto Shot or melee it, the mark pulses. Your crowd control on the target is secret to addons in
-- combat, so Lua never reads it: the mark is the slot of Blizzard's aura container (NS.NativeAuras,
-- CoreNativeAuras.lua), which the engine shows and hides itself ("held"), and our own parent frame carries the looping
-- pulse that plays only while you attack ("attacking"). The pulse is visible only where the engine also shows the
-- mark, so "held AND attacking" is never decided in Lua (SECRET_ROUTES T23 + T28).
-- Aura ids (a wrong id shows nothing, silently, so each is sourced):
--   Freezing Trap Effect 3355, 14308, 14309: the aura ids, not the trap spells 1499, 14310, 14311 (the dev kit's SR-P13
--     list CC_IDS, ForeverDevKit/ProbesSecret.lua:27; class-mechanics-70291.json reads "$3355d", "$14308d").
--   Scatter Shot 19503: the same list; coverage/CLASS_MECHANICS.md:231.
--   Scare Beast 1513, 14326, 14327: the cast spell ids (ClassTrainingData.lua:88; CLASS_MECHANICS.md:176). UNCONFIRMED:
--     SR-P13's list has no Scare Beast, so whether the target aura carries the cast id waits for its next batch.
--     Until a probe sees the slot fill for them they stay out of the filter (H.SCARE_BEAST, default false).
--   Wyvern Sting (19386, 24132, 24133) stays out of v1 (scope s4).
-- Open gates (the player's 2026-10-17 direction: built E2, unverified, unknown answers stay safe): P-AURA-4 (a slot
-- anchored outside initializeFrame) is not needed, because we never anchor a slot: the container fills our parent
-- frame and every slot style happens inside the helper's build. The SR-P13 no-re-bind variant (does the slot follow a
-- target swap unaided) is unanswered: no re-bind is made here; a stale mark on a swapped-to target would park the
-- feature (scope Q2).
-- Size, place and color change only out of combat; nothing protected; the target frame is never moved (P7).
-- Off: no frame, no container, no event. On: the mark's own events through the hub (key hunterStopMark):
-- START/STOP_AUTOREPEAT_SPELL and PLAYER_ENTER/LEAVE_COMBAT arm and stop one animation, and PLAYER_ENTERING_WORLD
-- retries the placement until Ellesmere's target frame exists. No poll, no allocation per event.
-------------------------------------------------------------------------------
local MARK_KEY='hunterStopMark'
local MARK_HOST='EllesmereUIUnitFrames_Target'
local AUTO_ATTACK=6603
H.STOP_MARK_IDS={3355,14308,14309,19503}
H.SCARE_BEAST_IDS={1513,14326,14327}
H.SCARE_BEAST=false -- code switch: true only on probe evidence that the aura carries the cast id
local mark                         -- {frame,fill,anim,playing,handle,host,spec}, made on first use, never while off
local markIds={}                   -- the reused id list handed to the helper
local attack={shoot=false,melee=false}
local function MarkOn()
    return Hunter() and NS.EllesmereHunterCueSettings().stopMark==true
end
local function HeldColour()
    local c=NS.Colours and NS.Colours.ccHeld
    if type(c)=='table' and Num(c[1]) and Num(c[2]) and Num(c[3]) then return c end
    return {.5,.83,1}
end
H.HeldColour=HeldColour
local function Calm() return NS.EllesmereReduceMotion and NS.EllesmereReduceMotion()==true end
-- The slot's art, made once inside the helper's build (rule 3): a 1 px black edge, the held color, and the crowd
-- control spell's own icon inset (engine-bound, never read).
local function BuildSlot(b)
    local edge=b:CreateTexture(nil,'BACKGROUND');edge:SetAllPoints(b);edge:SetColorTexture(0,0,0,1)
    local fill=b:CreateTexture(nil,'BACKGROUND',nil,1)
    fill:SetPoint('TOPLEFT',b,'TOPLEFT',1,-1);fill:SetPoint('BOTTOMRIGHT',b,'BOTTOMRIGHT',-1,1)
    local c=HeldColour();fill:SetColorTexture(c[1],c[2],c[3],1)
    local icon=b:CreateTexture(nil,'ARTWORK')
    icon:SetPoint('TOPLEFT',b,'TOPLEFT',4,-4);icon:SetPoint('BOTTOMRIGHT',b,'BOTTOMRIGHT',-4,4)
    if icon.SetTexCoord then icon:SetTexCoord(.08,.92,.08,.92) end
    b:SetIcon(icon)
    if mark then mark.fill=fill end
end
local function MarkPulse(f)
    if not f.CreateAnimationGroup then return nil end
    local g=f:CreateAnimationGroup()
    local a=g:CreateAnimation('Alpha')
    a:SetFromAlpha(1);a:SetToAlpha(.3);a:SetDuration(.5)
    if a.SetSmoothing then a:SetSmoothing('IN_OUT') end
    g:SetLooping('BOUNCE')
    return g
end
-- The pulse plays only while you attack, with Pulse While Attacking on and Reduce Motion off.
local function ArmPulse()
    local m=mark
    if not (m and m.anim) then return end
    local s=NS.EllesmereHunterCueSettings()
    local live=s.stopMark==true and s.stopMarkPulse~=false and (attack.shoot or attack.melee) and not Calm()
    if live then
        if not m.playing then m.playing=true;m.anim:Play() end
    elseif m.playing then
        m.playing=false;m.anim:Stop();m.frame:SetAlpha(1)
    end
end
local function HostFrame()
    local f=_G[MARK_HOST]
    if type(f)=='table' and type(f.GetFrameLevel)=='function' and type(f.GetObjectType)=='function' then return f end
end
-- Out of combat only (the host is Ellesmere's secure frame): make our parent frame, size and place it, then hand it
-- to the helper (a restricted client queues the container itself).
local function ApplyMark()
    if not MarkOn() then return end
    if NS.InCombat() then NS.AfterCombat(MARK_KEY,ApplyMark);return end
    local host=HostFrame()
    if not host then return end -- retried on PLAYER_ENTERING_WORLD
    local A=NS.NativeAuras
    if not (type(A)=='table' and type(A.Acquire)=='function') then return end
    local size=NS.EllesmereHunterCueSettings().stopMarkSize
    if not mark then
        local f=CreateFrame('Frame',nil,host)
        if f.EnableMouse then f:EnableMouse(false) end
        mark={frame=f,playing=false,anim=MarkPulse(f),spec={unit='target',filter='HARMFUL|PLAYER',build=BuildSlot}}
    end
    local f=mark.frame
    if mark.host~=host then
        mark.host=host
        if f:GetParent()~=host then f:SetParent(host) end
        f:ClearAllPoints();f:SetPoint('CENTER',host,'CENTER',0,0)
    end
    local lvl=NS.SafeNumber(Read(host.GetFrameLevel,host))
    if lvl and f.SetFrameLevel then f:SetFrameLevel(lvl+5) end
    f:SetSize(size,size);f:Show()
    local ids=markIds
    for i=#ids,1,-1 do ids[i]=nil end
    for i=1,#H.STOP_MARK_IDS do ids[#ids+1]=H.STOP_MARK_IDS[i] end
    if H.SCARE_BEAST==true then for i=1,#H.SCARE_BEAST_IDS do ids[#ids+1]=H.SCARE_BEAST_IDS[i] end end
    local spec=mark.spec
    spec.spellIDs,spec.parent,spec.size=ids,f,{size,size}
    -- The same owner key and build every time: a repeat call reuses the container (helper rule 7). A refusal leaves
    -- no mark: unknown stays quiet.
    mark.handle=A.Acquire(MARK_KEY,spec)
    ArmPulse()
end
local function RetireMark()
    NS.CancelAfterCombat(MARK_KEY)
    local m=mark
    if not m then return end
    if m.handle then m.handle:Release();m.handle=nil end
    if m.playing then m.playing=false;if m.anim then m.anim:Stop() end;m.frame:SetAlpha(1) end
    m.frame:Hide()
end
-- The held color on the slot's fill, out of combat only (a call on the engine's slot can raise while auras are
-- secret): one pcall at the boundary.
function H.PaintMark()
    local m=mark
    if not (m and m.fill) or NS.InCombat() then return end
    local c=HeldColour()
    pcall(m.fill.SetColorTexture,m.fill,c[1],c[2],c[3],1)
end
local function MarkEvent(event)
    if event=='START_AUTOREPEAT_SPELL' then attack.shoot=true
    elseif event=='STOP_AUTOREPEAT_SPELL' then attack.shoot=false
    elseif event=='PLAYER_ENTER_COMBAT' then attack.melee=true
    elseif event=='PLAYER_LEAVE_COMBAT' then attack.melee=false
    elseif event=='PLAYER_ENTERING_WORLD' then
        if not (mark and mark.handle) then ApplyMark() end
        return
    end
    ArmPulse()
end
H.MarkEvent=MarkEvent
function H.SyncStopMark()
    NS.OffAll(MARK_KEY)
    if not MarkOn() then RetireMark();return end
    local spell=C_Spell and C_Spell.IsCurrentSpell
    attack.shoot=Read(spell,AUTO_SHOT)==true
    attack.melee=Read(spell,AUTO_ATTACK)==true
    for _,event in ipairs({'START_AUTOREPEAT_SPELL','STOP_AUTOREPEAT_SPELL','PLAYER_ENTER_COMBAT','PLAYER_LEAVE_COMBAT','PLAYER_ENTERING_WORLD'}) do
        NS.On(event,MARK_KEY,MarkEvent)
    end
    ApplyMark();ArmPulse()
end
function H.StopMarkState() return mark,attack end

-------------------------------------------------------------------------------
-- Events: only for the cues that are on.
-------------------------------------------------------------------------------
local KEY='hunterCues'
local listening=false -- events subscribed (any cue on)
local function All()
    if not Hunter() then
        for i=1,#HUNTER_KEYS do Hide(HUNTER_KEYS[i]) end
        CombatTick(false);H.CheckReactive()
        return
    end
    H.CheckFeign();H.CheckGrowl();H.CheckTracking();H.CheckMark();H.CheckBuffs()
    local s=NS.EllesmereHunterCueSettings()
    CombatTick(s.notShooting and InCombat())
    H.CheckNotShooting();H.CheckReactive()
end
local REPAINT='hunterCues.repaint'
local markAll
-- The coalesced All(); at once in a world without the kit's coalescer.
function H.RepaintSoon()
    if markAll==nil then markAll=NS.Repainter and NS.Repainter(REPAINT,function() if listening then All() end end) or false end
    if markAll then markAll() else All() end
end
function H.OnEvent(_,event,unit,_,spellID)
    if event=='UNIT_SPELLCAST_SUCCEEDED' then
        if unit=='player' and Num(spellID) and spellID==FEIGN_DEATH then H.FeignCast() end
        return
    end
    if event=='PLAYER_REGEN_DISABLED' then combatFlag=true elseif event=='PLAYER_REGEN_ENABLED' then combatFlag=false end
    -- F4.RF-P1 (PERF-03): a target change resets Not Shooting now (an edge); the checks, which re-read live state,
    -- run once on the next frame however often the target changes in it.
    if event=='PLAYER_TARGET_CHANGED' then notShootSince=nil;Hide('notShooting');H.RepaintSoon();return end
    if event=='UNIT_FLAGS' then H.CheckFeign();return end
    if event=='START_AUTOREPEAT_SPELL' then shooting=true elseif event=='STOP_AUTOREPEAT_SPELL' then shooting=false end
    if event=='UNIT_AURA' then
        if unit=='target' then H.CheckMark() elseif unit=='player' then H.CheckFeign();H.CheckBuffs() end
        return
    end
    if event=='SPELL_UPDATE_USABLE' then H.CheckReactive();return end
    All()
end
-- The hub calls fn(event, ...): the same handler without the frame argument.
local function OnHub(event,...) H.OnEvent(nil,event,...) end
H.OnHub=OnHub
local CUE_KEYS={'feign','feignResist','growl','tracking','huntersMark','trueshot','rapidKilling','notShooting'}
-- Unit events always name their units in one order, so one key keeps one unit set per event.
local function On(event,u1,u2) NS.On(event,KEY,OnHub,u1,u2) end
-- Run by NS.SyncEllesmereHunterCues (CorePetCues.lua) after the pet cue.
function H.Sync()
    local s=NS.EllesmereHunterCueSettings()
    NS.OffAll(KEY)
    H.SyncStopMark() -- the Stop Attacking Mark keeps its own events (key hunterStopMark), whatever else is on
    local hunter=Hunter()
    H.ArmTrackingClick(nil)
    combatFlag=nil
    shooting=Read(C_Spell and C_Spell.IsCurrentSpell,75)==true
    if hunter and s.beastTooltip then HookTooltip() end
    local any=hunter and (s.feign or s.growl or s.tracking or s.reactive or s.huntersMark or s.trueshot or s.rapidKilling or s.notShooting)
    listening=any and true or false
    if not any then
        for _,key in ipairs(CUE_KEYS) do Hide(key) end
        CombatTick(false);notShootSince=nil
        resistToken=resistToken+1;feignAt=nil
        NS.Driver(FEIGN_JOB,nil)
        H.CheckReactive(true);return
    end
    for _,event in ipairs({'PLAYER_ENTERING_WORLD','PLAYER_REGEN_ENABLED','PLAYER_REGEN_DISABLED','PLAYER_TARGET_CHANGED'}) do On(event) end
    local auras=s.feign or s.huntersMark or s.trueshot or s.rapidKilling
    if auras then On('UNIT_AURA','player','target') end
    if s.notShooting then On('START_AUTOREPEAT_SPELL');On('STOP_AUTOREPEAT_SPELL') end
    if s.feign then On('UNIT_SPELLCAST_SUCCEEDED','player');On('UNIT_FLAGS','player') end
    if s.growl then On('PET_BAR_UPDATE');On('GROUP_ROSTER_UPDATE');On('UNIT_PET','player') end
    if s.tracking then On('MINIMAP_UPDATE_TRACKING');On('SPELLS_CHANGED') end
    -- The action bar slot and page events belong to the shared button glow path.
    if s.reactive then On('SPELL_UPDATE_USABLE');On('SPELLS_CHANGED') end
    if s.trueshot or s.rapidKilling then On('SPELLS_CHANGED') end
    H.CheckReactive(true) -- a changed glow style redraws
    All()
end
if NS.HunterTalents and NS.HunterTalents.OnChange then NS.HunterTalents.OnChange(function() if listening then H.CheckTracking() end end) end

-- Previews (review C5): one sample per cue for 3 s, then the live checks take over again.
local SAMPLES={feign={'Cancel Feign Death (30s)','red',true},
    growl={'Growl Is On - Turn It Off In A Group','amber'},tracking={'Track Beasts','amber'},
    petIdle={'Pet Idle - Send It In','amber',true},huntersMark={"Hunter's Mark",'amber'},
    trueshot={'Trueshot Aura','amber'},rapidKilling={'Rapid Killing - Next Shot +10%','accent'},
    notShooting={'Not Shooting - Start Auto Shot','amber',true}}
local previewTokens,previewActive={},{}
-- A changed option ends every cue sample at once (polish round 2026-10-06: previews never linger).
function H.EndPreviews()
    for key in pairs(previewActive) do
        previewActive[key]=nil;previewTokens[key]=(previewTokens[key] or 0)+1;Hide(key)
    end
end
function H.Preview(key)
    local sample=SAMPLES[key]
    if not sample then return end
    previewTokens[key]=(previewTokens[key] or 0)+1
    local token=previewTokens[key]
    previewActive[key]=true
    local colour=sample[2]=='red' and RED or AMBER
    if sample[2]=='accent' and EUI.GetAccentColor then colour={EUI.GetAccentColor()} end
    Show(key,sample[1]..(key=='tracking' and H.TrackingBonus() or '')..' (Preview)',colour,sample[3])
    if C_Timer and C_Timer.After then
        C_Timer.After(3,function()
            if token~=previewTokens[key] then return end
            previewActive[key]=nil
            Hide(key)
            if listening then All() end
        end)
    end
end

-- Options read and write the live settings table on every get and set (player report A1,
-- 2026-10-07: a table captured at build time was orphaned by a profile switch or import).
-- The kit's live settings view (Bootstrap); a plain one where the kit is not loaded (test worlds).
local function LiveTable(get)
    if NS.EllesmereLiveSettings then return NS.EllesmereLiveSettings(get) end
    return setmetatable({},{__index=function(_,k) return get()[k] end,__newindex=function(_,k,v) get()[k]=v end})
end
-- The HUNTER CUES rows, built for NS.AddEllesmereHunterCueOptions (CorePetCues.lua). The Pet Idle row
-- is the core pet cue's own (its preview and lane rows).
function H.AddOptions(Row)
    local s=LiveTable(NS.EllesmereHunterCueSettings)
    local P=NS.PetCues
    local function Set(key,v) H.EndPreviews();P.EndPreview();s[key]=v;NS.SyncEllesmereHunterCues() end
    -- A seconds slider for a cog (review C6): rejects values outside its limits.
    local function Seconds(label,key,step,tip)
        local l=LIMITS[key]
        return {type='slider',label=label,min=l[1],max=l[2],step=step,tooltip=tip,get=function() return s[key] end,
            set=function(v) if type(v)=='number' and v>=l[1] and v<=l[2] then s[key]=v end end}
    end
    -- Each lane cue: its lane and sound in the cog (review C3) and a preview eye (review C5).
    local function Cue(cfg,key)
        cfg.preview={tip='Preview the cue',duration=3,show=function() H.Preview(key) end,hide=H.EndPreviews,
            disabled=function() return not s[key] end,disabledTooltip=cfg.text}
        if NS.AttachEllesmereWarningOverrides then NS.AttachEllesmereWarningOverrides(cfg,key,function() return s[key]==true end) end
        return cfg
    end
    local feign={type='toggle',text='Feign Death Cue',tooltip='Feign Death Resisted when the cast lands but you are not feigning, and a countdown before Feign Death kills you after 6 minutes.',
        getValue=function() return s.feign end,setValue=function(v) Set('feign',v) end}
    feign.cog={title='Feign Death',disabled=function() return not s.feign end,disabledTooltip='Feign Death Cue',rows={
        {type='slider',label='Countdown From (sec)',min=60,max=330,step=30,tooltip='Seconds into Feign Death when the countdown starts. It turns red for the last 30 seconds.',
            get=function() return s.feignWarn end,set=function(v) if type(v)=='number' and v>=60 and v<=330 then s.feignWarn=v end end},
        Seconds('Resisted Cue Hold (sec)','feignResistHold',.5,'How long Feign Death Resisted stays on screen.')}}
    local growl={type='toggle',text='Growl Cue',tooltip='Out of combat: Growl autocast on in a dungeon or a group with a tank (it takes threat from the tank).',
        getValue=function() return s.growl end,setValue=function(v) Set('growl',v) end}
    growl.cog={title='Growl Cue',disabled=function() return not s.growl end,disabledTooltip='Growl Cue',rows={
        {type='toggle',label='Also When Off While Solo',tooltip='Also reminds you when Growl autocast is off while solo, where your pet should hold the mob.',
            get=function() return s.growlSolo end,set=function(v) Set('growlSolo',v) end}}}
    local tracking={type='toggle',text='Tracking Cue',tooltip='With Improved Tracking learned, names the Track spell that matches your target out of combat (1% more damage to that type per talent rank). Click To Switch (cog) lets a click on the cue start that tracking.',
        getValue=function() return s.tracking end,setValue=function(v) Set('tracking',v) end}
    tracking.cog={title='Tracking Cue',disabled=function() return not s.tracking end,disabledTooltip='Tracking Cue',rows={
        {type='toggle',label='Click To Switch',tooltip='Out of combat, clicking the Tracking Cue casts the Track spell it names. Hidden in combat.',
            get=function() return s.trackingClick end,set=function(v) Set('trackingClick',v==true) end}}}
    -- H-RET-1 (F4.H3r): Stop Attack and Trap Broken are retired, so the eight cue halves pair evenly.
    Row(Cue(feign,'feign'),Cue(growl,'growl'))
    Row(Cue(tracking,'tracking'),P.IdleRow(s,Set))
    local notShooting={type='toggle',text='Not Shooting Cue',
        tooltip='In combat, above your character: your hostile target is in shooting range and Auto Shot has been off for the time set in the cog (after Disengage, Feign Death or Scatter Shot). Quiet while you cast or feign.',
        getValue=function() return s.notShooting end,setValue=function(v) Set('notShooting',v) end}
    notShooting.cog={title='Not Shooting Cue',disabled=function() return not s.notShooting end,disabledTooltip='Not Shooting Cue',rows={
        Seconds('Not Shooting For (sec)','notShootingDelay',.5,'How long Auto Shot is off in shooting range before the cue shows.')}}
    -- Explanations live in the tooltips (Ellesmere style, polish round 2026-10-06).
    notShooting.tooltip=notShooting.tooltip..' Shooting range is the range indicator\'s.'
    -- G-NEW-33 (G33R-6): greyed while Next Shot shows the Mark (H.MarkHome), with its label; the saved choice stays.
    local mark=Cue({type='toggle',text='Hunter\'s Mark Cue',tooltip='Out of combat: an elite, rare elite or boss target without your Hunter\'s Mark. In combat the target\'s auras are hidden from addons, so it stays quiet.',
        disabled=H.MarkHome,disabledTooltip='This option requires Next Shot Advisor off, or its Display set to Button Highlight',
        getValue=function() return s.huntersMark end,setValue=function(v) Set('huntersMark',v) end},'huntersMark')
    mark.preview.disabled=function() return not s.huntersMark or H.MarkHome() end
    mark.preview.disabledTooltip=function() return H.MarkHome() and mark.disabledTooltip or mark.text end
    Row(mark,Cue(notShooting,'notShooting'))
    Row(Cue({type='toggle',text='Trueshot Aura Cue',tooltip='Out of combat, with the Trueshot Aura talent learned, when the aura is not on you.',
        getValue=function() return s.trueshot end,setValue=function(v) Set('trueshot',v) end},'trueshot'),
        Cue({type='toggle',text='Rapid Killing Cue',tooltip='Out of combat, with the Rapid Killing talent: shows while your next Shot deals more damage (10% per talent rank), so you can open the next pull with it. In combat your auras are hidden from addons, so it stays quiet.',
        getValue=function() return s.rapidKilling end,setValue=function(v) Set('rapidKilling',v) end},'rapidKilling'))
    -- H-RET-1A (F4.H3rA): the Stop Attacking Mark and its pulse as one pair row, the section's fifth. The master's
    -- eye adds a target-bar sample to the header (untimed, ends on page leave); the swatch is the held color; the
    -- cog holds the size. Pulse While Attacking is kept through the section Reset (it is a switch, not a look).
    local function Refresh() if NS.QueueEllesmereRefresh then NS.QueueEllesmereRefresh() end end
    local function MarkOff() return not s.stopMark end
    local WHY='Stop Attacking Mark'
    local stopMark={type='toggle',text=WHY,
        tooltip='While your Freezing Trap or Scatter Shot holds your target, a mark with the spell\'s icon sits on the target frame, so you know not to attack it. It pulses while you Auto Shot or melee the target, and disappears the moment the effect breaks or ends. Only your own crowd control counts.',
        getValue=function() return s.stopMark end,setValue=function(v) Set('stopMark',v==true);Refresh() end}
    stopMark.preview={tip='Preview the mark on the target bar in the header',disabled=MarkOff,disabledTooltip=WHY,
        show=function() H.SetMarkPreview(true) end,hide=function() H.SetMarkPreview(false) end}
    local sw=NS.EllesmereColorSwatch and NS.EllesmereColorSwatch('ccHeld','Held Color')
    if sw then
        local set=sw.setValue
        sw.setValue=function(...) set(...);H.PaintMark();Refresh() end
        sw.disabled,sw.disabledTooltip=MarkOff,WHY
        stopMark.swatches={sw}
    end
    stopMark.cog={title=WHY,disabled=MarkOff,disabledTooltip=WHY,rows={
        {type='slider',label='Mark Size',min=16,max=40,step=1,tooltip='The width and height of the mark, in pixels.',
            get=function() return s.stopMarkSize end,
            set=function(v) if type(v)=='number' and v>=16 and v<=40 then s.stopMarkSize=v;NS.SyncEllesmereHunterCues();Refresh() end end}}}
    local pulse={type='toggle',text='Pulse While Attacking',
        tooltip='The mark pulses while you Auto Shot or melee the held target. Off keeps it still. Reduce Motion also keeps it still.',
        disabled=MarkOff,disabledTooltip=WHY,
        getValue=function() return s.stopMarkPulse end,setValue=function(v) Set('stopMarkPulse',v==true);Refresh() end}
    Row(stopMark,pulse)
    -- The reactive glow and its Ellesmere glow style (Match Action Bars by default, today's look)
    -- as one pair: RefinementOptions shows them as REACTIVE GLOWS beside the cues (G15, agent T).
    local reactive={type='toggle',text='Mongoose Bite / Counterattack Glow',tooltip='While Mongoose Bite (after a dodge) or Counterattack (after a parry) can be cast, its action buttons glow like a proc, using your Action Bars Proc Glow style and color.',
        getValue=function() return s.reactive end,setValue=function(v) Set('reactive',v) end}
    local glowRow=NS.EllesmereGlowRow and NS.EllesmereGlowRow('Reactive',NS.EllesmereHunterCueSettings,function() NS.SyncEllesmereHunterCues() end,
        {prefix='reactiveGlow',disabled=function() return not s.reactive end,why='Mongoose Bite / Counterattack Glow'})
    if glowRow then glowRow.text=glowRow.text..' Style' end
    Row(reactive,glowRow or EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
    -- REACTIVE GLOWS' own Reset (H-41, F5.N34b; RefinementOptions picks it into that section only): the glow
    -- style back to Match Action Bars (the set-once default); the glow's on/off stays.
    if glowRow then
        local reactiveReset=P.SectionReset('Reactive Glows',H.ResetReactive,
            'Restores the reactive glow style to Match Action Bars. Mongoose Bite / Counterattack Glow stays on or off.',{'Mongoose Bite / Counterattack Glow'})
        reactiveReset.solo=true
        Row(reactiveReset,EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
    end
    Row({type='toggle',text='Beast Tooltip',tooltip='On beasts: family, attack speed (fast ones in gold) and whether their level lets you tame them, plus what the family teaches and eats on Forever (Fox and the new family abilities included). Forever allows no taming above your level. Level only: no game API says whether a beast is tameable.',
        getValue=function() return s.beastTooltip end,setValue=function(v) Set('beastTooltip',v) end},EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
    -- D8 / H-41 (F1.11): HUNTER CUES' own Reset (RefinementOptions picks it into that section only).
    Row(P.SectionReset('Hunter Cues',function() H.EndPreviews();H.ResetStopMarkColour();P.ResetCueSection(H.RESET_COG_KEYS,H.RESET_CUE_KEYS) end,
        'Restores the hunter cue timers, cog options, lanes and sounds, the mark size and the held color. Which cues are on, and Pulse While Attacking, stay as they are.',H.RESET_KEEPS),
        EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
end
-- Reset Reactive Glows (H-41): every reactiveGlow* key goes, so the kit's set-once default (Match Action Bars) returns.
function H.ResetReactive()
    local raw=NS.EllesmereHunterCueSettings()
    local drop={}
    for k in pairs(raw) do if type(k)=='string' and k:find('^reactiveGlow') then drop[#drop+1]=k end end
    for _,k in ipairs(drop) do raw[k]=nil end
    if NS.InvalidateSettings then NS.InvalidateSettings('hunterCues') end
    NS.EllesmereHunterCueSettings();NS.SyncEllesmereHunterCues()
end
-- The settings HUNTER CUES' Reset restores (the reactive glow and Beast Tooltip have their own sections).
H.RESET_COG_KEYS={'feignWarn','feignResistHold','growlSolo','trackingClick','notShootingDelay','petIdleDelay','stopMarkSize'}
H.RESET_CUE_KEYS={'feign','growl','tracking','petIdle','huntersMark','notShooting','trueshot','rapidKilling'}
-- The rows it keeps on purpose (which cues are on; VA-6): the options stress test reads this list.
H.RESET_KEEPS={'Feign Death Cue','Growl Cue','Tracking Cue','Pet Idle Cue',"Hunter's Mark Cue",
    'Not Shooting Cue','Trueshot Aura Cue','Rapid Killing Cue','Stop Attacking Mark','Pulse While Attacking'}
-- H-RET-1A: the Held Color token goes back to the Forever palette with the Reset; both toggles stay (a switch).
function H.ResetStopMarkColour()
    local saved=type(FHKEllesmereDB)=='table' and FHKEllesmereDB.hunterColors
    if type(saved)=='table' then saved.ccHeld=nil end
    if NS.ApplyEllesmereHunterColours then NS.ApplyEllesmereHunterColours() end
    H.PaintMark()
end
-- Live page preview (Hunter > Cues header, G15, agent T 2026-10-07): sample cue lines in the
-- warning lane's own font, size and outline (Warnings.lua) and the cue colors. The cues you have
-- on (up to three), else three samples. Returns height, width and a repaint function; alone
-- (embedded not set) it repaints itself on every page refresh. Nothing during the search prebuild.
local SAMPLE_ORDER={'feign','growl','tracking','petIdle','huntersMark','notShooting','trueshot','rapidKilling'}
H.SAMPLE_ORDER=SAMPLE_ORDER
-- Click-to-scroll (G-NEW-7 5.3): each sample line leads to its own cue's row (H.RESET_KEEPS labels).
local PREVIEW_MAP={}
for i,k in ipairs(H.RESET_CUE_KEYS) do PREVIEW_MAP[k]={'HUNTER CUES',H.RESET_KEEPS[i]} end
PREVIEW_MAP.stopMark={'HUNTER CUES','Stop Attacking Mark'} -- the header's target-bar sample leads to its row (H-RET-1A)
H.PREVIEW_MAP=PREVIEW_MAP
-- L360-01: the three lines are made once per header host and repainted on a rebuild (as HunterNextShot.lua's
-- pv.boxes); three new lines per build stacked stale samples under the new ones. The page refresh is
-- registered once per host.
local previewLines=setmetatable({},{__mode='k'})
-- H-RET-1A header sample (BWR-31): the master's eye (untimed, ends on page leave) adds a mini target bar with the mark
-- centred on it, the crowd control spell's icon inset, and the looping pulse while Pulse While Attacking is on (still
-- under Reduce Motion). Made once per header host with the lines (no frame on a repaint, N4) and painted in place on
-- Mark Size, Pulse While Attacking and Held Color; it adds its height only while the eye is on.
local markPreview=false
function H.SetMarkPreview(on)
    markPreview=on==true
    if NS.QueueEllesmereRefresh then NS.QueueEllesmereRefresh() end
end
function H.PreviewSampleFor(parent) local pv=previewLines[parent];return pv and pv.sample end -- read by the mocked tests
local function MakeSample(parent)
    local bar=parent:CreateTexture(nil,'ARTWORK');bar:SetColorTexture(.18,.62,.22,1)
    local m=CreateFrame('Frame',nil,parent)
    if m.EnableMouse then m:EnableMouse(false) end
    local edge=m:CreateTexture(nil,'BACKGROUND');edge:SetAllPoints(m);edge:SetColorTexture(0,0,0,1)
    local fill=m:CreateTexture(nil,'BACKGROUND',nil,1)
    fill:SetPoint('TOPLEFT',m,'TOPLEFT',1,-1);fill:SetPoint('BOTTOMRIGHT',m,'BOTTOMRIGHT',-1,1)
    local icon=m:CreateTexture(nil,'ARTWORK')
    icon:SetPoint('TOPLEFT',m,'TOPLEFT',4,-4);icon:SetPoint('BOTTOMRIGHT',m,'BOTTOMRIGHT',-4,4)
    if icon.SetTexCoord then icon:SetTexCoord(.08,.92,.08,.92) end
    local tex=C_Spell and Read(C_Spell.GetSpellTexture,3355)
    if tex~=nil then icon:SetTexture(tex) end
    return {bar=bar,mark=m,fill=fill,anim=MarkPulse(m),playing=false}
end
local function PaintSample(pv,parent,owner,y,s)
    local sm=pv.sample
    if not (markPreview and s.stopMark==true) then
        if sm then
            sm.bar:Hide();sm.mark:Hide()
            if sm.playing then sm.playing=false;if sm.anim then sm.anim:Stop() end;sm.mark:SetAlpha(1) end
        end
        return 0
    end
    if not sm then sm=MakeSample(parent);pv.sample=sm end
    local size=s.stopMarkSize
    local barH=math.max(18,size+6)
    sm.bar:ClearAllPoints();sm.bar:SetPoint('TOP',parent,'TOP',0,y-4);sm.bar:SetSize(220,barH);sm.bar:Show()
    sm.mark:ClearAllPoints();sm.mark:SetPoint('CENTER',sm.bar,'CENTER',0,0);sm.mark:SetSize(size,size);sm.mark:Show()
    local c=HeldColour();sm.fill:SetColorTexture(c[1],c[2],c[3],1)
    local live=s.stopMarkPulse~=false and not Calm() and sm.anim~=nil
    if live and not sm.playing then sm.playing=true;sm.anim:Play()
    elseif not live and sm.playing then sm.playing=false;if sm.anim then sm.anim:Stop() end;sm.mark:SetAlpha(1) end
    if owner then NS.PreviewHit(owner,sm.mark,'stopMark') end
    return barH+10
end
function NS.BuildEllesmereHunterCuePreview(parent,width,embedded)
    if type(parent)~='table' or not parent.CreateFontString then return 0 end
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then return 0 end
    local pv=previewLines[parent]
    local fresh=not pv
    if fresh then
        pv={lines={}}
        for i=1,3 do pv.lines[i]=parent:CreateFontString(nil,'OVERLAY') end
        previewLines[parent]=pv
    end
    pv.owner=NS.PreviewOwner and NS.PreviewOwner('hunterCues','lines',PREVIEW_MAP)
    pv.room=(type(width)=='number' and width>0 and width or 400)-16 -- the cell's width less a margin
    if not fresh then
        local h=pv.Paint()
        if not embedded and not pv.refresh and type(EUI.RegisterWidgetRefresh)=='function' then
            pv.refresh=true;pcall(EUI.RegisterWidgetRefresh,function() pcall(pv.Paint) end)
        end
        return h,type(width)=='number' and width or 400,pv.Paint
    end
    local lines=pv.lines
    local function Paint()
        local owner,room=pv.owner,pv.room
        if owner then NS.PreviewPaintBegin(owner,parent) end
        local s=NS.EllesmereHunterCueSettings()
        local keys={}
        -- G-NEW-33: a stood-down Mark cue leaves the sample.
        for _,k in ipairs(SAMPLE_ORDER) do if s[k]==true and #keys<3 and not (k=='huntersMark' and H.MarkHome()) then keys[#keys+1]=k end end
        if #keys==0 then keys={'feign','petIdle','notShooting'} end
        local C=NS.Colours or {}
        local y=-10
        for i,fs in ipairs(lines) do
            local sample=keys[i] and SAMPLES[keys[i]]
            if sample then
                local size=NS.PaintEllesmereWarningSample and NS.PaintEllesmereWarningSample(fs,sample[3]==true)
                if type(size)~='number' then size=20;fs:SetFont(Read(EUI.GetFontPath,'extras') or 'Fonts\\FRIZQT__.TTF',size,'OUTLINE') end
                local c=sample[2]=='red' and (C.alert or RED) or sample[2]=='accent' and {Read(EUI.GetAccentColor)} or (C.caution or AMBER)
                if type(c[1])~='number' then c=AMBER end
                fs:ClearAllPoints();fs:SetPoint('TOP',parent,'TOP',0,y);fs:SetText(sample[1])
                -- RU-B9-01: in a half-width header cell (beside Next Shot) a long sample at the lane's size would
                -- spill past its cell: scale it down to fit, never cut it (FontString SetTextScale, documented).
                local scale=1
                if fs.SetTextScale then
                    fs:SetTextScale(1)
                    local measure=fs.GetUnboundedStringWidth or fs.GetStringWidth
                    local ok,w=pcall(measure,fs)
                    if ok and type(w)=='number' and not (NS.IsSecret and NS.IsSecret(w)) and w>room then scale=math.max(.4,room/w) end
                    fs:SetTextScale(scale)
                end
                if fs.SetTextColor then fs:SetTextColor(c[1],c[2],c[3],1) end
                fs:Show()
                y=y-(size*scale+6)
                if owner then NS.PreviewHit(owner,fs,keys[i]) end
            else fs:Hide() end
        end
        y=y-PaintSample(pv,parent,owner,y,s)
        if owner then NS.PreviewPaintEnd(owner) end
        H.PreviewLines=#keys -- read by the mocked tests
        return -y+6
    end
    pv.Paint=Paint
    local h=Paint()
    if not embedded and type(EUI.RegisterWidgetRefresh)=='function' then pv.refresh=true;pcall(EUI.RegisterWidgetRefresh,function() pcall(Paint) end) end
    return h,type(width)=='number' and width or 400,Paint
end

