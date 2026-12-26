extends Node2D
## SqlFarm v2 — Expanded Overworld (2600 x 1700)
## Zones:
##   1. Homestead & Pond (NW): Farmhouse yard, Pond, fenced 8x6 farm grid
##   2. Whispering Forest (SW): 18 harvestable oak & pine trees
##   3. Stone Quarry (SE): 16 harvestable stone & iron ore boulders
##   4. Riverbrook Town (NE): 3 shops, Blacksmith Forge, fountain plaza, 3 cottages, 4 NPCs

const PlotTileScript: GDScript = preload("res://scripts/plot_tile.gd")
const PlayerScript: GDScript = preload("res://scripts/player.gd")
const HarvestNodeScript: GDScript = preload("res://scripts/harvest_node.gd")
const MeadowFloraScript: GDScript = preload("res://scripts/meadow_flora.gd")

const WORLD_W: float = 2600.0
const WORLD_H: float = 1700.0

const GRID_W: int = 8
const GRID_H: int = 6
const TILE_SIZE: float = 64.0
const GRID_ORIGIN: Vector2 = Vector2(460, 290)
const SYNC_INTERVAL: float = 2.0

const SEASON_TINTS: Dictionary = {
	"spring": {
		"homestead": Color(1.00, 1.00, 0.96),
		"forest": Color(0.80, 0.90, 0.78),
		"town": Color(1.02, 1.02, 0.94),
		"quarry": Color(0.98, 0.96, 0.94),
		"ambient": Color(1.00, 1.00, 0.98),
		"oak": "res://assets/environment/forest_trees/oak_spring.png",
	},
	"summer": {
		"homestead": Color(1.08, 1.04, 0.84),
		"forest": Color(0.86, 0.94, 0.70),
		"town": Color(1.08, 1.04, 0.82),
		"quarry": Color(1.05, 1.00, 0.90),
		"ambient": Color(1.04, 1.01, 0.93),
		"oak": "res://assets/environment/forest_trees/oak_summer.png",
	},
	"fall": {
		"homestead": Color(1.12, 0.92, 0.68),
		"forest": Color(0.96, 0.78, 0.56),
		"town": Color(1.10, 0.90, 0.66),
		"quarry": Color(1.00, 0.92, 0.84),
		"ambient": Color(1.04, 0.95, 0.86),
		"oak": "res://assets/environment/forest_trees/oak_fall.png",
	},
	"winter": {
		"homestead": Color(0.92, 0.98, 1.12),
		"forest": Color(0.80, 0.88, 1.02),
		"town": Color(0.94, 1.00, 1.12),
		"quarry": Color(0.92, 0.96, 1.04),
		"ambient": Color(0.92, 0.96, 1.06),
		"oak": "res://assets/environment/forest_trees/oak_winter.png",
	},
}

var player: CharacterBody2D
var cam: Camera2D
var ambient_mod: CanvasModulate
var tiles: Dictionary = {} # "x,y" -> Area2D
var selected_plot: Vector2i = Vector2i(2, 1)
var selected_hotbar_item: String = ""
var hotbar_page: int = 0

var state: Dictionary = {}
var logged_in: bool = false
var sync_timer: float = 0.0
var sync_in_flight: bool = false
var active_shop: String = "GeneralStore"
var current_season: String = "spring"

# Ground refs for seasonal palette shifts
var ground_homestead: TextureRect
var ground_forest: TextureRect
var ground_town: TextureRect
var ground_quarry: TextureRect
var meadow_flora: Node2D = null
var seasonal_oaks: Array[Area2D] = []
var terrain_img: Image = null
var fence_img: Image = null
var custom_icon_tex: Dictionary = {}

# UI references
var ui_layer: CanvasLayer
var hud_root: Control
var login_overlay: PanelContainer
var login_user: LineEdit
var login_pass: LineEdit
var login_status: Label
var login_accounts_box: VBoxContainer

var lbl_player: Label
var exp_bar: ProgressBar
var lbl_coins: Label
var lbl_water: Label
var water_bar: ProgressBar
var lbl_storage: Label
var lbl_season: Label
var lbl_zone: Label
var btn_mute: Button
var travel_opt: OptionButton
var lbl_prompt: Label
var lbl_toast: Label
var toast_timer: float = 0.0

var interactables: Array[Dictionary] = []
var active_interactable: Dictionary = {}
var outline_shader: Shader
var active_outline_sprite: Sprite2D = null

var scarecrow_sprite: Sprite2D = null
var scarecrow_timer: float = 0.0
var npc_sprites: Array[Sprite2D] = []
var npc_anim_timer: float = 0.0
var wandering_npcs: Array[Dictionary] = []
var npc_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var y_sort_nodes: Array[Dictionary] = []
var pond_ripples: Array[Dictionary] = []
var pond_ripple_timer: float = 0.0
var last_fp_pos: Vector2 = Vector2.ZERO
var fp_dist_accum: float = 0.0
var fp_left_next: bool = true
var last_step_pos: Vector2 = Vector2.ZERO
var step_dist_accum: float = 0.0

var plot_bar: PanelContainer
var quest_badge_btn: Button
var minimap_panel: PanelContainer
var minimap_player_dot: ColorRect

var lbl_plot_info: Label
var seed_option: OptionButton
var hotbar_box: HBoxContainer
var lbl_hb_page: Label

var modal_panel: PanelContainer
var modal_title: Label
var modal_body: VBoxContainer

var icon_cache: Dictionary = {}
var slot_normal_tex: Texture2D
var slot_selected_tex: Texture2D


func _ready() -> void:
	_load_sprite_sheets()
	_build_outline_shader()
	_build_custom_icons()
	_build_world()
	_build_ui()
	_apply_season_visuals("spring")
	_show_login()
	_refresh_accounts()


func _process(delta: float) -> void:
	if toast_timer > 0.0:
		toast_timer -= delta
		if toast_timer <= 0.0 and lbl_toast != null:
			lbl_toast.text = ""

	# Gentle scarecrow 2-frame sway animation
	if scarecrow_sprite != null:
		scarecrow_timer += delta
		if scarecrow_timer >= 0.85:
			scarecrow_timer = 0.0
			scarecrow_sprite.frame = 1 if scarecrow_sprite.frame == 0 else 0

	# Gentle 2-frame idle animation for town NPCs (keeping outline frame_rect synced)
	if not npc_sprites.is_empty():
		npc_anim_timer += delta
		if npc_anim_timer >= 0.65:
			npc_anim_timer = 0.0
			for nsp: Sprite2D in npc_sprites:
				var nf: int = 1 if nsp.frame == 0 else 0
				nsp.frame = nf
				var nmat: ShaderMaterial = nsp.material as ShaderMaterial
				if nmat != null:
					nmat.set_shader_parameter("frame_rect", Vector4(0.5 if nf == 1 else 0.0, 0.0, 1.0 if nf == 1 else 0.5, 1.0))

	# Subtle pond water shimmer ripples
	if not pond_ripples.is_empty():
		pond_ripple_timer += delta
		for rp: Dictionary in pond_ripples:
			var rnode: ColorRect = rp["node"] as ColorRect
			var base_x: float = float(rp["base_x"])
			var phase: float = float(rp["phase"])
			var drift: float = sin(pond_ripple_timer * 1.15 + phase) * 8.0
			rnode.position.x = base_x + drift
			rnode.modulate.a = 0.25 + 0.35 * (0.5 + 0.5 * sin(pond_ripple_timer * 1.8 + phase))

	if logged_in:
		_update_wandering_npcs(delta)
		_update_zone_label()
		_update_nearby_interactable()
		_update_y_sort()
		_update_minimap()
		_update_quarry_footprints()
		_update_footsteps()
		if not sync_in_flight:
			sync_timer += delta
			if sync_timer >= SYNC_INTERVAL:
				sync_timer = 0.0
				_sync_state()


func _unhandled_input(event: InputEvent) -> void:
	if not logged_in:
		return
	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_F5:
				_save_state()
			elif ke.keycode == KEY_ESCAPE and modal_panel.visible:
				_close_modal()
			elif (ke.keycode == KEY_ENTER or ke.keycode == KEY_KP_ENTER):
				if modal_panel.visible:
					_close_modal()
				elif not active_interactable.is_empty():
					var cb: Callable = active_interactable["action"] as Callable
					cb.call()
			elif ke.keycode == KEY_M and not modal_panel.visible:
				_toggle_audio()


func _load_sprite_sheets() -> void:
	var t_path: String = "res://assets/environment/Terrain/terrain_spring.png"
	if ResourceLoader.exists(t_path):
		var t_tex: Texture2D = load(t_path) as Texture2D
		if t_tex != null:
			terrain_img = t_tex.get_image()
	var f_path: String = "res://assets/environment/Fences/fence_wood.png"
	if ResourceLoader.exists(f_path):
		var f_tex: Texture2D = load(f_path) as Texture2D
		if f_tex != null:
			fence_img = f_tex.get_image()
	slot_normal_tex = _load_tex("res://assets/ui/inventory/slot_normal.png")
	slot_selected_tex = _load_tex("res://assets/ui/inventory/slot_selected.png")


