if EUI_CLIENT_BLOCKED then return end
-- Pet Summon Glow (this file was SummonBar.lua until audit C54, 2026-10-07). The Pets And Summons
-- bar it once held is retired (player, 2026-10-07): Ellesmere's action bars and Quickdraw hold any
-- pet or summon spell. Its saved table (summonBar) stays in the profile, unread; the old file is in
-- the git history.
--
-- What Ellesmere lacks stays: PET SUMMON GLOW. While your pet is missing or dead, Ellesmere's own
-- action buttons that hold Call Pet / Revive Pet (hunter) or a demon summon (warlock) glow, in the
-- style picked on the row (None by default). Same public approach as the reactive glows
-- (HunterCues.lua / ClassCues.lua): the buttons from the action bars' barButtons list, the spell
-- from GetActionInfo, the glow on our own child frame through Ellesmere's glow engine. Nothing is
-- protected: no attribute, size, point or visibility of an Ellesmere button is touched.
-- The bar's count text is not carried over: Ellesmere's buttons already show a summon's Soul Shard
-- count (Blizzard's UpdateCount, C_ActionBar.GetActionDisplayCount), and the Summon Hawk counter
-- was never confirmed in game.
-- Runtime (audit Batch 2b P6, 2026-10-07): the glow is drawn by the shared button glow path
-- (ActionButtons.lua, A41: one map, one overlay per button for every glow owner); events through the
-- Bootstrap kit's hub (key 'petSummonGlow'), only while a style is picked. Hunters and warlocks only.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
do
    local ok,_,class=pcall(UnitClass,'player')
    if ok and type(class)=='string' and class~='HUNTER' and class~='WARLOCK' then return end
end
local S={}
NS.PetSummonGlow=S
local function Plain(v) return not (issecretvalue and issecretvalue(v)) end
local function Number(v) return Plain(v) and type(v)=='number' and v==v end
local function Text(v) return Plain(v) and type(v)=='string' and v~='' end
local function Table(v) return Plain(v) and type(v)=='table' end
local function Read(fn,...)
    if type(fn)~='function' then return end
    local ok,a,b=pcall(fn,...)
    if ok and Plain(a) then return a,Plain(b) and b or nil end
end
local function Yes(v) return Plain(v) and v==true end
-- Any rank (F4.SC-09): the kit's NS.SpellKnown.
local function Known(id) return NS.SpellKnown(id) end
local function SpellName(id)
    local n=Read(C_Spell and C_Spell.GetSpellName,id)
    return Text(n) and n or nil
end
local function Class() local _,c=Read(_G.UnitClass,'player');return c end
S.Class=Class

-- Spells (Wowhead Forever spell pages, 2026-10-07: 883 Call Pet, 982 Revive Pet; one rank each).
S.CALL,S.REVIVE=883,982
S.LONE_WOLF=415370
-- Warlock demons in trainer order; Incubus is Forever's (WarlockTomes data).
S.DEMONS={688,697,712,713,691} -- Imp, Voidwalker, Succubus, Incubus, Felhunter

-- Settings: profile key petSummonGlow (Profiles.lua PROFILE_KEYS). None until a style is picked;
-- set once, so Match Action Bars (an unset Match key) stays chosen.
function NS.EllesmerePetSummonGlowSettings()
    if not Table(FHKEllesmereDB) then FHKEllesmereDB={} end
    local s=FHKEllesmereDB.petSummonGlow
    if not Table(s) then s={};FHKEllesmereDB.petSummonGlow=s end
    if s.missingGlowType==nil then s.missingGlowMatch=false;s.missingGlowType=0 end
    return s
end
-- On means a style that can draw: Match Action Bars, or any style but None.
function S.On(s)
    s=s or NS.EllesmerePetSummonGlowSettings()
    if s.missingGlowMatch~=false then return true end
    return Number(s.missingGlowType) and s.missingGlowType~=0 or false
end

-------------------------------------------------------------------------------
-- Pet state and the spells to light.
-------------------------------------------------------------------------------
-- 'alive', 'dead' or 'missing'; nil when the client hides it (secret): then nothing glows.
function S.PetState()
    local exists=Read(_G.UnitExists,'pet')
    if exists==nil then return nil end
    if exists~=true then return 'missing' end
    local dead=Read(_G.UnitIsDead,'pet')
    if dead==nil then return nil end
    return dead==true and 'dead' or 'alive'
end
-- Playing without a pet on purpose (Lone Wolf, Demonic Sacrifice, the warnings' "no pet" choice).
local function NoPetByChoice(class)
    if type(NS.EllesmereNoPetByChoice)=='function' then
        local ok,v=pcall(NS.EllesmereNoPetByChoice)
        if ok and v==true then return true end
    end
    if class=='HUNTER' then
        local T=NS.HunterTalents
        if T and type(T.Has)=='function' and Yes(Read(T.Has,'loneWolf')) then return true end
        return Known(S.LONE_WOLF)
    end
    return false
end
-- Dead, a ghost or on a taxi: no summon can be cast, so no glow asks for one.
local function Away()
    return Yes(Read(_G.UnitIsDeadOrGhost,'player')) or Yes(Read(_G.UnitOnTaxi,'player'))
end
-- The spell names to light for this class and pet state. A missing hunter pet may be dismissed or
-- dead (an absent unit cannot tell), so both Call Pet and Revive Pet light; a dead one, Revive only.
-- out: a table to fill (wiped first; the runtime reuses one), else a new one.
local DEAD_IDS,MISSING_IDS={S.REVIVE},{S.CALL,S.REVIVE}
function S.Wanted(class,state,out)
    if out then for k in pairs(out) do out[k]=nil end else out={} end
    if state~='missing' and state~='dead' then return out end
    local ids
    if class=='HUNTER' then ids=state=='dead' and DEAD_IDS or MISSING_IDS
    elseif class=='WARLOCK' then ids=S.DEMONS
    else return out end
    for _,id in ipairs(ids) do
        if Known(id) then local n=SpellName(id);if n then out[n]=true end end
    end
    return out
end

-------------------------------------------------------------------------------
-- The glow on Ellesmere's action buttons: the shared button glow path (ActionButtons.lua).
-------------------------------------------------------------------------------
local GLOW='petSummon'
NS.RegisterEllesmereButtonGlow(GLOW,{settings=function() return NS.EllesmerePetSummonGlowSettings() end,prefix='missingGlow',host='icon',priority=30})
S.Glowing=function() return NS.EllesmereButtonGlowsLit() end

-------------------------------------------------------------------------------
-- Runtime: events only while a style is picked and the class has a pet.
-------------------------------------------------------------------------------
local KEY='petSummonGlow'
local enabled,cfg=false,nil
-- Out of combat a missing pet waits a moment: zoning, landing and a reload bring it back.
local GRACE=3
local missingSince,graceToken=nil,0
local names={} -- the spell names to light now, reused
-- Returns the spell names it lights (empty while nothing should glow).
function S.Check()
    for k in pairs(names) do names[k]=nil end
    local class=Class()
    local state=enabled and S.PetState() or nil
    if enabled and state and state~='alive' and not Away() and not NoPetByChoice(class) then
        local combat=Yes(Read(_G.InCombatLockdown))
        local ready=true
        if state=='missing' and not combat then
            local now=Read(_G.GetTime) or 0
            if not missingSince then
                missingSince=now;graceToken=graceToken+1
                local token=graceToken
                if C_Timer and C_Timer.After then C_Timer.After(GRACE+.05,function() if token==graceToken and enabled then S.Check() end end) end
            end
            ready=now-missingSince>=GRACE
        elseif state~='missing' then missingSince=nil end
        if ready then S.Wanted(class,state,names) end
    else
        missingSince=nil
    end
    NS.SetEllesmereButtonGlow(GLOW,enabled and names or nil)
    return names
end
function S.OnEvent(_,event)
    if event=='UNIT_PET' or event=='PLAYER_ENTERING_WORLD' then missingSince=nil;graceToken=graceToken+1 end
    S.Check()
end
-- The hub calls fn(event, ...): the same handler without the frame argument.
local function OnHub(event,...) S.OnEvent(nil,event,...) end
local function Register(event,unit)
    local valid=C_EventUtils and C_EventUtils.IsEventValid
    if type(valid)=='function' then local ok,v=pcall(valid,event);if ok and v==false then return end end
    NS.On(event,KEY,OnHub,unit)
end
function S.State() return {enabled=enabled,key=KEY,glowing=NS.EllesmereButtonGlowsLit()} end
-- Profiles.lua resyncs it after a profile change.
function NS.SyncEllesmerePetSummonGlow()
    cfg=NS.EllesmerePetSummonGlowSettings()
    local class=Class()
    NS.OffAll(KEY)
    enabled=S.On(cfg) and (class=='HUNTER' or class=='WARLOCK')
    missingSince=nil;graceToken=graceToken+1
    -- A new style redraws: what is lit stops and lights again (restyle). The action bar slot and
    -- page events belong to the shared button glow path.
    if not enabled then NS.SetEllesmereButtonGlow(GLOW,nil,true);return end
    for _,event in ipairs({'PLAYER_ENTERING_WORLD','SPELLS_CHANGED','PLAYER_REGEN_DISABLED','PLAYER_REGEN_ENABLED','PLAYER_DEAD','PLAYER_ALIVE','PLAYER_UNGHOST',
        'PLAYER_CONTROL_LOST','PLAYER_CONTROL_GAINED'}) do Register(event) end
    Register('UNIT_PET','player');Register('UNIT_HEALTH','pet');Register('UNIT_FLAGS','pet')
    NS.SetEllesmereButtonGlow(GLOW,names,true)
    S.Check()
end

-- /run FHKEllesmereNS.ExplainEllesmerePetSummonGlow() prints what the glow sees.
function NS.ExplainEllesmerePetSummonGlow(out)
    out=type(out)=='function' and out or print
    local s=NS.EllesmerePetSummonGlowSettings()
    local class=Class()
    local state=S.PetState()
    out('FHK Pet Summon Glow: style '..(s.missingGlowMatch~=false and 'Match Action Bars' or tostring(s.missingGlowType))
        ..', '..(enabled and 'on' or 'off')..', class '..tostring(class)..', pet '..tostring(state)
        ..', away '..tostring(Away())..', no pet by choice '..tostring(NoPetByChoice(class)))
    -- What would light: the dead-pet spells while it is dead, else the missing-pet ones.
    local wanted=S.Wanted(class,state=='dead' and 'dead' or 'missing')
    local list={}
    for n in pairs(wanted) do list[#list+1]=n end
    table.sort(list)
    for _,n in ipairs(list) do out('  '..n..': '..#(NS.EllesmereButtonsForSpell(n) or {})..' Ellesmere button(s)') end
    if #list==0 then out('  no Call Pet / Revive Pet / demon summon learned') end
    local lit=0
    for _ in pairs(NS.EllesmereButtonGlowsLit()) do lit=lit+1 end -- lit means fhkGlowOn (H-NEW-1 s3.1)
    out('  glowing now: '..lit)
end
-- The retired bar's diagnostic name (the 1.9.5 checklist) says where it went.
function NS.ExplainEllesmereSummonBar(out)
    out=type(out)=='function' and out or print
    out('FHK: the Pets And Summons bar is retired. Put pet and summon spells on an Ellesmere action bar or a Quickdraw menu.')
    NS.ExplainEllesmerePetSummonGlow(out)
end

-------------------------------------------------------------------------------
-- Options: Unit Frames > Pet > PET SUMMON GLOW (and the class row's Pet tab).
-------------------------------------------------------------------------------
local LINK_TIP='Pet and summon spells live on Ellesmere\'s own bars now: put Call Pet, Revive Pet, Mend Pet, Eyes of the Beast or your demon summons on an Ellesmere action bar, or in a Quickdraw menu. This opens the Action Bars page.'
function NS.AddEllesmereSummonOptions(Row)
    local class=Class()
    if class~='HUNTER' and class~='WARLOCK' then return end
    -- The glow and the link both need Ellesmere's action bars: no section without them.
    local A=C_AddOns
    if A and type(A.IsAddOnLoaded)=='function' then
        local ok,v=pcall(A.IsAddOnLoaded,'EllesmereUIActionBars')
        if ok and v==false then return end
    end
    local blank=EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then
        Row({type='label',text='Pet Missing Glow'},{type='label',text='Pet And Summon Spells'})
        return
    end
    local hunter=class=='HUNTER'
    local function Settings() return NS.EllesmerePetSummonGlowSettings() end
    local glow=NS.EllesmereGlowRow and NS.EllesmereGlowRow('Pet Missing',Settings,function() NS.SyncEllesmerePetSummonGlow() end,{prefix='missingGlow',
        tooltip=hunter and 'While your pet is missing or dead, the Ellesmere action buttons that hold Call Pet and Revive Pet glow (never with Lone Wolf, or when you play without a pet). None by default.'
            or 'While no demon is out, the Ellesmere action buttons that hold your demon summons glow (never after Demonic Sacrifice unless you have Demonic Pact, or when you play without a pet). None by default.'})
    if glow then Row(glow,blank) end
    Row({type='link',text='Pet And Summon Spells',module='EllesmereUIActionBars',page='Bar Display',tooltip=LINK_TIP,solo=true},blank)
    if not glow then return end
    -- The section's one Reset (H-41, F5.N34b), confirmed and alone on the last row: the glow's colors and
    -- Pixel Glow cog values; the style picked on the row is the glow's on/off and stays.
    local function Reset()
        local s=Settings()
        local drop={}
        for k in pairs(s) do if type(k)=='string' and k:find('^missingGlow') and k~='missingGlowType' and k~='missingGlowMatch' then drop[#drop+1]=k end end
        for _,k in ipairs(drop) do s[k]=nil end
        NS.SyncEllesmerePetSummonGlow()
    end
    local tip='Restores the glow\'s colors and Pixel Glow settings. The glow style you picked stays.'
    local reset=NS.EllesmereSectionReset and NS.EllesmereSectionReset('Pet Summon Glow',Reset,tip,{'Pet Missing Glow'})
        or {type='button',text='Reset Pet Summon Glow',tooltip=tip,onClick=Reset,resetKeeps={'Pet Missing Glow'}}
    reset.solo=true
    Row(reset,blank)
end

NS.On('PLAYER_LOGIN','petSummonGlow.boot',function() NS.Off('PLAYER_LOGIN','petSummonGlow.boot');NS.SyncEllesmerePetSummonGlow() end)
