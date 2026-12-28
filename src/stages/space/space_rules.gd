class_name SpaceRules
extends RefCounted

## Rules of the space stage: Song of Glow strophes, Eisenschwarm bulwarks,
## rank XP table, market saturation, escalating colony/gift prices and empire favours.

# --- Song of Glow ("Lied des Leuchtens") ---
const SONG_VERSION: int = 1
const NOTES_PER_STROPHE: int = 3
const SONG_OPEN_TOTAL: int = 10
const SONG_OPEN_EACH: int = 1
const SONG_CHECK_INTERVAL: float = 1.0

const LIFE_T1_NEED: int = 1
const LIFE_T2_NEED: int = 2
const LIFE_T3_NEED: int = 1
const LIFE_T2_FINAL_NEED: int = 3

const FRIENDS_NEEDS: Array[int] = [1, 3, 5]
const REACH_SYSTEM_NEEDS: Array[int] = [6, 12, 18]
const REACH_COLONY_NEEDS: Array[int] = [1, 4, 6]
const COURAGE_NEEDS: Array[int] = [1, 3, 5]

const STROPHE_ORDER: Array[String] = ["life", "friends", "reach", "courage"]
const STROPHE_NAMES: Dictionary = {
	"life": "Leben",
	"friends": "Freundschaft",
	"reach": "Weite",
	"courage": "Mut",
}
const STROPHE_ICONS: Dictionary = {
	"life": "leaf",
	"friends": "diplomacy",
	"reach": "galaxy",
	"courage": "combat",
}

const LIFE_WORK_TOOLS: Array[String] = [
	"heater", "cooler", "atmo_gen", "atmo_drain",
	"cloud_vacuum", "ice_asteroid", "volcano",
	"eco_seed", "abduction_beam", "staff_of_life",
]

# Song note gifts
const BASE_SHIP_HP: float = 180.0
const LIFE_HULL_PER_NOTE: float = 30.0
const MAX_WINGMEN: int = 3
const WINGMAN_DURATION: float = 30.0
const BASE_CARGO_CAP: int = 12
const SILO_CARGO_BONUS: int = 6
const REACH_CARGO_PER_NOTE: int = 4

# --- Bulwarks & Combat ---
const BULWARK_WAVES: Array[Array] = [
	[3, 3],
	[3, 4],
	[3, 4, 4],
	[4, 4, 5],
	[4, 5, 5],
	[4, 5, 6],
]
const CORE_WAVES: Array[int] = [4, 5, 6]
const BULWARK_BREATHER_SEC: float = 3.0
const BULWARK_SHIELD_RESTORE: float = 0.5
const BULWARK_LEADER_HP_MULT: float = 3.0
const CORE_LEADER_HP_MULT: float = 7.0
const LEADER_SIZE_MULT: float = 1.35
const LEADER_DMG_MULT: float = 1.6
const LEADER_FIRE_CD_MULT: float = 1.45
const BULWARK_REWARD_SB: int = 900
const BULWARK_REWARD_XP: int = 150

const THREAT_PER_NOTE: float = 0.08
## Ships that guard something are tougher than raiders.
const BULWARK_HP: float = 1.8
const CORE_HP: float = 3.2
## Friends help, but the player has to win.
const WINGMAN_DMG: float = 18.0
const BULWARK_DMG: float = 1.7
const CORE_DMG: float = 2.3
## Enemies aim ahead of a moving ship, some better than others: a turn after their shot dodges it.
const ENEMY_SHOT_SPEED: float = 18.0
const AIM_LEAD_MIN: float = 0.45
const AIM_LEAD_MAX: float = 1.05
const RAID_SHIPS_BASE: int = 2
const RAID_SHIPS_HIGH: int = 3
const RAID_HIGH_NOTES: int = 5

# --- Captain Ranks & XP ---
const OLD_RANK_XP: Array[int] = [0, 150, 380, 700, 1100, 1600, 2200, 2900, 3700, 4600]
const NEW_RANK_XP: Array[int] = [0, 250, 700, 1400, 2300, 3500, 5000, 6800, 9000, 12000]

const XP_SONG_NOTE: int = 120
const XP_VISIT_SYSTEM: int = 15
const XP_SCAN: int = 15
const XP_PLANT_SLOT: int = 12
const XP_COLONY_EARLY: int = 85
const XP_COLONY_LATE: int = 40
const XP_COLONY_EARLY_LIMIT: int = 5
const XP_PIRATE: int = 15
const XP_SWARM_SHIP: int = 25
const XP_GIFT: int = 10
const XP_TRADE_PER_UNIT: int = 4
const XP_CONVERTER_PER_UNIT: int = 4
const XP_WORMHOLE: int = 20
const XP_EMBASSY: int = 60
const XP_ALLY: int = 120

