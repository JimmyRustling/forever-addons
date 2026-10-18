if EUI_CLIENT_BLOCKED then return end
-- Native Resource Bars keep their geometry, smoothing and visibility. We adjust Ellesmere's result:
-- the fill colours (UnitRefinements' colour post-hook on the fill texture) and three optional
-- independent text slots (left / centre / right) in place of the bar's one text.
-- Audit Batch 2b P5 (C24, C38, C42): no event frame and no timer of our own. The slots repaint from a
-- post-hook on the bar's SetValue, which Ellesmere's update calls on every health or power change, so
-- they cost what Ellesmere already does; a post-hook on ERB:ApplyAll catches Ellesmere's own option,
-- profile and rebuild passes (fonts, a re-created fill setter). Off, nothing is subscribed and every
-- installed hook returns on its feature flag. The slots are drawn on Ellesmere's own text layer (its
-- text frame sits above the bar's fill and borders), so they show where Ellesmere's text showed.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
local states=setmetatable({}, {__mode='k'})
local function Plain(v)
    return not (issecretvalue and issecretvalue(v)) and type(v)=='number' and v==v and math.abs(v)<math.huge
end
-- Constant lists: the paint runs on every player power tick while a slot is on, so it allocates nothing.
local POSITIONS={'left','center','right'}
local POINTS={left='LEFT',center='CENTER',right='RIGHT'}
local INSETS={left=5,center=0,right=-5}
local FIELDS={leftX=true,leftY=true,centerX=true,centerY=true,rightX=true,rightY=true}
local BARS={{'ERB_HealthBar','health',false},{'ERB_PrimaryBar','primary',true}}
-- Validated once per stored table (a profile switch or a Reset brings a new one).
local validated={}
local function Settings(key)
    if type(FHKEllesmereDB)~='table' then FHKEllesmereDB={} end
    local zones=FHKEllesmereDB.resourceBarZones
    if type(zones)~='table' then zones={};FHKEllesmereDB.resourceBarZones=zones end
    local s=zones[key]
    if s~=nil and validated[key]==s then return s end
    if type(s)~='table' then
        s={enabled=false,left=key=='health' and 'curhp' or 'curpp',center='none',right=key=='health' and 'perhp' or 'perpp'}
        zones[key]=s
    end
    for field in pairs(FIELDS) do
        if not Plain(s[field]) then s[field]=0 end
    end
    validated[key]=s
    return s
end
NS.ResourceBarZoneSettings=Settings
-- Slot text style: the shared kit's layout (settings.texts[left|center|right]); nil without the kit.
local FLAGS={outline='OUTLINE',thick='THICKOUTLINE',none=''}
local function TextStyle(cfg,position,size)
    if not NS.EllesmereTextStyle or type(cfg.texts)~='table' then return nil end
    return NS.EllesmereTextStyle(cfg,position,size)
end
local function ClassRGB()
    local colors=rawget(_G,'RAID_CLASS_COLORS')
    local _,cls=UnitClass('player')
    local c=type(colors)=='table' and type(cls)=='string' and colors[cls]
    if type(c)=='table' and Plain(c.r) then return c.r,c.g,c.b,1 end
    return 1,1,1,1
end
-- One slot's text as a format and its values (C38): amounts and percents may be restricted, so
-- SetFormattedText formats them C-side and Lua never formats, compares or does arithmetic on one.
local HEALTH={curhp=true,perhp=true,bothhp=true,perhpnum=true}
local function Value(key,ns)
    if key=='none' then return '' end
    local hp=HEALTH[key]==true
    local kind=NS.EllesmereResourceType and NS.EllesmereResourceType('player')
    local cur,max
    if hp then cur,max=UnitHealth('player'),UnitHealthMax('player')
    else cur,max=UnitPower('player',kind),UnitPowerMax('player',kind) end
    local amount
    if ns and ns.AbbreviateNumbers then amount=ns.AbbreviateNumbers(cur) else amount=cur end
    local amountFmt=(ns and ns.AbbreviateNumbers) and '%s' or '%.0f'
    if key=='curhp' or key=='curpp' then return amountFmt,amount,nil,hp end
    local pct
    local scale=CurveConstants and CurveConstants.ScaleTo100
    if hp and UnitHealthPercent then pct=UnitHealthPercent('player',true,scale)
    elseif not hp and UnitPowerPercent then pct=UnitPowerPercent('player',kind,false,scale)
    elseif Plain(cur) and Plain(max) and max>0 then pct=cur/max*100 end
    if pct==nil then return amountFmt,amount,nil,hp end
    if key=='perhp' or key=='perpp' then return '%.0f%%',pct,nil,hp end
    if key=='perhpnum' or key=='perppnum' then return '%.0f%% | '..amountFmt,pct,amount,hp end
    return amountFmt..' | %.0f%%',amount,pct,hp
end
local function ERB()
    local rb=NS.EUIModule('EllesmereUIResourceBars')
    return rb and type(rb.ERB)=='table' and rb.ERB or nil
end
local slotsOn=false
-- Ellesmere's own bar text (one per bar), hidden while our slots show.
local hiding
local function OnTextAlpha(text,alpha)
    if hiding or not ((issecretvalue and issecretvalue(alpha)) or alpha~=0) then return end
    local state=states[text]
    if state and state.on then hiding=true;text:SetAlpha(0);hiding=nil end
end
-- The three slot texts of one bar, built once on Ellesmere's text layer.
local function SlotState(bar,text)
    local state=states[bar]
    if state then return state end
    local host=text and text.GetParent and text:GetParent() or bar
    if not host or not host.CreateFontString then return nil end
    state={}
    for _,position in ipairs(POSITIONS) do
        local fs=host:CreateFontString(nil,'OVERLAY')
        fs:SetPoint(POINTS[position],bar,POINTS[position],INSETS[position],0)
        fs:SetJustifyH(POINTS[position])
        state[position]=fs
    end
    states[bar]=state
    if text then states[text]=state end
    return state
end
local function PaintSlots(bar,key,ns)
    local cfg=Settings(key)
    local text=NS.EUIField(bar,'_text')
    local state=states[bar]
    if not cfg.enabled then
        if state and state.on then
            state.on=nil
            for _,position in ipairs(POSITIONS) do state[position]:Hide() end
            if text then hiding=true;text:SetAlpha(1);hiding=nil end
        end
        return
    end
    state=state or SlotState(bar,text)
    if not state then return end
    if text then NS.EUIHook(text,'SetAlpha',OnTextAlpha,'resourceSlots') end
    local font,size,flags
    if text then font,size,flags=text:GetFont() end
    for _,position in ipairs(POSITIONS) do
        local fs=state[position]
        local x,y=cfg[position..'X'],cfg[position..'Y']
        if state[position..'X']~=x or state[position..'Y']~=y then
            fs:ClearAllPoints()
            fs:SetPoint(POINTS[position],bar,POINTS[position],INSETS[position]+x,y)
            state[position..'X'],state[position..'Y']=x,y
        end
        -- Text style per slot (text kit, coverage matrix U10): size and outline over
        -- Ellesmere's own bar text font; Default keeps its size and flags.
        local st=TextStyle(cfg,position,size or 11)
        local sig=st and (st.size..st.outline) or ''
        if state.font~=font or state.size~=size or state.flags~=flags or fs._fhkStyleSig~=sig then
            local want=st and st.size or size or 11
            if EUI.ApplyModuleFont then EUI.ApplyModuleFont(fs,nil,want,'resourceBars')
            else fs:SetFont(font or EUI.EXPRESSWAY or 'Fonts\\FRIZQT__.TTF',want,flags or '') end
            if NS.ApplyEllesmereCueText then NS.ApplyEllesmereCueText(fs,'bar') end
            if st and FLAGS[st.outline] then
                local path=fs:GetFont()
                if type(path)=='string' then fs:SetFont(path,want,FLAGS[st.outline]) end
            end
            fs._fhkStyleSig=sig
        end
        local fmt,a,b,health=Value(cfg[position],ns)
        if fmt=='' then fs:SetText('') else fs:SetFormattedText(fmt,a,b) end
        if st and st.color=='custom' then fs:SetTextColor(st.rgb[1],st.rgb[2],st.rgb[3],1)
        elseif st and st.color=='class' then fs:SetTextColor(ClassRGB())
        elseif health and NS.PaintEllesmereHealthText then NS.PaintEllesmereHealthText(fs,'player','resourcebars','health')
        else
            if NS.PaintEllesmereResourceText then NS.PaintEllesmereResourceText(fs,'player') end
        end
        fs:SetShown(cfg[position]~='none')
    end
    state.font,state.size,state.flags=font,size,flags
    -- Ellesmere's text gives way only once ours are drawn (the blank text report, 2026-10-07).
    if not state.on then
        state.on=true
        if text then hiding=true;text:SetAlpha(0);hiding=nil end
    end
end
-- The SetValue post-hook (feature 'resourceSlots'): Ellesmere's update for this bar just ran.
local barKeys=setmetatable({}, {__mode='k'})
local function OnValue(bar)
    local key=barKeys[bar]
    if key then
        local rb=NS.EUIModule('EllesmereUIResourceBars')
        PaintSlots(bar,key,rb)
    end
end
local function Paint()
    local rb=NS.EUIModule('EllesmereUIResourceBars')
    for _,item in ipairs(BARS) do
        local bar=_G[item[1]]
        if bar and bar.GetStatusBarTexture then
            barKeys[bar]=item[2]
            -- Fill colours: UnitRefinements' colour post-hook (it returns at once while every colour
            -- refinement is off, C16).
            local fill=bar:GetStatusBarTexture()
            if fill and NS.RefineEllesmereBar then NS.RefineEllesmereBar(fill,'player',item[3],true,'resourcebars',item[2]) end
            if slotsOn then NS.EUIHook(bar,'SetValue',OnValue,'resourceSlots') end
            PaintSlots(bar,item[2],rb)
        end
    end
