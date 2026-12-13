extends Node3D

# NODE REFERENCES
@onready var jet_model: Node3D = $"SciFi+jet"
@onready var camera_pivot: Node3D = $CameraPivot
@onready var camera: Camera3D = $CameraPivot/Camera3D


# FLIGHT SETTINGS
@export var acceleration: float = 6000.0
@export var braking: float = 4000.0
@export var normal_max_speed: float = 30000.0
@export var warp_max_speed: float = 150000.0
@export var warp_acceleration: float = 300000.0


# MOUSE STEERING
@export var mouse_sensitivity: float = 0.002
@export var jet_turn_response: float = 2.5
@export var minimum_turn_rate: float = 0.22
@export var maximum_turn_rate: float = 2.5
@export var maximum_pitch: float = 0.8


# CAMERA SETTINGS
@export var normal_fov: float = 75.0
@export var fast_fov: float = 115.0
@export var warp_fov: float = 160.0
@export var camera_smoothing: float = 5.0
@export var camera_response: float = 12.0


# BARREL ROLL SETTINGS
@export var roll_speed: float = 11.5
@export var lateral_distance: float = 12.0
@export var wobble_strength: float = 2.2


# FLIGHT VARIABLES
var current_speed: float = 0.0
var warp_active: bool = false

var desired_rotation: Quaternion
var steering_input: Vector2 = Vector2.ZERO

var idle_camera_rotation: Vector2 = Vector2.ZERO
var camera_target_offset: Vector3 = Vector3.ZERO

var roll_remaining: float = 0.0
var roll_visual: float = 0.0
var roll_direction: float = 0.0
var roll_progress: float = 0.0
var lateral_offset: float = 0.0

var wobble_angle: float = 0.0
var wobble_velocity: float = 0.0


func _ready():
	camera.make_current()
	camera.fov = normal_fov
	desired_rotation = quaternion
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event):

	# KEYBOARD INPUT
	if event is InputEventKey and event.pressed and not event.echo:

		# ESCAPE: LOCK / UNLOCK MOUSE
		if event.keycode == KEY_ESCAPE:
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			else:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

		# SPACE: TOGGLE WARP DRIVE
		elif event.keycode == KEY_SPACE:
			warp_active = not warp_active

		# A: LEFT BARREL ROLL
		elif event.keycode == KEY_A and current_speed > 10.0:
			if roll_remaining < 0.001:
				roll_direction = -1.0
				roll_remaining = TAU
				roll_progress = 0.0

		# D: RIGHT BARREL ROLL
		elif event.keycode == KEY_D and current_speed > 10.0:
			if roll_remaining < 0.001:
				roll_direction = 1.0
				roll_remaining = TAU
				roll_progress = 0.0

	# MOUSE INPUT
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:

		if current_speed < 10.0:

			# IDLE: CAMERA LOOK ONLY
			idle_camera_rotation.x -= event.relative.y * mouse_sensitivity
			idle_camera_rotation.y -= event.relative.x * mouse_sensitivity

			idle_camera_rotation.x = clamp(idle_camera_rotation.x, -maximum_pitch, maximum_pitch)

		else:

			# MOVING: MOUSE STEERS THE JET
			steering_input.x += event.relative.x * mouse_sensitivity
			steering_input.y += event.relative.y * mouse_sensitivity

			# CAMERA ANTICIPATES THE TURN
			camera_target_offset.x = clamp(event.relative.x * 0.06, -6.0, 6.0)
			camera_target_offset.y = clamp(-event.relative.y * 0.04, -4.0, 4.0)


