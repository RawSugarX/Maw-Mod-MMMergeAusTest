--[[ MAW Battle Map: the panel (draft 2)

Opens from a Computer Terminal in the Control Center, or with the panel key (B)
anywhere on the battle map. ESC or Close leaves it.

Left column: buy (monster, tier, level, count, where), flags.
Right column: auto-spawn (on/off, how often, % of gold or a set monster, where).
Built from the multiplayer UI helpers (clickable text), so no new art.
]]

local B = BattleMap
local TIERS = {"Random", "A", "B", "C"}	-- sel.tier: 0 = random, 1-3 = A-C
local TIER_LETTERS = {"A", "B", "C"}

-- spawn locations: shown name -> B.SpawnPoint key
local LOCS, LOC_KEY = {"All flags"}, {["All flags"] = "flags"}
for n = 1, B.Config.MAX_FLAGS do
	LOCS[#LOCS + 1] = "Flag " .. n
	LOC_KEY["Flag " .. n] = "flag" .. n
end
for _, v in ipairs{{"Party", "party"}, {"Random", "random"}, {"Random enemy", "enemy"}, {"Neutral area", "neutral"}} do
	LOCS[#LOCS + 1] = v[1]
	LOC_KEY[v[1]] = v[2]
end
local function locName(key)
	for name, k in pairs(LOC_KEY) do
		if k == key then
			return name
		end
	end
	return "All flags"
end

local sel = {fam = 1, tier = 0, level = 10, count = 1, loc = "Party", filter = nil}	-- fam 1 = Random monster
local list
local msg = ""

local function fmt(n)
	n = math.floor(n + 0.5)
	local s = tostring(n)
	while true do
		local k
		s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
		if k == 0 then
			return s
		end
	end
end

-- during a battle: your team's 5 families; otherwise every family
local listKey
local function sourceFamilies()
	local team = B.Active() and B.TeamFamilies(1)
	if not team then
		return B.Families(), "all"
	end
	local out = {}
	for _, a in ipairs(team) do
		out[#out + 1] = {B = a + 1, Name = Game.MonstersTxt[a + 1].Name}
	end
	return out, table.concat(team, ",")
end

local function families()
	local src, key = sourceFamilies()
	if key ~= listKey then
		list, listKey = nil, key
	end
	if not list then
		list = {}
		if not sel.filter then
			list[1] = {Random = true, Name = "Random monster"}
		end
		for _, f in ipairs(src) do
			if not sel.filter or f.Name:lower():find(sel.filter, 1, true) then
				list[#list + 1] = f
			end
		end
		if #list == 0 then
			list = src
			msg = "No monster matches that name."
		end
		sel.fam = math.min(math.max(sel.fam, 1), #list)
	end
	return list
end

local function isRandom()
	return families()[sel.fam].Random
end

-- the selected monster type; random picks are made when this is called
local function currentId()
	local f = families()[sel.fam]
	if f.Random then
		return B.RandomType(sel.tier)
	end
	local t = (sel.tier >= 1) and sel.tier or math.random(1, 3)
	return f.B - 2 + t
end

-- a stable type for showing name and price (random tier shows as B)
local function shownId()
	local fams = families()
	local f = fams[sel.fam]
	if f.Random then
		f = fams[2] or {B = 2}	-- show a team monster's price as the guide
	end
	local t = (sel.tier >= 1) and sel.tier or 2
	return f.B - 2 + t
end

local function tierName(id)
	return TIER_LETTERS[(id - 1) % 3 + 1]
end

function events.MultiplayerInitialized()
	local UI = Multiplayer.utils.UI
	local Screen = CustomUI.NewScreen(nil, "MawBattlePanel")

	local function close()
		Game.CurrentScreen = 0
	end
	local function active()
		return B.Active()
	end
	local function idle()
		return not B.Active()
	end
	local function auto()
		local s = mapvars.MawBattle
		return s and s.auto
	end

	CustomUI.CreateIcon{
		Icon = "ExSetScr2", X = 0, Y = 0, Layer = 1, BlockBG = true, Screen = Screen,
		Condition = function()
			if Keys.IsPressed(const.Keys.ESCAPE) then
				close()
			end
			return true
		end,
	}

	local function line(x, y, cond, action)
		return UI.SimpleText(Screen, " ", x, y, nil, cond, action)
	end

	-- title and status
	UI.SimpleText(Screen, "BATTLE CONSOLE", 30, 16)
	local status = {}
	for k = 1, 6 do
		status[k] = line(30, 22 + k*17)
	end
	local result = line(30, 432)

	-- pre-battle
	UI.SimpleText(Screen, "[ Start battle ]", 30, 160, nil, idle, function()
		local ok, err = B.Start()
		msg = ok and "The battle begins!" or err
		if ok then
			sel.level = B.PartyLevel()
			close()
		end
	end)

	-- AI income modifier (difficulty): before a battle under [Start battle],
	-- during one in the auto-spawn column
	local aiState = {income = 100}
	local function setAiIncome()
		B.SetAiIncomePct(aiState.income)
	end
	local aiIncomeIdle = UI.CustomNumeric(Screen, 30, 185, idle, "AI income %:", aiState, "income", 10, 0, 500, setAiIncome)
	local aiIncomeActive

	-------------------------------------------------------------------
	-- left: buy
	local X, Y0 = 30, 150
	UI.SimpleText(Screen, "BUY", X, Y0, nil, active)
	UI.SimpleText(Screen, "<", X, Y0 + 20, nil, active, function()
		sel.fam = (sel.fam - 2) % #families() + 1
	end)
	local name = line(X + 16, Y0 + 20, active)
	UI.SimpleText(Screen, ">", X + 250, Y0 + 20, nil, active, function()
		sel.fam = sel.fam % #families() + 1
	end)
	UI.SimpleText(Screen, "[Search]", X + 268, Y0 + 20, nil, active, function()
		UI.PopupInput("Search monsters", "Type part of a monster name (empty shows all).",
			{{header = "Name", default = sel.filter or "", empty = "", limit = 24}},
			"Search", "Cancel",
			function(values)
				local f = values.Name and values.Name:lower():match("^%s*(.-)%s*$") or ""
				sel.filter = f ~= "" and f or nil
				list = nil
				sel.fam = 1
				msg = ""
			end)
	end)

	local tier = UI.CustomListSwitch(Screen, X, Y0 + 40, active, "Tier:", TIERS, function(self, v)
		sel.tier = table.find(TIERS, v) - 1
	end)
	tier.Step = sel.tier + 1
	tier:Update()

	local level = UI.CustomNumeric(Screen, X, Y0 + 60, active, "Level:", sel, "level", 1, 1, B.Config.MAX_LEVEL)
	UI.SimpleText(Screen, "-10", X + 160, Y0 + 60, nil, active, function()
		sel.level = math.max(sel.level - 10, 1)
		level:Update()
	end)
	UI.SimpleText(Screen, "+10", X + 195, Y0 + 60, nil, active, function()
		sel.level = math.min(sel.level + 10, B.Config.MAX_LEVEL)
		level:Update()
	end)
	UI.SimpleText(Screen, "=party", X + 232, Y0 + 60, nil, active, function()
		sel.level = B.PartyLevel()
		level:Update()
	end)

	UI.CustomNumeric(Screen, X, Y0 + 80, active, "Count:", sel, "count", 1, 1, 50)

	local where = UI.CustomListSwitch(Screen, X, Y0 + 100, active, "Spawn at:", LOCS, function(self, v)
		sel.loc = v
	end)

	local cost = line(X, Y0 + 122, active)
	UI.SimpleText(Screen, "[ Buy ]", X, Y0 + 142, nil, active, function()
		local bought, err = {}, nil
		if isRandom() or sel.tier == 0 then
			-- each monster rolled separately
			for _ = 1, sel.count do
				local id = currentId()
				local ok
				ok, err = B.Buy(id, sel.level, 1, LOC_KEY[sel.loc])
				if not ok then break end
				bought[#bought + 1] = Game.MonstersTxt[id].Name
			end
		else
			local id = currentId()
			local ok
			ok, err = B.Buy(id, sel.level, sel.count, LOC_KEY[sel.loc])
			if ok then
				for _ = 1, sel.count do bought[#bought + 1] = Game.MonstersTxt[id].Name end
			end
		end
		if #bought > 0 and err then
			msg = err	-- the map filled up part way
		elseif #bought > 0 then
			msg = ("Bought level %d: %s"):format(sel.level, table.concat(bought, ", "))
			if #msg > 90 then msg = msg:sub(1, 87) .. "..." end
		else
			msg = err or "Nothing bought."
		end
	end)

	-- flags
	local flags = line(X, Y0 + 172, active)
	UI.SimpleText(Screen, "[New flag]", X + 150, Y0 + 172, nil, active, function()
		local n = B.NewFlag()
		msg = n and ("Flag %d is at your feet. Pick it up and drop it where you want spawns."):format(n)
			or ("You already have %d flags."):format(B.Config.MAX_FLAGS)
	end)
	local carry = UI.CustomListSwitch(Screen, X, Y0 + 192, active, "Carried flag spawns at you:", {"On", "Off"}, function(self, v)
		local s = mapvars.MawBattle
		s.opts = s.opts or {}
		s.opts.carryAtParty = (v == "On")
	end)

	-------------------------------------------------------------------
	-- right: auto-spawn
	local AX = 350
	UI.SimpleText(Screen, "AUTO-SPAWN", AX, Y0, nil, active)
	local autoOn = UI.CustomListSwitch(Screen, AX, Y0 + 20, active, "Auto:", {"Off", "On"}, function(self, v)
		local a = auto()
		if a then
			a.on = (v == "On")
			if a.on and not a.id then
				msg = "Pick a monster on the left and click [Use selection] first."
			end
		end
	end)
	local autoState = {every = 30, pct = 20}
	local every = UI.CustomNumeric(Screen, AX, Y0 + 40, active, "Every (s):", autoState, "every", 5, 5, 600, function()
		local a = auto()
		if a then a.every = autoState.every end
	end)
	local mode = UI.CustomListSwitch(Screen, AX, Y0 + 60, active, "Budget:", {"% of gold", "Set monster"}, function(self, v)
		local a = auto()
		if a then a.mode = (v == "% of gold") and "percent" or "set" end
	end)
	local pct = UI.CustomNumeric(Screen, AX, Y0 + 80, active, "% of gold:", autoState, "pct", 5, 1, 100, function()
		local a = auto()
		if a then a.pct = autoState.pct end
	end)
	local autoWhere = UI.CustomListSwitch(Screen, AX, Y0 + 100, active, "Spawn at:", LOCS, function(self, v)
		local a = auto()
		if a then a.loc = LOC_KEY[v] end
	end)
	UI.SimpleText(Screen, "[Use selection]", AX, Y0 + 122, nil, active, function()
		local a = auto()
		if a then
			local f = families()[sel.fam]
			if f.Random then
				a.id, a.tier = "random", sel.tier
			else
				a.id, a.tier = (sel.tier >= 1) and (f.B - 2 + sel.tier) or f.B, nil
			end
			a.level, a.count = sel.level, sel.count
			msg = "Auto-spawn will buy " .. (a.id == "random" and "random monsters" or Game.MonstersTxt[a.id].Name) .. "."
		end
	end)
	local autoWhat = line(AX, Y0 + 142, active)
	aiIncomeActive = UI.CustomNumeric(Screen, AX, Y0 + 182, active, "AI income %:", aiState, "income", 10, 0, 500, setAiIncome)

	UI.SimpleText(Screen, "[ Surrender ]", 470, 455, nil, active, function()
		B.End("surrender")
		msg = "You surrendered."
	end)
	UI.SimpleText(Screen, "[ Close ]", 30, 455, nil, nil, close)

	-------------------------------------------------------------------
	-- refresh every frame the panel is shown

	local function refresh()
		local s = mapvars.MawBattle
		local rows
		if B.Active() then
			local you, ai = s.control[1] or 0, s.control[2] or 0
			rows = {
				("Your gold:  %s    (+%s per %ds, plus %d%% interest)"):format(fmt(B.GetFunds(1)), fmt(s.income[1] or 0), B.Config.TICK_SECONDS, B.Config.INTEREST*100),
				("AI funds:   %s    (+%s, income %d%%)"):format(fmt(B.GetFunds(2)), fmt(s.income[2] or 0), B.AiIncomePct()),
				("Map control: you %d%%   AI %d%%   neutral %d%%"):format(you*100, ai*100, (1 - you - ai)*100),
				("Your boulders standing: %d / %d"):format(B.TowersAlive(), B.Config.TOWER_COUNT),
				("Battle time: %d:%02d"):format(math.floor(s.secs/60), s.secs % 60),
				"Panel: B anywhere on this map, or the Battle Console.",
			}
		else
			rows = {
				Map.Name == B.Config.MAP and "No battle running." or "Battles run in the Control Center.",
				s and s.result and ("Last battle: " .. s.result) or " ",
				("Your party counts as %d tier-C monsters at level %d."):format(B.Config.PARTY_VALUE_UNITS, B.PartyLevel()),
				"Starting places 9 boulders around you and Flag 1 at your feet.",
				"Your gold is set aside and given back when the battle ends.",
				"No XP or loot is gained while a battle runs.",
			}
		end
		for k = 1, #status do
			status[k].Text = rows[k] or " "
			status[k]:UpdateSize()
		end
		result.Text = msg ~= "" and msg or " "
		result:UpdateSize()

		if B.Active() then
			local id = shownId()
			local random = isRandom()
			local bs = B.Active() and mapvars.MawBattle
			local setSize = bs and bs.roster and #bs.roster[1] or 0
			local randomName = setSize > 0 and ("Random monster (your set: %d types)"):format(setSize) or "Random monster"
			name.Text = ("%s  (%d/%d)"):format(random and randomName or Game.MonstersTxt[id].Name, sel.fam, #families())
			name:UpdateSize()
			local each = B.Price(id, sel.level)
			local note = ""
			if not random then
				if B.MeleeOnly(id) then
					note = note .. ("  melee: x%g HP"):format(B.Config.MELEE_HP_MULT)
				end
				if sel.tier ~= 0 and B.Active() then
					if B.LookOwner(id) == 2 then
						note = note .. "  AI's look"
					end
					if B.WouldBeGrey(id) then
						note = note .. "  shows grey"
					end
				end
			end
			local about = (random or sel.tier == 0) and "about " or ""
			cost.Text = ("Cost: %s%s   (%s each)%s"):format(about, fmt(each*sel.count), fmt(each), note)
			cost:UpdateSize()
			flags.Text = ("Flags: %d / %d"):format(B.FlagCount(), B.Config.MAX_FLAGS)
			flags:UpdateSize()
			local a = s.auto
			if a and a.id then
				local what = (a.id == "random") and "random monster" or ("%s (%s)"):format(Game.MonstersTxt[a.id].Name, tierName(a.id))
				if a.mode == "percent" then
					autoWhat.Text = ("Buys: %s, level to fit %d%%"):format(what, a.pct or 20)
				else
					autoWhat.Text = ("Buys: %d x %s level %d"):format(a.count or 1, what, a.level or 1)
				end
			else
				autoWhat.Text = "Buys: nothing chosen yet"
			end
			autoWhat:UpdateSize()
		end
	end

	CustomUI.CreateText{
		Text = " ", X = 0, Y = 0, Screen = Screen, Layer = 0,
		Condition = function()
			refresh()
			return false
		end,
	}

	-- sync the switches with the saved battle settings when the panel opens
	local function syncSwitches()
		local s = mapvars.MawBattle
		local a = s and s.auto
		if a then
			autoOn.Step = a.on and 2 or 1
			mode.Step = (a.mode == "set") and 2 or 1
			autoState.every, autoState.pct = a.every or 30, a.pct or 20
			autoWhere.Step = table.find(LOCS, locName(a.loc)) or 1
		end
		carry.Step = (s and s.opts and s.opts.carryAtParty == false) and 2 or 1
		where.Step = table.find(LOCS, sel.loc) or 1
		tier.Step = sel.tier + 1
		aiState.income = B.AiIncomePct()
		for _, o in ipairs{autoOn, mode, autoWhere, carry, every, pct, level, where, tier, aiIncomeIdle, aiIncomeActive} do
			o:Update()
		end
	end

	-- open from the terminal or the key; wait for any message the terminal shows
	function B.OpenPanel()
		local tries = 0
		local function open()
			if Game.CurrentScreen ~= 0 and tries < 600 then
				tries = tries + 1
				RunNextTick(open)
				return
			end
			list = nil
			syncSwitches()
			Game.CurrentScreen = Screen
		end
		open()
	end
end
