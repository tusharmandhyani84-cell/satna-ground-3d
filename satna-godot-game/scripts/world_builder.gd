extends Node3D

const PlayerScript = preload("res://scripts/player.gd")
const EnemyScript = preload("res://scripts/enemy.gd")

const SECOND_FLOOR_Y := 4.2
const OVERBRIDGE_Y := 4.6

static var current_level := 1
static var intro_shown := false

var level_root: Node3D
var player: CharacterBody3D
var enemies_remaining := 4
var total_enemies := 4
var kills_this_level := 0
var score := 0

var intro_overlay: ColorRect
var lbl_stage: Label
var lbl_enemies: Label
var lbl_vitals: Label
var lbl_stance: Label
var lbl_hitmarker: Label
var lbl_banner: Label
var btn_action_end: Button
var damage_rect: ColorRect

var mat_brick: StandardMaterial3D
var mat_cream_brick: StandardMaterial3D
var mat_wood: StandardMaterial3D
var mat_asphalt: StandardMaterial3D
var mat_concrete: StandardMaterial3D
var mat_grass: StandardMaterial3D

func _ready() -> void:
	_setup_materials()
	_setup_environment()
	_build_hud()
	_load_level(current_level)

func _make_triplanar_mat(tex_path: String, norm_path: String, rough_path: String, tint: Color, uv_scale: float, roughness: float, normal_str := 1.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = roughness
	mat.metallic_specular = 0.6
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
	if ResourceLoader.exists(tex_path):
		mat.albedo_texture = load(tex_path)
	if norm_path != "" and ResourceLoader.exists(norm_path):
		mat.normal_enabled = true
		mat.normal_texture = load(norm_path)
		mat.normal_scale = normal_str
	if rough_path != "" and ResourceLoader.exists(rough_path):
		mat.roughness_texture = load(rough_path)
	return mat

func _setup_materials() -> void:
	mat_brick = _make_triplanar_mat("res://textures/red_brick_diff_2k.jpg", "res://textures/red_brick_nor_gl_2k.jpg", "res://textures/red_brick_rough_2k.jpg", Color(0.98, 0.92, 0.88), 0.36, 0.9, 1.15)
	mat_cream_brick = _make_triplanar_mat("res://textures/concrete_diff_2k.jpg", "res://textures/concrete_nor_gl_2k.jpg", "", Color(0.95, 0.89, 0.78), 0.34, 0.85, 0.85)
	mat_wood = _make_triplanar_mat("res://textures/wood_diff_2k.jpg", "res://textures/hardwood2_bump.jpg", "", Color(0.96, 0.9, 0.82), 0.42, 0.62, 0.8)
	mat_asphalt = _make_triplanar_mat("res://textures/asphalt_diff_2k.jpg", "res://textures/asphalt_nor_gl_2k.jpg", "res://textures/asphalt_rough_2k.jpg", Color(0.88, 0.88, 0.9), 0.32, 0.92, 1.0)
	mat_concrete = _make_triplanar_mat("res://textures/concrete_diff_2k.jpg", "res://textures/concrete_nor_gl_2k.jpg", "", Color(0.9, 0.88, 0.84), 0.3, 0.86, 0.9)
	mat_grass = _make_triplanar_mat("res://textures/grass.jpg", "", "", Color(0.8, 0.86, 0.74), 0.18, 0.95, 0.0)

func _setup_environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()

	# Real 360-degree Photorealistic HDRI Skybox for PUBG-style lighting & reflections!
	if ResourceLoader.exists("res://textures/sky_sunset.hdr"):
		var pano := PanoramaSkyMaterial.new()
		pano.panorama = load("res://textures/sky_sunset.hdr")
		sky.sky_material = pano
	else:
		var sky_mat := ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = Color(0.18, 0.38, 0.68)
		sky_mat.sky_horizon_color = Color(0.94, 0.68, 0.42)
		sky.sky_material = sky_mat

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.8
	env.ambient_light_energy = 0.72
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.06
	env.glow_enabled = not OS.has_feature("mobile")
	env.fog_enabled = true
	env.fog_light_color = Color(0.88, 0.72, 0.54)
	env.fog_density = 0.0038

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

# --- Geometry Helpers ---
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
	level_root.add_child(body)
	return body

func _add_visual_box(pos: Vector3, size: Vector3, color: Color, emission_energy := 0.0, custom_mat: Material = null) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	if custom_mat:
		b.material = custom_mat
	else:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		if emission_energy > 0.0:
			mat.emission_enabled = true
			mat.emission = color
			mat.emission_energy_multiplier = emission_energy
		b.material = mat
	m.mesh = b
	m.position = pos
	level_root.add_child(m)
	return m

func _add_smooth_ramp(center: Vector3, width: float, length: float, rot_x: float) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = center
	body.rotation.x = rot_x
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, 0.26, length)
	col.shape = shape
	body.add_child(col)
	level_root.add_child(body)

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
	level_root.add_child(bush)

func _add_tree(tpos: Vector3) -> void:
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
		level_root.add_child(leaf)

