extends RefCounted

const SLOT_COUNT: int = 8

const BUILDING_COSTS: Dictionary = {
	"house": 350,
	"factory": 550,
	"entertainment": 450,
	"turret": 400,
}

const BUILDING_LABELS: Dictionary = {
	"empty": "Frei",
	"house": "Haus",
	"factory": "Fabrik",
	"entertainment": "Park",
	"turret": "Turm",
}

const BUILDING_COLORS: Dictionary = {
	"empty": Color(0.28, 0.36, 0.44),
	"house": Color(0.32, 0.72, 0.96),
	"factory": Color(0.96, 0.66, 0.24),
	"entertainment": Color(0.34, 0.88, 0.50),
	"turret": Color(0.94, 0.36, 0.34),
}

# Cohesive Round 11-12 Ocean-Glass & Aqua-Mint UI tokens for City Planner
const OCEAN_MODAL_BG: Color = Color(0.04, 0.10, 0.18, 0.92)
const OCEAN_MODAL_RIM: Color = Color(0.34, 0.88, 0.94, 0.42)
const AQUA_MINT: Color = Color(0.36, 0.95, 0.88, 1.0)
const AQUA_MINT_DIVIDER: Color = Color(0.36, 0.95, 0.88, 0.28)
const MUTED_CORAL: Color = Color(0.90, 0.42, 0.46, 1.0)
const ICE_CYAN_TEXT: Color = Color(0.88, 0.99, 1.0, 1.0)
const MUTED_SLATE_TEXT: Color = Color(0.72, 0.85, 0.94, 1.0)

const SLOT_GLASS_BG: Dictionary = {
	"empty": Color(0.040, 0.121, 0.145, 0.76),
	"house": Color(0.056, 0.198, 0.238, 0.90),
	"factory": Color(0.088, 0.176, 0.211, 0.90),
	"entertainment": Color(0.06, 0.20, 0.26, 0.90),
	"turret": Color(0.19, 0.11, 0.17, 0.90),
	"demolish": Color(0.16, 0.10, 0.15, 0.86),
}

const SLOT_GLASS_RIM: Dictionary = {
	"empty": Color(0.46, 0.80, 0.96, 0.28),
	"house": Color(0.36, 0.78, 0.96, 0.48),
	"factory": Color(0.88, 0.70, 0.38, 0.48),
	"entertainment": Color(0.36, 0.95, 0.88, 0.52),
	"turret": Color(0.90, 0.42, 0.46, 0.52),
	"demolish": Color(0.86, 0.42, 0.46, 0.44),
}

const ACTIVE_AQUA_RIM: Color = Color(0.36, 0.95, 0.88, 0.90)
const ACTIVE_AQUA_BG: Color = Color(0.08, 0.27, 0.36, 0.94)
const ACTIVE_AQUA_GLOW: Color = Color(0.36, 0.95, 0.88, 0.28)


static func make_modal_panel_style() -> StyleBoxFlat:
	var sb: StyleBoxFlat = UITheme.make_panel_style(OCEAN_MODAL_BG, OCEAN_MODAL_RIM, 22, 1)
	sb.border_blend = true
	sb.corner_detail = 12
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 1.2
	sb.shadow_color = Color(0.008, 0.066, 0.079, 0.56)
	sb.shadow_size = 16
	sb.shadow_offset = Vector2(0.0, 6.0)
	return sb


static func make_header_divider() -> ColorRect:
	var div: ColorRect = ColorRect.new()
	div.custom_minimum_size = Vector2(0.0, 2.0)
	div.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	div.color = AQUA_MINT_DIVIDER
	return div


static func make_close_orb(on_pressed: Callable) -> Button:
	var close_btn: Button = UITheme.make_action_orb("close", "", UITheme.ACCENT_RED, 36.0)
	close_btn.tooltip_text = "Schließen"
	close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if on_pressed.is_valid():
		close_btn.pressed.connect(on_pressed)
	return close_btn


static func apply_header_font(lbl: Label, font_size: int = 19) -> void:
	if lbl == null:
		return
	lbl.add_theme_font_override("font", UITheme.get_display_font(650))
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", ICE_CYAN_TEXT)
	lbl.add_theme_color_override("font_shadow_color", UITheme.TEXT_SHADOW)
	lbl.add_theme_constant_override("shadow_offset_y", 1)


