-- Forever Gear Companion: the planner's docked panel and tab (GEAR-NEW-1 phase 3 and Amendment B, F6.GN1.B).
-- CC BY-NC-SA 4.0 (part of Forever Gear Companion). See LICENSE.md.
if EUI_CLIENT_BLOCKED then return end
local _,ns=...
local S,P,C,E=ns.Safe,ns.Planner,ns.PlannerCandidates,ns.Engine
local U={}
ns.PlannerUI=U
-- Our own frames only (scope 3 T1-T3, 5.3.1): the panel and the tab are children of Blizzard's PaperDollFrame
-- (so they show only on the Character mode), the auto-open helper a child of CharacterFrame. Blizzard frames are
-- read for geometry and never changed; no hook, no panel-manager call. Nothing is created while the master is
-- off, and the panel holds the planner's event claims only while it is visible (P.Open / P.Close).
local function EUI() return rawget(_G,'EllesmereUI') end
local WHITE='Interface\\Buttons\\WHITE8X8'
local function Accent()
    local e=EUI()
    if e and e.GetAccentColor then
        local r,g,b=S.Read(e.GetAccentColor)
        if S.Number(r) and S.Number(g) and S.Number(b) then return r,g,b end
    end
    return 0.05,0.82,0.62
end
local function Font(parent,size,flags,r,g,b)
    local e=EUI()
    local fs
    if e and e.MakeFont then fs=e.MakeFont(parent,size,flags,r,g,b)
    else fs=parent:CreateFontString(nil,'OVERLAY','GameFontHighlightSmall');if r then fs:SetTextColor(r,g,b) end end
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    return fs
end
local function Border(frame,r,g,b,a)
    local e=EUI()
    if e and e.MakeBorder then local ok,brd=S.Call('planner border',e.MakeBorder,frame,r,g,b,a);if ok then return brd end end
end
local function Tex(parent,layer,r,g,b,a)
    local t=parent:CreateTexture(nil,layer or 'ARTWORK')
    if r then t:SetColorTexture(r,g,b,a or 1) end
    return t
end
-- Settings, read live (section 6): out-of-range values fall back to the defaults.
local function Num(key,lo,hi)
    local v=ns.Char()[key]
    if S.Number(v) and v>=lo and v<=hi then return v end
    return ns.CHAR_DEFAULTS[key]
end
function U.TextSize() return math.floor(Num('plannerTextSize',9,12)) end
function U.RowHeight() local t=U.TextSize();return math.max(24,t+(t-2)+4) end
function U.PanelColour(part)
    local own=ns.Char().plannerColours[part]
    local d=ns.PLANNER_COLOUR_DEFAULTS[part]
    if ns.ValidColour(own) then return own[1],own[2],own[3],part=='border' and (S.Number(own[4]) and own[4] or d[4]) or 1 end
    -- GV-4 (F6.GV3): an unset background follows Ellesmere's panel tint; the swatch shows the same (GEAR3R-3).
    if part=='bg' then local r,g,b=ns.EllesmereDarkBg();if r then return r,g,b,1 end end
    return d[1],d[2],d[3],d[4] or 1
end
local QUALITY={[0]={0.62,0.62,0.62},[1]={1,1,1},[2]={0.12,1,0},[3]={0,0.44,0.87},[4]={0.64,0.21,0.93},[5]={1,0.5,0}}
local function Quality(q)
    local c=rawget(_G,'ITEM_QUALITY_COLORS')
    c=S.Table(c) and S.Number(q) and c[q]
    if S.Table(c) and S.Number(c.r) then return c.r,c.g,c.b end
    local d=QUALITY[q] or QUALITY[1]
    return d[1],d[2],d[3]
end
-- Source glyphs (scope 5.3.3, B5.3): untinted Blizzard art; the letter shows when P-B9 finds one missing.
local GLYPHS={quest={'Interface\\GossipFrame\\AvailableQuestIcon','Q'},dungeon={'Interface\\LFGFrame\\LFGIcon-Dungeon','D'},
    crafted={'Interface\\GossipFrame\\TrainerGossipIcon','C'},boe={'Interface\\MoneyFrame\\UI-GoldIcon','B'},
    vendor={'Interface\\GossipFrame\\VendorGossipIcon','V'},owned={'Interface\\Buttons\\Button-Backpack-Up','b'},
    -- Amendment C C5.3 (GN1CR-8): every kind has art and a letter; P-B9 checks the art in game.
    world={'Interface\\Icons\\INV_Misc_Bag_10','W'},reputation={'Interface\\GossipFrame\\TabardGossipIcon','R'},
    auction={'Interface\\Minimap\\Tracking\\Auctioneer','A'}}
U.GLYPHS=GLYPHS
-- Mark Acquired's check (D5.2; art checked by P-B9).
local CHECK='Interface\\RaidFrame\\ReadyCheck-Ready'
U.CHECK=CHECK
local SLOT_NAMES={[1]='Head',[2]='Neck',[3]='Shoulder',[15]='Back',[5]='Chest',[9]='Wrist',[10]='Hands',[6]='Waist',[7]='Legs',
    [8]='Feet',[11]='Finger 1',[12]='Finger 2',[13]='Trinket 1',[14]='Trinket 2',[16]='Main Hand',[17]='Off Hand',[18]='Ranged',
    finger='Finger',trinket='Trinket',ammo='Ammo',quiver='Quiver'}
local SLOT_SHORT={[1]='Head',[2]='Neck',[3]='Shld',[15]='Back',[5]='Chest',[9]='Wrist',[10]='Hands',[6]='Waist',[7]='Legs',[8]='Feet',
    finger='Fngr',trinket='Trnk',[16]='Main',[17]='Off',[18]='Rngd',ammo='Ammo',quiver='Quiv'}
U.SLOT_NAMES=SLOT_NAMES

-- Key stats (scope 5.3.3): up to 3 largest weighted contributions; weapons lead with DPS.
local STAT_LABELS={Strength='Str',Agility='Agi',Stamina='Sta',Intellect='Int',Spirit='Spi',AttackPower='AP',RangedAttackPower='RAP',
    Crit='Crit',Hit='Hit',SpellPower='SP',Healing='Heal',Mp5='MP5',Defense='Def',Armor='Armor'}
local function Fmt(v) if v==math.floor(v) then return tostring(v) end;return ('%.1f'):format(v) end
-- The picker's points (GN1DR-19, a formatter of its own): one decimal below 10, whole numbers from 10.
function U.Points(v)
    if not S.Number(v) then return nil end
    local a=math.abs(v)
    local t=a<10 and ('%.1f'):format(a) or tostring(math.floor(a+0.5))
    return (v<0 and '-' or '') .. t