func _make_terrain_tile_tex(col: int, row: int, target_size: int = 32) -> Texture2D:
	if terrain_img == null:
		return null
	var sub: Image = terrain_img.get_region(Rect2i(col * 16, row * 16, 16, 16))
	if target_size != 16:
		sub.resize(target_size, target_size, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(sub)


func _make_fence_tile_tex(col: int, row: int) -> Texture2D:
	if fence_img == null:
		return null
	var sub: Image = fence_img.get_region(Rect2i(col * 16, row * 16, 16, 16))
	return ImageTexture.create_from_image(sub)


func _build_outline_shader() -> void:
	outline_shader = Shader.new()
	outline_shader.code = """
shader_type canvas_item;
uniform bool enabled = false;
uniform vec4 outline_color : source_color = vec4(1.0, 0.93, 0.12, 1.0);
uniform float outline_px = 2.0;
uniform vec4 frame_rect = vec4(0.0, 0.0, 1.0, 1.0);

float sample_a(sampler2D tex, vec2 uv) {
	if (uv.x < frame_rect.x || uv.y < frame_rect.y || uv.x > frame_rect.z || uv.y > frame_rect.w) {
		return 0.0;
	}
	return texture(tex, uv).a;
}

void fragment() {
	vec4 col = texture(TEXTURE, UV);
	if (enabled && col.a < 0.15) {
		vec2 px = TEXTURE_PIXEL_SIZE * outline_px;
		float a = 0.0;
		a = max(a, sample_a(TEXTURE, UV + vec2(px.x, 0.0)));
		a = max(a, sample_a(TEXTURE, UV - vec2(px.x, 0.0)));
		a = max(a, sample_a(TEXTURE, UV + vec2(0.0, px.y)));
		a = max(a, sample_a(TEXTURE, UV - vec2(0.0, px.y)));
		a = max(a, sample_a(TEXTURE, UV + vec2(px.x, px.y)));
		a = max(a, sample_a(TEXTURE, UV + vec2(-px.x, px.y)));
		a = max(a, sample_a(TEXTURE, UV + vec2(px.x, -px.y)));
		a = max(a, sample_a(TEXTURE, UV + vec2(-px.x, -px.y)));
		if (a > 0.15) {
			COLOR = outline_color;
		} else {
			COLOR = col;
		}
	} else {
		COLOR = col;
	}
}
"""


func _attach_outline(sp: Sprite2D, outline_px: float = 2.0, frame_rect: Vector4 = Vector4(0.0, 0.0, 1.0, 1.0)) -> void:
	if sp == null or outline_shader == null:
		return
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = outline_shader
	mat.set_shader_parameter("enabled", false)
	mat.set_shader_parameter("outline_color", Color(1.0, 0.93, 0.12, 1.0))
	mat.set_shader_parameter("outline_px", outline_px)
	mat.set_shader_parameter("frame_rect", frame_rect)
	sp.material = mat


func _set_sprite_outline(sp: Sprite2D, on: bool) -> void:
	if sp == null or sp.material == null:
		return
	var mat: ShaderMaterial = sp.material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("enabled", on)


func _make_calm_grass_tex(base_col: Color, seed_val: int) -> Texture2D:
	var img: Image = Image.create(32, 32, false, Image.FORMAT_RGBA8)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val
	for y in range(32):
		for x in range(32):
			# Subtle lush organic color variation (no harsh repeating grid tufts)
			var wave: float = sin(float(x) * 0.39) * cos(float(y) * 0.39) * 0.03
			var r: float = rng.randf()
			var c: Color = base_col
			if wave > 0.015 or r > 0.86:
				c = base_col.lightened(0.06)
			elif wave < -0.015 or r < 0.14:
				c = base_col.darkened(0.07)
			img.set_pixel(x, y, c)
	img.resize(64, 64, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(img)


func _make_calm_dirt_tex(seed_val: int) -> Texture2D:
	var base_col: Color = Color(0.66, 0.50, 0.32)
	var img: Image = Image.create(32, 32, false, Image.FORMAT_RGBA8)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val
	for y in range(32):
		for x in range(32):
			var r: float = rng.randf()
			var c: Color = base_col
			if r < 0.12:
				c = base_col.darkened(0.10)
			elif r > 0.94:
				c = Color(0.76, 0.64, 0.46) # warm pebble fleck
			elif r > 0.86:
				c = base_col.lightened(0.07)
			img.set_pixel(x, y, c)
	img.resize(64, 64, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(img)


func _make_calm_gravel_tex(seed_val: int) -> Texture2D:
	var base_col: Color = Color(0.55, 0.53, 0.49)
	var img: Image = Image.create(32, 32, false, Image.FORMAT_RGBA8)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val
	for y in range(32):
		for x in range(32):
			var r: float = rng.randf()
			var c: Color = base_col
			if r < 0.14:
				c = base_col.darkened(0.09)
			elif r > 0.88:
				c = base_col.lightened(0.09)
			img.set_pixel(x, y, c)
	img.resize(64, 64, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(img)


func _add_tiled_tex(pos: Vector2, sz: Vector2, tex: Texture2D, tint: Color = Color.WHITE) -> TextureRect:
	var tr: TextureRect = TextureRect.new()
	tr.position = pos
	tr.size = sz
	tr.stretch_mode = TextureRect.STRETCH_TILE
	tr.texture = tex
	tr.modulate = tint
	tr.z_index = -5
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tr)
	return tr


func _add_tiled_ground(pos: Vector2, sz: Vector2, col: int, row: int, tint: Color = Color.WHITE) -> TextureRect:
	var tex: Texture2D = _make_terrain_tile_tex(col, row, 32)
	var tr: TextureRect = TextureRect.new()
	tr.position = pos
	tr.size = sz
	tr.stretch_mode = TextureRect.STRETCH_TILE
	tr.texture = tex
	tr.modulate = tint
	tr.z_index = -5
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tr)
	return tr


func _build_custom_icons() -> void:
	custom_icon_tex["planks"] = _make_planks_icon()
	custom_icon_tex["stone"] = _make_stone_icon()
	custom_icon_tex["iron_ore"] = _make_iron_icon()
	custom_icon_tex["water"] = _make_water_icon()


func _make_planks_icon() -> ImageTexture:
	var img: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(2, 14):
		if y == 6 or y == 10:
			continue
		for x in range(1, 15):
			var c: Color = Color(0.76, 0.54, 0.30)
			if y in [2, 7, 11]:
				c = Color(0.88, 0.68, 0.42)
			elif y in [5, 9, 13]:
				c = Color(0.56, 0.37, 0.19)
			if x == 3 or x == 12:
				if y in [4, 8, 12]:
					c = Color(0.32, 0.28, 0.26) # nails
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


func _make_stone_icon() -> ImageTexture:
	var img: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(4, 14):
		for x in range(2, 14):
			var dx: float = (float(x) - 7.5) / 5.8
			var dy: float = (float(y) - 9.0) / 4.6
			if dx * dx + dy * dy <= 1.0:
				var c: Color = Color(0.62, 0.64, 0.68)
				if y < 8 and x < 9:
					c = Color(0.80, 0.82, 0.86)
				elif y > 10 or x > 10:
					c = Color(0.42, 0.44, 0.49)
				img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


func _make_iron_icon() -> ImageTexture:
	var img: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(4, 14):
		for x in range(2, 14):
			var dx: float = (float(x) - 7.5) / 5.8
			var dy: float = (float(y) - 9.0) / 4.6
			if dx * dx + dy * dy <= 1.0:
				var c: Color = Color(0.46, 0.47, 0.52)
				if (x + y) % 5 == 0 and y >= 6 and y <= 11:
					c = Color(0.95, 0.78, 0.34) # golden/iron ore vein
				elif x in [6, 7, 10] and y in [7, 8, 10]:
					c = Color(1.0, 0.90, 0.58)
				elif y < 7 and x < 8:
					c = Color(0.68, 0.70, 0.76)
				img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


func _make_water_icon() -> ImageTexture:
	var img: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(2, 14):
		var half_w: float = 0.0
		if y < 9:
			half_w = float(y - 1) * 0.68
		else:
			half_w = sqrt(maxf(0.0, 22.0 - pow(float(y) - 9.0, 2.0)))
		for x in range(int(floor(8.0 - half_w)), int(ceil(8.0 + half_w))):
			if x >= 0 and x < 16:
				var c: Color = Color(0.24, 0.62, 0.92)
				if x < 7 and y >= 6 and y <= 11:
					c = Color(0.56, 0.86, 1.0)
				img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


# ==================== WORLD (2600 x 1700) ====================

func _build_world() -> void:
	ambient_mod = CanvasModulate.new()
	ambient_mod.color = Color.WHITE
	add_child(ambient_mod)

	# 1. Deep lush undergrowth bases (paired with curved overlapping grass blades)
	ground_homestead = _add_tiled_tex(Vector2(0, 0), Vector2(1350, 1020), _make_calm_grass_tex(Color(0.18, 0.34, 0.10), 101))
	ground_forest = _add_tiled_tex(Vector2(0, 1020), Vector2(1350, 680), _make_calm_grass_tex(Color(0.13, 0.27, 0.08), 202))
	ground_quarry = _add_tiled_tex(Vector2(1350, 1020), Vector2(1250, 680), _load_tex("res://assets/generated/quarry_ground.png"))
	ground_town = _add_tiled_tex(Vector2(1350, 0), Vector2(1250, 1020), _make_calm_grass_tex(Color(0.19, 0.36, 0.11), 404))

	# Textured town cobblestone central plaza with stone curb
	var plaza_curb: ColorRect = _add_rect(Vector2(1494, 314), Vector2(932, 392), Color(0.38, 0.36, 0.33, 0.92))
	plaza_curb.z_index = -5
	_add_tiled_tex(Vector2(1500, 320), Vector2(920, 380), _load_tex("res://assets/generated/plaza_cobble.png"), Color(0.96, 0.94, 0.90))

	# Connecting Textured Dirt Roads
	var dirt_tex: Texture2D = _load_tex("res://assets/generated/road_dirt.png")
	_add_tiled_tex(Vector2(180, 740), Vector2(2150, 68), dirt_tex)
	_add_tiled_tex(Vector2(684, 676), Vector2(64, 864), dirt_tex) # leads right into south farm gate!
	_add_tiled_tex(Vector2(1920, 680), Vector2(68, 840), dirt_tex)
	_add_tiled_tex(Vector2(684, 1280), Vector2(1304, 60), dirt_tex)
	# Short paths leading into the West, East, and North farm gates
	_add_tiled_tex(Vector2(310, 452), Vector2(148, 60), dirt_tex)
	_add_tiled_tex(Vector2(972, 452), Vector2(170, 60), dirt_tex)
	_add_tiled_tex(Vector2(684, 190), Vector2(64, 98), dirt_tex)

	# Warm cozy Zone Sign Headers
	_add_world_banner("Sunnybrook Homestead", Vector2(460, 72))
	_add_world_banner("Whispering Forest", Vector2(250, 1045))
	_add_world_banner("Stone Quarry", Vector2(1590, 1045))
	_add_world_banner("Riverbrook Town", Vector2(1700, 68))

	# ---------- ZONE 1: HOMESTEAD, POND & 8x6 FARM ----------
	_add_clickable_sprite("res://assets/buildings/farmhouse_1.png", Vector2(250, 210), Vector2(2.1, 2.1), "Your Home (Save)", func() -> void: _save_state(), Vector2(150, 75), true, "Rest & Save at Home", 130.0, 2.0)
	_add_prop("res://assets/environment/signs/mailbox.png", Vector2(345, 290), Vector2(1.4, 1.4))
	_add_prop("res://assets/environment/home_furniture/bench_park.png", Vector2(170, 310), Vector2(1.4, 1.4))
	_add_prop("res://assets/environment/lights/lantern_post.png", Vector2(380, 250), Vector2(1.4, 1.4))
	scarecrow_sprite = _add_prop("res://assets/environment/field_furniture/scarecrow_classic_2f.png", Vector2(385, 395), Vector2(1.4, 1.4), 2)

	# Cozy East Farm Corner (fills empty right side of Homestead!)
	_add_prop("res://assets/environment/field_furniture/hay_bale.png", Vector2(1145, 425), Vector2(1.5, 1.5))
	_add_prop("res://assets/environment/field_furniture/hay_bale.png", Vector2(1190, 445), Vector2(1.4, 1.4))
	_add_prop("res://assets/environment/storage_furniture/barrel.png", Vector2(1110, 535), Vector2(1.45, 1.45))
	_add_prop("res://assets/environment/storage_furniture/crate.png", Vector2(1152, 540), Vector2(1.45, 1.45))
	_add_prop("res://assets/environment/lights/lantern_post.png", Vector2(1070, 415), Vector2(1.4, 1.4))
	_add_prop("res://assets/environment/signs/signpost_arrows.png", Vector2(790, 722), Vector2(1.5, 1.5))

	# Pond in Homestead yard with animated shimmer ripples (flat ground water stays below player)
	_add_clickable_sprite("res://assets/generated/pond.png", Vector2(235, 560), Vector2(1.2, 1.2), "Clear Pond", func() -> void: _well_draw(), Vector2(210, 120), true, "Draw Water from Pond", 165.0, 2.5, null, false)
	_build_pond_ripples(Vector2(235, 560))
	_add_prop("res://assets/environment/storage_furniture/barrel.png", Vector2(375, 540), Vector2(1.5, 1.5))
	_add_prop("res://assets/environment/lights/lantern_post.png", Vector2(365, 625), Vector2(1.4, 1.4))

	# Cozy SOLID Wooden Fence border with 4 open middle gates (Top, Bottom, Left, Right)
	_build_farm_fence()

	# 8x6 Normalized Farm & Settlement Grid
	var grid_bg: ColorRect = _add_rect(GRID_ORIGIN - Vector2(8, 8), Vector2(GRID_W * TILE_SIZE + 16, GRID_H * TILE_SIZE + 16), Color(0.24, 0.17, 0.1, 0.65))
	grid_bg.z_index = -3
	for py in range(GRID_H):
		for px in range(GRID_W):
			var tile: Area2D = PlotTileScript.new() as Area2D
			tile.set("gx", px)
			tile.set("gy", py)
			tile.position = GRID_ORIGIN + Vector2(px * TILE_SIZE, py * TILE_SIZE)
			tile.z_index = -1
			tile.connect("tile_clicked", Callable(self, "_on_tile_clicked"))
			add_child(tile)
			tiles["%d,%d" % [px, py]] = tile
	var init_tile: Area2D = tiles["%d,%d" % [selected_plot.x, selected_plot.y]] as Area2D
	init_tile.call("set_selected", true)

	# ---------- ZONE 2: WHISPERING FOREST (18 Harvestable Trees) ----------
	var tree_spots: Array[Vector2] = [
		Vector2(120, 1140), Vector2(250, 1190), Vector2(390, 1130), Vector2(510, 1210),
		Vector2(110, 1320), Vector2(290, 1360), Vector2(460, 1390), Vector2(150, 1520),
		Vector2(330, 1550), Vector2(520, 1540), Vector2(780, 1150), Vector2(920, 1120),
		Vector2(1080, 1160), Vector2(1210, 1200), Vector2(810, 1440), Vector2(980, 1480),
		Vector2(1150, 1430), Vector2(1240, 1560),
	]
	var textured_pine_tex: Texture2D = ArtTextures.make_textured_pine_tex()
	for i in range(tree_spots.size()):
		var is_pine: bool = (i % 3 == 1)
		var tnode: Area2D = HarvestNodeScript.new() as Area2D
		tnode.position = tree_spots[i]
		tnode.set("resource_name", "wood")
		tnode.set("is_seasonal_oak", not is_pine)
		tnode.set("full_tex_path", "res://assets/generated/pine_tree.png" if is_pine else "res://assets/environment/forest_trees/oak_spring.png")
		if is_pine:
			tnode.set("custom_full_tex", textured_pine_tex)
		tnode.set("depleted_tex_path", "res://assets/generated/tree_stump.png")
		tnode.set("full_scale", Vector2(1.28, 1.28) if is_pine else Vector2(1.4, 1.4))
		tnode.set("depleted_scale", Vector2(1.05, 1.05))
		tnode.set("solid_size", Vector2(32, 20))
		tnode.set("solid_offset", Vector2(0, 6))
		tnode.connect("node_harvested", Callable(self, "_on_world_harvest"))
		tnode.z_index = 4
		add_child(tnode)
		y_sort_nodes.append({"node": tnode, "foot_y": tree_spots[i].y + 8.0})
		var tsp: Sprite2D = tnode.call("get_outline_sprite") as Sprite2D
		_attach_outline(tsp, 2.0)
		if not is_pine:
			seasonal_oaks.append(tnode)
		interactables.append({
			"pos": tree_spots[i],
			"radius": 92.0,
			"prompt": "Chop Wood",
			"action": func() -> void: tnode.call("harvest"),
			"node": tnode,
			"sprite": tsp,
		})

	# ---------- ZONE 3: STONE QUARRY (Mine Entrance, Cliffs, Carts, Stone/Iron/Crystal Boulders) ----------
	# Terraced cliff border walls framing the quarry
	for cx: float in [1450.0, 1610.0, 1770.0, 2130.0, 2290.0, 2450.0]:
		_add_prop("res://assets/generated/quarry_cliff.png", Vector2(cx, 1082), Vector2(1.05, 1.0))
		_add_solid_box(Vector2(cx, 1094), Vector2(162, 34))

	# Timber-framed Old Mine Shaft Entrance
	_add_clickable_sprite("res://assets/generated/mine_entrance.png", Vector2(1955, 1102), Vector2(1.35, 1.35), "Old Mine Shaft", func() -> void:
		_open_tip_dialog("Old Mine Shaft", "Deep tunnels lead underground, sealed for safety.\n\nMine the surface Stone, Iron Ore (gold veins), and glowing Crystal Ore nodes around the quarry!")
	, Vector2(132, 62), true, "Inspect Old Mine Shaft", 125.0, 2.0)

	# Loaded Ore Mine Carts & Mining Props
	_add_prop("res://assets/generated/mine_cart.png", Vector2(1870, 1215), Vector2(1.15, 1.15))
	_add_solid_box(Vector2(1870, 1222), Vector2(54, 26))
	_add_prop("res://assets/generated/mine_cart.png", Vector2(2040, 1215), Vector2(1.15, 1.15))
	_add_solid_box(Vector2(2040, 1222), Vector2(54, 26))
	_add_prop("res://assets/environment/lights/lantern_post.png", Vector2(1815, 1140), Vector2(1.35, 1.35))
	_add_prop("res://assets/environment/lights/lantern_post.png", Vector2(2095, 1140), Vector2(1.35, 1.35))
	_add_prop("res://assets/environment/storage_furniture/crate.png", Vector2(1745, 1265), Vector2(1.4, 1.4))
	_add_prop("res://assets/environment/storage_furniture/barrel.png", Vector2(2165, 1265), Vector2(1.4, 1.4))

	var rock_spots: Array[Vector2] = [
		Vector2(1490, 1185), Vector2(1620, 1205), Vector2(1740, 1170), Vector2(2165, 1175),
		Vector2(2285, 1195), Vector2(2430, 1175), Vector2(1520, 1390), Vector2(1690, 1420),
		Vector2(1820, 1460), Vector2(2060, 1410), Vector2(2230, 1460), Vector2(2420, 1380),
		Vector2(1560, 1560), Vector2(1790, 1580), Vector2(2150, 1580), Vector2(2390, 1550),
		Vector2(1415, 1260), Vector2(1830, 1295), Vector2(2170, 1310), Vector2(2485, 1265),
		Vector2(1445, 1495), Vector2(2020, 1605),
	]
	for j in range(rock_spots.size()):
		var is_crystal: bool = (j == 7 or j == 10 or j == 14)
		var is_iron: bool = (not is_crystal) and (j % 3 == 1)
		var rnode: Area2D = HarvestNodeScript.new() as Area2D
		rnode.position = rock_spots[j]
		rnode.set("resource_name", "iron_ore" if (is_iron or is_crystal) else "stone")
		if is_crystal:
			rnode.set("full_tex_path", "res://assets/generated/ore_crystal.png")
		else:
			rnode.set("full_tex_path", "res://assets/generated/rock_iron.png" if is_iron else "res://assets/generated/rock_stone.png")
		rnode.set("depleted_tex_path", "res://assets/generated/rock_rubble.png")
		rnode.set("full_scale", Vector2(1.42, 1.42))
		rnode.set("depleted_scale", Vector2(1.18, 1.18))
		rnode.set("solid_size", Vector2(44, 28))
		rnode.set("solid_offset", Vector2(0, -6))
		rnode.connect("node_harvested", Callable(self, "_on_world_harvest"))
		rnode.z_index = 4
		add_child(rnode)
		y_sort_nodes.append({"node": rnode, "foot_y": rock_spots[j].y + 6.0})
		var rsp: Sprite2D = rnode.call("get_outline_sprite") as Sprite2D
		_attach_outline(rsp, 2.0)
		interactables.append({
			"pos": rock_spots[j],
			"radius": 92.0,
			"prompt": "Mine Iron Ore" if is_iron else "Mine Stone",
			"action": func() -> void: rnode.call("harvest"),
			"node": rnode,
			"sprite": rsp,
		})

	# ---------- ZONE 4: RIVERBROOK TOWN ----------
	_add_clickable_sprite("", Vector2(1620, 235), Vector2(1.45, 1.45), "Farmers Shop", func() -> void:
		active_shop = "FarmersShop"
		Sound.play_sfx("click")
		_open_market_panel()
	, Vector2(130, 80), true, "Visit Farmers Shop", 125.0, 2.0, ArtTextures.make_textured_building_tex("FarmersShop"))
	_add_clickable_sprite("", Vector2(1855, 235), Vector2(1.45, 1.45), "Hardware Depot", func() -> void:
		active_shop = "HardwareDepot"
		Sound.play_sfx("click")
		_open_market_panel()
	, Vector2(130, 80), true, "Visit Hardware Depot", 125.0, 2.0, ArtTextures.make_textured_building_tex("HardwareDepot"))
	_add_clickable_sprite("", Vector2(2090, 235), Vector2(1.45, 1.45), "General Store", func() -> void:
		active_shop = "GeneralStore"
		Sound.play_sfx("click")
		_open_market_panel()
	, Vector2(130, 80), true, "Visit General Store", 125.0, 2.0, ArtTextures.make_textured_building_tex("GeneralStore"))

	_add_clickable_sprite("", Vector2(2330, 235), Vector2(1.45, 1.45), "Blacksmith Forge", func() -> void:
		Sound.play_sfx("click")
		_open_crafter_panel()
	, Vector2(130, 80), true, "Visit Blacksmith Forge", 125.0, 2.0, ArtTextures.make_textured_building_tex("BlacksmithForge"))
	_add_prop("res://assets/generated/anvil.png", Vector2(2395, 345), Vector2(1.2, 1.2))
	_add_solid_box(Vector2(2395, 348), Vector2(44, 24))

	# Town Plaza Fountain & Furniture
	_add_prop("res://assets/generated/fountain.png", Vector2(1960, 505), Vector2(1.45, 1.45))
	_add_solid_box(Vector2(1960, 520), Vector2(88, 48))
	_add_prop("res://assets/environment/home_furniture/bench_park.png", Vector2(1810, 505), Vector2(1.3, 1.3))
	_add_prop("res://assets/environment/home_furniture/bench_park.png", Vector2(2110, 505), Vector2(1.3, 1.3))
	_add_prop("res://assets/environment/lights/lantern_post.png", Vector2(1545, 365), Vector2(1.4, 1.4))
	_add_prop("res://assets/environment/lights/lantern_post.png", Vector2(2365, 365), Vector2(1.4, 1.4))

	# Textured Town Cottages & Houses
	_add_clickable_sprite("", Vector2(1595, 870), Vector2(1.42, 1.42), "Cottage", func() -> void:
		_open_tip_dialog("Cottage Resident", "Welcome to Riverbrook! Planting crops that love the current season earns you a sweet +25% bonus when you sell them.\n\nIf you're ever lost, use the Travel menu in the top bar!")
	, Vector2(126, 76), true, "Knock on Cottage Door", 120.0, 2.0, ArtTextures.make_textured_building_tex("TownHouseA"))
	_add_clickable_sprite("", Vector2(1820, 870), Vector2(1.42, 1.42), "Baker's House", func() -> void:
		_open_tip_dialog("Local Baker", "Wheat grows super quickly in every season — it's my favorite starter crop!\n\nOnce you reach Level 2, try building a Sawmill on your farm to turn wood into sturdy planks.")
	, Vector2(126, 76), true, "Chat with the Baker", 120.0, 2.0, ArtTextures.make_textured_building_tex("TownHouseB"))
	_add_clickable_sprite("", Vector2(2195, 870), Vector2(1.42, 1.42), "Miner's House", func() -> void:
		_open_tip_dialog("Retired Miner", "The Stone Quarry just south of town is packed with good stone.\n\nKeep an eye out for golden-veined boulders — those yield iron ore for stronger tools!")
	, Vector2(126, 76), true, "Chat with Retired Miner", 120.0, 2.0, ArtTextures.make_textured_building_tex("TownHouseC"))

	# Distinct Town NPCs (each with their own custom look, outfit, hat & prop!)
	_add_npc("maya", Vector2(1685, 470), "Elder Maya", "Talk to Elder Maya", func() -> void:
		_open_tip_dialog("Elder Maya", "Lovely day for farming, isn't it?\n\n• Visit the Clear Pond west of your crops whenever your watering can runs low.\n• Dark, fertile soil grows crops noticeably faster.\n• Once you build a Sawmill, two logs become fresh lumber planks!")
	)
	_add_npc("leo", Vector2(2040, 415), "Trader Leo", "Talk to Trader Leo", func() -> void:
		_open_tip_dialog("Trader Leo", "Good markets reward good timing!\n\n• Seeds are cheaper during their favorite season, and harvests sell for more.\n• Build and upgrade your Market stall on the farm to earn +10% extra per level.\n• Shops restock fresh supplies each time a new season rolls in!")
	)
	_add_npc("gareth", Vector2(2265, 445), "Smith Gareth", "Craft with Smith Gareth", func() -> void:
		_open_crafter_panel()
	)
	_add_npc("finn", Vector2(1745, 625), "Ranger Finn", "Talk to Ranger Finn", func() -> void:
		_open_tip_dialog("Ranger Finn", "Heading out for timber?\n\n• Whispering Forest lies southwest of your farm — trees regrow quickly after chopping.\n• Walk close to a tree or rock and press ENTER (or click it) to gather.\n• Craft an axe at Gareth's Forge to double your wood haul!")
	)

	# ---------- PLAYER + CAMERA2D ----------
	player = PlayerScript.new() as CharacterBody2D
	player.position = Vector2(716, 740)
	player.z_index = 2
	add_child(player)

	# Lush swaying grass tufts & smooth multi-petal flowers (covers feet when walking through!)
	_build_meadow_flora(tree_spots)

	cam = Camera2D.new()
	cam.limit_left = 0
	cam.limit_top = 0
	cam.limit_right = int(WORLD_W)
	cam.limit_bottom = int(WORLD_H)
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 6.0
	player.add_child(cam)


func _build_pond_ripples(pond_center: Vector2) -> void:
	var offsets: Array[Vector2] = [Vector2(-48, -14), Vector2(12, -26), Vector2(-12, 18)]
	for i in range(offsets.size()):
		var r: ColorRect = ColorRect.new()
		r.size = Vector2(28 if i != 1 else 22, 3)
		r.position = pond_center + offsets[i]
		r.color = Color(0.84, 0.96, 1.0, 0.65)
		r.z_index = 1
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(r)
		pond_ripples.append({"node": r, "base_x": r.position.x, "phase": float(i) * 2.1})


func _build_meadow_flora(tree_spots: Array[Vector2]) -> void:
	meadow_flora = MeadowFloraScript.new() as Node2D
	add_child(meadow_flora)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 20261225
	var tufts: Array[Dictionary] = []

	# Heavily jittered dense coverage so NO horizontal rows or vertical stripes are visible!
	var step_x: float = 24.0
	var step_y: float = 16.0
	var gy_pos: float = 48.0
	while gy_pos <= WORLD_H - 12.0:
		var gx_pos: float = 16.0
		while gx_pos <= WORLD_W - 12.0:
			var p: Vector2 = Vector2(
				gx_pos + rng.randf_range(-11.0, 11.0),
				gy_pos + rng.randf_range(-7.5, 7.5)
			)
			gx_pos += step_x

			# Exclude ONLY non-green surfaces (Quarry, roads, plaza, farm grid, pond, buildings)
			if p.x >= 1348.0 and p.y >= 1018.0:
				continue # Stone Quarry
			if p.x >= 428.0 and p.x <= 1004.0 and p.y >= 258.0 and p.y <= 708.0:
				continue # Farm grid & fence
			# Clear Pond ellipse (centered at 235, 560)
			var pdx: float = (p.x - 235.0) / 118.0
			var pdy: float = (p.y - 560.0) / 86.0
			if pdx * pdx + pdy * pdy <= 1.0:
				continue
			# Farmhouse body
			if p.x >= 165.0 and p.x <= 335.0 and p.y >= 135.0 and p.y <= 282.0:
				continue
			# Town cobblestone plaza
			if p.x >= 1498.0 and p.x <= 2422.0 and p.y >= 318.0 and p.y <= 702.0:
				continue
			# Town shop footprints
			if p.x >= 1552.0 and p.x <= 1688.0 and p.y >= 175.0 and p.y <= 305.0:
				continue
			if p.x >= 1787.0 and p.x <= 1923.0 and p.y >= 175.0 and p.y <= 305.0:
				continue
			if p.x >= 2022.0 and p.x <= 2158.0 and p.y >= 175.0 and p.y <= 305.0:
				continue
			if p.x >= 2262.0 and p.x <= 2398.0 and p.y >= 175.0 and p.y <= 305.0:
				continue
			# Town cottage footprints
			if p.x >= 1528.0 and p.x <= 1662.0 and p.y >= 805.0 and p.y <= 930.0:
				continue
			if p.x >= 1753.0 and p.x <= 1887.0 and p.y >= 805.0 and p.y <= 930.0:
				continue
			if p.x >= 2128.0 and p.x <= 2262.0 and p.y >= 805.0 and p.y <= 930.0:
				continue
			# Dirt roads (hugging right up to the road edges!)
			if p.x >= 180.0 and p.x <= 2330.0 and p.y >= 738.0 and p.y <= 810.0:
				continue
			if p.x >= 682.0 and p.x <= 750.0 and p.y >= 674.0 and p.y <= 1542.0:
				continue
			if p.x >= 1918.0 and p.x <= 1990.0 and p.y >= 678.0 and p.y <= 1522.0:
				continue
			if p.x >= 682.0 and p.x <= 1990.0 and p.y >= 1278.0 and p.y <= 1342.0:
				continue
			if p.x >= 308.0 and p.x <= 458.0 and p.y >= 450.0 and p.y <= 514.0:
				continue
			if p.x >= 972.0 and p.x <= 1144.0 and p.y >= 450.0 and p.y <= 514.0:
				continue
			if p.x >= 682.0 and p.x <= 750.0 and p.y >= 188.0 and p.y <= 290.0:
				continue

			# Grow grass right around tree trunks without covering the trunk center
			var on_trunk: bool = false
			for tp: Vector2 in tree_spots:
				if p.distance_to(tp) < 20.0:
					on_trunk = true
					break
			if on_trunk:
				continue

			var f_list: Array = [{
				"off": Vector2(rng.randf_range(-6.0, 6.0), rng.randf_range(-3.0, 3.0)),
				"col_idx": rng.randi_range(0, 7),
				"rad": rng.randf_range(2.3, 3.1),
				"rot": rng.randf_range(0.0, TAU),
			}]

			tufts.append({
				"pos": p,
				"phase": rng.randf_range(0.0, TAU),
				"flower_roll": rng.randf(),
				"flowers": f_list,
			})
		gy_pos += step_y

	meadow_flora.call("setup", tufts, player)


func _build_farm_fence() -> void:
	if fence_img == null:
		return
	var tex_h: Texture2D = _make_fence_tile_tex(2, 1) # E+W
	var tex_v: Texture2D = _make_fence_tile_tex(5, 0) # N+S
	var tex_nw: Texture2D = _make_fence_tile_tex(6, 0) # E+S
	var tex_ne: Texture2D = _make_fence_tile_tex(4, 1) # S+W
	var tex_sw: Texture2D = _make_fence_tile_tex(3, 0) # N+E
	var tex_se: Texture2D = _make_fence_tile_tex(1, 1) # N+W

	var step: float = 32.0
	var x0: float = GRID_ORIGIN.x - 32.0
	var y0: float = GRID_ORIGIN.y - 32.0
	var cols: int = int(GRID_W * 2) + 2 # 18 segments (0..17)
	var rows: int = int(GRID_H * 2) + 2 # 14 segments (0..13)

	# Top & Bottom fences — open middle gap at cx = 8, 9 (64px wide)
	for cx in range(cols):
		var px: float = x0 + float(cx) * step
		if cx != 8 and cx != 9:
			var top_t: Texture2D = tex_h
			if cx == 0:
				top_t = tex_nw
			elif cx == cols - 1:
				top_t = tex_ne
			_add_fence_piece(top_t, Vector2(px, y0))

			var bot_t: Texture2D = tex_h
			if cx == 0:
				bot_t = tex_sw
			elif cx == cols - 1:
				bot_t = tex_se
			_add_fence_piece(bot_t, Vector2(px, y0 + float(rows - 1) * step))

	# Left & Right fences — open middle gap at ry = 6, 7 (64px tall)
	for ry in range(1, rows - 1):
		if ry == 6 or ry == 7:
			continue
		var py: float = y0 + float(ry) * step
		_add_fence_piece(tex_v, Vector2(x0, py))
		_add_fence_piece(tex_v, Vector2(x0 + float(cols - 1) * step, py))

	# Solid physics walls on all 4 sides leaving ONLY the 4 middle openings walkable!
	# Corners are EXACTLY flush (zero protruding lips so player slides smoothly past every corner).
	var bot_y: float = y0 + float(rows - 1) * step + 16.0   # 690
	var top_y: float = y0 + 16.0                             # 274
	var left_x: float = x0 + 16.0                            # 444
	var right_x: float = x0 + float(cols - 1) * step + 16.0  # 988

	# Top left & top right (flush x: 434..684 and 748..998, y: 264..284)
	_add_solid_box(Vector2(559.0, top_y), Vector2(250.0, 20.0))
	_add_solid_box(Vector2(873.0, top_y), Vector2(250.0, 20.0))
	# Bottom left & bottom right (flush x: 434..684 and 748..998, y: 680..700)
	_add_solid_box(Vector2(559.0, bot_y), Vector2(250.0, 20.0))
	_add_solid_box(Vector2(873.0, bot_y), Vector2(250.0, 20.0))
	# Left upper & lower (flush y: 264..450 and 514..700, x: 434..454)
	_add_solid_box(Vector2(left_x, 357.0), Vector2(20.0, 186.0))
	_add_solid_box(Vector2(left_x, 607.0), Vector2(20.0, 186.0))
	# Right upper & lower (flush y: 264..450 and 514..700, x: 978..998)
	_add_solid_box(Vector2(right_x, 357.0), Vector2(20.0, 186.0))
	_add_solid_box(Vector2(right_x, 607.0), Vector2(20.0, 186.0))


func _add_fence_piece(tex: Texture2D, pos: Vector2) -> void:
	if tex == null:
		return
	var s: Sprite2D = Sprite2D.new()
	s.texture = tex
	s.position = pos + Vector2(16, 16)
	s.scale = Vector2(2.0, 2.0)
	s.z_index = 4
	add_child(s)
	y_sort_nodes.append({"node": s, "foot_y": pos.y + 26.0})


func _update_y_sort() -> void:
	if player == null:
		return
	var py: float = player.position.y
	for entry: Dictionary in y_sort_nodes:
		var nd: Node2D = entry["node"] as Node2D
		var fy: float = float(entry["foot_y"])
		var target_z: int = 1 if py > fy else 4
		if nd.z_index != target_z:
			nd.z_index = target_z


func _apply_season_visuals(season: String) -> void:
	current_season = season
	var cfg: Dictionary = SEASON_TINTS.get(season, SEASON_TINTS["spring"]) as Dictionary
	if ground_homestead != null:
		ground_homestead.modulate = cfg["homestead"] as Color
	if ground_forest != null:
		ground_forest.modulate = cfg["forest"] as Color
	if ground_town != null:
		ground_town.modulate = cfg["town"] as Color
	if ground_quarry != null:
		ground_quarry.modulate = cfg["quarry"] as Color
	if ambient_mod != null:
		ambient_mod.color = cfg["ambient"] as Color
	if meadow_flora != null:
		meadow_flora.call("set_season", season)
	var oak_path: String = str(cfg["oak"])
	for oak: Area2D in seasonal_oaks:
		oak.call("set_seasonal_texture", oak_path)
	for k: String in tiles.keys():
		var t: Area2D = tiles[k] as Area2D
		t.call("set_current_season", season)


func _add_rect(pos: Vector2, sz: Vector2, col: Color) -> ColorRect:
	var r: ColorRect = ColorRect.new()
	r.position = pos
	r.size = sz
	r.color = col
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)
	return r


func _add_world_banner(txt: String, pos: Vector2) -> void:
	var l: Label = Label.new()
	l.text = txt
	l.position = pos
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", Color(1.0, 0.94, 0.72))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	l.z_index = 6
	add_child(l)


func _add_prop(path: String, pos: Vector2, scl: Vector2, hframes: int = 1) -> Sprite2D:
	var tex: Texture2D = _load_tex(path)
	if tex == null:
		return null
	var s: Sprite2D = Sprite2D.new()
	s.texture = tex
	s.position = pos
	s.scale = scl
	s.z_index = 4
	if hframes > 1:
		s.hframes = hframes
		s.frame = 0
	add_child(s)
	y_sort_nodes.append({"node": s, "foot_y": pos.y + 10.0})
	return s


func _add_solid_box(pos: Vector2, sz: Vector2) -> void:
	var sb: StaticBody2D = StaticBody2D.new()
	sb.position = pos
	var cs: CollisionShape2D = CollisionShape2D.new()
	var rs: RectangleShape2D = RectangleShape2D.new()
	rs.size = sz
	cs.shape = rs
	sb.add_child(cs)
	add_child(sb)


func _add_clickable_sprite(path: String, pos: Vector2, scl: Vector2, caption: String, cb: Callable, solid_sz: Vector2 = Vector2.ZERO, register_interact: bool = false, prompt_txt: String = "", interact_radius: float = 115.0, outline_px: float = 2.0, custom_tex: Texture2D = null, y_sort: bool = true) -> void:
	var holder: Node2D = Node2D.new()
	holder.position = pos
	holder.z_index = 1 if not y_sort else 4
	add_child(holder)

	var tex: Texture2D = custom_tex if custom_tex != null else _load_tex(path)
	var half: Vector2 = Vector2(70, 60)
	var sp: Sprite2D = null
	if tex != null:
		sp = Sprite2D.new()
		sp.texture = tex
		sp.scale = scl
		_attach_outline(sp, outline_px)
		holder.add_child(sp)
		half = tex.get_size() * scl * 0.5

	if y_sort:
		y_sort_nodes.append({"node": holder, "foot_y": pos.y + 22.0})

	if solid_sz.x > 0.0 and solid_sz.y > 0.0:
		_add_solid_box(pos + Vector2(0, 14), solid_sz)

	if register_interact:
		interactables.append({
			"pos": pos + Vector2(0, 20),
			"radius": interact_radius,
			"prompt": prompt_txt if prompt_txt != "" else caption,
			"action": cb,
			"node": null,
			"sprite": sp,
		})

	var btn: Button = Button.new()
	btn.flat = true
	btn.position = -half
	btn.size = half * 2.0
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.pressed.connect(func() -> void:
		if logged_in:
			cb.call()
	)
	holder.add_child(btn)

	var lbl: Label = Label.new()
	lbl.text = caption
	lbl.position = Vector2(-100, half.y - 4)
	lbl.size = Vector2(200, 22)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.82))
	lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	lbl.z_index = 6
	holder.add_child(lbl)


