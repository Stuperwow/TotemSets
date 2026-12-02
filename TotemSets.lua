-- TotemSets
-- Shows all three shaman totem sets at once instead of the native bar's one-at-a-time view:
--   [Call of the Elements]  [Earth] [Fire] [Water] [Air]  [Totemic Recall]
--   [Call of the Ancestors] [Earth] [Fire] [Water] [Air]
--   [Call of the Spirits]   [Earth] [Fire] [Water] [Air]
-- Left-click the Call button to drop that whole set, or a totem to drop just that one.
-- Right-click a totem to pick a different one for that set (out of combat). This edits the
-- game's own totem bar, so the Call spells drop exactly what you see here.

local ADDON_NAME = ...
local _, playerClass = UnitClass("player")
if playerClass ~= "SHAMAN" then return end

-- Set spells (Wrath-era IDs, same as Forever's): Elements, Ancestors, Spirits
local SUMMON_SPELLS = TOTEM_MULTI_CAST_SUMMON_SPELLS or { 66842, 66843, 66844 }
local RECALL_SPELLS = TOTEM_MULTI_CAST_RECALL_SPELLS or { 36936 }
-- Totem slots: 1 Fire, 2 Earth, 3 Water, 4 Air. The game shows them Earth, Fire, Water, Air.
local ORDER = SHAMAN_TOTEM_PRIORITIES or { 2, 1, 3, 4 }
local ELEMENT_NAMES = { [1] = "Fire", [2] = "Earth", [3] = "Water", [4] = "Air" }
-- Border colors matching the default totem bar
local ELEMENT_COLORS = { [1] = { 0.95, 0.42, 0.12 }, [2] = { 0.55, 0.72, 0.22 }, [3] = { 0.22, 0.55, 1 }, [4] = { 0.62, 0.38, 0.95 } }
local SUMMON_COLOR = { 0.78, 0.22, 0.14 }
local RECALL_COLOR = { 0.62, 0.62, 0.62 }
local CURRENT_COLOR = { 1, 0.82, 0 }
local SETS = 3
local BTN, GAP = 36, 14

local db
local holder, rows, recallButton, chooser = nil, {}, nil, nil
local pendingLayout = false

local function Print(msg) print("|cff3fa9ffTotemSets|r: " .. msg) end
local function IsSecret(v) return issecretvalue and issecretvalue(v) end

-- Action slot for set `set` (1-3) and totem slot `ts` (1-4). Call of the Elements uses
-- 133-136, Ancestors 137-140, Spirits 141-144.
local BASE = 132
local function ActionFor(set, ts)
	return BASE + (set - 1) * 4 + ts
end

local function Known(spellID)
	if not spellID then return false end
	if C_SpellBook and C_SpellBook.IsSpellKnown then
		local ok, known = pcall(C_SpellBook.IsSpellKnown, spellID)
		if ok and known then return true end
	end
	if IsSpellKnown then
		local ok, known = pcall(IsSpellKnown, spellID)
		if ok and known then return true end
	end
	if IsPlayerSpell then
		local ok, known = pcall(IsPlayerSpell, spellID)
		if ok and known then return true end
	end
	return false
end

local function SpellIcon(spellID)
	if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(spellID) end
	return GetSpellTexture and GetSpellTexture(spellID)
end

local function SpellName(spellID)
	if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(spellID) end
	return GetSpellInfo and (GetSpellInfo(spellID))
end

local function ActionSpell(action)
	-- Which totem is assigned to this slot right now?
	local GetInfo = (C_ActionBar and C_ActionBar.GetActionInfo) or GetActionInfo
	if not GetInfo then return nil end
	local ok, kind, id = pcall(GetInfo, action)
	if ok and not IsSecret(id) and id and id ~= 0 then return id end
	return nil
end

local function TotemChoices(action)
	if not GetMultiCastTotemSpells then return {} end
	local ok, a, b, c, d, e, f, g, h = pcall(GetMultiCastTotemSpells, action)
	local out = {}
	if ok then
		for _, id in ipairs({ a, b, c, d, e, f, g, h }) do
			if id and id ~= 0 then out[#out + 1] = id end
		end
	end
	return out
end

------------------------------------------------------------------------
-- Buttons
------------------------------------------------------------------------

-- Square frame like the default bar: thin black edge, colored band, thin black edge, icon.
local function SetBorderColor(b, c)
	b.border:SetColorTexture(c[1], c[2], c[3], 1)
	b.borderShine:SetColorTexture(math.min(1, c[1] + 0.3), math.min(1, c[2] + 0.3), math.min(1, c[3] + 0.3), 0.55)
end

local function StyleButton(b, color)
	b:SetSize(BTN, BTN)
	b.outer = b:CreateTexture(nil, "BACKGROUND", nil, 0)
	b.outer:SetPoint("TOPLEFT", -4, 4)
	b.outer:SetPoint("BOTTOMRIGHT", 4, -4)
	b.outer:SetColorTexture(0, 0, 0, 0.9)
	b.border = b:CreateTexture(nil, "BACKGROUND", nil, 1)
	b.border:SetPoint("TOPLEFT", -3, 3)
	b.border:SetPoint("BOTTOMRIGHT", 3, -3)
	-- lighter top edge so the frame reads as beveled
	b.borderShine = b:CreateTexture(nil, "BACKGROUND", nil, 2)
	b.borderShine:SetPoint("TOPLEFT", -3, 3)
	b.borderShine:SetPoint("TOPRIGHT", 3, 3)
	b.borderShine:SetHeight(1)
	b.inner = b:CreateTexture(nil, "BACKGROUND", nil, 3)
	b.inner:SetAllPoints()
	b.inner:SetColorTexture(0, 0, 0, 1)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetPoint("TOPLEFT", 1, -1)
	b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
	b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	SetBorderColor(b, color or RECALL_COLOR)
	b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	b:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")
	b.cooldown = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
	b.cooldown:SetAllPoints()
	b:RegisterForClicks("AnyUp", "AnyDown")
end

local OpenChooser -- forward
local StopMove -- forward

local function MakeSummonButton(set)
	local b = CreateFrame("Button", "TotemSetsSummon" .. set, holder, "SecureActionButtonTemplate")
	StyleButton(b, SUMMON_COLOR)
	b.spell = SUMMON_SPELLS[set]
	b:SetAttribute("type", "spell")
	b:SetAttribute("spell", b.spell)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(self.spell) else GameTooltip:SetText(SpellName(self.spell) or "") end
		GameTooltip:AddLine("Drops all four totems in this row.", 0.7, 0.7, 0.7)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", GameTooltip_Hide)
	return b
end

local function MakeTotemButton(set, ts)
	local b = CreateFrame("Button", ("TotemSets%d_%d"):format(set, ts), holder, "SecureActionButtonTemplate")
	StyleButton(b, ELEMENT_COLORS[ts])
	b.set, b.ts, b.action = set, ts, ActionFor(set, ts)
	b:SetAttribute("type1", "action")
	b:SetAttribute("action", b.action)
	-- Right-click opens the chooser (handled outside the secure click, out of combat only).
	b:HookScript("PostClick", function(self, button, down)
		if button == "RightButton" and not down then OpenChooser(self) end
	end)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		local spell = ActionSpell(self.action)
		if spell and GameTooltip.SetSpellByID then
			GameTooltip:SetSpellByID(spell)
		else
			GameTooltip:SetText(ELEMENT_NAMES[self.ts] .. " totem: none set")
		end
		GameTooltip:AddLine("Left-click: drop this totem", 0.7, 0.7, 0.7)
		GameTooltip:AddLine("Right-click: choose a different " .. ELEMENT_NAMES[self.ts]:lower() .. " totem for this set", 0.7, 0.7, 0.7)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", GameTooltip_Hide)
	return b
end

------------------------------------------------------------------------
-- Totem chooser (secure "multispell" buttons edit the game's totem bar)
------------------------------------------------------------------------

local function CreateChooser()
	chooser = CreateFrame("Frame", "TotemSetsChooser", UIParent, "BackdropTemplate")
	chooser:SetFrameStrata("DIALOG")
	chooser:SetClampedToScreen(true)
	if chooser.SetBackdrop then
		chooser:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
		chooser:SetBackdropColor(0, 0, 0, 0.85)
		chooser:SetBackdropBorderColor(0.3, 0.65, 1, 0.9)
	end
	chooser.buttons = {}
	chooser:Hide()
	chooser:SetScript("OnShow", function(self) self.shownAt = GetTime() end)
	-- Close when you click anywhere else.
	chooser:SetScript("OnUpdate", function(self)
		if InCombatLockdown() then self:Hide() return end
		if (IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton"))
			and not self:IsMouseOver() and GetTime() - (self.shownAt or 0) > 0.2 then
			self:Hide()
		end
	end)
	tinsert(UISpecialFrames, "TotemSetsChooser")
end

local function ChooserButton(i)
	local b = chooser.buttons[i]
	if b then return b end
	b = CreateFrame("Button", "TotemSetsChoice" .. i, chooser, "SecureActionButtonTemplate")
	StyleButton(b)
	b:SetAttribute("type", "multispell")
	b:HookScript("PostClick", function()
		if not InCombatLockdown() then chooser:Hide() end
	end)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(self.spell) end
		GameTooltip:AddLine("Click to use this totem in the set", 0.7, 0.7, 0.7)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", GameTooltip_Hide)
	chooser.buttons[i] = b
	return b
end

OpenChooser = function(owner)
	if InCombatLockdown() then
		Print("can't change totems in combat.")
		return
	end
	if not chooser then CreateChooser() end
	local choices = TotemChoices(owner.action)
	if #choices == 0 then
		Print("you don't know any " .. ELEMENT_NAMES[owner.ts]:lower() .. " totems yet.")
		return
	end
	local current = ActionSpell(owner.action)
	for i, spell in ipairs(choices) do
		local b = ChooserButton(i)
		b.spell = spell
		b:SetAttribute("action", owner.action)
		b:SetAttribute("spell", spell)
		b.icon:SetTexture(SpellIcon(spell))
		SetBorderColor(b, spell == current and CURRENT_COLOR or ELEMENT_COLORS[owner.ts])
		b:ClearAllPoints()
		b:SetPoint("LEFT", chooser, "LEFT", 10 + (i - 1) * (BTN + GAP), 0)
		b:Show()
	end
	for i = #choices + 1, #chooser.buttons do chooser.buttons[i]:Hide() end
	chooser:SetSize(20 + #choices * (BTN + GAP) - GAP, BTN + 20)
	chooser:ClearAllPoints()
	chooser:SetPoint("BOTTOM", owner, "TOP", 0, 8)
	chooser:SetScale(holder:GetScale())
	chooser:Show()
end

------------------------------------------------------------------------
-- Layout & refresh
------------------------------------------------------------------------

local function Refresh()
	if not holder then return end
	for set = 1, SETS do
		local row = rows[set]
		local known = Known(SUMMON_SPELLS[set])
		row.known = known
		row.summon.icon:SetTexture(SpellIcon(SUMMON_SPELLS[set]))
		row.summon.icon:SetDesaturated(not known)
		for _, b in ipairs(row.totems) do
			local spell = ActionSpell(b.action)
			if spell then
				b.icon:SetTexture(SpellIcon(spell))
				b.icon:SetDesaturated(false)
				b.icon:SetAlpha(1)
			else
				b.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
				b.icon:SetDesaturated(true)
				b.icon:SetAlpha(0.35)
			end
		end
		-- Summon cooldown swipe
		if C_Spell and C_Spell.GetSpellCooldown then
			local ok, cd = pcall(C_Spell.GetSpellCooldown, SUMMON_SPELLS[set])
			if ok and cd and not IsSecret(cd.startTime) and cd.startTime and cd.duration then
				row.summon.cooldown:SetCooldown(cd.startTime, cd.duration)
			end
		end
	end
	if recallButton then
		recallButton.icon:SetTexture(SpellIcon(recallButton.spell))
	end
end

local function Layout()
	if InCombatLockdown() then pendingLayout = true return end
	pendingLayout = false
	local y = 0
	local shownRows = 0
	for set = 1, SETS do
		local row = rows[set]
		local show = row.known or db.showUnknown
		row.summon:SetShown(show)
		for _, b in ipairs(row.totems) do b:SetShown(show) end
		if show then
			row.summon:ClearAllPoints()
			row.summon:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -y)
			local prev = row.summon
			for _, b in ipairs(row.totems) do
				b:ClearAllPoints()
				b:SetPoint("LEFT", prev, "RIGHT", prev == row.summon and GAP + 6 or GAP, 0)
				prev = b
			end
			y = y + BTN + GAP
			shownRows = shownRows + 1
			if not recallButton.placed then
				recallButton:ClearAllPoints()
				recallButton:SetPoint("LEFT", prev, "RIGHT", GAP + 6, 0)
				recallButton.placed = true
			end
		end
	end
	recallButton.placed = nil
	recallButton:SetShown(shownRows > 0)
	holder:SetSize(BTN * 6 + GAP * 5 + 12, math.max(BTN, y - GAP))
	holder.label:SetShown(shownRows == 0)
end

local function StartMove(force)
	if InCombatLockdown() then Print("can't move it in combat.") return end
	if db.locked and not force then return end
	holder:StartMoving()
	holder.moving = true
end

StopMove = function()
	if not holder or not holder.moving then return end
	holder.moving = nil
	holder:StopMovingOrSizing()
	local p, _, rp, x, y = holder:GetPoint()
	db.pos = { p, rp, x, y }
end

local function Create()
	holder = CreateFrame("Frame", "TotemSetsFrame", UIParent)
	holder:SetClampedToScreen(true)
	holder:SetMovable(true)
	holder:EnableMouse(false) -- don't block clicks in the gaps between buttons
	local p = db.pos
	if p then holder:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else holder:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 220) end
	holder:SetScale(db.scale or 1)

	-- Drag handle: a real mouse-enabled frame on the left edge (the totem buttons themselves stay clickable).
	local grip = CreateFrame("Frame", "TotemSetsGrip", holder)
	grip:SetPoint("TOPRIGHT", holder, "TOPLEFT", -8, 4)
	grip:SetPoint("BOTTOMRIGHT", holder, "BOTTOMLEFT", -8, -4)
	grip:SetWidth(12)
	grip:EnableMouse(true)
	grip.tex = grip:CreateTexture(nil, "ARTWORK")
	grip.tex:SetAllPoints()
	grip.tex:SetColorTexture(0.3, 0.65, 1, 0.6)
	grip:SetScript("OnMouseDown", function(_, button) if button == "LeftButton" then StartMove() end end)
	grip:SetScript("OnMouseUp", StopMove)
	grip:SetScript("OnEnter", function(self)
		self.tex:SetColorTexture(0.45, 0.8, 1, 0.9)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetText("TotemSets")
		GameTooltip:AddLine("Hold left-click and drag to move.", 0.8, 0.8, 0.8)
		GameTooltip:AddLine("/tsets lock to hide this handle.", 0.6, 0.6, 0.6)
		GameTooltip:Show()
	end)
	grip:SetScript("OnLeave", function(self) self.tex:SetColorTexture(0.3, 0.65, 1, 0.6) GameTooltip:Hide() end)
	holder.grip = grip

	-- Move mode (/tsets move): covers the whole bar so you can grab it anywhere.
	local mover = CreateFrame("Frame", "TotemSetsMover", holder)
	mover:SetPoint("TOPLEFT", -6, 6)
	mover:SetPoint("BOTTOMRIGHT", 6, -6)
	mover:SetFrameLevel(holder:GetFrameLevel() + 30)
	mover:EnableMouse(true)
	mover.tex = mover:CreateTexture(nil, "OVERLAY")
	mover.tex:SetAllPoints()
	mover.tex:SetColorTexture(0.2, 0.55, 1, 0.45)
	mover.text = mover:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	mover.text:SetPoint("CENTER")
	mover.text:SetText("Drag to move - type /tsets move when done")
	mover:SetScript("OnMouseDown", function(_, button) if button == "LeftButton" then StartMove(true) end end)
	mover:SetScript("OnMouseUp", StopMove)
	mover:Hide()
	holder.mover = mover

	holder.label = holder:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	holder.label:SetPoint("LEFT", 4, 0)
	holder.label:SetText("TotemSets: no Call spells learned yet")

	for set = 1, SETS do
		local row = { totems = {} }
		row.summon = MakeSummonButton(set)
		for _, ts in ipairs(ORDER) do
			row.totems[#row.totems + 1] = MakeTotemButton(set, ts)
		end
		rows[set] = row
	end

	recallButton = CreateFrame("Button", "TotemSetsRecall", holder, "SecureActionButtonTemplate")
	StyleButton(recallButton, RECALL_COLOR)
	recallButton.spell = RECALL_SPELLS[1]
	recallButton:SetAttribute("type", "spell")
	recallButton:SetAttribute("spell", recallButton.spell)
	recallButton:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(self.spell) end
		GameTooltip:Show()
	end)
	recallButton:SetScript("OnLeave", GameTooltip_Hide)

	holder.grip:SetShown(not db.locked)
	holder:SetShown(db.shown)
end

------------------------------------------------------------------------
-- Events & slash
------------------------------------------------------------------------

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("UPDATE_MULTI_CAST_ACTIONBAR")
f:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
f:RegisterEvent("SPELLS_CHANGED")
f:RegisterEvent("SPELL_UPDATE_COOLDOWN")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:RegisterEvent("PLAYER_REGEN_DISABLED")
f:SetScript("OnEvent", function(self, event, arg1)
	if event == "ADDON_LOADED" then
		if arg1 ~= ADDON_NAME then return end
		TotemSetsDB = TotemSetsDB or {}
		db = TotemSetsDB
		if db.shown == nil then db.shown = true end
		Create()
		self:UnregisterEvent("ADDON_LOADED")
		return
	end
	if not holder then return end
	if event == "PLAYER_REGEN_DISABLED" then
		StopMove()
		if holder.mover:IsShown() then holder.mover:Hide() Print("move mode off (combat).") end
		return
	end
	if event == "ACTIONBAR_SLOT_CHANGED" and arg1 and (arg1 < BASE + 1 or arg1 > BASE + 12) then return end
	Refresh()
	if event ~= "SPELL_UPDATE_COOLDOWN" then Layout() end
end)

SLASH_TOTEMSETS1 = "/totemsets"
SLASH_TOTEMSETS2 = "/tsets"
SlashCmdList.TOTEMSETS = function(msg)
	msg = strtrim(msg or ""):lower()
	local cmd, rest = msg:match("^(%S*)%s*(.-)$")
	if InCombatLockdown() then Print("not in combat.") return end
	if cmd == "" then
		db.shown = not db.shown
		holder:SetShown(db.shown)
	elseif cmd == "lock" then
		db.locked = not db.locked
		holder.grip:SetShown(not db.locked)
		Print(db.locked and "locked." or "unlocked - drag the blue strip on the left to move it.")
	elseif cmd == "move" then
		holder.mover:SetShown(not holder.mover:IsShown())
		if not db.shown then db.shown = true holder:Show() end
		Print(holder.mover:IsShown() and "drag the blue box to move the bar. Type /tsets move again when you're done." or "position saved.")
	elseif cmd == "scale" and tonumber(rest) then
		db.scale = math.max(0.5, math.min(2.5, tonumber(rest)))
		holder:SetScale(db.scale)
	elseif cmd == "reset" then
		db.pos, db.scale = nil, 1
		holder:ClearAllPoints()
		holder:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 220)
		holder:SetScale(1)
	elseif cmd == "all" then
		db.showUnknown = not db.showUnknown
		Layout()
		Print(db.showUnknown and "showing all three rows, even sets you haven't learned." or "only showing sets you've learned.")
	else
		Print("/tsets - show/hide   /tsets move   /tsets lock   /tsets scale <0.5-2.5>   /tsets reset   /tsets all")
	end
end
