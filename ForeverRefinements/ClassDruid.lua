if EUI_CLIENT_BLOCKED then return end
-- Druid only (F8.DRU1, scopes/DRU-NEW-1-banked-cat-energy.md; AGENTS.md P8: "class specific files should be class
-- specific"). Banked Cat Energy: Forever's Furor (17056, Restoration tier 1, 5 ranks; client tables 1.60.1.70291,
-- reference use) gives back, on entering Cat Form, 20r% of the energy you left Cat with plus 2r energy per second
-- spent outside Cat, up to 20r; Bear and Dire Bear Form forfeit it and halt it (foreverdb.net, build 70338). So the
-- time part is full 10 s after you leave Cat (or Bear) at every rank. A thin bar under Ellesmere's power bar fills
-- over those 10 s while you are out of Cat Form; at full its right edge lights in the full color. It shows the
-- guaranteed time part only (Route B): energy is ContextuallySecret on 70338 (probe P-SD-1, kit B7), so the energy
-- you left with is never read. Show Number puts the time part's energy (+N) on the bar when the Furor rank is known.
-- Furor learned: its Traits rank (DRU1R-4); IsSpellKnown only when the tree is unreadable. Its own settings key
-- (furorBank), look rows and Reset (DRU1R-1), colors furorBank / furorBankFull in Hunter Colors. In Bear Form (Show
-- In Bear Form) the empty bar sits above the power bar, clear of Ellesmere's Mana Bar while Shapeshifted (DRU1R-3).
-- It plugs into the class cue engine (ClassCues.lua, C.RegisterFeature): no event, frame or job while off. Movable
-- in Unlock Mode (public RegisterUnlockElements). Other classes load nothing.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
local C=NS and NS.ClassCues
if not EUI or not C or not C.RegisterFeature then return end
do
    local ok,_,class=pcall(UnitClass,'player')
    if ok and type(class)=='string' and class~='DRUID' then return end
end
local K=C.kit
local Read,Number,Table,Now,Known,SpellName=K.Read,K.Number,K.Table,K.Now,K.Known,K.SpellName
local NAME='Banked Cat Energy'
local KEY='furorBank'
local JOB='furorBank.fill'
local FUROR=17056
local FILL_TIME=10
-- Cat Form 768, Bear Form 5487, Dire Bear Form 9634 (rank 1 spell of each form; matched by name too).
local FORM_SPELL={[768]='cat',[5487]='bear',[9634]='bear'}
-- Seeds while Bootstrap.lua has no token of these names: WoW's energy yellow (PowerBarColor ENERGY, as
-- Ellesmere's default power colours) for the fill, the caution gold for the full edge.
local SEED={furorBank={1,.96,.41},furorBankFull={1,.82,0}}
local DEFAULTS={enabled=false,bear=false,width=120,height=6,number=false}
local LIMITS={width={40,300},height={2,20}}
local POINTS={CENTER=true,TOP=true,BOTTOM=true,LEFT=true,RIGHT=true,TOPLEFT=true,TOPRIGHT=true,BOTTOMLEFT=true,BOTTOMRIGHT=true}
local function ValidPosition(p)
    return type(p)=='table' and not NS.IsSecret(p) and POINTS[p.point] and POINTS[p.relPoint] and Number(p.x) and Number(p.y) and true or false
end
local function Validate(t)
    for _,k in ipairs({'enabled','bear','number'}) do
        local v=rawget(t,k)
        if v~=nil and (NS.IsSecret(v) or type(v)~='boolean') then t[k]=nil end
    end
    for k,l in pairs(LIMITS) do
        local v=rawget(t,k)
        if v~=nil and not (Number(v) and v>=l[1] and v<=l[2]) then t[k]=nil end
    end
    if rawget(t,'position')~=nil and not ValidPosition(t.position) then t.position=nil end
end
-- Reading never creates the profile table (zero cost while off); create=true for a setter.
local function Settings(create)
    if not create then
        local db=_G.FHKEllesmereDB
        if type(db)~='table' or type(db[KEY])~='table' then return DEFAULTS end
    end
    return NS.Settings(KEY,DEFAULTS,Validate)
