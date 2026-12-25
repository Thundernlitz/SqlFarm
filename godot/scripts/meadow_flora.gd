extends Node2D
## Dense, organic, pattern-free top-down pixel meadow grass.
## Uses 8 ragged clump variants (no flat bottom bar), jittered positions, and exact Y-sorting
## so there are no horizontal or vertical stripes visible to the naked eye.
## Static (no swaying), gently parts around the player's feet when walking through.

## Static/swaying toggle — flip to false anytime to disable wind sway.
const ENABLE_SWAY: bool = true

var player_ref: Node2D = null
var current_season: String = "spring"
var _time: float = 0.0
var _last_player_pos: Vector2 = Vector2(-9999, -9999)

# Bucketed by approximate Y for fast camera culling; split by exact clump Y around player
var _rows: Array[Dictionary] = []
var _clump_textures: Dictionary = {} # season -> Array[Texture2D] (8 variants)
var _back_layer: Node2D
var _front_layer: Node2D

const CLUMP_W: int = 38
const CLUMP_H: int = 28

const SEASON_GRASS_PALETTES: Dictionary = {
	"spring": {
		"shades": [
			Color(0.11, 0.22, 0.10), # dark shadow between blades
			Color(0.20, 0.36, 0.15), # deep olive-green lower blade
			Color(0.32, 0.52, 0.20), # mid meadow green
			Color(0.45, 0.66, 0.25), # sunlit blade body
			Color(0.58, 0.77, 0.31), # crisp chartreuse tip
		],
		"flowers": [
			Color(0.99, 0.98, 0.94),
			Color(0.98, 0.62, 0.74),
			Color(0.98, 0.85, 0.28),
			Color(0.72, 0.58, 0.96),
		],
		"flower_chance": 0.0045,
	},
	"summer": {
		"shades": [
			Color(0.14, 0.24, 0.08),
			Color(0.25, 0.42, 0.12),
			Color(0.38, 0.58, 0.17),
			Color(0.52, 0.70, 0.22),
			Color(0.66, 0.82, 0.28),
		],
		"flowers": [
			Color(1.00, 0.88, 0.22),
			Color(0.96, 0.36, 0.30),
			Color(0.99, 0.98, 0.92),
			Color(0.98, 0.62, 0.30),
		],
		"flower_chance": 0.0055,
	},
	"fall": {
		"shades": [
			Color(0.21, 0.19, 0.09),
			Color(0.34, 0.29, 0.12),
			Color(0.49, 0.41, 0.16),
			Color(0.63, 0.52, 0.21),
			Color(0.77, 0.65, 0.28),
		],
		"flowers": [
			Color(0.95, 0.56, 0.20),
			Color(0.90, 0.34, 0.22),
			Color(0.96, 0.82, 0.38),
		],
		"flower_chance": 0.003,
	},
	"winter": {
		"shades": [
			Color(0.25, 0.34, 0.37),
			Color(0.38, 0.49, 0.52),
			Color(0.53, 0.65, 0.68),
			Color(0.69, 0.79, 0.82),
			Color(0.86, 0.93, 0.96),
		],
		"flowers": [
			Color(0.88, 0.95, 1.00),
		],
		"flower_chance": 0.0015,
	},
}


class _GrassPass extends Node2D:
	var owner_flora: Node2D
	var is_front: bool = false

	func _draw() -> void:
		if owner_flora != null:
			owner_flora.call("_draw_pass", self, is_front)


func _ready() -> void:
	_bake_all_season_clumps()

	_back_layer = _GrassPass.new()
	_back_layer.set("owner_flora", self)
	_back_layer.set("is_front", false)
	_back_layer.z_index = 0
	add_child(_back_layer)

	_front_layer = _GrassPass.new()
	_front_layer.set("owner_flora", self)
	_front_layer.set("is_front", true)
	_front_layer.z_index = 3
	add_child(_front_layer)


