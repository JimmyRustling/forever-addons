if EUI_CLIENT_BLOCKED then return end
-- Ease world cues, and our nameplate opacity extras over Ellesmere's own opacity.
-- Audit 2026-10-07 (Batch 2b P3: A10, A11, C12, C33, C39): nothing here sweeps the plates. The
-- opacity extras adjust Ellesmere's alpha after its own ns.NT_Apply ran (post-hook) (Dead Zone Out of Range and its
-- Range_SweepBeyond wrapper, Tier C C3, are retired: F4.CUT-1, cut list H2),
-- and the marker fades repaint when Ellesmere's verdict for a plate changes.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end

local states=setmetatable({},{__mode='k'})
local animations=setmetatable({},{__mode='k'})
local guides=setmetatable({},{__mode='k'})
local function IsSecret(v) return issecretvalue~=nil and issecretvalue(v)==true end
local function Public(v) return not IsSecret(v) end
local function Number(v)
    return Public(v) and type(v)=='number' and v==v and v>-math.huge and v<math.huge
end
local function Enabled() return FHKEllesmereDB and FHKEllesmereDB.cueFades==true end
local function Identity(unit)
    local guid=unit and UnitGUID and UnitGUID(unit)
    return Public(guid) and guid or unit
end
-- Ellesmere's nameplate module through the one accessor (the public EllesmereNameplates_NS).
local function NP()
    local np=NS.EUIModule and NS.EUIModule('EllesmereUINameplates') or _G.EllesmereNameplates_NS
    return type(np)=='table' and type(np.plates)=='table' and np or nil
end
-- An Ellesmere private field through the kit funnel (nil when missing or secret).
local function Field(obj,key)
    if NS.EUIField then return NS.EUIField(obj,key) end
    local v=type(obj)=='table' and rawget(obj,key) or nil
    if IsSecret(v) then return nil end
    return v
end
function NS.ResetEllesmereCueAlpha(region)
    local s=states[region]
    if not s then return end
    if s.group then s.group:Stop() end
    states[region]=nil
    region:SetAlpha(s.base)
end
local function WriteAlpha(region,s,alpha)
    s.writing=true;region:SetAlpha(alpha);s.writing=false
end
function NS.SetEllesmereCueAlpha(region,unit,alpha)
    if not region or not Number(alpha) then return end
    alpha=math.max(0,math.min(1,alpha))
    if not Enabled() then
        NS.ResetEllesmereCueAlpha(region)
        region:SetAlpha(alpha)
        return
    end
    local key=Identity(unit)
    local s=states[region]
    if not s then
        local base=region:GetAlpha()
        s=animations[region] or {}
        s.base=Number(base) and base or 1
        s.key,s.target,s.running,s.factor=nil,nil,false,nil
        states[region]=s
        if not s.group then
            local group=region:CreateAnimationGroup()
            local anim=group:CreateAnimation('Alpha')
            anim:SetDuration(.23);anim:SetSmoothing('OUT');group:SetToFinalAlpha(true)
            group:SetScript('OnFinished',function()
                if states[region]~=s then return end
                s.running=false;WriteAlpha(region,s,s.target)
            end)
            s.group,s.anim=group,anim
            animations[region]=s
            hooksecurefunc(region,'SetAlpha',function(_,value)
                if states[region]~=s or s.writing then return end
                if not Number(value) then
                    s.group:Stop();s.running=false;states[region]=nil;return
                end
                -- Native settings remain the base opacity while our fade is active.
                s.base=value
                if s.factor then
                    s.group:Stop();s.running=false;s.target=value*s.factor
                    WriteAlpha(region,s,s.target)
                end
            end)
        end
    end
    if s.key and s.key~=key then
        s.group:Stop();s.running=false;s.target=alpha;s.key=key;WriteAlpha(region,s,alpha)
        return
    end
    if NS.EllesmereReduceMotion and NS.EllesmereReduceMotion() then
        s.group:Stop();s.running=false;s.target=alpha;s.key=key;WriteAlpha(region,s,alpha);return
    end
    if s.target==alpha then return end
    local from=s.target or s.base
    if s.running then
        local ok,p=pcall(s.anim.GetSmoothProgress,s.anim)
        if ok and Number(p) then from=s.from+(s.target-s.from)*math.max(0,math.min(1,p)) end
    end
    s.group:Stop()
    s.key,s.from,s.target,s.running=key,from,alpha,true
    WriteAlpha(region,s,from)
    s.anim:SetFromAlpha(from);s.anim:SetToAlpha(alpha);s.group:Play()
end

-- Ellesmere's own range verdict for a plate unit (audit C39): its public sweep function, asked with
-- the cutoff its nameplate fade uses, so the answer comes from (and stays in) its per-unit cache.
-- true beyond, false in range, nil unknown.
local function NativeCutoff(np)
    local f=EUI.Range_GetAttackCutoff
    if type(f)~='function' then return nil end
    local db=np and np.db
    local p=type(db)=='table' and db.profile or nil
    local custom=type(p)=='table' and p.outOfRangeMode=='custom' and p.outOfRangeCustomRange or nil
    local cutoff=f(custom)
    return Number(cutoff) and cutoff or nil