func _add_cafe_table_set(pos: Vector3) -> void:
	var wood := Color(0.42, 0.25, 0.13)
	_add_solid_box(pos + Vector3(0, 0.45, 0), Vector3(1.85, 0.9, 1.25), wood, 0.65, 0.0, mat_wood)
	_add_visual_box(pos + Vector3(0, 0.92, 0), Vector3(1.6, 0.04, 1.0), Color(0.72, 0.16, 0.16))
	_add_visual_box(pos + Vector3(-0.35, 0.98, 0.15), Vector3(0.14, 0.14, 0.14), Color(0.95, 0.95, 0.95))
	_add_visual_box(pos + Vector3(0.4, 0.98, -0.15), Vector3(0.14, 0.14, 0.14), Color(0.95, 0.95, 0.95))

func _add_pendant_lamp(pos: Vector3) -> void:
	_add_visual_box(pos + Vector3(0, 0.4, 0), Vector3(0.05, 0.8, 0.05), Color(0.15, 0.15, 0.15))
	_add_visual_box(pos, Vector3(0.38, 0.22, 0.38), Color(1.0, 0.88, 0.55), 3.0)

# =====================================================================
# LEVEL LOADER (LEVEL 1: INDIAN COFFEE HOUSE | LEVEL 2: SATNA JUNCTION)
# =====================================================================
func _load_level(lvl: int) -> void:
	current_level = lvl
	if level_root:
		level_root.queue_free()
	level_root = Node3D.new()
	add_child(level_root)

	btn_action_end.visible = false
	lbl_enemies.modulate = Color(1.0, 0.35, 0.35)

	if lvl == 1:
		_build_level_1_coffee_house()
	else:
		_build_level_2_satna_junction()

func _spawn_player(start_pos: Vector3) -> void:
	player = CharacterBody3D.new()
	player.set_script(PlayerScript)
	player.position = start_pos
	player.controls_enabled = intro_shown
	level_root.add_child(player)
	_connect_player_hud()
	if current_level == 2:
		# Level 2 starts with Bat & M416 already unlocked from Level 1!
		player.unlock_weapon("bat")
		player.unlock_weapon("gun")

func _spawn_enemies(spawns: Array) -> void:
	total_enemies = spawns.size()
	enemies_remaining = total_enemies
	kills_this_level = 0
	lbl_enemies.text = "HOSTILES LEFT: %d / %d  |  SCORE: %d" % [enemies_remaining, total_enemies, score]
	for sp in spawns:
		var enemy := CharacterBody3D.new()
		enemy.set_script(EnemyScript)
		enemy.position = sp["pos"]
		enemy.floor_index = sp["floor"]
		enemy.player_ref = player
		enemy.connect("eliminated", _on_enemy_eliminated)
		level_root.add_child(enemy)

