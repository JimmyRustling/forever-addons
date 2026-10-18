if EUI_CLIENT_BLOCKED then return end
-- Keyboard-First Key Labels (Core, every class; NEEDS G-39). Moved out of HunterPolish.lua (audit
-- Batch 2b P6, 2026-10-07; player: "class specific files should be class specific"); the Hunter
-- action-bar polish preset that shared that file left the published plugin (audit C4). Same setting key (keyboardKeyLabels), same behaviour.
-- Runtime on the Bootstrap kit: PLAYER_LOGIN and UPDATE_BINDINGS through the event hub (key
-- 'keyLabels'; the binding event only while the labels are on), the action bars module through
-- the guarded accessor (NS.EUIModule). The Action Bars > Bars page header (G-NEW-36) is at the end of the file.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
-- Keyboard-first key labels (player request): a button bound to both a keyboard
-- key and a mouse side-button output shows the keyboard key (Shift-G -> "SG", not "SF12"), and
-- Insert/Delete shorten so labels are never cut off. Runs after Ellesmere paints
-- its labels; text only, bindings are untouched.
-- CUT-F4 (F4.CUT-1, cut list C28; CHARTER B4, AGENTS P1: no owner defaults): which keys a gaming mouse's side buttons
-- send (a Razer Naga on its Synapse outputs, for example) is personal setup. A keybind addon hands them over through
-- NS.SetEllesmereNagaKeys(map): {[key] = label}, a plain key ('F9') matching with any modifier, a chord
-- ('CTRL-SHIFT-B') exactly; labels of 1 to 4 characters; at most 32 entries. Empty by default: no key counts as a
-- side button and every label shows as Ellesmere draws it.
local NAGA,NAGA_CHORD={},{}
local nagaSet=false
local MAX_NAGA=32
local COMMANDS={MainBar='ACTIONBUTTON',Bar2='MULTIACTIONBAR1BUTTON',Bar3='MULTIACTIONBAR2BUTTON',
    Bar4='MULTIACTIONBAR3BUTTON',Bar5='MULTIACTIONBAR4BUTTON',Bar6='MULTIACTIONBAR5BUTTON',
    Bar7='MULTIACTIONBAR6BUTTON',Bar8='MULTIACTIONBAR7BUTTON'}
local function Public(v) return not (issecretvalue and issecretvalue(v)) end
local function IsNaga(key) return NAGA[key:match('[^%-]+$') or ''] or NAGA_CHORD[key] end
-- The map a keybind addon hands over (see above); returns whether any entry was taken. A bad entry is skipped.
function NS.SetEllesmereNagaKeys(map)
    for k in pairs(NAGA) do NAGA[k]=nil end
    for k in pairs(NAGA_CHORD) do NAGA_CHORD[k]=nil end
    nagaSet=false
    if type(map)=='table' and not (issecretvalue and issecretvalue(map)) then
        local n=0
        for k,v in pairs(map) do
            if n>=MAX_NAGA then break end
            if type(k)=='string' and k:match('^[%u%d%-]+$') and type(v)=='string' and #v>=1 and #v<=4 then
                if k:find('%-') then NAGA_CHORD[k]=v else NAGA[k]=v end
                n=n+1;nagaSet=true
            end
        end
    end
    if NS.HookEllesmereKeyboardLabels and NS.EllesmereKeyboardLabelsOn and NS.EllesmereKeyboardLabelsOn() then NS.HookEllesmereKeyboardLabels() end
    if NS.RefreshEllesmereActionHistoryNaga then NS.RefreshEllesmereActionHistoryNaga() end
    return nagaSet
