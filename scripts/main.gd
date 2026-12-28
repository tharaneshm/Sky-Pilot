extends Node3D

const FlightControllerScript = preload("res://scripts/flight_controller.gd")
const WORLD_LIMIT := 4200.0

var aircraft: FlightController
var chase_camera: Camera3D
var cockpit_camera: Camera3D
var tower_camera: Camera3D
var active_camera_mode := 0
var hud_label: Label
var status_label: Label
var mission_label: Label
var throttle_slider: HSlider
var sensitivity_slider: HSlider
var mission_picker: OptionButton
var plane_picker: OptionButton
var quality_picker: OptionButton
var _joystick_base: Panel
var _joystick_knob: Panel
var _joystick_active := false
var _streamed_chunks: Dictionary = {}
var _stream_timer := 0.0
var _aircraft_type := 0
var weather_button: Button
var day_button: Button
var camera_button: Button
var _flaps_button: Button
var audio_player: AudioStreamPlayer
var audio_playback: AudioStreamGeneratorPlayback
var _audio_phase := 0.0
var _touch_pitch := 0.0
var _touch_roll := 0.0
var _touch_yaw := 0.0
var _braking := false
var _message_timer := 0.0
var _mission_id := 0
var _mission_started := false
var _mission_complete := false
var _mission_score := 0
var _mission_time := 0.0
var _waypoint: Vector3
var _waypoint_marker: MeshInstance3D
var _weather_mode := 0
var _weather_clock := 0.0
var _wind_base := Vector3.ZERO
var _night_mode := false
var _sun: DirectionalLight3D
var _environment: Environment
var _clouds: Array[Node3D] = []
var _rain: GPUParticles3D
var _propeller: Node3D
var _propeller_blur: MeshInstance3D
var _landing_dust: GPUParticles3D
var _cockpit_needles: Array[MeshInstance3D] = []
var _fps_label: Label
var _settings := ConfigFile.new()
var _quality := 1
var _engine_audio_enabled := true
var _effect_frequency := 0.0
var _effect_phase := 0.0
var _effect_remaining := 0.0
var audio_volume_slider: HSlider

func _ready() -> void:
	_setup_input_map()
	_load_settings()
	_build_world()
	_build_aircraft()
	_build_cameras()
	_build_audio()
	_build_hud()
	_set_aircraft_type(0)
	aircraft.aircraft_crashed.connect(_on_crash)
	aircraft.touchdown.connect(_on_touchdown)
	_set_quality(_quality)
	_set_weather(_weather_mode)
	_start_mission(0)

func _process(delta: float) -> void:
	if not is_instance_valid(aircraft):
		return
	aircraft.set_touch_input(_touch_pitch, _touch_roll, _touch_yaw, _braking)
	if is_instance_valid(_propeller):
		_propeller.rotate_object_local(Vector3.BACK, deg_to_rad(aircraft.engine_rpm * 6.0 * delta))
	if is_instance_valid(_propeller_blur):
		_propeller_blur.visible = aircraft.throttle > 0.22
	_update_cockpit_instruments()
	if is_instance_valid(_flaps_button):
		_flaps_button.text = "FLAPS %d°" % aircraft.flap_setting_deg
	if is_instance_valid(throttle_slider):
		throttle_slider.value = aircraft.throttle
	_update_camera(delta)
	_update_hud()
	_update_world(delta)
	_update_streaming(delta)
	_update_engine_audio()
	if _mission_started and not _mission_complete:
		_mission_time += delta
		_check_mission_progress()
	if _message_timer > 0.0:
		_message_timer -= delta
		if _message_timer <= 0.0 and is_instance_valid(status_label):
			status_label.text = "READY"

func _setup_input_map() -> void:
	var key_actions := {
		"pitch_up": KEY_W, "pitch_down": KEY_S,
		"roll_left": KEY_A, "roll_right": KEY_D,
		"yaw_left": KEY_Q, "yaw_right": KEY_E,
		"throttle_up": KEY_R, "throttle_down": KEY_F,
		"toggle_flaps": KEY_V,
		"brake": KEY_SPACE, "reset_plane": KEY_BACKSPACE,
		"camera_cycle": KEY_C, "pause_game": KEY_ESCAPE
	}
	for action in key_actions:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var event := InputEventKey.new()
		event.physical_keycode = key_actions[action]
		InputMap.action_add_event(action, event)

func _load_settings() -> void:
	_settings.load("user://settings.cfg")
	_quality = int(_settings.get_value("game", "quality", 1))
	var saved_sensitivity: float = float(_settings.get_value("controls", "sensitivity", 1.0))
	aircraft_sensitivity_cache = clampf(saved_sensitivity, 0.4, 1.8)

var aircraft_sensitivity_cache := 1.0

func _save_settings() -> void:
	_settings.set_value("game", "quality", _quality)
	_settings.set_value("controls", "sensitivity", aircraft.sensitivity if is_instance_valid(aircraft) else aircraft_sensitivity_cache)
	_settings.save("user://settings.cfg")

func _build_world() -> void:
	var world_environment := WorldEnvironment.new()
	_environment = Environment.new()
	_environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.10, 0.30, 0.57)
	sky_material.sky_horizon_color = Color(0.64, 0.79, 0.91)
	sky_material.ground_bottom_color = Color(0.10, 0.15, 0.18)
	sky_material.ground_horizon_color = Color(0.44, 0.55, 0.58)
	sky.sky_material = sky_material
	_environment.sky = sky
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_environment.ambient_light_energy = 0.78
	_environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_environment.tonemap_exposure = 1.0
	_environment.fog_enabled = true
	_environment.fog_light_color = Color(0.66, 0.75, 0.83)
	_environment.fog_density = 0.0012
	_environment.fog_sky_affect = 0.25
	_environment.fog_aerial_perspective = 0.28
	world_environment.environment = _environment
	add_child(world_environment)

	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-48, -32, 0)
	_sun.light_energy = 1.15
	add_child(_sun)

	_add_box(self, "Mainland", Vector3(0, -1.0, 0), Vector3(6000, 2, 6000), Color(0.20, 0.39, 0.22), true)
	_add_airport(Vector3.ZERO, "COASTAL INTERNATIONAL", 0)
	_add_airport(Vector3(1350, 0, -1500), "HIGHLAND REGIONAL", 90)
	_add_city(Vector3(450, 0, -300), 7, 9, 70.0)
	_add_mountains()
	_add_ocean()
	_add_cloud_layer()
	_add_waypoint_marker()

