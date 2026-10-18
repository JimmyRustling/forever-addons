if EUI_CLIENT_BLOCKED then return end
-- Loot Highlights (core: every class; G-NEW-38, scopes/G-NEW-38-loot-highlights.md revision 2, ROADMAP F4.G38).
-- A small colored tag at the top left of an item's icon: a bag worth having, a recipe, a potion-like consumable, a
-- trade good (the rules are CoreLootValue.lua's, G-NEW-38 s5.2). Quality is not ours: the game, Ellesmere's Blizzard
-- Skin and the Loot Left Behind toast accent already show it, so a grey, a quest item, a white weapon and a currency
-- get no tag. Two hosts, each with its own Show On tick:
--   Loot Window: Blizzard's loot rows (Ellesmere-skinned when Blizzard Skin is on). One post-hook on
--     LootFrameItemElementMixin.Init (Tier A, TIER_C section 3; NS.EUIHook, key lootHighlights), installed at the
--     first enable; the ScrollBox copies the mixin into each row it makes, so rows made after the install carry
--     it. Rows made before are found once, at the install, through LootFrame.ScrollBox:EnumerateFrames() and each
--     gets the same post-hook on its own Init (a row made later is never enumerated, so no row has both hooks and
--     Init paints once, SR-38-2). Init runs per row on open and on every LOOT_SLOT_CHANGED, so the window needs no
--     event of ours; LOOT_OPENED (marks the bag snapshot stale; registers LOOT_CLOSED) and LOOT_CLOSED (stale
--     again; leaves) cost nothing between windows. The tag is two textures on a small frame of ours that is a child
--     of the row's Item button, 3 frame levels above it (Ellesmere's border host sits at +2); nothing is written
--     onto Blizzard's frames or tables, our state is in a weak-keyed table. A missing LootFrame, ScrollBox or
--     mixin leaves this host off and the other one working.
--   Loot Left Behind: the toast rows of CoreLootReminder.lua call the provider this file registers as
--     NS.LootWindow.Tags: Make (two textures with the row), Paint (shows or hides them) and Classify (once per kept
--     record when a close hands them over; a bag snapshot is taken lazily, at that close). A bag's slot count is not
--     readable after the loot window closes, so a toast tags a bag only when a bag slot is empty (unknown stays
--     unknown).
-- Off: no event, timer or frame; after a first enable the Init hook stays installed (hooks cannot be removed) and
-- returns at once. No OnUpdate, no ticker, no allocation per paint. The eye adds the lootTags part to the Warnings >
-- Leveling header (G-NEW-12): four static mini rows, one per category, built once per header box and repainted in
-- place through the same tag paint the live rows use.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
local H={}
NS.LootHighlights=H
local V=NS.LootValue
local KEY='lootHighlights'
local DEFAULTS={enabled=false,lootFrame=true,leftBehind=true,bag=true,recipe=true,consumable=true,trade=true,size=10,alpha=1}
local RANGE={size={6,16},alpha={0,1}}
-- Reset keeps the master (AGENTS P4); Show On and Categories are look and reach of this feature's own tags, so they
-- go back with the size, the opacity and the four colors.
local KEEP={enabled=true}
local TOKENS={bag='lootTagBag',recipe='lootTagRecipe',consumable='lootTagConsumable',trade='lootTagTrade'}
local ORDER={'bag','recipe','consumable','trade'}
local LABELS={bag='Bags',recipe='Recipes',consumable='Consumables',trade='Trade Goods'}
local MAX_ROWS=64

-- Settings: levelingQoL.lootHighlights (levelingQoL is a profile key). Missing reads as the defaults and nothing is
-- written until a setter runs; wrong-typed, out-of-range or secret saved values read as the defaults.
local prepared=setmetatable({},{__mode='k'})
local function Prepare(w)
    for k,d in pairs(DEFAULTS) do
        local v=rawget(w,k)
        if v~=nil then
            local bad=NS.IsSecret(v) or type(v)~=type(d)
            local r=RANGE[k]
            if not bad and r then bad=v~=v or v<r[1] or v>r[2] end
            if bad then w[k]=nil end
        end
    end
    if getmetatable(w)==nil then setmetatable(w,{__index=DEFAULTS}) end
    prepared[w]=true
end
local function Settings(create)
    local s=NS.EllesmereLevelingSettings and NS.EllesmereLevelingSettings()
    if type(s)~='table' then return create and setmetatable({},{__index=DEFAULTS}) or DEFAULTS end -- no settings kit: a setter writes nowhere
    local w=s.lootHighlights
    if type(w)~='table' then
        if not create then return DEFAULTS end
        w={};s.lootHighlights=w
    end
    if not prepared[w] then Prepare(w) end
    return w
