if EUI_CLIENT_BLOCKED then return end
-- Glows on Ellesmere's action buttons by spell (audit A41, 2026-10-07). The reactive glows
-- (HunterCues, ClassCues) and Pet Summon Glow each walked the action bars, read every button's spell
-- and kept their own overlay frames. They share one glow path now (Batch 2b P6): each owner says
-- which spell names it wants lit and with which glow style; one spell -> buttons map and one
-- overlay frame per Ellesmere button serve them all. Public reads only: the action bars'
-- barButtons list and GetActionInfo. No button attribute, size, point or visibility is touched.
-- Nothing is registered and nothing runs until an owner turns on; the map events are subscribed
-- (Bootstrap kit event hub) only while an owner is on.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
local function Plain(v) return not (issecretvalue and issecretvalue(v)) end
local function Number(v) return Plain(v) and type(v)=='number' and v==v end
local function Text(v) return Plain(v) and type(v)=='string' and v~='' end
-- fn(button) for every button of Ellesmere's action bars (read at call time: a reload of the
-- action bars brings new lists).
function NS.EachEllesmereActionButton(fn)
    local ab=NS.EUIModule and NS.EUIModule('EllesmereUIActionBars')
    local bars=ab and ab.barButtons
    if type(bars)~='table' or not Plain(bars) then return end
    for _,list in pairs(bars) do
        if type(list)=='table' then for _,btn in ipairs(list) do if type(btn)=='table' then fn(btn) end end end
    end
end
local function SpellName(id)
    local get=C_Spell and C_Spell.GetSpellName
    if type(get)=='function' then local ok,n=pcall(get,id);if ok and Text(n) then return n end end
end
-- The spell name on a button's action (a macro's spell too); nil when unreadable or secret.
-- A secret subtype is unknown, so nothing is guessed.
function NS.EllesmereButtonSpellName(btn)
    if type(btn)~='table' then return end
    local slot=btn.action
    if not Number(slot) and type(btn.GetAttribute)=='function' then
        local ok,v=pcall(btn.GetAttribute,btn,'action');slot=ok and v or nil
    end
    if not Number(slot) or type(_G.GetActionInfo)~='function' then return end
    local ok,kind,id,sub=pcall(_G.GetActionInfo,slot)
    if not ok or not Plain(kind) or not Plain(id) or not Plain(sub) then return end
    -- F4.BUG-MACROGLOW: a macro that casts a spell comes back ('macro', spellID, 'spell') on this
    -- engine (Blizzard AssistedCombatManager.lua:152-153, :205-208; ActionButton.lua:1038-1043): the
    -- id is the spell, not a macro index. An item macro's id is an item. Any other macro still
    -- gives its id to GetMacroSpell as a macro index (the old path).
    if kind=='macro' and sub=='spell' then kind='spell'
    elseif kind=='macro' and sub=='item' then return
    elseif kind=='macro' then
        local okM,m=false,nil
        if type(_G.GetMacroSpell)=='function' then okM,m=pcall(_G.GetMacroSpell,id) end
        id=okM and Number(m) and m or nil;kind=id and 'spell' or nil
    end
    if kind=='spell' and Number(id) then return SpellName(id) end
end