func _add_airport(origin: Vector3, airport_name: String, yaw: float) -> void:
	var runway_basis := Basis(Vector3.UP, deg_to_rad(yaw))
	var runway_size := Vector3(38, 0.18, 700)
	_add_box(self, airport_name + " Runway", origin + Vector3(0, 0.08, 0), runway_size, Color(0.15, 0.16, 0.18), true, yaw)
	for i in range(-8, 9):
		var p := origin + runway_basis * Vector3(0, 0.18, i * 39.0)
		_add_box(self, "Runway Centreline", p, Vector3(1.5, 0.04, 20), Color(0.92, 0.92, 0.83), false, yaw)
	# Threshold bars and touchdown-zone aiming marks.
	for side in [-1.0, 1.0]:
		var end_z: float = side * 326.0
		for stripe in range(-4, 5):
			var stripe_pos := origin + runway_basis * Vector3(stripe * 3.0, 0.19, end_z)
			_add_box(self, "Runway Threshold Mark", stripe_pos, Vector3(1.5, 0.035, 18.0), Color(0.94, 0.94, 0.88), false, yaw)
		for zone_z in [side * 205.0, side * 230.0]:
			for stripe in [-1.0, 1.0]:
				var zone_pos := origin + runway_basis * Vector3(stripe * 12.0, 0.19, zone_z)
				_add_box(self, "Touchdown Zone Mark", zone_pos, Vector3(1.2, 0.035, 10.0), Color(0.92, 0.92, 0.86), false, yaw)
	for side in [-1.0, 1.0]:
		_add_box(self, "Runway Edge", origin + runway_basis * Vector3(side * 18.0, 0.18, 0), Vector3(0.45, 0.04, 700), Color(0.9, 0.9, 0.84), false, yaw)
	_add_box(self, "Taxiway", origin + runway_basis * Vector3(52, 0.06, 0), Vector3(16, 0.12, 480), Color(0.19, 0.20, 0.20), true, yaw)
	_add_box(self, "Apron", origin + runway_basis * Vector3(78, 0.07, -220), Vector3(115, 0.14, 105), Color(0.27, 0.28, 0.28), true, yaw)
	_add_box(self, "Terminal", origin + Vector3(85, 9, -235), Vector3(95, 18, 65), Color(0.47, 0.55, 0.62), true)
	_add_box(self, "Terminal Glass", origin + Vector3(85, 8, -201), Vector3(74, 8, 0.8), Color(0.12, 0.32, 0.44), false)
	_add_box(self, "Hangar", origin + Vector3(-85, 9, -230), Vector3(65, 18, 55), Color(0.55, 0.57, 0.59), true)

func _add_city(center: Vector3, rows: int, columns: int, spacing: float) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(1, 1, 1)
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = rows * columns
	var rng := RandomNumberGenerator.new()
	rng.seed = 12043
	var index := 0
	for row in range(rows):
		for column in range(columns):
			var height := rng.randf_range(14.0, 92.0)
			var x := center.x + (column - columns / 2.0) * spacing
			var z := center.z + (row - rows / 2.0) * spacing
			var transform := Transform3D(Basis().scaled(Vector3(rng.randf_range(22, 42), height, rng.randf_range(22, 42))), Vector3(x, height / 2.0, z))
			multimesh.set_instance_transform(index, transform)
			index += 1
	var city := MultiMeshInstance3D.new()
	city.name = "InstancedCityBuildings"
	city.multimesh = multimesh
	city.visibility_range_end = 3200.0
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.43, 0.48, 0.53)
	material.roughness = 0.92
	city.material_override = material
	add_child(city)

func _add_mountains() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8041
	for i in range(26):
		var hill := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = rng.randf_range(5.0, 32.0)
		cone.bottom_radius = rng.randf_range(90.0, 190.0)
		cone.height = rng.randf_range(180.0, 440.0)
		hill.mesh = cone
		hill.position = Vector3(1700 + rng.randf_range(-900, 900), cone.height * 0.5 - 4, -1000 + rng.randf_range(-1200, 1200))
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.25, 0.34, 0.31).lerp(Color(0.43, 0.46, 0.42), rng.randf())
		mat.roughness = 1.0
		hill.material_override = mat
		hill.visibility_range_end = 5000.0
		add_child(hill)

func _add_ocean() -> void:
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(5000, 5000)
	water.mesh = plane
	water.position = Vector3(-4200, -0.4, 0)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.035, 0.28, 0.43)
	material.metallic = 0.24
	material.roughness = 0.28
	water.material_override = material
	add_child(water)

func _add_cloud_layer() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in range(10 if _quality == 0 else 15 if _quality == 1 else 18):
		var cloud := Node3D.new()
		cloud.position = Vector3(rng.randf_range(-2200, 2200), rng.randf_range(450, 850), rng.randf_range(-2200, 2200))
		for j in range(3):
			var puff := MeshInstance3D.new()
			var sphere := SphereMesh.new()
			sphere.radius = rng.randf_range(22, 42)
			sphere.height = sphere.radius * 1.1
			puff.mesh = sphere
			puff.position = Vector3(rng.randf_range(-35, 35), rng.randf_range(-8, 8), rng.randf_range(-24, 24))
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(0.94, 0.96, 0.98, 0.9)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.roughness = 1.0
			puff.material_override = mat
			cloud.add_child(puff)
		add_child(cloud)
		_clouds.append(cloud)

func _add_waypoint_marker() -> void:
	_waypoint_marker = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 8.0
	ring.outer_radius = 9.5
	_waypoint_marker.mesh = ring
	_waypoint_marker.position = Vector3(0, 110, -900)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.72, 0.12)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.42, 0.04)
	_waypoint_marker.material_override = mat
	add_child(_waypoint_marker)
	_waypoint = _waypoint_marker.position

