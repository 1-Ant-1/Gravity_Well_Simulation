extends CanvasLayer

@export var jet_path: NodePath

@onready var jet: Node3D = get_node_or_null(jet_path)

var flight_hud: Control = null
var sandbox_panel: Control = null

var speed_label: Label = null
var attitude_label: Label = null
var horizon_bar: ProgressBar = null
var altitude_label: Label = null
var stop_sim_button: Button = null

var jet_mass_label: Label = null
var jet_mass_slider: HSlider = null
var jet_accel_label: Label = null
var jet_accel_slider: HSlider = null
var jet_size_label: Label = null
var jet_size_slider: HSlider = null

var size_label: Label = null
var size_slider: HSlider = null
var mass_label: Label = null
var mass_slider: HSlider = null
var trimesh_toggle: CheckButton = null
var spawn_button: Button = null
var clear_button: Button = null
var play_button: Button = null

var spawned_planets: Array[RigidBody3D] = []
var active_planet: RigidBody3D = null
var is_playing: bool = false
var is_dragging_planet: bool = false
var is_looking_around: bool = false
var last_jet_pos: Vector3 = Vector3.ZERO

# Controls the active Camera3D directly in Setup Mode
var active_cam: Camera3D = null
var saved_cam_transform: Transform3D
var has_saved_cam: bool = false
var cam_yaw: float = 0.0
var cam_pitch: float = -0.75
var cam_move_speed: float = 80.0
var cam_zoom_step: float = 15.0
var hint_label: Label = null

func _find_ci(node_name: String) -> Node:
	var target := node_name.to_lower()
	for child in find_children("*", "", true, false):
		if child.name.to_lower() == target:
			return child
	return null

func _find_parent_panel(ctrl: Node) -> Control:
	var curr := ctrl
	while curr != null and curr != self:
		if curr is PanelContainer or curr is Panel:
			return curr
		curr = curr.get_parent()
	return null

func _ready() -> void:
	speed_label = _find_ci("SpeedLabel")
	attitude_label = _find_ci("AttitudeLabel")
	horizon_bar = _find_ci("HorizonBar")
	altitude_label = _find_ci("AltitudeLabel")
	stop_sim_button = _find_ci("StopSimButton")
	
	jet_mass_label = _find_ci("JetMassLabel")
	jet_mass_slider = _find_ci("JetMassSlider")
	jet_accel_label = _find_ci("JetAccelLabel")
	jet_accel_slider = _find_ci("JetAccelSlider")
	jet_size_label = _find_ci("JetSizeLabel")
	jet_size_slider = _find_ci("JetSizeSlider")
	
	size_label = _find_ci("SizeLabel")
	size_slider = _find_ci("SizeSlider")
	mass_label = _find_ci("MassLabel")
	mass_slider = _find_ci("MassSlider")
	trimesh_toggle = _find_ci("TrimeshToggle")
	spawn_button = _find_ci("SpawnButton")
	clear_button = _find_ci("ClearButton")
	play_button = _find_ci("PlayButton")
	
	flight_hud = _find_ci("FlightHUD")
	if flight_hud == null and speed_label != null:
		flight_hud = _find_parent_panel(speed_label)
		
	sandbox_panel = _find_ci("SandboxPanel")
	if sandbox_panel == null and play_button != null:
		sandbox_panel = _find_parent_panel(play_button)
	if sandbox_panel == null and size_slider != null:
		sandbox_panel = _find_parent_panel(size_slider)

	for ctrl in find_children("*", "Control", true, false):
		if ctrl is BaseButton or ctrl is Slider:
			ctrl.focus_mode = Control.FOCUS_NONE

	_setup_clean_layout()
	
	if jet_mass_slider:
		jet_mass_slider.value_changed.connect(_on_jet_mass_changed)
		_on_jet_mass_changed(jet_mass_slider.value)
	if jet_accel_slider:
		jet_accel_slider.value_changed.connect(_on_jet_accel_changed)
		_on_jet_accel_changed(jet_accel_slider.value)
	if jet_size_slider:
		jet_size_slider.value_changed.connect(_on_jet_size_changed)
		_on_jet_size_changed(jet_size_slider.value)
	if size_slider:
		size_slider.value_changed.connect(_on_size_changed)
		_on_size_changed(size_slider.value)
	if mass_slider:
		mass_slider.value_changed.connect(_on_mass_changed)
		_on_mass_changed(mass_slider.value)
	if trimesh_toggle:
		trimesh_toggle.toggled.connect(_on_trimesh_toggled)
	if spawn_button:
		spawn_button.text = "Place New Planet"
		spawn_button.pressed.connect(_on_spawn_pressed)
	if clear_button:
		clear_button.pressed.connect(_on_clear_pressed)
	if play_button:
		play_button.text = "START SIMULATION"
		play_button.pressed.connect(_on_play_pressed)
	if stop_sim_button:
		stop_sim_button.text = "STOP SIMULATION"
		stop_sim_button.pressed.connect(_enter_sandbox_mode)
		
	if is_instance_valid(jet):
		last_jet_pos = jet.global_position
		
	call_deferred("_enter_sandbox_mode")

