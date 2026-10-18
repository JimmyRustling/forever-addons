if EUI_CLIENT_BLOCKED then return end
-- CoreNativeAuras (core: the native aura slot helper for every element of ours; AURA-NEW-1, ROADMAP F8.AURA-NEW-1,
-- scope scopes/AURA-NEW-1-native-aura-slot-helper.md Revision 4). Tier A: Blizzard's CustomAuraContainerTemplate on our
-- own frames (lead ruling LEAD_DECISIONS_2026-10-16.md:98); no Ellesmere call, hook or `_` read.
-- The container reads aura data in Blizzard's secure environment and drives the slot button itself, so presence, time
-- and charges stay live in combat while every Lua aura read is empty. Nothing comes back to Lua: this file never reads
-- a slot, a bound region or an aura (rule 5).
-- FrameXML of the Forever client, build 70450 (wow-ui-source, Interface/AddOns/Blizzard_AuraContainer/):
--   template      Blizzard_CustomAuraContainer.xml:4-18 (AuraContainer, allowUntaintedCreation); the AuraContainer
--                 intrinsic Blizzard_AuraContainer.xml:5-19 (enabled true, unitToken 'none')
--   slot API      Blizzard_CustomAuraContainer.lua:417-439 AddAuraSlot(key, filter, {candidateFilters, sortMethod,
--                 sortDirection, initializeFrame}), :452-457 SetAuraSlotEnabled, :459-468 SetAuraSlotFilterString,
--                 :470-478 SetAuraSlotCandidateFilters, :480-486 SetAuraSlotSortMethod; SetUnit
--                 Blizzard_AuraContainer.lua:40-48 (asserts a string; 'none' unbinds)
--   sort enums    the globals AuraContainerSortMethod and AuraContainerSortDirection (Blizzard_AuraContainerShared.lua:40-57,
--                 exported :262-263; the engine asserts a bad pair, Blizzard_CustomAuraContainer.lua:29-32)
--   candidates    Blizzard_CustomAuraContainer.lua:72-141 (includeSpellIDs is a map of ids; the boolean fields; maxDuration)
--   identity rule Blizzard_AuraContainerUtil.lua:52-110 (F8): helpful on player, pet and group units always allowed;
--                 harmful on an assistable unit refused; a refused pair with includeSpellIDs rejects every aura;
--                 NeverSecret spells exempt (C_Secrets.GetSpellAuraSecrecy)
--   slot creation Blizzard_AuraContainerFrameProviders.lua:75-90 (initializeFrame, then DenyTaintedAccessWhenAurasAreSecret,
--                 Blizzard_AuraContainerShared.lua:108); Blizzard_AuraButton.xml:12-20 (no scripts, no re-parent)
--   filters       Blizzard_FrameXMLUtil/AuraUtil.lua:298-320 AuraUtil.IsValidFilterString
-- Documented calls only: C_AddOns.IsAddOnLoaded / LoadAddOn (AddOnsDocumentation.lua:322, 347), C_XMLUtil.GetTemplateInfo
-- (XMLUtilDocumentation.lua:11), C_Secrets.ShouldAurasBeSecret / GetSpellAuraSecrecy (SecretPredicateAPIDocumentation.lua:
-- 45, 119), event ADDON_RESTRICTION_STATE_CHANGED (RestrictedActionsDocumentation.lua:97-106).
--
-- Public surface (NS.NativeAuras):
--   Available()                  cached boolean: the load guard and the template probe; makes no frame
--   Acquire(ownerKey, spec)      handle, or nil plus 'refused' | 'cap' | 'shape' | 'unavailable' | 'failed'
--     spec = {unit, filter, spellIDs, candidateFilters, sort = {method, direction}, parent, size = {w, h}, build, onReady}
--     The handle is returned at once; h.ready turns true and spec.onReady(h) runs when the slot is built (before Acquire
--     returns when unrestricted, else on the next drain). A new container starts enabled unless its unit is 'none'.
--   h:SetEnabled(on) h:SetUnit(unit) h:SetFilter(str) h:SetSort(method, direction)   ungated container calls, pcall
--   h:SetSpellIDs(list)          gated: queued while restricted
--   h:Release()                  disabled, unit 'none', kept for the same owner key
--   WhenUnrestricted(ownerKey, fn)  fn now when unrestricted (true), else once on the next drain (false); one pending fn
--                                per key, a newer one replaces it, so a consumer passes one fn that applies its whole state
--   State()                      a reused table for the dev kit: available, created, pending, failures, armed, cap
-- The rules (scope s5): 1 refuse a filter the engine would silently void; 2 bind unit and filters before the first Show;
-- 3 style only inside build (the slot is anchored SetAllPoints(container) first, the mouse turned off last); 4 the
-- restriction gate; 5 no readback; 6 pcall at each boundary into the container, 2 failed builds refuse the key; 7 one
-- container per owner key, the shape is the unit kind and the build function, 24 containers ever created; 8 the load guard.
-- Cap 24 (the lead's decision 2026-10-17), asks per consumer (scope rule 7): SD-01R Class Buffs 7, G-NEW-43B Enemy Buff
-- Flash 8, G-NEW-43C Duel Debuffs 1, H-RET-1A stop-attacking mark 1; AURA-NEW-3 and CN-02R within the headroom.
-- Cost: nothing at load and nothing while no consumer acquires; the drain subscribes PLAYER_REGEN_ENABLED and
-- ADDON_RESTRICTION_STATE_CHANGED through the hub only while gated work is queued.
local NS=_G.FHKEllesmereNS
if not NS then return end
local type,pcall,pairs,next=type,pcall,pairs,next

local A={}
NS.NativeAuras=A
local CAP=24
local MAX_FAILURES=2
local SLOT='slot'
local ADDON='Blizzard_AuraContainer'
local TEMPLATE='CustomAuraContainerTemplate'
local QKEY='nativeAuras.drain'

local handles={}    -- owner key -> handle
local failures={}   -- owner key -> failed builds
local pendBuild={}  -- owner key -> handle whose creation waits for the gate
local pendPlace={}  -- owner key -> handle whose new parent waits for the gate
local pendIds={}    -- owner key -> handle whose spell ids or candidate filters wait for the gate
local pendFn={}     -- owner key -> the consumer's own gated function
local created,reserved,failedTotal=0,0,0
local armed=false
local available     -- nil until the first Available()
local secrecy={}    -- spell id -> true when NeverSecret (plain answers only)
local reported={}
local Build,Place,ApplyIds -- the gated container work, defined below

local function Secret(v) return NS.IsSecret(v) end
local function Report(key,err)
    if reported[key] then return end
    reported[key]=true
    local h=type(geterrorhandler)=='function' and geterrorhandler()
    if type(h)=='function' then pcall(h,err) end
end
local function Push(h,what,fn,...)
    local ok,err=pcall(fn,...)
    if not ok then Report(what..':'..h.key,err) end
    return ok
end
local function Wipe(t) for k in pairs(t) do t[k]=nil end return t end

-- Rule 4: restricted while in combat or while C_Secrets.ShouldAurasBeSecret() does not answer a plain false (an error
-- or a secret answer counts as restricted; DOCS SecretPredicatesDocumentation.lua:80-88: combat, encounter, challenge
-- mode, PvP match).
local function Restricted()
    if NS.InCombat() then return true end
    local cs=C_Secrets
    local f=type(cs)=='table' and cs.ShouldAurasBeSecret
    if type(f)~='function' then return true end
    local ok,v=pcall(f)
    if not ok or Secret(v) then return true end
    return v~=false
end

local function Drain()
    if Restricted() then return end
    local k,h=next(pendBuild)
    while k~=nil do
        pendBuild[k]=nil;reserved=reserved-1
        if handles[k]==h then Build(h) end
        k,h=next(pendBuild)
    end
    k,h=next(pendPlace)
    while k~=nil do pendPlace[k]=nil;Place(h);k,h=next(pendPlace) end
    k,h=next(pendIds)
    while k~=nil do pendIds[k]=nil;ApplyIds(h);k,h=next(pendIds) end
    local fn
    k,fn=next(pendFn)
    while k~=nil do
        pendFn[k]=nil
        local ok,err=pcall(fn)
        if not ok then Report(k,err) end
        k,fn=next(pendFn)
    end
    if armed and next(pendBuild)==nil and next(pendPlace)==nil and next(pendIds)==nil and next(pendFn)==nil then
        armed=false
        NS.Off('PLAYER_REGEN_ENABLED',QKEY);NS.Off('ADDON_RESTRICTION_STATE_CHANGED',QKEY)
    end
end
local function Arm()
    if armed then return end
    armed=true
    NS.On('PLAYER_REGEN_ENABLED',QKEY,Drain)
    NS.On('ADDON_RESTRICTION_STATE_CHANGED',QKEY,Drain)
end

-- The unit kind (rule 7's shape and rule 1's static or dynamic answer). 'none' counts with the nameplate tokens.
local STATIC={player=true,pet=true,group=true}
local function UnitKind(u)
    if type(u)~='string' or Secret(u) then return nil end
    if u=='player' or u=='pet' then return u end
    if u=='none' or u:match('^nameplate%d+$') then return 'plate' end
    if u:match('^party[1-4]$') or u:match('^raid%d+$') then return 'group' end
    if u=='target' or u=='focus' then return 'unit' end
end

-- A valid filter string, and whether it names HELPFUL or HARMFUL (AuraUtil.lua:298-320 tokenises on '|' and spaces).
-- Answers are kept per string (bounded), so a re-check (SetFilter, SetSpellIDs, SetUnit) allocates nothing.
local K_BAD,K_NONE,K_HELP,K_HARM,K_BOTH={false,false,false},{true,false,false},{true,true,false},{true,false,true},{true,true,true}
local filterKinds,filterCount={},0
local function FilterKind(str)
    if type(str)~='string' or Secret(str) or str=='' then return false end
    local k=filterKinds[str]
    if k==nil then
        k=K_BAD
        local au=AuraUtil
        local valid=type(au)=='table' and au.IsValidFilterString
        local ok,good=false,nil
        if type(valid)=='function' then ok,good=pcall(valid,str) end
        if ok and good==true then
            local helpful,harmful=false,false
            for tok in str:gmatch('[^| ]+') do
                if tok=='HELPFUL' then helpful=true elseif tok=='HARMFUL' then harmful=true end
            end
            k=helpful and (harmful and K_BOTH or K_HELP) or (harmful and K_HARM or K_NONE)
        end
        if filterCount<64 then filterKinds[str]=k;filterCount=filterCount+1 end
    end
    return k[1],k[2],k[3]
end

local function NeverSecret(id)
    local c=secrecy[id]
    if c~=nil then return c end
    local cs,en=C_Secrets,Enum
    local f=type(cs)=='table' and cs.GetSpellAuraSecrecy
    local lvl=type(en)=='table' and type(en.SecrecyLevel)=='table' and en.SecrecyLevel.NeverSecret
    if type(f)~='function' or type(lvl)~='number' then return false end
    local ok,v=pcall(f,id)
    if not ok or Secret(v) or type(v)~='number' then return false end -- unknown: refused, not cached
    c=v==lvl
    secrecy[id]=c
    return c
end

-- nil (no ids) or a non-empty array of plain positive numbers.
local function IdsOk(ids)
    if ids==nil then return true end
    if type(ids)~='table' or Secret(ids) then return false end
    local n=#ids
    for i=1,n do local v=ids[i];if type(v)~='number' or Secret(v) or v<=0 then return false end end
    return next(ids)==nil or n>0
end

-- Rule 1 (FGCD-5, F8): player, pet and group units answer statically; target, focus and nameplates are the engine's
-- call per aura and per moment, so they pass; 'none' skips the identity part.
local function Allowed(unit,filter,ids)
    local valid,helpful,harmful=FilterKind(filter)
    if not valid then return false end
    local kind=UnitKind(unit)
    if not kind then return false end
    if unit=='none' or ids==nil or #ids==0 or not STATIC[kind] then return true end
    if harmful then
        for i=1,#ids do if not NeverSecret(ids[i]) then return false end end
        return true
    end
    return helpful
end

-- Only the identity-free candidate filters (F9; Blizzard_AuraContainerUtil.lua:112-168). includeSpellIDs and
-- excludeSpellIDs are refused here: spellIDs is the one id route, so rule 1 sees every id.
local CF_BOOL={isFromPlayerOrPlayerPet=true,isBossAura=true,canApplyAura=true,nameplateShowAll=true,isStealable=true}
local function CandidatesOk(cf)
    if cf==nil then return true end
    if type(cf)~='table' or Secret(cf) then return false end
    for k,v in pairs(cf) do
        if Secret(v) then return false end
        if CF_BOOL[k] then
            if type(v)~='boolean' then return false end
        elseif k=='maxDuration' then
            if type(v)~='number' or v~=v or v<0 then return false end
        else
            return false
        end
    end
    return true
end

local function InEnum(t,v)
    if type(t)~='table' or type(v)~='number' then return false end
    for _,x in pairs(t) do if x==v then return true end end
    return false
end
-- Checked before the engine sees it (its ValidateSortOptions asserts). An unset direction is Normal.
local function SortPair(method,direction)
    local dirs=AuraContainerSortDirection
    if direction==nil and type(dirs)=='table' then direction=dirs.Normal end
    if Secret(method) or Secret(direction) then return false end
    if not (InEnum(AuraContainerSortMethod,method) and InEnum(dirs,direction)) then return false end
    return true,method,direction
end

local function CopyIds(dst,ids)
    Wipe(dst)
    if ids then for i=1,#ids do dst[i]=ids[i] end end
    return dst
end
local function CopyCf(dst,cf)
    Wipe(dst)
    if cf then for k,v in pairs(cf) do dst[k]=v end end
    return dst
end
local function SameIds(a,b)
    local n=b and #b or 0
    if #a~=n then return false end
    for i=1,n do if a[i]~=b[i] then return false end end
    return true
end
local function SameCf(a,b)
    for k,v in pairs(a) do if not b or b[k]~=v then return false end end
    if b then for k,v in pairs(b) do if a[k]~=v then return false end end end
    return true
end

-- The engine's candidateFilters: our booleans plus includeSpellIDs as a map; one reused table per handle (the engine
-- copies it, Blizzard_CustomAuraContainer.lua:228-242). nil when there is nothing to filter.
local function Candidates(h)
    local out,map=Wipe(h.cfOut),Wipe(h.idMap)
    local any=false
    for k,v in pairs(h.cf) do out[k]=v;any=true end
    local ids=h.ids
    if #ids>0 then
        for i=1,#ids do map[ids[i]]=true end
        out.includeSpellIDs=map;any=true
    end
    if any then return out end
