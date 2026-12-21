local addonName, HB = ...
local L = HB.L

_G[addonName] = HB

HB.TITLE = "Only BiS"
HB.SLASH = { "/bis", "/onlybis" }
HB.LOGO = "Interface\\Icons\\INV_10_Specialization_ProfessionBook_Tailoring_Color2"

local compartment = { text = HB.TITLE, notCheckable = true }
local function addCompartment(icon, func)
    local frame = AddonCompartmentFrame
    compartment.icon, compartment.func = icon, func
    if frame and frame.RegisterAddon then frame:RegisterAddon(compartment) end
end

local _, playerClass = UnitClass("player")
local specs = {}
local stageLists = {}
HB.ClassSpecs = specs
HB.StageLists = stageLists
HB.STAGES = { "preraid", "raid", "pvp" }
HB.STAGE_NAMES = { preraid = "Pre-Raid", raid = "Raid", pvp = "PvP" }
HB.SET_DEFAULT = "Best item per slot"
HB.SET_NOTE = "Complete sets from the Wowhead guide. The set you pick decides which items count as your goal."
HB.PVP_NOTE = "Taken from PvP guides, not from a simulation. This is the finished set at rank 14."
HB.PRELIMINARY_NOTES = {
    source = "The guide behind this raid list calls it experimental.",
    planner = "This raid list comes from a gear planner set, not from a ranked table.",
    unknown = "Some best in slot pieces on this raid list have no known source yet.",
}
for _, spec in ipairs(HB.SPECS or {}) do
    if spec.class == playerClass then
        local stage = spec.stage or "preraid"
        stageLists[spec.title] = stageLists[spec.title] or {}
        stageLists[spec.title][stage] = spec
        if stage == "preraid" then specs[#specs + 1] = spec end
    end
end
if #specs == 0 then
    HB.off = true
    HB.TAG = "|cffffd200" .. HB.TITLE .. "|r"
    local function sorry() print(HB.TAG .. ": " .. L["There is no list for your class yet."]) end
    _G[addonName .. "_Toggle"] = sorry
    for i, cmd in ipairs(HB.SLASH) do _G["SLASH_" .. addonName:upper() .. i] = cmd end
    SlashCmdList[addonName:upper()] = sorry
    addCompartment(HB.LOGO, sorry)
    return
end
HB.RANK_NAMES = { "BiS", "Great", "Good", "Option" }
HB.RANK_COLORS = {
    { 1, 0.5, 0 },
    { 0.64, 0.21, 0.93 },
    { 0, 0.44, 0.87 },
    { 0.62, 0.62, 0.62 },
}
HB.READY = "Interface\\RaidFrame\\ReadyCheck-Ready"
HB.WAITING = "Interface\\RaidFrame\\ReadyCheck-Waiting"

local BAG_SLOTS = {}
for bag = 1, 4 do
    BAG_SLOTS[bag] = C_Container and C_Container.ContainerIDToInventoryID and C_Container.ContainerIDToInventoryID(bag) or 30 + bag
end

local ALL_SLOTS = {
    { key = "HEAD", label = "Head", inv = { 1 } },
    { key = "NECK", label = "Neck", inv = { 2 } },
    { key = "SHOULDER", label = "Shoulder", inv = { 3 } },
    { key = "BACK", label = "Back", inv = { 15 } },
    { key = "CHEST", label = "Chest", inv = { 5 } },
    { key = "WRIST", label = "Wrist", inv = { 9 } },
    { key = "HANDS", label = "Hands", inv = { 10 } },
    { key = "WAIST", label = "Waist", inv = { 6 } },
    { key = "LEGS", label = "Legs", inv = { 7 } },
    { key = "FEET", label = "Feet", inv = { 8 } },
    { key = "FINGER", label = "Rings", inv = { 11, 12 } },
    { key = "TRINKET", label = "Trinkets", inv = { 13, 14 } },
    { key = "MAINHAND", label = "Main Hand", inv = { 16 } },
    { key = "OFFHAND", label = "Off Hand", inv = { 17 } },
    { key = "RELIC", label = "Libram", inv = { 18 } },
    { key = "QUIVER", label = "Quiver", inv = BAG_SLOTS, need = 1, optional = true },
}

HB.PVP_KEYS = { [729] = "AV", [730] = "AV", [889] = "WSG", [890] = "WSG", [509] = "AB", [510] = "AB", [2798] = "DI", [2799] = "DI" }
HB.CURRENCY_NAMES = { [3469] = "Tarnished Undermine Real" }
HB.HONOR_CURRENCY = 1792

local byID, bySlot, slotByKey, slotByInv, byRecipe = {}, {}, {}, {}, {}
HB.byID, HB.bySlot, HB.slotByKey, HB.slotByInv, HB.byRecipe = byID, bySlot, slotByKey, slotByInv, byRecipe

local combosBySlot, combosByEntry, enchantsBySlot, enchantByItem, consumableByItem = {}, {}, {}, {}, {}
HB.enchantsBySlot, HB.enchantByItem, HB.consumableByItem = enchantsBySlot, enchantByItem, consumableByItem
HB.SLOTS = {}

local function push(map, key, value)
    local list = map[key]
    if not list then
        list = {}
        map[key] = list
    end
    list[#list + 1] = value
end

local function useSlots(spec)
    for _, base in ipairs(ALL_SLOTS) do
        if not (spec.skip and spec.skip[base.key]) and (not base.optional or spec.extra and spec.extra[base.key]) then
            local slot = { key = base.key, label = spec.labels and spec.labels[base.key] or base.label, inv = base.inv, need = base.need }
            HB.SLOTS[#HB.SLOTS + 1] = slot
            slotByKey[slot.key] = slot
            bySlot[slot.key] = {}
            for _, inv in ipairs(slot.inv) do slotByInv[inv] = slot end
        end
    end
end

local function useItems(spec)
    for _, e in ipairs(spec.items) do
        local list = bySlot[e.slot]
        if list then
            local first = byID[e.id]
            if first then
                first.twin = e
            else
                byID[e.id] = e
                if e.horde then byID[e.horde] = e end
            end
            if e.recipe then byRecipe[e.recipe] = e end
            list[#list + 1] = e
        end
    end
end

local function setKey(spec)
    return spec.title .. "/" .. (spec.stage or "preraid")
end

local function setsOf(spec)
    local list = {}
    for _, set in ipairs(spec.sets or {}) do
        if not set.faction or set.faction == HB.faction then list[#list + 1] = set end
    end
    return list
end

local function activeSet(spec)
    local name = HB.db and HB.db.sets and HB.db.sets[setKey(spec)]
    if not name then return nil end
    for _, set in ipairs(setsOf(spec)) do
        if set.name == name then return set end
    end
    return nil
end

local function useSet(spec)
    for _, e in ipairs(spec.items) do
        e.base = e.base or e.rank
        e.rank = e.base
    end
    local set = activeSet(spec)
    HB.SET = set
    if not set then return end
    for key, ids in pairs(set.items) do
        local list = bySlot[key]
        local chosen, any = {}, false
        for _, e in ipairs(list or {}) do
            for _, id in ipairs(ids) do
                if e.id == id and HB:Owns(e) then
                    chosen[e] = true
                    any = true
                end
            end
        end
        if any then
            local first, rest = {}, {}
            for _, e in ipairs(list) do
                if chosen[e] then
                    e.rank = 1
                    first[#first + 1] = e
                else
                    if e.rank == 1 then e.rank = 2 end
                    rest[#rest + 1] = e
                end
            end
            for i = 2, #rest do
                local e, j = rest[i], i - 1
                while j >= 1 and rest[j].rank > e.rank do
                    rest[j + 1] = rest[j]
                    j = j - 1
                end
                rest[j + 1] = e
            end
            wipe(list)
            for _, e in ipairs(first) do list[#list + 1] = e end
            for _, e in ipairs(rest) do list[#list + 1] = e end
        end
    end
end

local function useCombos(spec)
    for _, combo in ipairs(spec.combos or {}) do
        local c = { bis = combo.bis and not HB.SET, name = combo.name, need = combo.need or #combo.items, entries = {}, covers = {} }
        for _, id in ipairs(combo.items) do
            local e = byID[id]
            c.entries[#c.entries + 1] = e
            push(combosByEntry, e, c)
            if c.bis then push(combosBySlot, e.slot, c) end
        end
        for _, key in ipairs(combo.covers or {}) do
            c.covers[key] = true
            if c.bis then push(combosBySlot, key, c) end
        end
    end
end

local function useSpec(spec)
    HB.SPEC = spec
    HB.Items = spec.items
    HB.Enchants = spec.enchants or {}
    HB.Consumables = spec.consumables or {}
    HB.ConsumableSet = spec.consumableSet or {}
    HB.SPEC_NAME = L[spec.title]
    HB.ICON = spec.icon
    HB.TAG = "|cff" .. spec.color .. HB.TITLE .. "|r"
    HB.COLOR = { tonumber(spec.color:sub(1, 2), 16) / 255, tonumber(spec.color:sub(3, 4), 16) / 255, tonumber(spec.color:sub(5, 6), 16) / 255 }
    HB.PHASE = spec.phase or 1
    HB.STAGE = spec.stage or "preraid"
    HB.PRELIMINARY = spec.preliminary
    for _, map in ipairs({ HB.SLOTS, byID, bySlot, slotByKey, slotByInv, byRecipe, combosBySlot, combosByEntry, enchantsBySlot, enchantByItem, consumableByItem }) do wipe(map) end
    useSlots(spec)
    useItems(spec)
    useSet(spec)
    useCombos(spec)
    for _, en in ipairs(HB.Enchants) do
        push(enchantsBySlot, en.slot, en)
        if en.item then push(enchantByItem, en.item, en) end
    end
    for _, c in ipairs(HB.Consumables) do consumableByItem[c.item] = c end
end
useSpec(specs[1])

HB.CONSUMABLE_GROUPS = {
    { key = "FLASK", label = "Flask", hint = "Only one flask at a time. It stays through death." },
    { key = "ELIXIR", label = "Elixirs", hint = "Add up with flask and food. Each stat and the crit count only once, the highest wins." },
    { key = "BUFF", label = "More buffs", hint = "Jujus and Firewater count like elixirs, Blasted Lands buffs add up with them." },
    { key = "FOOD", label = "Food", hint = "Only one food buff at a time. Adds up with flask and elixirs." },
    { key = "POTION", label = "Potions and more", hint = "Potions share one cooldown and add up with everything else." },
    { key = "WEAPON", label = "On your weapon", hint = "One oil or stone per weapon. A poison or shaman imbue works on top." },
    { key = "BOMB", label = "Explosives", hint = "Explosives share one cooldown." },
    { key = "AMMO", label = "Ammunition", hint = "Arrows for bows and crossbows, bullets for guns." },
}
HB.CLASH_STATS = {
    agi = "Agility", str = "Strength", int = "Intellect", crit = "Crit", ap = "Attack Power", sp = "Spell damage",
    heal = "Healing", mp5 = "Mana regeneration", maxhealth = "Maximum health", armor = "Armor", spi = "Spirit",
}
HB.STAT_TEXTS = {
    agi = "+%s Agility", str = "+%s Strength", int = "+%s Intellect", sta = "+%s Stamina", ap = "+%s Attack Power",
    crit = "+%s%% critical hit", spellcrit = "+%s%% spell critical hit", hit = "+%s%% hit", heal = "+%s Healing", sp = "+%s spell damage", holy = "+%s Holy damage",
    naturesp = "+%s Nature spell damage", firesp = "+%s Fire spell damage", shadowsp = "+%s Shadow spell damage", spi = "+%s Spirit",
    mp5 = "%s mana every 5 sec", maxmana = "+%s maximum mana", maxhealth = "+%s maximum health", mana = "Restores %s mana",
    health = "Restores %s health", energy = "Restores %s energy", rage = "+%s Rage", damage = "+%s weapon damage", physical = "+%s physical damage",
    armor = "+%s Armor", haste = "+%s%% haste", avoided = "%s%% less chance to be dodged or parried", fire = "%s Fire damage", dps = "+%s damage per second",
    beasts = "+%s Attack Power against Beasts", demons = "+%s Attack Power against Demons",
    nature = "Absorbs %s Nature damage", shadow = "Absorbs %s Shadow damage", firewall = "Absorbs %s Fire damage", frost = "Absorbs %s Frost damage",
    arcane = "Absorbs %s Arcane damage", holywall = "Absorbs %s Holy damage", allres = "+%s to all resistances", shadowres = "+%s Shadow resistance",
}

HB.faction = "Horde"
HB.version = 0
HB.GLOW_MAX_RANK = 2

local defaults = { pvp = true, rep = true, craft = true, coins = true, quests = true, hideWorse = true, tooltip = true, paperdoll = true, journalGlow = true, foilTip = true, foilIcon = true }

local function journal()
    return _G.ForeverDungeonJournal_NS
end

local GetCount = C_Item and C_Item.GetItemCount or GetItemCount
local IsEquipped = C_Item and C_Item.IsEquippedItem or IsEquippedItem
local GetItemInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
local GetIcon = C_Item and C_Item.GetItemIconByID or GetItemIcon
local GetQuality = C_Item and C_Item.GetItemQualityByID
local GetInstant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant

function HB:Count(id)
    if not id then return 0, 0 end
    local bags = GetCount and GetCount(id, false) or 0
    local all = GetCount and GetCount(id, true) or 0
    local saved = self.db and self.db.bank and self.db.bank[id] or 0
    return bags, math.max(all - bags, saved)
end

local function total(id)
    local bags, bank = HB:Count(id)
    return bags + bank
end

function HB:WhereText(id)
    local bags, bank = self:Count(id)
    if bags > 0 then return L["In your bags"] end
    if bank > 0 then return L["In your bank"] end
    return nil
end

function HB.Plain(v)
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end

function HB.Print(text)
    DEFAULT_CHAT_FRAME:AddMessage(HB.TAG .. ": " .. text)
end

function HB:Alliance()
    return self.faction == "Alliance"
end

function HB:ItemID(e)
    if e.horde and not self:Alliance() then return e.horde end
    return e.id
end

function HB:Field(e, key)
    if self:Alliance() then
        local v = e[key .. "Alliance"]
        if v ~= nil then return v end
    end
    return e[key]
end

function HB:Filtered(e)
    local db = self.db or defaults
    if e.pvp and not db.pvp and self.STAGE ~= "pvp" then return true end
    if e.rep and not db.rep then return true end
    if e.kind == "craft" and not db.craft then return true end
    if e.currency and not db.coins then return true end
    if e.kind == "quest" and not db.quests then return true end
    return false
end

function HB:Shown(e)
    if e.faction and e.faction ~= self.faction then return false end
    if self:Filtered(e) then return self:State(e) ~= nil end
    return true
end

function HB:EnchantShown(en)
    local db = self.db or defaults
    if en.rep and not db.rep then return false end
    if en.kind == "quest" and not db.quests then return false end
    return true
end

function HB:Owns(e)
    return e.faction == nil or e.faction == self.faction
end

local HANDS = { MAINHAND = 16, OFFHAND = 17 }

local function entryFor(id, key)
    local e = byID[id]
    if e and e.slot ~= key then e = e.twin end
    return e and e.slot == key and e or nil
end

function HB:State(e)
    local id = self:ItemID(e)
    local hand = HANDS[e.slot]
    local slot = slotByKey[e.slot]
    if slot and slot.need then
        for _, inv in ipairs(slot.inv) do
            if GetInventoryItemID("player", inv) == id then return "equipped" end
        end
    end
    local worn = IsEquipped and IsEquipped(id)
    if worn and (not hand or GetInventoryItemID("player", hand) == id) then return "equipped" end
    local bags, bank = self:Count(id)
    if worn and bags < 2 then return "hand" end
    if bags > 0 then return "owned" end
    if bank > 0 then return "bank" end
    return nil
end

function HB:ComboCount(c, key)
    local count, here = 0, c.covers[key] or false
    for _, e in ipairs(c.entries) do
        if self:State(e) == "equipped" then
            count = count + 1
            if e.slot == key then here = true end
        end
    end
    return count, here
end

function HB:ActiveCombo(key)
    for _, c in ipairs(combosBySlot[key] or {}) do
        local count, here = self:ComboCount(c, key)
        if here and count >= c.need then return c end
    end
    return nil
end

local function taken(e, state)
    if not e.unique or state == "equipped" then return false end
    if state == "hand" then return true end
    if e.slot ~= "OFFHAND" then return false end
    local id = GetInventoryItemID("player", HANDS.MAINHAND)
    local main = id and entryFor(id, "MAINHAND")
    return not (main and main.rank == 1)
end

local function pickTop(shown, states, need)
    local top, used, ranks = {}, {}, {}
    for _, e in ipairs(shown) do ranks[e] = states[e] == "equipped" and e.rank or HB:Rank(e) end
    for rank = 1, 4 do
        for pass = 1, 3 do
            for _, e in ipairs(shown) do
                if #top == need then return top end
                if ranks[e] == rank and not used[e] and (pass == 3 or states[e] == "equipped" or pass == 2 and not taken(e, states[e])) then
                    used[e] = true
                    top[#top + 1] = e
                end
            end
        end
    end
    return top
end

function HB:SlotInv(slot)
    if not slot.need then return slot.inv[1] end
    local found
    for _, inv in ipairs(slot.inv) do
        local id = GetInventoryItemID("player", inv)
        if id then
            local e = entryFor(id, slot.key)
            if e and self:ItemID(e) == id then return inv end
            if not found and GetInstant and select(6, GetInstant(id)) == 11 then found = inv end
        end
    end
    return found
end

function HB:Evaluate(slot)
    local need = slot.need or #slot.inv
    local result = { shown = {}, goals = {}, visible = {}, best = nil }
    local states, have = {}, 0
    for _, e in ipairs(bySlot[slot.key]) do
        if self:Owns(e) then
            local state = self:State(e)
            if state == "equipped" and (not result.best or e.rank < result.best) then result.best = e.rank end
            if self:Shown(e) then
                states[e] = state
                result.shown[#result.shown + 1] = e
                if have < need then
                    result.visible[#result.visible + 1] = e
                    if state and not (e.unique and state == "hand") then have = have + 1 end
                end
            end
        end
    end
    result.top = pickTop(result.shown, states, need)
    for _, e in ipairs(result.top) do
        if states[e] ~= "equipped" then result.goals[#result.goals + 1] = e end
    end
    result.combo = self:ActiveCombo(slot.key)
    if result.combo then
        result.best = 1
        result.goals = {}
    end
    result.done = result.combo ~= nil or (#result.top > 0 and #result.goals == 0)
    return result
end

function HB:Floor(slot)
    if self:ActiveCombo(slot.key) then return 1 end
    local worst, count = 0, 0
    for _, inv in ipairs(slot.inv) do
        local id = GetInventoryItemID("player", inv)
        local e = id and entryFor(id, slot.key)
        if e and self:ItemID(e) == id then
            count = count + 1
            if e.rank > worst then worst = e.rank end
        end
    end
    if count < (slot.need or #slot.inv) then return 5 end
    return worst
end

local function reachable(c, e)
    local count = 1
    for _, other in ipairs(c.entries) do
        if other ~= e and HB:Owns(other) and (HB:Shown(other) or HB:State(other)) then count = count + 1 end
    end
    return count >= c.need
end

function HB:Rank(e)
    local worn = self:State(e) == "equipped"
    if e.rank == 1 then return 1, not worn and self:Floor(slotByKey[e.slot]) == 1 end
    local active = worn and self:ActiveCombo(e.slot)
    for _, c in ipairs(combosByEntry[e] or {}) do
        if c.bis and c == active then return 1, false end
        if c.bis and reachable(c, e) then return 1, true end
    end
    return e.rank, false
end

function HB:ComboLines(e, lines)
    for _, c in ipairs(combosByEntry[e] or {}) do
        if c.name then
            local count = self:ComboCount(c)
            local color = count >= c.need and "|cff40ff40" or "|cffffd200"
            lines[#lines + 1] = L["BiS with %d pieces of %s"]:format(c.need, c.name) .. " " .. color .. "(" .. L["you: %s"]:format(count) .. ")|r"
        end
        local names = {}
        for _, other in ipairs(c.entries) do
            if other ~= e then
                local state = self:State(other)
                local color = state == "equipped" and "|cff40ff40" or state and "|cffffd200" or "|cffff8080"
                names[#names + 1] = color .. self:Name(other) .. "|r"
            end
        end
        if #names > 0 and not c.name then
            lines[#lines + 1] = L[c.bis and "BiS together with %s" or "Set bonus with %s"]:format(table.concat(names, ", "))
        end
    end
end

function HB:KnowsRecipe(e)
    if e.spell and IsPlayerSpell then
        local ok, known = pcall(IsPlayerSpell, e.spell)
        if ok and known then return true end
    end
    return e.recipe and total(e.recipe) > 0 or false
end

local function needed(e)
    if not HB:Owns(e) or not HB:Shown(e) or HB:State(e) then return nil end
    if HB:Rank(e) >= HB:Floor(slotByKey[e.slot]) then return nil end
    return e
end

function HB:Wanted(id)
    local e = byID[id]
    if not e and byRecipe[id] then
        e = byRecipe[id]
        if not self:Owns(e) or not self:Shown(e) or self:KnowsRecipe(e) then return nil end
        if self:State(e) or self:Rank(e) >= self:Floor(slotByKey[e.slot]) then return nil end
        return e
    end
    if not e or self:ItemID(e) ~= id then return nil end
    local hit = needed(e)
    local twin = e.twin and needed(e.twin)
    if twin and (not hit or self:Rank(twin) < self:Rank(hit)) then hit = twin end
    return hit
end

function HB:Progress()
    local done, total = 0, 0
    for _, slot in ipairs(self.SLOTS) do
        local r = self:Evaluate(slot)
        if #r.top > 0 then
            total = total + 1
            if r.done then done = done + 1 end
        end
    end
    return done, total
end

function HB:RankText(rank, optional)
    local c = self.RANK_COLORS[rank] or self.RANK_COLORS[4]
    return string.format("|cff%02x%02x%02x%s|r", c[1] * 255, c[2] * 255, c[3] * 255, L[optional and "BiS (Optional)" or self.RANK_NAMES[rank] or "Option"])
end

function HB:RankLabel(e)
    return self:RankText(self:Rank(e))
end

function HB:SlotLabel(key)
    local slot = slotByKey[key]
    return slot and L[slot.label] or key
end

function HB:Name(e)
    local id = self:ItemID(e)
    local name = GetItemInfo(id)
    return HB.Plain(name) or ("item:" .. id)
end

function HB:Link(e)
    local _, link = GetItemInfo(self:ItemID(e))
    return HB.Plain(link)
end

function HB:Icon(e)
    return GetIcon and GetIcon(self:ItemID(e)) or 134400
end

function HB:Quality(e)
    local q = GetQuality and GetQuality(self:ItemID(e))
    if not q then
        local _, _, quality = GetItemInfo(self:ItemID(e))
        q = quality
    end
    return q
end

function HB:QualityColor(e)
    local q = self:Quality(e)
    local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end

function HB.Money(copper)
    local g = math.floor(copper / 10000)
    local s = math.floor(copper / 100) % 100
    local c = copper % 100
    local out = {}
    if g > 0 then out[#out + 1] = g .. "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t" end
    if s > 0 then out[#out + 1] = s .. "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t" end
    if c > 0 or #out == 0 then out[#out + 1] = c .. "|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t" end
    return table.concat(out, " ")
end

function HB:ZoneName(map)
    local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
    return info and info.name or ""
end

function HB:SourceText(e)
    if e.dungeon then
        local boss = e.boss
        if e.trash then boss = boss == "Trash" and L["Trash"] or boss .. ", " .. L["Trash"] end
        if boss == "Several bosses" then boss = L["Several bosses"] end
        local text = boss and (boss .. ", " .. e.dungeon) or e.dungeon
        local info = self:Field(e, "text")
        if e.kind == "craft" then return L["Crafted"] .. ": " .. (info or "") end
        if e.kind == "quest" then return L["Quest: %s"]:format((info or ""):gsub("^Quest: ", "")) .. ", " .. e.dungeon end
        if info and e.kind == "drop" then return info .. ", " .. e.dungeon end
        return text
    end
    local npc = self:Field(e, "npc")
    if e.kind == "pvp" then return L["Honor vendor: %s"]:format(npc or "") end
    if e.kind == "vendor" then
        local spot = self:Field(e, "spot")
        local zone = spot and self:ZoneName(spot.map)
        if not zone or zone == "" then zone = e.zone end
        return L["Vendor: %s"]:format(npc or "") .. (zone and zone ~= "" and (", " .. zone) or "")
    end
    local zone = self:Field(e, "zone")
    if e.kind == "quest" then
        local text = L["Quest: %s"]:format((self:Field(e, "text") or ""):gsub("^Quest: ", ""))
        return text .. (zone and (", " .. zone) or "")
    end
    if e.kind == "craft" then return L["Crafted"] .. ": " .. (self:Field(e, "text") or "") end
    if e.boss then return L[e.boss] .. (zone and (", " .. zone) or "") end
    return zone or ""
end

function HB:Standing(factionID)
    if C_Reputation and C_Reputation.GetFactionDataByID then
        local data = C_Reputation.GetFactionDataByID(factionID)
        if data and data.reaction then return data.reaction end
    end
    if GetFactionInfoByID then
        local _, _, standing = GetFactionInfoByID(factionID)
        return standing
    end
    return nil
end

function HB.StandingName(standing)
    return _G["FACTION_STANDING_LABEL" .. tostring(standing)] or tostring(standing)
end

local function currencyInfo(id)
    if not (C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo) then return nil end
    local ok, info = pcall(C_CurrencyInfo.GetCurrencyInfo, id)
    return ok and type(info) == "table" and info or nil
end

local function have(text, owned)
    owned = HB.Plain(owned)
    if owned == nil then return text end
    return text .. " (" .. L["you: %s"]:format(owned) .. ")"
end

function HB:CurrencyText(id, amount)
    local info = currencyInfo(id)
    local name = info and HB.Plain(info.name) or self.CURRENCY_NAMES[id] or ""
    local icon = info and HB.Plain(info.iconFileID)
    return have(amount .. " " .. (icon and ("|T" .. icon .. ":0|t ") or "") .. name, info and info.quantity)
end

function HB:ItemCountText(id, amount)
    local icon = GetIcon and GetIcon(id)
    local name = HB.Plain(GetItemInfo(id)) or ""
    return have(amount .. "x " .. (icon and ("|T" .. icon .. ":0|t ") or "") .. name, total(id))
end

function HB:ReagentText(reagents)
    local parts = {}
    for _, r in ipairs(reagents) do
        local owned = total(r[1])
        local color = owned >= r[2] and "|cff40ff40" or "|cffff8080"
        local icon = GetIcon and GetIcon(r[1])
        local name = HB.Plain(GetItemInfo(r[1])) or ("item:" .. r[1])
        parts[#parts + 1] = color .. owned .. "/" .. r[2] .. "|r " .. (icon and ("|T" .. icon .. ":0|t ") or "") .. name
    end
    return L["Reagents: %s"]:format(table.concat(parts, ", "))
end

function HB:RepLine(rep)
    local current = self:Standing(rep.faction)
    local need = HB.StandingName(rep.standing)
    local color = (current and current >= rep.standing) and "|cff40ff40" or "|cffff5050"
    local mine = current and (" (" .. L["you: %s"]:format(HB.StandingName(current)) .. ")") or ""
    return color .. L["Requires %s with %s"]:format(need, rep.name) .. mine .. "|r"
end

function HB:Affordable(e)
    if e.trade and total(e.trade) > 0 then return true end
    if e.currency then
        local info = currencyInfo(e.currency[1])
        return (tonumber(HB.Plain(info and info.quantity)) or 0) >= e.currency[2]
    end
    if e.honor then
        local info = currencyInfo(self.HONOR_CURRENCY)
        if (tonumber(HB.Plain(info and info.quantity)) or 0) < e.honor then return false end
        return not e.marks or total(e.marks[1]) >= e.marks[2]
    end
    return false
end

function HB:Buyable(slot)
    for _, e in ipairs(self:Evaluate(slot).goals) do
        if not self:State(e) and self:Affordable(e) then return e end
    end
    return nil
end

function HB:CostLines(e)
    local lines = {}
    self:ComboLines(e, lines)
    if e.upgrade then
        local list = type(e.upgrade) == "table" and e.upgrade or { e.upgrade }
        local names, where = {}, nil
        for _, id in ipairs(list) do
            local name = HB.Plain(GetItemInfo(id)) or ("item:" .. id)
            local here = self:WhereText(id) or (IsEquipped and IsEquipped(id) and L["Equipped"])
            if #list == 1 then
                where = here
                names[1] = name
            else
                names[#names + 1] = (here and "|cff40ff40" or "|cffff8080") .. name .. "|r"
            end
        end
        lines[#lines + 1] = L["Tier 0.5: bring %s."]:format(table.concat(names, " + ")) .. (where and (" |cff40ff40" .. where .. "|r") or "")
        local pick = self:Field(e, "pick")
        if pick then
            pick = L[pick]
            if pick:find("%%s") then pick = pick:format(self:Field(e, "npc") or "") end
            lines[#lines + 1] = pick
        end
    end
    local bring = self:Field(e, "bring")
    if bring or e.gold then
        local parts = {}
        for _, r in ipairs(bring or {}) do
            local bags, bank = self:Count(r[1])
            local owned = bags + bank
            local name = HB.Plain(GetItemInfo(r[1])) or ("item:" .. r[1])
            local color = bags >= r[2] and "|cff40ff40" or owned >= r[2] and "|cffffd200" or "|cffff8080"
            local text = color .. owned .. "/" .. r[2] .. "|r " .. name
            if bank > 0 and bags < r[2] then text = text .. " |cffffd200(" .. L["In your bank"] .. ")|r" end
            parts[#parts + 1] = text
        end
        if e.gold then parts[#parts + 1] = HB.Money(e.gold) end
        lines[#lines + 1] = L["Also bring: %s"]:format(table.concat(parts, ", "))
    end
    local note = self:Field(e, "note")
    if note then lines[#lines + 1] = "|cffffd200" .. L[note] .. "|r" end
    if e.kind ~= "quest" then
        local status = self:ChainLine(self:Field(e, "chain"))
        if status then lines[#lines + 1] = status end
    end
    if e.trade then
        local name = HB.Plain(GetItemInfo(e.trade)) or ("item:" .. e.trade)
        local where = self:WhereText(e.trade)
        lines[#lines + 1] = L["Pix Xizzix swaps it for a %s."]:format(name) .. (where and (" |cff40ff40" .. where .. "|r") or "")
    end
    if e.chance then lines[#lines + 1] = L["Drop chance: %s"]:format(e.chance) end
    local learned = self.db and self.db.costs and self.db.costs[self:ItemID(e)]
    local copper = self:Field(e, "copper")
    if learned then
        lines[#lines + 1] = L["Price: %s"]:format(learned)
    elseif e.honor then
        local honorInfo = currencyInfo(self.HONOR_CURRENCY)
        local parts = { have(L["%d Honor"]:format(e.honor), honorInfo and honorInfo.quantity) }
        if e.marks then parts[#parts + 1] = self:ItemCountText(e.marks[1], e.marks[2]) end
        lines[#lines + 1] = L["Price: %s"]:format(table.concat(parts, " + "))
    elseif e.currency then
        lines[#lines + 1] = L["Price: %s"]:format(self:CurrencyText(e.currency[1], e.currency[2]))
    elseif copper then
        lines[#lines + 1] = L["Price: %s"]:format(HB.Money(copper))
    elseif e.price then
        lines[#lines + 1] = L["Price: %s"]:format(e.price)
    end
    if e.recipe then
        local name = HB.Plain(GetItemInfo(e.recipe)) or ("item:" .. e.recipe)
        local where = self:WhereText(e.recipe)
        lines[#lines + 1] = L["Formula: %s"]:format(name) .. (where and (" |cff40ff40" .. where .. "|r") or "")
    end
    if e.reagents then lines[#lines + 1] = self:ReagentText(e.reagents) end
    local rep = self:Field(e, "rep")
    if rep then lines[#lines + 1] = self:RepLine(rep) end
    if e.set then lines[#lines + 1] = "|cffffd200" .. L[e.set] .. "|r" end
    return lines
end

function HB:EnchantName(en)
    if en.item then
        local name = HB.Plain(GetItemInfo(en.item))
        if name then return name end
    end
    if en.spell and C_Spell and C_Spell.GetSpellName then
        local name = HB.Plain(C_Spell.GetSpellName(en.spell))
        if name then return name end
    end
    return en.name or ("item:" .. tostring(en.item))
end

function HB:EnchantIcon(en)
    if en.item and GetIcon then
        local icon = GetIcon(en.item)
        if icon then return icon end
    end
    if en.spell and C_Spell and C_Spell.GetSpellTexture then
        local icon = C_Spell.GetSpellTexture(en.spell)
        if icon then return icon end
    end
    return 136244
end

function HB:EnchantLink(en)
    if en.item then
        local _, link = GetItemInfo(en.item)
        return HB.Plain(link)
    end
    if en.spell and C_Spell and C_Spell.GetSpellLink then return HB.Plain(C_Spell.GetSpellLink(en.spell)) end
    return nil
end

function HB:EnchantSource(en)
    if en.kind == "quest" then
        return L["Quest: %s"]:format(en.quest[2]) .. ", " .. (en.npc or "") .. (en.dungeon and (", " .. en.dungeon) or "")
    end
    if en.kind == "vendor" then
        local npc = self:Field(en, "npc") or ""
        local spot = self:Field(en, "spot")
        local zone = spot and self:ZoneName(spot.map) or ""
        local text = L["Vendor: %s"]:format(npc) .. (zone ~= "" and (", " .. zone) or "")
        local quest = self:Field(en, "quest")
        if quest then text = text .. "; " .. L["or quest %s"]:format(quest[2]) end
        return text
    end
    if en.profession then return L["Crafted"] .. ": " .. L[en.profession[1]] end
    return ""
end

local function wornEnchant(inv)
    local link = HB.Plain(GetInventoryItemLink("player", inv))
    if type(link) ~= "string" then return nil end
    local id, enchant = link:match("item:(%d+):?(%d*)")
    return tonumber(id), tonumber(enchant) or 0
end

local function fits(en, id)
    if not (en.weapon or en.held or en.shield) then return true end
    if not GetInstant then return false end
    local _, _, _, equipLoc, _, class, sub = GetInstant(id)
    if en.held then return equipLoc == "INVTYPE_HOLDABLE" end
    if en.shield then return equipLoc == "INVTYPE_SHIELD" end
    return class == 2 and sub ~= nil and math.floor(en.weapon / 2 ^ sub) % 2 == 1
end

function HB:EnchantState(key)
    local list = enchantsBySlot[key]
    local slot = list and slotByKey[key]
    if not slot then return nil end
    local id, worn = wornEnchant(slot.inv[1])
    if not id then return nil end
    local possible = false
    for _, en in ipairs(list) do
        if en.enchant == worn then return "done", en end
        if not possible and self:EnchantShown(en) and fits(en, id) then possible = true end
    end
    if not possible then return nil end
    return worn > 0 and "other" or "missing"
end

function HB:EnchantFits(en)
    local id = wornEnchant(slotByKey[en.slot].inv[1])
    return not id or fits(en, id)
end

local function enchantLine(inv)
    local kind = Enum and Enum.TooltipDataLineType and Enum.TooltipDataLineType.ItemEnchantmentPermanent
    if not (kind and C_TooltipInfo and C_TooltipInfo.GetInventoryItem) then return nil end
    local data = C_TooltipInfo.GetInventoryItem("player", inv)
    for _, line in ipairs(data and data.lines or {}) do
        if HB.Plain(line.type) == kind then
            local text = HB.Plain(line.leftText)
            return text and text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") or nil
        end
    end
    return nil
end

function HB:EnchantStateText(key)
    local state = self:EnchantState(key)
    if state == "done" then return "|cff40ff40" .. L["Enchanted"] .. "|r", state end
    if state == "missing" then return "|cffff6060" .. L["Enchant missing"] .. "|r", state end
    if state == "other" then
        local line = enchantLine(slotByKey[key].inv[1])
        return "|cffffd200" .. L["Not the recommended enchant"] .. (line and (" (" .. line .. ")") or "") .. "|r", state
    end
    return nil
end

function HB:EnchantProgress()
    local done, total = 0, 0
    for _, slot in ipairs(self.SLOTS) do
        local state = self:EnchantState(slot.key)
        if state then
            total = total + 1
            if state == "done" then done = done + 1 end
        end
    end
    return done, total
end

function HB:ProgressText()
    local text = L["BiS slots: %d/%d"]:format(self:Progress())
    local done, total = self:EnchantProgress()
    if total == 0 then return text end
    return text .. "   " .. L["Enchants: %d/%d"]:format(done, total)
end

function HB:ConsumableEffect(c)
    local parts = {}
    for _, s in ipairs(c.stats or {}) do parts[#parts + 1] = L[HB.STAT_TEXTS[s[1]]]:format(s[2]) end
    if c.minutes then
        parts[#parts + 1] = L["%d min"]:format(c.minutes)
    elseif c.seconds then
        parts[#parts + 1] = L["%d sec"]:format(c.seconds)
    end
    return table.concat(parts, ", ")
end

function HB:ConsumableActive(c)
    if c.buff and C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
        local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, c.buff)
        return ok and HB.Plain(aura) ~= nil
    end
    if c.temp and C_Item and C_Item.GetWeaponEnchantInfo and Enum.WeaponSlot then
        for _, slot in pairs(Enum.WeaponSlot) do
            local ok, list = pcall(C_Item.GetWeaponEnchantInfo, slot)
            for _, info in pairs(ok and HB.Plain(list) or {}) do
                if HB.Plain(info.hasEnchant) and HB.Plain(info.enchantID) == c.temp then return true end
            end
        end
    end
    return false
end

function HB:ConsumableState(c)
    if self:ConsumableActive(c) then return "|cff40ff40" .. L["Active"] .. "|r" end
    local bags, bank = self:Count(c.item)
    if bags > 0 then return "|cffffd200" .. L["%d in your bags"]:format(bags) .. "|r" end
    if bank > 0 then return "|cffffd200" .. L["%d in your bank"]:format(bank) .. "|r" end
    return ""
end

function HB:ClashLines(c)
    local lines = {}
    for _, clash in ipairs(c.clash or {}) do
        local names = {}
        for i, id in ipairs(clash[2]) do names[i] = self:EnchantName(self.consumableByItem[id]) end
        local list = table.concat(names, ", ")
        if clash[1] == "all" then
            lines[#lines + 1] = L["Not together with: %s"]:format(list)
        else
            lines[#lines + 1] = L["%s counts only once, also given by: %s"]:format(L[self.CLASH_STATS[clash[1]]], list)
        end
    end
    return lines
end

function HB:ConsumableLines(c)
    local lines = {}
    for i, line in ipairs(self:ClashLines(c)) do lines[i] = "|cffff9040" .. line .. "|r" end
    if c.note then lines[#lines + 1] = "|cffffd200" .. L[c.note] .. "|r" end
    if c.text then lines[#lines + 1] = L[c.text] end
    if c.profession then lines[#lines + 1] = L["Crafted"] .. ": " .. L[c.profession] end
    if c.reagents then lines[#lines + 1] = self:ReagentText(c.reagents) end
    return lines
end

local lastEnchants
local function enchantsChanged()
    local now = {}
    for _, slot in ipairs(HB.SLOTS) do
        if enchantsBySlot[slot.key] then
            local _, worn = wornEnchant(slot.inv[1])
            now[#now + 1] = worn or "-"
        end
    end
    now = table.concat(now, ",")
    if now == lastEnchants then return false end
    lastEnchants = now
    return true
end

local PROFESSION_LINES = { Enchanting = 333, Leatherworking = 165, Tailoring = 197, Blacksmithing = 164 }

function HB:HasProfession(name)
    local line = PROFESSION_LINES[name]
    if not (line and GetProfessions and GetProfessionInfo) then return false end
    local a, b, c, d, e = GetProfessions()
    for _, index in pairs({ a, b, c, d, e }) do
        local ok, _, _, rank, _, _, _, skillLine = pcall(GetProfessionInfo, index)
        if ok and skillLine == line then return true, rank end
    end
    return false
end

function HB:KnowsEnchant(en)
    local spell = en.spell
    if not spell then return false end
    if self.db and self.db.recipes and self.db.recipes[spell] then return true end
    if IsPlayerSpell then
        local ok, known = pcall(IsPlayerSpell, spell)
        if ok and known then return true end
    end
    return false
end

function HB:EnchantSelf(en)
    return en.kind ~= "craft" or self:KnowsEnchant(en)
end

function HB:ScanRecipes()
    local T = C_TradeSkillUI
    if not (self.db and T and T.GetAllRecipeIDs and T.GetRecipeInfo) then return end
    local ok, ids = pcall(T.GetAllRecipeIDs)
    if not ok or type(ids) ~= "table" then return end
    local wanted = {}
    for _, spec in ipairs(specs) do
        for _, en in ipairs(spec.enchants or {}) do
            if en.spell then wanted[en.spell] = true end
        end
    end
    self.db.recipes = self.db.recipes or {}
    local changed = false
    for _, id in ipairs(ids) do
        if wanted[id] then
            local info = T.GetRecipeInfo(id)
            local learned = (info and info.learned) and true or nil
            if self.db.recipes[id] ~= learned then
                self.db.recipes[id] = learned
                changed = true
            end
        end
    end
    if changed then self:Changed() end
end

function HB:EnchantLines(en)
    local lines = {}
    if en.note then lines[#lines + 1] = "|cffffd200" .. L[en.note] .. "|r" end
    if en.copper then lines[#lines + 1] = L["Price: %s"]:format(HB.Money(en.copper)) end
    if en.rep then lines[#lines + 1] = self:RepLine(en.rep) end
    local quest = self:Field(en, "quest")
    if quest and self:ChainState(quest[1]) == "done" then lines[#lines + 1] = "|cff40ff40" .. L["Quest done"] .. "|r" end
    local where = en.item and self:WhereText(en.item)
    if where then lines[#lines + 1] = "|cffffd200" .. where .. "|r" end
    if en.kind == "craft" and en.profession then
        local prof = L[en.profession[1]]
        if self:KnowsEnchant(en) then
            lines[#lines + 1] = "|cff40ff40" .. L["You can make this yourself."] .. "|r"
        elseif self:HasProfession(en.profession[1]) then
            lines[#lines + 1] = "|cffffd200" .. L["You have %s, the recipe is missing."]:format(prof) .. "|r"
        else
            lines[#lines + 1] = "|cffbbbbbb" .. L["Ask a player with %s."]:format(prof) .. "|r"
        end
    end
    if en.reagents then lines[#lines + 1] = self:ReagentText(en.reagents) end
    return lines
end

function HB:OpenEnchantJournal(en)
    local FDJ = journal()
    if not FDJ then
        HB.Print(L["Dungeon Journal is not loaded."])
        return
    end
    if en.item and FDJ.GetItemSource and FDJ.GetItemSource(en.item) and FDJ.OpenItemSource and FDJ.OpenItemSource(en.item) then return end
    if en.dungeon and en.quest and FDJ.OpenQuestFromWorldMap then
        pcall(FDJ.OpenQuestFromWorldMap, en.dungeon, en.quest[1])
    elseif en.dungeon then
        self:OpenDungeon(en.dungeon)
    end
end

function HB:EnchantHasJournal(en)
    local FDJ = journal()
    if not FDJ then return false end
    if en.item and FDJ.GetItemSource and FDJ.GetItemSource(en.item) then return true end
    return en.dungeon ~= nil and FDJ.DB ~= nil and FDJ.DB[en.dungeon] ~= nil
end

function HB:SetWaypoint(spot)
    if not spot then return end
    local x, y = spot.x / 100, spot.y / 100
    local zone = self:ZoneName(spot.map)
    if TomTom and TomTom.AddWaypoint then
        pcall(TomTom.AddWaypoint, TomTom, spot.map, x, y, { title = spot.label, from = HB.TITLE })
    end
    if C_Map and C_Map.SetUserWaypoint and UiMapPoint and (not C_Map.CanSetUserWaypointOnMap or C_Map.CanSetUserWaypointOnMap(spot.map)) then
        C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(spot.map, x, y))
        if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
        HB.Print(L["Waypoint set: %s, %s %.1f %.1f"]:format(spot.label or "", zone, spot.x, spot.y))
    elseif not (TomTom and TomTom.AddWaypoint) then
        HB.Print(L["No waypoint possible on this map."])
    end
end


function HB:JournalKey(e)
    if e.kind == "pvp" then return "HONOR" end
    local rep = self:Field(e, "rep")
    if rep and e.pvp then return self.PVP_KEYS[rep.faction] end
    return nil
end

local function tier05Page(FDJ)
    local page = FDJ.TIER05_PAGE or "Tier 0.5"
    if FDJ.DB and FDJ.DB[page] and FDJ.OpenQuestFromWorldMap then return page end
    return nil
end

function HB:HasJournal(e)
    local FDJ = journal()
    if not FDJ then return false end
    if e.t05 and tier05Page(FDJ) then return true end
    if self:JournalKey(e) and FDJ.OpenPvPRewards and FDJ.OpenPvPPage then return true end
    if FDJ.GetItemSource and FDJ.GetItemSource(self:ItemID(e)) then return true end
    return e.dungeon ~= nil and FDJ.DB ~= nil and FDJ.DB[e.dungeon] ~= nil and FDJ.OpenBossPage ~= nil
end

local function showJournal(FDJ)
    local frame = _G.ForeverDungeonJournalFrame
    if frame and not frame:IsShown() and FDJ.ToggleJournal then FDJ.ToggleJournal() end
end

function HB:OpenDungeon(dungeon, boss)
    local FDJ = journal()
    if not (FDJ and FDJ.DB and FDJ.DB[dungeon] and FDJ.OpenBossPage) then return false end
    local index = 1
    local wanted = boss and boss:match("^([^/]-)%s*/") or boss
    for i, b in ipairs(FDJ.DB[dungeon].bosses or {}) do
        if type(b) == "table" and b.name == wanted then index = i break end
    end
    showJournal(FDJ)
    return pcall(FDJ.OpenBossPage, dungeon, index)
end

function HB:OpenJournal(e)
    local FDJ = journal()
    if not FDJ then
        HB.Print(L["Dungeon Journal is not loaded."])
        return
    end
    local key = self:JournalKey(e)
    if key and FDJ.OpenPvPPage and FDJ.OpenPvPRewards then
        pcall(FDJ.OpenPvPPage)
        pcall(FDJ.OpenPvPRewards, key, self.faction)
        return
    end
    local page = e.t05 and tier05Page(FDJ)
    if page then
        showJournal(FDJ)
        pcall(FDJ.OpenQuestFromWorldMap, page, self:Field(e, "t05"))
        return
    end
    local id = self:ItemID(e)
    if FDJ.GetItemSource and FDJ.GetItemSource(id) and FDJ.OpenItemSource and FDJ.OpenItemSource(id) then return end
    if e.dungeon then self:OpenDungeon(e.dungeon, e.boss) end
end

function HB:ChainState(questID)
    local done = C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(questID)
    if done then return "done" end
    if C_QuestLog and C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(questID) then return "active" end
    return nil
end

function HB:QuestTitle(q)
    local title = C_QuestLog and C_QuestLog.GetTitleForQuestID and HB.Plain(C_QuestLog.GetTitleForQuestID(q[1]))
    if type(title) == "string" and title ~= "" then return title end
    return q[2]
end

function HB:ChainLine(chain)
    if not chain or #chain == 0 then return nil end
    local nextStep
    for i, q in ipairs(chain) do
        local st = self:ChainState(q[1])
        if st == "active" then
            return "|cff40c0ff" .. L["In your quest log: %s (%d/%d)"]:format(self:QuestTitle(q), i, #chain) .. "|r"
        elseif st ~= "done" and not nextStep then
            nextStep = i
        end
    end
    if not nextStep then return "|cff40ff40" .. L["Quest chain done"] .. "|r" end
    return "|cffbbbbbb" .. L["Next quest: %s (%d/%d)"]:format(self:QuestTitle(chain[nextStep]), nextStep, #chain) .. "|r"
end

local bankOpen = false

local function bankBags()
    local list, seen = {}, {}
    local function add(b)
        if type(b) == "number" and not seen[b] then
            seen[b] = true
            list[#list + 1] = b
        end
    end
    add(BANK_CONTAINER or -1)
    if Enum and type(Enum.BagIndex) == "table" then
        for k, v in pairs(Enum.BagIndex) do
            if type(k) == "string" and k:find("Bank") and not k:find("Account") then add(v) end
        end
    end
    if NUM_BANKBAGSLOTS then
        local first = (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) + 1
        for b = first, first + NUM_BANKBAGSLOTS - 1 do add(b) end
    end
    return list
end

function HB:ScanBank()
    local C = C_Container
    if not (C and C.GetContainerNumSlots and C.GetContainerItemInfo) then return end
    local found, slots = {}, 0
    for _, bag in ipairs(bankBags()) do
        local n = C.GetContainerNumSlots(bag) or 0
        slots = slots + n
        for slot = 1, n do
            local info = C.GetContainerItemInfo(bag, slot)
            local id = info and info.itemID
            if id then found[id] = (found[id] or 0) + (info.stackCount or 1) end
        end
    end
    if slots == 0 then return end
    self.db.bank = found
    self.db.bankAt = time()
    self:Changed()
end

function HB:ScanMerchant()
    local count = GetMerchantNumItems and GetMerchantNumItems() or 0
    for i = 1, count do
        local id = GetMerchantItemID and HB.Plain(GetMerchantItemID(i))
        if id and byID[id] then
            local parts = {}
            local price
            if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
                local info = C_MerchantFrame.GetItemInfo(i)
                price = info and HB.Plain(info.price)
            elseif GetMerchantItemInfo then
                local _, _, p = GetMerchantItemInfo(i)
                price = HB.Plain(p)
            end
            if price and price > 0 then parts[#parts + 1] = HB.Money(price) end
            local costs = GetMerchantItemCostInfo and GetMerchantItemCostItem and GetMerchantItemCostInfo(i) or 0
            for j = 1, costs do
                local texture, value, link, name = GetMerchantItemCostItem(i, j)
                texture, value, link, name = HB.Plain(texture), HB.Plain(value), HB.Plain(link), HB.Plain(name)
                if value and value > 0 then
                    local label = name or (link and link:match("%[(.-)%]")) or ""
                    parts[#parts + 1] = value .. " " .. (texture and ("|T" .. texture .. ":0|t ") or "") .. label
                end
            end
            if #parts > 0 then self.db.costs[id] = table.concat(parts, " + ") end
        end
    end
end

local pending = false
function HB:Changed()
    HB.version = HB.version + 1
    if pending then return end
    pending = true
    C_Timer.After(0.2, function()
        pending = false
        if HB.Window.Refresh then HB.Window:Refresh() end
        if HB.UpdatePaperDoll then HB:UpdatePaperDoll() end
        if HB.RefreshTracker then HB.RefreshTracker() end
    end)
end

local function setFlag(key, label, value)
    if value == nil then value = not HB.db[key] end
    HB.db[key] = value
    HB.Print(L[label]:format(value and L["on"] or L["off"]))
    HB:Changed()
end

HB.SetFlag = setFlag

local function requestItems()
    local load = C_Item and C_Item.RequestLoadItemDataByID
    if not load then return end
    for _, e in ipairs(HB.Items) do
        if HB:Owns(e) then load(HB:ItemID(e)) end
        if e.marks then load(e.marks[1]) end
        if e.recipe then load(e.recipe) end
        if e.trade then load(e.trade) end
        if type(e.upgrade) == "table" then
            for _, id in ipairs(e.upgrade) do load(id) end
        elseif e.upgrade then
            load(e.upgrade)
        end
        for _, r in ipairs(e.reagents or {}) do load(r[1]) end
        for _, r in ipairs(e.bring or {}) do load(r[1]) end
    end
    for _, en in ipairs(HB.Enchants) do
        if en.item then load(en.item) end
        for _, r in ipairs(en.reagents or {}) do load(r[1]) end
    end
    for _, c in ipairs(HB.Consumables) do
        load(c.item)
        for _, r in ipairs(c.reagents or {}) do load(r[1]) end
    end
end

local function treePoints()
    local S, T = C_SpecializationInfo, C_Traits
    if not (S and S.GetActiveSpecGroup and S.GetCombatConfigIDForSpecGroup and T and T.GetConfigInfo and T.GetGroupDisplayInfoByTreeID and T.GetGroupCurrencyInfo) then return nil end
    local group = S.GetActiveSpecGroup()
    local config = group and S.GetCombatConfigIDForSpecGroup(group)
    local info = config and T.GetConfigInfo(config)
    local tree = info and info.treeIDs and info.treeIDs[1]
    local trees = tree and T.GetGroupDisplayInfoByTreeID(tree)
    if not trees or #trees == 0 then return nil end
    table.sort(trees, function(a, b) return a.orderIndex < b.orderIndex end)
    local ids, spent, points = {}, {}, {}
    for i, t in ipairs(trees) do ids[i] = t.groupID end
    for _, g in ipairs(T.GetGroupCurrencyInfo(config, ids) or {}) do
        local currency = g.currencyInfos and g.currencyInfos[1]
        spent[g.traitNodeGroupID] = currency and currency.spent
    end
    for i, id in ipairs(ids) do points[i] = spent[id] or 0 end
    return points
end

local function twins(spec)
    local list = {}
    for _, other in ipairs(specs) do
        if other.tree == spec.tree then list[#list + 1] = other end
    end
    return list
end

local function talentSpec()
    local ok, points = pcall(treePoints)
    if not (ok and points) then return HB.SPEC end
    local best, most = HB.SPEC, points[HB.SPEC.tree] or 0
    for _, spec in ipairs(specs) do
        local n = points[spec.tree] or 0
        if n > most then best, most = spec, n end
    end
    return best
end

local function wantedSpec()
    HB.formChoice = nil
    for _, spec in ipairs(specs) do
        if spec.title == HB.db.spec then return spec end
    end
    local best = talentSpec()
    local list = twins(best)
    if #list < 2 then return best end
    for _, spec in ipairs(list) do
        if spec.title == HB.db.form then return spec end
    end
    HB.formChoice = list
    return best
end

local function staged(spec)
    local lists = stageLists[spec.title]
    return lists and (lists[HB.db.stage or "preraid"] or lists.preraid) or spec
end

function HB:WithList(title, fn)
    local current, target = self.SPEC, nil
    for _, spec in ipairs(specs) do
        if spec.title == title then target = staged(spec) end
    end
    if not target or target == current then return fn() end
    useSpec(target)
    local ok, result = pcall(fn)
    useSpec(current)
    if not ok then error(result, 0) end
    return result
end

function HB:Stages()
    local list, lists = {}, stageLists[self.SPEC.title] or {}
    for _, key in ipairs(self.STAGES) do
        if lists[key] then list[#list + 1] = key end
    end
    return list
end

function HB:ChooseStage(key)
    self.db.stage = key ~= "preraid" and key or nil
    self:UpdateSpec()
end

function HB:Sets()
    return setsOf(self.SPEC)
end

function HB:ChooseSet(name)
    self.db.sets = self.db.sets or {}
    self.db.sets[setKey(self.SPEC)] = name
    self:UpdateSpec(true)
end

function HB:UpdateSpec(force)
    local spec = staged(#specs < 2 and specs[1] or wantedSpec())
    if spec == self.SPEC and not force then return false end
    useSpec(spec)
    compartment.icon = self.ICON
    requestItems()
    self.Window:SpecChanged()
    self:UpdateOpener()
    self:UpdateMinimapIcon()
    self:Changed()
    return true
end

function HB:ChooseSpec(title)
    self.db.spec = title
    for _, spec in ipairs(specs) do
        if spec.title == title and #twins(spec) > 1 then self.db.form = title end
    end
    self:UpdateSpec()
end

function HB:ChooseForm(title)
    self.db.form = title
    self:UpdateSpec()
end

function HB:SpecReport()
    local lines = { "list " .. tostring(self.SPEC and self.SPEC.title) .. ", chosen " .. tostring(self.db.spec) .. ", form " .. tostring(self.db.form) .. ", stage " .. tostring(self.db.stage) }
    for _, spec in ipairs(specs) do lines[#lines + 1] = "has " .. spec.title .. " tree " .. tostring(spec.tree) end
    local ok, points = pcall(treePoints)
    lines[#lines + 1] = "points " .. (ok and points and table.concat(points, " ") or "none (" .. tostring(points) .. ")")
    pcall(function()
        local S, T = C_SpecializationInfo, C_Traits
        local group = S.GetActiveSpecGroup()
        local config = S.GetCombatConfigIDForSpecGroup(group)
        local info = config and T.GetConfigInfo(config)
        local tree = info and info.treeIDs and info.treeIDs[1]
        lines[#lines + 1] = "group " .. tostring(group) .. " config " .. tostring(config) .. " tree " .. tostring(tree)
        for i, t in ipairs(tree and T.GetGroupDisplayInfoByTreeID(tree) or {}) do
            lines[#lines + 1] = i .. ": group " .. tostring(t.groupID) .. " order " .. tostring(t.orderIndex) .. " " .. tostring(t.displayName)
        end
    end)
    return lines
end

local TALENT_EVENTS = { PLAYER_TALENT_UPDATE = true, ACTIVE_TALENT_GROUP_CHANGED = true, TRAIT_CONFIG_UPDATED = true, TRAIT_CONFIG_LIST_UPDATED = true }

local SLASH_KEY = addonName:upper()
for i, cmd in ipairs(HB.SLASH) do _G["SLASH_" .. SLASH_KEY .. i] = cmd end
SlashCmdList[SLASH_KEY] = function(msg)
    msg = (HB.Plain(msg) or ""):lower():match("^%s*(.-)%s*$")
    if msg == "plan" then
        HB.Window:Show("plan")
    elseif msg == "consumables" or msg == "cons" then
        HB.Window:Show("consumables")
    elseif msg == "talents" then
        HB.Window:Show("talents")
    elseif msg == "pvp" then
        setFlag("pvp", "PvP items: %s")
    elseif msg == "rep" then
        setFlag("rep", "Reputation items: %s")
    elseif msg == "craft" then
        setFlag("craft", "Profession items: %s")
    elseif msg == "minimap" then
        HB:ToggleMinimap()
    elseif msg == "worse" then
        setFlag("hideWorse", "Hide worse items: %s")
    elseif msg == "coins" then
        setFlag("coins", "Coin items: %s")
    elseif msg == "quests" or msg == "quest" then
        setFlag("quests", "Quest items: %s")
    elseif msg == "glow" then
        setFlag("journalGlow", "Dungeon Journal glow: %s")
    elseif msg == "doll" then
        setFlag("paperdoll", "Character frame marks: %s")
    elseif msg == "foil" then
        local on = not (HB.db.foilTip or HB.db.foilIcon)
        setFlag("foilTip", "Glass effect on tooltips: %s", on)
        setFlag("foilIcon", "Glass effect on icons: %s", on)
    elseif msg == "foil tooltip" then
        setFlag("foilTip", "Glass effect on tooltips: %s")
    elseif msg == "foil icon" then
        setFlag("foilIcon", "Glass effect on icons: %s")
    elseif msg == "spec" then
        for _, line in ipairs(HB:SpecReport()) do HB.Print(line) end
    elseif msg == "help" then
        HB.Print(L["Commands: /bis, /bis plan, /bis consumables, /bis pvp, /bis rep, /bis craft, /bis coins, /bis quests, /bis worse, /bis glow, /bis doll, /bis foil, /bis foil tooltip, /bis foil icon, /bis minimap"])
    else
        HB.Window:Toggle()
    end
end

_G[addonName .. "_Toggle"] = function()
    HB.Window:Toggle()
end
addCompartment(HB.ICON, _G[addonName .. "_Toggle"])

local events = CreateFrame("Frame")
HB.events = events
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGIN" then
        local saved = addonName .. "CharDB"
        _G[saved] = _G[saved] or {}
        local db = _G[saved]
        for k, v in pairs(defaults) do
            if db[k] == nil then db[k] = v end
        end
        db.costs = db.costs or {}
        HB.db = db
        local faction = HB.Plain(UnitFactionGroup("player"))
        if faction == "Alliance" or faction == "Horde" then HB.faction = faction end
        if not HB:UpdateSpec(db.sets ~= nil) then requestItems() end
        if #specs > 1 then
            for name in pairs(TALENT_EVENTS) do pcall(events.RegisterEvent, events, name) end
        end
        events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
        events:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
        events:RegisterEvent("BAG_UPDATE_DELAYED")
        events:RegisterEvent("QUEST_TURNED_IN")
        events:RegisterEvent("QUEST_ACCEPTED")
        events:RegisterEvent("QUEST_REMOVED")
        events:RegisterEvent("UPDATE_FACTION")
        events:RegisterEvent("GET_ITEM_INFO_RECEIVED")
        events:RegisterEvent("MERCHANT_SHOW")
        events:RegisterEvent("CURRENCY_DISPLAY_UPDATE")
        for _, name in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "NEW_RECIPE_LEARNED", "SKILL_LINES_CHANGED" }) do
            pcall(events.RegisterEvent, events, name)
        end
        for _, name in ipairs({ "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED", "PLAYERBANKBAGSLOTS_CHANGED" }) do
            pcall(events.RegisterEvent, events, name)
        end
        if HB.InitTooltip then HB:InitTooltip() end
        if HB.InitPaperDoll then HB:InitPaperDoll() end
        if HB.InitFoil then HB:InitFoil() end
        if HB.InitDungeonGlow then HB:InitDungeonGlow() end
        if HB.InitMinimap then HB:InitMinimap() end
    elseif TALENT_EVENTS[event] then
        HB:UpdateSpec()
    elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_LIST_UPDATE" or event == "NEW_RECIPE_LEARNED" then
        HB:ScanRecipes()
        if event == "NEW_RECIPE_LEARNED" then HB:Changed() end
    elseif event == "BANKFRAME_OPENED" then
        bankOpen = true
        HB:ScanBank()
        C_Timer.After(0.5, function() if bankOpen then HB:ScanBank() end end)
    elseif event == "BANKFRAME_CLOSED" then
        bankOpen = false
    elseif event == "PLAYERBANKSLOTS_CHANGED" or event == "PLAYERBANKBAGSLOTS_CHANGED" or event == "BAG_UPDATE_DELAYED" then
        if bankOpen then HB:ScanBank() end
        HB:Changed()
    elseif event == "UNIT_INVENTORY_CHANGED" then
        if enchantsChanged() then HB:Changed() end
    elseif event == "MERCHANT_SHOW" then
        HB:ScanMerchant()
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        local id = ...
        if HB.Window.IsShown and HB.Window:IsShown() then HB:Changed() end
    else
        HB:Changed()
    end
end)
