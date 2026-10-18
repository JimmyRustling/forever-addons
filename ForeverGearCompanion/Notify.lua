-- Forever Gear Companion: Ellesmere-style pop-up cards for what Gear did (equipped, quest reward, loot roll) and for
-- upgrades it leaves to you (Upgrade Found, with Equip and Never Equip). Non-modal: never dims the
-- screen or takes clicks away from the game. Built from Ellesmere's own pieces (MakeFont, MakeBorder,
-- ApplyBorderStyle, accent colour, close icon, the popup palette) and movable in Ellesmere's Unlock Mode.
-- Nothing is created until the first card. Fading uses an AnimationGroup (no OnUpdate).
-- 0.5.6 (coverage matrix gap 18): every look is a setting (N.Look), defaults = the 0.5.5 look. The
-- Pop-Ups page draws one sample card in its header (N.BuildSample) and the preview eye keeps two
-- cards up (N.Preview(true)); both restyle in place on every change (N.Restyle).
-- CC BY-NC-SA 4.0 (part of Forever Gear Companion). See LICENSE.md.
if EUI_CLIENT_BLOCKED then return end
local ADDON, ns = ...
local S = ns.Safe
local N = {}
ns.Notify = N
local EUI = _G.EllesmereUI
-- Ellesmere loads first in game; read it late so a later public API (or a test stub) is found.
local function E() local e = rawget(_G, 'EllesmereUI'); return type(e) == 'table' and e or EUI end
local DEFAULT_POS = {point = 'TOP', relPoint = 'TOP', x = 0, y = -180}
local holder, cards = nil, {}
local sample, sampleWidth, sampleHeight = nil, 600, nil
local STRATA = {BACKGROUND = true, LOW = true, MEDIUM = true, HIGH = true, DIALOG = true, FULLSCREEN = true, FULLSCREEN_DIALOG = true, TOOLTIP = true}
local OUTLINE = {none = '', outline = 'OUTLINE', thick = 'THICKOUTLINE', shadow = ''}
local TITLE_MODES = {accent = true, class = true, custom = true}
local StatChanges -- below: the stat line, rebuilt when its colors change
local WHITE = 'Interface\\Buttons\\WHITE8X8'

local function Accent()
    local e = E()
    if e and e.GetAccentColor then
        local r, g, b = S.Read(e.GetAccentColor)
        if S.Number(r) and S.Number(g) and S.Number(b) then return r, g, b end
    end
    return 0.05, 0.82, 0.62
end
local function ClassColour()
    local _, class = S.Read(UnitClass, 'player')
    local colours = rawget(_G, 'RAID_CLASS_COLORS')
    local cc = S.Text(class) and S.Table(colours) and colours[class]
    if S.Table(cc) and S.Number(cc.r) and S.Number(cc.g) and S.Number(cc.b) then return cc.r, cc.g, cc.b end
    return 1, 1, 1
end
local function Font(parent, size, r, g, b)
    local e = E()
    if e and e.MakeFont then return e.MakeFont(parent, size, nil, r, g, b) end
    local fs = parent:CreateFontString(nil, 'OVERLAY', 'GameFontHighlight')
    if r then fs:SetTextColor(r, g, b) end
    return fs
end
local function Border(frame, r, g, b, a)
    local e = E()
    if e and e.MakeBorder then return e.MakeBorder(frame, r, g, b, a) end
end

-- The look -----------------------------------------------------------------------------------------
local function Num(c, key, lo, hi)
    local v = c[key]
    if S.Number(v) and v >= lo and v <= hi then return v end
    return ns.CHAR_DEFAULTS[key]
end
-- Match Action Bars (RF-GEAR-06, F4.RF-BF1): Ellesmere's Action Bars settings, a plain saved-key read of the active
-- profile's addons.EllesmereUIActionBars (where EllesmereUI_Lite.lua NewDB keeps each module's profile), through the
-- public EllesmereUI.GetActiveProfileData() (TIER_C.md section 6). Ellesmere sets no EllesmereUIActionBars global.
-- nil while absent, so the core-only look draws; read on each look, never cached.
local function ActionBarsProfile()
    local profile = ns.EllesmereActiveProfile and ns.EllesmereActiveProfile()
    local addons = profile and S.Table(profile.addons) and profile.addons
    local bars = addons and addons.EllesmereUIActionBars
    return S.Table(bars) and bars or nil
end
local function Colour(c, part)
    local own = S.Table(c.popColours) and c.popColours[part]
    if S.Table(own) and S.Number(own[1]) and S.Number(own[2]) and S.Number(own[3]) then
        return {own[1], own[2], own[3], S.Number(own[4]) and own[4] or nil}, true
    end
    -- GV-4 (F6.GV3): an unset card background follows Ellesmere's panel tint; the swatch shows the same (GEAR3R-3).
    if part == 'bg' then local r, g, b = ns.EllesmereDarkBg(); if r then return {r, g, b} end end
    if part == 'title' then local r, g, b = Accent(); return {r, g, b} end
    if part == 'feel' then
        local profile=ActionBarsProfile()
        local color=profile and profile.pushedCustomColor
        if S.Table(color) and S.Number(color.r) and S.Number(color.g) and S.Number(color.b) then
            return {color.r,color.g,color.b,S.Number(color.a) and color.a or 1}
        end
    end
    local d = ns.POP_COLOUR_DEFAULTS[part] or {1, 1, 1}
    return {d[1], d[2], d[3], d[4]}