func _add_npc(role: String, pos: Vector2, caption: String, prompt_txt: String, cb: Callable) -> void:
	var holder: Node2D = Node2D.new()
	holder.position = pos
	holder.z_index = 4
	add_child(holder)
	y_sort_nodes.append({"node": holder, "foot_y": pos.y + 4.0})

	var sp: Sprite2D = Sprite2D.new()
	sp.texture = ArtTextures.make_npc_sheet(role)
	sp.hframes = 2
	sp.vframes = 1
	sp.frame = 0
	sp.scale = Vector2(1.45, 1.45)
	sp.offset = Vector2(0, -18)
	_attach_outline(sp, 1.5, Vector4(0.0, 0.0, 0.5, 1.0))
	holder.add_child(sp)
	npc_sprites.append(sp)

	var sb: StaticBody2D = StaticBody2D.new()
	sb.position = pos + Vector2(0, -2)
	var cs: CollisionShape2D = CollisionShape2D.new()
	var rs: RectangleShape2D = RectangleShape2D.new()
	rs.size = Vector2(26, 16)
	cs.shape = rs
	sb.add_child(cs)
	add_child(sb)

	var sort_entry: Dictionary = {"node": holder, "foot_y": pos.y + 4.0}
	y_sort_nodes.append(sort_entry)

	var interact_entry: Dictionary = {
		"pos": pos,
		"radius": 95.0,
		"prompt": prompt_txt,
		"action": cb,
		"node": holder,
		"sprite": sp,
	}
	interactables.append(interact_entry)

	npc_rng.randomize()
	wandering_npcs.append({
		"holder": holder,
		"sprite": sp,
		"body": sb,
		"sort": sort_entry,
		"interact": interact_entry,
		"target": pos,
		"bounds": Rect2(1545, 360, 815, 300),
		"speed": npc_rng.randf_range(38.0, 56.0),
		"wait": npc_rng.randf_range(0.6, 2.8),
		"walking": false,
		"bob_phase": npc_rng.randf_range(0.0, 6.28),
	})

	var lbl: Label = Label.new()
	lbl.text = caption
	lbl.position = Vector2(-68, 6)
	lbl.size = Vector2(136, 22)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.84))
	lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	lbl.z_index = 6
	holder.add_child(lbl)

	var btn: Button = Button.new()
	btn.flat = true
	btn.position = Vector2(-34, -56)
	btn.size = Vector2(68, 72)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.pressed.connect(func() -> void:
		if logged_in:
			Sound.play_sfx("click")
			cb.call()
	)
	holder.add_child(btn)


func _spawn_float_text(world_pos: Vector2, text: String, col: Color = Color(1.0, 0.96, 0.56)) -> void:
	var l: Label = Label.new()
	l.text = text
	l.position = world_pos + Vector2(-70, -14)
	l.size = Vector2(140, 24)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.z_index = 25
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.96))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position", l.position + Vector2(0, -42), 1.05).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(l, "modulate:a", 0.0, 1.05).set_delay(0.25)
	tw.chain().tween_callback(l.queue_free)


func _plot_center(gx: int, gy: int) -> Vector2:
	return GRID_ORIGIN + Vector2(float(gx) * TILE_SIZE + TILE_SIZE * 0.5, float(gy) * TILE_SIZE + TILE_SIZE * 0.35)


# ==================== HUD & UI ====================

func _build_ui() -> void:
	ui_layer = CanvasLayer.new()
	add_child(ui_layer)

	hud_root = Control.new()
	hud_root.size = Vector2(1280, 720)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(hud_root)

	# Top Bar (cleaner layout with EXP & Water progress bars + Travel dropdown)
	var top_bar: PanelContainer = PanelContainer.new()
	top_bar.size = Vector2(1280, 48)
	top_bar.add_theme_stylebox_override("panel", _wood_style(Color(0.21, 0.14, 0.09, 0.96)))
	hud_root.add_child(top_bar)

	var th: HBoxContainer = HBoxContainer.new()
	th.add_theme_constant_override("separation", 8)
	top_bar.add_child(th)

	lbl_player = _hud_lbl("-")
	th.add_child(lbl_player)

	exp_bar = _make_hud_bar(Color(0.45, 0.85, 0.42), 68.0)
	th.add_child(exp_bar)

	lbl_coins = _hud_lbl("0g")
	lbl_coins.add_theme_color_override("font_color", Color(1.0, 0.88, 0.35))
	th.add_child(lbl_coins)

	lbl_water = _hud_lbl("W:0/20")
	th.add_child(lbl_water)

	water_bar = _make_hud_bar(Color(0.28, 0.72, 0.98), 64.0)
	th.add_child(water_bar)

	lbl_storage = _hud_lbl("Bag:0/60")
	th.add_child(lbl_storage)

	lbl_season = _hud_lbl("SPR D1")
	th.add_child(lbl_season)
	th.add_child(_btn("Next Season", func() -> void: _next_season()))

	lbl_zone = _hud_lbl("[Homestead]")
	th.add_child(lbl_zone)

	var spc: Control = Control.new()
	spc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	th.add_child(spc)

	# Compact Travel dropdown instead of 4 separate buttons
	travel_opt = OptionButton.new()
	travel_opt.fit_to_longest_item = false
	travel_opt.custom_minimum_size = Vector2(88, 26)
	travel_opt.add_item("Travel...")
	travel_opt.add_item("Homestead")
	travel_opt.add_item("Forest")
	travel_opt.add_item("Quarry")
	travel_opt.add_item("Town")
	travel_opt.item_selected.connect(_on_travel_selected)
	th.add_child(travel_opt)

	th.add_child(_btn("Build", func() -> void: Sound.play_sfx("click"); _open_buildings_panel()))
	th.add_child(_btn("Craft", func() -> void: Sound.play_sfx("click"); _open_crafter_panel()))
	th.add_child(_btn("Quests", func() -> void: Sound.play_sfx("click"); _open_quests_panel()))
	th.add_child(_btn("Bag", func() -> void: Sound.play_sfx("click"); _open_inventory_panel()))
	th.add_child(_btn("SQL", func() -> void: Sound.play_sfx("click"); _open_sql_panel()))

	btn_mute = _btn("Audio", func() -> void: Sound.play_sfx("click"); _open_audio_panel())
	th.add_child(btn_mute)

	th.add_child(_btn("Save", func() -> void: _save_state()))
	th.add_child(_btn("Quit", func() -> void: _logout()))

	# Plot Action Bar (bottom-center above hotbar, shown only inside Homestead)
	plot_bar = PanelContainer.new()
	plot_bar.position = Vector2(165, 588)
	plot_bar.size = Vector2(950, 44)
	plot_bar.add_theme_stylebox_override("panel", _wood_style(Color(0.21, 0.14, 0.09, 0.94)))
	hud_root.add_child(plot_bar)

	var ph: HBoxContainer = HBoxContainer.new()
	ph.add_theme_constant_override("separation", 6)
	ph.alignment = BoxContainer.ALIGNMENT_CENTER
	plot_bar.add_child(ph)

	lbl_plot_info = _hud_lbl("Plot (2,1)")
	ph.add_child(lbl_plot_info)
	ph.add_child(_btn("Unlock", func() -> void: _farm_unlock()))

	seed_option = OptionButton.new()
	seed_option.custom_minimum_size = Vector2(138, 28)
	ph.add_child(seed_option)

	ph.add_child(_btn("Plant", func() -> void: _farm_plant()))
	ph.add_child(_btn("Water", func() -> void: _farm_water()))
	ph.add_child(_btn("Fertilize", func() -> void: _farm_fertilize()))
	ph.add_child(_btn("Harvest", func() -> void: _farm_harvest()))
	ph.add_child(_btn("Build Here", func() -> void: Sound.play_sfx("click"); _open_buildings_panel()))

	# Active Quest Tracker Badge (top-right corner)
	quest_badge_btn = Button.new()
	quest_badge_btn.position = Vector2(1020, 56)
	quest_badge_btn.size = Vector2(246, 30)
	quest_badge_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	quest_badge_btn.add_theme_font_size_override("font_size", 11)
	quest_badge_btn.add_theme_stylebox_override("normal", _wood_style(Color(0.18, 0.13, 0.08, 0.88)))
	quest_badge_btn.add_theme_stylebox_override("hover", _wood_style(Color(0.28, 0.19, 0.11, 0.95)))
	quest_badge_btn.text = "Quest: Loading..."
	quest_badge_btn.pressed.connect(func() -> void:
		Sound.play_sfx("click")
		_open_quests_panel()
	)
	hud_root.add_child(quest_badge_btn)

	# Compact Corner Minimap (below quest tracker)
	minimap_panel = PanelContainer.new()
	minimap_panel.position = Vector2(1110, 92)
	minimap_panel.size = Vector2(156, 102)
	minimap_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap_panel.add_theme_stylebox_override("panel", _wood_style(Color(0.14, 0.10, 0.07, 0.90)))
	hud_root.add_child(minimap_panel)

	var map_area: Control = Control.new()
	map_area.custom_minimum_size = Vector2(140, 86)
	map_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap_panel.add_child(map_area)
	_build_minimap_contents(map_area)

	# Nearby Interact Prompt
	lbl_prompt = Label.new()
	lbl_prompt.position = Vector2(280, 520)
	lbl_prompt.size = Vector2(720, 28)
	lbl_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_prompt.add_theme_font_size_override("font_size", 15)
	lbl_prompt.add_theme_color_override("font_color", Color(0.62, 1.0, 0.65))
	lbl_prompt.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.98))
	hud_root.add_child(lbl_prompt)

	# Toast Notification
	lbl_toast = Label.new()
	lbl_toast.position = Vector2(200, 554)
	lbl_toast.size = Vector2(880, 26)
	lbl_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_toast.add_theme_font_size_override("font_size", 14)
	lbl_toast.add_theme_color_override("font_color", Color(1.0, 0.92, 0.48))
	lbl_toast.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	hud_root.add_child(lbl_toast)

	# Bottom Full Clickable Hotbar (2 pages x 12 slots = all 24 inventory slots!)
	var hb_panel: PanelContainer = PanelContainer.new()
	hb_panel.position = Vector2(100, 640)
	hb_panel.size = Vector2(1080, 72)
	hb_panel.add_theme_stylebox_override("panel", _wood_style(Color(0.18, 0.12, 0.08, 0.95)))
	hud_root.add_child(hb_panel)

	var hb_row: HBoxContainer = HBoxContainer.new()
	hb_row.add_theme_constant_override("separation", 6)
	hb_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hb_panel.add_child(hb_row)

	hb_row.add_child(_btn("<", func() -> void:
		Sound.play_sfx("click")
		hotbar_page = 0 if hotbar_page > 0 else 1
		_refresh_hotbar()
	))

	hotbar_box = HBoxContainer.new()
	hotbar_box.add_theme_constant_override("separation", 5)
	hotbar_box.alignment = BoxContainer.ALIGNMENT_CENTER
	hotbar_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb_row.add_child(hotbar_box)

	lbl_hb_page = _hud_lbl("1/2")
	hb_row.add_child(lbl_hb_page)
	hb_row.add_child(_btn(">", func() -> void:
		Sound.play_sfx("click")
		hotbar_page = 1 if hotbar_page == 0 else 0
		_refresh_hotbar()
	))

	# Modal Panel
	modal_panel = PanelContainer.new()
	modal_panel.position = Vector2(145, 62)
	modal_panel.size = Vector2(990, 520)
	modal_panel.visible = false
	modal_panel.add_theme_stylebox_override("panel", _wood_style(Color(0.16, 0.12, 0.08, 0.98)))
	ui_layer.add_child(modal_panel)

	var mv: VBoxContainer = VBoxContainer.new()
	mv.add_theme_constant_override("separation", 8)
	modal_panel.add_child(mv)

	var hdr: HBoxContainer = HBoxContainer.new()
	mv.add_child(hdr)

	modal_title = Label.new()
	modal_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_title.add_theme_font_size_override("font_size", 18)
	modal_title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.54))
	hdr.add_child(modal_title)
	hdr.add_child(_btn("Close", func() -> void: Sound.play_sfx("click"); _close_modal()))

	var sc: ScrollContainer = ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mv.add_child(sc)

	modal_body = VBoxContainer.new()
	modal_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_body.add_theme_constant_override("separation", 8)
	sc.add_child(modal_body)

	_build_login_overlay()