func _add_box(parent: Node3D, node_name: String, pos: Vector3, size: Vector3, color: Color, collision: bool, yaw_degrees: float = 0.0) -> void:
	var body := StaticBody3D.new() if collision else Node3D.new()
	body.name = node_name
	body.position = pos
	body.rotation_degrees.y = yaw_degrees
	var mesh_instance := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh_instance.mesh = box
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.86
	mesh_instance.material_override = material
	body.add_child(mesh_instance)
	if collision:
		var shape := CollisionShape3D.new()
		var box_shape := BoxShape3D.new()
		box_shape.size = size
		shape.shape = box_shape
		body.add_child(shape)
	parent.add_child(body)

func _build_aircraft() -> void:
	aircraft = FlightControllerScript.new()
	aircraft.name = "Cessna172Skyhawk"
	aircraft.position = Vector3(0, 0.48, 250)
	aircraft.rotation_degrees.y = 0
	aircraft.sensitivity = aircraft_sensitivity_cache

	# Fuselage collision volume aligned with the aircraft longitudinal axis.
	var body_shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.48
	capsule.height = 7.6
	body_shape.shape = capsule
	body_shape.rotation_degrees.x = 90.0
	aircraft.add_child(body_shape)

	var white := Color(0.88, 0.90, 0.91)
	var red := Color(0.72, 0.12, 0.075)
	var dark := Color(0.055, 0.075, 0.09)
	var glass := Color(0.10, 0.24, 0.31, 0.82)

	# C172 high-wing silhouette: tapered-looking fuselage, cabin and tail group.
	_add_aircraft_mesh_part(aircraft, Vector3(0, 0.12, 0), Vector3(0.42, 0.42, 3.9), white, "Fuselage", 0.0)
	_add_aircraft_mesh_part(aircraft, Vector3(0, 0.06, -2.55), Vector3(0.46, 0.43, 1.45), white, "EngineCowling", 0.0)
	_add_aircraft_mesh_part(aircraft, Vector3(0, 0.78, -0.72), Vector3(0.61, 0.48, 1.18), glass, "CabinCanopy", 0.18)
	_add_aircraft_part(aircraft, Vector3(0, 0.94, -0.76), Vector3(1.18, 0.08, 0.12), dark)
	_add_aircraft_part(aircraft, Vector3(0, 0.50, 0.25), Vector3(0.88, 0.07, 0.10), red)

	# Cockpit panel and six primary flight instruments, facing the seated pilot.
	_add_aircraft_part(aircraft, Vector3(0, 0.30, -1.72), Vector3(1.32, 0.52, 0.13), dark)
	_cockpit_needles.clear()
	for gauge_index in range(6):
		var gauge_x := -0.48 + float(gauge_index % 3) * 0.48
		var gauge_y := 0.40 + (0.14 if gauge_index < 3 else -0.14)
		_cockpit_needles.append(_add_cockpit_gauge(aircraft, Vector3(gauge_x, gauge_y, -1.81), gauge_index))

	# Main high wing and tail surfaces, sized close to the Skyhawk's published span.
	_add_aircraft_part(aircraft, Vector3(0, 1.02, -0.28), Vector3(10.97, 0.16, 1.62), white)
	_add_aircraft_part(aircraft, Vector3(0, 1.10, -0.28), Vector3(10.70, 0.035, 0.045), red)
	_add_aircraft_part(aircraft, Vector3(0, 0.55, 3.15), Vector3(3.35, 0.12, 0.92), white)
	_add_aircraft_part(aircraft, Vector3(0, 1.12, 3.18), Vector3(0.13, 1.18, 0.82), white)
	_add_aircraft_part(aircraft, Vector3(0, 1.68, 3.18), Vector3(0.15, 0.10, 0.74), red)

	# Fixed tricycle landing gear and rubber tyres.
	_add_aircraft_part(aircraft, Vector3(-1.08, -0.02, 0.55), Vector3(0.10, 0.88, 0.10), dark)
	_add_aircraft_part(aircraft, Vector3(1.08, -0.02, 0.55), Vector3(0.10, 0.88, 0.10), dark)
	_add_aircraft_part(aircraft, Vector3(0, -0.02, -2.42), Vector3(0.10, 0.76, 0.10), dark)
	_add_aircraft_mesh_part(aircraft, Vector3(-1.08, -0.31, 0.55), Vector3(0.16, 0.34, 0.34), dark, "LeftTyre", 90.0)
	_add_aircraft_mesh_part(aircraft, Vector3(1.08, -0.31, 0.55), Vector3(0.16, 0.34, 0.34), dark, "RightTyre", 90.0)
	_add_aircraft_mesh_part(aircraft, Vector3(0, -0.31, -2.42), Vector3(0.14, 0.27, 0.27), dark, "NoseTyre", 90.0)

	# Two-blade propeller, animated with engine RPM.
	_propeller = Node3D.new()
	_propeller.name = "Propeller"
	_propeller.position = Vector3(0, 0.10, -3.42)
	aircraft.add_child(_propeller)
	_propeller_blur = MeshInstance3D.new()
	var blur_mesh := SphereMesh.new()
	blur_mesh.radius = 0.5
	blur_mesh.height = 1.0
	_propeller_blur.mesh = blur_mesh
	_propeller_blur.scale = Vector3(1.45, 1.45, 0.025)
	var blur_material := StandardMaterial3D.new()
	blur_material.albedo_color = Color(0.76, 0.84, 0.91, 0.16)
	blur_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blur_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_propeller_blur.material_override = blur_material
	_propeller.add_child(_propeller_blur)
	_add_aircraft_part(_propeller, Vector3(0, 0, 0), Vector3(0.12, 1.62, 0.10), dark)
	_add_aircraft_part(_propeller, Vector3(0, 0, 0), Vector3(1.62, 0.12, 0.10), dark)
	_add_aircraft_mesh_part(_propeller, Vector3.ZERO, Vector3(0.22, 0.24, 0.24), white, "Spinner", 90.0)

	# Navigation lights are small emissive markers, not expensive point lights.
	_add_aircraft_mesh_part(aircraft, Vector3(-5.35, 1.02, -0.28), Vector3(0.12, 0.12, 0.12), Color(0.9, 0.06, 0.04), "LeftNavLight", 0.0, true)
	_add_aircraft_mesh_part(aircraft, Vector3(5.35, 1.02, -0.28), Vector3(0.12, 0.12, 0.12), Color(0.05, 0.22, 0.95), "RightNavLight", 0.0, true)

	# One-shot tyre smoke/dust effect on runway contact; quality-scaled at runtime.
	_landing_dust = GPUParticles3D.new()
	_landing_dust.name = "LandingDust"
	_landing_dust.position = Vector3(0, -0.31, 0.45)
	_landing_dust.amount = 48
	_landing_dust.lifetime = 1.1
	_landing_dust.one_shot = true
	_landing_dust.explosiveness = 0.85
	_landing_dust.emitting = false
	var dust_process := ParticleProcessMaterial.new()
	dust_process.direction = Vector3.UP
	dust_process.spread = 38.0
	dust_process.initial_velocity_min = 0.8
	dust_process.initial_velocity_max = 2.8
	dust_process.gravity = Vector3(0, -2.5, 0)
	dust_process.scale_min = 0.08
	dust_process.scale_max = 0.24
	dust_process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	dust_process.emission_sphere_radius = 0.35
	_landing_dust.process_material = dust_process
	var dust_mesh := SphereMesh.new()
	dust_mesh.radius = 0.5
	dust_mesh.height = 1.0
	var dust_material := StandardMaterial3D.new()
	dust_material.albedo_color = Color(0.58, 0.52, 0.42, 0.42)
	dust_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dust_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dust_mesh.material = dust_material
	_landing_dust.draw_pass_1 = dust_mesh
	aircraft.add_child(_landing_dust)
	add_child(aircraft)