end
local function Token(name)
    local saved=type(_G.FHKEllesmereDB)=='table' and _G.FHKEllesmereDB.hunterColors
    local own=type(saved)=='table' and saved[name]
    if type(own)=='table' and Number(own[1]) and Number(own[2]) and Number(own[3]) then return own end
    local c=NS.Colours and NS.Colours[name]
    if type(c)=='table' and Number(c[1]) and Number(c[2]) and Number(c[3]) then return c end
    return SEED[name]
end

-- The form: 'cat', 'bear', 'other' (caster and every other form), or nil when unreadable. GetShapeshiftForm and
-- GetShapeshiftFormInfo (4th return: the spell) are not in the generated docs; Forever's FrameXML uses both
-- (Camelot/PaperDollFrameStats.lua, Shared/StanceBar.lua). GetShapeshiftFormID is not used.
local formByName={}
local function RefreshNames()
    for k in pairs(formByName) do formByName[k]=nil end
    for id,kind in pairs(FORM_SPELL) do local n=SpellName(id);if n then formByName[n]=kind end end
end
local function ReadForm()
    local i=Read(_G.GetShapeshiftForm)
    if not Number(i) then return nil end
    if i<1 then return 'other' end
    local _,_,_,spell=Read(_G.GetShapeshiftFormInfo,i)
    if not Number(spell) then return nil end
    local kind=FORM_SPELL[spell]
    if not kind then local n=SpellName(spell);kind=n and formByName[n] end
    return kind or 'other'
end

-- Furor's rank from the Traits tree (C_ClassTalents / C_Traits, documented; as TalentPlanner.lua): a number,
-- or nil when the tree is unreadable or has no Furor node. The node is remembered after the first walk.
local furorNode
local function TreeRank()
    local CT,T=C_ClassTalents,C_Traits
    if type(CT)~='table' or type(T)~='table' then return nil end
    local config=Read(CT.GetActiveConfigID)
    if not Number(config) then return nil end
    if furorNode then
        local n=Read(T.GetNodeInfo,config,furorNode)
        if Table(n) and Number(n.activeRank) then return n.activeRank end
        furorNode=nil
    end
    local info=Read(T.GetConfigInfo,config)
    if not (Table(info) and Table(info.treeIDs)) then return nil end
    local furorName=SpellName(FUROR)
    for _,tree in ipairs(info.treeIDs) do
        local ids=Read(T.GetTreeNodes,tree)
        if Table(ids) then for _,nodeID in ipairs(ids) do
            local n=Read(T.GetNodeInfo,config,nodeID)
            if Table(n) and Table(n.entryIDs) then for _,entryID in ipairs(n.entryIDs) do
                local e=Read(T.GetEntryInfo,config,entryID)
                local d=Table(e) and Number(e.definitionID) and Read(T.GetDefinitionInfo,e.definitionID)
                local spell=Table(d) and Number(d.spellID) and d.spellID or nil
                if spell and (spell==FUROR or (furorName and SpellName(spell)==furorName)) then
                    furorNode=nodeID
                    return Number(n.activeRank) and n.activeRank or nil
                end
            end end
        end end
    end
    return nil
end

-- State (never saved).
local active=false
local form=nil                 -- the last readable form
local since=nil                -- when the fill started (a Cat or Bear exit seen this session)
local rank,learned=nil,false   -- Furor's tree rank (nil unknown) and whether it is learned
local rankDirty=true
local preview={on=false,token=0,at=0}
local bar
local state={form=nil,rank=nil,learned=false,frac=nil,shown=false,full=false,amount=nil,filling=false}
local shownAmount=-1 -- the number on the bar (-1: repaint the text at the next paint)

local function RefreshRank()
    rankDirty=false
    rank=TreeRank()
    if rank~=nil then learned=rank>0 else learned=Known(FUROR)==true end
end