func _make_hud_bar(fill_col: Color, width: float) -> ProgressBar:
	var pb: ProgressBar = ProgressBar.new()
	pb.custom_minimum_size = Vector2(width, 14)
	pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pb.max_value = 100.0
	pb.value = 0.0
	pb.show_percentage = false
	var bg: StyleBoxFlat = StyleBoxFlat.new()
	bg.bg_color = Color(0.10, 0.07, 0.05, 0.95)
	bg.corner_radius_top_left = 3
	bg.corner_radius_top_right = 3
	bg.corner_radius_bottom_left = 3
	bg.corner_radius_bottom_right = 3
	var fg: StyleBoxFlat = StyleBoxFlat.new()
	fg.bg_color = fill_col
	fg.corner_radius_top_left = 3
	fg.corner_radius_top_right = 3
	fg.corner_radius_bottom_left = 3
	fg.corner_radius_bottom_right = 3
	pb.add_theme_stylebox_override("background", bg)
	pb.add_theme_stylebox_override("fill", fg)
	return pb


func _build_login_overlay() -> void:
	login_overlay = PanelContainer.new()
	login_overlay.position = Vector2(350, 105)
	login_overlay.size = Vector2(580, 505)
	login_overlay.add_theme_stylebox_override("panel", _wood_style(Color(0.16, 0.12, 0.08, 0.98)))
	ui_layer.add_child(login_overlay)

	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	login_overlay.add_child(v)

	var t: Label = Label.new()
	t.text = "SqlFarm v2"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 24)
	t.add_theme_color_override("font_color", Color(1.0, 0.88, 0.52))
	v.add_child(t)

	var sub: Label = Label.new()
	sub.text = "Sunnybrook Homestead • Whispering Forest • Stone Quarry • Riverbrook Town"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 11)
	v.add_child(sub)

	login_user = LineEdit.new()
	login_user.placeholder_text = "Username (min 2 chars)"
	v.add_child(login_user)

	login_pass = LineEdit.new()
	login_pass.placeholder_text = "Password (min 2 chars)"
	login_pass.secret = true
	v.add_child(login_pass)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 18)

	var btn_login: Button = _btn("Login", func() -> void: _do_login())
	btn_login.custom_minimum_size = Vector2(210, 48)
	btn_login.add_theme_font_size_override("font_size", 18)
	btn_login.add_theme_stylebox_override("normal", _wood_style(Color(0.32, 0.48, 0.24, 0.98)))
	btn_login.add_theme_stylebox_override("hover", _wood_style(Color(0.40, 0.58, 0.30, 1.0)))
	hb.add_child(btn_login)

	var btn_create: Button = _btn("Create Account", func() -> void: _do_register())
	btn_create.custom_minimum_size = Vector2(230, 48)
	btn_create.add_theme_font_size_override("font_size", 18)
	btn_create.add_theme_stylebox_override("normal", _wood_style(Color(0.36, 0.28, 0.18, 0.98)))
	btn_create.add_theme_stylebox_override("hover", _wood_style(Color(0.46, 0.36, 0.24, 1.0)))
	hb.add_child(btn_create)
	v.add_child(hb)

	login_status = Label.new()
	login_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	login_status.autowrap_mode = TextServer.AUTOWRAP_WORD
	login_status.add_theme_color_override("font_color", Color(1.0, 0.72, 0.5))
	v.add_child(login_status)

	v.add_child(_text_lbl("Saved Farmers:"))
	var sc: ScrollContainer = ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sc)

	login_accounts_box = VBoxContainer.new()
	login_accounts_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(login_accounts_box)


# ==================== ZONE, AUDIO & AUTH ====================

func _toggle_audio() -> void:
	var muted: bool = Sound.toggle_mute()
	if btn_mute != null:
		btn_mute.text = "Muted" if muted else "Audio"
	_toast("All audio muted" if muted else "All audio enabled")


func _open_audio_panel() -> void:
	_open_modal("Audio Settings")
	modal_body.add_child(_text_lbl("Choose which sounds you want enabled:"))

	var toggle_music_cb: Callable = func() -> void:
		Sound.toggle_music()
		Sound.play_sfx("click")
		_open_audio_panel()

	var toggle_steps_cb: Callable = func() -> void:
		Sound.toggle_steps()
		Sound.play_sfx("click")
		_open_audio_panel()

	var toggle_all_cb: Callable = func() -> void:
		var m: bool = Sound.toggle_mute()
		if btn_mute != null:
			btn_mute.text = "Muted" if m else "Audio"
		_open_audio_panel()

	var options: Array[Dictionary] = [
		{
			"title": "Music",
			"desc": "Cozy background soundtrack",
			"is_on": not bool(Sound.get("music_muted")),
			"toggle": toggle_music_cb,
		},
		{
			"title": "Walking Sound",
			"desc": "Soft footsteps on grass, dirt, sand & cobblestone",
			"is_on": not bool(Sound.get("steps_muted")) and not bool(Sound.get("sfx_muted")),
			"toggle": toggle_steps_cb,
		},
		{
			"title": "Everything",
			"desc": "Master switch for music, footsteps & all sound effects",
			"is_on": not Sound.is_muted(),
			"toggle": toggle_all_cb,
		},
	]

	for opt: Dictionary in options:
		var card: PanelContainer = PanelContainer.new()
		var is_on: bool = bool(opt["is_on"])
		card.add_theme_stylebox_override("panel", _wood_style(Color(0.22, 0.17, 0.11, 0.96)))
		modal_body.add_child(card)

		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)

		var info_v: VBoxContainer = VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var title_l: Label = Label.new()
		title_l.text = str(opt["title"])
		title_l.add_theme_font_size_override("font_size", 16)
		title_l.add_theme_color_override("font_color", Color(1.0, 0.92, 0.68))
		info_v.add_child(title_l)
		var desc_l: Label = Label.new()
		desc_l.text = str(opt["desc"])
		desc_l.add_theme_font_size_override("font_size", 11)
		desc_l.add_theme_color_override("font_color", Color(0.86, 0.82, 0.74))
		info_v.add_child(desc_l)
		row.add_child(info_v)

		var tbtn: Button = Button.new()
		tbtn.text = "ON" if is_on else "OFF"
		tbtn.custom_minimum_size = Vector2(110, 40)
		tbtn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tbtn.add_theme_font_size_override("font_size", 15)
		tbtn.add_theme_stylebox_override("normal", _wood_style(Color(0.26, 0.50, 0.24, 0.98) if is_on else Color(0.46, 0.20, 0.18, 0.98)))
		tbtn.add_theme_stylebox_override("hover", _wood_style(Color(0.32, 0.60, 0.30, 1.0) if is_on else Color(0.56, 0.26, 0.22, 1.0)))
		tbtn.pressed.connect(opt["toggle"] as Callable)
		row.add_child(tbtn)


func _build_minimap_contents(map_area: Control) -> void:
	var sx: float = 140.0 / WORLD_W
	var sy: float = 86.0 / WORLD_H
	var zones: Array[Dictionary] = [
		{"r": Rect2(0, 0, 1350, 1020), "c": Color(0.39, 0.62, 0.28)},
		{"r": Rect2(0, 1020, 1350, 680), "c": Color(0.25, 0.45, 0.20)},
		{"r": Rect2(1350, 1020, 1250, 680), "c": Color(0.55, 0.53, 0.49)},
		{"r": Rect2(1350, 0, 1250, 1020), "c": Color(0.45, 0.65, 0.34)},
		{"r": Rect2(1500, 320, 920, 380), "c": Color(0.72, 0.68, 0.62)},
		{"r": Rect2(180, 740, 2150, 68), "c": Color(0.72, 0.58, 0.38)},
		{"r": Rect2(684, 676, 64, 864), "c": Color(0.72, 0.58, 0.38)},
		{"r": Rect2(1920, 680, 68, 840), "c": Color(0.72, 0.58, 0.38)},
		{"r": Rect2(460, 290, 512, 384), "c": Color(0.52, 0.36, 0.20)},
		{"r": Rect2(165, 505, 140, 110), "c": Color(0.28, 0.64, 0.90)},
	]
	for z: Dictionary in zones:
		var rr: Rect2 = z["r"] as Rect2
		var cr: ColorRect = ColorRect.new()
		cr.position = Vector2(rr.position.x * sx, rr.position.y * sy)
		cr.size = Vector2(maxf(2.0, rr.size.x * sx), maxf(2.0, rr.size.y * sy))
		cr.color = z["c"] as Color
		cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		map_area.add_child(cr)

	minimap_player_dot = ColorRect.new()
	minimap_player_dot.size = Vector2(6, 6)
	minimap_player_dot.color = Color(1.0, 0.94, 0.16, 1.0)
	minimap_player_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_area.add_child(minimap_player_dot)


func _update_quarry_footprints() -> void:
	if player == null:
		return
	var cur: Vector2 = player.position
	if last_fp_pos == Vector2.ZERO:
		last_fp_pos = cur
		return
	var moved: float = cur.distance_to(last_fp_pos)
	if moved > 120.0:
		# Player teleported via Travel dropdown — reset step distance
		last_fp_pos = cur
		fp_dist_accum = 0.0
		return
	if moved > 0.5:
		fp_dist_accum += moved
		var step_dir: Vector2 = (cur - last_fp_pos).normalized()
		last_fp_pos = cur
		if fp_dist_accum >= 18.0:
			fp_dist_accum = 0.0
			if _is_on_quarry_gray(cur):
				_spawn_footprint(cur, step_dir)


func _update_footsteps() -> void:
	if player == null:
		return
	var cur: Vector2 = player.position
	if last_step_pos == Vector2.ZERO:
		last_step_pos = cur
		return
	var moved: float = cur.distance_to(last_step_pos)
	if moved > 120.0:
		last_step_pos = cur
		step_dist_accum = 0.0
		return
	if moved > 0.4:
		step_dist_accum += moved
		last_step_pos = cur
		if step_dist_accum >= 56.0:
			step_dist_accum = 0.0
			Sound.play_step(_surface_at(cur))


func _surface_at(p: Vector2) -> String:
	# Town cobblestone central plaza
	if p.x >= 1500.0 and p.x <= 2420.0 and p.y >= 320.0 and p.y <= 700.0:
		return "stone"
	# Stone Quarry gray gravel (distinct dry sandy crunch)
	if _is_on_quarry_gray(p):
		return "sand"
	# 8x6 farm grid soil
	if p.x >= 460.0 and p.x <= 972.0 and p.y >= 290.0 and p.y <= 674.0:
		return "dirt"
	# Connecting dirt roads & gate paths
	if p.x >= 180.0 and p.x <= 2330.0 and p.y >= 740.0 and p.y <= 808.0:
		return "dirt"
	if p.x >= 684.0 and p.x <= 748.0 and p.y >= 676.0 and p.y <= 1540.0:
		return "dirt"
	if p.x >= 1920.0 and p.x <= 1988.0 and p.y >= 680.0 and p.y <= 1520.0:
		return "dirt"
	if p.x >= 684.0 and p.x <= 1988.0 and p.y >= 1280.0 and p.y <= 1340.0:
		return "dirt"
	if p.x >= 310.0 and p.x <= 458.0 and p.y >= 452.0 and p.y <= 512.0:
		return "dirt"
	if p.x >= 972.0 and p.x <= 1142.0 and p.y >= 452.0 and p.y <= 512.0:
		return "dirt"
	if p.x >= 684.0 and p.x <= 748.0 and p.y >= 190.0 and p.y <= 288.0:
		return "dirt"
	# Homestead lawn, Whispering Forest & Town meadow
	return "grass"


func _is_on_quarry_gray(p: Vector2) -> bool:
	if p.x < 1352.0 or p.y < 1022.0:
		return false
	# Exclude the dirt roads cutting through the Quarry
	if p.x >= 1918.0 and p.x <= 1990.0 and p.y <= 1522.0:
		return false
	if p.x <= 1990.0 and p.y >= 1278.0 and p.y <= 1342.0:
		return false
	return true


func _spawn_footprint(world_pos: Vector2, move_dir: Vector2) -> void:
	var side_vec: Vector2 = Vector2(-move_dir.y, move_dir.x)
	var foot_offset: Vector2 = side_vec * (5.0 if fp_left_next else -5.0)
	fp_left_next = not fp_left_next

	var holder: Node2D = Node2D.new()
	holder.position = world_pos + foot_offset
	holder.rotation = move_dir.angle()
	holder.z_index = 0

	# Heel + toe boot imprint in soft dark quarry dust
	var sole: ColorRect = ColorRect.new()
	sole.position = Vector2(-4.0, -2.5)
	sole.size = Vector2(5.5, 4.8)
	sole.color = Color(0.28, 0.26, 0.24, 0.52)
	sole.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(sole)

	var heel: ColorRect = ColorRect.new()
	heel.position = Vector2(-8.0, -2.0)
	heel.size = Vector2(3.0, 3.8)
	heel.color = Color(0.28, 0.26, 0.24, 0.44)
	heel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(heel)

	add_child(holder)

	var tw: Tween = create_tween()
	tw.tween_property(holder, "modulate:a", 0.0, 2.0)
	tw.tween_callback(holder.queue_free)


func _update_minimap() -> void:
	if minimap_player_dot == null or player == null:
		return
	var sx: float = 140.0 / WORLD_W
	var sy: float = 86.0 / WORLD_H
	minimap_player_dot.position = Vector2(player.position.x * sx - 3.0, player.position.y * sy - 3.0)


func _update_quest_badge() -> void:
	if quest_badge_btn == null:
		return
	var quests: Array = state.get("quests", []) as Array
	for qv: Variant in quests:
		var q: Dictionary = qv as Dictionary
		if int(q.get("Claimed", 0)) == 0 and int(q.get("Completed", 0)) == 1:
			quest_badge_btn.text = "Ready: %s (Claim!)" % str(q.get("Title", "Quest"))
			quest_badge_btn.add_theme_color_override("font_color", Color(0.62, 1.0, 0.56))
			return
	for qv2: Variant in quests:
		var q2: Dictionary = qv2 as Dictionary
		if int(q2.get("Claimed", 0)) == 0:
			quest_badge_btn.text = "%s (%s/%s)" % [str(q2.get("Title", "Quest")), int(q2.get("Current_Qty", 0)), int(q2.get("Target_Qty", 1))]
			quest_badge_btn.add_theme_color_override("font_color", Color(1.0, 0.94, 0.72))
			return
	quest_badge_btn.text = "All Quests Complete!"
	quest_badge_btn.add_theme_color_override("font_color", Color(0.75, 0.95, 1.0))


func _on_travel_selected(idx: int) -> void:
	if idx <= 0:
		return
	match idx:
		1:
			_go_to(Vector2(716, 740))
		2:
			_go_to(Vector2(650, 1280))
		3:
			_go_to(Vector2(1950, 1280))
		4:
			_go_to(Vector2(1960, 620))
	travel_opt.select(0)


func _go_to(pos: Vector2) -> void:
	Sound.play_sfx("click")
	player.position = pos
	_update_y_sort()
	_toast("Arrived at %s" % _zone_name_at(pos))


func _zone_name_at(pos: Vector2) -> String:
	if pos.x < 1350.0 and pos.y < 1020.0:
		return "Homestead"
	elif pos.x < 1350.0 and pos.y >= 1020.0:
		return "Forest"
	elif pos.x >= 1350.0 and pos.y < 1020.0:
		return "Town"
	return "Quarry"


func _update_zone_label() -> void:
	var z: String = _zone_name_at(player.position)
	if lbl_zone != null:
		lbl_zone.text = "[%s]" % z
	if plot_bar != null:
		plot_bar.visible = logged_in and (z == "Homestead")