end

local H={}
H.__index=H

-- Rule 3 inside initializeFrame: anchor first (e), the consumer's art and bindings, the mouse off last (b).
local function InitSlot(h,c,button)
    button:SetAllPoints(c)
    h.build(button,h)
    local a=pcall(button.SetMouseClickEnabled,button,false)
    local m=pcall(button.SetMouseMotionEnabled,button,false)
    if not (a and m) then pcall(button.EnableMouse,button,false) end
end

local function Setup(h,c)
    local hasBuilt=false
    local options={sortMethod=h.sortM,sortDirection=h.sortD,candidateFilters=Candidates(h)}
    options.initializeFrame=function(button)
        if hasBuilt then return end
        hasBuilt=true
        local ok,err=pcall(InitSlot,h,c,button)
        if not ok then h.err=err;error(err,0) end
        h.built=true
    end
    c:SetSize(h.w,h.hgt)
    c:SetAllPoints(h.parent)
    c:Hide() -- rule 2: bound before the first Show
    c:SetUnit(h.unit)
    c:AddAuraSlot(SLOT,h.filter,options)
    if not h.built then error(h.err or 'native aura slot: build did not run',0) end
    c:SetAuraSlotEnabled(SLOT,h.enabled)
    if h.enabled then c:Show() end
end

