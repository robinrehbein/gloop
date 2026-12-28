class_name SpaceCatalog
extends RefCounted

const SPACE_TOOLS: Array[Dictionary] = [
	# --- TERRAFORMING (9) ---
	{
		"id": "heater",
		"shift": Vector2(0.22, 0.0),
		"name": "Wärmestrahl",
		"short": "Wärme",
		"icon": "campfire",
		"category": "terra",
		"cost": 0,
		"min_rank": 1,
		"cooldown": 0.4,
		"desc": "Macht den Planeten wärmer.",
	},
	{
		"id": "cooler",
		"shift": Vector2(-0.22, 0.0),
		"name": "Kühlstrahl",
		"short": "Kühl",
		"icon": "ice",
		"category": "terra",
		"cost": 0,
		"min_rank": 1,
		"cooldown": 0.4,
		"desc": "Macht den Planeten kälter.",
	},
	{
		"id": "atmo_gen",
		"shift": Vector2(0.0, 0.22),
		"name": "Atmo-Gen+",
		"short": "Atmo+",
		"icon": "planet",
		"category": "terra",
		"cost": 0,
		"min_rank": 1,
		"cooldown": 0.4,
		"desc": "Macht die Luft dichter.",
	},
	{
		"id": "atmo_drain",
		"shift": Vector2(0.0, -0.22),
		"name": "Atmo-Sog-",
		"short": "Atmo-",
		"icon": "poison",
		"category": "terra",
		"cost": 0,
		"min_rank": 1,
		"cooldown": 0.4,
		"desc": "Macht die Luft dünner.",
	},
	{
		"id": "cloud_vacuum",
		"shift": Vector2(-0.18, -0.22),
		"name": "Wolken-Vakuum",
		"short": "Wolken",
		"icon": "wing",
		"category": "terra",
		"cost": 250,
		"min_rank": 2,
		"cooldown": 1.2,
		"desc": "Saugt Wolken ab: kälter und dünnere Luft.",
	},
	{
		"id": "ice_asteroid",
		"shift": Vector2(-0.28, 0.24),
		"name": "Eis-Asteroid",
		"short": "Eis-Ast.",
		"icon": "shock",
		"category": "terra",
		"cost": 350,
		"min_rank": 2,
		"cooldown": 1.5,
		"desc": "Schlägt ein: kälter und dichtere Luft.",
	},
	{
		"id": "volcano",
		"shift": Vector2(0.28, 0.24),
		"name": "Vulkan-Zünder",
		"short": "Vulkan",
		"icon": "boost",
		"category": "terra",
		"cost": 350,
		"min_rank": 3,
		"cooldown": 1.5,
		"desc": "Bricht aus: wärmer und dichtere Luft.",
	},
	{
		"id": "eco_seed",
		"name": "Öko-Säer",
		"short": "Öko-Säer",
		"icon": "leaf",
		"category": "terra",
		"cost": 200,
		"min_rank": 1,
		"cooldown": 0.6,
		"desc": "Sät die Pflanze oder das Tier, das als Nächstes fehlt.",
	},
	{
		"id": "staff_of_life",
		"name": "Urfunke",
		"short": "Urfunke",
		"icon": "star",
		"category": "terra",
		"cost": 0,
		"min_rank": 8,
		"cooldown": 5.0,
		"desc": "Verwandelt Planeten sofort in ein T3-Paradies!",
	},
	# --- WAFFEN / WEAPONS (8) ---
	{
		"id": "pulse_laser",
		"name": "Puls-Laser",
		"short": "Laser",
		"icon": "laser",
		"category": "weapon",
		"cost": 0,
		"min_rank": 1,
		"cooldown": 0.35,
		"desc": "Schneller Energiepuls gegen Piraten & Schwarm.",
	},
	{
		"id": "mega_laser",
		"name": "Mega-Laser",
		"short": "Mega",
		"icon": "shock",
		"category": "weapon",
		"cost": 180,
		"min_rank": 3,
		"cooldown": 1.2,
		"desc": "Hochleistungsstrahl mit dreifachem Schaden.",
	},
	{
		"id": "proton_missile",
		"name": "Protonenrakete",
		"short": "Rakete",
		"icon": "boost",
		"category": "weapon",
		"cost": 260,
		"min_rank": 4,
		"cooldown": 2.0,
		"desc": "Zielsuchende Rakete mit hohem Einschlag.",
	},
	{
		"id": "antimatter_bomb",
		"name": "Antimaterie-Bombe",
		"short": "Bombe",
		"icon": "combat",
		"category": "weapon",
		"cost": 650,
		"min_rank": 6,
		"cooldown": 4.0,
		"desc": "Flächenbombe gegen ganze Feindflotten.",
	},
	{
		"id": "auto_turret",
		"name": "Auto-Geschütz",
		"short": "Geschütz",
		"icon": "gear",
		"category": "weapon",
		"cost": 400,
		"min_rank": 2,
		"cooldown": 8.0,
		"desc": "Aktiviert 20 s automatische Zielabwehr.",
	},
	{
		"id": "energy_shield",
		"name": "Energieschild",
		"short": "Schild",
		"icon": "shield",
		"category": "weapon",
		"cost": 300,
		"min_rank": 2,
		"cooldown": 6.0,
		"desc": "Lädt den Schiffsschild sofort voll auf.",
	},
	{
		"id": "repair_nanites",
		"name": "Reparatur-Naniten",
		"short": "Heilen",
		"icon": "heart",
		"category": "weapon",
		"cost": 220,
		"min_rank": 1,
		"cooldown": 3.0,
		"desc": "Repariert sofort +80 Schiffshülle.",
	},
	{
		"id": "planet_buster",
		"name": "Planeten-Sprenger",
		"short": "Sprenger",
		"icon": "strike",
		"category": "weapon",
		"cost": 2500,
		"min_rank": 9,
		"cooldown": 12.0,
		"desc": "Zerstört feindliche Welt (Galaxie-Beziehungen -35!).",
	},
	# --- KOLONIE / COLONY (6) ---
	{
		"id": "colony_pack",
		"name": "Kolonie-Paket",
		"short": "Kolonie",
		"icon": "city",
		"category": "colony",
		"cost": 1500,
		"min_rank": 1,
		"cooldown": 1.0,
		"desc": "Gründet oder erweitert eine Kolonie.",
	},
	{
		"id": "spice_storage",
		"name": "Glimmersalz-Silo",
		"short": "Silo",
		"icon": "gold",
		"category": "colony",
		"cost": 700,
		"min_rank": 2,
		"cooldown": 1.0,
		"desc": "Erhöht Fracht- & Kolonie-Glimmersalzspeicher.",
	},
	{
		"id": "uber_turret",
		"name": "Über-Geschütz",
		"short": "Über-G.",
		"icon": "shield",
		"category": "colony",
		"cost": 1100,
		"min_rank": 4,
		"cooldown": 1.5,
		"desc": "Installiert Orbital-Verteidigung auf dem Planeten.",
	},
	{
		"id": "eco_stabilizer",
		"name": "Öko-Stabilisator",
		"short": "Öko-Stab",
		"icon": "leaf",
		"category": "colony",
		"cost": 850,
		"min_rank": 3,
		"cooldown": 1.5,
		"desc": "Fixiert T-Score dauerhaft gegen Klimadrift.",
	},
	{
		"id": "bio_protector",
		"name": "Bio-Protektor",
		"short": "Bio-Sch.",
		"icon": "dna",
		"category": "colony",
		"cost": 900,
		"min_rank": 4,
		"cooldown": 1.5,
		"desc": "Schützt die Kolonie vor Öko-Katastrophen.",
	},
	{
		"id": "spice_harvester",
		"name": "Glimmersalz-Ernter",
		"short": "Ernter",
		"icon": "gear",
		"category": "colony",
		"cost": 0,
		"min_rank": 1,
		"cooldown": 1.0,
		"desc": "Erntet gelagertes Glimmersalz vom Planeten.",
	},
	# --- ERKUNDUNG & DIPLOMATIE / EXPLORE (9) ---
	{
		"id": "abduction_beam",
		"name": "Leuchtfaden",
		"short": "Strahl",
		"icon": "ufo",
		"category": "explore",
		"cost": 0,
		"min_rank": 1,
		"cooldown": 0.8,
		"desc": "Holt Leben an Bord und setzt es auf jungen Welten ab. Tipp eine Herde an, um sie zu holen.",
	},
	{
		"id": "scanner",
		"name": "Scanner",
		"short": "Scanner",
		"icon": "radar",
		"category": "explore",
		"cost": 0,
		"min_rank": 1,
		"cooldown": 2.0,
		"desc": "Scannt den Planeten auf Artefakte & Bonus-LM.",
	},
	{
		"id": "happy_ray",
		"name": "Glücks-Strahl",
		"short": "Glück",
		"icon": "sing",
		"category": "explore",
		"cost": 350,
		"min_rank": 2,
		"cooldown": 3.0,
		"desc": "Verbessert die Beziehung zum System-Imperium (+15).",
	},
	{
		"id": "monolith",
		"name": "Weckstein",
		"short": "Weckstein",
		"icon": "brain",
		"category": "explore",
		"cost": 1600,
		"min_rank": 5,
		"cooldown": 5.0,
		"desc": "Erhebt einen unbesiedelten T1+-Planeten zum Imperium.",
	},
	{
		"id": "embassy",
		"name": "Botschaft",
		"short": "Botsch.",
		"icon": "diplomacy",
		"category": "explore",
		"cost": 1200,
		"min_rank": 3,
		"cooldown": 3.0,
		"desc": "Errichtet dauerhafte Botschaft (+25 Bez.).",
	},
	{
		"id": "wormhole_key",
		"name": "Wurmloch-Schlüssel",
		"short": "Wurmloch",
		"icon": "galaxy",
		"category": "explore",
		"cost": 900,
		"min_rank": 2,
		"cooldown": 2.0,
		"desc": "Aktiviert den Sprung durch nahe Wurmlöcher.",
	},
	{
		"id": "return_beacon",
		"name": "Heimkehr-Bake",
		"short": "Heimat",
		"icon": "planet",
		"category": "explore",
		"cost": 200,
		"min_rank": 1,
		"cooldown": 4.0,
		"desc": "Warpt direkt zurück ins Heimatsystem.",
	},
	{
		"id": "cash_converter",
		"name": "Handelskonverter",
		"short": "Verkauf",
		"icon": "gold",
		"category": "explore",
		"cost": 0,
		"min_rank": 1,
		"cooldown": 1.0,
		"desc": "Verkauft gesamtes Glimmersalz mit +25 % Marktbonus.",
	},
	{
		"id": "super_drive",
		"name": "Super-Antrieb",
		"short": "Antrieb",
		"icon": "boost",
		"category": "explore",
		"cost": 1200,
		"min_rank": 1,
		"cooldown": 1.0,
		"desc": "Erhöht Interstellar-Reichweite & Tempo.",
	},
]

