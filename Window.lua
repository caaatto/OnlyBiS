local addonName, HB = ...
if HB.off then return end
local L = HB.L

local Window = {}
HB.Window = Window

local WIDTH, HEIGHT = 760, 552
local ROWS_TOP = 37
local LEFT_W = 200
local TOP = 56
local DETAIL_W = WIDTH - LEFT_W - 4 - 4 - 6 - 6 - 30
local PLAN_W = WIDTH - 4 - 6 - 6 - 30
local SLOT_NAMES = {
    [1] = "HeadSlot", [2] = "NeckSlot", [3] = "ShoulderSlot", [15] = "BackSlot", [5] = "ChestSlot",
    [9] = "WristSlot", [10] = "HandsSlot", [6] = "WaistSlot", [7] = "LegsSlot", [8] = "FeetSlot",
    [11] = "Finger0Slot", [13] = "Trinket0Slot", [16] = "MainHandSlot", [17] = "SecondaryHandSlot", [18] = "RangedSlot",
}

local frame, left, right, planInset, detail, plan, goodsInset, goods, talentInset
local slotRows, cards, groups, goodsTitles, goodsRows, setIcons = {}, {}, {}, {}, {}, {}
local selected = "HEAD"
local view = "gear"
local expanded = {}

local function text(parent, font)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    fs:SetJustifyH("LEFT")
    return fs
end

local function panelButton(parent, label, onClick, minWidth)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetText(label)
    b:SetHeight(22)
    local fs = b:GetFontString()
    b:SetWidth(math.max(minWidth or 70, (fs and fs:GetStringWidth() or 50) + 24))
    b:SetScript("OnClick", onClick)
    return b
end

local function hideTooltip()
    GameTooltip:Hide()
end

local function itemEnter(self)
    local en = self.enchant
    if en then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if en.item then
            GameTooltip:SetItemByID(en.item)
        elseif en.spell then
            GameTooltip:SetSpellByID(en.spell)
        end
        GameTooltip:Show()
        return
    end
    if not self.entry then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(HB:ItemID(self.entry))
    GameTooltip:Show()
end

local function itemClick(self)
    local link
    if self.enchant then
        link = HB:EnchantLink(self.enchant)
    else
        link = self.entry and HB:Link(self.entry)
    end
    if link and HandleModifiedItemClick then HandleModifiedItemClick(link) end
end

local function slotTexture(inv)
    local name = SLOT_NAMES[inv]
    if not name or not GetInventorySlotInfo then return nil end
    local ok, _, texture = pcall(GetInventorySlotInfo, name)
    return ok and texture or nil
end

local FILTERS = {
    { "pvp", "PvP items", "Show items that need honor or battleground marks." },
    { "rep", "Reputation items", "Show items that need a reputation standing." },
    { "craft", "Profession items", "Show crafted items. Enchants are always listed, any enchanter can apply them." },
    { "coins", "Coin items", "Show items bought with Tarnished Undermine Real." },
    { "quests", "Quest items", "Show items and enchants you get from quests, Tier 0.5 included." },
    { "hideWorse", "Hide worse items", "Only list items up to the best one you already own." },
    { "tooltip", "Tooltips", "Add the BiS rank and source to item tooltips." },
    { "journalGlow", "Dungeon Journal glow", "Bosses and loot that still drop BiS or Great items for you glow in the Dungeon Journal." },
    { "foilTip", "Glass effect on tooltips", "The tooltip of a worn item shines like a holo card if it has a recommended enchant. Without one it looks like frosted glass." },
    { "foilIcon", "Glass effect on icons", "The icon of a worn item shines like a holo card when you hover it, if it has a recommended enchant. Without one it looks like frosted glass." },
}

local popup
local popupItems = {}
local popupRoot = {}

