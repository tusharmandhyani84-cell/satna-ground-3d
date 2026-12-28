extends CharacterBody3D

signal ammo_changed(ammo: int, reserve: int, reloading: bool)
signal hp_changed(hp: int)
signal stance_changed(stance_name: String)
signal weapon_changed(weapon_name: String)
signal target_locked(is_locked: bool)
signal player_died()
signal hit_confirmed(killed: bool)

const WALK_SPEED := 4.6
const SPRINT_SPEED := 7.6
const CROUCH_SPEED := 2.6
const PRONE_SPEED := 1.7
const JUMP_VELOCITY := 6.6
const GRAVITY := 18.0

var hp := 150
var max_hp := 150
var time_since_hit := 0.0
var regen_accum := 0.0
var ammo := 30
var reserve := 90
var reloading := false
var reload_timer := 0.0
var fire_cooldown := 0.0
var flash_timer := 0.0
var aim_mode := false
var stance := "stand" # "stand", "crouch", "prone"
var weapon_mode := "fists" # Progression: "fists" -> unlock "bat" -> unlock "gun"
var has_bat := false
var has_gun := false
var bat_swing_timer := 0.0
var punch_timer := 0.0
var locked_enemy: Node3D = null
var controls_enabled := false # Locked during Story Intro screen!

var cam_yaw := 0.0
var cam_pitch := -0.22
var step_timer := 0.0
var touch_move_x := 0.0
var touch_move_z := 0.0
var active_look_touch := -1
var touch_drag_dist := 0.0

var sfx_gun: AudioStreamPlayer
var sfx_reload: AudioStreamPlayer
var sfx_step: AudioStreamPlayer
var sfx_hit: AudioStreamPlayer
var sfx_hurt: AudioStreamPlayer
var sfx_bat: AudioStreamPlayer

var model_pivot: Node3D
var anim_player: AnimationPlayer
var rifle_node: Node3D
var bat_node: Node3D
var muzzle_flash: MeshInstance3D
var muzzle_light: OmniLight3D
var cam_pivot: Node3D
var spring_arm: SpringArm3D
var camera: Camera3D
var col_shape: CollisionShape3D

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	floor_max_angle = deg_to_rad(55.0)
	floor_snap_length = 0.45

	# Solid Capsule Collider
	col_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.78
	col_shape.shape = cap
	col_shape.position = Vector3(0, 0.89, 0)
	add_child(col_shape)

	# Visual Pivot for Soldier.glb
	model_pivot = Node3D.new()
	add_child(model_pivot)

	if ResourceLoader.exists("res://assets/Soldier.glb"):
		var scene: PackedScene = load("res://assets/Soldier.glb")
		if scene:
			var soldier := scene.instantiate()
			soldier.rotation.y = PI
			model_pivot.add_child(soldier)
			anim_player = _find_anim_player(soldier)
			if anim_player and anim_player.has_animation("Idle"):
				anim_player.play("Idle")

	# Attach Visible 3D M416 Tactical Rifle + Muzzle Flash
	_build_rifle()
	_setup_audio()

	# 3rd-Person SpringArm Camera (Zero wall-clipping!)
	cam_pivot = Node3D.new()
	cam_pivot.position = Vector3(0.38, 1.55, 0)
	add_child(cam_pivot)

	spring_arm = SpringArm3D.new()
	spring_arm.spring_length = 4.0
	spring_arm.collision_mask = 1
	cam_pivot.add_child(spring_arm)

	camera = Camera3D.new()
	camera.fov = 62.0
	camera.current = true
	spring_arm.add_child(camera)

	if not OS.has_feature("mobile"):
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	emit_signal("ammo_changed", ammo, reserve, false)
	emit_signal("hp_changed", hp)

func _setup_audio() -> void:
	sfx_gun = _make_sfx("res://sounds/gunshot.wav", -2.0)
	sfx_reload = _make_sfx("res://sounds/reload.wav", -3.0)
	sfx_step = _make_sfx("res://sounds/footstep.wav", -4.0)
	sfx_hit = _make_sfx("res://sounds/hitmarker.wav", -2.0)
	sfx_hurt = _make_sfx("res://sounds/player_hit.wav", -2.0)
	sfx_bat = _make_sfx("res://sounds/bat_hit.wav", -1.0)