local function Position()
    if not bar then return end
    local p=Settings().position
    bar:ClearAllPoints()
    local power=_G.ERB_PrimaryBar
    if ValidPosition(p) then bar:SetPoint(p.point,UIParent,p.relPoint,p.x,p.y)
    elseif Table(power) and type(power.GetWidth)=='function' then
        -- In Bear Form Ellesmere's Mana Bar while Shapeshifted may sit under the power bar: go above it there.
        if form=='bear' and not preview.on then bar:SetPoint('BOTTOM',power,'TOP',0,3)
        else bar:SetPoint('TOP',power,'BOTTOM',0,-3) end
    else bar:SetPoint('CENTER',UIParent,'CENTER',0,-214) end
    bar.fhkAt=form
end
local function LookDefaults() return {borderSize=0,bgColor={r=.07,g=.08,b=.11},bgAlpha=.8} end
local function Layout()
    if not bar then return end
    local s=Settings()
    bar:SetSize(s.width,s.height)
    local st=NS.EllesmereBarStyle and NS.EllesmereBarStyle(s,LookDefaults())
    if st and NS.ApplyEllesmereBarStyle then NS.ApplyEllesmereBarStyle(bar,st,{bg=bar.bg,border=bar.border}) end
    bar.edge:SetSize(3,s.height+4)
    shownAmount=-1
    Position()
end
local function Build()
    if bar then return end
    bar=CreateFrame('StatusBar','FHKEllesmereFurorBank',UIParent)
    bar:SetFrameStrata('MEDIUM')
    bar:SetStatusBarTexture('Interface\\Buttons\\WHITE8X8')
    bar:SetMinMaxValues(0,1);bar:SetValue(0)
    bar.bg=bar:CreateTexture(nil,'BACKGROUND');bar.bg:SetAllPoints(bar);bar.bg:SetColorTexture(.07,.08,.11,.8)
    bar.border=EUI.MakeBorder and Read(EUI.MakeBorder,bar,0,0,0,1) or nil
    -- The full edge: a short cap on the bar's right end (state on the edge, not the fill; DRU1R-2).
    bar.edge=bar:CreateTexture(nil,'OVERLAY');bar.edge:SetColorTexture(1,1,1,1);bar.edge:SetPoint('CENTER',bar,'RIGHT',0,0);bar.edge:Hide()
    bar.text=bar:CreateFontString(nil,'OVERLAY')
    bar.text:SetPoint('CENTER',bar,'CENTER',0,0)
    local path=Read(EUI.GetFontPath,'extras')
    bar.text:SetFont(type(path)=='string' and path or 'Fonts\\FRIZQT__.TTF',10,'OUTLINE')
    bar:Hide()
    if EUI.MakeUnlockElement and EUI.RegisterUnlockElements then
        EUI:RegisterUnlockElements({EUI.MakeUnlockElement({key='FHKEllesmereFurorBank',label=NAME,group='Resource & Cast Bars',order=533,noResize=true,
            getFrame=function() return bar end,getSize=function() return bar:GetWidth(),bar:GetHeight() end,
            isHidden=function() return not active end,
            savePos=function(_,point,relPoint,x,y)
                local p={point=point,relPoint=relPoint,x=x,y=y}
                if ValidPosition(p) then Settings(true).position=p;Position() end
            end,
            loadPos=function() return Settings().position end,
            clearPos=function() Settings(true).position=nil;Position() end,applyPos=Position})},'ForeverRefinements')
    end
    Layout()
end

-- What the bar shows now: frac (0-1) and whether it is in Bear (empty, halted), or nil (hidden).
local function Want(now)
    if preview.on then return math.min(1,(now-preview.at)/FILL_TIME),false end
    if not (active and learned) then return nil end
    if form=='cat' or form==nil then return nil end
    if form=='bear' then if Settings().bear then return 0,true end;return nil end
    if not since then return nil end
    return math.min(1,(now-since)/FILL_TIME),false
