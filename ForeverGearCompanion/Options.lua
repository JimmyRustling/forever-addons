-- Forever Gear Companion: its own "Gear" section in the Ellesmere sidebar (EllesmereUI.RegisterPlugin), built only
-- with Ellesmere's widgets. CC BY-NC-SA 4.0 (part of Forever Gear Companion). See LICENSE.md.
if EUI_CLIENT_BLOCKED then return end
local ADDON, ns = ...
local EUI = _G.EllesmereUI
local S=ns.Safe
if not (EUI and EUI.RegisterPlugin) then return end

local function C() return ns.Char() end
function ns.InvalidateOptions()
    local key=EUI.GetPluginModuleKey and EUI.GetPluginModuleKey(ADDON,'gear')
    if key and EUI.InvalidateModulePageCache then S.Call('Gear page cache',EUI.InvalidateModulePageCache,EUI,key) end
end
local function Active()
    local key = EUI.GetPluginModuleKey and EUI.GetPluginModuleKey(ADDON, 'gear')
    return key and EUI.GetActiveModule and EUI:GetActiveModule() == key and EUI.RefreshPage
end
-- One coalesced page refresh per frame (ELLESMERE_UI_SYSTEMS D10): any number of writes in a frame end in
-- a single RefreshPage, forced only when rows appear or disappear.
local refreshQueued, refreshForce = nil, false -- time queued; expires so a lost timer never blocks refreshes
local function RunRefresh()
    refreshQueued = nil
    local force = refreshForce; refreshForce = false
    if Active() then S.Call('Gear page refresh', EUI.RefreshPage, EUI, force or nil) end
end
local function QueueRefresh(force)
    if refreshQueued and S.Time() - refreshQueued < 1 then
        if force then refreshForce = true end
        return
    end
    -- A new pass (or one whose timer was lost) starts from this request alone.
    refreshQueued, refreshForce = S.Time(), force and true or false
    if not S.Call('page refresh timer', C_Timer and C_Timer.After, 0, RunRefresh) then RunRefresh() end
end
ns.QueueOptionsRefresh = QueueRefresh
-- Rows appear or disappear (lists, the spec and phase header, the Hunter model rows): rebuild the page.
local function Rebuild(change)
    if change ~= false then ns.Changed() end
    QueueRefresh(true)
end
local RefreshPreview
-- Soft apply: the same rows, new values. Ellesmere re-evaluates every disabled() and value in place,
-- so a slider drag or swatch pick never tears the page down.
-- A slider drag or swatch pick fires many times a second: the preview follows at once, and the full
-- change (rescoring, profile write, event set) runs once, 0.15 s after the last tick.
local softQueued=nil -- time queued; expires so a lost timer never blocks settings
local function Settle()
    softQueued=nil
    -- 'setting': values only, so the cached page stays and refreshes in place (no rebuild on revisit).
    ns.Changed('setting')
    if ns.RefreshMarkers then ns.RefreshMarkers() end
    QueueRefresh(false)
end
local function Apply(soft)
    if RefreshPreview then RefreshPreview() end
    if soft then
        -- The profile copy is written at once (cheap): a profile switch or copy inside the settle
        -- window must carry the new value, not the last settled one (options stress, 0.5.6).
        if ns.StoreProfile then ns.StoreProfile() end
        if not (softQueued and S.Time()-softQueued<1) then
            softQueued=S.Time()
            if not S.Call('settings timer',C_Timer and C_Timer.After,0.15,Settle) then Settle() end
        end
        return
    end
    Settle()
end
-- Ellesmere calls cfg.disabled() as a function: every gate below is a function, never a boolean.
local function Needs(...)
    local keys={...}
    return function() local c=C();for i=1,#keys do if not c[keys[i]] then return true end end;return false end
end
-- Looks (0.6.0, E24): pop-up card, marker and text color settings. Their setters never rescore, rescan
-- the bags or re-register events: the page preview, the shown cards and the drawn marks repaint in place
-- and the profile copy is written. A look that greys another control ('page': a marker style greys the
-- icon rows, Title Color and Border Size grey their swatches) also refreshes the page in place, once it
-- settles.
local LOOK_KEYS = {markerStyle = 'page', greedMarkerStyle = 'page', markerSize = true, markerOpacity = true, markerPosition = true,
    markerOffsetX = true, markerOffsetY = true, popDuration = true, popScale = true, popAlpha = true, popStrata = true, popWidth = true,
    popSpacing = true, popMax = true, popBorderStyle = true, popBorderSize = 'page', popBgAlpha = true, popTitleSize = true,
    popNameSize = true, popBodySize = true, popTextOutline = true, popTitleColour = 'page', popPushedType = true,
    popHighlightType = true, popFeelClass = 'page', popFeelBorder = true,
    -- GEAR-NEW-1 5.4.1: the planner panel's look restyles the panel and the page preview in place.
    plannerWidth = true, plannerBorderSize = 'page', plannerBgAlpha = true, plannerTextSize = true,
    -- Amendment D GN1DR-10: Character Slot Buttons shows or hides the glyphs in place.
    plannerSlotButtons = true,
    -- Amendment E E1: Slot Button Look restyles the glyphs in place.
    plannerSlotLook = true}