func _make_sfx(path: String, vol_db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	if ResourceLoader.exists(path):
		p.stream = load(path)
	p.volume_db = vol_db
	add_child(p)
	return p

func _build_rifle() -> void:
	rifle_node = Node3D.new()
	rifle_node.position = Vector3(0.28, 1.28, 0.38)
	rifle_node.visible = false # Starts UNARMED! Unlocked after 2nd elimination
	model_pivot.add_child(rifle_node)

	var gun_mat := StandardMaterial3D.new()
	gun_mat.albedo_color = Color(0.11, 0.13, 0.16)
	gun_mat.metallic = 0.8
	gun_mat.roughness = 0.3

	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.08, 0.13, 0.56)
	bm.material = gun_mat
	body.mesh = bm
	rifle_node.add_child(body)

	var barrel := MeshInstance3D.new()
	var cy := CylinderMesh.new()
	cy.top_radius = 0.02
	cy.bottom_radius = 0.02
	cy.height = 0.42
	cy.material = gun_mat
	barrel.mesh = cy
	barrel.rotation.x = PI * 0.5
	barrel.position = Vector3(0, 0.02, 0.46)
	rifle_node.add_child(barrel)

	muzzle_flash = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.14
	sm.height = 0.28
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(1.0, 0.92, 0.4)
	fm.emission_enabled = true
	fm.emission = Color(1.0, 0.8, 0.2)
	fm.emission_energy_multiplier = 6.0
	sm.material = fm
	muzzle_flash.mesh = sm
	muzzle_flash.position = Vector3(0, 0.02, 0.72)
	muzzle_flash.visible = false
	rifle_node.add_child(muzzle_flash)

	muzzle_light = OmniLight3D.new()
	muzzle_light.light_color = Color(1.0, 0.75, 0.2)
	muzzle_light.light_energy = 0.0
	muzzle_light.omni_range = 10.0
	muzzle_light.position = Vector3(0, 0.05, 0.78)
	rifle_node.add_child(muzzle_light)

	# Build 3D Wooden Baseball Bat for Hand-to-Hand Melee Combat!
	bat_node = Node3D.new()
	bat_node.position = Vector3(0.32, 1.22, 0.28)
	bat_node.visible = false
	model_pivot.add_child(bat_node)

	var bat_mesh := MeshInstance3D.new()
	var bcy := CylinderMesh.new()
	bcy.top_radius = 0.055
	bcy.bottom_radius = 0.025
	bcy.height = 0.92
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.66, 0.42, 0.2)
	bmat.roughness = 0.55
	bcy.material = bmat
	bat_mesh.mesh = bcy
	bat_mesh.position = Vector3(0, 0.35, 0.15)
	bat_mesh.rotation.x = 0.45
	bat_node.add_child(bat_mesh)

func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var found := _find_anim_player(child)
		if found:
			return found
	return null

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			if active_look_touch == -1:
				active_look_touch = event.index
				touch_drag_dist = 0.0
		else:
			if event.index == active_look_touch:
				# Tap anywhere on open screen (not a drag) -> SHOOT!
				if touch_drag_dist < 18.0:
					fire_weapon()
				active_look_touch = -1
	elif event is InputEventScreenDrag:
		if event.index == active_look_touch or active_look_touch == -1:
			touch_drag_dist += event.relative.length()
			# Mobile touchscreen 360-degree camera look anywhere on screen!
			var touch_sens := 0.0042 if aim_mode else 0.0068
			cam_yaw -= event.relative.x * touch_sens
			cam_pitch = clamp(cam_pitch - event.relative.y * touch_sens, -1.05, 0.55)
	elif event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		var sens := 0.0024 if aim_mode else 0.0036
		cam_yaw -= event.relative.x * sens
		cam_pitch = clamp(cam_pitch - event.relative.y * sens, -1.05, 0.55)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			if not OS.has_feature("mobile"):
				if Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
					Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
				else:
					fire_weapon()
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			aim_mode = !aim_mode
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
			KEY_ENTER, KEY_KP_ENTER, KEY_F:
				fire_weapon()
			KEY_R:
				start_reload()
			KEY_V:
				aim_mode = !aim_mode
			KEY_C:
				_toggle_stance("crouch")
			KEY_Z:
				_toggle_stance("prone")
			KEY_B:
				toggle_weapon()

func unlock_weapon(w: String) -> void:
	if w == "bat" and not has_bat:
		has_bat = true
		weapon_mode = "bat"
	elif w == "gun" and not has_gun:
		has_gun = true
		weapon_mode = "gun"
		ammo = 30
		reserve = 90
		emit_signal("ammo_changed", ammo, reserve, false)
	rifle_node.visible = (weapon_mode == "gun")
	bat_node.visible = (weapon_mode == "bat")
	emit_signal("weapon_changed", weapon_mode)