static func apply_body_font(lbl: Label, font_size: int = 13, weight: int = 700, col: Color = Color(0.80, 0.93, 0.99, 1.0)) -> void:
	if lbl == null:
		return
	lbl.add_theme_font_override("font", UITheme.get_ui_font(weight))
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_shadow_color", UITheme.TEXT_SHADOW)
	lbl.add_theme_constant_override("shadow_offset_y", 1)


static func get_synergy_color(stats: Dictionary) -> Color:
	var he_pairs: int = int(stats.get("he_pairs", 0))
	var fh_pairs: int = int(stats.get("fh_pairs", 0))
	var turrets: int = int(stats.get("turrets", 0))
	if he_pairs == 0 and fh_pairs == 0 and turrets == 0:
		return MUTED_SLATE_TEXT
	var happy_delta: int = he_pairs * 10 - fh_pairs * 8
	if fh_pairs > 0 and happy_delta < 0 and he_pairs == 0:
		return MUTED_CORAL
	return AQUA_MINT


static func make_slot_style(kind: String, is_selected: bool, pad_h: int = 8, pad_v: int = 6) -> StyleBoxFlat:
	var base_bg: Color = SLOT_GLASS_BG.get(kind, Color(0.048, 0.154, 0.185, 0.86)) as Color
	var base_rim: Color = SLOT_GLASS_RIM.get(kind, Color(0.46, 0.80, 0.96, 0.38)) as Color
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	if is_selected:
		sb.bg_color = base_bg.lerp(ACTIVE_AQUA_BG, 0.55)
		sb.border_color = ACTIVE_AQUA_RIM
		sb.set_border_width_all(2)
		sb.shadow_color = ACTIVE_AQUA_GLOW
		sb.shadow_size = 10
		sb.shadow_offset = Vector2(0.0, 3.0)
	elif kind == "empty":
		sb.bg_color = base_bg
		sb.border_color = base_rim
		sb.set_border_width_all(1)
		sb.shadow_color = Color(0.01, 0.04, 0.09, 0.28)
		sb.shadow_size = 3
		sb.shadow_offset = Vector2(0.0, 1.0)
	else:
		sb.bg_color = base_bg
		sb.border_color = base_rim
		sb.set_border_width_all(1)
		sb.border_width_top = 2
		sb.shadow_color = Color(0.01, 0.06, 0.14, 0.46)
		sb.shadow_size = 6
		sb.shadow_offset = Vector2(0.0, 3.0)
	sb.border_blend = true
	sb.set_corner_radius_all(14)
	sb.corner_detail = 12
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 1.2
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


static func apply_glass_button_style(btn: Button, kind: String, is_selected: bool = false, pad_h: int = 10, pad_v: int = 6) -> void:
	if btn == null:
		return
	var eff_pad_h: int = pad_h
	var eff_pad_v: int = pad_v
	if btn.custom_minimum_size.x > 0.0 and btn.custom_minimum_size.x < 100.0:
		eff_pad_h = mini(pad_h, 6)
		eff_pad_v = mini(pad_v, 5)
	if btn.clip_text:
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	var normal: StyleBoxFlat = make_slot_style(kind, is_selected, eff_pad_h, eff_pad_v)
	var hover: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(
		minf(1.0, normal.bg_color.r + 0.05),
		minf(1.0, normal.bg_color.g + 0.06),
		minf(1.0, normal.bg_color.b + 0.08),
		minf(1.0, normal.bg_color.a + 0.06)
	)
	hover.border_color = Color(
		lerpf(normal.border_color.r, AQUA_MINT.r, 0.36),
		lerpf(normal.border_color.g, AQUA_MINT.g, 0.36),
		lerpf(normal.border_color.b, AQUA_MINT.b, 0.36),
		minf(1.0, normal.border_color.a + 0.28)
	)
	hover.shadow_size = normal.shadow_size + 2

	var pressed: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(
		maxf(0.0, normal.bg_color.r - 0.02),
		maxf(0.0, normal.bg_color.g - 0.02),
		maxf(0.0, normal.bg_color.b - 0.02),
		minf(1.0, normal.bg_color.a + 0.08)
	)
	pressed.shadow_size = 2
	pressed.shadow_offset = Vector2(0.0, 1.0)

	var disabled: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(normal.bg_color.r, normal.bg_color.g, normal.bg_color.b, normal.bg_color.a * 0.55)
	disabled.border_color = Color(normal.border_color.r, normal.border_color.g, normal.border_color.b, normal.border_color.a * 0.40)
	disabled.shadow_size = 1

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	var font_weight: int = 600 if (not is_selected and kind == "empty") else 700
	btn.add_theme_font_override("font", UITheme.get_ui_font(font_weight))
	var txt_col: Color = Color(0.96, 0.99, 1.0)
	if is_selected:
		txt_col = Color(0.98, 1.0, 1.0)
	elif kind == "empty":
		txt_col = MUTED_SLATE_TEXT
	elif kind == "entertainment":
		txt_col = Color(0.86, 1.0, 0.97)
	elif kind == "house":
		txt_col = Color(0.90, 0.97, 1.0)
	elif kind == "factory":
		txt_col = Color(1.0, 0.95, 0.86)
	elif kind == "turret" or kind == "demolish":
		txt_col = Color(1.0, 0.88, 0.89)
	btn.add_theme_color_override("font_color", txt_col)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_color_override("font_disabled_color", Color(0.64, 0.76, 0.86, 0.58))
	btn.add_theme_color_override("font_shadow_color", UITheme.TEXT_SHADOW)
	btn.add_theme_constant_override("shadow_offset_x", 0)
	btn.add_theme_constant_override("shadow_offset_y", 1)