func _update_wandering_npcs(delta: float) -> void:
	for entry: Dictionary in wandering_npcs:
		var holder: Node2D = entry["holder"] as Node2D
		var sp: Sprite2D = entry["sprite"] as Sprite2D
		var sb: StaticBody2D = entry["body"] as StaticBody2D
		var sort_e: Dictionary = entry["sort"] as Dictionary
		var inter_e: Dictionary = entry["interact"] as Dictionary
		var bounds: Rect2 = entry["bounds"] as Rect2
		if modal_panel.visible:
			sp.offset = Vector2(0, -18)
			continue
		var walking: bool = bool(entry["walking"])
		if walking:
			var target: Vector2 = entry["target"] as Vector2
			var diff: Vector2 = target - holder.position
			if diff.length() < 6.0:
				entry["walking"] = false
				entry["wait"] = npc_rng.randf_range(1.6, 4.2)
				sp.offset = Vector2(0, -18)
			else:
				var dir: Vector2 = diff.normalized()
				var spd: float = float(entry["speed"])
				var nxt: Vector2 = holder.position + dir * spd * delta
				# Keep clear of the central fountain
				if nxt.distance_to(Vector2(1960, 515)) < 78.0:
					entry["walking"] = false
					entry["wait"] = 0.8
				else:
					nxt.x = clampf(nxt.x, bounds.position.x, bounds.end.x)
					nxt.y = clampf(nxt.y, bounds.position.y, bounds.end.y)
					holder.position = nxt
					sb.position = nxt + Vector2(0, -2)
					sort_e["foot_y"] = nxt.y + 4.0
					inter_e["pos"] = nxt
					if absf(dir.x) > 0.15:
						sp.flip_h = dir.x < 0.0
					var phase: float = float(entry["bob_phase"]) + delta * 11.0
					entry["bob_phase"] = phase
					sp.offset = Vector2(0, -18.0 - absf(sin(phase)) * 3.5)
		else:
			var wt: float = float(entry["wait"]) - delta
			entry["wait"] = wt
			sp.offset = Vector2(0, -18)
			if wt <= 0.0:
				entry["target"] = Vector2(
					npc_rng.randf_range(bounds.position.x, bounds.end.x),
					npc_rng.randf_range(bounds.position.y, bounds.end.y)
				)
				entry["walking"] = true


func _update_nearby_interactable() -> void:
	if modal_panel.visible or lbl_prompt == null:
		active_interactable = {}
		if lbl_prompt != null:
			lbl_prompt.text = ""
		if active_outline_sprite != null:
			_set_sprite_outline(active_outline_sprite, false)
			active_outline_sprite = null
		return
	var best_dist: float = 999999.0
	var best: Dictionary = {}
	for entry: Dictionary in interactables:
		var n: Variant = entry.get("node", null)
		if n != null and (n as Node).has_method("harvest") and bool(n.get("is_depleted")):
			continue
		var d: float = player.position.distance_to(entry["pos"] as Vector2)
		var rad: float = float(entry["radius"])
		if d <= rad and d < best_dist:
			best_dist = d
			best = entry
	active_interactable = best
	var new_sp: Sprite2D = best.get("sprite", null) as Sprite2D if not best.is_empty() else null
	if new_sp != active_outline_sprite:
		if active_outline_sprite != null:
			_set_sprite_outline(active_outline_sprite, false)
		active_outline_sprite = new_sp
		if active_outline_sprite != null:
			_set_sprite_outline(active_outline_sprite, true)
	if best.is_empty():
		lbl_prompt.text = ""
	else:
		lbl_prompt.text = "[ENTER] %s" % str(best["prompt"])


func _show_login() -> void:
	logged_in = false
	player.set("can_move", false)
	hud_root.visible = false
	modal_panel.visible = false
	login_overlay.visible = true


func _refresh_accounts() -> void:
	Api.get_json("/players", func(ok: bool, data: Variant, _c: int) -> void:
		_clear(login_accounts_box)
		var d: Dictionary = data as Dictionary
		if not ok:
			login_status.text = str(d.get("detail", "Backend offline"))
			return
		var arr: Array = d.get("players", []) as Array
		if arr.is_empty():
			login_accounts_box.add_child(_text_lbl("(No farmers yet — create one above!)"))
			return
		for p_v: Variant in arr:
			var p: Dictionary = p_v as Dictionary
			var uname: String = str(p.get("PlayerName", ""))
			var b: Button = Button.new()
			b.text = "%s | Lv%s | %sg | %s" % [uname, p.get("Level", 1), p.get("Coins", 0), str(p.get("Current_Season", "spring")).capitalize()]
			b.pressed.connect(func() -> void:
				Sound.play_sfx("click")
				login_user.text = uname
			)
			login_accounts_box.add_child(b)
	)


func _do_login() -> void:
	var u: String = login_user.text.strip_edges()
	var pw: String = login_pass.text
	if u.length() < 2 or pw.length() < 2:
		login_status.text = "Enter username and password."
		Sound.play_sfx("error")
		return
	Api.post_json("/auth/login", {"username": u, "password": pw}, func(ok: bool, data: Variant, _c: int) -> void:
		var d: Dictionary = data as Dictionary
		if not ok:
			login_status.text = str(d.get("detail", "Login failed"))
			Sound.play_sfx("error")
			return
		Sound.play_sfx("harvest")
		Api.token = str(d["token"])
		_apply_state(d["state"] as Dictionary, true)
		logged_in = true
		player.set("can_move", true)
		login_overlay.visible = false
		hud_root.visible = true
		_toast("Welcome back, %s! Click tiles directly to farm, or use WASD/Arrows to explore." % u)
	)


func _do_register() -> void:
	var u: String = login_user.text.strip_edges()
	var pw: String = login_pass.text
	if u.length() < 2 or pw.length() < 2:
		login_status.text = "Enter username and password."
		Sound.play_sfx("error")
		return
	Api.post_json("/auth/register", {"username": u, "password": pw}, func(ok: bool, data: Variant, _c: int) -> void:
		var d: Dictionary = data as Dictionary
		if not ok:
			login_status.text = str(d.get("detail", "Register failed"))
			Sound.play_sfx("error")
			return
		Sound.play_sfx("season")
		Api.token = str(d["token"])
		_apply_state(d["state"] as Dictionary, true)
		logged_in = true
		player.set("can_move", true)
		login_overlay.visible = false
		hud_root.visible = true
		_toast("Welcome to Sunnybrook Homestead, %s! Click an empty tile to plant your first seed." % u)
	)


func _logout() -> void:
	Sound.play_sfx("click")
	_save_state(func() -> void:
		Api.post_json("/auth/logout", {}, func(_ok: bool, _d: Variant, _c: int) -> void:
			Api.token = ""
			state = {}
			_show_login()
			_refresh_accounts()
		)
	)


# ==================== STATE SYNC ====================

func _sync_state() -> void:
	sync_in_flight = true
	Api.get_json("/state", func(ok: bool, data: Variant, _c: int) -> void:
		sync_in_flight = false
		if ok:
			_apply_state(data as Dictionary, false)
	)


func _save_state(after: Callable = Callable()) -> void:
	Api.post_json("/state/save", {"pos_x": player.position.x, "pos_y": player.position.y}, func(ok: bool, data: Variant, _c: int) -> void:
		var d: Dictionary = data as Dictionary
		if ok:
			Sound.play_sfx("coin")
			_apply_state(d["state"] as Dictionary, false)
			_spawn_float_text(player.position + Vector2(0, -34), "Game Saved!", Color(0.65, 1.0, 0.72))
			_toast(str(d.get("message", "Saved!")))
		else:
			Sound.play_sfx("error")
			_toast(str(d.get("detail", "Save failed")))
		if after.is_valid():
			after.call()
	)


func _next_season() -> void:
	Api.post_json("/state/next-season", {}, func(ok: bool, data: Variant, _c: int) -> void:
		var d: Dictionary = data as Dictionary
		_toast(str(d.get("message", d.get("detail", ""))))
		if ok:
			Sound.play_sfx("season")
			_apply_state(d["state"] as Dictionary, false)
			_spawn_float_text(player.position + Vector2(0, -40), "Season: %s" % current_season.capitalize(), Color(1.0, 0.90, 0.55))
		else:
			Sound.play_sfx("error")
	)


func _apply_state(new_state: Dictionary, move_player: bool) -> void:
	state = new_state
	var p: Dictionary = state.get("player", {}) as Dictionary
	if p.is_empty():
		return

	if move_player:
		var px: float = float(p.get("Pos_x", 716.0))
		var py: float = float(p.get("Pos_y", 740.0))
		player.position = Vector2(clampf(px, 40.0, WORLD_W - 40.0), clampf(py, 60.0, WORLD_H - 40.0))
		_update_y_sort()

	var exp_val: int = int(p.get("EXP", 0))
	var lvl: int = int(p.get("Level", 1))
	var exp_in_lvl: int = exp_val % 100
	lbl_player.text = "%s Lv%d" % [p.get("PlayerName", "-"), lvl]
	exp_bar.value = float(exp_in_lvl)
	exp_bar.tooltip_text = "EXP: %d / 100 to next level" % exp_in_lvl

	var water_cur: int = int(p.get("Water_Reserve", 0))
	var water_cap: int = maxi(20, int(p.get("Water_Cap", 20)))
	lbl_coins.text = "%sg" % str(p.get("Coins", 0))
	lbl_water.text = "Water %d/%d" % [water_cur, water_cap]
	water_bar.max_value = float(water_cap)
	water_bar.value = float(water_cur)

	lbl_storage.text = "Bag %s/%s" % [p.get("Storage_Used", 0), p.get("Storage_Cap", 60)]
	var sea: String = str(p.get("Current_Season", "spring"))
	lbl_season.text = "%s D%s" % [sea.substr(0, 3).to_upper(), p.get("Day_Number", 1)]
	if sea != current_season:
		_apply_season_visuals(sea)

	var house_lvl: int = 1
	for bv: Variant in state.get("builds", []) as Array:
		var bd: Dictionary = bv as Dictionary
		if str(bd.get("BuildingName", "")) == "House":
			house_lvl = int(bd.get("B_Level", 1))
	var unlock_cost: int = maxi(20, 35 - (house_lvl - 1) * 5)

	var plots_arr: Array = state.get("plots", []) as Array
	for pd_v: Variant in plots_arr:
		var pd: Dictionary = pd_v as Dictionary
		var key: String = "%d,%d" % [int(pd["Pos_x"]), int(pd["Pos_y"])]
		if tiles.has(key):
			var tile: Area2D = tiles[key] as Area2D
			tile.set("unlock_cost", unlock_cost)
			tile.call("set_current_season", sea)
			tile.call("update_from_db", pd)

	_update_plot_label()
	_refresh_seed_dropdown()
	_refresh_hotbar()
	_update_quest_badge()


func _update_plot_label() -> void:
	var key: String = "%d,%d" % [selected_plot.x, selected_plot.y]
	if not tiles.has(key):
		return
	var tile: Area2D = tiles[key] as Area2D
	var pd: Dictionary = tile.get("data") as Dictionary
	var soil: String = str(pd.get("Type", "normal")).capitalize()
	var nut: int = int(pd.get("Nutrient_PCT", 100))
	var wat: int = int(pd.get("Water_PCT", 0))
	lbl_plot_info.text = "(%d,%d) %s | N:%d%% W:%d%%" % [selected_plot.x, selected_plot.y, soil, nut, wat]


func _refresh_seed_dropdown() -> void:
	var prev: String = ""
	if seed_option.selected >= 0:
		var mv: Variant = seed_option.get_item_metadata(seed_option.selected)
		prev = str(mv) if mv != null else ""
	seed_option.clear()
	var idx: int = 0
	var restore: int = 0
	var inv_arr: Array = state.get("inventory", []) as Array
	for it_v: Variant in inv_arr:
		var it: Dictionary = it_v as Dictionary
		if str(it.get("Category", "")) == "seed":
			var rn: String = str(it["ResourceName"])
			seed_option.add_item("%s (%s)" % [rn.replace("seeds_", "").capitalize(), it["Quantity"]])
			seed_option.set_item_metadata(idx, rn)
			if rn == prev or rn == selected_hotbar_item:
				restore = idx
			idx += 1
	if idx == 0:
		seed_option.add_item("(no seeds)")
		seed_option.set_item_metadata(0, "")
	else:
		seed_option.select(restore)


func _select_seed_by_name(seed_name: String) -> void:
	for i in range(seed_option.item_count):
		if str(seed_option.get_item_metadata(i)) == seed_name:
			seed_option.select(i)
			return


func _refresh_hotbar() -> void:
	_clear(hotbar_box)
	var inv: Array = state.get("inventory", []) as Array
	var per_page: int = 12
	var start_idx: int = hotbar_page * per_page
	if lbl_hb_page != null:
		lbl_hb_page.text = "%d/2" % (hotbar_page + 1)

	for offset in range(per_page):
		var slot_idx: int = start_idx + offset
		var slot_btn: Button = Button.new()
		slot_btn.custom_minimum_size = Vector2(72, 54)
		var is_empty: bool = slot_idx >= inv.size()

		var nm: String = ""
		var qty: int = 0
		var cat: String = ""
		var is_tool: bool = false
		if not is_empty:
			var it: Dictionary = inv[slot_idx] as Dictionary
			var rv: Variant = it.get("ResourceName", null)
			if rv != null:
				nm = str(rv)
				cat = str(it.get("Category", "resource"))
			else:
				nm = str(it.get("ToolName", ""))
				is_tool = true
			qty = int(it["Quantity"])

		var sb: StyleBoxTexture = StyleBoxTexture.new()
		sb.texture = slot_selected_tex if (nm != "" and nm == selected_hotbar_item) else slot_normal_tex
		sb.texture_margin_left = 4
		sb.texture_margin_right = 4
		sb.texture_margin_top = 4
		sb.texture_margin_bottom = 4
		slot_btn.add_theme_stylebox_override("normal", sb)
		slot_btn.add_theme_stylebox_override("hover", sb)
		slot_btn.add_theme_stylebox_override("pressed", sb)
		var sb_dim: StyleBoxTexture = sb.duplicate() as StyleBoxTexture
		sb_dim.modulate_color = Color(0.82, 0.78, 0.72, 0.85)
		slot_btn.add_theme_stylebox_override("disabled", sb_dim)

		if not is_empty:
			var vb: VBoxContainer = VBoxContainer.new()
			vb.set_anchors_preset(Control.PRESET_FULL_RECT)
			vb.alignment = BoxContainer.ALIGNMENT_CENTER
			vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var ic: TextureRect = TextureRect.new()
			ic.custom_minimum_size = Vector2(26, 26)
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.texture = _get_icon(nm)
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vb.add_child(ic)
			var l: Label = Label.new()
			l.text = "%s x%d" % [_short_name(nm), qty]
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.add_theme_font_size_override("font_size", 9)
			l.add_theme_color_override("font_color", Color(0.18, 0.12, 0.06))
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vb.add_child(l)
			slot_btn.add_child(vb)

			var picked_nm: String = nm
			var picked_cat: String = cat
			var picked_tool: bool = is_tool
			var picked_qty: int = qty
			slot_btn.tooltip_text = "%s (x%d)" % [nm.replace("_", " ").capitalize(), qty]
			slot_btn.pressed.connect(func() -> void:
				Sound.play_sfx("click")
				selected_hotbar_item = picked_nm
				if picked_cat == "seed":
					_select_seed_by_name(picked_nm)
					_toast("Selected %s — click any empty unlocked plot to plant!" % picked_nm.replace("seeds_", "").capitalize())
				elif picked_nm == "fertilizer":
					_toast("Fertilizer selected — click Fertilize on a plot to restore nutrients to 100%.")
				elif picked_tool:
					_toast("Equipped %s (automatic bonus when farming/gathering)." % picked_nm.replace("_", " ").capitalize())
				else:
					_toast("%s: %d in bag." % [picked_nm.replace("_", " ").capitalize(), picked_qty])
				_refresh_hotbar()
			)
		else:
			slot_btn.disabled = true
		hotbar_box.add_child(slot_btn)


func _short_name(raw: String) -> String:
	if raw == "watering_can_basic":
		return "Water"
	if raw == "fertilizer":
		return "Fertile"
	return raw.replace("seeds_", "").replace("_basic", "").substr(0, 6).capitalize()


# ==================== FARM & WORLD ACTIONS ====================

func _on_tile_clicked(gx: int, gy: int) -> void:
	var old_key: String = "%d,%d" % [selected_plot.x, selected_plot.y]
	if tiles.has(old_key):
		var old_t: Area2D = tiles[old_key] as Area2D
		old_t.call("set_selected", false)
	selected_plot = Vector2i(gx, gy)
	var new_t: Area2D = tiles["%d,%d" % [gx, gy]] as Area2D
	new_t.call("set_selected", true)
	_update_plot_label()

	# One-click smart context farming action!
	var pd: Dictionary = new_t.get("data") as Dictionary
	if pd.is_empty():
		return
	var unlocked: bool = int(pd.get("Is_Unlocked", 0)) == 1
	if not unlocked:
		Sound.play_sfx("click")
		_toast("Locked plot — click 'Unlock' below to expand your farm.")
		return

	var bname_v: Variant = pd.get("BuildingName", null)
	if bname_v != null and str(bname_v) != "":
		var bn: String = str(bname_v)
		if bn == "Well":
			_well_draw()
		elif bn == "Sawmill":
			_sawmill_convert(1)
		elif bn == "Market":
			Sound.play_sfx("click")
			active_shop = "GeneralStore"
			_open_market_panel()
		elif bn == "House":
			_save_state()
		else:
			Sound.play_sfx("click")
			_open_buildings_panel()
		return

	var rname_v: Variant = pd.get("ResourceName", null)
	if rname_v != null and str(rname_v) != "":
		var stage: int = int(pd.get("Growth_Stage", 0))
		var water_pct: int = int(pd.get("Water_PCT", 0))
		if stage >= 5:
			_farm_harvest()
		elif water_pct <= 0:
			_farm_water()
		else:
			Sound.play_sfx("click")
			_toast("Growing nicely (%d/5) — keep an eye on the countdown!" % stage)
		return

	# Empty unlocked plot -> plant selected seed if available!
	if seed_option.selected >= 0:
		var sname: String = str(seed_option.get_item_metadata(seed_option.selected))
		if sname != "":
			_farm_plant()
		else:
			Sound.play_sfx("click")
			_toast("Empty plot! Visit Farmers Shop in town to buy seeds.")


func _on_world_harvest(resource_name: String, world_pos: Vector2) -> void:
	if not logged_in:
		return
	player.call("play_action", "hoe")
	_call_post("/resources/gather", {"resource_name": resource_name}, "", world_pos)


func _farm_unlock() -> void:
	_call_post("/farm/unlock", {"pos_x": selected_plot.x, "pos_y": selected_plot.y}, "coin", _plot_center(selected_plot.x, selected_plot.y))


func _farm_plant() -> void:
	if seed_option.selected < 0:
		return
	var sname: String = str(seed_option.get_item_metadata(seed_option.selected))
	if sname == "":
		Sound.play_sfx("error")
		_toast("Visit Farmers Shop in Town to buy seeds!")
		return
	player.call("play_action", "hoe")
	_call_post("/farm/plant", {"pos_x": selected_plot.x, "pos_y": selected_plot.y, "seed_name": sname}, "plant", _plot_center(selected_plot.x, selected_plot.y))


