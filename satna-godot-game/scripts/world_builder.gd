extends Node3D

const PlayerScript = preload("res://scripts/player.gd")
const EnemyScript = preload("res://scripts/enemy.gd")

const SECOND_FLOOR_Y := 4.2

var player: CharacterBody3D
var enemies_remaining := 4
var score := 0

var lbl_stage: Label
var lbl_enemies: Label
var lbl_vitals: Label
var lbl_stance: Label
var lbl_hitmarker: Label
var lbl_banner: Label
var btn_replay: Button
var damage_rect: ColorRect

var mat_brick: StandardMaterial3D
var mat_cream_brick: StandardMaterial3D
var mat_wood: StandardMaterial3D
var mat_asphalt: StandardMaterial3D
var mat_grass: StandardMaterial3D

func _ready() -> void:
	_setup_materials()
	_setup_environment()
	_build_satna_coffee_house()
	_spawn_player_and_enemies()
	_build_hud()

func _make_triplanar_mat(tex_path: String, bump_path: String, tint: Color, uv_scale: float, roughness: float, normal_str := 0.65) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = roughness
	mat.metallic_specular = 0.55
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
	if ResourceLoader.exists(tex_path):
		mat.albedo_texture = load(tex_path)
	if bump_path != "" and ResourceLoader.exists(bump_path):
		mat.normal_enabled = true
		mat.normal_texture = load(bump_path)
		mat.normal_scale = normal_str
	return mat

func _setup_materials() -> void:
	mat_brick = _make_triplanar_mat("res://textures/brick_diffuse.jpg", "res://textures/brick_bump.jpg", Color(0.95, 0.86, 0.82), 0.34, 0.82, 0.85)
	mat_cream_brick = _make_triplanar_mat("res://textures/brick_diffuse.jpg", "res://textures/brick_bump.jpg", Color(0.94, 0.88, 0.78), 0.4, 0.8, 0.55)
	mat_wood = _make_triplanar_mat("res://textures/hardwood2_diffuse.jpg", "res://textures/hardwood2_bump.jpg", Color(0.95, 0.88, 0.8), 0.45, 0.55, 0.6)
	mat_asphalt = _make_triplanar_mat("res://textures/brick_bump.jpg", "res://textures/brick_bump.jpg", Color(0.24, 0.26, 0.29), 0.45, 0.88, 0.45)
	mat_grass = _make_triplanar_mat("res://textures/grass.jpg", "", Color(0.82, 0.88, 0.76), 0.18, 0.95, 0.0)

func _setup_environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.18, 0.38, 0.68)
	sky_mat.sky_horizon_color = Color(0.94, 0.68, 0.42)
	sky_mat.ground_horizon_color = Color(0.55, 0.44, 0.34)
	sky_mat.sun_angle_max = 35.0
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.75
	env.ambient_light_energy = 0.65
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.08
	env.glow_enabled = not OS.has_feature("mobile")
	env.fog_enabled = true
	env.fog_light_color = Color(0.88, 0.72, 0.52)
	env.fog_density = 0.0042

	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-28, 38, 0)
	sun.light_color = Color(1.0, 0.88, 0.68)
	sun.light_energy = 1.85
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.shadow_blur = 1.35
	add_child(sun)

func _add_solid_box(pos: Vector3, size: Vector3, color: Color, roughness := 0.85, metallic := 0.0, custom_mat: Material = null) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.collision_layer = 1

	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	if custom_mat:
		box.material = custom_mat
	else:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = roughness
		mat.metallic = metallic
		box.material = mat
	mesh_inst.mesh = box
	body.add_child(mesh_inst)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)

	add_child(body)
	return body

func _add_visual_box(pos: Vector3, size: Vector3, color: Color, emission_energy := 0.0) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = emission_energy
	b.material = mat
	m.mesh = b
	m.position = pos
	add_child(m)
	return m

func _add_potted_plant(pos: Vector3) -> void:
	_add_solid_box(pos + Vector3(0, 0.35, 0), Vector3(0.7, 0.7, 0.7), Color(0.62, 0.32, 0.18), 0.8)
	var bush := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.55
	sp.height = 0.95
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.16, 0.45, 0.18)
	mat.roughness = 0.85
	sp.material = mat
	bush.mesh = sp
	bush.position = pos + Vector3(0, 1.05, 0)
	add_child(bush)

