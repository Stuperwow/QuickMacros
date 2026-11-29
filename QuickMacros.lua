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
	{ key = "heal", label = "Heal / help", desc = "Mouseover friend, else your friendly target, else yourself.",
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
end

local function Suggest(s)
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
		if self.spell.spellID and GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(self.spell.spellID) else GameTooltip:SetText(self.spell.name) end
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
		r.text:SetText(s.name)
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
	local t = TEMPLATE_BY_KEY[win.template] or TEMPLATES[1]
	win.body:SetText((t.body:gsub("{spell}", function() return selected.name end)))
	for _, b in ipairs(win.tplButtons) do
		b:SetChecked(b.key == win.template)
	end
	win.tplDesc:SetText(t.desc)
	local existing = GetMacroIndexByName(strtrim(win.name:GetText() or ""))
	win.create:SetText(existing and existing > 0 and "Update macro" or "Create macro")
end

SelectSpell = function(s)
	selected = s
	win.icon:SetTexture(s.icon or QUESTION_ICON)
	win.spellName:SetText(s.name)
	win.template = Suggest(s)
	win.name:SetText(s.name:sub(1, 16))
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
	win:SetSize(620, 440)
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
	win.tplDesc = right:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	win.tplDesc:SetPoint("TOPLEFT", th, "BOTTOMLEFT", 2, -82)
	win.tplDesc:SetPoint("RIGHT", -4, 0)
	win.tplDesc:SetJustifyH("LEFT")

	local nl = right:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	nl:SetPoint("TOPLEFT", 0, -158)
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
	bl:SetPoint("TOPLEFT", 0, -186)
	bl:SetText("Macro  |cff888888(you can edit it)|r")
	local bg = CreateFrame("Frame", nil, right, "BackdropTemplate")
	bg:SetPoint("TOPLEFT", 0, -204)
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
		Print("templates: heal, attack, mouseattack, interrupt, self, plain")
		return
	end
	local idx, res = SaveMacro(spell:sub(1, 16), (t.body:gsub("{spell}", function() return spell end)))
	Print(res)
end