# =====================================================================
# LEVEL 1: OPERATION INDIAN COFFEE HOUSE (SEMARIYA CHOWK, SATNA)
# =====================================================================
func _build_level_1_coffee_house() -> void:
	var brick := Color(0.58, 0.28, 0.2)
	var cream := Color(0.82, 0.74, 0.62)
	var wood := Color(0.42, 0.26, 0.14)
	var iron := Color(0.16, 0.18, 0.22)

	# Ground & Plaza
	_add_solid_box(Vector3(0, -0.55, 0), Vector3(160, 1.0, 160), Color.WHITE, 0.95, 0.0, mat_grass)
	_add_solid_box(Vector3(0, -0.48, 0), Vector3(64, 1.0, 64), Color.WHITE, 0.9, 0.0, mat_asphalt)

	# Semariya Chowk Fountain
	_add_solid_box(Vector3(0, 0.45, 11), Vector3(7.2, 0.9, 7.2), Color.WHITE, 0.8, 0.0, mat_cream_brick)
	_add_visual_box(Vector3(0, 0.88, 11), Vector3(6.2, 0.1, 6.2), Color(0.08, 0.45, 0.68))
	_add_solid_box(Vector3(0, 2.2, 11), Vector3(1.4, 3.4, 1.4), Color.WHITE, 0.7, 0.0, mat_cream_brick)

	# 2-Story Enterable Indian Coffee House
	_add_solid_box(Vector3(0, 0.04, -17), Vector3(24, 0.08, 18), Color.WHITE, 0.6, 0.0, mat_wood)
	_add_solid_box(Vector3(0, 4.2, -26), Vector3(24.6, 8.4, 0.6), brick, 0.88, 0.0, mat_brick)
	_add_solid_box(Vector3(-12, 4.2, -17), Vector3(0.6, 8.4, 18), cream, 0.85, 0.0, mat_cream_brick)
	_add_solid_box(Vector3(12, 4.2, -17), Vector3(0.6, 8.4, 18), cream, 0.85, 0.0, mat_cream_brick)
	_add_solid_box(Vector3(-7.2, 4.2, -8), Vector3(9.6, 8.4, 0.6), cream, 0.85, 0.0, mat_brick)
	_add_solid_box(Vector3(7.2, 4.2, -8), Vector3(9.6, 8.4, 0.6), cream, 0.85, 0.0, mat_brick)
	_add_solid_box(Vector3(0, 5.9, -8), Vector3(4.8, 5.0, 0.6), cream, 0.85, 0.0, mat_brick)
	_add_solid_box(Vector3(0, 8.6, -17), Vector3(25.2, 0.4, 19), Color(0.65, 0.63, 0.58), 0.85, 0.0, mat_asphalt)

	# Facade Details: Cornices, Pillars, Striped Awning & Reflective Glass Windows
	_add_visual_box(Vector3(0, 8.95, -7.6), Vector3(25.4, 0.45, 0.7), Color(0.88, 0.82, 0.7))
	_add_visual_box(Vector3(0, 4.2, -7.6), Vector3(25.0, 0.35, 0.5), Color(0.88, 0.82, 0.7))
	for px in [-11.5, -2.7, 2.7, 11.5]:
		_add_visual_box(Vector3(px, 4.2, -7.55), Vector3(0.55, 8.4, 0.55), Color(0.9, 0.85, 0.74))
	for ax in range(-5, 6):
		var stripe_col := Color(0.75, 0.14, 0.14) if (ax % 2 == 0) else Color(0.95, 0.9, 0.78)
		var aw := _add_visual_box(Vector3(ax * 0.95, 3.65, -6.9), Vector3(0.95, 0.12, 1.8), stripe_col)
		aw.rotation.x = 0.25

	var win_mat := StandardMaterial3D.new()
	win_mat.albedo_color = Color(0.08, 0.14, 0.22)
	win_mat.metallic = 0.55
	win_mat.roughness = 0.08
	for wx in [-7.2, 7.2]:
		for wy in [2.1, 6.2]:
			_add_visual_box(Vector3(wx, wy, -7.65), Vector3(5.6, 2.2, 0.16), Color.WHITE, 0.0, win_mat)
			_add_visual_box(Vector3(wx, wy + 1.18, -7.42), Vector3(6.0, 0.16, 0.65), Color(0.85, 0.78, 0.66))

	var sign := Label3D.new()
	sign.text = "INDIAN COFFEE HOUSE • SATNA MP-19"
	sign.position = Vector3(0, 4.7, -7.5)
	sign.font_size = 72
	sign.modulate = Color(1.0, 0.85, 0.2)
	level_root.add_child(sign)

	# Ground Floor Interior
	_add_solid_box(Vector3(-6.8, 0.58, -21.8), Vector3(7.2, 1.15, 1.4), wood, 0.65, 0.0, mat_wood)
	_add_visual_box(Vector3(-8.5, 1.48, -21.8), Vector3(1.1, 0.65, 0.7), iron)
	_add_visual_box(Vector3(-6.8, 1.42, -21.8), Vector3(0.55, 0.5, 0.55), Color(0.85, 0.6, 0.15))
	_add_visual_box(Vector3(-4.6, 1.45, -21.8), Vector3(1.8, 0.6, 0.9), Color(0.75, 0.88, 0.95))
	_add_solid_box(Vector3(-6.8, 1.1, -25.1), Vector3(7.5, 2.2, 0.8), wood, 0.7, 0.0, mat_wood)
	_add_cafe_table_set(Vector3(-7.2, 0, -12.5))
	_add_cafe_table_set(Vector3(-7.2, 0, -17.5))
	_add_cafe_table_set(Vector3(3.5, 0, -12.5))
	_add_cafe_table_set(Vector3(3.5, 0, -21.0))

	# Smooth Climbable 14-Step Staircase + Sloped Ramp
	for i in range(14):
		var sy := (i + 0.5) * (SECOND_FLOOR_Y / 14.0)
		var sz := -11.5 - (i + 0.5) * (10.0 / 14.0)
		_add_visual_box(Vector3(9.9, sy, sz), Vector3(3.4, SECOND_FLOOR_Y / 14.0, 10.0 / 14.0 + 0.08), wood, 0.0, mat_wood)
	_add_smooth_ramp(Vector3(9.9, SECOND_FLOOR_Y * 0.5 - 0.12, -16.5), 3.4, sqrt(100.0 + SECOND_FLOOR_Y * SECOND_FLOOR_Y) + 0.6, atan2(SECOND_FLOOR_Y, 10.0))

	# 2nd Floor Slabs & Lounge
	_add_solid_box(Vector3(8.1, SECOND_FLOOR_Y + 0.52, -16.5), Vector3(0.18, 1.05, 10.0), iron, 0.4, 0.8)
	_add_solid_box(Vector3(-1.85, SECOND_FLOOR_Y - 0.14, -17), Vector3(19.9, 0.28, 17.6), wood, 0.65, 0.0, mat_wood)
	_add_solid_box(Vector3(9.95, SECOND_FLOOR_Y - 0.14, -23.65), Vector3(3.7, 0.28, 4.3), wood, 0.65, 0.0, mat_wood)
	_add_solid_box(Vector3(9.95, SECOND_FLOOR_Y - 0.14, -9.85), Vector3(3.7, 0.28, 3.3), wood, 0.65, 0.0, mat_wood)
	_add_cafe_table_set(Vector3(-6.8, SECOND_FLOOR_Y, -13.0))
	_add_cafe_table_set(Vector3(-6.8, SECOND_FLOOR_Y, -20.5))
	_add_solid_box(Vector3(-1.5, SECOND_FLOOR_Y + 0.45, -24.8), Vector3(4.8, 0.9, 1.2), Color(0.55, 0.12, 0.12), 0.8)

	# Warm Interior Lights
	for lp in [Vector3(-6, 3.4, -14), Vector3(3, 3.4, -14), Vector3(-5, 7.5, -14), Vector3(3, 7.5, -16)]:
		_add_pendant_lamp(lp)
	for pos in [Vector3(-1, 3.3, -17), Vector3(-1, 7.3, -17)]:
		var l := OmniLight3D.new()
		l.position = pos
		l.light_color = Color(1.0, 0.88, 0.65)
		l.light_energy = 3.2
		l.omni_range = 24.0
		level_root.add_child(l)

	# Tactical Cover Walls + Courtyard Trees + Perimeter
	_add_solid_box(Vector3(-2.6, 1.15, -11.5), Vector3(2.8, 2.3, 0.55), cream, 0.85, 0.0, mat_cream_brick)
	_add_solid_box(Vector3(5.2, 1.15, -15.5), Vector3(0.55, 2.3, 3.2), cream, 0.85, 0.0, mat_cream_brick)
	_add_solid_box(Vector3(6.2, SECOND_FLOOR_Y + 1.15, -22.6), Vector3(0.55, 2.3, 3.6), cream, 0.85, 0.0, mat_cream_brick)
	_add_solid_box(Vector3(-4.6, 0.95, -4.8), Vector3(3.2, 1.9, 0.65), brick, 0.88, 0.0, mat_brick)
	_add_solid_box(Vector3(4.6, 0.95, -4.8), Vector3(3.2, 1.9, 0.65), brick, 0.88, 0.0, mat_brick)
	for tp in [Vector3(-18, 0, -14), Vector3(18, 0, -14), Vector3(-18, 0, 14), Vector3(18, 0, 14)]:
		_add_tree(tp)

	# Real Sculpted 3D Armchairs & Weathered Brass Lanterns in Level 1
	if ResourceLoader.exists("res://assets/SheenChair.glb"):
		var chair_scene: PackedScene = load("res://assets/SheenChair.glb")
		if chair_scene:
			for cs in [[Vector3(-5.6, 0, -12.5), -PI * 0.5], [Vector3(5.1, 0, -12.5), -PI * 0.5], [Vector3(-5.2, SECOND_FLOOR_Y, -13.0), -PI * 0.5], [Vector3(-5.2, SECOND_FLOOR_Y, -20.5), -PI * 0.5]]:
				var ch := chair_scene.instantiate()
				ch.position = cs[0]
				ch.rotation.y = cs[1]
				ch.scale = Vector3(1.15, 1.15, 1.15)
				level_root.add_child(ch)
	if ResourceLoader.exists("res://assets/Lantern.glb"):
		var l_scene: PackedScene = load("res://assets/Lantern.glb")
		if l_scene:
			for lp in [Vector3(-3.2, 0, -7.2), Vector3(3.2, 0, -7.2)]:
				var ln := l_scene.instantiate()
				ln.position = lp
				ln.scale = Vector3(0.085, 0.085, 0.085)
				level_root.add_child(ln)
	_add_solid_box(Vector3(-28, 2.5, 0), Vector3(1.2, 5, 58), brick, 0.88, 0.0, mat_brick)
	_add_solid_box(Vector3(28, 2.5, 0), Vector3(1.2, 5, 58), brick, 0.88, 0.0, mat_brick)
	_add_solid_box(Vector3(0, 2.5, 28), Vector3(58, 5, 1.2), brick, 0.88, 0.0, mat_brick)

	_spawn_player(Vector3(0, 0.1, 2.5))
	_spawn_enemies([
		{ "pos": Vector3(0.5, 0.1, -11.0), "floor": 0 },   # Close guard: fight bare-handed to loot Baseball Bat!
		{ "pos": Vector3(-5.5, 0.1, -20.5), "floor": 0 },  # Counter guard: eliminate with Bat to loot M416 Rifle!
		{ "pos": Vector3(1.5, SECOND_FLOOR_Y + 0.1, -22.5), "floor": 1 },
		{ "pos": Vector3(-5.5, SECOND_FLOOR_Y + 0.1, -16.5), "floor": 1 }
	])
	lbl_stage.text = "LEVEL 1/5: INDIAN COFFEE HOUSE (SATNA)"
	lbl_banner.text = "UNARMED! PUNCH FIRST HOSTILE TO LOOT BASEBALL BAT!"
	get_tree().create_timer(3.5).timeout.connect(func(): lbl_banner.text = "")

