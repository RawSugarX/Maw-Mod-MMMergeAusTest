--[[ MAW Battle Map (draft 2)

A map-control battle against an AI, played in the Control Center (sci-fi.blv).
The panel (zzzzzzzMaw_BattleMapUI.lua) opens from a Computer Terminal, or with
the panel key (B) anywhere on the battle map.

Rules (Andreas' design):
- Your base is 9 Malevolent Boulders (immobile, ranged) at boss strength.
- Starting assets: your party is worth 15 C-tier monsters at party level; the
  AI's assets are the map's own monsters at half their price.
  Both sides then get enough for 15 level-10 monsters, the weaker side is
  topped up to match, and both sides' funds become random monsters costing
  2% of the total value each, at random points.
- Your resource is your party gold. Your real gold is set aside when a battle
  starts and given back when it ends (or whenever you leave the map).
- Monster-on-monster hits are divided only by the target's resistance to the
  attack's element (MAW also divides them by physical resistance; not here).
- Every 10 s each side earns (party-level C-tier price) x sqrt(control/2)
  (the AI's times its income modifier, 0-500%, default 100%, set in the panel),
  where control is the share of the reachable floor closer to one of its units
  than to an enemy unit AND within firing range of it. Funds also earn 10%.
- Auto-spawn starts on: every 10 s, a random monster for 75% of your gold, at
  the party (change it in the panel).
- The AI buys a random monster every 15 s, and when one of your monsters dies
  near your units, spawns one there. Each time it spends a random share between
  1% and min(100%, 300% - 3 x its own control) of its funds.
- Each side gets 5 monster families (one half of C.TEAMS, at random): random
  spawns and the panel only use those. Their palettes are loaded at the start
  so they don't show grey. Your monsters get a small collision radius so you can squeeze
  past them. Buys that can't spawn (map full) cost nothing.
- Monsters with no ranged attack in their original data (MAW's own test: no
  missile, no second attack, no spells) get 25% more HP.
- Prices: sqrt(HP x damage) at the chosen level and tier, current difficulty.
- No XP, no drops, no map-clear reward while a battle runs.
- If the party dies, it goes through the normal death trip and is sent straight
  back to your base with its battle gold (the battle pauses meanwhile).
- Lose: all your boulders fall. Win: the AI has no monsters and can't afford
  one, or you hold 99% of the map.
- Spawn points: flags, the party, a random point, near a random enemy, or a
  neutral area (out of everyone's range; else the spot farthest from all units).

Tunables: BattleMap.Config.
]]

BattleMap = BattleMap or {}
local B = BattleMap

B.Config = {
	MAP = "sci-fi.blv",
	TERMINAL_EVENT = 53,		-- Computer Terminal that opens the panel
	PANEL_KEY = const.Keys.B,	-- opens the panel anywhere on the battle map
	TICK_SECONDS = 10,			-- income tick
	AI_SPAWN_SECONDS = 15,		-- AI periodic buy
	AI_SPEND_MIN = 0.01,		-- AI spends a random share between this...
	AI_SPEND_SLOPE = 3,			-- ...and min(1, SLOPE x (1 - its control))
	RANGE = 5000,				-- firing range for map control (game units)
	SAMPLE_STEP = 384,			-- spacing of the reachable-floor sample grid
	INTEREST = 0.10,			-- interest on held funds per income tick (every 10 s)
	INTEREST_AI = true,
	ELEMENTAL_HITS = true,		-- battle rule: monster-on-monster hits use only the
								-- resistance matching the attack's element (see below)
	AI_INCOME_PCT = 100,		-- default AI income modifier (difficulty); the panel sets 0-500%
	PARTY_VALUE_UNITS = 15,		-- party worth = this many monsters...
	PARTY_VALUE_TIER = 3,		-- ...of this tier (1 = A, 2 = B, 3 = C) at party level
	INCOME_TIER = 3,			-- income yardstick: a monster of this tier at party level
	START_UNITS = 15,			-- each side gets funds for this many...
	START_UNIT_LEVEL = 10,		-- ...B-tier monsters of this level
	AI_ASSET_SHARE = 0.5,		-- the map's own monsters count at this share of their price
	START_CHUNK_MIN = 0.02,		-- starting armies (both sides): each monster costs
	START_CHUNK_MAX = 0.02,		-- 2% of the total value
	MELEE_HP_MULT = 1.25,		-- HP for monsters with no ranged attack in their original data
	TOWER_IDS = {144},			-- Malevolent Boulder C
	TOWER_COUNT = 9,
	TOWER_RING = 700,
	TOWER_HP_MULT = 5,
	TOWER_DMG_MULT = 2,
	FLAG_ITEM = 1419,			-- Knight Statuette
	FLAG_TAG = 0x5BA70,			-- Charges = FLAG_TAG + flag number (1..MAX_FLAGS)
	MAX_FLAGS = 5,
	USE_PARTY_GOLD = true,		-- your battle funds are your party gold
	RESPAWN_AT_BASE = true,		-- party death: wake at your base, keep battle gold
	DEATH_GOLD_PENALTY = 0,		-- share of battle gold lost on death
	PRICE_REF_LEVEL = 10,		-- a B-tier monster at this level...
	PRICE_REF_GOLD = 100,		-- ...costs this much
	MAX_LEVEL = 1000,
	SPAWN_SPREAD = 300,
	AI_MIN_DIST = 1500,			-- AI periodic buys keep this far from your units
	NEAR_ENEMY_MIN = 300,		-- "Random enemy" spawns land this far...
	NEAR_ENEMY_MAX = 1200,		-- ...to this far from a random AI monster
	WIN_CONTROL = 0.99,			-- you also win at this much map control (nil: off)
	CORPSE_SECONDS = 5,
	OWN_BODY_RADIUS = 16,		-- your monsters' collision radius, so you can squeeze past them
	PALETTE_RESERVE = 8,		-- palette slots kept free for spell effects and manual buys
	PALETTE_FALLBACK = 8,		-- palettes per side if the game's palette table can't be read
	KEEP_COMPLETED = true,
	-- The two teams: a loop of 10 families where each beats the next (its main
	-- attack hits the next one's low resistance, 15 or less, and it resists the
	-- next one's attack at 30 or more / immune), split alternately so every
	-- monster beats one enemy type and is beaten by another:
	--   Unicorn > Medusa Enchantress > Acidic Ooze > Terror > Specter > Sylph >
	--   Sapphire Ooze > Juggernaut > Queen Medusa > Fire Spirit > (Unicorn)
	-- Each battle you get one half at random, the AI the other. Tier-A ids.
	TEAMS = {
		{109, 589, 268, 310, 298},	-- Unicorn, Acidic Ooze, Specter, Sapphire Ooze, Queen Medusa
		{574, 151, 244, 157, 529},	-- Medusa Enchantress, Terror, Sylph, Juggernaut, Fire Spirit
	},
	-- monster families you can buy and that spawn at random: MAW's dimension-map
	-- pool for indoor maps (possibleMonstersIn in zzMaw-Maps.lua; tier-A ids).
	-- No peasants, guards or other filler; treants (451) taken out too.
	-- Set to nil to allow every family.
	FAMILIES = {7,10,13,16,31,34,37,40,52,55,73,76,79,82,85,88,91,
		94,100,103,106,109,112,115,118,121,124,127,130,133,
		139,142,148,151,154,157,160,169,172,175,181,184,187,
		193,196,202,205,208,211,214,217,220,226,229,232,235,
		238,241,244,253,256,259,262,265,268,271,274,277,280,
		283,286,289,292,295,298,301,304,307,310,388,391,397,
		400,403,406,409,412,415,418,421,424,427,448,454,
		457,475,478,481,484,487,490,493,496,499,502,505,511,
		517,520,523,526,529,532,535,538,541,544,547,550,553,
		556,559,562,565,568,571,574,580,583,586,589,592,601,
		604,610,613,619,622,628,631,634,637,640,643},		-- leave the map marked as cleared after a battle
}
local C = B.Config

local PLAYER, AI = 1, 2
local ALLY_PLAYER = 9999

---------------------------------------------------------------------------
-- state

local function S()
	return mapvars.MawBattle
end

function B.Active()
	local s = Map and Map.Name == C.MAP and mapvars.MawBattle
	return s and s.active or false
end

function B.PartyLevel()
	return math.max(round(getTotalLevel and getTotalLevel() or Party[0].LevelBase), 1)
end

-- your funds: party gold while the battle is on this map
-- the game's gold counter tops out at 2^31 - 1; battle gold above the cap is
-- kept on the side (in goldFrac) and still counts as funds
local GOLD_CAP = 2000000000

-- true while nobody in the party can act (a party wipe is in progress)
local function partyDown()
	for i = 0, Party.High do
		if Party[i]:IsConscious() then
			return false
		end
	end
	return true
end

local function getFunds(side)
	local s = S()
	if side == PLAYER and C.USE_PARTY_GOLD then
		return Party.Gold + (s.goldFrac or 0)
	end
	return s.funds[side]
end
local function setFunds(side, v)
	local s = S()
	v = math.max(v, 0)
	if side == PLAYER and C.USE_PARTY_GOLD then
		Party.Gold = math.min(math.floor(v), GOLD_CAP)
		s.goldFrac = v - Party.Gold
	else
		s.funds[side] = v
	end
end
B.GetFunds, B.SetFunds = getFunds, setFunds

---------------------------------------------------------------------------
-- per-monster level overrides (MAW's HP, damage and level are per monster TYPE)

local function override(mon)
	local s = mapvars and mapvars.MawBattle
	if not (s and s.mon and mon and mon.GetIndex) then
		return nil
	end
	return s.mon[mon:GetIndex()]
end

local function withLevel(id, level, f, ...)
	local b = MawTierB(id)
	local old = totalLevel[b]
	totalLevel[b] = level
	local ok, r = pcall(f, ...)
	totalLevel[b] = old
	if not ok then
		error(r, 2)
	end
	return r
end

local wrapped = false
local function wrapGetters()
	if wrapped or not getMonsterHealth or not getMonsterDamage or not getMonsterLevel then
		return
	end
	wrapped = true
	local origHealth, origDamage, origLevel = getMonsterHealth, getMonsterDamage, getMonsterLevel
	B.origHealth, B.origDamage, B.origLevel = origHealth, origDamage, origLevel

	function getMonsterHealth(mon, level, skipResistances)
		local o = override(mon)
		if o then
			return withLevel(mon.Id, o.L, origHealth, mon, level, skipResistances)*(o.hp or 1)
		end
		return origHealth(mon, level, skipResistances)
	end
	function getMonsterDamage(mon, level, damageKind)
		local o = override(mon)
		if o then
			return withLevel(mon.Id, o.L, origDamage, mon, level, damageKind)*(o.dmg or 1)
		end
		return origDamage(mon, level, damageKind)
	end
	function getMonsterLevel(mon)
		local o = override(mon)
		if o then
			return o.L
		end
		return origLevel(mon)
	end
end
B.WrapGetters = wrapGetters

-- no ranged attack in the original data (MAW's own test before it hands melee
-- monsters a ranged attack outdoors): no missile, no second attack, no spells
function B.MeleeOnly(id)
	local base = basetable and basetable[id] or Game.MonstersTxt[id]
	return base.Attack1.Missile == 0 and base.Attack2Chance == 0 and base.SpellChance == 0
end

---------------------------------------------------------------------------
-- prices: sqrt(HP x damage) at the chosen level and tier, current difficulty

local function mock(id)
	return {Id = id, NameId = 0, GetIndex = function() return -1 end}
end

function B.Strength(id, level)
	local hp = withLevel(id, level, B.origHealth or getMonsterHealth, {Id = id, NameId = 0})
	local dmg = withLevel(id, level, B.origDamage or getMonsterDamage, mock(id))
	return math.sqrt(math.max(hp, 1)*math.max(dmg, 1))
end

local refStrength
local priceCache = {}
local function priceUnit()
	if not refStrength then
		refStrength = B.Strength(2, C.PRICE_REF_LEVEL)	-- family 1, tier B
	end
	return C.PRICE_REF_GOLD/refStrength
end

function B.ResetPrices()
	refStrength = nil
	priceCache = {}
end

function B.Price(id, level)
	local key = id*100000 + level
	local p = priceCache[key]
	if not p then
		p = B.Strength(id, level)*priceUnit()
		priceCache[key] = p
	end
	return p
end

-- price of a family-1 monster of tier (1-3) at level: the yardstick
function B.RefPrice(level, tier)
	return B.Price(tier or 2, level)
end

function B.LevelFor(id, budget)
	if B.Price(id, 1) > budget then
		return 0
	end
	local lo, hi = 1, C.MAX_LEVEL
	if B.Price(id, hi) <= budget then
		return hi
	end
	while hi - lo > 1 do
		local mid = math.floor((lo + hi)/2)
		if B.Price(id, mid) <= budget then
			lo = mid
		else
			hi = mid
		end
	end
	return lo
end

---------------------------------------------------------------------------
-- monster families

local families
function B.Families()
	if families then
		return families
	end
	families = {}
	local txt = Game.MonstersTxt
	local allowed
	if C.FAMILIES then
		allowed = {}
		for _, a in ipairs(C.FAMILIES) do
			allowed[a + 1] = true
		end
	end
	for b = 2, txt.High, 3 do
		local m = txt[b]
		if m and m.Name and m.Name ~= "" and m.Level > 0 and txt[b - 1].Level > 0
			and (not allowed or allowed[b]) then
			families[#families + 1] = {B = b, Name = m.Name}
		end
	end
	return families
end

-- a random monster type; tier 1-3 fixes the tier, nil/0 picks one at random.
-- During a battle, picks come from the side's own set of types (see B.BuildRosters).
local function randomType(tier, side)
	local s = S()
	local list = s and s.active and s.roster and side and s.roster[side]
	if list and #list > 0 then
		if tier and tier >= 1 and tier <= 3 then
			local sub = {}
			for _, id in ipairs(list) do
				if (id - 1) % 3 + 1 == tier then
					sub[#sub + 1] = id
				end
			end
			if #sub > 0 then
				return sub[math.random(#sub)]
			end
		end
		return list[math.random(#list)]
	end
	local f = B.Families()
	local fam = f[math.random(#f)]
	local t = (tier and tier >= 1 and tier <= 3) and tier or math.random(1, 3)
	return fam.B - 2 + t
end
function B.RandomType(tier, side)
	return randomType(tier, side or PLAYER)
end

---------------------------------------------------------------------------
-- reachable floor samples

local samples

local function pointInPolygon(px, py, xs, ys)
	local inside = false
	local n = #xs
	local j = n
	for i = 1, n do
		local xi, yi, xj, yj = xs[i], ys[i], xs[j], ys[j]
		if ((yi > py) ~= (yj > py)) and (px < (xj - xi)*(py - yi)/(yj - yi) + xi) then
			inside = not inside
		end
		j = i
	end
	return inside
end

local function buildIndoorSamples(step)
	local out, seen = {}, {}
	local V = Map.Vertexes
	for _, f in Map.Facets do
		local pt = f.PolygonType
		if (pt == 3 or pt == 4) and f.VertexesCount >= 3 then
			local xs, ys = {}, {}
			for k = 0, f.VertexesCount - 1 do
				local v = V[f.VertexIds[k]]
				xs[#xs + 1], ys[#ys + 1] = v.X, v.Y
			end
			local nz = f.NormalFZ
			for x = math.ceil(f.MinX/step)*step, f.MaxX, step do
				for y = math.ceil(f.MinY/step)*step, f.MaxY, step do
					if pointInPolygon(x, y, xs, ys) then
						local z = f.MinZ
						if pt == 4 and nz ~= 0 then
							z = -(f.NormalFX*x + f.NormalFY*y + f.NormalFDistance)/nz
						end
						local key = x .. ":" .. y .. ":" .. math.floor(z/256)
						if not seen[key] then
							seen[key] = true
							out[#out + 1] = {x, y, z}
						end
					end
				end
			end
		end
	end
	return out
end

local function buildOutdoorSamples()
	local out = {}
	for i = 0, 127 do
		for j = 0, 127 do
			out[#out + 1] = {(j - 64)*512 + 256, (64 - i)*512 - 256, Map.HeightMap[i][j]*32}
		end
	end
	return out
end

function B.Samples()
	if not samples then
		samples = Map.IsIndoor() and buildIndoorSamples(C.SAMPLE_STEP) or buildOutdoorSamples()
	end
	return samples
end

---------------------------------------------------------------------------
-- units and map control

local function alive(mon)
	local st = mon.AIState
	return mon.HP > 0 and st ~= 4 and st ~= 5 and st ~= 11
end

local function sideOf(mon)
	if mon.Ally == ALLY_PLAYER then
		return PLAYER
	end
	return AI
end

local function units()
	local xs, ys, zs, side = {Party.X}, {Party.Y}, {Party.Z}, {PLAYER}
	for i = 0, Map.Monsters.High do
		local mon = Map.Monsters[i]
		if alive(mon) then
			local n = #xs + 1
			xs[n], ys[n], zs[n], side[n] = mon.X, mon.Y, mon.Z, sideOf(mon)
		end
	end
	return xs, ys, zs, side
end
B.Units = units

function B.ComputeControl(pts, xs, ys, zs, side, range)
	local r2 = range*range
	local held = {0, 0}
	local n = #xs
	for k = 1, #pts do
		local p = pts[k]
		local px, py, pz = p[1], p[2], p[3]
		local best, owner = r2, 0
		for u = 1, n do
			local dx, dy, dz = xs[u] - px, ys[u] - py, zs[u] - pz
			local d2 = dx*dx + dy*dy + dz*dz
			if d2 < best then
				best, owner = d2, side[u]
			end
		end
		if owner > 0 then
			held[owner] = held[owner] + 1
		end
	end
	local total = math.max(#pts, 1)
	return held[PLAYER]/total, held[AI]/total
end

-- AI income modifier in percent (difficulty), kept per save in vars
function B.AiIncomePct()
	local t = vars and vars.MawBattleAI
	return t and t.income or C.AI_INCOME_PCT
end
function B.SetAiIncomePct(pct)
	vars.MawBattleAI = vars.MawBattleAI or {}
	vars.MawBattleAI.income = math.max(0, math.min(500, pct))
end

function B.IncomeShare(control)
	return math.sqrt(math.max(control, 0)/2)
end

-- the AI's spending share: random between AI_SPEND_MIN and
-- min(1, AI_SPEND_SLOPE x (1 - its control)), i.e. 1%..min(100%, 300% - 3 x control)
function B.AiSpendShare(aiControl, r)
	local cap = math.min(1, C.AI_SPEND_SLOPE*(1 - (aiControl or 0)))
	cap = math.max(cap, C.AI_SPEND_MIN)
	return C.AI_SPEND_MIN + (r or math.random())*(cap - C.AI_SPEND_MIN)
end

---------------------------------------------------------------------------
-- spawning

local function nearestSample(x, y, z)
	local best, bp = math.huge, nil
	for _, p in ipairs(B.Samples()) do
		local d = (p[1] - x)^2 + (p[2] - y)^2 + (p[3] - z)^2
		if d < best then
			best, bp = d, p
		end
	end
	return bp
end

local function noLoot(mon)
	mon.Experience = 0
	mon.TreasureItemPercent = 0
	mon.TreasureDiceCount = 0
	mon.TreasureDiceSides = 0
	mon.TreasureItemLevel = 0
end

local function adopt(mon, idx, id, level, side, hpMult, dmgMult, tower)
	local s = S()
	local hp = (hpMult or 1)*(B.MeleeOnly(id) and C.MELEE_HP_MULT or 1)
	s.mon[idx] = {L = level, hp = hp, dmg = dmgMult or 1, side = side, tower = tower or nil}
	mon.Level = math.min(level, 255)
	noLoot(mon)
	if side == PLAYER then
		mon.Ally = ALLY_PLAYER
		mon.Group = 0
		mon.Hostile = false
		mon.BodyRadius = math.min(mon.BodyRadius, C.OWN_BODY_RADIUS)
	else
		mon.Hostile = true
	end
	MawSetMonsterHP(mon, getMonsterHealth(mon))
	if tower then
		mon.MoveType = 5
		mon.MoveSpeed = 0
	end
end

-- SummonMonster reuses removed monsters' slots, but the game refuses to summon
-- at all once the list has reached 500. Then: drop removed monsters off the end
-- of the list, or lend the last slot to the summon and put its monster back.
local function summon(id, x, y, z)
	local mons = Map.Monsters
	local limit = mons.Limit or 500
	while mons.Count >= limit and mons.Count > 0 and mons[mons.Count - 1].AIState == 11 do
		mons.Count = mons.Count - 1
	end
	if mons.Count < limit then
		return SummonMonster(id, x, y, z)
	end
	local hole
	for i = 0, mons.Count - 2 do
		if mons[i].AIState == 11 then
			hole = i
			break
		end
	end
	if not hole then
		return
	end
	local n = mons.Count
	local last = mons[n - 1]
	local ptr, size = last["?ptr"], last["?size"]
	local saved = mem.string(ptr, size, true)
	mons.Count = n - 1
	local mon, idx = SummonMonster(id, x, y, z)
	mem.copy(ptr, saved, size)
	mons.Count = n
	if mon and idx and idx < n - 1 then
		return mon, idx
	end
end

function B.Spawn(id, level, count, x, y, z, side, hpMult, dmgMult, tower)
	local made = {}
	for k = 1, count do
		local a = math.random()*math.pi*2
		local r = (count > 1) and math.random()*C.SPAWN_SPREAD or 0
		local mon, idx = summon(id, x + math.cos(a)*r, y + math.sin(a)*r, z)
		if mon then
			adopt(mon, idx, id, level, side, hpMult, dmgMult, tower)
			made[#made + 1] = idx
		end
	end
	return made
end

local function randomPoint(awayFromPlayer)
	local pts = B.Samples()
	if awayFromPlayer then
		local xs, ys, zs, side = units()
		local d2min = C.AI_MIN_DIST*C.AI_MIN_DIST
		for _ = 1, 50 do
			local p = pts[math.random(#pts)]
			local ok = true
			for u = 1, #xs do
				if side[u] == PLAYER and (xs[u] - p[1])^2 + (ys[u] - p[2])^2 + (zs[u] - p[3])^2 < d2min then
					ok = false
					break
				end
			end
			if ok then
				return p[1], p[2], p[3]
			end
		end
	end
	local p = pts[math.random(#pts)]
	return p[1], p[2], p[3]
end
B.RandomPoint = randomPoint

-- "Random enemy": reachable floor near a random (visible) AI monster
local function nearEnemyPoint()
	local list = {}
	for i = 0, Map.Monsters.High do
		local mon = Map.Monsters[i]
		if alive(mon) and sideOf(mon) == AI and mon.AIState ~= 19 then
			list[#list + 1] = mon
		end
	end
	if #list == 0 then
		return randomPoint(false)
	end
	local mon = list[math.random(#list)]
	local pts = B.Samples()
	local lo, hi = C.NEAR_ENEMY_MIN^2, C.NEAR_ENEMY_MAX^2
	local cand = {}
	for k = 1, #pts do
		local p = pts[k]
		local d2 = (p[1] - mon.X)^2 + (p[2] - mon.Y)^2 + (p[3] - mon.Z)^2
		if d2 >= lo and d2 <= hi then
			cand[#cand + 1] = p
		end
	end
	if #cand > 0 then
		local p = cand[math.random(#cand)]
		return p[1], p[2], p[3]
	end
	return mon.X, mon.Y, mon.Z
end

-- "Neutral area": reachable floor out of range of every unit (nobody's
-- territory); if there's none, the sampled point farthest from all units
local function neutralPoint()
	local pts = B.Samples()
	local xs, ys, zs = units()
	local r2 = C.RANGE*C.RANGE
	local bestP, bestD
	for _ = 1, 60 do
		local p = pts[math.random(#pts)]
		local dmin = math.huge
		for u = 1, #xs do
			local d2 = (xs[u] - p[1])^2 + (ys[u] - p[2])^2 + (zs[u] - p[3])^2
			if d2 < dmin then
				dmin = d2
				if dmin < r2 and bestD and dmin <= bestD then
					break
				end
			end
		end
		if dmin >= r2 then
			return p[1], p[2], p[3]
		end
		if not bestD or dmin > bestD then
			bestD, bestP = dmin, p
		end
	end
	return bestP[1], bestP[2], bestP[3]
end

---------------------------------------------------------------------------
-- flags (spawn points): tagged Knight Statuettes, numbered 1..MAX_FLAGS

local function flagNumber(item)
	if item and item.Number == C.FLAG_ITEM then
		local n = item.Charges - C.FLAG_TAG
		if n >= 1 and n <= C.MAX_FLAGS then
			return n
		end
	end
end

-- carried flags: in a backpack or on the mouse
local function carriedFlags()
	local out = {}
	for i = 0, Party.High do
		local items = Party[i].Items
		for k = 1, items.High do
			local n = flagNumber(items[k])
			if n then
				out[n] = true
			end
		end
	end
	local n = flagNumber(Mouse.Item)
	if n then
		out[n] = true
	end
	return out
end

-- every flag: [n] = {x, y, z, carried}
function B.Flags()
	local out = {}
	for _, obj in Map.Objects do
		if obj.TypeIndex ~= 0 then
			local n = flagNumber(obj.Item)
			if n then
				out[n] = {obj.X, obj.Y, obj.Z}
			end
		end
	end
	local s = S()
	if s and s.opts and s.opts.carryAtParty then
		for n in pairs(carriedFlags()) do
			out[n] = {Party.X, Party.Y, Party.Z, true}
		end
	end
	return out
end

function B.FlagCount()
	local n = 0
	for _ in pairs(B.Flags()) do
		n = n + 1
	end
	return n
end

-- a new flag at your feet (next free number), if under the limit
function B.NewFlag()
	local used = carriedFlags()
	for n in pairs(B.Flags()) do
		used[n] = true
	end
	for n = 1, C.MAX_FLAGS do
		if not used[n] then
			local obj = SummonItem(C.FLAG_ITEM, Party.X, Party.Y, Party.Z + 50, 0)
			if obj then
				obj.Item.Charges = C.FLAG_TAG + n
				return n
			end
			return nil
		end
	end
	return nil
end

-- where a purchase appears. loc: "flags" (random flag), "flagN", "party", "random"
function B.SpawnPoint(loc)
	loc = loc or "flags"
	if loc == "party" then
		return Party.X, Party.Y, Party.Z
	elseif loc == "random" then
		return randomPoint(false)
	elseif loc == "enemy" then
		return nearEnemyPoint()
	elseif loc == "neutral" then
		return neutralPoint()
	end
	local flags = B.Flags()
	local n = tonumber(loc:match("^flag(%d+)$") or "")
	if n and flags[n] then
		local f = flags[n]
		return f[1], f[2], f[3]
	end
	local list = {}
	for _, f in pairs(flags) do
		list[#list + 1] = f
	end
	if #list > 0 then
		local f = list[math.random(#list)]
		return f[1], f[2], f[3]
	end
	local base = S().base
	if base then
		return base[1], base[2], base[3]
	end
	return Party.X, Party.Y, Party.Z
end

---------------------------------------------------------------------------
-- palettes and team sets
--
-- The game has 49 palette slots per map visit; a monster whose palette can't
-- be loaded shows grey. At battle start each side gets its own set of monster
-- types (a family is never on both sides), sized to fit the free slots, and
-- their palettes are loaded right away so later buys can't take the slots.

local PAL_TABLE = 0x84AFE0 + 0x267A00	-- MM8 palette manager: loaded palette ids, slots 1-49

local function loadedPalettes()
	local t, free = {}, 0
	for i = 1, 49 do
		local id = mem.i4[PAL_TABLE + 4*i]
		if id == 0 then
			free = free + 1
		else
			t[id] = true
		end
	end
	return t, free
end
B.LoadedPalettes = loadedPalettes

local palCache = {}
function B.TypePalettes(id)
	local r = palCache[id]
	if r then
		return r
	end
	r = {}
	pcall(function()
		local names = Game.MonListBin[id].FrameNames
		for k = 0, 7 do
			local name = names[k]
			if name and name ~= "" and name ~= "0" then
				local g = Game.SFTBin:FindGroup(name)
				local pid = g and g >= 0 and Game.SFTBin.Frames[g].PaletteId
				if pid and pid > 0 and not table.find(r, pid) then
					r[#r + 1] = pid
				end
			end
		end
	end)
	palCache[id] = r
	return r
end

local function familyA(id)
	return id - (id - 1) % 3
end

-- which side's set a monster type's family belongs to (nil: neither)
function B.LookOwner(id)
	local s = S()
	return s and s.owner and s.owner[familyA(id)]
end

-- true if buying this type now would show it grey
function B.WouldBeGrey(id)
	local loaded, free = loadedPalettes()
	if free > 0 then
		return false
	end
	for _, p in ipairs(B.TypePalettes(id)) do
		if not loaded[p] then
			return true
		end
	end
	return false
end

-- each side's 5 families (one half of C.TEAMS, picked at random at battle start)
function B.TeamFamilies(side)
	local s = S()
	return s and s.teamFam and s.teamFam[side]
end

function B.BuildRosters()
	local s = S()
	local loaded, free = loadedPalettes()
	local trusted = next(loaded) ~= nil
	local k = math.random(2)
	s.teamFam = {[PLAYER] = C.TEAMS[k], [AI] = C.TEAMS[3 - k]}
	local roster, owner = {[PLAYER] = {}, [AI] = {}}, {}
	for _, side in ipairs{PLAYER, AI} do
		for _, a in ipairs(s.teamFam[side]) do
			owner[a] = side
		end
	end
	-- check the palette table against what's on the map
	local seen = {}
	for i = 0, Map.Monsters.High do
		local mon = Map.Monsters[i]
		if alive(mon) and not seen[mon.Id] then
			seen[mon.Id] = true
			for _, p in ipairs(B.TypePalettes(mon.Id)) do
				if not loaded[p] then
					trusted = false
				end
			end
		end
	end
	local per
	if trusted then
		per = math.floor((free - C.PALETTE_RESERVE)/2)
	else
		per, loaded = C.PALETTE_FALLBACK, {}
	end
	per = math.max(per, 5)
	-- every family gets its B tier first, then A, then C, while palettes last
	local used, counted = {[PLAYER] = 0, [AI] = 0}, {}
	for _, t in ipairs{1, 0, 2} do
		for _, side in ipairs{PLAYER, AI} do
			for _, a in ipairs(s.teamFam[side]) do
				local id = a + t
				local new = {}
				for _, p in ipairs(B.TypePalettes(id)) do
					if not loaded[p] and not counted[p] then
						new[#new + 1] = p
					end
				end
				if t == 1 or used[side] + #new <= per then
					used[side] = used[side] + #new
					for _, p in ipairs(new) do
						counted[p] = true
					end
					roster[side][#roster[side] + 1] = id
				end
			end
		end
	end
	-- load the palettes now, so nothing else can take their slots
	if trusted then
		for p in pairs(counted) do
			pcall(Game.LoadPalette, p)
		end
	end
	s.roster, s.owner = roster, owner
	s.palettes = {free = free, per = per, trusted = trusted}
end

---------------------------------------------------------------------------
-- buying

local function aiBuy(budget, x, y, z, side)
	side = side or AI
	for _ = 1, 10 do
		local id = randomType(nil, side)
		local lvl = B.LevelFor(id, budget)
		if lvl > 0 then
			local cost = B.Price(id, lvl)
			if #B.Spawn(id, lvl, 1, x, y, z, side) == 0 then
				return 0	-- map full: nothing spawned, nothing spent
			end
			return cost
		end
	end
	return 0
end

local function aiSpend(x, y, z)
	local s = S()
	local share = B.AiSpendShare(s.control[AI])
	local spent = aiBuy(getFunds(AI)*share, x, y, z)
	setFunds(AI, getFunds(AI) - spent)
end

function B.Buy(id, level, count, loc)
	if not B.Active() then
		return false, "No battle running."
	end
	local cost = B.Price(id, level)*count
	if cost > getFunds(PLAYER) then
		return false, "Not enough gold."
	end
	local x, y, z = B.SpawnPoint(loc)
	local made = B.Spawn(id, level, count, x, y, z, PLAYER)
	if #made == 0 then
		return false, "The map is full - nothing spawned, no gold spent."
	end
	setFunds(PLAYER, getFunds(PLAYER) - B.Price(id, level)*#made)
	if #made < count then
		return true, ("The map is full: only %d spawned (and paid for)."):format(#made)
	end
	return true
end

-- your auto-spawn: s.auto = {on, every, mode = "percent"|"set", pct, loc, id, level, count}
local function autoBuy()
	local a = S().auto
	if not (a and a.on and a.id) then
		return
	end
	local random = (a.id == "random")
	if a.mode == "percent" then
		local budget = getFunds(PLAYER)*(a.pct or 20)/100
		for _ = 1, random and 10 or 1 do
			local id = random and randomType(a.tier, PLAYER) or a.id
			local lvl = B.LevelFor(id, budget)
			if lvl > 0 then
				B.Buy(id, lvl, 1, a.loc)
				return
			end
		end
	else
		local id = random and randomType(a.tier, PLAYER) or a.id
		B.Buy(id, a.level or 1, a.count or 1, a.loc)
	end
end

---------------------------------------------------------------------------
-- start and end

local function minPrice()
	local cheapest = math.huge
	for _, fam in ipairs(B.Families()) do
		cheapest = math.min(cheapest, B.Price(fam.B - 1, 1))
	end
	return cheapest
end

function B.Start()
	if Map.Name ~= C.MAP then
		return false, "Battles run in the Control Center."
	end
	if B.Active() then
		return false, "A battle is already running."
	end
	wrapGetters()
	B.ResetPrices()
	samples = nil
	local old = mapvars.MawBattle
	mapvars.MawBattle = {
		active = true, secs = 0, lastTick = 0, lastAi = 0, lastAuto = 0,
		funds = {0, 0}, income = {0, 0}, control = {0, 0},
		mon = {}, dead = {},
		oldCompleted = mapvars.completed,
		opts = old and old.opts or {carryAtParty = true},
		-- auto-spawn starts on: every 10 s, a random monster for 75% of your gold, at the party
		auto = {on = true, every = 10, mode = "percent", pct = 75, loc = "party", id = "random", tier = 0},
		base = {Party.X, Party.Y, Party.Z, Party.Direction},
	}
	local s = S()
	mapvars.completed = mapvars.completed or "battle"
	B.Samples()

	if C.USE_PARTY_GOLD then
		s.savedGold = Party.Gold
		Party.Gold = 0
	end

	local plvl = B.PartyLevel()
	local flag = SummonItem(C.FLAG_ITEM, Party.X, Party.Y, Party.Z + 50, 0)
	if flag then
		flag.Item.Charges = C.FLAG_TAG + 1
	end
	for k = 1, C.TOWER_COUNT do
		local a = (k - 1)/C.TOWER_COUNT*math.pi*2
		local p = nearestSample(Party.X + math.cos(a)*C.TOWER_RING, Party.Y + math.sin(a)*C.TOWER_RING, Party.Z) or {Party.X, Party.Y, Party.Z}
		local id = C.TOWER_IDS[(k - 1) % #C.TOWER_IDS + 1]
		B.Spawn(id, plvl, 1, p[1], p[2], p[3], PLAYER, C.TOWER_HP_MULT, C.TOWER_DMG_MULT, true)
	end
	s.towers = B.TowersAlive()

	-- the map's own monsters: no loot or XP, and the melee-HP rule
	local aiCount, aiSum = 0, 0
	for i = 0, Map.Monsters.High do
		local mon = Map.Monsters[i]
		if alive(mon) and not s.mon[i] and sideOf(mon) == AI then
			aiCount = aiCount + 1
			aiSum = aiSum + B.Price(mon.Id, getMonsterLevel(mon))
			noLoot(mon)
			if mon.NameId == 0 then
				local frac = mon.FullHP > 0 and mon.HP/mon.FullHP or 1
				s.mon[i] = {L = getMonsterLevel(mon), hp = B.MeleeOnly(mon.Id) and C.MELEE_HP_MULT or 1, dmg = 1, side = AI, native = true}
				MawSetMonsterHP(mon, getMonsterHealth(mon), frac)
			end
		end
	end

	B.BuildRosters()

	local playerAssets = C.PARTY_VALUE_UNITS*B.RefPrice(plvl, C.PARTY_VALUE_TIER)
	local aiAssets = aiSum*C.AI_ASSET_SHARE	-- the map's own monsters, at half price
	local startFunds = C.START_UNITS*B.RefPrice(C.START_UNIT_LEVEL)
	local pFunds, aFunds = startFunds, startFunds
	local pTotal, aTotal = playerAssets + pFunds, aiAssets + aFunds
	if pTotal < aTotal then
		pFunds = pFunds + aTotal - pTotal
	else
		aFunds = aFunds + pTotal - aTotal
	end
	setFunds(PLAYER, pFunds)
	setFunds(AI, aFunds)
	s.startValue = {playerAssets, aiAssets, math.max(pTotal, aTotal)}

	-- both starting armies: random monsters costing 2% of the total value each,
	-- at random points (the AI's away from your units); the last one uses what's left
	local total = math.max(pTotal, aTotal)
	local cheapest = minPrice()
	for _, side in ipairs{AI, PLAYER} do
		local guard = 0
		while getFunds(side) >= cheapest and guard < 500 do
			guard = guard + 1
			local chunk = total*(C.START_CHUNK_MIN + math.random()*(C.START_CHUNK_MAX - C.START_CHUNK_MIN))
			chunk = math.min(chunk, getFunds(side))
			local x, y, z = randomPoint(side == AI)
			local spent = aiBuy(chunk, x, y, z, side)
			if spent <= 0 then
				break
			end
			setFunds(side, getFunds(side) - spent)
		end
	end
	Game.ShowStatusText("The battle begins!")
	return true
end

function B.End(result)
	local s = S()
	if not s or not s.active then
		return
	end
	s.active = false
	s.result = result
	if C.USE_PARTY_GOLD and s.savedGold then
		Party.Gold = s.savedGold
		s.savedGold = nil
	end
	if not C.KEEP_COMPLETED and s.oldCompleted == nil and mapvars.completed == "battle" then
		mapvars.completed = nil
	end
	local text = (result == "victory") and "Victory! The AI is broken."
		or (result == "defeat") and "Defeat. Your boulders have fallen."
		or "The battle is over."
	Game.ShowStatusText(text)
end

---------------------------------------------------------------------------
-- the battle clock (once a second while unpaused)

function B.TowersAlive()
	local s = S()
	local n = 0
	for idx, o in pairs(s.mon) do
		if o.tower then
			local mon = Map.Monsters[idx]
			if mon and alive(mon) then
				n = n + 1
			end
		end
	end
	return n
end

local function aiAlive()
	for i = 0, Map.Monsters.High do
		local mon = Map.Monsters[i]
		if alive(mon) and sideOf(mon) == AI then
			return true
		end
	end
	return false
end

local function recycleCorpses()
	local s = S()
	for idx, o in pairs(s.mon) do
		local mon = Map.Monsters[idx]
		if mon and not alive(mon) and not o.tower then
			s.dead[idx] = (s.dead[idx] or 0) + 1
			if s.dead[idx] >= C.CORPSE_SECONDS then
				mon.AIState = 11
				s.mon[idx] = nil
				s.dead[idx] = nil
			end
		end
	end
end

function B.Second()
	local s = S()
	if not (s and s.active) or s.outside or partyDown() then
		return	-- nothing happens while the party is down (no buys during a wipe)
	end
	s.secs = s.secs + 1
	if getFunds(PLAYER) > 0 then
		s.lastGold = getFunds(PLAYER)
	end
	recycleCorpses()

	if s.secs - s.lastTick >= C.TICK_SECONDS then
		s.lastTick = s.secs
		local xs, ys, zs, side = units()
		local pc, ac = B.ComputeControl(B.Samples(), xs, ys, zs, side, C.RANGE)
		s.control = {pc, ac}
		if C.WIN_CONTROL and pc >= C.WIN_CONTROL then
			B.End("victory")
			return
		end
		local base = B.RefPrice(B.PartyLevel(), C.INCOME_TIER)
		local pin, ain = base*B.IncomeShare(pc), base*B.IncomeShare(ac)*B.AiIncomePct()/100
		s.income = {pin, ain}
		setFunds(PLAYER, getFunds(PLAYER)*(1 + C.INTEREST) + pin)
		setFunds(AI, getFunds(AI)*(1 + (C.INTEREST_AI and C.INTEREST or 0)) + ain)
	end

	if s.secs - s.lastAi >= C.AI_SPAWN_SECONDS then
		s.lastAi = s.secs
		local x, y, z = randomPoint(true)
		aiSpend(x, y, z)
	end

	local a = s.auto
	if a and a.on and s.secs - (s.lastAuto or 0) >= (a.every or 30) then
		s.lastAuto = s.secs
		autoBuy()
	end

	if (s.towers or 0) > 0 and B.TowersAlive() == 0 then
		B.End("defeat")
	elseif not aiAlive() and getFunds(AI) < minPrice() then
		B.End("victory")
	end
end

---------------------------------------------------------------------------
-- events

---------------------------------------------------------------------------
-- Battle rule: elements decide monster-vs-monster hits.
-- MAW cuts every monster-on-monster hit to a third of the attacker's damage,
-- divides it by the target's physical resistance, and later (its final
-- resistance stage) divides it again by the resistance matching the attack's
-- element. During a battle the physical-only step is dropped, so a hit is
-- divided only by the resistance for its own element: fire by fire, physical
-- by physical. Everything else in MAW's damage chain runs as usual.

local function elementalHits(t)
	local data = t.Hit
	if C.ELEMENTAL_HITS and data and data.Monster and B.Active() then
		t.Result = getMonsterDamage(data.Monster)/3
	end
end

local function registerElementalHits()
	local pipe = MawCore and MawCore.Damage and MawCore.Damage.pipe
	if pipe and not B.elementalHitsOn then
		-- joins MAW's monster-vs-monster stage, after MAW's own handler
		B.elementalHitsOn = pcall(pipe.on, pipe, "monster-vs-monster", "battlemap-elemental-hits", elementalHits)
	end
end

function events.GameInitialized2()
	wrapGetters()
	registerElementalHits()
end

function events.LoadMap()
	samples = nil
	B.ResetPrices()
	families = nil
	if Map.Name ~= C.MAP then
		return
	end
	wrapGetters()
	local s = S()
	-- coming back to a running battle: your real gold out, battle gold in
	if s and s.active and s.outside then
		if C.USE_PARTY_GOLD then
			s.savedGold = Party.Gold
			s.goldFrac = 0
			Party.Gold = 0
			setFunds(PLAYER, s.battleGold or 0)
		end
		s.outside = nil
	end
	Timer(B.Second, 128)	-- 128 game ticks = 1 real second
	evt.hint[C.TERMINAL_EVENT] = "Battle Console"
	evt.map[C.TERMINAL_EVENT] = function()
		if B.OpenPanel then
			B.OpenPanel()
		end
	end
end

-- leaving with a battle running: battle gold out, your real gold back
function events.LeaveMap()
	if not B.Active() then
		return
	end
	local s = S()
	if C.USE_PARTY_GOLD and not s.outside then
		s.battleGold = Party.Gold + (s.goldFrac or 0)
		Party.Gold = s.savedGold or Party.Gold
	end
	s.outside = true
end

-- party death during a battle: wake at your base with your battle gold.
-- The party takes the normal death trip to the temple and is sent straight back
-- to the base: sending the dead party to the battle map itself skips the map
-- reload, and the game crashed shortly after such deaths.
function events.DeathMap(t)
	if not (C.RESPAWN_AT_BASE and Map.Name == C.MAP and B.Active()) then
		return
	end
	local s = S()
	local base = s.base or {Party.X, Party.Y, Party.Z, 0}
	vars.MawBattleReturn = {base[1], base[2], base[3], base[4] or 0}
	local gold = (s.lastGold or 0)*(1 - C.DEATH_GOLD_PENALTY)
	if s.outside then
		-- already swapped out: the game's death penalty hit your real gold
		s.battleGold = gold
		Party.Gold = s.savedGold or Party.Gold
	else
		setFunds(PLAYER, gold)
	end
end

function events.AfterLoadMap()
	local r = vars.MawBattleReturn
	if not r then
		return
	end
	vars.MawBattleReturn = nil
	if Map.Name ~= C.MAP then
		RunNextTick(function()
			evt.MoveToMap{r[1], r[2], r[3], r[4], 0, 0, 0, 0, C.MAP}
		end)
	end
end

function events.KeyDown(t)
	if t.Key == C.PANEL_KEY and Game.CurrentScreen == 0 and Map.Name == C.MAP and B.OpenPanel then
		t.Key = 0
		B.OpenPanel()
	end
end

events.AddFirst("MonsterKillExp", function(t)
	if B.Active() then
		t.Exp = 0
	end
end)

local function snapshotItems()
	local t = {}
	for i, obj in Map.Objects do
		if obj.TypeIndex ~= 0 and obj.Item.Number ~= 0 then
			t[i] = obj.Item.Number
		end
	end
	return t
end

function events.MonsterKilled(mon)
	if not B.Active() then
		return
	end
	local s = S()
	local x, y, z = mon.X, mon.Y, mon.Z
	local before = snapshotItems()
	RunNextTick(function()
		for i, obj in Map.Objects do
			if obj.TypeIndex ~= 0 and obj.Item.Number ~= 0 and before[i] ~= obj.Item.Number
				and not flagNumber(obj.Item)
				and (obj.X - x)^2 + (obj.Y - y)^2 < 1000*1000 then
				obj.Type = 0
				obj.TypeIndex = 0
				obj.Item.Number = 0
			end
		end
	end)

	local o = s.mon[mon:GetIndex()]
	if o and o.side == PLAYER and not o.tower then
		local xs, ys, zs, side = units()
		local r2 = C.RANGE*C.RANGE
		for u = 1, #xs do
			if side[u] == PLAYER and (xs[u] - x)^2 + (ys[u] - y)^2 + (zs[u] - z)^2 < r2 then
				RunNextTick(function()
					if B.Active() and not S().outside and not partyDown() then
						aiSpend(x, y, z)
					end
				end)
				break
			end
		end
	end
end

-- on-screen line while a battle runs
local hud
function events.GameInitialized2()
	if hud or not CustomUI then
		return
	end
	hud = CustomUI.CreateText{
		Text = " ", Layer = 1, Screen = 0, AlignLeft = true,
		Width = 400, Height = 16, X = 8, Y = 6,
		Condition = function()
			if not B.Active() or Game.MainMenuCode >= 0 then
				return false
			end
			local s = S()
			local you, ai = s.control[1] or 0, s.control[2] or 0
			local goal = C.WIN_CONTROL and (" (win %d%%)"):format(C.WIN_CONTROL*100) or ""
			hud.Text = ("Control: you %d%%%s  AI %d%%   +%d gold/%ds   Boulders %d/%d"):format(
				you*100, goal, ai*100, s.income[1] or 0, C.TICK_SECONDS, B.TowersAlive(), C.TOWER_COUNT)
			return true
		end,
	}
end