end
local Paint
local function Tick() Paint() end
Paint=function()
    local now=Now()
    local frac,bear=Want(now)
    state.frac,state.shown=frac,frac~=nil
    if frac==nil then
        NS.Driver(JOB,nil)
        if bar then bar:Hide() end
        state.full,state.filling,state.amount=false,false,nil
        return
    end
    Build()
    if bar.fhkAt~=form then Position() end
    local s=Settings()
    local c=Token('furorBank')
    bar:SetStatusBarColor(c[1],c[2],c[3],bear and .4 or 1)
    bar:SetValue(frac)
    local full=frac>=1 and not bear
    if full then local e=Token('furorBankFull');bar.edge:SetVertexColor(e[1],e[2],e[3],1);bar.edge:Show() else bar.edge:Hide() end
    -- Show Number: the time part's energy, 2r per second up to 20r, only with a known rank.
    local amount=nil
    if s.number and Number(rank) and rank>0 and not bear then amount=math.min(20*rank,math.floor(2*rank*frac*FILL_TIME+1e-6)) end
    if amount~=shownAmount then
        shownAmount=amount
        if amount then bar.text:SetText('+'..amount);bar.text:Show() else bar.text:SetText('');bar.text:Hide() end
    end
    bar:Show()
    state.full,state.amount=full,amount
    -- Only a filling bar needs a timer: one shared 0.1 s job, removed at full.
    local filling=frac<1 and not bear
    state.filling=filling
    if filling then if not NS.DriverHas(JOB) then NS.Driver(JOB,Tick,.1) end else NS.Driver(JOB,nil) end
end

local function OnForm()
    local new=ReadForm()
    if new==nil then return end -- unreadable: keep the last state
    local old=form
    form=new
    -- Leaving Cat or Bear starts the fill; Bear forfeits and halts it; entering Cat spends it.
    if new=='other' and (old=='cat' or old=='bear') then since=Now()
    elseif new~='other' then since=nil end
end

local function EndPreview()
    if not preview.on then return end
    preview.on=false;preview.token=preview.token+1
    if bar then bar.fhkAt=nil end -- re-anchor for the live form
    Paint()
end

C.RegisterFeature({name=KEY,lanes={},marks={form=true},
    Wanted=function(_,cls) return cls=='DRUID' and Settings().enabled==true end,
    Events=function(E) E('UPDATE_SHAPESHIFT_FORM','SPELLS_CHANGED','TRAIT_CONFIG_UPDATED') end,
    Sync=function(on)
        local was=active
        active=on==true
        if preview.on then preview.on=false;preview.token=preview.token+1 end
        if active then
            RefreshNames();rankDirty=true
            if not was then form=ReadForm();since=nil end
            if bar then Layout() end
        else form,since=nil,nil end
        Paint()
    end,
    Check=function() if rankDirty then RefreshRank() end;Paint() end,
    OnForm=function() if active then OnForm() end end,
    OnSpells=function() rankDirty=true;RefreshNames() end,
    State=function(t)
        state.form,state.rank,state.learned,state.active=form,rank,learned,active
        state.job=NS.DriverHas(JOB)
        t.furorBank=state
    end})
NS.BankedCatEnergy={Settings=Settings,Token=Token,ReadForm=ReadForm,TreeRank=TreeRank,
    State=function() state.form,state.rank,state.learned,state.active,state.job=form,rank,learned,active,NS.DriverHas(JOB);return state end,
    Frame=function() return bar end}

-- The eye: a 10 s fill from empty, wherever you are, then the live state.
local function Preview()
    preview.on=true;preview.at=Now();preview.token=preview.token+1
    local token=preview.token
    Build();Position();Paint()
    K.After(FILL_TIME+.5,function() if token==preview.token then EndPreview() end end)
end