const CAPTAIN_RANKS: Array[Dictionary] = [
	{"rank": 1, "name": "Neuling", "xp": 0, "drive_bonus": 0.0, "desc": "Basis-Werkzeuge freigeschaltet."},
	{"rank": 2, "name": "Kundschafter", "xp": 250, "drive_bonus": 5.0, "desc": "Wurmloch-Schlüssel, Schild & Auto-Geschütz."},
	{"rank": 3, "name": "Kommandant", "xp": 700, "drive_bonus": 10.0, "desc": "Mega-Laser, Botschaft & Öko-Stabilisator."},
	{"rank": 4, "name": "Kapitän", "xp": 1400, "drive_bonus": 16.0, "desc": "Protonenrakete, Über-Geschütz & Bio-Protektor."},
	{"rank": 5, "name": "Admiral", "xp": 2300, "drive_bonus": 22.0, "desc": "Weckstein & erweiterte Reichweite."},
	{"rank": 6, "name": "Sternenlord", "xp": 3500, "drive_bonus": 29.0, "desc": "Antimaterie-Bombe freigeschaltet."},
	{"rank": 7, "name": "Galaxiewächter", "xp": 5000, "drive_bonus": 36.0, "desc": "Hohe Schild- & Antriebseffizienz."},
	{"rank": 8, "name": "Kosmischer Meister", "xp": 6800, "drive_bonus": 44.0, "desc": "Urfunke nutzbar."},
	{"rank": 9, "name": "Sternen-Legende", "xp": 9000, "drive_bonus": 54.0, "desc": "Planeten-Sprenger & maximale Sensorik."},
	{"rank": 10, "name": "Allmächtiger", "xp": 12000, "drive_bonus": 68.0, "desc": "Meister der gesamten Galaxie!"},
]

