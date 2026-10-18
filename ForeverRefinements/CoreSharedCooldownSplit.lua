if EUI_CLIENT_BLOCKED then return end
-- Shared Cooldown Split (core: the mechanism for every class; G-NEW-17, scopes/G-NEW-17-shared-cooldown-split-icons.md
-- with its Lead verification 2026-10-11, ROADMAP F4.G17). Action Bars > Bars > SHARED COOLDOWNS, Off by default.
-- On a Cooldown Manager icon whose spell shares its cooldown category with another spell you know, one half (right
-- by default) shows that spell's icon, so one icon and one sweep stand for both. The groups come from each class's
-- own file through NS.RegisterSharedCooldownGroups (P8; the hunter's four pairs: HunterCues.lua). A class with no
-- group sees no section and no split (its Bars header icon, G-NEW-36, is a plain live one). Loads before every class file (TOC).
-- Surface (Tier A, Blizzard: TIER_C.md section 3): Blizzard's CooldownViewer item frames, which Ellesmere restyles
-- but never creates or reparents (EllesmereUICdmHooks.lua:5-18 in 9.3.9 and 9.4):
--   H1 hooksecurefunc(viewer, 'OnAcquireItemFrame'), once per Essential / Utility viewer, to meet new pool frames;
--   H2 hooksecurefunc(item, 'OnCooldownIDSet' / 'OnCooldownIDCleared'), once per item frame (instance hooks);
--   H3 hooksecurefunc(icon, <widget method>), once per Icon that becomes a host.
-- Every body returns at once while off or for a frame that is not a host. The Icon hooks ignore the arguments they
-- were called with and read the Icon's final state back (G17R-1): Ellesmere post-hooks the same setters and calls
-- them again from inside its hook, so only the read-back matches what the icon shows. Reads: the Blizzard mixin
-- getters GetBaseSpellID and GetIconTexture, the Icon's GetTexCoord, GetDesaturation, GetVertexColor, GetAlpha,
-- IsShown and masks. No cooldown, aura or charge is read; no Ellesmere function, `_` field or saved key is touched.
-- Our state lives in weak tables keyed by frame; nothing is written into Blizzard's tables but the hook wrappers.
-- Our art, per host: one frame of ours (child of the item frame at its frame level, so under the swipe, border, glows
-- and text) holding the partner half and the divider. Partner Opacity is that frame's alpha (G17R-8: never multiplied
-- into a value read back). A secret read is passed straight to a setter that accepts it, or the fallback is used.
-- Off: no event, frame, hook or driver job until the first enable; after it, the hooks return at once and only the
-- halves hide (nothing is destroyed). On: SPELLS_CHANGED only (learned partners, viewer availability, late viewers).
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
local S={}
NS.SharedCooldownSplit=S
local KEY='cdmSplit'
local TOKEN='splitDivider'
local NAME='Shared Cooldown Split'
local LINE='Divider Line'
local SECTION='SHARED COOLDOWNS'
local SIDES={right='Right Half',left='Left Half'}
local SIDE_ORDER={'right','left'}
local DEFAULTS={enabled=false,side='right',partnerAlpha=1,divider=true,dividerWidth=1}
local VIEWERS={'EssentialCooldownViewer','UtilityCooldownViewer'} -- never the buff viewers (they time auras)
local MAX_ITEMS,MAX_MASKS,MAX_GROUPS,MAX_MEMBERS,MAX_RANKS=40,8,32,4,12
local PREVIEW_SIZE,PREVIEW_ZOOM,PREVIEW_DONE=36,.08,.4
S.DEFAULTS,S.SIDES=DEFAULTS,SIDES

-- Settings: the profile key cdmSplit (Profiles.lua PROFILE_KEYS). Missing reads as the defaults; nothing is written
-- until a setter runs (the search pre-build reads too).
local function Validate(t)
    local v=rawget(t,'side');if v~=nil and not SIDES[v] then t.side=nil end
    v=rawget(t,'partnerAlpha')
    if v~=nil and (NS.IsSecret(v) or type(v)~='number' or v~=v or v<0 or v>1) then t.partnerAlpha=nil end
    v=rawget(t,'dividerWidth')
    if v~=nil and (NS.IsSecret(v) or type(v)~='number' or v~=v or v%1~=0 or v<1 or v>3) then t.dividerWidth=nil end