func _add_cafe_table_set(pos: Vector3) -> void:
	var wood := Color(0.42, 0.25, 0.13)
	var cloth := Color(0.72, 0.16, 0.16)
	_add_solid_box(pos + Vector3(0, 0.45, 0), Vector3(1.85, 0.9, 1.25), wood, 0.65)
	_add_visual_box(pos + Vector3(0, 0.92, 0), Vector3(1.6, 0.04, 1.0), cloth)
	# Coffee mugs & plates on table
	_add_visual_box(pos + Vector3(-0.35, 0.98, 0.15), Vector3(0.14, 0.14, 0.14), Color(0.95, 0.95, 0.95))
	_add_visual_box(pos + Vector3(0.4, 0.98, -0.15), Vector3(0.14, 0.14, 0.14), Color(0.95, 0.95, 0.95))
	_add_visual_box(pos + Vector3(0.0, 0.96, 0.0), Vector3(0.32, 0.05, 0.32), Color(0.92, 0.82, 0.55))

func _add_pendant_lamp(pos: Vector3) -> void:
	_add_visual_box(pos + Vector3(0, 0.4, 0), Vector3(0.05, 0.8, 0.05), Color(0.15, 0.15, 0.15))
	_add_visual_box(pos, Vector3(0.38, 0.22, 0.38), Color(1.0, 0.88, 0.55), 3.0)

