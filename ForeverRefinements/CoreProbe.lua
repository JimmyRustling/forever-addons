if EUI_CLIENT_BLOCKED then return end
-- Core (every class): the developer probe /fhkprobe and the blocked-action recorder behind
-- /fhkprobe blocked. Moved out of HunterTalents.lua (F1.4, 2026-10-08; AGENTS.md P8): the probe is
-- the Forever API workflow for every class, the talent checks are hunter only. Same slash command,
-- same saved keys (FHKEllesmereDB.probe, FHKEllesmereDB.lastBlockedAction, per character).
local ADDON = ...
local function Plain(v) return not (issecretvalue and issecretvalue(v)) end
local function Read(fn, ...)
    if type(fn) ~= 'function' then return end
    local ok, a, b, c, d, e, f = pcall(fn, ...)
    if ok and Plain(a) then return a, b, c, d, e, f end
end

-- /fhkprobe: one-shot read of the Forever client facts the coverage plan needs (plan section 7).
-- Prints a summary and saves every answer to FHKEllesmereDB.probe (per character), which the game
-- writes to disk on /reload or logout. For 5 minutes afterwards it also notes combat-log sub-events
-- and whether choosing Feed Pet's food counts as spell targeting. Nothing runs until typed.
local function Show(v)
    if not Plain(v) then return '<secret>' end
    if type(v) == 'table' then
        local parts, n = {}, 0
        for k, x in pairs(v) do
            n = n + 1
            if n > 12 then parts[#parts + 1] = '...'; break end
            parts[#parts + 1] = tostring(k) .. '=' .. (Plain(x) and tostring(x) or '<secret>')
        end
        return '{' .. table.concat(parts, ', ') .. '}'
    end
    return tostring(v)
end
local function Joined(ok, ...)
    if not ok then return 'error: ' .. tostring((...)) end
    local parts = {}
    for i = 1, select('#', ...) do parts[i] = Show((select(i, ...))) end
    return #parts > 0 and table.concat(parts, ' | ') or 'no returns'
end
local function Call(fn, ...)
    if type(fn) ~= 'function' then return 'missing' end
    return Joined(pcall(fn, ...))
end
local function SpellByName(name)
    local info = C_Spell and Read(C_Spell.GetSpellInfo, name)
    if type(info) == 'table' and info.spellID then return info.spellID end
    local _, _, _, _, _, _, id = Read(_G.GetSpellInfo, name)
    return id
end

local function ProbeRows()
    local rows = {}
    local function Add(key, value) rows[#rows + 1] = key .. ' = ' .. value end
    local P, M, S = C_PetInfo or {}, C_Minimap or {}, C_SpecializationInfo or {}
    Add('build', Call(_G.GetBuildInfo))
    Add('player', Call(_G.UnitClass, 'player') .. ' | level ' .. Call(_G.UnitLevel, 'player'))
    Add('issecretvalue', type(_G.issecretvalue))
    -- talents and top ranks (plan 7.1, 7.8)
    Add('loneWolf IsPlayerSpell(415370)', Call(_G.IsPlayerSpell, 415370))
    Add('GetNumTalents(1/2/3)', Call(_G.GetNumTalents, 1) .. ' / ' .. Call(_G.GetNumTalents, 2) .. ' / ' .. Call(_G.GetNumTalents, 3))
    -- Forever's GetTalentInfo wants query.tier (probe 2026-10-04); try the tier/column shapes too.
    Add('C_SpecializationInfo.GetTalentInfo{tier=1,column=1}', Call(S.GetTalentInfo, {tier = 1, column = 1}))
    Add('C_SpecializationInfo.GetTalentInfo{spec=1,tier=1,column=1}', Call(S.GetTalentInfo, {specializationIndex = 1, tier = 1, column = 1}))
    Add('C_SpecializationInfo.GetNumSpecializations', Call(S.GetNumSpecializations))
    Add('C_ClassTalents / C_Traits', type(_G.C_ClassTalents) .. ' / ' .. type(_G.C_Traits))
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or _G.IsAddOnLoaded
    for _, ui in ipairs({'Blizzard_TalentUI', 'Blizzard_PlayerSpells', 'Blizzard_ClassTalentUI'}) do
        Add('talent UI ' .. ui .. ' loaded', Call(loaded, ui))
    end
    Add('GetTalentInfo(1,1)', Call(_G.GetTalentInfo, 1, 1))
    Add('GetTalentTabInfo(1)', Call(_G.GetTalentTabInfo, 1))
    Add('C_SpecializationInfo.GetSpecialization', Call(S.GetSpecialization))
    local describe = C_Spell and C_Spell.GetSpellDescription or _G.GetSpellDescription
    for _, name in ipairs({'Aspect of the Hawk', "Hunter's Mark", 'Trueshot Aura', 'Aspect of the Beast',
        'Aspect of the Monkey', 'Aspect of the Cheetah', 'Feed Pet', 'Tame Beast'}) do
        local id = SpellByName(name)
        Add('spell ' .. name, id and (tostring(id) .. ' | ' .. Call(describe, id)) or 'not known by name')
    end
    -- pet (plan 7.2, 7.7)
    Add('pet UnitExists / UnitIsDead / HasPetUI', Call(_G.UnitExists, 'pet') .. ' / ' .. Call(_G.UnitIsDead, 'pet') .. ' / ' .. Call(_G.HasPetUI))
    Add('GetPetExperience', Call(_G.GetPetExperience))
    Add('C_PetInfo.GetPetLoyalty', Call(P.GetPetLoyalty))
    Add('C_PetInfo.GetPetTrainingPoints', Call(P.GetPetTrainingPoints))
    Add('C_PetInfo.GetPetHappiness', Call(P.GetPetHappiness))
    Add('C_PetInfo.GetPetTalentTree', Call(P.GetPetTalentTree))
    Add('C_PetInfo.GetPetFoodTypes', Call(P.GetPetFoodTypes))
    Add('legacy GetPetHappiness / GetPetLoyalty', Call(_G.GetPetHappiness) .. ' / ' .. Call(_G.GetPetLoyalty))
    -- pet bar autocast flags and the passive token (plan 7.6)
    Add('PET_MODE_PASSIVE', Show(_G.PET_MODE_PASSIVE))
    for i = 1, (_G.NUM_PET_ACTION_SLOTS or 10) do
        if Read(_G.GetPetActionInfo, i) then
            Add('petbar ' .. i, Call(_G.GetPetActionInfo, i) .. ' | passive ' .. Call(P.IsPetActionPassive, i))
        end
    end
    -- tracking API (plan 7.4)
    for _, fn in ipairs({'GetNumTrackingTypes', 'GetTrackingInfo', 'GetTrackingFilter', 'IsFilteredOut', 'SetTracking'}) do
        Add('C_Minimap.' .. fn, type(M[fn]))
    end
    for _, fn in ipairs({'GetTrackingTexture', 'GetNumTrackingTypes', 'GetTrackingInfo', 'SetTracking'}) do
        Add('global ' .. fn, type(_G[fn]))
    end
    local count = Read(M.GetNumTrackingTypes)
    if type(count) ~= 'number' then count = Read(_G.GetNumTrackingTypes) end
    if type(count) == 'number' then
        for i = 1, math.min(count, 20) do Add('tracking ' .. i, Call(M.GetTrackingInfo or _G.GetTrackingInfo, i)) end
    end
    Add('GetTrackingTexture', Call(_G.GetTrackingTexture))
    -- combat log and Feed Pet targeting (plan 7.3, 7.5; also watched, below)
    Add('CombatLogGetCurrentEventInfo', type(_G.CombatLogGetCurrentEventInfo))
    Add('C_CombatLog', Show(_G.C_CombatLog and (function() local k = {}; for name in pairs(C_CombatLog) do k[#k + 1] = name end; table.sort(k); return k end)()))
    Add('SpellIsTargeting now', Call(_G.SpellIsTargeting))
    -- item and character stats for the gear engine (plan 7.8)
    local link = Read(_G.GetInventoryItemLink, 'player', 18)
    if not link then link = Read(_G.GetInventoryItemLink, 'player', 16) end
    Add('ranged / main-hand link', Show(link))
    if link then
        Add('C_Item.GetItemStats', Call(C_Item and C_Item.GetItemStats, link))
        Add('GetItemStats', Call(_G.GetItemStats, link))
    end
    Add('crit melee / ranged', Call(_G.GetCritChance) .. ' / ' .. Call(_G.GetRangedCritChance))
    Add('GetHitModifier', Call(_G.GetHitModifier))
    return rows
end

local watch = {subEvents = {}, targeting = {}, fires = 0}
local watcher
local watchEpoch = 0
local lastBlock
local blockDriver = CreateFrame('Frame')
blockDriver:RegisterEvent('ADDON_ACTION_BLOCKED')
blockDriver:RegisterEvent('ADDON_ACTION_FORBIDDEN')
blockDriver:SetScript('OnEvent', function(_, event, owner, action)
    if not Plain(owner) or not Plain(action) then return end
    if owner ~= ADDON then return end
    local trace = Read(_G.debugstack, 2, 12, 12)
    lastBlock = {event = event, owner = owner, action = type(action) == 'string' and action or 'unknown',
        trace = type(trace) == 'string' and trace or 'No stack available'}
    if type(FHKEllesmereDB) == 'table' then rawset(FHKEllesmereDB, 'lastBlockedAction', lastBlock) end
    print('FHK: ' .. owner .. ' blocked ' .. lastBlock.action .. '. /fhkprobe blocked copies the report.')
end)
local function Watch()
    watch.untilTime = GetTime() + 300
    watchEpoch = watchEpoch + 1
    local token = watchEpoch
    if C_Timer and C_Timer.After then C_Timer.After(300, function()
        if token ~= watchEpoch or not watcher then return end
        watcher:UnregisterAllEvents(); watcher:SetScript('OnEvent', nil); watcher = nil
    end) end
    if watcher then return end
    watcher = CreateFrame('Frame')
    pcall(watcher.RegisterEvent, watcher, 'CURRENT_SPELL_CAST_CHANGED')
    local reader = _G.C_CombatLog and C_CombatLog.GetCurrentEventInfo or _G.CombatLogGetCurrentEventInfo
    local restricted = Read(_G.C_CombatLog and C_CombatLog.IsCombatLogRestricted)
    if type(reader) ~= 'function' then watch.combatLog = 'unavailable: no public reader'
    elseif restricted == true then watch.combatLog = 'restricted by client'
    elseif restricted ~= false then watch.combatLog = 'unavailable: restriction state unknown'
    else watch.combatLog = pcall(watcher.RegisterEvent, watcher, 'COMBAT_LOG_EVENT_UNFILTERED') and 'registered' or 'refused' end
    watcher:SetScript('OnEvent', function(self, event)
        if GetTime() > watch.untilTime then self:UnregisterAllEvents(); self:SetScript('OnEvent', nil); watcher = nil; return end
        if event == 'COMBAT_LOG_EVENT_UNFILTERED' then
            watch.fires = watch.fires + 1
            local reader = _G.C_CombatLog and C_CombatLog.GetCurrentEventInfo or _G.CombatLogGetCurrentEventInfo
            local _, sub = Read(reader)
            if type(sub) == 'string' then
                if not watch.firstPayload then watch.firstPayload = Call(reader) end
                watch.subEvents[sub] = (watch.subEvents[sub] or 0) + 1
            end
        elseif Read(_G.SpellIsTargeting) == true and #watch.targeting < 10 then
            watch.targeting[#watch.targeting + 1] = ('SpellIsTargeting true at %.1f'):format(GetTime())
        end
    end)
end

-- Copy window: every answer in a selectable box, so results can be pasted instead of screenshotted.
local copyFrame
local function CopyText(rows)
    local lines = {('FHK probe %s'):format(date and date('%Y-%m-%d %H:%M:%S') or '')}
    for _, row in ipairs(rows) do lines[#lines + 1] = row end
    lines[#lines + 1] = ('combat log %s, %d events'):format(tostring(watch.combatLog), watch.fires)
    lines[#lines + 1] = 'combat log first payload = ' .. tostring(watch.firstPayload)
    for sub, n in pairs(watch.subEvents) do lines[#lines + 1] = ('combat log %s = %d'):format(sub, n) end
    lines[#lines + 1] = ('Feed Pet targeting samples = %d'):format(#watch.targeting)
    for _, sample in ipairs(watch.targeting) do lines[#lines + 1] = sample end
    return table.concat(lines, '\n')
end
local function ShowCopy(text)
    if not copyFrame then
        local f = CreateFrame('Frame', 'FHKProbeCopyFrame', UIParent)
        f:SetSize(620, 420); f:SetPoint('CENTER'); f:SetFrameStrata('DIALOG')
        f:EnableMouse(true); f:SetMovable(true); f:RegisterForDrag('LeftButton')
        f:SetScript('OnDragStart', f.StartMoving); f:SetScript('OnDragStop', f.StopMovingOrSizing)
        local bg = f:CreateTexture(nil, 'BACKGROUND'); bg:SetAllPoints(); bg:SetColorTexture(0.05, 0.05, 0.06, 0.95)
        local line = f:CreateTexture(nil, 'BORDER'); line:SetPoint('TOPLEFT'); line:SetPoint('TOPRIGHT'); line:SetHeight(1)
        line:SetColorTexture(0.85, 0.65, 0.13, 1)
        local title = f:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
        title:SetPoint('TOPLEFT', 12, -10); title:SetText('FHK probe  -  Ctrl+C copies, Esc closes')
        local close = CreateFrame('Button', nil, f, 'UIPanelCloseButton'); close:SetPoint('TOPRIGHT', 2, 2)
        local scroll = CreateFrame('ScrollFrame', nil, f, 'UIPanelScrollFrameTemplate')
        scroll:SetPoint('TOPLEFT', 12, -34); scroll:SetPoint('BOTTOMRIGHT', -32, 12)
        local box = CreateFrame('EditBox', nil, scroll)
        box:SetMultiLine(true); box:SetAutoFocus(false); box:SetFontObject(ChatFontNormal); box:SetWidth(570)
        box:SetScript('OnEscapePressed', function() f:Hide() end)
        -- Read-only: typing restores the text, so a stray key can't spoil the copy.
        box:SetScript('OnTextChanged', function(self, user) if user then self:SetText(f.text or ''); self:HighlightText() end end)
        scroll:SetScrollChild(box)
        f.box = box
        tinsert(UISpecialFrames, 'FHKProbeCopyFrame')
        copyFrame = f
    end
    copyFrame.text = text
    copyFrame.box:SetText(text)
    copyFrame:Show()
    copyFrame.box:SetFocus()
    copyFrame.box:HighlightText()
end

SLASH_FHKPROBE1 = '/fhkprobe'
SlashCmdList.FHKPROBE = function(msg)
    if type(msg) == 'string' and msg:lower():match('^%s*blocked%s*$') then
        local b = lastBlock or type(FHKEllesmereDB) == 'table' and rawget(FHKEllesmereDB, 'lastBlockedAction')
        local text = type(b) == 'table' and ('FHK blocked action\n' .. tostring(b.event) .. '\nAddon: ' .. tostring(b.owner) ..
            '\nAction: ' .. tostring(b.action) .. '\n' .. tostring(b.trace)) or 'FHK: no owned-addon block recorded since this patch loaded.'
        print(text)
        pcall(ShowCopy, text)
        return
    end
    local rows = ProbeRows()
    Watch()
    local kinds = 0
    for _ in pairs(watch.subEvents) do kinds = kinds + 1 end
    local shown, why = pcall(ShowCopy, CopyText(rows))
    local db = _G.FHKEllesmereDB
    if type(db) == 'table' then
        rawset(db, 'probe', {time = date and date('%Y-%m-%d %H:%M:%S') or '', rows = rows, combatLog = watch.combatLog,
            combatLogFires = watch.fires, combatLogSubEvents = watch.subEvents, combatLogFirstPayload = watch.firstPayload, feedPetTargeting = watch.targeting})
    end
    -- The full list goes to chat only on request (/fhkprobe all); the saved copy always has it.
    if type(msg) == 'string' and msg:lower():find('all', 1, true) then
        for _, row in ipairs(rows) do print('|cffd9a521FHK probe|r ' .. row:sub(1, 180)) end
    end
    print(('|cffd9a521FHK probe|r %d answers; combat log %s (%d events, %d sub-event types); Feed Pet targeting samples %d. %s'):format(
        #rows, tostring(watch.combatLog), watch.fires, kinds, #watch.targeting,
        shown and 'Copy window open (Ctrl+C).' or ('Copy window failed: ' .. tostring(why))))
    print('|cffd9a521FHK probe|r ' .. (type(db) == 'table'
        and 'Saved. Next 5 min: cast Feed Pet then cancel it, type /fhkprobe again. After a Blizzard block: /fhkprobe blocked.'
        or 'Not saved: FHKEllesmereDB is missing.'))
end
