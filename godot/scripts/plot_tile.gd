extends Area2D
## Single plot tile on the 8x6 settlement & farm grid.
## Displays soil type, lock status, water moisture, crop stage, or placed building.

signal tile_clicked(gx: int, gy: int)

const TILE_SIZE: float = 64.0

var gx: int = 0
var gy: int = 0
var data: Dictionary = {}

var bg_rect: ColorRect
var water_rect: ColorRect
var border_rect: ReferenceRect
var entity_sprite: Sprite2D
var tag_label: Label

static var _tex_cache: Dictionary = {}

const SOIL_COLORS: Dictionary = {
	"fertile": Color(0.38, 0.25, 0.14, 1.0),
	"normal": Color(0.54, 0.37, 0.21, 1.0),
	"dry": Color(0.68, 0.52, 0.32, 1.0),
	"rocky": Color(0.45, 0.45, 0.47, 1.0),
	"sandy": Color(0.76, 0.67, 0.42, 1.0),
}

const BUILDING_SPRITES: Dictionary = {
	"House": "res://assets/buildings/farmhouse_1.png",
	"Warehouse": "res://assets/environment/storage_furniture/chest_wood.png",
	"Well": "res://assets/environment/field_furniture/sprinkler_basic.png",
	"Sawmill": "res://assets/environment/storage_furniture/crate.png",
	"Market": "res://assets/environment/storage_furniture/shipping_crate.png",
}


func _ready() -> void:
	input_pickable = true

	bg_rect = ColorRect.new()
	bg_rect.position = Vector2(2, 2)
	bg_rect.size = Vector2(TILE_SIZE - 4, TILE_SIZE - 4)
	bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg_rect)

	water_rect = ColorRect.new()
	water_rect.position = Vector2(2, 2)
	water_rect.size = Vector2(TILE_SIZE - 4, TILE_SIZE - 4)
	water_rect.color = Color(0.08, 0.06, 0.04, 0.45)
	water_rect.visible = false
	water_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(water_rect)

	entity_sprite = Sprite2D.new()
	entity_sprite.position = Vector2(TILE_SIZE * 0.5, TILE_SIZE * 0.44)
	entity_sprite.visible = false
	add_child(entity_sprite)

	tag_label = Label.new()
	tag_label.position = Vector2(2, TILE_SIZE - 16)
	tag_label.size = Vector2(TILE_SIZE - 4, 15)
	tag_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag_label.add_theme_font_size_override("font_size", 9)
	tag_label.add_theme_color_override("font_color", Color(1.0, 0.96, 0.85))
	tag_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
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


func _input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			tile_clicked.emit(gx, gy)


func set_selected(sel: bool) -> void:
	if border_rect == null:
		return
	border_rect.border_width = 3.0 if sel else 1.5
	border_rect.border_color = Color(1.0, 0.86, 0.22, 1.0) if sel else Color(0.25, 0.18, 0.1, 0.65)


func update_from_db(plot_data: Dictionary) -> void:
	data = plot_data
	var unlocked: bool = int(plot_data.get("Is_Unlocked", 0)) == 1
	var soil: String = str(plot_data.get("Type", "normal"))
	var water_pct: int = int(plot_data.get("Water_PCT", 0))
	var bname_v: Variant = plot_data.get("BuildingName", null)
	var rname_v: Variant = plot_data.get("ResourceName", null)
	var stage: int = int(plot_data.get("Growth_Stage", 0))

	var base_col: Color = SOIL_COLORS.get(soil, Color(0.54, 0.37, 0.21)) as Color
	if not unlocked:
		bg_rect.color = base_col.darkened(0.42)
		water_rect.visible = false
		entity_sprite.visible = false
		tag_label.text = "LOCKED"
		tag_label.add_theme_color_override("font_color", Color(0.85, 0.82, 0.76))
		return

	bg_rect.color = base_col
	water_rect.visible = water_pct > 0 and bname_v == null
	water_rect.color = Color(0.08, 0.06, 0.04, clampf(float(water_pct) / 160.0, 0.15, 0.52))

	# Building placed on tile
	if bname_v != null and str(bname_v) != "":
		var bname: String = str(bname_v)
		var btex: Texture2D = _get_tex(str(BUILDING_SPRITES.get(bname, "")))
		if btex != null:
			entity_sprite.texture = btex
			entity_sprite.scale = Vector2(0.9, 0.9) if bname == "House" else Vector2(1.45, 1.45)
			entity_sprite.visible = true
		else:
			entity_sprite.visible = false
		tag_label.text = bname.to_upper()
		tag_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.45))
		return

	# Crop planted on tile
	if rname_v != null and str(rname_v) != "":
		var crop: String = str(rname_v).replace("seeds_", "")
		var ctex: Texture2D = _get_crop_tex(crop, stage)
		if ctex != null:
			entity_sprite.texture = ctex
			entity_sprite.scale = Vector2(1.35, 1.35)
			entity_sprite.visible = true
		else:
			entity_sprite.visible = false
		if stage >= 5:
			tag_label.text = "RIPE!"
			tag_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.42))
		elif water_pct <= 0:
			tag_label.text = "DRY %d/5" % stage
			tag_label.add_theme_color_override("font_color", Color(1.0, 0.65, 0.38))
		else:
			tag_label.text = "%s %d/5" % [crop.substr(0, 3).to_upper(), stage]
			tag_label.add_theme_color_override("font_color", Color(0.85, 0.96, 1.0))
		return

	# Empty unlocked tile
	entity_sprite.visible = false
	tag_label.text = soil.substr(0, 4).to_upper()
	tag_label.add_theme_color_override("font_color", Color(0.95, 0.92, 0.82))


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
