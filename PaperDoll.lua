local addonName, HB = ...
if HB.off then return end
local L = HB.L

local BUTTONS = {
    [1] = "CharacterHeadSlot", [2] = "CharacterNeckSlot", [3] = "CharacterShoulderSlot", [15] = "CharacterBackSlot",
    [5] = "CharacterChestSlot", [9] = "CharacterWristSlot", [10] = "CharacterHandsSlot", [6] = "CharacterWaistSlot",
    [7] = "CharacterLegsSlot", [8] = "CharacterFeetSlot", [11] = "CharacterFinger0Slot", [12] = "CharacterFinger1Slot",
    [13] = "CharacterTrinket0Slot", [14] = "CharacterTrinket1Slot", [16] = "CharacterMainHandSlot",
    [17] = "CharacterSecondaryHandSlot", [18] = "CharacterRangedSlot",
}

local badges, enchantBadges = {}, {}
local hooked = false

local function badgeFor(inv, results)
    local slot = HB.slotByInv[inv]
    if not slot then return nil end
    local r = results[slot.key]
    if not r then
        r = HB:Evaluate(slot)
        results[slot.key] = r
    end
    if r.combo then return HB.READY end
    if #r.top == 0 then return nil end
    local id = GetInventoryItemID("player", inv)
    if id then
        for _, e in ipairs(r.top) do
            if HB:ItemID(e) == id then return HB.READY end
        end
    end
    return HB.WAITING
end

function HB.MarkEnchant(texture, state)
    if not state then
        texture:Hide()
        return
    end
    texture:SetTexture("Interface\\Icons\\Trade_Engraving")
    texture:SetDesaturated(state ~= "done")
    if state == "missing" then
        texture:SetVertexColor(1, 0.3, 0.3)
    elseif state == "other" then
        texture:SetVertexColor(1, 0.82, 0)
    else
        texture:SetVertexColor(1, 1, 1)
    end
    texture:Show()
end

function HB:DollSlot(button)
    if not button then return nil end
    for inv, name in pairs(BUTTONS) do
        if _G[name] == button then return self.slotByInv[inv] end
    end
    return nil
end

function HB:DollEnchant(button)
    local slot = self:DollSlot(button)
    return slot and self:EnchantStateText(slot.key) or nil
end

function HB:UpdatePaperDoll()
    if not (PaperDollFrame and PaperDollFrame:IsVisible()) then return end
    local on = self.db and self.db.paperdoll
    local results = {}
    for inv, name in pairs(BUTTONS) do
        local button = _G[name]
        if button then
            local badge = badges[inv]
            if not badge and on then
                badge = button:CreateTexture(nil, "OVERLAY", nil, 7)
                badge:SetSize(14, 14)
                badge:SetPoint("TOPRIGHT", button, "TOPRIGHT", 3, 3)
                badges[inv] = badge
            end
            if badge then
                local texture = on and badgeFor(inv, results)
                if texture then
                    badge:SetTexture(texture)
                    badge:Show()
                else
                    badge:Hide()
                end
            end
            local slot = HB.slotByInv[inv]
            local state = on and slot and HB:EnchantState(slot.key) or nil
            if state == "done" then state = nil end
            local mark = enchantBadges[inv]
            if not mark and state then
                mark = button:CreateTexture(nil, "OVERLAY", nil, 7)
                mark:SetSize(13, 13)
                mark:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 2, -2)
                enchantBadges[inv] = mark
            end
            if mark then HB.MarkEnchant(mark, state) end
        end
    end
end

function HB:UpdateOpener()
    local b = _G[addonName .. "CharacterButton"]
    if not b then return end
    b:SetNormalTexture(HB.ICON)
    b:SetPushedTexture(HB.ICON)
    local pushed = b:GetPushedTexture()
    if pushed then pushed:SetVertexColor(0.7, 0.7, 0.7) end
    b.border:SetVertexColor(HB.COLOR[1], HB.COLOR[2], HB.COLOR[3])
end

