extends CharacterBody3D
class_name FlightController

signal aircraft_crashed
signal touchdown(vertical_speed: float)

@export var max_thrust := 18500.0
@export var mass_kg := 1120.0
@export var wing_area := 16.2
@export var lift_slope := 4.8
@export var zero_lift_drag := 0.028
@export var induced_drag := 0.055
@export var stall_angle_deg := 15.0
@export var stall_speed_kts := 48.0
@export var wind_velocity := Vector3.ZERO

var throttle := 0.0
var flaps_deployed := false
var landing_gear_down := true
var crashed := false
var airspeed := 0.0
var altitude := 0.0
var heading := 0.0
var vertical_speed := 0.0
var angle_of_attack := 0.0
var indicated_speed_kts := 0.0
var ground_speed_kts := 0.0
var _touch_pitch := 0.0
var _touch_roll := 0.0
var _touch_yaw := 0.0
var _touch_brake := false
var _spawn_transform: Transform3D
var _grounded_last_frame := false
var _stall_warning := false
var sensitivity := 1.0

func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	floor_snap_length = 0.55
	floor_max_angle = deg_to_rad(48.0)
	_spawn_transform = global_transform

func set_touch_input(pitch: float, roll: float, yaw: float, braking: bool) -> void:
	_touch_pitch = clampf(pitch * sensitivity, -1.0, 1.0)
	_touch_roll = clampf(roll * sensitivity, -1.0, 1.0)
	_touch_yaw = clampf(yaw * sensitivity, -1.0, 1.0)
	_touch_brake = braking

func _physics_process(delta: float) -> void:
	if crashed:
		return
	var pitch_input := Input.get_axis("pitch_down", "pitch_up")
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
		throttle = minf(throttle + delta * 0.22, 1.0)
	if Input.is_action_pressed("throttle_down"):
		throttle = maxf(throttle - delta * 0.22, 0.0)
	if Input.is_action_just_pressed("reset_plane"):
		reset_aircraft()

	var forward := -global_transform.basis.z.normalized()
	var aircraft_up := global_transform.basis.y.normalized()
	var relative_air_velocity := velocity - wind_velocity
	var forward_speed := maxf(relative_air_velocity.dot(forward), 0.0)
	airspeed = relative_air_velocity.length()
	ground_speed_kts = velocity.length() * 1.94384
	indicated_speed_kts = airspeed * 1.94384 * sqrt(maxf(1.0 - maxf(global_position.y, 0.0) / 9000.0, 0.55))
	altitude = maxf(global_position.y, 0.0)
	vertical_speed = velocity.y
	heading = fposmod(rad_to_deg(atan2(forward.x, -forward.z)), 360.0)
	angle_of_attack = rad_to_deg(atan2(-relative_air_velocity.dot(aircraft_up), maxf(forward_speed, 1.0)))

	var density := 1.225 * exp(-altitude / 8500.0)
	var q := 0.5 * density * airspeed * airspeed
	var stall_angle := stall_angle_deg + (8.0 if flaps_deployed else 0.0)
	var alpha_rad := deg_to_rad(clampf(angle_of_attack, -22.0, 22.0))
	var cl := lift_slope * alpha_rad
	if absf(angle_of_attack) > stall_angle:
		cl *= clampf(1.0 - (absf(angle_of_attack) - stall_angle) / 24.0, 0.12, 0.65)
	if flaps_deployed:
		cl += 0.38
	cl = clampf(cl, -0.85, 1.55)
	var cd := zero_lift_drag + induced_drag * cl * cl
	if landing_gear_down:
		cd += 0.012
	if flaps_deployed:
		cd += 0.025
	var lift_magnitude := q * wing_area * cl
	var drag_magnitude := q * wing_area * cd
	var lift_direction := (aircraft_up - relative_air_velocity.normalized() * aircraft_up.dot(relative_air_velocity.normalized())).normalized()
	if lift_direction.length_squared() < 0.01:
		lift_direction = aircraft_up
	var lift_force := lift_direction * lift_magnitude
	var drag_force := -relative_air_velocity.normalized() * drag_magnitude
	var thrust_force := forward * max_thrust * throttle
	var acceleration := (lift_force + drag_force + thrust_force) / mass_kg + Vector3.DOWN * 9.81

	if is_on_floor() and global_position.y < 3.0:
		var ground_effect := clampf(1.0 - global_position.y / 8.0, 0.0, 1.0)
		acceleration += aircraft_up * maxf(lift_magnitude / mass_kg, 0.0) * ground_effect * 0.18
	if is_on_floor() and (_touch_brake or Input.is_action_pressed("brake")):
		velocity = velocity.move_toward(Vector3.ZERO, 18.0 * delta)
		# Keep braking on the runway from pitching the aircraft into the ground.
		acceleration.y = minf(acceleration.y, 0.0)

	velocity += acceleration * delta
	velocity = velocity.limit_length(125.0)
	var control_authority := clampf(airspeed / 28.0, 0.10, 1.0)
	rotate_object_local(Vector3.RIGHT, pitch_input * 0.72 * control_authority * delta)
	rotate_object_local(Vector3.DOWN, yaw_input * 0.42 * control_authority * delta)
	rotate_object_local(Vector3.FORWARD, roll_input * 1.05 * control_authority * delta)
	move_and_slide()

	_stall_warning = indicated_speed_kts < stall_speed_kts or absf(angle_of_attack) > stall_angle
	if is_on_floor():
		if not _grounded_last_frame and ground_speed_kts > 22.0:
			touchdown.emit(absf(vertical_speed))
		if not landing_gear_down and ground_speed_kts > 15.0:
			crash()
		if absf(vertical_speed) > 7.5 or absf(rotation_degrees.z) > 58.0:
			crash()
	_grounded_last_frame = is_on_floor()
	if global_position.y < -25.0:
		crash()

func is_stall_warning() -> bool:
	return _stall_warning

func crash() -> void:
	if crashed:
		return
	crashed = true
	aircraft_crashed.emit()

func reset_aircraft() -> void:
	crashed = false
	global_transform = _spawn_transform
	velocity = Vector3.ZERO
	throttle = 0.0
	landing_gear_down = true
	flaps_deployed = false
	_grounded_last_frame = false
