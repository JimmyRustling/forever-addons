if EUI_CLIENT_BLOCKED then return end
-- Recent Action History: an optional animated, movable strip of the actions you pressed, with
-- their keys. Press Flash is retired (overlap audit 2026-10-06: Ellesmere's Pushed Border and
-- Mirror Key Presses); its old saved keys (flash, flashOpacity, flashDuration, flashColour) are
-- left in place and ignored. F4.CUT-1 (cut list C27, audit-2026-10-17/F4_CUT_LIST.md, approved by the player
-- 2026-10-17): the Casts From Bar Keys records are gone, because Ellesmere's Damage Meters Spell History draws the recent
-- casts on Forever; the strip keeps what it alone shows, the keys you pressed. A saved mode is dropped at the next read.
-- Plugin rules (polish round 2026-10-06): buttons are found by their public global names
-- (EABButton<slot>, PetActionButton<n>, StanceButton<n>), never through Ellesmere's module
-- namespace, and no Ellesmere function is hooked. Only Blizzard's key handlers are hooked, and
-- only once Recent Action History is on.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end

local DEFAULTS={history=false,nagaLabels=false,count=5,size=32,gap=4,direction='horizontal',
    keys=true,keySize=10,keyPosition='bottom',hold=6,opacity=1,olderOpacity=.45,fold=true,mouse=false,zoom=.06}
local LIMITS={count={3,8},size={16,64},gap={0,16},keySize={8,18},hold={1,15},opacity={.2,1},
    olderOpacity={.1,1},zoom={0,.2}}
local MODIFIERS={{'SHIFT-','IsShiftKeyDown'},{'CTRL-','IsControlKeyDown'},{'ALT-','IsAltKeyDown'}}
local bindings={MainBar='ACTIONBUTTON',Bar9='EUI_BAR9_BUTTON',Bar10='EUI_BAR10_BUTTON',
    PetBar='BONUSACTIONBUTTON',StanceBar='SHAPESHIFTBUTTON'}
local nativeBars={MultiBarBottomLeft='Bar2',MultiBarBottomRight='Bar3',MultiBarRight='Bar4',
    MultiBarLeft='Bar5',MultiBar5='Bar6',MultiBar6='Bar7',MultiBar7='Bar8'}
for i=2,8 do bindings['Bar'..i]='MULTIACTIONBAR'..(i-1)..'BUTTON' end
-- Each bar's action slots (WoW's own slot layout, which Ellesmere's EABButton<slot> names follow).
local SLOT_OFFSETS={MainBar=0,Bar2=60,Bar3=48,Bar4=24,Bar5=36,Bar6=144,Bar7=156,Bar8=168,Bar9=12,Bar10=108}
local attached=setmetatable({},{__mode='k'})
local nativeHooks={}
local driver=CreateFrame('Frame')
local activeHistory=false
local history,entries,pool=nil,{},{}
local unlockPreview,eyePreview=false,false
-- A preview on screen (Unlock Mode or the eye) holds still and ignores real presses.
local function Holding() return unlockPreview or eyePreview end
local function Public(v) return not (issecretvalue and issecretvalue(v)) end
local function Number(v)
    return Public(v) and type(v)=='number' and v==v and v>-math.huge and v<math.huge
end
local function Read(fn,...)
    if type(fn)~='function' then return end
    local ok,a,b,c=pcall(fn,...)
    if ok and Public(a) and Public(b) and Public(c) then return a,b,c end
end
function NS.EllesmerePressSettings()
    if type(FHKEllesmereDB)~='table' then FHKEllesmereDB={} end
    local s=FHKEllesmereDB.actionPress
    if type(s)~='table' then s={};FHKEllesmereDB.actionPress=s end
    s.mode=nil -- F4.CUT-1 (C27): History Records is retired; every strip lists key presses
    for key,value in pairs(DEFAULTS) do if s[key]==nil then s[key]=value end end
    for key,limits in pairs(LIMITS) do
        local v=s[key]
        s[key]=Number(v) and math.max(limits[1],math.min(limits[2],v)) or DEFAULTS[key]
    end
    s.count=math.floor(s.count)
    return s
end
-- Per-press paths read the table validated at the last sync (performance review S2); a
-- different table (profile switch or import) is validated once again.
local live
local function Live()
    local s=type(FHKEllesmereDB)=='table' and FHKEllesmereDB.actionPress
    if s and s==live then return s end
    live=NS.EllesmerePressSettings();return live