func setup(p_tufts: Array[Dictionary], p_player: Node2D) -> void:
	player_ref = p_player
	var buckets: Dictionary = {}
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 771133

	for t: Dictionary in p_tufts:
		var pos: Vector2 = t["pos"] as Vector2
		var bkey: int = int(floor(pos.y / 32.0))
		if not buckets.has(bkey):
			buckets[bkey] = {"y": float(bkey) * 32.0, "items": []}
		var bucket: Dictionary = buckets[bkey] as Dictionary
		var items: Array = bucket["items"] as Array
		items.append({
			"pos": pos,
			"variant": rng.randi_range(0, 7),
			"flower_roll": float(t["flower_roll"]),
			"flowers": t["flowers"],
		})

	var keys: Array = buckets.keys()
	keys.sort()
	_rows.clear()
	for k: Variant in keys:
		var b: Dictionary = buckets[k] as Dictionary
		var items: Array = b["items"] as Array
		# Sort clumps inside every bucket by actual Y so overlaps are completely organic
		items.sort_custom(func(a: Dictionary, b_item: Dictionary) -> bool:
			return (a["pos"] as Vector2).y < (b_item["pos"] as Vector2).y
		)
		_rows.append(b)

	_redraw_both()


func set_season(season: String) -> void:
	current_season = season
	_redraw_both()


func _redraw_both() -> void:
	if _back_layer != null:
		_back_layer.queue_redraw()
	if _front_layer != null:
		_front_layer.queue_redraw()


func _process(delta: float) -> void:
	if player_ref == null:
		return
	if ENABLE_SWAY:
		_time += delta
		_redraw_both()
	elif player_ref.position.distance_squared_to(_last_player_pos) > 0.25:
		_last_player_pos = player_ref.position
		_redraw_both()


func _draw_pass(canvas: CanvasItem, is_front: bool) -> void:
	if _rows.is_empty() or not _clump_textures.has(current_season):
		return
	var tex_list: Array = _clump_textures[current_season] as Array
	var pal: Dictionary = SEASON_GRASS_PALETTES.get(current_season, SEASON_GRASS_PALETTES["spring"]) as Dictionary
	var shades: Array = pal["shades"] as Array
	var col_stem: Color = shades[0] as Color
	var flower_cols: Array = pal["flowers"] as Array
	var show_chance: float = float(pal["flower_chance"])

	var p_pos: Vector2 = player_ref.position if player_ref != null else Vector2(-9999, -9999)
	var split_y: float = p_pos.y + 4.0

	var min_x: float = -100.0
	var max_x: float = 2800.0
	var min_y: float = -100.0
	var max_y: float = 1900.0
	var cam: Camera2D = get_viewport().get_camera_2d()
	if cam != null:
		var center: Vector2 = cam.get_screen_center_position()
		var half_vp: Vector2 = get_viewport_rect().size * 0.56 / cam.zoom
		min_x = center.x - half_vp.x - 42.0
		max_x = center.x + half_vp.x + 42.0
		min_y = center.y - half_vp.y - 42.0
		max_y = center.y + half_vp.y + 42.0

	var half_w: float = float(CLUMP_W) * 0.5
	var anchor_y: float = float(CLUMP_H) - 6.0

	for row: Dictionary in _rows:
		var ry: float = float(row["y"])
		if ry + 36.0 < min_y or ry - 10.0 > max_y:
			continue

		var items: Array = row["items"] as Array
		for it_v: Variant in items:
			var it: Dictionary = it_v as Dictionary
			var base: Vector2 = it["pos"] as Vector2
			if base.x < min_x or base.x > max_x:
				continue
			if is_front and base.y <= split_y:
				continue
			if not is_front and base.y > split_y:
				continue

			# Gentle rolling wind wave + parting when the player walks through
			var sway: float = sin(_time * 1.85 + base.x * 0.015 + base.y * 0.011) * 1.8 if ENABLE_SWAY else 0.0
			var part_x: float = 0.0
			var part_y: float = 0.0
			var dist: float = p_pos.distance_to(base)
			if dist < 26.0:
				var strength: float = 1.0 - dist / 26.0
				var push_dir: float = -1.0 if base.x < p_pos.x else 1.0
				part_x = push_dir * strength * 7.0
				part_y = strength * 2.5

			var tex: Texture2D = tex_list[int(it["variant"])] as Texture2D
			canvas.draw_texture(tex, Vector2(base.x - half_w + sway + part_x, base.y - anchor_y + part_y))

			# Sparse smooth 5-petal wildflowers nestled in the grass
			if float(it["flower_roll"]) < show_chance and not flower_cols.is_empty():
				var f_offsets: Array = it["flowers"] as Array
				for fo_v: Variant in f_offsets:
					var fo: Dictionary = fo_v as Dictionary
					var f_local: Vector2 = fo["off"] as Vector2
					var f_col: Color = flower_cols[int(fo["col_idx"]) % flower_cols.size()] as Color
					var f_rad: float = float(fo["rad"])
					var fx: float = base.x + f_local.x + sway * 1.1 + part_x * 0.7
					var fy: float = base.y - 11.0 + f_local.y + part_y * 0.5
					canvas.draw_line(Vector2(fx - sway * 0.4, base.y - 1.0), Vector2(fx, fy), col_stem, 1.3, true)
					for pi in range(5):
						var ang: float = (TAU * float(pi)) / 5.0 + float(fo["rot"])
						var pc: Vector2 = Vector2(fx + cos(ang) * f_rad * 0.95, fy + sin(ang) * f_rad * 0.95)
						canvas.draw_circle(pc, f_rad * 0.70, f_col)
					var center_col: Color = Color(0.98, 0.78, 0.16) if (f_col.r > 0.85 and f_col.g > 0.85) else Color(1.0, 0.92, 0.42)
					canvas.draw_circle(Vector2(fx, fy), f_rad * 0.50, center_col)