local function opener()
    if not CharacterFrame or _G[addonName .. "CharacterButton"] then return end
    local b = CreateFrame("Button", addonName .. "CharacterButton", CharacterFrame)
    b:SetSize(32, 32)
    b:SetPoint("BOTTOMLEFT", CharacterFrame, "BOTTOMRIGHT", 2, 40)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b.border = b:CreateTexture(nil, "OVERLAY")
    b.border:SetTexture("Interface\\Common\\WhiteIconFrame")
    b.border:SetAllPoints()
    HB:UpdateOpener()
    b:SetScript("OnClick", function() HB.Window:Toggle() end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["Open %s"]:format(HB.TITLE), 1, 1, 1)
        GameTooltip:AddLine(HB:ProgressText(), 1, 0.82, 0)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function attach()
    if hooked or not PaperDollFrame then return end
    hooked = true
    PaperDollFrame:HookScript("OnShow", function() HB:UpdatePaperDoll() end)
    opener()
end

function HB:InitPaperDoll()
    attach()
    if not hooked then
        HB.events:RegisterEvent("ADDON_LOADED")
        local previous = HB.events:GetScript("OnEvent")
        HB.events:SetScript("OnEvent", function(self, event, ...)
            if event == "ADDON_LOADED" then
                attach()
                if hooked then self:UnregisterEvent("ADDON_LOADED") end
                return
            end
            previous(self, event, ...)
        end)
    end
end