local function Fail(h,err)
    local key=h.key
    failures[key]=(failures[key] or 0)+1
    failedTotal=failedTotal+1
    if handles[key]==h then handles[key]=nil end
    pendPlace[key],pendIds[key]=nil,nil
    h.failed='failed'
    Report('build:'..key,err)
end

-- Gated: runs only when Drain or Acquire found the client unrestricted.
function Build(h)
    local ok,c=pcall(CreateFrame,'AuraContainer',nil,h.parent,TEMPLATE)
    if not ok or type(c)~='table' then Fail(h,c);return false end
    created=created+1
    h.container=c
    local ok2,err=pcall(Setup,h,c)
    if not ok2 then
        pcall(c.Hide,c) -- the half-built container stays (WoW never frees a frame) and counts toward the cap
        Fail(h,err)
        return false
    end
    h.ready=true
    local cb=h.onReady
    if type(cb)=='function' then
        local ok3,err3=pcall(cb,h)
        if not ok3 then Report('onReady:'..h.key,err3) end
    end
    return true
end
function Place(h)
    local c=h.container
    if not c or handles[h.key]~=h then return end
    local p=h.parent
    local ok,err=pcall(function() c:SetParent(p);c:ClearAllPoints();c:SetAllPoints(p) end)
    if not ok then Report('place:'..h.key,err) end