end
local function Settings(create)
    if not create then
        local db=_G.FHKEllesmereDB
        if type(db)~='table' or type(db[KEY])~='table' then return DEFAULTS end
    end
    return NS.Settings(KEY,DEFAULTS,Validate)
end
S.Settings=Settings
-- The divider color: the saved swatch (hunterColors, per profile), else the Bootstrap token (black, P6).
local shipped
do
    local c=NS.Colours and NS.Colours[TOKEN]
    shipped=type(c)=='table' and {c[1],c[2],c[3]} or {0,0,0}
end
local function Token()
    local saved=type(_G.FHKEllesmereDB)=='table' and _G.FHKEllesmereDB.hunterColors
    local own=type(saved)=='table' and saved[TOKEN]
    if type(own)=='table' and NS.SafeNumber(own[1]) and NS.SafeNumber(own[2]) and NS.SafeNumber(own[3]) then return own end
    return shipped
end
S.Token=Token

-- Groups. A group is a list of members; a member lists the rank ids of one spell. A class file registers its built-in
-- groups once at load; an id already taken is skipped. Which rank id a Cooldown Manager item reports is not documented:
-- since 1.60.1.70425 the client shows every rank of a spell as one entry (F1.P70425-PI11), so an item matches a member by
-- any listed rank id, else by the spell's name (byName), and a member never partners a spell of its own name.
local groups,byRank,byName={},{},{}
function NS.RegisterSharedCooldownGroups(list)
    if type(list)~='table' then return 0 end
    local added=0
    for gi=1,math.min(#list,MAX_GROUPS) do
        local spec=list[gi]
        if type(spec)=='table' and #groups<MAX_GROUPS then
            local g={}
            for mi=1,math.min(#spec,MAX_MEMBERS) do
                local ids=spec[mi]
                if type(ids)=='table' then
                    local m={ids={},known=false}
                    for ri=1,math.min(#ids,MAX_RANKS) do
                        local id=NS.SafeNumber(ids[ri])
                        if id and id>0 and id%1==0 and not byRank[id] then m.ids[#m.ids+1]=id;byRank[id]=m end
                    end
                    if #m.ids>0 then g[#g+1]=m end
                end
            end
            if #g>=2 then groups[#groups+1]=g;added=added+1
            else for _,m in ipairs(g) do for _,id in ipairs(m.ids) do byRank[id]=nil end end end
        end
    end
    return added
end
function S.HasGroups() return #groups>0 end
local function SpellTexture(id)
    local C=C_Spell
    if type(C)~='table' or type(C.GetSpellTexture)~='function' then return nil end
    local tex=NS.SafeRead(C.GetSpellTexture,id)
    if type(tex)=='number' or type(tex)=='string' then return tex end
    return nil
end
local function SpellName(id)
    local C=C_Spell
    if type(C)~='table' or type(C.GetSpellName)~='function' then return nil end
    return NS.SafeString((NS.SafeRead(C.GetSpellName,id)))
end
-- Member names (PI-11): read from each member's first rank; an unreadable name is left out (unknown, never guessed).
local function RefreshNames()
    for k in pairs(byName) do byName[k]=nil end
    for _,g in ipairs(groups) do
        for _,m in ipairs(g) do
            m.name=SpellName(m.ids[1])
            if m.name and not byName[m.name] then byName[m.name]=m end
        end
    end
end
-- Learned partners, on enable and on every SPELLS_CHANGED (a talent or a trainer rank): never per frame.
-- A host's partner is the next member of its group, in the group's order, that you know and that is not the same
-- spell listed under other ids.
local function RefreshKnown()
    local B=C_SpellBook
    local known=type(B)=='table' and B.IsSpellKnown or nil
    RefreshNames()
    for _,g in ipairs(groups) do
        for _,m in ipairs(g) do
            m.known,m.knownId,m.file=false,nil,nil
            if type(known)=='function' then
                for _,id in ipairs(m.ids) do
                    if NS.SafeTrue(known,id) then m.known,m.knownId=true,id;break end
                end
            end
            if m.known then m.file=SpellTexture(m.knownId) or SpellTexture(m.ids[1]) end
        end
        local n=#g
        for i,m in ipairs(g) do
            m.partner=nil
            for step=1,n-1 do
                local p=g[(i-1+step)%n+1]
                if p.known and p.file and not (m.name and p.name==m.name) then m.partner=p;break end
            end
        end
    end
end
-- C_CooldownViewer.IsCooldownViewerAvailable (documented): Blizzard asks it on every show decision, so it is asked
-- again on every SPELLS_CHANGED (G17R-14). Absent or not a readable true: the feature stands down quietly.
local function Available()
    local C=C_CooldownViewer
    if type(C)~='table' or type(C.IsCooldownViewerAvailable)~='function' then return false end
    return NS.SafeTrue(C.IsCooldownViewerAvailable)
end

-- The active item frames of one viewer, at most MAX_ITEMS; fn(item) returning true stops the walk. Blizzard's
-- GetItemFrames (G17R-10), else its frame pool (Ellesmere walks the same pool).
local function EachItem(v,fn)
    if type(v)~='table' then return end
    local list=type(v.GetItemFrames)=='function' and NS.SafeRead(v.GetItemFrames,v) or nil
    if type(list)=='table' then
        for i=1,MAX_ITEMS do
            local item=list[i]
            if item==nil then return end
            if type(item)=='table' and fn(item) then return end
        end
        return
    end
    local pool=v.itemFramePool
    if type(pool)~='table' or type(pool.EnumerateActive)~='function' then return end
    local n=0
    for item in pool:EnumerateActive() do
        n=n+1
        if n>MAX_ITEMS or (type(item)=='table' and fn(item)) then return end
    end
end
local function MemberOf(item)
    if type(item.GetBaseSpellID)~='function' then return nil,nil end
    local id=NS.SafeNumber((NS.SafeRead(item.GetBaseSpellID,item)))
    if not id then return nil,nil end
    local m=byRank[id]
    if not m and next(byName)~=nil then
        local name=SpellName(id)
        m=name and byName[name] or nil
    end
    return m,id
end
-- The item's Icon texture: Blizzard's GetIconTexture, else its Icon key (a wrapped Icon holds the texture).
local function IconOf(item)
    local icon=type(item.GetIconTexture)=='function' and NS.SafeRead(item.GetIconTexture,item) or nil
    if type(icon)~='table' then icon=item.Icon end
    if type(icon)=='table' and type(icon.GetTexCoord)~='function' and type(icon.Icon)=='table' then icon=icon.Icon end
    if type(icon)~='table' or type(icon.GetTexCoord)~='function' or type(icon.SetTexCoord)~='function' then return nil end
    return icon
end
-- Pixels of the item frame for n physical pixels (Ellesmere's pixel-perfect scale, as Pixel Icon Edges does).
local function Px(frame,n)
    local scale=type(frame.GetEffectiveScale)=='function' and NS.SafeNumber(frame:GetEffectiveScale()) or nil
    local pp=EUI.PP
    local perfect=type(pp)=='table' and NS.SafeNumber(pp.perfect) or 1
    if not scale or scale<=0 then return n end
    return n*perfect/scale
end
-- The half's tex coords: the matching half of the icon's own (mid of the top and of the bottom edge), so zoom, crop
-- and shape coordinates outside 0..1 carry over. Eight plain numbers or the plain half (P17-5 fallback).
local function HalfCoords(left,a,b,c,d,e,f,g,h)
    if NS.SafeNumber(a) and NS.SafeNumber(b) and NS.SafeNumber(c) and NS.SafeNumber(d) and NS.SafeNumber(e)
        and NS.SafeNumber(f) and NS.SafeNumber(g) and NS.SafeNumber(h) then
        local top,bottom=(a+e)/2,(c+g)/2
        if left then return a,b,c,d,top,f,bottom,h end
        return top,b,bottom,d,e,f,g,h
    end
    if left then return 0,0,0,1,.5,0,.5,1 end
    return .5,0,.5,1,1,0,1,1
end
S.HalfCoords=HalfCoords

local on=false
local recs=setmetatable({},{__mode='k'})          -- item frame -> its record (holder, half, line, icon, ...)
local iconRec=setmetatable({},{__mode='k'})       -- icon -> the record of the item it belongs to
local itemHooked=setmetatable({},{__mode='k'})
local iconHooked=setmetatable({},{__mode='k'})
local viewerHooked=setmetatable({},{__mode='k'})
local hooks={viewers=0,items=0,icons=0}           -- installed hooks, for the tests and the dev kit

local function Park(rec) rec.active=false;rec.holder:Hide() end
local function MirrorArt(rec)
    local icon,half,line=rec.icon,rec.half,rec.line
    if type(icon.GetDesaturation)=='function' then
        local d=icon:GetDesaturation()
        if NS.IsSecret(d) or d~=nil then half:SetDesaturation(d) end
    end
    if type(icon.GetVertexColor)=='function' then
        local r,g,b,a=icon:GetVertexColor()
        if NS.IsSecret(r) or r~=nil then half:SetVertexColor(r,g,b,a) end
    end
    if type(icon.GetAlpha)=='function' then
        local a=icon:GetAlpha()
        if NS.IsSecret(a) or a~=nil then half:SetAlpha(a);line:SetAlpha(a) end
    end
    -- SetShown takes no secret from addon code (AllowedWhenUntainted): a secret shown state keeps the last one.
    local shown=icon:IsShown()
    if not NS.IsSecret(shown) then rec.holder:SetShown(shown==true) end
end
local function Coords(rec,s)
    rec.half:SetTexCoord(HalfCoords(s.side=='left',rec.icon:GetTexCoord()))
end
-- The icon's masks on the half and the divider; only masks we added are ever removed (G17R-11). A mask count or mask
-- that reads secret is not copied (P17-5). The mask belongs to Blizzard's item frame and our textures to our child
-- frame: whether the client accepts that is probe P17-5, so the two calls run at a pcall boundary.
local function SyncMasks(rec)
    local icon,half,line=rec.icon,rec.half,rec.line
    rec.stamp=rec.stamp+1
    local stamp=rec.stamp
    local n=type(icon.GetNumMaskTextures)=='function' and NS.SafeNumber(icon:GetNumMaskTextures()) or nil
    if n and type(icon.GetMaskTexture)=='function' then
        for i=1,math.min(n,MAX_MASKS) do
            local m=icon:GetMaskTexture(i)
            if not NS.IsSecret(m) and type(m)=='table' then
                if rec.masks[m] then rec.masks[m]=stamp
                elseif pcall(half.AddMaskTexture,half,m) then pcall(line.AddMaskTexture,line,m);rec.masks[m]=stamp
                else rec.maskFailed=true end
            end
        end
    end
    for m,st in pairs(rec.masks) do
        if st~=stamp then
            rec.masks[m]=nil
            pcall(half.RemoveMaskTexture,half,m);pcall(line.RemoveMaskTexture,line,m)
        end
    end
end
local function Layout(rec,s)
    local item,icon,half,line=rec.item,rec.icon,rec.half,rec.line
    local level=type(item.GetFrameLevel)=='function' and NS.SafeNumber(item:GetFrameLevel()) or nil
    if level then rec.holder:SetFrameLevel(level) end
    half:ClearAllPoints()
    if s.side=='left' then half:SetPoint('TOPLEFT',icon,'TOPLEFT',0,0);half:SetPoint('BOTTOMRIGHT',icon,'BOTTOM',0,0)
    else half:SetPoint('TOPLEFT',icon,'TOP',0,0);half:SetPoint('BOTTOMRIGHT',icon,'BOTTOMRIGHT',0,0) end
    line:ClearAllPoints();line:SetPoint('TOP',icon,'TOP',0,0);line:SetPoint('BOTTOM',icon,'BOTTOM',0,0)
    line:SetWidth(Px(item,s.dividerWidth))
    local c=Token()
    line:SetColorTexture(c[1],c[2],c[3],1)
    if s.divider==true then line:Show() else line:Hide() end
    rec.holder:SetAlpha(s.partnerAlpha)
end
-- H3 bodies: one weak-table lookup, then the read-back onto our textures.
local function OnArt(icon) local rec=on and iconRec[icon];if rec and rec.active then MirrorArt(rec) end end
local function OnCoords(icon) local rec=on and iconRec[icon];if rec and rec.active then Coords(rec,Settings()) end end
local function OnMasks(icon) local rec=on and iconRec[icon];if rec and rec.active then SyncMasks(rec) end end
local function HookIcon(icon)
    if iconHooked[icon] or type(hooksecurefunc)~='function' then return end
    iconHooked[icon]=true;hooks.icons=hooks.icons+1
    -- SetVertexColorFromBoolean: Ellesmere 9.4.1's Ignore Resource Cost repaints the Icon through it (E941-07).
    for _,art in ipairs({'SetDesaturated','SetDesaturation','SetVertexColor','SetVertexColorFromBoolean','SetAlpha','Show','Hide','SetShown'}) do
        if type(icon[art])=='function' then hooksecurefunc(icon,art,OnArt) end
    end
    hooksecurefunc(icon,'SetTexCoord',OnCoords)
    for _,mask in ipairs({'AddMaskTexture','RemoveMaskTexture'}) do
        if type(icon[mask])=='function' then hooksecurefunc(icon,mask,OnMasks) end
    end
end
local function Build(item,icon)
    local holder=CreateFrame('Frame',nil,item)
    holder:EnableMouse(false)
    holder:SetAllPoints(item)
    local rec={item=item,holder=holder,half=holder:CreateTexture(nil,'ARTWORK',nil,0),
        line=holder:CreateTexture(nil,'ARTWORK',nil,1),icon=icon,masks={},stamp=0}
    recs[item]=rec
    return rec
end
-- One item frame: a host gets its half (made once), anything else hides it.
local function Evaluate(item)
    local rec=recs[item]
    local m,id=nil,nil
    if on then m,id=MemberOf(item) end
    local p=m and m.partner
    local icon=p and IconOf(item)
    if not icon then if rec then Park(rec) end return end
    if rec and rec.icon~=icon then iconRec[rec.icon]=nil;rec.icon=icon end -- SyncMasks below drops the old icon's masks
    rec=rec or Build(item,icon)
    iconRec[icon]=rec
    HookIcon(icon)
    rec.hostId,rec.partner,rec.active=id,p,true
    rec.half:SetTexture(p.file)
    local s=Settings()
    Layout(rec,s);Coords(rec,s);SyncMasks(rec);MirrorArt(rec)
end
S.Evaluate=Evaluate
-- H2 bodies: a pooled frame moved to another spell (or was emptied).
local function OnIDSet(item) if on then Evaluate(item) end end
local function OnIDCleared(item) local rec=recs[item];if rec and rec.active then Park(rec) end end
local function HookItem(item)
    if itemHooked[item] or type(hooksecurefunc)~='function' then return end
    itemHooked[item]=true;hooks.items=hooks.items+1
    if type(item.OnCooldownIDSet)=='function' then hooksecurefunc(item,'OnCooldownIDSet',OnIDSet) end
    if type(item.OnCooldownIDCleared)=='function' then hooksecurefunc(item,'OnCooldownIDCleared',OnIDCleared) end
end
local function Visit(item) HookItem(item);Evaluate(item) end
-- H1 body: a frame the viewer's pool just handed out.
local function OnAcquire(_,item) if on and type(item)=='table' then Visit(item) end end
local function InstallViewers()
    if type(hooksecurefunc)~='function' then return end
    for _,name in ipairs(VIEWERS) do
        local v=rawget(_G,name)
        if type(v)=='table' and not viewerHooked[v] and type(v.OnAcquireItemFrame)=='function' then
            viewerHooked[v]=true;hooks.viewers=hooks.viewers+1
            hooksecurefunc(v,'OnAcquireItemFrame',OnAcquire)
        end
    end
end
local function ParkAll() for _,rec in pairs(recs) do if rec.active then Park(rec) end end end
-- Everything again: learned partners, viewers made since, every active frame (frames acquired before the hooks).
local function Refresh()
    if not on then return ParkAll() end
    RefreshKnown()
    InstallViewers()
    for _,name in ipairs(VIEWERS) do EachItem(rawget(_G,name),Visit) end
end
local Repaint
local function Wanted() return Settings().enabled==true and #groups>0 end
local function OnSpells()
    on=Wanted() and Available()
    Refresh()
end
function NS.SyncEllesmereSharedCooldownSplit()
    if Wanted() then
        NS.On('SPELLS_CHANGED',KEY,OnSpells)
        on=Available()
        Refresh()
    else
        NS.Off('SPELLS_CHANGED',KEY)
        on=false
        ParkAll()
    end
    if Repaint then Repaint() end
end
-- The dev kit's read (E3 kit check cdmSplit): what the feature sees and shows. A fresh table per call (diagnostic).
function NS.SharedCooldownSplitState()
    local s=Settings()
    local out={enabled=s.enabled==true,on=on,available=Available(),groups=#groups,side=s.side,
        viewers=hooks.viewers,items=hooks.items,icons=hooks.icons,hosts={}}
    for _,rec in pairs(recs) do
        if rec.active then
            local n=0
            for _ in pairs(rec.masks) do n=n+1 end
            local icon=rec.icon
            out.hosts[#out.hosts+1]={host=rec.hostId,partner=rec.partner and rec.partner.knownId,file=rec.partner and rec.partner.file,
                shown=rec.holder:IsShown()==true,iconCoords={icon:GetTexCoord()},halfCoords={rec.half:GetTexCoord()},
                iconMasks=type(icon.GetNumMaskTextures)=='function' and NS.SafeNumber(icon:GetNumMaskTextures()) or nil,
                masks=n,maskFailed=rec.maskFailed==true}
        end
    end
    return out
end
-- Reset Shared Cooldowns: the side, opacity, divider width and color back to the defaults; the split and its divider
-- line stay on or off (AGENTS P4, F4.R360-RESETS).
function S.Reset()
    local s=Settings(true)
    for k in pairs(DEFAULTS) do if k~='enabled' and k~='divider' then s[k]=nil end end
    local saved=type(_G.FHKEllesmereDB)=='table' and _G.FHKEllesmereDB.hunterColors
    if type(saved)=='table' then saved[TOKEN]=nil end
    NS.SyncEllesmereSharedCooldownSplit()
end

-- The Cooldown Manager part of the Action Bars > Bars header (P5; G-NEW-36 composes the page header in CoreKeyLabels.lua
-- and anchors this box). One Cooldown Manager icon mirroring a live item (G36R-6): for a class with groups the first
-- Essential or Utility item whose spell is in the first group, else that group's art at the size of a live Essential
-- item (G17R-4: measured, nil and secret guarded; 36 px without one); without groups the first Essential item, else
-- nothing. The split as today (the host, its partner on the chosen half), the divider and a paused swipe at 40 % (our
-- own Cooldown frame: SetCooldown as AspectBar.lua and SwingCursor.lua use it, then the documented Pause; no
-- OnUpdate). Every setter repaints it in place and creates nothing (N4). Off: the plain icon, half and divider hidden
-- (G17R-3: the header serves the whole Bars page, so no page-wide Disabled overlay). Hits (N6): the icon leads to the
-- master, the half to Split Side, the divider to Divider Line (one region carries one overlay: Partner Opacity has none).
local PREVIEW_MAP={host={SECTION,NAME},partner={SECTION,'Split Side'},line={SECTION,LINE}}
local pv={boxes=setmetatable({},{__mode='k'})}
local function Width(item)
    local w=type(item.GetWidth)=='function' and NS.SafeNumber((NS.SafeRead(item.GetWidth,item))) or nil
    if w and w>=12 and w<=128 then return math.floor(w+.5) end
    return nil
end
local function Measure()
    local w
    EachItem(rawget(_G,VIEWERS[1]),function(item) w=Width(item);return true end)
    return w or PREVIEW_SIZE
end
local function MemberTexture(m) return m.file or SpellTexture(m.ids[1]) end
-- The live item the part mirrors: item, its group member and that member's index, its base spell id (nil: none).
local function HeaderItem()
    local g=groups[1]
    local found,member,index,id
    local function Pick(item)
        local m,sid=MemberOf(item)
        if not g then found,id=item,sid;return true end
        if not m then return false end
        for i,x in ipairs(g) do if x==m then found,member,index,id=item,m,i,sid;return true end end
        return false
    end
    EachItem(rawget(_G,VIEWERS[1]),Pick)
    if g and not found then EachItem(rawget(_G,VIEWERS[2]),Pick) end
    return found,member,index,id
end
local function LiveTexture(item)
    local icon=item and IconOf(item)
    local tex=icon and type(icon.GetTexture)=='function' and NS.Plain(icon:GetTexture()) or nil
    if type(tex)=='number' or type(tex)=='string' then return tex end
    return nil
end
local function PaintPreview()
    local box=pv.box
    if not box or type(box.GetParent)~='function' or not box:GetParent() then return nil end
    local s=Settings()
    local g=groups[1]
    if g and next(byName)==nil then RefreshNames() end -- the split may be off: the header still matches by name (PI-11)
    local item,m,mi,id=HeaderItem()
    local owner=pv.owner
    if not item and not g then
        box:Hide()
        if owner and NS.PreviewPaintBegin then NS.PreviewPaintBegin(owner,box:GetParent());NS.PreviewPaintEnd(owner) end
        return nil
    end
    box:Show()
    if g and not m then m,mi=g[1],1 end
    local size=item and Width(item) or Measure()
    box:SetSize(size,size)
    local z1,z2=PREVIEW_ZOOM,1-PREVIEW_ZOOM
    box.art:SetTexture(LiveTexture(item) or (m and MemberTexture(m)) or nil)
    box.art:SetTexCoord(z1,z2,z1,z2)
    local show=s.enabled==true and m~=nil
    if show then
        local half,line=box.half,box.line
        local p=m.partner or g[mi%#g+1]
        half:SetTexture(MemberTexture(p))
        half:SetTexCoord(HalfCoords(s.side=='left',z1,z1,z1,z2,z2,z1,z2,z2))
        half:ClearAllPoints()
        if s.side=='left' then half:SetPoint('TOPLEFT',box,'TOPLEFT',0,0);half:SetPoint('BOTTOMRIGHT',box,'BOTTOM',0,0)
        else half:SetPoint('TOPLEFT',box,'TOP',0,0);half:SetPoint('BOTTOMRIGHT',box,'BOTTOMRIGHT',0,0) end
        line:SetWidth(Px(box,s.dividerWidth))
        local c=Token()
        line:SetColorTexture(c[1],c[2],c[3],1)
        if s.divider==true then line:Show() else line:Hide() end
        box.holder:SetAlpha(s.partnerAlpha)
        box.holder:Show()
    else box.holder:Hide() end
    if owner and NS.PreviewPaintBegin then
        NS.PreviewPaintBegin(owner,box:GetParent())
        NS.PreviewHit(owner,box.art,'host')
        if show then
            NS.PreviewHit(owner,box.half,'partner',1,{above=true})
            if s.divider==true then NS.PreviewHit(owner,box.line,'line',1,{above=true}) end
        end
        NS.PreviewPaintEnd(owner)
    end
    return box,size,item,id
end
Repaint=function() PaintPreview() end
NS.RepaintEllesmereSharedCooldownPreview=Repaint
-- The part on parent (made once per parent; the caller anchors the box): box, size, the live item mirrored (or nil)
-- and its base spell id; nil while hidden (no live item and no group) and in the search pre-build.
function NS.BuildEllesmereCdmHeaderPart(parent)
    if (EUI.IsSearchPrebuild and EUI.IsSearchPrebuild()) or type(parent)~='table' then return nil end
    local box=pv.boxes[parent]
    if not box then
        box=CreateFrame('Frame',nil,parent)
        box:EnableMouse(false)
        box.art=box:CreateTexture(nil,'ARTWORK',nil,0)
        box.art:SetAllPoints(box)
        box.holder=CreateFrame('Frame',nil,box)
        box.holder:EnableMouse(false)
        box.holder:SetAllPoints(box)
        box.half=box.holder:CreateTexture(nil,'ARTWORK',nil,0)
        box.line=box.holder:CreateTexture(nil,'ARTWORK',nil,1)
        box.line:SetPoint('TOP',box,'TOP',0,0);box.line:SetPoint('BOTTOM',box,'BOTTOM',0,0)
        box.cd=CreateFrame('Cooldown',nil,box,'CooldownFrameTemplate')
        box.cd:ClearAllPoints();box.cd:SetAllPoints(box)
        if NS.AddEllesmereFrameBorder then NS.AddEllesmereFrameBorder(box) end
        if type(box.GetFrameLevel)=='function' then
            local level=NS.SafeNumber(box:GetFrameLevel()) or 1
            box.holder:SetFrameLevel(level+1);box.cd:SetFrameLevel(level+2)
        end
        if type(box.cd.SetCooldown)=='function' and type(GetTime)=='function' then
            box.cd:SetCooldown(GetTime()-PREVIEW_DONE*10,10)
            if type(box.cd.Pause)=='function' then box.cd:Pause() end
        end
        pv.boxes[parent]=box
    end
    pv.box=box
    pv.owner=NS.PreviewOwner and NS.PreviewOwner('sharedCooldowns','icon',PREVIEW_MAP) or nil
    return PaintPreview()
end

-- Options: Action Bars > Bars > SHARED COOLDOWNS (RefinementOptions.lua), only for a class with groups. Two rows and
-- the Reset alone on the last row. The search pre-build runs the real rows without the swatch and the cog; building
-- reads and writes no settings.
function NS.AddEllesmereSharedCooldownOptions(Row)
    if #groups==0 then return end
    local prebuild=EUI.IsSearchPrebuild and EUI.IsSearchPrebuild()
    local blank=EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}
    local function Put(k,v) Settings(true)[k]=v;NS.SyncEllesmereSharedCooldownSplit() end
    local function Off() return Settings().enabled~=true end
    local function LineOff() return Settings().enabled~=true or Settings().divider~=true end
    local function LineWhy() if Off() then return NAME end return LINE end
    local master={type='toggle',text=NAME,
        tooltip='On a Cooldown Manager icon whose spell shares its cooldown with another spell you know (Arcane Shot and Summon Hawk, for example), half of the icon shows that spell, so one icon and one sweep stand for both.',
        getValue=function() return Settings().enabled==true end,setValue=function(v) Put('enabled',v==true) end}
    local side={type='dropdown',text='Split Side',values=SIDES,order=SIDE_ORDER,
        tooltip='Which half of the icon shows the spell that shares the cooldown.',disabled=Off,disabledTooltip=NAME,
        getValue=function() return Settings().side end,setValue=function(v) if SIDES[v] then Put('side',v) end end}
    local line={type='toggle',text=LINE,tooltip='A thin line between the two halves.',disabled=Off,disabledTooltip=NAME,
        getValue=function() return Settings().divider==true end,setValue=function(v) Put('divider',v==true) end}
    local alpha={type='slider',text='Partner Opacity',min=0,max=100,step=1,
        tooltip='How solid the half showing the other spell is. Lower lets the icon\'s own art show through.',
        disabled=Off,disabledTooltip=NAME,
        getValue=function() return math.floor(Settings().partnerAlpha*100+.5) end,
        setValue=function(v) v=NS.SafeNumber(v);if v and v>=0 and v<=100 then Put('partnerAlpha',math.floor(v+.5)/100) end end}
    if not prebuild then
        local sw=NS.EllesmereColorSwatch and NS.EllesmereColorSwatch(TOKEN,'Divider Line Color')
        if sw then
            local set=sw.setValue
            sw.getValue=function() local c=Token();return c[1],c[2],c[3],1 end
            sw.setValue=function(...) set(...);NS.SyncEllesmereSharedCooldownSplit() end
            sw.disabled=LineOff;sw.disabledTooltip=LineWhy
            line.swatches={sw}
        end
        line.cog={title=LINE,disabled=LineOff,disabledTooltip=LineWhy,rows={
            {type='slider',label='Divider Width',min=1,max=3,step=1,tooltip='Width of the line between the two halves, in pixels.',
                get=function() return Settings().dividerWidth end,
                set=function(v) v=NS.SafeNumber(v);if v and v>=1 and v<=3 then Put('dividerWidth',math.floor(v+.5)) end end}}}
    end
    Row(master,side)
    Row(line,alpha)
    local tip='Restores the split side, partner opacity, divider width and divider color to their defaults. The split and its divider line stay on or off.'
    local reset=NS.EllesmereSectionReset and NS.EllesmereSectionReset('Shared Cooldowns',S.Reset,tip,{NAME,LINE})
        or {type='button',text='Reset Shared Cooldowns',tooltip=tip,onClick=S.Reset}
    reset.solo=true
    Row(reset,blank)
end

NS.On('PLAYER_LOGIN','cdmSplit.boot',function()
    NS.Off('PLAYER_LOGIN','cdmSplit.boot')
    NS.SyncEllesmereSharedCooldownSplit()
end)