func _farm_water() -> void:
	player.call("play_action", "water")
	_call_post("/farm/water", {"pos_x": selected_plot.x, "pos_y": selected_plot.y}, "water", _plot_center(selected_plot.x, selected_plot.y))


func _farm_fertilize() -> void:
	_call_post("/farm/fertilize", {"pos_x": selected_plot.x, "pos_y": selected_plot.y}, "plant", _plot_center(selected_plot.x, selected_plot.y))


func _farm_harvest() -> void:
	player.call("play_action", "hoe")
	_call_post("/farm/harvest", {"pos_x": selected_plot.x, "pos_y": selected_plot.y}, "harvest", _plot_center(selected_plot.x, selected_plot.y))


func _well_draw() -> void:
	player.call("play_action", "water")
	_call_post("/buildings/well/draw", {}, "water", player.position + Vector2(0, -34))


func _sawmill_convert(batches: int) -> void:
	_call_post("/buildings/sawmill/convert", {"batches": batches}, "build", player.position + Vector2(0, -34))


func _call_post(endpoint: String, body: Dictionary, sfx_name: String = "", float_pos: Vector2 = Vector2.ZERO) -> void:
	Api.post_json(endpoint, body, func(ok: bool, data: Variant, _c: int) -> void:
		var d: Dictionary = data as Dictionary
		var msg: String = str(d.get("message", d.get("detail", "")))
		_toast(msg)
		if ok:
			if sfx_name != "":
				Sound.play_sfx(sfx_name)
			if float_pos != Vector2.ZERO and msg != "":
				var short_msg: String = msg.split("(")[0].strip_edges()
				short_msg = short_msg.trim_suffix(" on").trim_suffix(" to").trim_suffix(" for").strip_edges()
				short_msg = short_msg.replace("seeds_", "").replace("Watered plot", "Watered!").replace("Fertilized plot", "Fertilized!")
				if short_msg.begins_with("Unlocked plot"):
					short_msg = "Plot Unlocked!"
				_spawn_float_text(float_pos, short_msg, Color(0.68, 1.0, 0.56) if endpoint == "/farm/harvest" else Color(1.0, 0.94, 0.56))
			if d.has("state"):
				_apply_state(d["state"] as Dictionary, false)
		else:
			Sound.play_sfx("error")
	)


# ==================== MODALS ====================

func _open_modal(title: String) -> void:
	modal_title.text = title
	_clear(modal_body)
	modal_panel.visible = true
	player.set("can_move", false)


func _close_modal() -> void:
	modal_panel.visible = false
	player.set("can_move", logged_in)


func _open_tip_dialog(npc_name: String, message: String) -> void:
	_open_modal(npc_name)
	modal_body.add_child(_text_lbl(message))
	modal_body.add_child(_text_lbl(""))
	modal_body.add_child(_text_lbl("(Press ENTER or ESC to close)"))


func _inv_counts() -> Dictionary:
	var counts: Dictionary = {}
	for iv: Variant in state.get("inventory", []) as Array:
		var it: Dictionary = iv as Dictionary
		var rv: Variant = it.get("ResourceName", null)
		if rv != null:
			var rn: String = str(rv)
			counts[rn] = int(counts.get(rn, 0)) + int(it["Quantity"])
	return counts


func _make_resource_chip(rname: String, have: int, need: int = -1) -> PanelContainer:
	var enough: bool = (need < 0) or (have >= need)
	var chip: PanelContainer = PanelContainer.new()
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.16, 0.25, 0.14, 0.94) if (need >= 0 and enough) else (Color(0.32, 0.15, 0.14, 0.94) if need >= 0 else Color(0.15, 0.11, 0.08, 0.92))
	sb.border_color = Color(0.42, 0.72, 0.34, 0.9) if (need >= 0 and enough) else (Color(0.78, 0.34, 0.30, 0.9) if need >= 0 else Color(0.56, 0.42, 0.24, 0.9))
	sb.border_width_left = 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 4
	sb.content_margin_left = 6
	sb.content_margin_right = 7
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	chip.add_theme_stylebox_override("panel", sb)

	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", 5)
	chip.add_child(h)

	var ic: TextureRect = TextureRect.new()
	ic.custom_minimum_size = Vector2(16, 16)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.texture = _get_icon(rname)
	h.add_child(ic)

	var l: Label = Label.new()
	var nice: String = rname.replace("_", " ").capitalize()
	l.text = ("%s: %d/%d" % [nice, have, need]) if need >= 0 else ("%s: %d" % [nice, have])
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", Color(0.74, 1.0, 0.66) if (need >= 0 and enough) else (Color(1.0, 0.72, 0.68) if need >= 0 else Color(0.96, 0.92, 0.80)))
	h.add_child(l)
	return chip


func _open_crafter_panel() -> void:
	_open_modal("Blacksmith Forge — Smith Gareth")
	modal_body.add_child(_text_lbl("Loading forge recipes..."))
	Api.get_json("/crafter/recipes", func(ok: bool, data: Variant, _c: int) -> void:
		_clear(modal_body)
		var d: Dictionary = data as Dictionary
		if not ok:
			modal_body.add_child(_text_lbl(str(d.get("detail", "Error"))))
			return

		var counts: Dictionary = _inv_counts()
		var hdr_card: PanelContainer = PanelContainer.new()
		hdr_card.add_theme_stylebox_override("panel", _wood_style(Color(0.22, 0.16, 0.10, 0.95)))
		modal_body.add_child(hdr_card)
		var hh: HBoxContainer = HBoxContainer.new()
		hh.add_theme_constant_override("separation", 8)
		hdr_card.add_child(hh)
		var h_lbl: Label = Label.new()
		h_lbl.text = "Materials:"
		h_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h_lbl.add_theme_font_size_override("font_size", 13)
		h_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.56))
		hh.add_child(h_lbl)
		for mat_name: String in ["wood", "stone", "iron_ore", "planks"]:
			hh.add_child(_make_resource_chip(mat_name, int(counts.get(mat_name, 0))))

		var player_lvl: int = int(state.get("player", {}).get("Level", 1))
		for rv: Variant in d.get("recipes", []) as Array:
			var rec: Dictionary = rv as Dictionary
			var tname: String = str(rec["ToolName"])
			var req_lvl: int = int(rec.get("UnlockLevel", 1))
			var lvl_unlocked: bool = player_lvl >= req_lvl
			var ingredients: Array = rec.get("Ingredients", []) as Array

			var can_craft: bool = lvl_unlocked
			for iv: Variant in ingredients:
				var ing: Dictionary = iv as Dictionary
				var rn: String = str(ing["ResourceName"])
				var need_q: int = int(ing["Qty"])
				if int(counts.get(rn, 0)) < need_q:
					can_craft = false

			var card: PanelContainer = PanelContainer.new()
			card.add_theme_stylebox_override("panel", _wood_style(Color(0.20, 0.24, 0.16, 0.96) if can_craft else Color(0.20, 0.15, 0.10, 0.94)))
			modal_body.add_child(card)

			var row: HBoxContainer = HBoxContainer.new()
			row.add_theme_constant_override("separation", 12)
			card.add_child(row)

			# Framed tool icon slot
			var slot_frame: PanelContainer = PanelContainer.new()
			slot_frame.custom_minimum_size = Vector2(56, 56)
			var sb_slot: StyleBoxTexture = StyleBoxTexture.new()
			sb_slot.texture = slot_normal_tex
			sb_slot.texture_margin_left = 4
			sb_slot.texture_margin_right = 4
			sb_slot.texture_margin_top = 4
			sb_slot.texture_margin_bottom = 4
			slot_frame.add_theme_stylebox_override("panel", sb_slot)
			var ic: TextureRect = TextureRect.new()
			ic.custom_minimum_size = Vector2(40, 40)
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.texture = _get_icon(tname)
			slot_frame.add_child(ic)
			row.add_child(slot_frame)

			var mid_v: VBoxContainer = VBoxContainer.new()
			mid_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			mid_v.add_theme_constant_override("separation", 4)
			row.add_child(mid_v)

			var title_l: Label = Label.new()
			var lock_suffix: String = "" if lvl_unlocked else "  [LOCKED: Lv%d Req]" % req_lvl
			title_l.text = "%s (Lv%d)%s" % [tname.replace("_basic", "").replace("_", " ").capitalize(), req_lvl, lock_suffix]
			title_l.add_theme_font_size_override("font_size", 15)
			title_l.add_theme_color_override("font_color", Color(1.0, 0.90, 0.56) if lvl_unlocked else Color(1.0, 0.62, 0.48))
			mid_v.add_child(title_l)

			var desc_l: Label = Label.new()
			desc_l.text = str(rec["Description"])
			desc_l.add_theme_font_size_override("font_size", 12)
			desc_l.add_theme_color_override("font_color", Color(0.88, 0.85, 0.78))
			mid_v.add_child(desc_l)

			var chips_row: HBoxContainer = HBoxContainer.new()
			chips_row.add_theme_constant_override("separation", 6)
			for iv2: Variant in ingredients:
				var ing2: Dictionary = iv2 as Dictionary
				var rn2: String = str(ing2["ResourceName"])
				chips_row.add_child(_make_resource_chip(rn2, int(counts.get(rn2, 0)), int(ing2["Qty"])))
			mid_v.add_child(chips_row)

			var cbtn: Button = Button.new()
			cbtn.text = "Craft" if can_craft else ("Lv%d Req" % req_lvl if not lvl_unlocked else "Need Mats")
			cbtn.custom_minimum_size = Vector2(118, 40)
			cbtn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			cbtn.add_theme_font_size_override("font_size", 13)
			cbtn.disabled = not can_craft
			cbtn.add_theme_stylebox_override("normal", _wood_style(Color(0.28, 0.54, 0.24, 0.98) if can_craft else Color(0.24, 0.20, 0.17, 0.78)))
			cbtn.add_theme_stylebox_override("hover", _wood_style(Color(0.36, 0.66, 0.30, 1.0)))
			cbtn.add_theme_stylebox_override("disabled", _wood_style(Color(0.22, 0.18, 0.15, 0.65)))
			cbtn.pressed.connect(func() -> void:
				Api.post_json("/crafter/craft", {"tool_name": tname}, func(cok: bool, cdata: Variant, _cc: int) -> void:
					var cd: Dictionary = cdata as Dictionary
					_toast(str(cd.get("message", cd.get("detail", ""))))
					if cok:
						Sound.play_sfx("build")
						_spawn_float_text(player.position + Vector2(0, -34), "Crafted %s!" % tname.replace("_basic", "").capitalize(), Color(1.0, 0.88, 0.45))
						_apply_state(cd["state"] as Dictionary, false)
						_open_crafter_panel()
					else:
						Sound.play_sfx("error")
				)
			)
			row.add_child(cbtn)
	)


func _get_building_preview_tex(bname: String) -> Texture2D:
	if bname == "House":
		return _load_tex("res://assets/buildings/farmhouse_1.png")
	if bname == "Market":
		return ArtTextures.make_textured_building_tex("GeneralStore")
	if bname == "Warehouse":
		return _load_tex("res://assets/environment/storage_furniture/chest_wood.png")
	if bname == "Well":
		return _load_tex("res://assets/generated/pond.png")
	if bname == "Sawmill":
		return _load_tex("res://assets/items/resources/wood.png")
	return null


func _open_buildings_panel() -> void:
	_open_modal("Homestead Buildings — Plot (%d, %d)" % [selected_plot.x, selected_plot.y])
	modal_body.add_child(_text_lbl("Loading buildings..."))
	Api.get_json("/buildings/catalog", func(ok: bool, data: Variant, _c: int) -> void:
		_clear(modal_body)
		var d: Dictionary = data as Dictionary
		if not ok:
			modal_body.add_child(_text_lbl(str(d.get("detail", "Error"))))
			return

		var p: Dictionary = state.get("player", {}) as Dictionary
		var player_lvl: int = int(p.get("Level", 1))
		var counts: Dictionary = _inv_counts()

		var hdr_card: PanelContainer = PanelContainer.new()
		hdr_card.add_theme_stylebox_override("panel", _wood_style(Color(0.22, 0.16, 0.10, 0.95)))
		modal_body.add_child(hdr_card)
		var hh: HBoxContainer = HBoxContainer.new()
		hh.add_theme_constant_override("separation", 10)
		hdr_card.add_child(hh)
		var pl_lbl: Label = Label.new()
		pl_lbl.text = "Level %d  •  Plot (%d, %d)" % [player_lvl, selected_plot.x, selected_plot.y]
		pl_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pl_lbl.add_theme_font_size_override("font_size", 13)
		pl_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.56))
		hh.add_child(pl_lbl)
		for mat_name: String in ["wood", "stone", "planks"]:
			hh.add_child(_make_resource_chip(mat_name, int(counts.get(mat_name, 0))))

		var levels: Dictionary = {}
		for bv: Variant in state.get("builds", []) as Array:
			var bd: Dictionary = bv as Dictionary
			levels[str(bd["BuildingName"])] = int(bd["B_Level"])

		for item_v: Variant in d.get("buildings", []) as Array:
			var b: Dictionary = item_v as Dictionary
			var bname: String = str(b["BuildingName"])
			var cur_lvl: int = int(levels.get(bname, 0))
			var max_lvl: int = maxi(1, int(b["MaxLevel"]))
			var req_lvl: int = int(b["LevelReq"])
			var costs: Array = b.get("Costs", []) as Array
			var cost_mult: int = 1 if cur_lvl == 0 else cur_lvl

			var can_afford: bool = player_lvl >= req_lvl
			for cv: Variant in costs:
				var c: Dictionary = cv as Dictionary
				var rn: String = str(c["ResourceName"])
				if int(counts.get(rn, 0)) < int(c["Qty"]) * cost_mult:
					can_afford = false

			var card_bg: Color = Color(0.20, 0.15, 0.10, 0.95)
			if cur_lvl >= max_lvl:
				card_bg = Color(0.17, 0.24, 0.16, 0.94)
			elif player_lvl < req_lvl:
				card_bg = Color(0.18, 0.14, 0.12, 0.80)

			var card: PanelContainer = PanelContainer.new()
			card.add_theme_stylebox_override("panel", _wood_style(card_bg))
			modal_body.add_child(card)

			var row: HBoxContainer = HBoxContainer.new()
			row.add_theme_constant_override("separation", 12)
			card.add_child(row)

			# Framed building icon
			var slot_frame: PanelContainer = PanelContainer.new()
			slot_frame.custom_minimum_size = Vector2(58, 58)
			var sb_slot: StyleBoxTexture = StyleBoxTexture.new()
			sb_slot.texture = slot_normal_tex
			sb_slot.texture_margin_left = 4
			sb_slot.texture_margin_right = 4
			sb_slot.texture_margin_top = 4
			sb_slot.texture_margin_bottom = 4
			slot_frame.add_theme_stylebox_override("panel", sb_slot)
			var ic: TextureRect = TextureRect.new()
			ic.custom_minimum_size = Vector2(42, 42)
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.texture = _get_building_preview_tex(bname)
			slot_frame.add_child(ic)
			row.add_child(slot_frame)

			var mid_v: VBoxContainer = VBoxContainer.new()
			mid_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			mid_v.add_theme_constant_override("separation", 4)
			row.add_child(mid_v)

			var title_row: HBoxContainer = HBoxContainer.new()
			title_row.add_theme_constant_override("separation", 10)
			var name_l: Label = Label.new()
			name_l.text = bname
			name_l.add_theme_font_size_override("font_size", 15)
			name_l.add_theme_color_override("font_color", Color(1.0, 0.90, 0.56))
			title_row.add_child(name_l)

			var req_l: Label = Label.new()
			req_l.text = "Req Lv %d" % req_lvl
			req_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			req_l.add_theme_font_size_override("font_size", 11)
			req_l.add_theme_color_override("font_color", Color(0.68, 0.94, 0.64) if player_lvl >= req_lvl else Color(1.0, 0.64, 0.56))
			title_row.add_child(req_l)

			var pb: ProgressBar = _make_hud_bar(Color(0.46, 0.86, 0.42) if cur_lvl >= max_lvl else Color(0.94, 0.74, 0.28), 110.0)
			pb.max_value = float(max_lvl)
			pb.value = float(cur_lvl)
			title_row.add_child(pb)

			var lvl_l: Label = Label.new()
			lvl_l.text = "Lv %d / %d" % [cur_lvl, max_lvl]
			lvl_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			lvl_l.add_theme_font_size_override("font_size", 11)
			lvl_l.add_theme_color_override("font_color", Color(0.92, 0.88, 0.78))
			title_row.add_child(lvl_l)
			mid_v.add_child(title_row)

			var desc_l: Label = Label.new()
			desc_l.text = str(b["Description"])
			desc_l.add_theme_font_size_override("font_size", 12)
			desc_l.add_theme_color_override("font_color", Color(0.88, 0.85, 0.78))
			mid_v.add_child(desc_l)

			if cur_lvl < max_lvl:
				var chips_row: HBoxContainer = HBoxContainer.new()
				chips_row.add_theme_constant_override("separation", 6)
				for cv2: Variant in costs:
					var c2: Dictionary = cv2 as Dictionary
					var rn2: String = str(c2["ResourceName"])
					chips_row.add_child(_make_resource_chip(rn2, int(counts.get(rn2, 0)), int(c2["Qty"]) * cost_mult))
				mid_v.add_child(chips_row)

			# Action buttons column
			var act_v: VBoxContainer = VBoxContainer.new()
			act_v.alignment = BoxContainer.ALIGNMENT_CENTER
			act_v.add_theme_constant_override("separation", 5)
			row.add_child(act_v)

			if cur_lvl == 0:
				var pbtn: Button = Button.new()
				pbtn.text = "Place Here" if player_lvl >= req_lvl else "Locked (Lv%d)" % req_lvl
				pbtn.custom_minimum_size = Vector2(124, 36)
				pbtn.add_theme_font_size_override("font_size", 12)
				pbtn.disabled = not can_afford
				pbtn.add_theme_stylebox_override("normal", _wood_style(Color(0.28, 0.54, 0.24, 0.98) if can_afford else Color(0.24, 0.20, 0.17, 0.78)))
				pbtn.add_theme_stylebox_override("hover", _wood_style(Color(0.36, 0.66, 0.30, 1.0)))
				pbtn.add_theme_stylebox_override("disabled", _wood_style(Color(0.22, 0.18, 0.15, 0.65)))
				pbtn.pressed.connect(func() -> void:
					Api.post_json("/buildings/place", {"pos_x": selected_plot.x, "pos_y": selected_plot.y, "building_name": bname}, func(pok: bool, pdata: Variant, _pc: int) -> void:
						var pd: Dictionary = pdata as Dictionary
						_toast(str(pd.get("message", pd.get("detail", ""))))
						if pok:
							Sound.play_sfx("build")
							_apply_state(pd["state"] as Dictionary, false)
							_open_buildings_panel()
						else:
							Sound.play_sfx("error")
					)
				)
				act_v.add_child(pbtn)
			elif cur_lvl < max_lvl:
				var ubtn: Button = Button.new()
				ubtn.text = "Upgrade"
				ubtn.custom_minimum_size = Vector2(124, 34)
				ubtn.add_theme_font_size_override("font_size", 12)
				ubtn.disabled = not can_afford
				ubtn.add_theme_stylebox_override("normal", _wood_style(Color(0.24, 0.44, 0.62, 0.98) if can_afford else Color(0.24, 0.20, 0.17, 0.78)))
				ubtn.add_theme_stylebox_override("hover", _wood_style(Color(0.30, 0.54, 0.74, 1.0)))
				ubtn.add_theme_stylebox_override("disabled", _wood_style(Color(0.22, 0.18, 0.15, 0.65)))
				ubtn.pressed.connect(func() -> void:
					Api.post_json("/buildings/upgrade", {"building_name": bname}, func(uok: bool, udata: Variant, _uc: int) -> void:
						var ud: Dictionary = udata as Dictionary
						_toast(str(ud.get("message", ud.get("detail", ""))))
						if uok:
							Sound.play_sfx("build")
							_apply_state(ud["state"] as Dictionary, false)
							_open_buildings_panel()
						else:
							Sound.play_sfx("error")
					)
				)
				act_v.add_child(ubtn)
			else:
				var max_l: Label = Label.new()
				max_l.text = "MAX LEVEL"
				max_l.custom_minimum_size = Vector2(124, 26)
				max_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				max_l.add_theme_font_size_override("font_size", 11)
				max_l.add_theme_color_override("font_color", Color(0.68, 0.98, 0.58))
				act_v.add_child(max_l)

			if bname == "Sawmill" and cur_lvl >= 1:
				var sbtn: Button = Button.new()
				sbtn.text = "Saw 2 Wood"
				sbtn.custom_minimum_size = Vector2(124, 30)
				sbtn.add_theme_font_size_override("font_size", 11)
				sbtn.add_theme_stylebox_override("normal", _wood_style(Color(0.46, 0.34, 0.18, 0.96)))
				sbtn.add_theme_stylebox_override("hover", _wood_style(Color(0.56, 0.42, 0.22, 1.0)))
				sbtn.pressed.connect(func() -> void: _sawmill_convert(1))
				act_v.add_child(sbtn)
			if bname == "Well":
				var wbtn: Button = Button.new()
				wbtn.text = "Draw Water"
				wbtn.custom_minimum_size = Vector2(124, 30)
				wbtn.add_theme_font_size_override("font_size", 11)
				wbtn.add_theme_stylebox_override("normal", _wood_style(Color(0.18, 0.42, 0.62, 0.96)))
				wbtn.add_theme_stylebox_override("hover", _wood_style(Color(0.24, 0.52, 0.74, 1.0)))
				wbtn.pressed.connect(func() -> void: _well_draw())
				act_v.add_child(wbtn)
	)