end
local function OnApplyAll() Paint() end
local function OnWorld() Paint() end
-- The feature sync: flags, hooks and the one event while on, then a paint.
function NS.SyncEllesmereResourceSweep()
    slotsOn=Settings('health').enabled==true or Settings('primary').enabled==true
    local colours=NS.EllesmereBarColoursOn and NS.EllesmereBarColoursOn() or false
    NS.EUIFeature('resourceSlots',slotsOn)
    NS.EUIFeature('resourceBars',slotsOn or colours)
    if slotsOn or colours then
        local erb=ERB()
        if erb then NS.EUIHook(erb,'ApplyAll',OnApplyAll,'resourceBars') end
        NS.On('PLAYER_ENTERING_WORLD','resourceBars',OnWorld)
    else NS.OffAll('resourceBars') end
    Paint()
end
NS.PaintEllesmereResourceBars=NS.SyncEllesmereResourceSweep
-- side: the row half the tools sit on ('_leftRegion', the default, or '_rightRegion').
function NS.AddEllesmereResourceTextCog(row,kind,position,side)
    side=side or '_leftRegion'
    if not row or not row[side] or not EUI.BuildInlineCog then return end
    -- Read live on every get/set (patch 2 A1): a profile switch brings a new table.
    local title=(kind=='health' and 'Health Bar ' or 'Resource Bar ')..position:gsub('^%l',string.upper)
    local function Axis(axis)
        return {type='slider',label=axis..' Offset',min=-500,max=500,step=1,
            tooltip=(axis=='X' and 'Moves this text left or right' or 'Moves this text up or down')..' from its slot on the bar.',
            get=function() return Settings(kind)[position..axis] end,
            set=function(v) Settings(kind)[position..axis]=v;Paint() end}
    end
    local off=function() local s=Settings(kind);return not s.enabled or s[position]=='none' end
    local WHY='Enable Text Slots And Choose A Visible Value'
    -- Text kit (coverage matrix U10): the Custom color swatch, then position, then the text cog
    -- (coloring mode, size, outline), Ellesmere's row-tool order.
    local function Entry()
        local s=Settings(kind)
        s.texts=type(s.texts)=='table' and s.texts or {}
        local t=s.texts[position]
        if type(t)~='table' then t={};s.texts[position]=t end
        return t
    end
    local function Style() return NS.EllesmereTextStyle and NS.EllesmereTextStyle(Settings(kind),position,11) or {color='default',rgb={1,1,1},size=11,outline='default'} end
    local function Put(k,v) Entry()[k]=v;Paint() end
    if EUI.BuildInlineSwatches then
        pcall(EUI.BuildInlineSwatches,row[side],{{tooltip=title..' Text Custom Color',hasAlpha=false,
            disabled=function() return off() or Style().color~='custom' end,
            disabledTooltip=function() return off() and WHY or 'This option requires '..title..' Text Color: Custom' end,
            getValue=function() local c=Style().rgb;return c[1],c[2],c[3],1 end,
            setValue=function(r,g,b) if Plain(r) and Plain(g) and Plain(b) then Put('rgb',{r,g,b}) end end}},{disabled=off,disabledTooltip=WHY})
    end
    EUI.BuildInlineCog(row[side],{title=title..' Position',icon=EUI.DIRECTIONS_ICON,gap=9,
        disabled=off,disabledTooltip=WHY,rows={Axis('X'),Axis('Y')}})
    EUI.BuildInlineCog(row[side],{title=title..' Text',disabled=off,disabledTooltip=WHY,rows={
        {type='dropdown',label='Text Color',values={default='Default',custom='Custom',class='Class Color'},order={'default','custom','class'},
            tooltip='Default keeps the health and resource text colors; Custom uses the swatch; Class Color uses your class color.',
            get=function() return Style().color end,set=function(v) if v=='default' or v=='custom' or v=='class' then Put('color',v) end end},
        {type='slider',label='Text Size',min=6,max=32,step=1,tooltip='Size of this text. Unset, it follows the Ellesmere bar text.',
            get=function() return Style().size end,set=function(v) if Plain(v) and v>=6 and v<=32 then Put('size',v) end end},
        {type='dropdown',label='Outline',values={default='Default',outline='Outline',thick='Thick Outline',none='None'},order={'default','outline','thick','none'},
            tooltip='The outline drawn around the text. Default keeps the Ellesmere bar text\'s own.',
            get=function() return Style().outline end,set=function(v) if v=='default' or FLAGS[v] then Put('outline',v) end end}}})