const SPICE_PRICES: Dictionary = {
	"Rot-Glimmersalz": 380,
	"Gelb-Glimmersalz": 480,
	"Blau-Glimmersalz": 620,
	"Grün-Glimmersalz": 780,
	"Pink-Glimmersalz": 980,
	"Violett-Glimmersalz": 1350,
}

const EMPIRE_PROFILES: Array[Dictionary] = [
	{"name": "Kristall-Bund", "trait": "Goldader", "seed": 1101, "color": Color(0.32, 0.78, 0.98)},
	{"name": "Blatt-Republik", "trait": "Moorhüter", "seed": 2202, "color": Color(0.34, 0.88, 0.48)},
	{"name": "Sternen-Gilde", "trait": "Mündung", "seed": 3303, "color": Color(0.95, 0.78, 0.30)},
	{"name": "Vortex-Orden", "trait": "Lotgänger", "seed": 4404, "color": Color(0.72, 0.46, 0.98)},
	{"name": "Plasmoiden", "trait": "Nachhall", "seed": 5505, "color": Color(0.98, 0.46, 0.78)},
	{"name": "Solar-Pakt", "trait": "Dammwacht", "seed": 6606, "color": Color(0.98, 0.62, 0.28)},
	{"name": "Eisenschwarm", "trait": "Brandung", "seed": 9999, "color": Color(0.96, 0.24, 0.28)},
]