ns.OPTIONS_LOOK_KEYS = LOOK_KEYS
-- The page refresh a greying look asks for, once per burst (the core's coalescer, F4.RF-CORESVC).
local function LookRefresh() QueueRefresh(false) end
local function ApplyLook(page)
    if RefreshPreview then RefreshPreview() end
    if ns.RepaintMarkers then ns.RepaintMarkers() end
    if ns.StoreProfile then ns.StoreProfile() end
    if page then ns.Coalesce('look refresh', LookRefresh, 0.15) end
end
ns.OptionsApplyLook = ApplyLook
-- One setter tail for every row: a look restyles, anything else is a behaviour change.
local function Set(key, soft)
    local look = LOOK_KEYS[key]
    if look then ApplyLook(look == 'page') else Apply(soft) end
end
local function Toggle(text, key, tooltip, off, offTip)
    return {type = 'toggle', text = text, tooltip = tooltip, disabled = off, disabledTooltip = off and offTip or nil,
        getValue = function() return C()[key] == true end,
        setValue = function(v) C()[key] = v and true or false; Set(key) end}
end
-- The status line refreshes itself (below), so these toggles no longer rebuild the page.
local HardToggle = Toggle
local function Slider(text,key,min,max,step,tooltip,percent,off,offTip)
    return {type='slider',text=text,tooltip=tooltip,min=min,max=max,step=step,disabled=off,disabledTooltip=off and offTip or nil,
        getValue=function() local v=C()[key];if not S.Number(v) then v=ns.CHAR_DEFAULTS[key] end;return percent and math.floor(v*100+0.5) or v end,
        setValue=function(v)
            if not S.Number(v) then return end
            v=math.max(min,math.min(max,v))
            C()[key]=percent and v/100 or v;Set(key,true)
        end}
end
local function Drop(text,key,values,order,tooltip,off,offTip)
    return {type='dropdown',text=text,values=values,order=order,tooltip=tooltip,disabled=off,disabledTooltip=off and offTip or nil,
        getValue=function() return C()[key] end,
        setValue=function(v) if values[v] then C()[key]=v;if key=='ratingUnits' then ns.Items.Invalidate() end;Set(key) end end}
end
-- One swatch of a multiSwatch half (F4, Ellesmere's native shape: colors sit on the row they color).
-- A text color token (review G12): tooltip, status and pop-up text.
local function TextSwatch(key, tooltip)
    return {tooltip = tooltip, hasAlpha = false,
        getValue = function() local r, g, b = ns.Colour(key); return r, g, b, 1 end,
        setValue = function(r, g, b)
            if not (S.Number(r) and S.Number(g) and S.Number(b)) then return end
            C().textColours[key] = {math.max(0, math.min(1, r)), math.max(0, math.min(1, g)), math.max(0, math.min(1, b))}
            ApplyLook() -- the tooltip memo keeps tokens, so the next tooltip and the shown cards follow
        end}
end

-- Hidden while disabled (ELLESMERE_UI_SYSTEMS 2.8, coverage matrix #11): the builder skips a master's
-- dependants while it is off, and the master's setter rebuilds the page only when pred() flips.
-- Ellesmere's own DependentSetValue when present; else the same rule through our coalesced refresh.
local function Gate(cfg, pred)
    local set = cfg.setValue
    if type(EUI.DependentSetValue) == 'function' then
        local ok, wrapped = S.Call('dependent row', EUI.DependentSetValue, pred, set)
        if ok and type(wrapped) == 'function' then cfg.setValue = wrapped; return cfg end
    end
    cfg.setValue = function(...)
        local before = pred() and true or false
        set(...)
        if (pred() and true or false) ~= before then QueueRefresh(true) end
    end
    return cfg
end
ns.OptionsGate = Gate
-- A section Reset (coverage matrix #15; G-NEW-34 and GEAR-NEW-4): asks first through Ellesmere's confirm popup, then
-- puts the section's own tuning back to its defaults and rebuilds (rows may appear or disappear). It keeps every
-- switch that turns a feature, an automatic action or a shown element on or off, every limit on what an automatic
-- action may act on (G34R-9: a section Reset never widens what Gear does by itself) and every position. It sits
-- alone on its section's last row (N34); a section of switches and limits only has none.
-- look: the section holds only looks, so the reset restyles in place instead of rescoring (E24).
-- keeps: the labels of the rows it leaves as they are (cfg.resetKeeps, read by the tests).
-- title: the confirm title when the button does not read "Reset <Section>" (Unlock All, N34).
local function ResetRow(text, buttonText, tooltip, reset, look, keeps, title)
    return {type = 'labeledButton', text = text, buttonText = buttonText, tooltip = tooltip, sectionReset = true, resetKeeps = keeps,
        onClick = function()
            local function Do() reset(); if look then ApplyLook(true) else Apply() end; QueueRefresh(true) end
            if type(EUI.ShowConfirmPopup) == 'function' then
                EUI:ShowConfirmPopup({title = title or buttonText, message = tooltip .. '\n\nReset these settings?',
                    confirmText = 'Reset', cancelText = 'Cancel', onConfirm = Do})
            else Do() end
        end}
end
-- Defaults as a new character gets them (0.6.0: preferred defaults and the marker style, ns.DefaultFor).
local function ResetKeys(keys) local c = C(); for _, key in ipairs(keys) do if ns.CHAR_DEFAULTS[key] ~= nil then c[key] = ns.DefaultFor(key) end end end
ns.OptionsResetKeys = ResetKeys

local function Header(W, parent, text, y)
    local _, h = W:SectionHeader(parent, text, y)
    return y - h
end
-- Buttons fit their text (ELLESMERE_UI_SYSTEMS D7): our own measure in Ellesmere's button font
-- (Expressway 13), within half a row.
local measure
local function MeasureText(text)
    if not measure and CreateFrame and UIParent then
        local frame = S.Read(CreateFrame, 'Frame', nil, UIParent)
        local fs = frame and type(frame.CreateFontString) == 'function' and S.Read(frame.CreateFontString, frame, nil, 'OVERLAY')
        if fs and type(fs.SetFont) == 'function' and S.Call('measure font', fs.SetFont, fs, EUI.EXPRESSWAY or 'Fonts\\FRIZQT__.TTF', 13, '') then
            S.Call('measure hide', frame.Hide, frame); measure = fs
        else measure = false end
    end
    if measure then
        S.Call('measure text', measure.SetText, measure, text)
        local w = S.Read(measure.GetStringWidth, measure)
        if S.Number(w) and w > 0 then return w end
    end
    return #text * 7 -- no font to measure with (tests, or a client without the font): estimate
end
local function ButtonWidth(cfg)
    if type(cfg) ~= 'table' or cfg.width ~= nil then return end
    local text = cfg.type == 'button' and cfg.text or cfg.type == 'labeledButton' and cfg.buttonText
    if type(text) ~= 'string' then return end
    local width = math.ceil(MeasureText(text)) + 32
    if width > 180 then cfg.width = math.min(width, 300) end
end
ns.OptionsButtonWidth = ButtonWidth
local function Row(W, parent, y, left, right)
    ButtonWidth(left); ButtonWidth(right)
    local row, h = W:DualRow(parent, y, left, right or EUI.BlankRowCfg())
    return y - h, row
end
local function Spacer(W, parent, y)
    if not W.Spacer then return y end
    local _, h = W:Spacer(parent, y, 20)
    return y - (h or 20)
end
-- Rows from the configs present, two per row (0.6.0, E16): a hidden (nil) config never leaves a half-empty
-- row in the middle of a section; only a lone last config pairs with Ellesmere's blank half.
local function Rows(W, parent, y, ...)
    local present = {}
    for i = 1, select('#', ...) do local cfg = select(i, ...); if cfg then present[#present + 1] = cfg end end
    for i = 1, #present, 2 do y = Row(W, parent, y, present[i], present[i + 1]) end
    return y
end
ns.OptionsRows = Rows
-- A link to an Ellesmere setting (0.6.0, E1): Ellesmere's own link row (its label and Open Settings
-- button, BuildLinkRow) when it has one, else a button row that opens the same page.
local function LinkRow(W, parent, y, text, module, page, section, highlight, tooltip)
    if type(EUI.BuildLinkRow) == 'function' and not (EUI.IsSearchPrebuild and EUI.IsSearchPrebuild()) then
        local ok, ny = S.Call('link row', EUI.BuildLinkRow, parent, y, text, module, page, section, highlight)
        if ok and S.Number(ny) then return ny end
    end
    return Row(W, parent, y, {type = 'labeledButton', text = text, buttonText = 'Open Settings', tooltip = tooltip, link = module,
        onClick = function()
            if EUI.NavigateToElementSettings then S.Call('open link', EUI.NavigateToElementSettings, EUI, module, page, section, nil, highlight) end
        end})
end
-- Calls obj:method(...) when the object has it (our own frames and font strings; mocks may lack some).
local function Try(obj, method, ...)
    if type(obj) == 'table' and type(obj[method]) == 'function' then pcall(obj[method], obj, ...) end
end
-- A status or note block on one full-width row (G16, 0.5.9; blocks 0.5.10). Ellesmere's half-row labels
-- are one line and only clamp against a control, so a long label ran under the other half's label. Here
-- our own font string spans the whole row (no centre divider: Ellesmere's DualRow is full width without
-- a right-hand config) and wraps. text may be a string, a list of lines drawn together in one block that
-- grows to fit them (player 2026-10-07: one row per line read as empty rows), or a function: the text then
-- follows every page refresh (Ellesmere's public RegisterWidgetRefresh). The search pre-build, tests and
-- builds without MakeFont get a plain label with the text. The tooltip shows on hover over the text.
local NOTE_LINE_H, NOTE_PAD = 18, 16
local function NoteRow(W, parent, y, text, tooltip)
    if type(text) == 'table' then text = table.concat(text, '\n') end
    local get = type(text) == 'function' and text or function() return text end
    local live = EUI.MakeFont and not (EUI.IsSearchPrebuild and EUI.IsSearchPrebuild())
        and (type(text) ~= 'function' or EUI.RegisterWidgetRefresh)
    local first = get()
    local lines = 1
    if type(first) == 'string' then for _ in first:gmatch('\n') do lines = lines + 1 end end
    local cfg = {type = 'label', text = live and '' or (type(first) == 'string' and first:gsub('\n', ' ') or first), tooltip = tooltip}
    local row, h = W:DualRow(parent, y, cfg, nil)
    h = h or 50
    if not (live and row) then return y - h end
    local fs = S.Read(EUI.MakeFont, row, 14, nil, 1, 1, 1)
    if not fs then return y - h end
    -- A block of several lines grows to fit them; one line keeps Ellesmere's row height.
    local tall = lines > 1 and math.max(h, lines * NOTE_LINE_H + NOTE_PAD * 2) or h
    if tall > h then Try(row, 'SetHeight', tall); h = tall end
    Try(fs, 'SetPoint', 'LEFT', row, 'LEFT', 20, 0)
    Try(fs, 'SetPoint', 'RIGHT', row, 'RIGHT', -20, 0)
    Try(fs, 'SetJustifyH', 'LEFT'); Try(fs, 'SetWordWrap', true); Try(fs, 'SetMaxLines', lines * 2)
    Try(fs, 'SetSpacing', 4)
    local function Update() S.Call('note text', fs.SetText, fs, get()) end
    Update()
    if type(text) == 'function' then EUI.RegisterWidgetRefresh(Update) end
    if tooltip and CreateFrame and EUI.ShowWidgetTooltip then
        local hit = S.Read(CreateFrame, 'Frame', nil, row)
        if hit then
            Try(hit, 'SetAllPoints', fs); Try(hit, 'SetMouseMotionEnabled', true)
            Try(hit, 'SetScript', 'OnEnter', function(self) EUI.ShowWidgetTooltip(self, tooltip) end)
            Try(hit, 'SetScript', 'OnLeave', function() if EUI.HideWidgetTooltip then EUI.HideWidgetTooltip() end end)
        end
    end
    return y - h
end
ns.OptionsNoteRow = NoteRow

-- Blizzard's own quality colours (ITEM_QUALITY_COLORS); the fallbacks are the same hex values.
local RARITIES = {}
local rarityNames = {'Poor (Gray)', 'Common (White)', 'Uncommon (Green)', 'Rare (Blue)', 'Epic (Purple)', 'Legendary (Orange)'}
local rarityColours = {'9d9d9d', 'ffffff', '1eff00', '0070dd', 'a335ee', 'ff8000'}
local RARITY_ORDER = {0, 1, 2, 3, 4, 5}
for quality = 0, 5 do
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    local hex = c and type(c.hex) == 'string' and c.hex or ('|cff' .. rarityColours[quality + 1])
    RARITIES[quality] = hex .. rarityNames[quality + 1] .. '|r'
end

-- One line that says what Gear will do right now, in the state's own colour (green acting, gold marks only).
-- Colours are tokens (review G12); the spec in use follows the state (review G1).
local function WeightsText()
    local name, how = ns.Weights.SpecLabel()
    local model = ns.HunterModel and ns.HunterModel.Active() and ', Hunter Model' or ''
    return ('  %sWeights: %s (%s)%s|r'):format(ns.ColourCode('muted'), name, how, model)
end
ns.StatusWeightsText = WeightsText
local function StatusText()
    local c = C()
    local acting = {}
    if c.autoEquip then acting[#acting + 1] = 'equips upgrades' end
    if c.autoQuest then acting[#acting + 1] = 'picks quest rewards' end
    if c.autoRoll then acting[#acting + 1] = 'rolls on loot' end
    local caution = ns.ColourCode('caution')
    local text
    if ns.AutoGearActive() then text = caution .. 'Marks only: AutoGear is enabled|r'
    elseif #acting == 0 then text = caution .. 'Marks only: every automatic action is off|r'
    elseif ns.LevellingCapped() then text = caution .. ('Marks only: level %d (Leveling Mode)|r'):format(ns.MAX_LEVEL)
    -- SC6G-4: ForeverGear's scores never drive an automatic action, so with it scoring Gear only marks.
    elseif ns.Engine.UsesForeverGear() then text = caution .. 'Marks only: ForeverGear scores your gear|r'
    else text = ns.ColourCode('upgrade') .. 'Active: ' .. table.concat(acting, ', ') .. '|r' end
    return text .. WeightsText()
end
ns.StatusText = StatusText

local function AutomationPage(W, parent, y)
    local equipOff = Needs('autoEquip')
    -- The status line updates itself on every page refresh (ELLESMERE_UI_SYSTEMS D10), on a full-width
    -- row of its own (G16, 0.5.9).
    y = NoteRow(W, parent, y, StatusText, 'What Gear does by itself right now, and the weights it scores with.')
    -- Dependants are hidden while their master is off (Ellesmere's DependentSetValue gate, 0.5.6), not dimmed.
    local c0 = C()
    y = Header(W, parent, 'AUTOMATIC ACTIONS', y)
    y = Row(W, parent, y,
        Gate(HardToggle('Auto-Equip Upgrades', 'autoEquip', 'Equips better gear from your bags out of combat. Off: upgrades are only marked.'),
            function() return C().autoEquip end),
        -- E1 (0.6.0): only a choice between two or more rewards; Ellesmere's Auto Turn In owns the rest.
        HardToggle('Auto-Pick Quest Rewards', 'autoQuest', 'When a quest offers two or more rewards, takes the best upgrade, or the highest vendor value when nothing is an upgrade. A quest with one reward is only marked: Auto Turn In Quests in Ellesmere\'s Quest Tracker, or you, hands it in. Choices that include non-gear items, gear that is an upgrade once you reach its level or for a slot you locked, and a vendor choice with no single highest value stay yours. Hold Shift as the reward window opens to choose yourself.'))
    y = Row(W, parent, y,
        Gate(HardToggle('Auto-Roll on Loot', 'autoRoll', 'Need on upgrades you may Need on, Greed on other gear. Gear that is an upgrade at a later level, or for a locked slot, is your roll. Non-gear loot is your roll unless Non-Gear Loot Rolls says otherwise.'),
            function() return C().autoRoll end),
        HardToggle('Leveling Mode', 'levellingOnly', 'Automatic actions run only at levels 1-59. From level 60 Gear only marks, and stops listening to bag and loot events.'))
    -- Gaps list G-1 (0.5.7, off): banked gear counts as owned; it is never equipped from the bank.
    -- E18 (0.6.0): Chat Messages reports every automatic action, so it sits here (it was under LOOT ROLLS).
    y = Row(W, parent, y, Toggle('Count Banked Gear', 'bankBaseline', 'Gear remembers the gear in your bank each time you open it and counts it as gear you own: a quest reward or loot roll that is no better than something banked is not an upgrade, and /fhkgear scan lists banked upgrades. Gear never equips from your bank. Off: only your bags count, and the bank is not read.'),
        Toggle('Chat Messages', 'chat', 'A chat line for each automatic action that shows no pop-up card. With Action Pop-Ups on, the card replaces the chat line.'))
    if c0.autoEquip then
        y = Row(W, parent, y,
            Toggle('Auto-Equip Empty Bag Upgrades','autoBags','Allows empty bag and suitable quiver upgrades. Occupied bags remain manual.',equipOff,'Auto-Equip Upgrades'),
            Toggle('Auto-Equip Better Ammo','autoAmmo','Puts the best usable arrows or bullets for your ranged weapon in the ammo slot, including a higher tier the moment you reach its level.',equipOff,'Auto-Equip Upgrades'))
    end
    y = LinkRow(W, parent, y, 'Auto Turn In Quests (Quest Tracker)', 'EllesmereUIQuestTracker', 'Quest Tracker', 'EXTRAS', 'Auto Turn In Quests',
        'Opens Ellesmere\'s Quest Tracker. Its Auto Turn In Quests hands in quests with one reward; Gear picks only between two or more.')
    -- Rarity caps (G18, 0.5.9): two caps, each for its own items, for auto-equip and Auto-Roll's Need alike
    -- (ns.AutoEquipAllowed). The old Rarity Cap: Bind on Equip Only toggle is gone: Auto-Equip Up To now
    -- covers soulbound gear, and Bind on Equip Up To alone covers bind-on-equip gear.
    -- No section Reset (G-NEW-34, G34R-9): every row is a switch or a limit on what an automatic action may act on,
    -- and returning a cap to its default could make Gear equip or Need more.
    if c0.autoEquip or c0.autoRoll then
        local capOff = function() local c = C(); return not (c.autoEquip or c.autoRoll) end
        local capTip = 'Auto-Equip Upgrades or Auto-Roll on Loot'
        y = Spacer(W, parent, y)
        y = Header(W, parent, 'RARITY CAPS', y)
        y = Row(W, parent, y,
            {type = 'dropdown', text = 'Auto-Equip Up To', values = RARITIES, order = RARITY_ORDER,
                tooltip = 'Gear that is already soulbound, binds on pickup or never binds (quest rewards, dungeon drops) is equipped, and Needed by Auto-Roll, at this rarity and below. Rarer upgrades are still marked. Bind-on-equip gear uses Bind on Equip Up To instead.',
                disabled = capOff, disabledTooltip = capTip,
                getValue = function() return C().autoEquipMaxQuality end,
                setValue = function(v)
                    if type(v) == 'number' and RARITIES[v] then C().autoEquipMaxQuality = v; Apply() end
                end},
            Gate(Toggle('Auto-Equip Bind on Equip Items', 'equipBoE', 'On: bind-on-equip upgrades are equipped, and Needed by Auto-Roll, up to Bind on Equip Up To. Equipping one makes it soulbound. Off: they stay in your bags, marked, to sell or trade.', capOff, capTip),
                function() return C().equipBoE end))
        if c0.equipBoE then
            local bindOff = Needs('autoEquip', 'equipBoE')
            -- E16 (0.6.0): the prompt row is always built (greyed without Auto-Equip), so the row is never half empty.
            y = Row(W, parent, y,
                {type = 'dropdown', text = 'Bind on Equip Up To', values = RARITIES, order = RARITY_ORDER,
                    tooltip = 'Bind-on-equip upgrades are equipped, and Needed, only at this rarity and below; rarer ones stay in your bags, marked, to sell or trade. This is the only cap for bind-on-equip gear: Auto-Equip Up To does not apply to it.',
                    disabled = function() return capOff() or not C().equipBoE end, disabledTooltip = 'Auto-Equip Bind on Equip Items',
                    getValue = function() return C().equipBoEMaxQuality end,
                    setValue = function(v) if type(v) == 'number' and RARITIES[v] then C().equipBoEMaxQuality = v; Apply() end end},
                -- Greyed with the reason once Forever blocked the accept this session (2026-10-11 bind fix).
                Toggle('Auto-Confirm Bind Prompt', 'confirmEquipBinds', 'Accepts the bind prompt, but only for the item Gear is equipping. Off: the prompt waits for you.',
                    function() return bindOff() or ns.Actions.BindBlocked() end,
                    ns.Actions.BindBlocked() and 'Forever letting addons accept the bind prompt (blocked this session: accept it yourself)' or 'Auto-Equip Upgrades and Auto-Equip Bind on Equip Items'))
        end
    end
    -- The pop-up cards have their own page (0.5.6): toggles, look, live preview and Reset.
    -- LOOT ROLLS only while Auto-Roll is on (its master sits in AUTOMATIC ACTIONS).
    if c0.autoRoll then
        y = Spacer(W, parent, y)
        local rollOff = Needs('autoRoll')
        y=Header(W,parent,'LOOT ROLLS',y)
        y=Row(W,parent,y,Gate(Toggle('Need on Upgrades','rollNeedUpgrades','Auto-Roll chooses Need only for supported upgrades. Off: upgrades remain a manual choice.',rollOff,'Auto-Roll on Loot'),
                function() return C().rollNeedUpgrades end),
            Toggle('Greed on Other Loot','rollGreedOthers','Auto-Roll chooses Greed only when the roll permits it. Off: other loot remains a manual choice.',rollOff,'Auto-Roll on Loot'))
        -- Roll etiquette (review G2): each rule off by default; a blocked upgrade is Greed, or yours to roll.
        local needOff = Needs('autoRoll', 'rollNeedUpgrades')
        local armor = ns.Engine.ArmorType and ns.Engine.ArmorType()
        local main = ns.Engine.MainStat and ns.Engine.MainStat()
        -- E16 (0.6.0): Non-Gear Up To is always built beside its dropdown, greyed while Player Roll is chosen.
        y=Row(W,parent,y,Drop('Non-Gear Loot Rolls','rollNonGear',{player='Player Roll',greed='Greed',need='Need'},{'player','greed','need'},
                'Loot that is not gear (cloth, reagents, food). Player Roll (default): every non-gear roll is yours. Greed or Need: rolled for you up to Non-Gear Up To; Need only where the roll allows it. Mounts, pets, recipes, quest items and keys are always your roll.',rollOff,'Auto-Roll on Loot'),
            {type='dropdown',text='Non-Gear Up To',values=RARITIES,order=RARITY_ORDER,
                tooltip='Non-gear loot of this rarity and below is rolled for you; rarer loot is your roll.',
                disabled=function() local c=C();return not c.autoRoll or c.rollNonGear=='player' end,disabledTooltip='Non-Gear Loot Rolls: Greed or Need',
                getValue=function() return C().rollNonGearMaxQuality end,
                setValue=function(v) if type(v)=='number' and RARITIES[v] then C().rollNonGearMaxQuality=v;Apply() end end})
        local need = c0.rollNeedUpgrades
        y=Rows(W,parent,y,
            need and Slider('Minimum Need Gain','rollMinGain',0,50,1,'Need only when the upgrade adds at least this percent to the score of the item it replaces. 0: any gain. Smaller upgrades are Greed (with Greed on Other Loot) or left to you. Filling an empty slot always counts.',false,needOff,'Need on Upgrades') or nil,
            -- Review R4-2 and R4-4: both off by default.
            need and Slider('Need Upgrades Levels Ahead','rollNeedLevelsAhead',0,5,1,'Gear that becomes an upgrade at a level you have not reached is your roll. Above 0: Need it when you are at most this many levels short and every other Need rule allows it. Gear never Greeds such an item.',false,needOff,'Need on Upgrades') or nil,
            need and Toggle('Need Only My Armor Type','rollNeedArmorType',('Need only on cloth, leather, mail or plate you are meant to wear (yours now: %s). Hunters and Shamans wear Mail from 40, Warriors and Paladins Plate from 40. Cloaks, jewelry and weapons are not affected.'):format(armor and ns.Engine.ARMOR_NAMES[armor] or 'unknown'),needOff,'Need on Upgrades') or nil,
            need and Toggle('Need Only My Main Stat','rollNeedMainStat',('Need only on gear that has your main stat (now %s), or no Strength, Agility or Intellect at all.'):format(main or 'unknown'),needOff,'Need on Upgrades') or nil,
            need and Toggle('Need Only My Weapons','rollNeedOwnWeapons','Bows, guns and crossbows are Needed only by Hunters, and Hunters Need melee weapons only as Survival. Wands and thrown weapons are not affected. Ruled-out upgrades are Greed (with Greed on Other Loot) or left to you. Bags are always Greed.',needOff,'Need on Upgrades') or nil,
            Toggle('Auto-Confirm Roll Prompt','confirmLootRolls','Accepts the bind prompt only for a Need or Greed roll Gear made. Off: confirm it yourself.',rollOff,'Auto-Roll on Loot'))
        -- G-NEW-34 (G34R-9): the section Reset returns only what cannot make Gear roll on more loot. Every switch and
        -- every limit that narrows Need or Greed is kept; with Need on Upgrades off the section has nothing else, so no Reset.
        if need then
            y=Row(W,parent,y,ResetRow('Loot Roll Limits','Reset Loot Rolls','Returns Need Upgrades Levels Ahead to 0. Need on Upgrades, Greed on Other Loot, Non-Gear Loot Rolls, Non-Gear Up To, Minimum Need Gain, the three Need Only rules and Auto-Confirm Roll Prompt stay as they are, so a Reset never makes Gear roll on more loot.',
                function() ResetKeys({'rollNeedLevelsAhead'}) end,false,
                {'Need on Upgrades','Greed on Other Loot','Non-Gear Loot Rolls','Non-Gear Up To','Minimum Need Gain','Need Only My Armor Type','Need Only My Main Stat','Need Only My Weapons','Auto-Confirm Roll Prompt'}))
        end
    end
    if ns.AutoGearActive() then
        y = Spacer(W, parent, y)
        y = Header(W, parent, 'AUTOGEAR', y)
        local copied = ns.Account().migrationSummary
        local copiedText = S.Table(copied) and S.Number(copied.scales) and S.Number(copied.locks)
            and (' Gear copied %d of its weight scales; %d slot locks wait in Equipment Rules.'):format(copied.scales, copied.locks) or ''
        y = Row(W, parent, y, {type = 'labeledButton', text = 'AutoGear is enabled, so Gear only marks', buttonText = 'Disable AutoGear',
            tooltip = 'Turns AutoGear off for this character and reloads.' .. copiedText,
            onClick = function()
                -- Review G10: say what AutoGear was doing and which Gear toggle takes over.
                local lines = ns.AutoGearSummary()
                local message = 'Gear replaces AutoGear. Disable AutoGear and reload?\n\n' ..
                    (#lines > 0 and table.concat(lines, '\n') or 'AutoGear has no automatic actions on for this character.') ..
                    '\n\nGear keeps its own settings; nothing is switched on for you.'
                EUI:ShowConfirmPopup({title = 'Disable AutoGear', message = message,
                    confirmText = 'Disable and Reload', cancelText = 'Cancel', reload = true,
                    onConfirm = function()
                        local disable = C_AddOns and C_AddOns.DisableAddOn or _G.DisableAddOn
                        local guid=S.Read(UnitGUID,'player')
                        if not S.Text(guid) then ns.Say('Could not identify this character. Disable AutoGear in AddOns.',true);return end
                        S.Call('disable AutoGear',disable,'AutoGear',guid)
                    end})
            end})
    end
    return y
end

-- Pop-Ups page (0.5.6, coverage matrix gap 18): the cards get Ellesmere's full control set. Every
-- default is the 0.5.5 look. Colors are swatches on Ellesmere's own multiSwatch rows (0.6.0, F4); hand-built
-- inline swatches and cogs would need Ellesmere's private row regions, which Gear never reads (review R4-7).
-- One Reset per section (G-NEW-34 s5.4): each returns its own keys. None touches the two pop-up switches or the
-- card position (Unlock Mode, N34); Gear's module Reset returns both (Q3, N33).
local POPUP_LAYOUT_KEYS = {'popScale', 'popAlpha', 'popWidth', 'popSpacing', 'popStrata', 'popMax'}
local POPUP_DISPLAY_KEYS = {'popBorderStyle', 'popBorderSize', 'popBgAlpha'}
local POPUP_TEXT_KEYS = {'popTitleSize', 'popNameSize', 'popBodySize', 'popTextOutline', 'popTitleColour'}
local POPUP_BUTTON_KEYS = {'popPushedType', 'popHighlightType', 'popFeelClass', 'popFeelBorder'}
-- The text color tokens shown on the Pop-Ups page (E14); Reset Card Text returns them too.
local POPUP_TEXT_COLOURS = {'greed', 'gain', 'loss'}
local function ClearPopColours(parts) local t = C().popColours; for _, part in ipairs(parts) do t[part] = nil end end
local STRATA_VALUES = {BACKGROUND = 'Background', LOW = 'Low', MEDIUM = 'Medium', HIGH = 'High', DIALOG = 'Dialog',
    FULLSCREEN = 'Fullscreen', FULLSCREEN_DIALOG = 'Fullscreen Dialog', TOOLTIP = 'Tooltip'}
local STRATA_ORDER = {'BACKGROUND', 'LOW', 'MEDIUM', 'HIGH', 'DIALOG', 'FULLSCREEN', 'FULLSCREEN_DIALOG', 'TOOLTIP'}
local OUTLINES = {none = 'None', outline = 'Outline', thick = 'Thick Outline', shadow = 'Shadow'}
local TITLE_COLOURS = {accent = 'Accent', class = 'Class Color', custom = 'Custom'}
local LOCAL_FEEL = ns.Notify.FEEL_TYPES
local function PopColour(part, text, tooltip, hasAlpha, off, offTip, offState)
    return {type = 'colorpicker', text = text, tooltip = tooltip, hasAlpha = hasAlpha,
        disabled = off, disabledTooltip = off and offTip or nil, requireState = off and offState or nil,
        getValue = function() return ns.Notify.Colour(part) end,
        setValue = function(r, g, b, a)
            if not (S.Number(r) and S.Number(g) and S.Number(b)) then return end
            local function U(v) return math.max(0, math.min(1, v)) end
            C().popColours[part] = {U(r), U(g), U(b), hasAlpha and S.Number(a) and U(a) or nil}
            ApplyLook()
        end}
end
-- The same pop-up color as one swatch of a multiSwatch half (F4), with its own grey-out rule.
local function PopSwatch(part, tooltip, hasAlpha, off, offTip)
    local cfg = PopColour(part, nil, tooltip, hasAlpha)
    cfg.type, cfg.text, cfg.disabled, cfg.disabledTooltip = nil, nil, off, off and offTip or nil
    return cfg
end
-- Ellesmere's border list (solid, glow, shadow, textured and SharedMedia borders) when it has one.
local function BorderStyles()
    local values, order
    if type(EUI.GetBorderTextureDropdown) == 'function' then
        local ok, v, o = S.Call('border styles', EUI.GetBorderTextureDropdown)
        if ok and S.Table(v) and S.Table(o) then values, order = v, o end
    end
    if not values then values, order = {solid = 'Solid'}, {'solid'} end
    if values.solid == nil then values.solid = 'Solid'; table.insert(order, 1, 'solid') end
    -- A saved style whose border is no longer installed stays selectable (it draws as solid).
    local current = C().popBorderStyle
    if S.Text(current) and values[current] == nil then values[current] = current; order[#order + 1] = current end
    return values, order
end
-- The preview eye (no public builder; the native 26 px eye from EYE_VISIBLE_ICON / EYE_INVISIBLE_ICON),
-- on our own row frame. Two cards stay up, restyling live, until the eye is clicked again, the row
-- hides (page or tab change, panel close, both pop-ups off) or the module is left.
local function PreviewEye(row)
    local N = ns.Notify
    local visible, invisible = EUI.EYE_VISIBLE_ICON, EUI.EYE_INVISIBLE_ICON
    if not (N and visible and invisible and type(row) == 'table' and CreateFrame) then return nil end
    local btn = CreateFrame('Button', nil, row)
    btn:SetSize(26, 26)
    btn:SetPoint('RIGHT', row, 'RIGHT', -20, 0)
    local level = S.Read(row.GetFrameLevel, row)
    if S.Number(level) then btn:SetFrameLevel(level + 5) end
    local tex = btn:CreateTexture(nil, 'OVERLAY'); tex:SetAllPoints()
    local function Paint()
        tex:SetTexture(N.PreviewShowing() and invisible or visible)
        btn:SetAlpha(S.Read(btn.IsMouseOver, btn) and 0.7 or 0.4)
    end
    btn:SetScript('OnClick', function() if N.PreviewShowing() then N.PreviewOff() else N.Preview(true) end; Paint() end)
    btn:SetScript('OnHide', function() N.PreviewOff(); Paint() end)
    btn:SetScript('OnEnter', function(self)
        self:SetAlpha(0.7)
        if EUI.ShowWidgetTooltip then EUI.ShowWidgetTooltip(self, 'Preview: two sample cards as set up now. Click again to hide them.') end
    end)
    btn:SetScript('OnLeave', function() if EUI.HideWidgetTooltip then EUI.HideWidgetTooltip() end; Paint() end)
    Paint()
    if EUI.RegisterWidgetRefresh then EUI.RegisterWidgetRefresh(Paint) end
    return btn
end
ns.OptionsPreviewEye = PreviewEye
local function PopUpsPage(W, parent, y)
    local c0 = C()
    local anyOn = function() local c = C(); return c.popActions or c.popFound end
    y = Header(W, parent, 'POP-UPS', y)
    y = Row(W, parent, y,
        Gate(Toggle('Action Pop-Ups', 'popActions', 'A card when Gear equips an item, picks a quest reward or rolls on loot.'), anyOn),
        Gate(Toggle('Upgrade Found Pop-Ups', 'popFound', 'A card with Equip and Never Equip when an upgrade lands in your bags that Gear leaves to you.'),
            function() return C().popFound end))
    -- While both pop-ups are off the section holds only its two switches: no Reset (G-NEW-34 s5.4).
    if not anyOn() then return y end
    local prebuild = EUI.IsSearchPrebuild and EUI.IsSearchPrebuild()
    local eye = EUI.EYE_VISIBLE_ICON and EUI.EYE_INVISIBLE_ICON and not prebuild
    -- preview: the eye's show and hide, in the companion's row-tool shape (documents the eye for checks).
    -- G34R-10: the cards move only in Unlock Mode, and the section Resets leave them where they are.
    local eyeSpec = {show = function() ns.Notify.Preview(true) end, hide = function() ns.Notify.PreviewOff() end}
    local moveTip = ' Move them in Ellesmere Unlock Mode (Gear Pop-Ups); the section Resets keep them where you put them.'
    local preview = eye and {type = 'label', text = 'Pop-Up Preview', preview = eyeSpec, tooltip = 'Shows two sample cards until you click the eye again.' .. moveTip}
        or {type = 'labeledButton', text = 'Pop-Up Preview', buttonText = 'Show', preview = eyeSpec, tooltip = 'Shows two sample cards.' .. moveTip,
            onClick = function() if ns.Notify then ns.Notify.Preview() end end}
    local previewRow
    y, previewRow = Row(W, parent, y, Slider('Pop-Up Duration', 'popDuration', 3, 30, 1, 'Seconds a card stays; hovering keeps it.'), preview)
    if eye then S.Call('preview eye', PreviewEye, previewRow) end
    y = Row(W, parent, y, ResetRow('Pop-Up Settings', 'Reset Pop-Ups', 'Returns Pop-Up Duration to its default. The pop-up switches and the card position stay.',
        function() ResetKeys({'popDuration'}) end, true, {'Action Pop-Ups', 'Upgrade Found Pop-Ups'}))
    y = Spacer(W, parent, y)
    y = Header(W, parent, 'LAYOUT', y)
    y = Row(W, parent, y,
        Slider('Card Scale', 'popScale', 50, 200, 5, 'Size of the cards, in percent. Their position stays where Unlock Mode put it.', true),
        Slider('Card Opacity', 'popAlpha', 10, 100, 5, 'How opaque the cards are, in percent. 100 is fully solid.', true))
    y = Row(W, parent, y,
        Slider('Card Width', 'popWidth', 240, 480, 10, 'Width of a card, in pixels. Longer item names fit on wider cards.'),
        Slider('Card Spacing', 'popSpacing', 0, 30, 1, 'Gap between stacked cards, in pixels.'))
    y = Row(W, parent, y,
        Drop('Frame Strata', 'popStrata', STRATA_VALUES, STRATA_ORDER, 'Which layer the cards draw on. Higher layers draw over more of the game interface.'),
        Slider('Max Cards', 'popMax', 1, 6, 1, 'Cards shown at once. A new card replaces the oldest when all are in use.'))
    y = Row(W, parent, y, ResetRow('Card Layout', 'Reset Card Layout', 'Returns card scale, opacity, width, spacing, strata and Max Cards to their defaults. The cards stay where you put them.',
        function() ResetKeys(POPUP_LAYOUT_KEYS) end, true))
    y = Spacer(W, parent, y)
    y = Header(W, parent, 'DISPLAY', y)
    local styles, styleOrder = BorderStyles()
    y = Row(W, parent, y,
        Drop('Border Style', 'popBorderStyle', styles, styleOrder, 'The card border, from Ellesmere\'s border list. Solid is a plain pixel border.'),
        Slider('Border Size', 'popBorderSize', 0, 4, 1, 'Border thickness in pixels. 0 hides the border.'))
    -- F4 (0.6.0): the two colors are swatches on one half, beside the background opacity (no half-empty row).
    y = Row(W, parent, y,
        {type = 'multiSwatch', text = 'Colors', tooltip = 'The card border (with its opacity) and background colors.', swatches = {
            PopSwatch('border', 'Border Color', true, function() return C().popBorderSize == 0 end, 'This option requires a Border Size above 0.'),
            PopSwatch('bg', 'Background Color', false)}},
        Slider('Background Opacity', 'popBgAlpha', 0, 100, 5, 'How opaque the card background is, in percent.', true))
    y = Row(W, parent, y, ResetRow('Card Display', 'Reset Card Display', 'Returns the card border, background color and background opacity to their defaults.',
        function() ResetKeys(POPUP_DISPLAY_KEYS); ClearPopColours({'border', 'bg'}) end, true))
    y = Spacer(W, parent, y)
    y = Header(W, parent, 'TEXT', y)
    y = Row(W, parent, y,
        Slider('Title Text Size', 'popTitleSize', 6, 32, 1, 'Size of the card title (Equipped, Upgrade Found, Rolled Need).'),
        Slider('Item Name Text Size', 'popNameSize', 6, 32, 1, 'Size of the item name. It keeps its item quality color.'))
    y = Row(W, parent, y,
        Slider('Detail Text Size', 'popBodySize', 6, 32, 1, 'Size of the detail and stat change lines.'),
        Drop('Text Outline', 'popTextOutline', OUTLINES, {'none', 'outline', 'thick', 'shadow'}, 'The outline or shadow on every card text.'))
    -- E14, F4 (0.6.0): every card text color lives here, as swatches beside Title Color: the custom title
    -- (greyed unless Custom), the detail line, greed and vendor cards, and the stat gains and losses.
    y = Row(W, parent, y,
        Drop('Title Color', 'popTitleColour', TITLE_COLOURS, {'accent', 'class', 'custom'},
            'How the title and the side stripe are colored. Accent follows Ellesmere\'s accent (greed and vendor cards use the Greed and Vendor color); Custom uses the Title Custom Color swatch.'),
        {type = 'multiSwatch', text = 'Text Colors', tooltip = 'Card text colors: the custom title, the detail line, greed and vendor cards, stat gains and stat losses.', swatches = {
            PopSwatch('title', 'Title Custom Color: the title and side stripe with Title Color: Custom', false, function() return C().popTitleColour ~= 'custom' end, 'Title Color: Custom'),
            PopSwatch('body', 'Detail Text Color: gain, replaced item, weapon skill', false),
            TextSwatch('greed', 'Greed and Vendor Pop-Ups: cards for Greed rolls and best-vendor-value quest rewards'),
            TextSwatch('gain', 'Stat Gain: stats that go up on pop-up cards'),
            TextSwatch('loss', 'Stat Loss: stats that go down on pop-up cards')}})
    y = Row(W, parent, y, ResetRow('Card Text', 'Reset Card Text', 'Returns the card text sizes, outline, Title Color and every card text color to their defaults.',
        function()
            ResetKeys(POPUP_TEXT_KEYS); ClearPopColours({'title', 'body'})
            local t = C().textColours; for _, key in ipairs(POPUP_TEXT_COLOURS) do t[key] = nil end
        end, true))
    if c0.popFound then
        y = Spacer(W, parent, y)
        y = Header(W, parent, 'BUTTONS', y)
        local function Feel(text, key, tip)
            return {type = 'dropdown', text = text, values = LOCAL_FEEL, order = {0,1,2,3,4,5,6}, tooltip = tip,
                getValue = function() local v = C()[key]; return LOCAL_FEEL[v] and v or 6 end,
                setValue = function(v) if LOCAL_FEEL[v] then C()[key] = v; ApplyLook() end end}
        end
        y = Row(W, parent, y,
            Feel('Pushed Type', 'popPushedType', 'The overlay on Equip and Never Equip while you press one. Match Action Bars follows the Ellesmere action bars choice.'),
            Feel('Highlight Type', 'popHighlightType', 'The overlay on Equip and Never Equip while you hover one. None keeps the plain hover (the button brightens).'))
        y = Row(W, parent, y,
            -- B9R-11 (F4.B9R-11): Class Colored overrides this color, so it greys the swatch with the reason.
            PopColour('feel', 'Card Buttons Interactions Color', 'The color of the pushed and highlight overlays.', true,
                function() return C().popFeelClass == true end, 'Class Colored Card Buttons Interactions', 'disabled'),
            Toggle('Class Colored Card Buttons Interactions', 'popFeelClass', 'The overlays use your class color.'))
        local feelRow
        y, feelRow = Row(W, parent, y, Slider('Interactions Border Size', 'popFeelBorder', 1, 10, 1, 'Thickness of the Border pushed and highlight types, in pixels.'),
            eye and {type = 'label', text = 'Button Preview', preview = eyeSpec, tooltip = 'Shows the sample cards, Equip and Never Equip included, until you click the eye again.'}
                or {type = 'labeledButton', text = 'Button Preview', buttonText = 'Show', preview = eyeSpec, tooltip = 'Shows two sample cards, Equip and Never Equip included.',
                    onClick = function() if ns.Notify then ns.Notify.Preview() end end})
        if eye then S.Call('button preview eye', PreviewEye, feelRow) end
        y = Row(W, parent, y, ResetRow('Card Buttons', 'Reset Card Buttons', 'Returns the Equip and Never Equip button overlays, their color and border size to their defaults.',
            function() ResetKeys(POPUP_BUTTON_KEYS); ClearPopColours({'feel'}) end, true))
    end
    return y
end

local PHASES = {auto = 'By Level', levelling = 'Leveling', endgame = 'Endgame'}
local function Sources()
    local values, order = {auto = 'Automatic', weights = 'Stat Weights'}, {'auto', 'weights'}
    if ns.HunterModel and ns.HunterModel.Available() then values.hunter = 'Hunter Model (Live Stats)'; table.insert(order, 2, 'hunter') end
    if ns.Engine.ForeverGearAvailable() then
        values.forevergear = 'ForeverGear'
        order[#order + 1] = 'forevergear'
    elseif C().source=='forevergear' then
        values.unavailable='Unavailable (Manual)';order[#order+1]='unavailable'
    end
    return values, order
end
-- Every get and set reads the live settings (bug A1): a cached page outlives a profile switch, an
-- import, a level-up (phase) or a spec change, so nothing here keeps a settings table or weights from build time.
local function Live()
    local class, spec = ns.Weights.ClassSpec()
    return class, spec, ns.Weights.Phase(), ns.Weights.Current() or {}
end
ns.OptionsLiveWeights = Live
-- Weight Scale Import (GEAR-NEW-2 Pawn amendment, GN2AR-1 and GN2AR-3): every paste asks first, naming the Hunter
-- model when its live weights are in use (your own numbers switch it off for this spec and phase), and the chat
-- line names every stat the paste carried that Gear does not score.
function ns.OptionsImportWeights(text)
    local parsed, why, skipped = ns.Weights.Parse(text)
    if not parsed then ns.Say(why, true); return false end
    local liveClass, liveSpec, livePhase = Live()
    local current = ns.Weights.Current() or {}
    local pawn = S.Text(text) and text:find('Pawn:', 1, true) ~= nil
    local what = pawn and 'this Pawn scale' or 'these weights'
    local message = current.scale and ('Replace the Hunter model\'s live weights for %s (%s) with %s? Reset Weights returns to the model.'):format(liveSpec, livePhase, what)
        or ('Replace your %s (%s) weights with %s?'):format(liveSpec, livePhase, what)
    local function Do()
        local custom = ns.Weights.Custom(liveClass, liveSpec, livePhase, true)
        for k in pairs(custom) do custom[k] = nil end
        for k, v in pairs(parsed) do custom[k] = v end
        if skipped and #skipped > 0 then
            ns.Say(('Imported weights for %s (%s). Skipped, not scored by Gear: %s.'):format(liveSpec, livePhase, table.concat(skipped, ', ')), true)
        else ns.Say(('Imported weights for %s (%s).'):format(liveSpec, livePhase)) end
        Rebuild()
    end
    if type(EUI.ShowConfirmPopup) == 'function' then
        EUI:ShowConfirmPopup({title = 'Import Weights', message = message, confirmText = 'Import', cancelText = 'Cancel', onConfirm = Do})
    else Do() end
    return true
end
-- The Spec dropdown's "Detected" choice. Never '' as a dropdown key (bug A1).
local DETECTED = 'detected'
local function WeightsPage(W, parent, y)
    local _, class = UnitClass('player')
    local specs, order = {}, {DETECTED}
    specs[DETECTED] = 'Detected (' .. ns.Weights.DetectedSpec(class) .. ')'
    for _, spec in ipairs(ns.Weights.Specs(class)) do specs[spec] = spec; order[#order + 1] = spec end
    y = Header(W, parent, 'WEIGHTS IN USE', y)
    -- Review G9: Phase only switches your own weights; say so, and say when it changes nothing now.
    local inUse = select(2, ns.Weights.ClassSpec())
    local phaseTip = 'By Level: Leveling weights below the level on the right, Endgame from it. Phase switches only your own weights: the built-in weights and the Hunter model are the same in every phase.' ..
        (ns.Weights.HasCustomPhases(class or 'UNKNOWN', inUse) and '' or ' You have no weights of your own for this spec, so Phase has no effect now.')
    y = Row(W, parent, y,
        {type = 'dropdown', text = 'Spec', values = specs, order = order,
            tooltip = 'The spec whose weights score your gear. Detected follows your client specialization; pick one to fix it.',
            getValue = function() local own = C().spec; return own and specs[own] and own or DETECTED end,
            setValue = function(v) if v == DETECTED then C().spec = nil elseif specs[v] then C().spec = v else return end; Rebuild() end},
        {type = 'dropdown', text = 'Phase', values = PHASES, order = {'auto', 'levelling', 'endgame'},
            tooltip = phaseTip,
            getValue = function() return C().phase end, setValue = function(v) if PHASES[v] then C().phase = v; Rebuild() end end})
    local sources, sourceOrder = Sources()
    y = Row(W, parent, y,
        {type = 'dropdown', text = 'Score Source', values = sources, order = sourceOrder,
            -- Ellesmere calls disabledValues(key); a table raised before the choice was saved (bug A1).
            disabledValues=function(k) return k=='unavailable' end,
            tooltip = 'Automatic: the Hunter model for Hunters; otherwise ForeverGear at levels 1-20 when installed, only while every automatic action is off; then stat weights. ForeverGear scores only mark upgrades, so with Auto-Equip, Auto-Roll or Auto-Pick on, Automatic scores with stat weights.',
            getValue = function() return sources[C().source] and C().source or C().source=='forevergear' and 'unavailable' or 'weights' end,
            setValue = function(v) if sources[v] and v~='unavailable' then C().source = v; Rebuild() end end},
        -- E15 (0.6.0): the STAT WEIGHTS header names the phase; a level that flips it rebuilds the page.
        Gate({type = 'slider', text = 'Endgame From Level', min = 10, max = 60, step = 1,
            tooltip = 'With Phase set to By Level, Endgame weights apply from this level.',
            disabled = function() return C().phase ~= 'auto' end, disabledTooltip = 'Phase: By Level',
            getValue = function() return C().phaseLevel end,
            setValue = function(v) if S.Number(v) then C().phaseLevel = v; Apply(true) end end},
            function() return ns.Weights.Phase() == 'endgame' end))
    -- E17 (0.6.0): the section's own Reset. Spec and Score Source are kept (SC6G-1, G34R-9): Spec decides the weapon
    -- setups of Spec Default, and an unavailable Score Source keeps every automatic action manual, so returning either
    -- could let auto-equip, Need or Auto-Pick act on more items.
    y = Row(W, parent, y, ResetRow('Weights in Use', 'Reset Weights in Use', 'Returns Phase to By Level and Endgame From Level to 60. Spec, Score Source and your own weights stay as they are.',
        function() ResetKeys({'phase', 'phaseLevel'}) end, false, {'Spec', 'Score Source'}))
    local spec = select(2, ns.Weights.ClassSpec())
    local phase = ns.Weights.Phase()
    local weightTitle = ns.Engine.UsesForeverGear() and 'FALLBACK STAT WEIGHTS' or 'STAT WEIGHTS'
    y = Spacer(W, parent, y)
    y = Header(W, parent, ('%s: %s, %s'):format(weightTitle, spec:upper(), phase:upper()), y)
    local current = ns.Weights.Current() or {}
    if current.scale then
        -- A full-width note row (G16, 0.5.9): the sentence ran past its half of the row.
        y = NoteRow(W, parent, y, ns.ColourCode('upgrade') .. 'Hunter model in use:|r these weights follow your live stats. Typing a weight switches this spec and phase to your own numbers.',
            'The Hunter model prices each stat from your live character. Your own weights replace it for this spec and phase; Reset below returns to it.')
    end
    local function Input(stat)
        if not stat then return nil end
        return {type = 'input', text = ns.Weights.LABELS[stat] or stat, inputWidth = 70,
            tooltip = ('Score points per point of %s for this spec and phase. Typing a value makes these weights your own.'):format(ns.Weights.LABELS[stat] or stat),
            getValue = function() local _, _, _, live = Live(); return ('%.3g'):format(live[stat] or 0) end,
            setValue = function(text)
                local liveClass, liveSpec, livePhase, live = Live()
                -- The box commits on focus loss too (review GU3): unchanged text must not create custom weights.
                if text == ('%.3g'):format(live[stat] or 0) then return end
                local v = tonumber(text)
                if not S.Number(v) or v < 0 or v>100000 then ns.Say('Enter a finite weight from 0 to 100000.',true);return end
                if S.Number(live[stat]) and math.abs(v - live[stat]) < 1e-9 then return end
                ns.Weights.Custom(liveClass, liveSpec, livePhase, true)[stat] = v
                Rebuild()
            end}
    end
    -- E16 (0.6.0): the inputs and the buttons are packed two per row, so an odd count leaves no gap.
    local cfgs = {}
    for _, stat in ipairs(ns.Weights.STATS) do cfgs[#cfgs + 1] = Input(stat) end
    cfgs[#cfgs + 1] =
        {type = 'labeledButton', text = 'Weight Scale', buttonText = 'Import',
            tooltip = 'Paste a Pawn scale (Pawn\'s Export, on its Scale tab) or stat=value pairs. They become your weights for this spec and phase.',
            onClick = function()
                EUI:ShowInputPopup({title = 'Import Weights', message = 'Paste a scale tag from Pawn\'s Export (Scale tab), or stat=value pairs.',
                    placeholder = '( Pawn: v1: "Hunter: Beast Mastery": Agility=1, ... )', confirmText = 'Import',
                    onConfirm = function(text) ns.OptionsImportWeights(text) end})
            end}
    cfgs[#cfgs + 1] = {type = 'labeledButton', text = 'Share These Weights', buttonText = 'Export',
            tooltip = 'Copies these weights in the lossless Forever Gear Companion format.',
            onClick = function()
                EUI:ShowCopyPopup('Export Weights', 'Lossless Forever Gear Companion format. Supports zeroes and separate spell damage.', (function() local liveClass, liveSpec, _, live = Live(); return ns.Weights.Export(live, ('%s: %s'):format(liveClass, liveSpec)) end)())
            end}
    for i = 1, #cfgs, 2 do y = Row(W, parent, y, cfgs[i], cfgs[i + 1]) end
    -- The section's Reset, alone on its last row (E17; G34R-3, N34: never beside Share These Weights).
    y = Row(W, parent, y, ResetRow('Your Changes for This Spec and Phase', 'Reset Weights', 'Returns this spec and phase to the built-in weights (or the Hunter model).',
        function()
            local liveClass, liveSpec, livePhase = Live()
            local custom = ns.Weights.Custom(liveClass, liveSpec, livePhase)
            if custom then for k in pairs(custom) do custom[k] = nil end end
        end))
    -- GEAR-NEW-2 Pawn amendment (GN2AR-1): Pawn Compatibility has its own section, so the weights section pairs
    -- the same with or without Pawn. Only the addon-loaded check names Pawn; no Pawn function or variable is used.
    if ns.AddOnLoaded('Pawn') then
        y = Spacer(W, parent, y)
        y = Header(W, parent, 'PAWN', y)
        y = Row(W, parent, y, {type='labeledButton',text='Pawn Compatibility',buttonText='Export Pawn',tooltip='Copies these weights as a Pawn scale. Pawn cannot hold every Gear stat; the popup says what is lost.',onClick=function()
            local liveClass,liveSpec,_,live=Live();local text,warning=ns.Weights.ExportPawn(live,liveClass .. ' ' .. liveSpec);EUI:ShowCopyPopup('Export Pawn',warning,text)
        end})
    end
    if ns.MythicSimAvailable() then
        y = Spacer(W, parent, y)
        y = Header(W, parent, 'MYTHICSIM', y)
        y = Row(W, parent, y,
            {type = 'labeledButton', text = 'MythicSim Character', buttonText = 'Export Character',
                tooltip = 'Opens the installed MythicSim exporter with your character, talents and gear.',
                onClick = function() ns.OpenMythicSim() end},
            {type = 'labeledButton', text = 'MythicSim Website', buttonText = 'Copy Link',
                tooltip = 'Copies the MythicSim page link to paste your character export into.',
                onClick = function() EUI:ShowCopyPopup('MythicSim', 'Paste your character export on this page.', 'https://mythicsim.com/wow-forever/sim') end})
    end
    return y
end

local DEFAULT_COLOURS = {upgrade = {0.25, 1, 0.35}, greed = {1, 0.78, 0.2}}
-- A marker color as one swatch of the Marker Colors half (F4; review R4-7: no reads of Ellesmere's
-- private row regions, so the swatches ride Ellesmere's own multiSwatch row type).
local function MarkerSwatch(key, tooltip)
    return {tooltip = tooltip, hasAlpha = false,
        getValue = function() local colour = C().markerColours[key] or DEFAULT_COLOURS[key]; return colour[1], colour[2], colour[3], 1 end,
        setValue = function(r, g, b) if S.Number(r) and S.Number(g) and S.Number(b) then C().markerColours[key] = {r, g, b}; ApplyLook() end end}
end
-- Section keys (E17: one Reset per section, each with Ellesmere's confirm). MARKERS holds only switches: no Reset
-- (GEAR-NEW-4 D2).
local TOOLTIP_TEXT_COLOURS = {'upgrade', 'muted', 'skill', 'caution'}
local APPEARANCE_KEYS = {'markerStyle', 'greedMarkerStyle', 'markerSize', 'markerOpacity', 'markerPosition', 'markerOffsetX', 'markerOffsetY'}
local MARKER_STYLES = {pixel = 'Pixel Border', border = 'Native Border', arrow = 'Upgrade Arrow', diamond = 'Diamond', plus = 'Plus'}
local GREED_STYLES = {pixel = 'Pixel Border', border = 'Native Border', coin = 'Gold Coin', diamond = 'Diamond', plus = 'Plus'}
local function MarkersPage(W, parent, y)
    local off = function() local c = C(); return not (c.markQuest or c.markBags or c.markRoll or c.markCharacter) end
    local offTip = 'A marker above'
    local anyMark = function() return not off() end
    -- TOOLTIP (0.6.0): the tooltip line, its note and the text colors it uses (E14: the pop-up colors moved
    -- to the Pop-Ups page; the status line's colors share the tooltip tokens, so its own sits here too).
    y = Header(W, parent, 'TOOLTIP', y)
    y = Row(W, parent, y,
        Toggle('Tooltip Score', 'tooltip', 'One line on gear tooltips: the upgrade amount, or the score when it is not an upgrade.'),
        -- Gaps list E-4 (0.5.7, off): the replaced-gear note; greyed while Tooltip Score is off (E16).
        Toggle('Replaced Gear Note', 'markReplaced', 'Adds "replaced: sell" to the tooltip line of gear that is worse than what you wear in every slot it fits, is not an upgrade at a later level or for a locked slot, and is in no equipment set. Gear never sells anything itself.',
            function() return not C().tooltip end, 'Tooltip Score'))
    y = Row(W, parent, y,
        {type = 'multiSwatch', text = 'Text Colors', tooltip = 'Colors of the tooltip lines: an upgrade, not an upgrade, and level and weapon skill notes.', swatches = {
            TextSwatch('upgrade', 'Upgrade Text: tooltip upgrade lines and the Active status'),
            TextSwatch('muted', 'Not an Upgrade Text: tooltip lines for gear that is not an upgrade, and the weights note on the status line'),
            TextSwatch('skill', 'Level and Skill Notes: "upgrade at level N", weapon skill lines, and the marker on gear that becomes an upgrade later')}},
        {type = 'multiSwatch', text = 'Status Color', tooltip = 'The Automation status line while Gear only marks.', swatches = {
            TextSwatch('caution', 'Marks Only Status')}})
    -- GEAR-NEW-4 D1: the colors only (a look: restyles, never rescores); the two switches stay.
    y = Row(W, parent, y, ResetRow('Text and Status Colors', 'Reset Tooltip', 'Returns the tooltip and status text colors to their defaults. Tooltip Score and Replaced Gear Note stay on or off.',
        function() local t = C().textColours; for _, key in ipairs(TOOLTIP_TEXT_COLOURS) do t[key] = nil end end, true, {'Tooltip Score', 'Replaced Gear Note'}))
    -- MARKERS: APPEARANCE hides while no marker is on (each toggle rebuilds the page only when that flips);
    -- Mark Rewards Before Accepting greys while Quest Reward Borders is off (E16: no half-empty row).
    y = Spacer(W, parent, y)
    y = Header(W, parent, 'MARKERS', y)
    y = Row(W, parent, y,
        Gate(Toggle('Quest Reward Borders', 'markQuest', 'Upgrade color on the best reward; greed color on the highest vendor value when nothing is an upgrade. The greed color steps aside while Ellesmere\'s Most Valuable Reward is on.'), anyMark),
        Toggle('Mark Rewards Before Accepting', 'markQuestDetail', 'Quest Reward Borders also mark the reward choices while you read a quest, before you accept it, so you know which reward will be an upgrade.',
            function() return not C().markQuest end, 'Quest Reward Borders'))
    y = Row(W, parent, y,
        Gate(Toggle('Bag Upgrade Icons', 'markBags', 'Marks upgrades in Blizzard and Ellesmere bags, including above your automatic rarity limit. Steps aside while Pawn\'s bag arrows are on.'), anyMark),
        Gate(Toggle('Character Slot Marks', 'markCharacter', 'Marks character sheet slots that have an upgrade in your bags.'), anyMark))
    y = Row(W, parent, y, Gate(Toggle('Loot Roll Marks', 'markRoll', 'Upgrade color for a supported upgrade; greed color for other loot.'), anyMark))
    if off() then return y end
    y = Spacer(W, parent, y)
    y = Header(W, parent, 'APPEARANCE', y)
    -- E6 (0.6.0): Pixel Border, square edges for Ellesmere's square slots (the default with its skins).
    y = Row(W, parent, y,
        Drop('Upgrade Marker Style', 'markerStyle', MARKER_STYLES, {'pixel', 'border', 'arrow', 'diamond', 'plus'},
            'How an upgrade is marked. Pixel Border: square edges around the slot, matching Ellesmere\'s square slots. Native Border: Blizzard\'s glow. Arrow, Diamond and Plus sit at Icon Position.', off, offTip),
        Drop('Greed Marker Style', 'greedMarkerStyle', GREED_STYLES, {'pixel', 'border', 'coin', 'diamond', 'plus'},
            'How greed loot and the best vendor reward are marked. Gold Coin, Diamond and Plus sit at Icon Position.', off, offTip))
    local iconOff = function() local c = C(); return off() or not (ns.MARKER_ICON_STYLES and (ns.MARKER_ICON_STYLES[c.markerStyle] or ns.MARKER_ICON_STYLES[c.greedMarkerStyle])) end
    local iconTip = 'An icon marker style above'
    y = Row(W, parent, y,
        Drop('Icon Position', 'markerPosition', {TOPLEFT = 'Top Left', TOPRIGHT = 'Top Right', BOTTOMLEFT = 'Bottom Left', BOTTOMRIGHT = 'Bottom Right', CENTER = 'Center'}, {'TOPLEFT', 'TOPRIGHT', 'BOTTOMLEFT', 'BOTTOMRIGHT', 'CENTER'},
            'Corner of the slot where icon markers (arrow, coin, diamond, plus) sit. Border styles always surround the slot.', iconOff, iconTip),
        Slider('Icon Size', 'markerSize', 8, 48, 1, 'Size of icon markers; border styles scale with it.', false, off, offTip))
    -- E16 (0.6.0): the two offsets share a row (Y was alone). They stay page rows: Ellesmere's inline cog
    -- needs its row's private half regions, which plugins may not read.
    y = Row(W, parent, y,
        Slider('Icon X Offset', 'markerOffsetX', -32, 32, 1, 'Moves icon markers left (negative) or right (positive) from their position, in pixels.', false, iconOff, iconTip),
        Slider('Icon Y Offset', 'markerOffsetY', -32, 32, 1, 'Moves icon markers down (negative) or up (positive) from their position, in pixels.', false, iconOff, iconTip))
    y = Row(W, parent, y,
        {type = 'multiSwatch', text = 'Marker Colors', tooltip = 'Upgrade and greed marker colors on bags, quest rewards, loot rolls and character slots.',
            disabled = off, disabledTooltip = offTip, swatches = {
                MarkerSwatch('upgrade', 'Upgrade Marker Color'),
                MarkerSwatch('greed', 'Greed Marker Color: greed loot and the best vendor reward')}},
        Slider('Marker Opacity', 'markerOpacity', 10, 100, 5, 'Opacity of every Gear marker.', true, off, offTip))
    -- GEAR-NEW-4 D5: the preset beside the allowed blank half, the section Reset alone on the last row (N34).
    y = Row(W, parent, y,
        -- Review G14: the green border matches the uncommon-quality glow. Shape and hue both change.
        {type = 'labeledButton', text = 'Color-Blind Markers', buttonText = 'Apply',
            tooltip = 'Upgrades get a blue arrow and greed an orange coin, instead of a green border that looks like the uncommon-quality glow. Tooltip, stat and pop-up colors, and the planner\'s upgrade bar, change to match. Reset Appearance, Reset Tooltip and Reset Card Text undo it.',
            onClick = function() ns.ApplyColourBlindPreset(); ApplyLook(true) end})
    y = Row(W, parent, y, ResetRow('Marker Appearance', 'Reset Appearance', 'Returns marker styles, colors, size, opacity and placement to their defaults.',
        function() C().markerColours = {}; ResetKeys(APPEARANCE_KEYS) end, true))
    return y
end


-- Live preview above the Markers page (E13, 0.6.0): what the player sees. Three icon samples (upgrade,
-- greed or vendor, upgrade at a later level) painted by the real marker code, a mock item tooltip with
-- the lines Gear adds (built by the tooltip's own text code, in the live text colors, with the Replaced
-- Gear Note when it is on), and the Automation status line. A sample whose markers are all off greys out
-- and says Off. Frames are made once; every refresh repaints them in place.
local preview = {}
ns.OptionsMarkersPreview = preview -- read-only, for the mocked tests
local TIP_LINES = 4
local function PaintMarkersPreview()
    local c = C()
    local anyMark = c.markQuest or c.markBags or c.markRoll or c.markCharacter
    -- Greed and "later" marks appear on quest rewards and loot rolls only.
    local rewards = c.markQuest or c.markRoll
    for _, s in ipairs(preview.samples) do
        ns.PaintSample(s.frame, s.which)
        local on = (s.which == 'upgrade' and anyMark or s.which ~= 'upgrade' and rewards) and true or false
        Try(s.frame, 'SetAlpha', on and 1 or 0.35)
        Try(s.label, 'SetText', on and s.text or (s.text .. ': Off'))
    end
    local tip = preview.tip
    local lines = ns.SampleTooltipLines and ns.SampleTooltipLines() or {}
    for i = 1, TIP_LINES do
        local fs, line = tip.lines[i], lines[i]
        Try(fs, 'SetText', line and line.text or '')
        if line then Try(fs, 'SetTextColor', ns.Colour(line.token)) end
    end
    Try(tip.frame, 'SetAlpha', c.tooltip and 1 or 0.35)
    Try(tip.title, 'SetText', c.tooltip and 'Hunting Bow' or 'Hunting Bow (Tooltip Score: Off)')
    Try(tip.status, 'SetText', StatusText())
end
local plannerPreviewH
RefreshPreview = function()
    -- Pop-up cards (shown, preview eye and the Pop-Ups page sample) restyle in place.
    if ns.Notify and ns.Notify.Restyle then S.Call('pop-up restyle', ns.Notify.Restyle) end
    -- The planner's panel and its page preview repaint in place (GEAR-NEW-1 5.4.2, N4); a new text size
    -- changes the header height through Ellesmere's public UpdateContentHeaderHeight.
    local U = ns.PlannerUI
    if U then
        S.Call('planner repaint', U.Repaint)
        local p = U.Preview()
        if p then
            S.Call('planner preview', U.PaintPreview)
            local h = U.PreviewHeight()
            if plannerPreviewH and h ~= plannerPreviewH and S.Read(p.frame.IsVisible, p.frame) == true and EUI.UpdateContentHeaderHeight then S.Call('planner header height', EUI.UpdateContentHeaderHeight, EUI, h) end
            plannerPreviewH = h
        end
    end
    if not (preview.samples and ns.PaintSample) then return end
    S.Call('markers preview', PaintMarkersPreview)
end
ns.OptionsRefreshPreview = function() if RefreshPreview then RefreshPreview() end end
local function PreviewFont(parent, size, r, g, b)
    return EUI.MakeFont and EUI.MakeFont(parent, size, nil, r, g, b) or parent:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall')
end
local function Sample(header, icon, text)
    local button = CreateFrame('Frame', nil, header)
    button:SetSize(37, 37)
    local texture = button:CreateTexture(nil, 'ARTWORK')
    texture:SetAllPoints()
    texture:SetTexture(icon)
    texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    -- Ellesmere's own options font when available, like its preview hints.
    local label = PreviewFont(button, 11, 1, 1, 1)
    label:SetPoint('TOP', button, 'BOTTOM', 0, -4)
    label:SetText(text)
    return button, label
end
-- A mock item tooltip: a dark box with the item name and Gear's lines; the status line sits under it.
local function TooltipMock(header)
    local f = CreateFrame('Frame', nil, header)
    f:SetSize(360, 26 + 15 * (TIP_LINES + 1))
    local bg = f:CreateTexture(nil, 'BACKGROUND'); bg:SetAllPoints(); bg:SetColorTexture(0.03, 0.03, 0.03, 0.92)
    if EUI.MakeBorder then S.Call('preview border', EUI.MakeBorder, f, 1, 1, 1, 0.15) end
    local title = PreviewFont(f, 13, 0.12, 1, 0)
    title:SetPoint('TOPLEFT', f, 'TOPLEFT', 10, -8)
    local lines, above = {}, title
    for i = 1, TIP_LINES do
        local fs = PreviewFont(f, 11, 1, 1, 1)
        fs:SetPoint('TOPLEFT', above, 'BOTTOMLEFT', 0, -4)
        Try(fs, 'SetWidth', 340); Try(fs, 'SetJustifyH', 'LEFT'); Try(fs, 'SetWordWrap', false)
        lines[i], above = fs, fs
    end
    local status = PreviewFont(f, 11, 1, 1, 1)
    status:SetPoint('TOPLEFT', f, 'BOTTOMLEFT', 0, -8)
    return {frame = f, title = title, lines = lines, status = status}
end
local SAMPLE_X = {-300, -230, -160}
local function MarkersHeader(header, width)
    if not preview.samples then
        preview.samples = {}
        local specs = {{'Interface\\Icons\\INV_Weapon_Bow_07', 'Upgrade', 'upgrade'}, {'Interface\\Icons\\INV_Chest_Leather_09', 'Greed / Vendor', 'greed'},
            {'Interface\\Icons\\INV_Helmet_01', 'Later', 'later'}}
        for i, spec in ipairs(specs) do
            local frame, label = Sample(header, spec[1], spec[2])
            preview.samples[i] = {frame = frame, label = label, text = spec[2], which = spec[3]}
        end
        preview.upgrade = preview.samples[1].frame
        preview.tip = TooltipMock(header)
    end
    -- Ellesmere orphans header children when another page clears the header, so after a cold rebuild
    -- the samples were gone (0.5.6 fix): take them back every time.
    for i, s in ipairs(preview.samples) do
        local f = s.frame
        f:SetParent(header); f:ClearAllPoints(); f:SetPoint('TOPLEFT', header, 'TOP', SAMPLE_X[i], -14); f:Show()
    end
    local tf = preview.tip.frame
    tf:SetParent(header); tf:ClearAllPoints(); tf:SetPoint('TOPLEFT', header, 'TOP', -60, -10); tf:Show()
    preview.parent = header
    RefreshPreview()
    return 136
end
-- The Pop-Ups page header: one Upgrade Found card drawn by the real card code, as set up now.
local function PopUpsHeader(header, width)
    local ok, h = S.Call('pop-up sample', ns.Notify and ns.Notify.BuildSample, header, width)
    return ok and S.Number(h) and h or 1
end

-- Never Equip as a list (G17, 0.5.9): each entry is a row with its icon, its name in its quality color and a
-- Remove button, like the per-entry buttons of the slot locks and proc rates (README R4-11). Item names
-- the client has not cached yet show as "Item <ID>" and fill in on a later page refresh.
local QUALITY_HEX = {}
for quality = 0, 5 do
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    QUALITY_HEX[quality] = c and type(c.hex) == 'string' and c.hex or ('|cff' .. rarityColours[quality + 1])
end
local QUESTION_ICON = 'Interface\\Icons\\INV_Misc_QuestionMark'
local nameRetries = 0
-- Returns the row text (icon and colored name), the plain name, and true while the name is still loading.
local function ItemEntry(value)
    local id = S.Number(value) and value or S.Text(value) and tonumber(value:match('item:(%d+)')) or nil
    local get = C_Item and C_Item.GetItemInfo
    -- An item string for an ID ("item:2"): GetItemInfo takes both, and the string keeps the variant out.
    local name, _, quality, _, _, _, _, _, _, icon = S.Read(get, S.Number(value) and ('item:' .. value) or value)
    if not (S.Text(icon) or S.Number(icon)) and id then
        local _, _, _, _, instantIcon = S.Read(C_Item and C_Item.GetItemInfoInstant, id)
        icon = instantIcon
    end
    if not (S.Text(icon) or S.Number(icon)) then icon = QUESTION_ICON end
    local pending = not S.Text(name)
    if pending then
        if id then S.Read(C_Item and C_Item.RequestLoadItemDataByID, id) end
        name = id and ('Item ' .. id) or 'Unknown item'
    end
    local hex = S.Number(quality) and QUALITY_HEX[quality] or '|cffffffff'
    return ('|T%s:16:16:0:0|t %s%s|r'):format(tostring(icon), hex, name), name, pending
end
ns.OptionsNeverEquipEntry = ItemEntry
-- The item on the cursor (picked up from your bags), as its link or its ID; nil when there is none.
local function CursorItem()
    local kind, id, link = S.Read(GetCursorInfo)
    if kind ~= 'item' then return nil end
    if S.Text(link) and link:find('item:', 1, true) then return link end
    if S.Number(id) then return id end
end
local function NeverEquipCount()
    local c, n = C(), 0
    for id, on in pairs(c.ignore) do if on and S.Number(id) then n = n + 1 end end
    for link, on in pairs(c.ignoreLinks) do if on and S.Text(link) then n = n + 1 end end
    return n
end
ns.OptionsNeverEquipCount = NeverEquipCount
local function NeverEquipSection(W, parent, y)
    y = Header(W, parent, 'NEVER EQUIP', y)
    -- An item on the cursor is added at once (ClearCursor puts it back in its bag slot); else the popup.
    local function AddButton(text, buttonText, tooltip, variant, popup)
        return {type = 'labeledButton', text = text, buttonText = buttonText, tooltip = tooltip,
            onClick = function()
                local held = CursorItem()
                if held and (S.Text(held) or not variant) then
                    S.Call('cursor item back', ClearCursor)
                    if ns.SetIgnored(held, true, variant) then Rebuild(false) end
                    return
                end
                EUI:ShowInputPopup(popup)
            end}
    end
    y = Row(W, parent, y,
        AddButton('Never Equip an Item', 'Add Item',
            'Gear will not equip this item or mark it as an upgrade; it can still be picked for vendor value. Enter an item link or ID, or pick the item up and click Add Item. In chat, /fhkgear ignore and a shift-clicked item adds it too.', false,
            {title = 'Never Equip an Item', message = 'Paste an item link or enter its item ID. Or type /fhkgear ignore in chat and shift-click the item.',
                placeholder = 'Item link or item ID', confirmText = 'Add Item',
                onConfirm = function(text)
                    if ns.SetIgnored(text, true) then Rebuild(false) else ns.Say('Enter an item link or a positive whole-number item ID.', true) end
                end}),
        AddButton('Never Equip This Variant', 'Add Variant',
            'Excludes one enchanted or random-suffix version of an item, by its full link. Pick the item up and click Add Variant, or paste its link.', true,
            {title = 'Never Equip This Variant', message = 'Paste the full item link. This rule matches its enchant and variant, not every item with the same ID.', confirmText = 'Add Variant',
                onConfirm = function(link) if ns.SetIgnored(link, true, true) then Rebuild(false) else ns.Say('Paste a full item link.', true) end end}))
    local c = C()
    local entries, pending, ids, links = {}, false, {}, {}
    for id, on in pairs(c.ignore) do if on and S.Number(id) then ids[#ids + 1] = id end end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local itemID = id
        local text, name, wait = ItemEntry(itemID)
        pending = pending or wait
        entries[#entries + 1] = {type = 'labeledButton', text = text, buttonText = 'Remove',
            tooltip = ('Takes %s (item %d) off Never Equip: Gear may equip it and mark it as an upgrade again.'):format(name, itemID),
            onClick = function() ns.SetIgnored(itemID, false); Rebuild(false) end}
    end
    for link, on in pairs(c.ignoreLinks) do if on and S.Text(link) then links[#links + 1] = link end end
    table.sort(links)
    for _, link in ipairs(links) do
        local variant = link
        local text, name, wait = ItemEntry(variant)
        pending = pending or wait
        entries[#entries + 1] = {type = 'labeledButton', text = text .. ' (variant)', buttonText = 'Remove',
            tooltip = ('Takes this variant of %s off Never Equip. Other versions of the item are not affected.'):format(name),
            onClick = function() ns.SetIgnored(variant, false, true); Rebuild(false) end}
    end
    if #entries == 0 then
        nameRetries = 0
        return Row(W, parent, y, {type = 'label', text = 'Never Equip is empty',
            tooltip = 'Items you add with Add Item or Add Variant, or with Never Equip on an Upgrade Found pop-up, are listed here, each with a Remove button.'})
    end
    for i = 1, #entries, 2 do y = Row(W, parent, y, entries[i], entries[i + 1]) end
    -- The section's Reset is the list's clear (G-NEW-34 Q5, G34R-11): its own words, confirm and count, alone last.
    y = Row(W, parent, y, {type = 'labeledButton', text = 'Never Equip List', buttonText = 'Clear All', sectionReset = true,
        tooltip = ('Removes every entry (%d) from Never Equip, after you confirm.'):format(#entries),
        onClick = function()
            if type(EUI.ShowConfirmPopup) ~= 'function' then ns.Say('Clear All needs Ellesmere\'s confirm dialog; use Remove on each entry.', true); return end
            local n = NeverEquipCount()
            EUI:ShowConfirmPopup({title = 'Reset Never Equip',
                message = ('Remove all %d %s from Never Equip? Gear may equip them and mark them as upgrades again.'):format(n, n == 1 and 'entry' or 'entries'),
                confirmText = 'Clear All', cancelText = 'Cancel',
                onConfirm = function()
                    local live = C()
                    for k in pairs(live.ignore) do live.ignore[k] = nil end
                    for k in pairs(live.ignoreLinks) do live.ignoreLinks[k] = nil end
                    Rebuild()
                end})
        end})
    -- Names still loading: one page refresh a second later, at most three times in a row.
    if pending and nameRetries < 3 then
        nameRetries = nameRetries + 1
        S.Call('Never Equip names', C_Timer and C_Timer.After, 1, function() if Active() then QueueRefresh(true) end end)
    elseif not pending then nameRetries = 0 end
    return y
end

local function EquipmentRulesPage(W, parent, y)
    local labels = {[1] = 'Head', [2] = 'Neck', [3] = 'Shoulder', [5] = 'Chest', [6] = 'Waist',
        [7] = 'Legs', [8] = 'Feet', [9] = 'Wrist', [10] = 'Hands', [11] = 'Ring 1', [12] = 'Ring 2',
        [13] = 'Trinket 1', [14] = 'Trinket 2', [15] = 'Back', [16] = 'Main Hand', [17] = 'Off Hand', [18] = 'Ranged',
        [20]='Bag 1',[21]='Bag 2',[22]='Bag 3',[23]='Bag 4',[24]='Reagent Bag'}
    local function Lock(slot)
        if not slot then return nil end
        return {type = 'toggle', text = labels[slot], tooltip = 'On: Gear keeps this slot unchanged and stops marking replacements for it.',
            getValue = function() return C().locked[slot] == true end,
            setValue = function(v) ns.SetSlotLocked(slot, v); QueueRefresh(false) end}
    end
    y = Header(W, parent, 'LOCKED SLOTS', y)
    -- E16, E17 (0.6.0): the locks and the AutoGear import are packed two per row. Unlock All, the section's Reset (the
    -- list's clear, G-NEW-34 Q5), sits alone on the last row, with or without a reagent bag slot (G34R-7, N34).
    local cfgs = {}
    for _, slot in ipairs(ns.Engine.EQUIP_SLOTS) do cfgs[#cfgs + 1] = Lock(slot) end
    -- The AutoGear import is about slot locks, so it sits with them (0.5.9; it shared a row with Add Variant).
    cfgs[#cfgs + 1] = {type='labeledButton',text='AutoGear Slot Locks',buttonText='Import Locks',tooltip='Copies the slot locks saved from AutoGear.',onClick=function()
        local rules=ns.Account().migrationRules
        EUI:ShowConfirmPopup({title='Import AutoGear Slot Locks',message='Copy the saved AutoGear locked slots to Gear. Automatic actions stay as configured.',confirmText='Import Locks',cancelText='Cancel',
            onConfirm=function() for slot,on in pairs(rules and rules.locked or {}) do if on then ns.SetSlotLocked(slot,true) end end;Rebuild(false) end})
    end}
    for i = 1, #cfgs, 2 do y = Row(W, parent, y, cfgs[i], cfgs[i + 1]) end
    y = Row(W, parent, y, ResetRow('Locked Slots', 'Unlock All', 'Unlocks every slot: Gear may change them and mark replacements for them again.',
        function() C().locked = {} end, false, nil, 'Reset Locked Slots'))
    y = Spacer(W, parent, y)
    return NeverEquipSection(W, parent, y)
end

-- The live Hunter model: what it reads, its talent ranks (detected or yours), and a copyable report.
-- E15 (0.6.0): the status follows every soft change (talent ranks, Pet, Multi-Shot Targets) on the page refresh.
local function HunterStatus()
    local M = ns.HunterModel
    local w = M.Current()
    if S.Table(w) and S.Number(w.base) and S.Table(w.dps) and S.Number(w.dps.Agility) then
        return (ns.ColourCode('upgrade') .. 'Model DPS %.1f (leveling estimate); 1 Agility = %.3f DPS|r'):format(w.base, w.dps.Agility)
    end
    return M.Active() and ns.ColourCode('caution') .. 'No ranged weapon or stats to model yet|r' or ns.ColourCode('caution') .. 'Off: Score Source is Stat Weights|r'
end
ns.OptionsHunterStatus = HunterStatus
local function HunterSection(W,parent,y)
    local M,D=ns.HunterModel,ns.HunterData
    local modelOff=function() return not M.Active() end
    local offTip='Score Source: Automatic or Hunter Model'
    y=Spacer(W,parent,y)
    y=Header(W,parent,'HUNTER MODEL',y)
    -- The status has a full-width row of its own (G16, 0.5.9): it ran under the Model Report label.
    y=NoteRow(W,parent,y,HunterStatus,'The Hunter model\'s estimate of your ranged damage, and what one Agility adds to it.')
    local report={type='labeledButton',text='Model Report',buttonText='Show',tooltip='Every live input, assumption and weight, ready to copy.',
        onClick=function() EUI:ShowCopyPopup('Forever Gear Companion Hunter Model','Live inputs, assumptions and weights. Ctrl+C to copy.',M.Report()) end}
    -- Hidden while the model is not in use (0.5.6); Score Source on Stat Weights rebuilds this page.
    if not M.Active() then return Row(W,parent,y,report) end
    y=Row(W,parent,y,Drop('Pet','hunterPet',{auto='Detect',pet='Always Out',none='No Pet (Lone Wolf)'},{'auto','pet','none'},
            'Whether your pet counts: it gains 22% of your ranged attack power and 30% of your Stamina.',modelOff,offTip),
        Slider('Multi-Shot Targets','multiTargets',1,5,1,'Targets a typical Multi-Shot hits while you level.',false,modelOff,offTip))
    local function Rank(key)
        if not key then return nil end
        local t=D.talents[key]
        local _,how=M.TalentRank(key)
        return {type='slider',text=t.name,min=0,max=t.max,step=1,disabled=modelOff,disabledTooltip=offTip,
            tooltip=('Ranks you have. Detected: %s. Moving it sets your own value.'):format(how),
            getValue=function() return (M.TalentRank(key)) end,
            setValue=function(v) if S.Number(v) and v>=0 and v<=t.max then C().hunterTalents[key]=math.floor(v+0.5);Apply(true) end end}
    end
    local order=D.talentOrder
    for i=1,#order,2 do y=Row(W,parent,y,Rank(order[i]),Rank(order[i+1])) end
    -- E17 (0.6.0): one Reset for the section: Pet, Multi-Shot Targets and the ranks you set (Use Detected). GEAR-NEW-4
    -- D6: Model Report beside the allowed blank half, the Reset alone on the last row (N34).
    y=Row(W,parent,y,report)
    return Row(W,parent,y,ResetRow('Hunter Model','Reset Hunter Model','Returns Pet and Multi-Shot Targets to their defaults and forgets the talent ranks you set, so they are read from the client again.',
        function() ResetKeys({'hunterPet','multiTargets'});C().hunterTalents={} end))
end
-- Reset Model (GEAR-NEW-4 D7, GN4R-5, GN4R-6): the score tuning only. Comparison Model (the section's master) and the
-- three switches that decide whether automatic actions may act on a class of items are kept, and so is Weapon
-- Preference (Spec Default can mean any setup, which widens auto-equip; F1.B11-RT-1, G34R-9), and so is Incoming Hits
-- (above 0 it keeps a "when struck" effect with no stated chance unknown, so manual; SC6G-5, G34R-9); the Casts per
-- Fight have their own Reset in LEARNED ABILITIES (G-NEW-34 Q4).
local MODEL_KEYS={'fightLength','meleeShare','useUptime','targetType'}
local function ModelPage(W,parent,y)
    y=Header(W,parent,'MODEL ASSUMPTIONS',y)
    -- E16 (0.6.0): paired by what they price; Rating Conversions is always built beside Rating Units,
    -- greyed unless Rating (GEAR-NEW-4 Q4: Value Applied Weapon Enchants last, beside the allowed blank half).
    y=Row(W,parent,y,Gate(Drop('Comparison Model','comparisonModel',{weights='Approximate Stat Weights',rotation='Ability Adjusted (Experimental)'},{'weights','rotation'},
            'Ability Adjusted adds your learned abilities below to weapon comparisons.'),function() return C().comparisonModel=='rotation' end),
        Drop('Weapon Preference','weaponStyle',{preset='Spec Default',any='Any Legal Setup',['2h']='Two-Hander',['dual wield']='Dual Wield',['weapon and shield']='Weapon and Shield',['dagger and any']='Main-Hand Dagger'},{'preset','any','2h','dual wield','weapon and shield','dagger and any'},
            'Which weapon setups Gear compares.'))
    y=Row(W,parent,y,Slider('Fight Length (Seconds)','fightLength',1,600,1,'Typical fight length; sets how much Use effects and short procs are worth.'),
        Slider('Use Effect Availability','useUptime',0,100,1,'How often a Use effect is ready and used when it matters.',true))
    y=Row(W,parent,y,Slider('Melee Participation','meleeShare',0,100,1,'Hunters: the share of the fight you spend in melee; sets the value of melee weapon procs. Other classes always count every swing.',true),
        Slider('Incoming Hits per Second','incomingHits',0,10,0.1,'How often you are struck; sets the value of "when struck" effects.'))
    y=Row(W,parent,y,Drop('Target Creature','targetType',{any='Any',undead='Undead',beast='Beast',demon='Demon',dragonkin='Dragonkin',elemental='Elemental',humanoid='Humanoid'},{'any','undead','beast','demon','dragonkin','elemental','humanoid'},
            'Counts "when fighting" bonuses against this creature type.'),
        Toggle('Automate With Proc Estimates','allowEstimates','On: "Chance on hit" items without a stated rate use the default procs per minute, and automatic actions may use them. Off: such items are only marked.'))
    y=Row(W,parent,y,Drop('Rating Units','ratingUnits',{unknown='Unconfirmed (Manual)',percent='Percentage Points',rating='Rating (Conversion Required)'},{'unknown','percent','rating'},
            'How crit and hit on items are read. Unconfirmed keeps such items manual.'),
        {type='labeledButton',text='Rating Conversions',buttonText='Set Conversions',tooltip='Rating points per 1% for each stat.',
            disabled=function() return C().ratingUnits~='rating' end,disabledTooltip='Rating Units: Rating',onClick=function()
        EUI:ShowInputPopup({title='Rating Conversions',message='Verified rating points per 1%. Example: Crit=14, Hit=10. Use current Forever level/build values.',confirmText='Save',onConfirm=function(text)
            local parsed,why=ns.Weights.Parse(text,1) -- one conversion is enough (review GU7)
            if not parsed then ns.Say(why,true);return end
            local values={}
            for key,value in pairs(parsed) do if ({Crit=true,Hit=true,SpellCrit=true,SpellHit=true,Haste=true,Dodge=true,Parry=true,Block=true})[key] and S.Number(value) and value>0 then values[key]=value end end
            C().ratingConversions=values;ns.Items.Invalidate();Apply()
        end})
    end})
    -- 0.5.8: the applied poison, imbue or stone, priced on each weapon at its own speed (a correction: on).
    y=Row(W,parent,y,Toggle('Value Applied Weapon Enchants','valueEnchants','Prices the poison, imbue, stone or oil on your weapon on that weapon and on every weapon that could replace it, at the speed of each weapon, as if you applied it again. Tooltips name it when it is part of a score. Off: a weapon with a temporary enchant keeps its comparisons manual.'))
    y=Row(W,parent,y,ResetRow('Model Assumptions','Reset Model','Returns Fight Length, Melee Participation, Use Effect Availability, Target Creature and Rating Conversions to their defaults. Comparison Model, Weapon Preference, Incoming Hits, Automate With Proc Estimates, Value Applied Weapon Enchants and Rating Units stay as they are. With Rating Units on Rating, crit and hit on items stay unknown until you set the conversions again.',
        function() ResetKeys(MODEL_KEYS);C().ratingConversions={};ns.Items.Invalidate() end,false,
        {'Comparison Model','Weapon Preference','Incoming Hits per Second','Automate With Proc Estimates','Value Applied Weapon Enchants','Rating Units'}))
    y=Spacer(W,parent,y)
    y=Header(W,parent,'PER-ITEM PROC RATES',y)
    local rates={{type='labeledButton',text='Proc Rate Override',buttonText='Set Rate',tooltip='Use a sourced PPM or chance per eligible hit. An internal cooldown is in seconds.',onClick=function()
        EUI:ShowInputPopup({title='Proc Rate Override',message='Format: itemID, ppm=value or chance=percent, icd=seconds. Example: 14555, ppm=1, icd=0',confirmText='Save',onConfirm=function(text)
            local id,out=ns.ParseProcRate(text)
            if not id then ns.Say(out,true);return end
            C().procRates[id]=out;Rebuild()
        end})
    end}}
    -- E16 (0.6.0): one entry per half, two per row; GEAR-NEW-4 D8: Reset Rates alone on the last row, only while the
    -- list has an entry (nothing to clear otherwise, as NEVER EQUIP).
    local ids={}
    for id,rate in pairs(C().procRates) do if S.Number(id) and S.Table(rate) then ids[#ids+1]=id end end
    table.sort(ids)
    for _,id in ipairs(ids) do
        local itemID,rate=id,C().procRates[id]
        rates[#rates+1]={type='labeledButton',text=('Item %d: %s; ICD %ss'):format(id,S.Number(rate.ppm) and (rate.ppm .. ' PPM') or tostring(rate.chance) .. '% per hit',tostring(rate.icd or 0)),
            buttonText='Remove Rate',tooltip='Forgets this proc rate; the item uses the default estimate again.',onClick=function() C().procRates[itemID]=nil;Rebuild() end}
    end
    for i=1,#rates,2 do y=Row(W,parent,y,rates[i],rates[i+1]) end
    if #ids>0 then
        y=Row(W,parent,y,ResetRow('Proc Rates','Reset Rates','Removes every proc rate you entered; those items use the default estimate again.',function() C().procRates={} end))
    end
    y=Spacer(W,parent,y)
    y=Header(W,parent,'LEARNED ABILITIES',y)
    -- One full-width row per status line (G16, 0.5.9): two half-row labels drew on top of each other.
    local abilityTip='What Gear read about your learned abilities and talents for Ability Adjusted comparisons (/fhkgear context).'
    y=NoteRow(W,parent,y,ns.Context.DescriptionLines(),abilityTip)
    local context=ns.Context.Get()
    local rotationOff=function() return C().comparisonModel~='rotation' end
    -- Casts per fight only count with Ability Adjusted: hidden otherwise (0.5.6). Two per row (E16).
    local casts={}
    for id,ability in pairs(ns.Context.Abilities) do if ability.class==context.class and C().comparisonModel=='rotation' then
        local spellID=id
        casts[#casts+1]={type='input',text=ability.name .. ' Casts per Fight',inputWidth=80,tooltip='Casts in a typical fight, for Ability Adjusted comparisons.',
            disabled=rotationOff,disabledTooltip='Comparison Model: Ability Adjusted',
            getValue=function() return tostring(C().rotation[spellID] or 0) end,
            setValue=function(text) local n=tonumber(text);if S.Number(n) and n>=0 and n<=1000 then C().rotation[spellID]=n;Apply() end end}
    end end
    table.sort(casts,function(a,b) return a.text<b.text end)
    for i=1,#casts,2 do y=Row(W,parent,y,casts[i],casts[i+1]) end
    -- G-NEW-34 Q4: the Casts per Fight have their own Reset, built only while they are shown.
    if #casts>0 then
        y=Row(W,parent,y,ResetRow('Casts per Fight','Reset Casts per Fight','Returns the Casts per Fight of every learned ability to 0.',function() C().rotation={} end))
    end
    if ns.HunterModel and ns.HunterModel.Available() then y=HunterSection(W,parent,y) end
    y=Spacer(W,parent,y)
    y=Header(W,parent,'ELLESMERE PROFILE',y)
    y=Row(W,parent,y,Toggle('Include Weight Library','profileIncludeWeights','Shares your Gear weight scales through the Ellesmere profile, and takes them from it. Only looks (markers, pop-ups, tooltip, chat, colors) ride the profile otherwise; automation and the character model stay on each character.'),
        Toggle('Include Locks and Never Equip','profileIncludeRules','Shares the slot locks and Never Equip list through the Ellesmere profile, and takes them from it. Both characters need it on. Off: rules stay on this character.'))
    return y
end
-- Planner page (GEAR-NEW-1 5.4, Amendment B B5.4; F6.GN1.B). Every dependant greys while the master is off and
-- names it (N28), except the Resets. SOURCES carries AtlasLoot Sources, Load AtlasLoot Tables, Questie Sources and
-- Auction House Prices (Amendment C C5.5), then phase 4's Record Item Sources, Spyglass Sources and Recorded Sources
-- (F6.GN1.P4, decision P4-1).
local PLANNER_DISPLAY_KEYS = {'plannerWidth', 'plannerBorderSize', 'plannerBgAlpha', 'plannerTextSize', 'plannerSlotLook'}
local PLANNER_ROW_TOKENS = {'upgrade', 'skill', 'plannerQuiet', 'muted'}
ns.OPTIONS_PLANNER_DISPLAY_KEYS = PLANNER_DISPLAY_KEYS
local plannerTargets = {} -- label -> {row, y}: where a preview click scrolls (N6)
local function PlannerSwatch(part, tooltip, hasAlpha, off, offTip)
    return {tooltip = tooltip, hasAlpha = hasAlpha, disabled = off, disabledTooltip = off and offTip or nil,
        getValue = function() return ns.PlannerUI.PanelColour(part) end,
        setValue = function(r, g, b, a)
            if not (S.Number(r) and S.Number(g) and S.Number(b)) then return end
            local function U(v) return math.max(0, math.min(1, v)) end
            C().plannerColours[part] = {U(r), U(g), U(b), hasAlpha and S.Number(a) and U(a) or nil}
            ApplyLook()
        end}
end
local function PlannerPage(W, parent, y)
    local Cand, Src = ns.PlannerCandidates, ns.PlannerSources
    local off, offTip = Needs('plannerEnabled'), 'Best in Slot Planner'
    local function Track(label, row, at) plannerTargets[label] = {row = row, y = at} end
    local function PRow(left, right)
        local at = y
        local ny, row = Row(W, parent, y, left, right)
        if left and left.text then Track(left.text, row, at) end
        if right and right.text then Track(right.text, row, at) end
        y = ny
    end
    y = Header(W, parent, 'PLANNER', y)
    PRow(Toggle('Best in Slot Planner', 'plannerEnabled', 'Shows a tab beside the character window that opens your best item for each slot at your level.'),
        Toggle('Open With Character Window', 'plannerAutoOpen', 'Opens the planner each time you open the character window.', off, offTip))
    -- Character Slot Buttons (Amendment D D5.4, GN1DR-10): a look, off by default. Its glyphs live on the character
    -- window, which the header preview does not draw: a recorded N6 exception (Gear CHANGELOG F6.GN1.D). It adds its own
    -- row (Amendment D K2). PLANNER holds only switches: no section Reset (GEAR-NEW-4 D3); the panel's filters keep
    -- the panel's own Reset Filters.
    -- Dungeon Reminder (GEAR-NEW-1E3): the sibling of Character Slot Buttons (both act outside the panel). It needs AtlasLoot
    -- Sources, whose walk names the dungeon's loot; greyed with the master first, then with that reason.
    local reminder = Toggle('Dungeon Reminder', 'plannerDungeonReminder', 'When you enter a dungeon, shows the planned upgrades that drop there.',
        function() return off() or not C().plannerAtlasLoot end)
    reminder.disabledTooltip = function() return off() and offTip or 'AtlasLoot Sources' end
    PRow(Toggle('Character Slot Buttons', 'plannerSlotButtons', 'Shows a small button on each slot of your character window while the planner is open. Click it to list the best items for that slot.', off, offTip), reminder)
    y = Spacer(W, parent, y)
    y = Header(W, parent, 'DISPLAY', y)
    PRow(Slider('Panel Width', 'plannerWidth', 280, 400, 1, 'Width of the planner panel.', false, off, offTip),
        Slider('Border Size', 'plannerBorderSize', 0, 4, 1, 'Border thickness. 0 hides the border.', false, off, offTip))
    PRow({type = 'multiSwatch', text = 'Colors', tooltip = 'The panel border and background colors.', disabled = off, disabledTooltip = offTip, swatches = {
            PlannerSwatch('border', 'Border Color', true, function() return off() or C().plannerBorderSize == 0 end, 'This option requires a Border Size above 0.'),
            PlannerSwatch('bg', 'Background Color', false)}},
        Slider('Background Opacity', 'plannerBgAlpha', 0, 100, 1, 'How opaque the panel background is.', true, off, offTip))
    PRow(Slider('Text Size', 'plannerTextSize', 9, 12, 1, 'Size of item names; the stats and source line are 2 smaller.', false, off, offTip),
        {type = 'multiSwatch', text = 'Row Colors', tooltip = 'Colors of the upgrade bar, gear for a later level, the already-best mark and the stats and source line. Three of them also color Gear\'s tooltip lines.',
            disabled = off, disabledTooltip = offTip, swatches = {
                TextSwatch('upgrade', 'Upgrade Text: the upgrade bar and percent; also Gear\'s tooltip upgrade lines'),
                TextSwatch('skill', 'Level and Skill Notes: gear for a later level, its level badge and a stepped level chip; also Gear\'s tooltip notes'),
                TextSwatch('plannerQuiet', 'Already Best: the = mark, a thin coverage dot and rows still loading'),
                TextSwatch('muted', 'Not an Upgrade Text: the stats and source line, and sources in other zones; also Gear\'s tooltip lines for gear that is not an upgrade')}})
    -- Slot Button Look (Amendment E E1): how the glyphs on the character window show a slot's answer. Gear adds no inline cog (a cog
    -- needs Ellesmere's private row regions, review R4-7), so the look is a page row in DISPLAY, which Reset Display restores.
    local slotLook = Drop('Slot Button Look', 'plannerSlotLook', {arrow = 'Arrow', icon = 'Upgrade Icon'}, {'arrow', 'icon'},
        'Arrow: each slot button shows > for an upgrade, in the upgrade color, or in the level color for one at a later level, and = when you wear the best. Upgrade Icon: it shows the icon of the next upgrade instead.',
        function() return off() or not C().plannerSlotButtons end)
    slotLook.disabledTooltip = function() return off() and offTip or 'Character Slot Buttons' end
    PRow(slotLook, nil)
    PRow(ResetRow('Planner Display', 'Reset Display', 'Returns width, border, colors, opacity, text size, the slot button look and all four row colors to their defaults. Gear\'s tooltip lines use three of those colors and change too.',
        function()
            ResetKeys(PLANNER_DISPLAY_KEYS); C().plannerColours = {}
            local t = C().textColours; for _, key in ipairs(PLANNER_ROW_TOKENS) do t[key] = nil end
        end, true))
    y = Spacer(W, parent, y)
    y = Header(W, parent, 'SOURCES', y)
    -- AtlasLoot Sources (Amendment B B5.4): greyed with its reason while AtlasLoot Forever cannot be read; a saved
    -- value is shown and never changed.
    local alOff = function() if off() then return true end; local st = Cand.State(); return st ~= 'ok' and st ~= 'off' end
    local atlas = Toggle('AtlasLoot Sources', 'plannerAtlasLoot', 'Finds upgrades in AtlasLoot Forever\'s dungeon and raid loot and says which boss drops them.')
    atlas.disabled = alOff
    atlas.disabledTooltip = function() if off() then return offTip end; return Cand.REASONS[Cand.State()] end
    atlas.rawTooltip = function() return not off() end
    local set = atlas.setValue
    atlas.setValue = function(v)
        set(v)
        if not v then Cand.Drop() end
        if ns.Planner.IsOpen() then ns.Planner.StartPass('setting') end
    end
    -- Load AtlasLoot Tables (Amendment C part C2, ruling R-C1): turning it on is a player act, so the modules may load
    -- now (out of combat, spaced, once a session each). Greyed while AtlasLoot Sources is off or cannot read.
    local load = Toggle('Load AtlasLoot Tables', 'plannerAtlasLootLoad', 'Lets the planner load AtlasLoot\'s Crafting, World Epics and Factions tables when it opens. They stay loaded until you reload.')
    load.disabled = function() if off() then return true end; return Cand.LoadState() ~= 'ok' end
    load.disabledTooltip = function()
        if off() then return offTip end
        local st = Cand.LoadState()
        if st == 'atlas' then return 'AtlasLoot Sources' end
        return Cand.REASONS[st]
    end
    load.rawTooltip = function() return not off() and Cand.LoadState() ~= 'atlas' end
    local setLoad = load.setValue
    load.setValue = function(v)
        setLoad(v)
        if v then Cand.StartLoads() end
        if ns.Planner.IsOpen() then ns.Planner.StartPass('setting') end
    end
    -- Questie Sources (part C3, ruling R-C2): greyed with its reason while QuestieDB cannot be used.
    local questie = Toggle('Questie Sources', 'plannerQuestie', 'Finds quest rewards, vendors and named-mob drops in Questie\'s database.')
    questie.disabled = function() if off() then return true end; local st = Cand.QuestieState(); return st ~= 'ok' and st ~= 'off' end
    questie.disabledTooltip = function() if off() then return offTip end; return Cand.QUESTIE_REASONS[Cand.QuestieState()] end
    questie.rawTooltip = function() return not off() end
    local setQuestie = questie.setValue
    questie.setValue = function(v)
        setQuestie(v)
        if not v then Cand.QuestieDrop() end
        if ns.Planner.IsOpen() then ns.Planner.StartPass('setting') end
    end
    -- Auction House Prices (part C4): greyed only by the master, or on a client without the documented Auction House.
    local auction = Toggle('Auction House Prices', 'plannerAuction', 'While the Auction House is open, items you browse that would be upgrades join the planner.')
    auction.disabled = function() if off() then return true end; return Cand.AuctionState() == 'unsupported' end
    auction.disabledTooltip = function() if off() then return offTip end; return Cand.AUCTION_REASONS[Cand.AuctionState()] end
    auction.rawTooltip = function() return not off() end
    local setAuction = auction.setValue
    auction.setValue = function(v)
        setAuction(v)
        if not v then Cand.AuctionDrop() end
        ns.Planner.Reclaim()
        if ns.Planner.IsOpen() then ns.Planner.StartPass('setting') end
    end
    -- Phase 4 (F6.GN1.P4; scope 5.4.1, decision P4-1). Record Item Sources: the recorder's events follow it (ns.Refresh).
    local record = Toggle('Record Item Sources', 'plannerRecord', 'Remembers the quest rewards, dungeon loot and vendor items you see, so the planner can say where gear comes from.', off, offTip)
    local setRecord = record.setValue
    record.setValue = function(v)
        setRecord(v)
        if ns.Planner.IsOpen() then ns.Planner.StartPass('setting') end
    end
    -- Spyglass Sources (4.6, GN1R-12): greyed with its reason while Spyglass is missing or not API version 1; a saved value
    -- is shown and never changed.
    local spyglass = Toggle('Spyglass Sources', 'plannerSpyglass', 'Uses the Spyglass addon\'s dungeon, raid and quest lists for item sources.')
    spyglass.disabled = function() if off() then return true end; local st = Src.SpyglassState(); return st ~= 'ok' and st ~= 'off' end
    spyglass.disabledTooltip = function() if off() then return offTip end; return Src.SPYGLASS_REASONS[Src.SpyglassState()] end
    spyglass.rawTooltip = function() return not off() end
    local setSpyglass = spyglass.setValue
    spyglass.setValue = function(v)
        setSpyglass(v)
        if not v then Src.SpyglassDrop() end
        if ns.Planner.IsOpen() then ns.Planner.StartPass('setting') end
    end
    -- Recorded Sources (5.4.1): Forget always works (it is not greyed by the master) and always asks first; without
    -- Ellesmere's confirm dialog nothing is deleted.
    local forget = {type = 'labeledButton', text = 'Recorded Sources', buttonText = 'Forget',
        tooltip = 'Deletes every item source this account has recorded, after you confirm.',
        onClick = function()
            if type(EUI.ShowConfirmPopup) ~= 'function' then ns.Say('Forget needs Ellesmere\'s confirm dialog.', true); return end
            local n = Src.Count()
            EUI:ShowConfirmPopup({title = 'Forget Recorded Sources',
                message = ('Delete all %d recorded item %s? The planner shows ? for them again.'):format(n, n == 1 and 'source' or 'sources'),
                confirmText = 'Forget', cancelText = 'Cancel',
                onConfirm = function()
                    Src.Forget()
                    if ns.Planner.IsOpen() then ns.Planner.StartPass('setting') end
                end})
        end}
    -- SOURCES holds switches and the Forget action: no section Reset (GEAR-NEW-4 D4); a switch turned off drops its own
    -- cache above; the recorded sources are a list the player built (kept by the module Reset, wiped only by Forget).
    PRow(atlas, load)
    PRow(questie, auction)
    PRow(record, spyglass)
    PRow(forget, nil)
    return y
end
-- The Planner preview's click targets (N6): part -> the row it scrolls to and glows. Our own anchor frames carry
-- Ellesmere's public CreatePreviewHitOverlay; made once and re-anchored on every paint.
local hitAnchors = {}
local glowPlay
local function PlannerNavigate(label)
    local target = plannerTargets[label]
    if not target then return end
    if EUI.SmoothScrollTo then S.Call('planner scroll', EUI.SmoothScrollTo, math.max(0, math.abs(target.y) - 40)) end
    local function Glow()
        if not (target.row and EUI.MakeSettingGlow) then return end
        if glowPlay == nil then
            local ok, play = S.Call('planner glow', EUI.MakeSettingGlow, {color = EUI.ELLESMERE_GREEN or {r = 0.05, g = 0.82, b = 0.62}, noSnap = true})
            glowPlay = ok and type(play) == 'function' and play or false
        end
        if glowPlay then S.Call('planner glow play', glowPlay, target.row) end
    end
    if not S.Call('planner glow timer', C_Timer and C_Timer.After, 0.15, Glow) then Glow() end
end
ns.OptionsPlannerNavigate = PlannerNavigate
local function PlannerHit(key, part, label, level)
    if type(EUI.CreatePreviewHitOverlay) ~= 'function' or not part then return end
    local a = hitAnchors[key]
    local host = type(part.CreateTexture) == 'function' and part or part:GetParent()
    if not a then
        a = CreateFrame('Frame', nil, host)
        local ok = S.Call('planner hit', EUI.CreatePreviewHitOverlay, a, PlannerNavigate, label, false, (host:GetFrameLevel() or 0) + (level or 20))
        if not ok then a.dead = true end
        hitAnchors[key] = a
    end
    if a.dead then return end
    a:ClearAllPoints()
    -- The border's target is the panel's top edge, 4 units high.
    if key == 'border' then a:SetPoint('TOPLEFT', part, 'TOPLEFT', 0, 0); a:SetPoint('TOPRIGHT', part, 'TOPRIGHT', 0, 0); a:SetHeight(4)
    else a:SetAllPoints(part) end
    a:Show()
end
local function PlannerHeader(header, width)
    local U = ns.PlannerUI
    local h = U.BuildPreview(header, width)
    plannerPreviewH = h
    local p = U.Preview()
    if p and not (EUI.IsSearchPrebuild and EUI.IsSearchPrebuild()) then
        local f, r1, r2, r3, r4 = p.frame, p.rows[1], p.rows[2], p.rows[3], p.rows[4]
        PlannerHit('body', f, 'Panel Width', 2)
        PlannerHit('title', f.title, 'Best in Slot Planner', 22)
        PlannerHit('border', f, 'Border Size', 22)
        PlannerHit('bg', p.rows[2].stripe, 'Colors', 21)
        PlannerHit('bar', r1.track, 'Row Colors', 22)
        PlannerHit('name', r1.name, 'Text Size', 22)
        PlannerHit('source', r4.source, 'AtlasLoot Sources', 22)
        PlannerHit('vendor', r2.source, 'Questie Sources', 22)
        PlannerHit('auction', r3.source, 'Auction House Prices', 22)
    end
    return h
end
-- Search index, one section per real header (suite review SC-5): a search result opens the page
-- and scrolls to its section. hunter=true groups exist for Hunters only.
local PREBUILD_SECTIONS = {
    ['Automation'] = {
        {'AUTOMATIC ACTIONS', {'Auto-Equip Upgrades', 'Auto-Pick Quest Rewards', 'Auto-Roll on Loot', 'Leveling Mode', 'Count Banked Gear', 'Chat Messages', 'Auto-Equip Empty Bag Upgrades', 'Auto-Equip Better Ammo', 'Auto Turn In Quests (Quest Tracker)'}},
        {'RARITY CAPS', {'Auto-Equip Up To', 'Auto-Equip Bind on Equip Items', 'Bind on Equip Up To', 'Auto-Confirm Bind Prompt'}},
        {'LOOT ROLLS', {'Need on Upgrades', 'Greed on Other Loot', 'Non-Gear Loot Rolls', 'Non-Gear Up To', 'Minimum Need Gain', 'Need Upgrades Levels Ahead', 'Need Only My Armor Type', 'Need Only My Main Stat', 'Need Only My Weapons', 'Auto-Confirm Roll Prompt', 'Loot Roll Limits'}},
    },
    ['Pop-Ups'] = {
        {'POP-UPS', {'Action Pop-Ups', 'Upgrade Found Pop-Ups', 'Pop-Up Duration', 'Pop-Up Preview', 'Pop-Up Settings'}},
        {'LAYOUT', {'Card Scale', 'Card Opacity', 'Card Width', 'Card Spacing', 'Frame Strata', 'Max Cards', 'Card Layout'}},
        {'DISPLAY', {'Border Style', 'Border Size', 'Colors', 'Background Opacity', 'Card Display'}},
        {'TEXT', {'Title Text Size', 'Item Name Text Size', 'Detail Text Size', 'Text Outline', 'Title Color', 'Text Colors', 'Card Text'}},
        {'BUTTONS', {'Pushed Type', 'Highlight Type', 'Card Buttons Interactions Color', 'Class Colored Card Buttons Interactions', 'Interactions Border Size', 'Button Preview', 'Card Buttons'}},
    },
    ['Stat Weights'] = {
        -- The stat weight header names the spec and phase, so its rows are indexed here (a real header).
        {'WEIGHTS IN USE', {'Spec', 'Phase', 'Score Source', 'Endgame From Level', 'Weights in Use', 'Weight Scale', 'Share These Weights', 'Your Changes for This Spec and Phase'}},
        -- GEAR-NEW-2 GN2A-4: built only while Pawn is loaded, as the page builds it.
        {'PAWN', {'Pawn Compatibility'}, pawn=true},
    },
    ['Planner'] = {
        {'PLANNER', {'Best in Slot Planner', 'Open With Character Window', 'Character Slot Buttons'}},
        {'DISPLAY', {'Panel Width', 'Border Size', 'Colors', 'Background Opacity', 'Text Size', 'Row Colors', 'Planner Display'}},
        {'SOURCES', {'AtlasLoot Sources', 'Load AtlasLoot Tables', 'Questie Sources', 'Auction House Prices', 'Record Item Sources', 'Spyglass Sources', 'Recorded Sources'}},
    },
    ['Markers'] = {
        {'TOOLTIP', {'Tooltip Score', 'Replaced Gear Note', 'Text Colors', 'Status Color', 'Text and Status Colors'}},
        {'MARKERS', {'Quest Reward Borders', 'Mark Rewards Before Accepting', 'Bag Upgrade Icons', 'Character Slot Marks', 'Loot Roll Marks'}},
        {'APPEARANCE', {'Upgrade Marker Style', 'Greed Marker Style', 'Icon Position', 'Icon Size', 'Icon X Offset', 'Icon Y Offset', 'Marker Colors', 'Marker Opacity', 'Color-Blind Markers', 'Marker Appearance'}},
    },
    ['Equipment Rules'] = {
        {'LOCKED SLOTS', {'AutoGear Slot Locks', 'Locked Slots'}},
        {'NEVER EQUIP', {'Never Equip an Item', 'Never Equip This Variant', 'Never Equip List'}},
    },
    ['Model'] = {
        {'MODEL ASSUMPTIONS', {'Comparison Model', 'Weapon Preference', 'Fight Length (Seconds)', 'Use Effect Availability', 'Melee Participation', 'Incoming Hits per Second', 'Target Creature', 'Automate With Proc Estimates', 'Rating Units', 'Rating Conversions', 'Value Applied Weapon Enchants', 'Model Assumptions'}},
        {'PER-ITEM PROC RATES', {'Proc Rate Override', 'Proc Rates'}},
        {'LEARNED ABILITIES', {'Casts per Fight'}},
        {'HUNTER MODEL', {'Pet', 'Multi-Shot Targets', 'Model Report', 'Hunter Model'}, hunter=true},
        {'ELLESMERE PROFILE', {'Include Weight Library', 'Include Locks and Never Equip'}},
    },
}
-- Live page previews drawn through SetContentHeader (ELLESMERE_UI_SYSTEMS D1): the same function
-- getHeaderBuilder returns, one per page.
local HEADERS = {Markers = MarkersHeader, ['Pop-Ups'] = PopUpsHeader, Planner = PlannerHeader}
local PAGES = {Automation = AutomationPage, ['Pop-Ups'] = PopUpsPage, ['Stat Weights'] = WeightsPage, Markers = MarkersPage, Planner = PlannerPage, ['Equipment Rules'] = EquipmentRulesPage,['Model'] = ModelPage}
EUI.RegisterPlugin(ADDON, {label = 'Forever Gear Companion', position = 'bottom', modules = {{
    key = 'gear', title = 'Gear',
    description = 'Upgrade scores, quest reward choice and auto-equip for leveling.',
    pages = {'Automation', 'Pop-Ups', 'Stat Weights', 'Markers', 'Planner', 'Equipment Rules','Model'},
    buildPage = function(page, parent, yOffset)
        local W = EUI.Widgets
        local build = PAGES[page]
        if not (W and build) then return 0 end
        if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then
            local y=yOffset or 0
            -- Each page indexes only its own labels, under their real section headers (audit N06, SC-5).
            local hunter=select(2,S.Read(UnitClass,'player'))=='HUNTER'
            local pawn=ns.AddOnLoaded('Pawn')
            for _,group in ipairs(PREBUILD_SECTIONS[page] or {}) do
                if (hunter or not group.hunter) and (pawn or not group.pawn) then
                    y=Header(W,parent,group[1],y)
                    local names=group[2]
                    for i=1,#names,2 do y=Row(W,parent,y,{type='label',text=names[i]},names[i+1] and {type='label',text=names[i+1]} or nil) end
                end
            end
            return math.abs(y)
        end
        -- The Markers preview is drawn only through SetContentHeader (ELLESMERE_UI_SYSTEMS D1), with the
        -- same builder getHeaderBuilder returns; other pages clear it.
        local header = HEADERS[page]
        if header and EUI.SetContentHeader then S.Call('Gear header', EUI.SetContentHeader, EUI, header)
        elseif EUI.ClearContentHeader then S.Call('Gear header clear', EUI.ClearContentHeader, EUI) end
        return math.abs(build(W, parent, yOffset or 0))
    end,
    getHeaderBuilder = function(page) return HEADERS[page] end,
    -- Leaving Gear ends the pop-up preview (the eye's row hides too; this is the safety net).
    onModuleLeave = function() if ns.Notify then ns.Notify.PreviewOff() end end,
    -- Settings only (review R4-11): Never Equip, slot locks, proc rates and talent ranks keep their own buttons.
    onReset = function() ns.ResetSettings() end,
}}})

-- Closing the options panel ends the pop-up preview (the eye also ends it when its row hides).
if type(EUI.RegisterOnHide) == 'function' then
    S.Call('pop-up preview end', EUI.RegisterOnHide, EUI, function() if ns.Notify then ns.Notify.PreviewOff() end end)
end