end
function NS.EllesmereNagaKeysSet() return nagaSet end
-- A key's side-button label (Recent Action History's Naga Button Labels): the chord or the base key's label, with the
-- modifiers in front through short(prefix); nil while the key is not a side-button output.
function NS.EllesmereNagaLabel(key,short)
    if not nagaSet or type(key)~='string' then return nil end
    short=short or function(s) return s end
    for chord,label in pairs(NAGA_CHORD) do
        if key==chord then return label end
        if key:sub(-#chord-1)=='-'..chord then return short(key:sub(1,-#chord-1))..label end
    end
    local base=key:match('[^%-]+$')
    if base and NAGA[base] then return short(key:sub(1,-#base-1))..NAGA[base] end
end
-- Labels over three characters were cut off on 30-unit buttons ("SM..." for
-- Shift-wheel, audit 2026-10-03): the wheel is WU/WD, and a label that is still
-- long writes its modifiers in narrower lower case so the key stays whole.
local MODIFIERS={CTRL='C',ALT='A',SHIFT='S',META='M'}
function NS.EllesmereKeyboardLabel(key)
    local mods,base='',key
    while true do
        local m,rest=base:match('^(%u+)%-(.+)$')
        if not (m and MODIFIERS[m]) then break end
        mods,base=mods..MODIFIERS[m],rest
    end
    base=base:gsub('MOUSEWHEELUP','WU'):gsub('MOUSEWHEELDOWN','WD'):gsub('BUTTON','M')
        :gsub('INSERT','Ins'):gsub('DELETE','Del'):gsub('CAPSLOCK','Caps')
    local text=mods..base
    if #text>3 then text=mods:lower()..base end
    return text
end
-- The first keyboard key among the bindings, else the first key: a select walk, no table (RF-CORE-29).
local function FirstKeyboard(...)
    local first
    for i=1,select('#',...) do
        local key=(select(i,...))
        if type(key)=='nil' then break end -- as ipairs did: stop at the first missing key
        if Public(key) and type(key)=='string' then
            first=first or key
            if not IsNaga(key) then return key end
        end
    end
    return first
end
local function KeyboardFirst(command) return FirstKeyboard(GetBindingKey(command)) end
-- Off until the player switches it on (publishing rule: never change someone else's look unasked).
function NS.EllesmereKeyboardLabelsOn()
    local v=type(FHKEllesmereDB)=='table' and FHKEllesmereDB.keyboardKeyLabels
    if v==nil then return false end
    return v~=false
end
local function ActionBars() return NS.EUIModule and NS.EUIModule('EllesmereUIActionBars') end
-- Plugin rules (compliance 2026-10-06): no hook on Ellesmere's ApplyFontsForBar. Each
-- button's HotKey font string carries a hook on its own SetText (a widget method), so
-- whichever code writes the label (Ellesmere's font pass, Blizzard's binding update), our
-- keyboard label follows in the same frame. Buttons are found on login and binding changes.
local labelled=setmetatable({},{__mode='k'}) -- HotKey font string -> {bar, index}
local writing
local function Relabel(hk)
    local spot=labelled[hk]
    if writing or not spot or not NS.EllesmereKeyboardLabelsOn() then return end
    local ns=ActionBars()
    local p=ns and ns.EAB and ns.EAB.db and ns.EAB.db.profile
    local s=p and p.bars and p.bars[spot[1]]
    if s and s.hideKeybind then return end
    local key=KeyboardFirst(COMMANDS[spot[1]]..spot[2])
    if not key then return end
    local text=NS.EllesmereKeyboardLabel(key)
    local shown=hk:GetText()
    if Public(shown) and shown==text then return end
    writing=true;hk:SetText(text);writing=nil
end
function NS.RelabelEllesmereBar(barKey)
    if not NS.EllesmereKeyboardLabelsOn() then return end
    local ns=ActionBars()
    local prefix=COMMANDS[barKey]
    local buttons=ns and ns.barButtons and ns.barButtons[barKey]
    if not prefix or type(buttons)~='table' then return end
    for i,btn in ipairs(buttons) do
        local hk=btn and btn.HotKey
        if hk and hk.SetText then
            if not labelled[hk] then
                labelled[hk]={barKey,i}
                hooksecurefunc(hk,'SetText',Relabel)
            else labelled[hk][1],labelled[hk][2]=barKey,i end
            Relabel(hk)
        end
    end
end
local KEY='keyLabels'
local function Relabel0() NS.HookEllesmereKeyboardLabels() end
-- A burst of UPDATE_BINDINGS relabels once, next frame (the core's coalescer, F4.RF-CORESVC, PERF-03).
local function OnBindings() NS.Soon(KEY..'.relabel',Relabel0) end
-- Labels every bar while on; follows binding changes only while on (zero events while off).
function NS.HookEllesmereKeyboardLabels()
    if not NS.EllesmereKeyboardLabelsOn() then NS.Off('UPDATE_BINDINGS',KEY);return end
    NS.On('UPDATE_BINDINGS',KEY,OnBindings)
    for key in pairs(COMMANDS) do NS.RelabelEllesmereBar(key) end
end
NS.On('PLAYER_LOGIN',KEY..'.boot',function()
    NS.Off('PLAYER_LOGIN',KEY..'.boot')
    if C_Timer and C_Timer.After then C_Timer.After(1,Relabel0) else Relabel0() end
    -- The Bars page header, every class (G-NEW-36; RefinementOptions loads last, the page reads its builder when built).
    if NS.RegisterEllesmerePagePreview then NS.RegisterEllesmerePagePreview('actionbars','Bars',NS.BuildEllesmereBarsPreview) end
end)

-- Action Bars > Bars page header (G-NEW-36, F4.RR26; scopes/G-NEW-36-bars-header-key-labels.md with G36R-1..9), every
-- class: one composed mock, centred, no captions (N2): an action button with its key label, then the Cooldown Manager
-- icon with its key label and, for a class with groups, the shared cooldown split (CoreSharedCooldownSplit.lua paints
-- that part). No label is computed here: each is read back from the live font string Ellesmere and our label passes
-- wrote (text, font, color, justification, point, shown, alpha; widget getters on Ellesmere's and Blizzard's frames,
-- Tier A/B; no hook, no `_` read, no Ellesmere function called). The button is the public EABButton<slot> (G36R-1)
-- whose secure action attribute reads that slot (G36R-2): a slot of the Cooldown Manager part's spell
-- (C_ActionBar.FindSpellActionButtons) bound to a keyboard key and a Naga output first (G36R-4: one Keyboard-First
-- relabels), then such a button on the first bars, then the spell's slot, then EABButton1; none (no Action Bars module)
-- draws no button. The Cooldown Manager key is the item's one font string left once Blizzard's charge, stack and
-- cooldown texts are set aside (G36R-7), else none. Repainted in place on each page refresh, which every companion
-- setter queues a frame after its live label pass ran (N4). Keyboard-First switched off shows what the live button
-- shows: Ellesmere's own label returns at its next redraw (the row's tooltip says so). Zero cost while the panel is
-- closed: no event, timer or hook.
local BTN_MIN,BTN_MAX,BTN_SIZE,GAP,SCAN,MAX_SLOTS,ZOOM=12,64,36,12,48,12,.08
local FONT=EUI.EXPRESSWAY or 'Fonts\\FRIZQT__.TTF'
local KEYS_ROW={'KEY LABELS AND MENU','Keyboard-First Key Labels'}
local CDM_ROW={'COOLDOWN KEY LABELS','Clear Manual Labels'}
local BARS_MAP={button=KEYS_ROW,key=KEYS_ROW,cdm=CDM_ROW,cdmKey=CDM_ROW}
local heads=setmetatable({},{__mode='k'}) -- header -> our parts on it (made once per header)
local function KeyKind(key) if not Public(key) or type(key)~='string' then return 0 end return IsNaga(key) and 2 or 1 end
-- Bound to a keyboard key and a Naga output (the buttons Keyboard-First relabels).
local function Dual(btn)
    local cmd=btn.commandName
    if not Public(cmd) or type(cmd)~='string' or type(GetBindingKey)~='function' then return false end
    local a,b,c,d=GetBindingKey(cmd)
    a,b,c,d=KeyKind(a),KeyKind(b),KeyKind(c),KeyKind(d)
    return (a==1 or b==1 or c==1 or d==1) and (a==2 or b==2 or c==2 or d==2)
end
-- The slot from the secure attribute (never btn.action: protected, Ellesmere reads it the same way).
local function ActionSlot(btn)
    if type(btn.GetAttribute)~='function' then return nil end
    return NS.SafeNumber(tonumber((NS.SafeRead(btn.GetAttribute,btn,'action'))))
end
local function IconTexture(btn)
    local icon=btn.icon
    local tex=type(icon)=='table' and type(icon.GetTexture)=='function' and NS.Plain(icon:GetTexture()) or nil
    if type(tex)=='number' or type(tex)=='string' then return tex end
    return nil
end
local function Sample(spell)
    local first
    local C=C_ActionBar
    local slots=spell and type(C)=='table' and type(C.FindSpellActionButtons)=='function' and NS.SafeRead(C.FindSpellActionButtons,spell) or nil
    if type(slots)=='table' then
        for i=1,MAX_SLOTS do
            local slot=NS.SafeNumber(slots[i])
            if not slot or slot%1~=0 then break end
            local btn=rawget(_G,'EABButton'..slot)
            if type(btn)=='table' and ActionSlot(btn)==slot then
                if Dual(btn) then return btn end
                first=first or btn
            end
        end
    end
    for i=1,SCAN do
        local btn=rawget(_G,'EABButton'..i)
        if type(btn)=='table' and IconTexture(btn) and Dual(btn) then return btn end
    end
    local one=rawget(_G,'EABButton1')
    return first or (type(one)=='table' and one or nil)
end
-- dst mirrors the live font string src on our box (G36R-3); an unreadable (nil or secret) detail is left out, and a
-- secret, missing or hidden text draws none.
local function Mirror(dst,src,box)
    local text
    if type(src)=='table' and type(src.GetText)=='function' then
        text=NS.SafeString((src:GetText()))
        if type(src.GetFont)=='function' then
            local font,size,flags=src:GetFont()
            font,size=NS.SafeString(font),NS.SafeNumber(size)
            if font and size and size>0 then dst:SetFont(font,size,NS.SafeString(flags) or '') end
        end
        if type(src.GetTextColor)=='function' then
            local r,g,b,a=src:GetTextColor()
            r,g,b=NS.SafeNumber(r),NS.SafeNumber(g),NS.SafeNumber(b)
            if r and g and b then dst:SetTextColor(r,g,b,NS.SafeNumber(a) or 1) end
        end
        local j=type(src.GetJustifyH)=='function' and NS.SafeString((src:GetJustifyH())) or nil
        if j then dst:SetJustifyH(j) end
        local p,rp,x,y
        if type(src.GetPoint)=='function' then local _;p,_,rp,x,y=src:GetPoint(1) end
        p=NS.SafeString(p)
        dst:ClearAllPoints()
        if p then dst:SetPoint(p,box,NS.SafeString(rp) or p,NS.SafeNumber(x) or 0,NS.SafeNumber(y) or 0)
        else dst:SetPoint('TOPRIGHT',box,'TOPRIGHT',0,0) end
        local alpha=type(src.GetAlpha)=='function' and NS.SafeNumber((src:GetAlpha())) or 1
        dst:SetAlpha(math.max(0,math.min(1,alpha)))
        if type(src.IsShown)=='function' and src:IsShown()~=true then text=nil end -- a secret flag reads as hidden
    end
    dst:SetText(text or '')
    dst:SetShown(text~=nil and text~='')
end
-- The Cooldown Manager item's key font string (G36R-7): no allocation, a reused skip set.
local skip=setmetatable({},{__mode='k'})
local found,count
local function IsText(r) return type(r)=='table' and type(r.GetObjectType)=='function' and r:GetObjectType()=='FontString' end
local function Texts(...)
    for i=1,select('#',...) do
        local r=select(i,...)
        if not skip[r] and IsText(r) then found,count=r,count+1 end
    end
end
local function Kids(...)
    for i=1,select('#',...) do
        local c=select(i,...)
        if type(c)=='table' and not skip[c] and type(c.GetRegions)=='function'
            and not (type(c.GetObjectType)=='function' and c:GetObjectType()=='Cooldown') then Texts(c:GetRegions()) end
    end
end
local function KeyText(item)
    for k in pairs(skip) do skip[k]=nil end
    local cd,cc,ap=item.Cooldown,item.ChargeCount,item.Applications
    if type(cd)=='table' then skip[cd]=true end
    if type(cc)=='table' then skip[cc]=true;if type(cc.Current)=='table' then skip[cc.Current]=true end end
    if type(ap)=='table' then skip[ap]=true;if type(ap.Applications)=='table' then skip[ap.Applications]=true end end
    found,count=nil,0
    if type(item.GetRegions)=='function' then Texts(item:GetRegions()) end
    if type(item.GetChildren)=='function' then Kids(item:GetChildren()) end
    local fs=count==1 and found or nil
    found=nil
    return fs
end
local function Coords(tex,icon)
    if type(icon)=='table' and type(icon.GetTexCoord)=='function' then
        local a,b,c,d,e,f,g,h=icon:GetTexCoord()
        local N=NS.SafeNumber
        if N(a) and N(b) and N(c) and N(d) and N(e) and N(f) and N(g) and N(h) then tex:SetTexCoord(a,b,c,d,e,f,g,h);return end
    end
    tex:SetTexCoord(ZOOM,1-ZOOM,ZOOM,1-ZOOM)
end
local function KeyString(frame)
    local t=CreateFrame('Frame',nil,frame)
    t:SetAllPoints(frame);t:EnableMouse(false)
    t:SetFrameLevel((NS.SafeNumber(frame:GetFrameLevel()) or 1)+3) -- over the swipe and the split half
    local fs=t:CreateFontString(nil,'OVERLAY')
    fs:SetFont(FONT,10,'OUTLINE')
    return fs
end
local function Make(header)
    local h={header=header,row=CreateFrame('Frame',nil,header)}
    h.row:EnableMouse(false)
    local b=CreateFrame('Frame',nil,h.row)
    b:EnableMouse(false)
    b.art=b:CreateTexture(nil,'ARTWORK')
    b.art:SetAllPoints(b)
    if NS.AddEllesmereFrameBorder then NS.AddEllesmereFrameBorder(b) end
    b.key=KeyString(b)
    h.button=b
    heads[header]=h
    return h
end
local function Paint(h)
    local header,row,b=h.header,h.row,h.button
    if row:GetParent()~=header then row:SetParent(header) end -- detached by a page rebuild (RU-01)
    local box,cdm,item,spell
    if NS.BuildEllesmereCdmHeaderPart then box,cdm,item,spell=NS.BuildEllesmereCdmHeaderPart(row) end
    local btn=Sample(spell)
    local bw=0
    if btn then
        local w=type(btn.GetWidth)=='function' and NS.SafeNumber((NS.SafeRead(btn.GetWidth,btn))) or nil
        bw=w and math.floor(math.min(BTN_MAX,math.max(BTN_MIN,w))+.5) or BTN_SIZE
        b:SetSize(bw,bw)
        b.art:SetTexture(IconTexture(btn))
        Coords(b.art,btn.icon)
        Mirror(b.key,btn.HotKey,b)
        b:Show()
    else b:Hide() end
    if box then
        h.cdmKey=h.cdmKey or KeyString(box)
        Mirror(h.cdmKey,item and KeyText(item) or nil,box)
    end
    local cw=box and cdm or 0
    local total=bw+cw+((bw>0 and cw>0) and GAP or 0)
    local tall=math.max(bw,cw)
    if total>0 then
        row:ClearAllPoints();row:SetPoint('TOP',header,'TOP',0,-12);row:SetSize(total,tall);row:Show()
        if bw>0 then b:ClearAllPoints();b:SetPoint('LEFT',row,'LEFT',0,0) end
        if box then box:ClearAllPoints();box:SetPoint('RIGHT',row,'RIGHT',0,0) end
    else row:Hide() end
    -- Hits (N6, G36R-5): the button and its key lead to Keyboard-First Key Labels; the Cooldown Manager key (and the
    -- icon of a class without the split, whose icon leads to the split's master) to Macro Modifier Key Labels, or to
    -- Clear Manual Labels where that row is absent (CdmLabels.lua shows the toggle once macro groups are handed over).
    local owner=h.owner
    if owner and NS.PreviewPaintBegin then
        CDM_ROW[2]=(type(NS.groups)=='table' and next(NS.groups)~=nil) and 'Macro Modifier Key Labels' or 'Clear Manual Labels'
        NS.PreviewPaintBegin(owner,header)
        if bw>0 then NS.PreviewHit(owner,b,'button');NS.PreviewHit(owner,b.key,'key') end
        if box then
            local S=NS.SharedCooldownSplit
            if not (S and S.HasGroups()) then NS.PreviewHit(owner,box,'cdm') end
            NS.PreviewHit(owner,h.cdmKey,'cdmKey')
        end
        NS.PreviewPaintEnd(owner)
    end
    local height=total>0 and tall+24 or 0
    if h.height and h.height~=height and NS.SetEllesmereHeaderHeight then NS.SetEllesmereHeaderHeight(height) end
    h.height=height
    return height
end
function NS.BuildEllesmereBarsPreview(header,width)
    if (EUI.IsSearchPrebuild and EUI.IsSearchPrebuild()) or type(header)~='table' then return 0 end
    local h=heads[header] or Make(header)
    h.owner=NS.PreviewOwner and NS.PreviewOwner('barsHeader','keys',BARS_MAP) or nil
    h.height=nil
    local height=Paint(h)
    -- One repaint per page refresh, registered with each page build (Ellesmere keeps the list with the page).
    if type(EUI.RegisterWidgetRefresh)=='function' then
        pcall(EUI.RegisterWidgetRefresh,function()
            if type(header.IsVisible)~='function' or header:IsVisible() then Paint(h) end
        end)
    end
    return height
end
NS.EllesmereBarsPreviewParts=function(header) return heads[header] end -- read by the mocked tests and the dev kit