# --- Money, Market Saturation & Superpowers ---
const PRICE_SCALE: float = 0.40
## Seconds between two harvests growing in the colonies, and what a wild planet holds once.
const SPICE_TICK_SEC: float = 20.0
const WILD_SPICE: int = 3
const TRADE_FLAT_PRICE: int = 250
const MARKET_MIN_FACTOR: float = 0.20
const MARKET_STEP: float = 0.05
const MARKET_SATURATED_WARN: float = 0.70
const MARKET_RECOVER_SEC: float = 9.0

const SCANNER_MIN_SB: int = 80
const SCANNER_MAX_SB: int = 160
const PIRATE_REWARD_SB: int = 110
const SWARM_REWARD_SB: int = 170

const COLONY_BASE_COST: int = 1500
const COLONY_COST_GROWTH: float = 1.3
const COLONY_COST_STEP: int = 50

const CASH_INFUSION_BASE: int = 900
const CASH_INFUSION_PER_UNIT: int = 150
const FRENZY_MIN_RELATION: int = 60
const GRAVITATION_WAVE_DMG: float = 140.0
const SOOTHING_SONG_REL: int = 8

# --- Friendship & Gifts ---
const NO_FAVOUR_REL_CAP: int = 79
const ALLY_ACTION_MIN_REL: int = 75
const ALLY_RELATION: int = 80

const GIFT_BASE_COST: int = 500
const GIFT_COST_STEP: int = 250
const GIFT_BASE_REL: int = 15
const GIFT_REL_DROP: int = 2
const GIFT_MIN_REL: int = 5

# --- Favours / Missions ---
const MISSION_REWARD_SB_BASE: int = 500
const MISSION_REWARD_SB_STEP: int = 150
const MISSION_REWARD_XP_BASE: int = 90
const MISSION_REWARD_XP_STEP: int = 15
const MISSION_REWARD_CAP_DONE: int = 6

const MISSION_SPICE_BASE: int = 5
const MISSION_SPICE_STEP: int = 2
const MISSION_SPICE_MAX: int = 15
const MISSION_DEFEND_BASE: int = 3
const MISSION_DEFEND_MAX: int = 8
const MISSION_TERRA_HIGH_AT: int = 3
const MISSION_VISIT_BASE: int = 3
const MISSION_VISIT_MAX: int = 6
const MISSION_COLONIZE_TARGET: int = 1

const EMPIRE_MISSION_POOLS: Dictionary = {
	"Kristall-Bund": [
		{"type": "spice_delivery", "title": "Salzader liefern", "desc": "Verkaufe %d Einheiten Glimmersalz."},
		{"type": "colonize", "title": "Neuer Außenposten", "desc": "Gründe %d neue Kolonie."},
		{"type": "visit_systems", "title": "Handelsrouten prüfen", "desc": "Besuche %d neue Sternensysteme."},
	],
	"Blatt-Republik": [
		{"type": "terraform_planet", "title": "Saat für kahle Welten", "desc": "Hebe %s um eine Lebensstufe."},
		{"type": "colonize", "title": "Grüner Siedlungsplatz", "desc": "Gründe %d neue Kolonie."},
		{"type": "spice_delivery", "title": "Ernte teilen", "desc": "Liefere %d Einheiten Glimmersalz im Handel."},
	],
	"Sternen-Gilde": [
		{"type": "visit_systems", "title": "Sternenkarten füllen", "desc": "Besuche %d neue Sternensysteme."},
		{"type": "spice_delivery", "title": "Gilden-Fracht", "desc": "Handle %d Einheiten Glimmersalz."},
		{"type": "defend_colony", "title": "Handelswege sichern", "desc": "Besiege %d feindliche Schiffe."},
	],
	"Vortex-Orden": [
		{"type": "visit_systems", "title": "Tiefe ausloten", "desc": "Entdecke %d neue Sternensysteme."},
		{"type": "terraform_planet", "title": "Welt beleben", "desc": "Hebe %s um eine Lebensstufe."},
		{"type": "defend_colony", "title": "Störer abwehren", "desc": "Schalte %d feindliche Schiffe aus."},
	],
	"Plasmoiden": [
		{"type": "terraform_planet", "title": "Neues Leuchten wecken", "desc": "Hebe %s um eine Lebensstufe."},
		{"type": "visit_systems", "title": "Ferne Sterne hören", "desc": "Besuche %d neue Sternensysteme."},
		{"type": "spice_delivery", "title": "Salz für den Nachhall", "desc": "Verkaufe %d Einheiten Glimmersalz."},
	],
	"Solar-Pakt": [
		{"type": "defend_colony", "title": "Sektor schützen", "desc": "Besiege %d Piraten- oder Schwarmschiffe."},
		{"type": "colonize", "title": "Stützpunkt errichten", "desc": "Gründe %d neue Kolonie."},
		{"type": "spice_delivery", "title": "Vorrat auffüllen", "desc": "Liefere %d Einheiten Glimmersalz."},
	],
}