end
function U.KeyStats(info,weights)
    if not S.Table(info) or not S.Table(info.stats) then return '-' end
    local parts={}
    if info.classID==6 then local d=E.AmmoDPS(info);return d and d>0 and ('DPS ' .. Fmt(d)) or '-' end
    if info.classID==11 or info.equipLoc=='INVTYPE_QUIVER' then
        return (S.Number(info.capacity) and (info.capacity .. ' slots') or '-') .. (S.Number(info.quiverHaste) and ('  +' .. Fmt(info.quiverHaste) .. '% speed') or '')
    end
    local dps=info.stats.DPS
    if not S.Number(dps) and S.Number(info.damageMin) and S.Number(info.damageMax) and S.Number(info.speed) and info.speed>0 then dps=(info.damageMin+info.damageMax)/2/info.speed end
    if info.classID==2 and S.Number(dps) then parts[1]='DPS ' .. Fmt(dps) end
    local top={}
    for stat,label in pairs(STAT_LABELS) do
        local v=info.stats[stat]
        if S.Number(v) and v>0 and stat~='Armor' then
            local w=E.StatWeight and S.Number(E.StatWeight(weights or {},stat)) and E.StatWeight(weights or {},stat) or 0
            top[#top+1]={label=label,v=v,c=w*v}
        end
    end
    table.sort(top,function(a,b) if a.c~=b.c then return a.c>b.c end;return a.label<b.label end)
    for i=1,#top do if #parts>=3 then break end;parts[#parts+1]=top[i].label .. ' ' .. Fmt(top[i].v) end
    if #parts==0 and S.Number(info.stats.Armor) and info.stats.Armor>0 then parts[1]='Armor ' .. Fmt(info.stats.Armor) end
    return #parts>0 and table.concat(parts,'  ') or '-'
end

-- One row frame, every region a row kind uses; created once, painted in place (no frames on repaint).
local function NewRow(parent)
    local r=CreateFrame('Button',nil,parent)
    r.stripe=Tex(r,'BACKGROUND',0,0,0,0.1);r.stripe:SetAllPoints()
    r.hover=Tex(r,'HIGHLIGHT',1,1,1,0.05);r.hover:SetAllPoints()
    r.worn=Tex(r,'ARTWORK');r.worn:SetSize(14,14);r.worn:SetPoint('LEFT',r,'LEFT',2,0);r.worn:SetTexCoord(0.08,0.92,0.08,0.92)
    r.qual=Tex(r,'BORDER',1,1,1,1);r.qual:SetSize(24,24);r.qual:SetPoint('LEFT',r,'LEFT',19,0)
    r.icon=Tex(r,'ARTWORK');r.icon:SetSize(22,22);r.icon:SetPoint('CENTER',r.qual,'CENTER',0,0);r.icon:SetTexCoord(0.08,0.92,0.08,0.92)
    r.empty=Tex(r,'ARTWORK',1,1,1,1);r.empty:SetAllPoints(r.icon)
    r.badge=Font(r,9,'OUTLINE');r.badge:SetPoint('BOTTOMRIGHT',r.icon,'BOTTOMRIGHT',1,-1)
    r.chev=Font(r,11);r.chev:SetPoint('RIGHT',r.qual,'LEFT',-1,0)
    r.name=Font(r,11);r.name:SetJustifyH('LEFT')
    r.line2=Font(r,9);r.line2:SetJustifyH('LEFT')
    r.track=Tex(r,'ARTWORK',1,1,1,0.1);r.track:SetSize(40,4)
    r.fill=Tex(r,'OVERLAY',1,1,1,1);r.fill:SetHeight(4);r.fill:SetPoint('LEFT',r.track,'LEFT',0,0)
    r.pct=Font(r,10);r.pct:SetJustifyH('RIGHT');r.pct:SetWidth(36)
    r.square=CreateFrame('Frame',nil,r);r.square:SetSize(8,8)
    r.squareBorder=Border(r.square,1,1,1,1)
    r.glyph=Tex(r,'ARTWORK');r.glyph:SetSize(12,12)
    r.letter=Font(r,9);r.letter:SetPoint('CENTER',r.glyph,'CENTER',0,0)
    r.source=Font(r,9);r.source:SetJustifyH('RIGHT')
    r.unknownHit=CreateFrame('Button',nil,r);r.unknownHit:SetAllPoints(r.glyph)
    -- Amendment D (D5.1, D5.8): the picker's score, the pinned row's accent edge, the selection's 1 px accent border,
    -- the acquired check glyph and the chevron's own hit button (GN1DR-6).
    r.score=Font(r,10);r.score:SetJustifyH('RIGHT');r.score:SetWidth(30)
    r.edge=Tex(r,'OVERLAY',1,1,1,1);r.edge:SetWidth(2);r.edge:SetPoint('TOPLEFT');r.edge:SetPoint('BOTTOMLEFT')
    r.sel={}
    for i,p in ipairs({{'TOPLEFT','TOPRIGHT'},{'BOTTOMLEFT','BOTTOMRIGHT'},{'TOPLEFT','BOTTOMLEFT'},{'TOPRIGHT','BOTTOMRIGHT'}}) do
        local t=Tex(r,'OVERLAY',1,1,1,1);t:SetPoint(p[1]);t:SetPoint(p[2]);if i<=2 then t:SetHeight(1) else t:SetWidth(1) end;r.sel[i]=t
    end
    r.check=Tex(r,'OVERLAY');r.check:SetSize(10,10);r.check:SetPoint('TOPRIGHT',r.qual,'TOPRIGHT',3,3)
    r.checkLetter=Font(r,8);r.checkLetter:SetPoint('CENTER',r.check,'CENTER',0,0)
    r.chevHit=CreateFrame('Button',nil,r);r.chevHit:SetSize(16,16)
    return r
end
U.NewRow=NewRow
local function SetText(fs,text,r,g,b,a) fs:SetText(text or '');if r then fs:SetTextColor(r,g,b,a or 1) end;fs:Show() end
-- The Upgrades view's source line (GN1CR-6): "<source>, <zone>" in the width left; when it does not fit, the source
-- name is shortened by measure and the zone kept. Bounded: at most one try per two characters of the name.
local function Fit(fs,name,zone,width)
    name=name or ''
    local tail=zone and (', ' .. zone) or ''
    fs:SetText(name .. tail)
    if type(fs.GetStringWidth)~='function' or not (S.Number(width) and width>0) then return end
    local n=#name
    while n>3 do
        local w=fs:GetStringWidth()
        if not S.Number(w) or w<=width then return end
        n=n-2
        fs:SetText(name:sub(1,n) .. '..' .. tail)
    end
end
U.Fit=Fit
-- A font string at a new size, keeping its face (MakeFont's Expressway); a client without GetFont keeps it.
local function Size(fs,size,flags)
    if type(fs.GetFont)~='function' or type(fs.SetFont)~='function' then return end
    local face=fs:GetFont()
    if face then pcall(fs.SetFont,fs,face,size,flags or '') end
end
local ROW_PARTS={'worn','qual','icon','empty','badge','chev','name','line2','track','fill','pct','glyph','letter','source','score','edge','check','checkLetter'}
-- Paint one row (scope 5.3.2 anatomy, 5.3.3 states, 5.3.5 tokens). The header preview paints its sample rows
-- with the same function. spec: kind ('item', 'sub', 'inst', 'suffix', 'more', 'label'), and its fields.
function U.PaintRow(r,spec,width,index)
    local ts=U.TextSize()
    local h=(spec.kind=='item') and U.RowHeight() or 18
    r:SetSize(width,h)
    r.stripe:SetColorTexture(0,0,0,(index or 1)%2==0 and 0.2 or 0.1)
    for _,k in ipairs(ROW_PARTS) do r[k]:Hide() end
    for i=1,4 do r.sel[i]:Hide() end
    r.square:Hide();r.unknownHit:Hide();r.chevHit:Hide()
    local mr,mg,mb=ns.Colour('muted')
    -- The slot picker (D5.1, D5.8): the pinned worn row's fill and accent edge, the selected row's accent border.
    if spec.pinned or spec.selected then
        local ar,ag,ab=Accent()
        if spec.pinned then r.stripe:SetColorTexture(1,1,1,0.06);r.edge:SetColorTexture(ar,ag,ab,1);r.edge:Show() end
        if spec.selected then for i=1,4 do r.sel[i]:SetColorTexture(ar,ag,ab,1);r.sel[i]:Show() end end
    end
    local function Name(x,size)
        Size(r.name,size)
        r.name:ClearAllPoints();r.name:SetPoint('LEFT',r,'LEFT',x,spec.kind=='item' and 6 or 0)
    end
    local right=-6
    local function Percent()
        -- The picker draws no bar: its score (30 wide, white 0.8) and delta (36 wide), left of the chevron (D5.1).
        if spec.picker then
            local yo=spec.kind=='item' and 6 or 0
            Size(r.score,math.max(8,ts-1));r.score:ClearAllPoints();r.score:SetPoint('RIGHT',r,'RIGHT',-56,yo)
            if spec.scoreText then SetText(r.score,spec.scoreText,1,1,1,0.8) else SetText(r.score,'-',mr,mg,mb) end
            Size(r.pct,math.max(8,ts-1));r.pct:ClearAllPoints();r.pct:SetPoint('RIGHT',r,'RIGHT',-20,yo)
            SetText(r.pct,spec.delta or '-',ns.Colour(spec.deltaToken or 'muted'))
            return
        end
        if spec.bar then
            r.track:ClearAllPoints();r.track:SetPoint('RIGHT',r,'RIGHT',right-40,spec.kind=='item' and 6 or 0);r.track:Show()
            local ur,ug,ub=ns.Colour('upgrade')
            r.fill:SetColorTexture(ur,ug,ub,spec.estimate and 0.5 or 1)
            r.fill:SetWidth(math.max(1,40*math.min(spec.bar,1)));r.fill:Show()
        end
        if spec.pct then
            Size(r.pct,math.max(8,ts-1))
            r.pct:ClearAllPoints();r.pct:SetPoint('RIGHT',r,'RIGHT',right,spec.kind=='item' and 6 or 0)
            SetText(r.pct,spec.pct,ns.Colour(spec.pctToken or 'upgrade'))
        end
        if spec.hiddenSquare then
            local ar,ag,ab=Accent()
            r.square:ClearAllPoints();r.square:SetPoint('RIGHT',r,'RIGHT',right-4,spec.kind=='item' and 6 or 0);r.square:Show()
            if r.squareBorder and r.squareBorder.SetColor then r.squareBorder:SetColor(ar,ag,ab,1) end
        end
    end
    r.source:SetJustifyH('RIGHT')
    if spec.kind=='more' or spec.kind=='label' then
        Size(r.name,spec.kind=='more' and 10 or 11)
        r.name:ClearAllPoints()
        if spec.kind=='more' then r.name:SetPoint('RIGHT',r,'RIGHT',-6,0);r.name:SetJustifyH('RIGHT') else r.name:SetPoint('CENTER',r,'CENTER',0,0);r.name:SetJustifyH('CENTER') end
        if spec.token then SetText(r.name,spec.text,ns.Colour(spec.token)) else SetText(r.name,spec.text,mr,mg,mb) end
        r.stripe:SetColorTexture(0,0,0,0)
        return h
    end
    r.name:SetJustifyH('LEFT')
    -- The Upgrades view's slot header (C5.4): the slot in muted capitals, the count muted, the best gain in upgrade.
    if spec.kind=='head' then
        Size(r.name,math.max(8,ts-1));r.name:ClearAllPoints();r.name:SetPoint('LEFT',r,'LEFT',4,0)
        SetText(r.name,spec.name,mr,mg,mb)
        Size(r.source,math.max(8,ts-2));r.source:ClearAllPoints();r.source:SetPoint('RIGHT',r,'RIGHT',-52,0)
        SetText(r.source,spec.count,mr,mg,mb)
        Size(r.pct,math.max(8,ts-1));r.pct:ClearAllPoints();r.pct:SetPoint('RIGHT',r,'RIGHT',-6,0)
        SetText(r.pct,spec.pct,ns.Colour(spec.pctToken or 'upgrade'))
        r.name:SetPoint('RIGHT',r.source,'LEFT',-6,0)
        return h
    end
    if spec.kind=='inst' then
        r.glyph:ClearAllPoints();r.glyph:SetPoint('LEFT',r,'LEFT',4,0);r.glyph:SetTexture(GLYPHS.dungeon[1]);r.glyph:Show()
        Name(20,ts)
        SetText(r.name,spec.name or 'Dungeon',1,1,1)
        r.source:ClearAllPoints();r.source:SetPoint('RIGHT',r,'RIGHT',-52,0);Size(r.source,math.max(8,ts-2))
        SetText(r.source,spec.range or '',ns.Colour(spec.next and 'skill' or 'muted'))
        Size(r.pct,math.max(8,ts-1));r.pct:ClearAllPoints();r.pct:SetPoint('RIGHT',r,'RIGHT',-6,0)
        SetText(r.pct,spec.count,ns.Colour(spec.countToken or 'upgrade'))
        r.name:SetPoint('RIGHT',r.source,'LEFT',-6,0)
        return h
    end
    -- item, sub and suffix rows
    local x=spec.kind=='item' and 19 or spec.kind=='suffix' and 32 or 16
    local isize=spec.kind=='item' and 22 or 14
    if spec.kind=='item' and spec.wornIcon~=false then
        r.worn:SetTexture(spec.wornIcon or 'Interface\\PaperDoll\\UI-Backpack-EmptySlot');r.worn:SetAlpha(spec.wornIcon and 0.5 or 0.35);r.worn:Show()
    end
    if spec.kind~='suffix' then
        r.qual:SetSize(isize+2,isize+2);r.qual:ClearAllPoints();r.qual:SetPoint('LEFT',r,'LEFT',x,0)
        r.icon:SetSize(isize,isize)
        if spec.pending or spec.hiddenSquare or not spec.icon then
            local qr,qg,qb=ns.Colour('plannerQuiet')
            r.empty:SetColorTexture(qr,qg,qb,spec.pending and 0.35 or 0.15);r.empty:Show()
        else
            r.qual:SetColorTexture(Quality(spec.quality));r.qual:Show()
            r.icon:SetTexture(spec.icon);r.icon:Show()
            if spec.badge then Size(r.badge,9,'OUTLINE');SetText(r.badge,spec.badge,ns.Colour('skill')) end
        end
        r.chev:ClearAllPoints()
        if spec.picker then
            -- GN1DR-6: in the picker the chevron sits at the right edge on its own 16-wide button; the row selects.
            r.chev:SetPoint('RIGHT',r,'RIGHT',-4,spec.kind=='item' and 6 or 0)
            if spec.chevron then r.chevHit:ClearAllPoints();r.chevHit:SetPoint('RIGHT',r,'RIGHT',0,0);r.chevHit:SetHeight(h);r.chevHit:Show() end
        else r.chev:SetPoint('RIGHT',r.qual,'LEFT',-1,0) end
        if spec.chevron then SetText(r.chev,spec.chevron,mr,mg,mb) end
        x=x+isize+6
    end
    -- Acquired (D5.2): a check glyph on the icon (untinted art; the letters "ok" when P-B9 finds it missing).
    if spec.acquired then
        local ok=r.check:SetTexture(CHECK)
        r.check:Show()
        if ok==false then SetText(r.checkLetter,'ok',mr,mg,mb) end
    end
    Name(x,spec.kind=='item' and ts or math.max(8,ts-1))
    if spec.nameMuted then SetText(r.name,spec.name,mr,mg,mb)
    elseif spec.name then local qr,qg,qb=Quality(spec.quality);SetText(r.name,spec.name,qr,qg,qb) end
    if spec.kind=='sub' and spec.slot then
        Size(r.source,math.max(8,ts-2));r.source:ClearAllPoints();r.source:SetPoint('RIGHT',r,'RIGHT',-86,0)
        SetText(r.source,spec.slot,mr,mg,mb)
    end
    if spec.kind=='suffix' and spec.stats then
        Size(r.source,math.max(8,ts-2));r.source:ClearAllPoints();r.source:SetPoint('RIGHT',r,'RIGHT',-86,0)
        SetText(r.source,spec.stats,mr,mg,mb)
    end
    Percent()
    r.name:SetPoint('RIGHT',r,'RIGHT',spec.kind=='sub' and -120 or -90,spec.kind=='item' and 6 or 0)
    if spec.kind=='item' and spec.picker then
        -- Picker line 2 (D5.1): key stats on the left and the first visible source on the right, each half of the
        -- width after the icon, each cut at its end; the source keeps its zone.
        local half=math.max(30,math.floor((width-x-20)/2))
        Size(r.line2,math.max(8,ts-2));r.line2:ClearAllPoints();r.line2:SetPoint('LEFT',r,'LEFT',x,-6);r.line2:SetWidth(half-4)
        SetText(r.line2,'',mr,mg,mb);Fit(r.line2,spec.stats or '-',nil,half-4)
        if spec.glyph or spec.source then
            Size(r.source,math.max(8,ts-2))
            r.glyph:ClearAllPoints();r.glyph:SetPoint('LEFT',r,'LEFT',x+half,-6)
            r.source:ClearAllPoints();r.source:SetPoint('LEFT',r.glyph,'RIGHT',2,0);r.source:SetWidth(half-16);r.source:SetJustifyH('LEFT')
            if spec.glyph=='unknown' then r.glyph:SetTexture(nil);SetText(r.letter,'?',mr,mg,mb);r.unknownHit:Show()
            elseif spec.glyph and GLYPHS[spec.glyph] then
                local ok=r.glyph:SetTexture(GLYPHS[spec.glyph][1]);r.glyph:Show()
                if ok==false then SetText(r.letter,GLYPHS[spec.glyph][2],mr,mg,mb) end
            end
            if spec.sourceToken=='white' or spec.here then SetText(r.source,'',1,1,1)
            elseif spec.sourceToken=='skill' then SetText(r.source,'',ns.Colour('skill'))
            else SetText(r.source,'',mr,mg,mb) end
            Fit(r.source,spec.source or '',spec.zone,half-16)
        end
    elseif spec.kind=='item' then
        Size(r.line2,math.max(8,ts-2))
        r.line2:ClearAllPoints();r.line2:SetPoint('LEFT',r,'LEFT',x,-6);r.line2:SetPoint('RIGHT',r,'RIGHT',-110,-6)
        -- The Upgrades view (GN1CR-6): line 2 is the source alone, from the glyph to the right edge; the key stats
        -- stay on hover.
        if spec.stats and not spec.wide then SetText(r.line2,spec.stats,mr,mg,mb) end
        if spec.glyph or spec.source then
            Size(r.source,math.max(8,ts-2))
            r.source:ClearAllPoints();r.glyph:ClearAllPoints()
            if spec.wide then
                r.glyph:SetPoint('LEFT',r,'LEFT',x,-6)
                r.source:SetPoint('LEFT',r.glyph,'RIGHT',2,0);r.source:SetWidth(math.max(40,width-x-20));r.source:SetJustifyH('LEFT')
            else
                r.source:SetPoint('RIGHT',r,'RIGHT',-6,-6);r.source:SetWidth(90)
                r.glyph:SetPoint('RIGHT',r.source,'LEFT',-2,0)
            end
            if spec.glyph=='unknown' then
                r.glyph:SetTexture(nil);SetText(r.letter,'?',mr,mg,mb);r.unknownHit:Show()
            elseif spec.glyph and GLYPHS[spec.glyph] then
                local ok=r.glyph:SetTexture(GLYPHS[spec.glyph][1])
                r.glyph:Show()
                if ok==false then SetText(r.letter,GLYPHS[spec.glyph][2],mr,mg,mb) end
            end
            -- State on the element (C5.3, C5.4): a recipe you know or a source in your zone in white, a recipe you
            -- could learn or a standing you have not reached in skill, everything else muted.
            if spec.sourceToken=='white' or spec.here then SetText(r.source,spec.source or '',1,1,1)
            elseif spec.sourceToken=='skill' then SetText(r.source,spec.source or '',ns.Colour('skill'))
            else SetText(r.source,spec.source or '',mr,mg,mb) end
            if spec.wide then Fit(r.source,spec.source,spec.zone,math.max(40,width-x-20)) end
        end
    end
    return h
end

-- Specs from the planner's results -----------------------------------------------------------------------
local function ItemIcon(info)
    if not S.Table(info) then return nil end
    if info.icon then return info.icon end
    local _,_,_,_,icon=S.Read(C_Item and C_Item.GetItemInfoInstant,info.link or info.id)
    return (S.Number(icon) or S.Text(icon)) and icon or nil
end
local function FirstSource(e)
    local list=e.sources
    if not list and e.row and ns.PlannerData.Sources then
        local ok,out=S.Call('planner sources',ns.PlannerData.Sources,e.id,e.row);list=ok and out or nil
    end
    if e.extra then local all={};for _,s in ipairs(list or {}) do if s.kind~='unknown' then all[#all+1]=s end end;for _,s in ipairs(e.extra) do all[#all+1]=s end;list=all end
    -- Line 2 names the first source the filters leave visible (GN1CR-3): a dungeon item that is also a quest
    -- reward shows the quest under Solo Only.
    local f=P.Filters()
    for _,s in ipairs(list or {}) do if P.Visible(s,f) then return s,list end end
    return list and list[1],list
end
-- The hover's source lines: the visible ones (GN1CR-3).
function U.Sources(e)
    local _,list=FirstSource(e)
    local f,out=P.Filters(),{}
    for _,s in ipairs(list or {}) do if P.Visible(s,f) then out[#out+1]=s end end
    return out
end
local function PercentSpec(row,pick)
    local p=P.Percent(row,pick)
    if p==nil then return nil end
    if p=='-' then return {pct='-',pctToken='muted'} end
    if p=='+' then return {pct='+',bar=1} end
    return {pct=('+%d%%'):format(math.floor(p+0.5)),bar=p/100}
end
-- Your zone's name (C_Map.GetBestMapForUnit, GetMapInfo: MapDocumentation.lua:49, :312), read once per paint time.
local hereAt,hereName=nil,nil
function U.HereZone()
    local now=S.Time()
    if hereAt~=now then
        hereAt=now
        local map=S.Read(C_Map and C_Map.GetBestMapForUnit,'player')
        local info=S.Number(map) and S.Read(C_Map.GetMapInfo,map)
        hereName=S.Table(info) and S.Text(info.name) and info.name~='' and info.name or nil
    end
    return hereName
end
local function ItemSpec(key,e,row,pick,results,kind)
    local info=e.info
    local first=FirstSource(e)
    local spec={kind=kind or 'item',icon=ItemIcon(info),quality=info.quality,name=info.name or ('Item ' .. tostring(e.id)),
        stats=U.KeyStats(info,results.weights),estimate=e.known==false}
    if kind=='item' or kind==nil then
        if first and first.kind=='unknown' then spec.glyph='unknown'
        elseif first then
            spec.glyph=first.kind;spec.source=(kind=='inst' and first.short) or first.line;spec.zone=first.zone
            spec.sourceToken=first.token;spec.here=first.zone~=nil and first.zone==U.HereZone() or nil
        end
        if not first then spec.glyph='unknown' end
    end
    if e.later then spec.badge=tostring(info.planLevel or info.reqLevel or '') end
    local p=pick and PercentSpec(row,pick)
    if p then spec.pct,spec.bar,spec.pctToken=p.pct,p.bar,p.pctToken or (e.later and 'skill' or 'upgrade') end
    spec.entry,spec.key=e,key
    return spec
end
U.ItemSpec=ItemSpec

-- Frames ---------------------------------------------------------------------------------------------------
local helper,tab,panel
local freshOpen=true
local view={mode='overview'} -- overview | slot (key, slot) | dungeons | instance (ci) | upgrades | plan; drawer or autofill on top
-- The slot picker's session state (D5.1): the search text, the page, the selected entry; never saved. The cached list
-- is rebuilt only when its results table, the filter generation, the acquired generation, the sort or the query
-- changes (GN1D-11, GN1DR-8): a page turn or a confirm repaint reuses it.
local picker={query='',page=1,sel=nil,starts={},cache={list=nil}}
U.picker=picker
local filterGen=0
U.view=view
local rows={}
local MAX_ROWS=32
local function Row(i)
    if rows[i] then return rows[i] end
    if i>MAX_ROWS then return nil end
    rows[i]=NewRow(panel.body)
    return rows[i]
end
local function InCombat() return S.Read(InCombatLockdown)==true end
-- Geometry (scope 5.3.1, GN1R-1, GN1Q-10): measured at each show, read only.
local function ModeTabs()
    local cf=rawget(_G,'CharacterFrame')
    local strip=S.Table(cf) and cf.ModeTabs
    local out={}
    if not (S.Table(strip) and type(strip.GetChildren)=='function') then return out,cf end
    local kids={S.Read(strip.GetChildren,strip)}
    for i=1,math.min(#kids,12) do
        local t=kids[i]
        if S.Table(t) and S.Read(t.IsShown,t)==true and S.Number(S.Read(t.GetRight,t)) and S.Number(S.Read(t.GetBottom,t)) then out[#out+1]=t end
    end
    return out,cf
end
function U.Measure()
    local tabs,cf=ModeTabs()
    local cfRight=S.Table(cf) and S.Read(cf.GetRight,cf)
    local stripW,low,lowBottom=64,nil,nil
    for _,t in ipairs(tabs) do
        local right,bottom=S.Read(t.GetRight,t),S.Read(t.GetBottom,t)
        if S.Number(cfRight) then stripW=math.max(stripW,right-cfRight) end
        if not lowBottom or bottom<lowBottom then low,lowBottom=t,bottom end
    end
    return stripW,low
end
local function Place()
    local cf=rawget(_G,'CharacterFrame')
    if not (S.Table(cf) and panel) then return end
    local stripW,low=U.Measure()
    panel:ClearAllPoints();panel:SetPoint('TOPLEFT',cf,'TOPRIGHT',stripW+6,0)
    tab:ClearAllPoints()
    if low then
        tab:SetPoint('TOPLEFT',low,'BOTTOMLEFT',0,-2)
        local w=S.Read(low.GetWidth,low)
        tab:SetSize(math.max(40,S.Number(w) and w or 40),44)
    else tab:SetPoint('TOPLEFT',cf,'TOPRIGHT',0,-48);tab:SetSize(40,44) end
end
U.Place=Place

-- GEAR-NEW-3 GV-3 (F6.GV3): Ellesmere's button look (ns.PaintButton); the accent marks the selected chip and the
-- primary action. GEAR3R-2: Look and leaving keep a primary button (Done, Fill Plan, Auto-fill) on the accent.
local function SmallButton(parent,text,w,h,primary)
    local b=CreateFrame('Button',nil,parent)
    b:SetSize(w,h)
    b.primary,b.gearTokens=primary and true or nil,ns.ButtonTokens()
    b.gearBg=Tex(b,'BACKGROUND');b.gearBg:SetAllPoints()
    b.border=Border(b,1,1,1,1)
    b.label=Font(b,11,nil,1,1,1)
    b.label:SetPoint('CENTER');b.label:SetText(text)
    function b.Look(selected) b.selected=selected;ns.PaintButton(b,false,Accent()) end
    b:SetScript('OnEnter',function()
        ns.PaintButton(b,true,Accent())
        if b.tip and GameTooltip then GameTooltip:SetOwner(b,'ANCHOR_RIGHT');GameTooltip:SetText(b.tip,1,1,1,1,true);GameTooltip:Show() end
    end)
    b:SetScript('OnLeave',function() ns.PaintButton(b,false,Accent());if GameTooltip then GameTooltip:Hide() end end)
    ns.PaintButton(b,false,Accent())
    return b
end
U.SmallButton=SmallButton

local Repaint,Drive,OnChange,Wheel,ClearSearch
local function Filters() return P.Filters() end
-- Filters are written into a full copy of the defaults the first time (scope 5.3.7; section 6).
function U.EditFilters()
    local c=ns.Char()
    filterGen=filterGen+1 -- every write goes through here (GN1DR-8)
    if not S.Table(c.plannerFilters) then
        local d=P.FILTER_DEFAULTS
        c.plannerFilters={lookahead=d.lookahead,hideSource={},hideTypes={},hideSuffix=d.hideSuffix,otherFaction=d.otherFaction,hideOwned=d.hideOwned,
            soloOnly=d.soloOnly,sort=d.sort,hideRaids=d.hideRaids,hideNoReq=d.hideNoReq,boeOnly=d.boeOnly,view='slots'}
    end
    P.Filters()
    return c.plannerFilters
end
-- The view chips (GN1C-8, D5.3): Slots, Dungeons, Upgrades and Plan are kept; anything else returns to Slots.
-- Amendment D D5.3: the Plan view joins (the GN1C-8 pattern).
local VIEWS={slots='overview',dungeons='dungeons',upgrades='upgrades',plan='plan'}
local function ViewName()
    local f=ns.Char().plannerFilters
    local v=S.Table(f) and f.view or nil
    if v~=nil and not VIEWS[v] then f.view='slots';S.Note('planner filter:view','Invalid planner filter reset');v='slots' end
    return v or 'slots'
end
-- The panel mode a view opens in (the Dungeons view falls back to Slots while it is greyed).
local function ViewMode()
    local v=ViewName()
    if v=='dungeons' and U.DungeonsReason() then return 'overview' end
    return VIEWS[v]
end
U.ViewName=ViewName
-- The Dungeons chip is greyed while no dungeon source is active (GN1BR-7: AtlasLoot today).
function U.DungeonsReason()
    local state=C.State()
    if state=='ok' then return nil end
    return state=='off' and 'AtlasLoot Sources is off.' or C.REASONS[state]
end

local function HeaderLook()
    local h=panel.head
    local f=Filters()
    local level=ns.Level()
    local look=f.lookahead or 0
    h.chip:SetText(tostring(math.min(ns.MAX_LEVEL,level+look)))
    if look>0 then h.chip:SetTextColor(ns.Colour('skill')) else h.chip:SetTextColor(1,1,1) end
    h.prev:SetAlpha(look<=0 and 0.2 or 0.6)
    h.next:SetAlpha((look>=5 or level+look>=ns.MAX_LEVEL) and 0.2 or 0.6)
    local res=P.Results()
    h.dot:SetColorTexture(ns.Colour(res and res.build or 'plannerQuiet'))
    local active=view.drawer or next(f.hideSource or {})~=nil or next(f.hideTypes or {})~=nil or f.hideSuffix or f.otherFaction or f.hideOwned or f.soloOnly
        or f.hideRaids or f.hideNoReq or f.boeOnly
    h.filters.Look(active and true or false)
    local v=ViewName()
    panel.strip.slots.Look(v=='slots');panel.strip.dungeons.Look(v=='dungeons');panel.strip.upgrades.Look(v=='upgrades');panel.strip.plan.Look(v=='plan')
    local reason=U.DungeonsReason()
    panel.strip.dungeons:SetAlpha(reason and 0.3 or 1)
    panel.strip.dungeons.tip=reason
end
function U.CoverageText()
    local res=P.Results()
    local parts={}
    local pr=res and res.providers or {}
    if pr.atlasloot then parts[#parts+1]='AtlasLoot Forever' end
    if pr.questie then parts[#parts+1]='Questie' end
    if pr.auction then parts[#parts+1]='Auction House' end
    if pr.bags then parts[#parts+1]=pr.bank and 'bags, bank' or 'bags' end
    if pr.quests then parts[#parts+1]='quest log' end
    local _,build=S.Read(GetBuildInfo)
    local data=res and res.hasData and ('Item data: ' .. tostring(ns.PlannerData.BuildState())) or ('Item data: none for ' .. tostring(S.Text(build) and build or '?'))
    return data .. '. Candidates: ' .. (#parts>0 and table.concat(parts,', ') or 'none') .. '.','Ranked by Forever Gear Companion\'s scores.'
end

local function Build()
    local cf,pd=rawget(_G,'CharacterFrame'),rawget(_G,'PaperDollFrame')
    if not (S.Table(cf) and S.Table(pd) and CreateFrame) then return false end
    helper=CreateFrame('Frame',nil,cf)
    helper:SetSize(1,1);helper:SetPoint('TOPLEFT',cf,'TOPLEFT',0,0)
    helper:SetScript('OnHide',function() freshOpen=true end)
    helper:Show()
    tab=CreateFrame('Button',nil,pd)
    tab.bg=Tex(tab,'BACKGROUND',0,0,0,0.5);tab.bg:SetAllPoints()
    tab.border=Border(tab,U.PanelColour('border'))
    tab.icon=Tex(tab,'ARTWORK');tab.icon:SetSize(28,28);tab.icon:SetPoint('CENTER');tab.icon:SetTexture('Interface\\Icons\\INV_Helmet_03');tab.icon:SetTexCoord(0.08,0.92,0.08,0.92)
    tab:SetScript('OnClick',function() U.Open() end)
    tab:SetScript('OnEnter',function(self)
        local r,g,b=Accent();if tab.border and tab.border.SetColor then tab.border:SetColor(r,g,b,1) end
        if GameTooltip then GameTooltip:SetOwner(self,'ANCHOR_RIGHT');GameTooltip:SetText('Best in Slot');GameTooltip:Show() end
    end)
    tab:SetScript('OnLeave',function() if tab.border and tab.border.SetColor then tab.border:SetColor(U.PanelColour('border')) end;if GameTooltip then GameTooltip:Hide() end end)
    -- Open With Character Window (GN1R-11, GN1Q-1): the first show of the tab after the window opened.
    tab:SetScript('OnShow',function() Place();if ns.Char().plannerAutoOpen and freshOpen then U.Open() end end)
    panel=CreateFrame('Frame',nil,pd)
    panel:SetClampedToScreen(true)
    panel:Hide()
    panel.bg=Tex(panel,'BACKGROUND',1,1,1,1);panel.bg:SetAllPoints()
    panel.border=Border(panel,1,1,1,0.15)
    -- The claims follow what the player can see: the window or the mode closing hides the panel too.
    panel:SetScript('OnShow',function() P.onChange=OnChange;Place();P.Open();Repaint();Drive() end)
    panel:SetScript('OnHide',function() if ClearSearch then ClearSearch() end;P.Close() end)
    local head=CreateFrame('Frame',nil,panel);head:SetHeight(24)
    head:SetPoint('TOPLEFT',panel,'TOPLEFT',8,-2);head:SetPoint('TOPRIGHT',panel,'TOPRIGHT',-8,-2)
    head.div=Tex(head,'ARTWORK',1,1,1,0.06);head.div:SetHeight(1);head.div:SetPoint('BOTTOMLEFT');head.div:SetPoint('BOTTOMRIGHT')
    local ar,ag,ab=Accent()
    head.title=Font(head,12,nil,ar,ag,ab);head.title:SetPoint('LEFT',head,'LEFT',0,0);head.title:SetText('Best in Slot')
    head.prev=CreateFrame('Button',nil,head);head.prev:SetSize(12,12);head.prev:SetPoint('LEFT',head.title,'RIGHT',10,0)
    head.prev:SetNormalTexture('Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up');head.prev:SetPushedTexture('Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Down')
    head.chipBox=CreateFrame('Frame',nil,head);head.chipBox:SetSize(44,18);head.chipBox:SetPoint('LEFT',head.prev,'RIGHT',2,0)
    Tex(head.chipBox,'BACKGROUND',0,0,0,0.5):SetAllPoints();Border(head.chipBox,1,1,1,0.2)
    head.chip=Font(head.chipBox,12,nil,1,1,1);head.chip:SetPoint('CENTER')
    head.next=CreateFrame('Button',nil,head);head.next:SetSize(12,12);head.next:SetPoint('LEFT',head.chipBox,'RIGHT',2,0)
    head.next:SetNormalTexture('Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up');head.next:SetPushedTexture('Interface\\Buttons\\UI-SpellbookIcon-NextPage-Down')
    local function Step(d)
        local f=U.EditFilters()
        local n=math.max(0,math.min(5,(f.lookahead or 0)+d))
        if ns.Level()+n>ns.MAX_LEVEL then n=math.max(0,ns.MAX_LEVEL-ns.Level()) end
        if n==f.lookahead then return end
        f.lookahead=n;P.StartPass('lookahead');Repaint()
    end
    head.prev:SetScript('OnClick',function() Step(-1) end);head.next:SetScript('OnClick',function() Step(1) end)
    head.dotFrame=CreateFrame('Frame',nil,head);head.dotFrame:SetSize(8,8);head.dotFrame:SetPoint('LEFT',head.next,'RIGHT',10,0)
    Tex(head.dotFrame,'BACKGROUND',0,0,0,1):SetAllPoints()
    head.dot=Tex(head.dotFrame,'ARTWORK',1,1,1,1);head.dot:SetPoint('TOPLEFT',1,-1);head.dot:SetPoint('BOTTOMRIGHT',-1,1)
    head.dotFrame:EnableMouse(true)
    head.dotFrame:SetScript('OnEnter',function(self)
        if not GameTooltip then return end
        local a,b=U.CoverageText()
        GameTooltip:SetOwner(self,'ANCHOR_RIGHT');GameTooltip:SetText(a,1,1,1,1,true);GameTooltip:AddLine(b,ns.Colour('muted'));GameTooltip:Show()
    end)
    head.dotFrame:SetScript('OnLeave',function() if GameTooltip then GameTooltip:Hide() end end)
    head.close=CreateFrame('Button',nil,head);head.close:SetSize(16,16);head.close:SetPoint('RIGHT',head,'RIGHT',0,0)
    head.closeText=Font(head.close,12,nil,1,1,1);head.closeText:SetPoint('CENTER');head.closeText:SetText('X');head.closeText:SetAlpha(0.6)
    head.close:SetScript('OnEnter',function() head.closeText:SetAlpha(1) end);head.close:SetScript('OnLeave',function() head.closeText:SetAlpha(0.6) end)
    head.close:SetScript('OnClick',function() U.Close() end)
    head.filters=SmallButton(head,'Filters',58,18);head.filters:SetPoint('RIGHT',head.close,'LEFT',-8,0)
    head.filters:SetScript('OnClick',function() view.drawer=not view.drawer;view.autofill,view.drawerBack=false,nil;Repaint() end)
    panel.head=head
    -- The view strip (Amendment B B5.2, Amendment C C5.4, Amendment D D5.3): Slots, Dungeons, Upgrades and Plan, each
    -- (inner - 12) / 4 wide at paint (GN1D-6).
    local strip=CreateFrame('Frame',nil,panel);strip:SetHeight(22)
    strip:SetPoint('TOPLEFT',head,'BOTTOMLEFT',0,0);strip:SetPoint('TOPRIGHT',head,'BOTTOMRIGHT',0,0)
    strip.slots=SmallButton(strip,'Slots',64,18);strip.slots:SetPoint('LEFT',strip,'LEFT',0,0)
    strip.dungeons=SmallButton(strip,'Dungeons',64,18);strip.dungeons:SetPoint('LEFT',strip.slots,'RIGHT',4,0)
    strip.upgrades=SmallButton(strip,'Upgrades',64,18);strip.upgrades:SetPoint('LEFT',strip.dungeons,'RIGHT',4,0)
    strip.plan=SmallButton(strip,'Plan',64,18);strip.plan:SetPoint('LEFT',strip.upgrades,'RIGHT',4,0)
    local function SetView(v)
        if v=='dungeons' and U.DungeonsReason() then return end
        if ClearSearch then ClearSearch() end
        U.EditFilters().view=v;view.mode=VIEWS[v];view.drawer,view.autofill,view.drawerBack=false,false,nil;Repaint()
    end
    strip.slots:SetScript('OnClick',function() SetView('slots') end)
    strip.dungeons:SetScript('OnClick',function() SetView('dungeons') end)
    strip.upgrades:SetScript('OnClick',function() SetView('upgrades') end)
    strip.plan:SetScript('OnClick',function() SetView('plan') end)
    panel.strip=strip
    panel.progress=Tex(panel,'ARTWORK',1,1,1,0.1);panel.progress:SetHeight(2)
    panel.progress:SetPoint('TOPLEFT',strip,'BOTTOMLEFT',0,0);panel.progress:SetPoint('TOPRIGHT',strip,'BOTTOMRIGHT',0,0)
    panel.progressFill=Tex(panel,'OVERLAY',ar,ag,ab,1);panel.progressFill:SetHeight(2);panel.progressFill:SetPoint('TOPLEFT',panel.progress,'TOPLEFT',0,0)
    panel.body=CreateFrame('Frame',nil,panel)
    panel.body:SetPoint('TOPLEFT',strip,'BOTTOMLEFT',0,-2);panel.body:SetPoint('TOPRIGHT',strip,'BOTTOMRIGHT',0,-2)
    panel.drawer=CreateFrame('Frame',nil,panel);panel.drawer:SetAllPoints(panel.body);panel.drawer:Hide()
    panel.drawer.items={}
    -- The mouse wheel turns the picker's pages and scrolls the drawers (D5.1, GN1D-4).
    panel.body:EnableMouseWheel(true)
    panel.body:SetScript('OnMouseWheel',function(_,delta) if Wheel then Wheel(delta) end end)
    return true
end

-- The drawer (scope 5.3.7): sources, armour and weapon types, options, Reset Filters and Done.
-- Amendment C C5.4: World Drop, Reputation and Auction House join the source boxes; Solo Only the options, which go
-- to two columns so a Warrior's drawer fits the panel (GN1C-9). Amendment D D5.3: Hide Raids and Hide No Required
-- Level make 6 options in 3 rows, so the drawer scrolls with the mouse wheel; Reset Filters and Done stay pinned at
-- its bottom (GN1D-4). Done returns to the Auto-fill drawer when Filters was opened from it (GN1DR-21).
local SOURCE_BOXES={{'quest','Quest'},{'dungeon','Dungeon or Raid'},{'crafted','Crafted'},{'boe','Bind on Equip'},{'vendor','Vendor'},
    {'world','World Drop'},{'reputation','Reputation'},{'auction','Auction House'},{'unknown','Unknown'}}
-- Amendment E E2: Bind on Equip Only acts on live reads and on the data's rows alike (one predicate, Planner.lua IsBoE), so
-- its box always acts.
local OPTION_BOXES={{'hideSuffix','Hide Random Suffixes'},{'otherFaction','Show Other Faction'},{'hideOwned','Hide Items I Own'},{'soloOnly','Solo Only'},
    {'hideRaids','Hide Raids'},{'hideNoReq','Hide No Required Level'},{'boeOnly','Bind on Equip Only'}}
U.SOURCE_BOXES,U.OPTION_BOXES=SOURCE_BOXES,OPTION_BOXES
local function DrawerItem(i,kind)
    local d=panel.drawer
    local it=d.items[i]
    if not it then
        it=CreateFrame('Button',nil,d)
        it.box=CreateFrame('Frame',nil,it);it.box:SetSize(12,12);it.box:SetPoint('LEFT',it,'LEFT',0,0)
        Tex(it.box,'BACKGROUND',0,0,0,0.5):SetAllPoints();it.boxBorder=Border(it.box,1,1,1,0.3)
        it.check=Tex(it.box,'ARTWORK',1,1,1,1);it.check:SetSize(8,8);it.check:SetPoint('CENTER')
        it.label=Font(it,11,nil,1,1,1);it.label:SetPoint('LEFT',it.box,'RIGHT',4,0);it.label:SetPoint('RIGHT',it,'RIGHT',0,0);it.label:SetJustifyH('LEFT')
        it:SetScript('OnEnter',function()
            local r,g,b=Accent();if it.boxBorder and it.boxBorder.SetColor then it.boxBorder:SetColor(r,g,b,1) end;it.label:SetTextColor(1,1,1)
            if it.reason and GameTooltip then GameTooltip:SetOwner(it,'ANCHOR_RIGHT');GameTooltip:AddLine(it.reason,1,1,1,true);GameTooltip:Show() end
        end)
        it:SetScript('OnLeave',function() if it.boxBorder and it.boxBorder.SetColor then it.boxBorder:SetColor(1,1,1,0.3) end;it.label:SetTextColor(1,1,1,0.8);if it.reason and GameTooltip then GameTooltip:Hide() end end)
        d.items[i]=it
    end
    it:Show()
    return it
end
local PaintDrawer
PaintDrawer=function(width,height)
    local d=panel.drawer
    d.headers=d.headers or {}
    for _,it in ipairs(d.items) do it:Hide() end
    for _,h in ipairs(d.headers) do h:Hide() end
    local col=(width-8)/2
    local y,n,hn=-2,0,0
    local ar,ag,ab=Accent()
    local area=height-26 -- above the pinned buttons
    local scroll=view.drawerScroll or 0
    local function Place(o,x,top)
        o:ClearAllPoints();o:SetPoint('TOPLEFT',d,'TOPLEFT',x,top+scroll)
        local inside=top+scroll<=0 and top+scroll-18>=-area
        if inside then o:Show() else o:Hide() end
    end
    local function Header(text)
        hn=hn+1
        local h=d.headers[hn]
        if not h then h=Font(d,12,nil,1,1,1);d.headers[hn]=h end
        h:SetTextColor(1,1,1,0.41);h:SetText(text);Place(h,0,y)
        y=y-18
    end
    local function Boxes(list)
        for i,b in ipairs(list) do
            n=n+1
            local it=DrawerItem(n)
            it:SetSize(col,18)
            Place(it,(i-1)%2*(col+8),y-math.floor((i-1)/2)*18)
            it.label:SetText(b.label);it.label:SetTextColor(1,1,1,0.8)
            it.check:SetColorTexture(ar,ag,ab,1);it.check:SetShown(b.on())
            it.reason=b.reason and b.reason() or nil
            it:SetAlpha(it.reason and 0.3 or 1)
            it:SetScript('OnClick',function() if it.reason then return end;b.set();Repaint() end)
        end
        y=y-math.ceil(#list/2)*18
    end
    Header('SOURCES')
    local src={}
    for _,s in ipairs(SOURCE_BOXES) do
        local kind=s[1]
        src[#src+1]={label=s[2],on=function() return not Filters().hideSource[kind] end,
            set=function() local e=U.EditFilters();e.hideSource[kind]=(not e.hideSource[kind]) or nil;P.StartPass('filter') end}
    end
    Boxes(src)
    Header('ARMOR AND WEAPONS')
    local types={}
    for _,t in ipairs(P.TypeList()) do
        local key=t.key
        types[#types+1]={label=t.label,on=function() return not Filters().hideTypes[key] end,
            set=function() local e=U.EditFilters();e.hideTypes[key]=(not e.hideTypes[key]) or nil;P.StartPass('filter') end}
    end
    Boxes(types)
    Header('OPTIONS')
    local opts={}
    for _,o in ipairs(OPTION_BOXES) do
        local key=o[1]
        opts[#opts+1]={label=o[2],on=function() return Filters()[key]==true end,
            set=function() local e=U.EditFilters();e[key]=not e[key];if key=='hideOwned' then P.Reclaim() else P.StartPass('filter') end end}
    end
    Boxes(opts)
    d.used=-y -- the boxes' height (the Reset Filters and Done buttons take 22 more)
    d.area,d.maxScroll=area,math.max(0,d.used-area)
    if scroll>d.maxScroll then view.drawerScroll=d.maxScroll;return PaintDrawer(width,height) end
    if not d.reset then
        d.reset=SmallButton(d,'Reset Filters',86,22)
        d.reset:SetScript('OnClick',function() ns.Char().plannerFilters=nil;filterGen=filterGen+1;P.Reclaim();P.StartPass('filter');Repaint() end)
        d.done=SmallButton(d,'Done',86,22,true)
        d.done:SetScript('OnClick',function() view.drawer=false;if view.drawerBack=='autofill' then view.autofill=true end;view.drawerBack=nil;Repaint() end)
    end
    d.reset:ClearAllPoints();d.reset:SetPoint('BOTTOMRIGHT',d,'BOTTOM',-4,0)
    d.done:ClearAllPoints();d.done:SetPoint('BOTTOMLEFT',d,'BOTTOM',4,0)
end

-- Row lists per view --------------------------------------------------------------------------------------
local OVERVIEW={{1},{2},{3},{15},{5},{9},{10},{6},{7},{8},{'finger',11},{'finger',12},{'trinket',13},{'trinket',14},{16},{17},{18}}
local HUNTER_EXTRA={{'ammo'},{'quiver'}}
local function IsHunter() local _,class=S.Read(UnitClass,'player');return class=='HUNTER' end
local function WornFor(res,key,slot)
    local set=res and res.set
    if key=='ammo' then
        local row=res and res.rows and res.rows.ammo
        return row and row.worn
    end
    if key=='quiver' then local row=res and res.rows and res.rows.quiver;return row and row.worn and row.worn.info end
    local entry=set and set[slot or key]
    return entry and entry.info
end
local function OverviewSpecs(res)
    local list={}
    local hunter=IsHunter()
    local order={}
    for _,o in ipairs(OVERVIEW) do order[#order+1]=o end
    if hunter then for _,o in ipairs(HUNTER_EXTRA) do order[#order+1]=o end end
    for _,o in ipairs(order) do
        local key,slot=o[1],o[2]
        local worn=WornFor(res,key,slot)
        local wornIcon=ItemIcon(worn)
        local row=res and res.rows and res.rows[key]
        local pick,why
        if row then pick,why=P.Pick(key,slot) end
        local spec
        if pick then
            spec=ItemSpec(key,pick.entry,row,pick,res,'item')
        elseif row and (row.state=='hidden' or why=='hidden') then
            spec={kind='item',name=worn and worn.name or SLOT_NAMES[slot or key],nameMuted=true,hiddenSquare=true}
        elseif row and (row.state=='best' or row.state=='upgrade') and worn then
            spec={kind='item',icon=wornIcon,quality=worn.quality,name=worn.name,stats=U.KeyStats(worn,res.weights),pct='=',pctToken='plannerQuiet'}
        elseif worn then
            spec={kind='item',icon=wornIcon,quality=worn.quality,name=worn.name,stats=U.KeyStats(worn,res and res.weights)}
            if res and res.state~='nodata' and row and #row.list==0 and (res.pending or 0)==0 then spec.pct='=';spec.pctToken='plannerQuiet' end
        else
            spec={kind='item',pending=res and (res.pending or 0)>0 or false,name=nil}
        end
        spec.wornIcon=wornIcon or nil
        spec.key,spec.slot=key,slot
        list[#list+1]=spec
    end
    return list
end
-- The slot picker (Amendment D D5.1; GN1DR-4..9, -12) ------------------------------------------------------
local PAIR_OF={[11]={11,12},[12]={12,11},[13]={13,14},[14]={14,13}}
-- The plan key of a picker: the opened ring or trinket slot (the first of the pair when none was named).
local function PlanKey(key,slot)
    if key=='finger' then return slot==12 and 12 or 11 end
    if key=='trinket' then return slot==14 and 14 or 13 end
    return key
end
U.PlanKey=PlanKey
-- Search (D5.1): a plain, case-insensitive substring of the name or the first visible source's line; both lowered
-- strings are cached on the entry once. A pending row (no name yet) matches only the empty query.
local function Match(e,q)
    if q=='' then return true end
    if e.lname==nil then e.lname=S.Text(e.info and e.info.name) and e.info.name:lower() or false end
    if not e.lname then return false end
    if e.lsrc==nil then local s=FirstSource(e);e.lsrc=s and S.Text(s.line) and s.line:lower() or false end
    return e.lname:find(q,1,true)~=nil or e.lsrc~=false and e.lsrc:find(q,1,true)~=nil
end
-- The cached list (GN1D-11, GN1DR-8, GN1DR-9): rebuilt only when the results, the slot, the filter generation (any
-- filter write, a bag change), the acquired generation, the sort or the query changes; a page turn or a confirm
-- repaint reuses it. A rebuild is one list of at most 40 references (P.List, then the query in place).
function U.PickerList(res,key)
    local c=picker.cache
    local f=Filters()
    local agen=P.AcquiredGen()
    if c.list and c.res==res and c.key==key and c.gen==filterGen and c.agen==agen and c.q==picker.query and c.sort==f.sort then return c.list end
    if c.res~=res or c.key~=key or c.q~=picker.query then picker.page=1 end
    local list=P.List(key)
    local n=0
    for i=1,#list do local e=list[i];list[i]=nil;if Match(e,picker.query) then n=n+1;list[n]=e end end
    c.list,c.res,c.key,c.gen,c.agen,c.q,c.sort=list,res,key,filterGen,agen,picker.query,f.sort
    picker.builds=(picker.builds or 0)+1
    return list
end
-- The delta (D5.1, D5.8, GN1DR-4): an upgrade shows its setup gain, +N in upgrade (skill for a later level); any other
-- item its score against the worn reference, -N in muted, or = in muted when it is not better as a setup; = in
-- plannerQuiet for what you wear; - in muted without a score; a ~ prefix for an estimate. Never red (GN1D-5).
local function Delta(key,e)
    if e.worn then return '=','plannerQuiet' end
    local est=e.known==false and '~' or ''
    if e.gain then return est .. '+' .. U.Points(e.gain),e.later and 'skill' or 'upgrade' end
    if not S.Number(e.score) then return '-','muted' end
    local d=e.score-(P.WornRef(key,e) or 0)
    if d>=0 then return est .. '=','muted' end
    return est .. U.Points(d),'muted'
end
U.Delta=Delta
local function PickerSpec(key,e,row,res,kind)
    local spec=ItemSpec(key,e,row,nil,res,kind or 'item')
    spec.picker,spec.wornIcon=true,false
    spec.scoreText=U.Points(e.score)
    spec.delta,spec.deltaToken=Delta(key,e)
    if P.IsAcquired(e.id) then spec.acquired,spec.nameMuted=true,true end
    spec.selected=picker.sel==e or nil
    return spec
end
-- The pinned worn row (GN1DR-5): the opened slot first, with the accent edge; rings and trinkets pin both worn items
-- of the pair. Entries are kept per slot so a selection survives repaints.
picker.worn={}
local function WornEntry(slot,info,score)
    local w=picker.worn[slot]
    if not (w and w.info==info) then w={id=info.id,info=info,worn=true,live=true,sources={{kind='owned',line='Equipped',tip='You wear it'}}};picker.worn[slot]=w end
    w.score=score
    return w
end
local function PinnedSpecs(res,key,slot,out)
    local pair=key=='finger' or key=='trinket'
    local slots=pair and (PAIR_OF[slot] or (key=='finger' and PAIR_OF[11] or PAIR_OF[13])) or nil
    local n=pair and 2 or 1
    for i=1,n do
        local s=slots and slots[i] or key
        local info=WornFor(res,key,s)
        local spec
        if info then
            local row=res.rows and res.rows[key]
            local score=key=='ammo' and (row and row.wornDPS) or key=='quiver' and P.WornRef('quiver') or res.set[s] and res.set[s].score
            local e=WornEntry(s,info,S.Number(score) and score or nil)
            spec={kind='item',picker=true,icon=ItemIcon(info),quality=info.quality,name=info.name,stats=U.KeyStats(info,res.weights),
                scoreText=U.Points(e.score),delta='=',deltaToken='plannerQuiet',entry=e,key=key,wornIcon=false,selected=picker.sel==e or nil}
            if P.IsAcquired(info.id) then spec.acquired,spec.nameMuted=true,true end
        else
            spec={kind='item',picker=true,icon='Interface\\PaperDoll\\UI-Backpack-EmptySlot',name='Empty',nameMuted=true,delta='',wornIcon=false}
        end
        spec.pinned=i==1
        out[#out+1]=spec
    end
    return n
end
-- Rows per page (D5.1, GN1DR-5): the body less the slot header (24), the search (22), the pinned rows, the pager
-- (18) and the footer (22): 12 for 17 rows and 14 for a Hunter's 19 at Text Size 11; one fewer with a pair pinned.
function U.PerPage(rowsH,pinned)
    local rh=U.RowHeight()
    return math.max(1,math.floor((rowsH-24-22-pinned*rh-18-22)/rh))
end
-- Page starts: suffix sub-rows count against the page and an expanded item never splits across pages.
local function Pages(list,per)
    local starts=picker.starts
    local n,used=0,per
    for i=1,#list do
        local e=list[i]
        local need=1+((e.variants and view.expanded and view.expanded[e]) and math.min(#e.variants,6) or 0)
        if used+need>per then n=n+1;starts[n]=i;used=0 end
        used=used+need
    end
    for i=n+1,#starts do starts[i]=nil end
    return math.max(1,n)
end
U.Pages=Pages
local function DungeonSpecs(res)
    local list={}
    for _,d in ipairs(res and res.dungeons or {}) do
        local range=d.min and ((d.derived and '~' or '') .. d.min .. '-' .. d.max) or ''
        -- Mark Acquired (D5.2): an acquired pick leaves the Dungeons view at paint (no pass).
        local ups=0
        for _,pick in ipairs(d.upgrades) do if not P.IsAcquired(pick.entry.id) then ups=ups+1 end end
        local count,token
        if d.next then count,token='next','skill'
        elseif ups>0 then count,token=ups .. ' up','upgrade'
        else count,token='=','plannerQuiet' end
        list[#list+1]={kind='inst',name=d.name,range=range,next=d.next,count=count,countToken=token,ci=d.ci}
        local shownN=0
        for _,pick in ipairs(d.upgrades) do
            if shownN>=3 then break end
            if not P.IsAcquired(pick.entry.id) then
            shownN=shownN+1
            local row=res.rows[pick.key]
            local s=ItemSpec(pick.key,pick.entry,row,pick,res,'sub')
            s.slot=SLOT_SHORT[pick.key] or ''
            list[#list+1]=s
            end
        end
    end
    return list
end
local function InstanceSpecs(res,ci)
    local list={}
    for _,d in ipairs(res and res.dungeons or {}) do
        if d.ci==ci then
            for _,pick in ipairs(d.upgrades) do if not P.IsAcquired(pick.entry.id) then
                local row=res.rows[pick.key]
                local s=ItemSpec(pick.key,pick.entry,row,pick,res,'item')
                s.glyph,s.source='dungeon',pick.source and pick.source.short or 'Dungeon'
                s.wornIcon=ItemIcon(WornFor(res,pick.key,pick.target))
                list[#list+1]=s
            end end
            return list,d
        end
    end
    return list,nil
end
-- The Upgrades view (Amendment C C5.4): per slot a header, its best upgrades (at most 3) and "+N more", which opens
-- the slot view. Each item row's line 2 is its first visible source.
local UPGRADES_PER_SLOT=3
-- Rings and trinkets open the slot view of the slot the upgrade replaces.
local function SlotOf(key,e) if key=='finger' or key=='trinket' then return e and e.target or nil end end
local function UpgradeGroups(res)
    local groups={}
    for _,g in ipairs(P.Upgrades()) do
        local first,top=g.list[1],g.top or g.list[1]
        local head={kind='head',name=(SLOT_NAMES[g.key] or ''):upper(),count=tostring(#g.list),key=g.key}
        local p=PercentSpec(g.row,{entry=top,gain=top.gain,target=top.target})
        if p then head.pct,head.pctToken=p.pct,p.pctToken end
        local specs={head}
        for i=1,math.min(#g.list,UPGRADES_PER_SLOT) do
            local e=g.list[i]
            local s=ItemSpec(g.key,e,g.row,{entry=e,gain=e.gain,target=e.target},res,'item')
            s.wide,s.wornIcon,s.slot=true,false,SlotOf(g.key,e)
            specs[#specs+1]=s
        end
        if #g.list>UPGRADES_PER_SLOT then
            specs[#specs+1]={kind='more',text=('+%d more'):format(#g.list-UPGRADES_PER_SLOT),key=g.key,slot=SlotOf(g.key,first),open=true}
        end
        groups[#groups+1]=specs
    end
    return groups
end

-- The Plan view (Amendment D D5.3; features.json gear/planner/plan-autofill) -----------------------------------
local PLAN_ORDER,PLAN_ORDER_H={},{}
for _,o in ipairs(OVERVIEW) do PLAN_ORDER[#PLAN_ORDER+1]=o;PLAN_ORDER_H[#PLAN_ORDER_H+1]=o end
for _,o in ipairs(HUNTER_EXTRA) do PLAN_ORDER_H[#PLAN_ORDER_H+1]=o end
-- One compact row per overview slot (18 high, as the Dungeons sub-rows): the planned item with its delta (= when you
-- wear it), the check glyph when acquired; a slot with no plan shows its name in muted and "-" (no blank gap); a
-- planned item Gear cannot use now stays, muted with "-" and Gear's reason on hover.
local function PlanSpecs(res)
    local list={}
    local plan=P.Plan()
    for _,o in ipairs(IsHunter() and PLAN_ORDER_H or PLAN_ORDER) do
        local key,slot=o[1],o[2]
        local pk=slot or key
        local s=plan.slots[pk]
        local spec
        if not s then spec={kind='sub',name=SLOT_NAMES[pk],nameMuted=true,pct='-',pctToken='muted'}
        else
            local e=P.PlannedEntry(pk,s)
            if not e then spec={kind='sub',pending=true,pct='',pctToken='muted'}
            else
                spec=ItemSpec(key,e,res and res.rows and res.rows[key],nil,res,'sub')
                spec.pct,spec.pctToken=Delta(key,e)
                if e.planned and not e.usable then spec.nameMuted,spec.pct,spec.pctToken,spec.reason=true,'-','muted',S.Text(e.info.reason) and e.info.reason or 'Gear cannot use this item now' end
                if P.IsAcquired(s.id) then spec.acquired=true end
            end
        end
        spec.slot=SLOT_SHORT[key] or '';spec.key,spec.planKey,spec.planSlot=key,pk,slot
        list[#list+1]=spec
    end
    return list
end
-- The Auto-fill drawer's hand choosers (D5.3): Any, or what this character knows, within Weapon Preference
-- (Equipment.lua E.Slots); the Off Hand adds Shield, Held In Off-hand, one-hand weapons when CanDualWield, and None.
local RANGED_SUB={[2]=true,[3]=true,[16]=true,[18]=true,[19]=true}
local TWO_HAND={[1]=true,[5]=true,[6]=true,[8]=true,[10]=true}
local ONE_HAND={[0]=true,[4]=true,[7]=true,[13]=true,[15]=true}
local function Style()
    local c=ns.Char()
    if c.weaponStyle~='preset' and S.Text(c.weaponStyle) then return c.weaponStyle end
    local w=ns.Weights.Current()
    return S.Table(w) and S.Text(w.weapons) and w.weapons or 'any'
end
function U.FillOptions(which)
    local out={'any'}
    local style,dual=Style(),S.Yes(S.Read(CanDualWield))
    local types=P.TypeList()
    for _,t in ipairs(types) do
        local sub=t.sub
        if which=='main' and t.class==2 and not RANGED_SUB[sub] and sub~=14 and sub~=20 then
            local ok=not (style=='2h' and not TWO_HAND[sub]) and not (style=='dagger and any' and sub~=15)
                and not (TWO_HAND[sub] and (style=='weapon and shield' or style=='dual wield' and dual))
            if ok then out[#out+1]=t.key end
        elseif which=='ranged' and (t.class==2 and RANGED_SUB[sub] or t.class==4 and sub>=7 and sub<=9) then out[#out+1]=t.key end
    end
    if which=='off' then
        for _,t in ipairs(types) do if t.key=='4:6' and (style=='any' or style=='weapon and shield') then out[#out+1]='4:6' end end
        if style=='any' then out[#out+1]='holdable' end
        if dual and style~='weapon and shield' and style~='2h' then
            for _,t in ipairs(types) do if t.class==2 and ONE_HAND[t.sub] then out[#out+1]=t.key end end
        end
        out[#out+1]='none'
    end
    return out
end
local function ChoiceLabel(v)
    if v==nil or v=='any' then return 'Any' elseif v=='none' then return 'None' elseif v=='holdable' then return 'Held In Off-hand' end
    return ns.PlannerData.TypeLabel(v) or v
end
U.ChoiceLabel=ChoiceLabel

-- Interaction (scope 5.3.6) --------------------------------------------------------------------------------
local function HideTip() if GameTooltip then GameTooltip:Hide() end end
local function Hover(r)
    local spec=r.spec
    local e=spec and spec.entry
    if not (e and GameTooltip) then return end
    GameTooltip:SetOwner(r,'ANCHOR_RIGHT')
    local info=e.info
    if S.Read(C_Item and C_Item.IsItemDataCachedByID,e.id)==true and S.Text(info.link) then S.Call('planner tooltip',GameTooltip.SetHyperlink,GameTooltip,info.link)
    else S.Call('planner tooltip id',GameTooltip.SetItemByID,GameTooltip,e.id) end
    local mr,mg,mb=ns.Colour('muted')
    local list=U.Sources(e)
    for i=1,math.min(#list,3) do GameTooltip:AddLine(list[i].tip or list[i].line,mr,mg,mb,true) end
    for _,u in ipairs(info.randomSuffix and info.unknown or {}) do if u=='Random suffix: stats vary' then GameTooltip:AddLine(u,mr,mg,mb,true) end end
    -- GN1DR-4: the picker names an upgrade's setup change, and why an item with no lower score is not better.
    if spec.picker and not e.worn then
        if e.gain then GameTooltip:AddLine('Setup change +' .. U.Points(e.gain),mr,mg,mb,true)
        elseif spec.delta and spec.delta:find('=',1,true) then
            local res=P.Results()
            local _,_,why=E.Verdict(info,res and res.set,nil,true)
            if S.Text(why) then GameTooltip:AddLine(why,mr,mg,mb,true) end
        end
    end
    if spec.reason then GameTooltip:AddLine(spec.reason,mr,mg,mb,true) end
    GameTooltip:Show()
end
-- Opening the picker (D5.1): from an overview, Upgrades or Plan row, "+N more" or a character-window glyph. A slot
-- change clears the search (with its focus), the page and the selection.
local function OpenPicker(key,slot,back)
    if not (view.mode=='slot' and view.key==key and view.slot==slot) then
        if ClearSearch then ClearSearch() end
        picker.sel,picker.page,view.expanded=nil,1,nil
    end
    view.mode,view.key,view.slot,view.back='slot',key,slot,back or ViewMode()
    view.drawer,view.autofill,view.drawerBack=false,false,nil
    Repaint()
end
U.OpenPicker=OpenPicker
local function Click(r)
    local spec=r.spec
    if not spec then return end
    if spec.kind=='inst' then
        if spec.ci and not spec.next then view.mode,view.instance='instance',spec.ci;Repaint() end
        return
    end
    -- Upgrades view: "+N more" and a row open that slot's picker; "<" returns to Upgrades (C5.4).
    if spec.kind=='more' or spec.kind=='head' then
        if spec.key and view.mode=='upgrades' then OpenPicker(spec.key,spec.slot,'upgrades') end
        return
    end
    local e=spec.entry
    local modified=S.Read(rawget(_G,'IsModifiedClick'))==true
    if modified then
        if not e then return end
        if S.Read(C_Item and C_Item.IsItemDataCachedByID,e.id)==true then
            -- The real hyperlink (bag items carry theirs; a base "item:<id>" takes the client's).
            local link=e.info.link
            if S.Text(link) and not link:find('|H',1,true) then local _,full=S.Read(C_Item.GetItemInfo,link);if S.Text(full) then link=full end end
            S.Call('planner link click',rawget(_G,'HandleModifiedItemClick'),link)
        else P.Request(e.id) end
        return
    end
    -- The picker: a click selects a row (a suffix sub-row too), a second click clears it (D5.1, GN1DR-6).
    if view.mode=='slot' then if e then picker.sel=picker.sel~=e and e or nil;Repaint() end;return end
    if view.mode=='plan' and spec.planKey then OpenPicker(spec.key,spec.planSlot,'plan');return end
    if (view.mode=='overview' or view.mode=='upgrades') and spec.key then OpenPicker(spec.key,spec.slot,view.mode) end
end
-- The chevron's own button (GN1DR-6): expands a random-suffix item's variants.
local function ChevronClick(hit)
    local r=hit and hit:GetParent()
    local e=r and r.spec and r.spec.entry
    if not e then return end
    view.expanded=view.expanded or {};view.expanded[e]=not view.expanded[e] or nil;Repaint()
end
local function UnknownClick(hit)
    local r=hit and hit:GetParent()
    local e=r and r.spec and r.spec.entry
    local eui=EUI()
    if not (e and eui and eui.ShowCopyPopup) then return end
    S.Call('planner copy popup',eui.ShowCopyPopup,eui,'Item Source Unknown','Copy this Wowhead Forever address. Gear makes no web calls.',
        'https://www.wowhead.com/forever/item=' .. tostring(e.id))
end

-- Paint --------------------------------------------------------------------------------------------------
local function Back(text,onBack)
    local b=panel.back
    if not b then
        b=CreateFrame('Button',nil,panel.body);b:SetHeight(24)
        b.arrow=Font(b,12,nil,1,1,1);b.arrow:SetPoint('LEFT',b,'LEFT',2,0);b.arrow:SetText('<');b.arrow:SetAlpha(0.6)
        b.text=Font(b,12,nil,1,1,1);b.text:SetPoint('LEFT',b.arrow,'RIGHT',8,0)
        b.upgrade=SmallButton(b,'Upgrade',56,18);b.level=SmallButton(b,'Level',56,18)
        b.level:SetPoint('RIGHT',b,'RIGHT',0,0);b.upgrade:SetPoint('RIGHT',b.level,'LEFT',-4,0)
        b.upgrade:SetScript('OnClick',function() U.EditFilters().sort='upgrade';Repaint() end)
        b.level:SetScript('OnClick',function() U.EditFilters().sort='level';Repaint() end)
        b:SetScript('OnEnter',function() b.arrow:SetAlpha(1) end);b:SetScript('OnLeave',function() b.arrow:SetAlpha(0.6) end)
        panel.back=b
    end
    b:SetScript('OnClick',onBack)
    b.text:SetText(text or '')
    b:ClearAllPoints();b:SetPoint('TOPLEFT',panel.body,'TOPLEFT',0,0);b:SetPoint('TOPRIGHT',panel.body,'TOPRIGHT',0,0)
    b:Show()
    return b
end
local function Enable(b,on) b:SetAlpha(on and 1 or 0.3);b:EnableMouse(on and true or false) end
-- The picker's own frames (D5.1): the search box (T22), the pager and the action footer; made on the first picker
-- paint, never on a repaint.
local function PickerFrames()
    local pf=panel.pick
    if pf then return pf end
    pf={}
    local body=panel.body
    local mr,mg,mb=ns.Colour('muted')
    local eb=CreateFrame('EditBox',nil,body)
    eb:SetHeight(18);eb:SetAutoFocus(false);eb:SetMaxLetters(40)
    local font=rawget(_G,'GameFontHighlightSmall')
    if font and eb.SetFontObject then eb:SetFontObject(font) end
    if eb.SetTextInsets then eb:SetTextInsets(4,18,0,0) end
    Tex(eb,'BACKGROUND',0,0,0,0.5):SetAllPoints();Border(eb,1,1,1,0.2)
    eb.placeholder=Font(eb,11,nil,mr,mg,mb);eb.placeholder:SetPoint('LEFT',eb,'LEFT',4,0);eb.placeholder:SetText('Search')
    eb.clear=CreateFrame('Button',nil,eb);eb.clear:SetSize(16,16);eb.clear:SetPoint('RIGHT',eb,'RIGHT',-1,0)
    eb.clearText=Font(eb.clear,11,nil,1,1,1);eb.clearText:SetPoint('CENTER');eb.clearText:SetText('x');eb.clearText:SetAlpha(0.6)
    eb.clear:SetScript('OnClick',function() ClearSearch();Repaint() end)
    eb:SetScript('OnTextChanged',function(self)
        if picker.silent then return end
        local t=self:GetText()
        t=S.Text(t) and t:lower() or ''
        if t~=picker.query then picker.query=t;picker.page=1;Repaint() end
    end)
    eb:SetScript('OnEscapePressed',function(self) self:ClearFocus() end)
    eb:SetScript('OnEnterPressed',function(self) self:ClearFocus() end)
    panel.search,pf.search=eb,eb
    local pg=CreateFrame('Frame',nil,body);pg:SetHeight(18)
    pg.text=Font(pg,10,nil,mr,mg,mb);pg.text:SetPoint('CENTER',pg,'CENTER',0,0)
    pg.prev=CreateFrame('Button',nil,pg);pg.prev:SetSize(16,16);pg.prev:SetPoint('RIGHT',pg.text,'LEFT',-6,0)
    pg.next=CreateFrame('Button',nil,pg);pg.next:SetSize(16,16);pg.next:SetPoint('LEFT',pg.text,'RIGHT',6,0)
    pg.prevText=Font(pg.prev,12,nil,1,1,1);pg.prevText:SetPoint('CENTER');pg.prevText:SetText('<')
    pg.nextText=Font(pg.next,12,nil,1,1,1);pg.nextText:SetPoint('CENTER');pg.nextText:SetText('>')
    pg.prev:SetScript('OnClick',function() picker.page=picker.page-1;Repaint() end)
    pg.next:SetScript('OnClick',function() picker.page=picker.page+1;Repaint() end)
    pf.pager=pg
    -- The footer acts on the selected row (GN1DR-18: "Add to Plan", 70 + 112 + 72 + 8 = 262 of 264 at width 280).
    local ft=CreateFrame('Frame',nil,body);ft:SetHeight(22)
    ft.add=SmallButton(ft,'Add to Plan',70,20);ft.add:SetPoint('LEFT',ft,'LEFT',0,0)
    ft.mark=SmallButton(ft,'Mark Acquired',112,20);ft.mark:SetPoint('LEFT',ft.add,'RIGHT',4,0)
    ft.clear=SmallButton(ft,'Clear Plan',72,20);ft.clear:SetPoint('LEFT',ft.mark,'RIGHT',4,0)
    ft.add:SetScript('OnClick',function() if picker.sel then P.SetPlan(PlanKey(view.key,view.slot),picker.sel) end end)
    ft.mark:SetScript('OnClick',function() local e=picker.sel;if e then P.SetAcquired(e.id,not P.IsAcquired(e.id)) end end)
    ft.clear:SetScript('OnClick',function() P.SetPlan(PlanKey(view.key,view.slot),nil) end)
    pf.footer=ft
    panel.pick=pf
    return pf
end
-- Session only (D5.1, GN1DR-11): cleared, with its focus, on a slot change, a view change, the panel's hide and
-- combat starting; Escape and Enter clear the focus.
ClearSearch=function()
    picker.query,picker.page='',1
    local eb=panel and panel.search
    if not eb then return end
    picker.silent=true;eb:SetText('');picker.silent=false
    eb:ClearFocus()
end
local function PaintRows(specs,inner,y,confirm,key)
    local rh=U.RowHeight()
    local n=0
    for _,spec in ipairs(specs) do
        local r=Row(n+1)
        if not r then break end
        n=n+1
        local h=spec.kind=='item' and rh or 18
        r.spec=spec
        r:ClearAllPoints();r:SetPoint('TOPLEFT',panel.body,'TOPLEFT',0,y)
        U.PaintRow(r,spec,inner,n)
        r:SetScript('OnEnter',Hover);r:SetScript('OnLeave',HideTip);r:SetScript('OnClick',Click)
        r.unknownHit:SetScript('OnClick',UnknownClick);r.chevHit:SetScript('OnClick',ChevronClick)
        r:Show()
        y=y-h
        local e=spec.entry
        if e and not e.live and #confirm<34 then confirm[#confirm+1]={key=key or spec.key,entry=e} end
    end
    return y
end
local EMPTY={}
-- The slot picker (D5.1): the slot header, the search, the pinned worn row(s), one page of the cached list (suffix
-- variants under an expanded item), "No match in this list" when a search hides everything, the pager and the footer.
-- A paint builds at most 15 row specs; a page turn rebuilds no list (GN1DR-9).
local function PaintPicker(res,inner,rowsH)
    local key,slot=view.key,view.slot
    local row=res and res.rows and res.rows[key]
    local pf=PickerFrames()
    local eb=pf.search
    eb:ClearAllPoints();eb:SetPoint('TOPLEFT',panel.body,'TOPLEFT',0,-24);eb:SetPoint('TOPRIGHT',panel.body,'TOPRIGHT',0,-24);eb:Show()
    local typed=picker.query~=''
    eb.placeholder:SetShown(not typed);eb.clear:SetShown(typed)
    local specs={}
    local pinned=res and PinnedSpecs(res,key,slot,specs) or 0
    local list=(row and res) and U.PickerList(res,key) or EMPTY
    local pages=Pages(list,U.PerPage(rowsH,pinned))
    picker.page=math.max(1,math.min(picker.page,pages))
    picker.pages=pages
    if #list==0 then
        specs[#specs+1]={kind='label',text=typed and 'No match in this list' or 'No candidates yet'}
    else
        local from=picker.starts[picker.page] or 1
        local to=(picker.starts[picker.page+1] or (#list+1))-1
        for i=from,to do
            local e=list[i]
            local s=PickerSpec(key,e,row,res,'item')
            local open=view.expanded and view.expanded[e]
            if e.variants then s.chevron=open and 'v' or '>' end
            specs[#specs+1]=s
            if e.variants and open then
                for j=1,math.min(#e.variants,6) do
                    local v=e.variants[j]
                    local vs=PickerSpec(key,v,row,res,'suffix');vs.name=v.info.suffix or v.info.name;vs.stats=nil
                    specs[#specs+1]=vs
                end
            end
        end
    end
    picker.shown=#specs
    local confirm={}
    PaintRows(specs,inner,-46,confirm,key)
    local pg=pf.pager
    pg:ClearAllPoints();pg:SetPoint('BOTTOMLEFT',panel.body,'BOTTOMLEFT',0,22);pg:SetPoint('BOTTOMRIGHT',panel.body,'BOTTOMRIGHT',0,22);pg:Show()
    pg.text:SetText(picker.page .. ' / ' .. pages)
    pg.prev:SetAlpha(picker.page<=1 and 0.2 or 1);pg.next:SetAlpha(picker.page>=pages and 0.2 or 1)
    local ft=pf.footer
    ft:ClearAllPoints();ft:SetPoint('BOTTOMLEFT',panel.body,'BOTTOMLEFT',0,0);ft:SetPoint('BOTTOMRIGHT',panel.body,'BOTTOMRIGHT',0,0);ft:Show()
    local sel=picker.sel
    Enable(ft.add,sel~=nil)
    ft.mark.label:SetText(sel and P.IsAcquired(sel.id) and 'Mark Not Acquired' or 'Mark Acquired')
    Enable(ft.mark,sel~=nil)
    Enable(ft.clear,P.Plan().slots[PlanKey(key,slot)]~=nil)
    if #confirm>0 then P.Confirm(confirm) end
end
-- The Plan view's footer (D5.3): Auto-fill and Clear Plan (confirmed, T25).
local function PlanFooter()
    local pf=panel.planFoot
    if pf then return pf end
    pf=CreateFrame('Frame',nil,panel.body);pf:SetHeight(22)
    pf.fill=SmallButton(pf,'Auto-fill',100,20,true);pf.fill:SetPoint('LEFT',pf,'LEFT',0,0)
    pf.clear=SmallButton(pf,'Clear Plan',100,20);pf.clear:SetPoint('LEFT',pf.fill,'RIGHT',4,0)
    pf.fill:SetScript('OnClick',function() view.autofill=true;Repaint() end)
    pf.clear:SetScript('OnClick',function()
        local eui=EUI()
        if eui and eui.ShowConfirmPopup then
            S.Call('planner clear plan',eui.ShowConfirmPopup,eui,{title='Clear Plan',message='Remove every item from your plan?',
                confirmText='Clear',cancelText='Cancel',onConfirm=function() P.ClearPlan() end})
        else P.ClearPlan() end
    end)
    panel.planFoot=pf
    return pf
end
-- The Auto-fill drawer (D5.3), over the rows like Filters: three choosers (a click steps forward, a right-click
-- back), Replace My Picks, Filters (Done returns here, GN1DR-21), Fill Plan and Cancel.
local FILL_ROWS={{'main','Main Hand'},{'off','Off Hand'},{'ranged','Ranged'}}
function U.StepChoice(which,dir)
    local opts=U.FillOptions(which)
    local p=P.Plan()
    local cur=p.fill[which] or 'any'
    local at=1
    for i,v in ipairs(opts) do if v==cur then at=i end end
    p.fill[which]=opts[((at-1+(dir or 1))%#opts)+1]
    Repaint()
end
local function FillFrames()
    local f=panel.fill
    if f then return f end
    f=CreateFrame('Frame',nil,panel);f:SetAllPoints(panel.body);f:Hide()
    f.title=Font(f,12,nil,1,1,1);f.title:SetTextColor(1,1,1,0.41);f.title:SetPoint('TOPLEFT',f,'TOPLEFT',0,-2);f.title:SetText('AUTO-FILL')
    f.rows={}
    for i,def in ipairs(FILL_ROWS) do
        local which=def[1]
        local y=-22-(i-1)*22
        local label=Font(f,11,nil,1,1,1);label:SetPoint('TOPLEFT',f,'TOPLEFT',0,y-3);label:SetText(def[2])
        local b=SmallButton(f,'Any',130,18);b:SetPoint('TOPRIGHT',f,'TOPRIGHT',0,y)
        if b.RegisterForClicks then b:RegisterForClicks('LeftButtonUp','RightButtonUp') end
        b:SetScript('OnClick',function(_,button) U.StepChoice(which,button=='RightButton' and -1 or 1) end)
        f.rows[i]={label=label,button=b,which=which}
    end
    local y=-22-3*22
    local it=CreateFrame('Button',nil,f);it:SetSize(220,18);it:SetPoint('TOPLEFT',f,'TOPLEFT',0,y)
    it.box=CreateFrame('Frame',nil,it);it.box:SetSize(12,12);it.box:SetPoint('LEFT',it,'LEFT',0,0)
    Tex(it.box,'BACKGROUND',0,0,0,0.5):SetAllPoints();Border(it.box,1,1,1,0.3)
    local ar,ag,ab=Accent()
    it.check=Tex(it.box,'ARTWORK',ar,ag,ab,1);it.check:SetSize(8,8);it.check:SetPoint('CENTER')
    it.label=Font(it,11,nil,1,1,1);it.label:SetPoint('LEFT',it.box,'RIGHT',4,0);it.label:SetText('Replace My Picks')
    it:SetScript('OnClick',function() local p=P.Plan();p.fill.replace=not p.fill.replace;Repaint() end)
    f.replace=it
    f.filters=SmallButton(f,'Filters',70,18);f.filters:SetPoint('TOPLEFT',f,'TOPLEFT',0,y-24)
    f.filters:SetScript('OnClick',function() view.autofill,view.drawer,view.drawerBack=false,true,'autofill';Repaint() end)
    f.go=SmallButton(f,'Fill Plan',86,22,true);f.go:SetPoint('BOTTOMLEFT',f,'BOTTOM',4,0)
    f.cancel=SmallButton(f,'Cancel',86,22);f.cancel:SetPoint('BOTTOMRIGHT',f,'BOTTOM',-4,0)
    f.go:SetScript('OnClick',function() if P.Fill() then view.autofill=false end;Repaint() end)
    f.cancel:SetScript('OnClick',function() view.autofill=false;Repaint() end)
    panel.fill=f
    return f
end
local function PaintFill()
    local f=FillFrames()
    f:Show()
    local p=P.Plan()
    local can=P.CanFill()
    for _,r in ipairs(f.rows) do
        local cur=p.fill[r.which]
        -- A saved value no longer offered (a subclass you lost) becomes Any, checked against finished rankings.
        if cur~=nil and can then
            local ok=false
            for _,v in ipairs(U.FillOptions(r.which)) do if v==cur then ok=true end end
            if not ok then p.fill[r.which]=nil;cur=nil;S.Note('planner fill:' .. r.which,'An Auto-fill choice is no longer offered; it is Any again') end
        end
        r.button.label:SetText(ChoiceLabel(cur))
    end
    f.replace.check:SetShown(p.fill.replace==true)
    Enable(f.go,can)
end
-- Character Slot Buttons (D5.4, GN1DR-10, GN1DR-16; T21, Tier A): one 12 x 12 glyph of ours per slot button, a child
-- of the panel (shown only while it shows), anchored with SetPoint on our frame to Blizzard's slot button and set one
-- frame level above it (read with GetFrameLevel); nothing is set or hooked on a Blizzard frame. Made once, on the first
-- paint out of combat with the toggle on; a missing slot button gets none. Shirt and Tabard get none; Ammo only for
-- Hunters. The glyph takes the top-left corner when Gear's slot marks sit bottom-left.
-- Amendment E E1 (Slot Button Look): the glyph shows the slot's answer from the last ranking (P.SlotAnswer): an upgrade now in
-- upgrade, one for a later level in skill, "=" in plannerQuiet when you wear the best, today's white look with no answer; the
-- accent still wins on the slot whose picker is open. The Upgrade Icon look draws the next upgrade's icon in a 16 x 16 glyph.
local GLYPH_SLOTS={{1,'Head'},{2,'Neck'},{3,'Shoulder'},{15,'Back'},{5,'Chest'},{9,'Wrist'},{10,'Hands'},{6,'Waist'},{7,'Legs'},{8,'Feet'},
    {11,'Finger0'},{12,'Finger1'},{13,'Trinket0'},{14,'Trinket1'},{16,'MainHand'},{17,'SecondaryHand'},{18,'Ranged'},{'ammo','Ammo'}}
local glyphs
local STATE_TOKEN={upgrade='upgrade',later='skill',best='plannerQuiet'}
-- The next upgrade's icon (C_Item.GetItemIconByID, ItemDocumentation.lua:611), nil when the game has none to give.
local function GlyphIcon(info)
    local tex=S.Read(C_Item and C_Item.GetItemIconByID,info.id)
    return (S.Number(tex) or S.Text(tex)) and tex or nil
end
function U.SlotLook() return ns.Char().plannerSlotLook=='icon' and 'icon' or 'arrow' end
local function GlyphLook(g,hover)
    local open=view.mode=='slot' and (g.slot==view.slot or view.slot==nil and g.slot==view.key)
    local token=g.state and STATE_TOKEN[g.state]
    local r,gg,b,a=1,1,1,0.3
    if token then r,gg,b=ns.Colour(token);a=0.9 end
    g.text:SetTextColor(r,gg,b)
    if open then r,gg,b,a=Accent() end
    if open or hover then a=1 end
    for i=1,4 do g.edges[i]:SetColorTexture(r,gg,b,a) end
end
-- The hover (E1): the next upgrade's name in its quality color, "+N%" in upgrade or "at level L" in skill, and its first
-- visible source line. An answer of already best adds nothing.
function U.GlyphTip(a)
    local e=a and a.entry
    if not (e and S.Table(e.info)) then return end
    GameTooltip:AddLine(e.info.name or ('Item ' .. tostring(e.id)),Quality(e.info.quality))
    if a.state=='later' then GameTooltip:AddLine('at level ' .. tostring(e.info.planLevel or e.info.reqLevel or '?'),ns.Colour('skill'))
    else
        local res=P.Results()
        local p=res and PercentSpec(res.rows[a.key],a.pick)
        if p and p.pct~='-' then GameTooltip:AddLine(p.pct,ns.Colour('upgrade')) end
    end
    local src=U.Sources(e)[1]
    if src and S.Text(src.line) then GameTooltip:AddLine(src.line,ns.Colour('muted')) end
end
local function MakeGlyph(slot,button)
    local g=CreateFrame('Button',nil,panel)
    g:SetSize(12,12)
    Tex(g,'BACKGROUND',0,0,0,1):SetAllPoints()
    g.edges={}
    for i,p in ipairs({{'TOPLEFT','TOPRIGHT'},{'BOTTOMLEFT','BOTTOMRIGHT'},{'TOPLEFT','BOTTOMLEFT'},{'TOPRIGHT','BOTTOMRIGHT'}}) do
        local t=Tex(g,'BORDER',1,1,1,0.3);t:SetPoint(p[1]);t:SetPoint(p[2]);if i<=2 then t:SetHeight(1) else t:SetWidth(1) end;g.edges[i]=t
    end
    g.text=Font(g,9,nil,1,1,1);g.text:SetPoint('CENTER',g,'CENTER',1,0);g.text:SetText('>')
    g.icon=Tex(g,'ARTWORK');g.icon:SetPoint('TOPLEFT',g,'TOPLEFT',1,-1);g.icon:SetPoint('BOTTOMRIGHT',g,'BOTTOMRIGHT',-1,1)
    g.icon:SetTexCoord(0.08,0.92,0.08,0.92);g.icon:Hide()
    g.slot,g.button=slot,button
    g:SetScript('OnEnter',function(self)
        GlyphLook(self,true)
        if GameTooltip then
            GameTooltip:SetOwner(self,'ANCHOR_RIGHT');GameTooltip:SetText('Best in Slot: ' .. (SLOT_NAMES[slot] or ''))
            U.GlyphTip(self.answer)
            GameTooltip:Show()
        end
    end)
    g:SetScript('OnLeave',function(self) GlyphLook(self,false);HideTip() end)
    g:SetScript('OnClick',function()
        local key=P.RowKey(slot)
        OpenPicker(key,(key=='finger' or key=='trinket') and slot or nil,view.mode=='slot' and view.back or ViewMode())
    end)
    return g
end
local function PaintGlyphs()
    local on=ns.Char().plannerSlotButtons==true
    if not on then if glyphs then for _,g in ipairs(glyphs) do g:Hide() end end;return end
    if not glyphs then
        if InCombat() then return end
        glyphs={}
        local hunter=IsHunter()
        for _,gs in ipairs(GLYPH_SLOTS) do
            local button=rawget(_G,'Character' .. gs[2] .. 'Slot')
            if S.Table(button) and (gs[1]~='ammo' or hunter) then glyphs[#glyphs+1]=MakeGlyph(gs[1],button) end
        end
    end
    local corner=ns.Char().markerPosition=='BOTTOMLEFT' and 'TOPLEFT' or 'BOTTOMLEFT'
    local icon=U.SlotLook()=='icon'
    for _,g in ipairs(glyphs) do
        local b=g.button
        g:ClearAllPoints();g:SetPoint(corner,b,corner,1,corner=='TOPLEFT' and -1 or 1)
        local lvl=S.Read(b.GetFrameLevel,b)
        if S.Number(lvl) then g:SetFrameLevel(lvl+1) end
        g:SetShown(S.Read(b.IsShown,b)==true)
        -- E1: the answer, then the look: Arrow (12 x 12, ">" or "=") or Upgrade Icon (16 x 16 with the item's icon in the edge).
        local a=P.SlotAnswer(g.slot)
        g.answer,g.state=a,a and a.state or nil
        local tex
        if icon and a and a.entry then
            if g.iconFor~=a.entry then g.iconFor=a.entry;g.iconTex=GlyphIcon(a.entry.info) end
            tex=g.iconTex
        end
        if tex then
            g:SetSize(16,16);g.icon:SetTexture(tex);g.icon:Show();g.text:Hide()
        else
            g:SetSize(12,12);g.icon:Hide();g.text:SetText(g.state=='best' and '=' or '>');g.text:Show()
        end
        GlyphLook(g,false)
    end
end
function U.Glyphs() return glyphs end
-- The mouse wheel (D5.1, GN1D-4): pages in the picker, scrolls the Filters drawer.
Wheel=function(delta)
    if not (panel and panel:IsShown() and S.Number(delta)) then return end
    if view.drawer then
        local d=panel.drawer
        view.drawerScroll=math.max(0,math.min(d.maxScroll or 0,(view.drawerScroll or 0)-delta*18));Repaint()
    elseif view.mode=='slot' then picker.page=picker.page-delta;Repaint() end
end
local function BaseRows(res)
    return IsHunter() and 19 or 17
end
function U.PanelHeight(res)
    return 24+22+BaseRows(res)*U.RowHeight()+16
end
local function HideExtras()
    local pf=panel.pick
    if pf then pf.search:Hide();pf.pager:Hide();pf.footer:Hide() end
    if panel.planFoot then panel.planFoot:Hide() end
    if panel.fill then panel.fill:Hide() end
end
Repaint=function()
    if not (panel and panel:IsShown()) then return end
    local width=Num('plannerWidth',280,400)
    local res=P.Results()
    local inner=width-16
    local rowsH=BaseRows(res)*U.RowHeight()
    panel:SetSize(width,24+22+rowsH+16)
    panel.body:SetHeight(rowsH)
    local br,bg,bb=U.PanelColour('bg')
    panel.bg:SetColorTexture(br,bg,bb,Num('plannerBgAlpha',0,1))
    local size=math.floor(Num('plannerBorderSize',0,4))
    if panel.border and panel.border.SetColor then local r,g,b,a=U.PanelColour('border');panel.border:SetColor(r,g,b,size>0 and a or 0) end
    -- The four view chips, (inner - 12) / 4 wide (GN1D-6): 63 at Panel Width 280.
    local chip=math.floor((inner-12)/4)
    for _,k in ipairs({'slots','dungeons','upgrades','plan'}) do panel.strip[k]:SetWidth(chip) end
    HeaderLook()
    -- progress (state D): pending provider reads
    local pend=res and res.pending or 0
    if P.HasWork() or pend>0 then
        local total=math.max(1,pend+10)
        panel.progressFill:SetWidth(math.max(1,inner*(P.HasWork() and 0.3 or (1-pend/total))));panel.progress:Show();panel.progressFill:Show()
    else panel.progress:Hide();panel.progressFill:Hide() end
    for _,r in ipairs(rows) do r:Hide() end
    if panel.back then panel.back:Hide() end
    HideExtras()
    -- The chip's view wins; a slot view stays open under the view it came from, an instance under Dungeons.
    local vm=ViewMode()
    if view.mode=='slot' then if (view.back or 'overview')~=vm then view.mode=vm end
    elseif view.mode=='instance' then if vm~='dungeons' then view.mode=vm end
    else view.mode=vm end
    PaintGlyphs()
    if view.drawer then panel.drawer:Show();PaintDrawer(inner,rowsH);return end
    panel.drawer:Hide()
    if view.mode~='plan' then view.autofill=false end
    if view.autofill then PaintFill();return end
    if view.mode=='slot' then
        Back(SLOT_NAMES[view.slot or view.key] or '',function() if ClearSearch then ClearSearch() end;view.mode=view.back or 'overview';Repaint() end)
        panel.back.upgrade.Look(Filters().sort~='level');panel.back.level.Look(Filters().sort=='level')
        panel.back.upgrade:Show();panel.back.level:Show()
        PaintPicker(res,inner,rowsH)
        return
    end
    local specs,top={},0
    local budget=rowsH
    if view.mode=='instance' then
        local list,d=InstanceSpecs(res,view.instance)
        if not d then view.mode='dungeons';return Repaint() end
        Back((d.name or 'Dungeon') .. (d.min and ('  ' .. (d.derived and '~' or '') .. d.min .. '-' .. d.max) or ''),function() view.mode='dungeons';Repaint() end)
        panel.back.upgrade:Hide();panel.back.level:Hide()
        specs=list;top=24
    elseif view.mode=='dungeons' then specs=DungeonSpecs(res)
    elseif view.mode=='plan' then
        specs=PlanSpecs(res);budget=rowsH-22
        local pf=PlanFooter()
        pf:ClearAllPoints();pf:SetPoint('BOTTOMLEFT',panel.body,'BOTTOMLEFT',0,0);pf:SetPoint('BOTTOMRIGHT',panel.body,'BOTTOMRIGHT',0,0);pf:Show()
        Enable(pf.clear,next(P.Plan().slots)~=nil)
    elseif view.mode=='upgrades' then
        -- Slot groups fill whole: a header with its rows and "+N more"; "+N more slots" goes last (C5.4 limits).
        local groups=UpgradeGroups(res)
        for gi,g in ipairs(groups) do
            local gh=0
            for _,s in ipairs(g) do gh=gh+(s.kind=='item' and U.RowHeight() or 18) end
            g[1].groupH,g[1].groupsLeft=gh,#groups-gi+1
            for _,s in ipairs(g) do specs[#specs+1]=s end
        end
    else specs=OverviewSpecs(res) end
    if (not res or res.state=='nodata') and (view.mode=='overview' or view.mode=='upgrades') then
        -- State E (B9): worn items only, under one muted label.
        table.insert(specs,1,{kind='label',text='No candidates yet'})
    elseif view.mode=='dungeons' and #specs==0 then specs[1]={kind='label',text='No dungeons for your level'}
    elseif view.mode=='upgrades' and #specs==0 and not P.HasWork() and (res.pending or 0)==0 then
        specs[1]={kind='label',text='Nothing beats what you wear',token='plannerQuiet'}
    end
    -- Rows fill top-down within the panel's row budget; "+N more" goes last (GN1BR-8; scope 5.3.9).
    local y,used,shownN=-top,top,0
    local confirm={}
    for i,spec in ipairs(specs) do
        local h=(spec.kind=='item') and U.RowHeight() or 18
        local last=i==#specs
        local slotsLeft=spec.groupH and used+spec.groupH>budget-(spec.groupsLeft==1 and 0 or 18) and spec.groupsLeft or nil
        if slotsLeft or used+h>budget-(last and 0 or 18) then
            local r=Row(shownN+1)
            if r then
                r.spec=nil
                local more={kind='more',text=slotsLeft and ('+%d more slots'):format(slotsLeft) or ('+%d more'):format(#specs-i+1)}
                r:ClearAllPoints();r:SetPoint('TOPLEFT',panel.body,'TOPLEFT',0,y);U.PaintRow(r,more,inner,shownN+1);r:Show()
            end
            break
        end
        local r=Row(shownN+1)
        if not r then break end
        shownN=shownN+1
        r.spec=spec
        r:ClearAllPoints();r:SetPoint('TOPLEFT',panel.body,'TOPLEFT',0,y)
        U.PaintRow(r,spec,inner,shownN)
        r:SetScript('OnEnter',Hover);r:SetScript('OnLeave',HideTip)
        r:SetScript('OnClick',Click)
        r.unknownHit:SetScript('OnClick',UnknownClick);r.chevHit:SetScript('OnClick',ChevronClick)
        r:Show()
        y,used=y-h,used+h
        if spec.entry and not spec.entry.live and #confirm<34 then confirm[#confirm+1]={key=spec.key,entry=spec.entry} end
    end
    if #confirm>0 then P.Confirm(confirm) end
end
U.Repaint=function() if Repaint then Repaint() end end

-- The driver (scope 5.2 step 5, 7): a pass and the request scheduler run on timers only while work is pending,
-- 2 ms a frame for a pass; nothing runs while the panel is hidden or in combat (the pass yields).
local driving=false
local function Tick()
    driving=false
    if not (panel and panel:IsShown()) then return end
    -- In combat nothing is scheduled: the pass and the requests resume on the planner's combat-end signal.
    if InCombat() then return end
    P.Pump()
    if P.HasWork() then P.Step(300) end
    if P.HasWork() then Drive(0)
    elseif P.Pending() or P.Rerank() then Drive(0.1) end
end
Drive=function(delay)
    if driving or not (panel and panel:IsShown()) then return end
    driving=true
    if not S.Call('planner driver',C_Timer and C_Timer.After,delay or 0,Tick) then driving=false end
end
OnChange=function(what)
    if what=='work' then Drive(0)
    elseif type(what)=='number' then Drive(0.1)
    -- GN1DR-11: combat starting clears the search box's focus, so movement and bound keys act.
    elseif what=='combat' then if panel and panel.search then panel.search:ClearFocus() end
    -- GN1DR-8: a bag change re-filters Hide Items I Own, so the picker's cached list is rebuilt.
    elseif what=='owned' then filterGen=filterGen+1;Repaint()
    else Repaint() end
end

-- Open, close, sync (scope 5.3.6) -------------------------------------------------------------------------
function U.Open()
    if not panel then return false end
    freshOpen=false
    view.mode=ViewMode()
    view.drawer,view.autofill,view.drawerBack=false,false,nil
    panel:Show();tab:Hide()
    return true
end
function U.Close()
    if not panel then return false end
    -- GN1Z-1: the flag is cleared before the tab's Show(), whose OnShow could open the panel again.
    freshOpen=false
    panel:Hide();tab:Show()
    return true
end
function U.IsOpen() return panel~=nil and panel:IsShown() end
-- /fhkgear planner: only while the character window shows its Character mode (GN1R-17).
function U.Toggle()
    local pd=rawget(_G,'PaperDollFrame')
    if not (panel and S.Table(pd) and S.Read(pd.IsVisible,pd)==true) then return false end
    if panel:IsShown() then U.Close() else U.Open() end
    return true
end
function U.Sync()
    local on=ns.Char().plannerEnabled==true
    if on and not panel then
        -- Frames are created on the first enable out of combat (Gear's convention); a combat enable waits.
        if InCombat() then
            -- The core's combat queue (F4.RF-CORESVC): U.Sync runs again once combat ends.
            ns.AfterCombat('plannerUI.sync',U.Sync)
            return
        end
        if not Build() then return end
        Place()
    end
    if not panel then return end
    if on then
        helper:Show()
        if not panel:IsShown() then tab:Show() end
        if panel:IsShown() then Repaint() end
    else
        panel:Hide();tab:Hide();helper:Hide()
        P.Close()
    end
end
function U.Built() return panel~=nil end
-- Tests only: the frames, read-only.
function U.Frames() return panel,tab,helper,rows end
function U.Fresh() return freshOpen end

-- The options header preview (scope 5.4.2, B5.4): the panel's header strip, the view strip and four sample rows
-- drawn by PaintRow, repainted in place (no frames on refresh). The preview reads no AtlasLoot table.
local preview
U.SAMPLE_DUNGEON='Wailing Caverns: Lord Cobrahn' -- fixed text (GN1BR-10: an instance whose range includes 24)
-- C5.5 (GN1C-10): row 2 shows a vendor while Questie Sources is on and Questie can be read, row 3 an Auction House
-- price while Auction House Prices is on; "?" otherwise. Fixed text: the preview reads no QuestieDB or Auction House
-- data (the vendor is an invented name).
U.SAMPLE_VENDOR='Vendor: Supply Officer, Elwynn Forest'
U.SAMPLE_AUCTION='Auction House: 4g 20s'
-- Phase 4 (P4-8): row 2's vendor also shows while Record Item Sources is on (a recorded vendor has no zone), and row 4's
-- dungeon while Spyglass Sources can read Spyglass. Fixed text: the preview reads no recorded source and no Spyglass table.
U.SAMPLE_RECORDED_VENDOR='Vendor: Supply Officer'
local function PreviewSpecs()
    local Src=ns.PlannerSources
    local al=C.State()=='ok' or Src.SpyglassState()=='ok'
    local qs,ah=C.QuestieState()=='ok',C.AuctionState()=='ok'
    local rec=not qs and ns.Char().plannerRecord==true
    return {
        {kind='item',icon='Interface\\Icons\\INV_Weapon_Bow_07',quality=2,name='Hunting Bow',stats='DPS 9.8  Agi 2',glyph='quest',source="Quest: A Hunter's Path",pct='+35%',bar=0.35,wornIcon='Interface\\Icons\\INV_Weapon_Bow_02'},
        {kind='item',icon='Interface\\Icons\\INV_Chest_Leather_09',quality=1,name='Scout Vest',stats='Armor 64  Sta 3',glyph=(qs or rec) and 'vendor' or 'unknown',source=qs and U.SAMPLE_VENDOR or rec and U.SAMPLE_RECORDED_VENDOR or nil,pct='=',pctToken='plannerQuiet',wornIcon='Interface\\Icons\\INV_Chest_Leather_09'},
        {kind='item',icon='Interface\\Icons\\INV_Helmet_01',quality=2,name='Ridge Helm of the Monkey',stats='Agi 6  Sta 6',glyph=ah and 'auction' or 'unknown',source=ah and U.SAMPLE_AUCTION or nil,pct='+20%',pctToken='skill',bar=0.2,badge='27',wornIcon='Interface\\Icons\\INV_Helmet_02'},
        {kind='item',icon='Interface\\Icons\\INV_Jewelry_Ring_03',quality=2,name='Band of Grit',stats='Str 3  Sta 2',glyph=al and 'dungeon' or 'unknown',source=al and U.SAMPLE_DUNGEON or nil,pct='+12%',bar=0.12,wornIcon=false},
    }
end
function U.PreviewHeight() return 10+24+22+4*U.RowHeight()+16+10 end
function U.BuildPreview(header,width)
    if not CreateFrame then return 1 end
    if not preview then
        local f=CreateFrame('Frame',nil,header)
        preview={frame=f,rows={}}
        f.bg=Tex(f,'BACKGROUND',1,1,1,1);f.bg:SetAllPoints()
        f.border=Border(f,1,1,1,0.15)
        local ar,ag,ab=Accent()
        f.title=Font(f,12,nil,ar,ag,ab);f.title:SetPoint('TOPLEFT',f,'TOPLEFT',8,-7);f.title:SetText('Best in Slot')
        f.chip=Font(f,12,nil,1,1,1);f.chip:SetPoint('LEFT',f.title,'RIGHT',30,0);f.chip:SetText('24')
        f.dot=Tex(f,'ARTWORK',1,1,1,1);f.dot:SetSize(6,6);f.dot:SetPoint('LEFT',f.chip,'RIGHT',30,0)
        f.filters=SmallButton(f,'Filters',58,18);f.filters:EnableMouse(false)
        f.close=Font(f,12,nil,1,1,1);f.close:SetText('X');f.close:SetAlpha(0.6)
        f.slots=SmallButton(f,'Slots',64,18);f.slots:EnableMouse(false);f.slots.Look(true)
        f.dungeons=SmallButton(f,'Dungeons',64,18);f.dungeons:EnableMouse(false)
        f.upgrades=SmallButton(f,'Upgrades',64,18);f.upgrades:EnableMouse(false)
        f.plan=SmallButton(f,'Plan',64,18);f.plan:EnableMouse(false)
        f.slots:SetPoint('TOPLEFT',f,'TOPLEFT',8,-28);f.dungeons:SetPoint('LEFT',f.slots,'RIGHT',4,0);f.upgrades:SetPoint('LEFT',f.dungeons,'RIGHT',4,0)
        f.plan:SetPoint('LEFT',f.upgrades,'RIGHT',4,0)
        for i=1,4 do local r=NewRow(f);r:EnableMouse(false);preview.rows[i]=r end
        f.shade=Tex(f,'OVERLAY',0,0,0,0.6);f.shade:SetAllPoints()
        f.disabled=Font(f,14,nil,1,1,1);f.disabled:SetPoint('CENTER');f.disabled:SetText('Disabled')
    end
    local f=preview.frame
    f:SetParent(header);f:ClearAllPoints();f:SetPoint('TOP',header,'TOP',0,-10);f:Show()
    U.PaintPreview()
    return U.PreviewHeight()
end
function U.PaintPreview()
    if not preview then return end
    local f=preview.frame
    local width=Num('plannerWidth',280,400)
    local inner=width-16
    f:SetSize(width,24+22+4*U.RowHeight()+16)
    -- The four view chips as the panel draws them (GN1D-6).
    local chip=math.floor((inner-12)/4)
    for _,k in ipairs({'slots','dungeons','upgrades','plan'}) do f[k]:SetWidth(chip) end
    local br,bg,bb=U.PanelColour('bg')
    f.bg:SetColorTexture(br,bg,bb,Num('plannerBgAlpha',0,1))
    local size=math.floor(Num('plannerBorderSize',0,4))
    if f.border and f.border.SetColor then local r,g,b,a=U.PanelColour('border');f.border:SetColor(r,g,b,size>0 and a or 0) end
    f.filters:ClearAllPoints();f.filters:SetPoint('TOPRIGHT',f,'TOPRIGHT',-30,-3)
    f.close:ClearAllPoints();f.close:SetPoint('TOPRIGHT',f,'TOPRIGHT',-10,-6)
    f.dot:SetColorTexture(ns.Colour(C.State()=='ok' and 'caution' or 'plannerQuiet'))
    local y=-50
    for i,spec in ipairs(PreviewSpecs()) do
        local r=preview.rows[i]
        r:ClearAllPoints();r:SetPoint('TOPLEFT',f,'TOPLEFT',8,y)
        y=y-U.PaintRow(r,spec,inner,i)
        r:Show()
    end
    local on=ns.Char().plannerEnabled==true
    f.shade:SetShown(not on);f.disabled:SetShown(not on)
end
function U.Preview() return preview end
