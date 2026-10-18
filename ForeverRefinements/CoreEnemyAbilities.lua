if EUI_CLIENT_BLOCKED then return end
-- Enemy Abilities (core: every class; G-NEW-43 Part A, scopes/G-NEW-43-enemy-ability-icons.md Revision 4; ROADMAP
-- F4.G43). Nameplates > Display > ENEMY ABILITIES, off by default.
-- The moment an enemy uses an ability, its icon pops in beside that enemy's nameplate with a sweep for their global
-- cooldown (1.5 s, 1.0 s for a plain ROGUE: an estimate, the spell id is secret); as an option the last 2 to 4 slide
-- outward and dim (the look of Recent Action History). Ellesmere's cast bar stays the host for anything during a cast:
-- we never listen to UNIT_SPELLCAST_START and draw no cast bar.
-- Technique credit: passing the secret spell id straight into the C_Spell display calls is the technique of tarolg's
-- Forever Simple GCD (MIT). No FGCD code was read; this file is written from the Forever API docs and FrameXML.
-- Tier A only: Blizzard events through the kit hub (UNIT_SPELLCAST_SUCCEEDED, UNIT_FACTION and UNIT_FLAGS registered
-- per nameplate token, so the engine filters units), C_Spell.GetSpellTexture / GetSpellName / IsAutoRepeatSpell
-- (AllowedWhenTainted: they take a secret id), our own frames, the shared anchor NS.PlateAnchorFrame (CorePlateAnchor.lua,
-- TIER_C section 6 R19, unchanged) and EllesmereUI.MakeBorder for the fixed black border. No hook, no `_` read, no read
-- of Ellesmere's plates or saved keys of our own ("Below" is a fixed -14 px under the bar).
-- Secret safety (scope s6): the event's unitTarget and castGUID are never read (each token's handler knows its token);
-- spellID is compared only when plain (Auto Shot 75, Shoot 5019), else only passed on; the texture, name and auto-repeat
-- answers only reach SetTexture, SetText and SetAlphaFromBoolean, and nothing reads them back (no GetText, GetTexture,
-- string widths; nothing anchors to the name). A secret nameplate token is dropped and counted.
-- Cost: off, no event, no driver job, no frame. On: NAME_PLATE_UNIT_ADDED / _REMOVED on the shared hub (and
-- PLAYER_TARGET_CHANGED with Target Only), one per-token hub for the cast and re-check events of each plate that can
-- qualify (at most 40 hub frames a session), a one-frame settle job after a plate is added or its anchor hides. The
-- strip pool (12 strips of 4 cells: 156 frames with the borders) is built once, out of combat, when the feature first
-- turns on; a qualifying plate with no free strip draws nothing and its casts count in state.dropped. No OnUpdate: the
-- sweep is a Cooldown frame, the slide and the fade are AnimationGroups (two per cell: the slide's offset must end with
-- it, and Reduce Motion skips the slide entirely). The dev kit reads NS.EnemyAbilityState().
-- G-NEW-43B and G-NEW-43C reuse: NS.EnemyAbilitySettings(), NS.EnemyAbilityQualifies(token),
-- NS.EnemyAbilityPlaceNewest(frame, token[, anchor]), NS.EnemyAbilityTracked(), E.RESTORE (the Reset's keys).
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
local E={}
NS.EnemyAbilities=E
local KEY='enemyAbilities'
local TARGET_KEY='enemyAbilities.target'
local BUILD='enemyAbilities.build'
local SETTLE='enemyAbilities.settle'
local WHY='Enemy Abilities'
local SHOW_ON={target='Target Only',players='Enemy Players',all='All Enemies'}
local SHOW_ORDER={'target','players','all'}
local POSITIONS={topright='Top Right',right='Right',left='Left',below='Below'}
local POSITION_ORDER={'topright','right','left','below'}
local DEFAULTS={enabled=false,showOn='players',position='topright',x=0,y=0,size=32,count=1,hold=3,sweep=true,name=false}
local LIMITS={x={-100,100},y={-100,100},size={16,64},count={1,4},hold={1,10}}
local RESTORE={'size','count','hold'} -- Reset Enemy Abilities: look and tuning only (P4, SRR-22)
local STRIPS,CELLS=12,4
local GAP=2          -- px between two icons
local EDGE=2         -- px between the plate and the strip
local BELOW_Y=-14    -- Below: a fixed offset under the bar, never a read of Ellesmere's cast bar (SRC-18)
local COMBAT_ICON=18 -- Extra Combat Icons: its 12 px icon at the bar's top right (Companion.lua PlateOverlay)
local DIM=.45        -- older icons (Recent Action History's olderOpacity)
local POP=.2         -- s, the pop and the slide
local FADE=.3        -- s, the fade-out after Show For
local GCD_ROGUE,GCD_OTHER=1,1.5
local AUTO_SHOT,SHOOT=75,5019 -- Wowhead Forever spell=75 (Auto Shot) and spell=5019 (Shoot)
local FALLBACK='Interface\\Icons\\INV_Misc_QuestionMark'
local NAME_FONT=9
E.DEFAULTS,E.LIMITS,E.SHOW_ON,E.POSITIONS,E.RESTORE=DEFAULTS,LIMITS,SHOW_ON,POSITIONS,RESTORE
E.STRIPS,E.CELLS,E.BELOW_Y,E.GAP,E.EDGE=STRIPS,CELLS,BELOW_Y,GAP,EDGE
-- Auto Shot when the spell id is secret (scope s5 (b)): hide the icon through SetAlphaFromBoolean on
-- C_Spell.IsAutoRepeatSpell. Off until probe P-G43-3 shows the answer is usable and on which alpha scale: an unknown
-- answer stays safe, so enemy Auto Shots show (Forever Simple GCD's behaviour) rather than every icon risking alpha 0.
E.autoShotSecretHide=false
local IsSecret=NS.IsSecret

-- Settings: the profile key enemyAbilities (Profiles.lua PROFILE_KEYS). Missing reads as the defaults and nothing is
-- written until a setter runs.
local function Range(t,k,lo,hi)
    local v=rawget(t,k)
    if v~=nil and (IsSecret(v) or type(v)~='number' or v~=v or v<lo or v>hi) then t[k]=nil end
end
local function Validate(t)
    for _,k in ipairs({'enabled','sweep','name'}) do local v=rawget(t,k);if v~=nil and type(v)~='boolean' then t[k]=nil end end
    local v=rawget(t,'showOn');if v~=nil and not SHOW_ON[v] then t.showOn=nil end
    v=rawget(t,'position');if v~=nil and not POSITIONS[v] then t.position=nil end
    for k,r in pairs(LIMITS) do Range(t,k,r[1],r[2]) end
end
local function Settings(create)
    if not create then
        local db=_G.FHKEllesmereDB
        if type(db)~='table' or type(db[KEY])~='table' then return DEFAULTS end
    end
    return NS.Settings(KEY,DEFAULTS,Validate)
end
E.Settings=Settings
-- 43B / 43C: the live settings (read only: Ability Icon Size, Ability Position, the X and Y offsets).
function NS.EnemyAbilitySettings() return Settings() end

-- Live state (the dev kit and the tests read it through NS.EnemyAbilityState).
local S={on=false,events=0,drawn=0,dropped=0,secretUnits=0,autoDropped=0,lookupErrors=0,frames=0}
local strips,free={}, {}   -- the pool, the idle strips
local bound={}             -- token -> its strip
local bases={}             -- token -> its Blizzard base plate (every plate seen while on)
local waiting={}           -- token -> true: qualifies, subscribed, no strip free
local gcd={}               -- token -> GCD length for its class (per binding)
local keys,handlers={}, {} -- token -> its hub key and handler, built once per token
local settle={}            -- token -> true: place again next frame
local targetToken          -- Target Only: the token whose plate is the target's
local built=false
local TOKENS
local NEEDS={'UnitCanAttack','UnitIsPlayer','UnitClass','GetTime'}
local function Ready()
    for i=1,#NEEDS do if type(_G[NEEDS[i]])~='function' then return false end end
    local P,C=_G.C_NamePlate,_G.C_Spell
    return type(P)=='table' and type(P.GetNamePlateForUnit)=='function' and type(C)=='table' and type(C.GetSpellTexture)=='function'
end
local function PlateFor(token)
    local P=_G.C_NamePlate
    local get=type(P)=='table' and P.GetNamePlateForUnit
    if type(get)~='function' then return nil end
    local b=get(token)
    if type(b)~='table' or IsSecret(b) then return nil end
    -- A forbidden plate (or an unreadable answer) is never touched.
    local fb=b.IsForbidden
    if type(fb)=='function' then local v=fb(b);if IsSecret(v) or v==true then return nil end end
    return b
end

-------------------------------------------------------------------------------
-- Placement: the strip beside the frame NS.PlateAnchorFrame gives, as a fully anchored rect (two points and the
-- width), the form Class Icons uses, since one point plus a size can render displaced in the plate tree.
-------------------------------------------------------------------------------
-- Our own neighbours on this plate: Class Icons on the same side, Extra Combat Icons at the top right (scope s5).
local function Neighbour(token,pos)
    local dx,dy=0,0
    if token==nil then return dx,dy end
    local ci=NS.NameplateClassIcons
    local icon=ci and ci.Active and ci.Active()[token]
    if icon and icon:IsShown() and NS.EllesmereNameplateClassIconSettings then
        local cs=NS.EllesmereNameplateClassIconSettings()
        local side=cs.side
        if pos=='right' and side=='right' then dx=cs.size+math.abs(cs.x)+EDGE
        elseif pos=='left' and side=='left' then dx=-(cs.size+math.abs(cs.x)+EDGE)
        elseif pos=='below' and side=='bottom' then dy=-(cs.size+math.abs(cs.y)+EDGE)
        elseif pos=='topright' and side=='top' then dy=cs.size+math.abs(cs.y)+EDGE end
    end
    local db=_G.FHKEllesmereDB
    if pos=='topright' and type(db)=='table' and db.extraCombatIcons==true then dx=dx+COMBAT_ICON end
    return dx,dy
end
-- f as a rect of width w beside anchor; shift moves a Below rect along the strip (the newest slot of a centred strip).
local function Points(f,anchor,s,token,w,shift)
    local pos,size=s.position,s.size
    local nx,ny=Neighbour(token,pos)
    local x,y,half=s.x+nx,s.y+ny,size/2
    f:ClearAllPoints()
    if pos=='right' then
        f:SetPoint('TOPLEFT',anchor,'RIGHT',EDGE+x,y+half);f:SetPoint('BOTTOMLEFT',anchor,'RIGHT',EDGE+x,y-half)
    elseif pos=='left' then
        f:SetPoint('TOPRIGHT',anchor,'LEFT',-EDGE+x,y+half);f:SetPoint('BOTTOMRIGHT',anchor,'LEFT',-EDGE+x,y-half)
    elseif pos=='below' then
        f:SetPoint('TOP',anchor,'BOTTOM',x+(shift or 0),BELOW_Y+y);f:SetPoint('BOTTOM',anchor,'BOTTOM',x+(shift or 0),BELOW_Y+y-size)
    else -- topright: the strip's bottom left at the bar's top right
        f:SetPoint('BOTTOMLEFT',anchor,'TOPRIGHT',EDGE+x,EDGE+y);f:SetPoint('TOPLEFT',anchor,'TOPRIGHT',EDGE+x,EDGE+y+size)
    end
    f:SetWidth(w)
end
local function Width(s) return s.count*s.size+(s.count-1)*GAP end
E.Points,E.Width=Points,Width
-- 43B / 43C: points frame (ours) as the newest icon's square on token's plate, with Part A's Ability Position, X/Y
-- offsets, neighbours and Ability Icon Size. anchor defaults to NS.PlateAnchorFrame(token). True when placed.
function NS.EnemyAbilityPlaceNewest(frame,token,anchor)
    if type(frame)~='table' or type(token)~='string' or IsSecret(token) then return false end
    if anchor==nil and NS.PlateAnchorFrame then anchor=NS.PlateAnchorFrame(token) end
    if type(anchor)~='table' then return false end
    local s=Settings()
    Points(frame,anchor,s,token,s.size,s.position=='below' and -(Width(s)-s.size)/2 or 0)
    return true
end
-- A cell at slot pos of its strip (0 = the newest, at the plate's side).
local function CellAt(c,strip,pos,s,left)
    local off=pos*(s.size+GAP)
    c:ClearAllPoints()
    if left then c:SetPoint('TOPRIGHT',strip,'TOPRIGHT',-off,0);c:SetPoint('BOTTOMRIGHT',strip,'BOTTOMRIGHT',-off,0)
    else c:SetPoint('TOPLEFT',strip,'TOPLEFT',off,0);c:SetPoint('BOTTOMLEFT',strip,'BOTTOMLEFT',off,0) end
    c:SetWidth(s.size)
end

-------------------------------------------------------------------------------
-- The pool: built once, out of combat (the kit's combat queue).
-------------------------------------------------------------------------------
local function NameFont(fs)
    local path=EUI.GetFontPath and EUI.GetFontPath('nameplates') or 'Fonts\\FRIZQT__.TTF'
    fs:SetFont(path,NAME_FONT,'OUTLINE')
end
local function NewCell(strip)
    local c=CreateFrame('Frame',nil,strip)
    c:EnableMouse(false);c:Hide()
    c.icon=c:CreateTexture(nil,'ARTWORK');c.icon:SetAllPoints(c)
    c.icon:SetTexCoord(.07,.93,.07,.93)
    c.cd=CreateFrame('Cooldown',nil,c,'CooldownFrameTemplate');c.cd:SetAllPoints(c)
    if c.cd.SetHideCountdownNumbers then c.cd:SetHideCountdownNumbers(true) end
    if c.cd.SetDrawBling then c.cd:SetDrawBling(false) end
    -- The fixed black 1 px border (SRR-23: no colour token, no swatch).
    if type(EUI.MakeBorder)=='function' then c.border=EUI.MakeBorder(c,0,0,0,1) end
    -- The optional spell name: a fixed width and one line, set before any text; never measured, nothing anchors to it.
    c.name=c:CreateFontString(nil,'OVERLAY')
    NameFont(c.name)
    if c.name.SetMaxLines then c.name:SetMaxLines(1) end
    c.name:SetJustifyH('CENTER');c.name:SetPoint('TOP',c,'BOTTOM',0,-1);c.name:Hide()
    -- The slide and pop (skipped with Reduce Motion), then a fade after Show For that hides the cell.
    local slide=c:CreateAnimationGroup()
    c.move=slide:CreateAnimation('Translation');c.move:SetOrder(1);c.move:SetDuration(POP);c.move:SetSmoothing('OUT')
    c.pop=slide:CreateAnimation('Alpha');c.pop:SetOrder(1);c.pop:SetDuration(POP);c.pop:SetSmoothing('OUT')
    slide:SetScript('OnFinished',function()
        c.sliding=false
        if c.strip then CellAt(c,c.strip,c.pos,Settings(),c.left) end
        c:SetAlpha(c.alphaTo or 1)
    end)
    local fade=c:CreateAnimationGroup()
    c.fadeA=fade:CreateAnimation('Alpha');c.fadeA:SetOrder(1);c.fadeA:SetDuration(FADE);c.fadeA:SetToAlpha(0)
    fade:SetScript('OnFinished',function() c.live=false;c.name:Hide();c:Hide() end)
    c.slide,c.fade,c.strip=slide,fade,strip
    return c
end
local function Build()
    if built then return end
    local parent=_G.UIParent
    for i=1,STRIPS do
        local strip=CreateFrame('Frame',nil,parent)
        strip:EnableMouse(false);strip:Hide()
        strip.cells,strip.head={},0
        for k=1,CELLS do strip.cells[k]=NewCell(strip) end
        strips[i]=strip;free[#free+1]=strip
    end
    built=true
end
E.Build=Build

-------------------------------------------------------------------------------
-- Strips on plates.
-------------------------------------------------------------------------------
local function Restyle(strip,s)
    local left=s.position=='left'
    for k=1,CELLS do
        local c=strip.cells[k]
        local pos=(strip.head-k)%CELLS
        c.left,c.pos=left,pos
        if c.sliding then c.slide:Stop();c.sliding=false end
        CellAt(c,strip,pos,s,left)
        c.name:SetWidth(s.size*3)
        if not s.sweep then c.cd:Clear() end
        if not s.name or pos>0 then c.name:Hide() end
        if c.live and pos<s.count then c:SetAlpha(pos==0 and 1 or DIM)
        else c.fade:Stop();c.live=false;c:Hide() end
    end
end
local function Place(token)
    local strip=bound[token]
    if not strip then return end
    local base=bases[token]
    -- The plate went away or was recycled for another unit: release (the next ADDED re-qualifies).
    if base==nil or PlateFor(token)~=base then return E.Unbind(token) end
    local anchor,host
    if NS.PlateAnchorFrame then anchor,host=NS.PlateAnchorFrame(token,base) end
    if not anchor then return E.Unbind(token) end
    if host==base then host=nil end
    strip.anchor,strip.host=anchor,host
    if host and NS.WatchPlateAnchor then NS.WatchPlateAnchor(host) end
    local s=Settings()
    Points(strip,anchor,s,token,Width(s),0)
    strip:SetHeight(s.size)
end
-- Placed again on the next frame: Ellesmere fills its plate in the same NAME_PLATE_UNIT_ADDED, and a host that hides is
-- a plate switching mode; one driver job that ends itself.
local function SettleTick()
    NS.Driver(SETTLE,nil)
    for token in pairs(settle) do settle[token]=nil;Place(token) end
    -- A strip freed since: a qualifying plate still without one takes it (never inside a loop over bound).
    for t in pairs(waiting) do
        if #free==0 then break end
        waiting[t]=nil
        if bases[t] then E.Acquire(t) end
    end
end
-- The one settle job (one frame, then it ends itself).
local function ArmSettle() NS.Driver(SETTLE,SettleTick) end
local function Settle(token)
    if not bound[token] then return end
    settle[token]=true
    ArmSettle()
end
local function HostHidden(host)
    for token,strip in pairs(bound) do if strip.host==host then Settle(token) end end
end
local function Release(token)
    local strip=bound[token]
    if not strip then return end
    bound[token]=nil;settle[token]=nil
    for k=1,CELLS do
        local c=strip.cells[k]
        c.slide:Stop();c.fade:Stop();c.sliding,c.live,c.at=false,false,nil
        c.cd:Clear();c.name:Hide();c:Hide()
    end
    strip:Hide();strip:ClearAllPoints()
    strip.token,strip.anchor,strip.host,strip.head=nil,nil,nil,0
    free[#free+1]=strip
    -- A qualifying plate still without a strip takes the one freed, on the next frame (SettleTick).
    if next(waiting)~=nil then ArmSettle() end
end
function E.Acquire(token)
    if bound[token] then return bound[token] end
    local strip=built and table.remove(free) or nil
    if not strip then waiting[token]=true;return nil end
    waiting[token]=nil
    local base=bases[token]
    strip:SetParent(base)
    strip:SetFrameLevel((base.GetFrameLevel and base:GetFrameLevel() or 0)+20)
    strip.token,strip.head=token,0
    bound[token]=strip
    Restyle(strip,Settings())
    strip:Show()
    Place(token)
    Settle(token)
    return strip
end
-- The GCD length for a binding: 1.0 s for a plain ROGUE, else 1.5 s (a secret class is 1.5 s).
local function Gcd(token)
    local _,class=_G.UnitClass(token)
    if not IsSecret(class) and class=='ROGUE' then return GCD_ROGUE end
    return GCD_OTHER
end

-------------------------------------------------------------------------------
-- The cast: one pcall boundary round the C_Spell calls (an API given a secret), three setters, one SetCooldown, the
-- animations. No allocation: the slot ring is fixed and the handler already exists.
-------------------------------------------------------------------------------
local wantName,wantAuto=false,false
local function Lookup(spellID)
    local C=_G.C_Spell
    local icon=C.GetSpellTexture(spellID)
    local name,auto
    if wantName then name=C.GetSpellName(spellID) end
    if wantAuto then auto=C.IsAutoRepeatSpell(spellID) end
    return icon,name,auto
end
local function Cast(token,spellID)
    S.events=S.events+1
    local strip=bound[token]
    if not strip then S.dropped=S.dropped+1;return end
    local secret=IsSecret(spellID)
    -- Enemy Auto Shot and Shoot would flood the strip: dropped while the id is plain (a comparison on a plain value only).
    if not secret and (spellID==AUTO_SHOT or spellID==SHOOT) then S.autoDropped=S.autoDropped+1;return end
    local s=NS.Settings(KEY,DEFAULTS,Validate)
    wantName=s.name==true
    wantAuto=secret and E.autoShotSecretHide==true
    local ok,icon,name,auto=pcall(Lookup,spellID)
    if not ok then icon,name,auto=nil,nil,nil;S.lookupErrors=S.lookupErrors+1 end
    local calm=NS.EllesmereReduceMotion and NS.EllesmereReduceMotion()==true or false
    local left=s.position=='left'
    local count,hold=s.count,s.hold
    local step=(left and -1 or 1)*(s.size+GAP)
    local now=_G.GetTime()
    local cells=strip.cells
    local head=strip.head%CELLS+1
    strip.head=head
    for k=1,CELLS do
        local c=cells[k]
        if c.sliding then c.slide:Stop();c.sliding=false end
        local pos=(head-k)%CELLS
        c.left,c.pos=left,pos
        if k==head then
            c.at,c.live=now,true
            if type(icon)=='nil' then c.icon:SetTexture(FALLBACK) else c.icon:SetTexture(icon) end
            if wantAuto and ok and type(auto)=='boolean' then c.icon:SetAlphaFromBoolean(auto,0,1) else c.icon:SetAlpha(1) end
            if wantName then
                if type(name)=='nil' then c.name:SetText('') else c.name:SetText(name) end
                c.name:Show()
            else c.name:Hide() end
            if s.sweep then c.cd:SetCooldown(now,gcd[token] or GCD_OTHER) end
        else c.name:Hide() end
        if c.live and pos<count then
            local to=pos==0 and 1 or DIM
            c.alphaTo=to
            if calm then
                CellAt(c,strip,pos,s,left);c:SetAlpha(to)
            else
                CellAt(c,strip,pos==0 and 0 or pos-1,s,left)
                c.move:SetOffset(pos==0 and 0 or step,0)
                c.pop:SetFromAlpha(pos==0 and 0 or (pos==1 and 1 or DIM));c.pop:SetToAlpha(to)
                c.sliding=true;c.slide:Play()
            end
            c.fade:Stop()
            local delay=c.at+hold-now
            if delay<POP then delay=POP end
            c.fadeA:SetStartDelay(delay);c.fadeA:SetFromAlpha(to)
            c:Show();c.fade:Play()
        elseif c.live then
            c.fade:Stop();c.live=false;c:Hide()
        end
    end
    S.drawn=S.drawn+1
end
E.Cast=Cast

-------------------------------------------------------------------------------
-- Who qualifies, and the per-token subscriptions.
-------------------------------------------------------------------------------
local function Attackable(token)
    local v=_G.UnitCanAttack('player',token)
    return not IsSecret(v) and v==true
end
local function IsPlayer(token)
    local v=_G.UnitIsPlayer(token)
    return not IsSecret(v) and v==true
end
-- True when the plate of token shows abilities under Show On (plain reads only; unknown is no).
local function Qualifies(token,s)
    if type(token)~='string' or IsSecret(token) then return false end
    s=s or Settings()
    if s.showOn=='target' then
        local base=bases[token]
        if base==nil or base~=PlateFor('target') then return false end
        return Attackable(token)
    end
    if not Attackable(token) then return false end
    return s.showOn=='all' or IsPlayer(token)
end
E.Qualifies=Qualifies
-- 43B / 43C: true when Enemy Abilities is on and token's plate qualifies under Show On.
function NS.EnemyAbilityQualifies(token) return Settings().enabled==true and Qualifies(token) end
-- 43B / 43C: token -> its strip for every plate drawing now (read only).
function NS.EnemyAbilityTracked() return bound end

local Recheck
local function Handler(token)
    local fn=handlers[token]
    if fn then return fn end
    fn=function(event,_,_,spellID)
        if event=='UNIT_SPELLCAST_SUCCEEDED' then Cast(token,spellID) else Recheck(token) end
    end
    handlers[token],keys[token]=fn,KEY..':'..token
    return fn
end
local function Bind(token,s)
    local fn=Handler(token)
    if s.showOn~='target' then NS.On('UNIT_SPELLCAST_SUCCEEDED',keys[token],fn,token) end
    if not bound[token] then
        gcd[token]=Gcd(token)
        E.Acquire(token)
    end
end
function E.Unbind(token)
    waiting[token]=nil
    if keys[token] then NS.Off('UNIT_SPELLCAST_SUCCEEDED',keys[token]) end
    Release(token)
end
Recheck=function(token)
    if not S.on or bases[token]==nil then return end
    local s=Settings()
    if Qualifies(token,s) then Bind(token,s) else E.Unbind(token) end
end
E.Recheck=Recheck
-- A plate that can come to qualify hears its own faction and flag changes (a duel makes a friend attackable).
local function Watch(token,s)
    if s.showOn=='target' then return end
    if s.showOn=='players' and not IsPlayer(token) then return end
    local fn=Handler(token)
    NS.On('UNIT_FACTION',keys[token],fn,token)
    NS.On('UNIT_FLAGS',keys[token],fn,token)
end
local function OnAdded(_,token)
    if IsSecret(token) then S.secretUnits=S.secretUnits+1;return end
    if type(token)~='string' then return end
    local base=PlateFor(token)
    if not base then return end
    -- The same token added again (no REMOVED seen): a fresh start for it.
    if bound[token] or waiting[token] then E.Unbind(token) end
    bases[token]=base
    local s=Settings()
    if s.showOn=='target' then
        if Qualifies(token,s) then
            if targetToken and targetToken~=token then E.Unbind(targetToken) end
            targetToken=token;Bind(token,s)
        end
        return
    end
    Watch(token,s)
    Recheck(token)
end
E.OnAdded=OnAdded
local function OffToken(token)
    local k=keys[token]
    if k then NS.Off('UNIT_SPELLCAST_SUCCEEDED',k);NS.Off('UNIT_FACTION',k);NS.Off('UNIT_FLAGS',k) end
end
local function OnRemoved(_,token)
    if IsSecret(token) or type(token)~='string' then return end
    E.Unbind(token)
    OffToken(token)
    bases[token],gcd[token]=nil,nil
    if targetToken==token then targetToken=nil end
end
-- Target Only: the target's plate by frame identity among the plates seen (at most 40, on a target change only).
local function OnTarget()
    local tp=PlateFor('target')
    local found
    if tp then for token,base in pairs(bases) do if base==tp then found=token;break end end end
    if found and not Attackable(found) then found=nil end
    if targetToken and targetToken~=found then E.Unbind(targetToken) end
    targetToken=found
    if found then Bind(found,Settings()) end
end
E.OnTarget=OnTarget
local function TargetEvent(event,_,_,spellID)
    if event=='UNIT_SPELLCAST_SUCCEEDED' then
        if targetToken then Cast(targetToken,spellID) else S.events=S.events+1;S.dropped=S.dropped+1 end
    else OnTarget() end
end

-------------------------------------------------------------------------------
-- On, off, and a fresh start.
-------------------------------------------------------------------------------
local function ClearAll()
    for t in pairs(waiting) do waiting[t]=nil end
    for token in pairs(bound) do Release(token) end
    for token in pairs(keys) do OffToken(token) end
    for t in pairs(settle) do settle[t]=nil end
    for t in pairs(gcd) do gcd[t]=nil end
    for t in pairs(bases) do bases[t]=nil end
    targetToken=nil
end
-- Every visible nameplate (nameplate1..40), after a build or a Show On change.
local function Rescan()
    ClearAll()
    if not TOKENS then TOKENS={};for i=1,40 do TOKENS[i]='nameplate'..i end end
    for i=1,#TOKENS do if PlateFor(TOKENS[i]) then OnAdded(nil,TOKENS[i]) end end
    if Settings().showOn=='target' then OnTarget() end
end
local function BuildAndScan() Build();if S.on then Rescan() end end
local previewing=false
local function Repaint() if NS.PaintEllesmerePlatePreview then NS.PaintEllesmerePlatePreview() end end
-- Enemy Abilities on or off from its settings (login, a toggle, Show On, a profile switch): subscribes or releases all.
function NS.SyncEllesmereEnemyAbilities()
    local s=Settings()
    if s.enabled==true and Ready() then
        S.on,S.reason=true,'on'
        NS.On('NAME_PLATE_UNIT_ADDED',KEY,OnAdded)
        NS.On('NAME_PLATE_UNIT_REMOVED',KEY,OnRemoved)
        if s.showOn=='target' then
            NS.On('PLAYER_TARGET_CHANGED',KEY,OnTarget)
            NS.On('UNIT_SPELLCAST_SUCCEEDED',TARGET_KEY,TargetEvent,'target')
            NS.On('UNIT_FACTION',TARGET_KEY,TargetEvent,'target')
            NS.On('UNIT_FLAGS',TARGET_KEY,TargetEvent,'target')
        else
            NS.Off('PLAYER_TARGET_CHANGED',KEY);NS.OffAll(TARGET_KEY)
        end
        if NS.OnPlateAnchorHidden then NS.OnPlateAnchorHidden(SETTLE,HostHidden) end
        -- The pool is built out of combat; turned on in combat, plates are tracked now and take strips after combat.
        if built then Rescan() elseif not NS.AfterCombat(BUILD,BuildAndScan) then Rescan() end
    else
        S.on,S.reason=false,s.enabled==true and 'noApi' or 'off'
        NS.OffAll(KEY);NS.OffAll(TARGET_KEY)
        NS.Driver(SETTLE,nil);NS.CancelAfterCombat(BUILD)
        if NS.OnPlateAnchorHidden then NS.OnPlateAnchorHidden(SETTLE,nil) end
        ClearAll()
        previewing=false
    end
    Repaint()
end
-- A look setting changed: every strip shown restyled and placed again (no frame made).
local function RestyleAll()
    local s=Settings()
    for token,strip in pairs(bound) do Restyle(strip,s);Place(token) end
end
E.RestyleAll=RestyleAll
-- The dev kit's read: what the feature sees and shows now. A fresh table per call (diagnostic, not hot).
function NS.EnemyAbilityState()
    local s=Settings()
    local tracked,shown,waits=0,0,0
    for _ in pairs(bases) do tracked=tracked+1 end
    for _ in pairs(bound) do shown=shown+1 end
    for _ in pairs(waiting) do waits=waits+1 end
    return {on=S.on,reason=S.reason or 'off',enabled=s.enabled==true,showOn=s.showOn,position=s.position,size=s.size,count=s.count,
        hold=s.hold,sweep=s.sweep==true,name=s.name==true,built=built,buildPending=NS.AfterCombatPending(BUILD),
        strips=#strips,free=#free,poolUsed=#strips-#free,tracked=tracked,shown=shown,waiting=waits,target=targetToken,
        events=S.events,drawn=S.drawn,dropped=S.dropped,secretUnits=S.secretUnits,autoDropped=S.autoDropped,
        lookupErrors=S.lookupErrors,autoShotSecretHide=E.autoShotSecretHide==true}
end
E.Bound=function() return bound end
E.Pool=function() return strips,free end
E.Bases=function() return bases end
-- Reset Enemy Abilities: Ability Icon Size, Icons Shown and Show For back to the defaults; every switch, Show On,
-- Ability Position and the X/Y offsets stay (P4, G34R-9, SRR-22). 43B / 43C add their keys to E.RESTORE.
function E.Reset()
    local s=Settings(true)
    for i=1,#RESTORE do s[RESTORE[i]]=nil end
    RestyleAll();Repaint()
end

-------------------------------------------------------------------------------
-- The Nameplates > Display header (Companion.lua): while the master's eye is on, a sample strip beside the target
-- sample's bar, from plain constant icons, the newest with a half-run sweep (paused) and the optional name line.
-- Repaints in place: its frames are made once per header holder. Returns the sample (cells, count) or nil.
-------------------------------------------------------------------------------
local SAMPLE_ICONS={'Interface\\Icons\\Spell_Arcane_Blink','Interface\\Icons\\Spell_Frost_FrostBolt02',
    'Interface\\Icons\\Spell_Ice_Lament','Interface\\Icons\\Spell_Nature_Polymorph'}
local samples=setmetatable({},{__mode='k'}) -- header holder -> its sample
-- True while the master's eye shows the sample strip (and the feature is on).
function NS.EllesmereEnemyAbilityPreviewing() return previewing and Settings().enabled==true end
-- Paints (or hides) the header's sample strip beside bar; returns the sample {strip, cells, count} or nil.
function NS.PaintEllesmereEnemyAbilitySample(holder,bar)
    local p=type(holder)=='table' and samples[holder] or nil
    if not NS.EllesmereEnemyAbilityPreviewing() or type(holder)~='table' or type(bar)~='table' or not bar.CreateTexture then
        if p then p.strip:Hide() end
        return nil
    end
    if not p then
        p={strip=CreateFrame('Frame',nil,bar),cells={}}
        p.strip:EnableMouse(false)
        for k=1,CELLS do
            local c=CreateFrame('Frame',nil,p.strip)
            c:EnableMouse(false)
            c.icon=c:CreateTexture(nil,'ARTWORK');c.icon:SetAllPoints(c);c.icon:SetTexCoord(.07,.93,.07,.93)
            c.icon:SetTexture(SAMPLE_ICONS[k])
            c.cd=CreateFrame('Cooldown',nil,c,'CooldownFrameTemplate');c.cd:SetAllPoints(c)
            if c.cd.SetHideCountdownNumbers then c.cd:SetHideCountdownNumbers(true) end
            if type(EUI.MakeBorder)=='function' then c.border=EUI.MakeBorder(c,0,0,0,1) end
            c.name=c:CreateFontString(nil,'OVERLAY');NameFont(c.name)
            c.name:SetJustifyH('CENTER');c.name:SetPoint('TOP',c,'BOTTOM',0,-1);c.name:SetText(k==1 and 'Blink' or '')
            p.cells[k]=c
        end
        samples[holder]=p
    end
    local s=Settings()
    if p.strip:GetParent()~=bar then p.strip:SetParent(bar) end
    if bar.GetFrameLevel then p.strip:SetFrameLevel(bar:GetFrameLevel()+6) end
    Points(p.strip,bar,s,nil,Width(s),0)
    p.strip:SetHeight(s.size)
    local left=s.position=='left'
    for k=1,CELLS do
        local c=p.cells[k]
        if k<=s.count then
            CellAt(c,p.strip,k-1,s,left)
            c:SetAlpha(k==1 and 1 or DIM)
            c.name:SetWidth(s.size*3)
            if k==1 and s.name==true then c.name:Show() else c.name:Hide() end
            if k==1 and s.sweep then
                c.cd:SetCooldown(_G.GetTime()-GCD_OTHER/2,GCD_OTHER)
                if c.cd.Pause then c.cd:Pause() end
                c.cd:Show()
            else c.cd:Clear();c.cd:Hide() end
            c:Show()
        else c:Hide() end
    end
    p.count=s.count
    p.strip:Show()
    return p
end

-------------------------------------------------------------------------------
-- Options: Nameplates > Display > ENEMY ABILITIES (RefinementOptions.lua), after CLASS ICONS. The search pre-build
-- runs the real rows; building reads and writes no settings.
-------------------------------------------------------------------------------
-- Keys whose change redraws the header sample (N4): Show On and Show For change nothing drawn.
local REPAINTS={position=true,x=true,y=true,size=true,count=true,sweep=true,name=true}
E.REPAINTS=REPAINTS
local function Put(k,v)
    Settings(true)[k]=v
    if k=='enabled' or k=='showOn' then NS.SyncEllesmereEnemyAbilities();return end
    if k~='hold' then RestyleAll() end
    if REPAINTS[k] then Repaint() end
end
E.Put=Put
-- The ENEMY ABILITIES rows on Nameplates > Display (RefinementOptions.lua appends this builder).
function NS.AddEllesmereEnemyAbilityOptions(Row)
    local function Off() return Settings().enabled~=true end
    local function Num(v,lo,hi) v=NS.SafeNumber(v);if v and v>=lo and v<=hi then return v end end
    local master={type='toggle',text=WHY,
        tooltip="An icon beside an enemy's nameplate the moment they use an ability, with a sweep for their global cooldown. It needs their nameplate, so it works within nameplate range, and it shows only what the game reports to addons. A hunter's Auto Shot may show when the game hides which spell it was.",
        getValue=function() return Settings().enabled==true end,setValue=function(v) Put('enabled',v==true) end,
        preview={tip='Preview enemy abilities in the header',show=function() previewing=true;Repaint() end,
            hide=function() previewing=false;Repaint() end,disabled=Off,disabledTooltip=WHY}}
    local showOn={type='dropdown',text='Show On',values=SHOW_ON,order=SHOW_ORDER,disabled=Off,disabledTooltip=WHY,
        tooltip="Which nameplates show abilities: only your target's, every enemy player's, or every enemy's, hostile NPCs included.",
        getValue=function() return Settings().showOn end,setValue=function(v) if SHOW_ON[v] then Put('showOn',v) end end}
    local position={type='dropdown',text='Ability Position',values=POSITIONS,order=POSITION_ORDER,disabled=Off,disabledTooltip=WHY,
        tooltip="Where the icons sit beside the plate. Below sits 14 px under the health bar, where Ellesmere's cast bar can cover it during a cast; Left meets Ellesmere's buff icons. The move icon nudges the icons from there.",
        getValue=function() return Settings().position end,setValue=function(v) if POSITIONS[v] then Put('position',v) end end}
    position.move={title='Ability Position',rows={
        {type='slider',label='X Offset',min=-100,max=100,step=1,tooltip='Moves the icons left or right from their position, in pixels.',
            get=function() return Settings().x end,set=function(v) v=Num(v,-100,100);if v then Put('x',math.floor(v+.5)) end end},
        {type='slider',label='Y Offset',min=-100,max=100,step=1,tooltip='Moves the icons up or down from their position, in pixels.',
            get=function() return Settings().y end,set=function(v) v=Num(v,-100,100);if v then Put('y',math.floor(v+.5)) end end}}}
    local size={type='slider',text='Ability Icon Size',min=16,max=64,step=1,disabled=Off,disabledTooltip=WHY,
        tooltip='Icon width and height in pixels.',
        getValue=function() return Settings().size end,setValue=function(v) v=Num(v,16,64);if v then Put('size',math.floor(v+.5)) end end}
    local count={type='slider',text='Icons Shown',min=1,max=4,step=1,disabled=Off,disabledTooltip=WHY,
        tooltip='How many recent abilities show; older ones slide outward and dim.',
        getValue=function() return Settings().count end,setValue=function(v) v=Num(v,1,4);if v then Put('count',math.floor(v+.5)) end end}
    local hold={type='slider',text='Show For',min=1,max=10,step=.5,disabled=Off,disabledTooltip=WHY,
        tooltip='How long an icon stays before it fades, in seconds.',
        getValue=function() return Settings().hold end,setValue=function(v) v=Num(v,1,10);if v then Put('hold',math.floor(v*2+.5)/2) end end}
    local sweep={type='toggle',text='GCD Sweep',disabled=Off,disabledTooltip=WHY,
        tooltip="A sweep over the newest icon for the enemy's global cooldown: 1.5 seconds, or 1 second for rogues. An estimate: the game does not say whether a spell triggers it.",
        getValue=function() return Settings().sweep==true end,setValue=function(v) Put('sweep',v==true) end}
    local name={type='toggle',text='Show Spell Name',disabled=Off,disabledTooltip=WHY,
        tooltip="The spell's name under the newest icon.",
        getValue=function() return Settings().name==true end,setValue=function(v) Put('name',v==true) end}
    local tip='Restores the icon size, how many show and how long. Switches, Show On and every position stay.'
    local keeps={WHY,'Show On','Ability Position','GCD Sweep','Show Spell Name'}
    local reset=NS.EllesmereSectionReset and NS.EllesmereSectionReset('Enemy Abilities',E.Reset,tip,keeps)
        or {type='button',text='Reset Enemy Abilities',tooltip=tip,onClick=E.Reset,resetKeeps=keeps}
    -- N34: the confirmed Reset sits alone on the section's last row.
    reset.solo=true
    local blank=EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}
    Row(master,showOn)
    Row(position,size)
    Row(count,hold)
    Row(sweep,name)
    Row(reset,blank)
end

NS.On('PLAYER_LOGIN','enemyAbilities.boot',function()
    NS.Off('PLAYER_LOGIN','enemyAbilities.boot')
    NS.SyncEllesmereEnemyAbilities()
end)