end
NS.EllesmereNativeRangeCutoff=function() return NativeCutoff(NP()) end
function NS.EllesmerePlateBeyond(unit,cutoff)
    local f=EUI.Range_SweepBeyond
    if type(f)~='function' or type(unit)~='string' then return nil end
    local v=f(unit,cutoff or NativeCutoff(NP()))
    if IsSecret(v) or type(v)~='boolean' then return nil end
    return v
end

local function Visible(region)
    if not region then return false end
    if region.IsVisible then return region:IsVisible() end
    local parent=region.GetParent and region:GetParent()
    return region:IsShown() and (not parent or parent:IsShown())
end
local function Marker(region,unit,beyond)
    if not region then return end
    -- CODEC-1: off since the last sync (a profile switch in combat), the marker goes back to its own opacity.
    if not Visible(region) or not Enabled() then NS.ResetEllesmereCueAlpha(region);return end
    local value=FHKEllesmereDB and FHKEllesmereDB.cueOutAlpha
    if not Number(value) then value=.28 end
    local s=states[region]
    local base=s and s.base or region:GetAlpha()
    if not Number(base) then return end
    local factor=beyond and math.max(0,math.min(1,value)) or 1
    NS.SetEllesmereCueAlpha(region,unit,base*factor)
    s=states[region]
    if s then s.factor=factor end
end
-- One plate's raid markers and guide cues: eased to Marker Out Of Range % while Ellesmere's verdict
-- says beyond, back to their own opacity in range.
local function MarkPlate(plate,cutoff)
    if not plate then return end
    local unit=plate.unit
    local live=unit~=nil and plate:IsShown()
    -- One verdict per plate, asked only when a visible marker needs it.
    local beyond,asked
    if live and (Visible(plate.raid) or Visible(plate.nameRaid)) then beyond,asked=NS.EllesmerePlateBeyond(unit,cutoff),true end
    if live then
        Marker(plate.raid,unit,beyond)
        Marker(plate.nameRaid,unit,beyond)
    else
        NS.ResetEllesmereCueAlpha(plate.raid)
        NS.ResetEllesmereCueAlpha(plate.nameRaid)
    end
    for region,cue in pairs(guides) do
        if cue.plate==plate then
            if live and unit==cue.unit and Visible(region) then
                if not asked then beyond,asked=NS.EllesmerePlateBeyond(unit,cutoff),true end
                Marker(region,unit,beyond)
            else NS.ResetEllesmereCueAlpha(region) end
        end
    end
end
-- Every plate once (a sync, a raid marker change). Event-driven only: no timer calls it.
function NS.UpdateEllesmereMarkerFades()
    if not Enabled() then return end
    local np=NP()
    if not np then return end
    local cutoff=NativeCutoff(np)
    for _,plate in pairs(np.plates) do MarkPlate(plate,cutoff) end
    for region,cue in pairs(guides) do
        if not (cue.plate and np.plates[cue.unit]==cue.plate) then NS.ResetEllesmereCueAlpha(region) end
    end
end
function NS.RegisterEllesmereGuideCue(region,plate,unit)
    if region then
        local cue=guides[region] or {};guides[region]=cue
        cue.plate,cue.unit=plate,unit
        if Enabled() and plate then MarkPlate(plate) end
    end
end
-- Post-hook on Ellesmere's ns.NT_Apply (its range fade calls it when a plate's verdict changes):
-- the markers of that plate follow. Installed only while Smooth Cue Fades is on.
local markerSeen=setmetatable({},{__mode='k'})
local function MarkerAfterApply(plate)
    if not plate or not plate.unit then return end
    local oor=Field(plate,'_oorCurAlpha')
    local beyond=Number(oor) and oor<1 or false
    if markerSeen[plate]==beyond then return end
    markerSeen[plate]=beyond
    MarkPlate(plate)
end
local function OnMarkerEvent(event,unit)
    if event=='NAME_PLATE_UNIT_ADDED' then
        local np=NP()
        if np and Public(unit) and type(unit)=='string' then MarkPlate(np.plates[unit]) end
    else NS.UpdateEllesmereMarkerFades() end
end

