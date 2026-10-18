if EUI_CLIENT_BLOCKED then return end
-- Beast Training guard (hunter; G-NEW-16, scopes/G-NEW-16-train-all-pet-trainer-guard.md, ROADMAP F4.G16).
-- Hunter > Pet > HUNTER TOOLS: "Hide Train All At Pet Trainers", default off. Ellesmere's QoL Train All
-- Button (EUI_TrainAllButton, EllesmereUIQoL.lua:899 in 9.3.9/9.4) also shows at Beast Training, where Forever
-- reserves pet purchases for the Blizzard UI: its BuyTrainerService loop is blocked and the popup's default
-- button disables EllesmereUIQoL (audit-2026-10-11/BEAST_TRAINING_TRAIN_ALL.md, BT-1). While the toggle is on
-- and EllesmereUIQoL is loaded, the button is hidden whenever C_Trainer.GetTrainerType() is Pet; class and
-- profession trainers keep it. Blizzard's Train button, the selection and BuyTrainerService are never touched.
-- Hooks (TIER_C.md section 3): H1 hooksecurefunc('ClassTrainerFrame_Update') (Blizzard, A), H2
-- HookScript('OnShow') on Ellesmere's button, found by its global name with rawget (B); Hide() is the only
-- write. H2 fires on Ellesmere's Show() after our Hide(), so the order of the two ClassTrainerFrame_Update
-- post-hooks never matters. Off: nothing installed (a PLAYER_LOGIN boot subscription that leaves at login);
-- hooks installed once stay, and their bodies return on the `on` upvalue.
-- Watch (stand-down): GetTrainerType or TrainerType.Pet in Ellesmere's Train All block (then it hides itself
-- and H2 never fires there), EUI_TrainAllButton renamed, trainAllButton; re-check BT-1 after a client build.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
do
    local ok,_,class=pcall(UnitClass,'player')
    if ok and type(class)=='string' and class~='HUNTER' then return end
end
local B={}
NS.BeastTraining=B
local KEY='beastTraining'
local NAME='Hide Train All At Pet Trainers'
local DEFAULTS={hideTrainAll=false}
local on,hooked,button=false,false,nil

-- Settings: the profile key `beastTraining` (Profiles.lua PROFILE_KEYS). Missing reads as the defaults
-- and nothing is written until the toggle is set (the search pre-build reads too).
local function Settings(create)
    if not create then
        local db=_G.FHKEllesmereDB
        if type(db)~='table' or type(db.beastTraining)~='table' then return DEFAULTS end
    end
    return NS.Settings(KEY,DEFAULTS)
end
B.Settings=Settings
local function Loaded(name)
    local A=C_AddOns
    return type(A)=='table' and NS.SafeTrue(A.IsAddOnLoaded,name)
end

-- Hide only a shown button, only at a Pet trainer; any other, unreadable or secret type leaves it alone.
local function Guard(btn)
    if not on or not btn:IsShown() then return end
    local T=C_Trainer
    if type(T)~='table' or type(T.GetTrainerType)~='function' then return end
    local kind=NS.SafeNumber((NS.SafeRead(T.GetTrainerType)))
    local types=Enum and Enum.TrainerType
    local pet=type(types)=='table' and NS.SafeNumber(types.Pet) or 3
    if kind~=nil and kind==pet then btn:Hide() end
end
B.Guard=Guard
local function OnShow(self) Guard(self) end
-- H1 body: attach H2 the first time Ellesmere's button exists, then guard the already-shown case.
local function OnUpdate()
    if not on then return end
    local btn=button
    if not btn then
        btn=rawget(_G,'EUI_TrainAllButton')
        if type(btn)~='table' or type(btn.HookScript)~='function' or type(btn.IsShown)~='function' then return end
        btn:HookScript('OnShow',OnShow)
        button=btn
    end
    Guard(btn)
end
B.OnUpdate=OnUpdate
local function Install()
    if hooked or type(hooksecurefunc)~='function' or type(_G.ClassTrainerFrame_Update)~='function' then return end
    hooksecurefunc('ClassTrainerFrame_Update',OnUpdate)
    hooked=true
end
local function OnAddonLoaded(_,name)
    if name~='Blizzard_TrainerUI' then return end
    NS.Off('ADDON_LOADED',KEY)
    Install();OnUpdate()
end
function NS.SyncEllesmereBeastTraining()
    on=Settings().hideTrainAll==true and Loaded('EllesmereUIQoL')
    NS.Off('ADDON_LOADED',KEY)
    if not on then return end
    if Loaded('Blizzard_TrainerUI') then Install();OnUpdate()
    else NS.On('ADDON_LOADED',KEY,OnAddonLoaded) end
end
-- For the tests and the dev kit (P-G16-1): on, H1 installed, H2 attached.
function B.State() return on,hooked,button~=nil end

-- HUNTER TOOLS row (RefinementOptions.lua picks it in after Beast Tooltip). A toggle-only section: no Reset
-- (H-41 exemption), no header part.
function NS.AddEllesmereBeastTrainingOptions(Row)
    local blank=EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}
    Row({type='toggle',text=NAME,
        tooltip='At Beast Training, hides Ellesmere\'s Train All button: there only Blizzard\'s Train button can teach your pet, and a click on Train All offers to disable Ellesmere\'s Quality of Life module. Class and profession trainers keep the button.',
        getValue=function() return Settings().hideTrainAll==true end,
        setValue=function(v) Settings(true).hideTrainAll=v==true;NS.SyncEllesmereBeastTraining() end},blank)
end

NS.On('PLAYER_LOGIN','beastTraining.boot',function()
    NS.Off('PLAYER_LOGIN','beastTraining.boot')
    NS.SyncEllesmereBeastTraining()
end)