do
    local watcher = CreateFrame("Frame")
    watcher:Hide()
    local glows = {}
    local hooked = {}
    local lootRows = {}
    local lastKey
    local elapsed = 0
    local attached = false

    local function byRank(a, b)
        local ra, rb = HB:Rank(a), HB:Rank(b)
        if ra ~= rb then return ra < rb end
        return a.rank < b.rank
    end

    local function lootIDs(FDJ, dungeon, boss)
        local ids = {}
        for _, item in ipairs(boss.loot or {}) do
            if type(item) == "table" and item[1] then ids[#ids + 1] = tonumber(item[1]) end
        end
        if FDJ.GetBossSharedLoot then
            local ok, shared = pcall(FDJ.GetBossSharedLoot, dungeon, boss)
            if ok and type(shared) == "table" then
                for _, item in ipairs(shared) do
                    if type(item) == "table" and item[1] then ids[#ids + 1] = tonumber(item[1]) end
                end
            end
        end
        return ids
    end

    local function wantedFor(FDJ, dungeon, boss)
        local list
        local seen = {}
        for _, id in ipairs(lootIDs(FDJ, dungeon, boss)) do
            if id and not seen[id] then
                seen[id] = true
                local e = HB:Wanted(id)
                if e and HB:Rank(e) <= HB.GLOW_MAX_RANK then
                    list = list or {}
                    list[#list + 1] = e
                end
            end
        end
        if list then table.sort(list, byRank) end
        return list
    end

    local function onEnter(button)
        local g = glows[button]
        if not (g and g.items) then return end
        if not GameTooltip:IsOwned(button) then
            GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
            GameTooltip:ClearLines()
        else
            GameTooltip:AddLine(" ")
        end
        GameTooltip:AddLine(HB.TAG .. " |cffffffff" .. L["Still needed from here"] .. "|r")
        for _, e in ipairs(g.items) do
            local r, gg, b = HB:QualityColor(e)
            GameTooltip:AddDoubleLine("|T" .. HB:Icon(e) .. ":14|t " .. HB:Name(e), HB:SlotLabel(e.slot) .. "  " .. HB:RankLabel(e), r, gg, b, 0.8, 0.8, 0.8)
        end
        GameTooltip:Show()
    end

    local function onLeave(button)
        if glows[button] and glows[button].items and GameTooltip:IsOwned(button) then GameTooltip:Hide() end
    end

    local function glowFor(button, noTip)
        local g = glows[button]
        if g then return g end
        g = CreateFrame("Frame", nil, button)
        g:SetAllPoints(button)
        g:SetFrameLevel(button:GetFrameLevel() + 4)
        g.row = g:CreateTexture(nil, "OVERLAY")
        g.row:SetAllPoints(button)
        g.row:SetTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")
        g.row:SetBlendMode("ADD")
        g.row:SetVertexColor(1, 0.75, 0.15, 0.45)
        g.ring = g:CreateTexture(nil, "OVERLAY", nil, 7)
        g.ring:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
        g.ring:SetBlendMode("ADD")
        g.ring:SetVertexColor(1, 0.82, 0.25)
        g.label = g:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        g.label:SetPoint("TOPRIGHT", button, "TOPRIGHT", -6, -4)
        g.label:SetTextColor(1, 0.5, 0)
        g.anim = g:CreateAnimationGroup()
        local fade = g.anim:CreateAnimation("Alpha")
        fade:SetFromAlpha(1)
        fade:SetToAlpha(0.3)
        fade:SetDuration(0.7)
        if fade.SetSmoothing then fade:SetSmoothing("IN_OUT") end
        g.anim:SetLooping("BOUNCE")
        glows[button] = g
        if not noTip and not hooked[button] then
            hooked[button] = true
            button:HookScript("OnEnter", onEnter)
            button:HookScript("OnLeave", onLeave)
        end
        return g
    end

    local function apply(button, items, anchor, noTip, kind)
        if not items then
            local g = glows[button]
            if g then
                g.items = nil
                g.anim:Stop()
                g:Hide()
            end
            return
        end
        local g = glowFor(button, noTip)
        g.items = items
        local portrait = anchor or button.portrait
        g.ring:ClearAllPoints()
        if portrait then
            local w = portrait:GetWidth() or 44
            if w <= 0 then w = 44 end
            g.ring:SetSize(w * 1.85, w * 1.85)
            g.ring:SetPoint("CENTER", portrait, "CENTER", 0, 0)
            g.ring:Show()
        else
            g.ring:Hide()
        end
        local best = HB:Rank(items[1])
        local c = HB.RANK_COLORS[best] or HB.RANK_COLORS[4]
        g.label:SetTextColor(c[1], c[2], c[3])
        g.row:SetShown(kind ~= "portrait")
        g.label:ClearAllPoints()
        if kind == "portrait" then
            g.label:SetPoint("BOTTOM", button, "BOTTOM", 0, -4)
        else
            g.label:SetPoint("TOPRIGHT", button, "TOPRIGHT", noTip and -28 or -6, -4)
        end
        g.label:SetShown(kind ~= "icon")
        g.label:SetText(#items > 1 and (#items .. "x " .. L[HB.RANK_NAMES[best]]) or L[HB.RANK_NAMES[best]])
        g:Show()
        if not g.anim:IsPlaying() then g.anim:Play() end
    end

    local function lootItems(id)
        if not (id and HB.db and HB.db.journalGlow) then return nil end
        local e = HB:Wanted(id)
        if e and HB:Rank(e) <= HB.GLOW_MAX_RANK then return { e } end
        return nil
    end

    local function onLootRow(row, itemID)
        if type(row) ~= "table" or not row.GetObjectType then return end
        local id = tonumber(itemID)
        lootRows[row] = id
        apply(row, lootItems(id), row.icon, true)
    end

    local function trackerItems(FDJ, dungeon, f, cache)
        local list = cache[f.boss]
        if list ~= nil then return list end
        list = wantedFor(FDJ, dungeon, f.boss)
        if f.group and type(f.group.children) == "table" then
            for _, c in ipairs(f.group.children) do
                if type(c) == "table" and type(c.boss) == "table" and not c.kill then
                    for _, e in ipairs(wantedFor(FDJ, dungeon, c.boss) or {}) do
                        list = list or {}
                        local dup
                        for _, x in ipairs(list) do if x == e then dup = true end end
                        if not dup then list[#list + 1] = e end
                    end
                end
            end
            if list then table.sort(list, byRank) end
        end
        cache[f.boss] = list or false
        return list or false
    end

    local function updateTracker()
        local t = _G.ForeverDungeonJournalRunTracker
        local FDJ = _G.ForeverDungeonJournal_NS
        if not (t and FDJ and HB.db) then return end
        local on = HB.db.journalGlow
        local dungeon = type(t.run) == "table" and t.run.dungeon
        local cache = {}
        local function portrait(f)
            local items
            if on and dungeon and f:IsShown() and type(f.boss) == "table" and not f.kill then
                items = trackerItems(FDJ, dungeon, f, cache)
            end
            apply(f, items or nil, f.tex or f, false, "portrait")
        end
        for _, f in ipairs(t.portraits or {}) do portrait(f) end
        if t.groupRow then
            for _, p in ipairs(t.groupRow.portraits or {}) do portrait(p) end
        end
        local row = t.lootRow
        if row and row.icons then
            for _, b in ipairs(row.icons) do
                local id = b:IsShown() and type(b.item) == "table" and tonumber(b.item[1])
                apply(b, lootItems(id or nil), b.icon, true, "icon")
            end
        end
    end

    local trackerHooked = false
    local function attachTracker()
        local FDJ = _G.ForeverDungeonJournal_NS
        if trackerHooked or not (FDJ and FDJ.UpdateRunTracker) then return end
        trackerHooked = true
        hooksecurefunc(FDJ, "UpdateRunTracker", updateTracker)
        if FDJ.TrackerLootToggle then hooksecurefunc(FDJ, "TrackerLootToggle", updateTracker) end
        updateTracker()
    end

    local function update(force)
        local FDJ = _G.ForeverDungeonJournal_NS
        local frame = _G.ForeverDungeonJournalFrame
        local content = frame and frame.bossContent
        if not (FDJ and content and FDJ.GetSelectedDungeon and FDJ.DB and HB.db) then return end
        local dungeon = FDJ.GetSelectedDungeon()
        local key = tostring(dungeon) .. "#" .. HB.version .. "#" .. content:GetNumChildren() .. "#" .. tostring(FDJ.bossListCompact) .. "#" .. tostring(HB.db.journalGlow)
        if key == lastKey and not force then return end
        lastKey = key
        local data = dungeon and FDJ.DB[dungeon]
        local bosses = data and data.bosses
        local cache = {}
        for _, button in ipairs({ content:GetChildren() }) do
            local items
            local boss = bosses and button.index and bosses[button.index]
            if HB.db.journalGlow and type(boss) == "table" and not boss.fdjDungeon then
                items = cache[button.index]
                if items == nil then
                    items = wantedFor(FDJ, dungeon, boss) or false
                    cache[button.index] = items
                end
            end
            apply(button, items or nil)
        end
        for row, id in pairs(lootRows) do
            if row:IsVisible() then apply(row, lootItems(id), row.icon, true) end
        end
    end

    watcher:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed < 0.25 then return end
        elapsed = 0
        update()
    end)

    local function attach()
        if attached then return true end
        local frame = _G.ForeverDungeonJournalFrame
        if not (frame and frame.bossContent and _G.ForeverDungeonJournal_NS) then return false end
        attached = true
        local FDJ = _G.ForeverDungeonJournal_NS
        if FDJ.UpdateFavouriteIndicator then hooksecurefunc(FDJ, "UpdateFavouriteIndicator", onLootRow) end
        frame:HookScript("OnShow", function()
            lastKey = nil
            watcher:Show()
        end)
        frame:HookScript("OnHide", function() watcher:Hide() end)
        if frame:IsShown() then watcher:Show() end
        return true
    end

    function HB:InitDungeonGlow()
        if not _G.ForeverDungeonJournal_NS then return end
        attachTracker()
        if attach() then return end
        local tries = 0
        local function retry()
            tries = tries + 1
            if not attach() and tries < 10 then C_Timer.After(1, retry) end
        end
        C_Timer.After(1, retry)
    end

    HB.RefreshDungeonGlow = function() update(true) end
    HB.RefreshTracker = updateTracker
end
