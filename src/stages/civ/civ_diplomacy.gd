extends RefCounted

const GIFT_COST: int = 300

const _RELATION_MIN: float = -100.0
const _RELATION_MAX: float = 100.0
const _DEFAULT_RAID_TIMER: float = 16.0
const _WAR_RAID_TIMER: float = 8.0
const _DEFAULT_CITY_MAX_HP: float = 140.0
const _GIFT_BASE_GAIN: float = 25.0
const _GIFT_BONUS_SCALE: float = 0.5
const _TRUCE_RELATION: float = -10.0
const _TRADE_MIN_RELATION: float = 10.0
const _TRADE_RELATION_GAIN: float = 12.0
const _ALLIANCE_MIN_RELATION: float = 55.0
const _ALLIANCE_RELATION_GAIN: float = 15.0
const _ALLIANCE_KEEP_MIN_RELATION: float = 25.0
const _TRADE_KEEP_MIN_RELATION: float = 0.0
const _SURRENDER_MIN_CITIES: int = 3
const _SURRENDER_MIN_RELATION: float = 75.0
const _SURRENDER_MAX_HP: float = 60.0
const _SURRENDER_HP_RATIO: float = 0.20
const _SURRENDER_MIN_PROGRESS: float = 85.0
const _SURRENDER_REJECT_PENALTY: float = 28.0
const _SURRENDER_WAR_THRESHOLD: float = -45.0
const _WAR_MAX_RELATION: float = -80.0


static func _sanitize_finite(val: Variant, fallback: float = 0.0) -> float:
	if typeof(val) != TYPE_INT and typeof(val) != TYPE_FLOAT:
		return fallback
	var num: float = float(val)
	if is_nan(num) or is_inf(num):
		return fallback
	return num


static func _clamp_relation(val: float) -> float:
	return clampf(_sanitize_finite(val, 0.0), _RELATION_MIN, _RELATION_MAX)


static func _normalize_style(style: String) -> String:
	return style.strip_edges().to_lower()


static func _normalize_status(status: String) -> String:
	var s: String = status.strip_edges().to_lower()
	match s:
		"trade", "allied", "war", "captured", "neutral":
			return s
		_:
			return "neutral"


static func _city_name(city: Dictionary) -> String:
	var n: String = str(city.get("name", "")).strip_edges()
	return n if not n.is_empty() else "Unbekannt"


static func _is_player_or_captured(city: Dictionary) -> bool:
	var owner: String = str(city.get("owner", "")).strip_edges().to_lower()
	var st: String = _normalize_status(str(city.get("diplomacy_status", "neutral")))
	return owner == "player" or st == "captured"


static func init_relation(style: String, diplomacy_bonus: float = 0.0) -> Dictionary:
	var norm_style: String = _normalize_style(style)
	var base_rel: float = 5.0
	if norm_style == "military":
		base_rel = -15.0
	elif norm_style == "economic":
		base_rel = 15.0
	elif norm_style == "religious":
		base_rel = 5.0
	var bonus: float = _sanitize_finite(diplomacy_bonus, 0.0)
	base_rel = _clamp_relation(base_rel + bonus)
	return {
		"relation": base_rel,
		"diplomacy_status": "neutral",
		"raid_timer": _DEFAULT_RAID_TIMER,
	}


static func style_label(style: String) -> String:
	var norm_style: String = _normalize_style(style)
	match norm_style:
		"military":
			return "Militär"
		"economic":
			return "Handel"
		"religious":
			return "Religion"
		_:
			return "Unbekannt" if norm_style.is_empty() else norm_style.capitalize()


static func status_label(status: String) -> String:
	match _normalize_status(status):
		"trade":
			return "Handelspakt"
		"allied":
			return "Allianz"
		"war":
			return "KRIEG"
		"captured":
			return "Übernommen"
		_:
			return "Neutral"


static func status_color(status: String) -> Color:
	match _normalize_status(status):
		"trade":
			return UITheme.ACCENT_BLUE
		"allied":
			return UITheme.ACCENT_GREEN
		"war":
			return UITheme.ACCENT_RED
		"captured":
			return UITheme.ACCENT_CYAN
		_:
			return UITheme.TEXT_MUTED


static func relation_color(rel: float) -> Color:
	var r: float = _clamp_relation(rel)
	if r >= 50.0:
		return UITheme.ACCENT_GREEN
	if r >= 10.0:
		return UITheme.ACCENT_BLUE
	if r >= -25.0:
		return UITheme.ACCENT_AMBER
	return UITheme.ACCENT_RED


