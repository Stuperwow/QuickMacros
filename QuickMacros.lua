-- QuickMacros
-- Pick a spell from your spellbook, pick a template (heal on mouseover/target/self, attack with
-- /startattack, ...), check the preview, and click Create: it's saved as a character-specific
-- macro, optionally straight onto your cursor so you can drop it on an action bar.
-- /qm opens it.

local ADDON_NAME = ...
local db

local function Print(msg) print("|cff7fd4ffQuickMacros|r: " .. msg) end

local QUESTION_ICON = 134400 -- INV_Misc_QuestionMark: with #showtooltip the spell's own icon shows

-- {spell} is replaced with the spell name.
local TEMPLATES = {
	{ key = "heal", label = "Heal / help", heal = true, desc = "Mouseover friend, else your friendly target, else yourself.",
		body = "#showtooltip\n/cast [@mouseover, help, nodead] [help, nodead] [@player] {spell}" },
	{ key = "attack", label = "Attack", desc = "Cast it and start auto-attacking.",
		body = "#showtooltip\n/cast {spell}\n/startattack" },
	{ key = "mouseattack", label = "Mouseover attack", desc = "Mouseover enemy, else your target. Starts auto-attack.",
		body = "#showtooltip\n/cast [@mouseover, harm, nodead] [] {spell}\n/startattack" },
	{ key = "interrupt", label = "Interrupt", desc = "Stops your own cast first so it goes off instantly.",
		body = "#showtooltip\n/stopcasting\n/cast {spell}" },
	{ key = "self", label = "Self cast", desc = "Always casts on yourself.",
		body = "#showtooltip\n/cast [@player] {spell}" },
	{ key = "plain", label = "Plain", desc = "Just casts it - shows the spell's tooltip and cooldown.",
		body = "#showtooltip\n/cast {spell}" },
}
------------------------------------------------------------------------
-- Warriors: stance dancing
------------------------------------------------------------------------

local IS_WARRIOR = select(2, UnitClass("player")) == "WARRIOR"
local STANCES = { "Battle Stance", "Defensive Stance", "Berserker Stance" } -- [stance:1/2/3]
local STANCE_SHORT = { "Battle", "Defensive", "Berserker" }

-- Which stances each warrior ability can be used in (1 Battle, 2 Defensive, 3 Berserker).
-- Abilities not listed work in any stance.
local STANCE_REQ = {
	["Overpower"] = { 1 }, ["Charge"] = { 1 }, ["Thunder Clap"] = { 1 }, ["Mocking Blow"] = { 1 },
	["Retaliation"] = { 1 }, ["Sweeping Strikes"] = { 1 },
	["Revenge"] = { 2 }, ["Taunt"] = { 2 }, ["Disarm"] = { 2 }, ["Shield Wall"] = { 2 },
	["Shield Block"] = { 2 }, ["Intervene"] = { 2 },
	["Intercept"] = { 3 }, ["Whirlwind"] = { 3 }, ["Berserker Rage"] = { 3 }, ["Recklessness"] = { 3 },
	["Pummel"] = { 3 },
	["Rend"] = { 1, 2 }, ["Shield Bash"] = { 1, 2 },
	["Hamstring"] = { 1, 3 }, ["Execute"] = { 1, 3 }, ["Victory Rush"] = { 1, 3 },
}

-- Ready-made warrior macros (shown at the top of the spell list for warriors).
local COMBOS = {
	{ name = "Charge / Intercept", macroName = "Charge/Intercept", needs = { "Charge", "Intercept" }, iconSpell = "Charge",
		desc = "Charge in Battle Stance, Intercept in Berserker. In Defensive it swaps you to Battle first.",
		body = "#showtooltip\n/cast [stance:1] Charge; [stance:3] Intercept; Battle Stance" },
	{ name = "Shield Bash / Pummel", macroName = "Bash/Pummel", needs = { "Shield Bash", "Pummel" }, iconSpell = "Shield Bash",
		desc = "Pummel in Berserker Stance, Shield Bash in Battle or Defensive (needs a shield).",
		body = "#showtooltip\n/cast [stance:3] Pummel; Shield Bash" },
}

