if EUI_CLIENT_BLOCKED then return end
-- Core: the warning lanes, in the style of Ellesmere's Low Durability warning (same font, size,
-- pulse and position, stacked just below it), and the warnings several classes share: low/empty
-- ammo, unspent talent points and pet status (hunter and warlock). New reminders are opt-in.
-- F1.4 (2026-10-08, AGENTS.md P8): the hunter-only warnings (aspects, pet food, feed pet, pet
-- level, Frenzy) are in HunterWarnings.lua and plug in through W.RegisterFeature.
-- H-57 Amendment A (F4.H6a): the Mend Pet, Mend Range and Health Funnel warnings are retired: pet
-- health is secret to addons even out of combat on Forever 70338, so they could never show. Their
-- saved keys (warnings.petHealth, warnings.petRange) stay in profiles, unread. The hunter's Pet
-- Health Cue (HunterPetHealthCue.lua) shows both states on the element.
-- Runtime (audit Batch 2b P6, 2026-10-07): every event through the Bootstrap kit's hub (keys
-- 'warnings', 'warnings.route', 'warnings.errorText'; the hunter's 'warnings.target', 'warnings.feed'), the
-- pet range poll on the kit's shared 0.25 s timer, settings validated once (NS.Settings). With
-- every warning off nothing is subscribed, except 'warnings.route' for the rest of a session in which an
-- error type we hid was released (G-NEW-30A: the switch is never written back on; a stated P9 deviation).
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
local KEY='warnings'

local DEFAULTS={ammoLow=200,ammoCritical=50,aspects=false,petLow=40,petStatus=false,
    feed=false,feedContent=true,petFood=false,petFoodLow=10,dangerSound='none',warnSound='none',
    -- errorHide (Hide Error Types, G-NEW-30) has no default on purpose: nil is nothing ticked, and a table
    -- default would be shared through the kit's metatable (G30R-3). errorFilter is retired (G30-1).
    errorRaise=false,errorY=110,errorX=0,criticalY=150,criticalX=0,
    -- Text style (player, 2026-10-06): off follows Ellesmere's Low Durability text.
    textCustom=false,textSize=30,combatTextSize=22,textOutline='native',
    -- Class kits (2026-10-06), all off: Pet On Passive (hunter and warlock), Missing / Dead Pet
    -- out of combat, "I Play Without A Pet", and the pet level warning.
    petPassive=false,petPassiveOOC=false,petStatusOOC=false,noPet=false,petLevel=false,petLevelGap=3,
    -- Warriors and rogues with a stat bow or gun (review S11): off; out of combat only, never critical.
    ammoOthers=false,
    -- Low Ammo, Unspent Talent, the combat lane and Tranquilizing Shot: off until chosen (F1.2).
    ammo=false,talents=false,critical=false,tranq=false}
-- Corrupted SavedVariables fall back to the default (validated once, see NS.EllesmereWarningSettings).
local LIMITS={petLevelGap={1,10},ammoLow={50,1000},ammoCritical={0,200}}
local OUTLINES={native=true,outline='OUTLINE',thick='THICKOUTLINE',none=''}
-- Sounds by choice key. 'eui:<key>' picks a sound from Ellesmere's alert catalogue.
local SOUNDS={raid=_G.SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959,alarm=_G.SOUNDKIT and SOUNDKIT.ALARM_CLOCK_WARNING_3 or 12889,
    ready=_G.SOUNDKIT and SOUNDKIT.READY_CHECK or 8960,tick=_G.SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or 856}
local euiSoundPaths,euiSoundNames,euiSoundOrder
local function EuiSounds()
    if euiSoundPaths==nil then
        euiSoundPaths=false
        if type(EUI.BuildAlertSoundTables)=='function' then
            local ok,paths,names,order=pcall(EUI.BuildAlertSoundTables)
            if ok and type(paths)=='table' and type(names)=='table' and type(order)=='table' then
                euiSoundPaths,euiSoundNames,euiSoundOrder=paths,names,order
            end
        end
    end
    return euiSoundPaths or nil
end
local function EuiPath(choice)
    if type(choice)~='string' or choice:sub(1,4)~='eui:' then return end
    local paths=EuiSounds()
    local path=paths and paths[choice:sub(5)]
    return type(path)=='string' and path or nil
end
local function ValidSound(choice)
    return choice=='none' or SOUNDS[choice]~=nil or EuiPath(choice)~=nil
end
local AMMO_WEAPONS={[2]=true,[3]=true,[18]=true} -- bows, guns, crossbows
local AMMO_SLOT,RANGED_SLOT=_G.INVSLOT_AMMO or 0,_G.INVSLOT_RANGED or 18
local PALETTE=NS.Colours or {}
local RED,AMBER=PALETTE.alert or {1,0.27,0.27},PALETTE.caution or {1,0.82,0}
local function Public(v) return not (issecretvalue and issecretvalue(v)) end
local function Text(v) return Public(v) and type(v)=='string' and v~='' end
local function Number(v)
    return Public(v) and type(v)=='number' and v==v and v>-math.huge and v<math.huge
end
local function Read(fn,...)
    if type(fn)~='function' then return nil end
    local ok,a,b,c=pcall(fn,...)
    if ok and Public(a) and Public(b) and Public(c) then return a,b,c,true end
    return nil,nil,nil,false
end
-- R3-5 (/fdk all, live 70338): in combat the client restricts auras for addon code. A by-name or
-- by-ID read then returns nothing for a restricted aura (RequiresNonSecretAura), so nothing means
-- "unknown", not "absent". True while auras are restricted (C_Secrets.ShouldAurasBeSecret) and
-- this spell's aura is not flagged readable (ShouldSpellAuraBeSecret). No C_Secrets: no restriction.
local function AuraHidden(id)
    local S=C_Secrets
    if type(S)~='table' or type(S.ShouldAurasBeSecret)~='function' or Read(S.ShouldAurasBeSecret)==false then return false end
    return not (id and Read(S.ShouldSpellAuraBeSecret,id)==false)
end
local function Calm() return NS.EllesmereReduceMotion and NS.EllesmereReduceMotion() end
local function Hunter() return select(2,Read(UnitClass,'player'))=='HUNTER' end
local function PlayerClass() return select(2,Read(UnitClass,'player')) end
-- Away policy (review S2, section 0): Bootstrap's NS.EllesmereAway(kind) when present.
-- kind 'bought' (low supplies) shows while mounted; 'act' and 'buff' do not.
local function AwayFor(kind)
    local fn=NS.EllesmereAway
    if type(fn)=='function' then
        local ok,v=pcall(fn,kind)
        if ok then return v~=nil end
    end
    -- Same rule as Bootstrap: an unreadable state is not a reason.
    if Read(UnitIsDeadOrGhost,'player')==true or Read(UnitOnTaxi,'player')==true or Read(UnitHasVehicleUI,'player')==true then return true end
    return kind~='bought' and Read(IsMounted)==true
end
-- Classes besides hunters that can fire ammo (a stat bow or gun).
local AMMO_CLASSES={WARRIOR=true,ROGUE=true}

-- The tooltip and text-style kits (NS.EllesmereTipRows, NS.EllesmereTextStyle*) live in Bootstrap.lua.