func toggle_weapon() -> void:
	if weapon_mode == "fists":
		if has_bat:
			weapon_mode = "bat"
		elif has_gun:
			weapon_mode = "gun"
	elif weapon_mode == "bat":
		weapon_mode = "gun" if has_gun else "fists"
	else:
		weapon_mode = "bat" if has_bat else "fists"
	rifle_node.visible = (weapon_mode == "gun")
	bat_node.visible = (weapon_mode == "bat")
	emit_signal("weapon_changed", weapon_mode)

func punch_attack() -> void:
	if not controls_enabled or fire_cooldown > 0.0 or hp <= 0:
		return
	fire_cooldown = 0.32
	punch_timer = 0.22
	model_pivot.rotation.y = cam_yaw + PI
	if sfx_bat and sfx_bat.stream:
		sfx_bat.pitch_scale = randf_range(1.25, 1.45)
		sfx_bat.play()
	for node in get_parent().get_children():
		if node != self and node.has_method("take_damage") and "alive" in node and node.alive:
			var d := global_position.distance_to(node.global_position)
			if d < 3.4 and absf(node.global_position.y - global_position.y) < 1.8:
				var killed: bool = node.take_damage(50) # 2 bare-hand punches knock down first hostile!
				if sfx_hit and sfx_hit.stream:
					sfx_hit.play()
				emit_signal("hit_confirmed", killed)
				break

func swing_bat() -> void:
	if not controls_enabled or fire_cooldown > 0.0 or hp <= 0:
		return
	if not has_bat:
		punch_attack()
		return
	fire_cooldown = 0.36
	bat_swing_timer = 0.28
	bat_node.visible = true
	rifle_node.visible = false
	model_pivot.rotation.y = cam_yaw + PI
	if sfx_bat and sfx_bat.stream:
		sfx_bat.pitch_scale = randf_range(0.92, 1.08)
		sfx_bat.play()

	for node in get_parent().get_children():
		if node != self and node.has_method("take_damage") and "alive" in node and node.alive:
			var d := global_position.distance_to(node.global_position)
			if d < 3.5 and absf(node.global_position.y - global_position.y) < 1.8:
				var killed: bool = node.take_damage(75)
				if sfx_hit and sfx_hit.stream:
					sfx_hit.play()
				emit_signal("hit_confirmed", killed)
				break

func _toggle_stance(target: String) -> void:
	stance = "stand" if stance == target else target
	emit_signal("stance_changed", stance)

func trigger_jump() -> void:
	if not is_on_floor():
		return
	if stance != "stand":
		_toggle_stance("stand")
	else:
		velocity.y = JUMP_VELOCITY

func start_reload() -> void:
	if reloading or ammo >= 30 or reserve <= 0:
		return
	reloading = true
	reload_timer = 1.1
	if sfx_reload and sfx_reload.stream:
		sfx_reload.play()
	emit_signal("ammo_changed", ammo, reserve, true)

func _spawn_tracer(start_pos: Vector3, end_pos: Vector3, color: Color) -> void:
	var dist := start_pos.distance_to(end_pos)
	if dist < 0.2:
		return
	var tracer := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.035, 0.035, dist)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 5.0
	box.material = mat
	tracer.mesh = box
	get_parent().add_child(tracer)
	tracer.global_position = (start_pos + end_pos) * 0.5
	tracer.look_at(end_pos, Vector3.UP)
	get_tree().create_timer(0.07).timeout.connect(tracer.queue_free)

func _find_locked_enemy() -> Node3D:
	if not camera:
		return null
	var vp := get_viewport().get_visible_rect().size
	var from := camera.project_ray_origin(vp * 0.5)
	var ray_dir := camera.project_ray_normal(vp * 0.5)

	var best_enemy: Node3D = null
	var best_angle := deg_to_rad(18.0) # Generous 18-degree PUBG mobile lock-on cone!

	for node in get_parent().get_children():
		if node != self and node.has_method("take_damage") and "alive" in node and node.alive:
			var e_center: Vector3 = node.global_position + Vector3(0, 1.15, 0)
			var to_e := e_center - from
			var dist := to_e.length()
			if dist < 0.5 or dist > 38.0:
				continue
			var angle := ray_dir.angle_to(to_e.normalized())
			if angle < best_angle:
				# Verify no solid wall blocks line-of-sight!
				var q := PhysicsRayQueryParameters3D.create(from, e_center)
				q.collision_mask = 1
				var wall := get_world_3d().direct_space_state.intersect_ray(q)
				if not wall:
					best_angle = angle
					best_enemy = node
	return best_enemy