end
function ApplyIds(h)
    local c=h.container
    if not c or handles[h.key]~=h then return end
    local ok,err=pcall(c.SetAuraSlotCandidateFilters,c,SLOT,Candidates(h))
    if not ok then Report('ids:'..h.key,err) end
end

function H:SetEnabled(on)
    on=on==true
    self.enabled=on
    local c=self.container
    if not self.ready or not c then return true end
    local ok,err=pcall(c.SetAuraSlotEnabled,c,SLOT,on)
    if ok then ok,err=pcall(on and c.Show or c.Hide,c) end
    if not ok then Report('enabled:'..self.key,err) end
    return ok
end
function H:SetUnit(unit)
    if not UnitKind(unit) then return false end
    if unit~='none' and not Allowed(unit,self.filter,self.ids) then return false end
    local old=self.unit
    self.unit=unit
    local c=self.container
    if not self.ready or not c then return true end
    local ok,err=pcall(c.SetUnit,c,unit)
    if not ok then self.unit=old;Report('unit:'..self.key,err) end
    return ok
end
function H:SetFilter(str)
    if not Allowed(self.unit,str,self.ids) then return false end
    local old=self.filter
    self.filter=str
    local c=self.container
    if not self.ready or not c then return true end
    local ok,err=pcall(c.SetAuraSlotFilterString,c,SLOT,str)
    if not ok then self.filter=old;Report('filter:'..self.key,err) end
    return ok
