if EUI_CLIENT_BLOCKED then return end
-- Cooldown Key Labels (forum FR28). Ellesmere labels a cooldown icon with the key of the action
-- button holding the spell; a conditional macro ("[mod:ctrl] Aspect of the Hawk; Aspect of the
-- Cheetah") gives every spell in it the macro's bare key. Two fixes, both label-only (bindings
-- are never touched):
--   Macro Modifier Key Labels: spells cast from modifier macros another addon hands over through
--     the public NS.SetEllesmereMacroGroups show their exact key (C-X for Hawk on Ctrl+X). Off by
--     default (AGENTS.md P4, F1.11); the row shows once some addon has handed groups over.
--   Manual labels: /fhkcdm label <spell> = <text>, saved with the Ellesmere profile.
-- Plugin rules (polish round 2026-10-06): no Ellesmere function is hooked and nothing is read
-- from Ellesmere's module namespace. The icons are found through public frames (Blizzard's
-- cooldown viewers and Ellesmere's ECME_CDMBar_<key> bars), each icon's spell through
-- Blizzard's GetSpellID, and Ellesmere's key text by its value: the text shows the key
-- Ellesmere would show for that spell (a key bound to an action slot holding it). Labels are
-- repainted on our own events, a moment after Ellesmere repaints its keys. Ellesmere's styling,
-- visibility and "Show Keybind" switch stay in charge: an icon showing no key stays blank.
-- Costs nothing while there is no label to show.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
local K={}
NS.CdmLabels=K
local DEFAULTS={macroKeys=false}
function NS.EllesmereCdmLabelSettings()
    if type(FHKEllesmereDB)~='table' then FHKEllesmereDB={} end
    local s=FHKEllesmereDB.cdmLabels
    if type(s)~='table' then s={};FHKEllesmereDB.cdmLabels=s end
    for k,v in pairs(DEFAULTS) do if s[k]==nil then s[k]=v end end
    if type(s.labels)~='table' then s.labels={} end
    return s
end
local function Plain(v) return not (issecretvalue and issecretvalue(v)) end
local function Read(fn,...)
    if type(fn)~='function' then return nil end
    local ok,a,b,c=pcall(fn,...)
    if ok and Plain(a) and Plain(b) and Plain(c) then return a,b,c end
end

-- Spell name -> exact key from the handed-over macro groups ({keys = {X, SHIFT-X, CTRL-X, ALT-X}, body}).
local function Short(key)
    if type(key)~='string' then return nil end
    return (key:gsub('CTRL%-','C-'):gsub('SHIFT%-','S-'):gsub('ALT%-','A-'))
end
-- Public (F1.2): an addon that writes modifier macros hands its action groups over here
-- ({name, keys = {X, SHIFT-X, CTRL-X, ALT-X}, body}). Macro Modifier Key Labels and the aspect
-- bar's key text read them; nil clears them.
function NS.SetEllesmereMacroGroups(groups)
    NS.groups=type(groups)=='table' and groups or nil
    if type(IsLoggedIn)=='function' and IsLoggedIn() and NS.SyncEllesmereCdmLabels then NS.SyncEllesmereCdmLabels() end
end
local function Groups()
    return type(NS.groups)=='table' and NS.groups or {}