func _setup_clean_layout() -> void:
	if sandbox_panel:
		sandbox_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
		sandbox_panel.position = Vector2(20, 20)
		sandbox_panel.custom_minimum_size = Vector2(280, 0)
		
	if flight_hud:
		flight_hud.set_anchors_preset(Control.PRESET_TOP_LEFT)
		flight_hud.position = Vector2(20, 20)
		flight_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
		
	if stop_sim_button:
		if stop_sim_button.get_parent() != self:
			stop_sim_button.reparent(self)
		stop_sim_button.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		stop_sim_button.custom_minimum_size = Vector2(220, 44)
		stop_sim_button.position = Vector2(
			get_viewport().get_visible_rect().size.x * 0.5 - 110,
			get_viewport().get_visible_rect().size.y - 65
		)
		
	hint_label = Label.new()
	hint_label.text = "Setup mode: LMB Drag=Move Planet | RMB Drag=Look | WASD=Move | Wheel=Zoom | ESC(in flight)=Toggle Cursor"
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	hint_label.position = Vector2(0, 15)
	hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hint_label)

func _is_mouse_over_panel(mouse_pos: Vector2) -> bool:
	if sandbox_panel and sandbox_panel.visible:
		if sandbox_panel.get_global_rect().has_point(mouse_pos):
			return true
	return false

func _pause_jet_tree(paused: bool) -> void:
	if not is_instance_valid(jet):
		return
	# Pause all scripts inside the instanced JET scne
	var nodes: Array[Node] = [jet]
	nodes.append_array(jet.find_children("*", "", true, false))
	for n in nodes:
		n.set_process(not paused)
		n.set_physics_process(not paused)
		n.set_process_input(not paused)
		n.set_process_unhandled_input(not paused)
	if "freeze" in jet:
		jet.set("freeze", paused)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE or event.keycode == KEY_TAB:
			if is_playing:
				if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				else:
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				get_viewport().set_input_as_handled()
				return

	if not is_playing and is_instance_valid(active_cam):
		if event is InputEventMouseButton:
			if event.pressed and _is_mouse_over_panel(event.position):
				return
				
			if event.button_index == MOUSE_BUTTON_RIGHT:
				is_looking_around = event.pressed
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if is_looking_around else Input.MOUSE_MODE_VISIBLE
					
			elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
				active_cam.global_position += -active_cam.global_transform.basis.z * cam_zoom_step
				
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
				active_cam.global_position += active_cam.global_transform.basis.z * cam_zoom_step
				
			elif event.button_index == MOUSE_BUTTON_LEFT:
				if event.pressed:
					var hit_pos = _raycast_to_grid(event.position)
					if hit_pos != null:
						var grabbed: RigidBody3D = _find_planet_near(hit_pos)
						if grabbed != null:
							active_planet = grabbed
							_sync_sliders_to_planet(grabbed)
							is_dragging_planet = true
						else:
							_spawn_planet_at(hit_pos)
							is_dragging_planet = true
				else:
					is_dragging_planet = false
					
		elif event is InputEventMouseMotion:
			if is_looking_around:
				cam_yaw -= event.relative.x * 0.004
				cam_pitch = clamp(cam_pitch - event.relative.y * 0.004, -1.45, 1.45)
				active_cam.global_rotation = Vector3(cam_pitch, cam_yaw, 0.0)
			elif is_dragging_planet and is_instance_valid(active_planet):
				var hit_pos = _raycast_to_grid(event.position)
				if hit_pos != null:
					active_planet.global_position = hit_pos

