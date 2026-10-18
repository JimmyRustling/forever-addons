-- Forever Gear Companion: settings, lifecycle and public bridges.
-- Adapted from AutoGear; CC BY-NC-SA 4.0. See LICENSE.md.
if EUI_CLIENT_BLOCKED then return end
local ADDON, ns = ...
local S = ns.Safe
ns.VERSION, ns.MAX_LEVEL = '0.6.0', 60
_G.FHKGearNS = ns
local DEFAULTS = {
    autoEquip=false,autoQuest=false,autoRoll=false,levellingOnly=true,
    -- 0.6.0 (E28): every feature defaults OFF (Ellesmere's rule for new settings) for every player. Preferred
    -- defaults set from outside (ns.SetPreferredDefaults, below) may turn the login keys on for a new character.
    markQuest=false,tooltip=false,chat=false,markBags=false,markRoll=false,markCharacter=false,
    equipBoE=true,autoEquipMaxQuality=2,equipBoEMaxQuality=2,phase='auto',phaseLevel=60,source='auto',
    ratingUnits='unknown',comparisonModel='weights',fightLength=15,meleeShare=0.175,
    incomingHits=0,useUptime=0.8,allowEstimates=true,targetType='any',objective='damage',weaponStyle='preset',
    profileIncludeWeights=false,profileIncludeRules=false,
    rollNeedUpgrades=true,rollGreedOthers=true,confirmEquipBinds=false,confirmLootRolls=false,autoBags=false,
    markerStyle='border',greedMarkerStyle='coin',markerSize=18,markerOpacity=1,markerPosition='TOPRIGHT',markerOffsetX=0,markerOffsetY=0,
    hunterPet='auto',multiTargets=1,autoAmmo=true,popActions=false,popFound=false,popDuration=8,
    -- 0.5.3 (review G2): roll etiquette. All off by default. (0.5.9, G18: the G4 cap scope toggle is gone;
    -- each rarity cap covers its own items, see ns.AutoEquipAllowed.)
    rollMinGain=0,rollNeedArmorType=false,rollNeedMainStat=false,
    -- Non-gear loot (player, 2026-10-06): your roll by default; Greed or Need up to a rarity on request.
    rollNonGear='player',rollNonGearMaxQuality=2,
    -- 0.5.4 (review R4-2, R4-4): Need on gear a few levels ahead, and Need Only My Weapons. Both off.
    rollNeedLevelsAhead=0,rollNeedOwnWeapons=false,
    -- 0.5.5 (gaps list): mark quest rewards when you read the quest, before accepting it. Off.
    markQuestDetail=false,
    -- 0.5.6 (coverage matrix gap 18): the pop-up card look. Every default is the 0.5.5 look; the
    -- button overlays start at None (6), which keeps today's hover border. Colors live in popColours.
    popScale=1,popAlpha=1,popStrata='HIGH',popWidth=320,popSpacing=6,popMax=3,
    popBorderStyle='solid',popBorderSize=1,popBgAlpha=0.94,
    popTitleSize=11,popNameSize=13,popBodySize=11,popTextOutline='none',popTitleColour='accent',
    popPushedType=6,popHighlightType=6,popFeelClass=false,popFeelBorder=2,
    -- 0.5.7 (gaps list G-1, E-4): count banked gear as owned (behaviour, per character) and the tooltip's
    -- "replaced: sell" note (a look). Both off.
    bankBaseline=false,markReplaced=false,
    -- 0.5.8: price the applied poison, imbue or stone on each weapon (a scoring correction: on).
    valueEnchants=true,
    -- GEAR-NEW-1 phases 3 and B (F6.GN1.B): the best-in-slot planner. Every switch off; the look keys are its
    -- panel's defaults (scope 5.4.1, section 6; Amendment B B6).
    plannerEnabled=false,plannerAutoOpen=false,plannerWidth=320,plannerBorderSize=1,plannerBgAlpha=0.94,plannerTextSize=11,
    plannerAtlasLoot=false,
    -- Amendment C C6 (F6.GN1.C parts C2-C4): Load AtlasLoot Tables, Questie Sources and Auction House Prices, off.
    plannerAtlasLootLoad=false,plannerQuestie=false,plannerAuction=false,
    -- Amendment D GN1DR-10 (F6.GN1.D): Character Slot Buttons, the planner's glyphs on the character window, off.
    plannerSlotButtons=false,
    -- Amendment E E1 (F6.GN1.E): Slot Button Look, how the glyphs show a slot's answer ('arrow' or 'icon'); a look, default Arrow.
    plannerSlotLook='arrow',
    -- GEAR-NEW-1E3 (F6.GN1.E3): Dungeon Reminder, planned upgrades as pop-up cards on entering a dungeon, off.
    plannerDungeonReminder=false,
    -- Phase 4 (F6.GN1.P4; scope 5.4.1, section 6): Record Item Sources and Spyglass Sources, off.
    plannerRecord=false,plannerSpyglass=false,
}
ns.CHAR_DEFAULTS = DEFAULTS
-- Defaults a new character takes at login, once every addon has loaded (0.6.0; F1.2):
-- - E28: the core marks, chat and pop-ups start off for everyone. Preferred defaults (below) may
--   turn them on for a new character.
-- - E6: the Pixel Border marker when Ellesmere's Blizzard skin or Bags is loaded (square slots); the
--   native border otherwise.
-- Only keys a new character never had are set (FHKGearCharDB.ownerFresh, cleared at login), so a choice
-- made before is never overwritten. Resets return to the same values.
local LOGIN_KEYS={tooltip=true,markQuest=true,chat=true,popActions=true,popFound=true,markerStyle=true}
ns.LOGIN_KEYS=LOGIN_KEYS
-- Public (F1.2): preferred defaults for the login keys, set before PLAYER_LOGIN by another addon or a
-- setup tool (FHKGearNS.SetPreferredDefaults{tooltip=true,...}). A new character takes them at
-- login and Resets return to them; a value already saved is never changed. Wrong keys or types are
-- ignored; nil clears them.
local preferred={}
function ns.SetPreferredDefaults(map)
    preferred={}
    if not S.Table(map) then return 0 end
    local n=0
    for key,value in pairs(map) do
        if LOGIN_KEYS[key] and DEFAULTS[key]~=nil and type(value)==type(DEFAULTS[key]) and S.Plain(value) then preferred[key]=value;n=n+1 end
    end
    return n
end
function ns.EllesmereSkins() return ns.AddOnLoaded('EllesmereUIBlizzardSkin') or ns.AddOnLoaded('EllesmereUIBags') end
function ns.DefaultFor(key)
    if preferred[key]~=nil then return preferred[key] end
    if key=='markerStyle' and ns.EllesmereSkins() then return 'pixel' end
    return DEFAULTS[key]
end
-- Colour tokens (review G12): every tooltip, status and pop-up colour. The player's own value lives in
-- FHKGearCharDB.textColours[key] = {r,g,b}; markers keep their own markerColours (upgrade, greed).
-- GEAR-NEW-3 (F6.GV3): one grey for "not actionable" (GV-1: muted takes the plannerQuiet value) and caution in WoW
-- gold #FFD100 (GV-2); greed (the greed-coin gold) and skill (the "usable later" amber) keep #FFC733.
local COLOURS={upgrade={0.25,1,0.35},muted={0.62,0.66,0.70},greed={1,0.78,0.2},skill={1,0.78,0.2},
    caution={1,0.82,0},gain={0.25,1,0.35},loss={1,0.35,0.35},
    -- GEAR-NEW-1 scope 5.3.5: the planner's already-best mark, stale coverage dot and pending square.
    plannerQuiet={0.62,0.66,0.70}}
ns.COLOUR_DEFAULTS=COLOURS
ns.COLOUR_KEYS={'upgrade','muted','greed','skill','caution','gain','loss','plannerQuiet'}
-- The planner panel's border and background (scope 5.3.5): FHKGearCharDB.plannerColours[part], unset = these; an
-- unset background follows Ellesmere's panel tint when Ellesmere exports it (GV-4, ns.EllesmereDarkBg).
ns.PLANNER_COLOUR_DEFAULTS={border={1,1,1,0.15},bg={0.06,0.08,0.10}}
-- Pop-up card colors (0.5.6): FHKGearCharDB.popColours[part] = {r,g,b[,a]}; unset is the 0.5.5 look
-- (title unset follows the Ellesmere accent; feel unset follows the action bars color).
ns.POP_COLOUR_PARTS={border=true,bg=true,title=true,body=true,feel=true}
ns.POP_COLOUR_DEFAULTS={border={1,1,1,0.15},bg={0.06,0.08,0.10},body={0.7,0.7,0.7},feel={0.973,0.839,0.604,1}}
-- Color-blind preset (review G14): Okabe-Ito sky blue and orange, never the uncommon-quality green.
ns.COLOURBLIND={upgrade={0.34,0.71,0.91},greed={0.9,0.62,0},gain={0.34,0.71,0.91},loss={0.9,0.62,0}}
local function ValidColour(c) return S.Table(c) and S.Number(c[1]) and S.Number(c[2]) and S.Number(c[3]) and c[1]>=0 and c[1]<=1 and c[2]>=0 and c[2]<=1 and c[3]>=0 and c[3]<=1 end
ns.ValidColour=ValidColour
function ns.Colour(key)
    local own=ns.Char().textColours[key]
    if ValidColour(own) then return own[1],own[2],own[3] end
    local d=COLOURS[key] or COLOURS.muted
    return d[1],d[2],d[3]
end
-- One click (review G14): marker shape and colors plus the matching text tokens. Resets undo it.
function ns.ApplyColourBlindPreset()
    local c,p=ns.Char(),ns.COLOURBLIND
    c.markerStyle,c.greedMarkerStyle='arrow','coin'
    c.markerColours={upgrade={p.upgrade[1],p.upgrade[2],p.upgrade[3]},greed={p.greed[1],p.greed[2],p.greed[3]}}
    for key,colour in pairs(p) do c.textColours[key]={colour[1],colour[2],colour[3]} end
end
function ns.ColourCode(key)
    local r,g,b=ns.Colour(key)
    return ('|cff%02x%02x%02x'):format(math.floor(r*255+0.5),math.floor(g*255+0.5),math.floor(b*255+0.5))
end
-- GEAR-NEW-3 (F6.GV3), the house style: Gear keeps its own tokens (B3) and reads Ellesmere's public exports (Tier A),
-- each guarded, with the earlier look as its fallback (Gear with Ellesmere alone, or without an export, keeps working).
local NO_EUI={}
local function PublicEUI() local e=rawget(_G,'EllesmereUI');return type(e)=='table' and e or NO_EUI end
local function Unit(v,fallback) if S.Number(v) and v>=0 and v<=1 then return v end;return fallback end
-- GV-4: Ellesmere's panel tint (EllesmereUI.DARK_BG, {r,g,b}) as r,g,b, or nil.
function ns.EllesmereDarkBg()
    local EUI=PublicEUI()
    local d=EUI.DARK_BG
    if not S.Table(d) then return nil end
    local r,g,b=Unit(d.r),Unit(d.g),Unit(d.b)
    if r and g and b then return r,g,b end
end
-- GV-3: Ellesmere's button tokens (the exported BTN_* values), read once per button build into one shared table (GEAR3R-7). The
-- fallbacks are the earlier look (black at 50 %, border white at 20 %, label at 80 %), brightening on hover to full white.
local buttonTokens={}
function ns.ButtonTokens()
    local EUI,t=PublicEUI(),buttonTokens
    t.bgR,t.bgG,t.bgB=Unit(EUI.BTN_BG_R,0),Unit(EUI.BTN_BG_G,0),Unit(EUI.BTN_BG_B,0)
    t.bgA,t.bgHA=Unit(EUI.BTN_BG_A,0.5),Unit(EUI.BTN_BG_HA,0.5)
    t.brdA,t.brdHA=Unit(EUI.BTN_BRD_A,0.2),Unit(EUI.BTN_BRD_HA,1)
    t.txtA,t.txtHA=Unit(EUI.BTN_TXT_A,0.8),Unit(EUI.BTN_TXT_HA,1)
    return t
end
-- One look for Gear's small buttons (the planner's and the pop-up card's): b.gearBg, b.border, b.label, b.gearTokens.
-- An accent button (b.selected, or b.primary: the main action) keeps the accent hue at rest and on hover; the others are
-- white. Hover only raises alpha, never changes the hue (style guide 5a; Ellesmere's MakeStyledButton).
function ns.PaintButton(b,hover,ar,ag,ab)
    local t=b.gearTokens or ns.ButtonTokens()
    if b.gearBg then b.gearBg:SetColorTexture(t.bgR,t.bgG,t.bgB,hover and t.bgHA or t.bgA) end
    local accent=(b.selected or b.primary) and S.Number(ar) and S.Number(ag) and S.Number(ab)
    local r,g,bl=1,1,1
    if accent then r,g,bl=ar,ag,ab end
    if b.border and b.border.SetColor then b.border:SetColor(r,g,bl,accent and (hover and 1 or 0.7) or (hover and t.brdHA or t.brdA)) end
    if b.label then b.label:SetTextColor(r,g,bl,accent and 1 or (hover and t.txtHA or t.txtA)) end
end
local char,account,levelHint
function ns.Char()
    if not S.Table(FHKGearCharDB) then FHKGearCharDB = {} end
    if char==FHKGearCharDB then return char end
    -- Rebind if SavedVariables is assigned after an early consumer.
    if char ~= FHKGearCharDB then char = FHKGearCharDB end
    -- 0.5.3 test builds saved a Greed on Non-Gear Loot toggle: carry an explicit choice over once.
    if char.rollGreedNonGear~=nil then
        if char.rollNonGear==nil and char.rollGreedNonGear==true then char.rollNonGear='greed' end
        char.rollGreedNonGear=nil
    end
    if char.ownerFresh~=nil and not S.Table(char.ownerFresh) then char.ownerFresh=nil end
    for k,v in pairs(DEFAULTS) do
        local value=char[k]
        if value==nil then
            char[k]=v
            if LOGIN_KEYS[k] then char.ownerFresh=char.ownerFresh or {};char.ownerFresh[k]=true end
        elseif not S.Plain(value) or type(value)~=type(v) or type(v)=='number' and not S.Number(value) then
            S.Note('setting:' .. k,'Invalid saved setting reset');char[k]=v
        end
    end
    if char.rollNonGear~='player' and char.rollNonGear~='greed' and char.rollNonGear~='need' then char.rollNonGear='player' end
    for _,k in ipairs({'autoEquipMaxQuality','equipBoEMaxQuality','rollNonGearMaxQuality','rollNeedLevelsAhead'}) do
        if char[k]<0 or char[k]>5 or char[k]~=math.floor(char[k]) then char[k]=DEFAULTS[k] end
    end
    -- 0.5.9 (G18): two rarity caps, each for its own items. Bind on Equip Up To alone covers bind-on-equip
    -- gear; Auto-Equip Up To covers the rest. Rarity Cap: Bind on Equip Only is gone. A bind-on-equip item
    -- used to need both caps, so the stricter one carries over: nothing is equipped that was not before.
    -- Soulbound gear now follows Auto-Equip Up To; a character that had the old toggle on is told once.
    if char.rarityCapsVersion~=1 then
        if char.autoEquipMaxQuality<char.equipBoEMaxQuality then char.equipBoEMaxQuality=char.autoEquipMaxQuality end
        if char.rarityCapBoEOnly==true then ns.rarityCapsNote=true end
        char.rarityCapBoEOnly=nil;char.rarityCapsVersion=1
    end
    for _,k in ipairs({'locked','ignore','ignoreLinks','ratingConversions','rotation','procRates','markerColours','hunterTalents','textColours','popColours','bank','plannerColours','plannerAcquired','plannerPlan'}) do
        if not S.Table(char[k]) then char[k] = {} end
    end
    return char
end
function ns.Account()
    if not S.Table(FHKGearDB) then FHKGearDB = {} end
    if account ~= FHKGearDB then
        account = FHKGearDB
        for _,key in ipairs({'weights','imported','migrationRules'}) do
            if account[key]~=nil and not S.Table(account[key]) then account[key]=nil;S.Note('account:' .. key,'Invalid saved library reset') end
        end
    end
    return account
end
function ns.Level()
    local value = S.Read(UnitLevel,'player')
    value = S.Number(value) and value or 1
    return levelHint and math.max(value,levelHint) or value
end
function ns.SetSlotLocked(slot,on)
    if not S.Number(slot) then return false end
    for _,id in ipairs(ns.Engine.EQUIP_SLOTS) do
        if slot==id then ns.Char().locked[slot]=on and true or nil;ns.Changed('setting');return true end
    end
    return false
end
function ns.SetIgnored(value,on,instance)
    if not S.Plain(value) then return false end
    if instance and S.Text(value) and value:find('item:',1,true) then
        ns.Char().ignoreLinks[value]=on and true or nil;ns.Changed();return true
    end
    local id = S.Number(value) and value or S.Text(value) and tonumber(value:match('^%s*(%d+)%s*$') or value:match('item:(%d+)'))
    if not S.Number(id) or id<=0 or id>=math.huge or id~=math.floor(id) then return false end
    ns.Char().ignore[id]=on and true or nil;ns.Changed();return true
end
function ns.Say(message,forced)
    if S.Text(message) and (forced or ns.Char().chat) then print('|cffd9a521Gear|r ' .. message) end
end
-- An automatic action is reported once (review G13): by its pop-up card, or in chat when no card showed.
function ns.SayAction(message,shown) if not shown then ns.Say(message) end end
-- The footer Reset (review R4-11) returns settings to their defaults and the pop-up cards home. Lists you built item
-- by item keep their own Remove buttons and survive it: Never Equip, slot locks, proc rates and talent ranks.
-- all: everything, lists included (tests, and a future explicit wipe).
function ns.ResetSettings(all)
    local c=ns.Char()
    for k in pairs(DEFAULTS) do c[k]=ns.DefaultFor(k) end
    c.spec=nil
    c.rotation,c.ratingConversions={},{}
    c.markerColours,c.textColours,c.popColours,c.plannerColours={},{},{},{}
    c.plannerFilters=nil
    -- G-NEW-34 Q3 (G34R-8, G34R-10): the cards' position is the module Reset's to return; no section Reset moves it (N34).
    if ns.Notify and ns.Notify.ResetPosition then ns.Notify.ResetPosition() else c.popPos=nil end
    -- The planner's acquired marks and plan (Amendment D D7) are lists the player built: kept by the module Reset,
    -- cleared by the full wipe (GN1DR-15).
    if all then c.locked,c.ignore,c.ignoreLinks,c.procRates,c.hunterTalents,c.bank={},{},{},{},{},{};c.plannerAcquired,c.plannerPlan={},{} end
    ns.Changed('items')
end
-- One setting back to its default.
function ns.ResetSetting(key)
    if DEFAULTS[key]==nil then return end
    ns.Char()[key]=ns.DefaultFor(key)
    ns.Changed('items')
end
function ns.AddOnLoaded(name)
    local loadedOrLoading,loaded=S.Read(C_AddOns and C_AddOns.IsAddOnLoaded,name)
    return S.Plain(loadedOrLoading) and loadedOrLoading==true and (loaded==nil or S.Plain(loaded) and loaded==true)
end
function ns.MythicSimAvailable() return ns.AddOnLoaded('MythicSim') and type(SlashCmdList.MYTHICSIM)=='function' end
function ns.OpenMythicSim()
    if not ns.MythicSimAvailable() then return false end
    local ok=S.Call('MythicSim export',SlashCmdList.MYTHICSIM,'export')
    if not ok then ns.Say('MythicSim could not open its export. Try /msim.',true) end
    return ok
end
function ns.AutoGearActive() return ns.AddOnLoaded('AutoGear') end
function ns.LevellingCapped() return ns.Char().levellingOnly and ns.Level()>=ns.MAX_LEVEL end
function ns.ActionAvailable(kind)
    if type(InCombatLockdown)~='function' then return false end
    if kind=='autoEquip' then return type(GetCursorInfo)=='function' and type(CursorHasItem)=='function' and type(EquipCursorItem)=='function' and C_Container and type(C_Container.PickupContainerItem)=='function' end
    if kind=='autoQuest' then return type(GetQuestReward)=='function' end
    if kind=='autoRoll' then return type(RollOnLoot)=='function' and type(GetLootRollItemInfo)=='function' end
    return false
end
function ns.Automating(kind) return ns.Char()[kind]==true and not ns.LevellingCapped() and not ns.AutoGearActive() and ns.ActionAvailable(kind) end
-- Upgrade Found pop-ups follow Leveling Mode (none from level 60) and stay off while AutoGear runs.
function ns.FoundPopUps() return ns.Char().popFound==true and not ns.LevellingCapped() and not ns.AutoGearActive() end
local bagsAfterCombat=false
-- The bank window is open (Count Banked Gear, 0.5.7): bank reads happen only then.
local bankOpen=false
function ns.BankOpen() return bankOpen end
-- A saved rarity cap, 0 (Poor) to 5 (Legendary); anything else reads as the default, Uncommon.
function ns.RarityCap(value) return S.Number(value) and value>=0 and value<=5 and value or 2 end
-- Two rarity caps (0.5.9, G18), each for its own items, for auto-equip and for Need on loot rolls:
-- - Bind on Equip Up To (with Auto-Equip Bind on Equip Items on): bind-on-equip gear, which you could
--   still sell or trade until equipping makes it soulbound (player, 2026-10-06);
-- - Auto-Equip Up To: everything else: gear already soulbound, bind on pickup, or that never binds.
-- A loot roll item follows the cap of how it binds (R3-4: a BoP roll item never skips a cap).
function ns.AutoEquipAllowed(info)
    if not info or info.missing or not S.Number(info.quality) then return false end
    local c=ns.Char()
    if info.bound=='boe' then return c.equipBoE==true and info.quality<=ns.RarityCap(c.equipBoEMaxQuality) end
    return info.quality<=ns.RarityCap(c.autoEquipMaxQuality)
end
local frame=CreateFrame('Frame')
ns.frame,ns.handlers=frame,{}
local handlers=ns.handlers
-- Shared subscriptions (GEAR-NEW-1 phase 2, scope 5.2.1). Gear's one event frame keeps a set of owners per
-- event: the event stays registered while any owner wants it, so one owner can only drop its own claim.
-- Gear's own calls are owner 'gear' (ns.Want). Returns true when the event is registered after the call.
local owners,listeners={},{}
-- The eight scoring events: their handlers hold the cache drops every owner depends on, so they run while
-- any owner wants the event; their Gear-only steps check Gear's own claim (G below).
local SCORING={PLAYER_EQUIPMENT_CHANGED=true,PLAYER_LEVEL_UP=true,SKILL_LINES_CHANGED=true,SPELLS_CHANGED=true,
    PLAYER_TALENT_UPDATE=true,PLAYER_SPECIALIZATION_CHANGED=true,WEAPON_ENCHANT_CHANGED=true,UNIT_PET=true}
ns.SCORING_EVENTS=SCORING
function ns.WantFor(owner,event,on)
    local set=owners[event]
    if on then
        -- Already held by this owner (RF-GEAR-12): registered, so no pcall, validity check or key string again.
        if set and set[owner] then return true end
        if C_EventUtils and S.Read(C_EventUtils.IsEventValid,event)==false then return set~=nil end
        if not S.Call('event:' .. event,frame.RegisterEvent,frame,event) then return set~=nil end
        if not set then set={};owners[event]=set end
        set[owner]=true
        return true
    end
    if set then
        set[owner]=nil
        if next(set) then return true end
        owners[event]=nil
    end
    if frame.UnregisterEvent then frame:UnregisterEvent(event) end
    return false
end
function ns.Want(event,on) return ns.WantFor('gear',event,on) end
function ns.Wants(owner,event) local set=owners[event];return set~=nil and set[owner]==true end
local function AnyWants(event) return owners[event]~=nil end
ns.AnyWants=AnyWants
local function G(event) return ns.Wants('gear',event) end
-- ns.Listen(owner, event, fn, phase): fn(event, ...) runs 'before' or 'after' (the default) Gear's handler,
-- while its owner wants the event. One listener per owner, event and phase; fn = nil removes it. The lists
-- are rebuilt into new arrays on change, so a dispatch walks the snapshot it started with.
function ns.Listen(owner,event,fn,phase)
    phase=phase=='before' and 'before' or 'after'
    local old=listeners[event]
    local lists={before={},after={}}
    if old then
        for _,key in ipairs({'before','after'}) do
            for _,l in ipairs(old[key]) do if not (l.owner==owner and key==phase) then lists[key][#lists[key]+1]=l end end
        end
    end
    if type(fn)=='function' then lists[phase][#lists[phase]+1]={owner=owner,fn=fn,key='listener:' .. tostring(owner) .. ':' .. event} end
    listeners[event]=(#lists.before>0 or #lists.after>0) and lists or nil
end
-- Caches settled (scope 5.2.1): fired by Gear's own code once the caches of a scoring change are right for
-- any owner. ns.OnCachesSettled(owner, fn) registers fn(reason); owners holding no scoring event are skipped.
local settled={}
function ns.OnCachesSettled(owner,fn)
    local out={}
    for _,s in ipairs(settled) do if s.owner~=owner then out[#out+1]=s end end
    if type(fn)=='function' then out[#out+1]={owner=owner,fn=fn,key='settled:' .. tostring(owner)} end
    settled=out
end
local function WantsScoring(owner)
    for event in pairs(SCORING) do if ns.Wants(owner,event) then return true end end
    return false
end
function ns.FireCachesSettled(reason)
    local list=settled
    for i=1,#list do local s=list[i];if WantsScoring(s.owner) then S.Call(s.key,s.fn,reason) end end
end
-- Combat queue (F4.RF-CORESVC; ADR-0001 s3.3, V-A 3.4; DEF-09). Gear's own copy of the Companion's service, written
-- here, never shared (B3). ns.AfterCombat(key, fn): fn now when out of combat (returns true), else once after combat
-- (returns false). A key keeps one pending fn, the latest; pending keys run in the order they were first queued (an
-- array, not pairs), each inside S.Call. PLAYER_REGEN_ENABLED is claimed only while something is pending, under the
-- queue's own owner 'afterCombat': under 'gear', ns.Refresh would drop the claim (it releases Gear's REGEN claim when
-- its own waits are empty) and a queued fn would never run. ns.CancelAfterCombat(key), ns.AfterCombatPending(key).
local acKeys,acFns,acSlot,acN,acLive,acListen={},{},{},0,0,false
-- One bounded pass (INTEGRATE-F4B): only the keys pending when combat ended run; a fn that queues again while it runs
-- (combat still reported on) waits for the next combat end instead of running again in this pass, so the pass ends.
local function RunAfterCombat()
    ns.WantFor('afterCombat','PLAYER_REGEN_ENABLED',false)
    local n=acN
    for i=1,n do
        local key,fn=acKeys[i],acFns[i]
        acKeys[i],acFns[i]=nil,nil
        if acSlot[key]==i then acSlot[key]=nil end
        if fn then S.Call(key,fn) end
    end
    local m,live=0,0
    for i=n+1,acN do
        local key,fn=acKeys[i],acFns[i]
        acKeys[i],acFns[i]=nil,nil
        m=m+1;acKeys[m],acFns[m],acSlot[key]=key,fn,m
        if fn then live=live+1 end
    end
    acN,acLive=m,live
    if live>0 then ns.WantFor('afterCombat','PLAYER_REGEN_ENABLED',true) end
end
function ns.AfterCombat(key,fn)
    if key==nil or type(fn)~='function' then return false end
    if S.Read(InCombatLockdown)~=true then ns.CancelAfterCombat(key);fn();return true end
    local i=acSlot[key]
    if i then
        if not acFns[i] then acLive=acLive+1 end
        acFns[i]=fn
    else
        acN=acN+1;acKeys[acN],acFns[acN],acSlot[key]=key,fn,acN;acLive=acLive+1
    end
    if not acListen then acListen=true;ns.Listen('afterCombat','PLAYER_REGEN_ENABLED',RunAfterCombat) end
    ns.WantFor('afterCombat','PLAYER_REGEN_ENABLED',true)
    return false
end
function ns.CancelAfterCombat(key)
    local i=key~=nil and acSlot[key]
    if not i or not acFns[i] then return end
    acFns[i]=false;acLive=acLive-1
    if acLive<=0 then ns.WantFor('afterCombat','PLAYER_REGEN_ENABLED',false) end
end
function ns.AfterCombatPending(key) local i=key~=nil and acSlot[key];return i and acFns[i] and true or false end
-- Leading-edge coalescer (F4.RF-CORESVC; V-A 3.4, RF-GEAR-30), for the five simple "time queued; expires so a lost timer
-- never blocks" queues only (the bag pass, the bank read, the page refresh, the look refresh, Upgrade Found); not the
-- model refresh, the soft settle or the planner driver. ns.Coalesce(key, fn, delay[, expiry]): the first call queues fn
-- after delay seconds (C_Timer.After; at once when the timer is missing or raises) and returns true; calls while it is
-- queued are absorbed (false). The queued time expires after expiry seconds (default 1), so a lost timer never blocks
-- the key. ns.CoalesceRearm(key) forgets it: the next call queues its own timer (one already pending still runs fn).
-- One runner per key, built on its first call: no closure per call. Callers pass stable functions.
local coAt,coFn,coRun,coNote={},{},{},{}
function ns.Coalesce(key,fn,delay,expiry)
    if key==nil or type(fn)~='function' then return false end
    local at=coAt[key]
    if at and S.Time()-at<(S.Number(expiry) and expiry or 1) then return false end
    coFn[key]=fn
    local run=coRun[key]
    if not run then run=function() coAt[key]=false;coFn[key]() end;coRun[key]=run;coNote[key]=tostring(key) .. ' timer' end
    coAt[key]=S.Time()
    if not S.Call(coNote[key],C_Timer and C_Timer.After,S.Number(delay) and delay>0 and delay or 0,run) then run() end
    return true
end
function ns.CoalesceRearm(key) if coAt[key] then coAt[key]=false end end
-- One bag pass (0.6.0, E23, E27). Everything that reads the bags (the Hunter model's ammo, Upgrade Found,
-- the markers and auto-equip) asks for its part here; a burst of requests (several BAG_UPDATE_DELAYED,
-- an equipment change, a settings write) becomes one pass on the next frame, which reads the bags once
-- and compares each item once (Engine pass memo). Markers and Upgrade Found share one upgrade list.
-- In combat nothing runs: the parts wait, and one pass follows PLAYER_REGEN_ENABLED.
local pass,passQueued,passAfterCombat={},nil,false -- passQueued: time queued; expires so a lost timer never blocks passes
-- The Hunter model's refresh (QueueModel, below): time queued; a lost timer can never block refreshes for more
-- than 2 s. modelReasons: the scoring changes whose Settled waits for the next model pass (scope 5.2.1).
local modelQueued,modelReasons=nil,{}
local REASONS={'open','level','skills','spells','spec','equipment','enchant','pet','bags'}
local function FireModelReasons()
    for _,reason in ipairs(REASONS) do if modelReasons[reason] then modelReasons[reason]=nil;ns.FireCachesSettled(reason) end end
    for reason in pairs(modelReasons) do modelReasons[reason]=nil;ns.FireCachesSettled(reason) end
end
-- True while QueueModel's timer is armed or a model part waits in the pending pass (also after combat).
function ns.ModelPending() return modelQueued~=nil and S.Time()-modelQueued<2 or pass.model==true end
-- The one rule (GN1X-1): a row's Settled waits for a pending model pass, else it fires at once.
local function Settle(reason)
    if ns.ModelPending() then modelReasons[reason]=true else ns.FireCachesSettled(reason) end
end
ns.SettleCaches=Settle
-- A part is queued only while its feature is on, so nothing is scheduled for features that are off.
local function Model() return ns.HunterModel and ns.HunterModel.Active() end
local PASS_PARTS={ammo=Model,model=Model,
    found=function() return ns.FoundPopUps() end,
    markers=function() local c=ns.Char();return c.markBags or c.markCharacter end,
    equip=function() return ns.Automating('autoEquip') end}
local function InCombat() return S.Read(InCombatLockdown)==true end
local function PassBody(want)
    local E=ns.Engine
    local M=ns.HunterModel
    -- Ammo bought or used up changes which guns or bows can shoot: read it from the pass's snapshot.
    if want.ammo and M and M.Active() then M.AmmoChanged();if M.PrimeAmmo then M.PrimeAmmo() end end
    -- The Hunter model reads live stats; rescore only when its weights really moved (its 2 % rule).
    if want.model and M and M.Active() and M.Refresh() then
        ns.Weights.Invalidate();E.Invalidate()
        if ns.InvalidateOptions then ns.InvalidateOptions() end
        want.markers,want.equip=true,true
    end
    local shared
    local function Upgrades()
        if not shared then local jobs,positions=E.BagUpgrades();shared={jobs or {},positions or {}} end
        return shared[1],shared[2]
    end
    if want.found and ns.Notify and ns.Notify.ScanFound then ns.Notify.ScanFound(Upgrades) end
    if want.markers and ns.MarkersPass then ns.MarkersPass(Upgrades) end
    -- Last: an equip changes the bags, and the events it sends ask for the next pass.
    if want.equip and ns.EquipNow then ns.EquipNow() end
end
local function RunBagPass()
    passQueued=nil
    if not next(pass) then return end
    if InCombat() then passAfterCombat=true;ns.Want('PLAYER_REGEN_ENABLED',true);return end
    local want=pass;pass={}
    local model=want.model
    ns.bagPasses=(ns.bagPasses or 0)+1
    ns.Engine.BeginPass()
    S.Call('bag pass',PassBody,want)
    ns.Engine.EndPass()
    -- Item data still loading: one more pass once it arrives (the waiter budget bounds the retries).
    if ns.Engine.HasPending() and ns.Actions and (want.found or want.markers) then
        ns.Actions.Wait('bag pass',function() ns.QueueBagPass({found=want.found,markers=want.markers}) end)
    end
    -- The model part ran: every change that waited for it settles now, once each (scope 5.2.1 (c)).
    if model then FireModelReasons() end
end
function ns.QueueBagPass(parts)
    if S.Table(parts) then for k,v in pairs(parts) do if v and PASS_PARTS[k] and PASS_PARTS[k]() then pass[k]=true end end end
    if not next(pass) then return end
    if InCombat() then passAfterCombat=true;ns.Want('PLAYER_REGEN_ENABLED',true);return end
    if passQueued and S.Time()-passQueued<1 then return end
    passQueued=S.Time()
    if not S.Call('bag pass timer',C_Timer and C_Timer.After,0,RunBagPass) then RunBagPass() end
end
function ns.BagPassWaiting() return passAfterCombat end
-- Forget the queued time, so the next request schedules its own timer. Harmless if one is pending: the
-- later timer finds the parts already done and returns.
function ns.RearmBagPass() passQueued=nil end
function ns.BagPassAfterCombat()
    if not passAfterCombat then return end
    passAfterCombat=false
    ns.QueueBagPass()
end
local subscribedProvider
local function SubscribeProvider()
    local api=rawget(_G,'ForeverGearAPI')
    if not ns.AddOnLoaded('ForeverGear') or not S.Table(api) or api==subscribedProvider or type(api.RegisterCallback)~='function' then return end
    local ok=S.Call('ForeverGear callback',api.RegisterCallback,api,ADDON,function()
        ns.Engine.Invalidate()
        if ns.InvalidateOptions then ns.InvalidateOptions() end
        if ns.RefreshMarkers then ns.RefreshMarkers() end
        ns.QueueBagPass({equip=true})
    end)
    if ok then subscribedProvider=api end
end
function ns.ActiveFeatures()
    local c=ns.Char()
    return c.tooltip or c.markQuest or c.markBags or c.markRoll or c.markCharacter or ns.FoundPopUps() or ns.Automating('autoEquip') or ns.Automating('autoQuest') or ns.Automating('autoRoll')
end
function ns.Refresh()
    SubscribeProvider()
    local c=ns.Char()
    local equip,quest,roll=ns.Automating('autoEquip'),ns.Automating('autoQuest'),ns.Automating('autoRoll')
    -- Count Banked Gear (0.5.7, G-1): bank open and close events only while it is on. Forever's tabbed
    -- bank opens through the interaction manager (Camelot BankFrame.lua: RegisterPlayerInteraction Banker);
    -- BANKFRAME_OPENED is asked too, for clients that still send it.
    local bank=c.bankBaseline==true
    if not bank then bankOpen=false end
    ns.Want('BANKFRAME_OPENED',bank);ns.Want('BANKFRAME_CLOSED',bank)
    ns.Want('PLAYER_INTERACTION_MANAGER_FRAME_SHOW',bank);ns.Want('PLAYER_INTERACTION_MANAGER_FRAME_HIDE',bank)
    ns.Want('PLAYERBANKSLOTS_CHANGED',bank and bankOpen)
    ns.Want('BAG_UPDATE_DELAYED',equip or c.markBags or ns.FoundPopUps() or bank and bankOpen)
    ns.Want('PLAYER_EQUIPMENT_CHANGED',ns.ActiveFeatures())
    ns.Want('SKILL_LINES_CHANGED',ns.ActiveFeatures())
    ns.Want('PLAYER_LEVEL_UP',ns.ActiveFeatures())
    ns.Want('SPELLS_CHANGED',ns.ActiveFeatures())
    ns.Want('PLAYER_TALENT_UPDATE',ns.ActiveFeatures())
    ns.Want('PLAYER_SPECIALIZATION_CHANGED',ns.ActiveFeatures())
    ns.Want('WEAPON_ENCHANT_CHANGED',ns.ActiveFeatures())
    ns.Want('UNIT_PET',ns.ActiveFeatures() and ns.HunterModel and ns.HunterModel.Active())
    ns.Want('EQUIP_BIND_CONFIRM',equip)
    ns.Want('QUEST_COMPLETE',quest or c.markQuest)
    ns.Want('QUEST_FINISHED',quest or c.markQuest)
    ns.Want('QUEST_DETAIL',c.markQuest and c.markQuestDetail)
    -- The quest pick is reported once the quest is really turned in (review R4-17); without the event, at once.
    ns.turnInEvent=ns.Want('QUEST_TURNED_IN',quest)
    ns.Want('START_LOOT_ROLL',roll or c.markRoll)
    ns.Want('CONFIRM_LOOT_ROLL',roll)
    ns.Want('CANCEL_LOOT_ROLL',roll or c.markRoll)
    if not equip and not bagsAfterCombat and not passAfterCombat and not (ns.Notify and ns.Notify.Waiting and ns.Notify.Waiting()) then ns.Want('PLAYER_REGEN_ENABLED',false) end
    if ns.Actions then ns.Actions.Refresh() end
    -- One pass for the markers and auto-equip (E23).
    if ns.RefreshMarkers then ns.RefreshMarkers() end
    if equip then ns.QueueBagPass({equip=true}) end
    -- The planner's UNIT_PET claim follows the Hunter model on the same trigger as Gear's (GN1W-4).
    if ns.Planner then ns.Planner.Reclaim() end
    -- The recorder's claims follow the master and Record Item Sources (phase 4, owner plannerRecord).
    if ns.PlannerSources then ns.PlannerSources.Sync() end
    -- The planner's tab follows its master (F6.GN1.B): nothing is created while it is off.
    if ns.PlannerUI then ns.PlannerUI.Sync() end
end
function ns.Changed(reason)
    if ns.Actions then ns.Actions.Cancel() end
    ns.RearmBagPass()
    if reason=='items' then ns.Items.Invalidate() end
    -- In combat the live stats can be secret (SC6G-3): the model rebuilds in the pass after combat, ahead of its
    -- equip step, as DropContextCaches does.
    if ns.HunterModel then
        if S.Read(InCombatLockdown)==true then ns.QueueModelPart() else ns.HunterModel.Refresh() end
    end
    ns.Weights.Invalidate();ns.Engine.Invalidate()
    if ns.Context then ns.Context.Invalidate() end
    -- A plain settings write keeps the cached options page (it refreshes in place); anything else may
    -- change which rows a page has.
    if reason~='setting' and ns.InvalidateOptions then ns.InvalidateOptions() end
    if ns.StoreProfile then ns.StoreProfile() end
    ns.Refresh()
end
local skillCount,contextQueued=false,false
local function SkillCount()
    return S.Read(C_SkillInfo and C_SkillInfo.GetNumSkillLines) or
        S.Read(C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines)
end
-- Level, talents, spells or skills changed what items are worth. The caches are dropped at once (cheap);
-- in combat (a weapon skill-up) the Hunter model refresh and the rescoring pass wait for combat to end (E27).
-- Scope 5.2.1: the cache half runs for any owner of the event (DropContextCaches), the work half only for Gear
-- (GearHalf). In combat the model part is queued here, so a waiting Settled follows the after-combat pass
-- whoever listens (GN1X-2); its reason is recorded only while the Hunter model is on (GN1W-2).
function ns.QueueModelPart(reason)
    if reason and Model() then modelReasons[reason]=true end
    ns.QueueBagPass({model=true})
end
local function DropContextCaches(requirements,reason)
    if requirements then ns.Items.Invalidate() end
    local combat=S.Read(InCombatLockdown)==true
    if ns.HunterModel and not combat then ns.HunterModel.Refresh() end
    if combat then ns.QueueModelPart(reason) end
    ns.Weights.Invalidate();ns.Engine.Invalidate()
    if ns.Context then ns.Context.Invalidate() end
end
ns.DropContextCaches=DropContextCaches
local function GearHalf()
    if ns.InvalidateOptions then ns.InvalidateOptions() end
    if ns.RefreshMarkers then ns.RefreshMarkers() end
    ns.QueueBagPass({equip=true})
end
-- The Hunter model reads live stats: refresh it once after equipment or pet changes settle (0.5 s), in a
-- bag pass (out of combat, E27), and rescore only when its weights really moved (its 2 % rule).
-- reason (GN1X-1): the scoring change whose Settled the model pass fires; recorded only while the model is on.
local function QueueModel(reason)
    if not (ns.HunterModel and ns.HunterModel.Active()) then return end
    if reason then modelReasons[reason]=true end
    if modelQueued and S.Time()-modelQueued<2 then return end
    modelQueued=S.Time()
    S.Call('model timer',C_Timer and C_Timer.After,0.5,function()
        modelQueued=nil
        ns.QueueBagPass({model=true})
        -- The model part was refused (the model turned off meanwhile): nothing will run, so settle now.
        if not pass.model then FireModelReasons() end
    end)
end
ns.QueueModel=QueueModel
handlers.SKILL_LINES_CHANGED=function()
    -- Weapon skill-ups change a weapon's hit chance. No reason here (GN1W-1): this row records 'skills' at its
    -- own Settled step, after the 0.2 s timer has dropped the requirement caches.
    QueueModel()
    -- The tooltip's weapon skill line reads the live skill (E25: its memo starts over).
    if ns.InvalidateTooltips then ns.InvalidateTooltips() end
    if ns.Notify and G('SKILL_LINES_CHANGED') then S.Call('skill pop-up',ns.Notify.SkillCheck) end
    if contextQueued then return end
    contextQueued=true
    C_Timer.After(0.2,function()
        contextQueued=false
        local count=SkillCount()
        if AnyWants('SKILL_LINES_CHANGED') then
            if S.Number(count) and S.Number(skillCount) then
                if ns.Items.InvalidateRequirements(count~=skillCount) then
                    DropContextCaches(false,'skills')
                    if G('SKILL_LINES_CHANGED') then GearHalf() end
                end
            else
                DropContextCaches(true,'skills')
                if G('SKILL_LINES_CHANGED') then GearHalf() end
            end
        end
        skillCount=count
        Settle('skills')
    end)
end
-- SPELLS_CHANGED and talent updates come in bursts and can be frequent. Coalesce them, and keep
-- the item cache: only entries blocked by requirements are dropped, so a newly learned weapon
-- skill unlocks items without re-reading every tooltip (audit status N03).
local spellsQueued=false
local function SpellsSettled()
    spellsQueued=false
    if not (AnyWants('SPELLS_CHANGED') or AnyWants('PLAYER_TALENT_UPDATE')) then return end
    ns.Items.InvalidateRequirements(true)
    DropContextCaches(false,'spells')
    if G('SPELLS_CHANGED') or G('PLAYER_TALENT_UPDATE') then GearHalf() end
    Settle('spells')
end
local function QueueSpells()
    if spellsQueued then return end
    spellsQueued=true
    S.Call('spells timer',C_Timer and C_Timer.After,0.5,SpellsSettled)
end
handlers.SPELLS_CHANGED=QueueSpells
handlers.PLAYER_TALENT_UPDATE=QueueSpells
-- A temporary weapon enchant changes only the worn weapons' comparison, not item facts.
handlers.WEAPON_ENCHANT_CHANGED=function()
    ns.Engine.InvalidateEquipped()
    if G('WEAPON_ENCHANT_CHANGED') then
        if ns.RefreshMarkers then ns.RefreshMarkers() end
        ns.QueueBagPass({equip=true})
    end
    Settle('enchant')
end
handlers.PLAYER_SPECIALIZATION_CHANGED=function(unit)
    if unit and unit~='player' then return end
    DropContextCaches(false,'spec')
    if G('PLAYER_SPECIALIZATION_CHANGED') then GearHalf() end
    Settle('spec')
end
handlers.PLAYER_LEVEL_UP=function(level)
    local gear=G('PLAYER_LEVEL_UP')
    if gear and ns.Actions then ns.Actions.ClearManual() end
    if S.Number(level) then levelHint=level;if gear then ns.Refresh() end end
    C_Timer.After(0.5,function()
        local actual=S.Read(UnitLevel,'player')
        if S.Number(actual) and levelHint and actual>=levelHint then levelHint=nil end
        DropContextCaches(true,'level')
        -- Gear's steps check its claim when the timer fires (a feature turned off within 0.5 s skips them).
        if G('PLAYER_LEVEL_UP') then GearHalf() end
        if G('PLAYER_LEVEL_UP') then ns.Refresh() end
        -- Gear that waited for this level is an upgrade now (0.5.5 gaps list): Upgrade Found shows it.
        if G('PLAYER_LEVEL_UP') and ns.Notify then ns.Notify.QueueFound() end
        Settle('level')
    end)
end
handlers.UNIT_PET=function(unit) if unit=='player' then QueueModel('pet');Settle('pet') end end
handlers.PLAYER_EQUIPMENT_CHANGED=function(slot)
    ns.Engine.InvalidateEquipped()
    if ns.HunterModel then ns.HunterModel.AmmoChanged() end
    QueueModel('equipment')
    if G('PLAYER_EQUIPMENT_CHANGED') then
        if ns.Actions and not ns.Actions.Acknowledge(slot) then ns.Actions.Changed(slot) end
        if ns.RefreshMarkers then ns.RefreshMarkers() end
        ns.QueueBagPass({ammo=true,equip=true})
    end
    Settle('equipment')
end
-- Count Banked Gear (0.5.7, G-1): read the bank when it opens and after each change while it is open.
-- Never on close (the containers may be gone by then), so the last open read is what is remembered.
local bankQueued=nil -- time queued; expires so a lost timer never blocks reads
local function ReadBankSoon()
    if bankQueued and S.Time()-bankQueued<1 then return end
    bankQueued=S.Time()
    local function Run() bankQueued=nil;if bankOpen and ns.Engine.ReadBank() and ns.RefreshMarkers then ns.RefreshMarkers() end end
    if not S.Call('bank timer',C_Timer and C_Timer.After,0.3,Run) then Run() end
end
ns.ReadBankSoon=ReadBankSoon
local function BankShown(on)
    if on and not ns.Char().bankBaseline then return end
    bankOpen=on and true or false
    if bankOpen then ns.Engine.ReadBank();ReadBankSoon() end
    ns.Refresh()
end
ns.BankShown=BankShown
local function Banker(kind)
    local banker=Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.Banker
    return S.Number(kind) and S.Number(banker) and kind==banker
end
handlers.BANKFRAME_OPENED=function() BankShown(true) end
handlers.BANKFRAME_CLOSED=function() BankShown(false) end
handlers.PLAYER_INTERACTION_MANAGER_FRAME_SHOW=function(kind) if Banker(kind) then BankShown(true) end end
handlers.PLAYER_INTERACTION_MANAGER_FRAME_HIDE=function(kind) if Banker(kind) then BankShown(false) end end
handlers.PLAYERBANKSLOTS_CHANGED=function() if bankOpen then ReadBankSoon() end end
-- Bags changed: one pass for every consumer (E23). Every Auto Shot changes the quiver stack (review GU6):
-- in combat the pass waits and runs once afterwards (E27).
local BAG_PARTS={ammo=true,found=true,markers=true,equip=true}
handlers.BAG_UPDATE_DELAYED=function()
    -- The ammo icon read walks the bags again on its next use (readiness F1-B2 PERF RP-2).
    if ns.Engine.BagsChanged then ns.Engine.BagsChanged() end
    if bankOpen then ReadBankSoon() end
    if S.Read(InCombatLockdown)==true then bagsAfterCombat=true;ns.Want('PLAYER_REGEN_ENABLED',true);return end
    -- Ammo bought or used up changes which guns or bows can shoot.
    QueueModel('bags')
    ns.QueueBagPass(BAG_PARTS)
end
function ns.BagsAfterCombat()
    if bagsAfterCombat then bagsAfterCombat=false;handlers.BAG_UPDATE_DELAYED() end
    ns.BagPassAfterCombat()
end
local function Migrate()
    local acct,ag=ns.Account(),rawget(_G,'AutoGearDB')
    if acct.migratedAutoGear or not S.Table(ag) then return end
    acct.migratedAutoGear=true
    local scales,locks={},0
    if S.Table(ag.ImportedWeights) then
        acct.imported=acct.imported or {}
        for key,w in pairs(ag.ImportedWeights) do
            if S.Text(key) and S.Table(w) then
                local copy={}
                for stat,value in pairs(w) do
                    if S.Text(stat) and S.Number(value) and value>=0 and value<=100000 then copy[stat]=value
                    elseif stat=='weapons' and S.Text(value) then copy.weapons=value end
                end
                if copy.DPS then copy.RangedDPS,copy.MeleeDPS=copy.RangedDPS or copy.DPS,copy.MeleeDPS or copy.DPS;copy.DPS=nil end
                acct.imported[key]=copy
                if #scales<16 then scales[#scales+1]=key:gsub(':',' ') end
            end
        end
    end
    acct.migrationRules={locked={},quest={}}
    if ag.LockGearSlots and S.Table(ag.LockedGearSlots) then
        for slot,rule in pairs(ag.LockedGearSlots) do
            if S.Number(slot) and S.Table(rule) and rule.enabled then acct.migrationRules.locked[slot]=true;locks=locks+1 end
        end
    end
    -- Rules are offered for explicit import in Equipment Rules; automation stays OFF.
    -- Never silent (review G10): say once what was copied, and where it now takes effect.
    table.sort(scales)
    if #scales>0 then
        ns.Say(('Copied %d AutoGear weight scale%s (%s). Gear now scores those specs with them; your own weights on the Stat Weights page still win.')
            :format(#scales,#scales==1 and '' or 's',table.concat(scales,', ')),true)
    end
    if locks>0 then
        ns.Say(('Found %d AutoGear slot lock%s. They are not applied: import them in Gear > Equipment Rules > AutoGear Slot Locks.'):format(locks,locks==1 and '' or 's'),true)
    end
    acct.migrationSummary={scales=#scales,locks=locks}
end
-- What AutoGear does on this character and which Gear toggle covers it (review G10). Lines for the Disable dialog.
local AUTOGEAR_FEATURES={
    {keys={'Enabled'},text='equips upgrades',gear='autoEquip',label='Auto-Equip Upgrades'},
    {keys={'AutoLootRoll','AutoRollOnBoEBlues','AutoRollOnEpics'},text='rolls on loot',gear='autoRoll',label='Auto-Roll on Loot'},
    {keys={'AutoCompleteItemQuests'},text='picks quest rewards',gear='autoQuest',label='Auto-Pick Quest Rewards'},
    {keys={'AutoAcceptQuests'},text='accepts and hands in quests'},
    {keys={'AutoSellGreys'},text='sells gray items'},
    {keys={'AutoRepair'},text='repairs at vendors'},
    {keys={'AutoAcceptPartyInvitations'},text='accepts party invitations'},
}
function ns.AutoGearSummary()
    local ag,c,out=rawget(_G,'AutoGearDB'),ns.Char(),{}
    if not S.Table(ag) then return out end
    for _,f in ipairs(AUTOGEAR_FEATURES) do
        local on=false
        for _,key in ipairs(f.keys) do if S.Plain(ag[key]) and ag[key]==true then on=true end end
        if on then
            if f.gear then out[#out+1]=('AutoGear %s. Gear: %s is %s.'):format(f.text,f.label,c[f.gear] and 'on' or 'off')
            else out[#out+1]=('AutoGear %s. Gear does not do this.'):format(f.text) end
        end
    end
    return out
end
ns.Migrate=Migrate
handlers.ADDON_LOADED=function(name)
    if name==ADDON then char,account=nil,nil;ns.Char();ns.Account();ns.Weights.Invalidate();ns.Engine.Invalidate();ns.Context.Invalidate();return end
    if name=='ForeverGear' or name=='MythicSim' or name=='AutoGear' then
        ns.Engine.Invalidate()
        if ns.InvalidateOptions then ns.InvalidateOptions() end
        if ns.InstallProfileBridge then ns.InstallProfileBridge() end
        ns.Refresh()
    end
end
-- A new character's login defaults (E28 preferred defaults, E6 marker style): every addon has loaded by now.
function ns.ApplyLoginDefaults()
    local c=ns.Char()
    local fresh=c.ownerFresh
    c.ownerFresh=nil
    if not S.Table(fresh) then return false end
    for key in pairs(fresh) do if LOGIN_KEYS[key] then c[key]=ns.DefaultFor(key) end end
    return true
end
handlers.PLAYER_LOGIN=function()
    ns.Want('PLAYER_LOGIN',false)
    ns.Char();ns.ApplyLoginDefaults();ns.Account();Migrate();skillCount=SkillCount()
    if ns.rarityCapsNote then
        ns.rarityCapsNote=nil
        ns.Say('Rarity caps (0.5.9): Rarity Cap: Bind on Equip Only is gone. Auto-Equip Up To now covers soulbound and bind-on-pickup gear, and Bind on Equip Up To bind-on-equip gear. Raise Auto-Equip Up To on the Automation page to let blue quest rewards through.',true)
    end
    if ns.InstallProfileBridge then ns.InstallProfileBridge() end
    ns.Changed()
    if ns.InstallMarkers then ns.InstallMarkers() end
    if ns.Notify then ns.Notify.RegisterUnlock();ns.Notify.QueueFound();S.Call('skill pop-up',ns.Notify.SkillCheck) end
end
ns.Want('ADDON_LOADED',true);ns.Want('PLAYER_LOGIN',true)
-- Dispatch (scope 5.2.1): 'before' listeners, Gear's handler, then 'after' listeners, each over the list
-- that was current when the event arrived. A scoring handler runs while any owner wants its event; any
-- other handler only while Gear does. An event no owner holds (never delivered in game) runs as before.
-- Each listener runs inside S.Call (F4.RR-17, RS-08): one owner's error is noted (/fhkgear errors) and never
-- skips Gear's handler or another owner's listener for that event.
frame:SetScript('OnEvent',function(_,event,...)
    local lists=listeners[event]
    if lists then
        local list=lists.before
        for i=1,#list do local l=list[i];if ns.Wants(l.owner,event) then S.Call(l.key,l.fn,event,...) end end
    end
    local fn=handlers[event]
    if fn then
        local set=owners[event]
        if set==nil or set.gear or SCORING[event] then fn(...) end
    end
    if lists then
        local list=lists.after
        for i=1,#list do local l=list[i];if ns.Wants(l.owner,event) then S.Call(l.key,l.fn,event,...) end end
    end
end)
SLASH_FHKGEAR1='/fhkgear'
SlashCmdList.FHKGEAR=function(message)
    local cmd,arg=(S.Text(message) and message or ''):match('^%s*(%S*)%s*(.-)%s*$')
    cmd=cmd:lower()
    local function Say(text) ns.Say(text,true) end
    if cmd=='scan' then
        local jobs=ns.Engine.BagUpgrades()
        if #jobs==0 then Say('No supported upgrades in your bags.') end
        for _,job in ipairs(jobs) do Say(('%s -> slot %d (%s)'):format(job.info.link,job.target,job.reason or 'upgrade')) end
        -- Count Banked Gear (0.5.7, G-1): banked upgrades are listed, never equipped.
        if ns.Char().bankBaseline then
            local banked=ns.Engine.BankItems()
            if #banked==0 then Say('Count Banked Gear: open your bank once so Gear can remember it.') end
            for _,job in ipairs(banked) do
                local delta,target,reason=ns.Engine.Verdict(job.info)
                if delta then Say(('In your bank: %s -> slot %d (%s). Take it out to equip it.'):format(job.link,target,reason or 'upgrade')) end
            end
        end
    elseif cmd=='item' then
        local _,link=S.Read(GameTooltip and GameTooltip.GetItem,GameTooltip)
        local info=link and ns.Items.Read(link)
        if not info then Say('Hover an item first.');return end
        if info.missing then Say('Item data pending: ' .. (info.reason or 'loading'));return end
        local parts={}
        for stat,v in pairs(info.stats) do if S.Number(v) then parts[#parts+1]=stat .. '=' .. v .. (info.lineStats[stat] and ' (Equip line)' or '') end end
        table.sort(parts)
        local delta,slot,reason=ns.Engine.Verdict(info)
        local score=ns.Engine.Score(info)
        Say(('%s score %s, %s, stats: %s; verdict: %s'):format(link,S.Number(score) and ('%.2f'):format(score) or 'unavailable',
            info.usable and 'usable' or ('not usable: ' .. (info.reason or 'requirements')),table.concat(parts,', '),
            delta and ((reason or 'upgrade') .. ' -> slot ' .. slot) or reason or 'no upgrade'))
        local w=ns.Weights.Current() or {}
        for _,p in ipairs(info.procs or {}) do
            local what=p.stat and ('+%g %s for %ss'):format(p.amount,p.stat,tostring(p.duration or '?')) or p.damage and ('%g damage'):format(p.damage) or 'multiple/resource effect'
            local rate,known,note=ns.Engine.ProcRate(info,p,w)
            local how=p.kind=='use' and ('use, %ss cooldown'):format(tostring(p.cooldown or '?')) or ('%s, %.2f per minute; %s'):format(p.kind=='struck' and 'when struck' or 'chance on hit',rate*60,note)
            Say(('Proc: %s (%s) = +%.2f score (estimate)'):format(what,how,ns.Engine.ProcValue(info,p,w)))
        end
        for _,line in ipairs(info.unparsed or {}) do Say('Line not scored yet: ' .. line) end
        for _,line in ipairs(info.unknown or {}) do Say('Unknown: ' .. line) end
        for stat,value in pairs(info.rawRatings or {}) do Say(('Raw %s rating: %g'):format(stat,value)) end
        -- Applied weapon enchants (0.5.8): per hand this weapon fits, the enchant, its chance, its procs per
        -- second on this weapon and on the worn one, and what it is worth on each.
        if ns.Enchants and ns.Engine.MELEE[info.equipLoc] then
            local N=ns.Enchants
            local function Part(d,label)
                if not S.Table(d) then return label .. ': unknown' end
                local out=label
                if S.Number(d.speed) then out=out .. (' speed %.2f'):format(d.speed) end
                if S.Number(d.rate) then out=out .. (': %.3f procs per sec'):format(d.rate) end
                return out .. (' (%+.2f)'):format(S.Number(d.value) and d.value or 0)
            end
            for _,hand in ipairs(ns.Engine.Slots(info,ns.Weights.Current()) or {}) do
                if hand==16 or hand==17 then
                    local rec,where=N.Applied(hand),N.HAND_NAMES[hand]
                    if rec.has then
                        local named=rec.entry and (rec.entry.name or rec.entry.family) or ('an unidentified enchant' .. (rec.id and (' (ID ' .. rec.id .. ')') or ''))
                        if not N.On() then Say(('Enchant (%s): %s, not valued (Value Applied Weapon Enchants is off); comparisons for this hand stay manual.'):format(where,named))
                        elseif not N.Priced(hand) then Say(('Enchant (%s): Gear cannot price %s; comparisons for this hand stay manual.'):format(where,named))
                        else
                            local _,known,d=N.SlotValue(hand,info)
                            local set=ns.Engine.Equipped()
                            local worn=set[hand] and set[hand].info
                            local chance=S.Table(d) and S.Number(d.chance) and (', %d%% per hit'):format(d.chance) or ''
                            local text=('Enchant (%s): %s%s; %s'):format(where,named,chance,known and Part(d,"this weapon's") or "this weapon's speed is unknown, so it stays your choice")
                            if worn and worn~=info and ns.Engine.MELEE[worn.equipLoc] then
                                local _,_,dw=N.SlotValue(hand,worn)
                                text=text .. '; vs ' .. Part(dw,(worn.name or 'the worn weapon') .. "'s")
                            end
                            Say(text .. '.')
                        end
                    end
                end
            end
        end
        -- Why not equipped (0.5.7, gaps list G-15): every rule that keeps it off you, last.
        local why=ns.Engine.WhyNot(info)
        if #why==0 then Say('Why not equipped: nothing blocks it; auto-equip takes it at its next bag check.')
        else Say('Why not equipped: ' .. table.concat(why,'; ') .. '.') end
        if ns.Engine.Replaced(info) then Say('Replaced: worse than what you wear in every slot it fits, so it is safe to sell.') end
    elseif cmd=='status' then
        local _,source=ns.Weights.Current();local class=ns.Weights.ClassSpec()
        local name,how=ns.Weights.SpecLabel()
        Say(('%s %s (%s), %s phase; weights: %s%s (approximate).'):format(name,class,how,ns.Weights.Phase(),source,ns.Engine.UsesForeverGear() and ' (ForeverGear scores)' or ''))
        Say(('Automatic: equip %s, quest %s, roll %s%s%s.'):format(tostring(ns.Automating('autoEquip')),tostring(ns.Automating('autoQuest')),tostring(ns.Automating('autoRoll')),
            ns.LevellingCapped() and '; Leveling Mode: off at 60' or '',ns.AutoGearActive() and '; AutoGear is enabled, so Gear only marks' or ''))
        -- What the live stat conversions changed (0.5.5): stats and the Forever talents counted.
        if ns.Weights.lastConversions then Say('Live conversions: ' .. table.concat(ns.Weights.lastConversions,', ') .. '.') end
        -- Forever weapon rules (0.5.7, G-6 to G-8): the talents and abilities counted, and the off-hand share.
        local rules=ns.Weights.WeaponRules()
        if #rules.used>0 then Say(('Weapon rules: %s; off hand %d%% of its damage.'):format(table.concat(rules.used,', '),math.floor(rules.offHand*100+0.5))) end
        -- Applied weapon enchants (0.5.8).
        local applied=ns.Enchants and ns.Enchants.Status() or {}
        if #applied>0 then Say('Weapon enchants: ' .. table.concat(applied,', ') .. (ns.Enchants.On() and '.' or ' (Value Applied Weapon Enchants is off).')) end
        if ns.Char().bankBaseline then
            local bank=ns.Char().bank
            Say(('Count Banked Gear: %d banked gear items remembered.'):format(S.Table(bank) and S.Table(bank.items) and #bank.items or 0))
        end
    elseif cmd=='ammo' then
        -- F1.15b: the raw ammo slot reads, Gear's reading and the cursor, as one paste of evidence.
        local function V(v) if not S.Plain(v) then return 'secret' end;return tostring(v) end
        local slot=ns.Engine.AmmoInventory()
        local id,link=S.Read(GetInventoryItemID,'player',slot),S.Read(GetInventoryItemLink,'player',slot)
        local texture,count=S.Read(GetInventoryItemTexture,'player',slot),S.Read(GetInventoryItemCount,'player',slot)
        Say(('Ammo slot %s reads: ID %s, link %s, icon %s, count %s.'):format(V(slot),V(id),V(link),V(texture),V(count)))
        local wornLink,wornID,how=ns.Engine.WornAmmo()
        Say('Gear reads: ' .. (wornID and ('%s (item %d, by %s).'):format(wornLink,wornID,how) or 'nothing (unknown).'))
        local kind,held=S.Read(GetCursorInfo)
        local A=ns.Actions
        Say(('Cursor: has item %s, holds %s %s. Ammo needed %s, uses ammo %s. Ammo auto-equip: %s.'):format(V(S.Read(CursorHasItem)),V(kind),V(held),
            V(S.Read(C_PaperDollInfo and C_PaperDollInfo.AmmoNeeded)),V(S.Read(UnitUsesAmmo,'player')),
            A.AmmoRefused() and 'stopped this session (refused)' or A.AmmoUnread() and ('taken, slot unread (item ' .. A.AmmoUnread() .. ')') or 'ready'))
    elseif cmd=='errors' then
        if #S.errors==0 then Say('No recorded Gear API errors.') end
        for _,err in ipairs(S.errors) do Say(err.key .. ': ' .. err.message .. ' (' .. S.counts[err.key] .. ')') end
    elseif cmd=='ignore' or cmd=='allow' then
        if not ns.SetIgnored(arg,cmd=='ignore') then Say('Enter an item link or ID.') end
    elseif cmd=='lock' or cmd=='unlock' then
        if not ns.SetSlotLocked(tonumber(arg),cmd=='lock') then Say('Enter a supported slot number.') end
    elseif cmd=='context' and ns.Context then Say(ns.Context.Description())
    elseif cmd=='planner' then
        -- Scope 5.3.6 (GN1R-17): toggles the panel only while the character window shows; never opens it.
        if not ns.Char().plannerEnabled then Say('Turn on Best in Slot Planner in Gear > Planner first.');return end
        if not (ns.PlannerUI and ns.PlannerUI.Toggle()) then Say('Open your character window, then type /fhkgear planner again.') end
    elseif cmd=='hunter' then
        if not (ns.HunterModel and ns.HunterModel.Available()) then Say('The Hunter model needs a Hunter and the client stat API.',true);return end
        local text=ns.HunterModel.Report()
        if EllesmereUI and EllesmereUI.ShowCopyPopup then EllesmereUI:ShowCopyPopup('Forever Gear Companion Hunter Model','Live inputs, assumptions and weights. Ctrl+C to copy.',text)
        else for line in text:gmatch('[^\n]+') do Say(line,true) end end
    elseif EllesmereUI and EllesmereUI.OpenPlugin then EllesmereUI.OpenPlugin(ADDON) end
end