const DEFAULT_EMPIRE_POOL: Array[Dictionary] = [
	{"type": "spice_delivery", "title": "Salz-Austausch", "desc": "Verkaufe %d Einheiten Glimmersalz."},
	{"type": "visit_systems", "title": "Nachbarsterne kartieren", "desc": "Besuche %d neue Sternensysteme."},
	{"type": "terraform_planet", "title": "Welt aufbauen", "desc": "Hebe %s um eine Lebensstufe."},
]

const HOME_MISSION_POOL: Array[Dictionary] = [
	{"type": "visit_systems", "title": "Nachbarsterne erkunden", "desc": "Besuche %d neue Sternensysteme."},
	{"type": "ally_empire", "title": "Erstes Bündnis", "desc": "Verbünde dich mit einem fremden Volk."},
	{"type": "colonize", "title": "Außenkolonie gründen", "desc": "Gründe %d neue Kolonie außerhalb der Heimat."},
]


static func is_life_work_tool(tool_id: String) -> bool:
	return LIFE_WORK_TOOLS.has(tool_id)


static func life_notes(grown_levels: Array[int]) -> int:
	var c1: int = 0
	var c2: int = 0
	var c3: int = 0
	for g: int in grown_levels:
		if g >= 1:
			c1 += 1
		if g >= 2:
			c2 += 1
		if g >= 3:
			c3 += 1
	var notes: int = 0
	if c1 >= LIFE_T1_NEED:
		notes = 1
	if c2 >= LIFE_T2_NEED:
		notes = 2
	if c3 >= LIFE_T3_NEED and c2 >= LIFE_T2_FINAL_NEED:
		notes = 3
	return notes


static func threshold_notes(value: int, thresholds: Array[int]) -> int:
	var notes: int = 0
	for req: int in thresholds:
		if value >= req:
			notes += 1
	return mini(notes, NOTES_PER_STROPHE)


static func reach_notes(visited: int, outer_colonies: int) -> int:
	var notes: int = 0
	for i: int in range(mini(REACH_SYSTEM_NEEDS.size(), REACH_COLONY_NEEDS.size())):
		if visited >= REACH_SYSTEM_NEEDS[i] and outer_colonies >= REACH_COLONY_NEEDS[i]:
			notes = i + 1
	return mini(notes, NOTES_PER_STROPHE)


static func song_eval(grown_levels: Array[int], allies: int, visited: int, outer_colonies: int, freed: int) -> Dictionary:
	return {
		"life": life_notes(grown_levels),
		"friends": threshold_notes(allies, FRIENDS_NEEDS),
		"reach": reach_notes(visited, outer_colonies),
		"courage": threshold_notes(freed, COURAGE_NEEDS),
	}


static func song_total(notes_map: Dictionary) -> int:
	var total: int = 0
	for k: String in STROPHE_ORDER:
		total += clampi(int(notes_map.get(k, 0)), 0, NOTES_PER_STROPHE)
	return total


static func song_is_open(notes_map: Dictionary, song_pass: bool) -> bool:
	if song_pass:
		return true
	if song_total(notes_map) < SONG_OPEN_TOTAL:
		return false
	for k: String in STROPHE_ORDER:
		if int(notes_map.get(k, 0)) < SONG_OPEN_EACH:
			return false
	return true