func _find_planet_near(world_pos: Vector3) -> RigidBody3D:
	var best_planet: RigidBody3D = null
	var best_dist: float = INF
	for p in spawned_planets:
		if not is_instance_valid(p):
			continue
		var radius: float = p.get_meta("radius", 6.0)
		var dist: float = Vector2(p.global_position.x, p.global_position.z).distance_to(Vector2(world_pos.x, world_pos.z))
		if dist <= max(radius * 1.6, 8.0) and dist < best_dist:
			best_dist = dist
			best_planet = p
	return best_planet

func _sync_sliders_to_planet(planet: RigidBody3D) -> void:
	if size_slider:
		size_slider.set_value_no_signal(planet.get_meta("radius", 6.0))
		if size_label: size_label.text = "Planet Radius: %.1f m" % size_slider.value
	if mass_slider:
		mass_slider.set_value_no_signal(planet.mass)
		if mass_label: mass_label.text = "Planet Mass: %.0f" % mass_slider.value
	if trimesh_toggle:
		trimesh_toggle.set_pressed_no_signal(planet.get_meta("use_trimesh", false))

func _raycast_to_grid(screen_pos: Vector2):
	var cam := active_cam if is_instance_valid(active_cam) else get_viewport().get_camera_3d()
	if not cam:
		return null
	var ray_origin: Vector3 = cam.project_ray_origin(screen_pos)
	var ray_dir: Vector3 = cam.project_ray_normal(screen_pos)
	var ground_plane := Plane(Vector3.UP, 0.0)
	return ground_plane.intersects_ray(ray_origin, ray_dir)

func _enter_sandbox_mode() -> void:
	is_playing = false
	is_dragging_planet = false
	is_looking_around = false
	
	if sandbox_panel: sandbox_panel.visible = true
	if hint_label: hint_label.visible = true
	if flight_hud: flight_hud.visible = false
	if stop_sim_button: stop_sim_button.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	
	_pause_jet_tree(true)
	
	#Grab the viewport current Camera3D and move it 
	active_cam = get_viewport().get_camera_3d()
	if is_instance_valid(active_cam):
		if not has_saved_cam:
			saved_cam_transform = active_cam.transform
			has_saved_cam = true
		active_cam.rotation_order = EULER_ORDER_YXZ
		active_cam.top_level = true #Detach from JET transform temporarily to fly freely
		var center: Vector3 = jet.global_position if is_instance_valid(jet) else Vector3.ZERO
		active_cam.global_position = center + Vector3(0, 75, 55)
		active_cam.look_at(center, Vector3.UP)
		cam_yaw = active_cam.global_rotation.y
		cam_pitch = active_cam.global_rotation.x

func _on_play_pressed() -> void:
	is_playing = true
	is_dragging_planet = false
	is_looking_around = false
	
	if sandbox_panel: sandbox_panel.visible = false
	if hint_label: hint_label.visible = false
	if flight_hud: flight_hud.visible = true
	if stop_sim_button: stop_sim_button.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	
	#Restore JET Camera3D back to its pos
	if is_instance_valid(active_cam) and has_saved_cam:
		active_cam.top_level = false
		active_cam.transform = saved_cam_transform
		
	_pause_jet_tree(false)
	if is_instance_valid(jet):
		last_jet_pos = jet.global_position

