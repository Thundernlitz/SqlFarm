extends Area2D
## Single plot tile on the 8x6 settlement & farm grid.
## Displays textured tilled/wet soil, lock status, growth progress bar, ripe glow, or placed building.

signal tile_clicked(gx: int, gy: int)

const TILE_SIZE: float = 64.0

var gx: int = 0
var gy: int = 0
var data: Dictionary = {}
var current_season: String = "spring"
var is_selected: bool = false
var is_hovered: bool = false
var unlock_cost: int = 35

var bg_rect: ColorRect
var soil_sprite: Sprite2D
var wet_sprite: Sprite2D
var border_rect: ReferenceRect
var entity_sprite: Sprite2D
var prog_bg: ColorRect
var prog_fill: ColorRect
var tag_label: Label

var _ripe_pulse: float = 0.0
var _watered_unix: float = 0.0
var _effective_grow_sec: float = 18.0
var _is_growing_watered: bool = false
var _is_ripe: bool = false

static var _tex_cache: Dictionary = {}
static var _tilled_tex: AtlasTexture = null
static var _wet_tex: AtlasTexture = null
static var _custom_building_tex: Dictionary = {}

const SOIL_TINTS: Dictionary = {
	"fertile": Color(0.82, 0.72, 0.60, 1.0),
	"normal": Color(1.00, 0.94, 0.86, 1.0),
	"dry": Color(1.16, 1.04, 0.82, 1.0),
	"rocky": Color(0.76, 0.78, 0.82, 1.0),
	"sandy": Color(1.20, 1.14, 0.86, 1.0),
}

const SOIL_GROW_MULT: Dictionary = {
	"fertile": 1.35,
	"normal": 1.0,
	"dry": 0.78,
	"rocky": 0.65,
	"sandy": 0.85,
}


func _ready() -> void:
	input_pickable = true
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)

	_ensure_shared_textures()

	bg_rect = ColorRect.new()
	bg_rect.position = Vector2(2, 2)
	bg_rect.size = Vector2(TILE_SIZE - 4, TILE_SIZE - 4)
	bg_rect.color = Color(0.32, 0.22, 0.14)
	bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg_rect)

	soil_sprite = Sprite2D.new()
	soil_sprite.position = Vector2(TILE_SIZE * 0.5, TILE_SIZE * 0.5)
	soil_sprite.scale = Vector2(3.75, 3.75)
	if _tilled_tex != null:
		soil_sprite.texture = _tilled_tex
	add_child(soil_sprite)

	wet_sprite = Sprite2D.new()
	wet_sprite.position = Vector2(TILE_SIZE * 0.5, TILE_SIZE * 0.5)
	wet_sprite.scale = Vector2(3.75, 3.75)
	wet_sprite.visible = false
	if _wet_tex != null:
		wet_sprite.texture = _wet_tex
	add_child(wet_sprite)

	entity_sprite = Sprite2D.new()
	entity_sprite.position = Vector2(TILE_SIZE * 0.5, TILE_SIZE * 0.36)
	entity_sprite.visible = false
	add_child(entity_sprite)

	# Mini growth progress bar for active crops (tucked neatly above the label)
	prog_bg = ColorRect.new()
	prog_bg.position = Vector2(7, TILE_SIZE - 20)
	prog_bg.size = Vector2(TILE_SIZE - 14, 4)
	prog_bg.color = Color(0.08, 0.06, 0.04, 0.75)
	prog_bg.visible = false
	prog_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(prog_bg)

	prog_fill = ColorRect.new()
	prog_fill.position = Vector2(8, TILE_SIZE - 19)
	prog_fill.size = Vector2(0, 2)
	prog_fill.color = Color(0.45, 0.92, 0.40, 1.0)
	prog_fill.visible = false
	prog_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(prog_fill)

	tag_label = Label.new()
	tag_label.position = Vector2(2, TILE_SIZE - 16)
	tag_label.size = Vector2(TILE_SIZE - 4, 15)
	tag_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag_label.add_theme_font_size_override("font_size", 9)
	tag_label.add_theme_color_override("font_color", Color(1.0, 0.96, 0.85))
	tag_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.92))
	tag_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tag_label)

	border_rect = ReferenceRect.new()
	border_rect.size = Vector2(TILE_SIZE, TILE_SIZE)
	border_rect.editor_only = false
	border_rect.border_width = 1.5
	border_rect.border_color = Color(0.25, 0.18, 0.1, 0.65)
	border_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(border_rect)

	var shape: CollisionShape2D = CollisionShape2D.new()
	var rect: RectangleShape2D = RectangleShape2D.new()
	rect.size = Vector2(TILE_SIZE, TILE_SIZE)
	shape.shape = rect
	shape.position = Vector2(TILE_SIZE * 0.5, TILE_SIZE * 0.5)
	add_child(shape)