end
-- One color part as the option rows show it: r, g, b, a (unset parts show their default).
function N.Colour(part) local c = Colour(ns.Char(), part); return c[1], c[2], c[3], c[4] or 1 end
-- Every value validated, so a bad saved or imported value draws today's look instead of erroring.
function N.Look()
    local c = ns.Char()
    local feel, ownFeel = Colour(c, 'feel')
    local profile=ActionBarsProfile()
    local function Feel(key,native)
        local v=c[key]
        if not S.Number(v) then return 6 end
        if v==0 and profile then v=profile[native] end
        if not S.Number(v) or v==0 then return 2 end
        return S.Number(v) and v>=1 and v<=6 and v==math.floor(v) and v or 6
    end
    return {scale = Num(c, 'popScale', 0.5, 2), alpha = Num(c, 'popAlpha', 0.1, 1),
        strata = S.Text(c.popStrata) and STRATA[c.popStrata] and c.popStrata or 'HIGH',
        width = Num(c, 'popWidth', 240, 480), spacing = Num(c, 'popSpacing', 0, 30), max = math.floor(Num(c, 'popMax', 1, 6)),
        borderStyle = S.Text(c.popBorderStyle) and c.popBorderStyle ~= '' and c.popBorderStyle or 'solid',
        borderSize = math.floor(Num(c, 'popBorderSize', 0, 4)), border = Colour(c, 'border'),
        bg = Colour(c, 'bg'), bgAlpha = Num(c, 'popBgAlpha', 0, 1),
        titleSize = Num(c, 'popTitleSize', 6, 32), nameSize = Num(c, 'popNameSize', 6, 32), bodySize = Num(c, 'popBodySize', 6, 32),
        outline = S.Text(c.popTextOutline) and OUTLINE[c.popTextOutline] and c.popTextOutline or 'none',
        titleMode = S.Text(c.popTitleColour) and TITLE_MODES[c.popTitleColour] and c.popTitleColour or 'accent',
        title = Colour(c, 'title'), body = Colour(c, 'body'),
        pushed = Feel('popPushedType','pushedTextureType'), highlight = Feel('popHighlightType','highlightTextureType'), feelClass = c.popFeelClass == true,
        feelBorder = math.floor(Num(c, 'popFeelBorder', 1, 10)), feel = feel, ownFeel = ownFeel}
end

-- Public Gear button-style settings, read from and written to Gear's own keys.
N.FEEL_TYPES={[0]='Match Action Bars',[1]='Light',[2]='Medium',[3]='Strong',[4]='Solid Color',[5]='Border',[6]='None'}
local FEEL_KEYS = {pushedType = 'popPushedType', highlightType = 'popHighlightType', feelClassColor = 'popFeelClass', feelBorderSize = 'popFeelBorder'}
N.FeelSettings = setmetatable({}, {
    __index = function(_, k)
        local c = ns.Char()
        if k == 'feelColor' then
            local v, own = Colour(c, 'feel')
            return own and {r = v[1], g = v[2], b = v[3], a = v[4] or 1} or nil
        end
        -- false stays false: Class Colored off is our own choice, never "follow the action bars".
        if FEEL_KEYS[k] then return c[FEEL_KEYS[k]] end
        return nil
    end,
    __newindex = function(_, k, v)
        local c = ns.Char()
        if k == 'pushedType' or k == 'highlightType' then c[FEEL_KEYS[k]] = S.Number(v) and v >= 0 and v <= 6 and v or 0
        elseif k == 'feelClassColor' then c.popFeelClass = v == true
        elseif k == 'feelBorderSize' then if S.Number(v) and v >= 1 and v <= 10 then c.popFeelBorder = v end
        elseif k == 'feelColor' then
            c.popColours.feel = S.Table(v) and S.Number(v.r) and S.Number(v.g) and S.Number(v.b) and {v.r, v.g, v.b, S.Number(v.a) and v.a or 1} or nil
        end
    end})

-- Four plain edges on our own frame: the border fallback, and the local Border button feel.
local function Edges(frame, key, on, px, r, g, b, a)
    local e = frame[key]
    if not on then if e then for _, t in ipairs(e) do t:Hide() end end return end
    if not e then
        e = {}
        for i = 1, 4 do local t = frame:CreateTexture(nil, 'OVERLAY', nil, 7); t:SetTexture(WHITE); e[i] = t end
        frame[key] = e
    end
    e[1]:ClearAllPoints(); e[1]:SetPoint('TOPLEFT'); e[1]:SetPoint('TOPRIGHT'); e[1]:SetHeight(px)
    e[2]:ClearAllPoints(); e[2]:SetPoint('BOTTOMLEFT'); e[2]:SetPoint('BOTTOMRIGHT'); e[2]:SetHeight(px)
    e[3]:ClearAllPoints(); e[3]:SetPoint('TOPLEFT'); e[3]:SetPoint('BOTTOMLEFT'); e[3]:SetWidth(px)
    e[4]:ClearAllPoints(); e[4]:SetPoint('TOPRIGHT'); e[4]:SetPoint('BOTTOMRIGHT'); e[4]:SetWidth(px)
    for _, t in ipairs(e) do t:SetVertexColor(r, g, b, a); t:Show() end