# =====================================================================
# LEVEL 2: OPERATION SATNA JUNCTION (RAILWAY STATION + TRAIN + OVERBRIDGE)
# =====================================================================
func _build_level_2_satna_junction() -> void:
	var iron := Color(0.18, 0.21, 0.26)
	var rail_blue := Color(0.12, 0.28, 0.58)
	var yellow_stripe := Color(0.95, 0.78, 0.12)

	# Track Bed Gravel Base
	_add_solid_box(Vector3(0, -1.1, 0), Vector3(140, 1.0, 140), Color.WHITE, 0.95, 0.0, mat_asphalt)

	# --- PLATFORM 1 (South: z: +4 .. +16, y = 0) ---
	_add_solid_box(Vector3(0, -0.45, 10), Vector3(56, 0.9, 12), Color.WHITE, 0.82, 0.0, mat_concrete)
	_add_visual_box(Vector3(0, 0.02, 4.35), Vector3(56, 0.04, 0.4), yellow_stripe) # Safety edge line

	# --- PLATFORM 2 (North: z: -16 .. -4, y = 0) ---
	_add_solid_box(Vector3(0, -0.45, -10), Vector3(56, 0.9, 12), Color.WHITE, 0.82, 0.0, mat_concrete)
	_add_visual_box(Vector3(0, 0.02, -4.35), Vector3(56, 0.04, 0.4), yellow_stripe)

	# Platform Steel Canopy Roofs + Heritage Columns (Platform 1 & 2)
	for pz in [10.0, -10.0]:
		_add_visual_box(Vector3(0, 5.8, pz), Vector3(52, 0.25, 9.5), Color(0.28, 0.32, 0.38))
		for cx in [-22.0, -11.0, 0.0, 11.0, 22.0]:
			_add_solid_box(Vector3(cx, 2.9, pz), Vector3(0.45, 5.8, 0.45), iron, 0.5, 0.7)
		var l := OmniLight3D.new()
		l.position = Vector3(0, 5.1, pz)
		l.light_color = Color(1.0, 0.9, 0.72)
		l.light_energy = 3.5
		l.omni_range = 32.0
		level_root.add_child(l)

	# Iconic Yellow Indian Railway Station Nameboards ("SATNA JUNCTION • सतना जंक्शन")
	for sx in [-18.0, 18.0]:
		for sz in [14.5, -14.5]:
			_add_solid_box(Vector3(sx, 1.8, sz), Vector3(6.8, 1.9, 0.35), yellow_stripe, 0.4)
			var lb := Label3D.new()
			lb.text = "SATNA JUNCTION\nसतना जंक्शन • WCR"
			lb.position = Vector3(sx, 1.8, sz + (-0.25 if sz > 0 else 0.25))
			lb.rotation.y = PI if sz > 0 else 0.0
			lb.font_size = 44
			lb.modulate = Color(0.08, 0.08, 0.1)
			level_root.add_child(lb)

	# --- RAILWAY TRACKS & PARKED BLUE INDIAN EXPRESS TRAIN (Between Platform 1 & 2, z = 0) ---
	for tz in [-1.2, 1.2]:
		_add_visual_box(Vector3(0, -0.52, tz), Vector3(64, 0.14, 0.14), iron)
	for sx in range(-28, 29, 2):
		_add_visual_box(Vector3(sx, -0.58, 0), Vector3(0.35, 0.1, 3.2), Color(0.32, 0.22, 0.14))

	# 2 Express Train Coaches Parked on Track (Solid Obstacles!)
	for tx in [-11.5, 11.5]:
		_add_solid_box(Vector3(tx, 1.45, 0), Vector3(20.0, 3.4, 3.2), rail_blue, 0.35, 0.4)
		_add_visual_box(Vector3(tx, 1.75, 1.64), Vector3(19.6, 0.35, 0.05), Color(0.85, 0.88, 0.92))
		_add_visual_box(Vector3(tx, 1.75, -1.64), Vector3(19.6, 0.35, 0.05), Color(0.85, 0.88, 0.92))
		# Train Windows
		for wx in range(-8, 9, 2):
			_add_visual_box(Vector3(tx + wx, 2.25, 1.65), Vector3(1.1, 0.75, 0.06), Color(0.08, 0.12, 0.18))
			_add_visual_box(Vector3(tx + wx, 2.25, -1.65), Vector3(1.1, 0.75, 0.06), Color(0.08, 0.12, 0.18))

	# --- CLIMBABLE STEEL FOOT-OVERBRIDGE (FOB — Connects Platform 1 -> Bridge -> Platform 2!) ---
	# Top Horizontal Bridge Deck spanning across the train (x: -2.2..2.2, z: -6.5..6.5, y = 4.6)
	_add_solid_box(Vector3(0, OVERBRIDGE_Y - 0.15, 0), Vector3(4.4, 0.3, 13.0), Color.WHITE, 0.75, 0.2, mat_concrete)
	# Bridge Side Railings
	_add_solid_box(Vector3(-2.15, OVERBRIDGE_Y + 0.55, 0), Vector3(0.16, 1.1, 13.0), iron, 0.4, 0.8)
	_add_solid_box(Vector3(2.15, OVERBRIDGE_Y + 0.55, 0), Vector3(0.16, 1.1, 13.0), iron, 0.4, 0.8)

	# South Ramp (Platform 1 z=15.0, y=0 -> Bridge z=6.5, y=4.6)
	var fob_len := sqrt(8.5 * 8.5 + OVERBRIDGE_Y * OVERBRIDGE_Y) + 0.5
	var fob_ang := atan2(OVERBRIDGE_Y, 8.5)
	_add_smooth_ramp(Vector3(0, OVERBRIDGE_Y * 0.5 - 0.12, 10.75), 4.0, fob_len, fob_ang)
	for i in range(14):
		var sy := (i + 0.5) * (OVERBRIDGE_Y / 14.0)
		var sz := 15.0 - (i + 0.5) * (8.5 / 14.0)
		_add_visual_box(Vector3(0, sy, sz), Vector3(4.0, OVERBRIDGE_Y / 14.0, 8.5 / 14.0 + 0.08), Color.WHITE, 0.0, mat_concrete)

	# North Ramp (Bridge z=-6.5, y=4.6 -> Platform 2 z=-15.0, y=0)
	_add_smooth_ramp(Vector3(0, OVERBRIDGE_Y * 0.5 - 0.12, -10.75), 4.0, fob_len, -fob_ang)
	for i in range(14):
		var sy := (i + 0.5) * (OVERBRIDGE_Y / 14.0)
		var sz := -15.0 + (i + 0.5) * (8.5 / 14.0)
		_add_visual_box(Vector3(0, sy, sz), Vector3(4.0, OVERBRIDGE_Y / 14.0, 8.5 / 14.0 + 0.08), Color.WHITE, 0.0, mat_concrete)

	# --- PLATFORM TACTICAL COVER: TEA STALL, LUGGAGE CRATES, BENCHES & BRICK WALLS ---
	_add_solid_box(Vector3(-12, 1.3, 13.5), Vector3(4.5, 2.6, 2.4), Color.WHITE, 0.8, 0.0, mat_brick) # Station Chai Stall
	_add_solid_box(Vector3(12, 1.3, -13.5), Vector3(4.5, 2.6, 2.4), Color.WHITE, 0.8, 0.0, mat_brick) # Ticket Counter
	for cp in [Vector3(-6, 0.75, 8.5), Vector3(6, 0.75, 8.5), Vector3(-6, 0.75, -8.5), Vector3(6, 0.75, -8.5), Vector3(-16, 0.75, 7.5), Vector3(16, 0.75, -7.5)]:
		_add_solid_box(cp, Vector3(1.6, 1.5, 1.6), Color.WHITE, 0.75, 0.0, mat_wood)

	# Perimeter Boundary Brick Walls
	_add_solid_box(Vector3(0, 2.5, 16.5), Vector3(58, 5, 1.2), Color.WHITE, 0.88, 0.0, mat_brick)
	_add_solid_box(Vector3(0, 2.5, -16.5), Vector3(58, 5, 1.2), Color.WHITE, 0.88, 0.0, mat_brick)
	_add_solid_box(Vector3(-28, 2.5, 0), Vector3(1.2, 5, 34), Color.WHITE, 0.88, 0.0, mat_brick)
	_add_solid_box(Vector3(28, 2.5, 0), Vector3(1.2, 5, 34), Color.WHITE, 0.88, 0.0, mat_brick)

	_spawn_player(Vector3(-18, 0.1, 10.5))
	_spawn_enemies([
		{ "pos": Vector3(-3.5, 0.1, 8.5), "floor": 0 },
		{ "pos": Vector3(14.0, 0.1, 9.5), "floor": 0 },
		{ "pos": Vector3(0.0, OVERBRIDGE_Y + 0.1, 0.0), "floor": 1 },
		{ "pos": Vector3(-14.0, 0.1, -9.5), "floor": 2 },
		{ "pos": Vector3(3.5, 0.1, -8.5), "floor": 2 },
		{ "pos": Vector3(18.0, 0.1, -10.5), "floor": 2 }
	])
	lbl_stage.text = "LEVEL 2: SATNA JUNCTION RAILWAY STATION"
	lbl_banner.text = "LEVEL 2 • CLEAR PLATFORMS & FOOT-OVERBRIDGE!"
	get_tree().create_timer(3.0).timeout.connect(func(): lbl_banner.text = "")