function popupRoot:CreateTitle(text)
    popupItems[#popupItems + 1] = { text = text, title = true }
end

function popupRoot:CreateRadio(text, isSelected, onSelect)
    popupItems[#popupItems + 1] = { text = text, isSelected = isSelected, onSelect = onSelect }
end

function popupRoot:CreateCheckbox(text, isSelected, onSelect, tip)
    popupItems[#popupItems + 1] = { text = text, isSelected = isSelected, onSelect = onSelect, tip = tip, keep = true }
end

local function popupMarks()
    for i, item in ipairs(popupItems) do
        local row = popup.rows[i]
        row.mark:SetShown(not item.title and item.isSelected() and true or false)
    end
end

local function popupClick(self)
    local item = self.item
    if not item or item.title then return end
    if PlaySound and SOUNDKIT then PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON) end
    if not item.keep then popup:Hide() end
    item.onSelect()
    if item.keep and popup:IsShown() then popupMarks() end
end

local function popupEnter(self)
    local item = self.item
    if not (item and item.tip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(item.text)
    GameTooltip:AddLine(item.tip, 1, 0.82, 0, true)
    GameTooltip:Show()
end

local function popupRow(i)
    local row = popup.rows[i]
    if row then return row end
    row = CreateFrame("Button", nil, popup)
    row:SetHeight(20)
    row:SetPoint("TOPLEFT", popup, "TOPLEFT", 8, -8 - (i - 1) * 20)
    row:SetPoint("RIGHT", popup, "RIGHT", -8, 0)
    row.mark = row:CreateTexture(nil, "ARTWORK")
    row.mark:SetSize(16, 16)
    row.mark:SetPoint("LEFT", row, "LEFT", 0, 0)
    row.mark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    row.label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.label:SetPoint("LEFT", row, "LEFT", 20, 0)
    row.label:SetJustifyH("LEFT")
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row:SetScript("OnClick", popupClick)
    row:SetScript("OnEnter", popupEnter)
    row:SetScript("OnLeave", hideTooltip)
    popup.rows[i] = row
    return row
end

local function popupOutside(self)
    if self:IsMouseOver() or (self.owner and self.owner:IsMouseOver()) then return end
    self:Hide()
end

local function popupHidden(self)
    self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
    self.owner = nil
    GameTooltip:Hide()
end

local function openMenu(owner, build)
    if popup and popup:IsShown() and popup.owner == owner then
        popup:Hide()
        return
    end
    if not popup then
        local ok, made = pcall(CreateFrame, "Frame", nil, UIParent, "TooltipBackdropTemplate")
        popup = ok and made or CreateFrame("Frame", nil, UIParent)
        popup.rows = {}
        popup:SetFrameStrata("FULLSCREEN_DIALOG")
        popup:SetClampedToScreen(true)
        popup:EnableMouse(true)
        popup:SetScript("OnEvent", popupOutside)
        popup:SetScript("OnHide", popupHidden)
        popup:Hide()
    end
    wipe(popupItems)
    build(popupRoot)
    if #popupItems == 0 then return end
    local width = 0
    for i, item in ipairs(popupItems) do
        local row = popupRow(i)
        row.item = item
        row.label:SetFontObject(item.title and "GameFontNormal" or "GameFontHighlight")
        row.label:SetText(item.text)
        row:SetEnabled(not item.title)
        row:Show()
        width = math.max(width, row.label:GetStringWidth() or 0)
    end
    for i = #popupItems + 1, #popup.rows do popup.rows[i]:Hide() end
    popup:SetParent(frame or UIParent)
    popup:SetFrameStrata("FULLSCREEN_DIALOG")
    popup:SetSize(width + 44, #popupItems * 20 + 16)
    popup:ClearAllPoints()
    popup:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -2)
    popup.owner = owner
    popupMarks()
    popup:Show()
    pcall(popup.RegisterEvent, popup, "GLOBAL_MOUSE_DOWN")
end

local function filterMenu(root)
    for _, f in ipairs(FILTERS) do
        local key = f[1]
        root:CreateCheckbox(L[f[2]], function() return HB.db[key] and true or false end, function()
            HB.db[key] = not HB.db[key]
            HB:Changed()
        end, L[f[3]])
    end
end

local function specMenu(root)
    root:CreateRadio(L["Follow your talents"], function() return HB.db.spec == nil end, function() HB:ChooseSpec(nil) end)
    for _, spec in ipairs(HB.ClassSpecs) do
        local title = spec.title
        root:CreateRadio(L[title], function() return HB.db.spec == title end, function() HB:ChooseSpec(title) end)
    end
end

local function formMenu(root)
    if not HB.formChoice then return end
    root:CreateTitle(L["Which list do you want?"])
    for _, spec in ipairs(HB.formChoice) do
        local title = spec.title
        root:CreateRadio(L[title], function() return false end, function() HB:ChooseForm(title) end)
    end
end

local function stageMenu(root)
    for _, key in ipairs(HB:Stages()) do
        root:CreateRadio(L[HB.STAGE_NAMES[key]], function() return HB.STAGE == key end, function() HB:ChooseStage(key) end)
    end
end

local function setMenu(root)
    root:CreateRadio(L[HB.SET_DEFAULT], function() return HB.SET == nil end, function() HB:ChooseSet(nil) end)
    for _, set in ipairs(HB:Sets()) do
        local name = set.name
        root:CreateRadio(name, function() return HB.SET ~= nil and HB.SET.name == name end, function() HB:ChooseSet(name) end)
    end
end

local function menuButton(parent, label, build, width)
    local b = panelButton(parent, label, function(self) openMenu(self, build) end, width)
    b.menu = build
    return b
end

local function newSlotRow(index)
    local row = CreateFrame("Button", nil, left)
    row:SetHeight(28)
    row:SetPoint("TOPLEFT", left, "TOPLEFT", 4, -ROWS_TOP - (index - 1) * 29)
    row:SetPoint("RIGHT", left, "RIGHT", -4, 0)
    row.sel = row:CreateTexture(nil, "BACKGROUND")
    row.sel:SetAllPoints()
    row.sel:SetTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")
    row.sel:SetBlendMode("ADD")
    row.sel:SetVertexColor(1, 0.82, 0, 0.55)
    row.sel:Hide()
    row.buy = row:CreateTexture(nil, "BACKGROUND")
    row.buy:SetAllPoints()
    row.buy:SetTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")
    row.buy:SetBlendMode("ADD")
    row.buy:SetVertexColor(0.2, 1, 0.3, 0.7)
    row.buy:Hide()
    row.pulse = row:CreateAnimationGroup()
    row.pulse:SetLooping("BOUNCE")
    local fade = row.pulse:CreateAnimation("Alpha")
    fade:SetTarget(row.buy)
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0.25)
    fade:SetDuration(0.8)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(24, 24)
    row.icon:SetPoint("LEFT", 2, 0)
    row.name = text(row, "GameFontNormal")
    row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 6, 0)
    row.enchant = row:CreateTexture(nil, "OVERLAY")
    row.enchant:SetSize(12, 12)
    row.enchant:SetPoint("LEFT", row.name, "RIGHT", 5, 0)
    row.enchant:Hide()
    row:SetScript("OnEnter", function(self)
        local state = HB:EnchantStateText(self.slot.key)
        if not state then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L[self.slot.label], 1, 1, 1)
        GameTooltip:AddLine(state)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", hideTooltip)
    row.sub = text(row, "GameFontHighlightSmall")
    row.sub:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 6, 0)
    row.sub:SetPoint("RIGHT", row, "RIGHT", -22, 0)
    row.sub:SetWordWrap(false)
    row.mark = row:CreateTexture(nil, "OVERLAY")
    row.mark:SetSize(16, 16)
    row.mark:SetPoint("RIGHT", -4, 0)
    row:SetScript("OnClick", function(self)
        selected = self.slot.key
        Window:Refresh()
    end)
    return row
end

local function newCard()
    local c = CreateFrame("Button", nil, detail)
    c:SetWidth(DETAIL_W)
    c.bg = c:CreateTexture(nil, "BACKGROUND")
    c.bg:SetAllPoints()
    c.bg:SetColorTexture(1, 1, 1, 0.045)
    c.stripe = c:CreateTexture(nil, "BORDER")
    c.stripe:SetWidth(3)
    c.stripe:SetPoint("TOPLEFT")
    c.stripe:SetPoint("BOTTOMLEFT")
    c.iconButton = CreateFrame("Button", nil, c)
    c.iconButton:SetSize(34, 34)
    c.iconButton:SetPoint("TOPLEFT", 9, -6)
    c.iconButton:SetScript("OnEnter", itemEnter)
    c.iconButton:SetScript("OnLeave", hideTooltip)
    c.iconButton:SetScript("OnClick", itemClick)
    c.icon = c.iconButton:CreateTexture(nil, "ARTWORK")
    c.icon:SetAllPoints()
    c.iconButton.icon = c.icon
    c.border = c.iconButton:CreateTexture(nil, "OVERLAY")
    c.border:SetTexture("Interface\\Common\\WhiteIconFrame")
    c.border:SetAllPoints()
    c.name = text(c, "GameFontNormal")
    c.name:SetPoint("TOPLEFT", c.iconButton, "TOPRIGHT", 8, -1)
    c.name:SetWordWrap(false)
    c.rank = text(c, "GameFontNormalSmall")
    c.rank:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -3)
    c.rank:SetWordWrap(false)
    c.source = text(c, "GameFontHighlightSmall")
    c.source:SetPoint("TOPLEFT", c.rank, "BOTTOMLEFT", 0, -3)
    c.source:SetWidth(DETAIL_W - 62)
    c.info = text(c, "GameFontHighlightSmall")
    c.info:SetPoint("TOPLEFT", c.source, "BOTTOMLEFT", 0, -3)
    c.info:SetWidth(DETAIL_W - 62)
    c.info:SetJustifyV("TOP")
    c.info:SetSpacing(2)
    c.info:SetTextColor(0.75, 0.75, 0.75)
    c.wp = panelButton(c, L["Waypoint"], function(self)
        local p = self:GetParent()
        HB:SetWaypoint(HB:Field(p.enchant or p.entry, "spot"))
    end)
    c.journal = panelButton(c, L["Journal"], function(self)
        local p = self:GetParent()
        if p.enchant then HB:OpenEnchantJournal(p.enchant) else HB:OpenJournal(p.entry) end
    end)
    c.quests = panelButton(c, L["Quests"], function(self)
        local e = self:GetParent().entry
        expanded[e] = not expanded[e]
        Window:Refresh()
    end)
    c.steps = {}
    c:SetScript("OnEnter", itemEnter)
    c:SetScript("OnLeave", hideTooltip)
    c:SetScript("OnClick", itemClick)
    return c