func _build_satna_coffee_house() -> void:
	# Grass Surroundings + Real Photo Asphalt Plaza
	_add_solid_box(Vector3(0, -0.55, 0), Vector3(160, 1.0, 160), Color.WHITE, 0.95, 0.0, mat_grass)
	_add_solid_box(Vector3(0, -0.48, 0), Vector3(64, 1.0, 64), Color.WHITE, 0.9, 0.0, mat_asphalt)

	# Semariya Chowk Fountain (South) + Monument
	_add_solid_box(Vector3(0, 0.45, 11), Vector3(7.2, 0.9, 7.2), Color.WHITE, 0.8, 0.0, mat_cream_brick)
	_add_visual_box(Vector3(0, 0.88, 11), Vector3(6.2, 0.1, 6.2), Color(0.08, 0.45, 0.68))
	_add_solid_box(Vector3(0, 2.2, 11), Vector3(1.4, 3.4, 1.4), Color.WHITE, 0.7, 0.0, mat_cream_brick)

	# 2-Story Enterable INDIAN COFFEE HOUSE (x: -12..12, z: -26..-8)
	var brick := Color(0.58, 0.28, 0.2)
	var cream := Color(0.82, 0.74, 0.62)
	var wood := Color(0.42, 0.26, 0.14)
	var iron := Color(0.16, 0.18, 0.22)

	# Café Real Hardwood Flooring
	_add_solid_box(Vector3(0, 0.04, -17), Vector3(24, 0.08, 18), Color.WHITE, 0.6, 0.0, mat_wood)

	# North Back Wall, West Wall, East Wall (Real Photo Brick!)
	_add_solid_box(Vector3(0, 4.2, -26), Vector3(24.6, 8.4, 0.6), brick, 0.88, 0.0, mat_brick)
	_add_solid_box(Vector3(-12, 4.2, -17), Vector3(0.6, 8.4, 18), cream, 0.85, 0.0, mat_cream_brick)
	_add_solid_box(Vector3(12, 4.2, -17), Vector3(0.6, 8.4, 18), cream, 0.85, 0.0, mat_cream_brick)

	# Front South Wall with Open Entrance Doorway (x: -2.4..2.4)
	_add_solid_box(Vector3(-7.2, 4.2, -8), Vector3(9.6, 8.4, 0.6), cream, 0.85, 0.0, mat_brick)
	_add_solid_box(Vector3(7.2, 4.2, -8), Vector3(9.6, 8.4, 0.6), cream, 0.85, 0.0, mat_brick)
	_add_solid_box(Vector3(0, 5.9, -8), Vector3(4.8, 5.0, 0.6), cream, 0.85, 0.0, mat_brick)

	# Roof Slab + Architectural Cornice Molding + Front Heritage Pillars + Glass Windows + Café Awning
	_add_solid_box(Vector3(0, 8.6, -17), Vector3(25.2, 0.4, 19), Color(0.65, 0.63, 0.58), 0.85, 0.0, mat_asphalt)
	_add_visual_box(Vector3(0, 8.95, -7.6), Vector3(25.4, 0.45, 0.7), Color(0.88, 0.82, 0.7))
	_add_visual_box(Vector3(0, 4.2, -7.6), Vector3(25.0, 0.35, 0.5), Color(0.88, 0.82, 0.7))

	# 4 Exterior Heritage Pillars flanking the entrance & corners
	for px in [-11.5, -2.7, 2.7, 11.5]:
		_add_visual_box(Vector3(px, 4.2, -7.55), Vector3(0.55, 8.4, 0.55), Color(0.9, 0.85, 0.74))

	# Striped Red & Cream Café Awning above entrance
	for ax in range(-5, 6):
		var stripe_col := Color(0.75, 0.14, 0.14) if (ax % 2 == 0) else Color(0.95, 0.9, 0.78)
		var aw := _add_visual_box(Vector3(ax * 0.95, 3.65, -6.9), Vector3(0.95, 0.12, 1.8), stripe_col)
		aw.rotation.x = 0.25

	# Glossy Tinted Front Café Glass Windows (Ground & 2nd Floor)
	var win_mat := StandardMaterial3D.new()
	win_mat.albedo_color = Color(0.08, 0.14, 0.22)
	win_mat.metallic = 0.55
	win_mat.roughness = 0.08
	for wx in [-7.2, 7.2]:
		for wy in [2.1, 6.2]:
			var wm := MeshInstance3D.new()
			var wb := BoxMesh.new()
			wb.size = Vector3(5.6, 2.2, 0.16)
			wb.material = win_mat
			wm.mesh = wb
			wm.position = Vector3(wx, wy, -7.65)
			add_child(wm)
			_add_visual_box(Vector3(wx, wy + 1.18, -7.42), Vector3(6.0, 0.16, 0.65), Color(0.85, 0.78, 0.66))

	# Lush Multi-Layered Satna Courtyard Trees outside Semariya Chowk
	for tpos in [Vector3(-18, 0, -14), Vector3(18, 0, -14), Vector3(-18, 0, 14), Vector3(18, 0, 14)]:
		_add_solid_box(tpos + Vector3(0, 0.35, 0), Vector3(2.4, 0.7, 2.4), Color.WHITE, 0.8, 0.0, mat_cream_brick)
		_add_solid_box(tpos + Vector3(0, 2.2, 0), Vector3(0.55, 3.8, 0.55), Color.WHITE, 0.9, 0.0, mat_wood)
		for co in [[Vector3(0, 4.6, 0), 1.9, Color(0.16, 0.42, 0.18)], [Vector3(0.9, 4.1, 0.6), 1.3, Color(0.22, 0.5, 0.2)], [Vector3(-0.8, 4.2, -0.5), 1.4, Color(0.14, 0.36, 0.15)]]:
			var leaf := MeshInstance3D.new()
			var sp := SphereMesh.new()
			sp.radius = co[1]
			sp.height = co[1] * 1.5
			var lm := StandardMaterial3D.new()
			lm.albedo_color = co[2]
			lm.roughness = 0.88
			sp.material = lm
			leaf.mesh = sp
			leaf.position = tpos + co[0]
			add_child(leaf)

	# Front Signboard & Menu Board
	var sign := Label3D.new()
	sign.text = "INDIAN COFFEE HOUSE • SATNA MP-19"
	sign.position = Vector3(0, 4.7, -7.55)
	sign.font_size = 72
	sign.modulate = Color(1.0, 0.85, 0.2)
	add_child(sign)

	var menu := Label3D.new()
	menu.text = "FILTER COFFEE ₹30  |  MASALA DOSA ₹80  |  SAMOSA ₹20"
	menu.position = Vector3(-6.8, 2.8, -25.5)
	menu.font_size = 38
	menu.modulate = Color(1.0, 0.88, 0.35)
	add_child(menu)

	# --- GROUND FLOOR RICH INTERIOR DETAILING ---
	# Coffee Counter + Espresso Machine + Brass Boiler + Pastry Display Case + Cash Register
	_add_solid_box(Vector3(-6.8, 0.58, -21.8), Vector3(7.2, 1.15, 1.4), wood, 0.65)
	_add_visual_box(Vector3(-8.5, 1.48, -21.8), Vector3(1.1, 0.65, 0.7), iron) # Espresso machine
	_add_visual_box(Vector3(-6.8, 1.42, -21.8), Vector3(0.55, 0.5, 0.55), Color(0.85, 0.6, 0.15)) # Brass boiler
	_add_visual_box(Vector3(-4.6, 1.45, -21.8), Vector3(1.8, 0.6, 0.9), Color(0.75, 0.88, 0.95)) # Pastry display
	_add_visual_box(Vector3(-9.7, 1.38, -21.8), Vector3(0.5, 0.4, 0.5), Color(0.22, 0.24, 0.28)) # Cash register

	# Back Kitchen Shelves behind counter
	_add_solid_box(Vector3(-6.8, 1.1, -25.1), Vector3(7.5, 2.2, 0.8), wood, 0.7)

	# Interior Decorative Columns
	_add_solid_box(Vector3(-3.0, 2.1, -16.5), Vector3(0.65, 4.2, 0.65), cream)
	_add_solid_box(Vector3(3.0, 2.1, -16.5), Vector3(0.65, 4.2, 0.65), cream)

	# 4 Ground Floor Dining Table Sets (Solid Cover!)
	_add_cafe_table_set(Vector3(-7.2, 0, -12.5))
	_add_cafe_table_set(Vector3(-7.2, 0, -17.5))
	_add_cafe_table_set(Vector3(3.5, 0, -12.5))
	_add_cafe_table_set(Vector3(3.5, 0, -21.0))

	# Framed Wall Art + Indoor Potted Plants + Ceiling Pendant Lamps
	_add_visual_box(Vector3(-11.6, 2.3, -14.5), Vector3(0.1, 1.4, 2.2), Color(0.85, 0.58, 0.22))
	_add_visual_box(Vector3(-11.6, 2.3, -19.5), Vector3(0.1, 1.4, 2.2), Color(0.28, 0.52, 0.68))
	_add_potted_plant(Vector3(-10.8, 0, -9.2))
	_add_potted_plant(Vector3(6.8, 0, -9.2))
	_add_potted_plant(Vector3(-10.8, 0, -24.5))

	for lp in [Vector3(-6, 3.4, -14), Vector3(3, 3.4, -14), Vector3(-6, 3.4, -20), Vector3(3, 3.4, -20)]:
		_add_pendant_lamp(lp)
	var gf_light := OmniLight3D.new()
	gf_light.position = Vector3(-1, 3.3, -17)
	gf_light.light_color = Color(1.0, 0.88, 0.65)
	gf_light.light_energy = 3.2
	gf_light.omni_range = 24.0
	add_child(gf_light)

	# --- SMOOTH CLIMBABLE 14-STEP INTERIOR STAIRCASE (East Side: x: 8.2..11.6, z: -11.5 -> -21.5) ---
	# Visual wooden steps (no snagging!) + ONE smooth invisible sloped ramp collider!
	var steps := 14
	var dz := 10.0 / steps
	var dy := SECOND_FLOOR_Y / steps
	for i in range(steps):
		var sy := (i + 0.5) * dy
		var sz := -11.5 - (i + 0.5) * dz
		var step_m := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(3.4, dy, dz + 0.08)
		sb.material = mat_wood
		step_m.mesh = sb
		step_m.position = Vector3(9.9, sy, sz)
		add_child(step_m)

	# Smooth Sloped Ramp Collider so player walks/sprints up & down effortlessly!
	var ramp_len := sqrt(10.0 * 10.0 + SECOND_FLOOR_Y * SECOND_FLOOR_Y) + 0.6
	var ramp_angle := atan2(SECOND_FLOOR_Y, 10.0)
	var ramp_body := StaticBody3D.new()
	ramp_body.collision_layer = 1
	ramp_body.position = Vector3(9.9, SECOND_FLOOR_Y * 0.5 - 0.12, -16.5)
	ramp_body.rotation.x = ramp_angle
	var ramp_col := CollisionShape3D.new()
	var ramp_shape := BoxShape3D.new()
	ramp_shape.size = Vector3(3.4, 0.25, ramp_len)
	ramp_col.shape = ramp_shape
	ramp_body.add_child(ramp_col)
	add_child(ramp_body)

	# Stairwell Safety Railing on 2nd Floor
	_add_solid_box(Vector3(8.1, SECOND_FLOOR_Y + 0.52, -16.5), Vector3(0.18, 1.05, 10.0), iron, 0.4, 0.8)

	# 2nd Floor Walkable Slabs (Real Hardwood!)
	_add_solid_box(Vector3(-1.85, SECOND_FLOOR_Y - 0.14, -17), Vector3(19.9, 0.28, 17.6), wood, 0.65, 0.0, mat_wood)
	_add_solid_box(Vector3(9.95, SECOND_FLOOR_Y - 0.14, -23.65), Vector3(3.7, 0.28, 4.3), wood, 0.65, 0.0, mat_wood)
	_add_solid_box(Vector3(9.95, SECOND_FLOOR_Y - 0.14, -9.85), Vector3(3.7, 0.28, 3.3), wood, 0.65, 0.0, mat_wood)

	# --- TACTICAL HIDING COVER WALLS (Ground Floor, 2nd Floor & Outside Entrance!) ---
	# Ground Floor L-shaped solid cover partitions so player can hide completely
	_add_solid_box(Vector3(-2.6, 1.15, -11.5), Vector3(2.8, 2.3, 0.55), cream, 0.85, 0.0, mat_cream_brick)
	_add_solid_box(Vector3(5.2, 1.15, -15.5), Vector3(0.55, 2.3, 3.2), cream, 0.85, 0.0, mat_cream_brick)
	# 2nd Floor Safe Cover Wall right at top of stairs!
	_add_solid_box(Vector3(6.2, SECOND_FLOOR_Y + 1.15, -22.6), Vector3(0.55, 2.3, 3.6), cream, 0.85, 0.0, mat_cream_brick)
	_add_solid_box(Vector3(-1.5, SECOND_FLOOR_Y + 1.15, -17.5), Vector3(3.0, 2.3, 0.55), cream, 0.85, 0.0, mat_cream_brick)
	# Outside Entrance Solid Tactical Cover Walls (Left & Right)
	_add_solid_box(Vector3(-4.6, 0.95, -4.8), Vector3(3.2, 1.9, 0.65), brick, 0.88, 0.0, mat_brick)
	_add_solid_box(Vector3(4.6, 0.95, -4.8), Vector3(3.2, 1.9, 0.65), brick, 0.88, 0.0, mat_brick)

	# --- 2ND FLOOR UPPER LOUNGE DETAILING ---
	_add_cafe_table_set(Vector3(-6.8, SECOND_FLOOR_Y, -13.0))
	_add_cafe_table_set(Vector3(-6.8, SECOND_FLOOR_Y, -20.5))
	_add_cafe_table_set(Vector3(2.2, SECOND_FLOOR_Y, -15.0))

	# Red Velvet Lounge Sofas + Bookshelf Cabinet + Plants + Pendant Lights
	_add_solid_box(Vector3(-1.5, SECOND_FLOOR_Y + 0.45, -24.8), Vector3(4.8, 0.9, 1.2), Color(0.55, 0.12, 0.12), 0.8)
	_add_solid_box(Vector3(-11.0, SECOND_FLOOR_Y + 1.2, -16.5), Vector3(0.8, 2.4, 3.6), wood, 0.7) # Bookshelf
	_add_potted_plant(Vector3(-10.8, SECOND_FLOOR_Y, -9.4))
	_add_potted_plant(Vector3(6.5, SECOND_FLOOR_Y, -24.6))

	for lp in [Vector3(-5, 7.5, -14), Vector3(3, 7.5, -16), Vector3(-5, 7.5, -21)]:
		_add_pendant_lamp(lp)
	var sf_light := OmniLight3D.new()
	sf_light.position = Vector3(-1, 7.3, -17)
	sf_light.light_color = Color(1.0, 0.88, 0.65)
	sf_light.light_energy = 3.2
	sf_light.omni_range = 24.0
	add_child(sf_light)

	# --- OUTDOOR SEMARIYA CHOWK COVER, CRATES, BARRIERS & PERIMETER WALLS ---
	for cp in [Vector3(-6, 0.7, -3.5), Vector3(6, 0.7, -3.5), Vector3(-9.5, 0.7, 3.5), Vector3(9.5, 0.7, 3.5)]:
		_add_solid_box(cp, Vector3(1.4, 1.4, 1.4), Color(0.52, 0.36, 0.2), 0.8)
	_add_solid_box(Vector3(-16, 0.55, 2), Vector3(3.4, 1.1, 0.7), Color(0.68, 0.66, 0.62))
	_add_solid_box(Vector3(16, 0.55, 2), Vector3(3.4, 1.1, 0.7), Color(0.68, 0.66, 0.62))
	_add_potted_plant(Vector3(-5.0, 0, -7.0))
	_add_potted_plant(Vector3(5.0, 0, -7.0))

	# Perimeter Satna Brick Compound Walls (Real Photo Brick!)
	_add_solid_box(Vector3(-28, 2.5, 0), Vector3(1.2, 5, 58), brick, 0.88, 0.0, mat_brick)
	_add_solid_box(Vector3(28, 2.5, 0), Vector3(1.2, 5, 58), brick, 0.88, 0.0, mat_brick)
	_add_solid_box(Vector3(0, 2.5, 28), Vector3(58, 5, 1.2), brick, 0.88, 0.0, mat_brick)

	# Lightweight Detailed Wooden Café Chairs & Glowing Brass Entrance Lanterns (Fast Mobile Boot!)
	var chair_spots := [
		Vector3(-5.6, 0, -12.5), Vector3(-8.8, 0, -12.5), Vector3(-5.6, 0, -17.5),
		Vector3(5.1, 0, -12.5), Vector3(1.9, 0, -21.0),
		Vector3(-5.2, SECOND_FLOOR_Y, -13.0), Vector3(-5.2, SECOND_FLOOR_Y, -20.5), Vector3(3.8, SECOND_FLOOR_Y, -15.0)
	]
	for cp in chair_spots:
		_add_visual_box(cp + Vector3(0, 0.45, 0), Vector3(0.55, 0.1, 0.55), Color(0.75, 0.22, 0.16))
		_add_visual_box(cp + Vector3(0, 0.22, 0), Vector3(0.45, 0.44, 0.45), wood)
		_add_visual_box(cp + Vector3(0, 0.78, -0.24), Vector3(0.55, 0.58, 0.08), wood)

	for lpos in [Vector3(-3.2, 0, -7.2), Vector3(3.2, 0, -7.2)]:
		_add_visual_box(lpos + Vector3(0, 1.3, 0), Vector3(0.14, 2.6, 0.14), iron)
		_add_visual_box(lpos + Vector3(0, 2.75, 0), Vector3(0.36, 0.48, 0.36), Color(1.0, 0.82, 0.35), 2.5)