static func apply_gift(city: Dictionary, diplomacy_bonus: float, mult: float = 1.0) -> Dictionary:
	if city.is_empty():
		return {"ok": false, "msg": "Ungültige Stadt."}
	if _is_player_or_captured(city):
		return {"ok": false, "msg": "Gehört bereits zu deinem Reich!"}
	var name: String = _city_name(city)
	var st: String = _normalize_status(str(city.get("diplomacy_status", "neutral")))
	var old_rel: float = _clamp_relation(_sanitize_finite(city.get("relation", 0.0), 0.0))
	if old_rel >= _RELATION_MAX and st != "war":
		return {"ok": false, "msg": "Die Beziehung zu %s ist bereits maximal!" % name}
	var bonus: float = maxf(0.0, _sanitize_finite(diplomacy_bonus, 0.0))
	var safe_mult: float = clampf(_sanitize_finite(mult, 1.0), 0.1, 10.0)
	var gain: float = (_GIFT_BASE_GAIN + bonus * _GIFT_BONUS_SCALE) * safe_mult
	var new_rel: float = _clamp_relation(old_rel + gain)
	var applied_gain: int = int(round(new_rel - old_rel))
	city["relation"] = new_rel
	if st == "war" and new_rel >= _TRUCE_RELATION:
		city["diplomacy_status"] = "neutral"
		city["raid_timer"] = _DEFAULT_RAID_TIMER
		return {"ok": true, "msg": "%s akzeptiert das Geschenk – Waffenstillstand!" % name}
	city["diplomacy_status"] = st
	if st == "war":
		return {"ok": true, "msg": "Geschenk an %s (+%d Beziehung) – noch im Krieg." % [name, applied_gain]}
	return {"ok": true, "msg": "Geschenk an %s (+%d Beziehung)" % [name, applied_gain]}


static func apply_trade_pact(city: Dictionary) -> Dictionary:
	if city.is_empty():
		return {"ok": false, "msg": "Ungültige Stadt."}
	if _is_player_or_captured(city):
		return {"ok": false, "msg": "Gehört bereits zu deinem Reich!"}
	var name: String = _city_name(city)
	var st: String = _normalize_status(str(city.get("diplomacy_status", "neutral")))
	var rel: float = _clamp_relation(_sanitize_finite(city.get("relation", 0.0), 0.0))
	if st == "war":
		return {"ok": false, "msg": "Kein Handelspakt im Krieg – sende zuerst ein Geschenk."}
	if st == "trade":
		return {"ok": false, "msg": "Bereits ein Handelspakt mit %s aktiv." % name}
	if st == "allied":
		return {"ok": false, "msg": "Bereits mit %s verbündet." % name}
	if rel < _TRADE_MIN_RELATION:
		return {"ok": false, "msg": "Beziehung ab +10 für einen Handelspakt nötig (aktuell %+d)." % int(round(rel))}
	city["diplomacy_status"] = "trade"
	city["relation"] = _clamp_relation(rel + _TRADE_RELATION_GAIN)
	city["raid_timer"] = _DEFAULT_RAID_TIMER
	return {"ok": true, "msg": "Handelspakt mit %s geschlossen (+%d LM/s & Handelsfortschritt)!" % [name, int(round(CivRules.PACT_INCOME))]}


static func apply_alliance(city: Dictionary) -> Dictionary:
	if city.is_empty():
		return {"ok": false, "msg": "Ungültige Stadt."}
	if _is_player_or_captured(city):
		return {"ok": false, "msg": "Gehört bereits zu deinem Reich!"}
	var name: String = _city_name(city)
	var st: String = _normalize_status(str(city.get("diplomacy_status", "neutral")))
	var rel: float = _clamp_relation(_sanitize_finite(city.get("relation", 0.0), 0.0))
	if st == "war":
		return {"ok": false, "msg": "Allianz im Krieg nicht möglich – schließe erst Frieden."}
	if st == "allied":
		return {"ok": false, "msg": "Bereits mit %s verbündet!" % name}
	if rel < _ALLIANCE_MIN_RELATION:
		return {"ok": false, "msg": "Beziehung ab +55 für eine Allianz nötig (aktuell %+d)." % int(round(rel))}
	city["diplomacy_status"] = "allied"
	city["relation"] = _clamp_relation(rel + _ALLIANCE_RELATION_GAIN)
	city["raid_timer"] = _DEFAULT_RAID_TIMER
	city["ally_time"] = 0.0
	return {"ok": true, "msg": "Allianz mit %s geschmiedet (+%d LM/s)!" % [name, int(round(CivRules.ALLY_INCOME))]}