end
function H:SetSort(method,direction)
    local valid,m,d=SortPair(method,direction)
    if not valid then return false end
    local om,od=self.sortM,self.sortD
    self.sortM,self.sortD=m,d
    local c=self.container
    if not self.ready or not c then return true end
    local ok,err=pcall(c.SetAuraSlotSortMethod,c,SLOT,m,d)
    if not ok then self.sortM,self.sortD=om,od;Report('sort:'..self.key,err) end
    return ok
end
-- Gated (rule 4): queued while restricted.
local function IdsChanged(h)
    if not h.ready or not h.container then return end
    if Restricted() then pendIds[h.key]=h;Arm() else ApplyIds(h) end
end
-- True when applied or queued; false when refused (rule 1 or a bad list).
function H:SetSpellIDs(ids)
    if not IdsOk(ids) or not Allowed(self.unit,self.filter,ids) then return false end
    CopyIds(self.ids,ids)
    IdsChanged(self)
    return true
end
function H:Release()
    self:SetEnabled(false)
    self:SetUnit('none')
    self.released=true
end

local function Fill(h,spec,kind,m,d)
    h.kind,h.build,h.parent,h.onReady=kind,spec.build,spec.parent,spec.onReady
    local size=spec.size
    h.w=type(size)=='table' and type(size[1])=='number' and size[1] or 1
    h.hgt=type(size)=='table' and type(size[2])=='number' and size[2] or 1
    h.unit,h.filter,h.sortM,h.sortD=spec.unit,spec.filter,m,d
    h.enabled=spec.unit~='none'
    h.released=false
end