end

local function Position()
    local p = ns.Char().popPos
    if S.Table(p) and S.Text(p.point) and S.Number(p.x) and S.Number(p.y) then return p end
    return DEFAULT_POS
end
local function ApplyPosition()
    if not holder then return end
    local p = Position()
    holder:ClearAllPoints()
    holder:SetPoint(p.point, UIParent, S.Text(p.relPoint) and p.relPoint or p.point, p.x, p.y)
end
-- The holder stays at scale 1, so a scale change never moves the saved position; the cards scale.
local function StyleHolder(look)
    if not holder then return end
    holder:SetSize(look.width * look.scale, 64 * look.scale)
    holder:SetFrameStrata(look.strata)
    holder:SetAlpha(look.alpha)
end
local function Holder()
    if holder then return holder end
    holder = CreateFrame('Frame', 'FHKGearPopUps', UIParent)
    StyleHolder(N.Look())
    ApplyPosition()
    return holder
end

local function Restack()
    if not holder then return end
    local y, gap = 0, N.Look().spacing
    for _, card in ipairs(cards) do
        if card:IsShown() then
            card:ClearAllPoints()
            card:SetPoint('TOP', holder, 'TOP', card.entering and 24 or 0, -y)
            local h = S.Read(card.GetHeight, card)
            y = y + (S.Number(h) and h or 64) + gap
        end
    end
end
-- Pushed and highlight are self-contained, with native action-bar art when that addon is loaded.
-- None on both (the default) changes nothing and costs nothing until a type is chosen.
local function FeelRGBA(look)
    local r, g, b = look.feel[1], look.feel[2], look.feel[3]
    if look.feelClass then r, g, b = ClassColour() end
    return r, g, b, look.feel[4] or 1
end
local function LocalFeel(button, look)
    button.gearFeelLook = look
    Edges(button, 'gearPushedEdges', false)
    Edges(button, 'gearHighlightEdges', false)
    if button.gearFeelScripts or not button.HookScript then return end
    button.gearFeelScripts = true
    button:HookScript('OnMouseDown', function(b)
        local l = b.gearFeelLook
        if l and l.pushed == 5 then local r, g, bl, a = FeelRGBA(l); Edges(b, 'gearPushedEdges', true, l.feelBorder, r, g, bl, a) end
    end)
    button:HookScript('OnMouseUp', function(b) Edges(b, 'gearPushedEdges', false) end)
    button:HookScript('OnEnter', function(b)
        local l = b.gearFeelLook
        if l and l.highlight == 5 then local r, g, bl, a = FeelRGBA(l); Edges(b, 'gearHighlightEdges', true, l.feelBorder, r, g, bl, a) end
    end)
    button:HookScript('OnLeave', function(b) Edges(b, 'gearHighlightEdges', false) end)
end
local function ApplyFeel(button, look)
    if not button or (look.pushed == 6 and look.highlight == 6 and not button.gearFeel) then return end
    button.gearFeel = true
    LocalFeel(button, look)
    local function Art(kind,index)
        local setter=kind=='Pushed' and button.SetPushedTexture or button.SetHighlightTexture
        if type(setter)~='function' then return end
        local key='gear'..kind..'Art'
        local texture=button[key]
        if index==5 or index==6 then
            setter(button,'');if texture then texture:Hide() end
            return
        end
        if not texture then texture=button:CreateTexture(nil,'OVERLAY');button[key]=texture end
        local native=index<=3 and ns.AddOnLoaded('EllesmereUIActionBars')
        texture:SetTexture(native and ('Interface\\AddOns\\EllesmereUIActionBars\\Media\\highlight-'..(index+1)..'.png') or WHITE)
        texture:SetAllPoints(button)
        local r,g,b,a=FeelRGBA(look)
        -- The core-only install uses the same Light/Medium/Strong intensities without optional media.
        texture:SetVertexColor(r,g,b,a*(not native and index<=3 and index*0.2 or 1))
        texture:SetBlendMode(index==4 and 'BLEND' or 'ADD')
        setter(button,texture)
    end
    Art('Pushed',look.pushed);Art('Highlight',look.highlight)
    if look.highlight==5 and S.Read(button.IsMouseOver,button)==true then
        local r,g,b,a=FeelRGBA(look);Edges(button,'gearHighlightEdges',true,look.feelBorder,r,g,b,a)
    end
end
N.ApplyFeel = ApplyFeel
-- A small Ellesmere-style button, the planner's look (GEAR-NEW-3 GV-3, GEAR3R-1; ns.PaintButton): Ellesmere's button
-- fill, a white border and label that brighten on hover; Equip, the primary action, keeps the accent.
local function SmallButton(parent, text, primary)
    local b = CreateFrame('Button', nil, parent)
    b:SetSize(86, 22)
    b.primary, b.gearTokens = primary and true or nil, ns.ButtonTokens()
    b.gearBg = b:CreateTexture(nil, 'BACKGROUND'); b.gearBg:SetAllPoints()
    b.border = Border(b, 1, 1, 1, 1)
    b.label = Font(b, 11, 1, 1, 1)
    b.label:SetPoint('CENTER'); b.label:SetText(text)
    b:SetScript('OnEnter', function() ns.PaintButton(b, true, Accent()) end)
    b:SetScript('OnLeave', function() ns.PaintButton(b, false, Accent()) end)
    ns.PaintButton(b, false, Accent())
    return b
