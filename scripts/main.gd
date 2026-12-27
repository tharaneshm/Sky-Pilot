extends Node3D

const FlightControllerScript = preload("res://scripts/flight_controller.gd")
const WORLD_LIMIT := 4200.0

var aircraft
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
var quality_picker: OptionButton
var weather_button: Button
var day_button: Button
var camera_button: Button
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
var _night_mode := false
var _sun: DirectionalLight3D
var _environment: Environment
var _clouds: Array[Node3D] = []
var _rain: GPUParticles3D
var _fps_label: Label
var _settings := ConfigFile.new()
var _quality := 1
var _engine_audio_enabled := true

func _ready() -> void:
	_setup_input_map()
	_load_settings()
	_build_world()
	_build_aircraft()
	_build_cameras()
	_build_audio()
	_build_hud()
	aircraft.aircraft_crashed.connect(_on_crash)
	aircraft.touchdown.connect(_on_touchdown)
	_set_quality(_quality)
	_set_weather(_weather_mode)
	_start_mission(0)

func _process(delta: float) -> void:
	if not is_instance_valid(aircraft):
		return
	aircraft.set_touch_input(_touch_pitch, _touch_roll, _touch_yaw, _braking)
	if is_instance_valid(throttle_slider):
		aircraft.throttle = throttle_slider.value
	_update_camera(delta)
	_update_hud()
	_update_world(delta)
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
		"toggle_gear": KEY_G, "toggle_flaps": KEY_V,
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
	_environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_environment.fog_enabled = false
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
	for side in [-1.0, 1.0]:
		_add_box(self, "Runway Edge", origin + runway_basis * Vector3(side * 18.0, 0.18, 0), Vector3(0.45, 0.04, 700), Color(0.9, 0.9, 0.84), false, yaw)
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
	for i in range(18):
		var cloud := Node3D.new()
		cloud.position = Vector3(rng.randf_range(-2200, 2200), rng.randf_range(450, 850), rng.randf_range(-2200, 2200))
		for j in range(4):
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
	aircraft.name = "TrainerAircraft"
	aircraft.position = Vector3(0, 2.1, 250)
	aircraft.rotation_degrees.y = 0
	aircraft.sensitivity = aircraft_sensitivity_cache
	var body_shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.72
	capsule.height = 5.4
	body_shape.shape = capsule
	body_shape.rotation_degrees.z = 90
	aircraft.add_child(body_shape)
	_add_aircraft_part(aircraft, Vector3(0, 0, 0), Vector3(1.35, 1.35, 6.2), Color(0.87, 0.9, 0.94))
	_add_aircraft_part(aircraft, Vector3(0, 0.08, 0), Vector3(16.0, 0.22, 2.0), Color(0.92, 0.23, 0.10))
	_add_aircraft_part(aircraft, Vector3(0, 0.88, 2.35), Vector3(6.0, 0.16, 1.0), Color(0.92, 0.23, 0.10))
	_add_aircraft_part(aircraft, Vector3(0, 0.54, 2.75), Vector3(0.2, 1.7, 0.9), Color(0.92, 0.23, 0.10))
	_add_aircraft_part(aircraft, Vector3(0, -0.65, 1.1), Vector3(0.18, 1.0, 0.18), Color(0.13, 0.14, 0.16))
	_add_aircraft_part(aircraft, Vector3(0, -0.18, -2.55), Vector3(1.2, 0.8, 1.2), Color(0.14, 0.35, 0.55))
	add_child(aircraft)