end
H.Settings=Settings
local function On() return Settings().enabled==true end
H.On=On
-- A category's tag shows only while the master and that category are on.
local function Wanted(cat) local s=Settings();return cat~=nil and s.enabled==true and s[cat]==true end

local C=NS.Colours or {}
local BLACK={0,0,0}
local function Token(k)
    local c=C[k]
    if type(c)=='table' and NS.SafeNumber(c[1]) and NS.SafeNumber(c[2]) and NS.SafeNumber(c[3]) then return c end
    return BLACK
end
-- n physical pixels in owner's units (style guide 5c): n * PP.perfect / effective scale; n UI units without PP.
local function Px(owner,n)
    local pp=EUI.PP
    local p=type(pp)=='table' and NS.SafeNumber(pp.perfect)
    local es=p and NS.SafeNumber(NS.SafeRead(owner.GetEffectiveScale,owner))
    if p and p>0 and es and es>0 then return n*p/es end
    return n
end
-- The one tag paint every host uses: a 1 px black outline square of Tag Size physical pixels, inset 1 px at the top
-- left of the anchor (an icon), the category color inside it, both at Tag Opacity.
local function PaintTag(back,fill,anchor,owner,cat)
    local s=Settings()
    local size,line=Px(owner,s.size),Px(owner,1)
    local c,o=Token(TOKENS[cat]),Token('lootTagOutline')
    back:ClearAllPoints();back:SetPoint('TOPLEFT',anchor,'TOPLEFT',line,-line)
    back:SetSize(size,size);back:SetColorTexture(o[1],o[2],o[3],s.alpha)
    fill:ClearAllPoints()
    fill:SetPoint('TOPLEFT',back,'TOPLEFT',line,-line);fill:SetPoint('BOTTOMRIGHT',back,'BOTTOMRIGHT',-line,line)
    fill:SetColorTexture(c[1],c[2],c[3],s.alpha)
    back:Show();fill:Show()
end
local function HideTag(back,fill) if back then back:Hide() end if fill then fill:Hide() end end

-------------------------------------------------------------------------------
-- Host 1: the loot window.
-------------------------------------------------------------------------------
local tags=setmetatable({},{__mode='k'}) -- row -> {frame, back, fill}
local installed,windowOpen,hookedMixin=false,false,nil
local function MakeTag(item)
    local f=CreateFrame('Frame',nil,item)
    local level=NS.SafeNumber(NS.SafeRead(item.GetFrameLevel,item))
    if level and f.SetFrameLevel then f:SetFrameLevel(level+3) end
    f:SetAllPoints(item)
    local back=f:CreateTexture(nil,'OVERLAY',nil,1)
    local fill=f:CreateTexture(nil,'OVERLAY',nil,2)
    HideTag(back,fill)
    return {frame=f,back=back,fill=fill}
end
local function PaintRow(row)
    local item=type(row)=='table' and row.Item or nil
    local fn=type(row)=='table' and row.GetSlotIndex or nil
    if type(item)~='table' or type(fn)~='function' then return end
    local ok,slot=pcall(fn,row) -- Blizzard's element data: a boundary read
    local cat=ok and V.SlotCategory(slot) or nil
    if not Wanted(cat) then cat=nil end
    local st=tags[row]
    if not cat then
        if st then st.frame:Hide() end
        return
    end
    if not st then st=MakeTag(item);tags[row]=st end
    PaintTag(st.back,st.fill,st.frame,st.frame,cat)
    st.frame:Show()
