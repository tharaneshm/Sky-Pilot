extends Node3D

const FlightControllerScript = preload("res://scripts/flight_controller.gd")
var aircraft: FlightController
var chase_camera: Camera3D
var hud_label: Label
var status_label: Label
var throttle_slider: HSlider
var _touch_pitch := 0.0
var _touch_roll := 0.0
var _touch_yaw := 0.0
var _braking := false
var _message_timer := 0.0

func _ready() -> void:
	_build_world()
	_build_aircraft()
	_build_camera()
	_build_hud()
	aircraft.aircraft_crashed.connect(_on_crash)
	aircraft.touchdown.connect(_on_touchdown)

func _process(delta: float) -> void:
	if is_instance_valid(aircraft):
		aircraft.set_touch_input(_touch_pitch, _touch_roll, _touch_yaw, _braking)
		if is_instance_valid(throttle_slider):
			aircraft.throttle = throttle_slider.value
		_update_hud()
		if chase_camera:
			var target := aircraft.global_position + aircraft.global_transform.basis * Vector3(0, 3.2, 11.5)
			chase_camera.global_position = chase_camera.global_position.lerp(target, 1.0 - exp(-4.5 * delta))
			chase_camera.look_at(aircraft.global_position + Vector3.UP, Vector3.UP)
	if _message_timer > 0.0:
		_message_timer -= delta
		if _message_timer <= 0.0 and status_label:
			status_label.text = "READY FOR TAKEOFF"

func _build_world() -> void:
	var world_environment := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.12, 0.34, 0.62)
	sky_material.sky_horizon_color = Color(0.66, 0.82, 0.94)
	sky_material.ground_bottom_color = Color(0.12, 0.18, 0.22)
	sky_material.ground_horizon_color = Color(0.48, 0.58, 0.62)
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world_environment.environment = environment
	add_child(world_environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -32, 0)
	sun.light_energy = 1.15
	add_child(sun)
	_add_box(self, "Terrain", Vector3(0, -1.0, 0), Vector3(1800, 2, 1800), Color(0.20, 0.39, 0.22), true)
	_add_box(self, "Runway", Vector3(0, 0.08, 0), Vector3(34, 0.16, 520), Color(0.16, 0.17, 0.19), true)
	for z in range(-240, 241, 40):
		_add_box(self, "RunwayMarking", Vector3(0, 0.18, z), Vector3(1.2, 0.04, 18), Color(0.92, 0.92, 0.84), false)
	_add_box(self, "LeftRunwayEdge", Vector3(-16, 0.18, 0), Vector3(0.5, 0.04, 520), Color(0.88, 0.88, 0.82), false)
	_add_box(self, "RightRunwayEdge", Vector3(16, 0.18, 0), Vector3(0.5, 0.04, 520), Color(0.88, 0.88, 0.82), false)
	_add_box(self, "Hangar", Vector3(48, 8, -165), Vector3(45, 16, 36), Color(0.48, 0.53, 0.58), true)
	_add_box(self, "HangarDoor", Vector3(48, 4, -146.7), Vector3(20, 8, 0.3), Color(0.18, 0.22, 0.27), false)

func _add_box(parent: Node3D, node_name: String, pos: Vector3, size: Vector3, color: Color, collision: bool) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	var mesh_instance := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh_instance.mesh = box
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.88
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
	aircraft.position = Vector3(0, 2.0, 170)
	aircraft.rotation_degrees.y = 180
	var body_shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 1.0
	capsule.height = 5.5
	body_shape.shape = capsule
	body_shape.rotation_degrees.z = 90
	aircraft.add_child(body_shape)
	_add_aircraft_box(aircraft, Vector3(0, 0, 0), Vector3(1.4, 1.5, 6.0), Color(0.88, 0.90, 0.93))
	_add_aircraft_box(aircraft, Vector3(0, 0.05, 0), Vector3(15.0, 0.22, 2.0), Color(0.92, 0.22, 0.10))
	_add_aircraft_box(aircraft, Vector3(0, 0.9, 2.1), Vector3(6.0, 0.16, 1.0), Color(0.92, 0.22, 0.10))
	_add_aircraft_box(aircraft, Vector3(0, 0.55, 2.55), Vector3(0.2, 2.0, 0.9), Color(0.92, 0.22, 0.10))
	_add_aircraft_box(aircraft, Vector3(0, -0.8, 1.2), Vector3(0.18, 1.1, 0.18), Color(0.12, 0.13, 0.15))
	_add_aircraft_box(aircraft, Vector3(0, -0.25, -2.5), Vector3(1.1, 0.85, 1.3), Color(0.16, 0.36, 0.56))
	add_child(aircraft)