func _add_aircraft_part(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> void:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.position = pos
	var box := BoxMesh.new()
	box.size = size
	mesh_instance.mesh = box
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = 0.12
	material.roughness = 0.48
	mesh_instance.material_override = material
	parent.add_child(mesh_instance)

func _add_cockpit_gauge(parent: Node3D, pos: Vector3, gauge_index: int) -> MeshInstance3D:
	var face := MeshInstance3D.new()
	face.position = pos
	face.rotation_degrees.x = 90.0
	var disc := CylinderMesh.new()
	disc.top_radius = 0.105
	disc.bottom_radius = 0.105
	disc.height = 0.025
	disc.radial_segments = 20
	face.mesh = disc
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.82, 0.84, 0.78)
	material.roughness = 0.72
	face.material_override = material
	parent.add_child(face)
	var needle := MeshInstance3D.new()
	needle.position = pos + Vector3(0, 0, -0.018)
	var needle_mesh := BoxMesh.new()
	needle_mesh.size = Vector3(0.012, 0.095, 0.012)
	needle.mesh = needle_mesh
	var needle_material := StandardMaterial3D.new()
	needle_material.albedo_color = Color(0.12, 0.12, 0.12)
	needle.material_override = needle_material
	parent.add_child(needle)
	return needle

func _update_cockpit_instruments() -> void:
	if _cockpit_needles.size() < 6 or not is_instance_valid(aircraft):
		return
	var altitude_ft := aircraft.altitude * 3.28084
	var vertical_fpm := aircraft.vertical_speed * 196.85
	var angles := [
		clampf(aircraft.indicated_speed_kts / 160.0, 0.0, 1.0) * 270.0 - 135.0,
		clampf(aircraft.rotation_degrees.x, -25.0, 25.0) * 2.5,
		fposmod(altitude_ft / 10000.0 * 360.0, 360.0),
		clampf(aircraft.rotation_degrees.z, -45.0, 45.0) * 2.0,
		aircraft.heading,
		clampf(vertical_fpm / 2000.0, -1.0, 1.0) * 135.0
	]
	for i in range(6):
		_cockpit_needles[i].rotation_degrees.z = -angles[i]

func _add_aircraft_mesh_part(parent: Node3D, pos: Vector3, size: Vector3, color: Color, node_name: String, rotation_x: float = 0.0, emissive: bool = false) -> void:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = node_name
	mesh_instance.position = pos
	mesh_instance.rotation_degrees.x = rotation_x
	mesh_instance.scale = size
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	mesh_instance.mesh = sphere
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = 0.10
	material.roughness = 0.28 if node_name == "CabinCanopy" else 0.52
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if color.a < 1.0 else BaseMaterial3D.TRANSPARENCY_DISABLED
	material.emission_enabled = emissive
	if emissive:
		material.emission = color
		material.emission_energy_multiplier = 1.6
	mesh_instance.material_override = material
	parent.add_child(mesh_instance)

func _build_cameras() -> void:
	chase_camera = Camera3D.new()
	chase_camera.name = "ChaseCamera"
	chase_camera.position = Vector3(0, 7, 266)
	chase_camera.fov = 72.0
	add_child(chase_camera)
	cockpit_camera = Camera3D.new()
	cockpit_camera.name = "CockpitCamera"
	cockpit_camera.position = Vector3(0, 0.75, -0.9)
	cockpit_camera.rotation_degrees = Vector3(-4, 0, 0)
	cockpit_camera.fov = 82.0
	aircraft.add_child(cockpit_camera)
	tower_camera = Camera3D.new()
	tower_camera.name = "TowerCamera"
	tower_camera.position = Vector3(115, 32, 45)
	tower_camera.fov = 58.0
	add_child(tower_camera)
	tower_camera.look_at(Vector3(0, 0, 0), Vector3.UP)
	chase_camera.current = true

func _build_audio() -> void:
	audio_player = AudioStreamPlayer.new()
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = 22050.0
	generator.buffer_length = 0.18
	audio_player.stream = generator
	audio_player.volume_db = -17.0
	add_child(audio_player)
	audio_player.play()
	audio_playback = audio_player.get_stream_playback() as AudioStreamGeneratorPlayback