static func make_default_slots(is_player_capital: bool) -> Array[String]:
	if is_player_capital:
		return ["house", "entertainment", "factory", "empty", "turret", "empty", "empty", "empty"]
	return ["house", "factory", "empty", "turret", "empty", "entertainment", "empty", "empty"]


static func compute_city_stats(slots: Array, geysers_owned: int, trait_mult: float, base_income_fn: Callable) -> Dictionary:
	var houses: int = 0
	var factories: int = 0
	var entertainment: int = 0
	var turrets: int = 0

	var n: int = slots.size()
	for i: int in range(n):
		var kind: String = str(slots[i])
		if kind == "house":
			houses += 1
		elif kind == "factory":
			factories += 1
		elif kind == "entertainment":
			entertainment += 1
		elif kind == "turret":
			turrets += 1

	var happiness: float = 0.65
	happiness += float(houses) * 0.03
	happiness += float(entertainment) * 0.12
	happiness -= float(factories) * 0.07

	var safe_geysers: int = maxi(0, geysers_owned)
	var safe_trait_mult: float = maxf(0.0, trait_mult) if is_finite(trait_mult) else 1.0
	var he_pairs: int = 0
	var fh_pairs: int = 0
	var synergy_income: float = 0.0

	if n >= 2:
		for i: int in range(n):
			var a: String = str(slots[i])
			var b: String = str(slots[(i + 1) % n])
			if (a == "house" and b == "entertainment") or (a == "entertainment" and b == "house"):
				he_pairs += 1
				happiness += 0.10
			elif (a == "factory" and b == "house") or (a == "house" and b == "factory"):
				fh_pairs += 1
				synergy_income += 18.0 * safe_trait_mult
				happiness -= 0.08

	happiness = clampf(happiness, 0.15, 1.0)
	var base_inc: float = 0.0
	if base_income_fn.is_valid():
		var raw_inc: Variant = base_income_fn.call(factories, safe_geysers, happiness, safe_trait_mult)
		if (typeof(raw_inc) == TYPE_INT or typeof(raw_inc) == TYPE_FLOAT) and is_finite(float(raw_inc)):
			base_inc = maxf(0.0, float(raw_inc))
	var total_inc: float = base_inc + synergy_income
	var max_hp: float = 120.0 + float(turrets) * 35.0 + float(houses) * 10.0

	var notes: Array[String] = []
	var bb_parts: Array[String] = []
	var synergy_items: Array[Dictionary] = []
	var aqua_hex: String = "#5cf2e0"
	var coral_hex: String = "#e66b75"
	var muted_hex: String = "#b8d9ee"

	if he_pairs > 0:
		var he_txt: String = "Haus+Park x%d (+%d%% Glück)" % [he_pairs, he_pairs * 10]
		notes.append(he_txt)
		var he_bb: String = "[color=%s]%s[/color]" % [aqua_hex, he_txt]
		bb_parts.append(he_bb)
		synergy_items.append({
			"kind": "he_synergy",
			"label": he_txt,
			"positive": true,
			"color": AQUA_MINT,
			"bbcode": he_bb,
		})
	if fh_pairs > 0:
		var fh_inc_i: int = int(round(synergy_income))
		var fh_pen_i: int = fh_pairs * 8
		var fh_txt: String = "Fabrik+Haus x%d (+%d LM/s, -%d%% Glück)" % [fh_pairs, fh_inc_i, fh_pen_i]
		notes.append(fh_txt)
		var fh_bb: String = "[color=%s]Fabrik+Haus x%d (+%d LM/s[/color], [color=%s]-%d%% Glück[/color][color=%s])[/color]" % [
			aqua_hex, fh_pairs, fh_inc_i, coral_hex, fh_pen_i, aqua_hex,
		]
		bb_parts.append(fh_bb)
		synergy_items.append({
			"kind": "fh_synergy",
			"label": fh_txt,
			"positive": fh_inc_i > 0,
			"color": MUTED_CORAL if he_pairs == 0 else AQUA_MINT,
			"bbcode": fh_bb,
		})
	if turrets > 0:
		var tur_txt: String = "1 Turm (+35 Abwehr)" if turrets == 1 else "Türme x%d (+%d Abwehr)" % [turrets, turrets * 35]
		notes.append(tur_txt)
		var tur_bb: String = "[color=%s]%s[/color]" % [aqua_hex, tur_txt]
		bb_parts.append(tur_bb)
		synergy_items.append({
			"kind": "turret_defense",
			"label": tur_txt,
			"positive": true,
			"color": AQUA_MINT,
			"bbcode": tur_bb,
		})
	if notes.is_empty():
		var tip_txt: String = "Tipp: Haus+Park (+Glück) · Fabrik+Haus (+LM/s)"
		notes.append(tip_txt)
		bb_parts.append("[color=%s]%s[/color]" % [muted_hex, tip_txt])

	var res: Dictionary = {
		"houses": houses,
		"factories": factories,
		"entertainment": entertainment,
		"turrets": turrets,
		"happiness": happiness,
		"income_per_sec": total_inc,
		"synergy_income": synergy_income,
		"max_hp": max_hp,
		"he_pairs": he_pairs,
		"fh_pairs": fh_pairs,
		"synergy_text": " · ".join(notes),
		"synergy_bbcode": " · ".join(bb_parts),
		"synergy_items": synergy_items,
	}
	res["synergy_color"] = get_synergy_color(res)
	return res


