if EUI_CLIENT_BLOCKED then return end
-- Gold / silver level colours by classification (overlap audit 2026-10-06: Ellesmere colours
-- levels by difficulty or one custom colour, not by elite / rare). Ellesmere's Rare Indicator,
-- Quest Indicator and level skull cover the marks, badges, quest count and skull we used to draw.
-- Audit 2026-10-07 (A12, C40): a call-through wrapper on Ellesmere's public
-- EllesmereUI.GetLevelColor, which its nameplate level text, Forever level box and unit frame level
-- text call through the table. Ellesmere paints the level itself; for an elite or rare unit the
-- wrapper hands back gold or silver instead of the difficulty colour. No sweep, no event, no
-- repaint of ours; while Gold / Silver Level Colors is off nothing is installed (or the installed
-- wrapper passes Ellesmere's colour straight through).
local EUI, NS = _G.EllesmereUI, _G.FHKEllesmereNS
if not EUI or not NS then return end
-- Gold / silver come from the shared colour tokens (Mob Rarity swatches change them in place).
local C=NS.Colours or {}
local gold,silver=C.rarityElite or {1,215/255,154/255},C.rarityRare or {197/255,204/255,214/255}
local levelColours={elite=gold,worldboss=gold,rare=silver,rareelite=silver}
local KEY='rarityLevelColours'
-- Gold / Silver Level Colors start off until chosen.
local function On(key)
    if NS.EllesmereFrameOn then return NS.EllesmereFrameOn(key) end
    local v = type(FHKEllesmereDB) == 'table' and FHKEllesmereDB[key]
    if v == nil then return false end
    return v ~= false
end
-- Ellesmere's colour first, always; an unreadable level (nil) stays nil.
local function LevelColour(orig,unit,level,...)
    local r,g,b=orig(unit,level,...)
    -- The panel toggle repaints through Ellesmere before our refresh runs: read the switch live.
    if r==nil or type(unit)~='string' or not On(KEY) or type(UnitClassification)~='function' then return r,g,b end
    local rank=UnitClassification(unit)
    if issecretvalue and issecretvalue(rank) then return r,g,b end
    local c=levelColours[rank]
    if c then return c[1],c[2],c[3] end
    return r,g,b
end
-- Ellesmere repaints the level text of every live plate; the wrapper colours it. Called on a
-- profile resync, a Mob Rarity swatch edit and the panel's toggle.
local function Repaint()
    local np=NS.EUIModule and NS.EUIModule('EllesmereUINameplates') or _G.EllesmereNameplates_NS
    if type(np)~='table' or type(np.plates)~='table' then return end
    local field=NS.EUIField or function(o,k) return rawget(o,k) end
    local forever,classic=np.NP_UpdateForeverLevel,np.NP_UpdateClassicLevel
    for _,plate in pairs(np.plates) do
        if type(forever)=='function' and field(plate,'_fvLevelBox') then forever(plate) end
        if type(classic)=='function' and field(plate,'_classicLevel') then classic(plate) end
    end
end
local applied
function NS.RefreshEllesmereRarity()
    local on=On(KEY)==true
    if NS.EUIWrap then NS.EUIWrap('GetLevelColor',LevelColour,KEY) end
    if NS.EUIFeature then NS.EUIFeature(KEY,on) end
    if applied==nil and not on then applied=false;return end -- login with it off: nothing to undo
    applied=on
    Repaint()
end
-- The Gold / Silver row (RefinementOptions) only asks Ellesmere to repaint: a first switch-on
-- installs the wrapper when the panel closes.
if type(EUI.RegisterOnHide)=='function' then
    pcall(EUI.RegisterOnHide,EUI,function() if (On(KEY)==true)~=(applied==true) then NS.RefreshEllesmereRarity() end end)
end
if NS.On then
    NS.On('PLAYER_LOGIN','fhk.rarity.boot',function()
        NS.Off('PLAYER_LOGIN','fhk.rarity.boot')
        NS.RefreshEllesmereRarity()
    end)
end