func _add_aircraft_part(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> void:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.position = pos
	var box := BoxMesh.new()
	box.size = size
	mesh_instance.mesh = box
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = 0.16
	material.roughness = 0.42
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
	root.add_child(throttle_slider)

	_make_hold_button(root, "PITCH +", Vector2(-188, -154), Vector2(82, 58), "pitch_up")
	_make_hold_button(root, "PITCH -", Vector2(-188, -88), Vector2(82, 58), "pitch_down")
	_make_hold_button(root, "ROLL <", Vector2(20, -154), Vector2(82, 58), "roll_left")
	_make_hold_button(root, "ROLL >", Vector2(110, -154), Vector2(82, 58), "roll_right")
	_make_hold_button(root, "YAW <", Vector2(20, -88), Vector2(82, 58), "yaw_left")
	_make_hold_button(root, "YAW >", Vector2(110, -88), Vector2(82, 58), "yaw_right")
	_make_hold_button(root, "BRAKE", Vector2(-188, -220), Vector2(82, 52), "brake")

	var gear := _make_button(root, "GEAR", Vector2(-100, -220), Vector2(78, 52))
	gear.pressed.connect(func(): aircraft.landing_gear_down = not aircraft.landing_gear_down)
	var flaps := _make_button(root, "FLAPS", Vector2(-16, -220), Vector2(78, 52))
	flaps.pressed.connect(func(): aircraft.flaps_deployed = not aircraft.flaps_deployed)
	var reset := _make_button(root, "RESET", Vector2(68, -220), Vector2(78, 52))
	reset.pressed.connect(_reset_flight)
	camera_button = _make_button(root, "CAM", Vector2(152, -220), Vector2(70, 52))
	camera_button.pressed.connect(_cycle_camera)

	mission_picker = OptionButton.new()
	mission_picker.position = Vector2(22, 226)
	mission_picker.size = Vector2(190, 34)
	for mission_name in ["Free Flight", "Takeoff Training", "Circuit & Landing", "Waypoint Run", "Cross-Country"]:
		mission_picker.add_item(mission_name)
	mission_picker.item_selected.connect(_start_mission)
	root.add_child(mission_picker)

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
		"pitch_up": _touch_pitch = -1.0 if pressed else 0.0
		"pitch_down": _touch_pitch = 1.0 if pressed else 0.0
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
	hud_label.text = "IAS %03d kt   ALT %05d ft\nHDG %03d°   V/S %+05d ft/min\nTHR %02d%%   GEAR %s   FLAPS %s%s" % [
		speed, altitude_ft, int(aircraft.heading), vertical_fpm, int(aircraft.throttle * 100.0),
		"DOWN" if aircraft.landing_gear_down else "UP",
		"ON" if aircraft.flaps_deployed else "OFF", warning
	]
	_fps_label.text = "%d FPS" % Engine.get_frames_per_second()
	var waypoint_distance := aircraft.global_position.distance_to(_waypoint)
	mission_label.text = "MISSION: %s\n%s  |  WAYPOINT %0.1f km  |  SCORE %d" % [
		["FREE FLIGHT", "TAKEOFF TRAINING", "CIRCUIT & LANDING", "WAYPOINT RUN", "CROSS-COUNTRY"][_mission_id],
		"COMPLETE" if _mission_complete else "IN PROGRESS" if _mission_started else "READY",
		waypoint_distance / 1000.0, _mission_score
	]

func _update_world(delta: float) -> void:
	for cloud in _clouds:
		cloud.position.x += delta * 3.2
		if cloud.position.x > 2500:
			cloud.position.x = -2500
	if _rain:
		_rain.global_position = aircraft.global_position + Vector3(0, 70, 0)

func _set_sensitivity(value: float) -> void:
	aircraft_sensitivity_cache = value
	if is_instance_valid(aircraft):
		aircraft.sensitivity = value
	_save_settings()

func _set_quality(index: int) -> void:
	_quality = index
	var scale := [0.72, 0.88, 1.0][index]
	get_viewport().scaling_3d_scale = scale
	_environment.sdfgi_enabled = false
	_environment.volumetric_fog_enabled = false
	for cloud in _clouds:
		cloud.visible = index > 0
	_save_settings()

func _set_weather(mode: int) -> void:
	_weather_mode = mode
	_environment.fog_enabled = mode == 1
	_environment.fog_density = 0.012 if mode == 1 else 0.0
	if mode == 2 and _rain == null:
		_rain = GPUParticles3D.new()
		_rain.amount = 450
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
		_rain.draw_pass_1 = rain_visual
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
	_mission_id = clampi(index, 0, 4)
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
			_waypoint = Vector3(1350, 180, -1500)
			status_label.text = "CROSS-COUNTRY: FLY TO HIGHLAND"
	if is_instance_valid(_waypoint_marker):
		_waypoint_marker.position = _waypoint
	_message_timer = 5.0

func _check_mission_progress() -> void:
	var distance := aircraft.global_position.distance_to(_waypoint)
	if _mission_id == 1 and aircraft.altitude > 120.0 and aircraft.indicated_speed_kts > 65.0:
		_mission_complete = true
		_mission_score = 1000
		status_label.text = "TAKEOFF CHALLENGE COMPLETE"
	elif _mission_id in [2, 3, 4] and distance < (55.0 if _mission_id == 3 else 110.0):
		if _mission_id == 3:
			_mission_score = 500
			_mission_complete = true
			status_label.text = "WAYPOINT CLEARED — RETURN TO LAND"
		elif _mission_id == 4:
			_mission_score = 750
			_mission_complete = true
			status_label.text = "CROSS-COUNTRY COMPLETE"
		else:
			_waypoint = Vector3(0, 2, 250)
			_waypoint_marker.position = _waypoint
			status_label.text = "MARKER REACHED — LAND AT COASTAL AIRPORT"

func _on_touchdown(impact_speed: float) -> void:
	var quality := clampf(1.0 - impact_speed / 9.0, 0.0, 1.0)
	_mission_score += int(quality * 500.0)
	if impact_speed < 2.5:
		status_label.text = "BUTTER LANDING  +%d" % int(quality * 500.0)
	elif impact_speed < 5.0:
		status_label.text = "SAFE LANDING  +%d" % int(quality * 500.0)
	else:
		status_label.text = "HARD LANDING"
	if _mission_id == 2 and _mission_started:
		_mission_complete = true
		status_label.text = "MISSION COMPLETE  SCORE %d" % _mission_score
	_message_timer = 8.0

func _on_crash() -> void:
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

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("camera_cycle"):
		_cycle_camera()
	elif event.is_action_pressed("pause_game"):
		get_tree().paused = not get_tree().paused
		if get_tree().paused:
			status_label.text = "PAUSED — PRESS ESC TO RESUME"
