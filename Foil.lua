local addonName, HB = ...
if HB.off then return end

local TEXTURES = "Interface\\AddOns\\" .. addonName .. "\\Textures\\"
local TILT, DRIFT, SWEEP = 1 / 120, 0.05, 0.2
local FADE = 0.25
local TIP = { tile = 256, inset = 4, under = -8, over = "OVERLAY", rainbow = 0.3, sparkle = 0.6, shine = 0.16, frost = 0.36 }
local ICON = { tile = 64, inset = 0, under = 1, over = "ARTWORK", rainbow = 0.42, sparkle = 0.7, shine = 0.45, frost = 0.8 }

local driver, tip, icon
local kind, art, lastKind, lastArt
local fade, stopped = 0, 0

local function layer(pane, file, blend, drawLayer, level)
    local t = pane:CreateTexture(nil, drawLayer, nil, level)
    t:SetTexture(TEXTURES .. file, "REPEAT", "REPEAT")
    t:SetBlendMode(blend)
    t:SetAllPoints()
    return t
end

local function newPane(parent, look)
    local pane = CreateFrame("Frame", nil, parent)
    pane.look = look
    pane.rainbow = layer(pane, "Rainbow", "ADD", "ARTWORK", look.under)
    pane.rainbow:SetAlpha(look.rainbow)
    pane.sparkA = layer(pane, "Sparkle", "ADD", "ARTWORK", look.under + 1)
    pane.sparkB = layer(pane, "Sparkle", "ADD", "ARTWORK", look.under + 1)
    pane.shine = layer(pane, "Shine", "ADD", look.over, look.under + 2)
    pane.shine:SetAlpha(look.shine)
    pane.frost = layer(pane, "Frost", "BLEND", "ARTWORK", look.under)
    pane.frost:SetGradient("VERTICAL", CreateColor(1, 1, 1, look.frost * 0.45), CreateColor(1, 1, 1, look.frost))
    pane:Hide()
    return pane
end

local function place(pane, parent, region)
    local inset = pane.look.inset
    pane:SetParent(parent)
    pane:SetFrameLevel(parent:GetFrameLevel())
    pane:ClearAllPoints()
    pane:SetPoint("TOPLEFT", region, "TOPLEFT", inset, -inset)
    pane:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", -inset, inset)
end

local function dress(pane)
    local foil = kind == "foil"
    pane.rainbow:SetShown(foil)
    pane.sparkA:SetShown(foil)
    pane.sparkB:SetShown(foil)
    pane.shine:SetShown(foil)
    pane.frost:SetShown(not foil)
    pane:SetAlpha(fade)
    pane:Show()
end

local function coords(texture, w, h, u, v)
    texture:SetTexCoord(u, u + w, v, v + h)
end

local function paint(pane, u, v, sweep, twinkle)
    local w, h = HB.Plain(pane:GetWidth()), HB.Plain(pane:GetHeight())
    if not (w and h) then return end
    local look = pane.look
    w, h = w / look.tile, h / look.tile
    pane:SetAlpha(fade)
    if kind == "frost" then
        coords(pane.frost, w, h, 0, 0)
        return
    end
    coords(pane.rainbow, w, h, u, v)
    coords(pane.sparkA, w, h, 0, 0)
    coords(pane.sparkB, w, h, 0.37, 0.37)
    pane.sparkA:SetAlpha(look.sparkle * (0.5 + 0.5 * twinkle))
    pane.sparkB:SetAlpha(look.sparkle * (0.5 - 0.5 * twinkle))
    coords(pane.shine, w / 1.7, h / 1.7, sweep, v)
end

local function onUpdate(self, elapsed)
    fade = math.min(1, fade + elapsed / FADE)
    local x, y = GetCursorPosition()
    local now = GetTime()
    local u, v = (x * TILT + now * DRIFT) % 1, (y * TILT) % 1
    local sweep = (x * TILT * 1.3 + now * SWEEP) % 1
    local twinkle = math.sin((x + y) * 0.08 + now * 1.5)
    if tip:IsShown() then paint(tip, u, v, sweep, twinkle) end
    if icon:IsShown() then paint(icon, u, v, sweep, twinkle) end
    if kind == "frost" and fade == 1 then self:SetScript("OnUpdate", nil) end
end

local function clear()
    if not kind then return end
    lastKind, lastArt, stopped = kind, art, GetTime()
    kind, art = nil, nil
    driver:SetScript("OnUpdate", nil)
    tip:Hide()
    icon:Hide()
end

local function show(newKind, region)
    if not driver then
        driver = CreateFrame("Frame", nil, GameTooltip)
        tip, icon = newPane(GameTooltip, TIP), newPane(GameTooltip, ICON)
        place(tip, GameTooltip, GameTooltip)
    end
    clear()
    if newKind ~= lastKind or region ~= lastArt or GetTime() - stopped > 0.1 then fade = 0 end
    kind, art = newKind, region
    if HB.db.foilTip then
        tip:SetFrameLevel(GameTooltip:GetFrameLevel())
        dress(tip)
    end
    if region and HB.db.foilIcon then
        place(icon, region:GetParent(), region)
        dress(icon)
    end
    driver:SetScript("OnUpdate", onUpdate)
end

local function slotFor(owner, data)
    local slot = HB:DollSlot(owner)
    if slot then return slot.key end
    local id = type(data) == "table" and HB.Plain(data.id)
    local e = id and HB.byID[id]
    if e and owner.entry ~= e then e = e.twin end
    if e and owner.entry == e and HB:State(e) == "equipped" then return e.slot end
    return nil
end

local function onItem(tooltip, data)
    if tooltip ~= GameTooltip then return end
    local owner = (HB.db.foilTip or HB.db.foilIcon) and tooltip:GetOwner()
    local key = owner and slotFor(owner, data)
    local state = key and HB:EnchantState(key)
    if state then
        show(state == "done" and "foil" or "frost", owner.icon)
    else
        clear()
    end
end

function HB:InitFoil()
    if not (TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType) then return end
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, onItem)
    GameTooltip:HookScript("OnTooltipCleared", clear)
    GameTooltip:HookScript("OnHide", clear)
end