static func song_progress(grown_levels: Array[int], allies: int, visited: int, outer_colonies: int, freed: int, best_notes: Dictionary) -> Array[Dictionary]:
	var c1: int = 0
	var c2: int = 0
	var c3: int = 0
	for g: int in grown_levels:
		if g >= 1:
			c1 += 1
		if g >= 2:
			c2 += 1
		if g >= 3:
			c3 += 1

	var out: Array[Dictionary] = []

	# 1. life
	var ln: int = clampi(int(best_notes.get("life", 0)), 0, NOTES_PER_STROPHE)
	var l_have: int = c1
	var l_need: int = LIFE_T1_NEED
	var l_text: String = "Strophe vollendet"
	if ln == 0:
		l_have = c1
		l_need = LIFE_T1_NEED
		l_text = "1 Welt mit Leben Stufe 1 (%d/1)" % c1
	elif ln == 1:
		l_have = c2
		l_need = LIFE_T2_NEED
		l_text = "2 Welten mit Leben Stufe 2 (%d/2)" % c2
	elif ln == 2:
		if c3 < LIFE_T3_NEED and c2 >= LIFE_T2_FINAL_NEED:
			l_have = c3
			l_need = LIFE_T3_NEED
			l_text = "1 Welt mit Leben Stufe 3 (%d/1)" % c3
		elif c3 >= LIFE_T3_NEED and c2 < LIFE_T2_FINAL_NEED:
			l_have = c2
			l_need = LIFE_T2_FINAL_NEED
			l_text = "3 Welten mit Leben Stufe 2 (%d/3)" % c2
		else:
			l_have = c2
			l_need = LIFE_T2_FINAL_NEED
			l_text = "1 Welt Stufe 3 & 3 Welten Stufe 2 (%d/3)" % c2
	else:
		l_have = c2
		l_need = LIFE_T2_FINAL_NEED
	out.append({
		"id": "life",
		"name": str(STROPHE_NAMES["life"]),
		"notes": ln,
		"have": l_have,
		"need": l_need,
		"text": l_text,
	})

	# 2. friends
	var fn: int = clampi(int(best_notes.get("friends", 0)), 0, NOTES_PER_STROPHE)
	var f_need: int = FRIENDS_NEEDS[mini(fn, FRIENDS_NEEDS.size() - 1)]
	var f_text: String = "Strophe vollendet"
	if fn < NOTES_PER_STROPHE:
		var f_word: String = "Volk" if f_need == 1 else "Völker"
		f_text = "%d %s verbünden (%d/%d)" % [f_need, f_word, allies, f_need]
	out.append({
		"id": "friends",
		"name": str(STROPHE_NAMES["friends"]),
		"notes": fn,
		"have": allies,
		"need": f_need,
		"text": f_text,
	})

	# 3. reach
	var rn: int = clampi(int(best_notes.get("reach", 0)), 0, NOTES_PER_STROPHE)
	var r_idx: int = mini(rn, REACH_SYSTEM_NEEDS.size() - 1)
	var r_sys_need: int = REACH_SYSTEM_NEEDS[r_idx]
	var r_col_need: int = REACH_COLONY_NEEDS[r_idx]
	var r_have: int = visited
	var r_need: int = r_sys_need
	var r_text: String = "Strophe vollendet"
	if rn < NOTES_PER_STROPHE:
		var c_word: String = "Kolonie" if r_col_need == 1 else "Kolonien"
		if visited < r_sys_need and outer_colonies < r_col_need:
			r_have = visited
			r_need = r_sys_need
			r_text = "%d Systeme (%d/%d) & %d %s (%d/%d)" % [r_sys_need, visited, r_sys_need, r_col_need, c_word, outer_colonies, r_col_need]
		elif visited < r_sys_need:
			r_have = visited
			r_need = r_sys_need
			r_text = "%d Systeme besuchen (%d/%d)" % [r_sys_need, visited, r_sys_need]
		else:
			r_have = outer_colonies
			r_need = r_col_need
			r_text = "%d %s gründen (%d/%d)" % [r_col_need, c_word, outer_colonies, r_col_need]
	out.append({
		"id": "reach",
		"name": str(STROPHE_NAMES["reach"]),
		"notes": rn,
		"have": r_have,
		"need": r_need,
		"text": r_text,
	})

	# 4. courage
	var cn: int = clampi(int(best_notes.get("courage", 0)), 0, NOTES_PER_STROPHE)
	var c_need: int = COURAGE_NEEDS[mini(cn, COURAGE_NEEDS.size() - 1)]
	var c_text: String = "Strophe vollendet"
	if cn < NOTES_PER_STROPHE:
		var b_word: String = "Bollwerk" if c_need == 1 else "Bollwerke"
		c_text = "%d %s befreien (%d/%d)" % [c_need, b_word, freed, c_need]
	out.append({
		"id": "courage",
		"name": str(STROPHE_NAMES["courage"]),
		"notes": cn,
		"have": freed,
		"need": c_need,
		"text": c_text,
	})

	return out


