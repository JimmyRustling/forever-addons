if EUI_CLIENT_BLOCKED then return end
-- Loot Left Behind window (core: every class; G-NEW-8, scopes/G-NEW-8-loot-left-window.md revisions 2-5,
-- ROADMAP F4.G8). After a loot window closes with useful items still in it, each item shows as a toast
-- row (icon, quality-colored name without brackets, count) in the Loot Feed look. Each row keeps its
-- own Display Time (2-120 s, default 30), then fades over 0.8 s and leaves; Keep Until Hovered gives a
-- row no time until you hover it once. Hovering a row holds that row and shows the item tooltip;
-- right-click dismisses it; shift-click links it; a plain click does nothing.
--   The collector is LevelingQoL.lua's Loot Left Behind (LOOT_OPENED / LOOT_SLOT_CLEARED /
--   LOOT_SLOT_CHANGED / LOOT_CLOSED): while this window is on it hands every kept slot of a close to
--   W.Add (s4.2), so this file registers no event of its own. W.Add applies the s4.1 filter: never a
--   quest item; the quality must be known; never grey unless Loot Left Behind From is Poor; at or
--   above that threshold, or (Useful Items) Common and up in a useful item class. Only With Full Bags
--   (default off) keeps it to closes with no free general bag slot read, or an inventory-full error
--   during that loot window; unknown free slots never count as full (G8RR-2).
--   Look: the Forever Essentials Loot Feed rows as reference (LootFeed.lua: Accent Bar, Box and Loot
--   Toast, the glide in, the 0.8 s fade; cited, never copied), drawn with the Companion's bar style kit
--   (Bootstrap NS.ApplyEllesmereBarStyle: Ellesmere's MakeBorder and the public ApplyBorderStyle) and the
--   global Ellesmere font. Our own colours: the two swatch tokens and six fixed Loot Toast tokens
--   (Bootstrap Colours). Moved in Unlock Mode (public RegisterUnlockElements). Tier A only.
-- Off: no frame, event, timer or unlock element; the stack is made on first show and reused. The eye
-- draws static sample rows in the Warnings > Leveling header (G-NEW-12), never in the world. Records live in memory only: 8 closes x 32 slots, 256 entries at most; the oldest close leaves
-- whole. One C_Timer.NewTimer handle for the earliest expiry, cancelled and re-armed; no OnUpdate.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
local W={}
NS.LootWindow=W
-- W.Tags: the category tag provider Loot Highlights registers (CoreLootHighlights.lua, G-NEW-38): Make(row) with each
-- row's parts, Paint(row,record) in the row paint, Classify(list) once per kept close; nil without it.
local DEFAULTS={enabled=false,onlyFull=false,useful=true,untilHover=false,duration=30,maxRows=6,style='BAR',barWidth=3,
    width=240,rowHeight=28,textSize=12,background=.3,borderSize=1,cornerRadius=0,point='TOPLEFT',relPoint='TOPLEFT',x=150,y=-120}
local RANGE={duration={2,120},maxRows={2,12},barWidth={0,6},width={200,500},rowHeight={20,48},textSize={8,24},background={0,1},
    borderSize={0,4},cornerRadius={0,64},x={-10000,10000},y={-10000,10000}}
local CHOICE={style={BAR=true,BOX=true,TOAST=true}}
-- Reset keeps these: the switches (the window, Only With Full Bags, Keep Until Hovered; AGENTS P4, F4.R360-RESETS) and
-- the Unlock Mode place.
local KEEP={enabled=true,onlyFull=true,untilHover=true,point=true,relPoint=true,x=true,y=true}
local FADE_IN,FADE_OUT,GLIDE,GAP=.35,.8,24,2
local MAX_CLOSES,MAX_SLOTS=8,32
local TOKENS={'lootWindowBackground','lootWindowBorder'}
local QUESTION='Interface\\Icons\\INV_Misc_QuestionMark'
-- The eye's samples (s5 Preview): Uncommon x1, a Common bag x1, Rare x2.
local SAMPLES={{name='Uncommon Item',quality=2,qualityKnown=true,count=1,icon='Interface\\Icons\\INV_Sword_04'},
    {name='Common Bag',quality=1,qualityKnown=true,count=1,tag='bag',icon='Interface\\Icons\\INV_Misc_Bag_09'},
    {name='Rare Item',quality=3,qualityKnown=true,count=2,icon='Interface\\Icons\\INV_Misc_Gem_Sapphire_02'}}
-- Useful Items (s4.1): Enum.ItemClass ids (ItemConstantsDocumentation.lua:269-296), compared as numbers.
-- 'misc': Miscellaneous needs a known subclass other than 0 Junk (:453-460). Weapon and Armor (2, 4) and
-- the retired classes follow the threshold only; 12 Questitem never shows.
local USEFUL={[0]=true,[1]=true,[3]=true,[5]=true,[6]=true,[7]=true,[8]=true,[9]=true,[11]=true,[13]=true,[15]='misc',[16]=true,[19]=true}
local QUEST_CLASS=12

-- Settings: levelingQoL.lootWindow (levelingQoL is a profile key). Missing reads as the defaults and
-- nothing is written until a setter runs. Wrong-typed, out-of-range, unknown-choice or secret saved values
-- read as the defaults; the dropped borderStyle is never read.
local prepared=setmetatable({},{__mode='k'})
local function Prepare(w)
    for k,d in pairs(DEFAULTS) do
        local v=rawget(w,k)
        if v~=nil then
            local bad=NS.IsSecret(v) or type(v)~=type(d)
            local r=RANGE[k]
            if not bad and r then bad=v~=v or v<r[1] or v>r[2] end
            if not bad and CHOICE[k] then bad=not CHOICE[k][v] end
            if bad then w[k]=nil end
        end
    end
    if getmetatable(w)==nil then setmetatable(w,{__index=DEFAULTS}) end
    prepared[w]=true
end
local function Settings(create)
    local s=NS.EllesmereLevelingSettings and NS.EllesmereLevelingSettings()
    if type(s)~='table' then return DEFAULTS end
    local w=s.lootWindow
    if type(w)~='table' then
        if not create then return DEFAULTS end
        w={};s.lootWindow=w
    end
    if not prepared[w] then Prepare(w) end
    return w
end
W.Settings=Settings
local function On()
    local s=NS.EllesmereLevelingSettings and NS.EllesmereLevelingSettings()
    return type(s)=='table' and s.lootLeft==true and Settings().enabled==true
end
W.On=On
-- The Colours tokens. Companion.lua HUNTER_COLOURS applies the two saved swatches (hunterColors, per
-- profile) onto their tokens in place; the six Loot Toast tokens are fixed (no swatch).
local C=NS.Colours or {}
local BLACK={0,0,0}
local function Token(k)
    local c=C[k]
    if type(c)=='table' and NS.SafeNumber(c[1]) and NS.SafeNumber(c[2]) and NS.SafeNumber(c[3]) then return c end
    return BLACK
end
W.Token=Token
local function Now() local t=NS.SafeRead(_G.GetTime);return NS.SafeNumber(t) or 0 end
local function Shown(f,on) if f then if on then f:Show() else f:Hide() end end end
-- n physical pixels in f's units (style guide 5c; G-NEW-32 VC-5), the RangeIntegration.lua pattern: n * PP.perfect /
-- effective scale; n UI units without Ellesmere's PP. Re-read on every restyle (each show), so a scale change follows.
local function Px(f,n)
    local pp=EUI.PP
    local p=type(pp)=='table' and NS.SafeNumber(pp.perfect)
    local es=p and NS.SafeNumber(NS.SafeRead(f.GetEffectiveScale,f))
    if p and p>0 and es and es>0 then return n*p/es end
    return n
end

-- The window filter (s4.1). e: a collector record (LevelingQoL.lua ReadSlot, s4.2).
local function Passes(e,threshold,useful)
    if e.quest==true or e.questSecret==true or e.classID==QUEST_CLASS then return false end
    if e.qualityKnown~=true then return false end
    local q=e.quality
    if q==0 and threshold~=0 then return false end
    if q>=threshold then return true end
    if not useful or q<1 then return false end
    local u=e.classID~=nil and USEFUL[e.classID] or nil
    if u=='misc' then return type(e.subClassID)=='number' and e.subClassID~=0 end
    return u==true
end
W.Passes=Passes

-------------------------------------------------------------------------------
-- The row paint, free of side effects (G-NEW-12 LHR-R4): a look table, a row with every style's parts,
-- its style and its content. The live stack and the eye paint through these.
-------------------------------------------------------------------------------
local gradA,gradB -- two ColorMixin objects (FrameXML CreateColor), refilled for each gradient (SetGradient copies them)
local function Gradient(tex,orient,c1,a1,c2,a2)
    if gradA==nil then
        local make=rawget(_G,'CreateColor')
        local a=type(make)=='function' and make(0,0,0,0) or nil
        gradA=type(a)=='table' and type(a.SetRGBA)=='function' and a or false
        if gradA then gradB=make(0,0,0,0) end
    end
    if gradA and type(tex.SetGradient)=='function' then
        tex:SetColorTexture(1,1,1,1)
        gradA:SetRGBA(c1[1],c1[2],c1[3],a1);gradB:SetRGBA(c2[1],c2[2],c2[3],a2)
        tex:SetGradient(orient,gradA,gradB)
    else tex:SetColorTexture(c1[1],c1[2],c1[3],a1) end
end
-- look: {rev, kind, font, flags, size, style}; filled from the settings, never touching a frame.
local function MakeLook(s,look,styleIn)
    look.rev=(look.rev or 0)+1
    look.kind=s.style
    look.font=NS.SafeString(NS.SafeRead(EUI.GetFontPath),'Fonts\\FRIZQT__.TTF')
    look.flags=NS.SafeString(NS.SafeRead(EUI.GetFontOutlineFlag),'OUTLINE')
    look.size=s.textSize
    local bg=Token(TOKENS[1])
    local frame=s.style=='TOAST' and Token('lootWindowToastFrame') or Token(TOKENS[2])
    styleIn.bgColor.r,styleIn.bgColor.g,styleIn.bgColor.b=bg[1],bg[2],bg[3]
    local c=styleIn.barBorderColor
    c[1],c[2],c[3],c[4]=frame[1],frame[2],frame[3],1
    -- Box always draws the solid pixel border (G8R3-12); the Accent Bar draws none.
    styleIn.bgAlpha,styleIn.barBorderStyle=s.background,'solid'
    styleIn.barBorderSize=s.style~='BAR' and s.borderSize or 0
    styleIn.cornerRadius=s.style=='BOX' and s.cornerRadius or 0
    look.style=NS.EllesmereBarStyle and NS.EllesmereBarStyle(styleIn) or nil
    return look
end
-- A row with every style's parts, made once (G8R3-6): a style switch only shows and hides them.
local function MakeRow(parent)
    local r=CreateFrame('Frame',nil,parent)
    r.bg=r:CreateTexture(nil,'BACKGROUND')
    r.bg:SetAllPoints(r)
    r.bar=r:CreateTexture(nil,'ARTWORK')           -- the Accent Bar
    r.edge=r:CreateTexture(nil,'ARTWORK',nil,1)     -- the icon frame: 1 px (Accent Bar), 2 px (Loot Toast)
    -- A self-sized edge at a fractional offset: no pixel snapping, so no side rounds away (style guide 5c, G32R-8).
    if r.edge.SetSnapToPixelGrid then r.edge:SetSnapToPixelGrid(false) end
    if r.edge.SetTexelSnappingBias then r.edge:SetTexelSnappingBias(0) end
    r.icon=r:CreateTexture(nil,'ARTWORK',nil,2)
    r.name=r:CreateFontString(nil,'OVERLAY')
    r.name:SetJustifyH('LEFT');r.name:SetWordWrap(false)
    r.count=r:CreateFontString(nil,'OVERLAY')
    r.count:SetJustifyH('RIGHT')
    r.border=NS.SafeRead(EUI.MakeBorder,r,0,0,0,1) -- Box's border and the Loot Toast's gold inner frame
    -- The Loot Toast chrome: an outer 1 px frame with a diamond stud at each end.
    local o=CreateFrame('Frame',nil,r)
    o:SetPoint('TOPLEFT',r,'TOPLEFT',-1,1);o:SetPoint('BOTTOMRIGHT',r,'BOTTOMRIGHT',1,-1)
    o.border=NS.SafeRead(EUI.MakeBorder,o,0,0,0,1)
    o.studs={}
    for i,side in ipairs({'LEFT','RIGHT'}) do
        local back=o:CreateTexture(nil,'OVERLAY',nil,3);back:SetSize(8,8);back:SetPoint('CENTER',o,side,0,0)
        local stud=o:CreateTexture(nil,'OVERLAY',nil,4);stud:SetSize(6,6);stud:SetPoint('CENTER',back,'CENTER',0,0)
        if back.SetRotation then back:SetRotation(math.pi/4);stud:SetRotation(math.pi/4) end
        o.studs[i]={back=back,stud=stud}
    end
    o:Hide()
    r.chrome=o
    local T=W.Tags -- Loot Highlights' tag textures (CoreLootHighlights.lua, G-NEW-38), made with every other part
    if T then T.Make(r) end
    return r
end
local function StyleRow(r,s,L)
    r.rev=L.rev
    local h,kind,bw=s.rowHeight,L.kind,s.barWidth
    r:SetSize(s.width,h)
    r.bar:ClearAllPoints();r.bar:SetPoint('TOPLEFT',r,'TOPLEFT',0,0);r.bar:SetPoint('BOTTOMLEFT',r,'BOTTOMLEFT',0,0)
    r.bar:SetWidth(math.max(bw,1))
    Shown(r.bar,kind=='BAR' and bw>0)
    local isz,ix=h-4,2
    if kind=='BAR' then isz,ix=h-8,bw>0 and bw+5 or 4 elseif kind=='TOAST' then isz,ix=h-10,6 end
    r.icon:SetSize(isz,isz);r.icon:ClearAllPoints();r.icon:SetPoint('LEFT',r,'LEFT',ix,0)
    local e=Px(r,kind=='TOAST' and 2 or 1)
    r.edge:ClearAllPoints();r.edge:SetPoint('TOPLEFT',r.icon,'TOPLEFT',-e,e);r.edge:SetPoint('BOTTOMRIGHT',r.icon,'BOTTOMRIGHT',e,-e)
    Shown(r.edge,kind~='BOX')
    local out=Token('lootWindowOutline')
    if kind=='BAR' then r.edge:SetColorTexture(out[1],out[2],out[3],1) end
    r.count:SetFont(L.font,L.size,L.flags)
    r.count:ClearAllPoints();r.count:SetPoint('RIGHT',r,'RIGHT',-6,0)
    r.name:SetFont(L.font,L.size,L.flags)
    r.name:ClearAllPoints();r.name:SetPoint('LEFT',r.icon,'RIGHT',6,0);r.name:SetPoint('RIGHT',r.count,'LEFT',-4,0)
    -- Background and border through the bar style kit; then the background is painted as a gradient in
    -- every style (so a style switch never keeps the last one's fade): Box solid, the Accent Bar fading to
    -- transparent, the Loot Toast's warm plate, each at the Background opacity.
    if L.style and NS.ApplyEllesmereBarStyle then NS.ApplyEllesmereBarStyle(r,L.style,{bg=r.bg,border=r.border}) end
    local bg=Token(TOKENS[1])
    if kind=='TOAST' then Gradient(r.bg,'VERTICAL',Token('lootWindowToastBottom'),s.background,Token('lootWindowToastTop'),s.background)
    else Gradient(r.bg,'HORIZONTAL',bg,s.background,bg,kind=='BAR' and 0 or s.background) end
    local chrome=kind=='TOAST' and s.borderSize>0
    Shown(r.chrome,chrome)
    if chrome then
        local o,stud=r.chrome,Token('lootWindowToastStud')
        if o.border and type(o.border.SetColor)=='function' then pcall(o.border.SetColor,o.border,out[1],out[2],out[3],1) end
        for _,p in ipairs(o.studs) do p.back:SetColorTexture(out[1],out[2],out[3],1);p.stud:SetColorTexture(stud[1],stud[2],stud[3],1) end
    end
end
-- The quality color, or nil when the quality or the client's color is unknown.
local function QualityColor(e)
    if e.qualityKnown~=true then return nil end
    local r,g,b=NS.SafeRead(C_Item and C_Item.GetItemQualityColor,e.quality)
    r,g,b=NS.SafeNumber(r),NS.SafeNumber(g),NS.SafeNumber(b)
    if r and g and b then return r,g,b end
end
-- The name without brackets in its quality color; the link as it is when either is unknown.
local function Name(e,r,g,b)
    local text=e.name or (type(e.link)=='string' and e.link:match('|h%[(.-)%]|h')) or nil
    if text and r then return ('|cff%02x%02x%02x%s|r'):format(math.floor(r*255+.5),math.floor(g*255+.5),math.floor(b*255+.5),text) end
    return e.link or text or ''
end
local function PaintRow(r,e,L)
    r.icon:SetTexture((type(e.icon)=='number' or type(e.icon)=='string') and e.icon or QUESTION)
    local qr,qg,qb=QualityColor(e)
    r.name:SetText(Name(e,qr,qg,qb))
    r.count:SetText(e.count>1 and ('x'..e.count) or '')
    if L.kind=='BAR' then
        if not qr then local c=Token(TOKENS[2]);qr,qg,qb=c[1],c[2],c[3] end
        r.bar:SetColorTexture(qr,qg,qb,1)
    elseif L.kind=='TOAST' then
        if not qr then local c=Token('lootWindowToastEdge');qr,qg,qb=c[1],c[2],c[3] end
        r.edge:SetColorTexture(qr,qg,qb,1)
    end
    local T=W.Tags
    if T then T.Paint(r,e) end
end
W.MakeLook,W.MakeRow,W.StyleRow,W.PaintRow=MakeLook,MakeRow,StyleRow,PaintRow

-------------------------------------------------------------------------------
-- The live stack.
-------------------------------------------------------------------------------
local win,tip,timer
local rows={}
local closes={}               -- newest first; each a list of records (the collector's slot tables)
local offset,held=0,nil
local look,styleIn={},{bgColor={},barBorderColor={}}
local function Total()
    local n=0
    for _,c in ipairs(closes) do n=n+#c end
    return n
end
local function EntryAt(i)
    for _,c in ipairs(closes) do
        if i<=#c then return c[i] end
        i=i-#c
    end
end
local function RowOf(e)
    for _,r in ipairs(rows) do if r.rec==e and r:IsShown() then return r end end
end
local function HideTip()
    local t=rawget(_G,'GameTooltip')
    if tip and type(t)=='table' and t.GetOwner and t:GetOwner()==tip then t:Hide() end
    tip=nil
end
local function Cancel() if timer then timer:Cancel();timer=nil end end
local function StopRow(r) r.fadeIn:Stop();r.fadeOut:Stop();r:SetAlpha(1) end
local function Hide()
    Cancel();HideTip();held=nil
    for _,r in ipairs(rows) do StopRow(r);r.rec=nil end
    if win then win:Hide() end
end
-- Records clear on master off, Reset and a profile switch.
local function Clear()
    for i=#closes,1,-1 do closes[i]=nil end
    offset=0;held=nil;Hide()
end
W.Clear=Clear
local Layout,Arm
local function Remove(e)
    for ci=#closes,1,-1 do
        local c=closes[ci]
        for i=#c,1,-1 do if c[i]==e then table.remove(c,i) end end
        if #c==0 then table.remove(closes,ci) end
    end
    if held==e then held=nil end
end
-- Expiry (s5 Timers): a shown record fades out; one scrolled out of view leaves without a fade.
local function Expire()
    timer=nil
    local now,gone=Now(),false
    for ci=#closes,1,-1 do
        local c=closes[ci]
        for i=#c,1,-1 do
            local e=c[i]
            if e~=held and not e.fading and e.expire and e.expire<=now then
                local r=RowOf(e)
                if r then e.fading=true;e.expire=nil;r.fadeIn:Stop();r:SetAlpha(1);r.fadeOut:Play()
                else table.remove(c,i);gone=true end
            end
        end
        if #c==0 then table.remove(closes,ci) end
    end
    if gone then if Total()==0 then Hide() else Layout() end end
    Arm()
end
-- One handle for the earliest expiry, cancelled and re-armed (G8R3-7).
function Arm()
    Cancel()
    if not (win and win:IsShown()) or not (C_Timer and C_Timer.NewTimer) then return end
    local soonest
    for _,c in ipairs(closes) do
        for _,e in ipairs(c) do
            if e~=held and not e.fading and e.expire and (not soonest or e.expire<soonest) then soonest=e.expire end
        end
    end
    if soonest then timer=C_Timer.NewTimer(math.max(0,soonest-Now()),Expire) end
end
local function Position()
    if not win then return end
    local s=Settings()
    win:ClearAllPoints()
    win:SetPoint(s.point,UIParent,s.relPoint,s.x,s.y)
end
local function Height(s) return s.maxRows*s.rowHeight+(s.maxRows-1)*GAP end
-- The hover hold follows the record under the cursor (G8R3-7): the record it leaves gets its wait back.
local function Hold(e)
    if held==e then return end
    if held and not held.fading then held.expire=Now()+Settings().duration end
    held=e
    if e then
        e.expire=nil
        if e.fading then
            e.fading=nil
            local r=RowOf(e)
            if r then StopRow(r) end
        end
    end
    Arm()
end
local function Tip(r)
    local e=r.rec
    local t=rawget(_G,'GameTooltip')
    if not (e and type(e.link)=='string' and type(t)=='table' and t.SetOwner and t.SetHyperlink) then return end
    t:SetOwner(r,'ANCHOR_LEFT')
    -- P8-2: a link the client cannot show after LOOT_CLOSED shows nothing, never an error.
    if pcall(t.SetHyperlink,t,e.link) then tip=r;t:Show() else t:Hide() end
end
-- Row scripts (rows take the mouse; the stack frame does not).
local function RowEnter(self)
    if not self.rec then return end
    Hold(self.rec);Tip(self)
end
local function RowLeave(self)
    HideTip()
    if held and held==self.rec then Hold(nil) end
end
local function Dismiss(r)
    local e=r.rec
    if held==e then held=nil end
    HideTip()
    e.expire=nil;e.fading=true
    r.fadeIn:Stop();r.fadeOut:Stop();r:SetAlpha(1);r.fadeOut:Play()
    Arm()
end
local function RowClick(self,button)
    local e=self.rec
    if not e then return end
    if button=='RightButton' then return Dismiss(self) end
    local handle=rawget(_G,'HandleModifiedItemClick')
    if type(e.link)=='string' and type(handle)=='function' then handle(e.link) end
end
local function Wheel(_,delta)
    local n,s=Total(),Settings()
    if n<=s.maxRows or not NS.SafeNumber(delta) then return end
    offset=math.max(0,math.min(n-s.maxRows,offset-(delta>0 and 1 or -1)))
    Layout()
    -- A scroll repaints rows in place without OnEnter: the hold moves to the record now under the cursor.
    local under
    for _,r in ipairs(rows) do
        if r:IsShown() and type(r.IsMouseOver)=='function' and r:IsMouseOver()==true then under=r end
    end
    HideTip()
    Hold(under and under.rec or nil)
    if under then Tip(under) end
end
local function Build()
    if win then return win end
    win=CreateFrame('Frame',nil,UIParent)
    win:EnableMouse(false);win:Hide()
    return win
end
local function Anim(g,kind,order,secs)
    local a=g:CreateAnimation(kind)
    a:SetOrder(order);a:SetDuration(secs)
    return a
end
local function Row(i)
    local r=rows[i]
    if r then return r end
    r=MakeRow(win)
    r:EnableMouse(true)
    r:SetScript('OnEnter',RowEnter);r:SetScript('OnLeave',RowLeave)
    r:SetScript('OnMouseUp',RowClick);r:SetScript('OnMouseWheel',Wheel)
    -- Fade in while gliding in from the left (FADE_IN, GLIDE px), and the fade out (FADE_OUT).
    r.fadeIn=r:CreateAnimationGroup()
    Anim(r.fadeIn,'Translation',1,0):SetOffset(-GLIDE,0)
    Anim(r.fadeIn,'Translation',2,FADE_IN):SetOffset(GLIDE,0)
    local a=Anim(r.fadeIn,'Alpha',2,FADE_IN);a:SetFromAlpha(0);a:SetToAlpha(1)
    r.fadeIn:SetScript('OnFinished',function() r:SetAlpha(1) end)
    r.fadeOut=r:CreateAnimationGroup()
    a=Anim(r.fadeOut,'Alpha',1,FADE_OUT);a:SetFromAlpha(1);a:SetToAlpha(0)
    r.fadeOut:SetToFinalAlpha(true)
    r.fadeOut:SetScript('OnFinished',function()
        local e=r.rec
        r:SetAlpha(1);r.rec=nil
        if e then Remove(e) end
        if Total()==0 then Hide() else Layout();Arm() end
    end)
    rows[i]=r
    return r
end
local function Style()
    MakeLook(Settings(),look,styleIn)
    if win then local s=Settings();win:SetSize(s.width,Height(s));Position() end
end
function Layout()
    if not win then return end
    local s=Settings()
    local n=Total()
    local shown=math.min(n,s.maxRows)
    if offset>n-shown then offset=n-shown end
    for i=1,shown do
        local r=Row(i)
        if r.rev~=look.rev then StyleRow(r,s,look) end
        r:ClearAllPoints();r:SetPoint('TOPLEFT',win,'TOPLEFT',0,-(i-1)*(s.rowHeight+GAP))
        local e=EntryAt(i+offset)
        if r.rec~=e then
            StopRow(r);r.rec=e
            if e.fading then r.fadeOut:Play()
            elseif e.new then e.new=nil;r:SetAlpha(0);r.fadeIn:Play() end
        end
        PaintRow(r,e,look)
        r:EnableMouseWheel(n>s.maxRows)
        r:Show()
    end
    for i=shown+1,#rows do local r=rows[i];StopRow(r);r.rec=nil;r:Hide() end
end
local function Show()
    Build();Style();Layout()
    win:Show()
    Arm()
end

-- The collector hands over one close: every slot it kept, in slot order (s4.2), and whether the bags
-- were full. The filter (s4.1) picks the rows; each record gets its expiry (none under Keep Until Hovered).
function W.Add(items,full)
    if not On() or type(items)~='table' then return end
    local s=Settings()
    if s.onlyFull and full~=true then return end
    local lv=NS.EllesmereLevelingSettings and NS.EllesmereLevelingSettings()
    local threshold=type(lv)=='table' and NS.SafeNumber(lv.lootQuality) or 2
    local list,now=nil,Now()
    for _,e in ipairs(items) do
        if list and #list>=MAX_SLOTS then break end
        if type(e)=='table' and type(e.link)=='string' and Passes(e,threshold,s.useful==true) then
            e.expire=not s.untilHover and now+s.duration or nil
            e.new,e.fading=true,nil
            list=list or {}
            list[#list+1]=e
        end
    end
    if not list then return end
    local T=W.Tags
    if T then T.Classify(list) end -- one category per kept record (Loot Highlights; returns at once while off)
    table.insert(closes,1,list)
    for i=#closes,MAX_CLOSES+1,-1 do closes[i]=nil end
    offset=0
    Show()
end
-- The eye (s5 Preview, G-NEW-12 s5.1): a part of the Warnings > Leveling header (LevelingQoL.lua), never
-- the world stack: the three samples as static rows (no glide, fade, timer or hover hold) in the saved
-- Style, sizes and tokens, through the side-effect-free row paint. Made once per header box (every style's
-- parts with each row, G8R4-4); every setter repaints it from the page refresh. Clicks lead to LOOT WINDOW.
local headerEye,hp=false,nil
local function HeaderPart(box)
    if not hp or hp.box~=box then
        local f=CreateFrame('Frame',nil,box)
        hp={box=box,frame=f,rows={},look={},styleIn={bgColor={},barBorderColor={}}}
        for i=1,#SAMPLES do hp.rows[i]=MakeRow(f) end
        f.fhkHits={{f,'lootRows'}}
    end
    local f=hp.frame
    if not (headerEye and On()) then f:Hide();return f,0,0 end
    local s=Settings()
    MakeLook(s,hp.look,hp.styleIn)
    for i,r in ipairs(hp.rows) do
        StyleRow(r,s,hp.look)
        r:ClearAllPoints();r:SetPoint('TOPLEFT',f,'TOPLEFT',0,-(i-1)*(s.rowHeight+GAP))
        PaintRow(r,SAMPLES[i],hp.look);r:Show()
    end
    local h=#SAMPLES*s.rowHeight+(#SAMPLES-1)*GAP
    f:SetSize(s.width,h);f:Show()
    return f,s.width,h
end
if NS.SetEllesmereLevelingPreviewPart then NS.SetEllesmereLevelingPreviewPart('lootRows',20,{lootRows={'LOOT WINDOW','Loot Left Behind Window'}},HeaderPart) end
local function Repaint() if NS.RepaintEllesmereLevelingPreview then NS.RepaintEllesmereLevelingPreview() end end
function W.SetHeaderEye(on) headerEye=on==true;Repaint() end
function W.HeaderPartFrame() return hp and hp.frame end -- the mocked tests
local registered=false
local function Register()
    if registered or not (EUI.MakeUnlockElement and EUI.RegisterUnlockElements) then return end
    registered=true
    EUI:RegisterUnlockElements({EUI.MakeUnlockElement({key='ForeverLootLeftWindow',label='Loot Left Behind',group='Quality of Life',order=907,noResize=true,
        getFrame=function() if On() then Build();Style() end;return win end,
        getSize=function() local s=Settings();return s.width,Height(s) end,
        isHidden=function() return not On() end,
        savePos=function(_,point,relPoint,x,y)
            if not (NS.SafeString(point) and NS.SafeString(relPoint) and NS.SafeNumber(x) and NS.SafeNumber(y)) then return end
            local w=Settings(true);w.point,w.relPoint,w.x,w.y=point,relPoint,x,y;Position()
        end,
        loadPos=function() local s=Settings();return {point=s.point,relPoint=s.relPoint,x=s.x,y=s.y} end,
        clearPos=function() local w=Settings(true);w.point,w.relPoint,w.x,w.y=nil,nil,nil,nil;Position() end,
        applyPos=Position})},'ForeverRefinements')
end
-- Every setter, master change, profile switch (through NS.SyncEllesmereLeveling) and color change.
function W.Sync()
    if not On() then
        if headerEye then headerEye=false;Repaint() end
        Clear();return
    end
    Register()
    if win then Style();Layout();Arm() end
end
function W.Frame() return win,rows end -- the stack and its row pool (tests, diagnostics)
W.State=function() return {timer=timer,held=held,closes=closes,headerEye=headerEye} end -- the mocked tests
function W.Reset()
    local w=Settings(true)
    for k in pairs(DEFAULTS) do if not KEEP[k] then w[k]=nil end end
    w.borderStyle=nil -- dropped with revision 3 (G8R3-12); Reset clears it explicitly
    local saved=type(FHKEllesmereDB)=='table' and FHKEllesmereDB.hunterColors
    if type(saved)=='table' then for _,k in ipairs(TOKENS) do saved[k]=nil end end
    if NS.ApplyEllesmereHunterColours then NS.ApplyEllesmereHunterColours() end
    Clear();W.Sync()
end

-- Options: Warnings > Leveling > LOOT WINDOW (RefinementOptions.lua). Seven rows, the lead-accepted N13
-- exception (s5): six setting rows plus the compact Reset row.
local STYLES,STYLE_ORDER={BAR='Accent Bar',BOX='Box',TOAST='Loot Toast'},{'BAR','BOX','TOAST'}
function NS.AddEllesmereLootWindowOptions(Row)
    local blank=EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}
    local function Collector() local s=NS.EllesmereLevelingSettings();return s.lootLeft==true end
    local function NoCollector() return not Collector() end
    local function Off() return not On() end
    local function Why() return Collector() and 'Loot Left Behind Window' or 'Loot Left Behind' end
    local function Kind() return Settings().style end
    -- A half greyed by its style: the master's reason first, then "Style".
    local function StyleOff(pass) return function() return Off() or not pass() end end
    local function StyleWhy() if Off() then return Why() end return 'Style' end
    local function Put(k,v) Settings(true)[k]=v;W.Sync() end
    local function Slider(text,key,lo,hi,tooltip,scale)
        scale=scale or 1
        return {type='slider',text=text,min=lo,max=hi,step=1,tooltip=tooltip,disabled=Off,disabledTooltip=Why,
            getValue=function() return math.floor(Settings()[key]*scale+.5) end,
            setValue=function(v) v=NS.SafeNumber(v);if v and v>=lo and v<=hi then Put(key,scale==1 and math.floor(v+.5) or v/scale) end end}
    end
    local function Toggle(text,key,tooltip)
        return {type='toggle',text=text,disabled=Off,disabledTooltip=Why,tooltip=tooltip,
            getValue=function() return Settings()[key]==true end,setValue=function(v) Put(key,v==true) end}
    end
    local function Swatch(key,text)
        local sw=NS.EllesmereColorSwatch and NS.EllesmereColorSwatch(key,text)
        if not sw then return nil end
        local set=sw.setValue
        sw.setValue=function(...) set(...);W.Sync() end
        return sw
    end
    Row({type='toggle',text='Loot Left Behind Window',disabled=NoCollector,disabledTooltip='Loot Left Behind',
        tooltip='When a loot window closes with useful items still in it, shows each one as a toast that fades after the display time. Hover holds a row, right-click dismisses it and shift-click links the item.',
        getValue=function() return Settings().enabled==true end,setValue=function(v) Put('enabled',v==true) end,
        preview={tip='Preview the toasts in the header',show=function() W.SetHeaderEye(true) end,hide=function() W.SetHeaderEye(false) end,
            disabled=Off,disabledTooltip=Why}},
        Toggle('Only With Full Bags','onlyFull','Shows the toasts only when your bags were full as the loot window closed.'))
    Row(Toggle('Useful Items','useful','Also shows bags, quivers, food, potions, trade goods, reagents, ammo, recipes and keys of Common quality and up. Grey and quest items never show.'),
        Toggle('Keep Until Hovered','untilHover','A toast stays until you hover it. After you leave it, it fades after the display time.'))
    Row(Slider('Display Time','duration',2,120,'Seconds each toast stays before it fades. Hovering a toast holds it.'),
        Slider('Max Rows','maxRows',2,12,'Toasts shown at once. The mouse wheel scrolls the rest.'))
    local style={type='dropdown',text='Style',values=STYLES,order=STYLE_ORDER,disabled=Off,disabledTooltip=Why,
        tooltip='The toast look: an accent bar in the item quality color, a bordered box, or a framed loot toast.',
        getValue=function() local k=Kind();return STYLES[k] and k or 'BAR' end,
        setValue=function(k) if STYLES[k] then Put('style',k) end end}
    style.cog={title='Accent Bar Width',disabled=StyleOff(function() return Kind()=='BAR' end),disabledTooltip=StyleWhy,rows={
        {type='slider',label='Accent Bar Width',min=0,max=6,step=1,tooltip='The accent bar width in pixels. 0 hides it.',
            get=function() return Settings().barWidth end,
            set=function(v) v=NS.SafeNumber(v);if v and v>=0 and v<=6 then Put('barWidth',math.floor(v+.5)) end end}}}
    Row(style,Slider('Text Size','textSize',8,24,'The item name size.'))
    Row(Slider('Width','width',200,500,'The toast width in pixels.'),
        Slider('Row Height','rowHeight',20,48,'The height of each toast in pixels. The icon follows it.'))
    local bg=Slider('Background','background',0,100,'How opaque each toast background is. The swatch is its color.',100)
    local bsw=Swatch(TOKENS[1],'Background Color')
    if bsw then bsw.disabled=StyleOff(function() return Kind()~='TOAST' end);bsw.disabledTooltip=StyleWhy end
    bg.swatches={bsw}
    local border=Slider('Border Size','borderSize',0,4,'Border thickness in pixels. 0 hides the border.')
    border.disabled=StyleOff(function() return Kind()~='BAR' end);border.disabledTooltip=StyleWhy
    local sw=Swatch(TOKENS[2],'Border Color')
    if sw then
        sw.disabled=function() return Off() or Kind()~='BOX' or Settings().borderSize<=0 end
        sw.disabledTooltip=function() if Off() then return Why() end if Kind()~='BOX' then return 'Style' end return 'Border Size' end
        border.swatches={sw}
    end
    border.cog=NS.EllesmereCornerRadiusCog and NS.EllesmereCornerRadiusCog(function() return Settings().cornerRadius end,
        function(v) Put('cornerRadius',v) end,function() return 'solid' end,{disabled=StyleOff(function() return Kind()=='BOX' end),why=StyleWhy})
    Row(bg,border)
    local reset=NS.EllesmereSectionReset and NS.EllesmereSectionReset('Loot Window',W.Reset,
        'Restores the Loot Window look, timing and colors to their defaults. Loot Left Behind Window, Only With Full Bags and Keep Until Hovered stay on or off, and the window keeps its Unlock Mode position.',
        {'Loot Left Behind Window','Only With Full Bags','Keep Until Hovered'})
    if reset then reset.disabled=NoCollector;reset.disabledTooltip='Loot Left Behind' end
    Row(reset or blank,blank)
end