func _update_engine_audio() -> void:
	if not _engine_audio_enabled or audio_playback == null:
		return
	if not audio_playback.can_push_buffer(256):
		return
	var frames := PackedVector2Array()
	frames.resize(256)
	var frequency := 48.0 + aircraft.throttle * 95.0 + aircraft.airspeed * 0.08
	for i in range(256):
		var sample := sin(_audio_phase) * (0.025 + aircraft.throttle * 0.055)
		if _effect_remaining > 0.0:
			sample += sin(_effect_phase) * 0.055
			_effect_phase = fposmod(_effect_phase + TAU * _effect_frequency / 22050.0, TAU)
			_effect_remaining = maxf(_effect_remaining - 1.0 / 22050.0, 0.0)
		sample += randf_range(-0.004, 0.004) * clampf(aircraft.airspeed / 80.0, 0.0, 1.0)
		_audio_phase = fposmod(_audio_phase + TAU * frequency / 22050.0, TAU)
		frames[i] = Vector2(sample, sample)
	audio_playback.push_buffer(frames)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "FlightHUD"
	add_child(layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(root)

	hud_label = Label.new()
	hud_label.position = Vector2(22, 16)
	hud_label.add_theme_font_size_override("font_size", 20)
	hud_label.add_theme_color_override("font_color", Color.WHITE)
	hud_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	hud_label.add_theme_constant_override("shadow_offset_x", 2)
	hud_label.add_theme_constant_override("shadow_offset_y", 2)
	root.add_child(hud_label)

	status_label = Label.new()
	status_label.text = "SKY PILOT  |  FREE FLIGHT"
	status_label.anchor_left = 0.5
	status_label.anchor_right = 0.5
	status_label.position = Vector2(-155, 18)
	status_label.add_theme_font_size_override("font_size", 19)
	status_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.55))
	root.add_child(status_label)

	mission_label = Label.new()
	mission_label.position = Vector2(22, 94)
	mission_label.add_theme_font_size_override("font_size", 15)
	mission_label.add_theme_color_override("font_color", Color(0.9, 0.96, 1.0))
	root.add_child(mission_label)

	_fps_label = Label.new()
	_fps_label.anchor_left = 1.0
	_fps_label.anchor_right = 1.0
	_fps_label.position = Vector2(-100, 18)
	_fps_label.add_theme_font_size_override("font_size", 14)
	_fps_label.add_theme_color_override("font_color", Color.WHITE)
	root.add_child(_fps_label)

	var throttle_text := Label.new()
	throttle_text.text = "THROTTLE"
	throttle_text.position = Vector2(22, 154)
	throttle_text.add_theme_color_override("font_color", Color.WHITE)
	root.add_child(throttle_text)
	throttle_slider = HSlider.new()
	throttle_slider.position = Vector2(22, 178)
	throttle_slider.size = Vector2(185, 34)
	throttle_slider.min_value = 0.0
	throttle_slider.max_value = 1.0
	throttle_slider.step = 0.01
	throttle_slider.value = 0.0
	throttle_slider.value_changed.connect(func(value: float): aircraft.throttle = value)
	root.add_child(throttle_slider)

	_make_hold_button(root, "PITCH +", Vector2(-190, -220), Vector2(82, 58), "pitch_up")
	_make_hold_button(root, "PITCH -", Vector2(-100, -220), Vector2(82, 58), "pitch_down")
	_make_hold_button(root, "ROLL <", Vector2(-190, -154), Vector2(82, 58), "roll_left")
	_make_hold_button(root, "ROLL >", Vector2(-100, -154), Vector2(82, 58), "roll_right")
	_make_hold_button(root, "YAW <", Vector2(-190, -88), Vector2(82, 58), "yaw_left")
	_make_hold_button(root, "YAW >", Vector2(-100, -88), Vector2(82, 58), "yaw_right")
	_make_hold_button(root, "BRAKE", Vector2(-450, -286), Vector2(82, 52), "brake")

	var gear := _make_button(root, "FIXED GEAR", Vector2(-364, -286), Vector2(78, 52))
	gear.disabled = true
	_flaps_button = _make_button(root, "FLAPS 0°", Vector2(-278, -286), Vector2(78, 52))
	_flaps_button.pressed.connect(aircraft.cycle_flaps)
	var reset := _make_button(root, "RESET", Vector2(-192, -286), Vector2(78, 52))
	reset.pressed.connect(_reset_flight)
	camera_button = _make_button(root, "CAM", Vector2(-106, -286), Vector2(70, 52))
	camera_button.pressed.connect(_cycle_camera)

	mission_picker = OptionButton.new()
	mission_picker.position = Vector2(22, 226)
	mission_picker.size = Vector2(190, 34)
	for mission_name in ["Free Flight", "Takeoff Training", "Climb & Turn", "Circuit & Landing", "Waypoint Run", "Soft Landing", "Coastal Navigation", "Mountain Pass", "Cross-Country", "Night Landing", "Bad Weather Landing"]:
		mission_picker.add_item(mission_name)
	mission_picker.item_selected.connect(_start_mission)
	root.add_child(mission_picker)
	plane_picker = OptionButton.new()
	plane_picker.position = Vector2(233, 320)
	plane_picker.size = Vector2(150, 34)
	plane_picker.add_item("Cessna 172")
	plane_picker.disabled = true
	root.add_child(plane_picker)

	var start_button := _make_button(root, "START", Vector2(22, 266), Vector2(90, 42), false)
	start_button.pressed.connect(func(): _start_mission(mission_picker.selected))
	day_button = _make_button(root, "DAY/NIGHT", Vector2(120, 266), Vector2(105, 42), false)
	day_button.pressed.connect(_toggle_day_night)
	weather_button = _make_button(root, "WEATHER", Vector2(233, 266), Vector2(95, 42), false)
	weather_button.pressed.connect(_cycle_weather)

	var settings_title := Label.new()
	settings_title.text = "SETTINGS"
	settings_title.position = Vector2(22, 322)
	settings_title.add_theme_color_override("font_color", Color.WHITE)
	root.add_child(settings_title)
	sensitivity_slider = HSlider.new()
	sensitivity_slider.position = Vector2(22, 348)
	sensitivity_slider.size = Vector2(145, 26)
	sensitivity_slider.min_value = 0.4
	sensitivity_slider.max_value = 1.8
	sensitivity_slider.step = 0.05
	sensitivity_slider.value = aircraft_sensitivity_cache
	sensitivity_slider.value_changed.connect(_set_sensitivity)
	root.add_child(sensitivity_slider)
	var sensitivity_label := Label.new()
	sensitivity_label.text = "CONTROL SENS."
	sensitivity_label.position = Vector2(22, 374)
	sensitivity_label.add_theme_font_size_override("font_size", 12)
	sensitivity_label.add_theme_color_override("font_color", Color.WHITE)
	root.add_child(sensitivity_label)

	quality_picker = OptionButton.new()
	quality_picker.position = Vector2(22, 398)
	quality_picker.size = Vector2(145, 32)
	quality_picker.add_item("Low quality")
	quality_picker.add_item("Balanced")
	quality_picker.add_item("High quality")
	quality_picker.select(_quality)
	quality_picker.item_selected.connect(_set_quality)
	root.add_child(quality_picker)
	var volume_label := Label.new()
	volume_label.text = "MASTER VOLUME"
	volume_label.position = Vector2(233, 365)
	volume_label.add_theme_font_size_override("font_size", 12)
	volume_label.add_theme_color_override("font_color", Color.WHITE)
	root.add_child(volume_label)
	audio_volume_slider = HSlider.new()
	audio_volume_slider.position = Vector2(233, 388)
	audio_volume_slider.size = Vector2(145, 26)
	audio_volume_slider.min_value = 0.0
	audio_volume_slider.max_value = 1.0
	audio_volume_slider.step = 0.05
	audio_volume_slider.value = 0.5
	audio_volume_slider.value_changed.connect(_set_audio_volume)
	root.add_child(audio_volume_slider)
	_make_joystick(root)

	var controls := Label.new()
	controls.text = "KEYBOARD: W/S pitch • A/D roll • Q/E yaw • R/F throttle • G gear • V flaps • C camera"
	controls.anchor_left = 0.5
	controls.anchor_right = 0.5
	controls.anchor_top = 1.0
	controls.anchor_bottom = 1.0
	controls.position = Vector2(-285, -22)
	controls.add_theme_font_size_override("font_size", 12)
	controls.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	root.add_child(controls)

