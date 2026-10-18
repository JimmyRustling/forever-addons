if EUI_CLIENT_BLOCKED then return end
-- Pet Health Cue, the hunter's parts (H-57, scopes/H-57-pet-health-cue.md, ROADMAP F4.H6; the engine moved to
-- CorePetHealthCue.lua by WLK-NEW-5, F8.WLK5, because the warlock uses it too). What stays here is Mend Pet: the pet's
-- Mend Pet aura (with the player's own channel as the fallback while auras are restricted) that keeps the cue quiet
-- while the heal is under way, the Mend Pet range spell that draws the notch, the learned check (level 12) and the
-- hunter's wording and its Far Color and Out of Mend Range rows. It registers the hunter's class table with the engine
-- (six members: Class, Known, Quiet, Away, Range, Name). Off (Pet Health Cue = None): nothing is created, no event, no
-- job (the engine's rule). Tier A only.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
local W=NS and NS.EllesmereWarnings
if not EUI or not W or not W.RegisterFeature or not W.kit then return end -- F8.RR-01 (F1 SAFE RS-04): no kit, no hunter part
do
    local ok,_,class=pcall(UnitClass,'player')
    if ok and type(class)=='string' and class~='HUNTER' then return end
end
local C=NS.PetHealthCue
if type(C)~='table' or type(C.Register)~='function' then return end -- the Core engine is not loaded: no cue
local K=W.kit
local Read,Hunter,AwayFor=K.Read,K.Hunter,K.AwayFor
local MendRange,MendKnown,MendName,AuraHidden=K.MendRange,K.MendKnown,K.MendName,K.AuraHidden

-- Mend Pet under way: true, false, or nil (unknown). R3-5: a hidden aura falls back to the own channel.
local function Mending()
    local name=MendName()
    if not name then return nil end
    local aura,_,_,known=Read(C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName,'pet',name,'HELPFUL')
    if known and aura==nil and AuraHidden(136) then
        local channel,_,_,read=Read(UnitChannelInfo,'player')
        known=read;aura=channel==name or nil
    end
    if not known then return nil end
    return aura~=nil
end

C.Register({
    Class=Hunter,
    Known=MendKnown,
    Quiet=Mending,
    Away=function() return AwayFor('act') end,
    Range=MendRange,
    Name=MendName,
    far=true,
    title='Pet Health Cue',
    thresholdLabel='Mend Pet Threshold',
    thresholdTip='The pet health, in percent, at or below which the cue shows.',
    masterTip='Shows on the element that your pet is at or below the Mend Pet threshold (a pulsing edge on the pet frame, a filled center mark) and beyond Mend Pet range (a notch on the bar, a hollow mark). Quiet while Mend Pet is under way. Works once you know Mend Pet (level 12).',
    resetTip='Restores the Mend Pet threshold and the cue\'s range choice, pulse, glow, sizes, opacities and colors. Which cue shows and the center mark\'s place stay as they are.',
})
