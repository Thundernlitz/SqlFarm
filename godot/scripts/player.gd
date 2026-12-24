extends CharacterBody2D
## Top-down player controller using supplied farmer_a_sampler.png.

const SPEED: float = 230.0
const WORLD_MIN: Vector2 = Vector2(40, 60)
const WORLD_MAX: Vector2 = Vector2(2560, 1660)

var sprite: Sprite2D
var facing: String = "down"
var anim_name: String = "idle"
var anim_timer: float = 0.0
var anim_frame: int = 0
var action_lock_timer: float = 0.0
var can_move: bool = false

const DIR_OFFSET: Dictionary = {
	"down": 0,
	"up": 1,
	"right": 2,
	"left": 3,
}

const ANIM_DATA: Dictionary = {
	"idle": {"base_row": 0, "frames": 4, "ms": 260.0},
	"walk": {"base_row": 4, "frames": 6, "ms": 110.0},
	"hoe": {"base_row": 8, "frames": 5, "ms": 110.0},
	"water": {"base_row": 12, "frames": 6, "ms": 120.0},
}


func _ready() -> void:
	sprite = Sprite2D.new()
	sprite.texture = load("res://assets/characters/farmer_a_sampler.png") as Texture2D
	sprite.hframes = 6
	sprite.vframes = 16
	sprite.scale = Vector2(1.45, 1.45)
	sprite.offset = Vector2(0, -18)
	add_child(sprite)

	# Feet collider so CharacterBody2D collides smoothly with solid trees, rocks, buildings & pond
	var body_shape: CollisionShape2D = CollisionShape2D.new()
	var cap: CircleShape2D = CircleShape2D.new()
	cap.radius = 12.0
	body_shape.shape = cap
	body_shape.position = Vector2(0, -2)
	add_child(body_shape)

	_apply_frame()


func play_action(action: String) -> void:
	if not ANIM_DATA.has(action):
		return
	anim_name = action
	anim_frame = 0
	anim_timer = 0.0
	var data: Dictionary = ANIM_DATA[action] as Dictionary
	action_lock_timer = (float(data["frames"]) * float(data["ms"])) / 1000.0
	_apply_frame()


func _physics_process(delta: float) -> void:
	if action_lock_timer > 0.0:
		action_lock_timer -= delta
		if action_lock_timer <= 0.0:
			anim_name = "idle"
			anim_frame = 0
	else:
		var dir: Vector2 = Vector2.ZERO
		if can_move:
			if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
				dir.x -= 1.0
			if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
				dir.x += 1.0
			if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
				dir.y -= 1.0
			if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
				dir.y += 1.0
		if dir.length_squared() > 0.0:
			dir = dir.normalized()
			velocity = dir * SPEED
			if absf(dir.x) > absf(dir.y):
				facing = "right" if dir.x > 0.0 else "left"
			else:
				facing = "down" if dir.y > 0.0 else "up"
			if anim_name != "walk":
				anim_name = "walk"
				anim_frame = 0
		else:
			velocity = Vector2.ZERO
			if anim_name != "idle":
				anim_name = "idle"
				anim_frame = 0
		move_and_slide()
		position.x = clampf(position.x, WORLD_MIN.x, WORLD_MAX.x)
		position.y = clampf(position.y, WORLD_MIN.y, WORLD_MAX.y)

	var data: Dictionary = ANIM_DATA[anim_name] as Dictionary
	var frame_dur: float = float(data["ms"]) / 1000.0
	anim_timer += delta
	if anim_timer >= frame_dur:
		anim_timer -= frame_dur
		anim_frame = (anim_frame + 1) % int(data["frames"])
	_apply_frame()


func _apply_frame() -> void:
	if sprite == null:
		return
	var data: Dictionary = ANIM_DATA[anim_name] as Dictionary
	var row: int = int(data["base_row"]) + int(DIR_OFFSET[facing])
	sprite.frame_coords = Vector2i(anim_frame, row)