func _bake_all_season_clumps() -> void:
	for season_key: String in SEASON_GRASS_PALETTES.keys():
		var pal: Dictionary = SEASON_GRASS_PALETTES[season_key] as Dictionary
		var shades: Array = pal["shades"] as Array
		var variants: Array[Texture2D] = []
		for v in range(8):
			variants.append(_bake_clump_texture(shades, 1200 + v * 211))
		_clump_textures[season_key] = variants


func _bake_clump_texture(shades: Array, seed_val: int) -> ImageTexture:
	# Ragged organic cluster of uneven pixel blades — NO flat top, NO flat bottom!
	var img: Image = Image.create(CLUMP_W, CLUMP_H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var c_dark: Color = shades[0] as Color
	var c_low: Color = shades[1] as Color
	var c_mid: Color = shades[2] as Color
	var c_high: Color = shades[3] as Color
	var c_tip: Color = shades[4] as Color

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val

	# 13 varied blades starting at uneven bottom depths so rows melt into each other organically
	var blade_count: int = 13
	for bi in range(blade_count):
		var bx: float = rng.randf_range(5.0, float(CLUMP_W - 6))
		var base_y: float = float(CLUMP_H - 1) - rng.randf_range(0.0, 7.0)
		var blade_h: float = rng.randf_range(11.0, 20.0)
		var curve: float = rng.randf_range(-5.5, 5.5)
		var base_hw: float = rng.randf_range(1.6, 2.5)
		var tip_boost: bool = (rng.randf() > 0.35)

		var steps: int = int(blade_h)
		for s in range(steps):
			var t: float = float(s) / maxf(1.0, blade_h - 1.0)
			var cx: float = bx + curve * (t * 0.45 + t * t * 0.55)
			var cy: float = base_y - float(s)
			var hw: float = base_hw * (1.0 - t * 0.86)
			var iy: int = int(round(cy))
			if iy < 0 or iy >= CLUMP_H:
				continue
			var x_start: int = maxi(0, int(floor(cx - hw)))
			var x_end: int = mini(CLUMP_W - 1, int(ceil(cx + hw)))

			var fill_c: Color = c_low
			if t > 0.78:
				fill_c = c_tip if tip_boost else c_high
			elif t > 0.48:
				fill_c = c_high if tip_boost else c_mid
			elif t > 0.22:
				fill_c = c_mid

			for ix in range(x_start, x_end + 1):
				# Soft dark edge pixels between blades just like classic dense pixel tall grass
				if ix == x_start and t > 0.18:
					img.set_pixel(ix, iy, c_dark)
				elif ix == x_end and t > 0.35:
					img.set_pixel(ix, iy, c_dark)
				else:
					img.set_pixel(ix, iy, fill_c)

	return ImageTexture.create_from_image(img)