func _open_market_panel() -> void:
	_open_modal("Riverbrook Market — %s" % active_shop)
	modal_body.add_child(_text_lbl("Loading shop stock..."))
	Api.get_json("/market/shops", func(ok: bool, data: Variant, _c: int) -> void:
		_clear(modal_body)
		var d: Dictionary = data as Dictionary
		if not ok:
			modal_body.add_child(_text_lbl(str(d.get("detail", "Error"))))
			return

		var stock_map: Dictionary = d.get("stock", {}) as Dictionary
		var cur_stock: Dictionary = stock_map.get(active_shop, {}) as Dictionary
		var stock_parts: PackedStringArray = PackedStringArray()
		if cur_stock.has("StockOfSeeds"):
			stock_parts.append("Seeds: %s" % cur_stock["StockOfSeeds"])
		if cur_stock.has("StockOfTools"):
			stock_parts.append("Tools: %s" % cur_stock["StockOfTools"])

		var tabs: HBoxContainer = HBoxContainer.new()
		tabs.add_theme_constant_override("separation", 8)
		for sname: String in ["FarmersShop", "HardwareDepot", "GeneralStore"]:
			var sn: String = sname
			tabs.add_child(_btn(sn, func() -> void:
				Sound.play_sfx("click")
				active_shop = sn
				_open_market_panel()
			))
		var meta_txt: String = "%s | Market Lv%s" % [str(d["season"]).capitalize(), d["market_level"]]
		if not stock_parts.is_empty():
			meta_txt += " | Stock (%s)" % ", ".join(stock_parts)
		tabs.add_child(_text_lbl(meta_txt))
		modal_body.add_child(tabs)

		var inv_counts: Dictionary = {}
		for iv: Variant in state.get("inventory", []) as Array:
			var it: Dictionary = iv as Dictionary
			var rv: Variant = it.get("ResourceName", null)
			if rv != null:
				var rn: String = str(rv)
				inv_counts[rn] = int(inv_counts.get(rn, 0)) + int(it["Quantity"])

		if active_shop in ["FarmersShop", "GeneralStore"]:
			modal_body.add_child(_text_lbl("— Seeds, Crops & Supplies —"))
			for rv2: Variant in d.get("resources", []) as Array:
				var r: Dictionary = rv2 as Dictionary
				var cat: String = str(r["Category"])
				if active_shop == "FarmersShop" and cat not in ["seed", "misc", "produce"]:
					continue
				var rname: String = str(r["ResourceName"])
				var have: int = int(inv_counts.get(rname, 0))
				var row: HBoxContainer = HBoxContainer.new()
				row.add_theme_constant_override("separation", 5)
				var ic: TextureRect = TextureRect.new()
				ic.custom_minimum_size = Vector2(22, 22)
				ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				ic.texture = _get_icon(rname)
				row.add_child(ic)
				var lbl: Label = _text_lbl("%s [%s | %s | Lv%s]  Buy:%sg  Sell:%sg  Bag:%d" % [
					rname.replace("seeds_", "Seed: ").capitalize(), cat, str(r["Season"]).capitalize(), r["Unlock_Level"], r["Dynamic_Buy"], r["Dynamic_Sell"], have
				])
				lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				row.add_child(lbl)
				if active_shop == "GeneralStore" or cat in ["seed", "misc"]:
					row.add_child(_btn("Buy 1", func() -> void: _market_buy(active_shop, rname, "resource", 1)))
					row.add_child(_btn("Buy 5", func() -> void: _market_buy(active_shop, rname, "resource", 5)))
				if have > 0:
					row.add_child(_btn("Sell 1", func() -> void: _market_sell(active_shop, rname, 1)))
					if have > 1:
						row.add_child(_btn("Sell All (%d)" % have, func() -> void: _market_sell(active_shop, rname, have)))
				modal_body.add_child(row)

		if active_shop in ["HardwareDepot", "GeneralStore"]:
			modal_body.add_child(_text_lbl("— Tools —"))
			for tv: Variant in d.get("tools", []) as Array:
				var t: Dictionary = tv as Dictionary
				var tname: String = str(t["ToolName"])
				var row2: HBoxContainer = HBoxContainer.new()
				row2.add_theme_constant_override("separation", 6)
				var ic2: TextureRect = TextureRect.new()
				ic2.custom_minimum_size = Vector2(22, 22)
				ic2.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				ic2.texture = _get_icon(tname)
				row2.add_child(ic2)
				var lbl2: Label = _text_lbl("%s (Lv%s, Bonus +%s) — %s | %sg" % [
					tname.replace("_", " ").capitalize(), t["UnlockLevel"], t["AttributeBonus"], t["Description"], t["Buy_Price"]
				])
				lbl2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				row2.add_child(lbl2)
				row2.add_child(_btn("Buy", func() -> void: _market_buy(active_shop, tname, "tool", 1)))
				modal_body.add_child(row2)
	)


func _market_buy(shop: String, item_name: String, item_type: String, qty: int) -> void:
	Api.post_json("/market/buy", {"market_name": shop, "item_name": item_name, "item_type": item_type, "qty": qty}, func(ok: bool, data: Variant, _c: int) -> void:
		var d: Dictionary = data as Dictionary
		_toast(str(d.get("message", d.get("detail", ""))))
		if ok:
			Sound.play_sfx("coin")
			_apply_state(d["state"] as Dictionary, false)
			_open_market_panel()
		else:
			Sound.play_sfx("error")
	)


func _market_sell(shop: String, rname: String, qty: int) -> void:
	Api.post_json("/market/sell", {"market_name": shop, "resource_name": rname, "qty": qty}, func(ok: bool, data: Variant, _c: int) -> void:
		var d: Dictionary = data as Dictionary
		_toast(str(d.get("message", d.get("detail", ""))))
		if ok:
			Sound.play_sfx("coin")
			_apply_state(d["state"] as Dictionary, false)
			_open_market_panel()
		else:
			Sound.play_sfx("error")
	)


func _open_quests_panel() -> void:
	_open_modal("Town Notice Board — Quests")
	var p: Dictionary = state.get("player", {}) as Dictionary

	# Player summary header bar inside Quests board
	var hdr_card: PanelContainer = PanelContainer.new()
	hdr_card.add_theme_stylebox_override("panel", _wood_style(Color(0.22, 0.16, 0.10, 0.95)))
	modal_body.add_child(hdr_card)
	var hh: HBoxContainer = HBoxContainer.new()
	hh.add_theme_constant_override("separation", 18)
	hdr_card.add_child(hh)
	var who: Label = Label.new()
	who.text = "%s  •  Level %d" % [p.get("PlayerName", "-"), int(p.get("Level", 1))]
	who.add_theme_font_size_override("font_size", 14)
	who.add_theme_color_override("font_color", Color(1.0, 0.92, 0.64))
	hh.add_child(who)
	var exp_txt: Label = Label.new()
	exp_txt.text = "EXP: %d / 100" % (int(p.get("EXP", 0)) % 100)
	exp_txt.add_theme_font_size_override("font_size", 13)
	exp_txt.add_theme_color_override("font_color", Color(0.68, 0.96, 0.64))
	hh.add_child(exp_txt)
	var coins_txt: Label = Label.new()
	coins_txt.text = "Coins: %dg" % int(p.get("Coins", 0))
	coins_txt.add_theme_font_size_override("font_size", 13)
	coins_txt.add_theme_color_override("font_color", Color(1.0, 0.86, 0.34))
	hh.add_child(coins_txt)

	for qv: Variant in state.get("quests", []) as Array:
		var q: Dictionary = qv as Dictionary
		var qid: int = int(q["Quest_ID"])
		var cur_q: int = int(q["Current_Qty"])
		var tgt_q: int = maxi(1, int(q["Target_Qty"]))
		var completed: bool = int(q["Completed"]) == 1
		var claimed: bool = int(q["Claimed"]) == 1

		var card_bg: Color = Color(0.20, 0.15, 0.10, 0.95)
		if completed and not claimed:
			card_bg = Color(0.18, 0.28, 0.14, 0.98)
		elif claimed:
			card_bg = Color(0.16, 0.14, 0.12, 0.78)

		var card: PanelContainer = PanelContainer.new()
		card.add_theme_stylebox_override("panel", _wood_style(card_bg))
		modal_body.add_child(card)

		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		card.add_child(row)

		var left_v: VBoxContainer = VBoxContainer.new()
		left_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		left_v.add_theme_constant_override("separation", 4)
		row.add_child(left_v)

		var title_row: HBoxContainer = HBoxContainer.new()
		title_row.add_theme_constant_override("separation", 10)
		var q_title: Label = Label.new()
		q_title.text = str(q["Title"])
		q_title.add_theme_font_size_override("font_size", 15)
		q_title.add_theme_color_override("font_color", Color(0.76, 1.0, 0.62) if (completed and not claimed) else (Color(0.75, 0.72, 0.66) if claimed else Color(1.0, 0.90, 0.56)))
		title_row.add_child(q_title)

		var rew_lbl: Label = Label.new()
		rew_lbl.text = "Reward: %dg  •  %d EXP" % [int(q["Reward_Coins"]), int(q["Reward_EXP"])]
		rew_lbl.add_theme_font_size_override("font_size", 11)
		rew_lbl.add_theme_color_override("font_color", Color(0.98, 0.84, 0.36))
		rew_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		title_row.add_child(rew_lbl)
		left_v.add_child(title_row)

		var q_desc: Label = Label.new()
		q_desc.text = str(q["Description"])
		q_desc.add_theme_font_size_override("font_size", 12)
		q_desc.add_theme_color_override("font_color", Color(0.88, 0.85, 0.78))
		left_v.add_child(q_desc)

		# Progress bar + count
		var prog_row: HBoxContainer = HBoxContainer.new()
		prog_row.add_theme_constant_override("separation", 8)
		var pb: ProgressBar = _make_hud_bar(Color(0.45, 0.88, 0.42) if completed else Color(0.94, 0.74, 0.28), 220.0)
		pb.max_value = float(tgt_q)
		pb.value = float(mini(cur_q, tgt_q))
		prog_row.add_child(pb)
		var ptxt: Label = Label.new()
		ptxt.text = "%d / %d" % [cur_q, tgt_q]
		ptxt.add_theme_font_size_override("font_size", 11)
		ptxt.add_theme_color_override("font_color", Color(0.95, 0.92, 0.84))
		prog_row.add_child(ptxt)
		left_v.add_child(prog_row)

		# Right-side action/status column
		if claimed:
			var done_lbl: Label = Label.new()
			done_lbl.text = "Claimed"
			done_lbl.custom_minimum_size = Vector2(115, 34)
			done_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			done_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			done_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			done_lbl.add_theme_font_size_override("font_size", 13)
			done_lbl.add_theme_color_override("font_color", Color(0.68, 0.66, 0.60))
			row.add_child(done_lbl)
		elif completed:
			var cbtn: Button = Button.new()
			cbtn.text = "Claim Reward"
			cbtn.custom_minimum_size = Vector2(128, 38)
			cbtn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			cbtn.add_theme_font_size_override("font_size", 13)
			cbtn.add_theme_stylebox_override("normal", _wood_style(Color(0.28, 0.56, 0.24, 0.98)))
			cbtn.add_theme_stylebox_override("hover", _wood_style(Color(0.36, 0.68, 0.30, 1.0)))
			cbtn.pressed.connect(func() -> void:
				Api.post_json("/quests/%d/claim" % qid, {}, func(ok: bool, data: Variant, _c: int) -> void:
					var d: Dictionary = data as Dictionary
					_toast(str(d.get("message", d.get("detail", ""))))
					if ok:
						Sound.play_sfx("harvest")
						_apply_state(d["state"] as Dictionary, false)
						_open_quests_panel()
					else:
						Sound.play_sfx("error")
				)
			)
			row.add_child(cbtn)
		else:
			var act_lbl: Label = Label.new()
			act_lbl.text = "In Progress"
			act_lbl.custom_minimum_size = Vector2(115, 34)
			act_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			act_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			act_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			act_lbl.add_theme_font_size_override("font_size", 12)
			act_lbl.add_theme_color_override("font_color", Color(0.95, 0.82, 0.48))
			row.add_child(act_lbl)


func _open_inventory_panel() -> void:
	var p: Dictionary = state.get("player", {}) as Dictionary
	var used: int = int(p.get("Storage_Used", 0))
	var cap: int = maxi(1, int(p.get("Storage_Cap", 60)))
	_open_modal("Backpack  (%d / %d Capacity)" % [used, cap])

	# Clean capacity bar
	var cap_row: HBoxContainer = HBoxContainer.new()
	cap_row.add_theme_constant_override("separation", 10)
	var cap_lbl: Label = Label.new()
	cap_lbl.text = "Storage:"
	cap_lbl.add_theme_font_size_override("font_size", 13)
	cap_lbl.add_theme_color_override("font_color", Color(0.96, 0.90, 0.72))
	cap_row.add_child(cap_lbl)
	var cap_bar: ProgressBar = _make_hud_bar(Color(0.92, 0.72, 0.28) if used < cap * 0.85 else Color(0.90, 0.36, 0.28), 320.0)
	cap_bar.max_value = float(cap)
	cap_bar.value = float(used)
	cap_row.add_child(cap_bar)
	var cap_num: Label = Label.new()
	cap_num.text = "%d / %d items" % [used, cap]
	cap_num.add_theme_font_size_override("font_size", 12)
	cap_num.add_theme_color_override("font_color", Color(0.90, 0.86, 0.76))
	cap_row.add_child(cap_num)
	modal_body.add_child(cap_row)

	# Polished 6x4 Backpack Slot Grid (all 24 slots!)
	var by_slot: Dictionary = {}
	for iv: Variant in state.get("inventory", []) as Array:
		var it: Dictionary = iv as Dictionary
		by_slot[int(it["SlotNumber"])] = it

	var grid: GridContainer = GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	modal_body.add_child(grid)

	for slot_idx in range(24):
		var slot_btn: Button = Button.new()
		slot_btn.custom_minimum_size = Vector2(138, 86)

		var has_item: bool = by_slot.has(slot_idx)
		var nm: String = ""
		var qty: int = 0
		var cat: String = ""
		var is_tool: bool = false
		if has_item:
			var it2: Dictionary = by_slot[slot_idx] as Dictionary
			var rv: Variant = it2.get("ResourceName", null)
			if rv != null:
				nm = str(rv)
				cat = str(it2.get("Category", "resource"))
			else:
				nm = str(it2.get("ToolName", ""))
				is_tool = true
			qty = int(it2["Quantity"])

		var sb: StyleBoxTexture = StyleBoxTexture.new()
		sb.texture = slot_selected_tex if (nm != "" and nm == selected_hotbar_item) else slot_normal_tex
		sb.texture_margin_left = 4
		sb.texture_margin_right = 4
		sb.texture_margin_top = 4
		sb.texture_margin_bottom = 4
		slot_btn.add_theme_stylebox_override("normal", sb)
		slot_btn.add_theme_stylebox_override("hover", sb)
		slot_btn.add_theme_stylebox_override("pressed", sb)
		var sb_dim: StyleBoxTexture = sb.duplicate() as StyleBoxTexture
		sb_dim.modulate_color = Color(0.76, 0.72, 0.66, 0.75)
		slot_btn.add_theme_stylebox_override("disabled", sb_dim)

		if has_item:
			var vb: VBoxContainer = VBoxContainer.new()
			vb.set_anchors_preset(Control.PRESET_FULL_RECT)
			vb.alignment = BoxContainer.ALIGNMENT_CENTER
			vb.add_theme_constant_override("separation", 2)
			vb.mouse_filter = Control.MOUSE_FILTER_IGNORE

			var ic: TextureRect = TextureRect.new()
			ic.custom_minimum_size = Vector2(38, 38)
			ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.texture = _get_icon(nm)
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vb.add_child(ic)

			var display_nm: String = nm.replace("seeds_", "").replace("_basic", "").replace("_", " ").capitalize()
			if cat == "seed":
				display_nm += " Seed"
			var name_l: Label = Label.new()
			name_l.text = "%s" % display_nm
			name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			name_l.add_theme_font_size_override("font_size", 11)
			name_l.add_theme_color_override("font_color", Color(0.18, 0.12, 0.06))
			name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vb.add_child(name_l)

			var qty_l: Label = Label.new()
			qty_l.text = ("Tool" if is_tool else "x%d" % qty)
			qty_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			qty_l.add_theme_font_size_override("font_size", 10)
			qty_l.add_theme_color_override("font_color", Color(0.36, 0.24, 0.12))
			qty_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vb.add_child(qty_l)
			slot_btn.add_child(vb)

			var picked_nm: String = nm
			var picked_cat: String = cat
			var picked_qty: int = qty
			slot_btn.pressed.connect(func() -> void:
				Sound.play_sfx("click")
				selected_hotbar_item = picked_nm
				if picked_cat == "seed":
					_select_seed_by_name(picked_nm)
					_toast("Selected %s — click any empty unlocked plot to plant!" % picked_nm.replace("seeds_", "").capitalize())
				else:
					_toast("%s (x%d)" % [display_nm, picked_qty])
				_refresh_hotbar()
				_open_inventory_panel()
			)
		else:
			slot_btn.disabled = true
		grid.add_child(slot_btn)