end
-- A bar's button by its public global name; nil when Ellesmere has not built it.
local function Button(bar,index)
    if not Number(index) then return nil end
    local name
    if bar=='PetBar' then name='PetActionButton'..index
    elseif bar=='StanceBar' then name='StanceButton'..index
    elseif SLOT_OFFSETS[bar] then name='EABButton'..(SLOT_OFFSETS[bar]+index) end
    local button=name and rawget(_G,name)
    if type(button)=='table' and type(button.HookScript)=='function' then return button end
end
local function Accent()
    if EUI.GetAccentColor then return EUI.GetAccentColor() end
    return .86,.65,.50
end
local function Border(frame,r,g,b,a)
    if EUI.MakeBorder then return EUI.MakeBorder(frame,r,g,b,a) end
end
local function Short(key)
    return (key:gsub('SHIFT%-','S+'):gsub('CTRL%-','C+'):gsub('ALT%-','A+'):
        gsub('MOUSEWHEELUP','MwU'):gsub('MOUSEWHEELDOWN','MwD'):gsub('BUTTON','M'))
end
-- Optional physical labels for a gaming mouse's side buttons (audit F44): the map a keybind addon handed over
-- (CoreKeyLabels.lua NS.SetEllesmereNagaKeys; CUT-F4, F4.CUT-1: no built-in map). Only outputs in that map are renamed.
local function Naga(key) return NS.EllesmereNagaLabel and NS.EllesmereNagaLabel(key,Short) end
local function Compact(key)
    if not Public(key) or type(key)~='string' then return '' end
    local s=Live()
    if s and s.nagaLabels then
        local label=Naga(key)
        if label then return label end
    end
    return Short(key)
end
NS.EllesmereKeyLabel=Compact
local function Base(key) return key:sub(-1)=='-' and '-' or key:match('[^%-]+$') end
local function Held(key)
    if not Public(key) or type(key)~='string' or Read(IsKeyDown,Base(key))~=true then return false end
    for _,pair in ipairs(MODIFIERS) do
        local fn=_G[pair[2]]
        if fn and (Read(fn)==true)~=(key:find(pair[1],1,true)~=nil) then return false end
    end
    return true
end
local function Key(command)
    local a,b=Read(GetBindingKey,command)
    if Held(a) then return Compact(a),true end
    if Held(b) then return Compact(b),true end
    return Compact(a or b),false
end
local function Icon(button)
    local region=button and (button.icon or button.Icon)
    return region and Read(region.GetTexture,region)
end
local function Place(cell,x,y)
    cell:ClearAllPoints();cell:SetPoint('BOTTOMLEFT',history,'BOTTOMLEFT',x,y)
    cell.x,cell.y=x,y
end
local function Progress(cell)
    if not cell.animating then return cell.x or 0,cell.y or 0,cell:GetAlpha() end
    local p=Read(cell.motion.GetSmoothProgress,cell.motion)
    p=Number(p) and math.max(0,math.min(1,p)) or 1
    return cell.fromX+(cell.toX-cell.fromX)*p,cell.fromY+(cell.toY-cell.fromY)*p,
        cell.fromAlpha+(cell.toAlpha-cell.fromAlpha)*p
end
local function Move(cell,x,y,alpha,exit)
    if cell.toX==x and cell.toY==y and cell.toAlpha==alpha and cell.exiting==exit then return end
    local fx,fy,fa=Progress(cell)
    cell.group:Stop();Place(cell,fx,fy);cell:SetAlpha(fa);cell:Show()
    cell.fromX,cell.fromY,cell.fromAlpha=fx,fy,fa
    cell.toX,cell.toY,cell.toAlpha,cell.exiting=x,y,alpha,exit
    -- Reduced motion: jump to the new spot and only fade (audit F46).
    if NS.EllesmereReduceMotion and NS.EllesmereReduceMotion() then
        Place(cell,x,y);cell.fromX,cell.fromY=x,y;cell.motion:SetOffset(0,0)
    else cell.motion:SetOffset(x-fx,y-fy) end
    cell.fade:SetFromAlpha(fa);cell.fade:SetToAlpha(alpha)
    cell.animating=true;cell.group:Play()