# =====================================================================
# PUBG MOBILE GLASS HUD + LEVEL SELECTOR
# =====================================================================
func _build_hud() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)

	damage_rect = ColorRect.new()
	damage_rect.color = Color(0.85, 0.1, 0.1, 0.0)
	damage_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	damage_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(damage_rect)

	var mission_bg := PanelContainer.new()
	mission_bg.position = Vector2(16, 16)
	mission_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mb_vbox := VBoxContainer.new()
	mission_bg.add_child(mb_vbox)

	lbl_stage = Label.new()
	lbl_stage.text = "LEVEL 1: INDIAN COFFEE HOUSE (SATNA)"
	lbl_stage.modulate = Color(1.0, 0.85, 0.25)
	mb_vbox.add_child(lbl_stage)

	lbl_enemies = Label.new()
	lbl_enemies.text = "HOSTILES LEFT: 4 / 4"
	lbl_enemies.modulate = Color(1.0, 0.35, 0.35)
	mb_vbox.add_child(lbl_enemies)
	canvas.add_child(mission_bg)

	# Quick Level 1 / Level 2 Switch Buttons!
	_add_touch_btn(canvas, "LVL 1", Vector2(16, 86), Vector2(74, 40), func(): _load_level(1), func(): pass)
	_add_touch_btn(canvas, "LVL 2", Vector2(98, 86), Vector2(74, 40), func(): _load_level(2), func(): pass)

	var ctrl_bg := PanelContainer.new()
	ctrl_bg.position = Vector2(945, 16)
	ctrl_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ctrl_lbl := Label.new()
	ctrl_lbl.text = "TAP: Shoot  |  DRAG: Look 360°\nBAT: Melee  |  C: Crouch  |  Z: Prone"
	ctrl_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ctrl_bg.add_child(ctrl_lbl)
	canvas.add_child(ctrl_bg)

	lbl_banner = Label.new()
	lbl_banner.text = ""
	lbl_banner.position = Vector2(360, 105)
	lbl_banner.modulate = Color(1.0, 0.88, 0.25)
	lbl_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(lbl_banner)

	btn_action_end = Button.new()
	btn_action_end.text = "NEXT: LEVEL 2 (SATNA JUNCTION) ▶"
	btn_action_end.position = Vector2(460, 390)
	btn_action_end.size = Vector2(360, 68)
	btn_action_end.visible = false
	btn_action_end.pressed.connect(func():
		if enemies_remaining <= 0 and current_level == 1:
			_load_level(2)
		else:
			_load_level(current_level)
	)
	canvas.add_child(btn_action_end)

	var vit_bg := PanelContainer.new()
	vit_bg.position = Vector2(16, 635)
	vit_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vit_vbox := VBoxContainer.new()
	vit_bg.add_child(vit_vbox)

	lbl_vitals = Label.new()
	lbl_vitals.text = "HP: 150   |   M416: 30 / 90"
	vit_vbox.add_child(lbl_vitals)

	lbl_stance = Label.new()
	lbl_stance.text = "STANCE: STAND"
	lbl_stance.modulate = Color(0.98, 0.78, 0.2)
	vit_vbox.add_child(lbl_stance)
	canvas.add_child(vit_bg)

	var ch := Label.new()
	ch.name = "Crosshair"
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

	# Sleek Mobile Touch Controls
	_add_touch_btn(canvas, "▲", Vector2(96, 480), Vector2(62, 62), func(): if player: player.touch_move_z = -1.0, func(): if player: player.touch_move_z = 0.0)
	_add_touch_btn(canvas, "▼", Vector2(96, 560), Vector2(62, 62), func(): if player: player.touch_move_z = 1.0, func(): if player: player.touch_move_z = 0.0)
	_add_touch_btn(canvas, "◄", Vector2(26, 520), Vector2(62, 62), func(): if player: player.touch_move_x = -1.0, func(): if player: player.touch_move_x = 0.0)
	_add_touch_btn(canvas, "►", Vector2(166, 520), Vector2(62, 62), func(): if player: player.touch_move_x = 1.0, func(): if player: player.touch_move_x = 0.0)

	_add_touch_btn(canvas, "FIRE", Vector2(1140, 520), Vector2(96, 96), func(): if player: player.fire_weapon(), func(): pass)
	_add_touch_btn(canvas, "BAT", Vector2(1055, 446), Vector2(72, 58), func(): if player: player.swing_bat(), func(): pass)
	_add_touch_btn(canvas, "JUMP", Vector2(1152, 446), Vector2(76, 58), func(): if player: player.trigger_jump(), func(): pass)
	_add_touch_btn(canvas, "AIM", Vector2(1055, 520), Vector2(72, 56), func(): if player: player.aim_mode = !player.aim_mode, func(): pass)
	_add_touch_btn(canvas, "PRONE", Vector2(1055, 588), Vector2(72, 50), func(): if player: player._toggle_stance("prone"), func(): pass)
	_add_touch_btn(canvas, "CROUCH", Vector2(972, 588), Vector2(76, 50), func(): if player: player._toggle_stance("crouch"), func(): pass)
	_add_touch_btn(canvas, "GUN/BAT", Vector2(972, 446), Vector2(76, 58), func(): if player: player.toggle_weapon(), func(): pass)
	_add_touch_btn(canvas, "RLD", Vector2(972, 520), Vector2(76, 56), func(): if player: player.start_reload(), func(): pass)

	# --- CINEMATIC STORY INTRODUCTION OVERLAY (5 SATNA LOCATIONS UNDER ATTACK!) ---
	if not intro_shown:
		intro_overlay = ColorRect.new()
		intro_overlay.color = Color(0.04, 0.06, 0.1, 0.88)
		intro_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		canvas.add_child(intro_overlay)

		var card := PanelContainer.new()
		card.position = Vector2(210, 85)
		card.size = Vector2(860, 540)
		var cstyle := StyleBoxFlat.new()
		cstyle.bg_color = Color(0.07, 0.1, 0.16, 0.96)
		cstyle.border_color = Color(0.96, 0.65, 0.1, 0.9)
		cstyle.set_border_width_all(3)
		cstyle.set_corner_radius_all(18)
		cstyle.set_content_margin_all(28)
		card.add_theme_stylebox_override("panel", cstyle)
		intro_overlay.add_child(card)

		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 14)
		card.add_child(vbox)

		var badge := Label.new()
		badge.text = "🚨 BREAKING ALERT • SATNA, MADHYA PRADESH (MP-19)"
		badge.modulate = Color(1.0, 0.35, 0.25)
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vbox.add_child(badge)

		var title := Label.new()
		title.text = "OPERATION SATNA SHIELD"
		title.add_theme_font_size_override("font_size", 36)
		title.modulate = Color(1.0, 0.82, 0.2)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vbox.add_child(title)

		var story := Label.new()
		story.text = "Satna shahar par terrorists ka hamla hua hai! Unhone Satna ki 5 badi jagahon par kabza kar liya hai:\n\n" + \
			"  1. Indian Coffee House (Semariya Chowk) — LEVEL 1\n" + \
			"  2. Satna Junction Railway Station — LEVEL 2\n" + \
			"  3. Shri Venkatesh Mandir  |  4. Jagatdev Talab  |  5. Satna Cement Works\n\n" + \
			"MISSION BRIEFING:\n" + \
			"• Shuruat mein tumhare paas KOI WEAPON NAHI hai (Empty Hands)!\n" + \
			"• Pehle terrorist ko hand-to-hand fight se harao → BASEBALL BAT milega!\n" + \
			"• Doosre terrorist ko Bat se eliminate karo → M416 RIFLE & AMMO milega!\n" + \
			"• Sabhi terrorists ko khatam karke Satna ko safe karo!"
		story.autowrap_mode = TextServer.AUTOWRAP_WORD
		story.add_theme_font_size_override("font_size", 18)
		vbox.add_child(story)

		var start_btn := Button.new()
		start_btn.text = "▶ START MISSION — SAVE SATNA (LEVEL 1)"
		start_btn.custom_minimum_size = Vector2(460, 62)
		var bstyle := StyleBoxFlat.new()
		bstyle.bg_color = Color(0.92, 0.45, 0.08, 1.0)
		bstyle.set_corner_radius_all(12)
		start_btn.add_theme_stylebox_override("normal", bstyle)
		start_btn.add_theme_font_size_override("font_size", 22)
		start_btn.pressed.connect(func():
			intro_shown = true
			intro_overlay.visible = false
			if player:
				player.controls_enabled = true
		)
		vbox.add_child(start_btn)

