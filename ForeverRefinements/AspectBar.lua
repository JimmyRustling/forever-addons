if EUI_CLIENT_BLOCKED then return end
-- Movable Hunter aspect icon, secure bar and advice badge.
-- Runtime (audit Batch 2b P6, 2026-10-07): events through the Bootstrap kit's hub (key 'aspects'),
-- the 0.25 s paint on the kit's shared timer only while a hostile target is up, a sync in combat
-- waits on the kit's combat queue (NS.AfterCombat), settings validated once (NS.Settings).
-- Hunters only: other classes load nothing (C34; Warnings.lua reads the aspect by spell ID there).
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS or not NS.AspectLogic then return end
do
    local ok,_,class=pcall(UnitClass,'player')
    if ok and type(class)=='string' and class~='HUNTER' then return end
end
local L,A=NS.AspectLogic,{}
NS.AspectAdvisor=A
A.ORDER,A.SPELLS,A.Decide=L.ORDER,L.SPELLS,L.Decide
local DEFAULTS={enabled=false,display='icon',size=30,spacing=4,orientation='horizontal',keys=true,name=false,
    travel=true,monkey=true,style='auto',dim=true,click=false,visibility='always'}
-- H-RET-1 (F4.H3r, 2026-10-11): the Deadly Aspects proc edge, glow and edge opacity are retired (the proc is
-- secret to addons in combat on Forever, ingame/FDK_ALL_2026-10-11_B6.md s3). Saved procShow, procAlpha and
-- procGlow* stay in the profile, unread.
local CHOICES={display={icon=true,bar=true,current=true},orientation={horizontal=true,vertical=true},
    style={auto=true,ranged=true,weave=true,melee=true},visibility={always=true,combat=true,mouseover=true,alert=true}}
local LIMITS={size={20,48},spacing={0,12}}
local POINTS={CENTER=true,TOP=true,BOTTOM=true,LEFT=true,RIGHT=true,TOPLEFT=true,TOPRIGHT=true,BOTTOMLEFT=true,BOTTOMRIGHT=true}
local function Plain(v) return not (issecretvalue and issecretvalue(v)) end
local function Number(v) return Plain(v) and type(v)=='number' and v==v and v>-math.huge and v<math.huge end
local function Text(v) return Plain(v) and type(v)=='string' end
local function Table(v) return Plain(v) and type(v)=='table' end
local function Call(fn,...)
    if type(fn)~='function' then return false end
    local ok,a,b,c,d=pcall(fn,...)
    return ok,a,b,c,d
end
local function Read(fn,...)
    local ok,a,b,c,d=Call(fn,...)
    if ok and Plain(a) then return a,Plain(b) and b or nil,Plain(c) and c or nil,Plain(d) and d or nil end
end
local function Yes(v) return Plain(v) and v==true end
local function OutsideCombat() local v=Read(_G.InCombatLockdown);return Plain(v) and v==false end
local function Now() local n=Read(_G.GetTime);return Number(n) and n or 0 end
-- Validated once per profile revision (C27): defaults read through the kit's metatable.
local function Validate(s)
    for k,l in pairs(LIMITS) do local x=rawget(s,k);if x~=nil and (not Number(x) or x<l[1] or x>l[2]) then s[k]=nil end end
    for k,c in pairs(CHOICES) do local x=rawget(s,k);if x~=nil and (not Text(x) or not c[x]) then s[k]=nil end end
end
function NS.EllesmereAspectSettings() return NS.Settings('aspectAdvisor',DEFAULTS,Validate) end
local names,icons,known,ids,keys={},{},{},{},{}
local active,auraReady
local holder,visual,badge,label,nameFrame,root,flyout,clicker
local buttons={}
local KEY,PAINT_JOB='aspects','aspects.paint'
local queued,pending,epoch=false,false,0
-- A sync, a layout or a placement asked for in combat runs once combat ends (the secure bar).
local function SyncLater() NS.SyncEllesmereAspects() end
local function Defer()
    pending=true
    if NS.InCombat() then NS.AfterCombat(KEY..'.sync',SyncLater) end
end
local cfg,enabled=false,false
local stable,advice={},{}
local movingSince,shotAt=nil,nil
-- The Aspect Element eye (agent T, 2026-10-07): a plain sample frame drawn over the element until
-- the eye is turned off or the options close; the live (secure) element is only made transparent.
local previewing=false
local meleeTalents={'predatorsEdge','laceratingStrikes','exposePrey','striderKick'}
-- This exact rank (F4.SC-09, the kit's NS.SpellRankKnown): RefreshKnown resolves the rank by name itself, and
-- STRONGER must find that weaker rank learned.
local function Known(id) return NS.SpellRankKnown(id)==true end
-- Forever ranks weaker than the rank below (coverage audit W5, foreverdb.net/class/Hunter/changes):
-- Aspect of the Hawk rank 6 gives 55 ranged attack power against rank 5's 90. The bar casts the
-- strongest learned rank, not the highest: highest rank ID -> the stronger rank's ID. Classic IDs;
-- PROBE (E3) at level 58+ that Forever keeps them (the beta cap of 30 makes it unreachable today).
local STRONGER={[14322]=14321}
A.STRONGER=STRONGER
function A.RefreshKnown()
    for _,key in ipairs(L.ORDER) do
        local base=L.SPELLS[key]
        local name=Read(C_Spell and C_Spell.GetSpellName,base)
        names[key]=Text(name) and name or nil
        local info=names[key] and Read(C_Spell and C_Spell.GetSpellInfo,names[key])
        local id=Table(info) and Number(info.spellID) and info.spellID or base
        local learned=Known(id)
        if not learned and Known(base) then id,learned=base,true end
        if learned and STRONGER[id] and Known(STRONGER[id]) then id=STRONGER[id] end
        ids[key]=id
        known[key]=learned and true or nil
        local icon=Table(info) and info.iconID or Read(C_Spell and C_Spell.GetSpellTexture,id)
        icons[key]=(Number(icon) or Text(icon)) and icon or nil
    end
end
function A.Known() return known end
-------------------------------------------------------------------------------
-- One aspect read for the element and Warnings.lua's Cheetah / Pack Combat Warning (bug
-- 2026-10-07, "No Cheetah warning when in combat"). By name with HELPFUL|PLAYER: every rank,
-- and another hunter's Pack or Wild (same name, party-wide) is not ours. Forever's aura API is
-- SecretWhenUnitAuraRestricted and RequiresNonSecretAura (UnitAuraDocumentation.lua), so in
-- combat a read may come back secret, or empty, while C_Secrets.ShouldAurasBeSecret() is true.
-- A tracker keeps the last readable aspect through combat when the read is restricted, and
-- takes a successful aspect cast (UNIT_SPELLCAST_SUCCEEDED) as the switch while it holds. Out of
-- combat an unreadable read is unknown, never "no aspect".
-------------------------------------------------------------------------------
local function AurasSecret()
    local fn=C_Secrets and C_Secrets.ShouldAurasBeSecret
    if type(fn)~='function' then return false end
    local ok,v=Call(fn)
    if not ok or not Plain(v) then return true end
    return v==true
end
local spellNames={} -- base spell names, for the warning's read while the element is off
local function AspectName(key)
    if names[key] then return names[key] end
    if spellNames[key] then return spellNames[key] end
    local id=L.SPELLS[key]
    local n=Read(C_Spell and C_Spell.GetSpellName,id)
    if Text(n) then spellNames[key]=n;return n end
end
-- keys: the aspects to read (the learned ones), or nil for all six. Returns the active aspect
-- (or nil) and whether the read can be trusted.
function A.ReadAura(keys)
    if AurasSecret() then return nil,false end
    local found,trusted=nil,true
    local fn=C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
    for _,key in ipairs(L.ORDER) do if not keys or keys[key] then
        local name=AspectName(key)
        local ok,aura
        if type(fn)=='function' and name then ok,aura=Call(fn,'player',name,'HELPFUL|PLAYER')
        else ok,aura=Call(C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID,ids[key] or L.SPELLS[key]) end
        if not ok or not Plain(aura) or aura~=nil and not Table(aura) then trusted=false
        elseif aura and not (Plain(aura.sourceUnit) and type(aura.sourceUnit)=='string' and aura.sourceUnit~='player') then found=key end
    end end
    return found,trusted
end
function A.NewTracker() return {active=nil,ready=false,held=false} end
-- Reads into tracker t. combat: true while in combat. Returns the aspect and whether it is known.
function A.Track(t,combat,keys)
    local key,trusted=A.ReadAura(keys)
    if trusted then t.active,t.ready,t.held=key,true,false
    elseif combat and t.ready then t.held=true -- restricted in combat: keep the last readable aspect
    else t.active,t.ready,t.held=key,false,false end
    return t.active,t.ready