func _process(delta: float) -> void:
	if _is_ripe:
		_ripe_pulse += delta * 4.5
		if border_rect != null and not is_selected:
			var glow: float = 0.55 + 0.45 * sin(_ripe_pulse)
			border_rect.border_width = 2.4
			border_rect.border_color = Color(0.55, 1.0, 0.42, glow)
	elif _is_growing_watered and prog_fill != null:
		var now_unix: float = Time.get_unix_time_from_system()
		var elapsed: float = clampf(now_unix - _watered_unix, 0.0, _effective_grow_sec)
		var frac: float = clampf(elapsed / maxf(1.0, _effective_grow_sec), 0.0, 1.0)
		var max_w: float = TILE_SIZE - 16.0
		prog_fill.size.x = max_w * frac
		prog_fill.color = Color(0.38, 0.88, 1.0) if frac < 0.85 else Color(0.55, 1.0, 0.42)
		var remain: int = maxi(0, int(ceil(_effective_grow_sec - elapsed)))
		var rname_v: Variant = data.get("ResourceName", "")
		var crop: String = str(rname_v).replace("seeds_", "").substr(0, 3).to_upper()
		if remain > 0:
			tag_label.text = "%s %ds" % [crop, remain]
		else:
			tag_label.text = "RIPE!"


func _on_mouse_entered() -> void:
	is_hovered = true
	_refresh_border()


func _on_mouse_exited() -> void:
	is_hovered = false
	_refresh_border()


func _input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			tile_clicked.emit(gx, gy)


func set_selected(sel: bool) -> void:
	is_selected = sel
	if not data.is_empty() and int(data.get("Is_Unlocked", 0)) == 0:
		if is_selected:
			tag_label.text = "LOCK %dg" % unlock_cost
			tag_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.42, 0.95))
		else:
			tag_label.text = "LOCKED"
			tag_label.add_theme_color_override("font_color", Color(0.76, 0.72, 0.66, 0.52))
	_refresh_border()


func set_current_season(season: String) -> void:
	current_season = season


func set_unlock_cost(cost: int) -> void:
	unlock_cost = cost
	if not data.is_empty():
		update_from_db(data)


func _refresh_border() -> void:
	if border_rect == null:
		return
	if is_selected:
		border_rect.border_width = 3.0
		border_rect.border_color = Color(1.0, 0.86, 0.22, 1.0)
	elif is_hovered:
		border_rect.border_width = 2.2
		border_rect.border_color = Color(1.0, 0.96, 0.72, 0.92)
	elif not _is_ripe:
		border_rect.border_width = 1.5
		border_rect.border_color = Color(0.25, 0.18, 0.1, 0.55)


