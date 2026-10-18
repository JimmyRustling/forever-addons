if EUI_CLIENT_BLOCKED then return end
-- Companion options: a RegisterPlugin section of our own (EllesmereUI 9.3.5+).
local ADDON = ...
local EUI, NS = _G.EllesmereUI, _G.FHKEllesmereNS
if not EUI or not NS then return end
if type(ADDON) ~= 'string' then ADDON = 'ForeverRefinements' end
local function DB() if type(FHKEllesmereDB)~='table' then FHKEllesmereDB={} end; return FHKEllesmereDB end
-- The shared kit (Bootstrap.lua), with plain fallbacks when it is missing (partial loads, tests).
local function LiveSettings(get,...)
    if NS.EllesmereLiveSettings then return NS.EllesmereLiveSettings(get,...) end
    local a,b=...
    return setmetatable({},{__index=function(_,k) local t=get(a,b);return type(t)=='table' and t[k] or nil end,
        __newindex=function(_,k,v) local t=get(a,b);if type(t)=='table' then t[k]=v end end})
end
local function SectionToggle(fn)
    if NS.EllesmereSectionToggle then return NS.EllesmereSectionToggle(fn) end
    return fn
end
-- A companion on/off setting. An unset value reads as the owning module's default
-- (FHK.EllesmereFrameSetting) or the given default: false, true or a function (compliance
-- review 3 M5: looks that restyle Ellesmere's elements start off on a published install, so
-- they pass false; CODEC-4). A value the player saved always wins.
local function Toggle(text, key, default)
    return {type='toggle',text=text,getValue=function()
        local v=DB()[key]
        if v==nil and NS.EllesmereFrameSetting and NS.EllesmereFrameSetting(key)~=nil then
            return NS.EllesmereFrameOn and NS.EllesmereFrameOn(key) or NS.EllesmereFrameSetting(key)~=false
        end
        if v==nil then
            if type(default)=='function' then return default()==true end
            return default==true
        end
        return v~=false
    end,setValue=function(v)
        DB()[key]=v
        if (key=='healthTextColors' or key=='resourceTextColors') and v==false and NS.RestoreEllesmereNativeText then
            NS.RestoreEllesmereNativeText()
        end
        if key:find('^rarity') and _G.EllesmereNameplates_NS and _G.EllesmereNameplates_NS.RefreshAllSettings then
            _G.EllesmereNameplates_NS.RefreshAllSettings()
        end
    end}
end
-- Fine-tuning rows (audit F47) go behind Ellesmere's own per-section "Show Less Common ..."
-- expander (ELLESMERE_UI_SYSTEMS D5): session-only, searchable, no cache wipe. Cores without it
-- (and the tests) fall back to a per-character switch that drops only the companion's pages.
local PLUGIN_ID='FHKForever'
local ROW_KEYS={'class','general','actionbars','unitframes','nameplates','resourcebars','questtracker','warnings'}
local function ShowAdvanced() return rawget(DB(),'advancedOptions')==true end
local function InvalidateCompanionPages()
    if type(EUI.InvalidateModulePageCache)~='function' or type(EUI.GetPluginModuleKey)~='function' then return end
    for _,k in ipairs(ROW_KEYS) do
        local key=EUI.GetPluginModuleKey(PLUGIN_ID,k)
        if key then pcall(EUI.InvalidateModulePageCache,EUI,key) end
    end
end
local function SetAdvanced(on)
    rawset(DB(),'advancedOptions',on and true or false)
    InvalidateCompanionPages()
    if EUI.RefreshPage then EUI:RefreshPage(true) end
end
NS.SetEllesmereAdvancedOptions=SetAdvanced
-- A section's one Reset (H-41, F5.N34b; native pattern N34): confirmed through NS.EllesmereSectionReset and
-- solo, so the row kit never pairs it; the caller puts it alone on the section's last row.
local function SoloReset(name,fn,tip,keeps)
    local r=NS.EllesmereSectionReset and NS.EllesmereSectionReset(name,fn,tip,keeps) or {type='button',text='Reset '..name,tooltip=tip,onClick=fn,resetKeeps=keeps}
    r.solo=true
    return r
end
-- One setting shown on two pages: say so (audit F09).
local function Shared(cfg, other)
    cfg.tooltip = (cfg.tooltip and cfg.tooltip .. ' ' or '') .. 'Shared setting: also changes ' .. other .. '.'
    return cfg
