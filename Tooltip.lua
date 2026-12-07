local _, HB = ...
if HB.off then return end
local L = HB.L
local GetItemInfo = C_Item and C_Item.GetItemInfo or GetItemInfo

local function itemID(tooltip, data)
    local id = type(data) == "table" and HB.Plain(data.id)
    if type(id) == "number" then return id end
    if tooltip.GetItem then
        local _, link = tooltip:GetItem()
        link = HB.Plain(link)
        if type(link) == "string" then return tonumber(link:match("item:(%d+)")) end
    end
    return nil
end

local function itemLines(tooltip, data)
    local id = itemID(tooltip, data)
    local enchants = id and HB.enchantByItem[id]
    if enchants then
        local slots = {}
        for _, en in ipairs(enchants) do slots[#slots + 1] = HB:SlotLabel(en.slot) end
        tooltip:AddLine(" ")
        tooltip:AddDoubleLine(HB.TAG .. " |cffffffff" .. L["Enchant"] .. "|r", "|cffffffff" .. table.concat(slots, ", ") .. "|r")
        tooltip:AddLine(HB:EnchantSource(enchants[1]), 0.9, 0.9, 0.9, true)
        return
    end
    local goods = id and HB.consumableByItem[id]
    if goods then
        tooltip:AddLine(" ")
        tooltip:AddDoubleLine(HB.TAG .. " |cffffffff" .. L["Consumables"] .. "|r", HB:RankText(goods.rank))
        for _, line in ipairs(HB:ClashLines(goods)) do tooltip:AddLine(line, 1, 0.56, 0.25, true) end
        if goods.note then tooltip:AddLine(L[goods.note], 1, 0.82, 0, true) end
        return
    end
    local made = id and not HB.byID[id] and HB.byRecipe[id]
    if made and HB:Owns(made) then
        local name = HB.Plain(GetItemInfo(HB:ItemID(made))) or ("item:" .. HB:ItemID(made))
        tooltip:AddLine(" ")
        tooltip:AddDoubleLine(HB.TAG .. " |cffffffff" .. HB:SlotLabel(made.slot) .. "|r", HB:RankLabel(made))
        tooltip:AddLine(L["Recipe for %s"]:format(name), 0.9, 0.9, 0.9, true)
        if HB:KnowsRecipe(made) then tooltip:AddLine(L["You know this recipe."], 0.25, 1, 0.25) end
        return
    end
    local e = id and HB.byID[id]
    if not e or not HB:Owns(e) or HB:ItemID(e) ~= id then return end
    local slot = HB.slotByKey[e.slot]
    tooltip:AddLine(" ")
    tooltip:AddDoubleLine(HB.TAG .. " |cffffffff" .. HB:SlotLabel(e.slot) .. "|r", HB:RankLabel(e))
    if e.twin then tooltip:AddDoubleLine(HB.TAG .. " |cffffffff" .. HB:SlotLabel(e.twin.slot) .. "|r", HB:RankLabel(e.twin)) end
    local state = HB:State(e)
    if not state then
        tooltip:AddLine(HB:SourceText(e), 0.9, 0.9, 0.9, true)
        for _, line in ipairs(HB:CostLines(e)) do tooltip:AddLine(line, 0.8, 0.8, 0.8, true) end
    end
    if state == "equipped" or state == "hand" then
        tooltip:AddLine(L["Equipped"], 0.25, 1, 0.25)
    elseif not HB:Shown(e) then
        tooltip:AddLine(L["Hidden by your filters"], 0.5, 0.5, 0.5)
    elseif slot then
        local r = HB:Evaluate(slot)
        if not r.best or HB:Rank(e) < r.best or HB:Wanted(id) then tooltip:AddLine(L["Upgrade for you"], 0.25, 1, 0.25) end
        if state == "owned" then tooltip:AddLine(L["In your bags"], 1, 0.82, 0) end
        if state == "bank" then tooltip:AddLine(L["In your bank"], 1, 0.82, 0) end
    end
end

local function onItem(tooltip, data)
    if not (HB.db and HB.db.tooltip) then return end
    if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
    itemLines(tooltip, data)
    local state = tooltip == GameTooltip and HB:DollEnchant(tooltip:GetOwner())
    if state then tooltip:AddLine(HB.TAG .. " " .. state, 1, 1, 1, true) end
end

function HB:InitTooltip()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, onItem)
    else
        GameTooltip:HookScript("OnTooltipSetItem", onItem)
        ItemRefTooltip:HookScript("OnTooltipSetItem", onItem)
    end
end