static func note_status_text(strophe_id: String, note_num: int) -> String:
	var n: int = clampi(note_num, 1, NOTES_PER_STROPHE)
	match strophe_id:
		"life":
			return "Strophe Leben, Ton %d: Deine Hülle wird stärker (+%d)." % [n, int(LIFE_HULL_PER_NOTE)]
		"friends":
			var w: int = mini(n, MAX_WINGMEN)
			var ship_word: String = "Geleitschiff steht" if w == 1 else "Geleitschiffe stehen"
			return "Strophe Freundschaft, Ton %d: %d %s dir im Gefecht bei." % [n, w, ship_word]
		"reach":
			return "Strophe Weite, Ton %d: Dein Frachtraum wächst (+%d)." % [n, REACH_CARGO_PER_NOTE]
		"courage":
			return "Strophe Mut, Ton %d: Deine Waffen werden stärker (Stufe %d)." % [n, 1 + n]
		_:
			return "Ein neuer Ton im Lied des Leuchtens!"


static func bulwark_waves(freed_count: int) -> Array[int]:
	var idx: int = clampi(freed_count, 0, BULWARK_WAVES.size() - 1)
	var out: Array[int] = []
	for count: Variant in BULWARK_WAVES[idx]:
		out.append(int(count))
	return out


static func threat(total_notes: int) -> float:
	return 1.0 + THREAT_PER_NOTE * float(maxi(0, total_notes))


static func raid_ships(total_notes: int) -> int:
	return RAID_SHIPS_HIGH if total_notes >= RAID_HIGH_NOTES else RAID_SHIPS_BASE


## Seconds from the end of one trouble to the next. Who has promised to fight need not wait long.
static func event_pause(wants_fight: bool) -> float:
	return randf_range(18.0, 28.0) if wants_fight else randf_range(50.0, 80.0)


static func colony_xp(outer_colonies_before: int) -> int:
	return XP_COLONY_EARLY if outer_colonies_before < XP_COLONY_EARLY_LIMIT else XP_COLONY_LATE


static func colony_cost(outer_colonies: int) -> int:
	var safe_c: int = clampi(outer_colonies, 0, 40)
	var raw: float = float(COLONY_BASE_COST) * pow(COLONY_COST_GROWTH, float(safe_c))
	return int(round(raw / float(COLONY_COST_STEP))) * COLONY_COST_STEP


static func market_factor(sold_before: int) -> float:
	return maxf(MARKET_MIN_FACTOR, 1.0 - MARKET_STEP * float(maxi(0, sold_before)))


static func sell_value(units: int, unit_price: float, sold_before: int) -> Dictionary:
	var safe_units: int = maxi(0, units)
	var safe_sold: int = maxi(0, sold_before)
	var total: float = 0.0
	var factor_sum: float = 0.0
	var last_factor: float = market_factor(safe_sold)
	for i: int in range(safe_units):
		var f: float = market_factor(safe_sold + i)
		total += unit_price * f
		factor_sum += f
		last_factor = f
	var avg_factor: float = (factor_sum / float(safe_units)) if safe_units > 0 else market_factor(safe_sold)
	var gain: int = maxi(0, int(round(total))) if is_finite(total) else 0
	var sat_cap: int = maxi(0, int(ceilf((1.0 - MARKET_MIN_FACTOR) / MARKET_STEP)))
	return {
		"gain": gain,
		"avg_factor": avg_factor,
		"last_factor": last_factor,
		"new_sold": mini(safe_sold + safe_units, sat_cap),
		"saturated": safe_units > 0 and (avg_factor < MARKET_SATURATED_WARN or last_factor < MARKET_SATURATED_WARN),
	}


static func gift_cost(gifts_given: int) -> int:
	return GIFT_BASE_COST + GIFT_COST_STEP * clampi(gifts_given, 0, 1000)


static func gift_relation(gifts_given: int) -> int:
	return maxi(GIFT_MIN_REL, GIFT_BASE_REL - GIFT_REL_DROP * clampi(gifts_given, 0, 1000))


static func gift_relation_total(gifts_given: int) -> int:
	var total: int = 0
	for i: int in range(clampi(gifts_given, 0, 1000)):
		total += gift_relation(i)
	return total