func fire_weapon() -> void:
	if not controls_enabled:
		return
	if weapon_mode == "fists":
		punch_attack()
		return
	if weapon_mode == "bat":
		swing_bat()
		return
	if not has_gun:
		punch_attack()
		return
	if reloading or fire_cooldown > 0.0 or hp <= 0:
		return
	if ammo <= 0:
		start_reload()
		return

	ammo -= 1
	fire_cooldown = 0.14
	cam_pitch = clamp(cam_pitch + 0.014, -1.05, 0.55)
	muzzle_flash.visible = true
	muzzle_light.light_energy = 8.0
	flash_timer = 0.07
	if sfx_gun and sfx_gun.stream:
		sfx_gun.pitch_scale = randf_range(0.95, 1.05)
		sfx_gun.play()
	model_pivot.rotation.y = cam_yaw + PI
	emit_signal("ammo_changed", ammo, reserve, false)

	var vp := get_viewport().get_visible_rect().size
	var from := camera.project_ray_origin(vp * 0.5)
	var ray_dir := camera.project_ray_normal(vp * 0.5)
	var to := from + ray_dir * 65.0
	var end_point := to

	# SMART MOVING-TARGET AUTO-LOCK: Automatically tracks visible moving enemy in crosshair cone!
	var target_e := _find_locked_enemy()
	if target_e:
		end_point = target_e.global_position + Vector3(0, 1.15, 0)
		var killed: bool = target_e.take_damage(50) # 2 crisp hits eliminate!
		if sfx_hit and sfx_hit.stream:
			sfx_hit.play()
		emit_signal("hit_confirmed", killed)
	else:
		var query := PhysicsRayQueryParameters3D.create(from, to)
		query.exclude = [self.get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit and hit.has("position"):
			end_point = hit["position"]
			var col = hit["collider"]
			if col and col.has_method("take_damage"):
				var killed: bool = col.take_damage(50)
				if sfx_hit and sfx_hit.stream:
					sfx_hit.play()
				emit_signal("hit_confirmed", killed)

	_spawn_tracer(muzzle_flash.global_position, end_point, Color(1.0, 0.92, 0.35))
	if ammo <= 0 and reserve > 0:
		start_reload()

func take_damage(amount: int) -> void:
	if hp <= 0:
		return
	time_since_hit = 0.0
	var mult := 0.45 if stance == "prone" else (0.7 if stance == "crouch" else 1.0)
	hp = max(0, hp - int(round(amount * mult)))
	if sfx_hurt and sfx_hurt.stream:
		sfx_hurt.play()
	emit_signal("hp_changed", hp)
	if hp <= 0:
		emit_signal("player_died")

func _physics_process(delta: float) -> void:
	if hp <= 0 or not controls_enabled:
		return

	if punch_timer > 0.0:
		punch_timer -= delta
		model_pivot.position.z = sin((punch_timer / 0.22) * PI) * 0.28
		if punch_timer <= 0.0:
			model_pivot.position.z = 0.0

	# Tactical Cover Auto-Health Regen after 3.5s out of fire!
	time_since_hit += delta
	if time_since_hit > 3.5 and hp < max_hp:
		regen_accum += delta * 12.0
		if regen_accum >= 1.0:
			var heal := int(regen_accum)
			regen_accum -= heal
			hp = mini(max_hp, hp + heal)
			emit_signal("hp_changed", hp)

	if fire_cooldown > 0.0:
		fire_cooldown -= delta

	if flash_timer > 0.0:
		flash_timer -= delta
		if flash_timer <= 0.0:
			muzzle_flash.visible = false
			muzzle_light.light_energy = 0.0

	# Baseball Bat Swing Arc Animation
	if bat_swing_timer > 0.0:
		bat_swing_timer -= delta
		var progress := 1.0 - (bat_swing_timer / 0.28)
		bat_node.rotation.y = lerp(-1.3, 1.5, progress)
		bat_node.rotation.x = lerp(-0.3, 0.6, progress)
		if bat_swing_timer <= 0.0:
			bat_node.rotation = Vector3.ZERO
			bat_node.visible = (weapon_mode == "bat")
			rifle_node.visible = (weapon_mode == "gun")

	# Live Target Lock-On indicator for moving enemies!
	var new_lock := _find_locked_enemy()
	if (new_lock != null) != (locked_enemy != null):
		locked_enemy = new_lock
		emit_signal("target_locked", locked_enemy != null)
	else:
		locked_enemy = new_lock

	if reloading:
		reload_timer -= delta
		if reload_timer <= 0.0:
			var take: int = mini(30 - ammo, reserve)
			ammo += take
			reserve -= take
			reloading = false
			emit_signal("ammo_changed", ammo, reserve, false)

	# Gravity & Jump
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif Input.is_key_pressed(KEY_SPACE):
		if stance != "stand":
			_toggle_stance("stand")
		else:
			velocity.y = JUMP_VELOCITY

	# BOTH Arrow Keys AND WASD Movement!
	var move_right := Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)
	var move_left := Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)
	var move_back := Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)
	var move_fwd := Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)

	var in_x := (1.0 if move_right else 0.0) - (1.0 if move_left else 0.0) + touch_move_x
	var in_z := (1.0 if move_back else 0.0) - (1.0 if move_fwd else 0.0) + touch_move_z
	var input_dir := Vector3(in_x, 0, in_z)
	if input_dir.length() > 1.0:
		input_dir = input_dir.normalized()
	var move_dir := input_dir.rotated(Vector3.UP, cam_yaw)

	# Keyboard Q / E also rotate camera if not using mouse
	if Input.is_key_pressed(KEY_Q):
		cam_yaw += 2.2 * delta
	if Input.is_key_pressed(KEY_E):
		cam_yaw -= 2.2 * delta

	var sprinting := Input.is_key_pressed(KEY_SHIFT) and stance == "stand" and not aim_mode
	var speed := PRONE_SPEED if stance == "prone" else (CROUCH_SPEED if stance == "crouch" else (SPRINT_SPEED if sprinting else WALK_SPEED))

	if move_dir.length() > 0.1:
		velocity.x = move_dir.x * speed
		velocity.z = move_dir.z * speed
		var target_y := atan2(move_dir.x, move_dir.z)
		model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, target_y, min(1.0, delta * 12.0))
	else:
		velocity.x = move_toward(velocity.x, 0.0, speed * 10.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, speed * 10.0 * delta)

	move_and_slide()

	# Crisp Footstep Audio synced to Walking / Sprinting / Crawling!
	var horiz_spd := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and horiz_spd > 0.5:
		step_timer -= delta
		if step_timer <= 0.0:
			if sfx_step and sfx_step.stream:
				sfx_step.pitch_scale = randf_range(0.88, 1.12)
				sfx_step.play()
			step_timer = 0.28 if sprinting else (0.55 if stance == "prone" else 0.42)
	else:
		step_timer = minf(step_timer, 0.05)

	# Smooth Stance Visuals (Stand / Crouch / Prone - Letkar Chalna!)
	var target_rx := (PI * 0.46) if stance == "prone" else (0.22 if stance == "crouch" else 0.0)
	var target_py := 0.25 if stance == "prone" else (-0.2 if stance == "crouch" else 0.0)
	var target_cam_y := 0.65 if stance == "prone" else (1.12 if stance == "crouch" else 1.55)
	model_pivot.rotation.x = lerp(model_pivot.rotation.x, target_rx, min(1.0, delta * 10.0))
	model_pivot.position.y = lerp(model_pivot.position.y, target_py, min(1.0, delta * 10.0))

	cam_pivot.position.y = lerp(cam_pivot.position.y, target_cam_y, min(1.0, delta * 10.0))
	cam_pivot.rotation.y = cam_yaw
	cam_pivot.rotation.x = cam_pitch
	spring_arm.spring_length = lerp(spring_arm.spring_length, 2.2 if aim_mode else 4.0, min(1.0, delta * 10.0))

	# Skeletal Animation
	if anim_player:
		var spd := Vector2(velocity.x, velocity.z).length()
		if spd > 5.0 and anim_player.has_animation("Run"):
			if anim_player.current_animation != "Run":
				anim_player.play("Run", 0.15)
		elif spd > 0.35 and anim_player.has_animation("Walk"):
			if anim_player.current_animation != "Walk":
				anim_player.play("Walk", 0.15)
		elif anim_player.has_animation("Idle"):
			if anim_player.current_animation != "Idle":
				anim_player.play("Idle", 0.2)
