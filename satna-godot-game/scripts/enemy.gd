extends CharacterBody3D

signal eliminated(enemy_node: Node3D)

@export var floor_index := 0
var hp := 100
var alive := true
var alerted := false
var fire_cd := 1.0
var flash_timer := 0.0
var patrol_dir := 1.0
var patrol_timer := 2.0
var strafe_dir := 1.0
var strafe_timer := 1.4
var home_pos := Vector3.ZERO

var player_ref: Node3D
var hp_label: Label3D
var model_pivot: Node3D
var anim_player: AnimationPlayer
var muzzle_flash: MeshInstance3D
var sfx_shot: AudioStreamPlayer3D

func _ready() -> void:
	collision_layer = 4
	collision_mask = 1
	home_pos = global_position

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.45
	cap.height = 1.8
	col.shape = cap
	col.position = Vector3(0, 0.9, 0)
	add_child(col)

	model_pivot = Node3D.new()
	add_child(model_pivot)

	if ResourceLoader.exists("res://assets/Soldier.glb"):
		var scene: PackedScene = load("res://assets/Soldier.glb")
		if scene:
			var soldier := scene.instantiate()
			soldier.rotation.y = PI
			model_pivot.add_child(soldier)
			_tint_hostile(soldier)
			anim_player = _find_anim_player(soldier)
			if anim_player and anim_player.has_animation("Walk"):
				anim_player.play("Walk")

	# Enemy Rifle + Muzzle Flash
	var gun := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.08, 0.12, 0.65)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.12, 0.12, 0.14)
	bm.material = gm
	gun.mesh = bm
	gun.position = Vector3(0.24, 1.28, 0.42)
	model_pivot.add_child(gun)

	muzzle_flash = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.13
	sm.height = 0.26
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(1.0, 0.45, 0.15)
	fm.emission_enabled = true
	fm.emission = Color(1.0, 0.35, 0.1)
	fm.emission_energy_multiplier = 6.0
	sm.material = fm
	muzzle_flash.mesh = sm
	muzzle_flash.position = Vector3(0.24, 1.28, 0.82)
	muzzle_flash.visible = false
	model_pivot.add_child(muzzle_flash)

	sfx_shot = AudioStreamPlayer3D.new()
	if ResourceLoader.exists("res://sounds/enemy_shot.wav"):
		sfx_shot.stream = load("res://sounds/enemy_shot.wav")
	sfx_shot.max_distance = 32.0
	sfx_shot.volume_db = -1.0
	add_child(sfx_shot)

	hp_label = Label3D.new()
	hp_label.text = "HOSTILE [100 HP]"
	hp_label.position = Vector3(0, 2.15, 0)
	hp_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	hp_label.modulate = Color(1.0, 0.25, 0.25)
	hp_label.font_size = 28
	add_child(hp_label)

func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var found := _find_anim_player(child)
		if found:
			return found
	return null

func _tint_hostile(node: Node) -> void:
	if node is MeshInstance3D:
		for i in range(node.get_surface_override_material_count()):
			var mat: Material = node.get_active_material(i)
			if mat:
				var dup: Material = mat.duplicate()
				if dup is StandardMaterial3D:
					dup.albedo_color = dup.albedo_color * Color(0.55, 0.3, 0.3)
				node.set_surface_override_material(i, dup)
	for c in node.get_children():
		_tint_hostile(c)

func _spawn_red_tracer(start_pos: Vector3, end_pos: Vector3) -> void:
	var dist := start_pos.distance_to(end_pos)
	if dist < 0.2:
		return
	var tracer := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.04, 0.04, dist)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.2, 0.15)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.15, 0.1)
	mat.emission_energy_multiplier = 6.0
	box.material = mat
	tracer.mesh = box
	get_parent().add_child(tracer)
	tracer.global_position = (start_pos + end_pos) * 0.5
	tracer.look_at(end_pos, Vector3.UP)
	get_tree().create_timer(0.09).timeout.connect(tracer.queue_free)