function A.Acquire(key,spec)
    if type(key)~='string' or Secret(key) or key=='' or type(spec)~='table' then return nil,'refused' end
    if (failures[key] or 0)>=MAX_FAILURES then return nil,'refused' end
    local kind=UnitKind(spec.unit)
    if not kind or type(spec.build)~='function' or type(spec.parent)~='table' then return nil,'refused' end
    if not IdsOk(spec.spellIDs) or not CandidatesOk(spec.candidateFilters) then return nil,'refused' end
    local m,d
    if spec.sort~=nil then
        local s=spec.sort
        if type(s)~='table' then return nil,'refused' end
        local valid
        valid,m,d=SortPair(s.method,s.direction)
        if not valid then return nil,'refused' end
    end
    if not Allowed(spec.unit,spec.filter,spec.spellIDs) then return nil,'refused' end
    local h=handles[key]
    if h then
        -- Rule 7: reuse by owner key only; filter, sort, spell ids and candidate filters change through the methods.
        if h.kind~=kind or h.build~=spec.build then return nil,'shape' end
        local newParent=h.parent~=spec.parent
        local sameIds,sameCf=SameIds(h.ids,spec.spellIDs),SameCf(h.cf,spec.candidateFilters)
        local unit,filter,sm,sd=h.unit,h.filter,h.sortM,h.sortD
        Fill(h,spec,kind,m,d)
        if not sameIds then CopyIds(h.ids,spec.spellIDs) end
        if not sameCf then CopyCf(h.cf,spec.candidateFilters) end
        local c=h.container
        if h.ready and c then
            -- Validated above as one combination, so the new values go straight to the container (ungated calls).
            if newParent then if Restricted() then pendPlace[key]=h;Arm() else Place(h) end end
            if not (sameIds and sameCf) then IdsChanged(h) end
            if filter~=h.filter then Push(h,'filter',c.SetAuraSlotFilterString,c,SLOT,h.filter) end
            if sm~=h.sortM or sd~=h.sortD then
                local dm=AuraContainerSortMethod;local dd=AuraContainerSortDirection
                Push(h,'sort',c.SetAuraSlotSortMethod,c,SLOT,h.sortM or (dm and dm.Default),h.sortD or (dd and dd.Normal))
            end
            if unit~=h.unit then Push(h,'unit',c.SetUnit,c,h.unit) end
            local on=h.enabled
            h.enabled=not on
            h:SetEnabled(on)
        end
        return h
    end
    if not A.Available() then return nil,'unavailable' end
    if created+reserved>=CAP then return nil,'cap' end
    h=setmetatable({key=key,ready=false,ids={},cf={},cfOut={},idMap={}},H)
    Fill(h,spec,kind,m,d)
    CopyIds(h.ids,spec.spellIDs)
    CopyCf(h.cf,spec.candidateFilters)
    handles[key]=h
    if Restricted() then
        reserved=reserved+1
        pendBuild[key]=h
        Arm()
        return h
    end
    if not Build(h) then return nil,'failed' end
    return h
end

function A.WhenUnrestricted(key,fn)
    if key==nil or Secret(key) or type(fn)~='function' then return false end
    if Restricted() then
        pendFn[key]=fn
        Arm()
        return false
    end
    pendFn[key]=nil
    local ok,err=pcall(fn)
    if not ok then Report(key,err) end
    return true
end

-- Rule 8 and the template probe: a plain boolean, cached; no frame is made.
local function Probe()
    if type(CreateFrame)~='function' then return false end
    local cs=C_Secrets
    if type(cs)~='table' or type(cs.ShouldAurasBeSecret)~='function' then return false end
    local au=AuraUtil
    if type(au)~='table' or type(au.IsValidFilterString)~='function' then return false end
    if type(AuraContainerSortMethod)~='table' or type(AuraContainerSortDirection)~='table' then return false end
    local ad=C_AddOns
    if type(ad)~='table' or type(ad.IsAddOnLoaded)~='function' then return false end
    local ok,loading,loaded=pcall(ad.IsAddOnLoaded,ADDON)
    if not ok or Secret(loading) or Secret(loaded) then return false end
    if loaded~=true and loading~=true then
        if type(ad.LoadAddOn)~='function' then return false end
        local ok2,res=pcall(ad.LoadAddOn,ADDON)
        if not ok2 or Secret(res) or res~=true then return false end
    end
    local xu=C_XMLUtil
    if type(xu)~='table' or type(xu.GetTemplateInfo)~='function' then return false end
    local ok3,info=pcall(xu.GetTemplateInfo,TEMPLATE)
    if not ok3 or type(info)~='table' or Secret(info) then return false end
    local kind=info.type
    return type(kind)=='string' and not Secret(kind) and kind=='AuraContainer'
end
function A.Available()
    if available==nil then available=Probe()==true end
    return available
end

local state={cap=CAP}
function A.State()
    state.available=available
    state.created,state.pending,state.failures,state.armed=created,reserved,failedTotal,armed
    return state
end