-- Native durability uses direct SetFont calls and an anonymous UIParent child.
-- Plugin rules (2026-10-06): no hooks on Ellesmere's functions and no reads of its "_"
-- fields. The label is found through public widget API only (a UIParent child whose font
-- string says Ellesmere's own "Low Durability" text), on our sync and the inventory events,
-- and only its Blizzard SetFont method is hooked. No replacement warning or polling driver.
local nativeWarningText
local OnHub -- the warnings' event handler on the hub (set with the events below)
local function DurabilityLabel()
    local word='Low Durability'
    if type(EUI.L)=='function' then local ok,w=pcall(EUI.L,'Low Durability');if ok and Text(w) then word=w end end
    local found
    for _,frame in ipairs({UIParent:GetChildren()}) do
        if Public(frame) and type(frame)=='table' and type(frame.GetRegions)=='function' then
            for _,region in ipairs({frame:GetRegions()}) do
                local kind=type(region)=='table' and Read(region.GetObjectType,region) or type(region)=='table' and region.objectType
                local text=type(region)=='table' and type(region.GetText)=='function' and Read(region.GetText,region)
                if (kind=='FontString' or kind==nil) and Text(text) and text:sub(1,#word)==word and type(region.GetFont)=='function' then
                    if found and found~=region then return end -- ambiguous native surface: leave it alone
                    found=region
                end
            end
        end
    end
    return found
end
-- F4.RF-P2 (RF-FEAT-02): UIParent's child count at the last scan. Ellesmere's label is a new UIParent child, so with the
-- same count the walk would find what it found before (nothing); unreadable counts keep the old scan on every call.
do
local scannedKids
function NS.SyncEllesmereNativeWarningOutline()
    if not NS.ApplyEllesmereCueText or not hooksecurefunc then return end
    if not nativeWarningText and NS.EllesmereVividTextEnabled and NS.EllesmereVividTextEnabled() and
        UIParent and UIParent.GetChildren then
        local kids=Read(UIParent.GetNumChildren,UIParent)
        local found
        if not (type(kids)=='number' and kids==scannedKids) then
            found=DurabilityLabel()
            scannedKids=type(kids)=='number' and kids or nil
        end
        if found then
            nativeWarningText=found
            hooksecurefunc(found,'SetFont',function(fs) NS.ApplyEllesmereCueText(fs,'world',true) end)
        end
    end
    if OnHub then
        local wait=not nativeWarningText and NS.EllesmereVividTextEnabled and NS.EllesmereVividTextEnabled() and
            (not EllesmereUIDB or EllesmereUIDB.repairWarning~=false)
        for _,event in ipairs({'UPDATE_INVENTORY_DURABILITY','UPDATE_INVENTORY_ALERTS'}) do
            if wait then NS.On(event,KEY,OnHub) else NS.Off(event,KEY) end
        end
    end
    if nativeWarningText then NS.ApplyEllesmereCueText(nativeWarningText,'world') end
    if NS.SyncEllesmereErrorText then NS.SyncEllesmereErrorText() end
end
end -- the scan state is a block local: the main chunk is near Lua's 200-local limit (RF-CORE-24)

-- Blizzard's error line ("Out of range.", "You have no target.") sat over the
-- middle of the screen, among nameplates (player: "should move upwards and be
-- large"). It moves to the top of the screen, below the guide arrow, in the
-- warning font at 80 % of the warning size, with the world outline. Off restores
-- its native anchors, font and width. Blizzard re-anchors are followed back.
local errorBase,errorPlacing
-- One alert lane at the top of the screen (player: "where the Blizzard error text
-- is, is where our cues should be"): the error line first, our warnings beneath.
-- Warning text size: our own when Warning Text Style is on, else Ellesmere's Low Durability size.
local function WarnSize()
    local s=NS.EllesmereWarningSettings()
    if s.textCustom==true and Number(s.textSize) then return math.max(10,math.min(60,s.textSize)) end
    local db=EllesmereUIDB
    return (db and db.durWarnTextSize) or 30
end
local function WarnOutline()
    local s=NS.EllesmereWarningSettings()
    local o=s.textCustom==true and OUTLINES[s.textOutline]
    if type(o)=='string' then return o,true end
    return EUI.GetFontOutlineFlag and EUI.GetFontOutlineFlag('extras') or 'OUTLINE',false
end
local function ErrorSize()
    return math.floor(WarnSize()*.8+.5)
end
local function ErrorTop()
    local s=NS.EllesmereWarningSettings()
    return Number(s.errorY) and s.errorY or 110
end
local function ErrorX()
    local s=NS.EllesmereWarningSettings()
    return Number(s.errorX) and math.max(-1200,math.min(1200,s.errorX)) or 0
end
function NS.EllesmereWarningLaneTop()
    if NS.EllesmereWarningSettings().errorRaise==false then return end
    return ErrorTop()+ErrorSize()+8
end
local errorMoved=false
-- Player report A11 (2026-10-07): the line is placed again when the world loads and a second later,
-- when Blizzard and Ellesmere have finished their setup; subscribed only while the lane moves it.
local function ErrorTextAgain() NS.SyncEllesmereErrorText() end
local function ErrorTextWorld()
    NS.SyncEllesmereErrorText()
    if C_Timer and C_Timer.After then C_Timer.After(1,ErrorTextAgain) end
end
function NS.SyncEllesmereErrorText()
    local f=UIErrorsFrame
    if not f or not f.GetFont or not f.SetPoint or not f.GetNumPoints then return end
    local s=NS.EllesmereWarningSettings()
    if s.errorRaise~=false or errorMoved then NS.On('PLAYER_ENTERING_WORLD','warnings.errorText',ErrorTextWorld)
    else NS.Off('PLAYER_ENTERING_WORLD','warnings.errorText') end
    if not errorBase then
        local path,size,flags=f:GetFont()
        local width,height=f:GetWidth(),f:GetHeight()
        if not Public(path) or type(path)~='string' or not Number(size) or not Public(flags) or
            not Number(width) or not Number(height) then return end
        errorBase={font={path,size,flags or ''},width=width,height=height,points={}}
        for i=1,f:GetNumPoints() do errorBase.points[i]={f:GetPoint(i)} end
        if hooksecurefunc then
            local function Follow() if not errorPlacing and NS.EllesmereWarningSettings().errorRaise~=false then NS.SyncEllesmereErrorText() end end
            hooksecurefunc(f,'SetPoint',Follow)
            -- Player report A11 (2026-10-07): a later font reset (Blizzard's font object) undid the
            -- larger error text. UIErrorsFrame is Blizzard's: following its own font writes is allowed.
            if type(f.SetFont)=='function' then hooksecurefunc(f,'SetFont',Follow) end
            if type(f.SetFontObject)=='function' then hooksecurefunc(f,'SetFontObject',Follow) end
        end
    end
    -- Off: put the frame back once if we moved it, then leave it alone (review R6).
    if s.errorRaise==false and not errorMoved then
        if NS.LayoutEllesmereWarnings then NS.LayoutEllesmereWarnings() end
        return
    end
    errorMoved=s.errorRaise~=false
    errorPlacing=true
    f:ClearAllPoints()
    if s.errorRaise~=false then
        -- One line tall: the newest error replaces the last instead of stacking
        -- down into the warnings beneath it.
        local size=ErrorSize()
        f:SetPoint('TOP',UIParent,'TOP',ErrorX(),-ErrorTop())
        f:SetWidth(math.max(errorBase.width,900));f:SetHeight(size+8)
        local outline,own=WarnOutline()
        f:SetFont(EUI.GetFontPath and EUI.GetFontPath('extras') or errorBase.font[1],size,own and outline or errorBase.font[3])
    else
        for _,p in ipairs(errorBase.points) do f:SetPoint(unpack(p)) end
        f:SetWidth(errorBase.width);f:SetHeight(errorBase.height)
        f:SetFont(errorBase.font[1],errorBase.font[2],errorBase.font[3])
    end
    -- Still placing while the theme outline is applied: its SetFont must not re-enter (font hook).
    if errorMoved and not select(2,WarnOutline()) and NS.ApplyEllesmereCueText then NS.ApplyEllesmereCueText(f,'world',true) end
    errorPlacing=nil
    if NS.LayoutEllesmereWarnings then NS.LayoutEllesmereWarnings() end
end

-- Hide Spam Errors (errorFilter) is retired (overlap audit 2026-10-06); its saved key is dropped, never
-- migrated (G30-1, in Validate below). Hide Error Types (G-NEW-30, F4.G30) hides only the families the
-- player ticks, with Blizzard's own UIErrorsFrame:SetMessageTypeEnabled (FrameXML 70338
-- Mainline/UIErrorsFrame.lua:103-107; Tier A, nothing of Ellesmere's). Forever's camelot override empties
-- the retail blacklist (Camelot/UIErrorsFrameOverrides.lua:1-3), so "Spell is not ready yet" shows there.
-- A family is offered only with evidence that its types carry only its own errors (G30R-2): Not Ready's
-- members are the cooldown types (probe P30-1 confirms the type before the deploy). The others wait for
-- probe P30-2 (the session log of error types): Out of Range and Not Enough Power may share a type with an
-- error that needs an action, and Target Too Close and No Target have no constant in the source yet.
-- No timer or frame: the switch is set at login, on a profile change and on a tick (phase 1); an event only
-- while a released type is pending (G-NEW-30A, Listen below).
local ERROR_FAMILIES={
    {key='notReady',label='Not Ready',members={'LE_GAME_ERR_SPELL_COOLDOWN','LE_GAME_ERR_ABILITY_COOLDOWN','LE_GAME_ERR_ITEM_COOLDOWN'}},
    {key='outOfRange',label='Out of Range',members={'LE_GAME_ERR_OUT_OF_RANGE','LE_GAME_ERR_SPELL_OUT_OF_RANGE'},wait='P30-2'},
    {key='power',label='Not Enough Power',members={'LE_GAME_ERR_OUT_OF_MANA','LE_GAME_ERR_OUT_OF_RAGE','LE_GAME_ERR_OUT_OF_ENERGY','LE_GAME_ERR_OUT_OF_FOCUS'},wait='P30-2'},
    {key='tooClose',label='Target Too Close',members={},wait='P30-2'},
    {key='noTarget',label='No Target',members={},wait='P30-2'},
}
local ERROR_FAMILY,ERROR_ITEMS={}, {}
for _,fam in ipairs(ERROR_FAMILIES) do
    ERROR_FAMILY[fam.key]=fam
    if not fam.wait and #fam.members>0 then ERROR_ITEMS[#ERROR_ITEMS+1]={key=fam.key,label=fam.label} end
end
NS.EllesmereErrorFamilies=ERROR_FAMILIES

-- One owner table for the error switch (G30-2, G30R-1): Hide Errors A Warning Shows (routed) and Hide Error
-- Types (familyHid) both switch types off. G-NEW-30A (F2.E954-G30, option D with G30AR-1..14): the switch is
-- only ever written off, never back on mid-session. Ellesmere 9.5.4's Hide Error Messages keeps the same rule,
-- because Blizzard's repeat-flash code would then run tainted (EllesmereUIQoL.lua:3961-3964; probe P30-3). A
-- type is ours only when it was showing before our write (G30AR-3, as Ellesmere's SwitchOff tests,
-- :4065-4071). An ours type left with no owner stays off until the next load and is pending: its lines are
-- painted as Blizzard's TryDisplayMessage would (FrameXML 70338 Mainline/UIErrorsFrame.lua:146-158), so the
-- player sees it again at once. The blacklist is read fresh every time: the camelot override replaces the
-- table at load (G30R-8).
local routed,shared,familyHid,ours,pending={}, {}, {}, {}, {}
local function ErrorSwitch()
    local f=UIErrorsFrame
    if f and type(f.SetMessageTypeEnabled)=='function' then return f end
end
local function Claim(id)
    pending[id]=nil -- taken back: it is still off, so nothing is written (G30AR-2)
    local f=ErrorSwitch()
    if not f then return end
    local list=_G.BLACK_LISTED_MESSAGE_TYPES
    -- Hidden already (ours while pending, or by Blizzard, the player, Ellesmere or another addon): no write.
    if type(list)=='table' and list[id]==true then return end
    f:SetMessageTypeEnabled(id,false);ours[id]=true
end
local function Unclaim(id)
    if routed[id] or familyHid[id] or not ours[id] then return end
    pending[id]=true -- never switched back on mid-session (G-NEW-30A)
end
-- Ellesmere's Hide Error Messages in force (G30AR-1): EllesmereUIQoL loaded and its saved key true, as at
-- BuffRemindersY below. A plain saved-key read (TIER_C.md section 6). The key is not Ellesmere's live state:
-- its switch stays until a reload after the option goes off (G30AR-10).
local function EllesmereHidesErrors()
    local db=_G.EllesmereUIDB
    if type(db)~='table' or db.hideErrorMessages~=true then return false end
    return Read(C_AddOns and C_AddOns.IsAddOnLoaded,'EllesmereUIQoL')==true
end
-- The dead-pet error, which Ellesmere keeps up (its keep list, EllesmereUIQoL.lua:3988, and its kept texts,
-- :4034-4035): by the type's name, or by the kept text on another type (G30AR-5; watch term ERR_PET_SPELL_DEAD).
local function EllesmereKeeps(id,message)
    local text=_G.ERR_PET_SPELL_DEAD
    if type(text)=='string' and message==text then return true end
    return Read(_G.GetGameMessageInfo,id)=='ERR_PET_SPELL_DEAD'
end
-- Blizzard's throttled types (FrameXML 70338 Mainline/UIErrorsFrame.lua:52-75): a repeat of the line on screen
-- only restarts its fade, with no sound (G30AR-4). Resolved once from the client's constants.
local THROTTLED_NAMES={'SPELL_FAILED_TOTEMS','SPELL_FAILED_EQUIPPED_ITEM','SPELL_ALREADY_KNOWN_S',
    'SPELL_FAILED_SHAPESHIFT_FORM_S','SPELL_FAILED_ALREADY_AT_FULL_MANA','OUT_OF_MANA','SPELL_OUT_OF_RANGE',
    'SPELL_FAILED_S','SPELL_FAILED_REAGENTS','SPELL_FAILED_REAGENTS_GENERIC','SPELL_FAILED_NOTUNSHEATHED',
    'SPELL_UNLEARNED_S','SPELL_FAILED_EQUIPPED_SPECIFIC_ITEM','SPELL_FAILED_ALREADY_AT_FULL_POWER_S',
    'SPELL_FAILED_EQUIPPED_ITEM_CLASS_S','SPELL_FAILED_ALREADY_AT_FULL_HEALTH','SPELL_FAILED_CANT_FLY_HERE',
    'GENERIC_NO_VALID_TARGETS','ITEM_COOLDOWN','CANT_USE_ITEM','SPELL_FAILED_ANOTHER_IN_PROGRESS'}
local throttled
local function Throttled(id)
    if not throttled then
        throttled={}
        for _,name in ipairs(THROTTLED_NAMES) do
            local v=_G['LE_GAME_ERR_'..name]
            if Number(v) then throttled[v]=true end
        end
    end
    return throttled[id]==true
end
-- The painter: Blizzard's display path with documented MessageFrame methods only (SimpleMessageFrameAPI
-- AddMessage, GetFontStringByID, ResetMessageFadeByID), never the error frame's flash methods; the type as the
-- line's id, RED_FONT_COLOR, then the type's voice or sound (GetGameMessageInfo; C_Sound). No allocation.
local function Paint(f,id,message)
    if type(f.GetMessagesSuppressed)=='function' and f:GetMessagesSuppressed() then return end
    if Throttled(id) and type(f.GetFontStringByID)=='function' then
        local fs=f:GetFontStringByID(id)
        local text=type(fs)=='table' and type(fs.GetText)=='function' and fs:GetText() or nil
        if Public(text) and text==message then
            if type(f.ResetMessageFadeByID)=='function' then f:ResetMessageFadeByID(id) end
            return
        end
    end
    if type(f.AddMessage)~='function' then return end
    local c,r,g,b=_G.RED_FONT_COLOR,1,.1,.1
    if type(c)=='table' and type(c.GetRGB)=='function' then
        local cr,cg,cb=c:GetRGB()
        if Number(cr) and Number(cg) and Number(cb) then r,g,b=cr,cg,cb end
    end
    f:AddMessage(message,r,g,b,1,id)
    local _,sound,voice=Read(_G.GetGameMessageInfo,id)
    local S=C_Sound
    if type(S)~='table' then return end
    if Number(voice) and type(S.PlayVocalErrorSound)=='function' then S.PlayVocalErrorSound(voice)
    elseif Number(sound) and type(S.PlaySound)=='function' then S.PlaySound(sound) end
end

-- Errors a cue already shows (plan section 1.K: one problem shows once). The client gives
-- each error a message type; the first time a matching error arrives (matched by the
-- client's own global string) its type is learned and switched off with the same
-- native switch. A learned type that later carries a different message is shared by
-- other errors: it is never routed again, and its lines are painted (unless Hide Error Types hides it).
local function RangeCue(key)
    local r=NS.EllesmereIndicatorSettings and NS.EllesmereIndicatorSettings('range')
    return not r or r.enabled~=false and (not key or r[key]~=false)
end
local ROUTES={
    {keys={'SPELL_FAILED_TOO_CLOSE'},on=function() return RangeCue() end},
    {keys={'ERR_BADATTACKFACING','SPELL_FAILED_UNIT_NOT_INFRONT','SPELL_FAILED_NOT_INFRONT'},on=function() return RangeCue('facingWarning') end},
    {keys={'SPELL_FAILED_NO_AMMO','SPELL_FAILED_NEED_AMMO','SPELL_FAILED_NEED_AMMO_POUCH'},on=function(s) return s.ammo end},
    {keys={'PET_SPELL_DEAD','SPELL_FAILED_NO_PET'},on=function(s) return s.petStatus end},
}
local function RouteFor(message)
    for i,route in ipairs(ROUTES) do
        for _,key in ipairs(route.keys) do
            local text=_G[key]
            if type(text)=='string' and text==message then return i end
        end
    end
end
local function Release(id) routed[id]=nil;Unclaim(id) end
local OnError
-- The one UI_ERROR_MESSAGE subscription (G30AR-2): while Hide Errors A Warning Shows is on, or while a type is
-- pending. P9 deviation (G30AR-6): after a release, an early-return handler stays subscribed for the session,
-- with both rows off, until the next load; it does nothing for any other type.
local function Listen()
    if NS.EllesmereWarningSettings().errorRoute or next(pending)~=nil then NS.On('UI_ERROR_MESSAGE','warnings.route',OnError)
    else NS.Off('UI_ERROR_MESSAGE','warnings.route') end
end
-- The route: true when it changed the owner table.
local function Route(id,message)
    if routed[id] then
        if RouteFor(message)==routed[id] then return false end
        -- Shared type: never routed again; what we just swallowed is painted below (if it is pending).
        Release(id);shared[id]=true
        return true
    end
    local s=NS.EllesmereWarningSettings()
    if not s.errorRoute or shared[id] then return false end
    local route=RouteFor(message)
    if not route or not ROUTES[route].on(s) then return false end
    -- Types the player, another addon, Ellesmere or Hide Error Types already hide are left alone; a type we
    -- released is taken back (G30AR-2).
    local list=_G.BLACK_LISTED_MESSAGE_TYPES
    if type(list)=='table' and list[id]==true and not pending[id] then return false end
    routed[id]=route;Claim(id)
    return true
end
-- Route first, then the painter, in one handler (G30AR-2).
function NS.EllesmereRouteError(id,message)
    if not Number(id) or not Public(message) or type(message)~='string' then return end
    local f=ErrorSwitch()
    if not f then return end
    if Route(id,message) then Listen() end
    if not pending[id] then return end
    local list=_G.BLACK_LISTED_MESSAGE_TYPES
    if type(list)~='table' then return end
    if list[id]~=true then
        -- Switched back on by someone else: Blizzard draws its lines, and the type is no longer ours (G30AR-3).
        pending[id]=nil;ours[id]=nil;Listen()
        return
    end
    -- Ellesmere's option hides it (it skipped the type only because we had it first), except the dead pet.
    if EllesmereHidesErrors() and not EllesmereKeeps(id,message) then return end
    Paint(f,id,message)
end
OnError=function(_,id,message) NS.EllesmereRouteError(id,message) end
-- Hide Error Types: the ids the ticked families hide now (reused: no allocation after the first sync).
local wanted,errorReady={},false
local function SyncErrorHide()
    if not errorReady then return end -- never before PLAYER_LOGIN (G30R-8)
    -- Stand-down (option D): Ellesmere hides these families itself; nothing new is claimed, nothing released.
    if EllesmereHidesErrors() then return end
    for id in pairs(wanted) do wanted[id]=nil end
    local set=NS.EllesmereWarningSettings().errorHide
    if type(set)=='table' then
        for _,fam in ipairs(ERROR_FAMILIES) do
            if set[fam.key]==true and not fam.wait then
                for _,name in ipairs(fam.members) do
                    local id=_G[name]
                    if Number(id) then wanted[id]=true end
                end
            end
        end
    end
    for id in pairs(familyHid) do if not wanted[id] then familyHid[id]=nil;Unclaim(id) end end
    if not ErrorSwitch() then return end
    for id in pairs(wanted) do
        if not familyHid[id] then
            familyHid[id]=true
            if not routed[id] then Claim(id) end
        end
    end
end
local function ErrorHidden(key)
    local set=NS.EllesmereWarningSettings().errorHide
    local fam=ERROR_FAMILY[key]
    return type(set)=='table' and set[key]==true and fam~=nil and not fam.wait
end
local function SetErrorHide(key,on)
    if not ERROR_FAMILY[key] then return end
    local s=NS.EllesmereWarningSettings()
    local set=s.errorHide
    if on then
        -- The profile's own table, made on the first tick (G30R-3).
        if type(set)~='table' then set={};s.errorHide=set end
        set[key]=true
    elseif type(set)=='table' then
        set[key]=nil
        if next(set)==nil then s.errorHide=nil end
    end
    SyncErrorHide();Listen()
end
function NS.SyncEllesmereErrorRoutes()
    local s=NS.EllesmereWarningSettings()
    for id,route in pairs(routed) do
        if not s.errorRoute or not ROUTES[route].on(s) then Release(id) end
    end
    SyncErrorHide();Listen()
end

-- Validated once per profile revision (performance review 3, S2; audit C27 via NS.Settings): this
-- runs on every warning check. Defaults read through the kit's metatable; a profile switch, an
-- import or a reset validates again.
local function Validate(s)
    -- Wrong-typed values of keys with a default are dropped by the kit; numbers are bounded here.
    for k,l in pairs(LIMITS) do
        local v=rawget(s,k)
        if v~=nil then
            if not Number(v) or v<l[1] or v>l[2] then s[k]=nil else s[k]=math.floor(v) end
        end
    end
    if type(rawget(s,'overrides'))~='table' then s.overrides={} end
    -- G30-1: the retired Hide Spam Errors key goes; it is not migrated (a different meaning).
    if rawget(s,'errorFilter')~=nil then s.errorFilter=nil end
    -- Hide Error Types (G30R-3): a set of family keys; anything else drops.
    local hide=rawget(s,'errorHide')
    if hide~=nil and type(hide)~='table' then s.errorHide=nil
    elseif hide then
        for k,v in pairs(hide) do if not ERROR_FAMILY[k] or v~=true then hide[k]=nil end end
        if next(hide)==nil then s.errorHide=nil end
    end
end
function NS.EllesmereWarningSettings() return NS.Settings('warnings',DEFAULTS,Validate) end

-------------------------------------------------------------------------------
-- Per-warning lane and sound (review C3). s.overrides[key]={lane=,sound=}; each entry is
-- validated when read, so a corrupted entry acts as the default and never errors.
-------------------------------------------------------------------------------
local LANES={top=true,combat=true}
-- One toggle can own several lane keys (Feign Death shows the countdown and Resisted).
local OVERRIDE_OF={feignResist='feign'}
local function Override(key)
    local list=NS.EllesmereWarningSettings().overrides
    local o=list[OVERRIDE_OF[key] or key]
    if type(o)~='table' then return nil,nil end
    local lane,sound=o.lane,o.sound
    return LANES[lane] and lane or nil,ValidSound(sound) and sound or nil
end
NS.EllesmereWarningOverride=Override
local function Effective(key,critical)
    local lane=Override(key)
    if lane=='top' then return false elseif lane=='combat' then return true end
    return critical==true
end

-- One row per warning, built on first use.
local rows,order={}, {'tranq','aspects','ammo','petStatus','petPassive','feed','petFood','petLevel','talents'}
local container,centre
local layoutListeners={}
-- The combat-lane preview (review C5) shows the centre lane out of combat for a moment.
local previewCentre,previewToken=false,0
local singleToken,singleActive={},{} -- one lane sample per warning key (the eye on a single warning toggle)
-- In combat, warnings that need an action now sit above the character, inside
-- the eye's working field (audit); information and game errors stay at the top.
local function CentreLane()
    local s=NS.EllesmereWarningSettings()
    return s.critical~=false and (previewCentre or InCombatLockdown())
end
local function CentreSize()
    local s=NS.EllesmereWarningSettings()
    if s.textCustom==true and Number(s.combatTextSize) then return math.max(10,math.min(48,s.combatTextSize)) end
    return math.min(WarnSize(),22)
end
-- Ellesmere Aura Buff Reminders (review SQ-6): its icon row sits at screen centre + yOffset (200
-- by default). While it is loaded and on, lanes the player has not moved start clear of that
-- band. The band's half height is a probe (icon size and scale are not read).
local ABR_HALF=24
local function BuffRemindersY()
    local loaded=Read(C_AddOns and C_AddOns.IsAddOnLoaded,'EllesmereUIAuraBuffReminders')
    if loaded~=true then return nil end
    local db=EllesmereUIDB
    local profiles=type(db)=='table' and db.profiles
    -- The active profile through Ellesmere's public reader (wishlist 2026-10-06), else the saved name.
    local name=type(EUI.GetActiveProfileName)=='function' and Read(EUI.GetActiveProfileName) or (type(db)=='table' and db.activeProfile)
    local profile=type(profiles)=='table' and profiles[type(name)=='string' and name or 'Default']
    local addons=type(profile)=='table' and profile.addons
    local abr=type(addons)=='table' and addons.EllesmereUIAuraBuffReminders
    local d=type(abr)=='table' and abr.display
    if type(d)~='table' then d=nil end
    if d and d.remindersEnabled==false then return nil end
    if d and Number(d.xOffset) and math.abs(d.xOffset)>300 then return nil end
    return d and Number(d.yOffset) and d.yOffset or 200
end
NS.EllesmereBuffRemindersY=BuffRemindersY
-- The combat lane's bottom: the player's position, or the default kept under the icon band
-- (two rows of room).
local function CombatY()
    local s=NS.EllesmereWarningSettings()
    local y=Number(s.criticalY) and s.criticalY or 150
    if y==150 and (not Number(s.criticalX) or s.criticalX==0) then
        local abr=BuffRemindersY()
        if abr then y=math.min(y,abr-ABR_HALF-2*(CentreSize()+10)) end
    end
    return y
end
-- P360-03: anchors are written only when they change (true when the lane moved).
local function Anchor()
    local rel,x,y
    local lane=NS.EllesmereWarningLaneTop and NS.EllesmereWarningLaneTop()
    if lane then rel,x,y='TOP',ErrorX(),-lane
    else
        local db=EllesmereUIDB
        local pos=db and db.durWarnPos
        local size=(db and db.durWarnTextSize) or 30
        if pos and pos.point then
            rel,x,y=pos.relPoint or pos.point,pos.x or 0,(pos.y or 250)-size*0.75
        else
            local top=((db and db.durWarnYOffset) or 250)-size*0.75
            -- Ellesmere's default durability spot sits right over the buff reminders: start below them.
            local abr=not (db and db.durWarnYOffset) and BuffRemindersY()
            if abr then top=math.min(top,abr-ABR_HALF) end
            rel,x,y='CENTER',0,top
        end
    end
    if container.fhkRel==rel and container.fhkX==x and container.fhkY==y then return false end
    container.fhkRel,container.fhkX,container.fhkY=rel,x,y
    container:ClearAllPoints();container:SetPoint('TOP',UIParent,rel,x,y)
    return true
end
local function Row(key)
    if rows[key] then return rows[key] end
    if not container then
        container=CreateFrame('Frame',nil,UIParent)
        container:SetSize(500,1); container:SetFrameStrata('HIGH'); container:SetFrameLevel(50)
        container:EnableMouse(false)
    end
    local row=CreateFrame('Frame',nil,container)
    row:SetSize(500,40); row:EnableMouse(false)
    local fs=row:CreateFontString(nil,'OVERLAY'); fs:SetPoint('CENTER')
    row.text=fs
    -- One smooth pulse on arrival, then static; a smooth fade on the way out
    -- (player: "a smooth pulse then stay static and a smooth fadeout").
    -- Nothing loops: a warning that stays is a state, not news.
    local ag=fs:CreateAnimationGroup()
    local out=ag:CreateAnimation('Alpha'); out:SetFromAlpha(1); out:SetToAlpha(0.45); out:SetOrder(1); out:SetSmoothing('IN_OUT')
    local back=ag:CreateAnimation('Alpha'); back:SetFromAlpha(0.45); back:SetToAlpha(1); back:SetOrder(2); back:SetSmoothing('IN_OUT')
    row.pulse,row.pulseOut,row.pulseBack=ag,out,back
    -- House show fade: 0.25 s, easing out.
    local fade=row:CreateAnimationGroup(); local a=fade:CreateAnimation('Alpha')
    a:SetFromAlpha(0); a:SetToAlpha(1); a:SetDuration(0.25); a:SetSmoothing('OUT'); row.fade=fade
    local gone=row:CreateAnimationGroup(); local z=gone:CreateAnimation('Alpha')
    z:SetFromAlpha(1); z:SetToAlpha(0); z:SetDuration(0.3); z:SetSmoothing('IN_OUT'); row.fadeOut=gone
    gone:SetScript('OnFinished',function()
        if row.leaving then row.leaving=nil; row:Hide(); NS.LayoutEllesmereWarnings() end
    end)
    row:SetScript('OnHide',function() ag:Stop() end)
    row:Hide(); rows[key]=row
    return row
end
-- P360-03: a row, the lane and the combat lane are re-anchored only when their place changed (a row
-- shown, hidden, resized or moving lane, or a lane moved); unchanged layouts write no point.
local function Layout()
    if not container then return end
    local moved=Anchor()
    if not centre then
        centre=CreateFrame('Frame',nil,UIParent)
        centre:SetSize(500,1);centre:SetFrameStrata('HIGH');centre:SetFrameLevel(50);centre:EnableMouse(false)
    end
    local s=NS.EllesmereWarningSettings()
    local cx=Number(s.criticalX) and math.max(-1200,math.min(1200,s.criticalX)) or 0
    local by=CombatY()
    if centre.fhkX~=cx or centre.fhkY~=by then
        centre.fhkX,centre.fhkY=cx,by;moved=true
        centre:ClearAllPoints();centre:SetPoint('BOTTOM',UIParent,'CENTER',cx,by)
    end
    local inCentre=CentreLane()
    local y,cy,primary=0,0,nil
    for _,key in ipairs(order) do
        local row=rows[key]
        if row and row:IsShown() then
            -- The centre lane grows upward from its anchor, away from the character.
            local mid=inCentre and row.critical and true or false
            local at=mid and cy or y
            if row.fhkMid~=mid or row.fhkAt~=at then
                row.fhkMid,row.fhkAt=mid,at;moved=true
                row:ClearAllPoints()
                if mid then row:SetPoint('BOTTOM',centre,'BOTTOM',0,cy) else row:SetPoint('TOP',container,'TOP',0,y) end
            end
            if mid then cy=cy+row:GetHeight() else y=y-row:GetHeight() end
            if not row.leaving then
                row.primary=primary==nil
                primary=primary or row
            end
            if Calm() then row.pulse:Stop() end
        elseif row and row.fhkMid~=nil then row.fhkMid,row.fhkAt=nil,nil;moved=true end
    end
    -- Out of combat, frames placed over a lane row follow it (HunterCues' Tracking click, C45); a move
    -- made in combat is followed after it.
    if moved then container.fhkOwed=true end
    if container.fhkOwed and next(layoutListeners) and not InCombatLockdown() then
        container.fhkOwed=nil
        for _,fn in pairs(layoutListeners) do fn() end
    end
end
NS.LayoutEllesmereWarnings=Layout
-- A function run after each lane layout out of combat (nil removes it). Never in combat: a secure
-- frame placed over a row is moved only while that is allowed, and is never anchored to the row.
function NS.OnEllesmereWarningLayout(key,fn)
    if key~=nil then layoutListeners[key]=type(fn)=='function' and fn or nil end
end
-- Per-cue sounds (plan 10.3 P3): one choice for act-now warnings, one for the rest, played
-- only when a warning arrives, at most every 3 s per warning. None by default.
local soundAt={}
-- A sound by choice key (range brackets use the same list), at most every 3 s per caller key.
-- Ellesmere's own alert sounds ('eui:<key>') play their file.
function NS.PlayEllesmereCueSound(choice,key)
    local id,path=SOUNDS[choice],EuiPath(choice)
    if not id and not path then return end
    local play
    if id then play=_G.PlaySound else play=_G.PlaySoundFile end
    if type(play)~='function' then return end
    local now=GetTime and GetTime() or 0
    key=key or choice
    if soundAt[key] and now-soundAt[key]<3 then return end
    soundAt[key]=now
    pcall(play,id or path,'Master')
end
-- One sound per lane key when it first appears (review S1): the player's per-warning choice,
-- else the module's own sound (a valid choice; 'none' silences), else the lane default.
local function Sound(key,critical,moduleSound)
    local s=NS.EllesmereWarningSettings()
    local _,own=Override(key)
    if not own and moduleSound~=nil and ValidSound(moduleSound) then own=moduleSound end
    NS.PlayEllesmereCueSound(own or (critical and s.dangerSound or s.warnSound),key)
end
NS.EllesmereWarningSound=Sound
-- Warning text through Ellesmere's module font (review C14): a "" flag (Drop Shadow / None)
-- gets Ellesmere's drop shadow. An outline chosen in Warning Text Style keeps no shadow.
local function PaintFont(fs,font,size,outline,own)
    if not own and type(EUI.ApplyModuleFont)=='function' and pcall(EUI.ApplyModuleFont,fs,font,size,'extras',outline) then return end
    if own and type(EUI.PrimeFontShadow)=='function' then pcall(EUI.PrimeFontShadow,fs,false) end
    fs:SetFont(font,size,outline)
end
local function Show(key,text,colour,slow,critical,sound)
    local row=Row(key)
    row.asked=critical==true
    critical=Effective(key,critical)
    row.critical=critical
    local db=EllesmereUIDB
    local size=(row.critical and CentreLane()) and CentreSize() or WarnSize()
    local font=EUI.GetFontPath and EUI.GetFontPath('extras') or EUI.EXPRESSWAY or 'Fonts\\FRIZQT__.TTF'
    local outline,ownOutline=WarnOutline()
    local calm=Calm()
    local last=row.warningPaint
    row.warningColor=colour
    if row:IsShown() and not row.leaving and last and last.text==text and last.r==colour[1] and last.g==colour[2] and
        last.b==colour[3] and last.slow==slow and last.critical==row.critical and last.size==size and last.font==font and last.outline==outline and last.calm==calm then return end
    row.warningPaint={text=text,r=colour[1],g=colour[2],b=colour[3],slow=slow,critical=row.critical,size=size,font=font,outline=outline,calm=calm}
    PaintFont(row.text,font,size,outline,ownOutline)
    -- An outline chosen here is kept; otherwise the theme's world-cue outline applies.
    if not ownOutline and NS.ApplyEllesmereCueText then NS.ApplyEllesmereCueText(row.text,'world',true) end
    row:SetHeight(size+10)
    row.text:SetText(text); row.text:SetTextColor(colour[1],colour[2],colour[3],1)
    local d=slow and 0.5 or 0.35
    row.pulseOut:SetDuration(d); row.pulseBack:SetDuration(d)
    -- A warning that returns while fading out simply stays.
    local arriving=not row:IsShown()
    if row.leaving then row.leaving=nil; row.fadeOut:Stop() end
    row:Show(); Layout()
    if arriving then row.fade:Play(); if not Calm() then row.pulse:Play() end; Sound(key,critical,sound) end
end
local function Hide(key)
    local row=rows[key]
    if not row or not row:IsShown() or row.leaving then return end
    if Calm() then row:Hide(); Layout(); return end
    row.leaving=true; row.pulse:Stop(); row.fadeOut:Play(); Layout()
end
-- The same lane for other companion cues (HunterCues.lua): one look, one stack. Danger
-- keys go to the front; the rest sit before the talent reminder.
local FRONT={feignResist=true,feign=true}
-- sound (optional): a module's own choice ('raid', 'alarm', 'ready', 'tick', 'eui:<key>' or
-- 'none'); nil keeps the lane default. Modules no longer play a sound beside Show.
function NS.ShowEllesmereWarning(key,text,colour,slow,critical,sound)
    local listed=false
    for _,k in ipairs(order) do if k==key then listed=true;break end end
    if not listed then
        if FRONT[key] then table.insert(order,1,key) else table.insert(order,math.max(1,#order),key) end
    end
    Show(key,text,colour,slow,critical,sound)
end
NS.HideEllesmereWarning=Hide
-- A cue's lane row, read only (HunterCues places the Tracking Cue's click button over its rect,
-- never anchored to it: the row moves in combat, C45).
function NS.EllesmereWarningRow(key) return rows[key] end

-- Cog rows for a warning toggle: its lane and its sound (review C3). Other modules call this
-- on their own toggles with their lane key.
local LANE_VALUES={auto='Automatic',top='Top Lane',combat='Above Character In Combat'}
local LANE_ORDER={'auto','top','combat'}
local BASE_SOUND_VALUES={none='None',raid='Raid Warning',alarm='Alarm',ready='Ready Check',tick='Soft Tick'}
local BASE_SOUND_ORDER={'none','raid','alarm','ready','tick'}
local function SoundChoices()
    local values,list={default='Lane Default'},{'default'}
    for _,k in ipairs(BASE_SOUND_ORDER) do values[k]=BASE_SOUND_VALUES[k];list[#list+1]=k end
    if EuiSounds() then
        for _,k in ipairs(euiSoundOrder) do
            if k~='none' and type(euiSoundPaths[k])=='string' and type(euiSoundNames[k])=='string' then
                values['eui:'..k]=euiSoundNames[k];list[#list+1]='eui:'..k
            end
        end
    end
    return values,list
end
-- The same sound list without "Lane Default", for a module that always passes its own sound (G-NEW-11
-- s5: its stored value is never nil); and the check a saved choice must pass ('none' is valid).
function NS.EllesmereCueSoundChoices()
    local values,list=SoundChoices()
    values.default=nil;table.remove(list,1)
    return values,list
end
NS.ValidEllesmereCueSound=ValidSound
function NS.SetEllesmereWarningOverride(key,field,value)
    if type(key)~='string' or (field~='lane' and field~='sound') then return false end
    if field=='lane' and value~='auto' and not LANES[value] then return false end
    if field=='sound' and value~='default' and not ValidSound(value) then return false end
    local list=NS.EllesmereWarningSettings().overrides
    local o=type(list[key])=='table' and list[key] or {}
    if value=='auto' or value=='default' then o[field]=nil else o[field]=value end
    if next(o) then list[key]=o else list[key]=nil end
    -- A warning on screen changes lane at once.
    for k,row in pairs(rows) do
        if (OVERRIDE_OF[k] or k)==key and row:IsShown() and row.asked~=nil then
            row.critical=Effective(k,row.asked);row.warningPaint=nil
        end
    end
    Layout()
    return true
end
function NS.AttachEllesmereWarningOverrides(cfg,key,isOn)
    if type(cfg)~='table' or type(key)~='string' then return cfg end
    local values,list=SoundChoices()
    local add={
        {type='dropdown',label='Lane',values=LANE_VALUES,order=LANE_ORDER,
            tooltip='Automatic: act-now warnings move above your character in combat. Top Lane always stays at the top. Above Character In Combat always moves there in combat.',
            get=function() return (Override(key)) or 'auto' end,set=function(v) NS.SetEllesmereWarningOverride(key,'lane',v) end},
        {type='dropdown',label='Sound',values=values,order=list,tooltip='Lane Default uses the Act-Now or Other Warning Sound below.',
            get=function() return select(2,Override(key)) or 'default' end,
            set=function(v)
                if NS.SetEllesmereWarningOverride(key,'sound',v) and v~='default' then
                    soundAt['preview:'..key]=nil;NS.PlayEllesmereCueSound(v,'preview:'..key)
                end
            end}}
    if type(cfg.cog)=='table' and type(cfg.cog.rows)=='table' then
        for _,r in ipairs(add) do cfg.cog.rows[#cfg.cog.rows+1]=r end
    else
        cfg.cog={title=cfg.text,rows=add,disabledTooltip=cfg.text,
            disabled=type(isOn)=='function' and function() return not isOn() end or nil}
    end
    return cfg
end
function NS.RepaintEllesmereWarnings()
    for _,row in pairs(rows) do
        local c=row.warningColor
        if c and row:IsShown() then
            row.text:SetTextColor(c[1],c[2],c[3],1)
            row.warningPaint=nil
        end
    end
end

-------------------------------------------------------------------------------
-- Ammo
-------------------------------------------------------------------------------
local function UsesAmmo()
    -- Build 70170 added UnitUsesAmmo; prefer the client's answer, else infer from the weapon type.
    local uses=Read(_G.UnitUsesAmmo,'player')
    if type(uses)=='boolean' then return uses end
    local id=Read(GetInventoryItemID,'player',RANGED_SLOT)
    if not id then return false end
    local instant=C_Item and C_Item.GetItemInfoInstant
    if type(instant)~='function' then return false end
    local ok,_,_,_,_,_,classID,subclassID=pcall(instant,id)
    if not ok or not Public(classID) or not Public(subclassID) then return false end
    return classID==2 and AMMO_WEAPONS[subclassID]==true
end
-- Ammo that fits the ranged weapon: bows and crossbows take arrows (2), guns take bullets (3).
local AMMO_FOR,AMMO_NAME={[2]=2,[18]=2,[3]=3},{[2]='Arrows',[3]='Bullets'}
local function Instant(id)
    local instant=C_Item and C_Item.GetItemInfoInstant
    if not id or type(instant)~='function' then return end
    local ok,_,_,_,_,_,classID,subclassID=pcall(instant,id)
    if ok and Public(classID) and Public(subclassID) then return classID,subclassID end
end
local function WantedAmmo()
    local classID,subclassID=Instant(Read(GetInventoryItemID,'player',RANGED_SLOT))
    return classID==2 and AMMO_FOR[subclassID] or nil
end
-- Only scanned when the slot is empty or wrong, so it costs nothing while you shoot.
local function FitsInBags(want)
    local C=C_Container
    if not (C and C.GetContainerNumSlots and C.GetContainerItemID) then return false end
    for bag=0,(_G.NUM_BAG_SLOTS or 4) do
        local slots=Read(C.GetContainerNumSlots,bag)
        for slot=1,Number(slots) and slots or 0 do
            local classID,subclassID=Instant(Read(C.GetContainerItemID,bag,slot))
            if classID==6 and subclassID==want then return true end
        end
    end
    return false
end
NS.EllesmereAmmoName=function(want) return AMMO_NAME[want] or 'Ammo' end
function NS.EllesmereAmmoState()
    if not UsesAmmo() then return nil end
    local ok,id=pcall(GetInventoryItemID,'player',AMMO_SLOT)
    if not ok or not Public(id) then return nil end
    -- Wrong type (arrows with a gun) or an empty slot with fitting ammo in the bags: say which.
    local want=WantedAmmo()
    if want then
        local classID,subclassID=Instant(id)
        if id and classID==6 and subclassID~=want then return 'wrong',0,want,FitsInBags(want) end
        if not id and FitsInBags(want) then return 'empty',0,want,true end
    end
    local count=0
    if id then count=Read(GetInventoryItemCount,'player',AMMO_SLOT) end
    if not Number(count) then return nil end
    local s=NS.EllesmereWarningSettings()
    if count<=(Number(s.ammoCritical) and s.ammoCritical or 50) then return 'critical',count end
    if count<(Number(s.ammoLow) and s.ammoLow or 200) then return 'low',count end
    return 'ok',count
end
-- Every round of the fitting type in the bags (review S12; the equipped stack is in the bags
-- too). Cached until the bags or the equipment change; false when unreadable.
local totalCache={}
local function TotalAmmo(want)
    local hit=totalCache[want]
    if hit~=nil then return hit end
    local C=C_Container
    local total=false
    if C and C.GetContainerNumSlots and C.GetContainerItemInfo then
        total=0
        for bag=0,(_G.NUM_BAG_SLOTS or 4) do
            local slots=Read(C.GetContainerNumSlots,bag)
            if not Number(slots) then total=false;break end
            for slot=1,slots do
                local info=Read(C.GetContainerItemInfo,bag,slot)
                if type(info)=='table' and Number(info.itemID) then
                    local classID,subclassID=Instant(info.itemID)
                    if classID==6 and subclassID==want and Number(info.stackCount) then total=total+info.stackCount end
                end
            end
            if total==false then break end
        end
    end
    totalCache[want]=total
    return total
end
local function ItemName(id)
    local name=Number(id) and Read(C_Item and C_Item.GetItemInfo,id)
    return type(name)=='string' and name or nil
end
-- H-NEW-7 (F5.H7, scopes/H-NEW-7-low-pet-food-settle.md): a warning with nothing new to say settles. A new
-- state of a key shows for SETTLE seconds, then hides. It comes back while a merchant window is open, for
-- SETTLE seconds on entering a rest area, and when its state changes; Unsettle (the state is left) clears it.
-- Session state, never saved: login and reload re-arm it, a zone change does not (H7R-3). A notice cut short
-- by combat counts as shown (H7R-4). One C_Timer per notice with a token (the Pet Level pattern), no ticker.
local SETTLE=8
local settled,atMerchant={},false
local function SettleTimer(key,e)
    e.token=(e.token or 0)+1
    local token=e.token
    e.untilT=(GetTime and GetTime() or 0)+SETTLE
    if C_Timer and C_Timer.After then C_Timer.After(SETTLE,function() if settled[key]==e and e.token==token then NS.EllesmereWarnings.FlushSoon() end end) end
end
local function Settle(key,state)
    local e=settled[key]
    if not e or e.state~=state then e={state=state};settled[key]=e;SettleTimer(key,e) end
    return atMerchant or (GetTime and GetTime() or 0)<e.untilT
end
local function Unsettle(key) settled[key]=nil end
-- Ammo types a warrior or rogue carried this session (review S11).
local carriedAmmo={}
local function CheckAmmo()
    local s=NS.EllesmereWarningSettings()
    local class=PlayerClass()
    local hunter=class=='HUNTER' or type(class)~='string'
    local on=hunter and s.ammo or not hunter and s.ammoOthers==true and AMMO_CLASSES[class]==true
    local state,count,want,inBags=nil,0
    if on then state,count,want,inBags=NS.EllesmereAmmoState() end
    if state and not want then want=WantedAmmo() end
    local combat=InCombatLockdown()
    local crit=Number(s.ammoCritical) and s.ammoCritical or 50
    local low=Number(s.ammoLow) and s.ammoLow or 200
    local text,colour,critical,inCombat
    local lowOnly=false
    local name=NS.EllesmereAmmoName(want)
    if state=='wrong' then
        text,colour,critical,inCombat=inBags and ('Wrong Ammo - Equip ' .. name) or ('Wrong Ammo - No ' .. name .. ' in Bags'),RED,true,true
    elseif state=='empty' then
        text,colour,critical,inCombat='Ammo Slot Empty - Equip ' .. name,RED,true,true
    elseif state=='critical' or state=='low' then
        -- The total of fitting ammo decides how bad it is; the equipped stack only says what to equip.
        local total=want and TotalAmmo(want)
        if not Number(total) or total<count then total=count end
        if total<=crit then
            text,colour,critical,inCombat=count==0 and total==0 and 'Out of Ammo' or ('Ammo Critical (' .. total .. ')'),RED,true,true
        elseif total<low then
            text,colour=('Low Ammo (' .. total .. ')'),AMBER
            lowOnly=true
        elseif total>count then
            local equipped=ItemName(Read(GetInventoryItemID,'player',AMMO_SLOT))
            text,colour,inCombat=('Low ' .. (equipped or 'Ammo') .. ' (' .. count .. '): ' .. (total-count) .. ' More In Bags'),AMBER,count<=crit
        end
    end
    if want and Number(count) and count>0 then carriedAmmo[want]=true end
    if not hunter then
        -- Warriors and rogues: out of combat only, never the critical lane, and only for ammo they carried.
        if not (want and carriedAmmo[want]) then text=nil end
        colour,critical,inCombat=AMBER,false,false
    end
    -- F4.CUT-1 (cut list H11, F8.TOF-4): ToppedOff Forever reminds about ammo out of combat, so the out-of-combat lines
    -- (Low Ammo and the More In Bags line) stand down while it is loaded; the red lines, in combat and out, stay.
    if text and not inCombat and (NS.EllesmereToppedOffLoaded and NS.EllesmereToppedOffLoaded()) then text=nil;lowOnly=false end
    -- H-NEW-7 D3 (H7R-2): only the amber Low Ammo line settles, keyed on its state (critical < total < low),
    -- never on its colour (warriors and rogues paint every line amber). Another known state clears it.
    if lowOnly and text then
        if not combat and not AwayFor('bought') and not Settle('ammo','low') then Hide('ammo');return end
    elseif state~=nil or not on then Unsettle('ammo') end
    if not text or (combat and not inCombat) or AwayFor(critical and 'act' or 'bought') then Hide('ammo');return end
    Show('ammo',text,colour,nil,critical)
end

-------------------------------------------------------------------------------
-- Unspent talent points (whichever talent API this client provides)
-------------------------------------------------------------------------------
function NS.EllesmereUnspentTalentPoints()
    local best=0
    local function Take(fn,...)
        if type(fn)~='function' then return end
        local ok,a,b,c=pcall(fn,...)
        if not ok or not Public(a) or not Public(b) or not Public(c) then return end
        local n=Number(a) and a or ((Number(b) and b or 0)+(Number(c) and c or 0))
        if a==false then n=0 end
        -- Forever answers with C_ClassTalents.HasUnspentTalentPoints(): a boolean (API audit).
        if a==true then n=math.max(1,(Number(b) and b or 0)+(Number(c) and c or 0)) end
        if n>best then best=n end
    end
    Take(C_ClassTalents and C_ClassTalents.HasUnspentTalentPoints)
    return best
end
local function CheckTalents()
    local n=NS.EllesmereWarningSettings().talents and not InCombatLockdown() and NS.EllesmereUnspentTalentPoints() or 0
    if n>0 then
        local c=EUI.GetAccentColor and {EUI.GetAccentColor()} or AMBER
        local text=n==1 and 'Unspent Talent Point' or ('Unspent Talent Points (' .. n .. ')')
        -- With a talent plan, say what is next (Talent Planner).
        local nextTalent=NS.EllesmereNextPlannedTalent and NS.EllesmereNextPlannedTalent()
        if type(nextTalent)=='string' then text=text..': '..nextTalent end
        Show('talents',text,c,true)
    else Hide('talents') end
end

-------------------------------------------------------------------------------
-- Pets (hunter and warlock): never infer a warning from restricted or missing reads. The hunter-only
-- warnings (aspects, pet food, feed pet, pet level, Frenzy) are in HunterWarnings.lua (F1.4). Mend Pet
-- (MendName, MendRange, MendKnown) is read here for the hunter's Pet Health Cue (W.kit).
-------------------------------------------------------------------------------
local function PetAlive()
    return Read(UnitExists,'pet')==true and Read(UnitIsDeadOrGhost,'pet')==false
end
-- F3.PERF W5: a spell's name does not change in a session, so one found is kept (the mock-world profile charged
-- 138 KB a minute here: every warnings re-check asked twice, through MendKnown, and without a name from
-- C_Spell.GetSpellName the fallback C_Spell.GetSpellInfo builds a table per call). A name not found is not kept.
local spellNames={}
local function SpellNameOf(id)
    local kept=spellNames[id]
    if kept then return kept end
    local name=Read(C_Spell and C_Spell.GetSpellName,id)
    if type(name)~='string' then
        local info=Read(C_Spell and C_Spell.GetSpellInfo,id)
        name=type(info)=='table' and Public(info.name) and type(info.name)=='string' and info.name or nil
    end
    if name then spellNames[id]=name end
    return name
end
local function MendRange()
    local name=SpellNameOf(136)
    return Read(C_Spell and C_Spell.IsSpellInRange,name or 136,'pet')
end
-- Any rank (F8, CLASS_NEEDS_PRIEST_MAGE_WARLOCK CN-05): the spellbook may report only the trained
-- rank, so a rank-1 ID that is not known falls back to the highest learned rank by name
-- (C_Spell.GetSpellInfo(name), as ClassCues' Known does). The rank found is kept, so the 0.25 s
-- pet poll reads no spell info while that rank stays known.
local rankOf={}
local function KnownAnyRank(id)
    local known=C_SpellBook and C_SpellBook.IsSpellKnown
    if Read(known,id)==true then return true end
    local other=rankOf[id]
    if other and Read(known,other)==true then return true end
    local name=SpellNameOf(id)
    local info=name and Read(C_Spell and C_Spell.GetSpellInfo,name)
    other=type(info)=='table' and info.spellID
    if not (Number(other) and other~=id and Read(known,other)==true) then return false end
    rankOf[id]=other
    return true
end
local function MendKnown()
    local fn=C_SpellBook and C_SpellBook.IsSpellKnown
    return not fn or KnownAnyRank(136)
end
-- Travel, death and vehicles: nothing a pet warning can ask for.
local function Away() return AwayFor('act') end
-- Lone Wolf (Forever talent 415370), a warlock's Demonic Sacrifice, or the player's own
-- "I Play Without A Pet" choice.
local LONE_WOLF=415370
-- Demonic Sacrifice leaves one of these buffs (matched by aura name). Aura reads can turn
-- secret in combat: the last readable answer is kept, and no answer at all stays quiet.
-- By spell ID (review R2-5): the names are English-only and Fel Stamina is also a Demonology
-- talent. 18789 Burning Shadow, 18790 Fel Stamina, 18791 Touch of Fire, 18792 Fel Energy (client
-- tables 1.60.1.70291; F8 CN-10). Each lasts 2 hours on Forever.
local SACRIFICE={18789,18790,18791,18792}
-- Demonic Pact (425464, Demonology tier 7; F8, CLASS_NEEDS_PRIEST_MAGE_WARLOCK CN-04 / WLK-NEW-1):
-- 'Your Demonic Sacrifice effect is no longer cancelled by summoning a different Demon pet', so
-- with it the 2-hour buff says nothing about wanting a demon: the warnings and the summon glow stay.
local DEMONIC_PACT=425464
local sacrificed=nil
function NS.EllesmereDemonSacrificed()
    local get=C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID
    if type(get)~='function' then return sacrificed end
    local readable=true
    for i=1,#SACRIFICE do
        local ok,aura=pcall(get,SACRIFICE[i])
        if not ok or not Public(aura) then readable=false
        elseif type(aura)=='table' then sacrificed=true;return true
        elseif AuraHidden(SACRIFICE[i]) then readable=false end -- R3-5: nothing is unknown here
    end
    if readable then sacrificed=false end
    return sacrificed
end
local function NoPetByChoice(s,warlock)
    if s.noPet==true then return true end
    if warlock then
        if Read(C_SpellBook and C_SpellBook.IsSpellKnown,DEMONIC_PACT)==true then return false end
        return NS.EllesmereDemonSacrificed()~=false
    end
    if NS.HunterTalents and Read(NS.HunterTalents.Has,'loneWolf')==true then return true end
    return Read(C_SpellBook and C_SpellBook.IsSpellKnown,LONE_WOLF)==true
end
NS.EllesmereNoPetByChoice=function() return NoPetByChoice(NS.EllesmereWarningSettings(),PlayerClass()=='WARLOCK') end
local SUMMONS={688,697,712,713,691} -- Imp, Voidwalker, Succubus, Incubus, Felhunter
local function SummonKnown(warlock)
    local known=C_SpellBook and C_SpellBook.IsSpellKnown
    if not warlock then return Read(known,883)==true end
    for i=1,#SUMMONS do if Read(known,SUMMONS[i])==true then return true end end
    return false
end
-- Out of combat a missing pet waits a moment: zoning, landing and resurrection bring it back.
local MISSING_GRACE=3
local missingSince,missingToken=nil,0
local CheckPetStatus
CheckPetStatus=function()
    local s=NS.EllesmereWarningSettings()
    local combat=Read(InCombatLockdown)
    local class=PlayerClass()
    local warlock=class=='WARLOCK'
    if not s.petStatus or not (warlock or class=='HUNTER') or type(combat)~='boolean' or (not combat and s.petStatusOOC~=true) or Away() then
        missingSince=nil;Hide('petStatus');return
    end
    if not SummonKnown(warlock) or NoPetByChoice(s,warlock) then missingSince=nil;Hide('petStatus');return end
    -- F4.CUT-1 (cut list K11, F8.TOF-4): a warlock's out-of-combat missing or dead demon is ToppedOff Forever's reminder while
    -- it is loaded; the combat line stays.
    if warlock and not combat and (NS.EllesmereToppedOffLoaded and NS.EllesmereToppedOffLoaded()) then missingSince=nil;Hide('petStatus');return end
    local exists=Read(UnitExists,'pet')
    -- A warlock's demon is summoned again, never revived.
    local missing=warlock and 'Summon Demon' or 'Call / Revive Pet'
    if exists==true and Read(UnitIsDeadOrGhost,'pet')==true then
        missingSince=nil
        local text=warlock and 'Summon Demon' or 'Revive Pet'
        if combat then Show('petStatus',text,RED,true,true) else Show('petStatus',text,AMBER,true) end
    elseif exists==false then
        -- An absent unit cannot distinguish a dismissed pet from a dead one.
        if combat then missingSince=nil;Show('petStatus',missing,AMBER,true,true);return end
        local now=GetTime and GetTime() or 0
        if not missingSince then
            missingSince=now;missingToken=missingToken+1
            local token=missingToken
            if C_Timer and C_Timer.After then C_Timer.After(MISSING_GRACE,function() if token==missingToken then CheckPetStatus() end end) end
        end
        if now-missingSince>=MISSING_GRACE then Show('petStatus',missing,AMBER,true) else Hide('petStatus') end
    else missingSince=nil;Hide('petStatus') end
end

-- Pet On Passive (review H3): the pet bar's active stance token, hunters and warlocks.
-- true = Passive, false = another stance, nil = unknown (no pet bar or an unreadable answer).
local function PetClass()
    local class=select(2,Read(UnitClass,'player'))
    return class=='HUNTER' or class=='WARLOCK'
end
function NS.EllesmerePetPassive()
    local info=_G.GetPetActionInfo
    if type(info)~='function' then return nil end
    for i=1,(_G.NUM_PET_ACTION_SLOTS or 10) do
        local ok,name,_,isToken,isActive=pcall(info,i)
        if not ok or not Public(name) or not Public(isToken) or not Public(isActive) then return nil end
        if isToken==true and isActive==true and type(name)=='string' and name:find('^PET_MODE_') then
            return name=='PET_MODE_PASSIVE'
        end
    end
    return nil
end
local function CheckPetPassive()
    local s=NS.EllesmereWarningSettings()
    local combat=Read(InCombatLockdown)
    if s.petPassive~=true or not PetClass() or type(combat)~='boolean' or (not combat and s.petPassiveOOC~=true) or
        not PetAlive() or Away() then Hide('petPassive');return end
    if NS.EllesmerePetPassive()==true then
        if combat then Show('petPassive','Pet On Passive',RED,nil,true) else Show('petPassive','Pet On Passive',AMBER,true) end
    else Hide('petPassive') end
end


-------------------------------------------------------------------------------
-- Events (registered only while a warning is on)
-------------------------------------------------------------------------------
-- Range changes have no dedicated event for an arbitrary pet spell target. The kit's shared
-- 0.25 s timer runs this poll only while the Pet Health Cue has a living pet to check. The job keeps
-- its old key (the dev kit and the tests name it), although the Mend Range Warning is retired (H-57 A).
local lastPetRange
local PET_JOB='warnings.petRange'
-- Class warnings (F1.4, AGENTS.md P8): a class file adds the warnings of its own class here, so
-- this lane engine holds only the warnings several classes share. A feature f (W.RegisterFeature):
--   checks       {key=fn}: lane checks by key (CHECK_ORDER below gives their order)
--   Events(s, Add)   while on: Add(list) for each event list it needs (UNITS gives their units);
--                    returns true when it also needs the away events (death, travel, vehicles)
--   Sync(s)      after the main subscriptions (its own hub keys)
--   OnEvent(event, unit, arg)   before the queue; return 'skip' to stop there, 'queue' to re-check all
--   Preview(s)   its lines in the warning preview
--   targetAura   {key=true}: what a target UNIT_AURA re-checks
--   PetPoll()    true while it needs the shared 0.25 s pet range job (the hunter's Pet Health Cue, H-57)
local W={features={},checks={},targetAura={}}
NS.EllesmereWarnings=W
function W.RegisterFeature(f)
    W.features[#W.features+1]=f
    for k,fn in pairs(f.checks or {}) do W.checks[k]=fn end
    for k in pairs(f.targetAura or {}) do W.targetAura[k]=true end
    return f
end
-- The range job runs while a feature (PetPoll: the hunter's Pet Health Cue) needs it.
local function PollWanted()
    for _,f in ipairs(W.features) do if f.PetPoll and f.PetPoll() then return true end end
    return false
end
local function PetPoll()
    local cue=W.checks.petCue
    if not PollWanted() or not Hunter() or not PetAlive() or not MendKnown() then NS.Driver(PET_JOB,nil);return end
    local inRange=MendRange()
    if inRange~=lastPetRange then lastPetRange=inRange;if cue then cue() end end
end
local pendingCheck=false
-- Combat start or end re-lays every row (review R2-2): a critical row must change lane even
-- when its text and size are unchanged, and rows owned by other modules move too.
local laneDirty=false
-- Dirty bits (performance review 3, S4): the hot events (pet health and range ticks, the
-- target's auras) re-check only their own warnings; anything else, and every direct call
-- (sync, preview end, talents), re-checks them all.
local CHECKS=W.checks
CHECKS.ammo,CHECKS.talents,CHECKS.petStatus,CHECKS.petPassive=CheckAmmo,CheckTalents,CheckPetStatus,CheckPetPassive
-- The order every check runs in, the class files' keys included (a key without a check is skipped).
local CHECK_ORDER={'petFood','ammo','talents','aspects','petStatus','petPassive','petCue','petLevel','frenzy'}
local PET_TICK={petStatus=true,petCue=true}
-- P360-03: a player or pet aura or flag change re-checks only the warnings that read one. Auras: the aspect,
-- Mend Pet on the pet (the pet health cue), Demonic Sacrifice (pet status); flags: the
-- pet's life. Death, travel, mounts and vehicles have their own away events.
local AURA_READS={aspects=true,petFood=true,petStatus=true,petPassive=true,petCue=true}
local FLAG_READS={petFood=true,petStatus=true,petPassive=true,petCue=true,petLevel=true}
local ONLY={UNIT_HEALTH=PET_TICK,UNIT_MAXHEALTH=PET_TICK,UNIT_IN_RANGE_UPDATE=PET_TICK,UNIT_DISTANCE_CHECK_UPDATE=PET_TICK,
    UNIT_AURA=AURA_READS,UNIT_FLAGS=FLAG_READS}
local dirty,dirtyAll={},false
local function Flush(partial)
    pendingCheck=false
    if laneDirty then
        laneDirty=false
        for _,row in pairs(rows) do row.warningPaint=nil end
    end
    local only=partial==true and not dirtyAll and next(dirty)~=nil
    for _,k in ipairs(CHECK_ORDER) do if (not only or dirty[k]) and CHECKS[k] then CHECKS[k]() end end
    for k in pairs(dirty) do dirty[k]=nil end
    dirtyAll=false
    if PollWanted() and Hunter() and PetAlive() and MendKnown() then NS.Driver(PET_JOB,PetPoll,.25)
    else NS.Driver(PET_JOB,nil);lastPetRange=nil end
    -- A partial re-check lays out only through the Show and Hide that changed a row (P360-03).
    if not only then Layout() end
end
-- Bag, equipment and zoning change the ammo total (review R2-1); nothing else clears it.
local BAG_EVENTS={BAG_UPDATE_DELAYED=true,PLAYER_EQUIPMENT_CHANGED=true,UNIT_INVENTORY_CHANGED=true,PLAYER_ENTERING_WORLD=true}
-- Death, travel and vehicles (review R2-8): re-check now and once more 0.5 s later, since the
-- mounted and taxi reads can lag the event.
local AWAY_EVENTS={PLAYER_DEAD=true,PLAYER_ALIVE=true,PLAYER_UNGHOST=true,PLAYER_CONTROL_LOST=true,PLAYER_CONTROL_GAINED=true,
    PLAYER_MOUNT_DISPLAY_CHANGED=true,UNIT_ENTERED_VEHICLE=true,UNIT_EXITED_VEHICLE=true}
local awayQueued=false
local function FlushQueued() Flush(true) end
local function Queue(event,unit)
    local only=event and (event=='UNIT_AURA' and unit=='target' and W.targetAura or ONLY[event])
    if only then for k in pairs(only) do dirty[k]=true end else dirtyAll=true end
    if pendingCheck then return end
    pendingCheck=true
    C_Timer.After(0,FlushQueued)
end
local function OnEvent(_,event,unit,second,spellID)
    if not Public(unit) then return end
    -- H-NEW-7: the settled warnings return at a merchant (while open) and on entering a rest area (a notice);
    -- a login or reload (PLAYER_ENTERING_WORLD's two flags) re-arms them, a zone change does not.
    if event=='MERCHANT_SHOW' then atMerchant=true elseif event=='MERCHANT_CLOSED' then atMerchant=false
    elseif event=='PLAYER_UPDATE_RESTING' then
        if Read(IsResting)==true then for key,e in pairs(settled) do SettleTimer(key,e) end end
    elseif event=='PLAYER_ENTERING_WORLD' and (unit==true or second==true) then
        for key in pairs(settled) do settled[key]=nil end
    end
    -- The class files' event hooks (F1.4): the hunter's aspect state and casts, pet level news, pet food.
    for _,f in ipairs(W.features) do
        if f.OnEvent then
            local r=f.OnEvent(event,unit,spellID)
            if r=='queue' then Queue();return elseif r=='skip' then return end
        end
    end
    if event=='UNIT_SPELLCAST_SUCCEEDED' then return end
    -- Durability events are registered only while the native warning label is being found.
    if event=='UPDATE_INVENTORY_DURABILITY' or event=='UPDATE_INVENTORY_ALERTS' then W.DurabilityEvent();return end
    if BAG_EVENTS[event] and (event~='UNIT_INVENTORY_CHANGED' or unit=='player') then for k in pairs(totalCache) do totalCache[k]=nil end end
    if event=='PLAYER_REGEN_ENABLED' or event=='PLAYER_REGEN_DISABLED' then laneDirty=true end
    if AWAY_EVENTS[event] and not awayQueued and C_Timer and C_Timer.After then
        awayQueued=true
        C_Timer.After(.5,function() awayQueued=false;Queue() end)
    end
    for _,f in ipairs(W.features) do if f.AfterEvent then f.AfterEvent(event,unit) end end
    if event=='UNIT_INVENTORY_CHANGED' and unit~='player' then return end
    if event:find('^UNIT_') and unit and unit~='player' and unit~='pet' and unit~='target' then return end
    Queue(event,unit)
end
-- The hub calls fn(event, ...): the same handler without the frame argument. The target's auras
-- (Frenzy) use their own key, so the main key's UNIT_AURA stays player and pet.
OnHub=function(event,...) OnEvent(nil,event,...) end
-- One re-check of every warning on the next frame (the class files' talent changes).
function W.FlushSoon()
    if pendingCheck then return end
    pendingCheck=true
    C_Timer.After(0,Flush)
end
W.Flush=Flush
-- The two durability events (one per damaged slot) coalesce into one scan a moment later and never run in combat.
-- Ellesmere creates its label only out of combat and in a timer one frame after its own event, so a scan in combat or
-- on the event itself could never find it (F4.RF-P2, RF-FEAT-02). One job on the 4 Hz group, dropped as it runs.
function W.DurabilityScan()
    NS.Driver('warnings.durScan',nil)
    NS.SyncEllesmereNativeWarningOutline()
end
function W.DurabilityEvent()
    if Read(InCombatLockdown)==true or NS.DriverHas('warnings.durScan') then return end
    NS.Driver('warnings.durScan',W.DurabilityScan,.25)
end
local AWAY_LIST={'PLAYER_DEAD','PLAYER_ALIVE','PLAYER_UNGHOST','PLAYER_CONTROL_LOST','PLAYER_CONTROL_GAINED',
    'PLAYER_MOUNT_DISPLAY_CHANGED','UNIT_ENTERED_VEHICLE','UNIT_EXITED_VEHICLE'}
local AMMO_EVENTS={'PLAYER_ENTERING_WORLD','PLAYER_EQUIPMENT_CHANGED','UNIT_INVENTORY_CHANGED','BAG_UPDATE_DELAYED',
    'PLAYER_REGEN_ENABLED','PLAYER_REGEN_DISABLED','MERCHANT_SHOW','MERCHANT_CLOSED','PLAYER_UPDATE_RESTING'} -- the last three: H-NEW-7
local TALENT_EVENTS={'PLAYER_ENTERING_WORLD','PLAYER_LEVEL_UP','CHARACTER_POINTS_CHANGED','PLAYER_TALENT_UPDATE',
    'TRAIT_CONFIG_UPDATED','PLAYER_REGEN_ENABLED','PLAYER_REGEN_DISABLED'}
local PET_EVENTS={'PLAYER_ENTERING_WORLD','UNIT_PET','UNIT_HEALTH','UNIT_MAXHEALTH','UNIT_FLAGS','UNIT_AURA',
    'UNIT_IN_RANGE_UPDATE','UNIT_DISTANCE_CHECK_UPDATE','SPELLS_CHANGED','PLAYER_REGEN_ENABLED','PLAYER_REGEN_DISABLED',
    'PLAYER_MOUNT_DISPLAY_CHANGED','PLAYER_CONTROL_GAINED','PLAYER_CONTROL_LOST','PET_BAR_UPDATE'}
local PASSIVE_EVENTS={'PLAYER_ENTERING_WORLD','UNIT_PET','PET_BAR_UPDATE','PET_UI_UPDATE','PLAYER_REGEN_ENABLED','PLAYER_REGEN_DISABLED',
    'PLAYER_MOUNT_DISPLAY_CHANGED','PLAYER_CONTROL_GAINED','PLAYER_CONTROL_LOST'}
W.PET_EVENTS=PET_EVENTS
local function Valid(event)
    return not (C_EventUtils and C_EventUtils.IsEventValid) or C_EventUtils.IsEventValid(event)
end
-- Units per unit event (review R2-11): nothing else wakes the handler.
local UNITS={UNIT_AURA={'player','pet'},UNIT_SPELLCAST_SUCCEEDED={'player'},UNIT_HEALTH={'pet'},UNIT_MAXHEALTH={'pet'},UNIT_FLAGS={'player','pet'},UNIT_PET={'player'},
    UNIT_LEVEL={'pet'},UNIT_INVENTORY_CHANGED={'player'},UNIT_IN_RANGE_UPDATE={'pet'},UNIT_DISTANCE_CHECK_UPDATE={'pet'},
    UNIT_ENTERED_VEHICLE={'player'},UNIT_EXITED_VEHICLE={'player'}}
-- Live page preview (Warnings tab header, patch 2 agent M): a lane sample as configured, a warning
-- and an act-now warning in the lane's font, size, outline and colors. Nothing live is touched.
-- The header draws it again on each page refresh: the two lines live in one box per header (cached
-- by header, weak keys) and are repainted in place (F1.18, GN7S-3: before, every refresh stacked two
-- more lines on the old ones). Switching headers hides the last box and reuses the cached one.
local warnPreviews,warnPreview=setmetatable({},{__mode='k'}),nil
-- Click-to-scroll (G-NEW-7 5.3): both sample lines lead to Warning Text Style. The error line above them
-- (G-NEW-30, G30R-9) is the client's own "not ready" text in the error red; it hides in place when Hide
-- Error Types hides Not Ready, or while the row rests for Ellesmere's Hide Error Messages (G-NEW-30A), and leads
-- to that row.
local PREVIEW_MAP={warningText={'WARNING LANES','Warning Text Style'},errorTypes={'WARNING LANES','Hide Error Types'}}
function NS.BuildEllesmereWarningsPreview(parent,width)
    if type(parent)~='table' or not parent.CreateFontString then return 0 end
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then return 0 end
    local owner=NS.PreviewOwner and NS.PreviewOwner('warnings','lines',PREVIEW_MAP)
    if owner then NS.PreviewPaintBegin(owner,parent) end
    local p=warnPreviews[parent]
    if not p or p.box:GetParent()~=parent then
        local box=CreateFrame('Frame',nil,parent);box:SetAllPoints(parent)
        p={box=box,lines={box:CreateFontString(nil,'OVERLAY'),box:CreateFontString(nil,'OVERLAY')},err=box:CreateFontString(nil,'OVERLAY')}
        warnPreviews[parent]=p
    end
    if warnPreview and warnPreview~=p then warnPreview.box:Hide() end
    warnPreview=p
    -- The header's refresh hides the frames an earlier build added; this build shows the box again.
    p.box:Show()
    local size=WarnSize()
    local big=CentreLane() and CentreSize() or size
    local font=EUI.GetFontPath and EUI.GetFontPath('extras') or EUI.EXPRESSWAY or 'Fonts\\FRIZQT__.TTF'
    local outline,own=WarnOutline()
    local C=NS.Colours or {}
    local warn,danger=C.caution or {1,.82,0},C.danger or {1,.3,.25}
    local lines={{'SAMPLE WARNING',warn,size},{'ACT NOW SAMPLE',danger,big}}
    local y=-10
    -- The error line: in the lane's font and size while the Top Alert Lane is on, else the client's own.
    local e=p.err
    if ErrorHidden('notReady') or EllesmereHidesErrors() then e:Hide()
    else
        local base=errorBase and errorBase.font
        local raised=NS.EllesmereWarningSettings().errorRaise~=false or not base
        local esize=raised and ErrorSize() or base[2]
        if raised then PaintFont(e,font,esize,outline,own) else e:SetFont(base[1],base[2],base[3]) end
        local text=_G.ERR_SPELL_COOLDOWN
        e:ClearAllPoints();e:SetPoint('TOP',parent,'TOP',0,y);e:SetText(Text(text) and text or 'Spell is not ready yet.')
        e:SetTextColor(1,.1,.1,1);e:Show()
        if owner then NS.PreviewHit(owner,e,'errorTypes',1) end
        y=y-(esize+6)
    end
    for i,l in ipairs(lines) do
        local fs=warnPreview.lines[i]
        PaintFont(fs,font,l[3],outline,own)
        fs:ClearAllPoints();fs:SetPoint('TOP',parent,'TOP',0,y);fs:SetText(l[1]);fs:SetTextColor(l[2][1],l[2][2],l[2][3],1)
        if owner then NS.PreviewHit(owner,fs,'warningText',i) end
        y=y-(l[3]+6)
    end
    if owner then NS.PreviewPaintEnd(owner) end
    return -y+6
end
-- One sample lane line on a page header (agent T, 2026-10-07: the Hunter > Cues tab header):
-- the lane's font, size and outline; critical lines at the combat lane's size. Returns the size.
function NS.PaintEllesmereWarningSample(fs,critical)
    if type(fs)~='table' or type(fs.SetFont)~='function' then return nil end
    local size=critical and NS.EllesmereWarningSettings().critical~=false and CentreSize() or WarnSize()
    local font=EUI.GetFontPath and EUI.GetFontPath('extras') or EUI.EXPRESSWAY or 'Fonts\\FRIZQT__.TTF'
    local outline,own=WarnOutline()
    PaintFont(fs,font,size,outline,own)
    return size
end
local function Register(key,event,a,b)
    if not Valid(event) then return end
    NS.On(event,key,OnHub,a,b)
end
W.Register=Register
function NS.SyncEllesmereWarnings()
    local s=NS.EllesmereWarningSettings()
    -- A changed option ends any preview (polish round 2026-10-06): the combat-lane sample
    -- stops here and the Flush below re-checks every previewed key against its real state.
    if previewCentre then
        previewToken=previewToken+1;previewCentre=false
        for _,row in pairs(rows) do row.warningPaint=nil end
    end
    for k in pairs(singleActive) do singleActive[k]=nil;singleToken[k]=(singleToken[k] or 0)+1;Hide(k) end
    NS.OffAll(KEY)
    atMerchant=false -- H-NEW-7: MERCHANT_CLOSED is not heard while unsubscribed
    for k in pairs(totalCache) do totalCache[k]=nil end
    local class=PlayerClass()
    local ammoOn=s.ammo and (class=='HUNTER' or type(class)~='string') or s.ammoOthers==true and AMMO_CLASSES[class]==true
    local function Add(list)
        for _,event in ipairs(list) do
            local u=UNITS[event]
            Register(KEY,event,u and u[1],u and u[2])
        end
    end
    -- The class files' warnings (F1.4) add their own lists; true asks for the away events too.
    local away=false
    for _,f in ipairs(W.features) do if f.Events and f.Events(s,Add) then away=true end end
    for _,list in ipairs({ammoOn and AMMO_EVENTS or {},s.talents and TALENT_EVENTS or {},
        s.petStatus and PetClass() and PET_EVENTS or {},
        s.petPassive==true and PetClass() and PASSIVE_EVENTS or {},
        -- The centre lane follows combat even when only one warning is on.
        s.critical~=false and {'PLAYER_REGEN_ENABLED','PLAYER_REGEN_DISABLED'} or {},
        -- Cues under the away policy re-check on death, travel and vehicles (review R2-8).
        (ammoOn or away or s.petStatus or s.petPassive==true) and AWAY_LIST or {}}) do Add(list) end
    for _,f in ipairs(W.features) do if f.Sync then f.Sync(s) end end
    NS.SyncEllesmereErrorRoutes() -- a route follows its cue's toggle
    if NS.EllesmereVividTextEnabled and NS.EllesmereVividTextEnabled() and not nativeWarningText and
        (not EllesmereUIDB or EllesmereUIDB.repairWarning~=false) then
        NS.On('UPDATE_INVENTORY_DURABILITY',KEY,OnHub);NS.On('UPDATE_INVENTORY_ALERTS',KEY,OnHub)
    end
    Flush()
    NS.SyncEllesmereNativeWarningOutline()
    NS.SyncEllesmereErrorText()
end
function NS.PreviewEllesmereWarnings()
    Show('ammo','Low Ammo (Preview)',AMBER)
    Show('talents','Unspent Talent Points (Preview)',EUI.GetAccentColor and {EUI.GetAccentColor()} or AMBER,true)
    local s=NS.EllesmereWarningSettings()
    for _,f in ipairs(W.features) do if f.Preview then f.Preview(s) end end
    if s.petStatus then Show('petStatus','Call / Revive Pet (Preview)',AMBER,true) end
    if s.petPassive==true then Show('petPassive','Pet On Passive (Preview)',AMBER,true) end
    C_Timer.After(4,Flush)
end
-- The combat lane out of combat (review C5): act-now samples above the character for 4 s.
function NS.PreviewEllesmereCombatWarnings()
    previewToken=previewToken+1
    local token=previewToken
    previewCentre=true
    Show('ammo','Out of Ammo (Preview)',RED,nil,true)
    Show('petStatus','Revive Pet (Preview)',RED,true,true)
    Show('petPassive','Pet On Passive (Preview)',RED,nil,true)
    Layout()
    C_Timer.After(4,function()
        if token~=previewToken then return end
        previewCentre=false
        for _,row in pairs(rows) do row.warningPaint=nil end
        Flush();Layout()
    end)
end
-- One lane sample for one warning key (the eye on a single warning toggle).
-- singleToken is declared with previewCentre (the sync ends single previews too).
function NS.PreviewEllesmereWarning(key,text,colour,critical,seconds)
    if type(key)~='string' or type(text)~='string' then return end
    singleToken[key]=(singleToken[key] or 0)+1
    local token=singleToken[key]
    singleActive[key]=true
    Show(key,text..' (Preview)',type(colour)=='table' and colour or AMBER,true,critical)
    C_Timer.After(Number(seconds) and seconds or 3,function() if token==singleToken[key] then singleActive[key]=nil;Hide(key);Flush() end end)
end
-- The eyes' off switch (polish round 2026-10-06): every sample goes at once and the lanes
-- re-check their real state.
function NS.EndEllesmereWarningPreviews()
    previewToken=previewToken+1;previewCentre=false
    for _,row in pairs(rows) do row.warningPaint=nil end
    for k in pairs(singleActive) do singleActive[k]=nil;singleToken[k]=(singleToken[k] or 0)+1;Hide(k) end
    Flush();Layout()
end
-- Keeps critical below low (audit F11): moving one past the other drags the other along.
function NS.SetEllesmereAmmoThreshold(key,v)
    local s=NS.EllesmereWarningSettings()
    local l=(key=='ammoLow' or key=='ammoCritical') and LIMITS[key]
    if not l or not Number(v) or v<l[1] or v>l[2] then return nil end
    v=math.floor(v)
    s[key]=v
    local moved
    if key=='ammoLow' and s.ammoCritical>=v then s.ammoCritical=math.max(0,v-50);moved='Critical Ammo At' end
    if key=='ammoCritical' and s.ammoLow<=v then s.ammoLow=math.min(1000,v+50);moved='Low Ammo Below' end
    if moved then
        print(('FHK: %s moved to %d so critical stays below low.'):format(moved,key=='ammoLow' and s.ammoCritical or s.ammoLow))
    end
    Flush()
    return moved
end
-- Options read and write the live settings table on every get and set (player report A1,
-- 2026-10-07: a table captured at build time was orphaned by a profile switch or import).
-- The kit's live settings view (Bootstrap); a plain one where the kit is not loaded (test worlds).
local function LiveTable(get)
    if NS.EllesmereLiveSettings then return NS.EllesmereLiveSettings(get) end
    return setmetatable({},{__index=function(_,k) return get()[k] end,__newindex=function(_,k,v) get()[k]=v end})
end
-- Hover tooltips for rows that had none (player, 2026-10-06), see NS.EllesmereTipRows.
local TIPS={['Low Ammo Below']='Warns out of combat when your ammo drops below this.',
    ['Critical Ammo At']='At or below this the warning turns red and also shows in combat.',
    ['Also Out Of Combat']='Also warns out of combat, in amber in the top lane.',
    ['Levels Below You']='Warns when your pet is this many levels or more below you.',
    ['Remind When Content']='Also reminds you while your pet is content, not only when it is unhappy.',
    ['Low Pet Food Below']='Warns when you carry less pet food than this.',
    ['Distance From Top']='How far below the top of the screen the lane sits.',
    ['Height Above Character']='How far above your character the combat lane sits.',
    ['Combat Warning Size']='Text size of the warnings above your character.'}
-- Warlock pet warnings on the Warlock row's Pet tab (patch 2 K08 / A9 grouping, agent M): the
-- options page registers a PET WARNINGS section there that calls this builder with mode 'pet'
-- (Missing / Dead Pet and Pet On Passive only; Health Funnel Warning is retired, H-57 A). Once that
-- section exists, the warlock's WARNINGS section leaves those two out, so each row shows once.
function NS.EllesmereWarlockPetWarningsMoved()
    local rows=NS.EllesmereClassRows and NS.EllesmereClassRows.WARLOCK
    if type(rows)~='table' then return false end
    for _,page in ipairs(rows) do
        if type(page)=='table' and type(page[2])=='table' then for _,title in ipairs(page[2]) do if title=='PET WARNINGS' then return true end end end
    end
    return false
end
function NS.AddEllesmereWarlockPetWarningRows(Row) return NS.AddEllesmereWarningOptions(Row,'pet') end
function NS.AddEllesmereWarningOptions(Row,mode)
    if NS.EllesmereTipRows then Row=NS.EllesmereTipRows(Row,TIPS) end
    if NS.EllesmereAutoDependsOn then Row=NS.EllesmereAutoDependsOn(Row) end
    local s=LiveTable(NS.EllesmereWarningSettings)
    -- Rows by class (player: "warlocks have pets so some options are applicable"): hunters get
    -- every row, warlocks the pet rows that work for demons, other classes only the generic rows.
    -- An unreadable class shows everything.
    local class=PlayerClass()
    local unknown=type(class)~='string'
    local hunter=unknown or class=='HUNTER'
    local warlock=unknown or class=='WARLOCK'
    local petClass=hunter or warlock
    -- Ellesmere's row tools: thresholds in the cogs, positions behind the move arrows, the
    -- preview eye, and the lane colours as swatches.
    local ammo={type='toggle',text='Low Ammo Warning',tooltip='Warns below the low threshold out of combat, and always when nearly out, the ammo slot is empty or the ammo does not fit your weapon. Low Ammo shows for a few seconds, then again at a vendor or when you enter a town.',
        getValue=function() return s.ammo end,setValue=function(v) s.ammo=v; NS.SyncEllesmereWarnings() end}
    ammo.tooltip=NS.EllesmereToppedOffTip and NS.EllesmereToppedOffTip(ammo.tooltip) or ammo.tooltip -- F4.CUT-1 (H11)
    ammo.cog={title='Ammo Thresholds',disabled=function() return not s.ammo end,disabledTooltip='Low Ammo Warning',rows={
        {type='slider',label='Low Ammo Below',min=50,max=1000,step=50,get=function() return s.ammoLow end,set=function(v) NS.SetEllesmereAmmoThreshold('ammoLow',v) end},
        {type='slider',label='Critical Ammo At',min=0,max=200,step=10,get=function() return s.ammoCritical end,set=function(v) NS.SetEllesmereAmmoThreshold('ammoCritical',v) end}}}
    -- Each warning's lane and sound sit in its cog (review C3).
    local Lane=NS.AttachEllesmereWarningOverrides
    local function On(key) return function() return s[key]==true end end
    Lane(ammo,'ammo',On('ammo'))
    local talents=Lane({type='toggle',text='Unspent Talent Warning',tooltip='Shows out of combat while you have talent points to spend.',
        getValue=function() return s.talents end,setValue=function(v) s.talents=v; NS.SyncEllesmereWarnings() end},'talents',On('talents'))
    -- Class wording (K08): a warlock reads about demons only, a hunter about pets only.
    local statusTip=(hunter and not warlock) and 'Call Pet when your pet is absent and Revive Pet when its death is confirmed. Quiet while you are dead, mounted, on a taxi or in a vehicle, for Lone Wolf, and when you play without a pet. The cog adds an out-of-combat reminder.'
        or (warlock and not hunter) and 'Summon Demon when your demon is absent or dead. Quiet while you are dead, mounted, on a taxi or in a vehicle, after Demonic Sacrifice (unless you have Demonic Pact), and when you play without a demon. The cog adds an out-of-combat reminder.'
        or 'Hunters: Call / Revive Pet when absent and Revive Pet when death is confirmed. Warlocks: Summon Demon. Quiet while you are dead, mounted, on a taxi or in a vehicle, for Lone Wolf, after Demonic Sacrifice (unless you have Demonic Pact), and when you play without a pet. The cog adds an out-of-combat reminder.'
    local status={type='toggle',text='Missing / Dead Pet Warning',tooltip=statusTip,
        getValue=function() return s.petStatus end,setValue=function(v) s.petStatus=v;NS.SyncEllesmereWarnings() end}
    status.cog={title='Missing / Dead Pet',disabled=function() return not s.petStatus end,disabledTooltip='Missing / Dead Pet Warning',rows={
        {type='toggle',label='Also Out Of Combat',tooltip='Out of combat too, in amber in the top lane. A missing pet waits 3 seconds first, so zoning and landing stay quiet.',
            get=function() return s.petStatusOOC==true end,set=function(v) s.petStatusOOC=v==true;NS.SyncEllesmereWarnings() end},
        {type='toggle',label='I Play Without A Pet',tooltip=(warlock and not hunter) and 'Never asks for a demon. Demonic Sacrifice is detected without this.'
            or (hunter and not warlock) and 'Never asks for a pet. Lone Wolf is detected without this.'
            or 'Never asks for a pet. Lone Wolf hunters and a warlock\'s Demonic Sacrifice are detected without this.',
            get=function() return s.noPet==true end,set=function(v) s.noPet=v==true;NS.SyncEllesmereWarnings() end}}}
    if warlock and not hunter then status.cog.rows[1].tooltip=NS.EllesmereToppedOffTip and NS.EllesmereToppedOffTip(status.cog.rows[1].tooltip) or status.cog.rows[1].tooltip end -- F4.CUT-1 (K11)
    Lane(status,'petStatus',On('petStatus'))
    -- Pet On Passive (review H3).
    local passive={type='toggle',text='Pet On Passive Warning',tooltip=(warlock and not hunter) and 'Red above your character while your demon is set to Passive in combat. The cog adds an out-of-combat reminder.'
        or (hunter and not warlock) and 'Red above your character while your pet is set to Passive in combat. The cog adds an out-of-combat reminder.'
        or 'Hunter and warlock pets: red above your character while your pet is set to Passive in combat. The cog adds an out-of-combat reminder.',
        getValue=function() return s.petPassive==true end,setValue=function(v) s.petPassive=v==true;NS.SyncEllesmereWarnings() end}
    passive.cog={title='Pet On Passive',disabled=function() return s.petPassive~=true end,disabledTooltip='Pet On Passive Warning',rows={
        {type='toggle',label='Also Out Of Combat',get=function() return s.petPassiveOOC==true end,set=function(v) s.petPassiveOOC=v==true;NS.SyncEllesmereWarnings() end}}}
    passive.preview={tip='Preview the warning',duration=3,hide=NS.EndEllesmereWarningPreviews,disabled=function() return s.petPassive~=true end,disabledTooltip='Pet On Passive Warning',
        show=function() NS.PreviewEllesmereWarning('petPassive','Pet On Passive',AMBER,false,3) end}
    Lane(passive,'petPassive',On('petPassive'))
    -- The class's rows, in order, paired two per line (a hunter keeps the original pairs).
    local list={}
    local function Add(on,cfg) if on then list[#list+1]=cfg end end
    -- Warriors and rogues: their own ammo switch, off by default (review S11).
    local ammoOther={type='toggle',text='Low Ammo Warning',tooltip='For a stat bow, gun or crossbow: low ammo out of combat only, once you have carried that ammo this session. Never above your character. Low Ammo shows for a few seconds, then again at a vendor or when you enter a town.',
        getValue=function() return s.ammoOthers==true end,setValue=function(v) s.ammoOthers=v==true;NS.SyncEllesmereWarnings() end}
    Add(not hunter and AMMO_CLASSES[class]==true,Lane(ammoOther,'ammo',On('ammoOthers')))
    -- An eye on every lane warning (options review 3): one sample in its own lane, ended by the
    -- eye, by its toggle, or by any option change (the sync).
    local function Eye(cfg,key,on,text,colour,critical)
        if type(cfg)~='table' or cfg.preview then return end
        cfg.preview={tip='Preview the warning',duration=3,hide=NS.EndEllesmereWarningPreviews,disabled=function() return not on() end,disabledTooltip=cfg.text,
            show=function() NS.PreviewEllesmereWarning(key,text,colour,critical,3) end}
    end
    Eye(ammo,'ammo',On('ammo'),'Low Ammo (150)',AMBER,false);Eye(ammoOther,'ammo',On('ammoOthers'),'Low Ammo (150)',AMBER,false)
    Eye(talents,'talents',On('talents'),'Unspent Talent Points (2)',EUI.GetAccentColor and {EUI.GetAccentColor()} or AMBER,false)
    Eye(status,'petStatus',On('petStatus'),hunter and 'Call / Revive Pet' or 'Summon Demon',RED,true)
    -- The hunter's own warning rows (F1.4): HunterWarnings.lua builds them (hunters only).
    local h=hunter and NS.EllesmereHunterWarningRows and NS.EllesmereHunterWarningRows(s,Lane,On,Eye) or {}
    local blankRow=function() return EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''} end
    -- The section Reset (D8 / H-41, F1.11): the thresholds and cog options of the rows this section
    -- shows, and their lanes and sounds; which warnings are on stays as it is. o: the override key.
    local OWN={[ammo]={'ammoLow','ammoCritical',o='ammo'},[ammoOther]={o='ammo'},[talents]={o='talents'},
        [status]={'petStatusOOC','noPet',o='petStatus'},
        [passive]={'petPassiveOOC',o='petPassive'}}
    for _,v in ipairs({{h.aspects,o='aspects'},{h.level,'petLevelGap',o='petLevel'},{h.feed,o='feed'},
        {h.food,'petFoodLow',o='petFood'},{h.tranq,o='tranq'}}) do
        if v[1] then OWN[v[1]]={v[2],o=v.o} end
    end
    -- The contract (VA-6, AGENTS P4, F4.R360-RESETS): every switch stays as it is (the warnings, Remind When Content and
    -- Hide Errors A Warning Shows); the thresholds, cog options, lanes and sounds go back.
    local function Reset(shown)
        local raw=NS.EllesmereWarningSettings()
        for _,cfg in ipairs(shown) do
            local own=OWN[cfg]
            if own then
                for _,k in ipairs(own) do raw[k]=nil end
                if own.o then NS.SetEllesmereWarningOverride(own.o,'lane','auto');NS.SetEllesmereWarningOverride(own.o,'sound','default') end
            end
        end
        NS.InvalidateSettings('warnings')
        if NS.EndEllesmereWarningPreviews then NS.EndEllesmereWarningPreviews() end
        NS.EllesmereWarningSettings();NS.SyncEllesmereWarnings()
    end
    local function ResetRow(name,shown,what,routes)
        local fn=function() Reset(shown) end
        local keeps={}
        for _,cfg in ipairs(shown) do if cfg.type=='toggle' then keeps[#keeps+1]=cfg.text end end
        if routes then keeps[#keeps+1]='Hide Errors A Warning Shows' end
        local tip='Restores the '..what..' thresholds, cog options, lanes and sounds. Which warnings are on'..(routes and ' and Hide Errors A Warning Shows stay as they are.' or ' stays as it is.')
        return NS.EllesmereSectionReset and NS.EllesmereSectionReset(name,fn,tip,keeps) or {type='button',text='Reset '..name,tooltip=tip,onClick=fn,resetKeeps=keeps}
    end
    -- Warlock > Pet > PET WARNINGS: only the demon rows.
    if mode=='pet' then
        if not warlock then return end
        Row(status,passive)
        local petReset=ResetRow('Pet Warnings',{status,passive},'pet warning')
        petReset.solo=true
        Row(petReset,blankRow())
        return
    end
    local warlockMoved=warlock and not hunter and NS.EllesmereWarlockPetWarningsMoved()
    Add(hunter,ammo);Add(true,talents);Add(h.aspects~=nil,h.aspects)
    Add(petClass and not warlockMoved,status);Add(petClass and not warlockMoved,passive);Add(h.level~=nil,h.level)
    Add(h.feed~=nil,h.feed);Add(h.content~=nil,h.content);Add(h.food~=nil,h.food);Add(h.tranq~=nil,h.tranq)
    for i=1,#list,2 do Row(list[i],list[i+1] or blankRow()) end
    -- Hide Errors pairs with an odd last warning row (the row kit pairs two lone halves); the section's one
    -- Reset follows alone on the last row (H-41, F5.N34b, N34).
    Row({type='toggle',text='Hide Errors A Warning Shows',tooltip=hunter and 'Hides the red error line when a warning already shows the same problem: Target too close (range indicator), facing (Face Target), out of ammo (ammo warning) and a dead pet (pet warning).'
            or 'Hides the red error line when a warning already shows the same problem, for example facing (Face Target) or a dead pet (pet warning).',
        getValue=function() return s.errorRoute==true end,setValue=function(v) s.errorRoute=v;NS.SyncEllesmereErrorRoutes() end},blankRow())
    local reset=ResetRow(hunter and not unknown and 'Hunter Warnings' or 'Warnings',list,hunter and not unknown and 'hunter warning' or 'warning',true)
    reset.solo=true
    Row(reset,blankRow())
end

-- Warnings > WARNING LANES (options review 3, 2026-10-06): the lanes every warning and cue uses,
-- in their own section with a full reset. Class warnings stay in AddEllesmereWarningOptions.
-- Reset Warning Lanes restores these; Top Alert Lane and Combat Warnings Above Character (switches) and both lane
-- positions (errorX / errorY, criticalX / criticalY) stay (AGENTS P4, F4.R360-RESETS).
local LANE_KEYS={'textCustom','textSize','combatTextSize','textOutline','dangerSound','warnSound','errorHide'}
-- The search pre-build indexes these pairs, in the order of the real rows (false: a blank half). A hand-kept
-- list, against N36: a recorded deviation (G30R-4, ROADMAP F4.RR-22 "hand-kept search labels").
local LANE_LABELS={'Top Alert Lane','Hide Error Types','Combat Warnings Above Character','Warning Text Style','Act-Now Warning Sound','Other Warning Sound','Reset Warning Lanes',false}
function NS.AddEllesmereWarningLaneOptions(Row)
    if NS.EllesmereTipRows then Row=NS.EllesmereTipRows(Row,TIPS) end
    if NS.EllesmereAutoDependsOn then Row=NS.EllesmereAutoDependsOn(Row) end
    local blank=function() return EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''} end
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then
        for i=1,#LANE_LABELS,2 do
            local a,b=LANE_LABELS[i],LANE_LABELS[i+1]
            Row({type='label',text=a},b and {type='label',text=b} or blank())
        end
        return
    end
    local s=LiveTable(NS.EllesmereWarningSettings)
    -- Examples in the tooltips follow the class (options review 3: no hunter wording for others).
    local cls=PlayerClass()
    local hunter=cls=='HUNTER' or type(cls)~='string'
    local lane={type='toggle',text='Top Alert Lane',tooltip='Moves the red game error line (Out of range, No target) to the top of the screen, large, in the warning font, with these warnings directly beneath it. Off restores the native error line and puts warnings back under Low Durability. Move both lanes in Unlock Mode (Quality of Life).',
        getValue=function() return s.errorRaise end,setValue=function(v) s.errorRaise=v;NS.SyncEllesmereErrorText() end}
    lane.move={title='Top Alert Lane Position',disabled=function() return not s.errorRaise end,disabledTooltip='Top Alert Lane',rows={
        {type='slider',label='Distance From Top',min=20,max=400,step=10,get=function() return s.errorY end,set=function(v) s.errorY=v;NS.SyncEllesmereErrorText() end},
        {type='slider',label='Horizontal Offset',min=-800,max=800,step=10,get=function() return s.errorX end,set=function(v) s.errorX=v;NS.SyncEllesmereErrorText() end}}}
    lane.preview={tip='Preview warnings',show=function() NS.PreviewEllesmereWarnings() end,hide=NS.EndEllesmereWarningPreviews,duration=4}
    local above={type='toggle',text='Combat Warnings Above Character',tooltip=hunter and 'In combat, warnings that need an action now (dead pet, out of ammo, Frenzy, unsafe aspect) move above your character. Information stays in the top lane.'
            or 'In combat, warnings that need an action now (for example a dead pet or a missing buff) move above your character. Information stays in the top lane.',
        getValue=function() return s.critical end,setValue=function(v) s.critical=v;NS.SyncEllesmereWarnings() end}
    above.move={title='Combat Warning Position',disabled=function() return not s.critical end,disabledTooltip='Combat Warnings Above Character',rows={
        {type='slider',label='Height Above Character',min=60,max=300,step=10,get=function() return s.criticalY end,set=function(v) s.criticalY=v;Layout() end},
        {type='slider',label='Horizontal Offset',min=-800,max=800,step=10,get=function() return s.criticalX end,set=function(v) s.criticalX=v;Layout() end}}}
    above.preview={tip='Preview the combat lane',show=function() NS.PreviewEllesmereCombatWarnings() end,hide=NS.EndEllesmereWarningPreviews,duration=4,
        disabled=function() return s.critical==false end,disabledTooltip='Combat Warnings Above Character'}
    -- Hide Error Types (G-NEW-30): the two error-line controls side by side; nothing ticked is off (N17, N24).
    -- Only the families with evidence are listed (G30R-2).
    Row(lane,{type='checkboxDropdown',text='Hide Error Types',items=ERROR_ITEMS,
        tooltip='Hides the red error line and its voice for the ticked kinds of error. Every other error still shows.',
        getItem=ErrorHidden,setItem=SetErrorHide,
        -- G-NEW-30A option D: greyed while Ellesmere's Hide Error Messages hides these errors; ticks are kept (N26).
        disabled=EllesmereHidesErrors,disabledTooltip='This option rests while Ellesmere\'s Hide Error Messages (Quality of Life) hides these errors.'})
    local function Restyle() NS.SyncEllesmereErrorText();for _,row in pairs(rows) do row.warningPaint=nil end;NS.SyncEllesmereWarnings() end
    local style={type='toggle',text='Warning Text Style',
        tooltip='On: warnings, the game error line and the combat lane use the size and outline set in the cog. Off: they follow Ellesmere\'s Low Durability warning text (Quality of Life).',
        getValue=function() return s.textCustom==true end,setValue=function(v) s.textCustom=v;Restyle() end}
    style.cog={title='Warning Text',disabled=function() return s.textCustom~=true end,disabledTooltip='Warning Text Style',rows={
        {type='slider',label='Text Size',min=12,max=48,step=1,get=function() return s.textSize end,set=function(v) s.textSize=v;Restyle() end},
        {type='slider',label='Combat Warning Size',min=12,max=40,step=1,get=function() return s.combatTextSize end,set=function(v) s.combatTextSize=v;Restyle() end},
        {type='dropdown',label='Outline',values={native='Theme Outline',outline='Outline',thick='Thick Outline',none='None'},order={'native','outline','thick','none'},
            get=function() return s.textOutline end,set=function(v) s.textOutline=v;Restyle() end}}}
    style.preview={tip='Preview warnings',show=function() NS.PreviewEllesmereWarnings() end,hide=NS.EndEllesmereWarningPreviews,duration=4}
    -- The warning colors sit on the warning text control (N20), so no row is left with a blank half mid-section
    -- (RU-B10-07, P5, N15). They apply with the style on or off, so they never grey with it.
    if NS.EllesmereColorSwatch then
        style.swatches={NS.EllesmereColorSwatch('alert','Act-Now Warning Color'),NS.EllesmereColorSwatch('caution','Caution Warning Color')}
        style.tooltip=style.tooltip..(hunter and '\n\nThe swatches are the Act-Now color (red: out of ammo, dead pet, Feign Death) and the Caution color (amber: low ammo, feed pet, low pet food, the dead-zone approach), with the style on or off.'
            or '\n\nThe swatches are the Act-Now color (red: needs an action now) and the Caution color (amber: something to sort out soon), with the style on or off.')
    end
    Row(above,style)
    -- Our sounds plus Ellesmere's alert catalogue (review C3).
    local soundValues,soundOrder=SoundChoices()
    soundValues.default=nil;table.remove(soundOrder,1)
    Row({type='dropdown',text='Act-Now Warning Sound',values=soundValues,order=soundOrder,
        tooltip=hunter and 'Plays when a red or above-the-character warning appears (out of ammo, dead pet, Feign Death...).' or 'Plays when a red or above-the-character warning appears.',
        getValue=function() return s.dangerSound end,setValue=function(v) s.dangerSound=v;Sound('preview',true) end},
        {type='dropdown',text='Other Warning Sound',values=soundValues,order=soundOrder,
        tooltip='Plays when any other warning appears.',
        getValue=function() return s.warnSound end,setValue=function(v) s.warnSound=v;Sound('preview2',false) end})
    -- The section's one Reset (P4, N34; G30-5, G30R-5): confirmed, alone on the last row. The warning colors
    -- fold into it (their own reset beside the swatches is gone).
    local function Reset()
        -- Clear the live table, then validate it again (the settings cache would skip refilling).
        local raw=NS.EllesmereWarningSettings()
        for _,k in ipairs(LANE_KEYS) do raw[k]=nil end
        local saved=type(FHKEllesmereDB)=='table' and FHKEllesmereDB.hunterColors
        if type(saved)=='table' then saved.alert,saved.caution=nil,nil end
        NS.InvalidateSettings('warnings')
        if NS.EndEllesmereWarningPreviews then NS.EndEllesmereWarningPreviews() end
        NS.EllesmereWarningSettings();Restyle();NS.SyncEllesmereErrorText()
        if NS.ApplyEllesmereHunterColours then NS.ApplyEllesmereHunterColours() end
    end
    local tip='Restores the warning text style, sounds, the warning colors and the hidden error types. Top Alert Lane, Combat Warnings Above Character and both lane positions stay.'
    local keeps={'Top Alert Lane','Combat Warnings Above Character'}
    local reset=NS.EllesmereSectionReset and NS.EllesmereSectionReset('Warning Lanes',Reset,tip,keeps) or {type='button',text='Reset Warning Lanes',tooltip=tip,onClick=Reset,resetKeeps=keeps}
    reset.solo=true
    Row(reset,blank())
end

-- Unlock Mode movers (player, 2026-10-06: "is it movable on the screen"). Each lane keeps one
-- stored form, offsets from the top of the screen / its centre point, so the cog sliders and the
-- mover always agree.
local laneProxy,combatProxy
local function Proxy()
    local p=CreateFrame('Frame',nil,UIParent);p:SetSize(500,40);p:EnableMouse(false);return p
end
local function PlaceLaneProxy()
    laneProxy=laneProxy or Proxy()
    laneProxy:ClearAllPoints();laneProxy:SetPoint('TOP',UIParent,'TOP',ErrorX(),-ErrorTop())
    laneProxy:SetHeight(ErrorSize()+8+WarnSize()+10)
end
local function PlaceCombatProxy()
    combatProxy=combatProxy or Proxy()
    local s=NS.EllesmereWarningSettings()
    combatProxy:ClearAllPoints();combatProxy:SetPoint('BOTTOM',UIParent,'CENTER',Number(s.criticalX) and s.criticalX or 0,CombatY())
    combatProxy:SetHeight(CentreSize()+10)
end
local function Offsets(frame,point,relPoint,x,y)
    frame:ClearAllPoints();frame:SetPoint(point,UIParent,relPoint,x,y)
    local l,b,w,h=frame:GetRect()
    local pl,pb,pw,ph=UIParent:GetRect()
    if not (Number(l) and Number(b) and Number(w) and Number(h) and Number(pw) and Number(ph)) then return end
    return math.floor(l+w/2-(pl+pw/2)+.5),b,h,pb,ph
end
local function RegisterMovers()
    if not (EUI.MakeUnlockElement and EUI.RegisterUnlockElements) then return end
    PlaceLaneProxy();PlaceCombatProxy()
    EUI:RegisterUnlockElements({
        EUI.MakeUnlockElement({key='FHKEllesmereAlertLane',label='Top Alert Lane',group='Quality of Life',order=905,noResize=true,
            getFrame=function() PlaceLaneProxy();return laneProxy end,getSize=function() return laneProxy:GetWidth(),laneProxy:GetHeight() end,
            isHidden=function() return NS.EllesmereWarningSettings().errorRaise~=true end,
            savePos=function(_,point,relPoint,x,y)
                if not (Text(point) and Text(relPoint) and Number(x) and Number(y)) then return end
                local cx,b,h,pb,ph=Offsets(laneProxy,point,relPoint,x,y)
                if not cx then return end
                local s=NS.EllesmereWarningSettings()
                s.errorX=cx;s.errorY=math.max(0,math.floor(pb+ph-(b+h)+.5))
                NS.SyncEllesmereErrorText();PlaceLaneProxy()
            end,
            loadPos=function() return {point='TOP',relPoint='TOP',x=ErrorX(),y=-ErrorTop()} end,
            clearPos=function() local s=NS.EllesmereWarningSettings();s.errorX,s.errorY=0,110;NS.SyncEllesmereErrorText();PlaceLaneProxy() end,
            applyPos=PlaceLaneProxy}),
        EUI.MakeUnlockElement({key='FHKEllesmereCombatWarnings',label='Combat Warnings',group='Quality of Life',order=906,noResize=true,
            getFrame=function() PlaceCombatProxy();return combatProxy end,getSize=function() return combatProxy:GetWidth(),combatProxy:GetHeight() end,
            isHidden=function() return NS.EllesmereWarningSettings().critical==false end,
            savePos=function(_,point,relPoint,x,y)
                if not (Text(point) and Text(relPoint) and Number(x) and Number(y)) then return end
                local cx,b,_,pb,ph=Offsets(combatProxy,point,relPoint,x,y)
                if not cx then return end
                local s=NS.EllesmereWarningSettings()
                s.criticalX=cx;s.criticalY=math.floor(b-(pb+ph/2)+.5)
                Layout();PlaceCombatProxy()
            end,
            loadPos=function() local s=NS.EllesmereWarningSettings();return {point='BOTTOM',relPoint='CENTER',x=s.criticalX or 0,y=CombatY()} end,
            clearPos=function() local s=NS.EllesmereWarningSettings();s.criticalX,s.criticalY=0,150;Layout();PlaceCombatProxy() end,
            applyPos=PlaceCombatProxy})},'ForeverRefinements')
end
NS.RegisterEllesmereWarningMovers=RegisterMovers

-- Login: the warnings, the error line (its world-load re-placing, player report A11, subscribes
-- itself while the lane moves it: NS.SyncEllesmereErrorText) and the Unlock Mode movers.
-- The lane tools and guarded reads the class files' warnings use (F1.4).
W.kit={Read=Read,Public=Public,Number=Number,Show=Show,Hide=Hide,AwayFor=AwayFor,PetAlive=PetAlive,Hunter=Hunter,
    MendRange=MendRange,MendKnown=MendKnown,MendName=function() return SpellNameOf(136) end,RED=RED,AMBER=AMBER,AuraHidden=AuraHidden,
    Settle=Settle,Unsettle=Unsettle} -- H-NEW-7

NS.On('PLAYER_LOGIN','warnings.boot',function()
    NS.Off('PLAYER_LOGIN','warnings.boot')
    errorReady=true -- Hide Error Types applies from here (G30R-8)
    NS.SyncEllesmereWarnings();NS.SyncEllesmereErrorText();RegisterMovers()
end)