func _make_hold_button(root: Control, label_text: String, offset: Vector2, button_size: Vector2, action: String) -> void:
	var button := _make_button(root, label_text, offset, button_size)
	button.button_down.connect(func(): _set_touch_action(action, true))
	button.button_up.connect(func(): _set_touch_action(action, false))

func _make_button(root: Control, label_text: String, offset: Vector2, button_size: Vector2, right_anchor: bool = true) -> Button:
	var button := Button.new()
	button.text = label_text
	if right_anchor:
		button.anchor_left = 1.0
		button.anchor_right = 1.0
		button.anchor_top = 1.0
		button.anchor_bottom = 1.0
	button.position = offset
	button.size = button_size
	button.add_theme_font_size_override("font_size", 14)
	root.add_child(button)
	return button

func _set_touch_action(action: String, pressed: bool) -> void:
	match action:
		"pitch_up": _touch_pitch = 1.0 if pressed else 0.0
		"pitch_down": _touch_pitch = -1.0 if pressed else 0.0
		"roll_left": _touch_roll = -1.0 if pressed else 0.0
		"roll_right": _touch_roll = 1.0 if pressed else 0.0
		"yaw_left": _touch_yaw = -1.0 if pressed else 0.0
		"yaw_right": _touch_yaw = 1.0 if pressed else 0.0
		"brake": _braking = pressed

func _update_camera(delta: float) -> void:
	match active_camera_mode:
		0:
			chase_camera.current = true
			var target := aircraft.global_position + aircraft.global_transform.basis * Vector3(0, 4.0, 14.0)
			chase_camera.global_position = chase_camera.global_position.lerp(target, 1.0 - exp(-4.0 * delta))
			chase_camera.look_at(aircraft.global_position + Vector3.UP * 0.7, Vector3.UP)
		1:
			cockpit_camera.current = true
		2:
			tower_camera.current = true
			tower_camera.look_at(aircraft.global_position, Vector3.UP)

func _cycle_camera() -> void:
	active_camera_mode = (active_camera_mode + 1) % 3
	_update_camera(1.0)
	camera_button.text = ["CHASE", "COCKPIT", "TOWER"][active_camera_mode]

func _update_hud() -> void:
	var speed := int(aircraft.indicated_speed_kts)
	var altitude_ft := int(aircraft.altitude * 3.28084)
	var vertical_fpm := int(aircraft.vertical_speed * 196.85)
	var warning := "  STALL!" if aircraft.is_stall_warning() else ""
	hud_label.text = "IAS %03d kt   ALT %05d ft\nHDG %03d°   V/S %+05d ft/min\nRPM %04d   AOA %+04.1f°   G %.1f\nTHR %02d%%   GEAR %s   FLAPS %s%s" % [
		speed, altitude_ft, int(aircraft.heading), vertical_fpm, int(aircraft.engine_rpm),
		aircraft.angle_of_attack, aircraft.load_factor, int(aircraft.throttle * 100.0),
		"FIXED",
		"%02d°" % aircraft.flap_setting_deg, warning
	]
	_fps_label.text = "%d FPS" % Engine.get_frames_per_second()
	var waypoint_distance := aircraft.global_position.distance_to(_waypoint)
	mission_label.text = "MISSION: %s\n%s  |  WAYPOINT %0.1f km  |  SCORE %d" % [
		["FREE FLIGHT", "TAKEOFF TRAINING", "CLIMB & TURN", "CIRCUIT & LANDING", "WAYPOINT RUN", "SOFT LANDING", "COASTAL NAV", "MOUNTAIN PASS", "CROSS-COUNTRY", "NIGHT LANDING", "BAD WEATHER LANDING"][_mission_id],
		"COMPLETE" if _mission_complete else "IN PROGRESS" if _mission_started else "READY",
		waypoint_distance / 1000.0, _mission_score
	]

func _update_world(delta: float) -> void:
	_weather_clock += delta
	if is_instance_valid(aircraft):
		aircraft.wind_velocity = _wind_base + Vector3(sin(_weather_clock * 0.23) * 0.65, 0.0, cos(_weather_clock * 0.17) * 0.45)
	for cloud in _clouds:
		cloud.position.x += delta * 3.2
		if cloud.position.x > 2500:
			cloud.position.x = -2500
	if _rain:
		_rain.global_position = aircraft.global_position + Vector3(0, 70, 0)

func _set_audio_volume(value: float) -> void:
	if is_instance_valid(audio_player):
		audio_player.volume_db = linear_to_db(maxf(value, 0.001))

func _set_sensitivity(value: float) -> void:
	aircraft_sensitivity_cache = value
	if is_instance_valid(aircraft):
		aircraft.sensitivity = value
	_save_settings()