end
local function Dismiss(card)
    if card.sample then return end -- the page preview stays until the page goes
    card:Hide(); Restack()
end
local function Card(parent)
    local card = CreateFrame('Frame', nil, parent)
    card:SetSize(320, 64)
    card:EnableMouse(true)
    card.bg = card:CreateTexture(nil, 'BACKGROUND'); card.bg:SetAllPoints()
    -- Our own border frame, so Ellesmere's ApplyBorderStyle can draw solid or textured borders on it.
    card.borderFrame = CreateFrame('Frame', nil, card)
    card.borderFrame:SetAllPoints(card)
    local level = S.Read(card.GetFrameLevel, card)
    if S.Number(level) then card.borderFrame:SetFrameLevel(level + 1) end
    card.stripe = card:CreateTexture(nil, 'ARTWORK')
    card.stripe:SetPoint('TOPLEFT'); card.stripe:SetPoint('BOTTOMLEFT'); card.stripe:SetWidth(2)
    local iconFrame = CreateFrame('Frame', nil, card)
    iconFrame:SetSize(36, 36); iconFrame:SetPoint('TOPLEFT', 12, -12)
    card.icon = iconFrame:CreateTexture(nil, 'ARTWORK'); card.icon:SetAllPoints(); card.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    card.iconBorder = Border(iconFrame, 1, 1, 1, 0.6)
    card.iconFrame = iconFrame
    card.title = Font(card, 11); card.title:SetPoint('TOPLEFT', iconFrame, 'TOPRIGHT', 10, 1)
    card.name = Font(card, 13); card.name:SetPoint('TOPLEFT', card.title, 'BOTTOMLEFT', 0, -3)
    card.name:SetJustifyH('LEFT'); card.name:SetWordWrap(false)
    card.detail = Font(card, 11, 0.7, 0.7, 0.7); card.detail:SetPoint('TOPLEFT', card.name, 'BOTTOMLEFT', 0, -3)
    card.detail:SetJustifyH('LEFT'); card.detail:SetWordWrap(false)
    card.stats = Font(card, 11, 0.85, 0.85, 0.85); card.stats:SetPoint('TOPLEFT', card.detail, 'BOTTOMLEFT', 0, -3)
    card.stats:SetJustifyH('LEFT'); card.stats:SetWordWrap(false)
    local close = CreateFrame('Button', nil, card)
    close:SetSize(14, 14); close:SetPoint('TOPRIGHT', -8, -8)
    local closeTex = close:CreateTexture(nil, 'ARTWORK'); closeTex:SetAllPoints()
    local e = E()
    closeTex:SetTexture(e and e.ICONS_PATH and (e.ICONS_PATH .. 'eui-close.png') or 'Interface\\Buttons\\UI-StopButton')
    close:SetAlpha(0.4)
    close:SetScript('OnEnter', function() close:SetAlpha(0.8) end)
    close:SetScript('OnLeave', function() close:SetAlpha(0.4) end)
    close:SetScript('OnClick', function() Dismiss(card) end)
    card.equip = SmallButton(card, 'Equip', true); card.equip:SetPoint('BOTTOMRIGHT', -10, 10)
    card.never = SmallButton(card, 'Never Equip', false); card.never:SetPoint('RIGHT', card.equip, 'LEFT', -6, 0)
    -- Fade out after the chosen time; hovering keeps it.
    local fade = card:CreateAnimationGroup()
    local alpha = fade:CreateAnimation('Alpha')
    alpha:SetFromAlpha(1); alpha:SetToAlpha(0); alpha:SetDuration(0.4)
    fade:SetScript('OnFinished', function() card:Hide(); card:SetAlpha(1); Restack() end)
    card.fade, card.alpha = fade, alpha
    -- Entrance: slide in from the right while fading in, eased out (Ellesmere animations use smoothing).
    local enter = card:CreateAnimationGroup()
    local slide = enter:CreateAnimation('Translation')
    slide:SetOffset(-24, 0); slide:SetDuration(0.25); slide:SetSmoothing('OUT')
    local appear = enter:CreateAnimation('Alpha')
    appear:SetFromAlpha(0); appear:SetToAlpha(1); appear:SetDuration(0.25); appear:SetSmoothing('OUT')
    enter:SetScript('OnPlay', function() card:SetAlpha(1) end)
    enter:SetScript('OnFinished', function() card.entering = false; Restack() end)
    card.enter = enter
    card:SetScript('OnEnter', function(self)
        self.fade:Stop(); self:SetAlpha(1)
        if self.link and GameTooltip then GameTooltip:SetOwner(self, 'ANCHOR_RIGHT'); S.Call('pop-up tooltip', GameTooltip.SetHyperlink, GameTooltip, self.link); GameTooltip:Show() end
    end)
    card:SetScript('OnLeave', function(self)
        if GameTooltip then GameTooltip:Hide() end
        -- Preview and sample cards stay until the eye or the page ends them.
        if self.preview or self.sample then return end
        self.alpha:SetStartDelay(2); self.fade:Play()
    end)
    card:SetScript('OnMouseUp', function(self, button) if button == 'RightButton' then Dismiss(self) end end)
    return card