func update_from_db(plot_data: Dictionary) -> void:
	data = plot_data
	_is_growing_watered = false
	_is_ripe = false
	prog_bg.visible = false
	prog_fill.visible = false

	var unlocked: bool = int(plot_data.get("Is_Unlocked", 0)) == 1
	var soil: String = str(plot_data.get("Type", "normal"))
	var water_pct: int = int(plot_data.get("Water_PCT", 0))
	var nutrient_pct: int = int(plot_data.get("Nutrient_PCT", 100))
	var bname_v: Variant = plot_data.get("BuildingName", null)
	var rname_v: Variant = plot_data.get("ResourceName", null)
	var stage: int = int(plot_data.get("Growth_Stage", 0))

	var tint: Color = SOIL_TINTS.get(soil, Color.WHITE) as Color
	if not unlocked:
		soil_sprite.modulate = tint.darkened(0.50)
		wet_sprite.visible = false
		entity_sprite.visible = false
		if is_selected:
			tag_label.text = "LOCK %dg" % unlock_cost
			tag_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.42, 0.95))
		else:
			tag_label.text = "LOCKED"
			tag_label.add_theme_color_override("font_color", Color(0.76, 0.72, 0.66, 0.52))
		_refresh_border()
		return

	soil_sprite.modulate = tint
	if water_pct > 0 and bname_v == null:
		wet_sprite.visible = true
		wet_sprite.modulate = Color(1.0, 1.0, 1.0, clampf(float(water_pct) / 115.0, 0.35, 0.95))
	else:
		wet_sprite.visible = false

	# Building placed on tile
	if bname_v != null and str(bname_v) != "":
		var bname: String = str(bname_v)
		var btex: Texture2D = _get_building_tex(bname)
		if btex != null:
			entity_sprite.texture = btex
			if bname == "House":
				entity_sprite.scale = Vector2(0.82, 0.82)
			elif bname == "Market":
				entity_sprite.scale = Vector2(0.62, 0.62)
			else:
				entity_sprite.scale = Vector2(1.5, 1.5)
			entity_sprite.visible = true
		else:
			entity_sprite.visible = false
		if bname == "House":
			tag_label.text = "HOME PLOT"
		else:
			tag_label.text = bname.to_upper()
		tag_label.add_theme_color_override("font_color", Color(1.0, 0.89, 0.45))
		_refresh_border()
		return

	# Crop planted on tile
	if rname_v != null and str(rname_v) != "":
		var crop: String = str(rname_v).replace("seeds_", "")
		var ctex: Texture2D = _get_crop_tex(crop, stage)
		if ctex != null:
			entity_sprite.texture = ctex
			entity_sprite.scale = Vector2(1.38, 1.38)
			entity_sprite.visible = true
		else:
			entity_sprite.visible = false

		if stage >= 5:
			_is_ripe = true
			tag_label.text = "RIPE!"
			tag_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.42))
		elif water_pct <= 0:
			if stage > 0:
				prog_bg.visible = true
				prog_fill.visible = true
				prog_fill.size.x = (TILE_SIZE - 16.0) * (float(stage) / 5.0)
				prog_fill.color = Color(1.0, 0.65, 0.30)
			tag_label.text = "DRY %s %d" % [crop.substr(0, 3).to_upper(), stage]
			tag_label.add_theme_color_override("font_color", Color(1.0, 0.72, 0.42))
		else:
			prog_bg.visible = true
			prog_fill.visible = true
			var grow_time: float = maxf(1.0, float(plot_data.get("GrowTime", 18)))
			var crop_season: String = str(plot_data.get("Crop_Season", "all"))
			var s_mult: float = float(SOIL_GROW_MULT.get(soil, 1.0))
			var sea_mult: float = 1.25 if (crop_season == current_season or crop_season == "all") else 0.75
			var n_mult: float = 0.65 + 0.35 * (float(nutrient_pct) / 100.0)
			_effective_grow_sec = maxf(4.0, grow_time / (s_mult * sea_mult * n_mult))
			var watered_str: Variant = plot_data.get("Watered_At", null)
			if watered_str != null and str(watered_str) != "":
				_watered_unix = Time.get_unix_time_from_datetime_string(str(watered_str).replace(" ", "T") + "Z")
				_is_growing_watered = true
			else:
				prog_fill.size.x = (TILE_SIZE - 16.0) * (float(stage) / 5.0)
				tag_label.text = "%s %d/5" % [crop.substr(0, 3).to_upper(), stage]
			tag_label.add_theme_color_override("font_color", Color(0.86, 0.96, 1.0))
		_refresh_border()
		return

	# Empty unlocked tile
	entity_sprite.visible = false
	tag_label.text = soil.capitalize()
	tag_label.add_theme_color_override("font_color", Color(0.95, 0.92, 0.82))
	_refresh_border()


func _ensure_shared_textures() -> void:
	if _tilled_tex == null and ResourceLoader.exists("res://assets/environment/Terrain/terrain_spring.png"):
		var sheet: Texture2D = load("res://assets/environment/Terrain/terrain_spring.png") as Texture2D
		_tilled_tex = AtlasTexture.new()
		_tilled_tex.atlas = sheet
		_tilled_tex.region = Rect2(14 * 16, 22 * 16, 16, 16)
		_wet_tex = AtlasTexture.new()
		_wet_tex.atlas = sheet
		_wet_tex.region = Rect2(14 * 16, 25 * 16, 16, 16)
	if _custom_building_tex.is_empty():
		_custom_building_tex["Warehouse"] = _make_warehouse_tex()
		_custom_building_tex["Well"] = _make_well_tex()
		_custom_building_tex["Sawmill"] = _make_sawmill_tex()
		_custom_building_tex["Market"] = ArtTextures.make_textured_building_tex("GeneralStore")


func _get_building_tex(bname: String) -> Texture2D:
	if bname == "House":
		return _get_tex("res://assets/buildings/farmhouse_1.png")
	if _custom_building_tex.has(bname):
		return _custom_building_tex[bname] as Texture2D
	return null