static func compute_slot_cell_size(card_width: float) -> Vector2:
	# Leaves margin for panel padding (28px), optional scrollbar (12px), and 2x6px grid gaps.
	var avail: float = maxf(240.0, card_width - 48.0)
	var cell_w: float = floorf(clampf((avail - 12.0) / 3.0, 84.0, 146.0))
	var cell_h: float = floorf(clampf(cell_w * 0.48, 52.0, 64.0))
	return Vector2(cell_w, cell_h)


static func rebuild_city_slot_meshes(city: Dictionary, pop_slot_idx: int = -1) -> void:
	var ring_root: Node3D = city.get("slot_ring_node") as Node3D
	if ring_root == null:
		return
	for ch: Node in ring_root.get_children():
		ch.queue_free()

	var slots_v: Variant = city.get("slots", [])
	var slots: Array = slots_v as Array if slots_v is Array else []
	var n: int = slots.size()
	var ring_r: float = 0.90
	for i: int in range(n):
		var kind: String = str(slots[i])
		var ang: float = float(i) * TAU / float(maxi(1, n))
		var pos: Vector3 = Vector3(cos(ang) * ring_r, 0.28, sin(ang) * ring_r)
		var out_yaw: float = PI * 0.5 - ang
		var slot_pivot: Node3D = Node3D.new()
		slot_pivot.position = pos
		slot_pivot.rotation.y = out_yaw
		ring_root.add_child(slot_pivot)

		if kind == "empty":
			var pad: MeshInstance3D = PartMeshFactory._cylinder(0.14, 0.05, PartMeshFactory.make_solid_material(Color(0.35, 0.42, 0.50), 0.7))
			slot_pivot.add_child(pad)
		elif kind == "house":
			var hm: Node3D = AssetLib.spawn_model("civ_house", 0.20)
			if hm != null:
				_apply_building_rim(hm, 0.52, 0.78)
				slot_pivot.add_child(hm)
			else:
				var b: MeshInstance3D = PartMeshFactory._box(Vector3(0.24, 0.30, 0.24), PartMeshFactory.make_solid_material(Color(0.34, 0.74, 0.96), 0.45))
				b.position = Vector3(0.0, 0.14, 0.0)
				slot_pivot.add_child(b)
				var roof: MeshInstance3D = PartMeshFactory._cone(0.20, 0.18, PartMeshFactory.make_solid_material(Color(0.95, 0.85, 0.45), 0.4))
				roof.position = Vector3(0.0, 0.36, 0.0)
				slot_pivot.add_child(roof)
		elif kind == "factory":
			var fm: Node3D = AssetLib.spawn_model("civ_factory", 0.20)
			if fm != null:
				_apply_building_rim(fm, 0.50, 0.78)
				slot_pivot.add_child(fm)
			else:
				var body: MeshInstance3D = PartMeshFactory._box(Vector3(0.28, 0.26, 0.24), PartMeshFactory.make_solid_material(Color(0.92, 0.58, 0.20), 0.5, 0.3))
				body.position = Vector3(0.0, 0.12, 0.0)
				slot_pivot.add_child(body)
				var pipe: MeshInstance3D = PartMeshFactory._cylinder(0.06, 0.34, PartMeshFactory.make_solid_material(Color(0.35, 0.38, 0.42), 0.4, 0.5))
				pipe.position = Vector3(0.06, 0.32, 0.0)
				slot_pivot.add_child(pipe)
		elif kind == "entertainment":
			var pm: Node3D = AssetLib.spawn_model("civ_park", 0.20)
			if pm != null:
				_apply_building_rim(pm, 0.48, 0.78)
				slot_pivot.add_child(pm)
			else:
				var dome: MeshInstance3D = PartMeshFactory._sphere(0.18, PartMeshFactory.make_solid_material(Color(0.30, 0.88, 0.48), 0.3, 0.1, Color(0.14, 0.55, 0.28)))
				dome.position = Vector3(0.0, 0.16, 0.0)
				slot_pivot.add_child(dome)
		elif kind == "turret":
			var tm: Node3D = AssetLib.spawn_model("civ_turret", 0.21)
			if tm != null:
				_apply_building_rim(tm, 0.58, 0.78)
				slot_pivot.add_child(tm)
			else:
				var base_t: MeshInstance3D = PartMeshFactory._cylinder(0.14, 0.34, PartMeshFactory.make_solid_material(Color(0.88, 0.30, 0.30), 0.35, 0.45))
				base_t.position = Vector3(0.0, 0.16, 0.0)
				slot_pivot.add_child(base_t)
				var cap: MeshInstance3D = PartMeshFactory._sphere(0.12, PartMeshFactory.make_solid_material(Color(1.0, 0.58, 0.25), 0.25, 0.2, Color(0.9, 0.3, 0.15)))
				cap.position = Vector3(0.0, 0.35, 0.0)
				slot_pivot.add_child(cap)

		if i == pop_slot_idx and kind != "empty":
			_play_pop_bounce(slot_pivot)