static func apply_demand_surrender(city: Dictionary, player_city_count: int) -> Dictionary:
	if city.is_empty():
		return {"ok": false, "captured": false, "msg": "Ungültige Stadt."}
	if _is_player_or_captured(city):
		return {"ok": false, "captured": false, "msg": "Gehört bereits zu deinem Reich!"}
	var name: String = _city_name(city)
	var city_count: int = maxi(0, player_city_count)
	var st: String = _normalize_status(str(city.get("diplomacy_status", "neutral")))
	var rel: float = _clamp_relation(_sanitize_finite(city.get("relation", 0.0), 0.0))
	var max_hp: float = _sanitize_finite(city.get("max_hp", _DEFAULT_CITY_MAX_HP), _DEFAULT_CITY_MAX_HP)
	if max_hp <= 0.0:
		max_hp = _DEFAULT_CITY_MAX_HP
	var hp: float = maxf(0.0, _sanitize_finite(city.get("hp", max_hp), max_hp))
	var trade_p: float = clampf(_sanitize_finite(city.get("trade", 0.0), 0.0), 0.0, 100.0)
	var conv_p: float = clampf(_sanitize_finite(city.get("convert", 0.0), 0.0), 0.0, 100.0)
	var style: String = _normalize_style(str(city.get("style", "")))

	var can_surrender: bool = false
	var path: String = "economic"
	var hp_threshold: float = maxf(_SURRENDER_MAX_HP, max_hp * _SURRENDER_HP_RATIO)
	if city_count >= _SURRENDER_MIN_CITIES:
		if st != "war" and (st == "allied" or rel >= _SURRENDER_MIN_RELATION):
			can_surrender = true
			path = "religious" if style == "religious" else "economic"
		elif hp <= hp_threshold:
			can_surrender = true
			path = "military"
		elif trade_p >= _SURRENDER_MIN_PROGRESS:
			can_surrender = true
			path = "economic"
		elif conv_p >= _SURRENDER_MIN_PROGRESS:
			can_surrender = true
			path = "religious"

	if can_surrender:
		return {
			"ok": true,
			"captured": true,
			"path": path,
			"msg": "%s kapituliert und schließt sich deinem Imperium an!" % name,
		}

	var new_rel: float = _clamp_relation(rel - _SURRENDER_REJECT_PENALTY)
	var loss: int = int(round(rel - new_rel))
	city["relation"] = new_rel
	if new_rel <= _SURRENDER_WAR_THRESHOLD:
		var was_war: bool = (st == "war")
		city["diplomacy_status"] = "war"
		city["ally_time"] = 0.0
		if not was_war:
			city["raid_timer"] = _WAR_RAID_TIMER
			return {
				"ok": false,
				"captured": false,
				"msg": "%s lehnt ab und erklärt dir den KRIEG! (Ab 3 Städten + Allianz oder geschwächte Stadt)" % name,
			}
		var delta_txt: String = "-%d Beziehung" % loss if loss > 0 else "Beziehung am Tiefpunkt"
		return {
			"ok": false,
			"captured": false,
			"msg": "%s lehnt die Kapitulation ab (%s). Ab 3 Städten + Druck möglich." % [name, delta_txt],
		}
	if st == "allied" and new_rel < _ALLIANCE_KEEP_MIN_RELATION:
		city["diplomacy_status"] = "trade" if new_rel >= _TRADE_MIN_RELATION else "neutral"
		city["ally_time"] = 0.0
		return {
			"ok": false,
			"captured": false,
			"msg": "%s lehnt ab (-%d Beziehung) – Allianz zerbrochen! Ab 3 Städten + Allianz oder Druck." % [name, loss],
		}
	if st == "trade" and new_rel < _TRADE_KEEP_MIN_RELATION:
		city["diplomacy_status"] = "neutral"
		return {
			"ok": false,
			"captured": false,
			"msg": "%s lehnt ab (-%d Beziehung) – Handelspakt beendet! Ab 3 Städten + Allianz oder Druck." % [name, loss],
		}
	city["diplomacy_status"] = st
	return {
		"ok": false,
		"captured": false,
		"msg": "%s lehnt die Kapitulation ab (-%d Beziehung). Ab 3 Städten + Allianz oder Druck." % [name, loss],
	}


static func apply_declare_war(city: Dictionary) -> Dictionary:
	if city.is_empty():
		return {"ok": false, "msg": "Ungültige Stadt."}
	if _is_player_or_captured(city):
		return {"ok": false, "msg": "Du kannst deiner eigenen Stadt nicht den Krieg erklären!"}
	var name: String = _city_name(city)
	var st: String = _normalize_status(str(city.get("diplomacy_status", "neutral")))
	if st == "war":
		return {"ok": false, "msg": "Du befindest dich bereits im Krieg mit %s!" % name}
	var old_rel: float = _clamp_relation(_sanitize_finite(city.get("relation", 0.0), 0.0))
	city["diplomacy_status"] = "war"
	city["relation"] = _clamp_relation(minf(old_rel, _WAR_MAX_RELATION))
	city["raid_timer"] = _WAR_RAID_TIMER
	city["ally_time"] = 0.0
	return {"ok": true, "msg": "KRIEG gegen %s erklärt! Militärangriffe +25%% Schaden." % name}