func _make_warehouse_tex() -> ImageTexture:
	var img: Image = Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	# Red/terracotta barn roof
	for y in range(4, 15):
		var pad: int = maxi(0, 13 - y)
		for x in range(2 + pad, 30 - pad):
			var col: Color = Color(0.68, 0.24, 0.18) if (y % 3 != 0) else Color(0.56, 0.18, 0.14)
			img.set_pixel(x, y, col)
	# Timber walls
	for y in range(15, 29):
		for x in range(5, 27):
			var wall: Color = Color(0.64, 0.44, 0.26) if (x % 4 != 0) else Color(0.50, 0.34, 0.19)
			img.set_pixel(x, y, wall)
	# Double door
	for y in range(19, 29):
		for x in range(11, 21):
			var dcol: Color = Color(0.40, 0.26, 0.14)
			if x == 11 or x == 20 or y == 19 or x == 15 or x == 16:
				dcol = Color(0.84, 0.68, 0.42)
			img.set_pixel(x, y, dcol)
	# Trim roof edge
	for x in range(4, 28):
		img.set_pixel(x, 14, Color(0.88, 0.78, 0.60))
	return ImageTexture.create_from_image(img)


func _make_well_tex() -> ImageTexture:
	var img: Image = Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	# Little wooden roof
	for y in range(4, 11):
		var pad: int = maxi(0, 9 - y)
		for x in range(5 + pad, 27 - pad):
			img.set_pixel(x, y, Color(0.58, 0.36, 0.20) if y % 2 == 0 else Color(0.46, 0.28, 0.14))
	# Roof posts
	for y in range(11, 20):
		img.set_pixel(8, y, Color(0.46, 0.30, 0.16))
		img.set_pixel(9, y, Color(0.58, 0.38, 0.22))
		img.set_pixel(22, y, Color(0.58, 0.38, 0.22))
		img.set_pixel(23, y, Color(0.46, 0.30, 0.16))
	# Stone well ring
	for y in range(19, 29):
		for x in range(7, 25):
			var stone: Color = Color(0.58, 0.60, 0.64) if ((x + y * 2) % 3 != 0) else Color(0.45, 0.47, 0.52)
			img.set_pixel(x, y, stone)
	# Shimmering water inside rim
	for y in range(19, 22):
		for x in range(9, 23):
			img.set_pixel(x, y, Color(0.24, 0.62, 0.90) if (x + y) % 4 != 0 else Color(0.56, 0.84, 1.0))
	return ImageTexture.create_from_image(img)


func _make_sawmill_tex() -> ImageTexture:
	var img: Image = Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	# Shed roof
	for y in range(6, 13):
		for x in range(3, 29):
			img.set_pixel(x, y, Color(0.42, 0.50, 0.54) if y % 2 == 0 else Color(0.32, 0.40, 0.44))
	# Wooden base & stacked logs
	for y in range(13, 28):
		for x in range(5, 27):
			img.set_pixel(x, y, Color(0.58, 0.39, 0.22) if y < 22 else Color(0.44, 0.28, 0.15))
	# Spinning steel saw blade circle (right side)
	for y in range(15, 25):
		for x in range(16, 26):
			var dx: float = float(x) - 20.5
			var dy: float = float(y) - 19.5
			var d: float = sqrt(dx * dx + dy * dy)
			if d <= 4.6:
				img.set_pixel(x, y, Color(0.84, 0.88, 0.92) if d > 1.5 else Color(0.35, 0.38, 0.42))
	# Timber log on table
	for y in range(20, 24):
		for x in range(6, 17):
			img.set_pixel(x, y, Color(0.76, 0.56, 0.32) if y != 20 else Color(0.86, 0.68, 0.42))
	return ImageTexture.create_from_image(img)


func _get_crop_tex(crop: String, stage: int) -> Texture2D:
	var names: Array[String] = ["seed", "sprout", "small", "medium", "large", "ripe"]
	var sn: String = names[clampi(stage, 0, 5)]
	var path: String = "res://assets/crops/%s_%s.png" % [crop, sn]
	if not ResourceLoader.exists(path):
		if stage >= 5:
			path = "res://assets/items/produce/%s.png" % crop
		else:
			path = "res://assets/crops/carrot_%s.png" % sn
	return _get_tex(path)


func _get_tex(path: String) -> Texture2D:
	if path == "":
		return null
	if not _tex_cache.has(path):
		if ResourceLoader.exists(path):
			_tex_cache[path] = load(path) as Texture2D
		else:
			_tex_cache[path] = null
	return _tex_cache[path] as Texture2D