func _set_quality(index: int) -> void:
	# Three scalable presets: preserve frame time on mobile before adding costly effects.
	_quality = clampi(index, 0, 2)
	var scale: float = [0.72, 0.88, 1.0][_quality]
	get_viewport().scaling_3d_scale = scale
	_environment.sdfgi_enabled = false
	_environment.volumetric_fog_enabled = false

	# Real-time directional shadows are disabled on Low and enabled on higher tiers.
	# Keep the shadow distance bounded so distant scenery does not consume GPU time.
	_sun.shadow_enabled = _quality >= 1
	_sun.directional_shadow_max_distance = [0.0, 1800.0, 2600.0][_quality]
	_sun.shadow_bias = 0.06
	_sun.shadow_normal_bias = 1.5

	for cloud in _clouds:
		cloud.visible = _quality > 0
	if is_instance_valid(_rain):
		_rain.amount = [100, 240, 360][_quality]
	_save_settings()

func _set_weather(mode: int) -> void:
	_weather_mode = mode
	_wind_base = [Vector3.ZERO, Vector3(1.5, 0.0, -1.0), Vector3(5.0, 0.0, -3.0)][mode]
	_environment.fog_enabled = mode == 1
	_environment.fog_density = 0.012 if mode == 1 else 0.0012
	if mode == 2 and _rain == null:
		_rain = GPUParticles3D.new()
		_rain.amount = [100, 240, 360][_quality]
		_rain.lifetime = 1.5
		_rain.visibility_aabb = AABB(Vector3(-45, -80, -45), Vector3(90, 100, 90))
		var process_material := ParticleProcessMaterial.new()
		process_material.direction = Vector3(0.05, -1, 0.0)
		process_material.initial_velocity_min = 24.0
		process_material.initial_velocity_max = 34.0
		process_material.gravity = Vector3(0, -3, 0)
		process_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		process_material.emission_box_extents = Vector3(38, 25, 38)
		_rain.process_material = process_material
		var rain_mesh := BoxMesh.new()
		rain_mesh.size = Vector3(0.035, 0.75, 0.035)
		var rain_visual := MeshInstance3D.new()
		rain_visual.mesh = rain_mesh
		var rain_mat := StandardMaterial3D.new()
		rain_mat.albedo_color = Color(0.68, 0.82, 0.94, 0.65)
		rain_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rain_visual.material_override = rain_mat
		_rain.draw_pass_1 = rain_visual.mesh
		add_child(_rain)
	if _rain:
		_rain.emitting = mode == 2
	weather_button.text = ["CLEAR", "FOG", "RAIN"][mode]

func _cycle_weather() -> void:
	_set_weather((_weather_mode + 1) % 3)

func _toggle_day_night() -> void:
	_night_mode = not _night_mode
	_sun.light_energy = 0.12 if _night_mode else 1.15
	_sun.light_color = Color(0.55, 0.62, 0.86) if _night_mode else Color.WHITE
	_environment.background_energy_multiplier = 0.22 if _night_mode else 1.0
	day_button.text = "DAY" if _night_mode else "NIGHT"

func _start_mission(index: int) -> void:
	_mission_id = clampi(index, 0, 10)
	_mission_started = _mission_id != 0
	_mission_complete = false
	_mission_score = 0
	_mission_time = 0.0
	match _mission_id:
		0:
			_waypoint = Vector3(0, 110, -900)
			status_label.text = "FREE FLIGHT"
		1:
			_waypoint = Vector3(0, 100, -500)
			status_label.text = "TAKEOFF: ACCELERATE AND CLIMB"
		2:
			_waypoint = Vector3(0, 150, -1200)
			status_label.text = "CIRCUIT: REACH THE MARKER, THEN LAND"
		3:
			_waypoint = Vector3(0, 160, -1500)
			status_label.text = "WAYPOINT RUN: FLY THROUGH THE RING"
		4:
			_waypoint = Vector3(0, 160, -1500)
			status_label.text = "WAYPOINT RUN: FLY THROUGH THE RING"
		5:
			_waypoint = Vector3(0, 120, -1050)
			status_label.text = "SOFT LANDING: FLY THE MARKER THEN LAND"
		6:
			_waypoint = Vector3(-900, 180, -900)
			status_label.text = "COASTAL NAVIGATION: REACH THE COAST MARKER"
		7:
			_waypoint = Vector3(1850, 220, -1500)
			status_label.text = "MOUNTAIN PASS: CLEAR THE RIDGELINE"
		8:
			_waypoint = Vector3(1350, 180, -1500)
			status_label.text = "CROSS-COUNTRY: FLY TO HIGHLAND"
		9:
			_waypoint = Vector3(0, 130, -1250)
			if not _night_mode:
				_toggle_day_night()
			status_label.text = "NIGHT LANDING: FLY MARKER THEN LAND"
		10:
			_waypoint = Vector3(0, 140, -1300)
			_set_weather(2)
			status_label.text = "WEATHER LANDING: FLY MARKER THEN LAND"
	if is_instance_valid(_waypoint_marker):
		_waypoint_marker.position = _waypoint
	_message_timer = 5.0

func _check_mission_progress() -> void:
	var distance := aircraft.global_position.distance_to(_waypoint)
	if _mission_id == 1 and aircraft.altitude > 120.0 and aircraft.indicated_speed_kts > 65.0:
		_mission_complete = true
		_mission_score = 1000
		status_label.text = "TAKEOFF CHALLENGE COMPLETE"
	elif _mission_id == 2 and distance < 100.0 and aircraft.altitude > 100.0:
		_mission_complete = true
		_mission_score = 800
		status_label.text = "CLIMB AND TURN COMPLETE"
	elif _mission_id == 3 and distance < 100.0:
		_waypoint = Vector3(0, 2, 250)
		_waypoint_marker.position = _waypoint
		status_label.text = "CIRCUIT MARKER REACHED — LAND NOW"
	elif _mission_id in [4, 6, 7, 8] and distance < 100.0:
		_mission_score = 500 if _mission_id != 8 else 750
		_mission_complete = true
		status_label.text = "WAYPOINT CLEARED — MISSION COMPLETE"
	elif _mission_id in [5, 9, 10] and distance < 100.0:
		_waypoint = Vector3(0, 2, 250)
		_waypoint_marker.position = _waypoint
		status_label.text = "APPROACH THE RUNWAY AND LAND"