end
-- One refresh after every write (ELLESMERE_UI_SYSTEMS D4/D10). Ellesmere's own rows call
-- RefreshPage after a change, which re-reads every row's value and disabled state (and its
-- click-blocking overlay). Every companion write queues one refresh for the next frame:
-- toggles, buttons, sliders, colors, swatches, cog and move rows, the visibility checklist.
-- Dropdowns refresh themselves (the widget runs the page's refresh list a frame later), so they
-- add none. A write that navigated away refreshes nothing (review P7).
local function Where()
    local m=type(EUI.GetActiveModule)=='function' and EUI:GetActiveModule() or nil
    local p=type(EUI.GetActivePage)=='function' and EUI:GetActivePage() or nil
    return m,p
end
local refreshQueued=false
local function QueueRefresh()
    if refreshQueued or type(EUI.RefreshPage)~='function' then return end
    refreshQueued=true
    local m,p=Where()
    local function Run()
        refreshQueued=false
        local m2,p2=Where()
        if m==m2 and p==p2 then pcall(EUI.RefreshPage,EUI) end
    end
    if C_Timer and C_Timer.After then C_Timer.After(0,Run) else Run() end
end
NS.QueueEllesmereRefresh=QueueRefresh
local function After(fn)
    if type(fn)~='function' then return fn end
    return function(...)
        local m,p=Where()
        local a,b,c=fn(...)
        local m2,p2=Where()
        if m==m2 and p==p2 then QueueRefresh() end
        return a,b,c
    end
end
-- Dependants (Kit v2, agent O): a row half with dependsOn hides while its master is off, the way
-- Ellesmere's own sections do (EllesmereUI.SectionToggleSetValue / DependentSetValue): the page
-- skips the row, and the master's setValue rebuilds the page only when a gate it drives flips.
--   dependsOn = 'Pet Food Bar'                   -- the master's label (or its cfg.key); on = shown
--   dependsOn = {'Pet Mood Style', 'icon'}        -- shown while that dropdown reads 'icon'
--   dependsOn = {row = 'X', when = function(v) return v ~= 'none' end}
--   dependsOn = function() return Settings().enabled end  -- plain predicate; wrap its trigger with
--                                                        -- NS.EllesmereDependent yourself
-- The master must be built before the row (same page, earlier). An unknown master never hides a row.
local rowMasters={}
local RowValue
local function MasterOf(dep)
    local name=type(dep)=='table' and (dep.row or dep[1]) or dep
    return type(name)=='string' and rowMasters[name] or nil
end
local function GateOpen(dep)
    if type(dep)=='function' then local ok,v=pcall(dep);return not ok or (v and true or false) end
    local m=MasterOf(dep)
    if not m then return true end
    if m.fhkHidden then return false end
    local v=RowValue(m)
    if type(dep)=='table' then
        if type(dep.when)=='function' then local ok,r=pcall(dep.when,v);return ok and r and true or false end
        local want=dep.value
        if want==nil then want=dep[2] end
        if want~=nil then return v==want end
    end
    return v~=nil and v~=false and v~='none' and v~=0
end
NS.EllesmereGateOpen=GateOpen
local function GateSig(gates)
    local out={}
    for i,d in ipairs(gates) do out[i]=GateOpen(d) and '1' or '0' end
    return table.concat(out)
end
local rebuildQueued=false
local function QueueRebuild()
    if rebuildQueued or type(EUI.RefreshPage)~='function' then return end
    rebuildQueued=true
    local m,p=Where()
    local function Run()
        rebuildQueued=false
        local m2,p2=Where()
        if m==m2 and p==p2 then pcall(EUI.RefreshPage,EUI,true) end
    end
    if C_Timer and C_Timer.After then C_Timer.After(0,Run) else Run() end
end
local REFRESH_KEY={toggle='setValue',checkbox='setValue',slider='setValue',colorpicker='setValue',button='onClick',labeledButton='onClick'}
local function Live(cfg)
    if type(cfg)~='table' or cfg.fhkLive then return cfg end
    cfg.fhkLive=true
    if NS.EllesmereButtonWidth then NS.EllesmereButtonWidth(cfg)
    elseif (cfg.type=='button' or cfg.type=='labeledButton') and cfg.width==nil then
        -- Without the kit (tests, a partial load): an estimate at the 13 px button font.
        local text=cfg.type=='button' and cfg.text or cfg.buttonText
        if type(text)=='string' and #text*7+32>180 then cfg.width=math.min(#text*7+32,340) end
    end
    local key=REFRESH_KEY[cfg.type]
    if key then cfg[key]=After(cfg[key]) end
    -- A master of dependsOn rows: rebuild when one of its gates flips (cfg.fhkGates is filled
    -- later in the build, when the first dependant names it).
    if type(cfg.setValue)=='function' then
        local inner=cfg.setValue
        cfg.setValue=function(...)
            local owner=rawget(cfg,'fhkGateOwner') or cfg -- a folded copy points at its original
            local gates=owner.fhkGates
            if not gates then return inner(...) end
            local before=GateSig(gates)
            local a,b,c=inner(...)
            if GateSig(gates)~=before then QueueRebuild() end
            return a,b,c
        end
    end
    for _,list in ipairs({cfg.swatches,cfg.type=='multiSwatch' and cfg.swatches or nil}) do
        for _,sw in ipairs(type(list)=='table' and list or {}) do
            if type(sw)=='table' and not sw.fhkLive then sw.fhkLive=true;sw.setValue=After(sw.setValue) end
        end
    end
    for _,tool in ipairs({'cog','move'}) do
        local o=cfg[tool]
        for _,r in ipairs(type(o)=='table' and type(o.rows)=='table' and o.rows or {}) do
            if type(r)=='table' and not r.fhkLive then r.fhkLive=true;r.set=After(r.set) end
        end
    end
    local vis=cfg.euiVisibility
    if type(vis)=='table' and not vis.fhkLive then
        vis.fhkLive=true;vis.onChanged=After(vis.onChanged or function() end);vis.onOptionChanged=After(vis.onOptionChanged or function() end)
    end
    return cfg
end
NS.EllesmereLiveRow=Live
-- Ellesmere's inline row tools (player: "ellesmere uses cogs for settings, multidirectional
-- arrows for text size, an eye for previews; get those into our UI"). A row half may carry:
--   swatches = {{tooltip,getValue,setValue,hasAlpha}, ...}  inline colour swatches
--   move     = {title, rows={cog rows}}  position cog with Ellesmere's directions icon
--   cog      = {title, rows={cog rows}}  settings cog
--   preview  = {tip, show=fn(), hide=fn() or duration}  eye that previews the element
-- They are built in Ellesmere's order (swatches, then move/cog, then the eye, each further
-- left), share the half's disabled state and explain it the same way. Cog rows use the native
-- popup ({type='slider'|'toggle'|'dropdown'|'colorpicker', label, get, set, ...}).
-- Previews are never left on screen (UI polish, 2026-10-06): an eye turns its preview off when
-- the row is disabled (its toggle went off), when the previewed option changes, when its timer
-- ends, when its page is hidden (tab or module change, page rebuild), when the row is left and
-- when the options panel closes. Previews started elsewhere (the Aspect bar's element preview)
-- register an ender here too (NS.TrackEllesmerePreview).
local liveEyes=setmetatable({},{__mode='k'})
local trackedPreviews={}
local PreviewStop -- the click-to-scroll kit's stop (below): ends the hint fade, the glow and pending clicks
local function HidePreviews()
    for _,off in pairs(liveEyes) do pcall(off) end
    for key,stop in pairs(trackedPreviews) do trackedPreviews[key]=nil;pcall(stop) end
    if PreviewStop then PreviewStop() end
end
NS.HideEllesmerePreviews=HidePreviews
function NS.TrackEllesmerePreview(key,stop) if type(key)=='string' then trackedPreviews[key]=type(stop)=='function' and stop or nil end end
function RowValue(cfg) -- the local declared with the dependsOn gates above
    if type(cfg.getValue)~='function' then return nil end
    local ok,v=pcall(cfg.getValue)
    if ok then return v end
end
local function DisabledTip(tip)
    if type(EUI.ResolveDisabledTip)=='function' then
        local ok,t=pcall(EUI.ResolveDisabledTip,{disabledTooltip=tip})
        if ok and type(t)=='string' then return t end
    end
    if type(tip)=='function' then local ok,t=pcall(tip);tip=ok and t or nil end
    if type(tip)~='string' then return nil end
    return EUI.DisabledTooltip and EUI.DisabledTooltip(tip) or tip
end
local function Eye(region,cfg)
    local p=cfg.preview
    local visible,invisible=EUI.EYE_VISIBLE_ICON,EUI.EYE_INVISIBLE_ICON
    if not (visible and invisible) then return end
    local off=type(p.disabled)=='function' and p.disabled or type(cfg.disabled)=='function' and cfg.disabled or nil
    local tip=p.disabledTooltip or cfg.disabledTooltip
    local shown,token,valueAtShow=false,0,nil
    local btn=CreateFrame('Button',nil,region)
    btn:SetSize(26,26)
    btn:SetPoint('RIGHT',NS.EUIField(region,'_lastInline') or NS.EUIField(region,'_control') or region,'LEFT',-8,0)
    region._lastInline=btn
    btn:SetFrameLevel(region:GetFrameLevel()+5)
    local tex=btn:CreateTexture(nil,'OVERLAY');tex:SetAllPoints()
    local function Paint()
        tex:SetTexture(shown and invisible or visible)
        btn:SetAlpha(off and off() and .15 or (btn:IsMouseOver() and .7 or .4))
    end
    local function Set(on)
        if not on and not shown then return end
        -- A preview with no hide (review R3-4) cannot be pulled back: its own timer ends it and the
        -- eye flips back then, so the icon never claims the preview is off while it still shows.
        if not on and not p.hide then return end
        shown=on;token=token+1;Paint()
        if on then
            valueAtShow=RowValue(cfg)
            liveEyes[btn]=function() Set(false) end
            if p.show then pcall(p.show) end
            -- A one-shot or timed preview ends by itself, and its hide runs then (D8).
            if (not p.hide or p.duration) and C_Timer and C_Timer.After then
                local mine=token
                C_Timer.After(p.duration or 3,function()
                    if mine~=token then return end
                    shown=false;liveEyes[btn]=nil;token=token+1;Paint()
                    if p.hide then pcall(p.hide) end
                end)
            end
        else
            liveEyes[btn]=nil
            if p.hide then pcall(p.hide) end
        end
    end
    btn:SetScript('OnHide',function() Set(false) end)
    btn:SetScript('OnEnter',function(self) self:SetAlpha(.7);if EUI.ShowWidgetTooltip then EUI.ShowWidgetTooltip(self,p.tip or 'Preview') end end)
    btn:SetScript('OnLeave',function() if EUI.HideWidgetTooltip then EUI.HideWidgetTooltip() end;Paint() end)
    btn:SetScript('OnClick',function() Set(not shown) end)
    local block=CreateFrame('Frame',nil,btn);block:SetAllPoints();block:SetFrameLevel(btn:GetFrameLevel()+10);block:EnableMouse(true)
    block:SetScript('OnEnter',function()
        local t=DisabledTip(tip)
        if EUI.ShowWidgetTooltip and t then EUI.ShowWidgetTooltip(btn,t) end
    end)
    block:SetScript('OnLeave',function() if EUI.HideWidgetTooltip then EUI.HideWidgetTooltip() end end)
    local function Refresh()
        local disabled=off and off() or false
        block:SetShown(disabled)
        if shown and (disabled or RowValue(cfg)~=valueAtShow) then Set(false) end
        Paint()
    end
    Refresh()
    if EUI.RegisterWidgetRefresh then EUI.RegisterWidgetRefresh(Refresh) end
    return btn
end
local OPEN_ICON='Interface\\AddOns\\EllesmereUI\\media\\icons\\eui-open.png'
-- The glow preview's sample icon (G7, agent V, 2026-10-07). Ellesmere's GlowOptions.BuildPreview
-- shows Shadow Bolt (136197) unless it is given an icon, so every glow row showed a warlock spell,
-- even to a hunter. A site may name its own (glowSite.previewIcon); else a spell of the player's class.
do
    local CLASS_ICON={HUNTER=3044,WARRIOR=78,ROGUE=1752,MAGE=133,WARLOCK=686,PRIEST=585,DRUID=5176,SHAMAN=403,PALADIN=635}
    function NS.EllesmereGlowPreviewIcon()
        local ok,_,cls=pcall(UnitClass,'player')
        local id=ok and type(cls)=='string' and CLASS_ICON[cls]
        if not id then return nil end
        local get=C_Spell and C_Spell.GetSpellTexture or _G.GetSpellTexture
        local ok2,tex=pcall(get,id)
        return ok2 and (type(tex)=='number' or type(tex)=='string') and tex or nil
    end
end
local function Prebuild()
    return type(EUI.IsSearchPrebuild)=='function' and EUI.IsSearchPrebuild() or false
end
-- Click-to-scroll (G-NEW-7): while a page builds (never in the search pre-build), the record of its
-- section headers, the labels each section offers (built or not: dependsOn, Show Less Common) and the
-- row half that holds each built label. The kit below resolves preview parts against it.
local navRec
local function NavLabel(cfg)
    if type(cfg)~='table' or cfg.type=='label' or type(cfg.text)~='string' or cfg.text=='' then return nil end
    return cfg.text
end
local function NavOffer(title,cfg)
    local text=navRec and NavLabel(cfg)
    if text then navRec.offered[title..'\n'..text]=true end
end
local function NavRow(title,row,cfg,side)
    local text=navRec and type(row)=='table' and NavLabel(cfg)
    if not text then return end
    local k=title..'\n'..text
    if navRec.rows[k]==nil then navRec.rows[k]={row=row,side=side} end
end
-- cfg.decorate(region) (RU-B12-01): a builder's own extra on the half it landed in (left or right), so a row the
-- kit pairs keeps its decoration (the Damage Flash sync icon).
local function Extras(row,side,cfg)
    if type(cfg)~='table' or not (cfg.swatches or cfg.move or cfg.cog or cfg.preview or cfg.link or cfg.glowSite or cfg.decorate) then return end
    -- Search prebuild: labels only, no frames.
    if Prebuild() or type(row)~='table' then return end
    local region=row[side]
    if type(region)~='table' then return end
    local disabled,tip=cfg.disabled,cfg.disabledTooltip
    -- A native multiSwatch row draws its own swatches: adding them inline drew every one twice
    -- (player report 2026-10-07: twelve Aspect Colors swatches and a cut "Asp..." label).
    if cfg.swatches and cfg.type~='multiSwatch' and EUI.BuildInlineSwatches then
        pcall(EUI.BuildInlineSwatches,region,cfg.swatches,{disabled=disabled,disabledTooltip=tip})
    end
    for _,kind in ipairs({'move','cog'}) do
        local o=cfg[kind]
        if type(o)=='table' and EUI.BuildInlineCog then
            local spec={}
            for k,x in pairs(o) do spec[k]=x end
            if kind=='move' then spec.icon=EUI.DIRECTIONS_ICON;spec.gap=9 end
            spec.disabled=spec.disabled or disabled
            if spec.disabled then spec.disabledTooltip=spec.disabledTooltip or tip or cfg.text end
            pcall(EUI.BuildInlineCog,region,spec)
        end
    end
    if type(cfg.preview)=='table' then pcall(Eye,region,cfg) end
    if type(cfg.glowSite)=='table' and EUI.GlowOptions and type(EUI.GlowOptions.AttachInline)=='function' then
        -- The row's final label decides whether its colors and preview fit inline (kit, agent S).
        if NS.EllesmereFitGlowSite then NS.EllesmereFitGlowSite(cfg) end
        pcall(EUI.GlowOptions.AttachInline,region,cfg.glowSite)
        -- The live glow icon beside the swatches, as Ellesmere's Glows page (matrix #21).
        local anchor=NS.EUIField(region,'_lastInline') or NS.EUIField(region,'_control')
        if anchor and type(EUI.GlowOptions.BuildPreview)=='function' and not cfg.glowSite.noPreview then
            -- A compact preview when the site asks for one (bar glows: 56 x 12, agent S), so the label keeps its room.
            -- Its sample icon (G7): the site's own, else a spell of the player's class (never Ellesmere's Shadow Bolt).
            local ok,pv=pcall(EUI.GlowOptions.BuildPreview,region,cfg.glowSite,{anchor=anchor,x=-12,width=cfg.glowSite.previewWidth,height=cfg.glowSite.previewHeight,
                icon=cfg.glowSite.previewIcon or NS.EllesmereGlowPreviewIcon})
            if ok and type(pv)=='table' then region._lastInline=pv end
        end
    end
    -- An open icon to the section where a feature lives.
    if type(cfg.link)=='table' and EUI.BuildInlineCog then
        pcall(EUI.BuildInlineCog,region,{icon=OPEN_ICON,gap=9,tip='Open '..tostring(cfg.link.section or cfg.link.page),
            show=function() if NS.OpenEllesmereCompanionSection then NS.OpenEllesmereCompanionSection(cfg.link) end end})
    end
    if type(cfg.decorate)=='function' then pcall(cfg.decorate,region) end
end
NS.EllesmereRowExtras=Extras
-- A checkbox dropdown half (native pattern N17; F4.G5b): {type='checkboxDropdown', text, tooltip,
-- items={{key=,label=},...}, getItem=fn(key)->bool, setItem=fn(key,bool), disabled, disabledTooltip,
-- width}. Ellesmere's DualRow has no such half. As Ellesmere's own pages do (9.3.9 and 9.4
-- EUI_Colors_Options.lua:255-272, EUI_ActionBars_Options.lua:457-482), the row is built with a
-- placeholder dropdown half (Ellesmere draws its label, tooltip and greyed state) and the public
-- EllesmereUI.BuildVisOptsCBDropdown takes the place of that half's control. The half and its control
-- are read through NS.EUIField (TIER_C 2.1); nothing is written into Ellesmere's row. The search
-- pre-build gets the placeholder only (labels, no frames).
local PLACEHOLDER='__placeholder'
local function CheckboxStandIn(cfg)
    if type(cfg)~='table' or cfg.type~='checkboxDropdown' then return cfg end
    return {type='dropdown',text=cfg.text,tooltip=cfg.tooltip,values={[PLACEHOLDER]='...'},order={PLACEHOLDER},
        disabled=cfg.disabled,disabledTooltip=cfg.disabledTooltip,
        getValue=function() return PLACEHOLDER end,setValue=function() end}
end
local function CheckboxHalf(row,side,cfg)
    if type(cfg)~='table' or cfg.type~='checkboxDropdown' or type(cfg.items)~='table' then return end
    if Prebuild() or type(EUI.BuildVisOptsCBDropdown)~='function' then return end
    local region=NS.EUIField(row,side)
    if type(region)~='table' or type(region.GetFrameLevel)~='function' then return end
    local get,set=cfg.getItem,After(cfg.setItem)
    local ok,dd,refresh=pcall(EUI.BuildVisOptsCBDropdown,region,cfg.width or 170,region:GetFrameLevel()+2,cfg.items,
        function(k) return type(get)=='function' and get(k)==true end,
        function(k,v) if type(set)=='function' then set(k,v==true) end end,
        nil,nil,nil,nil,nil,{disabled=cfg.disabled,disabledTooltip=cfg.disabledTooltip})
    if not ok or type(dd)~='table' then return end -- the placeholder stays
    local stand=NS.EUIField(region,'_control')
    if type(stand)=='table' and type(stand.Hide)=='function' then stand:Hide() end
    local PP=EUI.PanelPP
    if type(PP)=='table' and type(PP.Point)=='function' then PP.Point(dd,'RIGHT',region,'RIGHT',-20,0)
    else dd:SetPoint('RIGHT',region,'RIGHT',-20,0) end
    if type(refresh)=='function' and EUI.RegisterWidgetRefresh then EUI.RegisterWidgetRefresh(refresh) end
end
local function Title(text) return (text:lower():gsub('(%a)([%w\']*)',function(a,b) return a:upper()..b end)) end
local function RenderSection(W, header, parent, v, y)
    -- The header waits for the first row, so a section with nothing to show
    -- (a builder that is not loaded, for example) leaves no empty title behind.
    local titled
    local function Head()
        if titled then return end
        titled=true
        local f,h=header(W,parent,v.title,y); y=y-h
        if navRec and type(f)=='table' and navRec.sections[v.title]==nil then navRec.sections[v.title]=f end
    end
    local function Emit(left,right)
        Head()
        -- Navigation: Ellesmere's own link row (a label and an "Open Settings" button), D6.
        if type(left)=='table' and left.type=='link' and type(EUI.BuildLinkRow)=='function' and not Prebuild() then
            local ok,ny=pcall(EUI.BuildLinkRow,parent,y,left.text,left.module,left.page,left.section,left.highlight)
            if ok and type(ny)=='number' then y=ny;return nil end
        end
        -- An action card row (F8.G20a): Ellesmere's own cards (public EllesmereUI.BuildActionCardRow, Tier A),
        -- {type='actionCard', cards={{title, desc, icon, onClick}, ...}} (one or two, side by side); without it (an
        -- older core, the tests) a button per card with the same words. Never in the search pre-build (its builder
        -- gives labels there).
        if type(left)=='table' and left.type=='actionCard' then
            local cards=type(left.cards)=='table' and left.cards or {}
            if type(EUI.BuildActionCardRow)=='function' and not Prebuild() and #cards>0 then
                local ok,ny=pcall(EUI.BuildActionCardRow,parent,y,cards)
                if ok and type(ny)=='number' then y=ny;return nil end
            end
            local function Button(c) return c and {type='button',text=c.title,tooltip=c.desc,onClick=c.onClick} end
            left,right=Button(cards[1]) or right,Button(cards[2]) or right
        end
        if type(left)=='table' and left.type=='link' then
            -- The click reads the link, not the button that replaces it (the button has no module).
            local link=left
            left={type='button',text=link.text,tooltip=link.tooltip,onClick=function()
                if EUI.NavigateToElementSettings then EUI:NavigateToElementSettings(link.module,link.page,link.section,nil,link.highlight) end end}
        end
        local vis=type(left)=='table' and left.euiVisibility
        if vis and type(EUI.BuildVisibilityRow)=='function' then
            Live(left)
            local o={}
            for k,x in pairs(left.euiVisibility) do o[k]=x end
            local ok,row,height=pcall(EUI.BuildVisibilityRow,W,parent,y,o,Live(right))
            if ok and type(height)=='number' then
                y=y-height;Extras(row,'_rightRegion',right)
                NavRow(v.title,row,left,'left');NavRow(v.title,row,right,'right')
                return row
            end
        end
        local row,height=W:DualRow(parent,y,Live(CheckboxStandIn(left)),Live(CheckboxStandIn(right))); y=y-height
        Extras(row,'_leftRegion',left);Extras(row,'_rightRegion',right)
        CheckboxHalf(row,'_leftRegion',left);CheckboxHalf(row,'_rightRegion',right)
        NavRow(v.title,row,left,right~=nil and 'left' or 'full');NavRow(v.title,row,right,'right')
        return row
    end
    -- A note beside a setting (UI polish, player 2026-10-06) joins that setting's tooltip, and
    -- settings left without a partner pair up, so both columns hold settings, as on Ellesmere's pages.
    -- A row with one setting and an empty side waits for the next such row. Notes that only say
    -- "move it in Unlock Mode" are dropped: the move icon on the row does that. cfg.solo keeps a
    -- row as built (its caller decorates the returned row).
    local pending
    local function Ctrl(c) return type(c)=='table' and c.type~='label' end
    local function Note(c) return type(c)=='table' and c.type=='label' and not c.keep and type(c.text)=='string' and c.text~='' end
    local function Blank(c) return c==nil or (type(c)=='table' and c.type=='label' and (c.text==nil or c.text=='')) end
    local function MoveNote(c) return Note(c) and c.text:find('Unlock Mode',1,true)~=nil and c.text:find('^Move ')~=nil end
    local function Fold(ctrl,note)
        if not Note(note) or MoveNote(note) then return ctrl end
        local c={}
        for k,x in pairs(ctrl) do c[k]=x end
        if c.tooltip==nil or c.tooltip=='' then c.tooltip=note.text
        elseif type(c.tooltip)=='string' then c.tooltip=c.tooltip..'\n\n'..note.text
        elseif type(c.tooltip)=='function' then
            -- A computed tooltip keeps the note too (review R3-16).
            local tipFn,extra=c.tooltip,note.text
            c.tooltip=function(...) local t=tipFn(...);return (type(t)=='string' and t~='' and t..'\n\n' or '')..extra end
        end
        return c
    end
    local function Flush()
        if pending then local p=pending;pending=nil;Emit(p,EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}) end
    end
    local function Place(left,right)
        local single
        if Ctrl(left) and (Note(right) or Blank(right)) then single=Fold(left,right)
        elseif Ctrl(right) and (Note(left) or Blank(left)) then single=Fold(right,left) end
        if single and not single.solo then
            if pending then local p=pending;pending=nil;return Emit(p,single) end
            pending=single
            return nil
        end
        if MoveNote(left) and Blank(right) then return nil end
        Flush()
        return Emit(left,right)
    end
    -- dependsOn (Kit v2): every labelled half is a possible master; a dependant whose gate is
    -- closed is left out (a lone remaining half pairs up with the next single row).
    local function Register(c)
        if type(c)~='table' or c.type=='label' then return end
        c.fhkHidden=nil;c.fhkGateOwner=c
        for _,k in ipairs({c.text,c.label,c.key}) do if type(k)=='string' and k~='' then rowMasters[k]=c end end
    end
    local function Gate(c)
        if type(c)~='table' or c.dependsOn==nil then return c end
        local m=MasterOf(c.dependsOn)
        if m then
            m.fhkGates=m.fhkGates or {}
            local seen=false
            for _,d in ipairs(m.fhkGates) do if d==c.dependsOn then seen=true end end
            if not seen then m.fhkGates[#m.fhkGates+1]=c.dependsOn end
        end
        if GateOpen(c.dependsOn) then return c end
        c.fhkHidden=true
        return nil
    end
    local function Gated(left,right)
        Register(left);Register(right)
        local l,r=Gate(left),Gate(right)
        if l==left and r==right then return left,right,true end
        if l==nil and r==nil then return nil,nil,false end
        -- RU-B11-01: a half gated off beside a blank half leaves no row (no empty 50 px band, P5 / N29).
        if (l==nil and Blank(r)) or (r==nil and Blank(l)) then return nil,nil,false end
        local blank=EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}
        return l or blank,r or blank,true
    end
    -- Fine-tuning rows wait for the section's end, behind its "Show Less Common" expander.
    local advanced={}
    -- F4.SC-11 (N34): a solo section Reset (NS.EllesmereSectionReset marks it) waits until the next row, so the
    -- Reset that closes the section's rows stays its last row after the expander's rows too.
    local held
    local function Lone(c) return type(c)=='table' and c.sectionReset==true and c.solo==true end
    local function Release() if held then local h=held;held=nil;Flush();Emit(h[1],h[2]) end end
    v.builder(function(left,right,adv)
        local show
        NavOffer(v.title,left);NavOffer(v.title,right)
        left,right,show=Gated(left,right)
        if not show then return nil end
        if adv then advanced[#advanced+1]={left,right};return nil end
        Release()
        if (Lone(left) and Blank(right)) or (Lone(right) and Blank(left)) then Flush();held={Lone(left) and left or right,EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}};return nil end
        return Place(left,right)
    end)
    Flush()
    if #advanced==0 then Release() end
    if #advanced>0 then
        Head()
        local key='fhk:'..v.title
        local label='Show Less Common '..Title(v.title)..' Options'
        if type(EUI.BuildLessCommonExpander)=='function' and type(EUI.FinishLessCommonExpander)=='function' then
            local ok,expanded,ny=pcall(EUI.BuildLessCommonExpander,parent,y,key,label)
            if ok then
                y=ny or y
                if expanded then
                    for _,r in ipairs(advanced) do Place(r[1],r[2]) end
                    Flush()
                end
                local ok2,fy=pcall(EUI.FinishLessCommonExpander,parent,y,key,label)
                if ok2 and type(fy)=='number' then y=fy end
                Release()
                return y
            end
        end
        -- Older cores: the per-character switch.
        if ShowAdvanced() then
            for _,r in ipairs(advanced) do Place(r[1],r[2]) end
            Flush()
        else
            local _,height=W:DualRow(parent,y,{type='label',text=#advanced..' advanced '..(#advanced==1 and 'row' or 'rows')..' hidden'},
                Live({type='button',text='Show Advanced Options',onClick=function() SetAdvanced(true) end}))
            y=y-height
        end
        Release()
    end
    return y
end
NS.EllesmereRenderSection=RenderSection

-- Ellesmere 9.3.5+ seals its own pages from outside addons and offers
-- RegisterPlugin instead: there the companion gets its own sidebar section.
-- "Mirror Ellesmere" (player, 2026-10-06): one sidebar row per Ellesmere module the companion
-- refines, each split into page tabs the way Ellesmere's own modules split theirs. A row lists
-- its pages in order and each page its sections in order; a section that is not listed goes on
-- the first page of its Ellesmere module's row. Pages and rows with nothing to show for this
-- class are left out. The class row (named after the player's class) comes first.
local PLUGIN_ROWS={
    {key='general',title='General',folders={'_EUIGlobal'},
        description='Motion and sound for all of Forever Refinements.',
        pages={{'General',{'QUICK SETUP','FOREVER MOTION','AUDIO DEVICE','MIRROR BARS'}},
            {'Style',{'FOREVER THEME PRESETS','ELEMENT OPACITY','DIM IN COMBAT'}}}},
    {key='actionbars',title='Action Bars',folders={'EllesmereUIActionBars','EllesmereUICooldownManager'},
        description='Key labels, action history and XP text beside the Ellesmere action bars.',
        pages={{'Bars',{'KEY LABELS AND MENU','COOLDOWN KEY LABELS','SHARED COOLDOWNS'}},
            {'Action History',{'KEY PRESS AND ACTION HISTORY'}},{'XP Bar',{'XP TEXT'}}}},
    {key='unitframes',title='Unit Frames',folders={'EllesmereUIUnitFrames'},
        description='Text colors, frame marks, class elements and pet elements on the Ellesmere unit frames.',
        pages={{'Frame Cues',{'COLOR AND TEXT REFINEMENTS','RANGE BAR','TARGET RANGE FADE','TARGET QUEST MARK','POWER TEXT ORDER','PVP FLAG TIMER'}},
            {'Class',{'ASPECTS','CLASS BUFFS','WEAPON ENCHANTS','CLASS SUPPLIES'}},
            {'Pet',{'PET SUMMON GLOW','SUMMON HAWK','PET AURAS AND TARGET','PET HEALTH','PET HAPPINESS AND COMBAT','PET FOOD'}}}},
    {key='nameplates',title='Nameplates',folders={'EllesmereUINameplates'},
        description='Range, corpse and rarity cues on the Ellesmere nameplates.',
        pages={{'Range',{'HUNTER RANGE CUES','RANGE INDICATOR STYLE'}},
            {'Display',{'NAMEPLATE CUES','NAMEPLATE GLOWS','CLASS ICONS','ENEMY ABILITIES','HOSTILE PLAYER ALERT','DANGER MOB ALERT','MOB RARITY','NAMEPLATE OPACITY'}}}},
    {key='resourcebars',title='Resource Bars',folders={'EllesmereUIResourceBars'},
        description='Range indicator, swing timers and text slots.',
        pages={{'Range',{'RANGE INDICATOR'}},
            -- Everything that adds to Ellesmere's swing timer, in one place (player, 2026-10-06).
            {'Swing Timer',{'SWING TIMERS','COMBINED BAR','MELEE SWING TIMER','OFF HAND SWING TIMER','RANGED SWING TIMER','HUNTER TIMING COMPATIBILITY','AUTO ATTACK INDICATORS','CURSOR SWING RINGS'}},
            -- V360-09 (360 review, 2026-10-14): the CLASS SETUP link rows are gone (each opened an Ellesmere page the sidebar
            -- already reaches); the page stays only where a class section lands on it.
            {'Class Setup',{'BEHIND INDICATOR','ENERGY TICK','BANKED CAT ENERGY'}},
            {'Text Slots',{'HEALTH AND RESOURCE TEXT SLOTS'}}}},
    -- Quests (G-NEW-28, F4.G28, QT28R-6; G-NEW-29, F4.G29, retitled from Quest Tracker): Ellesmere's Quest Tracker
    -- module and the Map & Quest Log card of its Blizzard Skins module. With that second folder, FOLDER_ROW sends any
    -- later Blizzard Skins section that has no home of its own in a page list to this row.
    {key='questtracker',title='Quests',folders={'EllesmereUIQuestTracker','EllesmereUIBlizzardSkin'},
        description='Objective colors on the quest tracker and quest log text.',
        pages={{'Quest Tracker',{'OBJECTIVE COLORS'}},{'Quest Log',{'QUEST LOG COLORS'}}}},
    {key='warnings',title='Warnings',folders={'EllesmereUIQoL'},
        description='Warnings, cues, leveling helpers, vendor restock and training.',
        pages={{'Warnings',{'HUNTER WARNINGS','WARNINGS','WARNING LANES','HUNTER COLORS','CUE COLORS'}},
            {'Cues',{'HUNTER CUES','REACTIVE GLOWS','NEXT SHOT','CENTER ICON','MELEE AND THREAT','PET CUES','CLASS CUES','TRACKING CUES'}},
            -- LEVEL SCREENSHOT is gone (F4.CUT-1, cut list C34: Screenshot on Level Up retired).
            {'Leveling',{'LEVELING HELPERS','LOOT WINDOW','LOOT HIGHLIGHTS','HUNTER TOOLS','NEW SPELLS','PROFESSIONS','WEAPON SKILL','REPUTATION FOLLOWS','RESURRECTION'}},
            {'Vendor & Training',{'VENDOR RESTOCK','TRAINING'}}}},
}
-- Section title -> {row key, page, order}; Ellesmere folder -> its row.
local SECTION_HOME,FOLDER_ROW,ROW_BY_KEY={},{},{}
for _,row in ipairs(PLUGIN_ROWS) do
    ROW_BY_KEY[row.key]=row
    for _,folder in ipairs(row.folders) do FOLDER_ROW[folder]=row end
    for p,page in ipairs(row.pages) do
        for s,title in ipairs(page[2]) do SECTION_HOME[title]={row.key,page[1],p*100+s} end
    end
end
-- pluginSections[rowKey][page] = ordered sections; sectionAt[title] = where one lives.
local pluginSections,sectionAt,pluginRegistered={},{},false
local queued=0
local function PluginMode() return type(EUI.RegisterPlugin)=='function' end
NS.EllesmereOptionsPluginMode=PluginMode
-- Options follow the logged-in character's class (player, 2026-10-06: "hide irrelevant
-- options from their class"). A class never changes in a session, so the gate is read
-- when sections register. Sections not listed show for every class.
local function PlayerClass() local ok,_,class=pcall(UnitClass,'player');return ok and class or nil end
NS.EllesmerePlayerClass=PlayerClass
local PET_CLASSES={HUNTER=true,WARLOCK=true}
local SECTION_CLASSES={
    ['ASPECTS']={HUNTER=true},['PET FOOD']={HUNTER=true},['HUNTER CUES']=PET_CLASSES,
    ['HUNTER RANGE CUES']={HUNTER=true},['HUNTER TOOLS']={HUNTER=true},['PET HAPPINESS AND COMBAT']=PET_CLASSES,['HUNTER TIMING COMPATIBILITY']={HUNTER=true},
    ['COMBINED BAR']={HUNTER=true},
    ['HUNTER AURAS']={HUNTER=true},
    ['AURA ICON LOOK']={HUNTER=true},['AURA PICKER']={HUNTER=true},['REACTIVE GLOWS']={HUNTER=true},['NEXT SHOT']={HUNTER=true},['CENTER ICON']={HUNTER=true},['MELEE AND THREAT']={HUNTER=true},
    ['PET AURAS AND TARGET']=PET_CLASSES,['PET SUMMON GLOW']=PET_CLASSES,['SUMMON HAWK']={HUNTER=true},['PET HEALTH']=PET_CLASSES,['PET CUES']=PET_CLASSES,
    -- class kits: each section only where its class has the feature
    ['CLASS BUFFS']={PALADIN=true,PRIEST=true,MAGE=true,WARLOCK=true,SHAMAN=true,DRUID=true,WARRIOR=true},
    ['CLASS SUPPLIES']={WARLOCK=true,SHAMAN=true,ROGUE=true,MAGE=true,PALADIN=true,PRIEST=true,DRUID=true},
    ['BEHIND INDICATOR']={ROGUE=true,DRUID=true},['ENERGY TICK']={ROGUE=true,DRUID=true},['BANKED CAT ENERGY']={DRUID=true},
    -- Mage, shaman, warlock and paladin: the Forever Proc Glow rows (agent M, matrix #16).
    ['CLASS CUES']={ROGUE=true,DRUID=true,WARRIOR=true,MAGE=true,SHAMAN=true,WARLOCK=true,PALADIN=true},
    ['PET WARNINGS']={WARLOCK=true},
}
local function SectionAllowed(title)
    local set=SECTION_CLASSES[title]
    if not set then return true end
    local class=PlayerClass()
    -- An unreadable class keeps every section, so nothing is lost on a client fault.
    return class==nil or set[class]==true
end
NS.EllesmereSectionAllowed=SectionAllowed
-- Shared sections named for the hunter keep a class-neutral title on other classes.
-- Warlocks keep the pet cues (player, 2026-10-06: "warlocks have pets so some options are applicable").
local NEUTRAL_TITLES={['HUNTER WARNINGS']='WARNINGS',['HUNTER COLORS']='CUE COLORS',['HUNTER CUES']='PET CUES'}
local function ClassTitle(title)
    local class=PlayerClass()
    if class==nil or class=='HUNTER' then return title end
    return NEUTRAL_TITLES[title] or title
end
NS.EllesmereClassSectionTitle=ClassTitle
local function AddSection(rowKey,page,title,builder,order)
    if sectionAt[title] then return end
    local pages=pluginSections[rowKey] or {};pluginSections[rowKey]=pages
    local list=pages[page] or {};pages[page]=list
    local v={title=title,builder=builder,order=order}
    local at=#list+1
    for i,o in ipairs(list) do if o.order>order then at=i;break end end
    table.insert(list,at,v)
    sectionAt[title]={row=rowKey,page=page,v=v}
end
-- The class row hosts the class's own sections (player, patch 2 A9: "the Hunter page redirects
-- all over the UI instead of grouping"). Each class lists its tabs and, per tab, the sections
-- that move there from their Ellesmere module's row; class-neutral sections stay where they are.
-- Titles are the ones a section registers under for that class (ClassTitle: PET CUES for a warlock).
local CLASS_ROWS={
    -- Hunter Timing Compatibility stays with the other swing timer additions (Resource Bars > Swing Timer).
    -- G15 (player, 2026-10-07: "too much crammed into the one menu ... a tab per at the top with
    -- preview"): one tab per area, each with its live header (agent T). Five tabs at most
    -- (StandaloneTests), so the aspects share a tab with the range cues they follow; Weapon
    -- Enchants (weapon buff icons) sit with the aura icons; Beast Tooltip (HUNTER TOOLS) heads Pet.
    HUNTER={{'Aspects & Range',{'HUNTER','ASPECTS','HUNTER RANGE CUES'}},
        {'Cues',{'HUNTER CUES','REACTIVE GLOWS','NEXT SHOT','CENTER ICON','MELEE AND THREAT'}},
        {'Auras',{'HUNTER AURAS','AURA ICON LOOK','AURA PICKER','WEAPON ENCHANTS'}},
        {'Warnings',{'HUNTER WARNINGS','HUNTER COLORS'}},
        {'Pet',{'HUNTER TOOLS','PET SUMMON GLOW','SUMMON HAWK','PET AURAS AND TARGET','PET HEALTH','PET HAPPINESS AND COMBAT','PET FOOD'}}},
    WARLOCK={{'Class Kit',{'CLASS BUFFS','CLASS SUPPLIES','WEAPON ENCHANTS','CLASS CUES'}},
        {'Pet',{'PET SUMMON GLOW','PET AURAS AND TARGET','PET HAPPINESS AND COMBAT','PET CUES','PET HEALTH','PET WARNINGS'}}},
}
local KIT_SECTIONS={'CLASS BUFFS','WEAPON ENCHANTS','CLASS SUPPLIES','CLASS CUES','BEHIND INDICATOR','ENERGY TICK','BANKED CAT ENERGY'}
for _,class in ipairs({'WARRIOR','PALADIN','ROGUE','PRIEST','SHAMAN','MAGE','DRUID'}) do CLASS_ROWS[class]={{'Class Kit',KIT_SECTIONS}} end
local function ClassHome(title)
    local rows=CLASS_ROWS[PlayerClass() or '']
    for p,page in ipairs(rows or {}) do
        for s,t in ipairs(page[2]) do if t==title then return page[1],p*100+s end end
    end
end
NS.EllesmereClassRows=CLASS_ROWS
local function QueuePluginSection(folder,title,builder)
    queued=queued+1
    local page,order=ClassHome(title)
    if page then return AddSection('class',page,title,builder,order) end
    local home=SECTION_HOME[title]
    if home then return AddSection(home[1],home[2],title,builder,home[3]) end
    local row=FOLDER_ROW[folder] or ROW_BY_KEY.general
    AddSection(row.key,row.pages[1][1],title,builder,10000+queued)
end
-- Click-to-scroll previews (G-NEW-7, build F5.PV1; scopes/G-NEW-7-click-to-scroll-previews.md 5.2-5.5,
-- F1R-08; native patterns N4, N6, N36). A header builder names its parts on every paint:
--   local owner=NS.PreviewOwner(builderId,cellId,MAP)   -- MAP[key]={'SECTION','Row Label',...,'Master Label'}
--   NS.PreviewPaintBegin(owner,header); NS.PreviewHit(owner,part,key,index,opts); NS.PreviewPaintEnd(owner)
-- The owner is fixed by the page whose header is building ({row, page, builderId, cellId}); a repaint
-- outside a header build reuses the builder's last owner. The builder's file holds its MAP (P8). Each
-- (owner, key, index) keeps one anchor frame of ours carrying one Ellesmere overlay (public
-- EllesmereUI.CreatePreviewHitOverlay in non-text mode, EllesmereUI_Widgets.lua:2246), reparented and
-- resized on every paint, so repaints and rebuilds create nothing new. A part shows its overlay only while
-- it shows and its row, or that feature's master, is offered on THIS page: no cross-page jump. A click
-- scrolls (EllesmereUI.SmoothScrollTo) and 0.15 s later glows the row half (EllesmereUI.MakeSettingGlow on
-- a frame of ours). The hint line goes after the first click on this character (our own flag, never
-- Ellesmere's saved variable). Tier A only: no hook, no `_` read; nothing runs while the options are closed.
local pvOwners,pvLast,pvPage,pvStamp,pvRecords,pvBuilding,pvHints={},{},{},{},{},{},{}
local pvGen,pvToken,pvCtxRow,pvCtxPage,pvTarget,pvGlow,pvFade=0,0
local HINT_H,HINT_Y,HINT_RISE,HINT_FADE,HINT_ALPHA=29,17,12,.3,.45
local HINT_TEXT='Click elements to scroll to and highlight their options' -- Ellesmere's own L key
local SECTION_LEAD,ROW_REACH,ROW_LEAD,GLOW_DELAY,MIN_HIT,TEXT_PAD=40,200,160,.15,8,4
local function PvFn(name) return type(EUI[name])=='function' end
local function PvNum(v) return type(v)=='number' and v==v and v or nil end
local function PvShown(f) return type(f)=='table' and (type(f.IsVisible)~='function' or f:IsVisible()==true) end
local function PvMeasure(part,method)
    local fn=part[method]
    if type(fn)~='function' then return nil end
    local ok,v=pcall(fn,part)
    return ok and PvNum(v) or nil
end
-- Every helper an overlay needs to lead somewhere; without them no overlay is made (no dead hit).
local function PvReady()
    return PvFn('CreatePreviewHitOverlay') and PvFn('GetPluginModuleKey') and PvFn('GetActiveModule') and PvFn('GetActivePage')
        and (PvFn('SmoothScrollTo') or PvFn('MakeSettingGlow'))
end
local function HintDismissed() return type(FHKEllesmereDB)=='table' and rawget(FHKEllesmereDB,'previewHintDismissed')==true end
-- Same-page membership at paint: the candidate's section is registered on the owner's page for this class.
local function PvOnPage(o,section)
    local title=ClassTitle(section)
    for _,v in ipairs((pluginSections[o.row] or {})[o.page] or {}) do if v.title==title then return true end end
    return false
end
-- After the rows build: the section was built and offers one of the part's labels (exact match).
local function PvEligible(e,rec)
    local cand=e.owner.map[e.key]
    local title=ClassTitle(cand[1])
    if not rec.sections[title] then return false end
    for i=2,#cand do if rec.offered[title..'\n'..cand[i]] then return true end end
    return false
end
local function PvApply(e)
    local pk=e.owner.pk
    local rec=pvRecords[pk]
    local on=e.btn~=nil and e.used and e.vis and e.member and rec~=nil and not pvBuilding[pk] and PvEligible(e,rec)
    e.live=on and true or false
    if e.live then e.anchor:Show() else e.anchor:Hide() end
end
-- The click target at click time: the first candidate row still shown, else the shown section header.
local function PvTarget(e,rec)
    local cand=e.owner.map[e.key]
    local title=ClassTitle(cand[1])
    local sec=rec.sections[title]
    if not PvShown(sec) then return nil end
    for i=2,#cand do
        local r=rec.rows[title..'\n'..cand[i]]
        if r and PvShown(r.row) then return sec,r.row,r.side end
    end
    return sec
end
local function PvOffsetY(f)
    if type(f)~='table' or type(f.GetPoint)~='function' then return nil end
    local ok,_,_,_,_,y=pcall(f.GetPoint,f,1)
    y=ok and PvNum(y)
    return y and math.abs(y) or nil
end
-- The glow goes on a frame of ours sized to the row half (a DualRow splits its width in two), never on
-- Ellesmere's private half regions.
local function PvGlow(frame,side)
    if not PvFn('MakeSettingGlow') or type(frame)~='table' or type(EUI.ELLESMERE_GREEN)~='table' then return end
    if not pvGlow then
        local ok,play=pcall(EUI.MakeSettingGlow,{color=EUI.ELLESMERE_GREEN,noSnap=true,
            thickness=function() local PP=EUI.PP;return PP and type(PP.Scale)=='function' and PP.Scale(2) or 2 end})
        pvGlow=ok and type(play)=='function' and play or nil
        if not pvGlow then return end
    end
    pvTarget=pvTarget or CreateFrame('Frame')
    local t=pvTarget
    t:SetParent(frame);t:ClearAllPoints()
    local w=(side=='left' or side=='right') and PvMeasure(frame,'GetWidth') or nil
    if w and w>0 then
        local edge=side=='left' and 'LEFT' or 'RIGHT'
        t:SetPoint('TOP'..edge,frame,'TOP'..edge,0,0);t:SetPoint('BOTTOM'..edge,frame,'BOTTOM'..edge,0,0);t:SetWidth(math.floor(w/2))
    else t:SetAllPoints(frame) end
    if type(frame.GetFrameLevel)=='function' then t:SetFrameLevel(frame:GetFrameLevel()+1) end
    t:Show()
    pcall(pvGlow,t)
end
local function PvSilentHeight(h)
    if PvNum(h) and h>0 and PvFn('SetContentHeaderHeightSilent') then pcall(EUI.SetContentHeaderHeightSilent,EUI,h) end
end
-- The hint's end: fade finished or cut short (restore: the header shrinks to its base height). A hint
-- left mid-fade by a page change drops the cached pages instead, so none comes back with a stale gap.
local function PvFinishHint(host,restore)
    if type(NS.Driver)=='function' then NS.Driver('previewHint',nil) end
    pvFade=nil
    if not host then return end
    local fs=host.fhkText
    fs:Hide();fs:SetAlpha(HINT_ALPHA);fs:ClearAllPoints();fs:SetPoint('BOTTOM',host,'BOTTOM',0,HINT_Y)
    host.fhkExtra=0
    if restore then PvSilentHeight(host.fhkBase) else InvalidateCompanionPages() end
end
local function PvVisibleHint()
    for _,host in pairs(pvHints) do if host.fhkText:IsShown() and PvShown(host) then return host end end
end
-- First successful click on this character: our flag, Companion's other cached pages dropped (they come
-- back without the hint), and the line fades out (0.3 s, rising 12 px) while the header shrinks back.
local function PvDismissHint()
    if HintDismissed() or type(FHKEllesmereDB)~='table' then return end
    rawset(FHKEllesmereDB,'previewHintDismissed',true)
    InvalidateCompanionPages()
    local host=PvVisibleHint()
    if not host then return end
    if type(NS.Driver)~='function' then return PvFinishHint(host,true) end
    local t=0
    pvFade=host
    NS.Driver('previewHint',function(elapsed)
        t=t+(PvNum(elapsed) or 0)
        if not PvShown(host) then return PvFinishHint(host,false) end
        local p=math.min(1,t/HINT_FADE)
        if p>=1 then return PvFinishHint(host,true) end
        local fs=host.fhkText
        fs:SetAlpha(HINT_ALPHA*(1-p));fs:ClearAllPoints();fs:SetPoint('BOTTOM',host,'BOTTOM',0,HINT_Y+HINT_RISE*p)
        host.fhkExtra=HINT_H*(1-p)
        PvSilentHeight((host.fhkBase or 0)+host.fhkExtra)
    end)
end
local function PvNavigate(e)
    if type(e)~='table' or not e.live or not PvShown(e.anchor) then return end
    local o=e.owner
    local m,p=Where()
    if type(m)~='string' or p~=o.page then return end
    local ok,key=pcall(EUI.GetPluginModuleKey,PLUGIN_ID,o.row)
    local rec=pvRecords[o.pk]
    if not ok or key~=m or not rec or pvBuilding[o.pk] then return end
    local sec,row=PvTarget(e,rec)
    if not sec then return end
    PvDismissHint()
    if PvFn('SmoothScrollTo') then
        local sy=PvOffsetY(sec)
        if sy then
            local to=sy-SECTION_LEAD
            local ry=row and PvOffsetY(row)
            -- A row far under its section header is scrolled to itself (recorded N6 deviation, 5.4).
            if ry and ry-sy>ROW_REACH then to=ry-ROW_LEAD end
            pcall(EUI.SmoothScrollTo,math.max(0,to))
        end
    end
    pvToken=pvToken+1
    local token,gen=pvToken,rec.gen
    local function Glow()
        if token~=pvToken or pvRecords[o.pk]~=rec or rec.gen~=gen then return end
        local m2,p2=Where()
        if m2~=m or p2~=p then return end
        local s2,r2,side2=PvTarget(e,rec)
        if s2 then PvGlow(r2 or s2,r2 and side2 or 'full') end
    end
    if C_Timer and type(C_Timer.After)=='function' then C_Timer.After(GLOW_DELAY,Glow) else Glow() end
end
function NS.PreviewOwner(builderId,cellId,map)
    if Prebuild() or type(builderId)~='string' or not PvReady() then return nil end
    local bkey=builderId..'|'..(type(cellId)=='string' and cellId or '')
    if not pvCtxRow then return pvLast[bkey] end
    local pk=pvCtxRow..'|'..pvCtxPage
    local id=pk..'|'..bkey
    local o=pvOwners[id]
    if not o then
        o={id=id,row=pvCtxRow,page=pvCtxPage,pk=pk,map=type(map)=='table' and map or {},entries={},list={},stamp=0}
        pvOwners[id]=o
        local list=pvPage[pk] or {};pvPage[pk]=list;list[#list+1]=o
    end
    pvLast[bkey]=o
    return o
end
function NS.PreviewPaintBegin(o,header)
    if type(o)~='table' or type(o.list)~='table' then return end
    o.header=header;o.stamp=pvStamp[o.pk] or 0
    for _,e in ipairs(o.list) do e.used=false end
end
-- part: a frame, texture or font string the builder drew. opts.above: a small part drawn over a larger
-- mapped one takes the click (as a text does). Returns the overlay, or nil.
function NS.PreviewHit(o,part,key,index,opts)
    if type(o)~='table' or type(o.entries)~='table' or type(part)~='table' or type(key)~='string' then return nil end
    local cand=o.map[key]
    if type(cand)~='table' or type(cand[1])~='string' or type(cand[2])~='string' then return nil end
    index=PvNum(index) or 1
    local ekey=key..'#'..index
    local e=o.entries[ekey]
    if not PvOnPage(o,cand[1]) then
        if e then e.used,e.vis,e.member=true,false,false;PvApply(e) end
        return nil
    end
    local text=type(part.GetText)=='function' and type(part.CreateTexture)~='function'
    local host=type(part.CreateTexture)=='function' and part or type(part.GetParent)=='function' and part:GetParent() or nil
    if type(host)~='table' or type(host.GetFrameLevel)~='function' or type(host.CreateTexture)~='function' then return nil end
    if not e then
        e={owner=o,key=key,index=index,anchor=CreateFrame('Frame',nil,host)}
        local ok,btn=pcall(EUI.CreatePreviewHitOverlay,e.anchor,PvNavigate,e,false,host:GetFrameLevel()+20)
        e.btn=ok and type(btn)=='table' and btn or nil
        o.entries[ekey]=e;o.list[#o.list+1]=e
    end
    e.used=true
    if not e.btn then e.anchor:Hide();return nil end
    local a=e.anchor
    if a:GetParent()~=host then a:SetParent(host) end
    local level=host:GetFrameLevel()+((text or type(opts)=='table' and opts.above) and 22 or 20)
    a:SetFrameLevel(level);if type(e.btn.SetFrameLevel)=='function' then e.btn:SetFrameLevel(level) end
    a:ClearAllPoints()
    if text then
        local w=math.max(PvMeasure(part,'GetStringWidth') or PvMeasure(part,'GetWidth') or 0,TEXT_PAD)+TEXT_PAD
        local h=math.max((PvMeasure(part,'GetStringHeight') or PvMeasure(part,'GetHeight') or 0)+TEXT_PAD,MIN_HIT)
        local j=type(part.GetJustifyH)=='function' and part:GetJustifyH() or nil
        if j=='LEFT' then a:SetPoint('LEFT',part,'LEFT',-2,0)
        elseif j=='RIGHT' then a:SetPoint('RIGHT',part,'RIGHT',2,0)
        else a:SetPoint('CENTER',part,'CENTER',0,0) end
        a:SetSize(w,h)
    else
        local w,h=PvMeasure(part,'GetWidth'),PvMeasure(part,'GetHeight')
        -- Thin rules and notches get an 8 px hit around their centre.
        if (w and w<MIN_HIT) or (h and h<MIN_HIT) then
            a:SetPoint('CENTER',part,'CENTER',0,0);a:SetSize(math.max(w or MIN_HIT,MIN_HIT),math.max(h or MIN_HIT,MIN_HIT))
        else a:SetAllPoints(part) end
    end
    local vis=type(part.IsShown)~='function' or part:IsShown()==true
    if vis and text then local t=part:GetText();vis=type(t)=='string' and t~='' end
    e.vis,e.member=vis,true
    PvApply(e)
    return e.btn
end
function NS.PreviewPaintEnd(o)
    if type(o)~='table' or type(o.list)~='table' then return end
    for _,e in ipairs(o.list) do if not e.used then e.vis,e.live=false,false;e.anchor:Hide() end end
end
-- Parts the latest header build drew that can lead somewhere (staged while the rows are still to come).
local function PvActionable(pk)
    local rec,stamp=pvRecords[pk],pvStamp[pk] or 0
    for _,o in ipairs(pvPage[pk] or {}) do
        if o.stamp==stamp then
            for _,e in ipairs(o.list) do
                if e.btn and e.used and e.vis and e.member and (pvBuilding[pk] or not rec or PvEligible(e,rec)) then return true end
            end
        end
    end
    return false
end
-- After the page's rows build: match each staged part to the record; owners the latest header build did
-- not paint are released (hidden).
local function PvResolve(pk)
    local stamp=pvStamp[pk] or 0
    local any=false
    for _,o in ipairs(pvPage[pk] or {}) do
        for _,e in ipairs(o.list) do
            if o.stamp~=stamp then e.used,e.vis=false,false end
            PvApply(e)
            any=any or e.live
        end
    end
    local host=pvHints[pk]
    if not any and host and host.fhkText:IsShown() then host.fhkText:Hide();host.fhkExtra=0;PvSilentHeight(host.fhkBase) end
end
function NS.PreviewResolvePage(rowKey,page)
    if type(rowKey)=='string' then PvResolve(rowKey..'|'..tostring(page)) end
end
-- The hint under a header with parts to click, until the first click on this character. One host per
-- page header: it stays shown (Ellesmere re-shows a cached header's children), its line shows or hides.
local function PvHint(pk,header,base)
    local host=pvHints[pk]
    if HintDismissed() or not PvNum(base) or base<=0 or type(header)~='table' or not PvActionable(pk) then
        -- A header redrawn mid-fade (a refresh) ends the fade at once instead of racing it.
        if host and pvFade==host then PvFinishHint(host,true) end
        if host then host.fhkText:Hide();host.fhkExtra=0 end
        return 0
    end
    if not host then
        host=CreateFrame('Frame',nil,header)
        local ok,fs=false,nil
        if PvFn('MakeFont') then ok,fs=pcall(EUI.MakeFont,host,11,nil,1,1,1) end
        if not ok or type(fs)~='table' then fs=host:CreateFontString(nil,'OVERLAY');fs:SetFont(EUI.EXPRESSWAY or 'Fonts\\FRIZQT__.TTF',11,'');fs:SetTextColor(1,1,1,1) end
        local text=PvFn('L') and EUI.L(HINT_TEXT) or HINT_TEXT
        fs:SetText(type(text)=='string' and text or HINT_TEXT)
        host.fhkText=fs;pvHints[pk]=host
    end
    if host:GetParent()~=header then host:SetParent(header) end
    host:ClearAllPoints();host:SetAllPoints(header);host:Show()
    local fs=host.fhkText
    fs:ClearAllPoints();fs:SetPoint('BOTTOM',host,'BOTTOM',0,HINT_Y);fs:SetAlpha(HINT_ALPHA);fs:Show()
    host.fhkBase,host.fhkExtra=base,HINT_H
    return HINT_H
end
-- One height helper for every header that changes its own height on a repaint: the hint's room is
-- added once, never on top of an earlier addition.
function NS.SetEllesmereHeaderHeight(h)
    if not PvNum(h) or not PvFn('UpdateContentHeaderHeight') then return end
    local host=PvVisibleHint()
    local extra=0
    if host then host.fhkBase=h;extra=PvNum(host.fhkExtra) or 0 end
    pcall(EUI.UpdateContentHeaderHeight,EUI,h+extra)
end
-- Options closed or module left: the fade completes (base height back), the glow anchor hides and any
-- click still waiting for its glow does nothing.
PreviewStop=function()
    pvToken=pvToken+1
    if pvFade then PvFinishHint(pvFade,true) end
    if pvTarget then pvTarget:Hide() end
end
NS.EllesmerePreviewState=function() return {owners=pvOwners,records=pvRecords,hints=pvHints,target=pvTarget,token=pvToken} end -- read by the mocked tests
-- Live page previews (full control standard, round 2): Ellesmere's own pages show the element
-- as configured above the scroll area. An owner registers a builder per row and tab:
--   NS.RegisterEllesmerePagePreview(rowKey, page, function(headerFrame, width) ... return height end)
-- getHeaderBuilder alone draws nothing (ELLESMERE_UI_SYSTEMS D1): the page build calls
-- EllesmereUI:SetContentHeader with the SAME function getHeaderBuilder returns, once per page, so
-- Ellesmere caches the header with the page instead of throwing the page away on each visit.
local pagePreviews,headerFns,headerBuilt,headerRebuild={},{},{},{}
-- rebuild: true for a builder that has no repaint of its own; the header then draws it afresh on
-- every page refresh, so a setting change shows at once (player, 2026-10-07: "the preview should
-- update when settings change").
function NS.RegisterEllesmerePagePreview(rowKey,page,builder,rebuild)
    if type(rowKey)~='string' or type(page)~='string' then return false end
    local key=rowKey..'|'..page
    pagePreviews[key]=type(builder)=='function' and builder or nil
    headerRebuild[key]=rebuild==true or nil
    return true
end
-- A tab header of element previews side by side (G15, agent T, 2026-10-07: each Hunter tab gets its
-- own header). parts = {{name, builderName, kind}, ...}; the name is the part's identity, never drawn
-- (G-NEW-32A, N2: no captions; each part reads by itself). A builder is
-- NS[builderName](frame, width, embedded) -> height [, width [, repaint]], where repaint is a
-- function, or a table with .Repaint, returning the new height. kind 'self': the builder repaints
-- itself (it gets no embedded flag). The header repaints every part on each page refresh and follows
-- their height. Equal slots, each part centred in its own; a part at height 0 hides and the shown
-- slots sit centred (G32AR-4, G32AR-6). FDK-7 part 2 (batch-2 /fdk all B2-5): each part's slot and host
-- frame are made once per header and reattached when Ellesmere detached them before rebuilding the header
-- (cf. RU-01); a page rebuild hands each builder the same host again, so a builder that reuses its box makes nothing.
function NS.EllesmereSideBySidePreview(parts)
    local made=setmetatable({},{__mode='k'}) -- header -> {part -> cell}
    local lastHeader
    return function(header,width)
        if Prebuild() or type(header)~='table' or not header.CreateFontString then return 0 end
        -- One sample at a time (player screenshot 2026-10-07, stacked preview text): a build on another
        -- header hides the last header's cells.
        if lastHeader and lastHeader~=header then for _,c in pairs(made[lastHeader] or {}) do c.slot:Hide() end end
        lastHeader=header
        local mine=made[header] or {};made[header]=mine
        width=type(width)=='number' and width>0 and width or 600
        local live={}
        for _,p in ipairs(parts or {}) do if type(NS[p[2]])=='function' then live[#live+1]=p end end
        if #live==0 then return 0 end
        local slotW=math.floor(width/#live)
        local cells={}
        for _,p in ipairs(live) do
            local c=mine[p]
            if not c then
                local slot=CreateFrame('Frame',nil,header)
                local inner=CreateFrame('Frame',nil,slot)
                inner:SetPoint('TOPLEFT',slot,'TOPLEFT',0,0)
                c={p=p,slot=slot,inner=inner};mine[p]=c
            elseif c.slot:GetParent()~=header then c.slot:SetParent(header) end
            local slot,inner=c.slot,c.inner
            slot:SetSize(slotW,1)
            inner:SetSize(slotW,1)
            local ok,h,_,r=pcall(NS[p[2]],inner,slotW,p[3]~='self' or nil)
            c.h=ok and type(h)=='number' and h>0 and h or 0
            c.repaint=type(r)=='function' and r or type(r)=='table' and type(r.Repaint)=='function' and r.Repaint or nil
            inner:SetSize(slotW,math.max(1,c.h))
            cells[#cells+1]=c
        end
        local height=0
        local function Layout()
            local tallest,shown=0,0
            for _,c in ipairs(cells) do if c.h>0 then shown=shown+1;tallest=math.max(tallest,c.h) end end
            local want=math.floor(tallest+8+.5)
            local x=math.floor((width-shown*slotW)/2+.5)
            for _,c in ipairs(cells) do
                local slot=c.slot
                if c.h>0 then
                    slot:ClearAllPoints();slot:SetPoint('TOPLEFT',header,'TOPLEFT',x,0);slot:SetSize(slotW,want);slot:Show()
                    x=x+slotW
                else slot:Hide() end
            end
            local changed=height~=0 and want~=height
            height=want
            if changed then NS.SetEllesmereHeaderHeight(want) end
            return want
        end
        local function Refresh()
            for _,c in ipairs(cells) do
                if c.repaint then
                    local ok,h=pcall(c.repaint)
                    if ok and type(h)=='number' then c.h=h;c.inner:SetSize(slotW,math.max(1,h)) end
                end
            end
            return Layout()
        end
        Layout()
        if type(EUI.RegisterWidgetRefresh)=='function' then pcall(EUI.RegisterWidgetRefresh,function() pcall(Refresh) end) end
        NS.EllesmereLastSideBySide={cells=cells,refresh=Refresh} -- read by the mocked tests
        return height
    end
end
local function HeaderFn(rowKey,page)
    local key=rowKey..'|'..tostring(page)
    if not pagePreviews[key] then return nil end
    local fn=headerFns[key]
    if not fn then
        local function Build(header,width)
            local builder=pagePreviews[key]
            if not builder then return 0 end
            -- One sample at a time, for every page header (player screenshot 2026-10-07: the Pet tab's
            -- sample text stacked as "1200 // 2000"): Ellesmere can hand the same header to a builder
            -- again, so the frames our last build added to it are hidden first.
            local canList=type(header)=='table' and type(header.GetChildren)=='function'
            local before={}
            if canList then
                for _,old in ipairs(headerBuilt[key] or {}) do if old.Hide then old:Hide() end end
                for _,c in ipairs({header:GetChildren()}) do before[c]=true end
            end
            -- G-NEW-7: the parts this build names belong to this page (a new paint stamp releases the rest).
            pvStamp[key]=(pvStamp[key] or 0)+1
            local ctxRow,ctxPage=pvCtxRow,pvCtxPage
            pvCtxRow,pvCtxPage=rowKey,tostring(page)
            local ok,height=pcall(builder,header,width)
            pvCtxRow,pvCtxPage=ctxRow,ctxPage
            if canList then
                local mine={}
                for _,c in ipairs({header:GetChildren()}) do if not before[c] and c~=pvHints[key] then mine[#mine+1]=c end end
                headerBuilt[key]=mine
            end
            height=ok and type(height)=='number' and height or 0
            -- The hint line under a preview whose parts click through to their rows.
            return height+PvHint(key,header,height)
        end
        fn=function(header,width)
            if Prebuild() then return 0 end
            local height=Build(header,width)
            -- A builder without its own repaint is drawn again on each page refresh (one registration
            -- per page build; the refresh draws without registering again).
            if headerRebuild[key] and type(EUI.RegisterWidgetRefresh)=='function' then
                local last=height
                pcall(EUI.RegisterWidgetRefresh,function()
                    if type(header)~='table' or (header.IsVisible and not header:IsVisible()) then return end
                    local h=Build(header,width)
                    if h~=last and h>0 and type(EUI.UpdateContentHeaderHeight)=='function' then pcall(EUI.UpdateContentHeaderHeight,EUI,h) end
                    last=h
                end)
            end
            return height
        end
        headerFns[key]=fn
    end
    return fn
end
local function HeaderFor(rowKey) return function(page) return HeaderFn(rowKey,page) end end
NS.EllesmerePageHeaderFor=HeaderFor
local function RenderAll(W,parent,list,y)
    for _,v in ipairs(list) do y=RenderSection(W,W.SectionHeader,parent,v,y) end
    return y
end
local function PageBuilder(rowKey)
    return function(page,parent,offset)
        local W=EUI.Widgets
        local y=offset or 0
        if not W then return math.abs(y) end
        -- G-NEW-7: the header paints before the rows, so its parts wait (staged) until this build's
        -- record of sections and rows replaces the last one; the search pre-build records nothing.
        local pk=rowKey..'|'..tostring(page)
        local hb=HeaderFn(rowKey,page)
        local rec=hb and not Prebuild() and {sections={},rows={},offered={}} or nil -- only pages with a header preview
        if rec then pvBuilding[pk]=true end
        if hb and not Prebuild() and type(EUI.SetContentHeader)=='function' then pcall(EUI.SetContentHeader,EUI,hb) end
        local list=(pluginSections[rowKey] or {})[page] or {}
        navRec=rec
        -- LT-015 (F4.RR-08, RS-07): a section that raises still ends the build, so click-to-scroll stays on
        -- for the sections that built; the error then goes on to Ellesmere's page builder as before.
        local ok,res=pcall(RenderAll,W,parent,list,y)
        navRec=nil
        if rec then
            pvGen=pvGen+1;rec.gen=pvGen
            pvRecords[pk]=rec;pvBuilding[pk]=nil
            PvResolve(pk)
        end
        if not ok then error(res,0) end
        y=res
        return math.abs(y)
    end
end
-- One builder for any companion page: BuildEllesmerePluginPage(rowKey, page, parent, offset).
NS.BuildEllesmerePluginPage=function(rowKey,page,parent,offset) return PageBuilder(rowKey)(page,parent,offset) end
-- The set "Turn On Recommended" switches on: companion toggles, found by label in their sections (true), and
-- dropdown rows set by value ({on=, off=}: Turn On sets on only while the row reads off; H-57 A, H57AR-4).
local RECOMMENDED={['Missing / Dead Pet Warning']=true,['Feed Pet Warning']=true,
    ['Pet Food Warning']=true,['Cheetah / Pack Combat Warning']=true,
    -- H-RET-1 (F4.H3r): Stop Attack Cue and Trap Broken Cue are retired.
    ['Feign Death Cue']=true,['Pet Idle Cue']=true,['Growl Cue']=true,['Aspect Element']=true,
    -- DD:96 (player 2026-10-15, G-NEW-33): pet happiness is the pet bar colour, so the set turns on Pet Happiness
    -- Bar Color and leaves Pet Happiness Icon as the player set it (F5.G33).
    ['Pet Auras']=true,['Pet Target']=true,['Pet XP Bar']=true,['Pet Happiness Bar Color']=true,['Top Alert Lane']=true,
    ['Combat Warnings Above Character']=true,['Low Ammo Warning']=true,['Unspent Talent Warning']=true,
    ['Range Indicator']=true,['Auto Attack Indicators']=true,['Facing Failure Cue']=true,
    -- Off by default now (audit D9, 2026-10-07): the set turns it on.
    ['Mongoose Bite / Counterattack Glow']=true,
    -- D13 (F1.11): pet and Auto Shot checks every hunter wants; their defaults stay off.
    ['Pet On Passive Warning']=true,['Not Shooting Cue']=true,['Pet Level Warning']=true,
    -- H-42 (F4.H8): the levelling basics; only transient elements (no always-visible new frame).
    ["Hunter's Mark Cue"]=true,['Beast Tooltip']=true,['Pet Food Bar']=true,['New Spell Alerts']=true,
    -- H-57 Amendment A (F4.H6a): the Mend Pet and Mend Range warnings are retired (pet health is secret on
    -- Forever 70338); the Pet Health Cue on the pet frame shows both states. Pet Frame, not Both: it draws on
    -- the existing pet frame and only while low or far (the H-42 rule above).
    ['Pet Health Cue']={on='frame',off='none'},
    -- G-NEW-20 Amendment A (F8.G20a): every list turns on the class's own home element for a state, and only
    -- transient ones (G20AR-3; one home per state, G-NEW-33). Hunter Swing States writes on Ellesmere's swing
    -- rows, so Turn On sets it only while that timer is on (SET_WHEN; G20AR-4, G33R-1). The clip marker ticks the
    -- cast bar only while a shot casts. Pet Missing Glow is a glow dropdown: Match Action Bars (-1) from None (0),
    -- only with Ellesmere's action bars loaded (needs; G20AR-8). Hostile Player Alert is in every list (SET_BASICS).
    ['Hunter Swing States']=true,['Auto Shot Clip Marker']=true,['Hostile Player Alert']=true}
-- Pet Missing Glow (PetSummonGlow.lua): its row exists only while Ellesmere's action bars are loaded.
local PET_MISSING_GLOW={on=-1,off=0,needs='EllesmereUIActionBars'}
RECOMMENDED['Pet Missing Glow']=PET_MISSING_GLOW
-- A row Turn On sets only while its condition holds (else it is left alone and not recorded).
local SET_WHEN={['Hunter Swing States']=function() return NS.EllesmereNativeSwingOn~=nil and NS.EllesmereNativeSwingOn()==true end}
NS.EllesmereRecommendedHunterSet=RECOMMENDED
-- G-NEW-20 (F8.G20): one list per other class, the leveling basics plus the class kit rows valid on Forever
-- today. Left out (scope s4, G20R-1) until an amendment re-admits each one after its fix and probe: Forever
-- Proc Glow, Slice And Dice / Venom / Judgement / Battle Shout Cues, Energy Tick Spark; Shaman and Priest
-- Class Buff Bar and Missing / Expiring Cues (SD-02 charges); Druid Class Supplies (SD-05 travel forms). Weapon
-- Enchants left every list with its retirement (F4.CUT-1, cut list K1 and K12), and the mage and druid lists lost Class Buff Bar and Missing / Expiring Cues with those bars (cut list K5). Health Funnel Warning is retired (H-57 A, H57AR-2) and never listed while pet health is
-- secret. Every row keeps its OFF default (P4); the lists are the same for every player (P1). Amendment A (F8.G20a):
-- Hostile Player Alert joins the basics; the casters keep the Range Indicator, Facing Failure Cue and Auto Attack
-- Indicators (G20AR-1: Ellesmere's out-of-range button coloring is off by default; the squares light for Shoot).
local SET_BASICS={'Unspent Talent Warning','New Spell Alerts','Top Alert Lane','Combat Warnings Above Character',
    'Range Indicator','Facing Failure Cue','Auto Attack Indicators','Hostile Player Alert'}
local CLASS_SET_ROWS={
    WARRIOR={'Wrong Stance Cue','Reactive Ability Glow','Stance Mismatch Hint','Execute Mark','Swing States','Low Ammo Warning'},
    PALADIN={'Class Buff Bar','Missing / Expiring Cues','Class Supplies','Swing States'},
    ROGUE={'Stealth First Cue','Must Be Behind Cue','Stealth Opener Cue','Riposte Glow','Behind Indicator',
        'Class Supplies','Swing States','Low Ammo Warning'},
    PRIEST={},
    SHAMAN={'Class Supplies','Totems Left Behind'},
    MAGE={'Class Supplies'},
    WARLOCK={'Class Buff Bar','Missing / Expiring Cues','Class Supplies','Soul Bag Full Warning','Missing / Dead Pet Warning',
        'Pet On Passive Warning','Pet Idle Cue','Execute Mark','Pet Missing Glow'},
    DRUID={'Prowl First Cue','Leave Form Cue','Must Be Behind Cue','Prowl Opener Cue','Behind Indicator'},
}
local RECOMMENDED_SETS={HUNTER=RECOMMENDED}
for class,rows in pairs(CLASS_SET_ROWS) do
    local set={}
    for _,label in ipairs(SET_BASICS) do set[label]=true end
    for _,label in ipairs(rows) do set[label]=label=='Pet Missing Glow' and PET_MISSING_GLOW or true end
    RECOMMENDED_SETS[class]=set
end
NS.EllesmereRecommendedClassSets=RECOMMENDED_SETS
-- One section's rows, by label, from its own builder. Builders only describe rows here. harvesting (RT-B12-02): the
-- set card reads the set rows while it builds, so a builder called from here must not harvest again.
local harvesting=false
local function Harvest(section,out)
    out=out or {}
    local at=sectionAt[section]
    if at then
        local was=harvesting
        harvesting=true
        pcall(at.v.builder,function(left,right)
            if type(left)=='table' and left.text and out[left.text]==nil then out[left.text]=left end
            if type(right)=='table' and right.text and out[right.text]==nil then out[right.text]=right end
        end)
        harvesting=was
    end
    return out
end
-- Recommended-set labels no section offers (a renamed row): read by the standalone test.
local hubMissing={}
function NS.EllesmereHubMissing() return hubMissing end
local function RecommendedRows(class)
    local set=RECOMMENDED_SETS[class]
    if not set then return {} end
    local all={}
    for title in pairs(sectionAt) do Harvest(title,all) end
    local rows={}
    local tag=class=='HUNTER' and 'Recommended Hunter Set > ' or 'Recommended Set > '
    -- A toggle row (true), or a dropdown row by value ({on=, off=}) that still offers its on value (H-57 A).
    -- A row whose addon is not loaded (want.needs) is absent by design: skipped, not reported (G20AR-8).
    for label,want in pairs(set) do
        local cfg=all[label]
        local absent=false
        if type(want)=='table' and want.needs and C_AddOns and type(C_AddOns.IsAddOnLoaded)=='function' then
            local ok,v=pcall(C_AddOns.IsAddOnLoaded,want.needs)
            absent=ok and v==false
        end
        if absent then -- nothing to turn on
        elseif cfg and (want==true and cfg.type=='toggle' or type(want)=='table' and cfg.type=='dropdown' and type(cfg.values)=='table' and cfg.values[want.on]~=nil) then
            rows[#rows+1]=cfg
        else hubMissing[tag..label]=true end
    end
    return rows
end
-- Turn On remembers each row's previous value; Undo puts exactly those back, so a shared feature that
-- was already on (Low Ammo, the alert lane) is never forced off (review R3-1). The undo point is per
-- character and keyed by Ellesmere profile (H-42, H42R-1). Each point stamps the Companion store id,
-- so rename follows that store and deletion/copy/import cannot aim an old point at a replacement (RT-01).
local function ProfileName()
    local name=NS.EllesmereActiveProfileName and NS.EllesmereActiveProfileName()
    return type(name)=='string' and name or 'Default'
end
-- Reconcile also migrates the old flat point once, before a profile switch can bind it again.
local function UndoPoints()
    local db=FHKEllesmereDB
    if type(db)~='table' then return nil end
    if NS.ReconcileEllesmereProfiles then NS.ReconcileEllesmereProfiles() end
    local all=rawget(db,'hunterSetBefore')
    return type(all)=='table' and all or nil
end
local function UndoPoint()
    local all=UndoPoints();local p=all and all[ProfileName()]
    local id=NS.EllesmereProfileStoreId and NS.EllesmereProfileStoreId()
    return type(p)=='table' and type(id)=='string' and p.storeId==id and type(p.values)=='table' and p.values or nil
end
NS.EllesmereRecommendedUndoPoint=UndoPoint
-- One set row as Turn On sees it: ok (readable, not secret, its SET_WHEN holds), its value (a toggle as a boolean;
-- a dropdown row by value, never coerced; H-57 A, H57AR-4), its on and off values.
local function SetRow(cfg,set,on)
    if type(cfg.getValue)~='function' or type(cfg.setValue)~='function' then return false end
    local ok,current=pcall(cfg.getValue)
    local want=set[cfg.text]
    local onV,offV=true,false
    if type(want)=='table' then onV,offV=want.on,want.off elseif ok then current=current and true or false end
    local when=on and SET_WHEN[cfg.text]
    if when then local okW,v=pcall(when);if not okW or v~=true then ok=false end end
    if ok and NS.IsSecret and NS.IsSecret(current) then ok=false end
    return ok,current,onV,offV
end
-- RT-B12-02: rows Turn On would still turn on (off now and not in this profile's undo point: rows added to the set
-- after the last Turn On, or skipped then). While one exists the card offers Turn On beside Undo.
local function Pending(class)
    local set=RECOMMENDED_SETS[class]
    if not set then return false end
    local before=UndoPoint() or {}
    for _,cfg in ipairs(RecommendedRows(class)) do
        local ok,current,_,offV=SetRow(cfg,set,true)
        if ok and before[cfg.text]==nil and current==offV then return true end
    end
    return false
end
-- class: whose list (the Hunter keeps its own set and messages; G-NEW-20 5.3). One character is one class,
-- so the per-character, per-profile undo point needs no class key.
local function SetRecommended(on,class)
    if type(FHKEllesmereDB)~='table' or not RECOMMENDED_SETS[class] then return end
    local hunter=class=='HUNTER'
    if NS.EllesmereProfileStore then NS.EllesmereProfileStore() end
    UndoPoints()
    local id=NS.EllesmereProfileStoreId and NS.EllesmereProfileStoreId()
    if type(id)~='string' then
        print('FHK: the Ellesmere profile is not ready; try again when it has loaded.')
        return
    end
    local before=UndoPoint()
    if not on and not before then
        print(hunter and 'FHK: nothing to undo: Turn On Recommended Hunter Set has not been used on this profile.'
            or 'FHK: nothing to undo: Turn On Recommended Set has not been used on this profile.')
        return
    end
    local saved=on and (before or {}) or nil
    local set=RECOMMENDED_SETS[class]
    for _,cfg in ipairs(RecommendedRows(class)) do
        -- Only a saved value of the row's on value's type is kept and restored (H-57 A, H57AR-4). A secret answer
        -- is left alone.
        local ok,current,onV,offV=SetRow(cfg,set,on)
        if ok then
            if on then
                -- RT-B12-02: a row already in the undo point is left as it is now (the player may have turned it off
                -- since); a row new to the point is recorded, and turned on while it reads off.
                if saved[cfg.text]==nil and type(current)==type(onV) then
                    saved[cfg.text]=current
                    if current==offV then pcall(cfg.setValue,onV) end
                end
            elseif type(before[cfg.text])==type(onV) and before[cfg.text]~=current then pcall(cfg.setValue,before[cfg.text]) end
        end
    end
    local all=UndoPoints() or {}
    all[ProfileName()]=saved and next(saved)~=nil and {storeId=id,values=saved} or nil
    rawset(FHKEllesmereDB,'hunterSetBefore',next(all)~=nil and all or nil)
    -- B6 / RC8: the set writes rows on other pages; each companion page rebuilds on its next visit, this one now.
    InvalidateCompanionPages()
    if EUI.RefreshPage then pcall(EUI.RefreshPage,EUI,true) end
    if hunter then
        print(on and 'FHK: Recommended Hunter set turned on. Undo puts each setting back as it was.' or 'FHK: Recommended Hunter set undone: each setting is back as it was.')
    else
        print(on and 'FHK: Recommended set turned on. Undo puts each setting back as it was.' or 'FHK: Recommended set undone: each setting is back as it was.')
    end
end
NS.SetEllesmereRecommendedHunterSet=function(on) return SetRecommended(on,'HUNTER') end
NS.CheckEllesmereRecommendedHunterSet=function() if PlayerClass()==nil or PlayerClass()=='HUNTER' then RecommendedRows('HUNTER') end return hubMissing end
-- G-NEW-20: the logged-in class's set (nil for the Hunter, whose set is above, or an unreadable class).
NS.SetEllesmereRecommendedClassSet=function(on) local c=PlayerClass();if c~='HUNTER' then return SetRecommended(on,c) end end
NS.CheckEllesmereRecommendedClassSet=function() local c=PlayerClass();if c~='HUNTER' and RECOMMENDED_SETS[c] then RecommendedRows(c) end return hubMissing end
-- Links: {module=row key, page=, section=, row=}. An older link ({page=, section=}) still
-- works: the section's own title says where it lives now.
local function ResolveLink(link)
    local at=type(link.section)=='string' and sectionAt[link.section]
    if at then return at.row,at.page end
    if link.module and ROW_BY_KEY[link.module] or link.module=='class' then return link.module,link.page end
    for _,row in ipairs(PLUGIN_ROWS) do
        if row.title==link.page then return row.key,nil end
    end
    return nil
end
NS.ResolveEllesmereCompanionLink=ResolveLink
function NS.OpenEllesmereCompanionSection(link)
    if type(link)~='table' then return end
    local module,page=ResolveLink(link)
    if not module then return end
    local key=EUI.GetPluginModuleKey and EUI.GetPluginModuleKey(PLUGIN_ID,module)
    if key and page and link.section and EUI.NavigateToElementSettings then
        EUI:NavigateToElementSettings(key,page,link.section,nil,link.row)
    elseif EUI.OpenPlugin then EUI.OpenPlugin(PLUGIN_ID,module,page) end
end
local CLASS_PAGE_NAMES={WARRIOR='Warrior',PALADIN='Paladin',HUNTER='Hunter',ROGUE='Rogue',PRIEST='Priest',
    SHAMAN='Shaman',MAGE='Mage',WARLOCK='Warlock',DRUID='Druid'}
-- The Turn On / Undo card (G-NEW-20 Amendment A, F8.G20a; closes F5.N27-SET, G20R-3, H42R-5): Ellesmere action
-- cards, as Ellesmere's own Optimize / Restore card: Turn On while this profile has no undo point, Undo while it has
-- one, and (RT-B12-02) both side by side while the set has rows Turn On would still turn on (rows added after the last
-- Turn On). The cards have no tooltip or greyed state, so they carry their own words (G20AR-2); no accent state.
-- RenderSection draws them through the public EllesmereUI.BuildActionCardRow (Tier A); the search pre-build gets the
-- two labels only.
local CARD_ICONS='Interface\\AddOns\\EllesmereUI\\media\\icons\\'
local UNDO_DESC='Puts the set\'s settings back as they were before Turn On. Nothing else changes.'
local MORE_DESC='Turns on the set\'s settings that are off and not yet in Undo. Undo puts them back too.'
local function RecommendedCard(class,turnOn,undo,desc)
    return function(Row)
        local blank=EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}
        if Prebuild() or harvesting then Row({type='label',text=turnOn,keep=true},{type='label',text=undo,keep=true});return end
        local has=UndoPoint()~=nil
        local undoCard={title=undo,desc=UNDO_DESC,icon=CARD_ICONS..'undo.png',onClick=function() SetRecommended(false,class) end}
        local function TurnOn(words) return {title=turnOn,desc=words,icon=CARD_ICONS..'optimize.png',onClick=function() SetRecommended(true,class) end} end
        local cards=not has and {TurnOn(desc)} or Pending(class) and {TurnOn(MORE_DESC),undoCard} or {undoCard}
        Row({type='actionCard',solo=true,cards=cards},blank)
    end
end
-- The class row: named after the class, with the tabs its sections landed on. Its first tab opens with
-- the recommended-set buttons: HUNTER on Aspects & Range, RECOMMENDED on every other class's Class Kit
-- (G-NEW-20). Nil for an unreadable class.
local function ClassRow()
    local class=PlayerClass()
    local name=class and CLASS_PAGE_NAMES[class]
    if not name then return nil end
    if class=='HUNTER' and not sectionAt.HUNTER then
        AddSection('class',CLASS_ROWS.HUNTER[1][1],'HUNTER',RecommendedCard('HUNTER','Turn On Recommended Hunter Set','Undo Recommended Hunter Set',
            'The pet, aspect, range, combat and leveling helpers most hunters want, with an alarm when a hostile player comes near. Swing states need Ellesmere\'s swing timer on.'),0)
    elseif class~='HUNTER' and RECOMMENDED_SETS[class] and CLASS_ROWS[class] and not sectionAt.RECOMMENDED then
        AddSection('class',CLASS_ROWS[class][1][1],'RECOMMENDED',RecommendedCard(class,'Turn On Recommended Set','Undo Recommended Set',
            'The class helpers and leveling basics most players of your class want, with an alarm when a hostile player comes near.'),0)
    end
    local pages={}
    for _,page in ipairs(CLASS_ROWS[class] or {}) do pages[#pages+1]=page[1] end
    return name,pages
end
NS.EllesmereClassHubPage=function() return PlayerClass() and CLASS_PAGE_NAMES[PlayerClass()] end
-- A row's Reset (footer button "Reset <row>") resets the companion settings shown on that row.
local function RowReset(row)
    return function()
        for _,folder in ipairs(row.folders) do
            if NS.ResetEllesmereCompanionFor then NS.ResetEllesmereCompanionFor(folder) end
        end
        if NS.SyncEllesmereProfileFeatures then NS.SyncEllesmereProfileFeatures() end
    end
end
local function HasSections(rowKey,page)
    local list=(pluginSections[rowKey] or {})[page]
    return type(list)=='table' and #list>0
end
-- The modules the plugin registers: read by RegisterPluginPages and by the layout tests.
local function PluginModules()
    local modules={}
    local title,pages=ClassRow()
    if title then
        local list={}
        for _,page in ipairs(pages) do if HasSections('class',page) then list[#list+1]=page end end
        if #list>0 then
            modules[#modules+1]={key='class',title=title,
                description='Your class features in one place: the sections only your class uses.',
                pages=list,buildPage=PageBuilder('class'),getHeaderBuilder=HeaderFor('class'),onModuleLeave=HidePreviews,
                -- The class row's Reset (patch 2, agent J): the settings only this class's sections use (Profiles.lua).
                onReset=NS.ResetEllesmereClassRow}
        end
    end
    for _,row in ipairs(PLUGIN_ROWS) do
        local list={}
        for _,page in ipairs(row.pages) do
            if HasSections(row.key,page[1]) then list[#list+1]=page[1] end
        end
        -- Sections queued without a listed page (another module's folder) land on page 1.
        for page in pairs(pluginSections[row.key] or {}) do
            local listed=false
            for _,p in ipairs(list) do if p==page then listed=true end end
            if not listed and HasSections(row.key,page) then list[#list+1]=page end
        end
        if #list>0 then
            modules[#modules+1]={key=row.key,title=row.title,description=row.description,pages=list,
                buildPage=PageBuilder(row.key),getHeaderBuilder=HeaderFor(row.key),onModuleLeave=HidePreviews,onReset=RowReset(row)}
        end
    end
    return modules
end
NS.EllesmerePluginModules=PluginModules
local function RegisterPluginPages()
    if pluginRegistered or not PluginMode() or not next(pluginSections) then return end
    local ok,registered=pcall(EUI.RegisterPlugin,PLUGIN_ID,{label='Forever Refinements',position='bottom',modules=PluginModules()})
    pluginRegistered=ok and registered==true
end

-- Plugin rules (compliance review 3 S4): the companion never adds rows to Ellesmere's own
-- pages on 9.3.5+. The earlier native placements (the local core patch's options-extension API)
-- are gone; everything lives in the companion's own sidebar section.

-- The page and section arguments name where a section sat on the 9.3.4 suite pages; the plugin
-- places sections by SECTION_HOME and CLASS_ROWS instead. The 9.3.4 path that wrapped Ellesmere's
-- own page builders, widgets and Resets is gone (audit C2, 2026-10-07): without RegisterPlugin the
-- companion registers no options at all and says so once (Install below).
local function Append(module, title, builder)
    if not SectionAllowed(title) or not PluginMode() then return end
    QueuePluginSection(module,title,builder)
end
local installed
local function Install()
    -- The sections are queued once, at load (every builder file loads before this one) (D10).
    if installed then return end
    installed=true
    if not PluginMode() then
        print('Forever Refinements: options need EllesmereUI 9.3.5 or later; no options were added.')
        return
    end
    Append(EUI.GLOBAL_KEY or '_EUIGlobal','FOREVER THEME PRESETS',function(Row)
        if NS.AddEllesmereThemeOptions then NS.AddEllesmereThemeOptions(Row) end
    end,'Style') -- with Ellesmere's own look choices (player request)
    -- Element Opacity (G-NEW-5, F4.G5): one opacity over Ellesmere's elements. Builder: CoreElementOpacity.lua.
    if NS.AddEllesmereElementOpacityOptions then
        Append(EUI.GLOBAL_KEY or '_EUIGlobal','ELEMENT OPACITY',function(Row) NS.AddEllesmereElementOpacityOptions(Row) end,'Style')
    end
    -- Dim in Combat (G-NEW-23, F4.G23): combat opacity for chosen elements. Builder: CoreElementOpacity.lua.
    if NS.AddEllesmereCombatDimOptions then
        Append(EUI.GLOBAL_KEY or '_EUIGlobal','DIM IN COMBAT',function(Row) NS.AddEllesmereCombatDimOptions(Row) end,'Style')
    end
    -- Quest Tracker Objective Colors (G-NEW-28, F4.G28). Builder: CoreQuestTracker.lua.
    if NS.AddEllesmereQuestObjectiveColorsOptions then
        Append('EllesmereUIQuestTracker','OBJECTIVE COLORS',function(Row) NS.AddEllesmereQuestObjectiveColorsOptions(Row) end)
    end
    -- Quest Log Text Polish (G-NEW-29, F4.G29): refines the Blizzard Skins Map & Quest Log card. Builder: CoreQuestTracker.lua.
    if NS.AddEllesmereQuestLogColorsOptions then
        Append('EllesmereUIBlizzardSkin','QUEST LOG COLORS',function(Row) NS.AddEllesmereQuestLogColorsOptions(Row) end)
    end
    -- G-NEW-20 Amendment A (F8.G20a, P-C; G20AR-6): General > General opens with QUICK SETUP, one link row to the
    -- class page's recommended set card. Built only while ClassRow() gives the page that holds the card.
    Append(EUI.GLOBAL_KEY or '_EUIGlobal','QUICK SETUP',function(Row)
        local title=PlayerClass()=='HUNTER' and 'HUNTER' or 'RECOMMENDED'
        local _,pages=ClassRow()
        local at=sectionAt[title]
        if not (pages and at and at.row=='class') then return end
        local key=type(EUI.GetPluginModuleKey)=='function' and EUI.GetPluginModuleKey(PLUGIN_ID,'class') or nil
        local tip='Opens your class page, where one card turns on the helpers most players of your class want.'
        for _,page in ipairs(pages) do if page==at.page and HasSections('class',page) then
            -- Ellesmere's link row; before the panel knows the module key, a full-width button that resolves it on click.
            Row(type(key)=='string' and {type='link',text='Recommended Set',module=key,page=page,section=title,solo=true,tooltip=tip}
                or {type='button',text='Recommended Set',tooltip=tip,solo=true,
                    onClick=function() NS.OpenEllesmereCompanionSection({module='class',page=page,section=title}) end},
                EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
            return
        end end
    end,'General')
    -- One shared motion preference for every companion animation (audit F46).
    Append(EUI.GLOBAL_KEY or '_EUIGlobal','FOREVER MOTION',function(Row)
        Row({type='toggle',text='Reduce Motion',
            tooltip='Warnings stay steady instead of pulsing, history icons fade without sliding, cue fades are instant and the damage flash is off. Feature settings are kept; switching off restores motion.',
            getValue=function() return DB().reduceMotion==true end,
            setValue=function(v) DB().reduceMotion=v
                for _,name in ipairs({'SyncEllesmereWarnings','SyncEllesmerePressFeedback','SyncEllesmereCueFades'}) do
                    if NS[name] then pcall(NS[name]) end
                end
                if NS.ClearEllesmereDamageTrails then NS.ClearEllesmereDamageTrails() end
            end},
            -- Fine-tuning rows sit behind each section's "Show Less Common" link (Ellesmere's own
            -- expander), so there is no global switch here any more (ELLESMERE_UI_SYSTEMS D5).
            EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
        -- V360-09 (360 review, 2026-10-14): Preview Scenario, a developer tool for comparing styles, left the player's
        -- menu; /fhkpreview <name> (Companion.lua) still shows the same fixed states.
    end,'General')
    -- Settings live where the task is (audit F08): class resources with Resource Bars,
    -- XP with the native XP page, press feedback with bar animations.
    -- Colour swatches (player: every colour customisable, in its own section). Native picker
    -- with hex input; the shared token changes in place and the companion repaints.
    local function ColorRow(key,text,tip)
        return {type='colorpicker',text=text,hasAlpha=false,tooltip=tip,
            getValue=function() local c=NS.Colours and NS.Colours[key] or {1,1,1};return c[1],c[2],c[3],1 end,
            setValue=function(r,g,b)
                if type(r)~='number' or type(g)~='number' or type(b)~='number' then return end
                FHKEllesmereDB.hunterColors=type(FHKEllesmereDB.hunterColors)=='table' and FHKEllesmereDB.hunterColors or {}
                FHKEllesmereDB.hunterColors[key]={r,g,b}
                if NS.ApplyEllesmereHunterColours then NS.ApplyEllesmereHunterColours() end
            end}
    end
    -- N34 (SC6C-2): a confirmed solo Reset; the caller puts it alone on its row.
    local function ResetColors(keys,text,tip)
        return SoloReset((text:gsub('^Reset ','')),function()
            local saved=FHKEllesmereDB.hunterColors
            if type(saved)=='table' then for _,k in ipairs(keys) do saved[k]=nil end end
            if NS.ApplyEllesmereHunterColours then NS.ApplyEllesmereHunterColours() end
        end,tip or 'Puts these colors back to the Forever palette.')
    end
    -- The same token as an inline swatch (row tools) or a multiSwatch entry.
    local function ColorSwatch(key,tip)
        local row=ColorRow(key,tip,tip)
        return {tooltip=tip,hasAlpha=false,getValue=row.getValue,setValue=row.setValue}
    end
    NS.EllesmereColorRow,NS.EllesmereResetColors,NS.EllesmereColorSwatch=ColorRow,ResetColors,ColorSwatch
    -- A toggle with its colours as inline swatches (Ellesmere's row tools).
    local function With(cfg,...) cfg.swatches={...};return cfg end
    local function Tip(cfg,text) cfg.tooltip=text;return cfg end
    -- A cog slider over one numeric frame setting.
    local function FrameNum(label,key,default,min,max,tip)
        return {type='slider',label=label,min=min,max=max,step=1,tooltip=tip,get=function() local v=DB()[key];return type(v)=='number' and v or default end,
            set=function(v) DB()[key]=v;if NS.SyncEllesmereUnitRefinements then NS.SyncEllesmereUnitRefinements() end end}
    end
    local function KeyLabels()
        return {type='toggle',text='Keyboard-First Key Labels',
            tooltip='A button bound to a keyboard key and a Naga button shows the keyboard key (SG, not SF12); Insert and Delete shorten to Ins and Del. Bindings are unchanged. Switching off returns Ellesmere\'s own labels when it next redraws them (a binding change or reload).',
            getValue=function() return NS.EllesmereKeyboardLabelsOn and NS.EllesmereKeyboardLabelsOn() or false end,
            setValue=function(v)
                DB().keyboardKeyLabels=v
                -- Our own label pass (HunterPolish.lua); Ellesmere's font functions are not called (options review 3 M5).
                if v and NS.HookEllesmereKeyboardLabels then NS.HookEllesmereKeyboardLabels() end
            end}
    end
    -- Menu And Bags Visibility is retired (audit A4, 2026-10-07): Ellesmere's own Micro Menu and Bag
    -- Bar Visibility do it. A link row opens them; a Restore button puts back, once, the visibility
    -- the retired preset captured on this profile (shown only while that snapshot exists).
    local function MenuRows(Row)
        local blank=EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}
        local link=NS.EllesmereNativeLink and NS.EllesmereNativeLink('Menu And Bag Bar Visibility','EllesmereUIActionBars','Menu, Bags & Rep Bars',
            'MICRO MENU & BAGS','Micro Menu Visibility','Show the micro menu and bag bar on hover, in combat or always: Ellesmere\'s Micro Menu Visibility and Bag Bar Visibility. This opens them.')
        if link then Row(link,blank) end
        -- The companion's modern micro menu and bag slot look is retired (audit A1 / C49, 2026-10-07):
        -- Ellesmere's own Micro Menu Skin and Bag Bar Skin style them.
        local skin=NS.EllesmereNativeLink and NS.EllesmereNativeLink('Micro Menu And Bag Bar Skin','EllesmereUIActionBars','Menu, Bags & Rep Bars',
            'MICRO MENU & BAGS','Micro Menu Skin','The look of the micro menu and bag bar buttons: Ellesmere\'s Micro Menu Skin and Bag Bar Skin. This opens them.')
        if skin then Row(skin,blank) end
        if NS.EllesmereChromeRestoreAvailable and NS.EllesmereChromeRestoreAvailable() then
            Row({type='button',text='Restore Menu And Bags Visibility',
                tooltip='Puts back the micro menu and bag bar visibility this profile had before the retired Menu And Bags Visibility option changed it. Once only: after this, set it in Ellesmere.',
                onClick=function() if NS.RestoreEllesmereChromeVisibility then NS.RestoreEllesmereChromeVisibility() end;QueueRebuild() end},blank)
        end
    end
    -- The display options only: layouts, bar polish and key or macro presets are not the
    -- companion's (they belong to whoever configures the player's own setup).
    Append('EllesmereUIActionBars','KEY LABELS AND MENU',function(Row)
        Row(KeyLabels(),EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
        MenuRows(Row)
    end)
    Append('EllesmereUIActionBars','XP TEXT',function(Row)
        if NS.AddEllesmereXPTextOptions then NS.AddEllesmereXPTextOptions(Row) end
    end,'Menu, Bags & XP Bars')
    Append('EllesmereUIActionBars','KEY PRESS AND ACTION HISTORY',function(Row)
        if NS.AddEllesmerePressOptions then NS.AddEllesmerePressOptions(Row) end
    end,'Bar Animations')
    Append('EllesmereUIUnitFrames','ASPECTS',function(Row)
        if NS.AddEllesmereAspectOptions then NS.AddEllesmereAspectOptions(Row) end
    end)
    -- Per-aura icons, glows and sounds (patch 2 B5, agent J; HunterAuras.lua). Hunter > Auras, in
    -- three sections (G15, agent T): the group, the icon look they share, and the aura picker.
    Append('EllesmereUIUnitFrames','HUNTER AURAS',function(Row)
        if NS.AddEllesmereHunterAuraOptions then NS.AddEllesmereHunterAuraOptions(Row,'group') end
    end)
    Append('EllesmereUIUnitFrames','AURA ICON LOOK',function(Row)
        if NS.AddEllesmereHunterAuraOptions then NS.AddEllesmereHunterAuraOptions(Row,'look') end
    end)
    Append('EllesmereUIUnitFrames','AURA PICKER',function(Row)
        if NS.AddEllesmereHunterAuraOptions then NS.AddEllesmereHunterAuraOptions(Row,'aura') end
    end)
    Append('EllesmereUIUnitFrames','PET SUMMON GLOW',function(Row)
        if NS.AddEllesmereSummonOptions then NS.AddEllesmereSummonOptions(Row) end
    end)
    -- The Summon Hawk Timer is retired (F4.H1r, RG-20, 2026-10-11): each Summon Hawk fills a totem slot on
    -- Forever, readable in combat, so Ellesmere's Active Totem Bar shows every hawk with its countdown. One link row.
    Append('EllesmereUIUnitFrames','SUMMON HAWK',function(Row)
        local link=NS.EllesmereNativeLink and NS.EllesmereNativeLink('Summon Hawk Timer','EllesmereUIResourceBars','Totem Bar',
            'ACTIVE TOTEM BAR','Enabled Classes','Each Summon Hawk fills a totem slot, so Ellesmere\'s Active Totem Bar shows every hawk with its countdown. Pick Hunter under Enabled Classes. This opens it.')
        if link then Row(link,EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}) end
    end)
    Append('EllesmereUIUnitFrames','POWER TEXT ORDER',function(Row)
        if NS.AddEllesmereUnitTextVariantRows then NS.AddEllesmereUnitTextVariantRows(Row) end
    end)
    Append('EllesmereUIUnitFrames','CLASS BUFFS',function(Row)
        if NS.AddEllesmereClassBuffsOptions then NS.AddEllesmereClassBuffsOptions(Row) end
    end)
    -- WEAPON ENCHANTS (F4.CUT-1, cut list K1, a LINK ROW): Weapon Enchants is retired. Weapon reminders with the item
    -- pick and charge minimums are ToppedOff Forever's; the time left and charges are Ellesmere's Player Aura Bars, which
    -- the one row opens (nil, so no row, while Ellesmere's Unit Frames are not loaded).
    Append('EllesmereUIUnitFrames','WEAPON ENCHANTS',function(Row)
        local link=NS.EllesmereNativeLink and NS.EllesmereNativeLink('Weapon Enchant Timers','EllesmereUIUnitFrames','Player Aura Bars',nil,nil,
            'Ellesmere\'s Player Aura Bars show your weapon enchants, poisons and imbues with their time left and charges (their Buffs bar, with All Buffs or Has Duration). This opens them. Weapon reminders with an item pick and charge minimums: ToppedOff Forever.')
        if link then Row(link,EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}) end
    end)
    Append('EllesmereUIUnitFrames','PET AURAS AND TARGET',function(Row)
        if NS.AddEllesmerePetElementOptions then NS.AddEllesmerePetElementOptions(Row) end
    end)
    Append('EllesmereUIUnitFrames','PET HEALTH',function(Row) -- H-57 and WLK-NEW-5 (CorePetHealthCue.lua)
        if NS.AddEllesmerePetHealthCueOptions then NS.AddEllesmerePetHealthCueOptions(Row) end
    end)
    Append('EllesmereUIUnitFrames','PET FOOD',function(Row)
        if NS.AddEllesmerePetFoodOptions then NS.AddEllesmerePetFoodOptions(Row) end
    end)
    Append('EllesmereUIUnitFrames','COLOR AND TEXT REFINEMENTS',function(Row)
        -- RU-B12-01 (P4, N15, N29, N34): one confirmed Reset for the section, alone on its last row. Each refinement's
        -- builder returns its look reset (nil when it has none); the toggles pair two to a row through the row kit.
        local looks={}
        local function Look(fn) if type(fn)=='function' then looks[#looks+1]=fn end end
        -- Bar fills: Ellesmere's Dynamic Health Color / Threshold Coloring (overlap audit 2026-10-06).
        Row(With(Tip(Toggle('Health Text Colors','healthTextColors',false),'Health numbers turn yellow, orange and red as health drops. For the bar fill, use Ellesmere\'s Dynamic Health Color.'),
            ColorSwatch('healthMid','Health 50% Color'),ColorSwatch('healthLow','Health 25% Color'),ColorSwatch('healthCritical','Health Critical Color')),
            Tip(Toggle('Resource Text Colors','resourceTextColors',false),'Resource numbers deepen in their own color as the resource runs low.'))
        -- The percent-first rows are C's, per frame with Apply To, in POWER TEXT ORDER (patch 2 A6; renamed from RESOURCE TEXT PAIRS after G9).
        Look(function()
            local saved=FHKEllesmereDB.hunterColors
            if type(saved)=='table' then saved.healthMid,saved.healthLow,saved.healthCritical=nil,nil,nil end
        end)
        -- Align Power and Health Text (A26), Status Icons on Frame Edge (A16) and the White Block
        -- combat icon (A15) are retired (audit 2026-10-07): Ellesmere's Main Frames page sets the
        -- combat indicator's style, color and position and each text's X / Y offsets. One link row.
        local frameLink=NS.EllesmereNativeLink and NS.EllesmereNativeLink('Combat Indicator And Text Offsets','EllesmereUIUnitFrames','Main Frames',
            'EXTRAS','Combat Indicator','The combat indicator (style, a colorable Square, size and position) is under Extras, and the health and power text offsets under Health Bar and Power Bar, on Ellesmere\'s Unit Frames Main Frames page. This opens it. The pet frame\'s combat icon stays here, under Pet.')
        if frameLink then Row(frameLink,EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}) end
        -- Flee Mark and the Dark Mode health line: their own builders with full controls (agent C).
        if NS.AddEllesmereDarkLineRow then Look(NS.AddEllesmereDarkLineRow(Row)) end
        if NS.AddEllesmereFleeMarkRow then Look(NS.AddEllesmereFleeMarkRow(Row)) end
        -- Execute Mark (agent R, coverage audit item 10): Forever execute thresholds and its glow.
        if NS.AddEllesmereExecuteMarkRow then Look(NS.AddEllesmereExecuteMarkRow(Row)) end
        -- The class files' target marks (Drain Soul Mark, warlock: ClassWarlock.lua, F8.WLK3), right under it.
        if NS.AddEllesmereTargetMarkRows then Look(NS.AddEllesmereTargetMarkRows(Row)) end
        -- Loot Icon Replaces 0% with its full controls (agent K, UnitRefinements).
        if NS.AddEllesmereLootInHealthRow then Look(NS.AddEllesmereLootInHealthRow(Row))
        else Row({type='toggle',text='Loot Icon Replaces 0%',
            tooltip='On a dead unit you can loot or skin, the loot bag or skinning icon takes the place of the 0% health text: white within reach, dim when farther away. Uses the Loot Icons setting under Nameplates.',
            getValue=function() if NS.EllesmereFrameSetting then return NS.EllesmereFrameSetting('lootInHealthText')==true end return DB().lootInHealthText==true end,
            setValue=function(v) DB().lootInHealthText=v;if NS.SyncEllesmereUnitRefinements then NS.SyncEllesmereUnitRefinements() end end},
            EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}) end
        if NS.AddEllesmereTargetOfTargetRow then Look(NS.AddEllesmereTargetOfTargetRow(Row)) end
        -- Damage Flash has one owner section for both elements (audit A40): the nameplate rows follow.
        if NS.AddEllesmereDamageTrailOptions then
            Look(NS.AddEllesmereDamageTrailOptions(Row,'unitframes'))
            Look(NS.AddEllesmereDamageTrailOptions(Row,'nameplates'))
        end
        -- The look and tuning of every refinement here; which refinements are on, and the loot icon's position, stay
        -- (P4, G34R-9: none of these acts by itself).
        Row(SoloReset('Color And Text Refinements',function()
                for _,fn in ipairs(looks) do pcall(fn) end
                if NS.ApplyEllesmereHunterColours then NS.ApplyEllesmereHunterColours() end
                if NS.SyncEllesmereUnitRefinements then NS.SyncEllesmereUnitRefinements() end
            end,'Returns the colors, sizes, opacities, glows and thresholds of every refinement in this section to their defaults, and turns Green When On Your Pet back on. Every refinement stays on or off, and the loot icon keeps its position.',
            {'Health Text Colors','Resource Text Colors','Dark Mode Health Line','Flee Mark','Execute Mark','Drain Soul Mark','Loot Icon Replaces 0%',
                'Gold Target of Target on You','Damage Flash','Instant Health Feedback','Nameplate Damage Flash','Nameplate Instant Health Feedback','X Offset','Y Offset'}),
            EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
    end)
    -- Pet happiness and the pet combat icon sit with the other pet elements (options review 3 move).
    Append('EllesmereUIUnitFrames','PET HAPPINESS AND COMBAT',function(Row)
        local hunter=PlayerClass()==nil or PlayerClass()=='HUNTER'
        local petOff=function() local v=NS.EllesmereFrameSetting and NS.EllesmereFrameSetting('petCombatIcon');if v==nil then v=DB().petCombatIcon end;return v~=true end
        local petCombat={type='toggle',text='Pet Combat Icon',
            tooltip='Shows the combat icon beside your pet frame while your pet is in combat, matching the player frame icon.',
            getValue=function() return not petOff() end,
            setValue=function(v) DB().petCombatIcon=v;if NS.SyncEllesmereUnitRefinements then NS.SyncEllesmereUnitRefinements() end end}
        petCombat.cog={title='Pet Combat Icon',disabled=petOff,disabledTooltip='Pet Combat Icon',rows={FrameNum('Size','petCombatSize',16,8,32,'Size of the pet combat icon, in pixels.'),
            FrameNum('Opacity','petCombatOpacity',100,10,100,'How opaque the pet combat icon is, in percent. 100 is fully solid.')}}
        petCombat.move={title='Pet Combat Icon Position',disabled=petOff,disabledTooltip='Pet Combat Icon',
            rows={FrameNum('X Offset','petCombatX',-4,-200,200,'Horizontal offset from the pet frame.'),FrameNum('Y Offset','petCombatY',0,-200,200,'Vertical offset from the pet frame.')}}
        -- Pet Combat Icon with its eye (agent K, UnitRefinements); the section's one Reset is the last row (H-41).
        local function PetCombatRow()
            if NS.AddEllesmerePetCombatRow then NS.AddEllesmerePetCombatRow(Row)
            else Row(petCombat,EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}) end
        end
        local function CombatLook()
            if NS.ResetEllesmerePetCombatLook then NS.ResetEllesmerePetCombatLook() return end
            DB().petCombatSize,DB().petCombatOpacity=nil,nil
            if NS.SyncEllesmereUnitRefinements then NS.SyncEllesmereUnitRefinements() end
        end
        -- H-41 (F5.N34b): one confirmed Reset, alone on the last row; every on/off and the icon position stay.
        if not hunter then
            PetCombatRow()
            Row(SoloReset('Pet Combat Icon',CombatLook,'Restores the pet combat icon size and opacity. Pet Combat Icon stays on or off, and its position stays.',{'Pet Combat Icon'}),
                EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
            return
        end
        local moodOff=function() local v=NS.EllesmereFrameSetting and NS.EllesmereFrameSetting('petMoodIcon');if v==nil then v=FHKEllesmereDB.petMoodIcon end;return v~=true end
        -- G-NEW-33 (DD:96, player 2026-10-15): the bar colour is the one glance home, so it leads the section and
        -- carries the happiness colors; our icon square greys while it is on (Ellesmere's own icon stays). The paw
        -- style is retired: a saved paw reads as the square, so the style choice is gone.
        local function BarColorOn() return FHKEllesmereDB.petHappinessColors==true end
        Row(With({type='toggle',text='Pet Happiness Bar Color',tooltip='The pet bar takes the happiness color: green happy, gold content, red unhappy; in dark themes a thin strip carries it. Our happiness icon then stands down. Off (default): the pet bar shows health like every bar.',
            getValue=BarColorOn,
            setValue=function(v)
                FHKEllesmereDB.petHappinessColors=v;if NS.SyncEllesmereUnitRefinements then NS.SyncEllesmereUnitRefinements() end
                if NS.CheckEllesmerePetFeed then NS.CheckEllesmerePetFeed() end -- Feed Pet stands down for the bar at once
            end},
            ColorSwatch('happy','Happy Color'),ColorSwatch('content','Content Color'),ColorSwatch('unhappy','Unhappy Color')),
            {type='toggle',text='Pet Happiness Icon',tooltip='Shows pet happiness as a small block with a black outline: green happy, gold content, red unhappy. Off restores the stock face.',
            disabled=BarColorOn,disabledTooltip='This option requires Pet Happiness Bar Color to be disabled',
            getValue=function() return not moodOff() end,
            setValue=function(v) FHKEllesmereDB.petMoodIcon=v;if NS.SyncEllesmereUnitRefinements then NS.SyncEllesmereUnitRefinements() end end})
        local hideHappy={type='toggle',text='Hide When Happy',tooltip='The happiness icon and strip show only when your pet is content or unhappy: green means nothing to do, so it can go.',
            getValue=function() return FHKEllesmereDB.petMoodHideHappy==true end,
            setValue=function(v) FHKEllesmereDB.petMoodHideHappy=v;if NS.SyncEllesmereUnitRefinements then NS.SyncEllesmereUnitRefinements() end end}
        if not NS.EllesmerePetMoodSettings then Row(hideHappy,EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}) end
        if NS.EllesmerePetMoodSettings then
            -- Read the live table on every get and set (patch 2 A1): a profile switch swaps it.
            local m=LiveSettings(NS.EllesmerePetMoodSettings)
            local function Set(key,v)
                m[key]=v
                if NS.SyncEllesmereUnitRefinements then NS.SyncEllesmereUnitRefinements() end
            end
            local function MoodSlider(text,key,min,max,step,scale,tip)
                return {type='slider',text=text,min=min,max=max,step=step,tooltip=tip,
                    getValue=function() local v=tonumber(m[key]) or (scale and min/scale or min);return scale and v*scale or v end,
                    setValue=function(v) Set(key,scale and v/scale or v) end}
            end
            -- G-NEW-33: Hide When Happy pairs with the strip's theme switch (the style row it shared is gone; N3, no blank half).
            Row(hideHappy,{type='toggle',text='Happiness Strip In All Themes',tooltip='Dark themes always add the strip (the pet fill stays dark there). On: show the strip in colored themes too.',
                getValue=function() return m.always==true end,setValue=function(v) Set('always',v) end})
            Row({type='dropdown',text='Happiness Strip Position',values={top='Top',bottom='Bottom',left='Left',right='Right'},
                tooltip='Which edge of the pet bar carries the happiness strip.',
                order={'top','bottom','left','right'},getValue=function() return m.side end,setValue=function(v) Set('side',v) end},
                MoodSlider('Happiness Strip Thickness','thickness',1,8,1,nil,'Thickness of the happiness strip, in pixels.'))
            Row(MoodSlider('Happiness Strip Length %','length',10,100,5,nil,'Length of the strip along its edge.'),
                {type='dropdown',text='Happiness Strip Alignment',values={left='Left',center='Center',right='Right'},
                order={'left','center','right'},getValue=function() return m.align end,setValue=function(v) Set('align',v) end,
                tooltip='Where a top or bottom strip shorter than 100% sits.'},true)
            Row(MoodSlider('Happiness Strip Gap','gap',0,8,1,nil,'Gap between the strip and the pet bar, in pixels.'),
                MoodSlider('Happiness Strip Opacity %','opacity',10,100,5,100,'Opacity of the happiness strip.'),true)
        end
        PetCombatRow()
        Row(SoloReset('Happiness & Combat',function()
            local db=DB()
            -- Hide When Happy and Happiness Strip In All Themes are switches: they stay (AGENTS P4, F4.R360-RESETS).
            db.petMoodStyle=nil
            local strip=db.petMoodStrip
            if type(strip)=='table' then for _,k in ipairs({'side','thickness','length','align','gap','opacity'}) do strip[k]=nil end end
            local c=db.hunterColors
            if type(c)=='table' then c.happy,c.content,c.unhappy=nil,nil,nil end
            if NS.ApplyEllesmereHunterColours then NS.ApplyEllesmereHunterColours() end
            if NS.EllesmerePetMoodSettings then NS.EllesmerePetMoodSettings() end
            CombatLook()
        end,'Restores the happiness colors, the strip look and the pet combat icon size and opacity. Pet Happiness Bar Color, Pet Happiness Icon, Hide When Happy, Happiness Strip In All Themes and Pet Combat Icon stay on or off; the icon position stays.',
            {'Pet Happiness Bar Color','Pet Happiness Icon','Hide When Happy','Happiness Strip In All Themes','Pet Combat Icon'}),EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
    end)
    Append('EllesmereUIUnitFrames','RANGE BAR',function(Row)
        if NS.AddEllesmereIndicatorOptions then NS.AddEllesmereIndicatorOptions(Row,'frame') end
    end)
    -- Hunter range presets only (options review 3 M1): the nameplate cues every class uses moved
    -- to NAMEPLATE CUES below.
    -- Patch 2 A3: Custom is a saved choice (rangePreset), and the cues a preset switches sit right
    -- under it (agent C's NS.AddEllesmereRangeCueRows, the same settings NAMEPLATE CUES reads).
    -- Changing any of them switches the preset to Custom.
    local function RangePreset()
        if DB().rangePreset=='custom' then return 'custom' end
        return NS.GetEllesmereRangePreset and NS.GetEllesmereRangePreset() or 'custom'
    end
    NS.EllesmereRangePresetChoice=RangePreset
    Append('EllesmereUINameplates','HUNTER RANGE CUES',function(Row)
        Row({type='dropdown',text='Range Cue Preset',values={minimal='Minimal',weaving='Weaving',detailed='Detailed',custom='Custom'},
            order={'minimal','weaving','detailed','custom'},
            tooltip='Minimal: target glow and center line. Weaving: adds plate text, range names, non-target glow and the unit-frame bar. Detailed: adds yard units and target-of-target. Custom: set each cue below yourself; changing any of them switches to Custom.',
            getValue=RangePreset,
            setValue=function(v)
                if v=='custom' then DB().rangePreset='custom'
                else
                    DB().rangePreset=nil
                    if NS.ApplyEllesmereRangePreset then NS.ApplyEllesmereRangePreset(v) end
                end
            end},
            EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
        if NS.AddEllesmereRangeCueRows then
            local function Custom(c)
                if type(c)=='table' and type(c.setValue)=='function' and not c.fhkPresetCustom then
                    local set=c.setValue
                    c.setValue=function(...) DB().rangePreset='custom';return set(...) end
                    c.fhkPresetCustom=true
                end
                return c
            end
            NS.AddEllesmereRangeCueRows(function(left,right,...) return Row(Custom(left),Custom(right),...) end)
            -- H-41 (F5.N34b, H41R-2), F4.R360-RESETS (AGENTS P4): a section Reset keeps every switch, so the preset and
            -- every cue stay; the Reset restores what tunes them (Range Text's Only In Range). Range Indicator Text and
            -- Attack Labels are also Resource Bars rows: every companion page rebuilds (B6).
            local cueKeeps={'Range Cue Preset','Range Text','Show Range Units','Range-Colored Names','Tint Target Glow','Non-Target Range Mark',
                'Range Indicator Text','Target of Target Range Bar','Attack Labels','Range Bar On Frames'}
            Row(SoloReset('Hunter Range Cues',function()
                DB().nameplateRangeTextInRange=nil
                if NS.WakeEllesmereCompanion then NS.WakeEllesmereCompanion() end
                InvalidateCompanionPages()
                if EUI.RefreshPage then EUI:RefreshPage(true) end
            end,'Restores Only In Range under Range Text. The preset and every range cue stay on or off.',cueKeeps),
                EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
        end
    end)
    Append('EllesmereUINameplates','NAMEPLATE CUES',function(Row)
        -- A hunter sets these five under Range Cue Preset (Hunter row); one place each (patch 2 A3).
        local hunterRow=PlayerClass()=='HUNTER' and NS.AddEllesmereRangeCueRows~=nil
        local nonTarget
        if not hunterRow then
            -- G-NEW-35 (F5.G35): other classes' Range Text is the in-range form only, on its own key (G35R-1), under the
            -- link to Ellesmere's Distance to Target Text (Ellesmere's link row takes the whole row); it greys while that
            -- text is on (one number per plate). RU-B12-06 (N15): Show Range Units sits beside Range Text, the number it
            -- changes; Non-Target Range Mark waits for Extra Combat Icons below and pairs with it, so no blank half sits mid-section.
            local distance=NS.EllesmereNativeLink and NS.EllesmereNativeLink('Distance to Target Text','EllesmereUINameplates','General',
                'TARGET AND FOCUS EFFECTS','Distance to Target Text (Range)','The distance to your target on its nameplate is Ellesmere\'s Distance to Target Text (Range), under Target and Focus Effects on the Nameplates General page. This opens it.')
            local rangeText=Tip(Toggle('Range Text','nameplateRangeTextOthers'),'The range number under your target\'s nameplate while your target is in range, in the range colors.')
            rangeText.disabled=function() return NS.EllesmereDistanceTextOn~=nil and NS.EllesmereDistanceTextOn()==true end
            rangeText.disabledTooltip='This option requires Ellesmere\'s Distance to Target Text to be disabled'
            rangeText.preview={tip='Preview the range cues on the nameplates you can see',duration=5,
                show=function() if NS.PreviewEllesmerePlateRange then NS.PreviewEllesmerePlateRange(true) end end,
                hide=function() if NS.PreviewEllesmerePlateRange then NS.PreviewEllesmerePlateRange(false) end end}
            if distance then Row(distance,EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}) end
            Row(rangeText,Tip(Toggle('Show Range Units','showRangeUnits'),'Adds yards to the range number.'))
            Row(Tip(Toggle('Range-Colored Names','rangeNameColors',false),'The target plate\'s name takes the range color.'),
                Tip(Toggle('Tint Target Glow','targetRangeGlow',false),'Ellesmere\'s target glow takes the range color.'))
            nonTarget=Tip(Toggle('Non-Target Range Mark','nonTargetRange',false),'A small range mark on plates you are not targeting, so you see which mobs are in range.')
        end
        -- Loot and Skinning Icons with size, opacity, position, eye, text style and Reset (agent K, Companion).
        local plateLoot=NS.AddEllesmerePlateLootRows~=nil
        if plateLoot then NS.AddEllesmerePlateLootRows(Row)
        else Row(Tip(Toggle('Loot Icons','lootCues',false),'A loot bag over corpses you can loot: white within reach, dim farther away.'),
            EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}) end
        if nonTarget then Row(nonTarget,EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}) end
        Row(plateLoot and (EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}) or
            Tip(Toggle('Skinning Icons','skinCues',false),'A skinning icon over corpses you can skin: white when ready, translucent gray when not.'),
            {type='toggle',text='Extra Combat Icons',
            tooltip='Also shows the in-combat class icon beside engaged enemy nameplates and above the center HUD. Off keeps one combat icon, on your player frame.',
            getValue=function() return DB().extraCombatIcons==true end,
            setValue=function(v) DB().extraCombatIcons=v;if NS.WakeEllesmereCompanion then NS.WakeEllesmereCompanion() end end})
        -- Object Interact Icon (A25) and Soft-Target Sword Icons (A21) are retired (audit 2026-10-07):
        -- both were pass-throughs to the game's own soft-target CVars, not Ellesmere gaps (Ellesmere
        -- already hides the sword icon on attackable plates). The CVars keep whatever the client has.
        local fades={type='toggle',text='Smooth Cue Fades',tooltip='Smooth corpse readiness and range fades on guide and raid markers. Whole-nameplate opacity stays with Ellesmere\'s own settings.',
            getValue=function() return DB().cueFades==true end,
            setValue=function(v) DB().cueFades=v;NS.SyncEllesmereCueFades() end}
        fades.cog={title='Cue Fades',disabled=function() return DB().cueFades~=true end,disabledTooltip='Smooth Cue Fades',rows={
            {type='slider',label='Marker Out Of Range %',min=0,max=100,step=5,
                tooltip='Extra marker opacity, multiplied by the nameplate\'s opacity. Use /fhkopacity while hovering a plate to see the active layers.',
                get=function() return (DB().cueOutAlpha or .28)*100 end,set=function(v) DB().cueOutAlpha=v/100;NS.SyncEllesmereCueFades() end}}}
        -- Enemies on your pet: hunters and warlocks (an enemy attacking you uses Ellesmere's threat colors).
        if PlayerClass()==nil or PET_CLASSES[PlayerClass()] then
            Row(fades,With({type='toggle',text='Green Edge When Attacking Your Pet',
                tooltip='In combat, an enemy whose target is your pet gets a thin pet-green edge, so you can see what your pet is holding. Enemies on you use the Ellesmere threat colors.',
                getValue=function() return DB().petAggroPlates==true end,
                setValue=function(v) DB().petAggroPlates=v;if NS.SyncEllesmereUnitRefinements then NS.SyncEllesmereUnitRefinements() end end},
                ColorSwatch('aggroPet','On Pet Edge Color')))
            -- LT-006: aggroYou is the Gold Target of Target On You color on Unit Frames (SC-16), not an edge.
            Row(ResetColors({'aggroPet'},'Reset Edge Colors','Puts the nameplate edge colors back to the Forever palette.'),EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
        else
            Row(fades,EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
        end
        -- Nameplate Damage Flash lives with the unit frame one (audit A40): this row opens it.
        local flashAt=sectionAt['COLOR AND TEXT REFINEMENTS']
        local flashKey=flashAt and type(EUI.GetPluginModuleKey)=='function' and EUI.GetPluginModuleKey(PLUGIN_ID,flashAt.row)
        if flashKey and NS.AddEllesmereDamageTrailOptions then
            Row({type='link',text='Nameplate Damage Flash',module=flashKey,page=flashAt.page,section='COLOR AND TEXT REFINEMENTS',
                highlight='Nameplate Damage Flash',solo=true,
                tooltip='Damage Flash for the nameplates is set beside the unit frame one, under Color And Text Refinements on the Unit Frames Frame Cues page. This opens it.'},
                EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
        end
        -- F4.R360-RESETS (AGENTS P4): every cue switch and the loot icon position stay; the fade, the icon look and the
        -- loot text style come back. Smooth Cue Fades is a look switch, so it comes back too (G-NEW-34 s5.1).
        local cuesTip='Restores Smooth Cue Fades, the marker fade and the loot icon look. Every cue stays on or off, and the loot icon keeps its position.'
        local cuesKeeps={'Loot Icons','Skinning Icons','Extra Combat Icons','Green Edge When Attacking Your Pet','Range Text','Show Range Units',
            'Range-Colored Names','Tint Target Glow','Non-Target Range Mark'}
        Row(SoloReset('Nameplate Cues',function()
                local d=DB()
                d.cueFades,d.cueOutAlpha=nil,nil
                local old=d.plateLootIcon
                d.plateLootIcon=nil
                if type(old)=='table' and (old.x~=nil or old.y~=nil) then d.plateLootIcon={x=old.x,y=old.y} end
                if NS.ResetEllesmerePlateLootSettings then NS.ResetEllesmerePlateLootSettings() end
                if NS.SyncEllesmereCueFades then NS.SyncEllesmereCueFades() end
                if NS.SyncEllesmereUnitRefinements then NS.SyncEllesmereUnitRefinements() end
            end,cuesTip,cuesKeeps),EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
    end)
    -- Ellesmere glow styles on our plate cues (agent C, patch 2 B6): pet edge, target tint, range mark, loot.
    Append('EllesmereUINameplates','NAMEPLATE GLOWS',function(Row)
        if NS.AddEllesmerePlateGlowRows then NS.AddEllesmerePlateGlowRows(Row) end
    end)
    Append('EllesmereUINameplates','NAMEPLATE OPACITY',function(Row)
        if NS.AddEllesmereNameplateOpacityOptions then NS.AddEllesmereNameplateOpacityOptions(Row) end
    end)
    Append('EllesmereUINameplates','RANGE INDICATOR STYLE',function(Row)
        if NS.AddEllesmereIndicatorOptions then NS.AddEllesmereIndicatorOptions(Row,'plate') end
    end,'Display')
    Append('EllesmereUINameplates','MOB RARITY',function(Row)
        -- Elite / rare marks, the quest count and the level skull are Ellesmere's own Rare Indicator,
        -- Quest Indicator and skull (overlap audit 2026-10-06). The classification colors are ours.
        local levels=Tip(Toggle('Gold / Silver Level Colors','rarityLevelColours',false),"Level text by classification: gold for elites and bosses, silver for rares. Off: Ellesmere's own level colors.")
        -- The colors apply only while the toggle is on: the swatches say so while it is off.
        local elite,rare=ColorSwatch('rarityElite','Elite Level Color'),ColorSwatch('rarityRare','Rare Level Color')
        for _,sw in ipairs({elite,rare}) do sw.disabled=function() return not levels.getValue() end;sw.disabledTooltip='Gold / Silver Level Colors' end
        Row(With(levels,elite,rare),EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
        Row(ResetColors({'rarityElite','rarityRare'},'Reset Rarity Colors','Puts the elite and rare level colors back to the Forever palette.'),
            EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
    end,'Display','HEALTH AND CAST BAR')
    Append('EllesmereUIResourceBars','HEALTH AND RESOURCE TEXT SLOTS',function(Row)
        if not NS.ResourceBarZoneSettings then return end
        local values={none='Hidden',curhp='Health #',perhp='Health %',bothhp='Health # | %',perhpnum='Health % | #',
            curpp='Resource #',perpp='Resource %',bothpp='Resource # | %',perppnum='Resource % | #'}
        local order={'none','curhp','perhp','bothhp','perhpnum','curpp','perpp','bothpp','perppnum'}
        local where={left='left',center='middle',right='right'}
        -- Two columns (player screenshot 2026-10-07: the Resource Bar slots sat under the Health Bar
        -- toggle): the health bar on the left, the resource bar on the right, each slot beside its twin.
        local bars={}
        for _,kind in ipairs({'health','primary'}) do
            -- The live table on every get and set (patch 2 A1): a profile switch swaps it.
            local s=LiveSettings(function() return NS.ResourceBarZoneSettings(kind) end)
            bars[#bars+1]={kind=kind,s=s,title=kind=='health' and 'Health Bar' or 'Resource Bar'}
        end
        local function SlotsToggle(b)
            return {type='toggle',text=b.title .. ' Text Slots',tooltip='Our own text on the '..b.title:lower()..' of Ellesmere\'s Resource Bars, in three slots.',
                getValue=function() return b.s.enabled end,
                -- The slot rows hide while the slots are off (Ellesmere's section gate, D6).
                setValue=SectionToggle(function(v) b.s.enabled=v; NS.PaintEllesmereResourceBars() end)}
        end
        local slotsRow=Row(SlotsToggle(bars[1]),SlotsToggle(bars[2]))
        -- Apply to: All | Multiple, copying one bar's slot set to the other (agent V, G12 follow-up).
        if NS.AddEllesmereResourceSlotSync then
            NS.AddEllesmereResourceSlotSync(slotsRow,'health','_leftRegion')
            NS.AddEllesmereResourceSlotSync(slotsRow,'primary','_rightRegion')
        end
        -- A kept blank holds a column while that bar's slots are off.
        local HOLD={type='label',text=' ',keep=true}
        local function Slot(b,position)
            if not (b.s.enabled or Prebuild()) then return HOLD end
            return {type='dropdown',text=b.title .. ' ' .. position:gsub('^%l',string.upper),values=values,order=order,
                tooltip='What the '..where[position]..' text of the '..b.title:lower()..' shows.'..(position=='center' and ' Hide the center for amount left / percentage right.' or ''),
                getValue=function() return b.s[position] end,setValue=function(v) b.s[position]=v; NS.PaintEllesmereResourceBars() end}
        end
        if bars[1].s.enabled or bars[2].s.enabled or Prebuild() then
            for _,position in ipairs({'left','center','right'}) do
                local row=Row(Slot(bars[1],position),Slot(bars[2],position))
                if NS.AddEllesmereResourceTextCog then
                    if bars[1].s.enabled or Prebuild() then NS.AddEllesmereResourceTextCog(row,'health',position,'_leftRegion') end
                    if bars[2].s.enabled or Prebuild() then NS.AddEllesmereResourceTextCog(row,'primary',position,'_rightRegion') end
                end
            end
        end
        -- F4.R360-RESETS (AGENTS P4): Health Bar Text Slots and Resource Bar Text Slots stay on or off.
        local slotsTip='Returns both text slot sets to their default contents and text styles. Health Bar Text Slots and Resource Bar Text Slots stay on or off.'
        Row(SoloReset('Text Slots',function()
                local zones=FHKEllesmereDB.resourceBarZones
                local on={}
                for _,b in ipairs(bars) do on[b.kind]=type(zones)=='table' and type(zones[b.kind])=='table' and zones[b.kind].enabled or nil end
                FHKEllesmereDB.resourceBarZones=nil
                if NS.ResourceBarZoneSettings then for _,b in ipairs(bars) do if on[b.kind]~=nil then NS.ResourceBarZoneSettings(b.kind).enabled=on[b.kind] end end end
                if NS.PaintEllesmereResourceBars then NS.PaintEllesmereResourceBars() end
                if NS.SyncEllesmereResourceSweep then NS.SyncEllesmereResourceSweep() end
                if EUI.RefreshPage then EUI:RefreshPage(true) end
            end,slotsTip,{bars[1].title..' Text Slots',bars[2].title..' Text Slots'}),EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
    end)
    Append('EllesmereUIResourceBars','RANGE INDICATOR',function(Row)
        if NS.AddEllesmereIndicatorOptions then NS.AddEllesmereIndicatorOptions(Row,'range') end
    end)
    Append('EllesmereUIResourceBars','BEHIND INDICATOR',function(Row)
        if NS.AddEllesmereBehindOptions then NS.AddEllesmereBehindOptions(Row) end
    end)
    Append('EllesmereUIResourceBars','ENERGY TICK',function(Row)
        if NS.AddEllesmereEnergyTickOptions then NS.AddEllesmereEnergyTickOptions(Row) end
    end)
    -- Banked Cat Energy (DRU-NEW-1, F8.DRU1; druid): its own section, look rows and Reset (DRU1R-1). Builder: ClassDruid.lua.
    Append('EllesmereUIResourceBars','BANKED CAT ENERGY',function(Row)
        if NS.AddEllesmereFurorBankOptions then NS.AddEllesmereFurorBankOptions(Row) end
    end)
    Append('EllesmereUIResourceBars','AUTO ATTACK INDICATORS',function(Row)
        if NS.AddEllesmereIndicatorOptions then NS.AddEllesmereIndicatorOptions(Row,'attacks') end
    end)
    -- FOREVER CHAT is gone: Only Whispers Wake Chat left the public addon as personal setup (F4.CUT-1, cut list C33; AGENTS H4).
    -- Rows moved out of a builder's own section (options review 3 moves) are routed by label:
    -- Pick(builder, labels, true) keeps only those rows, Pick(builder, labels, false) drops them.
    local function Pick(builder,labels,keep)
        return function(Row)
            if type(builder)~='function' then return end
            builder(function(left,right,advanced)
                local function Wanted(c) return type(c)=='table' and type(c.text)=='string' and c.text~='' and c.type~='label' and (labels[c.text]==true)==keep end
                local l,r=Wanted(left),Wanted(right)
                local blank=EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}
                if l and r then return Row(left,right,advanced) end
                if l then return Row(left,blank,advanced) end
                if r then return Row(right,blank,advanced) end
            end)
        end
    end
    local function Set(...) local t={};for _,v in ipairs({...}) do t[v]=true end;return t end
    local MOVED_LEVELING=Set('Target Range Fade','Skin Breath And Fatigue Bars','Reset Bar Colors','Gathering Tracking Cue')
    local function HunterCueRows(R) if NS.AddEllesmereHunterCueOptions then NS.AddEllesmereHunterCueOptions(R) end end
    local function LevelingRows(R) if NS.AddEllesmereLevelingOptions then NS.AddEllesmereLevelingOptions(R) end end
    Append('EllesmereUIQoL',ClassTitle('HUNTER WARNINGS'),function(Row)
        if NS.AddEllesmereWarningOptions then NS.AddEllesmereWarningOptions(Row) end
    end)
    -- The alert lanes every warning and cue uses, with their sounds and colors (options review 3).
    Append('EllesmereUIQoL','WARNING LANES',function(Row)
        if NS.AddEllesmereWarningLaneOptions then NS.AddEllesmereWarningLaneOptions(Row) end
    end)
    -- G15 (agent T, 2026-10-07; player: "reactive glow style randomly bundled in with the cues"):
    -- the Mongoose Bite / Counterattack glow and its style get their own section beside the cues.
    local REACTIVE=Set('Mongoose Bite / Counterattack Glow','Reactive Glow Style','Reset Reactive Glows')
    local NOT_CUES=Set('Beast Tooltip','Mongoose Bite / Counterattack Glow','Reactive Glow Style','Reset Reactive Glows')
    Append('EllesmereUIQoL',ClassTitle('HUNTER CUES'),function(Row)
        Pick(HunterCueRows,NOT_CUES,false)(Row)
    end)
    Append('EllesmereUIQoL','REACTIVE GLOWS',function(Row)
        Pick(HunterCueRows,REACTIVE,true)(Row)
    end)
    -- Next Shot Advisor (G-NEW-22, F7.G22), after REACTIVE GLOWS. Builder: HunterNextShot.lua.
    if NS.AddEllesmereNextShotOptions then
        Append('EllesmereUIQoL','NEXT SHOT',function(Row) NS.AddEllesmereNextShotOptions(Row) end)
    end
    -- Its centre icon (Amendment B, F7.G22B; B6), right after NEXT SHOT.
    if NS.AddEllesmereNextShotIconOptions then
        Append('EllesmereUIQoL','CENTER ICON',function(Row) NS.AddEllesmereNextShotIconOptions(Row) end)
    end
    -- Its Melee Mode and Threat Guard (Amendment A, F7.G22A; G22AR-8), after CENTER ICON.
    if NS.AddEllesmereNextShotMeleeOptions then
        Append('EllesmereUIQoL','MELEE AND THREAT',function(Row) NS.AddEllesmereNextShotMeleeOptions(Row) end)
    end
    Append('EllesmereUIQoL','HUNTER TOOLS',function(Row)
        Pick(HunterCueRows,Set('Beast Tooltip'),true)(Row)
        -- Beast Training guard (G-NEW-16, F4.G16). Builder: HunterBeastTraining.lua.
        if NS.AddEllesmereBeastTrainingOptions then NS.AddEllesmereBeastTrainingOptions(Row) end
    end)
    Append('EllesmereUIQoL','TRACKING CUES',function(Row)
        Pick(LevelingRows,Set('Gathering Tracking Cue'),true)(Row)
    end)
    -- G-NEW-34 (F4.SC-11; N34): the shared sections' one confirmed Reset, alone on the last row. A key set to nil is
    -- re-seeded from its module's own defaults on the next settings read, so these Resets carry no default of their own.
    local function LevelingDefaults(...)
        if not NS.EllesmereLevelingSettings then return end
        local s=NS.EllesmereLevelingSettings()
        for _,k in ipairs({...}) do s[k]=nil end
        if NS.InvalidateSettings then NS.InvalidateSettings('levelingQoL') end
        NS.EllesmereLevelingSettings()
    end
    Append('EllesmereUIUnitFrames','TARGET RANGE FADE',function(Row)
        Pick(LevelingRows,Set('Target Range Fade'),true)(Row)
        if NS.EllesmereLevelingSettings then
            Row(SoloReset('Target Range Fade',function()
                LevelingDefaults('rangeAlpha')
                if NS.LevelingQoL and NS.LevelingQoL.CheckRange then NS.LevelingQoL.CheckRange() end
            end,'Puts Out Of Range Opacity back to its default. Target Range Fade stays on or off.',{'Target Range Fade'}),
                EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
        end
    end)
    -- Target Quest Mark (G-NEW-10, F4.G10), after TARGET RANGE FADE. Builder: CoreTargetQuestMark.lua.
    if NS.AddEllesmereTargetQuestMarkOptions then
        Append('EllesmereUIUnitFrames','TARGET QUEST MARK',function(Row) NS.AddEllesmereTargetQuestMarkOptions(Row) end)
    end
    Append(EUI.GLOBAL_KEY or '_EUIGlobal','MIRROR BARS',function(Row)
        Pick(LevelingRows,Set('Skin Breath And Fatigue Bars','Reset Bar Colors'),true)(Row)
    end,'General')
    Append('EllesmereUIQoL','NEW SPELLS',function(Row)
        if NS.AddEllesmereRankNotifierOptions then NS.AddEllesmereRankNotifierOptions(Row) end
    end)
    Append('EllesmereUIQoL','VENDOR RESTOCK',function(Row)
        if NS.AddEllesmereAmmoBuyOptions and (not NS.EllesmereAmmoBuyAvailable or NS.EllesmereAmmoBuyAvailable()) then NS.AddEllesmereAmmoBuyOptions(Row) end
        if NS.AddEllesmereRestockOptions then NS.AddEllesmereRestockOptions(Row) end
    end)
    Append('EllesmereUIQoL','CLASS CUES',function(Row)
        if NS.AddEllesmereClassCueOptions then NS.AddEllesmereClassCueOptions(Row) end
    end)
    -- Warlock > Pet: Missing / Dead Pet and Pet On Passive (agent M, matrix #20; Health Funnel retired, H-57 A);
    -- WARNINGS leaves them out while this section is on the Warlock row.
    Append('EllesmereUIQoL','PET WARNINGS',function(Row)
        if NS.AddEllesmereWarlockPetWarningRows then NS.AddEllesmereWarlockPetWarningRows(Row) end
    end)
    Append('EllesmereUIUnitFrames','CLASS SUPPLIES',function(Row)
        if NS.AddEllesmereClassStockOptions then NS.AddEllesmereClassStockOptions(Row) end
    end)
    Append('EllesmereUIQoL','TRAINING',function(Row)
        if NS.AddEllesmereAutoTrainOptions then NS.AddEllesmereAutoTrainOptions(Row) end
        if NS.AddEllesmereTalentPlannerOptions then NS.AddEllesmereTalentPlannerOptions(Row) end
        -- Restores the two Auto Train cog switches only. Keep At Least stays: a section Reset never widens what an
        -- automatic action does by itself (lead verification, G34R-9); so do the switches and the talent plan.
        if NS.AddEllesmereAutoTrainOptions and NS.EllesmereAutoTrainSettings then
            Row(SoloReset('Training',function()
                local s=NS.EllesmereAutoTrainSettings()
                s.professions,s.weaponMasters=nil,nil
                NS.EllesmereAutoTrainSettings()
                if NS.SyncEllesmereAutoTrain then NS.SyncEllesmereAutoTrain() end
            end,'Turns Profession Trainers Too and Weapon Masters Too back off. Auto Train, Keep At Least, Open Trainer From Conversation, Learn Planned Talents and your talent plan stay.',
                {'Auto Train','Keep At Least (Gold)','Open Trainer From Conversation','Learn Planned Talents'}),
                EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
        end
    end)
    Append('EllesmereUIQoL','LEVELING HELPERS',function(Row)
        Pick(LevelingRows,MOVED_LEVELING,false)(Row)
        -- Junk Items (G-NEW-42B, F4.G42B): a link row to Ellesmere's own Junk Items section (Forever Essentials >
        -- General); no setting. Nil while Forever Essentials is not loaded: the row is then absent (SR-37B-2).
        local junk=NS.EllesmereNativeLink and NS.EllesmereNativeLink('Junk Items','EllesmereUIForeverEssentials','General','JUNK ITEMS',
            'Enable Junk Items Window','Ellesmere lists your cheapest junk; Ctrl + Left Click deletes it.')
        if junk then Row(junk,NS.EllesmereKitBlank and NS.EllesmereKitBlank() or EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}) end
        -- Shown with Loot Left Behind From (G34R-2): while Loot Left Behind is off the section holds only switches.
        if NS.EllesmereLevelingSettings then
            local reset=SoloReset('Leveling Helpers',function()
                LevelingDefaults('lootQuality')
                if NS.SyncEllesmereLeveling then NS.SyncEllesmereLeveling() end
            end,'Puts Loot Left Behind From back to Uncommon. Loot Left Behind and Close Bags Opened By NPCs stay on or off.',
                {'Loot Left Behind','Close Bags Opened By NPCs'})
            reset.dependsOn='Loot Left Behind'
            Row(reset,EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
        end
    end)
    -- Loot Left Behind Window (G-NEW-8, F4.G8). Builder: CoreLootReminder.lua.
    Append('EllesmereUIQoL','LOOT WINDOW',function(Row)
        if NS.AddEllesmereLootWindowOptions then NS.AddEllesmereLootWindowOptions(Row) end
    end)
    -- Loot Highlights (G-NEW-38, F4.G38), after LOOT WINDOW. Builder: CoreLootHighlights.lua.
    Append('EllesmereUIQoL','LOOT HIGHLIGHTS',function(Row)
        if NS.AddEllesmereLootHighlightsOptions then NS.AddEllesmereLootHighlightsOptions(Row) end
    end)
    -- Profession Cap Cue (G-NEW-11, F4.G11), before RESURRECTION. Builder: CoreProfessionCues.lua.
    Append('EllesmereUIQoL','PROFESSIONS',function(Row)
        if NS.AddEllesmereProfessionCapOptions then NS.AddEllesmereProfessionCapOptions(Row) end
    end)
    -- Weapon Skill Cue (G-NEW-21, F8.G21), after PROFESSIONS. Builder: CoreProfessionCues.lua.
    Append('EllesmereUIQoL','WEAPON SKILL',function(Row)
        if NS.AddEllesmereWeaponSkillCueOptions then NS.AddEllesmereWeaponSkillCueOptions(Row) end
    end)
    -- Reputation Follows (G-NEW-40, F4.G40), after WEAPON SKILL. Builder: CoreRepFollow.lua.
    Append('EllesmereUIQoL','REPUTATION FOLLOWS',function(Row)
        if NS.AddEllesmereRepFollowOptions then NS.AddEllesmereRepFollowOptions(Row) end
    end)
    -- Resurrection helpers (G-NEW-3, F4.G3), last on Leveling. Builder: CoreResurrection.lua.
    Append('EllesmereUIQoL','RESURRECTION',function(Row)
        if NS.AddEllesmereResurrectionOptions then NS.AddEllesmereResurrectionOptions(Row) end
    end)
    Append('EllesmereUICooldownManager','COOLDOWN KEY LABELS',function(Row)
        if NS.AddEllesmereCdmLabelOptions then NS.AddEllesmereCdmLabelOptions(Row) end
    end)
    -- Shared Cooldown Split (G-NEW-17, F4.G17), after COOLDOWN KEY LABELS; empty (no section) for a class without
    -- shared-cooldown groups. Builder: CoreSharedCooldownSplit.lua.
    Append('EllesmereUICooldownManager','SHARED COOLDOWNS',function(Row)
        if NS.AddEllesmereSharedCooldownOptions then NS.AddEllesmereSharedCooldownOptions(Row) end
    end)
    Append('EllesmereUIQoL',ClassTitle('HUNTER COLORS'),function(Row)
        -- Plan section 5: the identity colours used by range, swing, cast and cue text. The warning
        -- colors (danger, caution) have one home: WARNING LANES (options review 3: two rows edited one token).
        local function Swatch(key,text,tip)
            return {type='colorpicker',text=text,hasAlpha=false,tooltip=tip,
                getValue=function() local c=NS.Colours and NS.Colours[key] or {1,1,1};return c[1],c[2],c[3],1 end,
                setValue=function(r,g,b)
                    if type(r)~='number' or type(g)~='number' or type(b)~='number' then return end
                    FHKEllesmereDB.hunterColors=type(FHKEllesmereDB.hunterColors)=='table' and FHKEllesmereDB.hunterColors or {}
                    FHKEllesmereDB.hunterColors[key]={r,g,b}
                    if NS.ApplyEllesmereHunterColours then NS.ApplyEllesmereHunterColours() end
                end}
        end
        local function Spec(key,text,tip) local c=Swatch(key,text,tip);return {tooltip=text..': '..tip,hasAlpha=false,getValue=c.getValue,setValue=c.setValue} end
        local hunter=PlayerClass()==nil or PlayerClass()=='HUNTER'
        -- One row of swatches, the native multiSwatch (Ellesmere's row tools).
        Row({type='multiSwatch',text='Range And Attack Colors',tooltip='Shooting, melee, cast and retry: rings, bars, icons and cue text. Bars use a deeper shade. Unset colors keep the Forever palette.',
            -- Shooting and Retry are Auto Shot colors: hunters only (review R3-2).
            swatches=hunter and {Spec('shoot','Shooting','in shooting range, Auto Shot rings, bars and icons'),Spec('melee','Melee','in melee range, the melee swing and Melee Ready'),
                Spec('cast','Cast','your casts: the cast ring and world cues'),Spec('retry','Retry','Auto Shot retry: ring, icon and cue text')}
                or {Spec('melee','Melee','in melee range and the melee swing'),Spec('cast','Cast','your casts: the cast ring and world cues')}},
            EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
        -- Only this section's own colors: health, happiness, rarity, aggro and warning colors set in
        -- their own sections keep their values (review R3-2). Confirmed, alone on the last row (H-41, N34).
        Row(SoloReset(hunter and 'Hunter Colors' or 'Cue Colors',function()
            local t=FHKEllesmereDB.hunterColors
            if type(t)=='table' then for _,key in ipairs({'shoot','melee','cast','retry'}) do t[key]=nil end end
            if NS.ApplyEllesmereHunterColours then NS.ApplyEllesmereHunterColours() end
        end,'Puts these colors back to the Forever palette.',{}),EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
    end)
    Append('EllesmereUIResourceBars','HUNTER TIMING COMPATIBILITY',function(Row)
        if select(2,UnitClass('player'))=='HUNTER' and NS.AddEllesmereTimingOptions then NS.AddEllesmereTimingOptions(Row) end
    end,'Swing Timer')
    -- Our own swing timers beside Ellesmere's (overlap audit section C), one section per timer,
    -- for every class (agent B, SwingIntegration.lua).
    Append('EllesmereUIResourceBars','SWING TIMERS',function(Row)
        if NS.AddEllesmereSwingLayoutOptions then NS.AddEllesmereSwingLayoutOptions(Row) end
    end,'Swing Timer')
    -- Combined Swing (G-NEW-6, hunters): the Combined Bar's look. Builder: SwingIntegration.lua.
    Append('EllesmereUIResourceBars','COMBINED BAR',function(Row)
        if NS.AddEllesmereCombinedSwingOptions then NS.AddEllesmereCombinedSwingOptions(Row) end
    end,'Swing Timer')
    Append('EllesmereUIResourceBars','MELEE SWING TIMER',function(Row)
        if NS.AddEllesmereSwingTimerOptions then NS.AddEllesmereSwingTimerOptions(Row,'melee') end
    end,'Swing Timer')
    Append('EllesmereUIResourceBars','OFF HAND SWING TIMER',function(Row)
        if NS.AddEllesmereSwingTimerOptions then NS.AddEllesmereSwingTimerOptions(Row,'off') end
    end,'Swing Timer')
    Append('EllesmereUIResourceBars','RANGED SWING TIMER',function(Row)
        if NS.AddEllesmereSwingTimerOptions then NS.AddEllesmereSwingTimerOptions(Row,'ranged') end
    end,'Swing Timer')
    -- The cursor swing rings join the other swing timer additions (player, 2026-10-06: "enhanced
    -- swing timers, cursor swing timers and all of that jazz" in one place). Builder: SwingCursor.lua.
    if NS.AddEllesmereSwingCursorOptions then
        Append('EllesmereUIResourceBars','CURSOR SWING RINGS',function(Row)
            NS.AddEllesmereSwingCursorOptions(Row)
        end,'Swing Timer')
    end
    -- Quick wins (agent F, player-approved 2026-10-06). Each section appears once its builder exists.
    if NS.AddEllesmerePvpTimerOptions then
        Append('EllesmereUIUnitFrames','PVP FLAG TIMER',function(Row) NS.AddEllesmerePvpTimerOptions(Row) end)
    end
    if NS.AddEllesmereNameplateClassIconOptions then
        Append('EllesmereUINameplates','CLASS ICONS',function(Row) NS.AddEllesmereNameplateClassIconOptions(Row) end)
    end
    -- Enemy Abilities (G-NEW-43 Part A, F4.G43): after CLASS ICONS, before HOSTILE PLAYER ALERT. Builder: CoreEnemyAbilities.lua.
    if NS.AddEllesmereEnemyAbilityOptions then
        Append('EllesmereUINameplates','ENEMY ABILITIES',function(Row) NS.AddEllesmereEnemyAbilityOptions(Row) end)
    end
    -- Hostile Player Alert (G-NEW-24, F4.G24): after CLASS ICONS. Builder: CoreHostileAlert.lua.
    if NS.AddEllesmereHostileAlertOptions then
        Append('EllesmereUINameplates','HOSTILE PLAYER ALERT',function(Row) NS.AddEllesmereHostileAlertOptions(Row) end)
    end
    -- Danger Mob Alert (G-NEW-39, F4.G39): right after HOSTILE PLAYER ALERT, before MOB RARITY. Builder: CoreDangerAlert.lua.
    if NS.AddEllesmereDangerAlertOptions then
        Append('EllesmereUINameplates','DANGER MOB ALERT',function(Row) NS.AddEllesmereDangerAlertOptions(Row) end)
    end
    if NS.AddEllesmereAudioDeviceOptions then
        Append(EUI.GLOBAL_KEY or '_EUIGlobal','AUDIO DEVICE',function(Row) NS.AddEllesmereAudioDeviceOptions(Row) end,'General')
    end
    -- Live tab previews ready so far (agent F); round 2 adds the rest per tab.
    -- Agent K's headers draw these two (the Frames one adds the PvP timer below, the plate mock
    -- includes the class icon); the plain ones remain the fallback.
    if NS.BuildEllesmereFramePreview then NS.RegisterEllesmerePagePreview('unitframes','Frame Cues',NS.BuildEllesmereFramePreview)
    elseif NS.BuildEllesmerePvpTimerPreview then NS.RegisterEllesmerePagePreview('unitframes','Frame Cues',NS.BuildEllesmerePvpTimerPreview) end
    if NS.BuildEllesmerePlatePreview then NS.RegisterEllesmerePagePreview('nameplates','Display',NS.BuildEllesmerePlatePreview)
    elseif NS.BuildEllesmereNameplateClassIconPreview then NS.RegisterEllesmerePagePreview('nameplates','Display',NS.BuildEllesmereNameplateClassIconPreview) end
    -- Hunter tabs (G15, agent T): each tab's own live header, the elements as configured.
    if PlayerClass()=='HUNTER' then
        local SBS,tabs=NS.EllesmereSideBySidePreview,CLASS_ROWS.HUNTER
        NS.RegisterEllesmerePagePreview('class',tabs[1][1],SBS({{'Aspects','BuildEllesmereAspectPreview'},{'Range Cues','BuildEllesmereRangeCuePreview'}}))
        NS.RegisterEllesmerePagePreview('class',tabs[2][1],SBS({{'Hunter Cues','BuildEllesmereHunterCuePreview'},{'Next Shot','BuildEllesmereNextShotPreview'}}))
        NS.RegisterEllesmerePagePreview('class',tabs[3][1],SBS({{'Hunter Auras','BuildEllesmereHunterAuraPreview'}}))
    end
    -- Class Kit (class buffs, supplies), Pet (pet auras, target, XP) and the
    -- Warnings lane sample (agent M's builders).
    if NS.BuildEllesmereClassKitPreview and PlayerClass()~='HUNTER' then NS.RegisterEllesmerePagePreview('class','Class Kit',NS.BuildEllesmereClassKitPreview,true) end
    if NS.BuildEllesmerePetPreview and (PlayerClass()=='HUNTER' or PlayerClass()=='WARLOCK') then NS.RegisterEllesmerePagePreview('class','Pet',NS.BuildEllesmerePetPreview,true) end
    if NS.BuildEllesmereWarningsPreview then NS.RegisterEllesmerePagePreview('warnings','Warnings',NS.BuildEllesmereWarningsPreview,true) end
    -- Warnings > Leveling (G-NEW-12, F4.0.UI): one composed header (LevelingQoL.lua); it repaints itself in
    -- place from the page refresh, so it registers without the rebuild flag (LHR3-2).
    if NS.BuildEllesmereLevelingPreview then NS.RegisterEllesmerePagePreview('warnings','Leveling',NS.BuildEllesmereLevelingPreview) end
    RegisterPluginPages()
end
-- Closing the panel turns every preview off (Ellesmere's public hide callback; no hook).
if type(EUI.RegisterOnHide)=='function' then EUI:RegisterOnHide(HidePreviews) end
Install()