end
-- The post-hook body (inside NS.EUIHook's guard: an error of ours is reported once and the hook stands down).
local function OnInit(row)
    if Settings().lootFrame~=true then
        local st=tags[row]
        if st then st.frame:Hide() end
        return
    end
    PaintRow(row)
end
-- The one hook site: Init on the mixin (rows made from now on) or on a row made before the install.
local function HookInit(target) return NS.EUIHook(target,'Init',OnInit,KEY) end
-- The rows of the loot window's ScrollBox, as it enumerates them (bounded): fn(row) for each.
local function EachRow(fn)
    local frame=rawget(_G,'LootFrame')
    local box=type(frame)=='table' and frame.ScrollBox or nil
    if type(box)~='table' or type(box.EnumerateFrames)~='function' then return end
    local ok,iter,t,start=pcall(box.EnumerateFrames,box)
    if not ok or type(iter)~='function' then return end
    local n=0
    for _,row in iter,t,start do
        n=n+1
        if n>MAX_ROWS then break end
        if type(row)=='table' then fn(row) end
    end
end
local function Shown(row) return type(row.IsShown)=='function' and row:IsShown() end
-- A row made before the install keeps the mixin's old Init (the ScrollBox copied the mixin into it), so it needs a hook
-- of its own; a row that carries the mixin hook (its Init is the mixin's current one) or has its own is left alone, so
-- Init paints once.
local function HookRow(row)
    local init=row.Init
    if type(init)~='function' or (hookedMixin and init==hookedMixin.Init) or NS.EUIHooked(row,'Init',KEY) then return end
    HookInit(row)
    if Shown(row) then pcall(PaintRow,row) end
end
local function RepaintRow(row) if Shown(row) then pcall(PaintRow,row) end end
-- First enable: the mixin hook (rows made from now on), then the rows already made, once. False while a piece is
-- missing; the next sync or loot window tries again.
local function Install()
    if installed then return true end
    local mixin=rawget(_G,'LootFrameItemElementMixin')
    if type(mixin)~='table' or type(mixin.Init)~='function' then return false end
    if not HookInit(mixin) then return false end
    installed,hookedMixin=true,mixin
    EachRow(HookRow)
    return true
end
-- One frame after a window opens: rows the ScrollBox had pooled from before the install are active by now (frames
-- released before the install are not enumerated at the install), so they get their own hook and a first paint.
local JOB='lootHighlights.rows'
local function Sweep()
    NS.Driver(JOB,nil)
    EachRow(HookRow)
end
local function OnClosed()
    windowOpen=false
    V.Stale()
    NS.Off('LOOT_CLOSED',KEY)
end
local function OnOpened()
    windowOpen=true
    V.Stale()
    NS.On('LOOT_CLOSED',KEY,OnClosed)
    if not installed then Install() end
    if installed then NS.Driver(JOB,Sweep) end
end
local function HideWindowTags()
    for _,st in pairs(tags) do st.frame:Hide() end
end
local function RepaintWindowTags() EachRow(RepaintRow) end

-------------------------------------------------------------------------------
-- Host 2: the Loot Left Behind toast rows (CoreLootReminder.lua calls this provider).
-------------------------------------------------------------------------------
local T={}
function T.Make(r)
    r.fhkTagBack=r:CreateTexture(nil,'OVERLAY',nil,5)
    r.fhkTagFill=r:CreateTexture(nil,'OVERLAY',nil,6)
    HideTag(r.fhkTagBack,r.fhkTagFill)
end
function T.Paint(r,e)
    local cat=type(e)=='table' and e.tag or nil
    if cat and Settings().leftBehind==true and Wanted(cat) and r.fhkTagBack then
        PaintTag(r.fhkTagBack,r.fhkTagFill,r.icon,r,cat)
    else HideTag(r.fhkTagBack,r.fhkTagFill) end
end
-- One category per kept record, with one bag snapshot taken now (the close).
function T.Classify(list)
    if not (On() and Settings().leftBehind==true) then return end
    V.Stale()
    for i=1,#list do
        local e=list[i]
        e.tag=V.RecordCategory(e)
    end
    V.Stale()
end
local W=NS.LootWindow
if W then W.Tags=T end

-------------------------------------------------------------------------------
-- The eye: the lootTags part of the Warnings > Leveling header.
-------------------------------------------------------------------------------
local SAMPLES={{cat='bag',name='Small Brown Pouch',quality=1,icon='Interface\\Icons\\INV_Misc_Bag_09'},
    {cat='recipe',name='Recipe: Minor Agility',quality=2,icon='Interface\\Icons\\INV_Scroll_03'},
    {cat='consumable',name='Minor Healing Potion',quality=1,icon='Interface\\Icons\\INV_Potion_54'},
    {cat='trade',name='Linen Cloth',quality=1,icon='Interface\\Icons\\INV_Fabric_Linen_01'}}
local CELL_W,CELL_H,CELL_GAP,ICON=150,37,6,37
local QUALITY={[1]={1,1,1},[2]={.12,1,0}}
local headerEye,hp=false,nil
local function QualityRGB(q)
    local r,g,b=NS.SafeRead(C_Item and C_Item.GetItemQualityColor,q)
    r,g,b=NS.SafeNumber(r),NS.SafeNumber(g),NS.SafeNumber(b)
    if r and g and b then return r,g,b end
    local c=QUALITY[q] or QUALITY[1]
    return c[1],c[2],c[3]
end
local function HeaderPart(box)
    if not hp or hp.box~=box then
        local f=CreateFrame('Frame',nil,box)
        hp={box=box,frame=f,cells={}}
        for i=1,#SAMPLES do
            local cell=CreateFrame('Frame',nil,f)
            cell.icon=cell:CreateTexture(nil,'ARTWORK')
            cell.name=cell:CreateFontString(nil,'OVERLAY')
            cell.name:SetJustifyH('LEFT');cell.name:SetWordWrap(false)
            cell.back=cell:CreateTexture(nil,'OVERLAY',nil,5)
            cell.fill=cell:CreateTexture(nil,'OVERLAY',nil,6)
            hp.cells[i]=cell
        end
        f.fhkHits={}
        for i=1,#hp.cells do f.fhkHits[i]={hp.cells[i],'lootTags'} end
    end
    local f=hp.frame
    if not (headerEye and On()) then f:Hide();return f,0,0 end
    local font=NS.SafeString(NS.SafeRead(EUI.GetFontPath),'Fonts\\FRIZQT__.TTF')
    local flags=NS.SafeString(NS.SafeRead(EUI.GetFontOutlineFlag),'OUTLINE')
    for i,sample in ipairs(SAMPLES) do
        local cell=hp.cells[i]
        local col,row=(i-1)%2,math.floor((i-1)/2)
        cell:SetSize(CELL_W,CELL_H)
        cell:ClearAllPoints();cell:SetPoint('TOPLEFT',f,'TOPLEFT',col*(CELL_W+CELL_GAP),-row*(CELL_H+CELL_GAP))
        cell.icon:SetSize(ICON,ICON);cell.icon:ClearAllPoints();cell.icon:SetPoint('TOPLEFT',cell,'TOPLEFT',0,0)
        cell.icon:SetTexture(sample.icon)
        cell.name:SetFont(font,11,flags)
        cell.name:ClearAllPoints();cell.name:SetPoint('LEFT',cell.icon,'RIGHT',6,0);cell.name:SetPoint('RIGHT',cell,'RIGHT',0,0)
        cell.name:SetText(sample.name)
        local r,g,b=QualityRGB(sample.quality)
        cell.name:SetTextColor(r,g,b,1)
        if Wanted(sample.cat) then PaintTag(cell.back,cell.fill,cell.icon,cell,sample.cat) else HideTag(cell.back,cell.fill) end
        cell:Show()
    end
    local w,h=2*CELL_W+CELL_GAP,2*CELL_H+CELL_GAP
    f:SetSize(w,h);f:Show()
    return f,w,h
end
if NS.SetEllesmereLevelingPreviewPart then
    NS.SetEllesmereLevelingPreviewPart('lootTags',25,{lootTags={'LOOT HIGHLIGHTS','Loot Highlights'}},HeaderPart)
end
local function Repaint() if NS.RepaintEllesmereLevelingPreview then NS.RepaintEllesmereLevelingPreview() end end
function H.SetHeaderEye(on) headerEye=on==true;Repaint() end
function H.HeaderPartFrame() return hp and hp.frame end -- the mocked tests

-------------------------------------------------------------------------------
-- Sync: the master, Show On, every setter, a color change and a profile switch (through NS.SyncEllesmereLeveling).
-------------------------------------------------------------------------------
local active=false
function H.Sync()
    if not On() then
        if active then
            active=false
            NS.EUIFeature(KEY,false)
            NS.OffAll(KEY);NS.Driver(JOB,nil)
            windowOpen=false
            V.Stale()
            HideWindowTags()
            if headerEye then headerEye=false;Repaint() end
        end
        return
    end
    active=true
    NS.EUIFeature(KEY,true)
    if Settings().lootFrame==true then
        Install()
        NS.On('LOOT_OPENED',KEY,OnOpened)
        RepaintWindowTags()
    else
        NS.Off('LOOT_OPENED',KEY);NS.Off('LOOT_CLOSED',KEY);NS.Driver(JOB,nil)
        windowOpen=false
        HideWindowTags()
    end
    -- Records kept before a setting changed are classified again, with the bags as they are now.
    local lw=NS.LootWindow
    if lw and lw.State then
        local closes=lw.State().closes
        for i=1,#closes do T.Classify(closes[i]) end
    end
    if headerEye then Repaint() end
end
function H.State()
    local mixin=rawget(_G,'LootFrameItemElementMixin')
    local n=0
    for _ in pairs(tags) do n=n+1 end
    return {on=active,installed=installed,hooked=type(mixin)=='table' and NS.EUIHooked(mixin,'Init',KEY) or false,
        tags=n,windowOpen=windowOpen,headerEye=headerEye}
end
function H.Reset()
    local w=Settings(true)
    for k in pairs(DEFAULTS) do if not KEEP[k] then w[k]=nil end end
    local saved=type(FHKEllesmereDB)=='table' and FHKEllesmereDB.hunterColors
    if type(saved)=='table' then for _,k in pairs(TOKENS) do saved[k]=nil end end
    if NS.ApplyEllesmereHunterColours then NS.ApplyEllesmereHunterColours() end
    if NS.SyncEllesmereLeveling then NS.SyncEllesmereLeveling() else H.Sync() end
    Repaint()
end

-------------------------------------------------------------------------------
-- Options: Warnings > Leveling > LOOT HIGHLIGHTS (RefinementOptions.lua). Four rows and the compact Reset (N13).
-------------------------------------------------------------------------------
local TIP={
    master='Tags bags you can use, recipes, potions and trade goods with a small colored square on the item icon in the loot window and on Loot Left Behind toasts. Quality already shows by color.',
    showOn='Where the tags show. Loot Left Behind toasts need the Loot Left Behind Window.',
    categories='Which kinds of items get a tag. Bags count while a bag slot is empty, then only bigger bags.',
    size='The tag size in pixels.',alpha='How opaque the tags are.',
    reset='Restores Show On, Categories, Tag Size, Tag Opacity and the four colors to their defaults. Loot Highlights stays on or off.',
}
function NS.AddEllesmereLootHighlightsOptions(Row)
    local blank=EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}
    local function Off() return not On() end
    local function Put(k,v)
        Settings(true)[k]=v
        if NS.SyncEllesmereLeveling then NS.SyncEllesmereLeveling() else H.Sync() end
        Repaint()
    end
    local function Get(k) return Settings()[k]==true end
    local function Set(k,v) Put(k,v==true) end
    Row({type='toggle',text='Loot Highlights',tooltip=TIP.master,
            getValue=function() return Settings().enabled==true end,setValue=function(v) Put('enabled',v==true) end,
            preview={tip='Preview the tags in the header',show=function() H.SetHeaderEye(true) end,hide=function() H.SetHeaderEye(false) end,
                disabled=Off,disabledTooltip='Loot Highlights'}},
        {type='checkboxDropdown',text='Show On',tooltip=TIP.showOn,disabled=Off,disabledTooltip='Loot Highlights',
            items={{key='lootFrame',label='Loot Window'},{key='leftBehind',label='Loot Left Behind'}},getItem=Get,setItem=Set})
    local items={}
    for i,cat in ipairs(ORDER) do items[i]={key=cat,label=LABELS[cat]} end
    local swatches={}
    for i,cat in ipairs(ORDER) do
        local sw=NS.EllesmereColorSwatch and NS.EllesmereColorSwatch(TOKENS[cat],LABELS[cat]..' Color')
            or {tooltip=LABELS[cat]..' Color',hasAlpha=false}
        local set=sw.setValue
        sw.setValue=function(...) if set then set(...) end;Repaint() end
        sw.disabled=function() return Off() or Settings()[cat]~=true end
        sw.disabledTooltip=function() if Off() then return 'Loot Highlights' end return 'Categories' end
        swatches[i]=sw
    end
    Row({type='checkboxDropdown',text='Categories',tooltip=TIP.categories,disabled=Off,disabledTooltip='Loot Highlights',
            items=items,getItem=Get,setItem=Set},
        {type='multiSwatch',text='Tag Colors',tooltip='The color of each category tag.',swatches=swatches,disabled=Off,disabledTooltip='Loot Highlights'})
    Row({type='slider',text='Tag Size',min=RANGE.size[1],max=RANGE.size[2],step=1,tooltip=TIP.size,disabled=Off,disabledTooltip='Loot Highlights',
            getValue=function() return Settings().size end,
            setValue=function(v) v=NS.SafeNumber(v);if v and v>=RANGE.size[1] and v<=RANGE.size[2] then Put('size',math.floor(v+.5)) end end},
        {type='slider',text='Tag Opacity',min=0,max=100,step=1,tooltip=TIP.alpha,disabled=Off,disabledTooltip='Loot Highlights',
            getValue=function() return math.floor(Settings().alpha*100+.5) end,
            setValue=function(v) v=NS.SafeNumber(v);if v and v>=0 and v<=100 then Put('alpha',v/100) end end})
    local reset=NS.EllesmereSectionReset and NS.EllesmereSectionReset('Loot Highlights',H.Reset,TIP.reset,{'Loot Highlights'})
        or {type='button',text='Reset Loot Highlights',tooltip=TIP.reset,onClick=H.Reset}
    reset.solo=true
    Row(reset,blank)
end
