if EUI_CLIENT_BLOCKED then return end
-- AudioDeviceBroker (forum quick win, player 2026-10-06). Owned by agent F (AGENT_BRIEF_POLISH.md).
-- Audio Output Device on a data bar, display only. Ellesmere's Audio block covers volumes and
-- mutes; this adds the game's current sound output device as a LibDataBroker data source, which
-- the player puts on a bar with Ellesmere's own Broker block (Data Bars, block type Broker, source
-- "Forever Audio Device"). Ellesmere bundles LibDataBroker-1.1 (EllesmereUI.toc) and its Broker
-- block (EllesmereUIDataBars/Blocks/LDB.lua) reads text, label, icon and OnTooltipShow. No click
-- action: switching devices stays with the game's Audio options (and Leatrix Plus' device sync).
-- Forever API (wow-ui-source, branch forever, Blizzard_SettingsDefinitions_Shared/Audio.lua):
-- Sound_GameSystem_GetNumOutputDrivers(), Sound_GameSystem_GetOutputDriverNameByIndex(index)
-- (0-based) and the CVar Sound_OutputDriverIndex; CVAR_UPDATE (ConsoleDocumentation.lua) says
-- when it changes. Unreadable values show nothing.
-- Plugin rules: a public library object, never an Ellesmere hook. Off: no events; the data
-- object is created only when first turned on (LibDataBroker cannot remove one, so after turning
-- it off its text is empty until /reload).
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
local A={}
NS.AudioDeviceBroker=A
local SOURCE='Forever Audio Device'
local ICON='Interface\\Common\\VoiceChat-Speaker'
local CVAR='Sound_OutputDriverIndex'
local NAMES={short='Short Name',full='Full Name'}
local NAME_ORDER={'short','full'}
local DEFAULTS={enabled=false,nameStyle='short'}
A.SOURCE,A.DEFAULTS=SOURCE,DEFAULTS
local function Plain(v) return not (issecretvalue and issecretvalue(v)) end
local function Read(fn,...)
    if type(fn)~='function' then return end
    local ok,a,b=pcall(fn,...)
    if ok then return a,b end
end
function NS.EllesmereAudioBrokerSettings()
    FHKEllesmereDB=FHKEllesmereDB or {}
    local s=FHKEllesmereDB.audioBroker
    if type(s)~='table' then s={};FHKEllesmereDB.audioBroker=s end
    if type(s.enabled)~='boolean' then s.enabled=DEFAULTS.enabled end
    if not NAMES[s.nameStyle] then s.nameStyle=DEFAULTS.nameStyle end
    return s
end
local function LDB()
    local stub=rawget(_G,'LibStub')
    if type(stub)~='table' then return nil end
    local lib=Read(stub.GetLibrary,stub,'LibDataBroker-1.1',true)
    return type(lib)=='table' and lib or nil
end
A.LDB=LDB
A.MISSING='This option needs LibDataBroker, which EllesmereUI bundles: update EllesmereUI'
function A.Missing() return LDB()==nil end
local function CVarValue(name)
    local get=C_CVar and C_CVar.GetCVar or _G.GetCVar
    local v=Read(get,name)
    if Plain(v) then return v end
end
-- The selected device index (0-based), or nil.
function A.CurrentIndex()
    local n=tonumber(CVarValue(CVAR) or '')
    if n and n>=0 and n==math.floor(n) then return n end
end
function A.DeviceName(index)
    if type(index)~='number' then return nil end
    local name=Read(_G.Sound_GameSystem_GetOutputDriverNameByIndex,index)
    if Plain(name) and type(name)=='string' and name~='' then return name end
end
-- "Speakers (Realtek(R) Audio)" -> "Speakers". A name that is only brackets stays whole.
function A.ShortName(name)
    if type(name)~='string' then return nil end
    local short=name:match('^(.-)%s*%(')
    if short and short:find('%S') then return short end
    return name
end
-- The text the bar shows: the current device's name, short or full; '' when unreadable or off.
function A.Text(s)
    s=s or NS.EllesmereAudioBrokerSettings()
    if not s.enabled then return '' end
    local name=A.DeviceName(A.CurrentIndex())
    if not name then return '' end
    return s.nameStyle=='full' and name or A.ShortName(name)