end
local function SetFont(fs, size, outline)
    if not fs then return end
    if not fs.gearFontPath then
        local path = S.Read(fs.GetFont, fs)
        local e = E()
        fs.gearFontPath = S.Text(path) and path or (e and e.EXPRESSWAY) or 'Fonts\\FRIZQT__.TTF'
    end
    S.Call('pop-up font', fs.SetFont, fs, fs.gearFontPath, size, OUTLINE[outline] or '')
    -- Shadow only once chosen, so the default keeps the font's own (none, from MakeFont).
    if (outline == 'shadow' or fs.gearShadow) and fs.SetShadowOffset then
        fs.gearShadow = outline == 'shadow'
        if fs.gearShadow then fs:SetShadowOffset(1, -1); if fs.SetShadowColor then fs:SetShadowColor(0, 0, 0, 1) end
        else fs:SetShadowOffset(0, 0) end
    end
end
local function StyleBorder(card, look)
    local c = look.border
    local r, g, b, a = c[1], c[2], c[3], c[4] or 1
    local key = table.concat({look.borderStyle, look.borderSize, r, g, b, a}, ':')
    if card.borderKey == key then return end
    card.borderKey = key
    local e, f = E(), card.borderFrame
    if e and type(e.ApplyBorderStyle) == 'function' and e.PP and S.Call('pop-up border', e.ApplyBorderStyle, f, look.borderSize, r, g, b, a, look.borderStyle) then return end
    Edges(f, 'gearEdges', look.borderSize > 0, look.borderSize, r, g, b, a)
end
-- Card height for its content: the 0.5.5 heights at the default text sizes, plus any larger text.
local function CardHeight(card, look)
    local base = (card.hasJob and 86 or 62) + (card.hasStats and 14 or 0)
    local grow = (look.titleSize - 11) + (look.nameSize - 13) + (look.bodySize - 11) * (card.hasStats and 2 or 1)
    return math.max(base, base + grow)
end
local function Style(card, look)
    card:SetScale(look.scale)
    card:SetWidth(look.width)
    for _, fs in ipairs({card.name, card.detail, card.stats}) do fs:SetWidth(look.width - 90) end
    card.bg:SetColorTexture(look.bg[1], look.bg[2], look.bg[3], look.bgAlpha)
    StyleBorder(card, look)
    SetFont(card.title, look.titleSize, look.outline)
    SetFont(card.name, look.nameSize, look.outline)
    SetFont(card.detail, look.bodySize, look.outline)
    SetFont(card.stats, look.bodySize, look.outline)
    local r, g, b
    if look.titleMode == 'class' then r, g, b = ClassColour()
    elseif look.titleMode == 'custom' then r, g, b = look.title[1], look.title[2], look.title[3]
    elseif card.greed then r, g, b = ns.Colour('greed') -- colour token (review G12)
    else r, g, b = Accent() end
    card.stripe:SetColorTexture(r, g, b, 1)
    card.title:SetTextColor(r, g, b)
    card.detail:SetTextColor(look.body[1], look.body[2], look.body[3])
    card:SetHeight(CardHeight(card, look))
    ApplyFeel(card.equip, look); ApplyFeel(card.never, look)