# ==================== SQL ANALYTICS & CRUD DEMO ====================

func _format_cell_val(v: Variant) -> String:
	if v == null:
		return "-"
	if v is float:
		var fv: float = float(v)
		if is_equal_approx(fv, round(fv)):
			return str(int(round(fv)))
	return str(v)


func _render_sql_table(out_box: VBoxContainer, rows: Array, label_text: String) -> void:
	_clear(out_box)

	var bar: HBoxContainer = HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	var title_l: Label = Label.new()
	title_l.text = label_text
	title_l.add_theme_font_size_override("font_size", 13)
	title_l.add_theme_color_override("font_color", Color(1.0, 0.90, 0.56))
	bar.add_child(title_l)
	var cnt_l: Label = Label.new()
	cnt_l.text = "(%d rows)" % rows.size()
	cnt_l.add_theme_font_size_override("font_size", 11)
	cnt_l.add_theme_color_override("font_color", Color(0.76, 0.86, 0.72))
	bar.add_child(cnt_l)
	out_box.add_child(bar)

	if rows.is_empty():
		out_box.add_child(_text_lbl("No rows returned yet — play a bit and try again!"))
		return

	var first: Dictionary = rows[0] as Dictionary
	var cols: Array = first.keys()

	var sc: ScrollContainer = ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	out_box.add_child(sc)

	var tbl: GridContainer = GridContainer.new()
	tbl.columns = cols.size()
	tbl.add_theme_constant_override("h_separation", 2)
	tbl.add_theme_constant_override("v_separation", 2)
	sc.add_child(tbl)

	var hdr_sb: StyleBoxFlat = StyleBoxFlat.new()
	hdr_sb.bg_color = Color(0.28, 0.21, 0.13, 0.98)
	hdr_sb.content_margin_left = 8
	hdr_sb.content_margin_right = 8
	hdr_sb.content_margin_top = 4
	hdr_sb.content_margin_bottom = 4

	for col_k: Variant in cols:
		var hp: PanelContainer = PanelContainer.new()
		hp.add_theme_stylebox_override("panel", hdr_sb)
		var hl: Label = Label.new()
		hl.text = str(col_k)
		hl.add_theme_font_size_override("font_size", 11)
		hl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.56))
		hp.add_child(hl)
		tbl.add_child(hp)

	var even_sb: StyleBoxFlat = StyleBoxFlat.new()
	even_sb.bg_color = Color(0.18, 0.14, 0.10, 0.94)
	even_sb.content_margin_left = 8
	even_sb.content_margin_right = 8
	even_sb.content_margin_top = 3
	even_sb.content_margin_bottom = 3

	var odd_sb: StyleBoxFlat = StyleBoxFlat.new()
	odd_sb.bg_color = Color(0.14, 0.11, 0.08, 0.94)
	odd_sb.content_margin_left = 8
	odd_sb.content_margin_right = 8
	odd_sb.content_margin_top = 3
	odd_sb.content_margin_bottom = 3

	var max_rows: int = mini(rows.size(), 50)
	for ri in range(max_rows):
		var rdict: Dictionary = rows[ri] as Dictionary
		var rsb: StyleBoxFlat = even_sb if (ri % 2 == 0) else odd_sb
		for col_k2: Variant in cols:
			var cp: PanelContainer = PanelContainer.new()
			cp.add_theme_stylebox_override("panel", rsb)
			var cl: Label = Label.new()
			cl.text = _format_cell_val(rdict.get(col_k2, null))
			cl.add_theme_font_size_override("font_size", 11)
			cl.add_theme_color_override("font_color", Color(0.92, 0.90, 0.84))
			cp.add_child(cl)
			tbl.add_child(cp)


func _open_sql_panel() -> void:
	_open_modal("SQL Analytics & Live Database Inspector")

	# Styled dark SQL query preview box
	var sql_card: PanelContainer = PanelContainer.new()
	sql_card.add_theme_stylebox_override("panel", _wood_style(Color(0.10, 0.11, 0.13, 0.98)))
	modal_body.add_child(sql_card)
	var sql_view: TextEdit = TextEdit.new()
	sql_view.custom_minimum_size = Vector2(0, 74)
	sql_view.editable = false
	sql_view.placeholder_text = "Executed SQL query appears here..."
	sql_view.add_theme_color_override("font_readonly_color", Color(0.62, 0.94, 0.72))
	sql_card.add_child(sql_view)

	var out_box: VBoxContainer = VBoxContainer.new()
	out_box.add_theme_constant_override("separation", 6)

	# Section 1: Analytics Queries
	var a_card: PanelContainer = PanelContainer.new()
	a_card.add_theme_stylebox_override("panel", _wood_style(Color(0.20, 0.15, 0.10, 0.95)))
	modal_body.add_child(a_card)
	var av: VBoxContainer = VBoxContainer.new()
	av.add_theme_constant_override("separation", 6)
	a_card.add_child(av)
	var ah_l: Label = Label.new()
	ah_l.text = "Live SQL Analytics Queries"
	ah_l.add_theme_font_size_override("font_size", 13)
	ah_l.add_theme_color_override("font_color", Color(1.0, 0.90, 0.56))
	av.add_child(ah_l)

	var arow: HBoxContainer = HBoxContainer.new()
	arow.add_theme_constant_override("separation", 6)
	for qname: String in ["crop-profitability", "production-stats", "building-summary", "resource-flows", "economy-stats", "quest-summary"]:
		var qn: String = qname
		var qb: Button = Button.new()
		qb.text = qn.replace("-", " ").capitalize()
		qb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qb.add_theme_font_size_override("font_size", 11)
		qb.add_theme_stylebox_override("normal", _wood_style(Color(0.24, 0.34, 0.44, 0.95)))
		qb.add_theme_stylebox_override("hover", _wood_style(Color(0.32, 0.44, 0.56, 1.0)))
		qb.pressed.connect(func() -> void:
			Sound.play_sfx("click")
			Api.get_json("/analytics/" + qn, func(ok: bool, data: Variant, _c: int) -> void:
				var d: Dictionary = data as Dictionary
				if not ok:
					sql_view.text = str(d.get("detail", "Error"))
					return
				sql_view.text = "-- ANALYTICS: %s\n%s" % [qn, d.get("sql", "")]
				_render_sql_table(out_box, d.get("rows", []) as Array, "Result: %s" % qn.replace("-", " ").capitalize())
			)
		)
		arow.add_child(qb)
	av.add_child(arow)

	# Section 2: Live CRUD on Demo_Records
	var crud_card: PanelContainer = PanelContainer.new()
	crud_card.add_theme_stylebox_override("panel", _wood_style(Color(0.20, 0.15, 0.10, 0.95)))
	modal_body.add_child(crud_card)
	var cv: VBoxContainer = VBoxContainer.new()
	cv.add_theme_constant_override("separation", 6)
	crud_card.add_child(cv)
	var ch_l: Label = Label.new()
	ch_l.text = "Live CRUD Demo (Demo_Records)"
	ch_l.add_theme_font_size_override("font_size", 13)
	ch_l.add_theme_color_override("font_color", Color(1.0, 0.90, 0.56))
	cv.add_child(ch_l)

	var frow: HBoxContainer = HBoxContainer.new()
	frow.add_theme_constant_override("separation", 6)
	var id_e: LineEdit = LineEdit.new()
	id_e.placeholder_text = "ID"
	id_e.custom_minimum_size = Vector2(68, 0)
	var title_e: LineEdit = LineEdit.new()
	title_e.placeholder_text = "Title"
	title_e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cat_e: LineEdit = LineEdit.new()
	cat_e.placeholder_text = "Category"
	cat_e.text = "farming"
	cat_e.custom_minimum_size = Vector2(120, 0)
	var val_e: LineEdit = LineEdit.new()
	val_e.placeholder_text = "Value"
	val_e.text = "10"
	val_e.custom_minimum_size = Vector2(74, 0)
	var notes_e: LineEdit = LineEdit.new()
	notes_e.placeholder_text = "Notes (click any record below to load it into these fields)"
	frow.add_child(id_e)
	frow.add_child(title_e)
	frow.add_child(cat_e)
	frow.add_child(val_e)
	cv.add_child(frow)
	cv.add_child(notes_e)

	var refresh_demo: Callable = func() -> void:
		Api.get_json("/crud/records", func(ok: bool, data: Variant, _c: int) -> void:
			var d: Dictionary = data as Dictionary
			if not ok:
				sql_view.text = str(d.get("detail", "Error"))
				return
			sql_view.text = "-- READ Demo_Records\n" + str(d.get("sql", ""))
			_clear(out_box)
			var hdr_l: Label = Label.new()
			hdr_l.text = "Demo_Records (%d rows — click a row to edit or delete)" % (d.get("rows", []) as Array).size()
			hdr_l.add_theme_font_size_override("font_size", 12)
			hdr_l.add_theme_color_override("font_color", Color(1.0, 0.90, 0.56))
			out_box.add_child(hdr_l)
			for rv: Variant in d.get("rows", []) as Array:
				var r: Dictionary = rv as Dictionary
				var b: Button = Button.new()
				b.alignment = HORIZONTAL_ALIGNMENT_LEFT
				b.text = "#%s  |  %s  |  [%s]  |  val=%s  |  %s" % [_format_cell_val(r["Record_ID"]), r["Title"], r["Category"], _format_cell_val(r["Value_Int"]), r["Notes"]]
				b.add_theme_font_size_override("font_size", 11)
				b.add_theme_stylebox_override("normal", _wood_style(Color(0.16, 0.12, 0.09, 0.94)))
				b.add_theme_stylebox_override("hover", _wood_style(Color(0.28, 0.20, 0.13, 1.0)))
				b.pressed.connect(func() -> void:
					Sound.play_sfx("click")
					id_e.text = _format_cell_val(r["Record_ID"])
					title_e.text = str(r["Title"])
					cat_e.text = str(r["Category"])
					val_e.text = _format_cell_val(r["Value_Int"])
					notes_e.text = str(r["Notes"])
				)
				out_box.add_child(b)
		)

	var cbtns: HBoxContainer = HBoxContainer.new()
	cbtns.add_theme_constant_override("separation", 8)

	var btn_create: Button = Button.new()
	btn_create.text = "CREATE"
	btn_create.custom_minimum_size = Vector2(96, 30)
	btn_create.add_theme_font_size_override("font_size", 11)
	btn_create.add_theme_stylebox_override("normal", _wood_style(Color(0.24, 0.48, 0.22, 0.96)))
	btn_create.add_theme_stylebox_override("hover", _wood_style(Color(0.32, 0.60, 0.28, 1.0)))
	btn_create.pressed.connect(func() -> void:
		var body: Dictionary = {
			"title": title_e.text.strip_edges(),
			"category": cat_e.text.strip_edges(),
			"value_int": int(val_e.text) if val_e.text.is_valid_int() else 0,
			"notes": notes_e.text.strip_edges(),
		}
		Api.post_json("/crud/records", body, func(ok: bool, data: Variant, _c: int) -> void:
			var d: Dictionary = data as Dictionary
			if ok:
				Sound.play_sfx("click")
				sql_view.text = "-- CREATE\n" + str(d.get("sql", ""))
				refresh_demo.call()
			else:
				Sound.play_sfx("error")
				_toast(str(d.get("detail", "Create failed")))
		)
	)
	cbtns.add_child(btn_create)

	var btn_read: Button = Button.new()
	btn_read.text = "READ"
	btn_read.custom_minimum_size = Vector2(96, 30)
	btn_read.add_theme_font_size_override("font_size", 11)
	btn_read.add_theme_stylebox_override("normal", _wood_style(Color(0.22, 0.38, 0.56, 0.96)))
	btn_read.add_theme_stylebox_override("hover", _wood_style(Color(0.28, 0.48, 0.68, 1.0)))
	btn_read.pressed.connect(func() -> void: refresh_demo.call())
	cbtns.add_child(btn_read)

	var btn_update: Button = Button.new()
	btn_update.text = "UPDATE"
	btn_update.custom_minimum_size = Vector2(96, 30)
	btn_update.add_theme_font_size_override("font_size", 11)
	btn_update.add_theme_stylebox_override("normal", _wood_style(Color(0.56, 0.40, 0.16, 0.96)))
	btn_update.add_theme_stylebox_override("hover", _wood_style(Color(0.68, 0.49, 0.20, 1.0)))
	btn_update.pressed.connect(func() -> void:
		if not id_e.text.is_valid_int():
			Sound.play_sfx("error")
			_toast("Select a record or enter numeric ID")
			return
		var rid: int = int(id_e.text)
		var body: Dictionary = {
			"title": title_e.text.strip_edges(),
			"category": cat_e.text.strip_edges(),
			"value_int": int(val_e.text) if val_e.text.is_valid_int() else 0,
			"notes": notes_e.text.strip_edges(),
		}
		Api.put_json("/crud/records/%d" % rid, body, func(ok: bool, data: Variant, _c: int) -> void:
			var d: Dictionary = data as Dictionary
			if ok:
				Sound.play_sfx("click")
				sql_view.text = "-- UPDATE\n" + str(d.get("sql", ""))
				refresh_demo.call()
			else:
				Sound.play_sfx("error")
				_toast(str(d.get("detail", "Update failed")))
		)
	)
	cbtns.add_child(btn_update)

	var btn_delete: Button = Button.new()
	btn_delete.text = "DELETE"
	btn_delete.custom_minimum_size = Vector2(96, 30)
	btn_delete.add_theme_font_size_override("font_size", 11)
	btn_delete.add_theme_stylebox_override("normal", _wood_style(Color(0.54, 0.20, 0.18, 0.96)))
	btn_delete.add_theme_stylebox_override("hover", _wood_style(Color(0.66, 0.26, 0.22, 1.0)))
	btn_delete.pressed.connect(func() -> void:
		if not id_e.text.is_valid_int():
			Sound.play_sfx("error")
			_toast("Select a record or enter numeric ID")
			return
		var rid: int = int(id_e.text)
		Api.delete_json("/crud/records/%d" % rid, func(ok: bool, data: Variant, _c: int) -> void:
			var d: Dictionary = data as Dictionary
			if ok:
				Sound.play_sfx("click")
				sql_view.text = "-- DELETE\n" + str(d.get("sql", ""))
				refresh_demo.call()
			else:
				Sound.play_sfx("error")
				_toast(str(d.get("detail", "Delete failed")))
		)
	)
	cbtns.add_child(btn_delete)
	cv.add_child(cbtns)

	# Section 3: Table Inspector
	var i_card: PanelContainer = PanelContainer.new()
	i_card.add_theme_stylebox_override("panel", _wood_style(Color(0.20, 0.15, 0.10, 0.95)))
	modal_body.add_child(i_card)
	var irow: HBoxContainer = HBoxContainer.new()
	irow.add_theme_constant_override("separation", 10)
	i_card.add_child(irow)
	var il_l: Label = Label.new()
	il_l.text = "Inspect Table:"
	il_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	il_l.add_theme_font_size_override("font_size", 13)
	il_l.add_theme_color_override("font_color", Color(1.0, 0.90, 0.56))
	irow.add_child(il_l)

	var tbl_opt: OptionButton = OptionButton.new()
	tbl_opt.custom_minimum_size = Vector2(210, 28)
	var table_list: Array[String] = [
		"Resources", "Resources_SrcReq", "Buildings", "Buildings_Storage", "Buildings_Input",
		"Buildings_Output", "Building_Cost", "Building_Cost_Effort", "Player", "Base", "Plots",
		"Has", "Builds", "Tools", "Inventory", "MarketPlace", "FarmersShop", "HardwareDepot",
		"GeneralStore", "Trade", "Harvest_History", "Resource_Logs", "Quests", "Quest_Progress", "Demo_Records"
	]
	for tname: String in table_list:
		tbl_opt.add_item(tname)
	irow.add_child(tbl_opt)

	var btn_insp: Button = Button.new()
	btn_insp.text = "View Table"
	btn_insp.custom_minimum_size = Vector2(120, 30)
	btn_insp.add_theme_font_size_override("font_size", 11)
	btn_insp.add_theme_stylebox_override("normal", _wood_style(Color(0.36, 0.28, 0.18, 0.96)))
	btn_insp.add_theme_stylebox_override("hover", _wood_style(Color(0.46, 0.36, 0.22, 1.0)))
	btn_insp.pressed.connect(func() -> void:
		Sound.play_sfx("click")
		var tn: String = tbl_opt.get_item_text(tbl_opt.selected)
		Api.get_json("/crud/table/" + tn, func(ok: bool, data: Variant, _c: int) -> void:
			var d: Dictionary = data as Dictionary
			if not ok:
				sql_view.text = str(d.get("detail", "Error"))
				return
			sql_view.text = "-- INSPECT %s\n%s" % [tn, d.get("sql", "")]
			_render_sql_table(out_box, d.get("rows", []) as Array, "Table: %s" % tn)
		)
	)
	irow.add_child(btn_insp)

	var res_card: PanelContainer = PanelContainer.new()
	res_card.add_theme_stylebox_override("panel", _wood_style(Color(0.16, 0.12, 0.08, 0.95)))
	res_card.add_child(out_box)
	modal_body.add_child(res_card)

	refresh_demo.call()


# ==================== HELPERS ====================

func _toast(msg: String) -> void:
	if lbl_toast != null:
		lbl_toast.text = msg
		toast_timer = 4.0


func _wood_style(bg: Color) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Color(0.68, 0.5, 0.28, 0.95)
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 4
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	return sb


func _hud_lbl(txt: String) -> Label:
	var l: Label = Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", Color(1.0, 0.95, 0.82))
	return l


func _text_lbl(txt: String) -> Label:
	var l: Label = Label.new()
	l.text = txt
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", Color(0.95, 0.93, 0.86))
	return l


func _btn(txt: String, cb: Callable) -> Button:
	var b: Button = Button.new()
	b.text = txt
	b.add_theme_font_size_override("font_size", 10)
	b.pressed.connect(cb)
	return b


func _clear(node: Node) -> void:
	for c: Node in node.get_children():
		c.queue_free()


func _load_tex(path: String) -> Texture2D:
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


func _get_icon(item_name: String) -> Texture2D:
	if custom_icon_tex.has(item_name):
		return custom_icon_tex[item_name] as Texture2D
	if icon_cache.has(item_name):
		return icon_cache[item_name] as Texture2D
	var candidates: Array[String] = [
		"res://assets/items/seeds/%s.png" % item_name,
		"res://assets/items/produce/%s.png" % item_name,
		"res://assets/items/resources/%s.png" % item_name,
		"res://assets/items/tools/%s.png" % item_name,
		"res://assets/items/misc/%s.png" % item_name,
	]
	for p: String in candidates:
		if ResourceLoader.exists(p):
			var t: Texture2D = load(p) as Texture2D
			icon_cache[item_name] = t
			return t
	icon_cache[item_name] = null
	return null
