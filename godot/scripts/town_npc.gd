extends CharacterBody2D
## Wandering animated NPC enclosed inside Riverbrook Town.
## Alternates between idle and random walking inside wander_bounds using farmer_a_sampler.png.

signal npc_interacted()

var tint: Color = Color.WHITE
var caption: String = "NPC"
var wander_bounds: Rect2 = Rect2(1540, 360, 820, 300)
var walk_speed: float = 55.0
var paused: bool = false

var sprite: Sprite2D
var label: Label
var target_pos: Vector2 = Vector2.ZERO
var is_walking: bool = false
var wait_timer: float = 1.5
var walk_timer: float = 0.0
var facing: String = "down"
var anim_frame: int = 0
var anim_timer: float = 0.0

var rng: RandomNumberGenerator = RandomNumberGenerator.new()

const DIR_OFFSET: Dictionary = {
	"down": 0,
	"up": 1,
	"right": 2,
	"left": 3,
}


func _ready() -> void:
	rng.randomize()
	target_pos = position
	wait_timer = rng.randf_range(0.8, 2.8)

	sprite = Sprite2D.new()
	sprite.texture = load("res://assets/characters/farmer_a_sampler.png") as Texture2D
	sprite.hframes = 6
	sprite.vframes = 16
	sprite.scale = Vector2(1.45, 1.45)
	sprite.offset = Vector2(0, -18)
	sprite.modulate = tint
	add_child(sprite)

	# Solid collider at feet so NPC is not walkable and stays inside bounds
	var cs: CollisionShape2D = CollisionShape2D.new()
	var cap: CircleShape2D = CircleShape2D.new()
	cap.radius = 12.0
	cs.shape = cap
	cs.position = Vector2(0, -2)
	add_child(cs)

	label = Label.new()
	label.text = caption
	label.position = Vector2(-68, 8)
	label.size = Vector2(136, 36)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 10)
	label.add_theme_color_override("font_color", Color(1.0, 0.96, 0.84))
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)

	var btn: Button = Button.new()
	btn.flat = true
	btn.position = Vector2(-34, -56)
	btn.size = Vector2(68, 92)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.pressed.connect(func() -> void: npc_interacted.emit())
	add_child(btn)

	_apply_frame()


func _physics_process(delta: float) -> void:
	if paused:
		is_walking = false
		velocity = Vector2.ZERO
		_step_anim(delta, false)
		return

	if is_walking:
		walk_timer -= delta
		var diff: Vector2 = target_pos - position
		if diff.length() < 8.0 or walk_timer <= 0.0:
			is_walking = false
			velocity = Vector2.ZERO
			wait_timer = rng.randf_range(1.4, 4.0)
			anim_frame = 0
		else:
			var dir: Vector2 = diff.normalized()
			velocity = dir * walk_speed
			if absf(dir.x) > absf(dir.y):
				facing = "right" if dir.x > 0.0 else "left"
			else:
				facing = "down" if dir.y > 0.0 else "up"
			move_and_slide()
			position.x = clampf(position.x, wander_bounds.position.x, wander_bounds.end.x)
			position.y = clampf(position.y, wander_bounds.position.y, wander_bounds.end.y)
	else:
		velocity = Vector2.ZERO
		wait_timer -= delta
		if wait_timer <= 0.0:
			target_pos = Vector2(
				rng.randf_range(wander_bounds.position.x, wander_bounds.end.x),
				rng.randf_range(wander_bounds.position.y, wander_bounds.end.y)
			)
			is_walking = true
			walk_timer = rng.randf_range(2.0, 5.0)
			anim_frame = 0

	_step_anim(delta, is_walking)


func _step_anim(delta: float, walking: bool) -> void:
	var frame_dur: float = 0.12 if walking else 0.28
	var max_frames: int = 6 if walking else 4
	anim_timer += delta
	if anim_timer >= frame_dur:
		anim_timer -= frame_dur
		anim_frame = (anim_frame + 1) % max_frames
	_apply_frame()


func _apply_frame() -> void:
	if sprite == null:
		return
	var base_row: int = 4 if is_walking else 0
	var row: int = base_row + int(DIR_OFFSET[facing])
	sprite.frame_coords = Vector2i(anim_frame, row)