func _on_touchdown(impact_speed: float) -> void:
	if is_instance_valid(_landing_dust) and impact_speed < 4.5:
		_landing_dust.restart()
	_effect_frequency = 190.0 if impact_speed < 3.0 else 115.0
	_effect_remaining = 0.32
	var quality := clampf(1.0 - impact_speed / 9.0, 0.0, 1.0)
	_mission_score += int(quality * 500.0)
	if impact_speed < 2.5:
		status_label.text = "BUTTER LANDING  +%d" % int(quality * 500.0)
	elif impact_speed < 5.0:
		status_label.text = "SAFE LANDING  +%d" % int(quality * 500.0)
	else:
		status_label.text = "HARD LANDING"
	if _mission_id in [3, 5, 9, 10] and _mission_started:
		_mission_complete = true
		status_label.text = "MISSION COMPLETE  SCORE %d" % _mission_score
	_message_timer = 8.0

func _on_crash() -> void:
	_effect_frequency = 62.0
	_effect_remaining = 1.2
	status_label.text = "CRASH — PRESS RESET"
	_message_timer = 99999.0

func _reset_flight() -> void:
	aircraft.reset_aircraft()
	throttle_slider.value = 0.0
	_touch_pitch = 0.0
	_touch_roll = 0.0
	_touch_yaw = 0.0
	_braking = false
	status_label.text = "AIRCRAFT RESET"
	_message_timer = 3.0

func _make_joystick(root: Control) -> void:
	_joystick_base = Panel.new()
	_joystick_base.anchor_top = 1.0
	_joystick_base.anchor_bottom = 1.0
	_joystick_base.position = Vector2(235, -178)
	_joystick_base.size = Vector2(148, 148)
	var base_style := StyleBoxFlat.new()
	base_style.bg_color = Color(0.04, 0.08, 0.12, 0.48)
	base_style.border_color = Color(0.85, 0.92, 1.0, 0.7)
	base_style.set_border_width_all(2)
	base_style.set_corner_radius_all(74)
	_joystick_base.add_theme_stylebox_override("panel", base_style)
	root.add_child(_joystick_base)
	_joystick_knob = Panel.new()
	_joystick_knob.anchor_top = 1.0
	_joystick_knob.anchor_bottom = 1.0
	_joystick_knob.position = Vector2(281, -132)
	_joystick_knob.size = Vector2(56, 56)
	var knob_style := StyleBoxFlat.new()
	knob_style.bg_color = Color(0.32, 0.66, 0.88, 0.82)
	knob_style.border_color = Color.WHITE
	knob_style.set_border_width_all(2)
	knob_style.set_corner_radius_all(28)
	_joystick_knob.add_theme_stylebox_override("panel", knob_style)
	root.add_child(_joystick_knob)

func _update_joystick(screen_position: Vector2) -> void:
	var view_size := get_viewport().get_visible_rect().size
	var center := Vector2(309, view_size.y - 104)
	var offset := (screen_position - center).limit_length(58.0)
	_touch_roll = clampf(offset.x / 58.0, -1.0, 1.0)
	_touch_pitch = clampf(-offset.y / 58.0, -1.0, 1.0)
	_joystick_knob.position = Vector2(281, -132.0) + offset

func _set_aircraft_type(_index: int) -> void:
	_aircraft_type = 0
	aircraft.max_thrust = 2850.0
	aircraft.mass_kg = 1111.0
	aircraft.wing_area = 16.17
	aircraft.stall_speed_kts = 53.0
	aircraft.stall_angle_deg = 15.5
	status_label.text = "CESSNA 172 SKYHAWK"
	_message_timer = 3.0

func _update_streaming(delta: float) -> void:
	_stream_timer -= delta
	if _stream_timer > 0.0:
		return
	_stream_timer = 1.0
	var cx := int(floor(aircraft.global_position.x / 500.0))
	var cz := int(floor(aircraft.global_position.z / 500.0))
	for x in range(cx - 2, cx + 3):
		for z in range(cz - 2, cz + 3):
			var key := str(x) + "," + str(z)
			if not _streamed_chunks.has(key):
				_streamed_chunks[key] = _create_world_chunk(x, z)
	for key in _streamed_chunks.keys():
		var coords: PackedStringArray = key.split(",")
		if abs(int(coords[0]) - cx) > 2 or abs(int(coords[1]) - cz) > 2:
			var old_chunk: Node = _streamed_chunks[key]
			old_chunk.queue_free()
			_streamed_chunks.erase(key)

func _create_world_chunk(cx: int, cz: int) -> Node3D:
	var chunk := Node3D.new()
	chunk.name = "WorldChunk_%d_%d" % [cx, cz]
	chunk.position = Vector3(cx * 500.0, 0, cz * 500.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(hash(Vector2i(cx, cz)))
	var building_mesh := BoxMesh.new()
	building_mesh.size = Vector3(1, 1, 1)
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = building_mesh
	multimesh.instance_count = 8
	for i in range(8):
		var h := rng.randf_range(12.0, 55.0)
		var w := rng.randf_range(18.0, 34.0)
		var d := rng.randf_range(18.0, 34.0)
		var p := Vector3(rng.randf_range(-220, 220), h * 0.5, rng.randf_range(-220, 220))
		multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(w, h, d)), p))
	var buildings := MultiMeshInstance3D.new()
	buildings.multimesh = multimesh
	buildings.visibility_range_end = 1600.0
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.38, 0.43, 0.48)
	material.roughness = 0.95
	buildings.material_override = material
	chunk.add_child(buildings)
	add_child(chunk)
	return chunk

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var view_size := get_viewport().get_visible_rect().size
		var center := Vector2(309, view_size.y - 104)
		if event.pressed and event.position.distance_to(center) < 92.0:
			_joystick_active = true
			_update_joystick(event.position)
		elif not event.pressed and _joystick_active:
			_joystick_active = false
			_touch_pitch = 0.0
			_touch_roll = 0.0
			_joystick_knob.position = Vector2(281, -132.0)
	elif event is InputEventScreenDrag and _joystick_active:
		_update_joystick(event.position)
	if event.is_action_pressed("camera_cycle"):
		_cycle_camera()
	elif event.is_action_pressed("pause_game"):
		aircraft.set_physics_process(not aircraft.is_physics_processing())
		status_label.text = "PAUSED" if not aircraft.is_physics_processing() else "RESUMED"