func _add_aircraft_box(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> void:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.position = pos
	var box := BoxMesh.new()
	box.size = size
	mesh_instance.mesh = box
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = 0.18
	material.roughness = 0.42
	mesh_instance.material_override = material
	parent.add_child(mesh_instance)

func _build_camera() -> void:
	chase_camera = Camera3D.new()
	chase_camera.name = "ChaseCamera"
	chase_camera.position = Vector3(0, 6, 185)
	chase_camera.fov = 72.0
	add_child(chase_camera)
	chase_camera.look_at(aircraft.global_position, Vector3.UP)
	chase_camera.current = true

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "FlightHUD"
	add_child(layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(root)
	hud_label = Label.new()
	hud_label.position = Vector2(24, 18)
	hud_label.add_theme_font_size_override("font_size", 22)
	hud_label.add_theme_color_override("font_color", Color.WHITE)
	hud_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	hud_label.add_theme_constant_override("shadow_offset_x", 2)
	hud_label.add_theme_constant_override("shadow_offset_y", 2)
	root.add_child(hud_label)
	status_label = Label.new()
	status_label.text = "READY FOR TAKEOFF"
	status_label.anchor_left = 0.5
	status_label.anchor_right = 0.5
	status_label.position = Vector2(-130, 22)
	status_label.add_theme_font_size_override("font_size", 20)
	status_label.add_theme_color_override("font_color", Color(1.0, 0.91, 0.55))
	root.add_child(status_label)
	var throttle_text := Label.new()
	throttle_text.text = "THROTTLE"
	throttle_text.position = Vector2(24, 120)
	throttle_text.add_theme_color_override("font_color", Color.WHITE)
	root.add_child(throttle_text)
	throttle_slider = HSlider.new()
	throttle_slider.position = Vector2(24, 148)
	throttle_slider.size = Vector2(190, 34)
	throttle_slider.min_value = 0.0
	throttle_slider.max_value = 1.0
	throttle_slider.step = 0.01
	throttle_slider.value = 0.35
	root.add_child(throttle_slider)
	_make_hold_button(root, "PITCH +", Vector2(-190, -160), Vector2(82, 58), "pitch_up")
	_make_hold_button(root, "PITCH -", Vector2(-190, -92), Vector2(82, 58), "pitch_down")
	_make_hold_button(root, "ROLL <", Vector2(24, -160), Vector2(82, 58), "roll_left")
	_make_hold_button(root, "ROLL >", Vector2(116, -160), Vector2(82, 58), "roll_right")
	_make_hold_button(root, "YAW <", Vector2(24, -92), Vector2(82, 58), "yaw_left")
	_make_hold_button(root, "YAW >", Vector2(116, -92), Vector2(82, 58), "yaw_right")
	_make_hold_button(root, "BRAKE", Vector2(-190, -228), Vector2(82, 54), "brake")
	var gear := _make_button(root, "GEAR", Vector2(-104, -228), Vector2(82, 54))
	gear.pressed.connect(func(): aircraft.landing_gear_down = not aircraft.landing_gear_down)
	var flaps := _make_button(root, "FLAPS", Vector2(-18, -228), Vector2(82, 54))
	flaps.pressed.connect(func(): aircraft.flaps_deployed = not aircraft.flaps_deployed)
	var reset := _make_button(root, "RESET", Vector2(68, -228), Vector2(82, 54))
	reset.pressed.connect(func(): aircraft.reset_aircraft())
	var help := Label.new()
	help.text = "W/S pitch  |  A/D roll  |  Q/E yaw  |  R/F throttle  |  G gear  |  V flaps"
	help.anchor_left = 0.5
	help.anchor_right = 0.5
	help.anchor_top = 1.0
	help.anchor_bottom = 1.0
	help.position = Vector2(-270, -28)
	help.add_theme_font_size_override("font_size", 13)
	help.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	root.add_child(help)

func _make_hold_button(root: Control, text_value: String, offset: Vector2, button_size: Vector2, action: String) -> void:
	var button := _make_button(root, text_value, offset, button_size)
	button.button_down.connect(func(): _set_action(action, true))
	button.button_up.connect(func(): _set_action(action, false))

func _make_button(root: Control, text_value: String, offset: Vector2, button_size: Vector2) -> Button:
	var button := Button.new()
	button.text = text_value
	button.anchor_left = 1.0
	button.anchor_right = 1.0
	button.anchor_top = 1.0
	button.anchor_bottom = 1.0
	button.position = offset
	button.size = button_size
	button.add_theme_font_size_override("font_size", 15)
	root.add_child(button)
	return button

func _set_action(action: String, pressed: bool) -> void:
	match action:
		"pitch_up": _touch_pitch = -1.0 if pressed else 0.0
		"pitch_down": _touch_pitch = 1.0 if pressed else 0.0
		"roll_left": _touch_roll = -1.0 if pressed else 0.0
		"roll_right": _touch_roll = 1.0 if pressed else 0.0
		"yaw_left": _touch_yaw = -1.0 if pressed else 0.0
		"yaw_right": _touch_yaw = 1.0 if pressed else 0.0
		"brake": _braking = pressed

func _update_hud() -> void:
	var speed_kts := aircraft.airspeed * 1.94384
	var altitude_ft := aircraft.altitude * 3.28084
	hud_label.text = "SPD  %03d kt     ALT  %05d ft\nHDG  %03d°        V/S  %+04d ft/min\nTHR  %02d%%       %s  %s" % [
		int(speed_kts), int(altitude_ft), int(aircraft.heading),
		int(aircraft.vertical_speed * 196.85), int(aircraft.throttle * 100.0),
		"GEAR" if aircraft.landing_gear_down else "GEAR UP",
		"FLAPS" if aircraft.flaps_deployed else "CLEAN"
	]

func _on_crash() -> void:
	status_label.text = "AIRCRAFT DAMAGED - PRESS RESET"
	_message_timer = 99999.0

func _on_touchdown(vertical_impact_speed: float) -> void:
	status_label.text = "SMOOTH LANDING" if vertical_impact_speed < 3.0 else "FIRM LANDING"
	_message_timer = 4.0