end
-- Every device the game offers, in its order; the current one is marked.
function A.Devices()
    local list={}
    local n=Read(_G.Sound_GameSystem_GetNumOutputDrivers)
    if not (Plain(n) and type(n)=='number') then return list end
    local current=A.CurrentIndex()
    for i=0,math.min(n,32)-1 do
        local name=A.DeviceName(i)
        if name then list[#list+1]={index=i,name=name,current=i==current} end
    end
    return list
end
local obj
local function Tooltip(tt)
    if type(tt)~='table' or type(tt.AddLine)~='function' then return end
    tt:AddLine('Audio Output Device',1,1,1)
    local devices=A.Devices()
    if #devices==0 then tt:AddLine('No device reported by the game',.6,.6,.6);return end
    for _,d in ipairs(devices) do
        -- The current device in WoW gold, the others grey.
        if d.current then tt:AddLine(d.name,1,.82,0) else tt:AddLine(d.name,.6,.6,.6) end
    end
end
A.Tooltip=Tooltip
function A.Refresh()
    if not obj then return end
    local text=A.Text()
    -- Only on change: every write fires the library's update callbacks.
    if obj.text~=text then obj.text=text end
end
local function Create()
    if obj then return obj end
    local lib=LDB()
    if not lib then return nil end
    obj=Read(lib.NewDataObject,lib,SOURCE,{type='data source',label='Audio Device',text='',icon=ICON,OnTooltipShow=Tooltip})
        or Read(lib.GetDataObjectByName,lib,SOURCE)
    return obj
end
A.Object=function() return obj end
local driver
function NS.SyncEllesmereAudioBroker()
    local s=NS.EllesmereAudioBrokerSettings()
    driver=driver or CreateFrame('Frame')
    if s.enabled then
        Create()
        driver:RegisterEvent('CVAR_UPDATE');driver:RegisterEvent('PLAYER_ENTERING_WORLD')
        driver:SetScript('OnEvent',function(_,event,name)
            -- CVAR_UPDATE fires for every console variable: only ours repaints.
            if event=='CVAR_UPDATE' and type(name)=='string' and Plain(name) and name:lower()~=CVAR:lower() then return end
            A.Refresh()
        end)
    else
        driver:UnregisterAllEvents();driver:SetScript('OnEvent',nil)
    end
    A.Refresh()
end

function NS.AddEllesmereAudioDeviceOptions(Row)
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then
        Row({type='label',text='Audio Device On Data Bars'},{type='label',text='Audio Device Name'})
        Row({type='label',text='Reset Audio Device'},{type='label',text=''})
        return
    end
    -- Live view (bug A1): every get and set reads the table the active profile holds now, so a
    -- profile switch or reset after the page was built never writes to an old table.
    -- The kit's live view (Bootstrap); a plain one where the kit is not loaded (test worlds).
    local s=NS.EllesmereLiveSettings and NS.EllesmereLiveSettings(NS.EllesmereAudioBrokerSettings)
        or setmetatable({},{__index=function(_,k) return NS.EllesmereAudioBrokerSettings()[k] end,__newindex=function(_,k,v) NS.EllesmereAudioBrokerSettings()[k]=v end})
    local function Off() return not s.enabled or A.Missing() end
    local function Why() return A.Missing() and A.MISSING or 'Audio Device On Data Bars' end
    local function Set(k,v) s[k]=v;NS.EllesmereAudioBrokerSettings();NS.SyncEllesmereAudioBroker() end
    Row({type='toggle',text='Audio Device On Data Bars',
        tooltip='Shows the game\'s sound output device on an Ellesmere data bar, with the device list in its tooltip. Turn this on, then add a Broker block to a bar in Data Bars and pick '..SOURCE..'. Display only: change the device in the game\'s Audio options.',
        getValue=function() return s.enabled end,setValue=function(v) Set('enabled',v) end,
        disabled=function() return A.Missing() and not s.enabled end,disabledTooltip=A.MISSING},
        {type='dropdown',text='Audio Device Name',values=NAMES,order=NAME_ORDER,disabled=Off,disabledTooltip=Why,
        tooltip='Short Name drops the part in brackets (Speakers instead of Speakers (Realtek Audio)). Full Name shows it all.',
        getValue=function() return s.nameStyle end,setValue=function(v) Set('nameStyle',v) end})
    local function Reset()
        local live=NS.EllesmereAudioBrokerSettings()
        local on=live.enabled
        for k in pairs(live) do live[k]=nil end
        live.enabled=on;NS.EllesmereAudioBrokerSettings();NS.SyncEllesmereAudioBroker()
    end
    local tip='Restores the Audio Device name style. It stays on or off as it is.'
    Row(NS.EllesmereSectionReset and NS.EllesmereSectionReset('Audio Device',Reset,tip,{'Audio Device On Data Bars'})
        or {type='button',text='Reset Audio Device',tooltip=tip,onClick=Reset,resetKeeps={'Audio Device On Data Bars'}},
        {type='label',text=''})
end
local boot=CreateFrame('Frame')
boot:RegisterEvent('PLAYER_LOGIN')
boot:SetScript('OnEvent',function(self) self:UnregisterAllEvents();NS.SyncEllesmereAudioBroker() end)