func _process(delta: float) -> void:
	if not is_playing:
		if is_instance_valid(active_cam):
			var move_dir := Vector3.ZERO
			var forward := -active_cam.global_transform.basis.z
			var right := active_cam.global_transform.basis.x
			
			if Input.is_key_pressed(KEY_W): move_dir += forward
			if Input.is_key_pressed(KEY_S): move_dir -= forward
			if Input.is_key_pressed(KEY_D): move_dir += right
			if Input.is_key_pressed(KEY_A): move_dir -= right
			if Input.is_key_pressed(KEY_E): move_dir += Vector3.UP
			if Input.is_key_pressed(KEY_Q): move_dir -= Vector3.UP
			
			if move_dir != Vector3.ZERO:
				var speed_mult := 2.5 if Input.is_key_pressed(KEY_SHIFT) else 1.0
				active_cam.global_position += move_dir.normalized() * cam_move_speed * speed_mult * delta
		return
		
	if not is_instance_valid(jet):
		return
		
	var speed: float = 0.0
	if "linear_velocity" in jet:
		speed = jet.get("linear_velocity").length()
	elif "velocity" in jet:
		speed = jet.get("velocity").length()
	elif delta > 0.0:
		speed = jet.global_position.distance_to(last_jet_pos) / delta
	last_jet_pos = jet.global_position
	
	if speed_label:
		speed_label.text = "SPEED: %6.1f m/s" % speed
	
	var euler: Vector3 = jet.global_transform.basis.get_euler()
	var pitch_deg: float = rad_to_deg(euler.x)
	var roll_deg: float = rad_to_deg(euler.z)
	var is_level: bool = abs(pitch_deg) < 4.0 and abs(roll_deg) < 4.0
	
	if attitude_label:
		attitude_label.text = "ATTITUDE: %s\nPITCH: %+5.1f° | ROLL: %+5.1f°" % [
			"LEVEL" if is_level else "BANKING", pitch_deg, roll_deg
		]
	if horizon_bar:
		horizon_bar.value = clamp(roll_deg, -90.0, 90.0)
	if altitude_label:
		altitude_label.text = "GRID OFFSET Y: %+6.1f m" % jet.global_position.y

#JET SETTINGS 
func _on_jet_mass_changed(val: float) -> void:
	if jet_mass_label: jet_mass_label.text = "Jet Mass: %.0f" % val
	if is_instance_valid(jet) and "mass" in jet:
		jet.set("mass", val)

func _on_jet_accel_changed(val: float) -> void:
	if jet_accel_label: jet_accel_label.text = "Jet Acceleration: %.0f" % val
	if is_instance_valid(jet):
		for prop in ["acceleration", "thrust", "speed", "engine_force", "max_speed"]:
			if prop in jet:
				jet.set(prop, val)

func _on_jet_size_changed(val: float) -> void:
	if jet_size_label: jet_size_label.text = "Jet Scale: %.1fx" % val
	if is_instance_valid(jet):
		jet.scale = Vector3.ONE * val

#PLANET SETTINGS
func _on_size_changed(val: float) -> void:
	if size_label: size_label.text = "Planet Radius: %.1f m" % val
	if is_instance_valid(active_planet):
		_rebuild_planet_geometry(active_planet, val, mass_slider.value, trimesh_toggle.button_pressed if trimesh_toggle else false)

func _on_mass_changed(val: float) -> void:
	if mass_label: mass_label.text = "Planet Mass: %.0f" % val
	if is_instance_valid(active_planet):
		active_planet.mass = val
		_rebuild_planet_geometry(active_planet, size_slider.value, val, trimesh_toggle.button_pressed if trimesh_toggle else false)

func _on_trimesh_toggled(use_trimesh: bool) -> void:
	if is_instance_valid(active_planet):
		_rebuild_planet_geometry(active_planet, size_slider.value, mass_slider.value, use_trimesh)

func _on_spawn_pressed() -> void:
	var center: Vector3 = jet.global_position if is_instance_valid(jet) else Vector3.ZERO
	var forward: Vector3 = -jet.global_transform.basis.z.normalized() if is_instance_valid(jet) else Vector3.FORWARD
	var right: Vector3 = jet.global_transform.basis.x.normalized() if is_instance_valid(jet) else Vector3.RIGHT
	var stagger: float = (spawned_planets.size() % 4 - 1.5) * 18.0
	_spawn_planet_at(center + forward * 40.0 + right * stagger)

func _get_jet_physics_body() -> CollisionObject3D:
	if not is_instance_valid(jet):
		return null
	if jet is CollisionObject3D:
		return jet
	for child in jet.find_children("*", "CollisionObject3D", true, false):
		return child
	return null