end
-- Ellesmere's "Apply to: All | Multiple" on a bar's Text Slots row (G12 follow-up, agent V,
-- 2026-10-07; public EllesmereUI.BuildSyncIcon): copies that bar's whole slot set (on / off, the
-- three choices, offsets and text styles) to the other bar. Nothing in the search prebuild.
local SLOT_KINDS,SLOT_LABELS={'health','primary'},{health='Health Bar',primary='Resource Bar'}
local function Copy(v)
    if type(v)~='table' then return v end
    local t={};for k,x in pairs(v) do t[k]=Copy(x) end;return t
end
local function Same(a,b)
    if type(a)~='table' or type(b)~='table' then return a==b end
    for k,v in pairs(a) do if not Same(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local function ApplySlots(from,targets)
    local zones=FHKEllesmereDB.resourceBarZones
    Settings(from)
    for _,k in ipairs(targets) do if k~=from and SLOT_LABELS[k] then zones[k]=Copy(zones[from]) end end
    NS.SyncEllesmereResourceSweep()
    if EUI.RefreshPage then pcall(EUI.RefreshPage,EUI,true) end
end
NS.ApplyEllesmereResourceSlots=ApplySlots
function NS.AddEllesmereResourceSlotSync(row,kind,side)
    if type(EUI.BuildSyncIcon)~='function' or (EUI.IsSearchPrebuild and EUI.IsSearchPrebuild()) then return end
    local region=type(row)=='table' and row[side or '_leftRegion']
    if not region or not SLOT_LABELS[kind] then return end
    pcall(EUI.BuildSyncIcon,{region=region,
        tooltip='Apply '..SLOT_LABELS[kind]..' Text Slots to the other bar',
        isSynced=function() return Same(Settings('health'),Settings('primary')) end,
        onClick=function() ApplySlots(kind,SLOT_KINDS) end,
        multiApply={elementKeys=SLOT_KINDS,elementLabels=SLOT_LABELS,
            getCurrentKey=function() return kind end,
            onApply=function(checked) ApplySlots(kind,checked or {}) end}})
end
-- The first paint at login: Ellesmere builds its bars before our PLAYER_LOGIN handler runs.
NS.On('PLAYER_LOGIN','resourceBars.login',function() NS.Off('PLAYER_LOGIN','resourceBars.login');NS.SyncEllesmereResourceSweep() end)