-- Nameplate opacity extras (overlap audit 2026-10-06; audit A10, A11, 2026-10-07). Ellesmere owns
-- plate opacity: Non-Target Opacity, Keep Focus Full Opacity, Range Check and Out of Range Opacity.
-- We only enhance its result:
-- * Mouseover Opacity: the plate Ellesmere's hover effect is on rises to its own opacity (never
--   lowered), set after Ellesmere's ns.NT_Apply and on its own Show/HideHoverEffect.
-- * Keep Target At Full Opacity: the target plate shows at 1 after ns.NT_Apply, even when
--   Ellesmere's Range Check faded it.
-- * Attacking You At Full (G-NEW-25, F4.G25): a plate Ellesmere faded whose unit targets you shows at 1.
-- * Dim Friendly Names (G-NEW-26, F4.G26): friendly player names fade in combat (below; the one feature here that
--   lowers an alpha, on friendly names Ellesmere never fades, and always restored from its own record).
-- We only ever raise Ellesmere's alpha, so its own release (ClearUnit) puts a recycled plate back.
-- enabled has no stored default (suite review SF-4): off until chosen (publishing rule; F1.2). A
-- value the player chose is kept (chosen=true marks it).
local opacityDefaults={mouseover=.75}
local mouseOn,targetOn,attackOn,mouseAlpha=false,false,false,.75
local hovered,lastTarget
local written=setmetatable({},{__mode='k'}) -- plate -> alpha we wrote over Ellesmere's
local function Store()
    local s=type(FHKEllesmereDB)=='table' and FHKEllesmereDB.nameplateOpacity
    return type(s)=='table' and s or nil
end
local function OpacityEnabled()
    if type(FHKEllesmereDB)~='table' then return false end
    local s=Store()
    local on=s and s.enabled
    if type(on)=='boolean' and (on==false or s.chosen==true) then return on end
    return false
end
NS.EllesmereNameplateOpacityEnabled=OpacityEnabled
local function Hunter() return select(2,UnitClass('player'))=='HUNTER' end
-- Hunter Range For Fade is retired (audit A9, 2026-10-07): Ellesmere's Range Check = Custom at the
-- hunter's range does it; a link row on NAMEPLATE OPACITY opens it.
-- Keep Target At Full Opacity (player rule, 2026-10-07: "target should be normal"): the Ellesmere
-- Range Check also fades the target when it is out of range; with this on the target plate always
-- shows at full opacity. Every class; off until chosen.
local function TargetFullEnabled()
    local s=Store()
    local on=s and s.targetFull
    return on==true
end
NS.EllesmereTargetFullOpacityEnabled=TargetFullEnabled
-- Attacking You At Full (G-NEW-25, scopes/G-NEW-25-attacking-you-at-full.md with RV25-1..10): a plate whose unit
-- targets you ignores Ellesmere's Non-Target and Out of Range fades. Every class; off until chosen.
local function AttackFullEnabled()
    local s=Store()
    local on=s and s.attackFull
    return on==true
end
NS.EllesmereAttackFullOpacityEnabled=AttackFullEnabled
-- UO-05: the opacity tiers retired on 2026-10-07 (idle, out, focus, target) and Hunter Range For Fade
-- (A9) are read by nothing; a save that still carries them drops them. F4.CUT-1 (cut list H2): so does the
-- retired Dead Zone Out of Range switch (deadZone).
local function DropRetired(s)
    s.hunterRange,s.idle,s.out,s.focus,s.target,s.deadZone=nil,nil,nil,nil,nil,nil
end
function NS.EllesmereNameplateOpacitySettings()
    if type(FHKEllesmereDB)~='table' then return opacityDefaults end
    local s=FHKEllesmereDB.nameplateOpacity
    if type(s)~='table' then s={};FHKEllesmereDB.nameplateOpacity=s end
    for key,value in pairs(opacityDefaults) do if s[key]==nil then s[key]=value end end
    -- Earlier versions stored enabled=true as the default for everyone: on a published
    -- install that unchosen value goes back to following Ellesmere.
    if s.enabled==true and s.chosen~=true then s.enabled=nil end
    if s.enabled~=nil and type(s.enabled)~='boolean' then s.enabled=nil end
    if s.attackFull~=nil and type(s.attackFull)~='boolean' then s.attackFull=nil end
    if s.friendlyCombat~=nil and type(s.friendlyCombat)~='boolean' then s.friendlyCombat=nil end
    if s.friendlyAlpha~=nil and not Number(s.friendlyAlpha) then s.friendlyAlpha=nil end
    DropRetired(s)
    return s
end
local function MouseoverValue()
    local s=Store()
    local value=s and s.mouseover
    return Number(value) and math.max(0,math.min(1,value)) or opacityDefaults.mouseover
end
-- The secret check comes before any compare (RV25-2: this helper compared first, a bug).
local function IsTarget(unit)
    local v=UnitIsUnit(unit,'target')
    return not IsSecret(v) and v==true
end
-- The plate's unit is on you: it targets you, or you hold its threat (2 or 3). Plain answers only; secret, nil or
-- false keeps Ellesmere's alpha. The compound token is built once per plate token (no string per visit).
local TOKEN=setmetatable({},{__index=function(t,unit) local tok=unit..'target';rawset(t,unit,tok);return tok end})
local function OnYou(unit)
    if IsSecret(unit) or type(unit)~='string' then return false end
    local v=UnitIsUnit(TOKEN[unit],'player')
    if not IsSecret(v) and v==true then return true end
    local threat=UnitThreatSituation and UnitThreatSituation('player',unit)
    return not IsSecret(threat) and type(threat)=='number' and threat>=2
