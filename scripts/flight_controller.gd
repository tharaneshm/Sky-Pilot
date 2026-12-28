extends CharacterBody3D
class_name FlightController

signal aircraft_crashed
signal touchdown(vertical_speed: float)

# Cessna 172 reference configuration. Values are approximate public-data
# targets for a game simulation, not a certified aircraft flight model.
const AIRCRAFT_MASS_KG := 1111.0
const WING_AREA_M2 := 16.17
const WING_SPAN_M := 10.97
const MEAN_CHORD_M := 1.47
const MAX_ENGINE_POWER_W := 134200.0 # 180 hp
const STATIC_THRUST_N := 2850.0
const INERTIA_ROLL := 1285.0
const INERTIA_PITCH := 1825.0
const INERTIA_YAW := 2666.0
const KNOTS_PER_MPS := 1.943844
const SEA_LEVEL_DENSITY := 1.225

@export var wind_velocity := Vector3.ZERO

var max_thrust := STATIC_THRUST_N
var mass_kg := AIRCRAFT_MASS_KG
var wing_area := WING_AREA_M2
var lift_slope := 5.0
var zero_lift_drag := 0.032
var induced_drag := 0.047
var stall_angle_deg := 15.5
var stall_speed_kts := 53.0

var throttle := 0.0
var flaps_deployed := false
var flap_setting_deg := 0
var landing_gear_down := true
var crashed := false
var airspeed := 0.0
var altitude := 0.0
var heading := 0.0
var vertical_speed := 0.0
var angle_of_attack := 0.0
var indicated_speed_kts := 0.0
var ground_speed_kts := 0.0
var sideslip_deg := 0.0
var load_factor := 1.0
var engine_rpm := 800.0

var _touch_pitch := 0.0
var _touch_roll := 0.0
var _touch_yaw := 0.0
var _touch_brake := false
var _spawn_transform: Transform3D
var _grounded_last_frame := false
var _stall_warning := false
var _stall_fraction := 0.0
var _pitch_rate := 0.0
var _roll_rate := 0.0
var _yaw_rate := 0.0
var _trim_elevator := 0.0
var sensitivity := 1.0
var _touchdown_lock := 0.0

func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	floor_snap_length = 0.18
	floor_max_angle = deg_to_rad(35.0)
	mass_kg = AIRCRAFT_MASS_KG
	max_thrust = STATIC_THRUST_N
	_spawn_transform = global_transform

func set_touch_input(pitch: float, roll: float, yaw: float, braking: bool) -> void:
	_touch_pitch = clampf(pitch * sensitivity, -1.0, 1.0)
	_touch_roll = clampf(roll * sensitivity, -1.0, 1.0)
	_touch_yaw = clampf(yaw * sensitivity, -1.0, 1.0)
	_touch_brake = braking