func _spawn_planet_at(pos: Vector3) -> void:
	var radius: float = size_slider.value if size_slider else 6.0
	var planet_mass: float = mass_slider.value if mass_slider else 2500.0
	var use_trimesh: bool = trimesh_toggle.button_pressed if trimesh_toggle else false
	
	var planet := RigidBody3D.new()
	planet.mass = planet_mass
	planet.gravity_scale = 0.0
	planet.freeze = true
	planet.add_to_group("gravity_sources")
	
	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = "Mesh"
	var sphere_mesh := SphereMesh.new()
	sphere_mesh.radial_segments = 32
	sphere_mesh.rings = 16
	sphere_mesh.material = StandardMaterial3D.new()
	mesh_inst.mesh = sphere_mesh
	planet.add_child(mesh_inst)
	
	var sphere_col := CollisionShape3D.new()
	sphere_col.name = "SphereCollision"
	planet.add_child(sphere_col)
	
	var trimesh_body := StaticBody3D.new()
	trimesh_body.name = "TrimeshBody"
	var trimesh_col := CollisionShape3D.new()
	trimesh_col.name = "TrimeshCollision"
	trimesh_body.add_child(trimesh_col)
	planet.add_child(trimesh_body)
	
	#Collision registering
	var jet_body := _get_jet_physics_body()
	if jet_body != null:
		planet.collision_layer = jet_body.collision_mask
		planet.collision_mask = jet_body.collision_layer
		trimesh_body.collision_layer = jet_body.collision_mask
		trimesh_body.collision_mask = jet_body.collision_layer
	else:
		# Enable all 32 layers as fallback so any jet collider hits it
		planet.collision_layer = 0xFFFFFFFF
		planet.collision_mask = 0xFFFFFFFF
		trimesh_body.collision_layer = 0xFFFFFFFF
		trimesh_body.collision_mask = 0xFFFFFFFF
	
	get_tree().current_scene.add_child(planet)
	planet.global_position = pos
	
	_rebuild_planet_geometry(planet, radius, planet_mass, use_trimesh)
	spawned_planets.append(planet)
	active_planet = planet

func _physics_process(_delta: float) -> void:
	if not is_playing or not is_instance_valid(jet):
		return
		
	var jet_radius: float = 2.0 * jet.scale.x
	for p in spawned_planets:
		if not is_instance_valid(p):
			continue
		#Collide if toggle is on for planet
		if not p.get_meta("use_trimesh", false):
			continue
			
		var planet_radius: float = p.get_meta("radius", 6.0)
		var min_dist: float = planet_radius + jet_radius
		var offset: Vector3 = jet.global_position - p.global_position
		var dist: float = offset.length()
		
		if dist < min_dist and dist > 0.001:
			var normal: Vector3 = offset / dist
			jet.global_position = p.global_position + normal * min_dist
			if "linear_velocity" in jet:
				var vel: Vector3 = jet.get("linear_velocity")
				if vel.dot(normal) < 0.0:
					jet.set("linear_velocity", vel.slide(normal) * 0.6)
			elif "velocity" in jet:
				var vel: Vector3 = jet.get("velocity")
				if vel.dot(normal) < 0.0:
					jet.set("velocity", vel.slide(normal) * 0.6)

func _rebuild_planet_geometry(planet: RigidBody3D, radius: float, planet_mass: float, use_trimesh: bool) -> void:
	planet.set_meta("radius", radius)
	planet.set_meta("use_trimesh", use_trimesh)
	
	var mesh_inst: MeshInstance3D = planet.get_node("Mesh")
	var sphere_mesh: SphereMesh = mesh_inst.mesh
	sphere_mesh.radius = radius
	sphere_mesh.height = radius * 2.0
	
	var mat: StandardMaterial3D = sphere_mesh.material
	var mass_ratio: float = clamp(planet_mass / 15000.0, 0.0, 1.0)
	var planet_color: Color = Color(0.2, 0.6, 1.0).lerp(Color(1.0, 0.25, 0.05), mass_ratio)
	mat.albedo_color = planet_color
	mat.emission_enabled = true
	mat.emission = planet_color * 0.5
	
	var sphere_col: CollisionShape3D = planet.get_node("SphereCollision")
	var trimesh_col: CollisionShape3D = planet.get_node("TrimeshBody/TrimeshCollision")
	
	#toggle trimesh collision by swithc
	sphere_col.set_deferred("disabled", true)
	if use_trimesh:
		trimesh_col.set_deferred("disabled", false)
		trimesh_col.shape = sphere_mesh.create_convex_shape(true, true)
	else:
		trimesh_col.set_deferred("disabled", true)
		trimesh_col.shape = null


func _on_clear_pressed() -> void:
	for p in spawned_planets:
		if is_instance_valid(p):
			p.queue_free()
	spawned_planets.clear()
	active_planet = null