end
local macroKeys={}
function K.RefreshMacroKeys()
    macroKeys={}
    for _,group in ipairs(Groups()) do
        local body=type(group.body)=='string' and group.body:match('/cast ([^\n]+)')
        if body and type(group.keys)=='table' then
            for clause in body:gmatch('[^;]+') do
                local mod,spell=clause:match('%[mod:(%a+)%]%s*!?(.-)%s*$')
                if not spell then spell=clause:match('^%s*!?([^%[]-)%s*$') end
                if spell and spell~='' then
                    spell=spell:gsub('%s*%(Rank %d+%)','')
                    local prefix=mod and (mod:upper()..'-') or nil
                    for _,bind in ipairs(group.keys) do
                        local plain=not bind:find('-',1,true)
                        if (prefix and bind:sub(1,#prefix)==prefix) or (not prefix and plain) then
                            macroKeys[spell]=macroKeys[spell] or Short(bind)
                            break
                        end
                    end
                end
            end
        end
    end
    return macroKeys
end
function K.LabelFor(spellName)
    if type(spellName)~='string' then return nil end
    local s=NS.EllesmereCdmLabelSettings()
    local own=s.labels[spellName]
    if type(own)=='string' and own~='' then return own end
    if s.macroKeys then return macroKeys[spellName] end
end
-- Anything to show at all? With nothing, no event is registered and no frame is read.
local function Active()
    local s=NS.EllesmereCdmLabelSettings()
    if next(s.labels)~=nil then return true end
    return s.macroKeys==true and next(macroKeys)~=nil
end

-- The key text Ellesmere shows for a binding (its compact form: S, C, A, MwU, N1 ...).
local KEY_SHORT={{'SHIFT%-','S'},{'CTRL%-','C'},{'ALT%-','A'},{'META%-','M'},{'Mouse Button ','M'},
    {'MOUSEWHEELUP','MwU'},{'MOUSEWHEELDOWN','MwD'},{'CAPSLOCK','Caps'},{'NUMPADDECIMAL','N.'},
    {'NUMPADPLUS','N+'},{'NUMPADMINUS','N-'},{'NUMPADMULTIPLY','N*'},{'NUMPADDIVIDE','N/'},{'NUMPAD','N'},{'BUTTON','M'}}
function K.NativeKey(key)
    if type(key)~='string' or key=='' or not Plain(key) then return nil end
    for _,pair in ipairs(KEY_SHORT) do key=key:gsub(pair[1],pair[2]) end
    return key~='' and key or nil
end
-- Action slots and their binding commands: WoW's slot layout, with Ellesmere's bars 9 and 10
-- (EUI_BAR9_BUTTON / EUI_BAR10_BUTTON from its Bindings.xml). The main bar's form pages 7-11
-- use the main bar's keys too.
local SLOT_BLOCKS={{1,'ACTIONBUTTON'},{13,'EUI_BAR9_BUTTON'},{25,'MULTIACTIONBAR3BUTTON'},
    {37,'MULTIACTIONBAR4BUTTON'},{49,'MULTIACTIONBAR2BUTTON'},{61,'MULTIACTIONBAR1BUTTON'},
    {109,'EUI_BAR10_BUTTON'},{145,'MULTIACTIONBAR5BUTTON'},{157,'MULTIACTIONBAR6BUTTON'},{169,'MULTIACTIONBAR7BUTTON'}}
-- Labelled spells an action slot casts: the spell itself, or a macro naming it.
local function SlotSpells(slot,wanted,found)
    local kind,id,subType=Read(GetActionInfo,slot)
    if kind=='spell' or kind=='macro' and subType=='spell' then
        local name=type(id)=='number' and C_Spell and Read(C_Spell.GetSpellName,id)
        if name and wanted[name] then found[#found+1]=name end
    end
    if kind=='macro' then
        local text=C_ActionBar and Read(C_ActionBar.GetActionText,slot)
        local index=type(text)=='string' and Read(GetMacroIndexByName,text)
        local body=type(index)=='number' and index>0 and Read(GetMacroBody,index)
        if type(body)=='string' then
            for name in pairs(wanted) do if body:find(name,1,true) then found[#found+1]=name end end
        end
    end
end
-- Spell name -> set of key texts Ellesmere may show for it. Rebuilt on binding, macro, slot
-- and spell changes only.
local candidates={}
function K.RefreshCandidates()
    candidates={}
    local s=NS.EllesmereCdmLabelSettings()
    local wanted={}
    for name in pairs(s.labels) do wanted[name]=true end
    if s.macroKeys then for name in pairs(macroKeys) do wanted[name]=true end end
    if next(wanted)==nil then return candidates end
    local function Add(name,key)
        local text=K.NativeKey(key)
        if text then candidates[name]=candidates[name] or {};candidates[name][text]=true end
    end
    -- FHK's own macro groups: each spell's group keys, whatever slot the macro sits in.
    if s.macroKeys then
        for _,group in ipairs(Groups()) do
            if type(group.body)=='string' and type(group.keys)=='table' then
                for name in pairs(macroKeys) do
                    if group.body:find(name,1,true) then for _,key in ipairs(group.keys) do Add(name,key) end end
                end
            end
        end
    end
    local found={}
    for _,block in ipairs(SLOT_BLOCKS) do
        for i=1,12 do
            local key=Read(GetBindingKey,block[2]..i)
            if type(key)=='string' then
                local slots={block[1]+i-1}
                if block[2]=='ACTIONBUTTON' then for page=7,11 do slots[#slots+1]=i+(page-1)*12 end end
                for _,slot in ipairs(slots) do
                    for j=#found,1,-1 do found[j]=nil end
                    SlotSpells(slot,wanted,found)
                    for _,name in ipairs(found) do Add(name,key) end
                end
            end
        end
    end
    return candidates
end

-- Public frames that hold cooldown icons.
local HOSTS={'EssentialCooldownViewer','UtilityCooldownViewer','BuffIconCooldownViewer',
    'ECME_CDMBar_cooldowns','ECME_CDMBar_utility','ECME_CDMBar_buffs'}
local function Kids(frame)
    if type(frame)~='table' or type(frame.GetChildren)~='function' then return {} end
    return {frame:GetChildren()}
end
local function SpellOf(icon)
    if type(icon.GetSpellID)~='function' then return nil end
    local id=Read(icon.GetSpellID,icon)
    if type(id)~='number' or id<=0 then return nil end
    return C_Spell and Read(C_Spell.GetSpellName,id) or nil
end
-- The icon's font strings, Blizzard's charge, stack and cooldown texts left out.
local function Texts(icon)
    local skip={}
    for _,k in ipairs({'Cooldown','ChargeCount','Applications'}) do
        if type(icon[k])=='table' then skip[icon[k]]=true end
    end
    -- Ellesmere may move the charge and stack texts into its own text overlay: skip them by name.
    local charge,stacks=type(icon.ChargeCount)=='table' and icon.ChargeCount.Current,type(icon.Applications)=='table' and icon.Applications.Applications
    if type(charge)=='table' then skip[charge]=true end
    if type(stacks)=='table' then skip[stacks]=true end
    local out={}
    local function Add(frame)
        if type(frame.GetRegions)~='function' then return end
        for _,region in ipairs({frame:GetRegions()}) do
            if type(region)=='table' and not skip[region] and type(region.GetObjectType)=='function' and region:GetObjectType()=='FontString' then
                out[#out+1]=region
            end
        end
    end
    Add(icon)
    for _,child in ipairs(Kids(icon)) do
        local cooldown=type(child.GetObjectType)=='function' and child:GetObjectType()=='Cooldown'
        if not skip[child] and not cooldown then Add(child) end
    end
    return out
end
-- Font strings showing our label: what Ellesmere had written there and what we wrote.
local painted=setmetatable({},{__mode='k'})
local function TextOf(fs)
    local value=Read(fs.GetText,fs)
    return type(value)=='string' and value or nil
end
local function Shown(fs)
    return type(fs.IsShown)~='function' or Read(fs.IsShown,fs)==true
end
local function PaintIcon(icon)
    local name=SpellOf(icon)
    local label=name and K.LabelFor(name)
    local keys=name and candidates[name]
    for _,fs in ipairs(Texts(icon)) do
        local text=TextOf(fs)
        local state=painted[fs]
        -- Ellesmere wrote its own key since: the earlier label is gone.
        if state and text~=state.label then painted[fs]=nil;state=nil end
        if state then
            if label and label~=state.label then pcall(fs.SetText,fs,label);state.label=label
            elseif not label then pcall(fs.SetText,fs,state.native);painted[fs]=nil end
            return true
        elseif label and keys and text and keys[text] and Shown(fs) then
            if text~=label then
                painted[fs]={native=text,label=label}
                pcall(fs.SetText,fs,label)
            end
            return true
        end
    end
end
function K.Discover()
    local count=0
    for _,host in ipairs(HOSTS) do
        for _,icon in ipairs(Kids(rawget(_G,host))) do
            if PaintIcon(icon) then count=count+1 end
        end
    end
    -- A label switched off whose icon has left the bars: give Ellesmere's key back.
    for fs,state in pairs(painted) do
        if TextOf(fs)==state.label and not Active() then pcall(fs.SetText,fs,state.native);painted[fs]=nil end
    end
    return count
end
local pending,dirty
function K.Soon(delay,rebuild)
    dirty=dirty or rebuild
    if pending then return end
    if not (C_Timer and C_Timer.After) then
        if dirty then dirty=nil;K.RefreshCandidates() end
        K.Discover();return
    end
    pending=true
    C_Timer.After(delay or 0,function()
        pending=nil
        if dirty then dirty=nil;K.RefreshCandidates() end
        K.Discover()
    end)
end
-- Our events. Binding, macro, slot and spell changes rebuild the key texts; the rest only
-- repaint. Every pass waits a moment so Ellesmere's own repaint (next frame) comes first.
local REBUILD={PLAYER_ENTERING_WORLD=true,UPDATE_BINDINGS=true,UPDATE_MACROS=true,
    ACTIONBAR_SLOT_CHANGED=true,SPELLS_CHANGED=true}
local REPAINT={PLAYER_REGEN_ENABLED=true,PLAYER_REGEN_DISABLED=true,SPELL_UPDATE_COOLDOWN=true}
K.EVENTS={}
for e in pairs(REBUILD) do K.EVENTS[e]=true end
for e in pairs(REPAINT) do K.EVENTS[e]=true end
local driver
function NS.SyncEllesmereCdmLabels()
    NS.EllesmereCdmLabelSettings()
    K.RefreshMacroKeys()
    driver=driver or CreateFrame('Frame')
    driver:UnregisterAllEvents()
    if Active() then
        driver:SetScript('OnEvent',function(_,event)
            if event=='UPDATE_MACROS' or event=='PLAYER_ENTERING_WORLD' then K.RefreshMacroKeys() end
            -- A cooldown burst repaints at most once a second.
            K.Soon(REBUILD[event] and .2 or 1,REBUILD[event])
        end)
        for e in pairs(K.EVENTS) do driver:RegisterEvent(e) end
    else
        -- Macro groups can be handed over after us: one look once the world is up. Only Macro Modifier Key Labels
        -- waits for them (Active needs macroKeys on), so with it off nothing is registered (F4.RF-P2, RF-FEAT-11);
        -- NS.SetEllesmereMacroGroups syncs at once for a handover after login.
        if NS.EllesmereCdmLabelSettings().macroKeys==true then
            driver:SetScript('OnEvent',function()
                K.RefreshMacroKeys()
                if Active() then NS.SyncEllesmereCdmLabels() end
            end)
            driver:RegisterEvent('PLAYER_ENTERING_WORLD')
        end
    end
    K.RefreshCandidates()
    -- Nothing to show and nothing to give back: no frame is read.
    if Active() or next(painted)~=nil then K.Discover() end
end
K.Driver=function() return driver end

SLASH_FHKCDM1='/fhkcdm'
-- G36R-7: a label typed in chat repaints an open options page at once (the Bars header mirrors the live label).
local function Repaint() if NS.QueueEllesmereRefresh then NS.QueueEllesmereRefresh() end end
SlashCmdList.FHKCDM=function(msg)
    local s=NS.EllesmereCdmLabelSettings()
    msg=type(msg)=='string' and msg or ''
    local spell,label=msg:match('^%s*label%s+(.-)%s*=%s*(.-)%s*$')
    if spell and spell~='' then
        s.labels[spell]=label~='' and label:sub(1,6) or nil
        print(('FHK: Cooldown label for %s: %s'):format(spell,s.labels[spell] or 'cleared'))
        NS.SyncEllesmereCdmLabels();Repaint();return
    end
    local clear=msg:match('^%s*clear%s+(.-)%s*$')
    if clear and clear~='' then s.labels[clear]=nil;print('FHK: Cooldown label cleared for '..clear);NS.SyncEllesmereCdmLabels();Repaint();return end
    print('FHK: /fhkcdm label <spell> = <text>  |  /fhkcdm clear <spell>')
    for name,text in pairs(s.labels) do print('  '..name..' = '..text) end
end

-- Explanations live in the tooltips (Ellesmere style); bindings are never changed.
function NS.AddEllesmereCdmLabelOptions(Row)
    -- The current settings table on every read and write (tracker A1).
    -- The kit's live view (Bootstrap); a plain one where the kit is not loaded (test worlds).
    local s=NS.EllesmereLiveSettings and NS.EllesmereLiveSettings(NS.EllesmereCdmLabelSettings)
        or setmetatable({},{__index=function(_,k) return NS.EllesmereCdmLabelSettings()[k] end,__newindex=function(_,k,v) NS.EllesmereCdmLabelSettings()[k]=v end})
    local manualTip='Manual labels are set by typing /fhkcdm label Rapid Fire = S-3 (up to six characters) and cleared with /fhkcdm clear Rapid Fire. They replace the key Ellesmere shows on that spell\'s cooldown icon; bindings are never changed. This button clears every manual label.'
    -- F4.RF-BF6 (RF-CORE-35, AGENTS P4): hand-typed labels are cleared only after the shared confirm popup, and the
    -- button greys while there is none to clear.
    local function Clear() s.labels={};NS.SyncEllesmereCdmLabels() end
    local clearButton=NS.EllesmereSectionReset and NS.EllesmereSectionReset('Manual Labels',Clear,manualTip)
        or {type='button',tooltip=manualTip,onClick=Clear}
    clearButton.text='Clear Manual Labels'
    clearButton.disabled=function() return next(NS.EllesmereCdmLabelSettings().labels)==nil end
    clearButton.disabledTooltip='There are no manual labels to clear. Type /fhkcdm label Rapid Fire = S-3 to add one.'
    clearButton.rawTooltip=true
    -- The toggle matters only once an addon has handed over its modifier macros.
    if not (type(NS.groups)=='table' and next(NS.groups)~=nil) then
        Row(clearButton,EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
        return
    end
    Row({type='toggle',text='Macro Modifier Key Labels',tooltip='Spells cast from your modifier macros show their exact key on cooldown icons, for example C-X for Aspect of the Hawk on Ctrl+X, instead of the macro\'s bare key. Bindings are never changed.',
        getValue=function() return s.macroKeys end,setValue=function(v) s.macroKeys=v;NS.SyncEllesmereCdmLabels() end},
        clearButton)
end

local boot=CreateFrame('Frame')
boot:RegisterEvent('PLAYER_LOGIN')
boot:SetScript('OnEvent',function(self) self:UnregisterAllEvents();NS.SyncEllesmereCdmLabels() end)