end
local function NextCard()
    local max, shown = N.Look().max, 0
    for _, card in ipairs(cards) do if card:IsShown() then shown = shown + 1 end end
    -- All in use (Max Cards): the oldest (top) cards make room.
    for _, card in ipairs(cards) do
        if shown < max then break end
        if card:IsShown() then card.fade:Stop(); card:Hide(); card:SetAlpha(1); shown = shown - 1 end
    end
    for i, card in ipairs(cards) do
        if not card:IsShown() then table.remove(cards, i); cards[#cards + 1] = card; return card end
    end
    local card = Card(Holder()); cards[#cards + 1] = card; return card
end
local function QualityColour(quality)
    local c = ITEM_QUALITY_COLORS and S.Number(quality) and ITEM_QUALITY_COLORS[quality]
    if c and S.Number(c.r) then return c.r, c.g, c.b end
    return 1, 1, 1
end
-- Texts, item, buttons and their actions; Style draws the look.
local function Fill(card, kind, data)
    local info = ns.Items.Read(data.link)
    local quality = info and info.quality
    local name = info and S.Read(C_Item and C_Item.GetItemInfo, data.link) or data.link
    local icon = S.Read(C_Item and C_Item.GetItemIconByID, info and info.id or data.link)
    card.greed = data.greed and true or nil
    card.title:SetText(data.title or 'Gear')
    card.name:SetTextColor(QualityColour(quality))
    card.name:SetText(S.Text(name) and name or data.link)
    card.detail:SetText(data.detail or '')
    card.stats:SetText(data.stats or '')
    -- What the stat line was built from, so a Stat Gain / Stat Loss color change redraws it (0.6.0, E11).
    card.statInfo, card.oldLink = data.statInfo, data.oldLink
    card.icon:SetTexture(icon or 'Interface\\Icons\\INV_Misc_QuestionMark')
    local qr, qg, qb = QualityColour(quality)
    if card.iconBorder and card.iconBorder.SetColor then card.iconBorder:SetColor(qr, qg, qb, 0.8) end
    card.link = data.link
    local job = data.job
    -- Equip only where one click can do it safely (review R4-10): no two-hand swaps, no bag over a full bag.
    local equipable = job ~= nil and not job.follow and (kind == 'preview' or not S.Table(job.info) or not ns.Engine.BagSafe or ns.Engine.BagSafe(job, true))
    card.equip:SetShown(equipable); card.never:SetShown(job ~= nil)
    card.hasJob = job ~= nil
    card.hasStats = S.Text(data.stats) and data.stats ~= '' or false
    if job then
        card.equip:SetScript('OnClick', function()
            -- Only the exact item Gear showed, still in the same bag slot, through auto-equip's safety
            -- checks; the card stays when it cannot go on now.
            if kind == 'preview' or not (ns.Actions and ns.Actions.ManualEquip) then return end
            if ns.Actions.ManualEquip(job) then card:Hide(); Restack() end
        end)
        card.never:SetScript('OnClick', function()
            if kind == 'preview' then return end
            if info and info.id then ns.SetIgnored(info.id, true) end
            card:Hide(); Restack()
        end)
    end
end

-- kind: 'equipped' / 'quest' / 'roll' / 'skill' / 'found' / 'planned' / 'preview'. data: link, title, detail, job (found), greed,
-- persist (preview eye: the card stays until the eye ends it).
function N.Show(kind, data)
    if not S.Table(data) or not S.Text(data.link) or not UIParent then return false end
    local c = ns.Char()
    -- 'planned' (GEAR-NEW-1E3, the Dungeon Reminder) follows its own switch, not Action Pop-Ups; it has no Equip or Never Equip.
    if kind == 'planned' then if not c.plannerDungeonReminder then return false end
    elseif kind == 'found' and not c.popFound then return false
    elseif kind ~= 'found' and kind ~= 'preview' and not c.popActions then return false end
    if S.Read(InCombatLockdown) == true and kind == 'found' then return false end
    local card = NextCard()
    local look = N.Look()
    StyleHolder(look)
    card.preview = kind == 'preview' and data.persist and true or nil
    Fill(card, kind, data)
    Style(card, look)
    card.fade:Stop(); card:SetAlpha(1); card:Show()
    -- The card starts one slide-width to the right, so the entrance ends in place.
    card.enter:Stop(); card.entering = true
    card.alpha:SetStartDelay(math.max(3, math.min(30, S.Number(c.popDuration) and c.popDuration or 8)))
    if not card.preview then card.fade:Play() end
    Restack()
    card.enter:Play()
    return true
end

-- The Pop-Ups page header: one sample card drawn by the real card code, as set up now (0.6.0, E11, E12):
-- the Upgrade Found card (Equip, Never Equip) while that pop-up is on, else an action card, else the card
-- dimmed under "Pop-Ups Are Off". Refilled on every restyle, so the stat colors follow Stat Gain / Loss.
local function SampleKind()
    local c = ns.Char()
    if c.popFound then return 'found' end
    if c.popActions then return 'action' end
    return 'off'
end
N.SampleKind = SampleKind
local function SampleData(kind)
    local link = S.Read(GetInventoryItemLink, 'player', 18) or S.Read(GetInventoryItemLink, 'player', 5) or 'item:2504'
    local stats = ns.ColourCode('gain') .. '+4 Agility|r  ' .. ns.ColourCode('loss') .. '-2 Stamina|r'
    if kind == 'action' then
        return {link = link, title = 'Equipped', detail = '+3.2 (+0.6 DPS) - replaces your old item', stats = stats}
    end
    return {link = link, title = kind == 'off' and 'Pop-Ups Are Off' or 'Upgrade Found', detail = '+1.8 (+0.4 DPS) - replaces your old item',
        stats = stats, job = {bag = -1, slot = -1, target = 18}}
end
local function StyleSample()
    if not sample then return 0 end
    local look = N.Look()
    local kind = SampleKind()
    Fill(sample, 'preview', SampleData(kind))
    Style(sample, look)
    sample:SetAlpha(kind == 'off' and look.alpha * 0.35 or look.alpha)
    -- Fit the header: never wider than the page, whatever the scale.
    local fit = math.max(0.3, math.min(look.scale, (sampleWidth - 40) / look.width))
    sample:SetScale(fit)
    return math.floor(CardHeight(sample, look) * fit + 28 + 0.5)
end
function N.BuildSample(header, width)
    if S.Number(width) and width > 100 then sampleWidth = width end
    -- Built once; every later call and every restyle repaints it in place (no new frames).
    if not sample then
        sample = Card(header)
        sample.sample = true
    end
    -- Ellesmere orphans header children when another page clears the header: take ours back.
    sample:SetParent(header)
    sample:ClearAllPoints(); sample:SetPoint('TOP', header, 'TOP', 0, -14)
    sample:Show()
    sampleHeight = StyleSample()
    return sampleHeight
end
-- Read-only views for diagnostics and the mocked tests: the page sample and the card pool.
function N.SampleCard() return sample end
function N.Cards() return cards end
-- Every look change: the shown cards, the holder and the page sample, in place.
function N.Restyle()
    local look = N.Look()
    if holder then
        StyleHolder(look)
        for _, card in ipairs(cards) do
            Style(card, look)
            -- Stat Gain / Stat Loss colors (E11): a shown card's stat line is rebuilt from what it compared.
            if card.statInfo and card:IsShown() then card.stats:SetText(StatChanges(card.statInfo, card.oldLink) or '') end
        end
        Restack()
    end
    if sample then
        local h = StyleSample()
        if h ~= sampleHeight then
            sampleHeight = h
            local e = E()
            if S.Read(sample.IsVisible, sample) and e and e.UpdateContentHeaderHeight then S.Call('pop-up header height', e.UpdateContentHeaderHeight, e, h) end
        end
    end
end

local function Gain(delta)
    if not S.Number(delta) then return nil end
    local w = ns.Weights.Current()
    if S.Table(w) and S.Number(w.scale) and w.scale > 0 then return ('+%.1f (+%.1f DPS)'):format(delta, delta / w.scale) end
    return ('+%.1f'):format(delta)
end
local function Replaced(oldLink)
    local name = S.Text(oldLink) and S.Read(C_Item and C_Item.GetItemInfo, oldLink)
    return S.Text(name) and ('replaces ' .. name) or nil
end
-- "+4 Agility, +1% Crit, -2 Stamina": the biggest stat changes against the item it replaces.
local SHORT = {Agility = 'Agility', Strength = 'Strength', Stamina = 'Stamina', Intellect = 'Intellect', Spirit = 'Spirit',
    AttackPower = 'AP', RangedAttackPower = 'Ranged AP', Crit = '% Crit', Hit = '% Hit', Armor = 'Armor', DPS = 'DPS'}
StatChanges = function(info, oldLink)
    if not (info and info.stats) then return nil end
    local old = S.Text(oldLink) and ns.Items.Read(oldLink) or nil
    local list = {}
    for stat, label in pairs(SHORT) do
        local diff = (S.Number(info.stats[stat]) and info.stats[stat] or 0) - (old and S.Number(old.stats[stat]) and old.stats[stat] or 0)
        if math.abs(diff) > 0.05 then list[#list + 1] = {stat = stat, label = label, diff = diff} end
    end
    table.sort(list, function(a, b) return math.abs(a.diff) > math.abs(b.diff) end)
    local out = {}
    for i = 1, math.min(4, #list) do
        local e = list[i]
        local amount = (e.stat == 'DPS') and ('%+.1f'):format(e.diff) or ('%+d'):format(e.diff > 0 and math.floor(e.diff + 0.5) or -math.floor(-e.diff + 0.5))
        local colour = ns.ColourCode(e.diff > 0 and 'gain' or 'loss')
        out[#out + 1] = colour .. amount .. (e.label:sub(1, 1) == '%' and e.label or (' ' .. e.label)) .. '|r'
    end
    return #out > 0 and table.concat(out, '  ') or nil
end
N.StatChanges = StatChanges
local function Join(...) local t = {}; for i = 1, select('#', ...) do local v = select(i, ...); if S.Text(v) and v ~= '' then t[#t + 1] = v end end; return table.concat(t, ' - ') end

-- Weapon skill (player: "weapon skill can be levelled on an upgrade"): read live, never from the model cache.
local WEAPON_SLOTS = {16, 17, 18}
local function Skill(info)
    local D = ns.HunterData
    local line = D and info and not info.missing and info.classID == 2 and D.skills[info.subclassID]
    if not line then return nil end
    local data = S.Read(C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID, line)
    if not (S.Table(data) and S.Number(data.rank)) then return nil end
    local rank = data.rank + (S.Number(data.modifier) and data.modifier or 0)
    return {line = line, rank = rank, cap = ns.Level() * D.combat.skillPerLevel, name = S.Text(data.name) and data.name or 'Weapon'}
end
N.Skill = Skill
local function SkillText(info)
    local k = Skill(info)
    if k and k.rank < k.cap then return ('%s skill %d/%d: trains as you use it'):format(k.name, k.rank, k.cap) end
end
function N.Equipped(link, delta, oldLink)
    local info = ns.Items.Read(link)
    return N.Show('equipped', {link = link, title = 'Equipped', detail = Join(Gain(delta), Replaced(oldLink), SkillText(info)), stats = StatChanges(info, oldLink), statInfo = info, oldLink = oldLink})
end
-- Skill Maxed: a worn weapon's skill reaching your cap after real training (25+ points behind),
-- not the few points every level-up adds. The first pass only remembers where each skill stands.
local TRAINED = 25
local behind, skillPrimed = {}, false
function N.SkillCheck()
    for _, slot in ipairs(WEAPON_SLOTS) do
        local link = S.Read(GetInventoryItemLink, 'player', slot)
        local info = S.Text(link) and ns.Items.Read(link) or nil
        local k = info and Skill(info)
        if k then
            local gap = k.cap - k.rank
            if gap > 0 then behind[k.line] = math.max(behind[k.line] or 0, gap)
            else
                if skillPrimed and (behind[k.line] or 0) >= TRAINED then
                    N.Show('skill', {link = link, title = 'Weapon Skill Maxed', detail = ('%s %d/%d: no more misses from skill'):format(k.name, k.rank, k.cap)})
                end
                behind[k.line] = 0
            end
        end
    end
    skillPrimed = true
end
function N.ResetSkills() behind, skillPrimed = {}, false end
function N.QuestReward(link, how)
    return N.Show('quest', {link = link, title = how == 'vendor' and 'Quest Reward: Best Vendor Value' or 'Quest Reward: Upgrade', greed = how == 'vendor'})
end
-- Dungeon Reminder (GEAR-NEW-1E3): one planned upgrade, "Planned in <instance>", the item in its quality color and "<boss>  +N%".
function N.Planned(link, title, detail)
    return N.Show('planned', {link = link, title = title, detail = detail})
end
function N.Rolled(link, choice)
    return N.Show('roll', {link = link, title = choice == 1 and 'Rolled Need' or 'Rolled Greed', greed = choice ~= 1})
end

-- Upgrade Found: each upgrade Gear will not equip by itself, once per session. The first pass after
-- login only remembers what is already in the bags, so nothing pops up for old items.
local seen, primed, foundQueued = {}, false, nil
function N.ResetFound() seen, primed = {}, false end
-- What auto-equip will really do (review R4-20): a slot you changed by hand, an item Gear took off, or one
-- that failed, is not equipped by itself, so it gets a card.
local function WillAutoEquip(job)
    return ns.Automating('autoEquip') and ns.AutoEquipAllowed(job.info) and ns.Engine.AutomationSafe(job.info)
        and not job.follow and (not ns.Actions or ns.Actions.Eligible(job)) and (not ns.Engine.BagSafe or ns.Engine.BagSafe(job))
end
local afterCombat = false
-- upgrades: the bag pass's shared BagUpgrades (0.6.0, E23; the markers read the same list), or nil.
local function ScanFound(upgrades)
    foundQueued = nil
    if not ns.FoundPopUps() then return end
    -- Cards cannot show in combat (review GU5): scan once combat ends, so nothing is marked seen unshown.
    if S.Read(InCombatLockdown) == true then afterCombat = true;ns.Want('PLAYER_REGEN_ENABLED', true);return end
    local jobs
    if type(upgrades) == 'function' then jobs = upgrades() else jobs = ns.Engine.BagUpgrades() end
    jobs = jobs or {}
    for _, job in ipairs(jobs) do
        local key = job.info.link
        if not seen[key] then
            seen[key] = true
            if primed and not WillAutoEquip(job) then
                local why = job.reason ~= 'Fills an empty slot' and job.reason or nil
                local worn = S.Read(GetInventoryItemLink, 'player', ns.Engine.Inventory(job.target))
                N.Show('found', {link = key, title = 'Upgrade Found', detail = Join(Gain(job.delta), Replaced(worn)), stats = StatChanges(job.info, worn), statInfo = job.info, oldLink = worn, job = job, why = why})
            end
        end
    end
    primed = true
end
function N.AfterCombat() if afterCombat then afterCombat = false;N.QueueFound() end end
function N.Waiting() return afterCombat end
-- Upgrade Found runs in the next bag pass, with the markers and auto-equip (0.6.0, E23).
function N.QueueFound()
    if not ns.FoundPopUps() then return end
    if ns.QueueBagPass then ns.QueueBagPass({found = true}); return end
    if foundQueued and S.Time() - foundQueued < 2 then return end
    foundQueued = S.Time()
    if not S.Call('pop-up scan', C_Timer and C_Timer.After, 0.6, ScanFound) then ScanFound() end
end
N.ScanFound = ScanFound

-- persist (the preview eye): the two cards stay, restyling live, until the eye, the page or the panel ends them.
function N.Preview(persist)
    local link = S.Read(GetInventoryItemLink, 'player', 18) or S.Read(GetInventoryItemLink, 'player', 5) or 'item:2504'
    N.PreviewOff()
    N.Show('preview', {link = link, title = 'Equipped', detail = '+3.2 (+0.6 DPS) - replaces your old item', persist = persist})
    N.Show('preview', {link = link, title = 'Upgrade Found', detail = '+1.8 - above your Auto-Equip rarity', job = {bag = -1, slot = -1, target = 18}, persist = persist})
end
function N.PreviewShowing()
    for _, card in ipairs(cards) do if card.preview and card:IsShown() then return true end end
    return false
end
function N.PreviewOff()
    local any = false
    for _, card in ipairs(cards) do if card.preview then card.preview = nil; if card:IsShown() then card:Hide(); any = true end end end
    if any then Restack() end
end

-- Ellesmere Unlock Mode: move the pop-ups like any Ellesmere element.
local registered = false
function N.RegisterUnlock()
    if registered or not (EUI and EUI.RegisterUnlockElements and EUI.MakeUnlockElement) then return end
    registered = true
    S.Call('pop-up unlock', EUI.RegisterUnlockElements, EUI, {EUI.MakeUnlockElement({
        key = 'FHKGear_PopUps', label = 'Gear Pop-Ups', group = 'Forever Gear Companion', order = 900,
        isHidden = function() local c = ns.Char(); return not (c.popActions or c.popFound or c.plannerDungeonReminder) end,
        getFrame = function() return Holder() end,
        getSize = function() local look = N.Look(); return look.width * look.scale, 64 * look.scale end,
        savePos = function(_, point, relPoint, x, y) ns.Char().popPos = {point = point, relPoint = relPoint, x = x, y = y}; ApplyPosition() end,
        loadPos = function() return Position() end,
        clearPos = function() ns.Char().popPos = nil; ApplyPosition() end,
        applyPos = function() Holder(); ApplyPosition() end,
        noResize = true,
    })}, ADDON)
end
-- Gear's module Reset (ns.ResetSettings) puts the cards back where they started; no section Reset moves them (G-NEW-34 Q3).
function N.ResetPosition() ns.Char().popPos = nil; ApplyPosition() end