static func _icon_for_mission(m_type: String) -> String:
	match m_type:
		"spice_delivery":
			return "gold"
		"defend_colony":
			return "combat"
		"terraform_planet":
			return "leaf"
		"visit_systems":
			return "galaxy"
		"colonize":
			return "city"
		"ally_empire":
			return "diplomacy"
		_:
			return "star"


static func _make_offer(tmpl: Dictionary, giver: String, done_total: int) -> Dictionary:
	var m_type: String = str(tmpl.get("type", "spice_delivery"))
	var safe_done: int = maxi(0, done_total)
	var capped_done: int = mini(safe_done, MISSION_REWARD_CAP_DONE)
	var target: int = 1
	match m_type:
		"spice_delivery":
			target = mini(MISSION_SPICE_MAX, MISSION_SPICE_BASE + MISSION_SPICE_STEP * safe_done)
		"defend_colony":
			target = mini(MISSION_DEFEND_MAX, MISSION_DEFEND_BASE + safe_done)
		"terraform_planet":
			target = 2 if safe_done >= MISSION_TERRA_HIGH_AT else 1
		"visit_systems":
			target = mini(MISSION_VISIT_MAX, MISSION_VISIT_BASE + safe_done)
		"colonize":
			target = MISSION_COLONIZE_TARGET
		"ally_empire":
			target = 1

	var raw_desc: String = str(tmpl.get("desc", ""))
	var desc: String = raw_desc
	if m_type == "terraform_planet":
		var world_phrase: String = "1 Welt" if target == 1 else "%d Welten" % target
		desc = raw_desc % world_phrase if raw_desc.contains("%s") else raw_desc
	elif raw_desc.contains("%d"):
		desc = raw_desc % target

	return {
		"type": m_type,
		"icon": _icon_for_mission(m_type),
		"title": str(tmpl.get("title", "Auftrag")),
		"desc": desc,
		"target": target,
		"reward_sb": MISSION_REWARD_SB_BASE + MISSION_REWARD_SB_STEP * capped_done,
		"reward_xp": MISSION_REWARD_XP_BASE + MISSION_REWARD_XP_STEP * capped_done,
		"giver": giver,
	}


static func offers(empire_name: String, done_here: int, done_total: int, can_fulfill: Callable = Callable()) -> Array[Dictionary]:
	var clean: String = empire_name.strip_edges()
	var out: Array[Dictionary] = []
	if clean.is_empty() or clean == "Unbesiedelt" or clean == "Eisenschwarm":
		return out
	var safe_here: int = maxi(0, done_here)
	var use_filter: bool = can_fulfill.is_valid()
	if clean == "Heimat" or clean == "home" or clean == "Heimatsystem":
		for offset: int in range(HOME_MISSION_POOL.size()):
			var idx: int = (safe_here + offset) % HOME_MISSION_POOL.size()
			var cand: Dictionary = _make_offer(HOME_MISSION_POOL[idx], "Heimat", done_total)
			if not use_filter or bool(can_fulfill.call(cand)):
				out.append(cand)
				break
		return out
	var pool: Array = EMPIRE_MISSION_POOLS.get(clean, DEFAULT_EMPIRE_POOL)
	if pool.is_empty():
		return out
	var want: int = mini(2, pool.size())
	for offset: int in range(pool.size()):
		var idx: int = (safe_here + offset) % pool.size()
		var cand: Dictionary = _make_offer(pool[idx] as Dictionary, clean, done_total)
		if not use_filter or bool(can_fulfill.call(cand)):
			out.append(cand)
			if out.size() >= want:
				break
	return out


static func convert_old_xp(old_xp: int) -> int:
	if old_xp <= 0:
		return 0
	var last_idx: int = mini(OLD_RANK_XP.size(), NEW_RANK_XP.size()) - 1
	var r: int = 0
	for i: int in range(last_idx + 1):
		if old_xp >= OLD_RANK_XP[i]:
			r = i
	if r >= last_idx:
		return NEW_RANK_XP[last_idx] + (old_xp - OLD_RANK_XP[last_idx])
	var old_lo: int = OLD_RANK_XP[r]
	var old_hi: int = OLD_RANK_XP[r + 1]
	var new_lo: int = NEW_RANK_XP[r]
	var new_hi: int = NEW_RANK_XP[r + 1]
	var frac: float = float(old_xp - old_lo) / float(maxi(1, old_hi - old_lo))
	var mapped: int = new_lo + int(floorf(frac * float(new_hi - new_lo)))
	return clampi(mapped, new_lo, new_hi - 1)