-------------------------------------------------------------------------------
-- The one glow path.
--   NS.RegisterEllesmereButtonGlow(key, {settings=fn, prefix='reactiveGlow', host=nil|'icon'|'assisted',
--       fallback=true|nil, priority=n, tint=nil|fn})  per owner (the style source, never copied);
--       again to change the host (then SetEllesmereButtonGlow with restyle). tint() -> r, g, b, opacity.
--   NS.SetEllesmereButtonGlow(key, names[, restyle])
--       names: a set (spell name -> true) the owner keeps and reuses; an empty set keeps the owner
--       on with nothing lit; nil turns the owner off. restyle redraws the owner's glows (a style
--       change). Where two owners want one button, the lower priority number draws.
-- fallback: with the style resolving to nothing (Match Action Bars while the action bars' proc
-- glow is off), Ellesmere's default proc look is drawn, as the reactive glows always did.
-- Lit means fhkGlowOn: NS.EllesmereButtonGlowsLit() lists only the overlays with a glow drawn.
-------------------------------------------------------------------------------
local owners,order={}, {}
local wrappers={}   -- Ellesmere button -> our overlay frame (created on its first glow, reused)
local drawn={}      -- button -> owner drawing on it now
local want={}       -- scratch: button -> owner (reused every pass)
local byName,mapDirty={},true
local state={mapBuilds=0,passes=0}
local Apply
local function RebuildMap()
    for _,list in pairs(byName) do for i=#list,1,-1 do list[i]=nil end end
    NS.EachEllesmereActionButton(function(btn)
        local name=NS.EllesmereButtonSpellName(btn)
        if name then local list=byName[name];if not list then list={};byName[name]=list end;list[#list+1]=btn end
    end)
    mapDirty=false
    state.mapBuilds=state.mapBuilds+1
end
local function Size(btn)
    local okW,w=pcall(btn.GetWidth,btn)
    local okH,h=pcall(btn.GetHeight,btn)
    return okW and Number(w) and w>0 and w or 45,okH and Number(h) and h>0 and h or 45
end
-- The 'assisted' host (G-NEW-22 s3.2, G22R-4/5): Blizzard's shared assisted-highlight template
-- (ActionButtonComponentTemplate.xml:67-86, the retail suggestion ring) on our overlay, one per
-- button, made on its first use and then only shown or hidden with its flipbook played or stopped:
-- nothing is made or allocated per pick. Only where the client has the template's atlas
-- (C_Texture.GetAtlasInfo, documented); otherwise an owner asking for it gets its Ellesmere glow.
local ATLAS='rotationhelper_ants_flipbook'
local assistedOK
function NS.EllesmereAssistedHighlightAvailable()
    if assistedOK==nil then
        local get=C_Texture and C_Texture.GetAtlasInfo
        local ok,info=false,nil
        if type(get)=='function' then ok,info=pcall(get,ATLAS) end
        assistedOK=ok and Plain(info) and type(info)=='table' or false
    end
    return assistedOK
end
local function Assisted(w,width,height)
    local hf=w.fhkAssisted
    if hf==nil then
        local ok,f=pcall(CreateFrame,'Frame',nil,w,'ActionBarButtonAssistedCombatHighlightTemplate')
        hf=ok and type(f)=='table' and f.Flipbook and f or false
        w.fhkAssisted=hf
    end
    if not hf then return nil end
    hf:ClearAllPoints();hf:SetPoint('CENTER',w,'CENTER',0,0);hf:SetSize(width,height)
    hf.Flipbook:SetSize(width*66/45,height*66/45) -- the template's own ring to button ratio
    return hf
end
-- An owner's tint: r, g, b and an opacity (the opacity also applies to its Ellesmere glow).
local function Tint(o)
    if type(o.tint)~='function' then return 1,1,1,1 end
    local r,g,b,a=o.tint()
    if not (Number(r) and Number(g) and Number(b)) then r,g,b=1,1,1 end
    return r,g,b,Number(a) and a>=0 and a<=1 and a or 1
end
local function Start(btn,o)
    local w=wrappers[btn]
    if not w then
        w=CreateFrame('Frame',nil,btn);w:SetAllPoints(btn)
        if w.EnableMouse then w:EnableMouse(false) end
        wrappers[btn]=w
    end
    if w.SetFrameLevel and type(btn.GetFrameLevel)=='function' then
        local ok,level=pcall(btn.GetFrameLevel,btn)
        w:SetFrameLevel((ok and Number(level) and level or 1)+10)
    end
    local width,height=Size(btn)
    local r,g,b,a=Tint(o)
    if o.host=='assisted' and NS.EllesmereAssistedHighlightAvailable() then
        local hf=Assisted(w,width,height)
        if hf then
            w:Show();w:SetAlpha(a)
            hf.Flipbook:SetVertexColor(r,g,b)
            hf:Show();if hf.Flipbook.Anim then hf.Flipbook.Anim:Play() end
            w.fhkGlowOn=true
            return
        end
    end
    local G=EUI.Glows
    if type(G)=='table' and type(G.StopAllGlows)=='function' then pcall(G.StopAllGlows,w) end
    w:Show();w:SetAlpha(a)
    local host=o.host~='assisted' and o.host or nil
    local on=NS.ApplyEllesmereGlow and NS.ApplyEllesmereGlow(w,o.settings(),o.prefix,width,height,true,host) or false
    if not on and o.fallback and type(G)=='table' and type(G.StartGlow)=='function' then
        on=(pcall(G.StartGlow,w,6,width,1,.788,.137,nil,height)) -- Ellesmere's default proc look
    end
    w.fhkGlowOn=on or nil
end
local function Stop(btn,o)
    local w=wrappers[btn]
    if not w then return end
    local hf=w.fhkAssisted
    if hf and hf:IsShown() then
        if hf.Flipbook.Anim then hf.Flipbook.Anim:Stop() end
        hf:Hide()
        if o.host=='assisted' then w.fhkGlowOn=nil;w:Hide();return end
    end
    if NS.ApplyEllesmereGlow then NS.ApplyEllesmereGlow(w,o.settings(),o.prefix,1,1,false,o.host~='assisted' and o.host or nil) end
    local G=EUI.Glows
    if type(G)=='table' and type(G.StopAllGlows)=='function' then pcall(G.StopAllGlows,w) end
    w.fhkGlowOn=nil
    w:Hide()
end
-- The map events, only while an owner is on. A burst (a page change sends one per slot) is one pass.
local MAP_EVENTS={'ACTIONBAR_SLOT_CHANGED','ACTIONBAR_PAGE_CHANGED','UPDATE_BONUS_ACTIONBAR','UPDATE_SHAPESHIFT_FORM','SPELLS_CHANGED','PLAYER_ENTERING_WORLD'}
local KEY='buttonGlow'
local watching,queued=false,false
local function Flush() queued=false;Apply() end
local function OnMap()
    mapDirty=true
    if queued then return end
    queued=true
    if C_Timer and C_Timer.After then C_Timer.After(0,Flush) else Flush() end
end
local function Watch(on)
    if on==watching then return end
    watching=on
    for _,event in ipairs(MAP_EVENTS) do
        if on then NS.On(event,KEY,OnMap) else NS.Off(event,KEY) end
    end
    -- Unwatched, the bars may change unseen: the next owner to turn on rebuilds the map.
    if not on then mapDirty=true end
end
Apply=function()
    state.passes=state.passes+1
    for k in pairs(want) do want[k]=nil end
    local active,anyNames=false,false
    for i=1,#order do
        local o=owners[order[i]]
        if o.names then
            active=true
            if next(o.names) then
                anyNames=true
                if mapDirty then RebuildMap() end
                for name in pairs(o.names) do
                    local list=byName[name]
                    if list then for _,btn in ipairs(list) do if not want[btn] then want[btn]=o end end end
                end
            end
        end
    end
    for btn,o in pairs(drawn) do if want[btn]~=o then Stop(btn,o);drawn[btn]=nil end end
    for btn,o in pairs(want) do if drawn[btn]~=o then Start(btn,o);drawn[btn]=o end end
    Watch(active)
    return anyNames
end
local function ByPriority(a,b)
    local pa,pb=owners[a].priority,owners[b].priority
    if pa~=pb then return pa<pb end
    return a<b
end
function NS.RegisterEllesmereButtonGlow(key,style)
    if type(key)~='string' or type(style)~='table' or type(style.settings)~='function' or type(style.prefix)~='string' then return false end
    local o=owners[key]
    if not o then
        o={key=key};owners[key]=o;order[#order+1]=key
    end
    o.settings,o.prefix,o.host,o.fallback=style.settings,style.prefix,style.host,style.fallback==true
    o.tint=type(style.tint)=='function' and style.tint or nil
    o.priority=Number(style.priority) and style.priority or 50
    table.sort(order,ByPriority)
    return true
end
function NS.SetEllesmereButtonGlow(key,names,restyle)
    local o=owners[key]
    if not o then return false end
    o.names=type(names)=='table' and names or nil
    if restyle then
        for btn,d in pairs(drawn) do if d==o then Stop(btn,o);drawn[btn]=nil end end
    end
    return Apply()
end
-- Tests and diagnostics: the overlay frames (button -> frame), who draws where, the map builds.
function NS.EllesmereButtonGlowState()
    state.wrappers,state.drawn,state.watching,state.mapDirty=wrappers,drawn,watching,mapDirty
    return state
end
function NS.EllesmereButtonGlowWrappers() return wrappers end
-- Lit overlays only (button -> overlay with fhkGlowOn), refilled into one reused table per call:
-- diagnostics and tests, never a hot path.
local lit={}
function NS.EllesmereButtonGlowsLit()
    for k in pairs(lit) do lit[k]=nil end
    for btn,w in pairs(wrappers) do if w.fhkGlowOn then lit[btn]=w end end
    return lit
end
function NS.EllesmereButtonsForSpell(name)
    if mapDirty then RebuildMap() end
    return byName[name]
end
