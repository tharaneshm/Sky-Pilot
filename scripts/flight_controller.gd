extends CharacterBody3D
class_name FlightController

signal aircraft_crashed
signal touchdown(vertical_speed: float)

@export var max_thrust: float = 16500.0
@export var wing_area: float = 28.0
@export var lift_coefficient: float = 0.095
@export var drag_coefficient: float = 0.018
@export var stall_speed: float = 42.0
@export var max_pitch_rate: float = 0.72
@export var max_roll_rate: float = 1.35
@export var max_yaw_rate: float = 0.55

var throttle := 0.35
var flaps_deployed := false
var landing_gear_down := true
var crashed := false
var airspeed := 0.0
var altitude := 0.0
var heading := 0.0
var vertical_speed := 0.0
var angle_of_attack := 0.0
var _touch_pitch := 0.0
var _touch_roll := 0.0
var _touch_yaw := 0.0
var _touch_brake := false
var _grounded_last_frame := false
var _spawn_transform: Transform3D

func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	floor_snap_length = 0.4
	_spawn_transform = global_transform

func set_touch_input(pitch: float, roll: float, yaw: float, braking: bool) -> void:
	_touch_pitch = clampf(pitch, -1.0, 1.0)
	_touch_roll = clampf(roll, -1.0, 1.0)
	_touch_yaw = clampf(yaw, -1.0, 1.0)
	_touch_brake = braking

func _physics_process(delta: float) -> void:
	if crashed:
		return
	var pitch_input := Input.get_axis("pitch_up", "pitch_down")
	var roll_input := Input.get_axis("roll_left", "roll_right")
	var yaw_input := Input.get_axis("yaw_left", "yaw_right")
	pitch_input = clampf(pitch_input + _touch_pitch, -1.0, 1.0)
	roll_input = clampf(roll_input + _touch_roll, -1.0, 1.0)
	yaw_input = clampf(yaw_input + _touch_yaw, -1.0, 1.0)
	if Input.is_action_just_pressed("toggle_gear"):
		landing_gear_down = not landing_gear_down
	if Input.is_action_just_pressed("toggle_flaps"):
		flaps_deployed = not flaps_deployed
	if Input.is_action_pressed("throttle_up"):
		throttle = minf(throttle + delta * 0.28, 1.0)
	if Input.is_action_pressed("throttle_down"):
		throttle = maxf(throttle - delta * 0.28, 0.0)
	if Input.is_action_just_pressed("reset_plane"):
		reset_aircraft()
	var speed := velocity.length()
	var forward := -global_transform.basis.z
	var up := global_transform.basis.y
	var forward_speed := velocity.dot(forward)
	airspeed = maxf(forward_speed, 0.0)
	altitude = maxf(global_position.y, 0.0)
	vertical_speed = velocity.y
	heading = fposmod(rad_to_deg(atan2(-forward.x, -forward.z)), 360.0)
	angle_of_attack = pitch_input * 0.12 + clampf(-velocity.dot(up) / maxf(speed, 1.0), -0.25, 0.25)
	var density := 1.225 * exp(-altitude / 8500.0)
	var dynamic_pressure := 0.5 * density * airspeed * airspeed
	var aoa := angle_of_attack
	var cl := clampf(aoa * 4.2, -0.75, 1.25)
	if absf(aoa) > 0.30 or airspeed < stall_speed:
		cl *= 0.45
	if flaps_deployed:
		cl += 0.28
	var lift := dynamic_pressure * wing_area * cl
	var drag := dynamic_pressure * wing_area * drag_coefficient
	var thrust := max_thrust * throttle
	var acceleration := forward * (thrust - drag) / 1150.0
	acceleration += up * lift / 1150.0
	acceleration += Vector3.DOWN * 9.8
	if is_on_floor() and altitude < 2.5:
		acceleration.y += maxf(lift / 1150.0, 0.0) * 0.12
	if is_on_floor() and (_touch_brake or Input.is_action_pressed("brake")):
		velocity = velocity.move_toward(Vector3.ZERO, 22.0 * delta)
	velocity += acceleration * delta
	velocity = velocity.limit_length(145.0)
	var control_authority := clampf(speed / 35.0, 0.12, 1.0)
	rotate_object_local(Vector3.FORWARD, pitch_input * max_pitch_rate * control_authority * delta)
	rotate_object_local(Vector3.UP, yaw_input * max_yaw_rate * control_authority * delta)
	rotate_object_local(Vector3.BACK, roll_input * max_roll_rate * control_authority * delta)
	move_and_slide()
	if is_on_floor():
		if not _grounded_last_frame and speed > 15.0:
			touchdown.emit(absf(vertical_speed))
		if not landing_gear_down and speed > 18.0:
			crash()
		if absf(vertical_speed) > 8.5 or absf(rotation_degrees.z) > 55.0:
			crash()
	_grounded_last_frame = is_on_floor()
	if global_position.y < -20.0:
		crash()

func crash() -> void:
	if crashed:
		return
	crashed = true
	aircraft_crashed.emit()

func reset_aircraft() -> void:
	crashed = false
	global_transform = _spawn_transform
	velocity = Vector3.ZERO
	throttle = 0.35
	landing_gear_down = true
	flaps_deployed = false
	_grounded_last_frame = false