func _connect_player_hud() -> void:
	var ch: Label = get_node_or_null("CanvasLayer/Crosshair")
	player.connect("ammo_changed", func(a, r, rld):
		lbl_vitals.text = "HP: %d   |   M416: %s / %d" % [player.hp, ("RELOADING..." if rld else str(a)), r]
	)
	player.connect("hp_changed", func(h):
		lbl_vitals.text = "HP: %d   |   M416: %d / %d" % [h, player.ammo, player.reserve]
		if h < 150:
			damage_rect.color = Color(0.85, 0.1, 0.1, 0.32)
			get_tree().create_timer(0.14).timeout.connect(func(): damage_rect.color = Color(0.85, 0.1, 0.1, 0.0))
	)
	player.connect("stance_changed", func(s):
		lbl_stance.text = "STANCE: %s" % s.to_upper()
	)
	player.connect("target_locked", func(locked):
		if ch:
			ch.text = "[+]" if locked else "+"
			ch.modulate = Color(1.0, 0.2, 0.2) if locked else Color(1.0, 0.9, 0.2)
	)
	player.connect("weapon_changed", func(wname):
		if wname == "bat":
			lbl_banner.text = "🏏 BASEBALL BAT EQUIPPED!"
		elif wname == "gun":
			lbl_banner.text = "🔫 M416 ASSAULT RIFLE EQUIPPED!"
		else:
			lbl_banner.text = "✊ UNARMED (HAND-TO-HAND)"
		get_tree().create_timer(1.8).timeout.connect(func(): lbl_banner.text = "")
	)
	player.connect("hit_confirmed", func(_killed):
		lbl_hitmarker.visible = true
		get_tree().create_timer(0.14).timeout.connect(func(): lbl_hitmarker.visible = false)
	)
	player.connect("player_died", func():
		lbl_stage.text = "MISSION FAILED — SCORE: %d" % score
		lbl_banner.text = "YOU WERE ELIMINATED! TAP TO RETRY!"
		btn_action_end.text = "↻ RETRY LEVEL %d" % current_level
		btn_action_end.visible = true
	)

