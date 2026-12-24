extends Area2D
## Harvestable tree or stone/iron boulder in the Forest / Quarry.
## Solid (not walkable) when full; click or press ENTER nearby to harvest.
## Turns into stump/rubble (walkable) and regrows after cooldown.

signal node_harvested(resource_name: String)

var resource_name: String = "wood"
var full_tex_path: String = "res://assets/environment/forest_trees/oak_spring.png"
var depleted_tex_path: String = "res://assets/generated/tree_stump.png"
var full_scale: Vector2 = Vector2(1.45, 1.45)
var depleted_scale: Vector2 = Vector2(1.1, 1.1)
var respawn_sec: float = 12.0
var solid_size: Vector2 = Vector2(36, 22)
var solid_offset: Vector2 = Vector2(0, 2)

var sprite: Sprite2D
var label: Label
var solid_shape: CollisionShape2D
var cooldown: float = 0.0
var is_depleted: bool = false


func _ready() -> void:
	input_pickable = true

	sprite = Sprite2D.new()
	sprite.texture = load(full_tex_path) as Texture2D
	sprite.scale = full_scale
	sprite.position = Vector2(0, -18)
	add_child(sprite)

	label = Label.new()
	label.position = Vector2(-50, 14)
	label.size = Vector2(100, 18)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 9)
	label.add_theme_color_override("font_color", Color(1.0, 0.96, 0.8))
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)

	# Click hit area
	var shape: CollisionShape2D = CollisionShape2D.new()
	var rect: RectangleShape2D = RectangleShape2D.new()
	rect.size = Vector2(60, 64)
	shape.shape = rect
	shape.position = Vector2(0, -12)
	add_child(shape)

	# Solid physics blocker so player cannot walk through trees or rocks
	var blocker: StaticBody2D = StaticBody2D.new()
	solid_shape = CollisionShape2D.new()
	var srect: RectangleShape2D = RectangleShape2D.new()
	srect.size = solid_size
	solid_shape.shape = srect
	solid_shape.position = solid_offset
	blocker.add_child(solid_shape)
	add_child(blocker)


func _process(delta: float) -> void:
	if is_depleted:
		cooldown -= delta
		if cooldown <= 0.0:
			is_depleted = false
			sprite.texture = load(full_tex_path) as Texture2D
			sprite.scale = full_scale
			label.text = ""
			if solid_shape != null:
				solid_shape.set_deferred("disabled", false)
		else:
			label.text = "%ds" % int(ceil(cooldown))


func _input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not is_depleted:
			harvest()


func harvest() -> bool:
	if is_depleted:
		return false
	deplete()
	node_harvested.emit(resource_name)
	return true


func deplete() -> void:
	is_depleted = true
	cooldown = respawn_sec
	sprite.texture = load(depleted_tex_path) as Texture2D
	sprite.scale = depleted_scale
	label.text = "%ds" % int(respawn_sec)
	if solid_shape != null:
		solid_shape.set_deferred("disabled", true)