static func get_tool(tool_id: String) -> Dictionary:
	var clean_id: String = tool_id.strip_edges()
	if clean_id.is_empty():
		return {}
	for t: Dictionary in SPACE_TOOLS:
		if str(t.get("id", "")) == clean_id:
			return t
	return {}


static func get_tools_by_category(cat: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var clean_cat: String = cat.strip_edges()
	if clean_cat.is_empty():
		return out
	for t: Dictionary in SPACE_TOOLS:
		if str(t.get("category", "")) == clean_cat:
			out.append(t)
	return out


static func get_rank_for_xp(xp: int) -> Dictionary:
	if CAPTAIN_RANKS.is_empty():
		return {}
	var safe_xp: int = maxi(0, xp)
	var best: Dictionary = CAPTAIN_RANKS[0]
	var best_xp: int = int(best.get("xp", 0))
	for r: Dictionary in CAPTAIN_RANKS:
		var req_xp: int = int(r.get("xp", 0))
		if safe_xp >= req_xp and req_xp >= best_xp:
			best = r
			best_xp = req_xp
	return best


static func get_next_rank(current_rank: int) -> Dictionary:
	if CAPTAIN_RANKS.is_empty() or current_rank < 0:
		return {}
	for r: Dictionary in CAPTAIN_RANKS:
		if int(r.get("rank", 1)) == current_rank + 1:
			return r
	return {}


static func get_empire_profile(empire_name: String) -> Dictionary:
	var clean_name: String = empire_name.strip_edges()
	if clean_name.is_empty():
		return {"name": "Unbekannt", "trait": "Treibgut", "seed": 0, "color": Color(0.45, 0.85, 0.95)}
	for ep: Dictionary in EMPIRE_PROFILES:
		if str(ep.get("name", "")) == clean_name:
			return ep
	return {"name": clean_name, "trait": "Treibgut", "seed": clean_name.hash() & 0x7fffffff, "color": Color(0.45, 0.85, 0.95)}


static func get_relation_label(rel: int) -> String:
	var safe_rel: int = clampi(rel, 0, 100)
	if safe_rel >= 80:
		return "Verbündet"
	elif safe_rel >= 60:
		return "Freundlich"
	elif safe_rel >= 35:
		return "Neutral"
	elif safe_rel >= 15:
		return "Misstrauisch"
	return "Krieg / Feindlich"


static func get_relation_color(rel: int) -> Color:
	var safe_rel: int = clampi(rel, 0, 100)
	if safe_rel >= 80:
		return UITheme.ACCENT_GREEN
	elif safe_rel >= 60:
		return UITheme.ACCENT_CYAN
	elif safe_rel >= 35:
		return UITheme.ACCENT_AMBER
	return UITheme.ACCENT_RED