func _add_touch_btn(parent: Node, txt: String, pos: Vector2, sz: Vector2, on_down: Callable, on_up: Callable) -> void:
	var btn := Button.new()
	btn.text = txt
	btn.position = pos
	btn.size = sz
	btn.focus_mode = Control.FOCUS_NONE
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
	kills_this_level += 1
	score += 250
	lbl_enemies.text = "HOSTILES LEFT: %d / %d  |  SCORE: %d" % [enemies_remaining, total_enemies, score]

	# Weapon Loot Progression!
	if current_level == 1 and kills_this_level == 1 and player:
		player.unlock_weapon("bat")
		lbl_banner.text = "🏏 BASEBALL BAT LOOTED! (+250) NOW TAKE DOWN THE NEXT HOSTILE!"
		get_tree().create_timer(2.8).timeout.connect(func(): lbl_banner.text = "")
	elif current_level == 1 and kills_this_level == 2 and player:
		player.unlock_weapon("gun")
		lbl_banner.text = "🔫 M416 RIFLE + 90 AMMO LOOTED! CLIMB STAIRS TO 2ND FLOOR!"
		get_tree().create_timer(3.0).timeout.connect(func(): lbl_banner.text = "")
	elif enemies_remaining > 0:
		lbl_banner.text = "HOSTILE ELIMINATED! +250"
		get_tree().create_timer(2.0).timeout.connect(func(): lbl_banner.text = "")
	else:
		lbl_enemies.modulate = Color(0.3, 1.0, 0.45)
		if current_level == 1:
			lbl_stage.text = "LEVEL 1/5 CLEARED! SCORE: %d" % score
			lbl_banner.text = "INDIAN COFFEE HOUSE SAFE! NEXT: SATNA JUNCTION!"
			btn_action_end.text = "NEXT: LEVEL 2 (SATNA JUNCTION) ▶"
		else:
			lbl_stage.text = "LEVEL 2/5 CLEARED! SCORE: %d" % score
			lbl_banner.text = "SATNA JUNCTION SAFE! SCORE: %d" % score
			btn_action_end.text = "↻ PLAY AGAIN"
		btn_action_end.visible = true