end

local function stepEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(self.questName or "", 1, 1, 1)
    GameTooltip:AddLine(L["Click a step to set a waypoint to the start."], nil, nil, nil, true)
    GameTooltip:Show()
end

local function stepClick(self)
    local c = self:GetParent()
    HB:SetWaypoint(HB:Field(c.entry, "spot"))
end

local function step(c, i)
    local s = c.steps[i]
    if s then return s end
    s = CreateFrame("Button", nil, c)
    s:SetHeight(15)
    s:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    s.label = text(s, "GameFontHighlightSmall")
    s.label:SetPoint("LEFT", 2, 0)
    s.label:SetPoint("RIGHT", -2, 0)
    s.label:SetWordWrap(false)
    s:SetScript("OnEnter", stepEnter)
    s:SetScript("OnLeave", hideTooltip)
    s:SetScript("OnClick", stepClick)
    c.steps[i] = s
    return s
end

local function stateText(state)
    if state == "equipped" then return "|cff40ff40" .. L["Equipped"] .. "|r" end
    if state == "hand" then return "|cffffd200" .. L["In your other hand"] .. "|r" end
    if state == "owned" then return "|cffffd200" .. L["In your bags"] .. "|r" end
    if state == "bank" then return "|cffffd200" .. L["In your bank"] .. "|r" end
    return ""
end

local function placeButtons(c, list)
    local prev
    local width = 0
    for _, b in ipairs({ c.wp, c.journal, c.quests }) do b:Hide() end
    for _, b in ipairs(list) do
        b:ClearAllPoints()
        if prev then b:SetPoint("RIGHT", prev, "LEFT", -3, 0) else b:SetPoint("TOPRIGHT", c, "TOPRIGHT", -6, -6) end
        b:Show()
        width = width + (b:GetWidth() or 70) + 3
        prev = b
    end
    local w = math.max(80, DETAIL_W - 51 - 8 - width)
    c.name:SetWidth(w)
    c.rank:SetWidth(w)
end

local function cardHeight(c, lines)
    local h = 6 + 14 + 3 + 12 + 3 + c.source:GetStringHeight()
    if lines > 0 then h = h + 3 + c.info:GetStringHeight() end
    return math.max(h, 40) + 6
end