end
-- A successful cast of an aspect while the tracker holds (or reads nothing) is that aspect up:
-- aspects replace each other. Returns true when it changed the tracker.
function A.TrackCast(t,spellID,keys)
    if t.ready and not t.held and not AurasSecret() then return false end
    if not Number(spellID) then return false end
    local name=Read(C_Spell and C_Spell.GetSpellName,spellID)
    if not Text(name) then return false end
    for _,key in ipairs(L.ORDER) do if (not keys or keys[key]) and AspectName(key)==name then
        t.active,t.ready,t.held=key,true,true
        return true
    end end
    return false
end
local own=A.NewTracker()
-- Set by the combat events: PLAYER_REGEN_DISABLED fires before InCombatLockdown() is true (review).
local combatFlag=nil
local function InCombatNow()
    if combatFlag~=nil then return combatFlag end
    return Yes(Read(_G.InCombatLockdown))
end
function A.RefreshAura()
    active,auraReady=A.Track(own,InCombatNow(),known)
end
function A.Active() return active end
local function Short(key)
    if not Text(key) then return nil end
    key=key:gsub('CTRL%-','C-'):gsub('SHIFT%-','S-'):gsub('ALT%-','A-')
    return #key<=3 and key or nil
end
-- Macro groups another addon handed over (NS.SetEllesmereMacroGroups, CdmLabels.lua).
local function Groups()
    return Table(NS.groups) and NS.groups or {}
end
function A.RefreshKeys()
    keys={}
    for _,key in ipairs(L.ORDER) do if names[key] then keys[key]=Short(Read(_G.GetBindingKey,'SPELL '..names[key])) end end
    for _,group in ipairs(Groups()) do
        local index=Text(group.name) and Read(_G.GetMacroIndexByName,group.name)
        local body=Number(index) and index>0 and Read(_G.GetMacroBody,index)
        local bind=Text(group.name) and Read(_G.GetBindingKey,'MACRO '..group.name)
        if Text(body) and Text(bind) then
            local matched=false
            for clause in (body:match('/cast%s+([^\n]+)') or ''):gmatch('[^;]+') do
                local mod,spell=clause:match('^%s*%[mod:(%a+)%]%s*!?(.-)%s*$')
                if not spell then spell=clause:match('^%s*!?([^%[]-)%s*$') end
                local prefix=mod=='ctrl' and 'CTRL-' or mod=='shift' and 'SHIFT-' or mod=='alt' and 'ALT-' or ''
                if not spell or mod and prefix=='' then break end
                local hasMod=bind:find('CTRL-',1,true) or bind:find('SHIFT-',1,true) or bind:find('ALT-',1,true)
                local boundMatch=mod and prefix~='' and hasMod and bind:find(prefix,1,true)
                local reachable=not matched and (mod and prefix~='' and (not hasMod or boundMatch) or not mod)
                for _,key in ipairs(L.ORDER) do if reachable and spell==names[key] and not keys[key] then
                    keys[key]=Short(mod and not hasMod and prefix..bind or bind)
                end end
                if boundMatch or not mod and spell then matched=true end
            end
        end
    end
end
function A.Key(key) return keys[key] end
local function Style(s,now)
    if s.style~='auto' then return s.style end
    local T=NS.HunterTalents
    if known.beast and Table(T) and type(T.Has)=='function' then
        for _,key in ipairs(meleeTalents) do if Yes(Read(T.Has,key)) then return 'melee' end end
    end
    return (shotAt and now>=shotAt and now-shotAt<3) and 'weave' or 'ranged'