-- Build the stance-dance macro: cast it if you're in a right stance, otherwise switch to the
-- first allowed stance (press again to cast - WoW needs two presses to swap and use).
local function StanceBody(spell, allowed, attack)
	local list = {}
	for i = 1, 3 do if allowed[i] then list[#list + 1] = i end end
	local lines = { "#showtooltip " .. spell }
	if #list == 0 or #list == 3 then
		lines[2] = "/cast " .. spell
	else
		local cond = {}
		for _, i in ipairs(list) do cond[#cond + 1] = i end
		lines[2] = ("/cast [stance:%s] %s; %s"):format(table.concat(cond, "/"), spell, STANCES[list[1]])
	end
	if attack then lines[#lines + 1] = "/startattack" end
	return table.concat(lines, "\n")
end

if IS_WARRIOR then
	table.insert(TEMPLATES, 1, { key = "stance", label = "Stance swap", stance = true,
		desc = "Casts it in the right stance; otherwise swaps you into it - press again to use it." })
end

-- Heal macro, optionally only for people in your party or raid. There is no macro check for
-- "is a player", but [raid] is true only for your group (and their pets), so it skips totems,
-- friendly NPCs and strangers.
local HEAL_OPTS = {
	{ key = "healGroupMouseover", label = "Mouseover: group only",
		tip = "Mouseover heals only land on people in your party or raid (and their pets). Totems, friendly NPCs and strangers are skipped, and it falls through to your target or yourself." },
	{ key = "healGroupTarget", label = "Target: group only",
		tip = "Your friendly target is only healed if they're in your party or raid. Otherwise it heals you. Leave this off to still heal a stranger or NPC you've deliberately targeted." },
}
local function HealBody(spell, opts)
	opts = opts or {}
	local mo = opts.healGroupMouseover and ", raid" or ""
	local tg = opts.healGroupTarget and ", raid" or ""
	return ("#showtooltip\n/cast [@mouseover, help, nodead%s] [help, nodead%s] [@player] %s"):format(mo, tg, spell)
end

local TEMPLATE_BY_KEY = {}
for _, t in ipairs(TEMPLATES) do TEMPLATE_BY_KEY[t.key] = t end

------------------------------------------------------------------------
-- Spellbook
------------------------------------------------------------------------

local spells = {} -- { name, spellID, icon, helpful, harmful }

local function IsHelpful(id, name)
	if C_Spell and C_Spell.IsSpellHelpful then
		local ok, v = pcall(C_Spell.IsSpellHelpful, id)
		if ok then return v end
	end
	if IsHelpfulSpell then
		local ok, v = pcall(IsHelpfulSpell, name)
		if ok then return v end
	end
end

local function IsHarmful(id, name)
	if C_Spell and C_Spell.IsSpellHarmful then
		local ok, v = pcall(C_Spell.IsSpellHarmful, id)
		if ok then return v end
	end
	if IsHarmfulSpell then
		local ok, v = pcall(IsHarmfulSpell, name)
		if ok then return v end
	end
end

local function AddSpell(seen, name, id, icon)
	if not name or name == "" or seen[name] then return end
	seen[name] = true
	spells[#spells + 1] = { name = name, spellID = id, icon = icon, helpful = IsHelpful(id, name), harmful = IsHarmful(id, name) }
end

local function ScanSpellbook()
	wipe(spells)
	local seen = {} -- one entry per spell name (ranks collapse - /cast uses your best rank)
	if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and Enum and Enum.SpellBookSpellBank then
		local bank = Enum.SpellBookSpellBank.Player
		for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
			local li = C_SpellBook.GetSpellBookSkillLineInfo(line)
			if li and not li.shouldHide then
				for slot = li.itemIndexOffset + 1, li.itemIndexOffset + li.numSpellBookItems do
					local info = C_SpellBook.GetSpellBookItemInfo(slot, bank)
					if info and not info.isPassive and not info.isOffSpec
						and (info.itemType == Enum.SpellBookItemType.Spell) then
						AddSpell(seen, info.name, info.spellID or info.actionID, info.iconID)
					end
				end
			end
		end
	elseif GetNumSpellTabs then
		for tab = 1, GetNumSpellTabs() do
			local _, _, offset, count = GetSpellTabInfo(tab)
			for i = offset + 1, offset + count do
				local name = GetSpellBookItemName(i, BOOKTYPE_SPELL or "spell")
				local kind, id = GetSpellBookItemInfo(i, BOOKTYPE_SPELL or "spell")
				if kind == "SPELL" and not (IsPassiveSpell and IsPassiveSpell(i, BOOKTYPE_SPELL or "spell")) then
					AddSpell(seen, name, id, GetSpellBookItemTexture and GetSpellBookItemTexture(i, BOOKTYPE_SPELL or "spell"))
				end
			end
		end
	end
	table.sort(spells, function(a, b) return a.name < b.name end)
	if IS_WARRIOR then
		local have = {}
		for _, sp in ipairs(spells) do have[sp.name] = sp end
		for k = #COMBOS, 1, -1 do
			local c = COMBOS[k]
			if have[c.needs[1]] or have[c.needs[2]] then
				local src = have[c.iconSpell] or have[c.needs[1]] or have[c.needs[2]]
				table.insert(spells, 1, { name = c.name, combo = c, icon = src and src.icon, harmful = true })
			end
		end
	end
end

local function Suggest(s)
	if IS_WARRIOR and STANCE_REQ[s.name] then return "stance" end
	if s.helpful and not s.harmful then return "heal" end
	if s.harmful then return "attack" end
	return "plain"
end

------------------------------------------------------------------------
-- Macros
------------------------------------------------------------------------

-- The game's limit lives in its macro UI (MAX_CHARACTER_MACROS), which only exists once that UI
-- has loaded. Only use it for display - the game itself decides whether a macro fits.
local function MaxCharMacros()
	if not MAX_CHARACTER_MACROS then
		local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
		if load then pcall(load, "Blizzard_MacroUI") end
	end
	return MAX_CHARACTER_MACROS
end

local function CharMacroCount()
	local _, perChar = GetNumMacros()
	return perChar or 0
end

-- Create (or update, if one with this name exists) a character macro. Returns index or nil, message.
local function SaveMacro(name, body)
	if InCombatLockdown() then return nil, "can't make macros in combat." end
	name = strtrim(name or "")
	if name == "" then return nil, "give the macro a name." end
	if #body > 255 then return nil, "macro is too long (255 characters max)." end
	local existing = GetMacroIndexByName(name)
	if existing and existing > 0 then
		local ok, idx = pcall(EditMacro, existing, name, QUESTION_ICON, body)
		if not ok then return nil, "couldn't update it: " .. tostring(idx) end
		return idx or existing, "updated \"" .. name .. "\"."
	end
	-- Let the game decide if there's room; it refuses when your character macros are full.
	local before = CharMacroCount()
	local ok, idx = pcall(CreateMacro, name, QUESTION_ICON, body, true)
	if not ok or not idx or idx == 0 then
		local max = MaxCharMacros()
		if max and before >= max then
			return nil, ("your character macros are full (%d/%d). Delete one in /macro first."):format(before, max)
		end
		return nil, "the game wouldn't create it" .. (ok and "" or (": " .. tostring(idx))) .. ". Your character macros may be full - check /macro."
	end
	return idx, "created \"" .. name .. "\" in your character macros."
end

------------------------------------------------------------------------
-- Window
------------------------------------------------------------------------

local win, listChild, listRows = nil, nil, {}
local selected, filter = nil, ""
local RefreshList, SelectSpell, UpdatePreview

local function Button(parent, text, w, onClick)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(w, 22)
	b:SetText(text)
	b:SetScript("OnClick", onClick)
	return b
end

local function Visible()
	local out = {}
	local f = filter:lower()
	for _, s in ipairs(spells) do
		if f == "" or s.name:lower():find(f, 1, true) then out[#out + 1] = s end
	end
	return out
end

local function ListRow(i)
	local r = listRows[i]
	if r then return r end
	r = CreateFrame("Button", nil, listChild)
	r:SetSize(196, 22)
	r:SetPoint("TOPLEFT", 0, -(i - 1) * 23)
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(20, 20)
	r.icon:SetPoint("LEFT", 2, 0)
	r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.text:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
	r.text:SetPoint("RIGHT", -2, 0)
	r.text:SetJustifyH("LEFT")
	r.text:SetWordWrap(false)
	r.sel = r:CreateTexture(nil, "BACKGROUND")
	r.sel:SetAllPoints()
	r.sel:SetColorTexture(0.2, 0.55, 1, 0.3)
	r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	r:SetScript("OnClick", function(self) SelectSpell(self.spell) end)
	r:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if self.spell.combo then
			GameTooltip:SetText(self.spell.name)
			GameTooltip:AddLine(self.spell.combo.desc, 1, 1, 1, true)
		elseif self.spell.spellID and GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(self.spell.spellID) else GameTooltip:SetText(self.spell.name) end
		GameTooltip:Show()
	end)
	r:SetScript("OnLeave", GameTooltip_Hide)
	listRows[i] = r
	return r
end

RefreshList = function()
	local list = Visible()
	for i, s in ipairs(list) do
		local r = ListRow(i)
		r.spell = s
		r.icon:SetTexture(s.icon or QUESTION_ICON)
		r.text:SetText(s.combo and ("|cffffd200" .. s.name .. "|r") or s.name)
		r.sel:SetShown(selected == s)
		r:Show()
	end
	for i = #list + 1, #listRows do listRows[i]:Hide() end
	listChild:SetHeight(math.max(1, #list * 23))
	win.empty:SetShown(#list == 0)
	local max = MaxCharMacros()
	win.count:SetText(max and ("Character macros: %d / %d"):format(CharMacroCount(), max) or ("Character macros: %d"):format(CharMacroCount()))
end

UpdatePreview = function()
	if not selected then return end
	local combo = selected.combo
	local t = TEMPLATE_BY_KEY[win.template] or TEMPLATES[1]
	if combo then
		win.body:SetText(combo.body)
	elseif t.stance then
		win.body:SetText(StanceBody(selected.name, win.stances, selected.harmful))
	elseif t.heal then
		win.body:SetText(HealBody(selected.name, db))
	else
		win.body:SetText((t.body:gsub("{spell}", function() return selected.name end)))
	end
	for _, b in ipairs(win.tplButtons) do
		b:SetChecked(not combo and b.key == win.template)
		b:SetEnabled(not combo)
		b:SetAlpha(combo and 0.4 or 1)
	end
	local desc = combo and combo.desc or t.desc
	if not combo and t.heal and (db.healGroupMouseover or db.healGroupTarget) then
		desc = (db.healGroupMouseover and "Mouseover group member" or "Mouseover friend")
			.. (db.healGroupTarget and ", else your target if they're in your group" or ", else your friendly target") .. ", else yourself."
	end
	win.tplDesc:SetText(desc)
	local showHeal = not combo and t.heal
	for i, c in ipairs(win.healChecks or {}) do
		c:SetShown(showHeal)
		c:SetChecked(db[HEAL_OPTS[i].key] and true or false)
	end
	local showStances = IS_WARRIOR and not combo and t.stance
	if win.stanceLabel then win.stanceLabel:SetShown(showStances) end
	for i, c in ipairs(win.stanceChecks) do
		c:SetShown(showStances)
		c:SetChecked(win.stances[i] and true or false)
	end
	local existing = GetMacroIndexByName(strtrim(win.name:GetText() or ""))
	win.create:SetText(existing and existing > 0 and "Update macro" or "Create macro")
end

SelectSpell = function(s)
	selected = s
	win.icon:SetTexture(s.icon or QUESTION_ICON)
	win.spellName:SetText(s.name)
	win.template = s.combo and win.template or Suggest(s)
	win.stances = {}
	for _, i in ipairs(STANCE_REQ[s.name] or { 1 }) do win.stances[i] = true end
	win.name:SetText(s.combo and s.combo.macroName or s.name:sub(1, 16))
	UpdatePreview()
	win.right:Show()
	win.hint:Hide()
	for _, r in ipairs(listRows) do r.sel:SetShown(r.spell == s) end
end

local function DoCreate(pickup)
	local idx, msg = SaveMacro(win.name:GetText(), win.body:GetText() or "")
	if not idx then
		win.status:SetText("|cffff6060" .. msg:gsub("^%l", string.upper) .. "|r")
		return
	end
	win.status:SetText("|cff40ff40" .. msg:gsub("^%l", string.upper) .. "|r" .. (pickup and " Click an action bar slot to place it." or ""))
	Print(msg)
	if pickup and PickupMacro then PickupMacro(idx) end
	RefreshList()
	UpdatePreview()
end

local function CreateWindow()
	win = CreateFrame("Frame", "QuickMacrosFrame", UIParent, "BasicFrameTemplateWithInset")
	win:SetSize(620, 480)
	win:SetFrameStrata("HIGH")
	win:SetClampedToScreen(true)
	win:SetMovable(true)
	win:EnableMouse(true)
	win:RegisterForDrag("LeftButton")
	win:SetScript("OnDragStart", win.StartMoving)
	win:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local p, _, rp, x, y = self:GetPoint()
		db.pos = { p, rp, x, y }
	end)
	local p = db.pos
	if p then win:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else win:SetPoint("CENTER") end
	if win.TitleText then win.TitleText:SetText("QuickMacros - character macros") end
	tinsert(UISpecialFrames, "QuickMacrosFrame")

	-- Left: search + spell list
	local search = CreateFrame("EditBox", nil, win, "InputBoxTemplate")
	search:SetSize(196, 20)
	search:SetPoint("TOPLEFT", 18, -32)
	search:SetAutoFocus(false)
	search:SetScript("OnTextChanged", function(self) filter = self:GetText() or ""; RefreshList() end)
	search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	search.hint = search:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	search.hint:SetPoint("LEFT", 4, 0)
	search.hint:SetText("Search spells")
	search:SetScript("OnEditFocusGained", function(self) self.hint:Hide() end)
	search:SetScript("OnEditFocusLost", function(self) self.hint:SetShown((self:GetText() or "") == "") end)

	local sf = CreateFrame("ScrollFrame", "QuickMacrosSpellScroll", win, "UIPanelScrollFrameTemplate")
	sf:SetPoint("TOPLEFT", 12, -58)
	sf:SetSize(202, 340)
	listChild = CreateFrame("Frame", nil, sf)
	listChild:SetSize(196, 1)
	sf:SetScrollChild(listChild)
	win.empty = listChild:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	win.empty:SetPoint("TOPLEFT", 4, -6)
	win.empty:SetText("No spells match.")

	win.count = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	win.count:SetPoint("BOTTOMLEFT", 16, 16)

	local divider = win:CreateTexture(nil, "ARTWORK")
	divider:SetColorTexture(0.6, 0.5, 0.2, 0.5)
	divider:SetWidth(1)
	divider:SetPoint("TOPLEFT", 240, -30)
	divider:SetPoint("BOTTOMLEFT", 240, 12)

	win.hint = win:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	win.hint:SetPoint("CENTER", win, "CENTER", 120, 0)
	win.hint:SetWidth(320)
	win.hint:SetText("Pick a spell on the left to make a macro for it.")

	-- Right: editor
	local right = CreateFrame("Frame", nil, win)
	right:SetPoint("TOPLEFT", 252, -30)
	right:SetPoint("BOTTOMRIGHT", -12, 12)
	right:Hide()
	win.right = right

	win.icon = right:CreateTexture(nil, "ARTWORK")
	win.icon:SetSize(36, 36)
	win.icon:SetPoint("TOPLEFT", 0, -2)
	win.spellName = right:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	win.spellName:SetPoint("LEFT", win.icon, "RIGHT", 10, 0)
	win.spellName:SetPoint("RIGHT", -4, 0)
	win.spellName:SetJustifyH("LEFT")

	local th = right:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	th:SetPoint("TOPLEFT", 0, -48)
	th:SetText("Template")
	win.tplButtons = {}
	for i, t in ipairs(TEMPLATES) do
		local c = CreateFrame("CheckButton", nil, right, "UICheckButtonTemplate")
		c:SetSize(22, 22)
		for _, k in ipairs({ "Text", "text" }) do
			local fs = c[k]
			if type(fs) == "table" and fs.SetText then fs:SetText("") end
		end
		local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
		c:SetPoint("TOPLEFT", th, "BOTTOMLEFT", col * 170, -4 - row * 24)
		c.label = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		c.label:SetPoint("LEFT", c, "RIGHT", 2, 0)
		c.label:SetText(t.label)
		c.key = t.key
		c:SetScript("OnClick", function(self)
			win.template = self.key
			UpdatePreview()
		end)
		win.tplButtons[i] = c
	end
	local rowsUsed = math.ceil(#TEMPLATES / 2)
	local descY = -(4 + rowsUsed * 24 + 2)
	win.tplDesc = right:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	win.tplDesc:SetPoint("TOPLEFT", th, "BOTTOMLEFT", 2, descY)
	win.tplDesc:SetPoint("RIGHT", -4, 0)
	win.tplDesc:SetJustifyH("LEFT")

	-- Warriors: which stances the ability is used in (the first ticked one is the one it swaps to)
	win.stanceChecks = {}
	if IS_WARRIOR then
		local sl = right:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		sl:SetPoint("TOPLEFT", th, "BOTTOMLEFT", 2, descY - 34)
		sl:SetText("Use in:")
		win.stanceLabel = sl
		for i = 1, 3 do
			local c = CreateFrame("CheckButton", nil, right, "UICheckButtonTemplate")
			c:SetSize(20, 20)
			for _, k in ipairs({ "Text", "text" }) do
				local fs = c[k]
				if type(fs) == "table" and fs.SetText then fs:SetText("") end
			end
			c:SetPoint("LEFT", sl, "RIGHT", 6 + (i - 1) * 92, 0)
			c.label = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			c.label:SetPoint("LEFT", c, "RIGHT", 1, 0)
			c.label:SetText(STANCE_SHORT[i])
			c.index = i
			c:SetScript("OnClick", function(self)
				win.stances[self.index] = self:GetChecked() and true or nil
				UpdatePreview()
			end)
			c:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_TOP")
				GameTooltip:SetText(STANCES[self.index])
				GameTooltip:AddLine("Tick the stances the ability can be used in. If you're in another stance, the macro swaps you to the first ticked one.", 1, 1, 1, true)
				GameTooltip:Show()
			end)
			c:SetScript("OnLeave", GameTooltip_Hide)
			win.stanceChecks[i] = c
		end
	end

	-- Heal template options (same row as the warrior stance boxes; only one set shows at a time)
	win.healChecks = {}
	for i, o in ipairs(HEAL_OPTS) do
		local c = CreateFrame("CheckButton", nil, right, "UICheckButtonTemplate")
		c:SetSize(20, 20)
		for _, k in ipairs({ "Text", "text" }) do
			local fs = c[k]
			if type(fs) == "table" and fs.SetText then fs:SetText("") end
		end
		c:SetPoint("TOPLEFT", th, "BOTTOMLEFT", (i - 1) * 170, descY - 26)
		c.label = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		c.label:SetPoint("LEFT", c, "RIGHT", 1, 0)
		c.label:SetText(o.label)
		c:SetScript("OnClick", function(self)
			db[o.key] = self:GetChecked() and true or nil
			UpdatePreview()
		end)
		c:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText(o.label)
			GameTooltip:AddLine(o.tip, 1, 1, 1, true)
			GameTooltip:Show()
		end)
		c:SetScript("OnLeave", GameTooltip_Hide)
		c:Hide()
		win.healChecks[i] = c
	end

	local nameY = -(48 + 14 - descY + 18 + 30)
	local nl = right:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	nl:SetPoint("TOPLEFT", 0, nameY)
	nl:SetText("Name")
	win.name = CreateFrame("EditBox", nil, right, "InputBoxTemplate")
	win.name:SetSize(160, 20)
	win.name:SetPoint("LEFT", nl, "RIGHT", 12, 0)
	win.name:SetAutoFocus(false)
	win.name:SetMaxLetters(16)
	win.name:SetScript("OnTextChanged", function() if selected then
		local existing = GetMacroIndexByName(strtrim(win.name:GetText() or ""))
		win.create:SetText(existing and existing > 0 and "Update macro" or "Create macro")
	end end)
	win.name:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	win.name:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

	local bl = right:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	bl:SetPoint("TOPLEFT", 0, nameY - 28)
	bl:SetText("Macro  |cff888888(you can edit it)|r")
	local bg = CreateFrame("Frame", nil, right, "BackdropTemplate")
	bg:SetPoint("TOPLEFT", 0, nameY - 46)
	bg:SetPoint("RIGHT", -2, 0)
	bg:SetHeight(110)
	if bg.SetBackdrop then
		bg:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
		bg:SetBackdropColor(0, 0, 0, 0.6)
		bg:SetBackdropBorderColor(0.5, 0.5, 0.5, 0.8)
	end
	win.body = CreateFrame("EditBox", nil, bg)
	win.body:SetMultiLine(true)
	win.body:SetFontObject(ChatFontNormal)
	win.body:SetPoint("TOPLEFT", 6, -6)
	win.body:SetPoint("BOTTOMRIGHT", -6, 6)
	win.body:SetAutoFocus(false)
	win.body:SetMaxLetters(255)
	win.body:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	bg:EnableMouse(true)
	bg:SetScript("OnMouseDown", function() win.body:SetFocus() end)

	win.create = Button(right, "Create macro", 130, function() DoCreate(false) end)
	win.create:SetPoint("TOPLEFT", bg, "BOTTOMLEFT", 0, -10)
	local pick = Button(right, "Create & put on cursor", 170, function() DoCreate(true) end)
	pick:SetPoint("LEFT", win.create, "RIGHT", 6, 0)
	pick:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText("Create & put on cursor")
		GameTooltip:AddLine("Saves the macro and picks it up, so your next click on an action bar slot places it.", 1, 1, 1, true)
		GameTooltip:Show()
	end)
	pick:SetScript("OnLeave", GameTooltip_Hide)

	win.status = right:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	win.status:SetPoint("TOPLEFT", win.create, "BOTTOMLEFT", 2, -8)
	win.status:SetPoint("RIGHT", -4, 0)
	win.status:SetJustifyH("LEFT")

	local open = Button(win, "Open /macro", 100, function()
		if ShowMacroFrame then ShowMacroFrame()
		elseif MacroFrame_LoadUI then MacroFrame_LoadUI(); if MacroFrame then ShowUIPanel(MacroFrame) end end
	end)
	open:SetPoint("BOTTOMRIGHT", -14, 12)

	win:SetScript("OnShow", function()
		ScanSpellbook()
		RefreshList()
		win.status:SetText("")
	end)
	win:Hide()
end

------------------------------------------------------------------------
-- Events & slash
------------------------------------------------------------------------

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("SPELLS_CHANGED")
ev:SetScript("OnEvent", function(self, event, name)
	if event == "ADDON_LOADED" then
		if name ~= ADDON_NAME then return end
		QuickMacrosDB = QuickMacrosDB or {}
		db = QuickMacrosDB
	elseif event == "SPELLS_CHANGED" and win and win:IsShown() then
		ScanSpellbook()
		RefreshList()
	end
end)

SLASH_QUICKMACROS1 = "/qm"
SLASH_QUICKMACROS2 = "/quickmacros"
SlashCmdList.QUICKMACROS = function(msg)
	msg = strtrim(msg or "")
	if msg == "" then
		if not win then CreateWindow() end
		win:SetShown(not win:IsShown())
		return
	end
	-- Quick create from chat: /qm heal Chain Heal   /qm attack Flame Shock
	local key, spell = msg:match("^(%S+)%s+(.+)$")
	local t = key and TEMPLATE_BY_KEY[key:lower()]
	if not t then
		Print("/qm - open the window   /qm <template> <spell> - e.g. /qm heal Chain Heal")
		Print("templates: " .. (IS_WARRIOR and "stance, " or "") .. "heal, attack, mouseattack, interrupt, self, plain")
		return
	end
	local body
	if t.heal then
		body = HealBody(spell, db)
	elseif t.stance then
		if #spells == 0 then ScanSpellbook() end
		local allowed = {}
		for _, i in ipairs(STANCE_REQ[spell] or { 1 }) do allowed[i] = true end
		local harmful = true
		for _, sp in ipairs(spells) do if sp.name == spell then harmful = sp.harmful end end
		body = StanceBody(spell, allowed, harmful)
	else
		body = (t.body:gsub("{spell}", function() return spell end))
	end
	local idx, res = SaveMacro(spell:sub(1, 16), body)
	Print(res)
end