end
-- After Ellesmere's ns.NT_Apply(plate): its own alpha (plate._ntCurAlpha, nil = never faded), raised
-- for the target, a plate on you (only one Ellesmere faded, RV25-4) or the hovered plate, in that order.
-- Enemy plates only (Ellesmere's ns.plates).
local function NativeAlpha(plate)
    local base=Field(plate,'_ntCurAlpha')
    return Number(base) and base or 1
end
local function AfterApply(plate)
    local unit=plate and plate.unit
    if not unit then return end
    local np=NP()
    if not np or np.plates[unit]~=plate then return end
    local base=NativeAlpha(plate)
    local a=base
    if targetOn and IsTarget(unit) then a=1
    elseif attackOn and base<1 and OnYou(unit) then a=1
    elseif mouseOn and hovered==plate and a<mouseAlpha then a=mouseAlpha end
    if a~=base then
        written[plate]=a
        plate:SetAlpha(a)
    elseif written[plate] then
        written[plate]=nil
        plate:SetAlpha(base)
    end
end
local function ShowHover(plate)
    local previous=hovered
    hovered=plate
    if previous and previous~=plate then AfterApply(previous) end
    AfterApply(plate)
end
local function HideHover(plate)
    if hovered~=plate then return end
    hovered=nil
    AfterApply(plate)
end
-- The target plate changed: the old one gets Ellesmere's alpha back, the new one rises.
local function OnTarget()
    local np=NP()
    local previous=lastTarget
    lastTarget=nil
    if np then
        for _,plate in pairs(np.plates) do
            if plate.unit and IsTarget(plate.unit) then lastTarget=plate;break end
        end
    end
    if previous and previous~=lastTarget then AfterApply(previous) end
    if lastTarget then AfterApply(lastTarget) end
end
-- Attacking You At Full: a mob switched target (UNIT_TARGET; whether it fires for nameplate tokens on Forever is
-- probe P25-5) or your overall threat situation changed (UNIT_THREAT_SITUATION_UPDATE for the player: one pass over
-- the plates). Without either, a plate rises on Ellesmere's own next NT_Apply (its range fade, target changes): the
-- fallback. The payload indexes Ellesmere's plates directly (RV25-9); a party or target token simply misses.
local function OnUnitTarget(_,unit)
    if IsSecret(unit) or type(unit)~='string' then return end
    local np=NP()
    local plate=np and np.plates[unit]
    if plate then AfterApply(plate) end
end
-- LT-050 (RP-B9-04): only a plate Ellesmere faded, or one we raised, can change on a threat change.
local function OnThreat()
    local np=NP()
    if not np then return end
    for _,plate in pairs(np.plates) do
        if written[plate] or NativeAlpha(plate)<1 then AfterApply(plate) end
    end
end
local attackPreview=false
-- The Nameplates header (Companion.lua): while this row's eye is on, its middle sample is an elite on you.
function NS.EllesmereAttackFullPreviewing() return attackPreview and AttackFullEnabled() end
-- Dim Friendly Names (G-NEW-26, F4.G26; scopes/G-NEW-26-friendly-names-dim-in-combat.md with G26R-1..10). In combat,
-- friendly player names step back to Friendly Name Opacity; a friendly player you target stays solid. Writes only
-- (SetAlpha, no hook): Blizzard's name-only UnitFrame.name (A), or Ellesmere's friendly plate root in full-plate mode
-- (EllesmereNameplates_NS.friendlyPlates, B); nothing with Show Friendly Player Nameplates off (G26R-5). Open world
-- only: instances are skipped and every forbidden plate or frame is left alone before any other access (G26R-1).
-- Each dimmed region is recorded by unit, and its own alpha before we dimmed it by region, and restored from the record
-- (G26R-2) on NAME_PLATE_UNIT_REMOVED, at combat end, on death and when switched off. Ellesmere can hand a friendly
-- plate root to another unit without a removal event (RemoveFriendlyPlateNoRestore, a friend turned attackable): the
-- region moves to its new unit with its first base, so it is written back once, to its own alpha (RS-B10-02). The combat flag comes from the
-- PLAYER_REGEN events; InCombatLockdown only when switched on and on PLAYER_ENTERING_WORLD (G26R-4). Off: nothing.
local FRIEND_ALPHA=.4 -- the default, stored only when the player moves the slider
local FRIEND,FIGHT='fhk.friendlyDim','fhk.friendlyDimFight'
local friendOn,friendFight,friendInside,friendPreview,friendTarget=false,false,false,false,nil
local dimmed={} -- unit token -> region we dimmed (bounded by the plates shown)
local dimBase=setmetatable({},{__mode='k'}) -- region -> the alpha it had before we dimmed it (RS-B10-02)
local function FriendlyEnabled()
    local s=Store()
    return s~=nil and s.friendlyCombat==true
end
local function FriendlyAlpha()
    local s=Store()
    local v=s and s.friendlyAlpha
    return Number(v) and math.max(.2,math.min(.9,v)) or FRIEND_ALPHA
end
NS.EllesmereFriendlyDimEnabled=FriendlyEnabled
NS.EllesmereFriendlyNameAlpha=FriendlyAlpha
-- The Nameplates header (Companion.lua): while this row's eye is on, its third sample is a friendly name.
function NS.EllesmereFriendlyDimPreviewing() return friendPreview and FriendlyEnabled() end
local function Forbidden(f) return f.IsForbidden~=nil and f:IsForbidden()==true end
-- The unit's region gets its own alpha back, and every unit's record of it goes (one region, one record).
local function Restore(unit)
    local region=dimmed[unit]
    if not region then return end
    local a=dimBase[region];dimBase[region]=nil
    for u,r in pairs(dimmed) do if r==region then dimmed[u]=nil end end
    if not Forbidden(region) then region:SetAlpha(a or 1) end
end
-- A region we dimmed for whichever unit held it (a region with a base always has one holder).
local function Free(region)
    if dimBase[region]==nil then return end
    for u,r in pairs(dimmed) do if r==region then Restore(u);return end end
end
-- A friendly player that is not you and not your target. Every read checks the secret before any compare (G26R-9).
local function FriendlyPlayer(unit)
    local v=UnitIsPlayer(unit)
    if IsSecret(v) or v~=true then return false end
    v=UnitCanAttack('player',unit)
    if IsSecret(v) or v~=false then return false end
    v=UnitIsUnit(unit,'player')
    if IsSecret(v) or v~=false then return false end
    return true
end
local function Targeted(unit)
    local v=UnitIsUnit(unit,'target')
    return IsSecret(v) or v==true
end
-- The region that draws this friendly player's name, by Ellesmere's mode (nil: none we may write).
local function FriendRegion(unit,plate)
    local np=NP()
    if not np then return nil end
    local p=type(np.db)=='table' and np.db.profile or nil
    if type(p)=='table' and p.showFriendlyPlayers==false then return nil end
    local own=type(np.friendlyPlates)=='table' and np.friendlyPlates[unit] or nil
    if type(own)=='table' and type(own.SetAlpha)=='function' and not Forbidden(own) then return own end
    if type(p)=='table' and p.friendlyNameOnly==false then return nil end
    if not plate then
        local get=C_NamePlate and C_NamePlate.GetNamePlateForUnit
        plate=get and get(unit) or nil
    end
    if type(plate)~='table' or Forbidden(plate) then return nil end
    local uf=plate.UnitFrame
    if type(uf)~='table' or Forbidden(uf) then return nil end
    local name=uf.name
    if type(name)~='table' or type(name.SetAlpha)~='function' or Forbidden(name) then return nil end
    return name
end
local function Consider(unit,plate)
    if not friendFight or friendInside or IsSecret(unit) or type(unit)~='string' then return end
    local region=FriendlyPlayer(unit) and FriendRegion(unit,plate) or nil
    if region and Targeted(unit) then Restore(unit);Free(region);friendTarget=unit;return end
    if not region then Restore(unit);return end
    if dimmed[unit] and dimmed[unit]~=region then Restore(unit) end
    if not dimmed[unit] then
        if dimBase[region]==nil then
            local a=region:GetAlpha()
            dimBase[region]=Number(a) and a or 1
        else
            -- Ellesmere moved this region to this unit (RS-B10-02): the old unit's record goes, the base stays.
            for u,r in pairs(dimmed) do if r==region then dimmed[u]=nil end end
        end
        dimmed[unit]=region
    end
    region:SetAlpha(dimBase[region]*FriendlyAlpha())
end
local function OnFriendAdded(_,unit) Consider(unit) end
local function OnFriendRemoved(_,unit)
    if IsSecret(unit) or type(unit)~='string' then return end
    Restore(unit)
    if friendTarget==unit then friendTarget=nil end
end
-- The old target is dimmed again; a dimmed name you now target goes back to its own alpha.
local function OnFriendTarget()
    local old=friendTarget
    friendTarget=nil
    if old then Consider(old) end
    for unit in pairs(dimmed) do
        if Targeted(unit) then Restore(unit);friendTarget=unit;break end
    end
end
local function FriendStop()
    friendFight,friendTarget=false,nil
    for unit in pairs(dimmed) do Restore(unit) end
    if NS.OffAll then NS.OffAll(FIGHT) end
end
-- Combat start: one pass over the plates shown, then the plate lifecycle for the fight.
local function FriendStart()
    if friendFight or not NS.On then return end
    friendFight=true
    local inside=NS.SafeRead and NS.SafeRead(_G.IsInInstance)
    friendInside=inside~=false
    NS.On('NAME_PLATE_UNIT_ADDED',FIGHT,OnFriendAdded)
    NS.On('NAME_PLATE_UNIT_REMOVED',FIGHT,OnFriendRemoved)
    NS.On('PLAYER_TARGET_CHANGED',FIGHT,OnFriendTarget)
    NS.On('PLAYER_REGEN_ENABLED',FIGHT,FriendStop)
    NS.On('PLAYER_DEAD',FIGHT,FriendStop)
    if friendInside then return end
    local list=C_NamePlate and C_NamePlate.GetNamePlates and C_NamePlate.GetNamePlates()
    if type(list)~='table' then return end
    for _,plate in ipairs(list) do
        if type(plate)=='table' and not Forbidden(plate) then Consider(plate.unitToken,plate) end
    end
end
local function OnFriendWorld()
    FriendStop()
    if NS.InCombat() then FriendStart() end
end
local function SyncFriendly()
    local on=FriendlyEnabled() and NS.On~=nil
    if not on then friendPreview=false end
    if on==friendOn then
        -- Still on (a slider move, a profile switch): the dimmed names take the new opacity, nothing else.
        if on then for _,region in pairs(dimmed) do region:SetAlpha(dimBase[region]*FriendlyAlpha()) end end
        return
    end
    friendOn=on
    FriendStop()
    if on then
        NS.On('PLAYER_REGEN_DISABLED',FRIEND,FriendStart)
        NS.On('PLAYER_ENTERING_WORLD',FRIEND,OnFriendWorld)
        if NS.InCombat() then FriendStart() end
    elseif NS.OffAll then NS.OffAll(FRIEND) end
end
function NS.SyncEllesmereNameplateOpacity()
    local hook,feature=NS.EUIHook,NS.EUIFeature
    local wasMouse,wasTarget,wasAttack=mouseOn,targetOn,attackOn
    mouseOn,targetOn,attackOn=OpacityEnabled(),TargetFullEnabled(),AttackFullEnabled()
    if not (hook and feature) then mouseOn,targetOn,attackOn=false,false,false end
    if not attackOn then attackPreview=false end
    if mouseOn or targetOn or attackOn then NS.EllesmereNameplateOpacitySettings()
    else local s=Store();if s then DropRetired(s) end end
    mouseAlpha=MouseoverValue()
    local np=NP()
    if feature then
        feature('plateAlpha',mouseOn or targetOn or attackOn)
        feature('plateMouseover',mouseOn)
    end
    -- Tier C, TIER_C.md C9 and C10 (UO-04): named NS.EUIHook calls, so the docs gate sees each one.
    if np and hook then
        NS.EUIHook(np,'NT_Apply',AfterApply,'plateAlpha')
        NS.EUIHook(np,'ShowHoverEffect',ShowHover,'plateMouseover')
        NS.EUIHook(np,'HideHoverEffect',HideHover,'plateMouseover')
    end
    if targetOn and NS.On then NS.On('PLAYER_TARGET_CHANGED','fhk.plateOpacity',OnTarget)
    elseif NS.Off then NS.Off('PLAYER_TARGET_CHANGED','fhk.plateOpacity');lastTarget=nil end
    if attackOn and NS.On then
        NS.On('UNIT_TARGET','fhk.plateAttack',OnUnitTarget)
        NS.On('UNIT_THREAT_SITUATION_UPDATE','fhk.plateAttack',OnThreat,'player')
    elseif NS.OffAll then NS.OffAll('fhk.plateAttack') end
    if not mouseOn then hovered=nil
    elseif not wasMouse and np then
        local cur=Field(np,'_currentMouseoverPlate')
        hovered=type(cur)=='table' and cur or nil
    end
    -- Settle every plate now: ours on, or Ellesmere's own value back (one pass per settings change).
    if np and (mouseOn or targetOn or attackOn or wasMouse or wasTarget or wasAttack or next(written)) then
        if targetOn then OnTarget() end
        for _,plate in pairs(np.plates) do AfterApply(plate) end
        for plate in pairs(written) do if not plate.unit or np.plates[plate.unit]~=plate then written[plate]=nil end end
    end
    -- G26R-7: the same sync (and so the section Reset, in combat too) settles Dim Friendly Names.
    SyncFriendly()
end
function NS.AddEllesmereNameplateOpacityOptions(Row)
    local function Sync() if not (EUI.IsSearchPrebuild and EUI.IsSearchPrebuild()) then NS.SyncEllesmereNameplateOpacity() end end
    local function Repaint() if NS.PaintEllesmerePlatePreview then NS.PaintEllesmerePlatePreview() end end
    -- Target, non-target and out-of-range opacity are Ellesmere's own (player rule 2026-10-07: the
    -- plugin patches gaps only); this row opens them, the rows below are the gaps.
    Row({type='link',text='Ellesmere Nameplate Opacity',module='EllesmereUINameplates',page='General',
        section='TARGET AND FOCUS EFFECTS',highlight='Non-Target Opacity',solo=true,
        tooltip='Target, non-target and out-of-range opacity are Ellesmere settings: Non-Target Opacity (with Keep Focus Full Opacity in its cog) under Target and Focus Effects, Range Check and Out of Range Opacity under Extras, on the Nameplates General page. This opens them. The options below only add what Ellesmere lacks.'},
        EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
    Row({type='toggle',text='Mouseover Opacity',
        tooltip='The nameplate under your mouse shows at its own opacity, above Ellesmere\'s Non-Target and Out of Range Opacity. It never makes a plate fainter.',
        getValue=function() return OpacityEnabled() end,
        setValue=function(v) local s=NS.EllesmereNameplateOpacitySettings();s.enabled=v==true;s.chosen=true;Sync() end},
        {type='slider',text='Mouseover Opacity %',min=0,max=100,step=5,
            tooltip='Opacity of the nameplate under your mouse. 100% is fully visible.',
            disabled=function() return not OpacityEnabled() end,disabledTooltip='Mouseover Opacity',
            getValue=function() return MouseoverValue()*100 end,
            setValue=function(v) NS.EllesmereNameplateOpacitySettings().mouseover=v/100;Sync() end})
    Row({type='toggle',text='Keep Target At Full Opacity',
        tooltip='Your target plate always shows at full opacity, even when the Ellesmere Range Check would fade it as out of range. Other plates keep the Ellesmere Non-Target and Out of Range Opacity.',
        getValue=function() return TargetFullEnabled() end,
        setValue=function(v) NS.EllesmereNameplateOpacitySettings().targetFull=v==true;Sync() end},
        -- G-NEW-25: fills the blank half beside its sibling (N15); an untimed eye shows an attacker in the header (N8).
        {type='toggle',text='Attacking You At Full',
        tooltip="A nameplate whose enemy is targeting you shows at full opacity, even when Ellesmere's Non-Target or Out of Range Opacity would fade it.",
        getValue=function() return AttackFullEnabled() end,
        setValue=function(v) NS.EllesmereNameplateOpacitySettings().attackFull=v==true;Sync();Repaint() end,
        preview={tip='Preview an attacker in the header',show=function() attackPreview=true;Repaint() end,
            hide=function() attackPreview=false;Repaint() end,disabled=function() return not AttackFullEnabled() end,
            disabledTooltip='Attacking You At Full'}})
    -- G-NEW-26: the toggle and its opacity (N15); an untimed eye shows a friendly name in the header (N8, G26R-10).
    Row({type='toggle',text='Dim Friendly Names',
        tooltip='Friendly player names fade while you are in combat, so they do not cover enemy nameplates. A friendly player you target stays solid.',
        getValue=function() return FriendlyEnabled() end,
        setValue=function(v) NS.EllesmereNameplateOpacitySettings().friendlyCombat=v==true;Sync();Repaint() end,
        preview={tip='Preview a friendly name in the header',show=function() friendPreview=true;Repaint() end,
            hide=function() friendPreview=false;Repaint() end,disabled=function() return not FriendlyEnabled() end,
            disabledTooltip='Dim Friendly Names'}},
        {type='slider',text='Friendly Name Opacity',min=20,max=90,step=1,
            tooltip='Opacity of friendly player names while you are in combat. 100% is fully visible.',
            disabled=function() return not FriendlyEnabled() end,disabledTooltip='Dim Friendly Names',
            getValue=function() return math.floor(FriendlyAlpha()*100+.5) end,
            setValue=function(v) NS.EllesmereNameplateOpacitySettings().friendlyAlpha=v/100;Sync();Repaint() end})
    -- LT-007 (RT-B9-03): the confirmed section Reset (P4); the plain button only where the kit helper is absent.
    -- AGENTS P4 (F4.R360-RESETS): the switches stay (Mouseover Opacity with its chosen flag, Keep Target At Full Opacity,
    -- Attacking You At Full, Dim Friendly Names); the two opacities come back.
    local SWITCHES={'enabled','chosen','targetFull','attackFull','friendlyCombat'}
    local keeps={'Mouseover Opacity','Keep Target At Full Opacity','Attacking You At Full','Dim Friendly Names'}
    local function ResetRow(tip)
        local function Reset()
            if type(FHKEllesmereDB)=='table' then
                local old=FHKEllesmereDB.nameplateOpacity
                FHKEllesmereDB.nameplateOpacity=nil
                if type(old)=='table' then
                    local s={}
                    for _,k in ipairs(SWITCHES) do s[k]=old[k] end
                    if next(s)~=nil then FHKEllesmereDB.nameplateOpacity=s end
                end
            end
            Sync()
        end
        return NS.EllesmereSectionReset and NS.EllesmereSectionReset('Nameplate Opacity',Reset,tip,keeps)
            or {type='button',text='Reset Nameplate Opacity',tooltip=tip,onClick=Reset,resetKeeps=keeps}
    end
    -- Hunters only: Hunter Range For Fade is retired (audit A9): Ellesmere's own Range Check, set to Custom at your
    -- range. Dead Zone Out of Range is retired too (F4.CUT-1, cut list H2). Every class ends on the section Reset.
    if Hunter() then
        local rangeLink=NS.EllesmereNativeLink and NS.EllesmereNativeLink('Range Check For Hunters','EllesmereUINameplates','General','EXTRAS','Range Check',
            'On WoW Forever, Ellesmere\'s Range Check on Auto treats a hunter\'s range as melee range, so plates you are shooting stay faded. This opens it: set Custom to your maximum range rounded down to 5 yards (35, or 40 with Hawk Eye 3/3).')
        if rangeLink then Row(rangeLink,EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}) end
    end
    Row(ResetRow('Mouseover Opacity back to 75% and Friendly Name Opacity back to 40%. Mouseover Opacity, Keep Target At Full Opacity, Attacking You At Full and Dim Friendly Names stay on or off.'),
        EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
end

-- Read-only explanation of the actual opacity layers on a hovered or selected plate.
function NS.ExplainEllesmereOpacity(unit)
    unit=unit or 'mouseover'
    local np=NP()
    local plate=np and np.plates[unit]
    if not plate and np then
        for _,candidate in pairs(np.plates) do
            local same=candidate.unit and UnitIsUnit(candidate.unit,unit)
            if Public(same) and same==true then plate=candidate;break end
        end
    end
    if not plate then print('FHK opacity: hover an enemy nameplate, or use /fhkopacity target.');return end
    local function Percent(v) return Number(v) and string.format('%.0f%%',v*100) or 'unavailable' end
    local function Value(v) return Public(v) and tostring(v) or 'restricted' end
    local p=np.db and np.db.profile or {}
    local parent=plate:GetParent()
    print('FHK opacity: '..Value(plate.unit)..' | plate '..Percent(plate:GetAlpha())..
        ' | game parent '..Percent(parent and parent:GetAlpha())..
        ' | effective '..Percent(plate.GetEffectiveAlpha and plate:GetEffectiveAlpha()))
    print('Native range: '..Value(p.outOfRangeMode or 'disabled')..' | multiplier '..Percent(Field(plate,'_oorCurAlpha') or 1)..
        ' | non-target '..Percent(Field(np,'_ntAlpha') or 1))
    print('Mouseover Opacity: '..(OpacityEnabled() and 'on' or 'off')..' | Attacking You At Full: '..(AttackFullEnabled() and 'on' or 'off')..' | state '..(written[plate] and (targetOn and IsTarget(plate.unit) and 'target' or attackOn and OnYou(plate.unit) and 'on you' or 'mouseover') or 'native'))
    local reading=NS.GetEllesmereRangeSample and NS.GetEllesmereRangeSample(plate.unit)
    if reading then print('Hunter range: '..Value(reading.state)..' | '..Value(reading.bracket)) end
    print('Marker fade: '..(Enabled() and 'on' or 'off')..' | extra out-of-range opacity '..
        Percent(FHKEllesmereDB and FHKEllesmereDB.cueOutAlpha or .28))
end
SLASH_FHKOPACITY1='/fhkopacity'
SlashCmdList.FHKOPACITY=function(input)
    local unit=tostring(input or ''):lower():match('^%s*(%S*)')
    NS.ExplainEllesmereOpacity(unit~='' and unit or 'mouseover')
end
function NS.SyncEllesmereCueFades()
    local on=Enabled()
    if EUI.Range_SetActive then EUI.Range_SetActive('fhkCueFades',on) end
    if NS.EUIFeature then NS.EUIFeature('cueFadeMarkers',on) end
    local np=NP()
    if on and np and NS.EUIHook then NS.EUIHook(np,'NT_Apply',MarkerAfterApply,'cueFadeMarkers') end
    if on and NS.On then
        NS.On('RAID_TARGET_UPDATE','fhk.cueFades',OnMarkerEvent)
        NS.On('NAME_PLATE_UNIT_ADDED','fhk.cueFades',OnMarkerEvent)
    elseif NS.OffAll then NS.OffAll('fhk.cueFades') end
    if not on then
        for region in pairs(states) do NS.ResetEllesmereCueAlpha(region) end
        for plate in pairs(markerSeen) do markerSeen[plate]=nil end
    else
        if NS.EllesmereReduceMotion and NS.EllesmereReduceMotion() then
            for region,s in pairs(states) do
                if s.running and Number(s.target) then
                    s.group:Stop();s.running=false;WriteAlpha(region,s,s.target)
                end
            end
        end
        NS.UpdateEllesmereMarkerFades()
    end
end
if NS.On then
    NS.On('PLAYER_LOGIN','fhk.cueFades.boot',function()
        NS.Off('PLAYER_LOGIN','fhk.cueFades.boot')
        NS.SyncEllesmereCueFades()
        NS.SyncEllesmereNameplateOpacity()
    end)
end