end
local function Cell()
    for _,cell in ipairs(pool) do if not cell.active and not cell.exiting then cell.active=true;return cell end end
    -- At most two transient exit cells beyond the eight visible entries.
    if #pool>=10 then
        for _,cell in ipairs(pool) do if cell.exiting then
            cell.group:Stop();cell.active,cell.exiting,cell.animating=true,false,false;return cell
        end end
    end
    local cell=CreateFrame('Frame',nil,history)
    cell:EnableMouse(false)
    cell.icon=cell:CreateTexture(nil,'ARTWORK');cell.icon:SetAllPoints()
    cell.border=Border(cell,0,0,0,.9)
    cell.key=cell:CreateFontString(nil,'OVERLAY');cell.repeats=cell:CreateFontString(nil,'OVERLAY')
    local group=cell:CreateAnimationGroup();group:SetToFinalAlpha(true)
    cell.motion=group:CreateAnimation('Translation');cell.fade=group:CreateAnimation('Alpha')
    for _,a in ipairs({cell.motion,cell.fade}) do a:SetOrder(1);a:SetDuration(.25);a:SetSmoothing('OUT') end
    group:SetScript('OnFinished',function()
        cell.animating=false;Place(cell,cell.toX,cell.toY);cell:SetAlpha(cell.toAlpha)
        if cell.exiting then cell:Hide();cell.active,cell.exiting=false,false end
    end)
    cell.group,cell.active=group,true;pool[#pool+1]=cell;return cell
end
local function Clear(wipeInputs)
    entries={};if wipeInputs~=false then inputs={} end
    if history then history.group:Stop();history:Hide() end
    for _,cell in ipairs(pool) do
        cell.group:Stop();cell:Hide();cell.active,cell.exiting,cell.animating=false,false,false
        cell.toX,cell.toY,cell.toAlpha=nil,nil,nil
    end
end
local function Geometry(s)
    local label=s.keys and s.keyPosition=='bottom' and s.keySize+3 or 0
    if s.direction=='vertical' then return s.size,s.count*(s.size+label)+(s.count-1)*s.gap,label end
    return s.count*s.size+(s.count-1)*s.gap,s.size+label,label
end
local function Position()
    if not history then return end
    local p=NS.EllesmerePressSettings().position or {point='BOTTOM',relPoint='BOTTOM',x=0,y=200}
    history:ClearAllPoints();history:SetPoint(p.point,UIParent,p.relPoint or p.point,p.x or 0,p.y or 0)
end
local Render,Preview
local function Build()
    if history then return end
    history=CreateFrame('Frame','FHKEllesmereActionHistory',UIParent)
    history:SetFrameStrata('MEDIUM');history:EnableMouse(false);history:Hide()
    local group=history:CreateAnimationGroup();local a=group:CreateAnimation('Alpha')
    a:SetToAlpha(0);a:SetDuration(.35);a:SetSmoothing('OUT');group:SetToFinalAlpha(true)
    group:SetScript('OnFinished',function() if not Holding() then Clear(false) end end)
    history.group,history.fade=group,a
    if EUI.MakeUnlockElement and EUI.RegisterUnlockElements then
        EUI:RegisterUnlockElements({EUI.MakeUnlockElement({key='ForeverActionHistory',label='Recent Actions',group='Action Bars',
            order=290,linkedDimensions=true,
            getFrame=function() return activeHistory and history or nil end,
            getSize=function() return Geometry(NS.EllesmerePressSettings()) end,
            isHidden=function() return not activeHistory end,
            savePos=function(_,point,relPoint,x,y) NS.EllesmerePressSettings().position={point=point,relPoint=relPoint,x=x,y=y} end,
            loadPos=function() return NS.EllesmerePressSettings().position end,
            clearPos=function() NS.EllesmerePressSettings().position=nil end,
            applyPos=Position,
            setWidth=function(w)
                local s=NS.EllesmerePressSettings()
                if Number(w) then s.size=s.direction=='vertical' and w or (w-(s.count-1)*s.gap)/s.count;Render() end
            end,
            setHeight=function(h)
                local s=NS.EllesmerePressSettings();local _,_,label=Geometry(s)
                if Number(h) then s.size=s.direction=='vertical' and (h-(s.count-1)*s.gap)/s.count-label or h-label;Render() end
            end,
        -- Our own folder (suite review SC-3): a suite folder stamp sent the anchor along with
        -- that module's export and dropped it on importing the module.
        })},'ForeverRefinements')
    end
end
local function Style(cell,data,s)
    cell:SetSize(s.size,s.size);cell.icon:SetTexture(data.texture)
    cell.icon:SetTexCoord(s.zoom,1-s.zoom,s.zoom,1-s.zoom)
    local font=EUI.GetFontPath and EUI.GetFontPath('actionBars') or EUI.EXPRESSWAY or 'Fonts\\FRIZQT__.TTF'
    for _,text in ipairs({cell.key,cell.repeats}) do
        if EUI.ApplyIconTextFont then EUI.ApplyIconTextFont(text,font,s.keySize,'actionBars')
        else text:SetFont(font,s.keySize,'OUTLINE') end
    end
    cell.key:ClearAllPoints()
    if s.keyPosition=='bottom' then cell.key:SetPoint('TOP',cell,'BOTTOM',0,-2)
    else cell.key:SetPoint('TOPRIGHT',cell,'TOPRIGHT',-1,-1) end
    -- Bright: the key was seen held. Dim: looked up from the action's binding (audit F04).
    cell.key:SetText(s.keys and data.key or '');cell.key:SetTextColor(1,1,1,data.observed and 1 or .55)
    cell.repeats:ClearAllPoints();cell.repeats:SetPoint('BOTTOMLEFT',cell,'BOTTOMLEFT',2,2)
    cell.repeats:SetText(data.count and data.count>1 and ('x'..data.count) or '')
    local r,g,b=Accent();cell.repeats:SetTextColor(r,g,b,1)
end
Render=function()
    if not history then return end
    local s=Live();local w,h,label=Geometry(s)
    history:SetSize(w,h);Position()
    local step=s.size+s.gap+(s.direction=='vertical' and label or 0)
    while #entries>s.count do
        local data=table.remove(entries,1);local cell=data.cell
        if cell then local x,y=Progress(cell)
            Move(cell,s.direction=='vertical' and x or x-step,s.direction=='vertical' and y+step or y,0,true)
        end
    end
    for i,data in ipairs(entries) do
        local cell=data.cell;local index=s.count-#entries+i-1
        local x=s.direction=='vertical' and 0 or index*step
        local y=label+(s.direction=='vertical' and (s.count-1-index)*step or 0)
        if not cell then
            cell=Cell();data.cell=cell;cell:SetAlpha(0);cell.animating=false
            cell.toX,cell.toY,cell.toAlpha=nil,nil,nil
            Place(cell,s.direction=='vertical' and x or x+step,s.direction=='vertical' and y-step or y)
        end
        Style(cell,data,s)
        local opacity=#entries==1 and 1 or s.olderOpacity+(1-s.olderOpacity)*(i-1)/(#entries-1)
        Move(cell,x,y,opacity,false)
    end
    if #entries==0 then history:Hide();return end
    -- Dim in Combat (G-NEW-23, R23-10): the strip and the start of its fade both take the combat factor.
    local opacity=s.opacity*(NS.CombatDimFactor and NS.CombatDimFactor('actionHistory') or 1)
    history.group:Stop();history:SetAlpha(opacity);history:Show()
    if not Holding() then history.fade:SetFromAlpha(opacity);history.fade:SetStartDelay(s.hold);history.group:Play() end
    if unlockPreview and EUI.NotifyElementResized then EUI.NotifyElementResized('ForeverActionHistory') end
end
-- A Dim in Combat member (CoreElementOpacity.lua): a strip on screen repaints when its factor changes.
NS.CombatDimMembers=NS.CombatDimMembers or {}
NS.CombatDimMembers.actionHistory={label='Action History',order=1,
    repaint=function() if history and history:IsShown() then Render() end end}
local function Push(data)
    if not data.texture then return end
    Build()
    local s=Live();local last=entries[#entries]
    if s.fold and last and last.command==data.command and last.key==data.key and last.texture==data.texture then
        last.count=(last.count or 1)+1
    else entries[#entries+1]=data end
    Render()
end
local function Press(button,command,mouseButton,click)
    if not activeHistory or not button or Holding() then return end
    local s=Live();local key,held=Key(command)
    local mouse=click and not held and Read(button.IsUnderMouse,button)==true
    if mouse then key=s.mouse and (mouseButton=='RightButton' and 'RClick' or 'Click') or '' end
    if not mouse or s.mouse then Push({texture=Icon(button),key=key,command=command,count=1,observed=held or mouse}) end
end
-- Mouse clicks: a PostClick script hook on each button frame, added once per button. Run on
-- our own events (login, bindings, combat end, addon loads), never from Ellesmere's code.
-- The stance bar is recorded through StanceBar.Select instead.
local function Scan()
    if not activeHistory or InCombatLockdown() then return end
    for bar in pairs(bindings) do
        if bar~='StanceBar' then
            for index=1,(bar=='PetBar' and 10 or 12) do
                local button=Button(bar,index)
                if button and not attached[button] then
                    attached[button]=true
                    local command=bindings[bar]..index
                    button:HookScript('PostClick',function(self,mouseButton,down)
                        if Public(down) and (down==true or bar=='PetBar' and down==false) then Press(self,command,mouseButton,true) end
                    end)
                end
            end
        end
    end
end
local function Native(bar,id,click)
    if not activeHistory or not Number(id) then return end
    local button=Button(bar,id)
    if button then Press(button,(bindings[bar] or '')..id,'LeftButton',click) end
end
local function Hooks()
    if type(ActionButtonDown)=='function' and not nativeHooks.main then
        nativeHooks.main=true;hooksecurefunc('ActionButtonDown',function(id) Native('MainBar',id) end)
    end
    if type(MultiActionButtonDown)=='function' and not nativeHooks.multi then
        nativeHooks.multi=true;hooksecurefunc('MultiActionButtonDown',function(name,id)
            if Public(name) then local bar=nativeBars[name];if bar then Native(bar,id) end end
        end)
    end
    if PetActionBar and type(PetActionBar.PetActionButtonDown)=='function' and not nativeHooks.pet then
        nativeHooks.pet=true;hooksecurefunc(PetActionBar,'PetActionButtonDown',function(_,id) Native('PetBar',id) end)
    end
    -- Stance bindings and their AnyUp mouse buttons both call Select.
    if StanceBar and type(StanceBar.Select)=='function' and not nativeHooks.stance then
        nativeHooks.stance=true;hooksecurefunc(StanceBar,'Select',function(_,id) Native('StanceBar',id,true) end)
    end
end
Preview=function()
    Build();Clear()
    local s=NS.EllesmerePressSettings()
    local textures={'INV_Weapon_Bow_07','Ability_Hunter_SniperShot','Ability_MeleeDamage','Ability_Ensnare','Ability_Hunter_MendPet'}
    local keys={'1','2','F','C','S+V'}
    for i=1,s.count do local n=(i-1)%#textures+1
        entries[i]={texture='Interface\\Icons\\'..textures[n],key=keys[n],command='preview'..i,count=1}
    end
    Render()
end
-- The eye's preview (Ellesmere row tools) stays until the eye turns it off, the option goes off
-- or the options panel closes; Unlock Mode keeps its own preview.
local function ShowEyePreview() eyePreview=true;Preview() end
local function HideEyePreview()
    if not eyePreview then return end
    eyePreview=false
    if not unlockPreview then Clear() end
end
function NS.SyncEllesmerePressFeedback()
    local s=NS.EllesmerePressSettings();live=s
    activeHistory=s.history==true
    driver:UnregisterAllEvents()
    if activeHistory then
        driver:RegisterEvent('UPDATE_BINDINGS');driver:RegisterEvent('PLAYER_ENTERING_WORLD')
        driver:RegisterEvent('ADDON_LOADED');driver:RegisterEvent('PLAYER_REGEN_ENABLED')
        Hooks();Scan()
    end
    if not activeHistory then eyePreview=false;Clear()
    else
        Build()
        if EUI.RegisterUnlockModeListener then
            EUI:RegisterUnlockModeListener('FHKEllesmereActionHistory',function(on)
                unlockPreview=on and activeHistory
                if unlockPreview then Preview() else Clear() end
            end)
        end
        if unlockPreview then Preview() else Render() end
    end
    if not activeHistory and EUI.UnregisterUnlockModeListener then EUI:UnregisterUnlockModeListener('FHKEllesmereActionHistory');unlockPreview=false end
    -- The page header follows every option change (G13); nothing while it was never shown.
    if NS.RepaintEllesmereActionHistoryPreview then NS.RepaintEllesmereActionHistoryPreview() end
end
driver:SetScript('OnEvent',function() Hooks();Scan() end)
function NS.PreviewEllesmereActionHistory() Preview() end

-- Live page header (G13; Action Bars > Action History, Ellesmere's Action Bars header shape): a
-- sample strip drawn by the strip's own cell styler from the current settings: Icon Count, Size,
-- Spacing, Zoom, Direction, Opacity and Older Icon Opacity, the key labels (shown, size,
-- position, Naga labels; one dim label, looked up from a binding), Include Mouse Clicks (a Click
-- label) and Fold Repeated Presses (an x2 count). The key press sample: the newest press slides
-- in and fades up as a real one does (Reduced Motion: it only fades). Recent Action History off:
-- dimmed. The search pre-build draws nothing.
local SAMPLE_ICONS={'INV_Weapon_Bow_07','Ability_Hunter_SniperShot','Ability_MeleeDamage','Ability_Ensnare',
    'Ability_Hunter_MendPet','Ability_Hunter_AimedShot','Ability_UpgradeMoonGlaive','Spell_Nature_RavenForm'}
local SAMPLE_KEYS={'1','2','F9','C','SHIFT-V','3','BUTTON4','E'}
local header
local function Prebuild() return type(EUI.IsSearchPrebuild)=='function' and EUI.IsSearchPrebuild() or false end
local function SampleEntry(s,i,n)
    local k=(i-1)%#SAMPLE_ICONS+1
    local key=Compact(SAMPLE_KEYS[k])
    if s.mouse and i==n-1 then key='Click' end
    return {texture='Interface\\Icons\\'..SAMPLE_ICONS[k],key=key,observed=i>1,
        count=i==n and s.fold and n>1 and 2 or 1}
end
local function HeaderCell(box)
    local cell=CreateFrame('Frame',nil,box)
    cell:EnableMouse(false)
    cell.icon=cell:CreateTexture(nil,'ARTWORK');cell.icon:SetAllPoints()
    cell.border=Border(cell,0,0,0,.9)
    cell.key=cell:CreateFontString(nil,'OVERLAY');cell.repeats=cell:CreateFontString(nil,'OVERLAY')
    return cell
end
-- The arrival, as Move() plays it on the strip: from one step back, fading up to its opacity.
local function Arrive(cell,dx,dy,alpha)
    if NS.EllesmereReduceMotion and NS.EllesmereReduceMotion() then dx,dy=0,0 end
    if type(cell.CreateAnimationGroup)~='function' or type(cell.GetPoint)~='function' then return end
    if not cell.arrive then
        local group=cell:CreateAnimationGroup()
        cell.arriveMove=group:CreateAnimation('Translation');cell.arriveFade=group:CreateAnimation('Alpha')
        for _,a in ipairs({cell.arriveMove,cell.arriveFade}) do a:SetOrder(1);a:SetDuration(.25);a:SetSmoothing('OUT') end
        cell.arrive=group
    end
    -- Translation moves from where the cell stands by the offset: stand one step back first.
    local p={cell:GetPoint()}
    if p[1] then cell:ClearAllPoints();cell:SetPoint(p[1],p[2],p[3],(p[4] or 0)+dx,(p[5] or 0)+dy) end
    cell.arriveMove:SetOffset(-dx,-dy);cell.arriveFade:SetFromAlpha(0);cell.arriveFade:SetToAlpha(alpha)
    cell.arrive:SetScript('OnFinished',function()
        if p[1] then cell:ClearAllPoints();cell:SetPoint(p[1],p[2],p[3],p[4],p[5]) end
        cell:SetAlpha(alpha)
    end)
    cell.arrive:Stop();cell.arrive:Play()
end
-- Click-to-scroll (G-NEW-7 5.3): the header sample's map and its owner (the page whose header drew it last).
local PREVIEW_MAP={history={'KEY PRESS AND ACTION HISTORY','Recent Action History'}}
local previewOwner
local function PaintHeader(arrive)
    local box=header
    if not box or not box:GetParent() then return end
    local s=NS.EllesmerePressSettings()
    local w,h,label=Geometry(s)
    local vertical=s.direction=='vertical'
    local step=s.size+s.gap+(vertical and label or 0)
    local n=s.count
    box:SetSize(w,h)
    for i=1,math.max(n,#box.cells) do
        local cell=box.cells[i]
        if i<=n then
            if not cell then cell=HeaderCell(box);box.cells[i]=cell end
            Style(cell,SampleEntry(s,i,n),s)
            local index=i-1
            local x=vertical and 0 or index*step
            local y=label+(vertical and (n-1-index)*step or 0)
            cell:ClearAllPoints();cell:SetPoint('BOTTOMLEFT',box,'BOTTOMLEFT',x,y)
            local alpha=n==1 and 1 or s.olderOpacity+(1-s.olderOpacity)*(i-1)/(n-1)
            if cell.arrive then cell.arrive:Stop() end
            cell:SetAlpha(alpha);cell:Show()
            if arrive and i==n then Arrive(cell,vertical and 0 or step,vertical and -step or 0,alpha) end
        elseif cell then cell:Hide() end
    end
    box:SetAlpha(s.history and s.opacity or s.opacity*.35)
    local fit=math.min(1,(box._width-80)/math.max(1,w),150/math.max(1,h))
    box:SetScale(fit)
    -- Top-anchored 12 px down (where centring put it), so a hint line under the header never overlaps it (G-NEW-7 5.5).
    box:ClearAllPoints();box:SetPoint('TOP',box:GetParent(),'TOP',0,-12/fit)
    local height=math.floor(h*fit+24.5)
    if box._height and box._height~=height then
        if NS.SetEllesmereHeaderHeight then NS.SetEllesmereHeaderHeight(height)
        elseif type(EUI.UpdateContentHeaderHeight)=='function' then pcall(EUI.UpdateContentHeaderHeight,EUI,height) end
    end
    box._height=height
    -- Click-to-scroll (G-NEW-7 5.3): the sample (dimmed while off) leads to its master row.
    local owner=previewOwner
    if owner then NS.PreviewPaintBegin(owner,box:GetParent());NS.PreviewHit(owner,box,'history');NS.PreviewPaintEnd(owner) end
    return height
end
function NS.BuildEllesmereActionHistoryPreview(parent,width)
    if Prebuild() or type(parent)~='table' then return 0 end
    local box=CreateFrame('Frame',nil,parent)
    box:EnableMouse(false)
    box._width=type(width)=='number' and width>100 and width or 600
    box.cells={}
    previewOwner=NS.PreviewOwner and NS.PreviewOwner('actionHistory','strip',PREVIEW_MAP) or nil
    box:SetPoint('TOP',parent,'TOP',0,-12)
    header=box
    return PaintHeader(true) or 0
end
NS.RepaintEllesmereActionHistoryPreview=function() return PaintHeader(false) end
-- A new side-button map (CUT-F4): the strip and the header sample take its labels at their next paint.
NS.RefreshEllesmereActionHistoryNaga=function() if activeHistory then Render() end;PaintHeader(false) end
function NS.AddEllesmerePressOptions(Row)
    -- Rows read and write the current settings table, never one captured when the page was built
    -- (a profile switch or import in between would swallow the choices; tracker A1).
    -- The kit's live view (Bootstrap); a plain one where the kit is not loaded (test worlds).
    local s=NS.EllesmereLiveSettings and NS.EllesmereLiveSettings(NS.EllesmerePressSettings)
        or setmetatable({},{__index=function(_,k) return NS.EllesmerePressSettings()[k] end,__newindex=function(_,k,v) NS.EllesmerePressSettings()[k]=v end})
    -- Dependent controls grey out or return through the options page's one refresh after a write.
    local function Set(key,value)
        s[key]=value
        NS.SyncEllesmerePressFeedback()
    end
    -- Dependency states (audit F10): controls dim with the reason until their feature is on.
    local historyOff={fn=function() return not s.history end,why='Recent Action History'}
    local function Needs(cfg,need)
        if need then cfg.disabled,cfg.disabledTooltip=need.fn,need.why end
        return cfg
    end
    local function Toggle(text,key,tooltip,need) return Needs({type='toggle',text=text,tooltip=tooltip,
        getValue=function() return s[key] end,setValue=function(v) Set(key,v) end},need) end
    -- Ellesmere's row tools: fine-tuning in the cogs, the preview on the eye.
    -- Opacity reads as a percentage everywhere (audit F28); stored as 0-1.
    -- Every cog row explains itself on hover (player rule 2026-10-06).
    local TIPS={['Icon Count']='How many recent actions the strip shows.',['Icon Size']='Size of each icon, in pixels.',
        ['Icon Spacing']='Space between the icons, in pixels.',['Icon Zoom']='Crops the icon edge. 0 shows the whole icon.',
        Direction='Horizontal: the strip grows sideways. Vertical: it grows up or down.',
        ['Opacity']='Opacity of the newest icon, in percent. 100 is fully solid.',['Older Icon Opacity']='Opacity of the older icons, in percent.',
        ['Font Size']='Size of the key labels.',Position='Where the key label sits: below the icon or in its top right corner.'}
    local function CogSlider(label,key,min,max,step) return {type='slider',label=label,min=min,max=max,step=step or 1,tooltip=TIPS[label],
        get=function() return s[key] end,set=function(v) Set(key,v) end} end
    local function CogPercent(label,key,min) return {type='slider',label=label,min=min,max=100,step=1, -- F4.RR-21 (N22)
        tooltip=TIPS[label],
        get=function() return math.floor((s[key] or 1)*100+.5) end,set=function(v) Set(key,v/100) end} end
    local function CogDrop(label,key,values,order) return {type='dropdown',label=label,values=values,order=order,tooltip=TIPS[label],
        get=function() return s[key] end,set=function(v) Set(key,v) end} end
    local history=Toggle('Recent Action History','history','The actions you pressed, with their keys: a separate movable unit in native Unlock Mode. Icons slide in and fade away. Damage Meters\' Spell History lists what was cast instead.')
    local hold=CogSlider('Hide After Idle (sec)','hold',1,15,1)
    hold.tooltip='The whole strip fades this long after your last action. Older icons leave when new ones push them out.'
    history.cog={title='Action History',disabled=historyOff.fn,disabledTooltip=historyOff.why,rows={
        CogSlider('Icon Count','count',3,8,1),CogSlider('Icon Size','size',16,64,1),CogSlider('Icon Spacing','gap',0,16,1),
        CogSlider('Icon Zoom','zoom',0,.2,.01),CogDrop('Direction','direction',{horizontal='Horizontal',vertical='Vertical'},{'horizontal','vertical'}),
        hold,CogPercent('Opacity','opacity',20),CogPercent('Older Icon Opacity','olderOpacity',10)}}
    -- The eye ends with its option (UI polish 2026-10-06): hide runs when the toggle goes off,
    -- the page hides or the options panel closes.
    history.preview={tip='Preview action history',show=ShowEyePreview,hide=HideEyePreview}
    -- F4.CUT-1 (cut list C27): History Records is retired with its Casts From Bar Keys (Spell History draws the casts).
    local fold=Toggle('Fold Repeated Presses','fold','Groups consecutive presses of the same binding with an xN count.',historyOff)
    Row(history,fold)
    local keyLabels=Toggle('Show History Key Labels','keys','Bright label: the key was seen held. Dim label: the action\'s assigned binding, shown when the actual key could not be seen.',historyOff)
    keyLabels.cog={title='History Key Labels',disabled=function() return not (s.history and s.keys) end,
        disabledTooltip=function() return not s.history and historyOff.why or 'Show History Key Labels' end,rows={
        CogSlider('Font Size','keySize',8,18,1),CogDrop('Position','keyPosition',{bottom='Below Icon',corner='Top Right'},{'bottom','corner'})}}
    Row(keyLabels,Toggle('Include Mouse Clicks','mouse','Includes mouse clicks in press history; labels them Click or RClick.',historyOff))
    -- CUT-F4: Naga Button Labels shows only once a keybind addon handed over the side-button map (none by default).
    local naga=NS.EllesmereNagaKeysSet and NS.EllesmereNagaKeysSet()
    if naga then Row(Toggle('Naga Button Labels','nagaLabels','Shows the labels of your mouse side buttons (as your keybind setup names them, for example N1) instead of the keys they send.',historyOff),
        EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}) end
    -- Two history displays, two questions (audit F26): ours shows what you pressed
    -- (with keys); Damage Meters' Spell History shows what was cast.
    Row(Needs({type='button',text='Move / Resize History',tooltip='Opens Unlock Mode, where Recent Actions moves and resizes like Ellesmere elements.',onClick=function()
            if s.history and EUI.ToggleUnlockMode then EUI:ToggleUnlockMode() end
        end},historyOff),
        {type='button',text='Open Spell History',tooltip='Damage Meters\' Spell History lists what was cast; Recent Action History shows what you pressed, with keys.',onClick=function()
            if EUI.NavigateToElementSettings then EUI:NavigateToElementSettings('EllesmereUIDamageMeters','Spell History') end
        end})
    if NS.EllesmereSectionReset then
        -- AGENTS P4 (F4.R360-RESETS): every switch (the history, Fold Repeated Presses, the key labels, mouse clicks, Naga
        -- labels) and the position stay.
        local KEEP={'history','fold','keys','mouse','nagaLabels','position'}
        Row(NS.EllesmereSectionReset('Action History',function()
            local real=NS.EllesmerePressSettings()
            local kept={}
            for _,k in ipairs(KEEP) do kept[k]=real[k] end
            for k in pairs(real) do real[k]=nil end
            for k,v in pairs(kept) do real[k]=v end
            eyePreview=false;Clear();NS.EllesmerePressSettings();NS.SyncEllesmerePressFeedback()
        end, 'Restores the history size, layout, timing, opacity and the key label look to their defaults. Every switch and the history position stay.',
            naga and {'Recent Action History','Fold Repeated Presses','Show History Key Labels','Include Mouse Clicks','Naga Button Labels'}
            or {'Recent Action History','Fold Repeated Presses','Show History Key Labels','Include Mouse Clicks'}),
            EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
    end
end
if EUI.RegAccent then EUI.RegAccent({type='callback',fn=function()
    if activeHistory then Render() end
    NS.RepaintEllesmereActionHistoryPreview()
end}) end
local boot=CreateFrame('Frame')
boot:RegisterEvent('PLAYER_LOGIN')
boot:SetScript('OnEvent',function(self)
    self:UnregisterAllEvents();NS.SyncEllesmerePressFeedback()
    -- The live header of Action Bars > Action History (RefinementOptions loads last; the page reads
    -- its builder when it is built).
    if NS.RegisterEllesmerePagePreview then NS.RegisterEllesmerePagePreview('actionbars','Action History',NS.BuildEllesmereActionHistoryPreview) end
end)