end
-- F10.UPM-ASPECT (UR4-4, CUT-F3; scopes/F10.UPM-ASPECT-active-form-trim.md): Ellesmere's Active Stance (Forever
-- Essentials > General > ACTIVE STANCE, FORM, ASPECT & AURA, "Show Current Aspect"; upstream main past
-- 9.5.5@588483b9) draws the current aspect's icon. While it is on, the Icon display trims to what Ellesmere lacks.
-- A plain saved-key read (TIER_C.md section 6 R22): EllesmereUIDB.activeForm.enabled, only a plain true (the test
-- Ellesmere's feature kit applies), with Forever Essentials loaded. Absent (588483b9 and older): false, no trim.
local function ActiveFormHosts()
    local addons=_G.C_AddOns
    if not (Table(addons) and Read(addons.IsAddOnLoaded,'EllesmereUIForeverEssentials')==true) then return false end
    local db=rawget(_G,'EllesmereUIDB')
    local af=Table(db) and db.activeForm
    return Table(af) and Yes(af.enabled) or false
end
A.ActiveFormHosts=ActiveFormHosts
local function HostileTarget()
    return Yes(Read(_G.UnitExists,'target')) and Yes(Read(_G.UnitCanAttack,'player','target')) and Read(_G.UnitIsDead,'target')==false
end
local INPUTS={} -- reused by A.Inputs: read it before the next call, never keep it
function A.Inputs(now)
    now=now or Now()
    local s=cfg or NS.EllesmereAspectSettings()
    local combat=Read(_G.InCombatLockdown)
    if combatFlag==true then combat=true end
    local hostile=HostileTarget()
    local range
    if hostile then
        local sample=Read(NS.GetUnitRange,'target')
        local value=Table(sample) and Text(sample.state) and sample.state or nil
        range=L.StableRange(stable,value,now)
    else stable.pending,stable.since,stable.range=nil,nil,nil end
    local dead=Read(_G.UnitIsDeadOrGhost,'player')
    local mounted,taxi=Read(_G.IsMounted),Read(_G.UnitOnTaxi,'player')
    -- One inputs table, filled in place (F1R-04: Paint runs at 4 Hz and on every swing, aura and
    -- cooldown event; a fresh 17-field table each time was most of the element's garbage).
    local i=INPUTS
    i.combat,i.range,i.hostile=Yes(combat),range,hostile
    i.onYou,i.dead=Yes(Read(_G.UnitIsUnit,'targettarget','player')),Yes(dead)
    i.mounted=Yes(mounted) or Yes(taxi) or Yes(Read(_G.UnitInVehicle,'player'))
    i.unknown=not auraReady or type(combat)~='boolean' or type(dead)~='boolean' or type(mounted)~='boolean' or type(taxi)~='boolean'
    i.moving=movingSince~=nil and now-movingSince>=3
    i.indoors,i.swimming=Read(_G.IsIndoors)~=false,Read(_G.IsSwimming)==true
    i.active,i.known,i.style,i.travel,i.monkey=active,known,Style(s,now),s.travel,s.monkey
    return i
end
function A.Advice(now)
    now=now or Now()
    local i=A.Inputs(now)
    local key,tier=L.Decide(i)
    return L.StableAdvice(advice,key,tier,now,i.combat)
end
-- A new target starts both memories over. F4.RF-P1: cleared in place (their only fields), no two tables per target change.
function A.ResetAdvice()
    stable.pending,stable.since,stable.range=nil,nil,nil
    advice.key,advice.tier,advice.at=nil,nil,nil
end
local function Color(key)
    local c=cfg and Table(cfg.colors) and cfg.colors[key]
    if Table(c) and Number(c[1]) and c[1]>=0 and c[1]<=1 and Number(c[2]) and c[2]>=0 and c[2]<=1 and Number(c[3]) and c[3]>=0 and c[3]<=1 then return c[1],c[2],c[3] end
    local C=NS.Colours or {}
    c=key=='danger' and C.danger or key=='action' and C.caution or key=='hawk' and C.shoot or key=='beast' and C.melee
    if c then return c[1],c[2],c[3] end
    local r,g,b=Read(EUI.GetAccentColor)
    if Number(r) and Number(g) and Number(b) then return r,g,b end
    return .86,.65,.5
end
local function Font(fs,size)
    local path=Read(EUI.GetFontPath,'extras')
    fs:SetFont(Text(path) and path or 'Fonts\\FRIZQT__.TTF',size,'OUTLINE')
end
-- Where the aspect name sits: under the icon (Icon) or the whole bar (Bar); beside the icon in
-- Current Only, whose bar opens under the icon on hover. The text kit's X / Y offsets move it
-- from here, so its remembered base anchor follows the display.
local function NameAnchor(fs,rel,display)
    local p,rp,x,y,justify='TOP','BOTTOM',0,-3,'CENTER'
    if display=='current' then p,rp,x,y,justify='LEFT','RIGHT',4,0,'LEFT' end
    fs:ClearAllPoints();fs:SetPoint(p,rel,rp,x,y)
    if fs.SetJustifyH then fs:SetJustifyH(justify) end
    local base=rawget(fs,'fhkTextBase')
    if type(base)=='table' then base.point={p,rel,rp,x,y} end
end
local function Square(frame)
    frame.icon=frame:CreateTexture(nil,'ARTWORK');frame.icon:SetAllPoints(frame);frame.icon:SetTexCoord(.08,.92,.08,.92)
    frame.border=Read(EUI.MakeBorder,frame,0,0,0,1)
    frame.edge=CreateFrame('Frame',nil,frame);frame.edge:SetPoint('TOPLEFT',frame,'TOPLEFT',-2,2);frame.edge:SetPoint('BOTTOMRIGHT',frame,'BOTTOMRIGHT',2,-2)
    frame.edge:EnableMouse(false)
    frame.edgeBorder=Read(EUI.MakeBorder,frame.edge,1,1,1,1)
    local g=frame.edge:CreateAnimationGroup();local a=g:CreateAnimation('Alpha')
    a:SetFromAlpha(1);a:SetToAlpha(.35);a:SetDuration(.45);a:SetSmoothing('IN_OUT');g:SetToFinalAlpha(false)
    frame.pulse=g;frame.edge:SetAlpha(0)
end
local function SetBorder(border,r,g,b,a) if border and type(border.SetColor)=='function' then border:SetColor(r,g,b,a) end end
-- B3 (audit 2026-10-07): a chosen Aspect Border Color is the border of every neutral icon (no
-- aspect yet, an unchosen bar button); the current aspect keeps its state colour. Paint keeps the
-- live element's style per settings copy (one per sync); a sample passes its own.
local neutralCfg,neutralColour
local function NeutralStyle(style)
    if style then return style.borderColorSet and style.borderColor or nil end
    if neutralCfg~=cfg then
        neutralCfg=cfg
        local st=Table(cfg) and NS.EllesmereIconStyle and NS.EllesmereIconStyle(cfg)
        neutralColour=st and st.borderColorSet and st.borderColor or nil
    end
    return neutralColour
end
local function NeutralBorder(border,r,g,b,a,style)
    local c=NeutralStyle(style)
    if c then SetBorder(border,c.r,c.g,c.b,c.a or 1) else SetBorder(border,r,g,b,a) end
end
-- tier: 'danger' (red, loops), 'action' (gold, one pulse then hold) or nil.
local function Edge(frame,tier,loop)
    local reduced=NS.EllesmereReduceMotion and NS.EllesmereReduceMotion()
    local signature=tostring(tier)..tostring(loop)..tostring(reduced)
    local r,g,b=Color(tier=='danger' and 'danger' or 'action')
    SetBorder(frame.edgeBorder,r,g,b,1)
    if frame.paintSignature==signature then return end
    frame.paintSignature=signature;frame.pulse:Stop()
    frame.edge:SetAlpha((tier=='danger' or tier=='action') and 1 or 0)
    if (tier=='danger' or tier=='action') and not reduced then
        frame.pulse:SetLooping(loop and 'BOUNCE' or 'NONE');frame.pulse:Play()
    end
end
local function Position()
    if not holder then return end
    if not OutsideCombat() then Defer();return end
    local p=NS.EllesmereAspectSettings().position
    local valid=Table(p) and Text(p.point) and POINTS[p.point] and Text(p.relPoint) and POINTS[p.relPoint] and Number(p.x) and Number(p.y)
    holder:ClearAllPoints()
    holder:SetPoint(valid and p.point or 'CENTER',UIParent,valid and p.relPoint or 'CENTER',valid and p.x or -260,valid and p.y or -160)
end
A.Position=Position
local hoverEnter=[[if control:GetAttribute("hover") then control:SetAlpha(1) end
if control:GetAttribute("expand") then local f=control:GetFrameRef("flyout");if f then f:Show() end end]]
local hoverLeave=[[if not control:IsUnderMouse(true) then
if control:GetAttribute("expand") then local f=control:GetFrameRef("flyout");if f then f:Hide() end end
if control:GetAttribute("hover") then control:SetAlpha(0) end end]]
local function Hover(frame)
    if type(SecureHandlerWrapScript)=='function' then
        SecureHandlerWrapScript(frame,'OnEnter',holder,hoverEnter)
        SecureHandlerWrapScript(frame,'OnLeave',holder,hoverLeave)
    end
end
local function Build()
    if holder then return end
    holder=CreateFrame('Frame','FHKEllesmereAspects',UIParent,'SecureHandlerStateTemplate')
    holder:SetSize(30,30);holder:SetFrameStrata('MEDIUM');holder:EnableMouse(true)
    visual=CreateFrame('Frame',nil,holder);visual:SetPoint('TOPLEFT',holder,'TOPLEFT');visual:EnableMouse(false);Square(visual)
    visual.empty=visual:CreateFontString(nil,'OVERLAY');Font(visual.empty,12);visual.empty:SetPoint('CENTER',visual,'CENTER')
    visual.key=visual:CreateFontString(nil,'OVERLAY');Font(visual.key,9);visual.key:SetPoint('TOPLEFT',visual,'TOPLEFT',1,-2)
    badge=CreateFrame('Frame',nil,visual);badge:EnableMouse(false);Square(badge)
    badge.key=badge:CreateFontString(nil,'OVERLAY');Font(badge.key,9);badge.key:SetPoint('TOP',badge,'BOTTOM',0,-1)
    -- The aspect name (bug 2026-10-07, "The aspect name never shows"): it was a font string on
    -- the holder, so Mouseover's alpha 0 hid it with the bar. It sits on its own plain frame that
    -- ignores the holder's alpha: it reads at a glance while the bar waits for the cursor, still
    -- hides with the holder (In Combat), and follows Only When Wrong and the eye in Paint.
    nameFrame=CreateFrame('Frame',nil,holder);nameFrame:SetAllPoints(holder);nameFrame:EnableMouse(false)
    if nameFrame.SetIgnoreParentAlpha then nameFrame:SetIgnoreParentAlpha(true) end
    label=nameFrame:CreateFontString(nil,'OVERLAY');Font(label,10);NameAnchor(label,holder,'icon')
    Hover(holder)
    if EUI.MakeUnlockElement and EUI.RegisterUnlockElements then
        EUI:RegisterUnlockElements({EUI.MakeUnlockElement({key='FHKEllesmereAspects',label='Aspects',group='Unit Frames',order=620,noResize=true,
            getFrame=function() return holder end,getSize=function() return holder:GetWidth(),holder:GetHeight() end,
            isHidden=function() return not enabled end,
            savePos=function(_,point,relPoint,x,y) if Text(point) and POINTS[point] and Text(relPoint) and POINTS[relPoint] and Number(x) and Number(y) then NS.EllesmereAspectSettings().position={point=point,relPoint=relPoint,x=x,y=y};Position() end end,
            loadPos=function() return NS.EllesmereAspectSettings().position end,
            clearPos=function() NS.EllesmereAspectSettings().position=nil;Position() end,applyPos=Position
        })},'ForeverRefinements')
    end
end
local function Bar()
    if root then return end
    root=CreateFrame('Frame',nil,holder,'SecureHandlerBaseTemplate');root:EnableMouse(true)
    root:SetPoint('TOPLEFT',holder,'TOPLEFT');Hover(root)
    flyout=CreateFrame('Frame',nil,root,'SecureHandlerBaseTemplate');flyout:EnableMouse(true);Hover(flyout)
    holder:SetFrameRef('flyout',flyout)
end
local function Button(index)
    if buttons[index] then return buttons[index] end
    -- F1R-13 (player 2026-10-09: clicking an aspect cast nothing): an addon's SecureActionButtonTemplate
    -- never gets isSecureAction (Forever SecureTemplates.xml:7), so SecureActionButton_OnClick reads
    -- useOnKeyDown from the ActionButtonUseKeyDown CVar (on by default) and acts only on the down click,
    -- which an AnyUp button never receives. useOnKeyDown=false acts on the release (Ellesmere's own
    -- secure proxies do the same, EllesmereUI_Popups.lua).
    local b=CreateFrame('Button','FHKEllesmereAspectButton'..index,flyout,'SecureActionButtonTemplate')
    b:RegisterForClicks('AnyUp');b:SetAttribute('useOnKeyDown',false);b:SetAttribute('type','spell');Square(b);Hover(b)
    b.key=b:CreateFontString(nil,'OVERLAY');Font(b.key,9);b.key:SetPoint('TOPRIGHT',b,'TOPRIGHT',-1,-2)
    b.cooldown=CreateFrame('Cooldown',nil,b,'CooldownFrameTemplate');b.cooldown:SetAllPoints(b)
    buttons[index]=b
    return b
end
function A.Layout()
    if not holder or not cfg then return end
    if not OutsideCombat() then Defer();return end
    local bar=cfg.display~='icon'
    local size,gap=cfg.size,cfg.spacing
    visual:SetSize(size,size)
    badge:SetSize(math.floor(size/2+.5),math.floor(size/2+.5));badge:ClearAllPoints();badge:SetPoint('CENTER',visual,'TOPRIGHT',0,0)
    if bar then
        Bar();root:SetSize(size,size)
        local count=0
        for _,key in ipairs(L.ORDER) do if known[key] then
            count=count+1;local b=Button(count);b.aspect=key;b:SetAttribute('spell',ids[key]);b:SetSize(size,size)
            b.icon:SetTexture(icons[key]);b:ClearAllPoints()
            b:SetPoint('TOPLEFT',flyout,'TOPLEFT',cfg.orientation=='horizontal' and (count-1)*(size+gap) or 0,cfg.orientation=='vertical' and -(count-1)*(size+gap) or 0)
            b:Show()
        end end
        for i=count+1,#buttons do buttons[i].aspect=nil;buttons[i]:Hide() end
        local long=math.max(1,count)*size+math.max(0,count-1)*gap
        flyout:SetSize(cfg.orientation=='horizontal' and long or size,cfg.orientation=='vertical' and long or size)
        flyout:ClearAllPoints()
        flyout:SetPoint('TOPLEFT',root,cfg.display=='current' and 'BOTTOMLEFT' or 'TOPLEFT',0,0)
        holder:SetSize(cfg.display=='bar' and flyout:GetWidth() or size,cfg.display=='bar' and flyout:GetHeight() or size)
        holder:SetAttribute('expand',cfg.display=='current');root:Show()
        if cfg.display=='bar' then flyout:Show() else flyout:Hide() end
    else
        holder:SetSize(size,size);holder:SetAttribute('expand',false)
        if root then root:Hide();flyout:Hide() end
    end
    if cfg.click and not bar and type(RegisterStateDriver)=='function' then
        if not clicker then
            clicker=CreateFrame('Button',nil,holder,'SecureActionButtonTemplate');clicker:RegisterForClicks('AnyUp');clicker:SetAttribute('useOnKeyDown',false);clicker:SetAllPoints(visual)
            Hover(clicker)
        end
        RegisterStateDriver(clicker,'visibility','[combat] hide; show')
        clicker:Show()
    elseif clicker then
        if type(UnregisterStateDriver)=='function' then UnregisterStateDriver(clicker,'visibility') end
        clicker:Hide()
    end
    local combatOnly=cfg.visibility=='combat' or cfg.visibility=='alert'
    if type(RegisterStateDriver)=='function' then RegisterStateDriver(holder,'visibility',combatOnly and '[combat] show; hide' or 'show') else holder:Show() end
    holder:SetAttribute('hover',cfg.visibility=='mouseover');holder:SetAlpha((cfg.visibility=='mouseover' or cfg.visibility=='alert') and 0 or 1)
    -- Only When Wrong is invisible most of the time, so it takes no clicks or hovers (review):
    -- an invisible bar button would cast an aspect, an invisible icon would swallow world clicks.
    local mouse=cfg.visibility~='alert'
    holder:EnableMouse(mouse)
    if root then root:EnableMouse(mouse) end
    if flyout then flyout:EnableMouse(mouse) end
    for _,b in ipairs(buttons) do b:EnableMouse(mouse) end
    if not mouse then holder:SetAttribute('expand',false) end
    if NS.ApplyEllesmereIconStyle then local st=NS.EllesmereIconStyle(cfg);NS.ApplyEllesmereIconStyle(visual,st);for _,b in ipairs(buttons) do NS.ApplyEllesmereIconStyle(b,st) end end
    -- Pushed and highlight art on the clickable aspect buttons (Ellesmere's Pushed / Highlight Type).
    if NS.ApplyEllesmereButtonFeel then
        for _,b in ipairs(buttons) do NS.ApplyEllesmereButtonFeel(b,cfg) end
        if clicker then NS.ApplyEllesmereButtonFeel(clicker,cfg) end
    end
    NameAnchor(label,holder,cfg.display)
    -- Text style kit (polish round 2026-10-06): key labels and the aspect name.
    if NS.ApplyEllesmereTextStyle then local ks=NS.EllesmereTextStyle(cfg,'keys',9)
        if visual then NS.ApplyEllesmereTextStyle(visual.key,ks) end;if badge then NS.ApplyEllesmereTextStyle(badge.key,ks) end
        for _,b in ipairs(buttons) do NS.ApplyEllesmereTextStyle(b.key,ks) end
        if label then NS.ApplyEllesmereTextStyle(label,NS.EllesmereTextStyle(cfg,'name',10)) end
    end
    Position()
end
function A.Paint(now)
    if not enabled or not holder or not cfg then return end
    local key,tier=A.Advice(now)
    local single=cfg.display~='bar'
    -- Only When Wrong: hidden out of combat (state driver) and while the right
    -- aspect is up; shown in combat only while there is advice. Alpha, so it is combat safe.
    local alert=cfg.visibility=='alert'
    if alert then holder:SetAlpha(key and (tier=='danger' or tier=='action') and 1 or 0) end
    -- F10.UPM-ASPECT: Ellesmere's Show Current Aspect draws the current aspect, so the Icon display trims to the
    -- aspect to switch to, on the square with its advice or danger edge; nothing while there is no advice.
    local trim=cfg.display=='icon' and ActiveFormHosts()
    if trim then
        local adv=key and key~=active and icons[key] and key or nil
        visual:SetAlpha(adv and (tier=='info' and .55 or 1) or 0)
        visual.icon:SetTexture(adv and icons[adv] or nil);visual.icon:SetAlpha(1)
        visual.empty:SetText('')
        visual.key:SetText(cfg.keys and adv and keys[adv] or '')
        if adv then local r,g,b=Color(adv);SetBorder(visual.border,r,g,b,1) end
        Edge(visual,adv and tier or nil,adv~=nil and tier=='danger')
        badge:SetAlpha(0)
    else
    -- With no aspect at all, this mode shows the aspect to cast in the main icon.
    local suggest=alert and single and not active and key and icons[key] and key or nil
    visual:SetAlpha(single and 1 or 0)
    visual.icon:SetTexture(active and icons[active] or suggest and icons[suggest] or nil);visual.icon:SetAlpha(1)
    visual.empty:SetText((active or suggest) and '' or auraReady and '--' or '?')
    visual.key:SetText(cfg.keys and (active or suggest) and keys[active or suggest] or '')
    if active or suggest then local r,g,b=Color(active or suggest);SetBorder(visual.border,r,g,b,1) else NeutralBorder(visual.border,.6,.6,.6,.6) end
    Edge(visual,single and tier or nil,single and tier=='danger')
    local show=single and key and key~=active and not suggest and icons[key]
    badge:SetAlpha(show and (tier=='info' and .55 or 1) or 0)
    if show then
        badge.icon:SetTexture(icons[key]);badge.key:SetText(cfg.keys and keys[key] or '')
        local r,g,b=Color(key);SetBorder(badge.border,r,g,b,1)
    end
    end
    -- Cheetah or Pack in combat (player): the wrong aspect itself pulses red and the one to
    -- switch to gets the gold advice edge. With no aspect at all, the suggestion is the red one.
    local wrong=tier=='danger' and (active=='cheetah' or active=='pack') and active or nil
    for _,b in ipairs(buttons) do if b.aspect then
        local chosen=b.aspect==active
        b:SetAlpha((chosen or not cfg.dim or b.aspect==wrong) and 1 or .55)
        if chosen then local r,g,blue=Color(b.aspect);SetBorder(b.border,r,g,blue,1) else NeutralBorder(b.border,0,0,0,1) end
        b.key:SetText(cfg.keys and keys[b.aspect] or '')
        local t=b.aspect==wrong and 'danger' or b.aspect==key and (wrong and 'action' or tier) or nil
        Edge(b,t,t=='danger')
    end end
    label:SetText(cfg.name and not trim and (active and (names[active] or AspectName(active)) or auraReady and 'No Aspect' or 'Aspect Unknown') or '')
    -- The name ignores Mouseover's alpha (see Build) but shows only with an Only When Wrong
    -- element, and gives way to the eye's sample. Alpha on a plain frame: combat safe.
    local nameAlpha=1
    if alert then nameAlpha=key and (tier=='danger' or tier=='action') and 1 or 0 end
    if previewing then nameAlpha=0 end
    nameFrame:SetAlpha(nameAlpha)
    -- While the eye shows its sample, the live element is transparent (alpha is combat safe).
    if previewing then holder:SetAlpha(0) end
    if clicker and cfg.click and OutsideCombat() then
        local cast=key and known[key] and not previewing and not (trim and key==active)
        clicker:SetAttribute('type',cast and 'spell' or nil);clicker:SetAttribute('spell',cast and ids[key] or nil)
    end
end
local function Cooldowns()
    if not cfg or cfg.display=='icon' then return end
    for _,b in ipairs(buttons) do if b.aspect then
        local info=Read(C_Spell and C_Spell.GetSpellCooldown,ids[b.aspect])
        if Table(info) and Number(info.startTime) and Number(info.duration) then b.cooldown:SetCooldown(info.startTime,info.duration)
        else b.cooldown:Clear() end
    end end
end
local Tick
local function PaintTick()
    if enabled then A.Paint();if not HostileTarget() then Tick(false) end else Tick(false) end
end
Tick=function(on)
    if on then if not NS.DriverHas(PAINT_JOB) then NS.Driver(PAINT_JOB,PaintTick,.25) end
    else NS.Driver(PAINT_JOB,nil) end
end
local markPaint
local function RepaintFlush() if enabled then Tick(HostileTarget());A.Paint() end end
-- The coalesced target-change paint; at once in a world without the kit's coalescer.
function A.RepaintSoon()
    if markPaint==nil then markPaint=NS.Repainter and NS.Repainter(KEY..'.repaint',RepaintFlush) or false end
    if markPaint then markPaint() else RepaintFlush() end
end
local function Queue()
    if queued or not enabled then return end
    queued=true;local token=epoch
    local function Flush()
        if token~=epoch then return end
        queued=false;if not enabled then return end
        A.RefreshKnown();A.RefreshKeys();A.RefreshAura()
        if OutsideCombat() then A.Layout() else Defer() end
        A.Paint();Cooldowns()
    end
    if C_Timer and C_Timer.After then C_Timer.After(.1,Flush) else Flush() end
end
local OnHub
local events={'PLAYER_ENTERING_WORLD','PLAYER_REGEN_ENABLED','PLAYER_REGEN_DISABLED','PLAYER_TARGET_CHANGED','SPELLS_CHANGED',
    'PLAYER_STARTED_MOVING','PLAYER_STOPPED_MOVING','PLAYER_SWING',
    'UPDATE_BINDINGS','UPDATE_MACROS','PLAYER_MOUNT_DISPLAY_CHANGED','SPELL_UPDATE_COOLDOWN',
    'PLAYER_DEAD','PLAYER_ALIVE','PLAYER_UNGHOST','PLAYER_CONTROL_GAINED','PLAYER_CONTROL_LOST'}
function A.OnEvent(_,event,unit,kind,spellID)
    if event=='PLAYER_REGEN_DISABLED' then combatFlag=true elseif event=='PLAYER_REGEN_ENABLED' then combatFlag=false
    elseif event=='PLAYER_ENTERING_WORLD' then combatFlag=nil end
    if not enabled then return end
    if event=='SPELLS_CHANGED' or event=='PLAYER_ENTERING_WORLD' then Queue();return end
    local now=Now()
    -- Combat over: a held (restricted) read is read again.
    if event=='PLAYER_REGEN_ENABLED' and own.held then A.RefreshAura() end
    if event=='UNIT_SPELLCAST_SUCCEEDED' then
        -- Any aspect cast counts (a newly learned one is in the spellbook before SPELLS_CHANGED settles).
        if unit~='player' or not A.TrackCast(own,spellID) then return end
        active,auraReady=own.active,own.ready
    elseif event=='UNIT_AURA' then if unit~='player' then return end;A.RefreshAura()
    elseif event=='UPDATE_BINDINGS' or event=='UPDATE_MACROS' then A.RefreshKeys()
    elseif event=='PLAYER_TARGET_CHANGED' then
        -- F4.RF-P1 (PERF-03): the advice memory resets now (an edge); the paint, which re-reads the target, the range
        -- and the aura, runs once on the next frame however often the target changes in it.
        A.ResetAdvice();A.RepaintSoon();return
    elseif event=='PLAYER_STARTED_MOVING' then
        movingSince=now;local token=epoch
        if C_Timer and C_Timer.After then C_Timer.After(3.05,function() if enabled and token==epoch then A.Paint() end end) end
    elseif event=='PLAYER_STOPPED_MOVING' then movingSince=nil
    elseif event=='PLAYER_SWING' and Number(kind) and Enum and Enum.PlayerSwingType and kind==Enum.PlayerSwingType.Ranged then shotAt=now
    elseif event=='SPELL_UPDATE_COOLDOWN' then Cooldowns();return end
    Tick(HostileTarget());A.Paint(now)
end
-- The hub calls fn(event, ...): the same handler without the frame argument.
OnHub=function(event,...) A.OnEvent(nil,event,...) end
-------------------------------------------------------------------------------
-- Sample drawing (agent T, 2026-10-07; player: "Aspect display bar preview isn't working"). The
-- old eye only forced the advice edge onto the live element for 3 seconds: in Bar mode that is
-- one edge on the secure buttons of learned aspects, so a low-level hunter saw nothing, and a
-- combat-only or Only When Wrong element stayed hidden by its state driver. The eye and the
-- Hunter > Aspects & Range page header now draw the element as configured (Icon, Bar or Current Only)
-- on plain frames that are never secure, so neither touches the bar or calls a protected
-- function, in or out of combat. Learned aspects are drawn; with none learned, every aspect is a
-- sample. Roles: the current aspect (Hawk when there) gets its color border; the next gets the
-- gold advice edge; Cheetah (else the next) the red danger edge. Icon mode: the current aspect with the advice badge.
-------------------------------------------------------------------------------
local SAMPLE_ICONS={hawk='Interface\\Icons\\Spell_Nature_RavenForm',monkey='Interface\\Icons\\Ability_Hunter_AspectOfTheMonkey',
    cheetah='Interface\\Icons\\Ability_Mount_JungleTiger',pack='Interface\\Icons\\Ability_Mount_WhiteTiger',
    beast='Interface\\Icons\\Ability_Mount_PinkTiger',wild='Interface\\Icons\\Spell_Nature_ProtectionformNature'}
local SAMPLE_NAMES={hawk='Aspect of the Hawk',monkey='Aspect of the Monkey',cheetah='Aspect of the Cheetah',
    pack='Aspect of the Pack',beast='Aspect of the Beast',wild='Aspect of the Wild'}
local SAMPLE_KEYS={hawk='1',monkey='2',cheetah='3',pack='4',beast='5',wild='6'}
A.SAMPLE_ICONS=SAMPLE_ICONS
-- The aspects a sample shows, and who plays current / advice / danger.
function A.SampleAspects()
    if not enabled then A.RefreshKnown();A.RefreshKeys() end
    local list={}
    for _,key in ipairs(L.ORDER) do if known[key] then list[#list+1]=key end end
    local sample=#list==0
    if sample then for i,key in ipairs(L.ORDER) do list[i]=key end end
    local cur=list[1]
    for _,key in ipairs(list) do if key=='hawk' then cur=key end end
    local adv,bad
    for _,key in ipairs(list) do if key~=cur and not adv and key~='cheetah' then adv=key end end
    for _,key in ipairs(list) do if key=='cheetah' and key~=adv then bad=key end end
    if not bad then for _,key in ipairs(list) do if key~=cur and key~=adv and not bad then bad=key end end end
    return list,{current=cur,advice=adv,danger=bad},sample
end
local function SampleIcon(parent,keyPoint)
    local f=CreateFrame('Frame',nil,parent);f:EnableMouse(false);Square(f)
    f.key=f:CreateFontString(nil,'OVERLAY');Font(f.key,9)
    if keyPoint=='badge' then f.key:SetPoint('TOP',f,'BOTTOM',0,-1)
    elseif keyPoint=='button' then f.key:SetPoint('TOPRIGHT',f,'TOPRIGHT',-1,-2)
    else f.key:SetPoint('TOPLEFT',f,'TOPLEFT',1,-2) end
    return f
end
-- Draws on host (any plain frame) from its TOPLEFT. Returns the drawn width and height and the
-- element's own anchor size (the live holder's size: the icon, or the whole bar in Bar mode).
local function DrawSample(host,s,header)
    local P=host.fhkAspectSample
    if not P then P={buttons={}};host.fhkAspectSample=P end
    local list,role=A.SampleAspects()
    local size,gap=s.size,s.spacing
    local horizontal=s.orientation~='vertical'
    local single=s.display~='bar'
    local trim=s.display=='icon' and ActiveFormHosts()
    local style=NS.EllesmereIconStyle and NS.EllesmereIconStyle(s)
    -- On the options header a chosen strata would put the icons under the panel: the header keeps its own.
    if style and header then style.strata=nil end
    local ks=NS.EllesmereTextStyle and NS.EllesmereTextStyle(s,'keys',9)
    local function Look(f) if style and NS.ApplyEllesmereIconStyle then NS.ApplyEllesmereIconStyle(f,style) end end
    local function KeyText(fs,key)
        fs:SetText(s.keys and (keys[key] or SAMPLE_KEYS[key]) or '')
        if ks and NS.ApplyEllesmereTextStyle then NS.ApplyEllesmereTextStyle(fs,ks) end
    end
    local function Texture(key) return icons[key] or SAMPLE_ICONS[key] end
    local w,h,aw,ah=0,0,size,size
    -- The single icon (Icon and Current Only), with the advice badge on its corner.
    local v=P.visual
    if single then
        if not v then
            v=SampleIcon(host);v:SetPoint('TOPLEFT',host,'TOPLEFT',0,0);P.visual=v
            P.badge=SampleIcon(v,'badge')
        end
        v:SetSize(size,size);Look(v);v:SetAlpha(1)
        -- Trimmed (Ellesmere's Show Current Aspect on, F10.UPM-ASPECT): the square shows the aspect to switch to.
        local cur=trim and (role.advice or role.current) or role.current
        v.icon:SetTexture(Texture(cur));KeyText(v.key,cur)
        local r,g,b=Color(cur);SetBorder(v.border,r,g,b,1)
        Edge(v,'action',false)
        local badge,adv=P.badge,role.advice
        local half=math.floor(size/2+.5)
        badge:SetSize(half,half);badge:ClearAllPoints();badge:SetPoint('CENTER',v,'TOPRIGHT',0,0)
        if adv and not trim then
            badge.icon:SetTexture(Texture(adv));KeyText(badge.key,adv)
            local br,bg,bb=Color(adv);SetBorder(badge.border,br,bg,bb,1)
            badge:SetAlpha(1)
        else badge:SetAlpha(0) end
        v:Show()
        w,h=size,size
    elseif v then v:Hide() end
    -- The bar (Bar; Current Only draws it expanded under the icon, as on hover).
    local n=0
    if s.display~='icon' then
        local top=s.display=='current' and -size or 0
        for i,key in ipairs(list) do
            local b=P.buttons[i]
            if not b then b=SampleIcon(host,'button');P.buttons[i]=b end
            n=i
            b:SetSize(size,size);b:ClearAllPoints()
            b:SetPoint('TOPLEFT',host,'TOPLEFT',horizontal and (i-1)*(size+gap) or 0,top-(horizontal and 0 or (i-1)*(size+gap)))
            b.icon:SetTexture(Texture(key));Look(b)
            local chosen=key==role.current
            b:SetAlpha((chosen or not s.dim or key==role.danger) and 1 or .55)
            if chosen then local r,g,bl=Color(key);SetBorder(b.border,r,g,bl,1) else NeutralBorder(b.border,0,0,0,1,style or false) end
            KeyText(b.key,key)
            local t=key==role.danger and 'danger' or key==role.advice and 'action' or nil
            Edge(b,t,t=='danger')
            b:Show()
        end
        local long=n*size+math.max(0,n-1)*gap
        local bw,bh=horizontal and long or size,horizontal and size or long
        if s.display=='bar' then w,h,aw,ah=bw,bh,bw,bh else w,h=math.max(size,bw),size+bh end
    end
    for i=n+1,#P.buttons do P.buttons[i]:Hide() end
    -- The aspect name where the live one sits (its anchor box follows the element's size): under
    -- the icon or the bar, beside the icon in Current Only (its drawn bar is under the icon).
    if not P.anchor then P.anchor=CreateFrame('Frame',nil,host);P.anchor:EnableMouse(false);P.anchor:SetPoint('TOPLEFT',host,'TOPLEFT',0,0) end
    P.anchor:SetSize(aw,ah)
    if not P.label then P.label=host:CreateFontString(nil,'OVERLAY');Font(P.label,10) end
    NameAnchor(P.label,P.anchor,s.display)
    P.label:SetText(s.name and not trim and (names[role.current] or SAMPLE_NAMES[role.current]) or '')
    if NS.ApplyEllesmereTextStyle and NS.EllesmereTextStyle then NS.ApplyEllesmereTextStyle(P.label,NS.EllesmereTextStyle(s,'name',10)) end
    if s.name then
        if s.display=='current' then
            local ok,tw=Call(P.label.GetStringWidth,P.label)
            w=math.max(w,aw+4+(ok and Number(tw) and tw or 0))
        else h=math.max(h,ah+16) end
    end
    return w,h,aw,ah
end
-- Draws the element sample from settings s on host; header=true leaves the strata alone.
function A.DrawSample(host,s,header)
    if type(host)~='table' or type(s)~='table' then return 0,0,0,0 end
    local saved=cfg;cfg=s -- Color and Edge read the settings being drawn
    local ok,w,h,aw,ah=pcall(DrawSample,host,s,header)
    cfg=saved
    if ok then return w,h,aw,ah end
    return 0,0,0,0
end
local sampleHost
local function HideSample()
    if not sampleHost then return end
    sampleHost:Hide()
end
-- The eye's sample sits where the element is (same saved position and anchor size).
function A.ShowSample()
    if not previewing or not enabled or not cfg then return end
    if not sampleHost then sampleHost=CreateFrame('Frame',nil,UIParent);sampleHost:EnableMouse(false) end
    sampleHost:SetFrameStrata('MEDIUM')
    local _,_,aw,ah=A.DrawSample(sampleHost,cfg,false)
    sampleHost:SetSize(math.max(1,aw),math.max(1,ah))
    local p=NS.EllesmereAspectSettings().position
    local valid=Table(p) and Text(p.point) and POINTS[p.point] and Text(p.relPoint) and POINTS[p.relPoint] and Number(p.x) and Number(p.y)
    sampleHost:ClearAllPoints()
    sampleHost:SetPoint(valid and p.point or 'CENTER',UIParent,valid and p.relPoint or 'CENTER',valid and p.x or -260,valid and p.y or -160)
    sampleHost:Show()
    if holder then holder:SetAlpha(0) end
    if nameFrame then nameFrame:SetAlpha(0) end
end
function A.SampleState() return {host=sampleHost,previewing=previewing} end
function NS.SyncEllesmereAspects()
    if not OutsideCombat() then Defer();return end
    epoch=epoch+1;queued=false;pending=false;Tick(false)
    NS.CancelAfterCombat(KEY..'.sync')
    NS.OffAll(KEY)
    local s=NS.EllesmereAspectSettings();local _,class=Read(_G.UnitClass,'player')
    enabled=s.enabled and class=='HUNTER'
    if not enabled then
        if holder then
            if type(UnregisterStateDriver)=='function' then UnregisterStateDriver(holder,'visibility') end
            holder:Hide()
        end
        if clicker then
            if type(UnregisterStateDriver)=='function' then UnregisterStateDriver(clicker,'visibility') end
            clicker:Hide()
        end
        for _,b in ipairs(buttons) do Edge(b,nil,false) end
        if visual then Edge(visual,nil,false) end
        -- Turning the element off ends its eye (the eye itself flips off on the page refresh).
        if previewing then previewing=false;HideSample() end
        if NS.SyncEllesmereWarnings then NS.SyncEllesmereWarnings() end
        return
    end
    -- A copy per sync (Paint compares it), the defaults included (they read through the metatable).
    cfg={};for k,v in pairs(DEFAULTS) do cfg[k]=s[k] end;for k,v in pairs(s) do cfg[k]=v end
    local speed=Read(_G.GetUnitSpeed,'player')
    movingSince=Number(speed) and speed>0 and Now() or nil
    local start=Read(NS.GetCursorSwingClock,'ranged')
    shotAt=Number(start) and Now()>=start and Now()-start<3 and start or nil
    Build();A.RefreshKnown();A.RefreshKeys();A.RefreshAura();A.ResetAdvice()
    for _,event in ipairs(events) do
        local useful=not (event=='SPELL_UPDATE_COOLDOWN' and cfg.display=='icon') and
            not (event=='PLAYER_SWING' and cfg.style~='auto')
        if useful and (not C_EventUtils or Yes(Read(C_EventUtils.IsEventValid,event))) then NS.On(event,KEY,OnHub) end
    end
    NS.On('UNIT_AURA',KEY,OnHub,'player');NS.On('UNIT_TARGET',KEY,OnHub,'target')
    -- Cast evidence while combat restricts the aura read (see A.TrackCast).
    if not C_EventUtils or Yes(Read(C_EventUtils.IsEventValid,'UNIT_SPELLCAST_SUCCEEDED')) then NS.On('UNIT_SPELLCAST_SUCCEEDED',KEY,OnHub,'player') end
    A.Layout();A.Paint();Cooldowns();Tick(HostileTarget())
    -- A changed option repaints the eye's sample at once (it stays until the eye is turned off).
    if previewing then A.ShowSample() end
    if NS.SyncEllesmereWarnings then NS.SyncEllesmereWarnings() end
end
-- The Aspect Element eye: the sample as configured, where the element sits, until the eye is
-- turned off, the element is turned off, the page is left or the options close. Plain frames
-- only: safe to show, repaint or end in combat.
function NS.PreviewEllesmereAspects()
    if not enabled or not cfg then return end
    previewing=true
    A.ShowSample();A.Paint()
    if NS.TrackEllesmerePreview then NS.TrackEllesmerePreview('aspectElement',NS.EndEllesmereAspectPreview) end
end
-- The eye's off switch: the sample goes and the live element comes back as its visibility sets it.
function NS.EndEllesmereAspectPreview()
    if not previewing then return end
    previewing=false
    HideSample()
    if NS.TrackEllesmerePreview then NS.TrackEllesmerePreview('aspectElement',nil) end
    if enabled and holder and cfg then
        holder:SetAlpha((cfg.visibility=='mouseover' or cfg.visibility=='alert') and 0 or 1)
        A.Paint()
    end
end
-- Live page preview (agent T, 2026-10-07): the aspect element as configured, with sample
-- aspects, for the Hunter > Aspects & Range tab header (player: "a tab per at the top with
-- preview"). Returns height, width and a repaint function; alone (embedded not set) it repaints
-- itself on every page refresh (Ellesmere's per-page refresh list: nothing runs while the page
-- is not shown). A long vertical bar scales down to fit. Nothing during the search prebuild.
local HEADER_MAX=96 -- tallest drawn sample before it scales down
-- Click-to-scroll (G-NEW-7 5.3): the sample (dimmed while off) and its name lead to their rows.
local PREVIEW_MAP={aspect={'ASPECTS','Aspect Element'},aspectName={'ASPECTS','Aspect Name','Aspect Element'}}
-- L360-01: one box per header host; a rebuild of the same header repaints it (as HunterNextShot.lua's
-- pv.boxes) instead of stacking a new box over the old one. The page refresh is registered once per box.
local previewBoxes=setmetatable({},{__mode='k'})
function NS.BuildEllesmereAspectPreview(parent,width,embedded)
    if type(parent)~='table' or not parent.CreateFontString then return 0 end
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then return 0 end
    local pv=previewBoxes[parent]
    if not pv then
        local box=CreateFrame('Frame',nil,parent);box:EnableMouse(false)
        pv={box=box,w0=1}
        pv.Paint=function()
            local s=NS.EllesmereAspectSettings()
            local owner=pv.owner
            if owner then NS.PreviewPaintBegin(owner,parent) end
            local w,h=A.DrawSample(box,s,true)
            w,h=math.max(1,w),math.max(1,h)
            box:SetSize(w,h)
            local scale=math.min(1,(pv.width-24)/w,HEADER_MAX/h)
            if box.SetScale then box:SetScale(scale) end
            box:ClearAllPoints();box:SetPoint('TOP',parent,'TOP',0,-10/scale)
            box:SetAlpha(s.enabled and 1 or .4) -- an element that is off reads as off
            if owner then
                NS.PreviewHit(owner,box,'aspect')
                local P=box.fhkAspectSample
                if P and P.label then NS.PreviewHit(owner,P.label,'aspectName') end
                NS.PreviewPaintEnd(owner)
            end
            pv.w0=w*scale
            A.PreviewHeight=math.floor(h*scale+20+.5) -- read by the mocked tests
            return A.PreviewHeight
        end
        previewBoxes[parent]=pv
    end
    pv.width=Number(width) and width>0 and width or 600
    pv.owner=NS.PreviewOwner and NS.PreviewOwner('aspect','sample',PREVIEW_MAP)
    pv.box:Show() -- a header refresh may have hidden what an earlier build drew
    local Paint=pv.Paint
    local h=Paint()
    if not embedded and not pv.refresh and type(EUI.RegisterWidgetRefresh)=='function' then
        pv.refresh=true;pcall(EUI.RegisterWidgetRefresh,function() pcall(Paint) end)
    end
    A.PreviewBox=pv.box
    return h,pv.w0,Paint
end
function A.State() return {holder=holder,visual=visual,badge=badge,buttons=buttons,flyout=flyout,key=KEY,enabled=enabled,pending=pending,ticker=NS.DriverHas(PAINT_JOB),name=label,nameFrame=nameFrame} end
function A.Enabled() return enabled end
-- Whether the element shows the Cheetah / Pack combat danger itself (Warnings.lua then stands its
-- text down): only where it is visible in combat, Always, In Combat and Only When Wrong. A
-- Mouseover element sits at alpha 0 in combat (bug 2026-10-07), so the text warning shows.
function A.CoversCombatWarning() return enabled and Table(cfg) and cfg.visibility~='mouseover' or false end
-- In-game probe (INGAME_CHECKLIST P19): /run FHKEllesmereNS.ExplainEllesmereAspect()
-- What the shared aspect read sees (run it once out of combat and once in combat with Cheetah
-- up), the element's state and where the aspect name is. Reads only; prints one chat line each.
function NS.ExplainEllesmereAspect()
    local function Say(v) if not Plain(v) then return 'SECRET' end;return tostring(v) end
    local function Aura(ok,a)
        if not ok then return 'error' end
        if not Plain(a) then return 'SECRET' end
        if a==nil then return 'none' end
        if type(a)~='table' then return type(a) end
        return 'up (spell '..Say(a.spellId)..', from '..Say(a.sourceUnit)..')'
    end
    local okS,secret=Call(C_Secrets and C_Secrets.ShouldAurasBeSecret)
    local _,lockdown=Call(_G.InCombatLockdown)
    print('FHK Aspect: auras secret '..(okS and Say(secret) or 'n/a')..', InCombatLockdown '..Say(lockdown)..', combat event '..tostring(combatFlag))
    for _,key in ipairs({'hawk','cheetah','pack'}) do
        local name=AspectName(key)
        print('  '..key..' ('..tostring(name)..', '..L.SPELLS[key]..'): by name '..
            Aura(Call(C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName,'player',name or '','HELPFUL|PLAYER'))..
            ', by ID '..Aura(Call(C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID,L.SPELLS[key])))
    end
    local key,trusted=A.ReadAura()
    print('  read '..tostring(key)..(trusted and ' (trusted)' or ' (restricted)')..'; element on '..tostring(enabled)..
        ', display '..tostring(cfg and cfg.display)..', visibility '..tostring(cfg and cfg.visibility)..', active '..tostring(active)..
        (own.held and ' (held)' or '')..', covers the warning '..tostring(A.CoversCombatWarning()))
    if label then
        local okV,vis=Call(label.IsVisible,label)
        local okA,alpha=Call(label.GetEffectiveAlpha,label)
        local okT,text=Call(label.GetText,label)
        print('  name on '..tostring(cfg and cfg.name)..', says "'..(okT and Text(text) and text or '')..'", visible '..(okV and Say(vis) or '?')..
            ', effective alpha '..(okA and Say(alpha) or '?'))
    end
    -- F1R-13: the click path. The key-down CVar, what is under the cursor, then each clickable button.
    local okK,keyDown=Call(C_CVar and C_CVar.GetCVarBool,'ActionButtonUseKeyDown')
    local okF,foci=Call(_G.GetMouseFoci)
    local top=okF and Table(foci) and foci[1] or nil
    local okN,topName=Call(top and top.GetName,top)
    print('  click: ActionButtonUseKeyDown '..(okK and Say(keyDown) or '?')..', under the cursor '..(top and (okN and Text(topName) and topName or 'an unnamed frame') or 'nothing'))
    local function Button(tag,b)
        local function R(method,...) local ok,v=Call(b[method],b,...);return ok and Say(v) or '?' end
        local _,spell=Call(b.GetAttribute,b,'spell')
        print('  '..tag..': type '..R('GetAttribute','type')..', spell '..Say(spell)..' (known '..tostring(Known(spell))..'), useOnKeyDown '..R('GetAttribute','useOnKeyDown')..
            ', shown '..R('IsShown')..', visible '..R('IsVisible')..', mouse '..R('IsMouseEnabled')..', level '..R('GetFrameLevel')..(b==top and ', under the cursor' or ''))
    end
    for i,b in ipairs(buttons) do if b.aspect then Button('button '..i..' '..b.aspect,b) end end
    if clicker then Button('click advice',clicker) end
end
-- Static search labels never create settings or frames.
-- Hover tooltips for rows that had none (player, 2026-10-06), see NS.EllesmereTipRows.
local TIPS={['Aspect Element']='An aspect icon or bar: your current aspect, and an edge that shows the aspect to switch to (Hawk in a fight, Cheetah to travel, Monkey when a mob is on you). Move it in Unlock Mode.',
    ['Dim Inactive Aspects']='Aspects you are not in are dimmed.',
    ['Aspect Key Labels']='Shows each aspect\'s key binding on its icon.',
    ['Aspect Name']='Shows the current aspect\'s name: under the icon or the bar, beside the icon in Current Only. With Mouseover it stays visible while the icons wait for the cursor.',
    ['Travel Advice']='Out of combat while you move, advises Aspect of the Cheetah or the Pack.',
    ['Monkey When Mob Is On You']='Advises Aspect of the Monkey while a mob attacks you in melee.',
    ['Melee Style']='How you fight. Ranged keeps Hawk, Ranged + Weave allows Monkey in melee, Melee prefers Monkey. Auto follows your talents.',
    ['Aspect Visibility']='When the element shows: always, in combat, on mouseover, or only when your aspect is wrong.',
    ['Click Advice Out of Combat']='Out of combat, clicking the icon casts the advised aspect. Needs the Icon display and an element visible out of combat (Always or Mouseover).',
    ['Aspect Colors']='The edge color of each advice state.'}
-- Reset Aspects (H-41, F5.N34b): every ASPECTS setting back to its default; whether Aspect Element is on
-- and the position stay (VA-6, N34).
-- Reset Aspects keeps every switch and the position (AGENTS P4, F4.R360-RESETS).
local ASPECT_KEEP={enabled=true,position=true,keys=true,name=true,travel=true,monkey=true,click=true}
function A.ResetSection()
    local s=NS.EllesmereAspectSettings()
    local drop={}
    for k in pairs(s) do if not ASPECT_KEEP[k] then drop[#drop+1]=k end end
    for _,k in ipairs(drop) do s[k]=nil end
    -- The kit's settings cache validates once per table: validate again.
    if NS.InvalidateSettings then NS.InvalidateSettings('aspectAdvisor') end
    NS.EllesmereAspectSettings();NS.SyncEllesmereAspects()
end
A.RESET_KEEPS={'Aspect Element','Aspect Key Labels','Aspect Name','Travel Advice','Monkey When Mob Is On You','Click Advice Out of Combat'}
function NS.AddEllesmereAspectOptions(Row)
    if NS.EllesmereTipRows then Row=NS.EllesmereTipRows(Row,TIPS) end
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then
        local labels={'Aspect Element','Aspect Display','Aspect Key Labels','Aspect Name','Travel Advice','Monkey When Mob Is On You',
            'Melee Style','Aspect Visibility','Click Advice Out of Combat','Aspect Colors','Aspect Border Size','Aspect Icon Zoom','Aspect Edge Size','Aspect Border Style','Aspect Opacity %','Aspect Frame Strata','Aspect Key Text Color','Aspect Name Text Color','Pushed Type','Highlight Type','Aspect Buttons Interactions Color','Class Colored Aspect Buttons Interactions','Reset Aspects'}
        for i=1,#labels,2 do Row({type='label',text=labels[i]},labels[i+1] and {type='label',text=labels[i+1]} or EUI.BlankRowCfg()) end
        return
    end
    local function Settings() return NS.EllesmereAspectSettings() end
    local function Off() return not Settings().enabled end
    local function NotBar() return Off() or Settings().display=='icon' end
    local function Set(k,v)
        if LIMITS[k] then if not Number(v) or v<LIMITS[k][1] or v>LIMITS[k][2] then return end
        elseif CHOICES[k] then if not Text(v) or not CHOICES[k][v] then return end
        elseif type(DEFAULTS[k])=='boolean' then if not Plain(v) or type(v)~='boolean' then return end end
        Settings()[k]=v;NS.SyncEllesmereAspects()
    end
    local function Toggle(text,k,disabled)
        return {type='toggle',text=text,getValue=function() return Settings()[k] end,setValue=function(v) Set(k,v) end,disabled=disabled,disabledTooltip='Aspect Element'}
    end
    local function Drop(text,k,values,order,disabled)
        return {type='dropdown',text=text,values=values,order=order,getValue=function() return Settings()[k] end,setValue=function(v) Set(k,v) end,disabled=disabled,disabledTooltip='Aspect Element'}
    end
    -- Ellesmere's row tools: the eye previews, inline swatches carry the edge colours, and the
    -- cog holds the layout (size, spacing, orientation, dimming), as on native pages.
    local function Swatch(key,text)
        return {tooltip=text,hasAlpha=false,getValue=function()
            local saved=cfg;cfg=Settings();local r,g,b=Color(key);cfg=saved;return r,g,b,1
        end,setValue=function(r,g,b)
            if not Number(r) or not Number(g) or not Number(b) or r<0 or r>1 or g<0 or g>1 or b<0 or b>1 then return end
            local s=Settings();s.colors=Table(s.colors) and s.colors or {};s.colors[key]={r,g,b};NS.SyncEllesmereAspects()
        end}
    end
    local element=Toggle('Aspect Element','enabled')
    element.swatches={Swatch('action','Advice Edge Color'),Swatch('danger','Danger Edge Color')}
    -- No timer (agent T, 2026-10-07): the sample stays until the eye is turned off, like the other eyes.
    element.preview={tip='Preview the aspect element as set up (Icon, Bar or Current Only)',show=NS.PreviewEllesmereAspects,hide=NS.EndEllesmereAspectPreview,disabled=Off,disabledTooltip='Aspect Element'}
    local display=Drop('Aspect Display','display',{icon='Icon',bar='Bar',current='Current Only'},{'icon','bar','current'},Off)
    display.tooltip='Icon: the current aspect. Bar: every learned aspect. Current Only: the current aspect; hover it for the learned bar. While Ellesmere\'s Show Current Aspect is on, Icon shows only the aspect to switch to, with its edge.'
    local barTip='Aspect Display: Bar or Current Only'
    display.cog={title='Aspect Layout',rows={
        {type='slider',label='Icon Size',min=20,max=48,step=1,get=function() return Settings().size end,set=function(v) Set('size',v) end},
        {type='slider',label='Bar Spacing',min=0,max=12,step=1,get=function() return Settings().spacing end,set=function(v) Set('spacing',v) end,
            disabled=NotBar,disabledTooltip=barTip},
        {type='dropdown',label='Bar Orientation',values={horizontal='Horizontal',vertical='Vertical'},order={'horizontal','vertical'},
            get=function() return Settings().orientation end,set=function(v) Set('orientation',v) end,disabled=NotBar,disabledTooltip=barTip},
        {type='toggle',label='Dim Inactive Aspects',get=function() return Settings().dim end,set=function(v) Set('dim',v) end,
            disabled=NotBar,disabledTooltip=barTip}}}
    Row(element,display)
    Row(Toggle('Aspect Key Labels','keys',Off),Toggle('Aspect Name','name',Off))
    Row(Toggle('Travel Advice','travel',Off),Toggle('Monkey When Mob Is On You','monkey',Off))
    Row(Drop('Melee Style','style',{auto='Auto',ranged='Ranged',weave='Ranged + Weave',melee='Melee'},{'auto','ranged','weave','melee'},Off),
        Drop('Aspect Visibility','visibility',{always='Always',combat='In Combat',mouseover='Mouseover',alert='Only When Wrong'},{'always','combat','mouseover','alert'},Off))
    local colors={}
    for _,key in ipairs(L.ORDER) do colors[#colors+1]=Swatch(key,key:gsub('^%l',string.upper)..' Edge Color') end
    -- B1 (F1.11, the player's report): the click needs the element on, the Icon display (the bar
    -- buttons cast by themselves) and an element that is visible and takes the mouse out of combat
    -- (In Combat and Only When Wrong hide it there). The reason names the condition that blocks it.
    local function NoClick()
        local s=Settings()
        if not s.enabled then return 'Aspect Element' end
        if s.display~='icon' then return 'This option requires Aspect Display set to Icon' end
        if s.visibility=='combat' or s.visibility=='alert' then return 'This option requires Aspect Visibility set to Always or Mouseover' end
    end
    local click=Toggle('Click Advice Out of Combat','click',function() return NoClick()~=nil end)
    click.disabledTooltip=NoClick
    Row(click,
        {type='multiSwatch',text='Aspect Colors',swatches=colors,disabled=Off,disabledTooltip='Aspect Element'})
    -- The buttons' pushed / highlight art (patch 2 B6).
    if NS.EllesmereButtonFeelRows then NS.EllesmereButtonFeelRows(Row,'Aspect Buttons',Settings,NS.SyncEllesmereAspects,{disabled=Off,why='Aspect Element'}) end
    if NS.EllesmereIconStyleRows then NS.EllesmereIconStyleRows(Row,'Aspect',Settings,NS.SyncEllesmereAspects,{edge=true,disabled=Off,why='Aspect Element'}) end
    if NS.EllesmereTextStyleRow then
        Row(NS.EllesmereTextStyleRow('Aspect Key',Settings,'keys',9,NS.SyncEllesmereAspects,{disabled=Off,why='Aspect Element'}),
            NS.EllesmereTextStyleRow('Aspect Name',Settings,'name',10,NS.SyncEllesmereAspects,{disabled=Off,why='Aspect Element'}))
    end
    -- The section's one Reset, alone on its last row (H-41, N34); the move tooltip and Unlock Mode carry the position.
    local tip='Restores the aspect look, layout, style, visibility and colors. Aspect Element, the key labels, the name, Travel Advice, Monkey When Mob Is On You, Click Advice Out of Combat and the position stay as they are.'
    local reset=NS.EllesmereSectionReset and NS.EllesmereSectionReset('Aspects',A.ResetSection,tip,A.RESET_KEEPS)
        or {type='button',text='Reset Aspects',tooltip=tip,onClick=A.ResetSection,resetKeeps=A.RESET_KEEPS}
    reset.solo=true
    Row(reset,EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
end
NS.On('PLAYER_LOGIN',KEY..'.boot',function() NS.Off('PLAYER_LOGIN',KEY..'.boot');NS.SyncEllesmereAspects() end)
if NS.HunterTalents and NS.HunterTalents.OnChange then NS.HunterTalents.OnChange(function() if enabled and cfg.style=='auto' then Queue() end end) end

