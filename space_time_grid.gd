extends MeshInstance3D

@export var grid_size: int = 24
@export var spacing: float = 200.0      # Larger spacing to match your jet's 30,000 speed!
@export var subdivisions: int = 12

var _mat: ShaderMaterial

func _ready() -> void:
	_mat = get_active_material(0) as ShaderMaterial
	if _mat:
		_mat.set_shader_parameter("fade_distance", (grid_size * spacing) * 0.45)
	_generate_grid()
	
	# Debug check: prints all active gravity sources when you press Play
	await get_tree().process_frame
	var sources := get_tree().get_nodes_in_group("gravity_sources")
	print("Active gravity sources (", sources.size(), "): ", sources)

func _generate_grid() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_LINES)
	
	var half_extent := (grid_size * spacing) / 2.0
	var total_steps := grid_size * subdivisions
	var step_size := (grid_size * spacing) / float(total_steps)
	
	for i in range(grid_size + 1):
		var pos_a := -half_extent + (i * spacing)
		for j in range(grid_size + 1):
			var pos_b := -half_extent + (j * spacing)
			
			for s in range(total_steps):
				var start := -half_extent + (s * step_size)
				var end := start + step_size
				
				st.add_vertex(Vector3(start, pos_a, pos_b))
				st.add_vertex(Vector3(end, pos_a, pos_b))
				
				st.add_vertex(Vector3(pos_a, start, pos_b))
				st.add_vertex(Vector3(pos_a, end, pos_b))
				
				st.add_vertex(Vector3(pos_a, pos_b, start))
				st.add_vertex(Vector3(pos_a, pos_b, end))
				
	mesh = st.commit()
	# Local AABB stays centered on the mesh as the mesh moves with the camera
	var extent := grid_size * spacing * 2.0
	custom_aabb = AABB(Vector3.ONE * -extent, Vector3.ONE * extent * 2.0)

func _process(_delta: float) -> void:
	# 1. Snap the grid to the active camera in world space
	var cam := get_viewport().get_camera_3d()
	if cam:
		global_position = cam.global_position.snapped(Vector3.ONE * spacing)
	
	# 2. Send all gravity sources to the shader
	if not _mat:
		return
		
	var sources := get_tree().get_nodes_in_group("gravity_sources")
	var well_data: Array[Vector4] = []
	
	for node in sources:
		if well_data.size() >= 16:
			break
		var strength: float = node.mass if "mass" in node else 800.0
		var pos: Vector3 = node.global_position
		well_data.append(Vector4(pos.x, pos.y, pos.z, strength))
		
	_mat.set_shader_parameter("well_count", well_data.size())
	_mat.set_shader_parameter("gravity_wells", well_data)
