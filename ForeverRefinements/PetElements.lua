if EUI_CLIENT_BLOCKED then return end
-- Read-only pet auras and a fixed secure pet-target button.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
local P={};NS.PetElements=P
-- Style kit (polish round 2026-10-06): opacity, border px and fill texture per bar, opacity for the
-- aura icons (their border and zoom come from Bootstrap's icon kit). Defaults are the old look.
local DEFAULTS={auras=false,target=false,xp=false,buffs=true,debuffs=true,dispel=true,size=20,count=8,auraY=-8,targetWidth=100,targetHeight=12,targetGap=8,xpHeight=8,xpY=-8,
    auraAlpha=1,targetAlpha=1,xpAlpha=1,targetBorder=1,xpBorder=1}
local limits={size={14,32},count={2,12},auraY={-80,40},targetWidth={60,180},targetHeight={8,24},targetGap={0,60},xpHeight={4,16},xpY={-60,20},
    auraAlpha={.1,1},targetAlpha={.1,1},xpAlpha={.1,1},targetBorder={0,4},xpBorder={0,4}}
-- Bar fill textures: Ellesmere's own statusbar catalogue (EllesmereUI.BuildBarTextureTables), 'none' = flat.
local FLAT='Interface\\Buttons\\WHITE8X8'
local TEXTURE_KEYS={'targetTexture','xpTexture'}
local textures -- built once: {tex,names,order}
function P.Textures()
    if textures then return textures[1],textures[2],textures[3] end
    local ok,tex,names,order=false
    if type(EUI.BuildBarTextureTables)=='function' then ok,tex,names,order=pcall(EUI.BuildBarTextureTables) end
    if not (ok and type(tex)=='table' and type(names)=='table' and type(order)=='table') then return {},{none='None'},{'none'} end
    names.none=names.none or 'None'
    textures={tex,names,order}
    return tex,names,order
end
function P.TexturePath(key)
    if key==nil or key=='none' then return FLAT end
    local tex=P.Textures()
    return type(tex[key])=='string' and tex[key] or FLAT
end
local function Plain(v) return not (issecretvalue and issecretvalue(v)) end
local function Num(v) return Plain(v) and type(v)=='number' and v==v and v>-math.huge and v<math.huge end
local function Str(v) return Plain(v) and type(v)=='string' end
local function Tab(v) return Plain(v) and type(v)=='table' end
-- Color keys: a fixed RGB, or a NS.Colours token name (with a fixed fallback).
P.COLORS={target={.25,.84,.66},xp='xpFill',harm={1,.3,.25},cleanse='caution',stance='petStance'}
P.FALLBACK={xp={.46,.18,.7},cleanse={1,.82,0},stance={.96,.945,.925}}
function P.ValidColor(c)
    if not Tab(c) then return false end
    for i=1,3 do if not Num(c[i]) or c[i]<0 or c[i]>1 then return false end end
    return true
end
local function Read(fn,...)
    if type(fn)~='function' then return nil,false end
    local ok,a,b=pcall(fn,...)
    if ok and Plain(a) then return a,true,Plain(b) and b or nil end
    return nil,false
end
-- Like Read, but keeps a secret first result, for setters only (never compared or used in arithmetic).
local function RawRead(fn,...)
    if type(fn)~='function' then return nil end
    local ok,a=pcall(fn,...)
    if ok then return a end
end
local function OOC() return Read(_G.InCombatLockdown)==false end
-- G-NEW-14 Anchor To, per element (auraPos, targetPos, xpPos): nil = Pet Frame (today's anchor); {free=true} =
-- None, its spot taken from where it sits at the next layout (nothing moves, scope 5.1); {point,relPoint,x,y} =
-- None at that Unlock Mode spot (CENTER offsets in UIParent units, as Ellesmere's unlock mode saves them).
local POS={auras='auraPos',target='targetPos',xp='xpPos'}
local POINTS={CENTER=true,TOP=true,BOTTOM=true,LEFT=true,RIGHT=true,TOPLEFT=true,TOPRIGHT=true,BOTTOMLEFT=true,BOTTOMRIGHT=true}
local function Spot(p)
    if Tab(p) and Str(p.point) and POINTS[p.point] and Str(p.relPoint) and POINTS[p.relPoint] and Num(p.x) and Num(p.y) then return p end
end
P.Spot=Spot
function NS.EllesmerePetElementSettings()
    if not Tab(FHKEllesmereDB) then FHKEllesmereDB={} end
    local s=FHKEllesmereDB.petElements
    if not Tab(s) then s={};FHKEllesmereDB.petElements=s end
    for k,v in pairs(DEFAULTS) do
        if type(v)=='boolean' then if not Plain(s[k]) or type(s[k])~='boolean' then s[k]=v end
        elseif not Num(s[k]) or s[k]<limits[k][1] or s[k]>limits[k][2] then s[k]=v end
    end
    s.count=math.floor(s.count)
    for _,k in ipairs(TEXTURE_KEYS) do
        local v=s[k]
        if v~=nil and not (Str(v) and (v=='none' or P.TexturePath(v)~=FLAT)) then s[k]=nil end
    end
    -- A malformed Anchor To goes back to Pet Frame (scope 5.1).
    for _,k in pairs(POS) do
        local v=s[k]
        if v~=nil and not (Spot(v) or Tab(v) and Plain(v.free) and v.free==true) then s[k]=nil end
    end
    -- Per-element colors (review C11/H8): {r,g,b} in 0..1, anything else falls back.
    if s.colors~=nil and not Tab(s.colors) then s.colors=nil end
    if s.colors then
        for k,c in pairs(s.colors) do
            if not P.COLORS[k] or not P.ValidColor(c) then s.colors[k]=nil end
        end
    end
    -- Bar kit (Kit v2, patch 2 agent M): the Pet Target and Pet XP bars keep their Cast Bar style
    -- keys in their own tables (the kit's keys are flat, and the two bars share this table).
    for _,k in ipairs({'targetBar','xpBar'}) do if s[k]~=nil and not Tab(s[k]) then s[k]=nil end end
    -- Cleanse Glow (patch 2 B6, agent M): None until a style is picked; set once, so a chosen
    -- Match Action Bars (cleanseGlowMatch=nil) sticks.
    if s.cleanseGlowType==nil then s.cleanseGlowMatch=false;s.cleanseGlowType=0 end
    return s
end
function P.Color(key)
    local s=FHKEllesmereDB and Tab(FHKEllesmereDB.petElements) and FHKEllesmereDB.petElements
    local c=s and Tab(s.colors) and s.colors[key]
    if P.ValidColor(c) then return c[1],c[2],c[3] end
    local d=P.COLORS[key]
    if type(d)=='string' then local t=NS.Colours and NS.Colours[d];if P.ValidColor(t) then return t[1],t[2],t[3] end;d=P.FALLBACK[key] end
    return d[1],d[2],d[3]
end
-- Events through the kit's hub (audit A34, Batch 2b P5): subscribed while on, all dropped while off.
-- subscribed mirrors what this file asked for (P.State, the tests).
local KEY,TARGET_JOB='petElements','petElements.target'
local subscribed={}
local function Hub(event,...) P.OnEvent(nil,event,...) end
local function Sub(event,u1,u2) if NS.On(event,KEY,Hub,u1,u2) then subscribed[event]=u1 or true end end
local function Unsub() NS.OffAll(KEY);for k in pairs(subscribed) do subscribed[k]=nil end end
local host,root,target,status,xp
local cells={}
local cfg,enabled,pending,queued,epoch=nil,false,false,false,0
-- G-NEW-14: our elements are registered with Unlock Mode (once, first on with a pet frame); session: an
-- Unlock Mode session is open; sampleTarget: the Pet Target shows a sample (unit watch off, mouse off).
local registered,listening,session,sampleTarget=false,false,false,false
local dirtyAura,dirtyTarget,dirtyXP=false,false,false
local canCleanse=false
local auraCache={}
-- Preview (eye, patch 2 agent M): sample auras, a pet target and the XP bar for three seconds.
local previewUntil,previewToken=nil,0
local function Previewing() return previewUntil~=nil end
P.SAMPLE_AURAS={{data={name='Mend Pet',icon='Interface\\Icons\\Ability_Hunter_MendPet',applications=1},harmful=false,sample=true},
    {data={name='Furious Howl',icon='Interface\\Icons\\Ability_Hunter_Pet_Wolf',applications=1},harmful=false,sample=true},
    {data={name='Poison',icon='Interface\\Icons\\Ability_Creature_Poison_02',applications=3,dispelName='Poison'},harmful=true,sample=true},
    {data={name='Sunder Armor',icon='Interface\\Icons\\Ability_Warrior_Sunder',applications=1},harmful=true,sample=true}}
local function RefreshTalent()
    -- Public ForeverDB 19572: Mend Pet can cleanse Curse/Disease/Magic/Poison. Any rank (F4.SC-09, the kit).
    canCleanse=NS.SpellKnown(19572)
    return canCleanse
end
-- H-NEW-4 (F4.H4b, review H4AR-1..4): Ellesmere 9.4.1 can draw the pet's buffs and debuffs on its own pet frame
-- (opt-in). While a side shows there, our group for it stands down; a hunter with Mend Pet Cleanse Edge on and
-- the talent keeps only the debuffs Mend Pet can remove (H4AR-2). Only on a tested release that has the native
-- pet auras (ns.UF_AuraSideOn, ns.UF_EnsurePetAuras); any other keeps both groups ours (H4AR-1). Read through
-- the budgeted _ModuleNS accessor (TIER_C 2.1, H4AR-4): ns.GetUnitFrameSource and the pet's own keys in
-- db.profile.pet, mirroring Ellesmere's SideOn (9.4.1, 9.5.4@3a3b059f, 9.5.5@588483b9 EUI_UnitFrames_AuraContainers.lua:1574-1582); never
-- ns.UF_AuraSettings (it re-points Ellesmere's shared pet view). Missing, secret or odd values: no stand-down.
local NATIVE_TESTED={['9.4.1']=true,['9.5.4']=true,['9.5.5']=true} -- 9.5.4 = 3a3b059f, 9.5.5 = 588483b9 (F2.E954 UR2-2, F2.E955 UR3-2)
local function NativeModule()
    local v=EUI.VERSION
    if not (Str(v) and NATIVE_TESTED[v]) or not NS.EUIModule then return nil end
    local uf=NS.EUIModule('EllesmereUIUnitFrames')
    if Tab(uf) and type(uf.UF_AuraSideOn)=='function' and type(uf.UF_EnsurePetAuras)=='function' and type(uf.GetUnitFrameSource)=='function' then return uf end
end
local function NativeRead(uf)
    local src=uf.GetUnitFrameSource('pet')
    if not (Str(src) and src=='eui') then return false,false end
    local db=uf.db;local profile=Tab(db) and db.profile;local pet=Tab(profile) and profile.pet
    if not Tab(pet) then return false,false end
    local sb,da=pet.showBuffs,pet.debuffAnchor
    return Plain(sb) and sb~=false,Plain(da) and da~=nil and da~='none'
end
-- Live read (page build, preview): buffs, debuffs shown natively.
function P.NativeSides()
    local uf=NativeModule()
    if not uf then return false,false end
    local ok,b,d=pcall(NativeRead,uf) -- boundary: Ellesmere's tables and function
    if not ok then return false,false end
    return b==true,d==true
end
local nativeOn,nativeBuffs,nativeDebuffs,dirtyNative,hideHooked=false,false,false,false,false
-- Re-reads the cached sides (the live elements); true when either changed.
local function ReadNative()
    local b,d=false,false
    if nativeOn then b,d=P.NativeSides() end
    local changed=b~=nativeBuffs or d~=nativeDebuffs
    nativeBuffs,nativeDebuffs=b,d
    return changed
end
local function PetAlive()
    return Read(_G.UnitExists,'pet')==true and Read(_G.UnitIsDeadOrGhost,'pet')==false
end
local cleanse={Curse=true,Disease=true,Magic=true,Poison=true}
-- H-NEW-4: a sample (eye, header) with the native sides: a buff only while ours show; a debuff only while ours
-- show, or as the hunter's cleanse residual when Mend Pet can remove it.
local function SampleKept(a,nb,nd,residual)
    if a.harmful then return not nd or (residual and Str(a.data.dispelName) and cleanse[a.data.dispelName]) and true or false end
    return not nb
end
-- The groups our aura row reads (reused): with native debuffs on, the hunter residual reads cleansable debuffs only.
local groups={}
local function Groups()
    groups.count=cfg.count;groups.buffs=cfg.buffs and not nativeBuffs
    if nativeDebuffs then groups.debuffs=cfg.dispel and canCleanse or false;groups.cleanseOnly=true
    else groups.debuffs=cfg.debuffs;groups.cleanseOnly=false end
    return groups
end
-- F1R-04: one result list and one wrapper per slot, reused by every scan (the pet's auras change
-- often in combat). out (optional) is the list to fill; its old entries past the new count go.
local FILTERS={'HARMFUL','HELPFUL'}
local slots={}
-- R3-5 (/fdk all, live 70338): in combat a by-index read raises an error for addon code on a
-- restricted aura. hiddenAt (C_Secrets.ShouldUnitAuraIndexBeSecret, documented) names those slots:
-- they stay unread and count as unknown ('?'); the readable ones still show.
-- settings.cleanseOnly (H-NEW-4 residual): only debuffs Mend Pet can remove, from the first CLEANSE_SCAN slots.
local CLEANSE_SCAN=16
function P.SelectAuras(getter,settings,out,hiddenAt)
    out=out or {}
    local n,unknown,overflow=0,false,false
    for f=1,2 do
        local filter=FILTERS[f]
        local wanted=filter=='HARMFUL' and settings.debuffs or filter=='HELPFUL' and settings.buffs
        local only=filter=='HARMFUL' and settings.cleanseOnly
        if wanted then
            for index=1,only and CLEANSE_SCAN or settings.count+1 do
                if hiddenAt and Read(hiddenAt,'pet',index,filter)~=false then unknown=true
                else
                    local aura,ok=Read(getter,'pet',index,filter)
                    if not ok or aura~=nil and not Tab(aura) then unknown=true;break end
                    if not aura then break end
                    if not only or Str(aura.dispelName) and cleanse[aura.dispelName] then
                        if n>=settings.count then overflow=true;break end
                        n=n+1
                        local item=slots[n];if not item then item={};slots[n]=item end
                        item.data,item.harmful=aura,filter=='HARMFUL'
                        out[n]=item
                    end
                end
            end
        end
    end
    for i=n+1,#out do out[i]=nil end
    return out,unknown,overflow
end
local function Font(fs,size)
    local path=Read(EUI.GetFontPath,'extras');fs:SetFont(Str(path) and path or 'Fonts\\FRIZQT__.TTF',size,'OUTLINE')
end
local function Border(f)
    return Read(EUI.MakeBorder,f,0,0,0,1)
end
local function PaintBorder(border,r,g,b)
    if border and border.SetColor then border:SetColor(r,g,b,1) end
end
local function Usable(f) return Plain(f) and (type(f)=='table' or type(f)=='userdata') and type(f.SetPoint)=='function' end
local function Parent()
    local p=host and Read(host.GetParent,host)
    if not Usable(p) then return host end
    -- Ellesmere parents the health bar to a clip container (SetClipsChildren) the size of the frame,
    -- and our icons and bars sit outside the frame: on that container they were clipped away (the
    -- Pet XP Bar showed no XP or points, player report 2026-10-07). They go on the frame that owns it.
    if Read(p.DoesClipChildren,p)==true then
        local frame=Read(p.GetParent,p)
        if Usable(frame) then return frame end
    end
    return p
end
-- Stance letter | XP text | training points on one bar, never overlapping (F1R-03, player crop
-- 2026-10-09: "Pet XP: 130 / 6..." under "TP 103", the stance letter crowding the start). The letter
-- keeps the left edge and the points the right; the text is centred in the room between them, drops its
-- "Pet XP: " prefix when the full label does not fit, then shows the percent (F1.14g), and past that the
-- client cuts it with an ellipsis (one line at a fixed width). The live bar and the Pet page preview both lay out through here.
local XP_PAD,XP_GAP=2,3
function P.OneLine(fs)
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    if fs.SetMaxLines then fs:SetMaxLines(1) end
    if fs.SetJustifyH then fs:SetJustifyH('CENTER') end
end
local function TextWidth(fs)
    if not fs then return 0 end
    local text=Read(fs.GetText,fs)
    if not Str(text) or text=='' then return 0 end
    local w=Read(fs.GetUnboundedStringWidth,fs)
    if not Num(w) then w=Read(fs.GetStringWidth,fs) end
    return Num(w) and w>0 and w or 0
end
-- Ellesmere's XP bar percent (EUI_ActionBars_XPBar.lua:961-965): one decimal, whole without (89.6%, 50%).
local function XPPercent(cur,needed)
    local t=math.floor(cur/needed*1000+.5)
    if t%10==0 then return ('%d%%'):format(t/10) end
    return ('%.1f%%'):format(t/10)
end
-- bar: the XP bar; width: its width; full / short: the label and its numbers-only form; pct: the percent
-- shown when the numbers do not fit either (F1.14g, RU-01; nil for Capped or unknown), before the client's
-- ellipsis; style: the text kit's style for the XP text (its X / Y offsets). Returns the left edge, the
-- room and the right edge.
function P.LayoutXPText(bar,width,text,stance,badge,full,short,pct,style)
    local sw,bw=TextWidth(stance),TextWidth(badge)
    local left=XP_PAD+(sw>0 and sw+XP_GAP or 0)
    local right=XP_PAD+(bw>0 and bw+XP_GAP or 0)
    local room=math.max(1,(Num(width) and width or 0)-left-right)
    text:SetText(full)
    if short and TextWidth(text)>room then text:SetText(short) end
    if pct and TextWidth(text)>room then text:SetText(pct) end
    text:SetWidth(room)
    local x=style and Num(style.x) and style.x or 0
    local y=style and Num(style.y) and style.y or 0
    text:ClearAllPoints();text:SetPoint('CENTER',bar,'CENTER',(left-right)/2+x,y)
    return left,room,right
end
local function XPStyle(s) return s and NS.EllesmereTextStyle and NS.EllesmereTextStyle(s,'xp',9) or nil end
local function BarWidth(bar) local w=Read(bar.GetWidth,bar);return Num(w) and w or 0 end
local function Build()
    if not root then
        root=CreateFrame('Frame',nil,Parent());root:SetFrameStrata('MEDIUM');root:EnableMouse(false)
        status=root:CreateFontString(nil,'OVERLAY');Font(status,10);status:SetPoint('LEFT',root,'RIGHT',3,0)
    end
    for i=#cells+1,cfg.auras and cfg.count or #cells do
        local b=CreateFrame('Frame',nil,root);b:EnableMouse(false)
        b.icon=b:CreateTexture(nil,'ARTWORK');b.icon:SetAllPoints(b);b.icon:SetTexCoord(.08,.92,.08,.92)
        b.border=Border(b)
        b.count=b:CreateFontString(nil,'OVERLAY');Font(b.count,10);b.count:SetPoint('BOTTOMRIGHT',b,'BOTTOMRIGHT',0,0)
        b.cooldown=CreateFrame('Cooldown',nil,b,'CooldownFrameTemplate');b.cooldown:SetAllPoints(b)
        if b.SetMouseMotionEnabled then b:SetMouseMotionEnabled(true) end
        if b.SetMouseClickEnabled then b:SetMouseClickEnabled(false) end
        b:SetScript('OnEnter',function(self)
            self.hovered=true
            if enabled and cfg.auras and self.tooltip and EUI.ShowWidgetTooltip then EUI.ShowWidgetTooltip(self,self.tooltip) end
        end)
        b:SetScript('OnLeave',function(self) self.hovered=false;if EUI.HideWidgetTooltip then EUI.HideWidgetTooltip() end end)
        cells[i]=b
    end
    if cfg.xp and not xp then
        xp=CreateFrame('StatusBar',nil,Parent());xp:SetStatusBarTexture('Interface\\Buttons\\WHITE8X8');xp:SetMinMaxValues(0,1)
        xp:SetStatusBarColor(P.Color('xp'));xp.border=Border(xp)
        xp.text=xp:CreateFontString(nil,'OVERLAY');Font(xp.text,9);xp.text:SetPoint('CENTER',xp,'CENTER');P.OneLine(xp.text)
        -- Unspent training points (gold) and the pet's stance letter, on the bar itself.
        xp.badge=xp:CreateFontString(nil,'OVERLAY');Font(xp.badge,9);xp.badge:SetPoint('RIGHT',xp,'RIGHT',-2,0)
        xp.stance=xp:CreateFontString(nil,'OVERLAY');Font(xp.stance,9);xp.stance:SetPoint('LEFT',xp,'LEFT',2,0)
        xp:EnableMouse(false)
        if xp.SetMouseMotionEnabled then xp:SetMouseMotionEnabled(true) end
        if xp.SetMouseClickEnabled then xp:SetMouseClickEnabled(false) end
        xp:SetScript('OnEnter',function(self) if enabled and cfg.xp and self.tooltip and EUI.ShowWidgetTooltip then EUI.ShowWidgetTooltip(self,self.tooltip) end end)
        xp:SetScript('OnLeave',function() if EUI.HideWidgetTooltip then EUI.HideWidgetTooltip() end end)
    end
    if cfg.target and not target then
        target=CreateFrame('Button','FHKEllesmerePetTarget',Parent(),'SecureActionButtonTemplate')
        target:SetAttribute('type','target');target:SetAttribute('unit','pettarget');target:RegisterForClicks('AnyUp');target:SetAttribute('useOnKeyDown',false) -- F1R-13: act on the release (AspectBar.lua)
        target:SetAlpha(0) -- clear until PaintTarget sees a pet target (F4.BUG-SAMPLEMOB)
        target.border=Border(target)
        target.health=CreateFrame('StatusBar',nil,target);target.health:SetAllPoints(target);target.health:SetStatusBarTexture('Interface\\Buttons\\WHITE8X8')
        target.health:SetMinMaxValues(0,1);target.health:SetStatusBarColor(P.Color('target'))
        -- Background behind the fill (bar kit), clear by default.
        target.health.bg=target.health:CreateTexture(nil,'BACKGROUND');target.health.bg:SetAllPoints(target.health)
        if target.health.bg.SetColorTexture then target.health.bg:SetColorTexture(0,0,0,0) end
        target.name=target:CreateFontString(nil,'OVERLAY');Font(target.name,10);target.name:SetPoint('BOTTOMLEFT',target,'TOPLEFT',0,2)
        target.name:SetJustifyH('LEFT');target.name:SetWordWrap(false)
        target.value=target:CreateFontString(nil,'OVERLAY');Font(target.value,9);target.value:SetPoint('CENTER',target,'CENTER')
    end
    -- The fill sits one level under the button, so the button's pushed / highlight art draws over it.
    if target and target.health and target.GetFrameLevel and target.health.SetFrameLevel then
        local lvl=Read(target.GetFrameLevel,target)
        if Num(lvl) and lvl>0 then target.health:SetFrameLevel(lvl-1) end
    end
end
-- F1.14i (R14S-05): a frame's effective scale; nil when the frame or the method is missing (mock-safe).
local function EffScale(f)
    if not Usable(f) then return nil end
    local v=Read(f.GetEffectiveScale,f)
    return Num(v) and v>0 and v or nil
end
-- G-NEW-14 placement (out of combat only; callers check). Attached: today's anchors on the pet frame. Free: on
-- UIParent at its spot, scaled to the pet frame so its size does not change (scope 5.3); every layout re-reads
-- the ratio and re-anchors at the saved spot, so a pet frame or UI scale change never moves it.
local function Ratio()
    local pe,ue=EffScale(Parent()),EffScale(_G.UIParent)
    return (pe and ue) and pe/ue or 1
end
-- Where a frame sits now, as an Unlock Mode spot; nil when a value is missing or secret (it stays attached).
local function FreeSpot(f)
    local ui=_G.UIParent
    if not (Usable(f) and Usable(ui)) then return nil end
    local x,ok,y=Read(f.GetCenter,f)
    local cx,ok2,cy=Read(ui.GetCenter,ui)
    local fe,ue=EffScale(f),EffScale(ui)
    if not (ok and ok2 and Num(x) and Num(y) and Num(cx) and Num(cy) and fe and ue) then return nil end
    return {point='CENTER',relPoint='CENTER',x=x*fe/ue-cx,y=y*fe/ue-cy}
end
local function AttachAt(f,which,parent)
    f:SetParent(parent);if f.SetScale then f:SetScale(1) end;f:ClearAllPoints()
    if which=='auras' then f:SetPoint('TOPLEFT',host,'BOTTOMLEFT',0,cfg.auraY)
    elseif which=='target' then f:SetPoint('LEFT',host,'RIGHT',cfg.targetGap,0)
    -- An attached XP bar sits under an attached aura row, else under the pet frame (scope 5.2).
    else f:SetPoint('TOPLEFT',cfg.auras and not Spot(cfg.auraPos) and root or host,'BOTTOMLEFT',0,cfg.xpY) end
end
local function PlaceOne(f,which,parent,ratio)
    local k=POS[which]
    local p=cfg[k]
    if p~=nil and not Spot(p) then
        -- None just chosen: the spot is where it sits attached, so nothing moves (scope 5.1).
        AttachAt(f,which,parent)
        p=FreeSpot(f)
        if not p then return end
        cfg[k]=p;NS.EllesmerePetElementSettings()[k]=p
    end
    if not p then return AttachAt(f,which,parent) end
    f:SetParent(_G.UIParent);if f.SetScale then f:SetScale(ratio) end
    f:ClearAllPoints();f:SetPoint(p.point,_G.UIParent,p.relPoint,p.x/ratio,p.y/ratio)
end
local function Place()
    local parent,ratio=Parent(),Ratio()
    PlaceOne(root,'auras',parent,ratio)
    if target then PlaceOne(target,'target',parent,ratio) end
    if xp then PlaceOne(xp,'xp',parent,ratio) end
end
-- Unlock Mode (Tier A: EllesmereUI:RegisterUnlockElements, as PetFood.lua and CoreLootReminder.lua). Attached is
-- Ellesmere's anchored state: a position-locked mover (keepMoverWhenAnchored). No Ellesmere links to or from our
-- elements (noAnchorTo, noAnchorTarget, noSizeMatchTarget), so our saved spot is their only position (G14-2).
local function Apply()
    if not (enabled and host and cfg and root) then return end
    if OOC() then Place() else pending=true;NS.AfterCombat(KEY,NS.SyncEllesmerePetElements) end
end
local UNLOCK={{'auras','ForeverPetAuras','Pet Auras',642},{'target','ForeverPetTarget','Pet Target',643},{'xp','ForeverPetXP','Pet XP Bar',644}}
local function ElementFrame(which) if which=='auras' then return root elseif which=='target' then return target end return xp end
local function ElementSize(which)
    if not cfg then return 1,1 end
    if which=='auras' then return math.max(1,cfg.count*(cfg.size+2)-2),cfg.size end
    if which=='target' then return cfg.targetWidth,cfg.targetHeight end
    local w=host and Read(host.GetWidth,host)
    return Num(w) and w>0 and w or 160,cfg.xpHeight
end
local function Register()
    if registered or not (EUI.MakeUnlockElement and EUI.RegisterUnlockElements) then return end
    registered=true
    local list={}
    for i,u in ipairs(UNLOCK) do
        local which,k=u[1],POS[u[1]]
        list[i]=EUI.MakeUnlockElement({key=u[2],label=u[3],group='Unit Frames',order=u[4],
            getFrame=function() return ElementFrame(which) end,
            getSize=function() return ElementSize(which) end,
            isHidden=function() return not (enabled and host and cfg and cfg[which] and ElementFrame(which)) and true or false end,
            isAnchored=function() return not (cfg and Spot(cfg[k])) end,
            keepMoverWhenAnchored=true,noResize=true,noAnchorTo=true,noAnchorTarget=true,noSizeMatchTarget=true,
            savePos=function(_,point,relPoint,x,y)
                local s=NS.EllesmerePetElementSettings()
                if s[k]==nil then return end -- attached: the Pet Frame owns its place (P7)
                local p={point=point,relPoint=relPoint,x=x,y=y}
                if not Spot(p) then return end
                s[k]=p;if cfg then cfg[k]=p end
                Apply()
            end,
            loadPos=function() return cfg and Spot(cfg[k]) or nil end,
            -- Unlock Mode's reset on a free mover re-attaches it (scope 5.1).
            clearPos=function() NS.EllesmerePetElementSettings()[k]=nil;if cfg then cfg[k]=nil end;Apply() end,
            applyPos=Apply})
    end
    EUI:RegisterUnlockElements(list,'ForeverRefinements') -- our movers: never in a suite module's layout export (SC-3)
end
local function TargetSample()
    if type(UnregisterUnitWatch)=='function' then UnregisterUnitWatch(target) end
    -- G-NEW-14 Decision: the sample takes no clicks, nor while its restore waits for combat to end.
    target:EnableMouse(false);target:Show();sampleTarget=true
end
-- F4.BUG-SAMPLEMOB (player screenshot 2026-10-17: "Sample Mob" 62% by the pet frame, no preview open): the end of a
-- Pet Target sample, before any layout. Layout raised at its text style (Bootstrap.lua:1656 on 70425, fixed in
-- 7f96619) after the sample flags were cleared and before the unit watch came back, so the sample stayed in the
-- world. Now the sample text and fill go and the button goes clear at once (plain writes, safe in combat); out of
-- lockdown its clicks and unit watch come back here, else the caller queues the restore (NS.AfterCombat).
local function TargetSampleOff()
    if not target then sampleTarget=false;return end
    target:SetAlpha(0);target.name:SetText('');target.value:SetText('');target.health:SetValue(0)
    if not OOC() then return end
    sampleTarget=false
    target:EnableMouse(true)
    if enabled and cfg and cfg.target and type(RegisterUnitWatch)=='function' then RegisterUnitWatch(target)
    else
        if type(UnregisterUnitWatch)=='function' then UnregisterUnitWatch(target) end
        target:Hide()
    end
end
local function Layout()
    if not host or not cfg then pending=true;return end
    if not OOC() then pending=true;NS.AfterCombat(KEY,NS.SyncEllesmerePetElements);return end
    Build()
    root:SetSize(cfg.count*(cfg.size+2)-2,cfg.size)
    -- The Pet Target's own state first (F4.BUG-SAMPLEMOB): its unit watch is back before any styling that could raise.
    if target then
        target:SetSize(cfg.targetWidth,cfg.targetHeight)
        target.name:SetWidth(cfg.targetWidth)
        target:EnableMouse(true) -- back from an Unlock Mode or eye sample
        if cfg.target and type(RegisterUnitWatch)=='function' then RegisterUnitWatch(target)
        else
            if type(UnregisterUnitWatch)=='function' then UnregisterUnitWatch(target) end
            target:Hide()
        end
    end
    local style=NS.EllesmereIconStyle and NS.EllesmereIconStyle(cfg)
    for i,b in ipairs(cells) do
        b:ClearAllPoints();b:SetPoint('TOPLEFT',root,'TOPLEFT',(i-1)*(cfg.size+2),0);b:SetSize(cfg.size,cfg.size)
        if style and NS.ApplyEllesmereIconStyle then NS.ApplyEllesmereIconStyle(b,style) end
    end
    P.ApplyBarStyle()
    -- Text style kit (polish round 2026-10-06): aura stacks, XP text, target name and health.
    if NS.ApplyEllesmereTextStyle then local cs=NS.EllesmereTextStyle(cfg,'count',10)
        for _,b in ipairs(cells) do NS.ApplyEllesmereTextStyle(b.count,cs) end
        if xp then NS.ApplyEllesmereTextStyle(xp.text,NS.EllesmereTextStyle(cfg,'xp',9)) end
        if target then NS.ApplyEllesmereTextStyle(target.name,NS.EllesmereTextStyle(cfg,'targetName',10));NS.ApplyEllesmereTextStyle(target.value,NS.EllesmereTextStyle(cfg,'targetValue',9)) end
        if xp and xp.stance then NS.ApplyEllesmereTextStyle(xp.stance,NS.EllesmereTextStyle(cfg,'stance',9));NS.ApplyEllesmereTextStyle(xp.badge,NS.EllesmereTextStyle(cfg,'badge',9)) end
    end
    -- Pushed / Highlight Type on the Pet Target button (it targets the mob; default Match Action Bars).
    if target and NS.ApplyEllesmereButtonFeel then NS.ApplyEllesmereButtonFeel(target,cfg) end
    for _,b in ipairs(cells) do b.glowSig=nil end
    if xp then
        local width=Read(host.GetWidth,host);xp:SetSize(Num(width) and width>0 and width or 160,cfg.xpHeight)
        if cfg.xp then xp:Show() else xp:Hide() end
    end
    Place()
    -- A sample still showing keeps its Pet Target sample across a layout (out of combat here).
    if sampleTarget and target and cfg.target then TargetSample() end
    root:Show()
    Register()
end
-- Cleanse Glow: a debuff Mend Pet can remove (hunter talent), on its icon.
local function Glow(b,on)
    local sig=on and 'on' or 'off'
    if b.glowSig==sig or not NS.ApplyEllesmereGlow then return end
    b.glowSig=sig;NS.ApplyEllesmereGlow(b,cfg,'cleanseGlow',cfg.size,cfg.size,on,'icon')
end
function P.PaintAuras()
    if not root then return end
    local alive=PetAlive() or Previewing()
    root:SetAlpha(enabled and cfg.auras and alive and cfg.auraAlpha or 0)
    local now=Read(_G.GetTime);now=Num(now) and now or 0
    for i,b in ipairs(cells) do
        local item=cfg.auras and alive and auraCache[i]
        -- 2026-10-11 (player: a "?" square by the pet frame in combat, "it should just show nothing"): an icon
        -- that reads secret goes straight to the texture setter (SetTexture takes secret arguments; the client
        -- draws it); a missing icon leaves the slot empty. Never the question mark.
        local icon=item and item.data.icon
        if item and not (not Plain(icon) or Num(icon) or Str(icon)) then item=nil end
        b:SetAlpha(item and 1 or 0)
        if item then
            local a=item.data
            b.icon:SetTexture(icon)
            local stacks=Num(a.applications) and a.applications>1 and tostring(a.applications) or ''
            b.count:SetText(stacks)
            local dispellable=item.harmful and cfg.dispel and (canCleanse or item.sample) and Str(a.dispelName) and cleanse[a.dispelName]
            b.tooltip=(Str(a.name) and a.name or '?')..(dispellable and '\nMend Pet may cleanse this effect.' or '')
            if b.hovered and EUI.ShowWidgetTooltip then EUI.ShowWidgetTooltip(b,b.tooltip) end
            if dispellable then PaintBorder(b.border,P.Color('cleanse'))
            elseif item.harmful then PaintBorder(b.border,P.Color('harm'))
            else PaintBorder(b.border,0,0,0) end
            Glow(b,dispellable and true or false)
            if Num(a.duration) and a.duration>0 and Num(a.expirationTime) and a.expirationTime>now then
                b.cooldown:SetCooldown(a.expirationTime-a.duration,a.duration)
            else b.cooldown:Clear() end
        else
            Glow(b,false)
            b.tooltip=nil;b.cooldown:Clear();b.count:SetText('')
            if b.hovered and EUI.HideWidgetTooltip then EUI.HideWidgetTooltip() end
        end
    end
end
local function ClearAuras() for i=#auraCache,1,-1 do auraCache[i]=nil end end
function P.RefreshAuras()
    ClearAuras()
    if Previewing() then
        local n=0
        for _,a in ipairs(P.SAMPLE_AURAS) do
            if n<cfg.count and SampleKept(a,nativeBuffs,nativeDebuffs,cfg.dispel) then n=n+1;auraCache[n]=a end
        end
        P.PaintAuras();return
    end
    if cfg.auras and PetAlive() then
        local _,unknown,overflow=P.SelectAuras(C_UnitAuras and C_UnitAuras.GetAuraDataByIndex,Groups(),auraCache,C_Secrets and C_Secrets.ShouldUnitAuraIndexBeSecret)
        -- 2026-10-11 (player: "still question mark under pet target"): a hidden aura is quiet, not a "?" (state on the
        -- element, never puzzle text); the readable auras still show.
        status:SetText(overflow and '+' or '')
    elseif status then status:SetText('') end
    P.PaintAuras()
end
local SetBar -- the bar kit's smooth value setter (defined with the bar style below)
local function PollTarget() P.PaintTarget() end
function P.PaintTarget()
    if not target then return end
    -- Only a sampled Pet Target (unit watch off, out of combat) paints the sample (G-NEW-14 s3).
    if Previewing() and sampleTarget then
        target:SetAlpha(enabled and cfg.target and cfg.targetAlpha or 0)
        target.name:SetText('Sample Mob');target.health:SetValue(.62);target.value:SetText('62%')
        return
    end
    local visible=enabled and cfg.target and PetAlive() and Read(_G.UnitExists,'pettarget')==true
    target:SetAlpha(visible and cfg.targetAlpha or 0)
    -- The client sends no unit events for compound tokens like pettarget (review AP4): poll its
    -- health four times a second on the kit's shared 0.25 s ticker, only while there is a pet with a
    -- target (review R2-18).
    if visible then NS.Driver(TARGET_JOB,PollTarget,.25) else NS.Driver(TARGET_JOB,nil) end
    if not visible then return end
    -- The name and health can be secret (in combat, and the player's own units even out of combat): a secret
    -- goes straight to the setter, which the engine draws; Lua never compares or does arithmetic on it.
    local name=Read(_G.UnitName,'pettarget')
    if Str(name) then target.name:SetText(name)
    else
        local raw=RawRead(_G.UnitName,'pettarget')
        if not Plain(raw) then target.name:SetText(raw) else target.name:SetText('') end -- unknown is quiet (player 2026-10-11)
    end
    local hp,max=Read(_G.UnitHealth,'pettarget'),Read(_G.UnitHealthMax,'pettarget')
    if Num(hp) and hp>=0 and Num(max) and max>0 then
        local pct=math.max(0,math.min(1,hp/max))
        SetBar(target.health,pct);target.value:SetText(math.floor(pct*100+.5)..'%')
    else
        local pct=RawRead(_G.UnitHealthPercent,'pettarget',true)
        local scale=_G.CurveConstants and _G.CurveConstants.ScaleTo100
        local text=scale and RawRead(_G.UnitHealthPercent,'pettarget',true,scale)
        if not Plain(pct) then target.health:SetValue(pct) else SetBar(target.health,0) end
        if not Plain(text) then target.value:SetFormattedText('%.0f%%',text)
        elseif Num(text) then target.value:SetText(math.floor(text+.5)..'%')
        else target.value:SetText('') end -- unknown is quiet (player 2026-10-11)
    end
end
-- Forever brought Aggressive back beside Assist (coverage audit W14): two letters keep them apart.
local STANCE={PET_MODE_ASSIST={'As','Assist'},PET_MODE_AGGRESSIVE={'Ag','Aggressive'},PET_MODE_DEFENSIVEASSIST={'D','Defensive'},
    PET_MODE_DEFENSIVE={'D','Defensive'},PET_MODE_PASSIVE={'P','Passive'}}
local ABILITIES,AUTO={},{} -- reused by PaintXP (F1R-04): names, and 1 autocast on, 2 off, 3 not allowed
-- F4.RR-04 (readiness F1.14 PERF RP-4): the XP tooltip is built only when what it shows changes. tip holds the
-- values it was last built from; PaintXP reads the same values each paint and compares (no string while steady).
local tip={names={},auto={},n=0}
local AUTO_TEXT={' (auto)',' (auto off)',''}
local function TipStale(label,petLevel,myLevel,loyalty,total,used,st,n)
    if xp.tooltip==nil or tip.label~=label or tip.petLevel~=petLevel or tip.myLevel~=myLevel or tip.loyalty~=loyalty or
        tip.total~=total or tip.used~=used or tip.st~=st or tip.n~=n then return true end
    for i=1,n do if tip.names[i]~=ABILITIES[i] or tip.auto[i]~=AUTO[i] then return true end end
    return false
end
local function BuildTip(label,petLevel,myLevel,loyalty,total,used,st,n)
    tip.label,tip.petLevel,tip.myLevel,tip.loyalty,tip.total,tip.used,tip.st,tip.n=label,petLevel,myLevel,loyalty,total,used,st,n
    local parts=tip.parts or {};tip.parts=parts
    for i=1,n do
        tip.names[i],tip.auto[i]=ABILITIES[i],AUTO[i]
        parts[i]=ABILITIES[i]..AUTO_TEXT[AUTO[i]]
    end
    -- Pet level against yours (review H6), public levels only.
    local levelLine=''
    if petLevel and myLevel and petLevel>0 and myLevel>0 then
        local behind=myLevel-petLevel
        levelLine='\nLevel: '..petLevel..(behind>0 and (' ('..behind..' below you)') or '')
    end
    local training=total and ('Training: '..(total-used)..' available ('..used..' used / '..total..' total)') or 'Training: ?'
    xp.tooltip=label..levelLine..(loyalty and ('\nLoyalty: '..loyalty) or '')..'\n'..training..
        (st and ('\nStance: '..st[2]) or '')..(n>0 and ('\nAbilities: '..table.concat(parts,', ',1,n)) or '')
end
function P.PaintXP()
    if not xp then return end
    if Previewing() then
        xp:SetAlpha(enabled and cfg.xp and cfg.xpAlpha or 0)
        xp:SetValue(.6)
        if xp.badge then xp.badge:SetText('TP 5') end
        if xp.stance then xp.stance:SetText('As') end
        P.LayoutXPText(xp,BarWidth(xp),xp.text,xp.stance,xp.badge,'Pet XP: 14250 / 28500','14250 / 28500','50%',XPStyle(cfg))
        return
    end
    local visible=enabled and cfg.xp and PetAlive()
    -- Dim in Combat (G-NEW-23): the bar's own opacity times the combat factor (1 while that is off).
    xp:SetAlpha(visible and cfg.xpAlpha*(NS.CombatDimFactor and NS.CombatDimFactor('petXP') or 1) or 0)
    if not visible then xp.tooltip=nil;return end
    local cur,_,needed=Read(_G.GetPetExperience)
    local label,short,pct='Pet XP: ?','?',nil
    if Num(cur) and cur>=0 and Num(needed) and needed>0 then
        SetBar(xp,math.max(0,math.min(1,cur/needed)));short=cur..' / '..needed;label='Pet XP: '..short;pct=XPPercent(cur,needed)
    elseif Num(needed) and needed==0 then SetBar(xp,1);label,short='Pet XP: Capped','Capped'
    else SetBar(xp,0) end
    local total,_,used=Read(C_PetInfo and C_PetInfo.GetPetTrainingPoints)
    local free
    if Num(total) and Num(used) and used>=0 and total>=used then free=total-used else total,used=nil,nil end
    if xp.badge then xp.badge:SetText(free and free>0 and ('TP '..free) or '');if xp.badge.SetTextColor then local c=NS.Colours and NS.Colours.caution or {1,.82,0};xp.badge:SetTextColor(c[1],c[2],c[3]) end end
    -- Pet bar: stance (Assist / Defensive / Passive) and abilities with their autocast state.
    local stance,n=nil,0
    for i=1,(_G.NUM_PET_ACTION_SLOTS or 10) do
        local ok,name,_,isToken,isActive,allowed,auto=false
        if type(_G.GetPetActionInfo)=='function' then ok,name,_,isToken,isActive,allowed,auto=pcall(_G.GetPetActionInfo,i) end
        if not (ok and Plain(isToken) and Plain(isActive) and Plain(allowed) and Plain(auto)) then name=nil end
        if Str(name) then
            if isToken then
                if isActive and name:find('^PET_MODE_') then stance=name end
            else n=n+1;ABILITIES[n]=name;AUTO[n]=not allowed and 3 or auto and 1 or 2 end
        end
    end
    local st=stance and STANCE[stance]
    if xp.stance then
        xp.stance:SetText(st and st[1] or '')
        if xp.stance.SetTextColor then
            if stance=='PET_MODE_PASSIVE' then local c=NS.Colours and NS.Colours.danger or {1,.3,.25};xp.stance:SetTextColor(c[1],c[2],c[3]) else xp.stance:SetTextColor(P.Color('stance')) end
        end
    end
    -- The text goes in last: its room depends on the letter and the points (F1R-03).
    P.LayoutXPText(xp,BarWidth(xp),xp.text,xp.stance,xp.badge,label,short,pct,XPStyle(cfg))
    local petLevel,myLevel=Read(_G.UnitLevel,'pet'),Read(_G.UnitLevel,'player')
    if not Num(petLevel) then petLevel=nil end
    if not Num(myLevel) then myLevel=nil end
    -- Loyalty level (H-16, F4.H7): C_PetInfo.GetPetLoyalty() (documented, MayReturnNothing), shown nowhere in
    -- Ellesmere; its happiness tooltip shows only the loyalty trend (A34 holds for the trend). Empty, missing or
    -- secret: no line. Probe F1R-23 (2026-10-09) read "Best Friend" out of combat.
    local loyalty=Read(C_PetInfo and C_PetInfo.GetPetLoyalty)
    if not (Str(loyalty) and loyalty~='') then loyalty=nil end
    if TipStale(label,petLevel,myLevel,loyalty,total,used,st,n) then BuildTip(label,petLevel,myLevel,loyalty,total,used,st,n) end
end
-- A Dim in Combat member (CoreElementOpacity.lua), listed for the pet classes only; a shown bar
-- repaints when its factor changes.
NS.CombatDimMembers=NS.CombatDimMembers or {}
NS.CombatDimMembers.petXP={label='Pet XP Bar',order=2,
    available=function() local ok,_,c=pcall(UnitClass,'player');return ok and (c=='HUNTER' or c=='WARLOCK') end,
    repaint=function() if enabled and xp then P.PaintXP() end end}
local function Flush()
    queued=false
    if not enabled or not host or not root then return end
    if dirtyNative then dirtyNative=false;if ReadNative() then dirtyAura=true end end
    if dirtyAura then dirtyAura=false;P.RefreshAuras() end
    if dirtyTarget then dirtyTarget=false;P.PaintTarget() end
    if dirtyXP then dirtyXP=false;P.PaintXP() end
end
-- One flush per burst of events, 0.05 s later; one shared function, so a burst allocates nothing.
local flushEpoch
local function FlushLater() if flushEpoch==epoch then Flush() end end
local function Queue(auras,petTarget,petXP)
    dirtyAura,dirtyTarget=dirtyAura or auras,dirtyTarget or petTarget
    dirtyXP=dirtyXP or petXP
    if queued or not enabled then return end
    queued=true;flushEpoch=epoch
    if C_Timer and C_Timer.After then C_Timer.After(.05,FlushLater) else Flush() end
end
-- H-NEW-4 edge: re-read the native sides once, a moment later (after Ellesmere's own handlers).
local function NativeEdge() if enabled and nativeOn then dirtyNative=true;Queue(false,false) end end
local function Observe(bar)
    if bar==host then return end
    host=bar
    if OOC() then Layout();RefreshTalent();Queue(true,true,true)
    else pending=true;NS.AfterCombat(KEY,NS.SyncEllesmerePetElements) end
end
function P.OnEvent(_,event,unit)
    if event=='PLAYER_LOGIN' then NS.SyncEllesmerePetElements();return end
    if event=='PLAYER_REGEN_ENABLED' and pending then NS.SyncEllesmerePetElements();return end
    if not enabled then return end
    -- H4AR-3: Ellesmere's Spec and Conditional Overrides rewrite its pet settings at these edges.
    if event=='PLAYER_REGEN_ENABLED' or event=='PLAYER_SPECIALIZATION_CHANGED' then NativeEdge()
    elseif event=='UNIT_AURA' then if unit=='pet' then Queue(true,false) end
    elseif event=='SPELLS_CHANGED' then RefreshTalent();Queue(true,false)
    elseif event=='UNIT_PET' then if unit=='player' then Queue(true,true,true) end
    elseif event=='UNIT_TARGET' then if unit=='pet' then Queue(false,true) end
    elseif event=='UNIT_FLAGS' and unit=='pet' then Queue(true,true,true)
    elseif event=='UNIT_PET_EXPERIENCE' or event=='UNIT_PET_TRAINING_POINTS' or event=='UNIT_LEVEL' or event=='PLAYER_LEVEL_UP' or event=='PET_UI_UPDATE' or event=='PET_BAR_UPDATE' then Queue(false,false,true)
    elseif event=='PLAYER_ENTERING_WORLD' then NS.SyncEllesmerePetElements()
    else Queue(false,true) end
end
-- G-NEW-14 Unlock Mode sample: while a session is open, the elements that are on show the eye's sample data
-- (held for the session) so they can be placed without a pet. The Pet Target is a secure button kept by its
-- unit watch: its sample (UnregisterUnitWatch, Show) happens only out of lockdown, and its restore (Layout:
-- RegisterUnitWatch, mouse on) runs at once out of lockdown, else after combat (NS.AfterCombat), whatever the
-- order of PLAYER_REGEN_DISABLED and lockdown (probe P-PU2). Combat ends the sample, since Ellesmere's combat
-- suspension does not end the session (EUI_UnlockMode.lua:59-60); combat's end brings it back.
local UNLOCK_KEY,LISTENER='petElements.unlock','FHKEllesmerePetElements'
local function SampleOn()
    if not (enabled and host and root and cfg) then return end
    previewUntil=math.huge;previewToken=previewToken+1
    if target and cfg.target and OOC() then TargetSample() end
    if xp and cfg.xp then xp:Show() end
    P.RefreshAuras();P.PaintTarget();P.PaintXP()
end
-- Ends any sample on the live elements with plain writes only, no layout (F4.BUG-SAMPLEMOB): the live state is
-- painted before anything that could raise. Returns whether the Pet Target was sampled.
local function ClearSample()
    local was=sampleTarget
    local had=previewUntil~=nil or was
    previewUntil=nil;previewToken=previewToken+1
    if was then TargetSampleOff() end
    if had and enabled and host and cfg then P.RefreshAuras();P.PaintTarget();P.PaintXP() end
    return was
end
local function SampleOff()
    if not previewUntil then return end
    local was=ClearSample()
    if not enabled or not host then sampleTarget=false;return end
    -- Out of lockdown ClearSample restored the Pet Target (no layout needed); in it, the restore waits for combat's end.
    if was and not OOC() then pending=true;NS.AfterCombat(KEY,NS.SyncEllesmerePetElements) end
end
local function OnRegen(event)
    if not session then return end
    if event=='PLAYER_REGEN_DISABLED' then SampleOff() elseif not previewUntil then SampleOn() end
end
local function OnUnlock(on)
    on=on==true
    if on==session then return end
    session=on
    if on then
        NS.On('PLAYER_REGEN_DISABLED',UNLOCK_KEY,OnRegen);NS.On('PLAYER_REGEN_ENABLED',UNLOCK_KEY,OnRegen)
        SampleOn()
    else
        NS.OffAll(UNLOCK_KEY)
        SampleOff()
    end
end
P.OnUnlock=OnUnlock
local function Listen(on)
    if on==listening then return end
    if on then
        if type(EUI.RegisterUnlockModeListener)~='function' then return end
        listening=true
        pcall(EUI.RegisterUnlockModeListener,EUI,LISTENER,OnUnlock) -- calls back at once while a session is open
    else
        listening=false;session=false;NS.OffAll(UNLOCK_KEY)
        if type(EUI.UnregisterUnlockModeListener)=='function' then pcall(EUI.UnregisterUnlockModeListener,EUI,LISTENER) end
    end
end
function NS.SyncEllesmerePetElements()
    if not OOC() then pending=true;NS.AfterCombat(KEY,NS.SyncEllesmerePetElements);return end
    -- A changed option ends the preview (an open Unlock Mode session brings its sample back below).
    ClearSample()
    epoch=epoch+1;pending=false;queued=false;dirtyAura,dirtyTarget,dirtyXP,dirtyNative=false,false,false,false
    Unsub()
    NS.Driver(TARGET_JOB,nil)
    local s=NS.EllesmerePetElementSettings()
    local _,_,class=Read(_G.UnitClass,'player')
    -- Warlock demons get auras and the target button; the XP bar (pet experience, loyalty,
    -- training points) is hunter only.
    enabled=class=='HUNTER' and (s.auras or s.target or s.xp) or class=='WARLOCK' and (s.auras or s.target) or false
    if not enabled then
        Listen(false)
        NS.ObserveEllesmerePetBar=nil
        -- The unit refinements stop listening for the pet bar too (F1.4: zero events while off).
        if NS.RecomputeEllesmereUnitRefinements then NS.RecomputeEllesmereUnitRefinements() end
        if root then root:Hide() end
        if xp then xp:Hide();xp.tooltip=nil end
        if target then
            if type(UnregisterUnitWatch)=='function' then UnregisterUnitWatch(target) end
            target:Hide()
        end
        ClearAuras()
        nativeOn=false;ReadNative()
        return
    end
    cfg={};for k,v in pairs(s) do cfg[k]=v end
    if class~='HUNTER' then cfg.xp=false;cfg.dispel=false end
    -- H-NEW-4: the native sides matter only while Pet Auras is on, on a tested release with native pet auras.
    nativeOn=cfg.auras and NativeModule()~=nil or false
    ReadNative()
    NS.ObserveEllesmerePetBar=Observe
    if not host and NS.SyncEllesmereUnitRefinements then NS.SyncEllesmereUnitRefinements()
    elseif NS.RecomputeEllesmereUnitRefinements then NS.RecomputeEllesmereUnitRefinements() end
    if host then Layout();RefreshTalent();P.RefreshAuras();P.PaintTarget();P.PaintXP();P.ApplyColors() end
    Sub('PLAYER_ENTERING_WORLD')
    Sub('UNIT_PET','player')
    if cfg.auras then Sub('UNIT_AURA','pet');Sub('SPELLS_CHANGED') end
    if nativeOn then
        -- H4AR-3 edges, plus the options panel closing (public RegisterOnHide, Tier A; registered once, it cannot be
        -- unregistered, so it returns early while the stand-down is off; its body runs in pcall, H4RR-2).
        Sub('PLAYER_REGEN_ENABLED');Sub('PLAYER_SPECIALIZATION_CHANGED','player')
        if not hideHooked and type(EUI.RegisterOnHide)=='function' then
            hideHooked=true
            pcall(EUI.RegisterOnHide,EUI,function() pcall(NativeEdge) end)
        end
    end
    if cfg.xp then
        Sub('UNIT_PET_EXPERIENCE','player')
        Sub('UNIT_PET_TRAINING_POINTS','player','pet')
        Sub('UNIT_LEVEL','pet')
        Sub('PLAYER_LEVEL_UP');Sub('PET_UI_UPDATE');Sub('PET_BAR_UPDATE')
    end
    if cfg.target then
        Sub('UNIT_TARGET','pet')
        Sub('UNIT_HEALTH','pettarget');Sub('UNIT_MAXHEALTH','pettarget');Sub('UNIT_NAME_UPDATE','pettarget')
        Sub('UNIT_FLAGS','pet','pettarget')
    else Sub('UNIT_FLAGS','pet')
    end
    local was=listening
    Listen(true)
    if was and session then SampleOn() end
end
-- The bar kit (Kit v2): today's look comes from the older keys (Border Size, Bar Texture) until the
-- kit's own rows are used; the background starts clear.
function P.BarDefaults(s,which)
    s=s or cfg or {}
    local tex=s[which..'Texture']
    return {borderSize=s[which..'Border'],texture=tex~=nil and tex or nil,bgColor={r=0,g=0,b=0},bgAlpha=0}
end
function P.BarStyle(s,which)
    s=s or cfg or {}
    local style=NS.EllesmereBarStyle and NS.EllesmereBarStyle(s[which..'Bar'],P.BarDefaults(s,which))
    return style
end
SetBar=function(bar,v) if NS.SetEllesmereBarValue then NS.SetEllesmereBarValue(bar,v) else bar:SetValue(v) end end
-- Border, border style, texture, background and smoothing of the two bars; safe in combat (no layout).
function P.ApplyBarStyle()
    if not cfg then return end
    if xp then
        xp:SetStatusBarTexture(P.TexturePath(cfg.xpTexture));xp:SetStatusBarColor(P.Color('xp'))
        local st=P.BarStyle(cfg,'xp')
        if st and NS.ApplyEllesmereBarStyle then NS.ApplyEllesmereBarStyle(xp,st,{border=xp.border})
        elseif NS.ApplyEllesmereIconStyle then NS.ApplyEllesmereIconStyle(xp,{border=cfg.xpBorder}) end
    end
    if target then
        if target.health then target.health:SetStatusBarTexture(P.TexturePath(cfg.targetTexture));target.health:SetStatusBarColor(P.Color('target')) end
        local st=P.BarStyle(cfg,'target')
        if st and NS.ApplyEllesmereBarStyle and target.health then NS.ApplyEllesmereBarStyle(target,st,{bar=target.health,border=target.border,bg=target.health.bg})
        elseif NS.ApplyEllesmereIconStyle then NS.ApplyEllesmereIconStyle(target,{border=cfg.targetBorder}) end
    end
end
-- Repaints the color choices in place (no layout, so it is safe in combat).
function P.ApplyColors()
    if xp then xp:SetStatusBarColor(P.Color('xp'));if cfg then P.PaintXP() end end
    if target and target.health then target.health:SetStatusBarColor(P.Color('target')) end
    if root and cfg then P.PaintAuras() end
end
-- The eye: three seconds of sample data on the live elements (out of combat; needs the pet frame).
function NS.PreviewEllesmerePetElements()
    if not enabled or not host or not root or not OOC() or session then return end -- an Unlock Mode session holds its own sample
    local now=Read(_G.GetTime)
    previewUntil=(Num(now) and now or 0)+3;previewToken=previewToken+1
    local token=previewToken
    if target and cfg.target then TargetSample() end
    if xp and cfg.xp then xp:Show() end
    P.RefreshAuras();P.PaintTarget();P.PaintXP()
    if C_Timer and C_Timer.After then C_Timer.After(3.05,function() if token==previewToken then NS.EndEllesmerePetElementsPreview() end end) end
end
-- /run FHKEllesmereNS.ExplainEllesmerePetXP(): what the live Pet XP Bar sees (player report 2026-10-07).
function NS.ExplainEllesmerePetXP()
    local function N(v) return type(v)=='number' and ('%.2f'):format(v) or tostring(v) end
    local cur,_,needed=Read(_G.GetPetExperience)
    local total,_,used=Read(C_PetInfo and C_PetInfo.GetPetTrainingPoints)
    print(('FHK pet XP: enabled %s, Pet XP Bar %s, pet alive %s, host %s, XP %s / %s, training %s used of %s'):format(
        tostring(enabled),tostring(cfg and cfg.xp),tostring(PetAlive()),tostring(host and host.GetName and host:GetName() or host),
        tostring(cur),tostring(needed),tostring(used),tostring(total)))
    if not xp then print('  no bar built yet');return end
    local ok,line=pcall(function()
        local point,rel,relPoint,x,y=xp:GetPoint(1)
        return ('  bar shown %s, on screen %s, alpha %s, size %sx%s, value %s, text "%s", badge "%s", stance "%s", anchor %s to %s %s %s %s'):format(
            tostring(xp:IsShown()),tostring(xp:IsVisible()),N(xp:GetAlpha()),N(xp:GetWidth()),N(xp:GetHeight()),N(xp:GetValue()),
            tostring(xp.text and xp.text:GetText()),tostring(xp.badge and xp.badge:GetText()),tostring(xp.stance and xp.stance:GetText()),
            tostring(point),tostring(rel and rel.GetName and rel:GetName() or rel),tostring(relPoint),N(x),N(y))
    end)
    print(ok and line or ('  (could not read: '..tostring(line)..')'))
end
function NS.EndEllesmerePetElementsPreview()
    if session then return end -- the session's sample ends with the session or at combat
    SampleOff()
end
-- Live page preview (Pet tab header; F1R-07, player screenshot 2026-10-09: the old header drew its own
-- strip that looked nothing like the pet frame in game, and its XP labels overlapped). It mocks what
-- you see (AGENTS P5): the pet frame at the size of Ellesmere's own (the public frame
-- EllesmereUIUnitFrames_Pet, 9.3.9 EUI_UnitFrames_Init.lua:1387, read with widget getters only; without
-- it, Ellesmere's pet defaults), its name and power bar, and our elements where they sit in game: the
-- aura row under the health bar, Pet Target beside it, the XP bar under the auras (or the health bar),
-- anchored as Layout anchors them, the XP text laid out by P.LayoutXPText. Only the elements that are
-- on show. Built once per header and repainted in place on every page refresh.
local function Shown(f,on) if on then f:Show() else f:Hide() end end
local PET_FRAME={width=101,health=25,power=6} -- Ellesmere 9.3.9 pet defaults: frameWidth, healthHeight, powerHeight
local function RGB(bar)
    if type(bar.GetStatusBarColor)~='function' then return nil end
    local ok,r,g,b=pcall(bar.GetStatusBarColor,bar)
    if ok and Num(r) and Num(g) and Num(b) then return r,g,b end
end
-- A bar's fill texture (a path or a file id), read with widget getters only; nil when none is readable.
local function BarTexture(bar)
    local tex=Read(bar.GetStatusBarTexture,bar)
    if not (type(tex)=='table' and type(tex.GetTexture)=='function') then return nil end
    local file=Read(tex.GetTexture,tex)
    if (Str(file) and file~='') or Num(file) then return file end
end
-- F4.RR-24 (readiness F1.14 RU-03): the look also gives the health bar's own width and its offset from the frame's
-- left edge (an attached portrait), whether the power bar sits above the health bar, and both fill textures. Every
-- read is a widget getter on the public frame (no hook, no `_` field); an unreadable value keeps the old shape.
local function PetFrameLook()
    local f=rawget(_G,'EllesmereUIUnitFrames_Pet')
    local look={fw=PET_FRAME.width,w=PET_FRAME.width,x=0,hh=PET_FRAME.health,ph=PET_FRAME.power,above=false}
    local hr,hg,hb,pr,pg,pb
    if Usable(f) then
        local fw=Read(f.GetWidth,f)
        if Num(fw) and fw>0 then look.fw,look.w=fw,fw end
        local health=f.Health
        if Usable(health) then
            local h=Read(health.GetHeight,health)
            if Num(h) and h>0 then look.hh=h end
            hr,hg,hb=RGB(health)
            local hw=Read(health.GetWidth,health)
            if Num(hw) and hw>0 and hw<=look.fw then look.w=hw end
            local fl,hl=Read(f.GetLeft,f),Read(health.GetLeft,health)
            if Num(fl) and Num(hl) and hl-fl>0 and hl-fl+look.w<=look.fw+.5 then look.x=hl-fl end
            look.htex=BarTexture(health)
        end
        local power=f.Power
        if Usable(power) then
            local p=Read(power.GetHeight,power)
            look.ph=Read(power.IsShown,power)==true and Num(p) and p>0 and p or 0
            pr,pg,pb=RGB(power)
            local pt=Read(power.GetTop,power)
            local ht=Usable(health) and Read(health.GetTop,health) or nil
            look.above=look.ph>0 and Num(pt) and Num(ht) and pt>ht or false
            look.ptex=BarTexture(power)
        end
    end
    local C=NS.Colours or {}
    if not (Num(hr) and Num(hg) and Num(hb)) then local c=C.reactionFriendly or {.2,.55,.22};hr,hg,hb=c[1],c[2],c[3] end
    if not (Num(pr) and Num(pg) and Num(pb)) then pr,pg,pb=.871,.42,.043 end -- Focus: Bootstrap's power fill DE6B0B
    return look,hr,hg,hb,pr,pg,pb
end
local pv -- the preview's frames: made once, then moved to whichever header Ellesmere hands the builder
local function PreviewFrames(header)
    if pv then
        -- RU-01 (readiness F1-B2): Ellesmere detaches a header's children before it rebuilds the header
        -- (EllesmereUI_Panel.lua, header rebuild), so the cached box can come back orphaned; reattach it
        -- (frames reused, none created) instead of drawing it behind the panel or in the world. F4.RR-04
        -- (readiness F1.14 PERF RP-5): a new header takes the same box too, so no old box is left behind.
        local box=pv.box
        if box and box.GetParent and box.SetParent and box:GetParent()~=header then box:SetParent(header) end
        pv.header=header
        return pv
    end
    local box=CreateFrame('Frame',nil,header)
    pv={header=header,box=box,cells={}}
    local pf=CreateFrame('Frame',nil,box);pv.frame=pf
    pf.bg=pf:CreateTexture(nil,'BACKGROUND');pf.bg:SetAllPoints(pf)
    if pf.bg.SetColorTexture then pf.bg:SetColorTexture(.067,.067,.067,.9) end -- Ellesmere's pet customBgColor
    pf.border=Border(pf)
    local health=CreateFrame('StatusBar',nil,pf);health:SetStatusBarTexture(FLAT);health:SetMinMaxValues(0,1);health:SetValue(.85)
    pv.health=health -- placed on every paint (F4.RR-24: the portrait offset, the power bar above)
    health.name=health:CreateFontString(nil,'OVERLAY');Font(health.name,12);health.name:SetPoint('LEFT',health,'LEFT',4,0)
    health.name:SetJustifyH('LEFT');if health.name.SetWordWrap then health.name:SetWordWrap(false) end
    local power=CreateFrame('StatusBar',nil,pf);power:SetStatusBarTexture(FLAT);power:SetMinMaxValues(0,1);power:SetValue(.7)
    pv.power=power
    local aur=CreateFrame('Frame',nil,box);pv.auras=aur
    for i,a in ipairs(P.SAMPLE_AURAS) do
        local b=CreateFrame('Frame',nil,aur)
        b.icon=b:CreateTexture(nil,'ARTWORK');b.icon:SetAllPoints(b);b.icon:SetTexture(a.data.icon);b.icon:SetTexCoord(.08,.92,.08,.92)
        b.border=Border(b)
        b.count=b:CreateFontString(nil,'OVERLAY');Font(b.count,10);b.count:SetPoint('BOTTOMRIGHT',b,'BOTTOMRIGHT',0,0)
        b.count:SetText(a.data.applications>1 and tostring(a.data.applications) or '')
        pv.cells[i]=b
    end
    local tb=CreateFrame('StatusBar',nil,box);tb:SetMinMaxValues(0,1);tb:SetValue(.62);tb.border=Border(tb);pv.target=tb
    tb.name=tb:CreateFontString(nil,'OVERLAY');Font(tb.name,10);tb.name:SetPoint('BOTTOMLEFT',tb,'TOPLEFT',0,2);tb.name:SetText('Sample Mob')
    tb.value=tb:CreateFontString(nil,'OVERLAY');Font(tb.value,9);tb.value:SetPoint('CENTER',tb,'CENTER');tb.value:SetText('62%')
    local xb=CreateFrame('StatusBar',nil,box);xb:SetMinMaxValues(0,1);xb:SetValue(.6);xb.border=Border(xb);pv.xp=xb
    xb.text=xb:CreateFontString(nil,'OVERLAY');Font(xb.text,9);xb.text:SetPoint('CENTER',xb,'CENTER');P.OneLine(xb.text)
    xb.badge=xb:CreateFontString(nil,'OVERLAY');Font(xb.badge,9);xb.badge:SetPoint('RIGHT',xb,'RIGHT',-2,0);xb.badge:SetText('TP 5')
    xb.stance=xb:CreateFontString(nil,'OVERLAY');Font(xb.stance,9);xb.stance:SetPoint('LEFT',xb,'LEFT',2,0);xb.stance:SetText('As')
    -- F1.14h (R14S-04): "Disabled" over the mock while our elements have no pet frame to attach to.
    local ov=CreateFrame('Frame',nil,box);ov:SetAllPoints(box);pv.disabled=ov
    local lvl=Read(box.GetFrameLevel,box)
    if Num(lvl) and ov.SetFrameLevel then ov:SetFrameLevel(lvl+10) end -- above every part (N4: made once)
    ov.bg=ov:CreateTexture(nil,'OVERLAY');ov.bg:SetAllPoints(ov)
    if ov.bg.SetColorTexture then ov.bg:SetColorTexture(0,0,0,.6) end -- Ellesmere's disabled overlay (UnitPreview_Options.lua:1480)
    ov.text=ov:CreateFontString(nil,'OVERLAY');Font(ov.text,11);ov.text:SetPoint('CENTER',ov,'CENTER',0,0)
    ov.text:SetText(type(EUI.L)=='function' and EUI.L('Disabled') or 'Disabled')
    return pv
end
local function PreviewText(fs,s,key,size)
    if NS.ApplyEllesmereTextStyle and NS.EllesmereTextStyle then NS.ApplyEllesmereTextStyle(fs,NS.EllesmereTextStyle(s,key,size)) end
end
local function PreviewBar(bar,s,which,colorKey,width,height,alpha)
    bar:SetSize(width,height);bar:SetStatusBarTexture(P.TexturePath(s[which..'Texture']));bar:SetStatusBarColor(P.Color(colorKey));bar:SetAlpha(alpha)
    local st=P.BarStyle(s,which)
    if st and NS.ApplyEllesmereBarStyle then NS.ApplyEllesmereBarStyle(bar,st,{border=bar.border})
    elseif NS.ApplyEllesmereIconStyle then NS.ApplyEllesmereIconStyle(bar,{border=s[which..'Border']}) end
end
-- Click-to-scroll (G-NEW-7 5.3): our elements lead to their rows, each text to its color row (then its
-- element). The pet frame mock is Ellesmere's look, so it has none.
local PREVIEW_MAP={petAuras={'PET AURAS AND TARGET','Pet Auras'},petTarget={'PET AURAS AND TARGET','Pet Target'},
    petTargetName={'PET AURAS AND TARGET','Pet Target Name Text Color','Pet Target'},
    petTargetHealth={'PET AURAS AND TARGET','Pet Target Health Text Color','Pet Target'},
    petXP={'PET AURAS AND TARGET','Pet XP Bar'},petStance={'PET AURAS AND TARGET','Pet Stance Text Color','Pet XP Bar'},
    petXPText={'PET AURAS AND TARGET','Pet XP Text Color','Pet XP Bar'},petPoints={'PET AURAS AND TARGET','Training Points Text Color','Pet XP Bar'}}
-- Optional, class-neutral provider slots (H-NEW-1 s5, F4.H1; H-57 adds the second): a class file may add
-- mock parts to this header, one per key. Empty by default, so the header is unchanged for every class
-- whose files set none. Parts sit left of the pet frame in registration order, 8 px apart.
--   NS.SetEllesmerePetPreviewPart(key, target, paint)   target: its PREVIEW_MAP entry;
--   paint(box, health) -> frame, width, height [, hitFrames]: made once per box, shown only when it should be.
--   hitFrames is an optional cached list of separately clickable parts, all leading to target. Its stable
--   indices identify each overlay; absent, the returned frame is the one click target.
local parts={}
function NS.SetEllesmerePetPreviewPart(key,target,paint)
    if type(key)~='string' or type(target)~='table' or type(paint)~='function' then return false end
    for _,p in ipairs(parts) do if p.key==key then p.target,p.paint=target,paint;return true end end
    parts[#parts+1]={key=key,target=target,paint=paint}
    return true
end
function NS.BuildEllesmerePetPreview(header,width)
    if type(header)~='table' or not header.CreateFontString then return 0 end
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then return 0 end
    local owner=NS.PreviewOwner and NS.PreviewOwner('pet','mock',PREVIEW_MAP)
    if owner then NS.PreviewPaintBegin(owner,header) end
    local s=NS.EllesmerePetElementSettings()
    local _,_,class=Read(_G.UnitClass,'player')
    local hunter=class=='HUNTER' or not Str(class)
    local v=PreviewFrames(header)
    local box,pf,health,power=v.box,v.frame,v.health,v.power
    -- The pet frame: Ellesmere's size, health fill, power bar and name. F4.RR-24: the health bar at its own width
    -- and portrait offset, the power bar above it when Ellesmere draws it there, both in Ellesmere's fill textures.
    local look,hr,hg,hb,pr,pg,pb=PetFrameLook()
    local w,hh,ph=look.w,look.hh,look.ph
    local pa=look.above and ph or 0 -- the power bar's height above the health bar
    pf:SetSize(look.fw,hh+ph);health:SetSize(w,hh);health:SetStatusBarColor(hr,hg,hb)
    health:ClearAllPoints();health:SetPoint('TOPLEFT',pf,'TOPLEFT',look.x,-pa)
    health:SetStatusBarTexture(look.htex or FLAT);power:SetStatusBarTexture(look.ptex or look.htex or FLAT)
    power:SetSize(w,math.max(1,ph));power:SetStatusBarColor(pr,pg,pb);Shown(power,ph>0)
    power:ClearAllPoints()
    if look.above then power:SetPoint('BOTTOMLEFT',health,'TOPLEFT',0,0) else power:SetPoint('TOPLEFT',health,'BOTTOMLEFT',0,0) end
    local name=Read(_G.UnitExists,'pet')==true and Read(_G.UnitName,'pet')
    health.name:SetText(Str(name) and name or 'Pet');health.name:SetWidth(math.max(1,w-8))
    -- Extents around the health bar's top left (x right, y down), as the live anchors place things: the frame
    -- reaches look.x to the left (the portrait) and pa above (the power bar).
    local minX,maxX,minY,maxY=-look.x,look.fw-look.x,-pa,hh+ph-pa
    local auraBottom=hh
    -- G-NEW-14 5.5: an element on Anchor To None is drawn detached under the attached group (placed below).
    local freeAuras,freeTarget=s.auras and s.auraPos~=nil,s.target and s.targetPos~=nil
    local n=math.min(s.count,#P.SAMPLE_AURAS)
    if s.auras then
        local top=hh-s.auraY
        v.auras:ClearAllPoints();v.auras:SetSize(n*(s.size+2)-2,s.size)
        if not freeAuras then v.auras:SetPoint('TOPLEFT',health,'BOTTOMLEFT',0,s.auraY) end
        v.auras:SetAlpha(s.auraAlpha)
        local style=NS.EllesmereIconStyle and NS.EllesmereIconStyle(s)
        -- H-NEW-4: a group Ellesmere's pet frame shows stands down here too (the hunter's cleanse residual stays).
        local nb,nd=P.NativeSides()
        local residual=nd and hunter and s.dispel and RefreshTalent()
        local j=0
        for i,b in ipairs(v.cells) do
            local a=P.SAMPLE_AURAS[i]
            local keep=j<n and SampleKept(a,nb,nd,residual)
            if keep then j=j+1 end
            b:ClearAllPoints();b:SetPoint('TOPLEFT',v.auras,'TOPLEFT',(j-1)*(s.size+2),0);b:SetSize(s.size,s.size)
            if style and NS.ApplyEllesmereIconStyle then NS.ApplyEllesmereIconStyle(b,style) end
            if a.harmful and hunter and s.dispel and a.data.dispelName then PaintBorder(b.border,P.Color('cleanse'))
            elseif a.harmful then PaintBorder(b.border,P.Color('harm')) else PaintBorder(b.border,0,0,0) end
            PreviewText(b.count,s,'count',10)
            Shown(b,keep)
        end
        if not freeAuras then
            auraBottom=top+s.size
            minY,maxY=math.min(minY,top),math.max(maxY,auraBottom)
            maxX=math.max(maxX,n*(s.size+2)-2)
        end
    end
    Shown(v.auras,s.auras and true or false)
    if s.target then
        local tb=v.target
        PreviewBar(tb,s,'target','target',s.targetWidth,s.targetHeight,s.targetAlpha)
        tb:ClearAllPoints()
        PreviewText(tb.name,s,'targetName',10);PreviewText(tb.value,s,'targetValue',9)
        tb.name:SetWidth(s.targetWidth)
        if not freeTarget then
            tb:SetPoint('LEFT',health,'RIGHT',s.targetGap,0)
            local top=hh/2-s.targetHeight/2
            minY,maxY=math.min(minY,top-14),math.max(maxY,top+s.targetHeight)
            maxX=math.max(maxX,w+s.targetGap+s.targetWidth)
        end
    end
    Shown(v.target,s.target and true or false)
    local xpOn=hunter and s.xp and true or false
    local freeXP=xpOn and s.xpPos~=nil
    -- An attached XP bar sits under an attached aura row, else under the pet frame (scope 5.2).
    local underAuras=s.auras and not freeAuras
    if xpOn then
        local xb=v.xp
        PreviewBar(xb,s,'xp','xp',w,s.xpHeight,s.xpAlpha)
        xb:ClearAllPoints()
        if not freeXP then xb:SetPoint('TOPLEFT',underAuras and v.auras or health,'BOTTOMLEFT',0,s.xpY) end
        PreviewText(xb.stance,s,'stance',9);PreviewText(xb.badge,s,'badge',9);PreviewText(xb.text,s,'xp',9)
        if xb.stance.SetTextColor then xb.stance:SetTextColor(P.Color('stance')) end
        if xb.badge.SetTextColor then local c=NS.Colours and NS.Colours.caution or {1,.82,0};xb.badge:SetTextColor(c[1],c[2],c[3]) end
        P.LayoutXPText(xb,w,xb.text,xb.stance,xb.badge,'Pet XP: 14250 / 28500','14250 / 28500','50%',XPStyle(s))
        if not freeXP then
            local top=(underAuras and auraBottom or hh)-s.xpY
            minY,maxY=math.min(minY,top),math.max(maxY,top+s.xpHeight)
        end
    end
    Shown(v.xp,xpOn)
    -- Free elements, under the attached group, left-aligned, 10 px apart, not touching the pet frame: the gap
    -- shows the state; the real spot is set in Unlock Mode (the existing parts re-anchored, none made).
    if freeAuras then
        local top=maxY+10
        v.auras:SetPoint('TOPLEFT',health,'TOPLEFT',0,-top)
        maxY=top+s.size;maxX=math.max(maxX,n*(s.size+2)-2)
    end
    if freeTarget then
        local top=maxY+10 -- the name sits above the bar
        v.target:SetPoint('TOPLEFT',health,'TOPLEFT',0,-(top+14))
        maxY=top+14+s.targetHeight;maxX=math.max(maxX,s.targetWidth)
    end
    if freeXP then
        local top=maxY+10
        v.xp:SetPoint('TOPLEFT',health,'TOPLEFT',0,-top)
        maxY=top+s.xpHeight
    end
    -- The providers' parts (H-NEW-1 s5, H-57): left of the pet frame, centred on the health bar, 8 px apart.
    local left=0
    for _,part in ipairs(parts) do
        PREVIEW_MAP[part.key]=part.target -- from the builder, never at file load (G-NEW-7 5.2 item 1)
        local ok,f,pw,ph,hits=pcall(part.paint,box,health)
        part.frame,part.hits=nil,nil
        if ok and Usable(f) then
            part.frame=f;part.hits=type(hits)=='table' and hits or nil
            if Read(f.IsShown,f)==true and Num(pw) and Num(ph) and pw>0 and ph>0 then
                f:ClearAllPoints();f:SetPoint('RIGHT',health,'LEFT',left-8,0)
                left=left-8-pw
                minX,minY,maxY=math.min(minX,left),math.min(minY,hh/2-ph/2),math.max(maxY,hh/2+ph/2)
            end
        end
    end
    -- The frame's top left sits where the extents put it; the whole mock is centred in the header, 12 px
    -- from its top (where centring put it), so a hint line under the header never overlaps it (G-NEW-7 5.5).
    pf:ClearAllPoints();pf:SetPoint('TOPLEFT',box,'TOPLEFT',-minX-look.x,minY+pa)
    local bw,bh=math.max(1,maxX-minX),math.max(1,maxY-minY)
    -- N3: the pet frame's own effective scale (Ellesmere's frame scale included), else UIParent's,
    -- over the header's; then shrink to fit the header width less 2*CONTENT_PAD (F_NATIVE_PATTERNS 1.3).
    local real=EffScale(rawget(_G,'EllesmereUIUnitFrames_Pet')) or EffScale(_G.UIParent)
    local here=EffScale(header)
    local scale=(real and here) and real/here or 1
    if Num(width) and width>90 and bw*scale>width-90 then scale=(width-90)/bw end
    if type(box.SetScale)=='function' then box:SetScale(scale) end
    box:SetSize(bw,bh);box:ClearAllPoints();box:SetPoint('TOP',header,'TOP',0,-12);box:Show() -- G-NEW-7 5.5: top-anchored so the hint line never overlaps
    Shown(v.disabled,not host) -- F1.14h: the same predicate as the page note ('Attached To Pet Frame')
    if owner then
        NS.PreviewHit(owner,v.auras,'petAuras');NS.PreviewHit(owner,v.target,'petTarget');NS.PreviewHit(owner,v.xp,'petXP')
        NS.PreviewHit(owner,v.target.name,'petTargetName');NS.PreviewHit(owner,v.target.value,'petTargetHealth')
        NS.PreviewHit(owner,v.xp.stance,'petStance');NS.PreviewHit(owner,v.xp.text,'petXPText');NS.PreviewHit(owner,v.xp.badge,'petPoints')
        for _,part in ipairs(parts) do
            if part.hits then
                for i,f in ipairs(part.hits) do NS.PreviewHit(owner,f,part.key,i) end
            elseif part.frame then NS.PreviewHit(owner,part.frame,part.key) end
        end -- a hidden part gets no live hit
        NS.PreviewPaintEnd(owner)
    end
    P.previewBox=box
    return bh*scale+24
end
P.PreviewFrames=function() return pv end -- the mocked tests read the preview's parts
function P.State() return {root=root,target=target,xp=xp,cells=cells,host=host,events=subscribed,enabled=enabled,pending=pending,canCleanse=canCleanse,
    ticker=NS.DriverHas(TARGET_JOB) or nil,previewing=previewUntil~=nil,parent=host and Parent() or nil,
    registered=registered,listening=listening,session=session,sampleTarget=sampleTarget} end
-- Hover tooltips for rows that had none (player, 2026-10-06), see NS.EllesmereTipRows.
-- H-NEW-4 reasons (N26).
local WHY_BUFFS="This option is off while Ellesmere's pet frame shows your pet's buffs."
local WHY_DEBUFFS="This option is off while Ellesmere's pet frame shows your pet's debuffs."
local WHY_DEBUFFS_HUNTER="This option is off while Ellesmere's pet frame shows your pet's debuffs. Mend Pet Cleanse Edge still shows the ones Mend Pet can remove."
local WHY_AURAS="This option is off while Ellesmere's pet frame shows your pet's auras."
local TIPS={['Pet Auras']='Your pet\'s buffs and debuffs as icons under the pet frame. Debuffs get a red edge.',
    ['Pet Auras > Slots']='How many aura icons show.',
    ['Pet Target']='A bar beside the pet frame with your pet\'s target and its health. Click it to target that mob.',
    ['Pet Target > Gap']='Distance from the pet frame, in pixels.',
    ['Pet Buffs']='Shows your pet\'s buffs.',['Pet Debuffs']='Shows your pet\'s debuffs.',
    ['Mend Pet Cleanse Edge']='With the talent that lets Mend Pet cleanse, debuffs it can remove get a gold edge.',
    ['Pet XP Bar']='A bar under the pet frame with your pet\'s experience, its stance letter and unspent training points. Hover it for its level, loyalty, training points, stance and abilities.'}
function NS.AddEllesmerePetElementOptions(Row)
    if NS.EllesmereTipRows then Row=NS.EllesmereTipRows(Row,TIPS) end
    if NS.EllesmereAutoDependsOn then Row=NS.EllesmereAutoDependsOn(Row) end
    -- Hunters get every row, warlocks the aura and target rows, other classes none; an
    -- unreadable class shows everything.
    local _,_,class=Read(_G.UnitClass,'player')
    local hunter=class=='HUNTER' or not Str(class)
    if not hunter and class~='WARLOCK' then return end
    local labels=hunter and {'Pet Auras','Pet Target','Pet Buffs','Pet Debuffs','Mend Pet Cleanse Edge','Pet XP Bar','Cleanse Glow','Pet Aura Border Size','Pet Aura Icon Zoom','Pet Aura Border Style','Pet Aura Frame Strata','Stack Text Color','Pet XP Text Color','Pet Target Name Text Color','Pet Target Health Text Color','Pet Stance Text Color','Training Points Text Color','Pet Target Border Style','Pet Target Border Size','Pet Target Background Opacity %','Pet Target Bar Texture','Pet Target Smooth Animation','Pet XP Border Style','Pet XP Border Size','Pet XP Background Opacity %','Pet XP Bar Texture','Pet XP Smooth Animation','Pushed Type','Highlight Type','Pet Target Button Interactions Color','Class Colored Pet Target Button Interactions','Reset Pet Elements'}
        or {'Pet Auras','Pet Target','Pet Buffs','Pet Debuffs','Pet Aura Border Size','Pet Aura Icon Zoom','Pet Aura Border Style','Pet Aura Frame Strata','Stack Text Color','Pet Target Name Text Color','Pet Target Health Text Color','Pet Target Border Style','Pet Target Border Size','Pet Target Background Opacity %','Pet Target Bar Texture','Pet Target Smooth Animation','Pushed Type','Highlight Type','Pet Target Button Interactions Color','Class Colored Pet Target Button Interactions','Reset Pet Elements'}
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then
        for i=1,#labels,2 do Row({type='label',text=labels[i]},labels[i+1] and {type='label',text=labels[i+1]} or EUI.BlankRowCfg()) end
        return
    end
    local function Settings() return NS.EllesmerePetElementSettings() end
    local function Set(k,v)
        if limits[k] then if not Num(v) or v<limits[k][1] or v>limits[k][2] then return end
        elseif not Plain(v) or type(v)~='boolean' then return end
        Settings()[k]=v;NS.SyncEllesmerePetElements()
    end
    local function Toggle(text,k,disabled)
        return {type='toggle',text=text,getValue=function() return Settings()[k] end,setValue=function(v) Set(k,v) end,disabled=disabled,disabledTooltip='Pet Auras'}
    end
    local function NoAuras() return not Settings().auras end
    local function NoTarget() return not Settings().target end
    local function NoXP() return not Settings().xp end
    -- H-NEW-4 (s5, H4AR-2): a half Ellesmere's pet frame now shows greys in place with its reason; Mend Pet Cleanse
    -- Edge stays live (for hunters it keeps the cleansable debuffs); the shared aura look greys only when nothing of
    -- ours is left. Live reads (N31); the talent is read once per build.
    local canClean=hunter and RefreshTalent()
    local function Residual() return canClean and Settings().dispel and true or false end
    local function BuffsDown() local b=P.NativeSides();return b end
    local function DebuffsDown() local _,d=P.NativeSides();return d end
    local function AllDown() local b,d=P.NativeSides();return b and d and not Residual() end
    local function Half(text,k,down,tip)
        local r=Toggle(text,k,function() return NoAuras() or down() end)
        r.disabledTooltip=function() return NoAuras() and 'Pet Auras' or tip end;r.dependsOn='Pet Auras'
        return r
    end
    local AurasOff=function() return NoAuras() or AllDown() end
    local AurasWhy=function() return NoAuras() and 'Pet Auras' or WHY_AURAS end
    -- Ellesmere's row tools: sizes in the cog, offsets behind the move arrows.
    local function Pop(label,k)
        return {type='slider',label=label,min=limits[k][1],max=limits[k][2],step=1,get=function() return Settings()[k] end,set=function(v) Set(k,v) end}
    end
    -- Opacity sliders show percent; the settings hold 0.1-1. F4.RR-21 (N22): step 1, no "%" in the label.
    local function Opacity(label,k)
        return {type='slider',label=label,min=10,max=100,step=1,tooltip='How opaque the element is, in percent. 100 is fully solid.',get=function() return math.floor(Settings()[k]*100+.5) end,
            set=function(v) if Num(v) then Set(k,v/100) end end}
    end
    -- Border Size and Bar Texture moved from the cogs to the bar kit rows (Kit v2): the old cog
    -- dropdown rejected a texture whose path is the flat one ('flat' read back 'none', stress).
    -- G-NEW-14: Anchor To first in each move popover (N19, N24); the offset greys while the element is free
    -- (N28) and keeps its value for a re-attach (scope 5.2).
    local function SetAnchor(which,v)
        local k=POS[which];local s=Settings()
        if v=='pet' then if s[k]==nil then return end;s[k]=nil
        elseif v=='none' then if s[k]~=nil then return end;s[k]={free=true} -- the next layout takes its spot
        else return end
        NS.SyncEllesmerePetElements()
    end
    local function AnchorTo(which,off,why)
        local k=POS[which]
        return {type='dropdown',label='Anchor To',values={pet='Pet Frame',none='None'},order={'pet','none'},tooltip='None places it freely in Unlock Mode.',
            get=function() return Settings()[k]~=nil and 'none' or 'pet' end,set=function(v) SetAnchor(which,v) end,disabled=off,disabledTooltip=why}
    end
    local function Offset(label,k,which)
        local r=Pop(label,k);local pk=POS[which]
        r.disabled=function() return Settings()[pk]~=nil end;r.disabledTooltip='Anchor To Pet Frame'
        return r
    end
    local auras=Toggle('Pet Auras','auras')
    auras.cog={title='Pet Auras',rows={Pop('Icon Size','size'),Pop('Slots','count'),Opacity('Opacity','auraAlpha')},disabled=NoAuras,disabledTooltip='Pet Auras'}
    auras.move={title='Pet Auras Position',rows={AnchorTo('auras',NoAuras,'Pet Auras'),Offset('Vertical Offset','auraY','auras')},disabled=NoAuras,disabledTooltip='Pet Auras'}
    local target=Toggle('Pet Target','target')
    -- Border and texture moved to the bar kit rows below (Kit v2); the cog keeps size and opacity.
    target.cog={title='Pet Target',rows={Pop('Width','targetWidth'),Pop('Height','targetHeight'),Opacity('Opacity','targetAlpha')},disabled=NoTarget,disabledTooltip='Pet Target'}
    target.move={title='Pet Target Position',rows={AnchorTo('target',NoTarget,'Pet Target'),Offset('Gap','targetGap','target')},disabled=NoTarget,disabledTooltip='Pet Target'}
    local xpBar=Toggle('Pet XP Bar','xp')
    xpBar.cog={title='Pet XP Bar',rows={Pop('Height','xpHeight'),Opacity('Opacity','xpAlpha')},disabled=NoXP,disabledTooltip='Pet XP Bar'}
    xpBar.move={title='Pet XP Bar Position',rows={AnchorTo('xp',NoXP,'Pet XP Bar'),Offset('Vertical Offset','xpY','xp')},disabled=NoXP,disabledTooltip='Pet XP Bar'}
    -- Colors as inline swatches (review C11), reset below.
    local function Swatch(key,tip)
        return {tooltip=tip,hasAlpha=false,getValue=function() local r,g,b=P.Color(key);return r,g,b,1 end,
            setValue=function(r,g,b)
                local c={r,g,b}
                if not P.ValidColor(c) then return end
                local s=Settings();s.colors=Tab(s.colors) and s.colors or {};s.colors[key]=c;P.ApplyColors()
            end}
    end
    -- The cleanse edge is hunter only (Mend Pet's talent); warlocks get no swatch for it (review R2-21).
    auras.swatches=hunter and {Swatch('harm','Debuff Edge Color'),Swatch('cleanse','Cleanse Edge Color')} or {Swatch('harm','Debuff Edge Color')}
    target.swatches={Swatch('target','Pet Target Fill Color')}
    xpBar.swatches={Swatch('xp','Pet XP Fill Color'),Swatch('stance','Pet Stance Color')}
    -- The eye: sample auras, a pet target and the XP bar for three seconds (patch 2 agent M).
    local function NoneOn() local s=Settings();return not (s.auras or s.target or (hunter and s.xp)) end
    auras.preview={tip='Preview the pet auras, target and XP bar',show=NS.PreviewEllesmerePetElements,hide=NS.EndEllesmerePetElementsPreview,duration=3,
        disabled=NoneOn,disabledTooltip=hunter and 'Pet Auras, Pet Target or Pet XP Bar' or 'Pet Auras or Pet Target'}
    Row(auras,target)
    Row(Half('Pet Buffs','buffs',BuffsDown,WHY_BUFFS),Half('Pet Debuffs','debuffs',DebuffsDown,hunter and WHY_DEBUFFS_HUNTER or WHY_DEBUFFS))
    if hunter then
        Row(Toggle('Mend Pet Cleanse Edge','dispel',NoAuras),xpBar)
        -- Cleanse Glow (patch 2 B6, agent M): an Ellesmere glow on the debuffs Mend Pet can remove.
        local glow=NS.EllesmereGlowRow and NS.EllesmereGlowRow('Cleanse',Settings,NS.SyncEllesmerePetElements,{prefix='cleanseGlow',
            disabled=function() return NoAuras() or not Settings().dispel end,why='Mend Pet Cleanse Edge',
            tooltip='A glow on a pet debuff Mend Pet can remove (with the talent). None by default.'})
        if glow then Row(glow,EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}) end
    end
    if NS.EllesmereIconStyleRows then
        -- The look rows keep hiding while Pet Auras is off (their reason is now a function, so name the master here).
        local function AuraRow(a,b,...) for _,c in ipairs({a,b}) do if type(c)=='table' and c.disabledTooltip==AurasWhy then c.dependsOn='Pet Auras' end end;return Row(a,b,...) end
        NS.EllesmereIconStyleRows(AuraRow,'Pet Aura',Settings,NS.SyncEllesmerePetElements,{color=false,opacity=false,disabled=AurasOff,why=AurasWhy})
    end
    if NS.EllesmereTextStyleRow then
        local stack=NS.EllesmereTextStyleRow('Stack',Settings,'count',10,NS.SyncEllesmerePetElements,{disabled=AurasOff,why=AurasWhy})
        if type(stack)=='table' then stack.dependsOn='Pet Auras' end
        Row(stack,
            hunter and NS.EllesmereTextStyleRow('Pet XP',Settings,'xp',9,NS.SyncEllesmerePetElements,{disabled=NoXP,why='Pet XP Bar'}) or (EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}))
        -- The stance letter and training points badge on the XP bar (Default keeps their state colors).
        if hunter then Row(NS.EllesmereTextStyleRow('Pet Stance',Settings,'stance',9,NS.SyncEllesmerePetElements,{disabled=NoXP,why='Pet XP Bar'}),
            NS.EllesmereTextStyleRow('Training Points',Settings,'badge',9,NS.SyncEllesmerePetElements,{disabled=NoXP,why='Pet XP Bar'})) end
        Row(NS.EllesmereTextStyleRow('Pet Target Name',Settings,'targetName',10,NS.SyncEllesmerePetElements,{disabled=NoTarget,why='Pet Target'}),
            NS.EllesmereTextStyleRow('Pet Target Health',Settings,'targetValue',9,NS.SyncEllesmerePetElements,{disabled=NoTarget,why='Pet Target'}))
    end
    -- Cast Bar style rows for the two bars (Kit v2): Border Style | Border Size (color), Background, Bar Texture | Smooth.
    if NS.EllesmereBarStyleRows then
        -- Defaults read the live table, so a profile switch is followed without a rebuild (A1).
        local function LiveDefaults(which) return setmetatable({},{__index=function(_,k) return P.BarDefaults(Settings(),which)[k] end}) end
        local function Sub(k) return function() local s=Settings();if not Tab(s[k]) then s[k]={} end;return s[k] end end
        NS.EllesmereBarStyleRows(Row,'Pet Target',Sub('targetBar'),NS.SyncEllesmerePetElements,{defaults=LiveDefaults('target'),fill=false,disabled=NoTarget,why='Pet Target'})
        if hunter then NS.EllesmereBarStyleRows(Row,'Pet XP',Sub('xpBar'),NS.SyncEllesmerePetElements,{defaults=LiveDefaults('xp'),fill=false,disabled=NoXP,why='Pet XP Bar'}) end
    end
    -- Pushed / Highlight Type on the Pet Target button (it targets your pet's target when clicked).
    if NS.EllesmereButtonFeelRows then NS.EllesmereButtonFeelRows(Row,'Pet Target Button',Settings,NS.SyncEllesmerePetElements,{disabled=NoTarget,why='Pet Target'}) end
    -- H-41 (F5.N34b): one Reset per section; Reset Pet Elements below already restores the colors.
    Row({type='label',keep=true,text=host and 'Attached To Pet Frame' or 'Pet Frame Not Found: Turn On The Ellesmere Pet Frame'},
        EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
    -- Keeps which elements are on (Pet Buffs, Pet Debuffs and Mend Pet Cleanse Edge too: switches, F4.RF-BF3 RF-CLASS-07)
    -- and each Anchor To choice, free spot, vertical offset and the Pet Target gap (G14-3; positions, AGENTS P4,
    -- F4.R360-RESETS); confirmed (N34).
    local function ResetPet()
        local s=Settings();local keep={auras=s.auras,target=s.target,xp=s.xp,buffs=s.buffs,debuffs=s.debuffs,dispel=s.dispel,
            auraPos=s.auraPos,targetPos=s.targetPos,xpPos=s.xpPos,auraY=s.auraY,xpY=s.xpY,targetGap=s.targetGap}
        for k in pairs(s) do s[k]=nil end
        for k,v in pairs(keep) do s[k]=v end
        NS.SyncEllesmerePetElements();P.ApplyColors()
    end
    local resetTip='Restores every pet aura, target and XP bar setting except which ones are on (Pet Buffs and Pet Debuffs included) and where they are placed (Anchor To, Vertical Offset and Gap).'
    local reset=NS.EllesmereSectionReset and NS.EllesmereSectionReset('Pet Elements',ResetPet,resetTip,
        hunter and {'Pet Auras','Pet Target','Pet XP Bar','Pet Buffs','Pet Debuffs','Mend Pet Cleanse Edge'} or {'Pet Auras','Pet Target','Pet Buffs','Pet Debuffs'})
        or {type='button',text='Reset Pet Elements',tooltip=resetTip,onClick=ResetPet}
    reset.solo=true
    Row(reset,EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
end
NS.On('PLAYER_LOGIN','petElements.login',function() NS.Off('PLAYER_LOGIN','petElements.login');NS.SyncEllesmerePetElements() end)