func _spawn_player_and_enemies() -> void:
	player = CharacterBody3D.new()
	player.set_script(PlayerScript)
	player.position = Vector3(0, 0.1, 2.5)
	add_child(player)

	var spawns := [
		{ "pos": Vector3(-5.5, 0.1, -23.5), "floor": 0 },
		{ "pos": Vector3(4.5, 0.1, -16.5), "floor": 0 },
		{ "pos": Vector3(1.5, SECOND_FLOOR_Y + 0.1, -22.5), "floor": 1 },
		{ "pos": Vector3(-5.5, SECOND_FLOOR_Y + 0.1, -16.5), "floor": 1 }
	]
	for sp in spawns:
		var enemy := CharacterBody3D.new()
		enemy.set_script(EnemyScript)
		enemy.position = sp["pos"]
		enemy.floor_index = sp["floor"]
		enemy.player_ref = player
		enemy.connect("eliminated", _on_enemy_eliminated)
		add_child(enemy)

func _build_hud() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)

	# Red Damage Flash Overlay
	damage_rect = ColorRect.new()
	damage_rect.color = Color(0.85, 0.1, 0.1, 0.0)
	damage_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	damage_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(damage_rect)

	# Top Left: Mission Status Panel
	var mission_bg := PanelContainer.new()
	mission_bg.position = Vector2(16, 16)
	var mb_vbox := VBoxContainer.new()
	mission_bg.add_child(mb_vbox)

	lbl_stage = Label.new()
	lbl_stage.text = "LEVEL 1: INDIAN COFFEE HOUSE (SATNA)"
	lbl_stage.modulate = Color(1.0, 0.85, 0.25)
	mb_vbox.add_child(lbl_stage)

	lbl_enemies = Label.new()
	lbl_enemies.text = "HOSTILES LEFT: 4 / 4  (2 Ground, 2 Upper)"
	lbl_enemies.modulate = Color(1.0, 0.35, 0.35)
	mb_vbox.add_child(lbl_enemies)
	canvas.add_child(mission_bg)

	# Top Right: CLEAR ALL-COMMANDS PANEL (Compact so it doesn't block touch look!)
	var ctrl_bg := PanelContainer.new()
	ctrl_bg.position = Vector2(960, 16)
	ctrl_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ctrl_lbl := Label.new()
	ctrl_lbl.text = "TAP ANYWHERE: Shoot  |  DRAG: Look 360°\nArrows/WASD: Move | C: Crouch | Z: Prone"
	ctrl_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ctrl_bg.add_child(ctrl_lbl)
	canvas.add_child(ctrl_bg)

	# Center Action Banner (Kill / Stage Clear / Victory popups!)
	lbl_banner = Label.new()
	lbl_banner.text = "TAP ANYWHERE TO SHOOT • BREACH INDIAN COFFEE HOUSE!"
	lbl_banner.position = Vector2(360, 110)
	lbl_banner.modulate = Color(1.0, 0.88, 0.25)
	lbl_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(lbl_banner)
	get_tree().create_timer(3.2).timeout.connect(func(): lbl_banner.text = "")

	# Replay Button (Shown on Victory or Defeat)
	btn_replay = Button.new()
	btn_replay.text = "PLAY LEVEL 1 AGAIN"
	btn_replay.position = Vector2(520, 390)
	btn_replay.size = Vector2(240, 64)
	btn_replay.visible = false
	btn_replay.pressed.connect(func(): get_tree().reload_current_scene())
	canvas.add_child(btn_replay)

	# Bottom Left: HP, Ammo & Stance Panel
	var vit_bg := PanelContainer.new()
	vit_bg.position = Vector2(16, 635)
	var vit_vbox := VBoxContainer.new()
	vit_bg.add_child(vit_vbox)

	lbl_vitals = Label.new()
	lbl_vitals.text = "HP: 100   |   M416: 30 / 90"
	vit_vbox.add_child(lbl_vitals)

	lbl_stance = Label.new()
	lbl_stance.text = "STANCE: STAND"
	lbl_stance.modulate = Color(0.98, 0.78, 0.2)
	vit_vbox.add_child(lbl_stance)
	canvas.add_child(vit_bg)

	# Center Crosshair + Target Lock-On Color + Hitmarker
	var ch := Label.new()
	ch.text = "+"
	ch.position = Vector2(634, 346)
	ch.modulate = Color(1.0, 0.9, 0.2)
	ch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(ch)

	lbl_hitmarker = Label.new()
	lbl_hitmarker.text = "X"
	lbl_hitmarker.position = Vector2(634, 346)
	lbl_hitmarker.modulate = Color(1.0, 0.15, 0.15)
	lbl_hitmarker.visible = false
	lbl_hitmarker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(lbl_hitmarker)

	# Mobile Touch Controls (Automatically usable on Android APK!)
	_add_touch_btn(canvas, "▲", Vector2(96, 480), Vector2(62, 62), func(): player.touch_move_z = -1.0, func(): player.touch_move_z = 0.0)
	_add_touch_btn(canvas, "▼", Vector2(96, 560), Vector2(62, 62), func(): player.touch_move_z = 1.0, func(): player.touch_move_z = 0.0)
	_add_touch_btn(canvas, "◄", Vector2(26, 520), Vector2(62, 62), func(): player.touch_move_x = -1.0, func(): player.touch_move_x = 0.0)
	_add_touch_btn(canvas, "►", Vector2(166, 520), Vector2(62, 62), func(): player.touch_move_x = 1.0, func(): player.touch_move_x = 0.0)

	_add_touch_btn(canvas, "FIRE", Vector2(1140, 520), Vector2(96, 96), func(): player.fire_weapon(), func(): pass)
	_add_touch_btn(canvas, "BAT", Vector2(1055, 446), Vector2(72, 58), func(): player.swing_bat(), func(): pass)
	_add_touch_btn(canvas, "JUMP", Vector2(1152, 446), Vector2(76, 58), func(): player.trigger_jump(), func(): pass)
	_add_touch_btn(canvas, "AIM", Vector2(1055, 520), Vector2(72, 56), func(): player.aim_mode = !player.aim_mode, func(): pass)
	_add_touch_btn(canvas, "PRONE", Vector2(1055, 588), Vector2(72, 50), func(): player._toggle_stance("prone"), func(): pass)
	_add_touch_btn(canvas, "CROUCH", Vector2(972, 588), Vector2(76, 50), func(): player._toggle_stance("crouch"), func(): pass)
	_add_touch_btn(canvas, "GUN/BAT", Vector2(972, 446), Vector2(76, 58), func(): player.toggle_weapon(), func(): pass)
	_add_touch_btn(canvas, "RLD", Vector2(972, 520), Vector2(76, 56), func(): player.start_reload(), func(): pass)

	player.connect("target_locked", func(locked):
		ch.text = "[+]" if locked else "+"
		ch.modulate = Color(1.0, 0.2, 0.2) if locked else Color(1.0, 0.9, 0.2)
	)
	player.connect("weapon_changed", func(wname):
		lbl_banner.text = "WEAPON: BASEBALL BAT (MELEE)" if wname == "bat" else "WEAPON: M416 RIFLE"
		get_tree().create_timer(1.6).timeout.connect(func(): lbl_banner.text = "")
	)

	player.connect("ammo_changed", func(a, r, rld):
		lbl_vitals.text = "HP: %d   |   M416: %s / %d" % [player.hp, ("RELOADING..." if rld else str(a)), r]
	)
	player.connect("hp_changed", func(h):
		lbl_vitals.text = "HP: %d   |   M416: %d / %d" % [h, player.ammo, player.reserve]
		if h < 100:
			damage_rect.color = Color(0.85, 0.1, 0.1, 0.35)
			get_tree().create_timer(0.14).timeout.connect(func(): damage_rect.color = Color(0.85, 0.1, 0.1, 0.0))
	)
	player.connect("stance_changed", func(s):
		lbl_stance.text = "STANCE: %s" % s.to_upper()
	)
	player.connect("hit_confirmed", func(_killed):
		lbl_hitmarker.visible = true
		get_tree().create_timer(0.14).timeout.connect(func(): lbl_hitmarker.visible = false)
	)
	player.connect("player_died", func():
		lbl_stage.text = "MISSION FAILED — SCORE: %d" % score
		lbl_banner.text = "YOU WERE ELIMINATED! TAP PLAY AGAIN!"
		btn_replay.visible = true
	)