-- Druid > Class Kit > BANKED CAT ENERGY: Banked Cat Energy | Show In Bear Form; the bar look rows; Reset.
function NS.AddEllesmereFurorBankOptions(Row)
    local blank=EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}
    local class=C.Class and C.Class()
    if class~=nil and class~='DRUID' then return end
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then
        Row({type='label',text=NAME},{type='label',text='Show In Bear Form'})
        Row({type='label',text='Banked Energy Border Style'},{type='label',text='Banked Energy Border Size'})
        Row({type='label',text=''},{type='label',text='Banked Energy Background Opacity %'})
        Row({type='label',text='Banked Energy Bar Texture'},{type='label',text=''})
        Row({type='label',text='Reset '..NAME},{type='label',text=''})
        return
    end
    local function Off() return Settings().enabled~=true end
    local function Sync() if NS.SyncEllesmereClassCues then NS.SyncEllesmereClassCues() end end
    local function Put(k,v) Settings(true)[k]=v;Sync() end
    local function Restyle() if bar then Layout() end;Paint() end
    local function Swatch(token,tip)
        local sw=NS.EllesmereColorSwatch and NS.EllesmereColorSwatch(token,tip)
        if not sw then return nil end
        local set=sw.setValue
        sw.getValue=function() local c=Token(token);return c[1],c[2],c[3],1 end
        sw.setValue=function(...) set(...);Paint() end
        sw.disabled=Off;sw.disabledTooltip=NAME
        return sw
    end
    local master={type='toggle',text=NAME,
        tooltip='Out of Cat Form: a bar under your power bar fills over 10 seconds, the energy Furor banks for your next Cat Form (it is full 10 seconds after you leave Cat at every rank; Bear Form spends it). It shows the time part only, so you get at least this much. Needs Furor.',
        getValue=function() return Settings().enabled==true end,setValue=function(v) Put('enabled',v==true) end}
    master.swatches={Swatch('furorBank','Banked Energy Color'),Swatch('furorBankFull','Full Edge Color')}
    master.cog={title=NAME,disabled=Off,disabledTooltip=NAME,rows={
        {type='slider',label='Bar Width',min=LIMITS.width[1],max=LIMITS.width[2],step=1,tooltip='Width of the bar, in pixels.',get=function() return Settings().width end,
            set=function(v) if Number(v) and v>=LIMITS.width[1] and v<=LIMITS.width[2] then Put('width',math.floor(v+.5)) end end},
        {type='slider',label='Bar Height',min=LIMITS.height[1],max=LIMITS.height[2],step=1,tooltip='Height of the bar, in pixels.',get=function() return Settings().height end,
            set=function(v) if Number(v) and v>=LIMITS.height[1] and v<=LIMITS.height[2] then Put('height',math.floor(v+.5)) end end},
        {type='toggle',label='Show Number',tooltip='Shows the banked energy (+40) on the bar once your Furor rank is known.',
            get=function() return Settings().number==true end,set=function(v) Put('number',v==true) end}}}
    master.preview={tip='Preview a 10 second fill',duration=FILL_TIME,disabled=Off,disabledTooltip=NAME,show=Preview,hide=EndPreview}
    local bear={type='toggle',text='Show In Bear Form',disabled=Off,disabledTooltip=NAME,
        tooltip='In Bear Form the bar stays on screen, empty and dimmed above your power bar, so you can see the bank is spent.',
        getValue=function() return Settings().bear==true end,setValue=function(v) Put('bear',v==true) end}
    Row(master,bear)
    if NS.EllesmereBarStyleRows then
        local live=setmetatable({},{__index=function(_,k) return LookDefaults()[k] end})
        NS.EllesmereBarStyleRows(Row,'Banked Energy',function() return Settings(true) end,Restyle,{defaults=live,fill=false,smooth=false,disabled=Off,why=NAME})
    end
    local function Reset()
        local s=Settings(true)
        for k in pairs(s) do if k~='enabled' and k~='bear' then s[k]=nil end end
        local saved=type(_G.FHKEllesmereDB)=='table' and _G.FHKEllesmereDB.hunterColors
        if type(saved)=='table' then saved.furorBank=nil;saved.furorBankFull=nil end
        if NS.InvalidateSettings then NS.InvalidateSettings(KEY) end
        if bar then Layout() end
        Sync()
    end
    local tip='Restores the bar size, number, look, colors and position. Whether it is on, and in Bear Form, stays as it is.'
    local reset=NS.EllesmereSectionReset and NS.EllesmereSectionReset(NAME,Reset,tip,{NAME,'Show In Bear Form'})
        or {type='button',text='Reset '..NAME,tooltip=tip,onClick=Reset}
    Row(reset,blank)
end