func _physics_process(delta):

	# SPEED CONTROL
	var accelerating = Input.is_key_pressed(KEY_W)
	var braking_input = Input.is_key_pressed(KEY_S)

	if braking_input:
		current_speed = move_toward(current_speed, 0.0, braking * delta)

	elif warp_active:
		current_speed = move_toward(current_speed, warp_max_speed, warp_acceleration * delta)

	elif accelerating:
		current_speed = move_toward(current_speed, normal_max_speed, acceleration * delta)

	# MOUSE STEERING
	if current_speed >= 10.0:

		var speed_ratio = clamp(current_speed / warp_max_speed, 0.0, 1.0)
		var allowed_turn_rate = lerp(maximum_turn_rate, minimum_turn_rate, speed_ratio)

		var yaw_step = clamp(steering_input.x, -allowed_turn_rate * delta, allowed_turn_rate * delta)
		var pitch_step = clamp(steering_input.y, -allowed_turn_rate * delta, allowed_turn_rate * delta)

		desired_rotation = desired_rotation * Quaternion(Vector3.UP, -yaw_step)
		desired_rotation = desired_rotation * Quaternion(Vector3.RIGHT, -pitch_step)

		var current_euler = desired_rotation.get_euler()
		current_euler.x = clamp(current_euler.x, -maximum_pitch, maximum_pitch)
		desired_rotation = Quaternion.from_euler(current_euler)

	steering_input = Vector2.ZERO

	# APPLY FLIGHT DIRECTION
	var turn_weight = 1.0 - exp(-jet_turn_response * delta)
	desired_rotation = desired_rotation.normalized()
	quaternion = quaternion.slerp(desired_rotation, turn_weight).normalized()

	# BARREL ROLL AND LATERAL MOVEMENT
	var previous_lateral_offset = lateral_offset

	if roll_remaining > 0.001:

		var roll_step = min(roll_remaining, roll_speed * delta)

		roll_remaining = max(roll_remaining - roll_step, 0.0)
		roll_progress = min(roll_progress + roll_step, TAU)

		# VISUAL ROLL AROUND THE JET'S FORWARD AXIS
		roll_visual = roll_progress * roll_direction

		# LATERAL DISPLACEMENT
		var progress_ratio = roll_progress / TAU
		lateral_offset = lateral_distance * roll_direction * (1.0 - cos(progress_ratio * TAU)) * 0.5

		# COMPLETE THE MANOEUVRE
		if roll_remaining <= 0.001:
			roll_remaining = 0.0
			roll_visual = 0.0
			lateral_offset = 0.0
			wobble_velocity += roll_direction * wobble_strength

	else:
		lateral_offset = 0.0

	# WOBBLE RECOVERY
	var wobble_acceleration = -wobble_angle * 35.0 - wobble_velocity * 9.0
	wobble_velocity += wobble_acceleration * delta
	wobble_angle += wobble_velocity * delta

	# ROTATE ONLY THE JET MODEL
	jet_model.rotation.z = roll_visual + wobble_angle

	# FORWARD AND LATERAL MOVEMENT
	var forward = global_transform.basis.z.normalized()
	var right = global_transform.basis.x.normalized()
	var lateral_change = lateral_offset - previous_lateral_offset

	global_position += forward * current_speed * delta + right * lateral_change

	# DYNAMIC CAMERA
	var roll_camera_offset = Vector3(lateral_offset * 0.65, 0.0, 0.0)
	var camera_target = roll_camera_offset + camera_target_offset

	camera_pivot.position = camera_pivot.position.lerp(camera_target, 1.0 - exp(-camera_smoothing * delta))

	# GRADUALLY REMOVE MOUSE ANTICIPATION
	camera_target_offset = camera_target_offset.lerp(Vector3.ZERO, 1.0 - exp(-3.0 * delta))

	# IDLE CAMERA LOOK / LEVEL CAMERA DURING FLIGHT
	if current_speed < 10.0:
		camera_pivot.rotation = camera_pivot.rotation.lerp(Vector3(idle_camera_rotation.x, idle_camera_rotation.y, 0.0), 1.0 - exp(-camera_response * delta))
	else:
		camera_pivot.rotation = camera_pivot.rotation.lerp(Vector3.ZERO, 1.0 - exp(-camera_response * delta))

	# DYNAMIC FIELD OF VIEW
	var target_fov = normal_fov

	if warp_active:
		var warp_ratio = clamp(current_speed / warp_max_speed, 0.0, 1.0)
		target_fov = lerp(fast_fov, warp_fov, warp_ratio)

	else:
		var normal_ratio = clamp(current_speed / normal_max_speed, 0.0, 1.0)
		target_fov = lerp(normal_fov, fast_fov, normal_ratio)

	camera.fov = lerp(camera.fov, target_fov, 1.0 - exp(-3.0 * delta))