func _add_touch_btn(parent: Node, txt: String, pos: Vector2, sz: Vector2, on_down: Callable, on_up: Callable) -> void:
	var btn := Button.new()
	btn.text = txt
	btn.position = pos
	btn.size = sz
	btn.focus_mode = Control.FOCUS_NONE

	# Sleek Semi-Transparent PUBG Mobile Glass Style!
	var style := StyleBoxFlat.new()
	var is_fire := (txt == "FIRE")
	style.bg_color = Color(0.85, 0.15, 0.15, 0.62) if is_fire else Color(0.06, 0.09, 0.14, 0.52)
	style.border_color = Color(1.0, 0.6, 0.6, 0.85) if is_fire else Color(0.95, 0.78, 0.25, 0.55)
	style.set_border_width_all(2)
	style.set_corner_radius_all(18 if is_fire else 12)
	btn.add_theme_stylebox_override("normal", style)

	var pressed_style := style.duplicate()
	pressed_style.bg_color = Color(0.98, 0.65, 0.1, 0.82)
	btn.add_theme_stylebox_override("pressed", pressed_style)
	btn.add_theme_stylebox_override("hover", style)

	btn.button_down.connect(on_down)
	btn.button_up.connect(on_up)
	parent.add_child(btn)

func _on_enemy_eliminated(_e) -> void:
	enemies_remaining -= 1
	score += 250
	lbl_enemies.text = "HOSTILES LEFT: %d / 4  |  SCORE: %d" % [enemies_remaining, score]
	if enemies_remaining == 2:
		lbl_banner.text = "GROUND FLOOR CLEAR! +250 • CLIMB EAST STAIRS!"
	elif enemies_remaining > 0:
		lbl_banner.text = "HOSTILE ELIMINATED! +250"
	else:
		lbl_stage.text = "LEVEL 1 CLEARED! SCORE: %d" % score
		lbl_enemies.modulate = Color(0.3, 1.0, 0.45)
		lbl_banner.text = "VICTORY! INDIAN COFFEE HOUSE SECURED!"
		btn_replay.visible = true
	if enemies_remaining > 0:
		get_tree().create_timer(2.4).timeout.connect(func(): lbl_banner.text = "")