func _physics_process(delta: float) -> void:
	if crashed:
		return

	# C172 Skyhawk uses fixed tricycle landing gear.
	landing_gear_down = true
	if Input.is_action_just_pressed("toggle_flaps"):
		cycle_flaps()
	if Input.is_action_pressed("throttle_up"):
		throttle = minf(throttle + delta * 0.30, 1.0)
	if Input.is_action_pressed("throttle_down"):
		throttle = maxf(throttle - delta * 0.30, 0.0)
	if Input.is_action_just_pressed("reset_plane"):
		reset_aircraft()

	var elevator := clampf(Input.get_axis("pitch_down", "pitch_up") + _touch_pitch, -1.0, 1.0)
	var aileron := clampf(Input.get_axis("roll_left", "roll_right") + _touch_roll, -1.0, 1.0)
	var rudder := clampf(Input.get_axis("yaw_left", "yaw_right") + _touch_yaw, -1.0, 1.0)

	var forward := -global_transform.basis.z.normalized()
	var relative_air_velocity := velocity - wind_velocity
	airspeed = relative_air_velocity.length()
	ground_speed_kts = velocity.length() * KNOTS_PER_MPS
	altitude = maxf(global_position.y, 0.0)
	vertical_speed = velocity.y
	heading = fposmod(rad_to_deg(atan2(forward.x, -forward.z)), 360.0)

	var density := _air_density(altitude)
	var dynamic_pressure := 0.5 * density * airspeed * airspeed
	var body_air_velocity := global_transform.basis.inverse() * relative_air_velocity
	var longitudinal_speed := maxf(-body_air_velocity.z, 0.1)
	angle_of_attack = rad_to_deg(atan2(-body_air_velocity.y, longitudinal_speed))
	sideslip_deg = rad_to_deg(asin(clampf(body_air_velocity.x / maxf(airspeed, 0.1), -1.0, 1.0)))
	indicated_speed_kts = sqrt(maxf(dynamic_pressure / (0.5 * SEA_LEVEL_DENSITY), 0.0)) * KNOTS_PER_MPS

	# C172-style propeller power model: available thrust falls with airspeed.
	var propeller_efficiency := clampf(0.82 - absf(airspeed - 34.0) * 0.0025, 0.62, 0.84)
	var power_thrust := MAX_ENGINE_POWER_W * propeller_efficiency / maxf(airspeed, 12.0)
	var thrust := minf(max_thrust, power_thrust) * throttle
	engine_rpm = lerpf(800.0, 2700.0, throttle)

	# Lift curve with a rounded post-stall break. Flaps increase camber and drag.
	var alpha := deg_to_rad(clampf(angle_of_attack, -28.0, 28.0))
	var flap_ratio := float(flap_setting_deg) / 30.0
	var cl_max := 1.48 + 0.42 * flap_ratio
	var cl_linear := lift_slope * alpha + 0.32 * flap_ratio
	var stall_angle := deg_to_rad(stall_angle_deg + 2.0 * flap_ratio)
	_stall_fraction = clampf((absf(alpha) - stall_angle) / deg_to_rad(12.0), 0.0, 1.0)
	var cl := clampf(cl_linear, -cl_max, cl_max)
	if _stall_fraction > 0.0:
		cl = lerpf(cl, signf(alpha) * cl_max * 0.58, _stall_fraction)
	var cd := zero_lift_drag + induced_drag * cl * cl
	if landing_gear_down:
		cd += 0.018
	if flap_setting_deg > 0:
		cd += 0.035 * flap_ratio

	var velocity_direction := relative_air_velocity.normalized() if airspeed > 0.1 else forward
	var aircraft_up := global_transform.basis.y.normalized()
	var lift_direction := (aircraft_up - velocity_direction * aircraft_up.dot(velocity_direction)).normalized()
	if lift_direction.length_squared() < 0.01:
		lift_direction = aircraft_up
	var lift_force := lift_direction * dynamic_pressure * wing_area * cl
	var drag_force := -velocity_direction * dynamic_pressure * wing_area * cd
	var side_force := -global_transform.basis.x * dynamic_pressure * wing_area * 0.75 * deg_to_rad(sideslip_deg)
	var thrust_force := forward * thrust
	var total_force := lift_force + drag_force + side_force + thrust_force + Vector3.DOWN * mass_kg * 9.80665

	# Ground effect is limited to a few metres above the surface.
	if global_position.y < 8.0 and global_position.y > 0.0:
		var height_ratio := clampf(global_position.y / 8.0, 0.05, 1.0)
		total_force += lift_direction * lift_force.length() * (0.12 * (1.0 - height_ratio))

	# Aerodynamic damping and control moments. Rates are bounded for numerical stability.
	var p_hat := _roll_rate * WING_SPAN_M / (2.0 * maxf(airspeed, 8.0))
	var q_hat := _pitch_rate * MEAN_CHORD_M / (2.0 * maxf(airspeed, 8.0))
	var r_hat := _yaw_rate * WING_SPAN_M / (2.0 * maxf(airspeed, 8.0))
	var beta := deg_to_rad(sideslip_deg)
	var cl_moment := -0.12 * beta - 0.48 * p_hat + 0.075 * aileron
	var cm_moment := -0.72 * alpha - 8.0 * q_hat + 0.85 * elevator
	var cn_moment := 0.16 * beta - 0.28 * r_hat - 0.06 * p_hat + 0.11 * rudder
	var roll_moment := dynamic_pressure * wing_area * WING_SPAN_M * cl_moment
	var pitch_moment := dynamic_pressure * wing_area * MEAN_CHORD_M * cm_moment
	var yaw_moment := dynamic_pressure * wing_area * WING_SPAN_M * cn_moment

	_roll_rate += (roll_moment / INERTIA_ROLL) * delta
	_pitch_rate += (pitch_moment / INERTIA_PITCH) * delta
	_yaw_rate += (yaw_moment / INERTIA_YAW) * delta

	# Reduce control authority naturally at low airspeed; retain aerodynamic damping.
	if airspeed < 8.0:
		_roll_rate = move_toward(_roll_rate, 0.0, delta * 0.10)
		_pitch_rate = move_toward(_pitch_rate, 0.0, delta * 0.12)
		_yaw_rate = move_toward(_yaw_rate, 0.0, delta * 0.16)
	_roll_rate = clampf(_roll_rate, -1.8, 1.8)
	_pitch_rate = clampf(_pitch_rate, -0.8, 0.8)
	_yaw_rate = clampf(_yaw_rate, -0.7, 0.7)

	# Integrate body rotation as three angular rates rather than instant joystick rotation.
	rotate_object_local(Vector3.RIGHT, _pitch_rate * delta)
	rotate_object_local(Vector3.DOWN, _yaw_rate * delta)
	rotate_object_local(Vector3.FORWARD, _roll_rate * delta)

	# Rudder/aileron/elevator are aerodynamic controls, not direct attitude commands.
	if is_on_floor():
		var brake_input := _touch_brake or Input.is_action_pressed("brake")
		if brake_input:
			var horizontal_velocity := Vector3(velocity.x, 0.0, velocity.z)
			horizontal_velocity = horizontal_velocity.move_toward(Vector3.ZERO, 5.5 * delta)
			velocity.x = horizontal_velocity.x
			velocity.z = horizontal_velocity.z
			total_force.y = minf(total_force.y, 0.0)
		# Nosewheel steering at taxi speeds.
		if airspeed < 15.0:
			_yaw_rate += rudder * 0.22 * delta
			velocity.x = move_toward(velocity.x, 0.0, 0.25 * delta)

	velocity += total_force / mass_kg * delta
	velocity = velocity.limit_length(95.0)
	move_and_slide()

	var bank_angle := absf(wrapf(rotation_degrees.z, -180.0, 180.0))
	load_factor = lift_force.length() / maxf(mass_kg * 9.80665, 1.0)
	var current_stall_speed := stall_speed_kts - 5.0 * (float(flap_setting_deg) / 30.0)
	_stall_warning = indicated_speed_kts < current_stall_speed or absf(angle_of_attack) > stall_angle_deg - 2.0
	if is_on_floor():
		if not _grounded_last_frame and ground_speed_kts > 18.0 and _touchdown_lock <= 0.0:
			touchdown.emit(absf(vertical_speed))
			_touchdown_lock = 1.0
		if not landing_gear_down and ground_speed_kts > 8.0:
			crash()
		if absf(vertical_speed) > 4.5 or bank_angle > 58.0:
			crash()
	_grounded_last_frame = is_on_floor()
	_touchdown_lock = maxf(_touchdown_lock - delta, 0.0)
	if global_position.y < -25.0:
		crash()

func _air_density(height_m: float) -> float:
	# ISA troposphere approximation, adequate for the simulator's low-altitude envelope.
	var temperature := maxf(288.15 - 0.0065 * height_m, 216.65)
	var pressure_ratio := pow(temperature / 288.15, 5.25588)
	return SEA_LEVEL_DENSITY * pressure_ratio * (288.15 / temperature)

func cycle_flaps() -> void:
	flap_setting_deg = (flap_setting_deg + 10) % 40
	flaps_deployed = flap_setting_deg > 0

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
	flap_setting_deg = 0
	landing_gear_down = true
	_grounded_last_frame = false
	_stall_fraction = 0.0
	_pitch_rate = 0.0
	_roll_rate = 0.0
	_yaw_rate = 0.0
	_touchdown_lock = 0.0
