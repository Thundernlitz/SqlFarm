extends Area2D
## Harvestable tree or stone/iron boulder in the Forest / Quarry.
## Solid (not walkable) when full; click or press ENTER nearby to harvest.
## Plays shake + particle puff + SFX, turns into stump/rubble (walkable), and regrows.

signal node_harvested(resource_name: String, world_pos: Vector2)

var resource_name: String = "wood"
var full_tex_path: String = "res://assets/environment/forest_trees/oak_spring.png"
var custom_full_tex: Texture2D = null
var depleted_tex_path: String = "res://assets/generated/tree_stump.png"
var custom_depleted_tex: Texture2D = null
var full_scale: Vector2 = Vector2(1.45, 1.45)
var depleted_scale: Vector2 = Vector2(1.1, 1.1)
var respawn_sec: float = 12.0
var solid_size: Vector2 = Vector2(36, 22)
var solid_offset: Vector2 = Vector2(0, 2)
var is_seasonal_oak: bool = false

var sprite: Sprite2D
var label: Label
var solid_shape: CollisionShape2D
var cooldown: float = 0.0
var is_depleted: bool = false
var _hovered: bool = false
var _base_sprite_pos: Vector2 = Vector2(0, -18)


func _ready() -> void:
	input_pickable = true
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)

	sprite = Sprite2D.new()
	sprite.texture = custom_full_tex if custom_full_tex != null else (load(full_tex_path) as Texture2D)
	sprite.scale = full_scale
	sprite.position = _base_sprite_pos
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


func get_outline_sprite() -> Sprite2D:
	return sprite


func set_seasonal_texture(tex_path: String) -> void:
	full_tex_path = tex_path
	custom_full_tex = null
	if not is_depleted and sprite != null and ResourceLoader.exists(tex_path):
		sprite.texture = load(tex_path) as Texture2D


func set_custom_full_texture(tex: Texture2D) -> void:
	custom_full_tex = tex
	if not is_depleted and sprite != null and tex != null:
		sprite.texture = tex


func _process(delta: float) -> void:
	if is_depleted:
		cooldown -= delta
		if cooldown <= 0.0:
			is_depleted = false
			sprite.texture = custom_full_tex if custom_full_tex != null else (load(full_tex_path) as Texture2D)
			sprite.scale = full_scale
			label.text = ""
			if solid_shape != null:
				solid_shape.set_deferred("disabled", false)
		else:
			label.text = "%ds" % int(ceil(cooldown))


func _on_mouse_entered() -> void:
	_hovered = true
	if not is_depleted and sprite != null:
		sprite.modulate = Color(1.15, 1.15, 1.05)


func _on_mouse_exited() -> void:
	_hovered = false
	if sprite != null:
		sprite.modulate = Color.WHITE


func _input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not is_depleted:
			harvest()


func harvest() -> bool:
	if is_depleted:
		return false
	_play_hit_fx()
	if resource_name == "wood":
		Sound.play_sfx("chop")
	else:
		Sound.play_sfx("mine")
	deplete()
	node_harvested.emit(resource_name, global_position + Vector2(0, -24))
	return true


func _play_hit_fx() -> void:
	# Quick shake tween
	var tw: Tween = create_tween()
	tw.tween_property(sprite, "position", _base_sprite_pos + Vector2(-5, 0), 0.04)
	tw.tween_property(sprite, "position", _base_sprite_pos + Vector2(5, 0), 0.05)
	tw.tween_property(sprite, "position", _base_sprite_pos + Vector2(-3, 0), 0.04)
	tw.tween_property(sprite, "position", _base_sprite_pos, 0.04)

	# Lightweight burst of pixel particles (leaves for trees, dust/sparks for rocks)
	var p_colors: Array[Color]
	if resource_name == "wood":
		p_colors = [Color(0.32, 0.68, 0.24), Color(0.48, 0.80, 0.30), Color(0.58, 0.38, 0.20)]
	elif resource_name == "iron_ore":
		p_colors = [Color(0.95, 0.78, 0.32), Color(0.72, 0.72, 0.76), Color(1.0, 0.92, 0.56)]
	else:
		p_colors = [Color(0.68, 0.68, 0.72), Color(0.52, 0.52, 0.56), Color(0.84, 0.84, 0.86)]

	for i in range(8):
		var dot: ColorRect = ColorRect.new()
		dot.size = Vector2(5, 5)
		dot.position = Vector2(-2.5, -24)
		dot.color = p_colors[i % p_colors.size()]
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(dot)

		var ang: float = randf_range(0.0, TAU)
		var dist: float = randf_range(18.0, 44.0)
		var target: Vector2 = dot.position + Vector2(cos(ang) * dist, sin(ang) * dist - 14.0)
		var ptw: Tween = create_tween()
		ptw.set_parallel(true)
		ptw.tween_property(dot, "position", target, 0.42).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		ptw.tween_property(dot, "modulate:a", 0.0, 0.42)
		ptw.chain().tween_callback(dot.queue_free)


func deplete() -> void:
	is_depleted = true
	cooldown = respawn_sec
	sprite.modulate = Color.WHITE
	sprite.texture = custom_depleted_tex if custom_depleted_tex != null else (load(depleted_tex_path) as Texture2D)
	sprite.scale = depleted_scale
	label.text = "%ds" % int(respawn_sec)
	if solid_shape != null:
		solid_shape.set_deferred("disabled", true)