func take_damage(amount: int) -> bool:
	if not alive:
		return false
	alerted = true
	hp = max(0, hp - amount)
	hp_label.text = "HOSTILE [%d HP] !" % hp
	# Flinch & tactical dodge reaction when shot!
	strafe_dir = -strafe_dir
	strafe_timer = 0.8
	if hp <= 0:
		alive = false
		hp_label.visible = false
		muzzle_flash.visible = false
		velocity = Vector3.ZERO
		rotation.x = -PI * 0.5
		position.y += 0.2
		emit_signal("eliminated", self)
		return true
	return false

func _physics_process(delta: float) -> void:
	if not alive:
		return

	if flash_timer > 0.0:
		flash_timer -= delta
		if flash_timer <= 0.0:
			muzzle_flash.visible = false

	if not is_on_floor():
		velocity.y -= 18.0 * delta

	var can_see_player := false
	var dist := 999.0
	var to_player := Vector3.ZERO

	if player_ref:
		var same_floor: bool = absf(player_ref.global_position.y - global_position.y) < 2.2
		to_player = player_ref.global_position - global_position
		dist = to_player.length()
		if same_floor and dist < 21.0:
			var eye := global_position + Vector3(0, 1.5, 0)
			var target := player_ref.global_position + Vector3(0, 1.15, 0)
			var query := PhysicsRayQueryParameters3D.create(eye, target)
			query.collision_mask = 1 # Strict wall line-of-sight!
			var wall_hit := get_world_3d().direct_space_state.intersect_ray(query)
			if not wall_hit:
				can_see_player = true
				alerted = true

	if can_see_player:
		# Active Combat AI: Face player, strafe left/right, keep optimal distance, and fire!
		var flat_dir := Vector3(to_player.x, 0, to_player.z).normalized()
		model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, atan2(flat_dir.x, flat_dir.z), min(1.0, delta * 10.0))

		strafe_timer -= delta
		if strafe_timer <= 0.0:
			strafe_dir = -strafe_dir
			strafe_timer = randf_range(1.1, 2.2)

		var right_vec := Vector3(-flat_dir.z, 0, flat_dir.x) * strafe_dir
		var advance := flat_dir * (1.0 if dist > 9.0 else (-0.7 if dist < 4.5 else 0.0))
		var move := (right_vec * 0.85 + advance * 0.65).normalized() * 2.4
		velocity.x = move.x
		velocity.z = move.z

		fire_cd -= delta
		if fire_cd <= 0.0:
			fire_cd = randf_range(0.95, 1.55)
			muzzle_flash.visible = true
			flash_timer = 0.09
			if sfx_shot and sfx_shot.stream:
				sfx_shot.pitch_scale = randf_range(0.92, 1.08)
				sfx_shot.play()
			var aim_target := player_ref.global_position + Vector3(randf_range(-0.4, 0.4), 1.15, randf_range(-0.4, 0.4))
			_spawn_red_tracer(muzzle_flash.global_position, aim_target)
			if randf() < 0.45 and player_ref.has_method("take_damage"):
				player_ref.take_damage(9)
	else:
		# Active Guard Patrol inside Indian Coffee House!
		patrol_timer -= delta
		if patrol_timer <= 0.0:
			patrol_dir = -patrol_dir
			patrol_timer = randf_range(2.2, 3.6)

		var p_vec := Vector3(patrol_dir, 0, 0)
		if absf(global_position.x - home_pos.x) > 3.0:
			patrol_dir = -signf(global_position.x - home_pos.x)
			p_vec = Vector3(patrol_dir, 0, 0)

		velocity.x = p_vec.x * 1.5
		velocity.z = 0.0
		model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, atan2(p_vec.x, 0.01), min(1.0, delta * 6.0))

	move_and_slide()

	if anim_player:
		var spd := Vector2(velocity.x, velocity.z).length()
		if spd > 0.3 and anim_player.has_animation("Walk"):
			if anim_player.current_animation != "Walk":
				anim_player.play("Walk", 0.15)
		elif anim_player.has_animation("Idle"):
			if anim_player.current_animation != "Idle":
				anim_player.play("Idle", 0.2)