local function fillEnchant(c, en, y)
    c.entry = nil
    c.iconButton.entry = nil
    c.enchant = en
    c.iconButton.enchant = en
    c.icon:SetTexture(HB:EnchantIcon(en))
    c.border:SetVertexColor(0.1, 1, 0.1)
    c.name:SetText(HB:EnchantName(en))
    c.name:SetTextColor(0.1, 1, 0.1)
    local _, worn = HB:EnchantState(en.slot)
    local state = ""
    if worn and worn.enchant == en.enchant then
        state = "  |cff40ff40" .. L["Equipped"] .. "|r"
    elseif not HB:EnchantFits(en) then
        state = "  |cff9d9d9d" .. L["Does not fit your item"] .. "|r"
    end
    c.rank:SetText("|cff1aff1a" .. L["Enchant"] .. "|r" .. state)
    c.stripe:SetColorTexture(0.1, 1, 0.1, 0.9)
    c.source:SetText(HB:EnchantSource(en))
    local lines = HB:EnchantLines(en)
    c.info:SetText(table.concat(lines, "\n"))
    c.info:SetShown(#lines > 0)
    for _, s in ipairs(c.steps) do s:Hide() end
    local buttons = {}
    if HB:Field(en, "spot") then buttons[#buttons + 1] = c.wp end
    if HB:EnchantHasJournal(en) then buttons[#buttons + 1] = c.journal end
    placeButtons(c, buttons)
    local h = cardHeight(c, #lines)
    c:SetHeight(h)
    c:ClearAllPoints()
    c:SetPoint("TOPLEFT", detail, "TOPLEFT", 0, -y)
    c:Show()
    return h
end

local function fillCard(c, e, y)
    c.entry = e
    c.iconButton.entry = e
    c.enchant = nil
    c.iconButton.enchant = nil
    local r, g, b = HB:QualityColor(e)
    c.icon:SetTexture(HB:Icon(e))
    c.border:SetVertexColor(r, g, b)
    c.name:SetText(HB:Name(e))
    c.name:SetTextColor(r, g, b)
    local state = stateText(HB:State(e))
    c.rank:SetText(HB:RankLabel(e) .. (state ~= "" and ("|cff808080  |r" .. state) or ""))
    local rc = HB.RANK_COLORS[HB:Rank(e)] or HB.RANK_COLORS[4]
    c.stripe:SetColorTexture(rc[1], rc[2], rc[3], 0.9)
    c.source:SetText(HB:SourceText(e))
    local lines = HB:CostLines(e)
    c.info:SetText(table.concat(lines, "\n"))
    c.info:SetShown(#lines > 0)
    local chain = HB:Field(e, "chain")
    local buttons = {}
    if HB:Field(e, "spot") then buttons[#buttons + 1] = c.wp end
    if HB:HasJournal(e) then buttons[#buttons + 1] = c.journal end
    if chain then buttons[#buttons + 1] = c.quests end
    placeButtons(c, buttons)
    local h = cardHeight(c, #lines)
    for _, s in ipairs(c.steps) do s:Hide() end
    if chain and expanded[e] then
        local nextFound = false
        for i, q in ipairs(chain) do
            local s = step(c, i)
            local st = HB:ChainState(q[1])
            local prefix
            if st == "done" then
                prefix = "|T" .. HB.READY .. ":12|t |cff40ff40"
            elseif st == "active" then
                prefix = "|TInterface\\GossipFrame\\ActiveQuestIcon:12|t |cffffd200"
                nextFound = true
            elseif not nextFound then
                prefix = "|TInterface\\GossipFrame\\AvailableQuestIcon:12|t |cffffd200"
                nextFound = true
            else
                prefix = "|TInterface\\GossipFrame\\AvailableQuestIcon:12|t |cff9d9d9d"
            end
            s.questName = q[2]
            s.label:SetText(prefix .. i .. ". " .. q[2] .. "|r")
            s:ClearAllPoints()
            s:SetPoint("TOPLEFT", c, "TOPLEFT", 51, -h)
            s:SetPoint("RIGHT", c, "RIGHT", -8, 0)
            s:Show()
            h = h + 15
        end
        h = h + 4
    end
    c:SetHeight(h)
    c:ClearAllPoints()
    c:SetPoint("TOPLEFT", detail, "TOPLEFT", 0, -y)
    c:Show()
    return h
end

local function equippedLine(slot)
    local parts = {}
    local only = slot.need and (HB:SlotInv(slot) or 0)
    for _, inv in ipairs(slot.inv) do
        local link = (not only or only == inv) and HB.Plain(GetInventoryItemLink("player", inv))
        if link then parts[#parts + 1] = link end
    end
    if #parts == 0 then return L["Nothing equipped"] end
    return L["Equipped: %s"]:format(table.concat(parts, ", "))
end

Window.rows = slotRows

local function refreshGear()
    for i, slot in ipairs(HB.SLOTS) do
        local row = slotRows[i]
        local r = HB:Evaluate(slot)
        local worn = HB:SlotInv(slot)
        row.icon:SetTexture(worn and GetInventoryItemTexture("player", worn) or slotTexture(slot.inv[1]) or 133633)
        row.sel:SetShown(selected == slot.key)
        row.mark:Show()
        HB.MarkEnchant(row.enchant, HB:EnchantState(slot.key))
        local buy = not r.done and HB:Buyable(slot)
        row.buy:SetShown(buy and true or false)
        if buy and not row.pulse:IsPlaying() then row.pulse:Play() end
        if not buy and row.pulse:IsPlaying() then row.pulse:Stop() end
        if buy then
            row.sub:SetText("|cff40ff40" .. L["You can buy it now"] .. "|r")
            row.mark:SetTexture(HB.READY)
        elseif r.done then
            row.sub:SetText("|cff40ff40" .. L["Best available"] .. "|r")
            row.mark:SetTexture(HB.READY)
        elseif #r.top == 0 then
            row.sub:SetText("")
            row.mark:Hide()
        elseif r.best then
            row.sub:SetText(HB:RankText(r.best) .. "|cffbbbbbb, " .. L["Upgrade available"] .. "|r")
            row.mark:SetTexture(HB.WAITING)
        elseif worn and GetInventoryItemID("player", worn) then
            row.sub:SetText("|cffbbbbbb" .. L["Not on the list"] .. "|r")
            row.mark:SetTexture(HB.WAITING)
        else
            row.sub:SetText("|cffbbbbbb" .. L["Nothing equipped"] .. "|r")
            row.mark:SetTexture(HB.WAITING)
        end
    end
    local slot = HB.slotByKey[selected]
    detail.title:SetText(L[slot.label])
    detail.equipped:SetText(equippedLine(slot))
    local r = HB:Evaluate(slot)
    local y = 40
    for _, c in ipairs(cards) do c:Hide() end
    local n = 0
    local function card()
        n = n + 1
        local c = cards[n]
        if not c then
            c = newCard()
            cards[n] = c
        end
        return c
    end
    for _, e in ipairs(HB.db.hideWorse and r.visible or r.shown) do
        y = y + fillCard(card(), e, y) + 4
    end
    local own, others = {}, {}
    for _, en in ipairs(HB.enchantsBySlot[slot.key] or {}) do
        if HB:EnchantShown(en) then
            local list = HB:EnchantSelf(en) and own or others
            list[#list + 1] = en
        end
    end
    detail.selfTitle:Hide()
    detail.otherTitle:Hide()
    if #own + #others > 0 then
        local state = HB:EnchantStateText(slot.key)
        detail.enchantTitle:SetText(L["Enchant"] .. (state and ("   " .. state) or ""))
        detail.enchantTitle:ClearAllPoints()
        detail.enchantTitle:SetPoint("TOPLEFT", detail, "TOPLEFT", 4, -(y + 4))
        detail.enchantTitle:Show()
        y = y + 24
        for _, part in ipairs({ { detail.selfTitle, own }, { detail.otherTitle, others } }) do
            local title, list = part[1], part[2]
            if #list > 0 then
                title:ClearAllPoints()
                title:SetPoint("TOPLEFT", detail, "TOPLEFT", 6, -y)
                title:Show()
                y = y + 16
                for _, en in ipairs(list) do
                    y = y + fillEnchant(card(), en, y) + 4
                end
                y = y + 4
            end
        end
    else
        detail.enchantTitle:Hide()
    end
    detail.hint:ClearAllPoints()
    detail.hint:SetPoint("TOPLEFT", detail, "TOPLEFT", 4, -(y + 4))
    detail:SetHeight(y + 30)
end

local function placeKey(e)
    local state = HB:State(e)
    if state == "hand" then return "hand", L["In your other hand"], nil, nil end
    if state == "owned" then return "bags", L["Already in your bags"], nil, nil end
    if state == "bank" then return "bank", L["Already in your bank"], nil, nil end
    if e.t05 then return "t05", L["Tier 0.5 quest chain"], HB:Field(e, "spot"), e end
    if e.dungeon then return "d:" .. e.dungeon, e.dungeon, HB:Field(e, "spot"), e end
    local npc = HB:Field(e, "npc")
    if e.kind == "pvp" then return "pvp", L["Honor vendor: %s"]:format(npc or ""), HB:Field(e, "spot"), e end
    if e.kind == "vendor" then return "v:" .. (npc or e.id), HB:SourceText(e), HB:Field(e, "spot"), e end
    return "x:" .. e.id, HB:SourceText(e), HB:Field(e, "spot"), e
end

local PLACE_ORDER = { hand = 0, bags = 1, bank = 2 }

function HB:Plan()
    local list, byKey = {}, {}
    for _, slot in ipairs(self.SLOTS) do
        local r = self:Evaluate(slot)
        for _, e in ipairs(r.goals) do
            local key, title, spot, journalEntry = placeKey(e)
            local g = byKey[key]
            if not g then
                g = { key = key, title = title, spot = spot, journal = journalEntry, items = {} }
                byKey[key] = g
                list[#list + 1] = g
            end
            g.items[#g.items + 1] = e
        end
    end
    table.sort(list, function(a, b)
        local pa = PLACE_ORDER[a.key] or 3
        local pb = PLACE_ORDER[b.key] or 3
        if pa ~= pb then return pa < pb end
        if #a.items ~= #b.items then return #a.items > #b.items end
        return a.title < b.title
    end)
    return list
end

local function groupLine(g, i)
    local line = g.lines[i]
    if line then return line end
    line = CreateFrame("Button", nil, g)
    line:SetHeight(20)
    line:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    line.icon = line:CreateTexture(nil, "ARTWORK")
    line.icon:SetSize(18, 18)
    line.icon:SetPoint("LEFT", 2, 0)
    line.label = text(line, "GameFontHighlight")
    line.label:SetPoint("LEFT", line.icon, "RIGHT", 6, 0)
    line.label:SetWordWrap(false)
    line.detail = text(line, "GameFontHighlightSmall")
    line.detail:SetJustifyH("RIGHT")
    line.detail:SetPoint("RIGHT", -6, 0)
    line.detail:SetTextColor(0.75, 0.75, 0.75)
    line:SetScript("OnEnter", itemEnter)
    line:SetScript("OnLeave", hideTooltip)
    line:SetScript("OnClick", itemClick)
    g.lines[i] = line
    return line
end

local function newGroup()
    local g = CreateFrame("Frame", nil, plan)
    g:SetWidth(PLAN_W)
    g.bg = g:CreateTexture(nil, "BACKGROUND")
    g.bg:SetAllPoints()
    g.bg:SetColorTexture(1, 1, 1, 0.045)
    g.title = text(g, "GameFontNormal")
    g.title:SetPoint("TOPLEFT", 10, -9)
    g.count = text(g, "GameFontDisableSmall")
    g.count:SetPoint("LEFT", g.title, "RIGHT", 8, 0)
    g.wp = panelButton(g, L["Waypoint"], function(self)
        HB:SetWaypoint(self:GetParent().spot)
    end)
    g.journal = panelButton(g, L["Journal"], function(self)
        HB:OpenJournal(self:GetParent().entry)
    end)
    g.lines = {}
    return g
end

local function refreshPlan()
    local list = HB:Plan()
    for _, g in ipairs(groups) do g:Hide() end
    local y = 4
    if #list == 0 then
        plan.empty:Show()
    else
        plan.empty:Hide()
    end
    for gi, data in ipairs(list) do
        local g = groups[gi]
        if not g then
            g = newGroup()
            groups[gi] = g
        end
        g.spot = data.spot
        g.entry = data.journal
        g.title:SetText(data.title)
        g.count:SetText(L["%d items"]:format(#data.items))
        g.wp:ClearAllPoints()
        g.journal:ClearAllPoints()
        local prev
        g.wp:Hide()
        g.journal:Hide()
        if data.spot then
            g.wp:SetPoint("TOPRIGHT", -6, -5)
            g.wp:Show()
            prev = g.wp
        end
        if data.journal and HB:HasJournal(data.journal) then
            if prev then g.journal:SetPoint("RIGHT", prev, "LEFT", -3, 0) else g.journal:SetPoint("TOPRIGHT", -6, -5) end
            g.journal:Show()
        end
        for _, line in ipairs(g.lines) do line:Hide() end
        local h = 30
        for i, e in ipairs(data.items) do
            local line = groupLine(g, i)
            line.entry = e
            line.icon:SetTexture(HB:Icon(e))
            local r, gg, b = HB:QualityColor(e)
            line.label:SetText(HB:Name(e))
            line.label:SetTextColor(r, gg, b)
            local where = e.dungeon and e.boss or nil
            if where == "Trash" then where = L["Trash"] elseif where == "Several bosses" then where = L["Several bosses"] end
            line.detail:SetText((where and (where .. "   ") or "") .. HB:SlotLabel(e.slot) .. "   " .. HB:RankLabel(e))
            line:ClearAllPoints()
            line:SetPoint("TOPLEFT", g, "TOPLEFT", 10, -h)
            line:SetPoint("RIGHT", g, "RIGHT", -6, 0)
            line:Show()
            h = h + 20
        end
        h = h + 6
        g:SetHeight(h)
        g:ClearAllPoints()
        g:SetPoint("TOPLEFT", plan, "TOPLEFT", 0, -y)
        g:Show()
        y = y + h + 4
    end
    plan:SetHeight(y + 10)
end

local function newGoodsRow()
    local row = CreateFrame("Button", nil, goods)
    row:SetWidth(PLAN_W)
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints()
    row.bg:SetColorTexture(1, 1, 1, 0.045)
    row.stripe = row:CreateTexture(nil, "BORDER")
    row.stripe:SetWidth(3)
    row.stripe:SetPoint("TOPLEFT")
    row.stripe:SetPoint("BOTTOMLEFT")
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(30, 30)
    row.icon:SetPoint("TOPLEFT", 9, -5)
    row.state = text(row, "GameFontHighlightSmall")
    row.state:SetPoint("TOPRIGHT", -8, -7)
    row.state:SetJustifyH("RIGHT")
    row.name = text(row, "GameFontNormal")
    row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, -1)
    row.name:SetPoint("RIGHT", row.state, "LEFT", -8, 0)
    row.name:SetWordWrap(false)
    row.effect = text(row, "GameFontHighlightSmall")
    row.effect:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, -18)
    row.effect:SetWidth(PLAN_W - 60)
    row.info = text(row, "GameFontHighlightSmall")
    row.info:SetPoint("TOPLEFT", row.effect, "BOTTOMLEFT", 0, -3)
    row.info:SetWidth(PLAN_W - 60)
    row.info:SetSpacing(2)
    row.info:SetTextColor(0.75, 0.75, 0.75)
    row:SetScript("OnEnter", itemEnter)
    row:SetScript("OnLeave", hideTooltip)
    row:SetScript("OnClick", itemClick)
    return row
end

local function newGoodsTitle()
    local t = CreateFrame("Frame", nil, goods)
    t:SetSize(PLAN_W, 20)
    t.label = text(t, "GameFontNormalLarge")
    t.label:SetPoint("LEFT", 4, 0)
    t.hint = text(t, "GameFontDisableSmall")
    t.hint:SetPoint("LEFT", t.label, "RIGHT", 10, 0)
    t.hint:SetPoint("RIGHT", -4, 0)
    t.hint:SetWordWrap(false)
    return t
end

local SET_ICON, SET_GAP = 34, 8

local function newSetIcon()
    local b = CreateFrame("Button", nil, goods)
    b:SetSize(SET_ICON, SET_ICON)
    b.edge = b:CreateTexture(nil, "BACKGROUND")
    b.edge:SetPoint("TOPLEFT", -2, 2)
    b.edge:SetPoint("BOTTOMRIGHT", 2, -2)
    b.edge:SetColorTexture(0.25, 1, 0.25, 1)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.count = text(b, "NumberFontNormal")
    b.count:SetPoint("BOTTOMRIGHT", -1, 2)
    b:SetScript("OnEnter", itemEnter)
    b:SetScript("OnLeave", hideTooltip)
    b:SetScript("OnClick", itemClick)
    return b
end

local function setState(b)
    local active = HB:ConsumableActive(b.enchant)
    local bags = HB:Count(b.enchant.item)
    b.edge:SetShown(active)
    b.icon:SetDesaturated(not active and bags == 0)
    b.count:SetText(bags > 0 and bags or "")
end

local function placeSet(y)
    for i = #HB.ConsumableSet + 1, #setIcons do setIcons[i]:Hide() end
    if #HB.ConsumableSet == 0 then return y end
    local title = goodsTitles.set or newGoodsTitle()
    goodsTitles.set = title
    title.label:SetText(L["Best set"])
    title.hint:SetText(L["All of this adds up. Green is active, gray is missing in your bags."])
    title:ClearAllPoints()
    title:SetPoint("TOPLEFT", goods, "TOPLEFT", 0, -y)
    y = y + 28
    for i, id in ipairs(HB.ConsumableSet) do
        local b = setIcons[i] or newSetIcon()
        setIcons[i] = b
        b.enchant = HB.consumableByItem[id]
        b.icon:SetTexture(HB:EnchantIcon(b.enchant))
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", goods, "TOPLEFT", 6 + (i - 1) * (SET_ICON + SET_GAP), -y)
        setState(b)
        b:Show()
    end
    return y + SET_ICON + 14
end

local function refreshGoods()
    for _, t in ipairs(goodsTitles) do t:Hide() end
    for _, row in ipairs(goodsRows) do row:Hide() end
    local y, n = placeSet(4), 0
    for gi, group in ipairs(HB.CONSUMABLE_GROUPS) do
        local title
        for _, c in ipairs(HB.Consumables) do
            if c.cat == group.key then
                if not title then
                    title = goodsTitles[gi] or newGoodsTitle()
                    goodsTitles[gi] = title
                    title.label:SetText(L[group.label])
                    title.hint:SetText(group.hint and L[group.hint] or "")
                    title:ClearAllPoints()
                    title:SetPoint("TOPLEFT", goods, "TOPLEFT", 0, -y)
                    title:Show()
                    y = y + 24
                end
                n = n + 1
                local row = goodsRows[n] or newGoodsRow()
                goodsRows[n] = row
                row.enchant = c
                row.icon:SetTexture(HB:EnchantIcon(c))
                row.name:SetText(HB:EnchantName(c) .. "  " .. HB:RankText(c.rank))
                row.state:SetText(HB:ConsumableState(c))
                row.effect:SetText(HB:ConsumableEffect(c))
                local rc = HB.RANK_COLORS[c.rank]
                row.stripe:SetColorTexture(rc[1], rc[2], rc[3], 0.9)
                local lines = HB:ConsumableLines(c)
                row.info:SetText(table.concat(lines, "\n"))
                row.info:SetShown(#lines > 0)
                local h = 23 + row.effect:GetStringHeight()
                if #lines > 0 then h = h + 3 + row.info:GetStringHeight() end
                h = math.max(h, 35) + 5
                row:SetHeight(h)
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", goods, "TOPLEFT", 0, -y)
                row:Show()
                y = y + h + 4
            end
        end
        if title then y = y + 8 end
    end
    goods:SetHeight(y + 10)
end

Window.goodsRows = goodsRows
Window.setIcons = setIcons

local function watchBuffs()
    if frame:IsShown() and view == "consumables" then
        frame:RegisterUnitEvent("UNIT_AURA", "player")
        frame:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
        pcall(frame.RegisterEvent, frame, "WEAPON_ENCHANT_CHANGED")
    else
        frame:UnregisterEvent("UNIT_AURA")
        frame:UnregisterEvent("UNIT_INVENTORY_CHANGED")
        pcall(frame.UnregisterEvent, frame, "WEAPON_ENCHANT_CHANGED")
    end
end

local buffsPending = false
local function buffsChanged()
    if buffsPending then return end
    buffsPending = true
    C_Timer.After(0.3, function()
        buffsPending = false
        if not frame:IsShown() or view ~= "consumables" then return end
        for _, row in ipairs(goodsRows) do
            if row:IsShown() then row.state:SetText(HB:ConsumableState(row.enchant)) end
        end
        for i = 1, #HB.ConsumableSet do
            if setIcons[i] then setState(setIcons[i]) end
        end
    end)
end

local TALENT_ICON, TALENT_STEP_X, TALENT_STEP_Y = 32, 46, 48
local TALENT_COLUMN = 244
local talentBuild, talentSpec = 1
local talentTrees, buildButtons = {}, {}

local function talentEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetSpellByID(self.spell)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L["%d of %d points in this build"]:format(self.points, self.max), 1, 0.82, 0)
    GameTooltip:Show()
end

local function talentButton(tree, i)
    local b = tree.buttons[i]
    if b then return b end
    b = CreateFrame("Button", nil, tree)
    b:SetSize(TALENT_ICON, TALENT_ICON)
    b.edge = b:CreateTexture(nil, "BACKGROUND")
    b.edge:SetPoint("TOPLEFT", -2, 2)
    b.edge:SetPoint("BOTTOMRIGHT", 2, -2)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.rank = text(b, "GameFontHighlightSmall")
    b.rank:SetPoint("TOP", b, "BOTTOM", 0, -1)
    b:SetScript("OnEnter", talentEnter)
    b:SetScript("OnLeave", hideTooltip)
    tree.buttons[i] = b
    return b
end

local function talentTree(i)
    local tree = talentTrees[i]
    if tree then return tree end
    tree = CreateFrame("Frame", nil, talentInset)
    tree:SetSize(TALENT_COLUMN, 7 * TALENT_STEP_Y + 30)
    tree:SetPoint("TOPLEFT", talentInset, "TOPLEFT", 9 + (i - 1) * TALENT_COLUMN, -44)
    tree.bg = tree:CreateTexture(nil, "BACKGROUND")
    tree.bg:SetPoint("TOPLEFT", 3, 0)
    tree.bg:SetPoint("BOTTOMRIGHT", -3, 0)
    tree.bg:SetColorTexture(1, 1, 1, 0.045)
    tree.title = text(tree, "GameFontNormalLarge")
    tree.title:SetPoint("TOPLEFT", 12, -7)
    tree.spent = text(tree, "GameFontHighlightLarge")
    tree.spent:SetPoint("TOPRIGHT", -12, -7)
    tree.buttons = {}
    talentTrees[i] = tree
    return tree
end

local function refreshTalents()
    local spec = HB.SPEC
    local builds = HB.TALENT_BUILDS and HB.TALENT_BUILDS[spec.title]
    local trees = HB.TALENT_TREES and HB.TALENT_TREES[spec.class]
    if talentSpec ~= spec.title then
        talentSpec = spec.title
        talentBuild = 1
    end
    for _, b in ipairs(buildButtons) do b:Hide() end
    for _, tree in ipairs(talentTrees) do tree:Hide() end
    if not builds or not trees or not builds[talentBuild] then
        talentInset.empty:Show()
        talentInset.source:SetText("")
        talentInset.link:Hide()
        talentInset.linkLabel:Hide()
        return
    end
    talentInset.empty:Hide()
    talentInset.source:SetText(L["From Wowhead, updated %s"]:format(builds.updated))
    local calc = builds[talentBuild].calc
    talentInset.link.url = calc and ("https://www.wowhead.com/forever/talent-calc/" .. calc) or nil
    talentInset.link:SetText(talentInset.link.url or "")
    talentInset.link:SetCursorPosition(0)
    talentInset.link:SetShown(calc ~= nil)
    talentInset.linkLabel:SetShown(calc ~= nil)
    local prev
    for i, build in ipairs(builds) do
        local b = buildButtons[i]
        if not b then
            b = panelButton(talentInset, "", function(self)
                talentBuild = self.index
                refreshTalents()
            end, 54)
            b.index = i
            buildButtons[i] = b
        end
        b:SetText(L[build.label])
        local fs = b:GetFontString()
        b:SetWidth(math.max(54, (fs and fs:GetStringWidth() or 50) + 24))
        b:ClearAllPoints()
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", talentInset, "TOPLEFT", 12, -12) end
        if i == talentBuild then b:LockHighlight() else b:UnlockHighlight() end
        b:Show()
        prev = b
    end
    local build = builds[talentBuild]
    for ti, data in ipairs(trees) do
        local tree = talentTree(ti)
        local points = build.points[ti] or ""
        local spent = 0
        for _, b in ipairs(tree.buttons) do b:Hide() end
        for i, t in ipairs(data.talents) do
            local n = tonumber(points:sub(i, i)) or 0
            spent = spent + n
            local b = talentButton(tree, i)
            b.spell, b.points, b.max = t[4], n, t[3]
            b.icon:SetTexture(C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(t[4]) or 134400)
            b.icon:SetDesaturated(n == 0)
            b.icon:SetAlpha(n == 0 and 0.35 or 1)
            b.edge:SetShown(n > 0)
            if n >= t[3] then
                b.edge:SetColorTexture(1, 0.82, 0, 1)
                b.rank:SetTextColor(1, 0.82, 0)
            else
                b.edge:SetColorTexture(0.25, 1, 0.25, 1)
                b.rank:SetTextColor(0.25, 1, 0.25)
            end
            b.rank:SetText(n > 0 and (n .. "/" .. t[3]) or "")
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", tree, "TOPLEFT", 33 + t[2] * TALENT_STEP_X, -34 - t[1] * TALENT_STEP_Y)
            b:Show()
        end
        tree.title:SetText(L[data.name])
        tree.spent:SetText(spent)
        tree.bg:SetAlpha(spent > 0 and 1 or 0.4)
        tree:Show()
    end
end

Window.talentTrees = talentTrees
Window.buildButtons = buildButtons

local function setView(v)
    view = v
    left:SetShown(v == "gear")
    right:SetShown(v == "gear")
    planInset:SetShown(v == "plan")
    goodsInset:SetShown(v == "consumables")
    talentInset:SetShown(v == "talents")
    for key, tab in pairs({ gear = frame.gearTab, plan = frame.planTab, consumables = frame.goodsTab, talents = frame.talentTab }) do
        if key == v then tab:LockHighlight() else tab:UnlockHighlight() end
    end
    watchBuffs()
end

local function scrollArea(parent, width)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -28, 6)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(width, 10)
    scroll:SetScrollChild(content)
    return content, scroll
end

function Window:SpecChanged()
    if not frame then return end
    frame:SetTitle(HB.TITLE .. ": " .. HB.SPEC_NAME .. "  |cffbbbbbb" .. L["Phase %d"]:format(HB.PHASE) .. "|r" .. (HB.PRELIMINARY and ("  |cffffd100" .. L["Preliminary"] .. "|r") or ""))
    if frame.SetPortraitToAsset then frame:SetPortraitToAsset(HB.ICON) end
    frame.stage:SetText(L[HB.STAGE_NAMES[HB.STAGE]])
    if frame.set.GenerateMenu then
        frame.set:GenerateMenu()
    else
        frame.set:SetText(HB.SET and HB.SET.name or L[HB.SET_DEFAULT])
    end
    for i, slot in ipairs(HB.SLOTS) do
        local row = slotRows[i] or newSlotRow(i)
        slotRows[i] = row
        row.slot = slot
        row.name:SetText(L[slot.label])
        row:Show()
    end
    for i = #HB.SLOTS + 1, #slotRows do slotRows[i]:Hide() end
    if not HB.slotByKey[selected] then selected = "HEAD" end
end

local function build()
    frame = CreateFrame("Frame", addonName .. "Frame", UIParent, "ButtonFrameTemplate")
    frame:Hide()
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    if ButtonFrameTemplate_HideButtonBar then ButtonFrameTemplate_HideButtonBar(frame) end
    if frame.Inset then frame.Inset:Hide() end
    tinsert(UISpecialFrames, addonName .. "Frame")

    frame.gearTab = panelButton(frame, L["Gear"], function()
        setView("gear")
        Window:Refresh()
    end, 54)
    frame.stage = menuButton(frame, L[HB.STAGE_NAMES[HB.STAGE]], stageMenu, 110)
    frame.stage:SetWidth(110)
    frame.stage:SetScript("OnEnter", function(self)
        local pvp = HB.STAGE == "pvp"
        local note = pvp and HB.PVP_NOTE or HB.PRELIMINARY_NOTES[HB.PRELIMINARY]
        if not note then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L[pvp and "PvP" or "Preliminary"], 1, 0.82, 0)
        GameTooltip:AddLine(L[note], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    frame.stage:SetScript("OnLeave", hideTooltip)
    frame.stage:SetPoint("TOPLEFT", frame, "TOPLEFT", 66, -29)
    frame.gearTab:SetPoint("LEFT", frame.stage, "RIGHT", 8, 0)
    frame.planTab = panelButton(frame, L["Plan"], function()
        setView("plan")
        Window:Refresh()
    end, 54)
    frame.planTab:SetPoint("LEFT", frame.gearTab, "RIGHT", 4, 0)
    frame.goodsTab = panelButton(frame, L["Consumables"], function()
        setView("consumables")
        Window:Refresh()
    end, 54)
    frame.goodsTab:SetPoint("LEFT", frame.planTab, "RIGHT", 4, 0)

    frame.filter = menuButton(frame, L["Filter"], filterMenu, 54)
    frame.talentTab = panelButton(frame, L["Talents"], function()
        setView("talents")
        Window:Refresh()
    end, 54)
    frame.talentTab:SetPoint("LEFT", frame.goodsTab, "RIGHT", 4, 0)
    frame.filter:SetPoint("LEFT", frame.talentTab, "RIGHT", 8, 0)
    if #HB.ClassSpecs > 1 then
        frame.spec = menuButton(frame, L["Spec"], specMenu, 54)
        frame.spec:SetPoint("LEFT", frame.filter, "RIGHT", 4, 0)
    end

    frame.progress = text(frame, "GameFontNormalSmall")
    frame.progress:SetJustifyH("RIGHT")
    frame.progress:SetSpacing(2)
    frame.progress:SetPoint("RIGHT", frame, "TOPRIGHT", -14, -40)

    left = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
    left:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -TOP)
    left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 4, 4)
    left:SetWidth(LEFT_W)

    local made, dropdown = pcall(CreateFrame, "DropdownButton", nil, left, "WowStyle1DropdownTemplate")
    if made and dropdown and dropdown.SetupMenu then
        dropdown:SetupMenu(function(_, root) setMenu(root) end)
        dropdown.menu = setMenu
    else
        dropdown = menuButton(left, L[HB.SET_DEFAULT], setMenu, LEFT_W - 12)
    end
    dropdown:SetWidth(LEFT_W - 12)
    dropdown:SetPoint("TOPLEFT", left, "TOPLEFT", 6, -7)
    dropdown:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["Set"], 1, 0.82, 0)
        GameTooltip:AddLine(L[HB.SET_NOTE], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    dropdown:HookScript("OnLeave", hideTooltip)
    frame.set = dropdown

    right = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
    right:SetPoint("TOPLEFT", left, "TOPRIGHT", 4, 0)
    right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 4)

    planInset = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
    planInset:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -TOP)
    planInset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 4)

    goodsInset = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
    goodsInset:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -TOP)
    goodsInset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 4)
    goods = scrollArea(goodsInset, PLAN_W)

    talentInset = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
    talentInset:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -TOP)
    talentInset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 4)
    talentInset.source = text(talentInset, "GameFontDisableSmall")
    talentInset.source:SetPoint("BOTTOMRIGHT", -12, 10)
    talentInset.linkLabel = text(talentInset, "GameFontDisableSmall")
    talentInset.linkLabel:SetPoint("BOTTOMLEFT", 14, 30)
    talentInset.linkLabel:SetText(L["Build link for the Wowhead calculator, click it and press Ctrl+C"])
    local link = CreateFrame("EditBox", nil, talentInset, "InputBoxTemplate")
    link:SetSize(360, 20)
    link:SetPoint("BOTTOMLEFT", 18, 8)
    link:SetAutoFocus(false)
    link:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    link:SetScript("OnMouseUp", function(self) self:HighlightText() end)
    link:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    link:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    link:SetScript("OnTextChanged", function(self, user)
        if user and self.url then
            self:SetText(self.url)
            self:HighlightText()
        end
    end)
    talentInset.link = link
    talentInset.empty = text(talentInset, "GameFontNormalLarge")
    talentInset.empty:SetPoint("TOP", talentInset, "TOP", 0, -60)
    talentInset.empty:SetText(L["No talent builds for this list yet."])

    Window:SpecChanged()

    detail = scrollArea(right, DETAIL_W)
    detail.title = text(detail, "GameFontNormalLarge")
    detail.title:SetPoint("TOPLEFT", 4, -2)
    detail.equipped = text(detail, "GameFontHighlightSmall")
    detail.equipped:SetPoint("TOPLEFT", detail.title, "BOTTOMLEFT", 0, -4)
    detail.equipped:SetWidth(DETAIL_W - 8)
    detail.equipped:SetWordWrap(false)
    detail.enchantTitle = text(detail, "GameFontNormal")
    detail.enchantTitle:SetText(L["Enchant"])
    detail.selfTitle = text(detail, "GameFontNormalSmall")
    detail.selfTitle:SetText(L["You can do this yourself"])
    detail.selfTitle:SetTextColor(0.25, 1, 0.25)
    detail.otherTitle = text(detail, "GameFontNormalSmall")
    detail.otherTitle:SetText(L["From other players"])
    detail.otherTitle:SetTextColor(0.75, 0.75, 0.75)
    detail.hint = text(detail, "GameFontDisableSmall")
    detail.hint:SetText(L["Shift click links, Ctrl click previews."])

    plan = scrollArea(planInset, PLAN_W)
    plan.empty = text(plan, "GameFontNormalLarge")
    plan.empty:SetPoint("TOP", plan, "TOP", 0, -40)
    plan.empty:SetWidth(PLAN_W)
    plan.empty:SetJustifyH("CENTER")
    plan.empty:SetText(L["Everything on your list is equipped."])

    frame:SetScript("OnShow", function()
        watchBuffs()
        Window:Refresh()
    end)
    frame:SetScript("OnHide", watchBuffs)
    frame:SetScript("OnEvent", buffsChanged)
    setView(view)
end

function Window:Refresh()
    if not frame or not frame:IsShown() or not HB.db then return end
    frame.progress:SetText((HB:ProgressText():gsub("   ", "\n")))
    if view == "gear" then
        refreshGear()
    elseif view == "plan" then
        refreshPlan()
    elseif view == "talents" then
        refreshTalents()
    else
        refreshGoods()
    end
end

function Window:Show(v)
    if not frame then build() end
    if v then setView(v) end
    frame:Show()
    self:Refresh()
    if HB.formChoice then
        if popup then popup:Hide() end
        openMenu(frame.spec or frame.filter, formMenu)
    end
end

function Window:Toggle()
    if frame and frame:IsShown() then
        frame:Hide()
    else
        self:Show()
    end
end

function Window:Frame()
    return frame
end

function Window:IsShown()
    return frame ~= nil and frame:IsShown()
end

do
    local button, object

    local function click(_, mouse)
        if mouse == "RightButton" then
            HB.Window:Show("plan")
        else
            HB.Window:Toggle()
        end
    end

    local function fillTooltip(tt)
        tt:AddDoubleLine(HB.TITLE .. ": " .. HB.SPEC_NAME, L["Phase %d"]:format(HB.PHASE), 1, 1, 1, 0.7, 0.7, 0.7)
        tt:AddLine(HB:ProgressText(), 1, 0.82, 0)
        tt:AddLine(L["Left click: window. Right click: plan."], 0.8, 0.8, 0.8)
    end

    local function place(b)
        local angle = math.rad(HB.db.minimap.angle or 200)
        local radius = (Minimap:GetWidth() or 140) / 2 + 10
        b:ClearAllPoints()
        b:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
    end

    local function dragUpdate(b)
        local mx, my = Minimap:GetCenter()
        local px, py = GetCursorPosition()
        local scale = Minimap:GetEffectiveScale()
        if not (mx and px and scale and scale > 0) then return end
        HB.db.minimap.angle = math.deg(math.atan2(py / scale - my, px / scale - mx))
        place(b)
    end

    local function ownButton()
        local b = CreateFrame("Button", addonName .. "MinimapButton", Minimap)
        b:SetSize(31, 31)
        b:SetFrameStrata("MEDIUM")
        b:SetFrameLevel(8)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:RegisterForDrag("LeftButton")
        b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
        local bg = b:CreateTexture(nil, "BACKGROUND")
        bg:SetSize(20, 20)
        bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
        bg:SetPoint("TOPLEFT", 7, -5)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(17, 17)
        b.icon:SetTexture(HB.ICON)
        b.icon:SetPoint("TOPLEFT", 7, -6)
        local border = b:CreateTexture(nil, "OVERLAY")
        border:SetSize(53, 53)
        border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
        border:SetPoint("TOPLEFT")
        b:SetScript("OnClick", click)
        b:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", dragUpdate) end)
        b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            fillTooltip(GameTooltip)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        place(b)
        return b
    end

    function HB:InitMinimap()
        local db = self.db
        if type(db.minimap) ~= "table" then db.minimap = {} end
        local stub = _G.LibStub
        local broker = stub and stub("LibDataBroker-1.1", true)
        local lib = stub and stub("LibDBIcon-1.0", true)
        if broker and lib then
            object = broker:NewDataObject(addonName, {
                type = "launcher",
                icon = HB.ICON,
                label = HB.TITLE,
                OnClick = click,
                OnTooltipShow = fillTooltip,
            })
            lib:Register(addonName, object, db.minimap)
            self.minimapLib = lib
            return
        end
        button = ownButton()
        button:SetShown(not db.minimap.hide)
    end

    function HB:UpdateMinimapIcon()
        if object then object.icon = HB.ICON end
        if button then button.icon:SetTexture(HB.ICON) end
    end

    function HB:ToggleMinimap()
        local db = self.db.minimap
        db.hide = not db.hide
        if self.minimapLib then
            if db.hide then self.minimapLib:Hide(addonName) else self.minimapLib:Show(addonName) end
        elseif button then
            button:SetShown(not db.hide)
        end
        HB.Print(L["Minimap button: %s"]:format(db.hide and L["off"] or L["on"]))
    end
end