static func _apply_building_rim(node: Node, rim_val: float, emit_cap: float = 0.78) -> void:
	if node == null:
		return
	var safe_emit_cap: float = clampf(emit_cap, 0.0, 0.80)
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		var low_name: String = mi.name.to_lower()
		if (
			low_name.find("finial") != -1
			or low_name.find("glow") != -1
			or low_name.find("ring") != -1
			or low_name.find("window") != -1
			or low_name.find("visor") != -1
			or low_name.find("water") != -1
			or low_name.find("rib") != -1
		):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh != null:
			var surf_count: int = mi.mesh.get_surface_count()
			for s: int in range(surf_count):
				var src_mat: Material = mi.get_active_material(s)
				if src_mat is StandardMaterial3D:
					var dup: StandardMaterial3D = _tune_building_material(
						src_mat as StandardMaterial3D, low_name, rim_val, safe_emit_cap
					)
					mi.set_surface_override_material(s, dup)
	for ch: Node in node.get_children():
		_apply_building_rim(ch, rim_val, safe_emit_cap)


static func _tune_building_material(
	src_mat: StandardMaterial3D,
	mesh_name_low: String,
	rim_val: float,
	safe_emit_cap: float
) -> StandardMaterial3D:
	var dup: StandardMaterial3D = src_mat.duplicate() as StandardMaterial3D
	var mat_name: String = dup.resource_name.to_lower().strip_edges()

	# Clear packed glTF metallicRoughnessTexture maps (B=1.0, glossy G=0.25–0.42) so
	# satin-clay scalar values below take full effect instead of crushing to dark mirrors.
	dup.metallic_texture = null
	dup.roughness_texture = null
	dup.metallic = minf(dup.metallic, 0.35)
	dup.metallic_specular = minf(dup.metallic_specular, 0.42)
	dup.roughness = clampf(dup.roughness, 0.52, 0.72)
	dup.rim_enabled = true
	dup.rim = clampf(rim_val, 0.0, 1.0)
	dup.rim_tint = 0.28

	# Emissive windows & glowing beacons
	if mat_name.find("houseglass") != -1 or mesh_name_low.find("window") != -1:
		dup.albedo_texture = null
		dup.vertex_color_use_as_albedo = false
		dup.albedo_color = Color(0.56, 0.95, 1.0)
		dup.metallic = 0.08
		dup.roughness = 0.52
		dup.emission_enabled = true
		dup.emission = Color(0.44, 0.90, 1.0)
		dup.emission_energy_multiplier = minf(0.72, safe_emit_cap)
	elif mat_name.find("factoryglow") != -1 or mesh_name_low.find("pipework") != -1 or mesh_name_low.find("stackring") != -1:
		dup.albedo_texture = null
		dup.vertex_color_use_as_albedo = false
		dup.albedo_color = Color(1.0, 0.72, 0.28)
		dup.metallic = 0.08
		dup.roughness = 0.52
		dup.emission_enabled = true
		dup.emission = Color(1.0, 0.64, 0.20)
		dup.emission_energy_multiplier = minf(0.78, safe_emit_cap)
	elif mat_name.find("fountainwater") != -1 or mesh_name_low.find("fountainwater") != -1:
		dup.albedo_texture = null
		dup.vertex_color_use_as_albedo = false
		dup.albedo_color = Color(0.34, 0.92, 1.0)
		dup.metallic = 0.06
		dup.roughness = 0.52
		dup.emission_enabled = true
		dup.emission = Color(0.28, 0.86, 1.0)
		dup.emission_energy_multiplier = minf(0.74, safe_emit_cap)
	elif mat_name.find("turretcore") != -1 or mesh_name_low.find("muzzle") != -1 or mesh_name_low.find("visor") != -1:
		dup.albedo_texture = null
		dup.vertex_color_use_as_albedo = false
		dup.albedo_color = Color(1.0, 0.46, 0.38)
		dup.metallic = 0.06
		dup.roughness = 0.52
		dup.emission_enabled = true
		dup.emission = Color(1.0, 0.38, 0.32)
		dup.emission_energy_multiplier = minf(0.78, safe_emit_cap)
	# House (warm cream walls, sky-blue roof, warm gold trim)
	elif mat_name.find("housewall") != -1 or mesh_name_low.find("housebody") != -1:
		# Keep bright warm-cream house_wall_alb texture (avg ~0.91, 0.89, 0.85)
		dup.albedo_color = Color(1.0, 0.96, 0.90)
		dup.metallic = 0.04
		dup.roughness = 0.68
		dup.emission_enabled = true
		dup.emission = Color(0.96, 0.90, 0.80)
		dup.emission_energy_multiplier = 0.10
	elif mat_name.find("houseroof") != -1 or mesh_name_low.find("houseroof") != -1:
		# Keep vivid sky-blue house_roof_alb texture (avg ~0.37, 0.70, 0.94)
		dup.albedo_color = Color(1.0, 1.0, 1.0)
		dup.metallic = 0.12
		dup.roughness = 0.56
		dup.emission_enabled = true
		dup.emission = Color(0.42, 0.76, 0.98)
		dup.emission_energy_multiplier = 0.12
	elif mat_name.find("housetrim") != -1 or mesh_name_low.find("awning") != -1 or mesh_name_low.find("finial") != -1:
		dup.albedo_texture = null
		dup.vertex_color_use_as_albedo = false
		dup.albedo_color = Color(0.98, 0.82, 0.38)
		dup.metallic = 0.25
		dup.roughness = 0.54
		dup.emission_enabled = true
		dup.emission = Color(0.96, 0.78, 0.34)
		dup.emission_energy_multiplier = 0.10
	# Factory (bright steel hull, lifted slate-steel stacks)
	elif mat_name.find("factoryhull") != -1 or mesh_name_low.find("factorydome") != -1:
		dup.albedo_texture = null
		dup.vertex_color_use_as_albedo = false
		dup.albedo_color = Color(0.76, 0.80, 0.86)
		dup.metallic = 0.30
		dup.roughness = 0.58
		dup.emission_enabled = true
		dup.emission = Color(0.74, 0.78, 0.86)
		dup.emission_energy_multiplier = 0.12
	elif mat_name.find("factorystack") != -1 or mesh_name_low.find("smokestack") != -1:
		dup.albedo_texture = null
		dup.vertex_color_use_as_albedo = false
		dup.albedo_color = Color(0.66, 0.69, 0.75)
		dup.metallic = 0.32
		dup.roughness = 0.62
		dup.emission_enabled = true
		dup.emission = Color(0.62, 0.66, 0.72)
		dup.emission_energy_multiplier = 0.10
	# Park (warm cream stone basin, vibrant emerald hedges, gold pavilion ribs)
	elif mat_name.find("parkstone") != -1 or mesh_name_low.find("fountainbasin") != -1:
		# Keep bright park_plaza_alb texture (avg ~0.90, 0.91, 0.93)
		dup.albedo_color = Color(1.0, 0.98, 0.94)
		dup.metallic = 0.05
		dup.roughness = 0.68
		dup.emission_enabled = true
		dup.emission = Color(0.92, 0.92, 0.90)
		dup.emission_energy_multiplier = 0.10
	elif mat_name.find("parkhedge") != -1 or mesh_name_low.find("hedge") != -1:
		dup.albedo_texture = null
		dup.vertex_color_use_as_albedo = false
		dup.albedo_color = Color(0.36, 0.86, 0.48)
		dup.metallic = 0.0
		dup.roughness = 0.66
		dup.emission_enabled = true
		dup.emission = Color(0.28, 0.78, 0.42)
		dup.emission_energy_multiplier = 0.14
	elif mat_name.find("parkpavilion") != -1 or mesh_name_low.find("pavilionrib") != -1:
		dup.albedo_texture = null
		dup.vertex_color_use_as_albedo = false
		dup.albedo_color = Color(0.98, 0.86, 0.44)
		dup.metallic = 0.26
		dup.roughness = 0.54
		dup.emission_enabled = true
		dup.emission = Color(0.95, 0.82, 0.42)
		dup.emission_energy_multiplier = 0.10
	# Turret (warm coral armor + crisp steel barrels)
	elif mat_name.find("turretarmor") != -1 or mesh_name_low.find("bastion") != -1 or mesh_name_low.find("cupola") != -1:
		dup.albedo_texture = null
		dup.vertex_color_use_as_albedo = false
		dup.albedo_color = Color(0.86, 0.52, 0.50)
		dup.metallic = 0.30
		dup.roughness = 0.58
		dup.emission_enabled = true
		dup.emission = Color(0.86, 0.44, 0.42)
		dup.emission_energy_multiplier = 0.14
	elif mat_name.find("turretgun") != -1 or mesh_name_low.find("barrel") != -1:
		dup.albedo_texture = null
		dup.vertex_color_use_as_albedo = false
		dup.albedo_color = Color(0.74, 0.78, 0.84)
		dup.metallic = 0.35
		dup.roughness = 0.54
		dup.emission_enabled = true
		dup.emission = Color(0.66, 0.72, 0.80)
		dup.emission_energy_multiplier = 0.10
	elif dup.emission_enabled:
		dup.emission_energy_multiplier = minf(dup.emission_energy_multiplier, safe_emit_cap)

	return dup


static func _play_pop_bounce(node: Node3D) -> void:
	if node == null or not node.is_inside_tree():
		return
	var target_scale: Vector3 = node.scale
	node.scale = target_scale * 0.08
	var tw: Tween = node.create_tween()
	tw.tween_property(node, "scale", target_scale * 1.38, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "scale", target_scale * 0.90, 0.10).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(node, "scale", target_scale, 0.09).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
