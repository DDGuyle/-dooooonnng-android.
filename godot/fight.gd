extends Node3D
var camera: Camera3D
var fists: Array[Node3D] = []
var strike: Array[float] = [-1.0,-1.0]
var hooks: Array[bool] = [false,false]
var touches := {}
var edge_touches := {}
var consumed_touches := {}
var health := 100.0
var stamina := 100.0
var landed: Array[bool] = [false,false]
var body_shot: Array[bool] = [false,false]
var reaction := 0.0
var combat_label: Label
var knocked_down := false
var player_down := false
var down_clock := 0.0
var recovery := 0
var player_falls := 0
var enemy_falls := 0
var finished := false
var result_text := ""
var fall_side := 0.0
var fall_body: RigidBody3D
var limp_time := 0.0
var limp_pose := {}
var standing_y := 0.0
var fall_origin := Vector3.ZERO
var mic_player: AudioStreamPlayer
var mic_capture: AudioEffectCapture
var breath_progress := 0.0
var mic_requested := false
var breath_hold: float = 0.0
var mic_bus_index: int = -1
var rising := false
var player_health := 100.0
var enemy_energy := 100.0
var ai_enabled := false
var ai_wait := 1.0
var enemy_hit := false
var sound_bank := {}
var crowd: Array[Node3D] = []
var crowd_clock := 0.0
var graphics_quality := 1
var crowd_tick := 0.0
var crowd_excitement := 0.0
var step_clock := 0.0
var breath_clock := 0.0
var clinch := false
var clinch_time := 0.0
var clinch_cooldown := 0.0
var enemy_velocity := Vector3.ZERO
var gait_active := false
var player_velocity := Vector3.ZERO
var boxer: Node3D
var animator: AnimationPlayer
var elapsed := 0.0
var moving := false
var skeleton: Skeleton3D
var guard := true
var punch_time := -1.0
var enemy_punch_kind: int = 0
var punch_side := 1
var next_side := 1
var neutral := Vector3.ZERO
var filtered_tilt := Vector3.ZERO
var uppercuts: Array[bool] = [false,false]
var calibrated := false
var touch_mode := false
var touch_move: Vector2 = Vector2.ZERO
var move_finger: int = -1
var move_origin: Vector2 = Vector2.ZERO
var stance := 1
var opponent_stance := 1
var perf_label: Label
var perf_clock: float = 0.0
var perf_worst_ms: float = 0.0

func _ready():
	init_sounds()
	create_sound_pool()
	var cfg := ConfigFile.new()
	cfg.load("user://settings.cfg")
	touch_mode = int(cfg.get_value("controls","mode",0)) == 1
	calibrated = touch_mode
	ai_enabled = true
	if not touch_mode:
		calibration_left = 0.65
	graphics_quality = clampi(int(cfg.get_value("graphics","quality",1)),0,2)
	Engine.max_fps = 30 if int(cfg.get_value("graphics","fps",1)) == 0 else 60
	get_viewport().scaling_3d_scale = [0.75,0.85,1.0][graphics_quality]
	create_crowd()
	batch_crowd()
	create_crowd_audio()
	stance = int(cfg.get_value("boxing","stance",1))
	var choice := int(cfg.get_value("boxing","opponent",0))
	opponent_stance = (1 if randf() < 0.5 else -1) if choice == 0 else (1 if choice == 1 else -1)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#090909")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#aaaaaa")
	env.environment.ambient_light_energy = 0.30
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	add_child(env)
	create_arena_lighting()
	create_arena_shell()
	create_ring_canvas()
	var floor_body := StaticBody3D.new()
	var floor_collision := CollisionShape3D.new()
	var floor_shape := BoxShape3D.new()
	floor_shape.size = Vector3(6.6,0.3,6.6)
	floor_collision.shape = floor_shape
	floor_body.position.y = -0.16
	floor_body.add_child(floor_collision)
	add_child(floor_body)
	for x in [-3.1,3.1]:
		for z in [-3.1,3.1]:
			ring_cylinder(Vector3(x,0.0,z),Vector3(x,1.7,z),0.09,Color("#333333"))
			ring_cylinder(Vector3(x,0.45,z),Vector3(x,1.53,z),0.15,Color("#aaaaaa"))
	for y in [0.45,0.8,1.15,1.5]:
		for side in [-3.1,3.1]:
			ring_cylinder(Vector3(side,y,-3.1),Vector3(side,y,3.1),0.023,Color("#dddddd"))
			ring_cylinder(Vector3(-3.1,y,side),Vector3(3.1,y,side),0.023,Color("#dddddd"))
			for end in [-1.0,1.0]:
				ring_cylinder(Vector3(side,y,end*2.83),Vector3(side,y,end*3.04),0.035,Color("#777777"))
				ring_cylinder(Vector3(end*2.83,y,side),Vector3(end*3.04,y,side),0.035,Color("#777777"))
	batch_static_arena()
	camera = Camera3D.new()
	camera.position = Vector3(0,1.65,2.1)
	camera.fov = 65
	add_child(camera)
	camera.current = true
	create_player_hands()
	var model := load("res://boxer-rigged.glb") as PackedScene
	if model != null:
		boxer = model.instantiate() as Node3D
		add_child(boxer)
		monochrome_boxer()
		boxer.position = Vector3(0,0,-0.65)
		boxer.rotation.y = 0.18 * opponent_stance
		# The source skeleton is in centimeters, while mesh vertices are in meters.
		# Preserve the imported armature scale; never normalize from the unskinned AABB.
		boxer.scale = Vector3.ONE
		boxer.position.y = 0.0
		print("BOXER imported bounds=",model_bounds(boxer))
		standing_y = boxer.position.y
		animator = find_animator(boxer)
		if animator != null and animator.has_animation("walk"):
			animator.get_animation("walk").loop_mode = Animation.LOOP_LINEAR
			animator.stop()
			animator.active = false
		var rigs := boxer.find_children("*", "Skeleton3D", true, false)
		if not rigs.is_empty():
			skeleton = rigs[0] as Skeleton3D
			# Keep original bind pose and geometry during scale diagnosis.
			skeleton.reset_bone_poses()
			apply_guard()
			add_glove("LeftHand")
			add_glove("RightHand")
			print("BOXER hips=",skeleton.get_bone_global_pose(skeleton.find_bone("Hips")).origin if skeleton.find_bone("Hips") >= 0 else Vector3.ZERO)
	var ui := CanvasLayer.new()
	add_child(ui)
	var panel := VBoxContainer.new()
	panel.position = Vector2(24,24)
	ui.add_child(panel)
	for title in ["Калибровка","Микрофон","Вибрация","В меню"]:
		var b := Button.new()
		b.text = title
		b.custom_minimum_size = Vector2(120,42)
		panel.add_child(b)
		match title:
			"Калибровка": b.pressed.connect(calibrate)
			"Вибрация": b.pressed.connect(func(): haptic(350))
			"Микрофон": b.pressed.connect(enable_microphone)
			"ИИ": b.pressed.connect(func(): ai_enabled = not ai_enabled)
			"Удар": b.pressed.connect(test_punch)
			"Стойка": b.pressed.connect(func(): guard = not guard)
			"Шаги": b.pressed.connect(toggle_walk)
			"В меню": b.pressed.connect(func(): get_tree().change_scene_to_file("res://menu.tscn"))
	var note := Label.new()
	note.text = "Тест модели Grab3D" if boxer != null else "Модель не найдена"
	# Debug model label intentionally hidden.
	combat_label = Label.new()
	panel.add_child(combat_label)
	var diagnostics := Button.new()
	diagnostics.text = "FPS / диагностика"
	panel.add_child(diagnostics)
	perf_label = Label.new()
	perf_label.add_theme_font_size_override("font_size",18)
	perf_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	perf_label.hide()
	panel.add_child(perf_label)
	diagnostics.pressed.connect(func(): perf_label.visible = not perf_label.visible)
func box(pos: Vector3, dimensions: Vector3, color: Color):
	var mesh := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = dimensions
	mesh.mesh = shape
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	mesh.material_override = mat
	mesh.position = pos
	add_child(mesh)
var calibration_left: float = 0.0
var calibration_sum: Vector3 = Vector3.ZERO
var calibration_samples: int = 0
var gesture_armed: bool = false

func calibrate():
	if touch_mode:
		return
	gravity_ready = false
	dash_velocity = Vector3.ZERO
	dodge_time = -1.0
	calibration_left = 0.65
	calibration_sum = Vector3.ZERO
	calibration_samples = 0
	gesture_armed = false
	neutral_hold = 0.0
	filtered_tilt = Vector3.ZERO
	player_velocity = Vector3.ZERO
	calibrated = false

var neutral_hold: float = 0.0
var tilt_active: bool = false

var hud_clock: float = 0.0
var hud_last: String = ""

var punch_camera_yaw: float = 0.0
var punch_camera_roll: float = 0.0
func motion_gravity() -> Vector3:
	var g := Input.get_gravity()
	if g.length() < 5.0 or g.length() > 15.0:
		g = Input.get_accelerometer()
	return g

func _process(delta):
	update_diagnostics(delta)
	if calibration_left > 0.0:
		var sample := motion_gravity()
		if sample.length() > 5.0 and sample.length() < 15.0:
			calibration_sum += sample
			calibration_samples += 1
		calibration_left = maxf(0.0,calibration_left-delta)
		if calibration_left == 0.0 and calibration_samples >= 3:
			neutral = calibration_sum / float(calibration_samples)
			calibrated = neutral.length() > 5.0
			tilt_active = false
			neutral_hold = 0.0
			gravity_ready = false
	update_dodge(delta)
	lock_camera(delta)
	update_sounds(delta)
	update_crowd(delta)
	update_clinch(delta)
	update_player_hands(delta)
	update_enemy(delta)
	update_body_weight()
	update_boxing_steps(delta)
	update_down(delta)
	update_limp_pose(delta)
	if knocked_down or player_down or finished or rising or clinch:
		update_enemy_gloves()
	if rising:
		camera.position.y = move_toward(camera.position.y,1.65,delta * 1.4)
		camera.rotation.z = move_toward(camera.rotation.z,0.0,delta * 0.8)
		if camera.position.y >= 1.65:
			rising = false
	stamina = minf(100.0, stamina + delta * (0.0 if clinch else 7.0))
	reaction = move_toward(reaction, 0.0, delta * 3.0)
	if is_instance_valid(boxer) and not knocked_down:
		boxer.rotation.x = lerpf(boxer.rotation.x, -reaction * 0.22 + gait_blend * gait_direction * 0.035, minf(delta * 9.0,1.0))
		boxer.rotation.z = lerpf(boxer.rotation.z, sin(gait_phase)*gait_blend*0.025, minf(delta * 7.0,1.0))
	hud_clock += delta
	if is_instance_valid(combat_label) and (hud_clock >= 0.10 or finished):
		hud_clock = 0.0
		var hud := "Ты: %d | Противник: %d\nСилы: %d | Силы соперника: %d" % [int(player_health),int(health),int(stamina),int(enemy_energy)]
		if player_down or knocked_down:
			hud += " | НОКДАУН | Счёт: %d" % int(down_clock)
			if player_down:
				hud += " | Подъём: %d/18" % recovery
		if finished:
			hud = result_text
		if hud != hud_last:
			combat_label.text = hud
			hud_last = hud
	if player_down or finished or rising or clinch:
		dodge_offset = Vector3.ZERO
		return
	if punch_time >= 0.0:
		punch_time += delta
		if punch_time >= (0.32 if enemy_feint else 0.58):
			punch_time = -1.0
	if is_instance_valid(skeleton) and not knocked_down:
		apply_guard()
		update_enemy_gloves()
	if moving and is_instance_valid(boxer):
		elapsed += delta
		boxer.position.z = -0.65 + sin(elapsed * 1.4) * 0.35
	if not calibrated and not touch_mode:
		var fallback := motion_gravity()
		if calibration_left <= 0.0 and fallback.length() > 5.0 and fallback.length() < 15.0:
			neutral = fallback
			calibrated = true
			gesture_armed = true
		else:
			dodge_offset = Vector3.ZERO
			return
	if touch_mode and move_finger >= 0 and Time.get_ticks_msec()-move_started > TOUCH_HOLD_MS:
		touch_move = touch_pending
	var lateral := touch_move.x
	var forward := -touch_move.y
	if not touch_mode:
		var gravity := motion_gravity()
		if gravity.length() < 5.0 or gravity.length() > 15.0:
			return
		filtered_tilt = filtered_tilt.lerp(gravity-neutral,1.0-exp(-delta*14.0))
		var raw := filtered_tilt
		var pitch_axis := Vector3(0,-neutral.z,neutral.y).normalized()
		var pitch_tilt := raw.dot(pitch_axis)
		var tilt := Vector2(raw.x,pitch_tilt)
		if tilt.length() < 0.65:
			neutral_hold += delta
			if neutral_hold >= 0.18:
				gesture_armed = true
		else:
			neutral_hold = 0.0
		if gesture_armed and tilt.length() > 1.25 and dodge_cooldown <= 0.0 and stamina >= 6.0 and dodge_time < 0.0:
			gesture_armed = false
			neutral_hold = 0.0
			if absf(raw.x) > absf(pitch_tilt):
				dodge_vector = Vector3(signf(raw.x)*0.52,-0.16,0)
			else:
				dodge_vector = Vector3(0,-0.18,-signf(pitch_tilt)*0.48)
			dodge_time = 0.0
			dodge_cooldown = 0.65
			stamina -= 6.0
		lateral = 0.0
		forward = 0.0

	var radial := Vector3(camera.position.x-boxer.position.x,0,camera.position.z-boxer.position.z).normalized() if is_instance_valid(boxer) else Vector3.BACK
	var tangent := Vector3(radial.z,0,-radial.x)
	var desired_velocity := tangent*lateral*0.32-radial*forward*0.45
	if dodge_time >= 0.0:
		desired_velocity = Vector3.ZERO
	dash_velocity = dash_velocity.move_toward(Vector3.ZERO,delta*3.5)
	player_velocity = player_velocity.move_toward(desired_velocity,delta * 3.0)
	if is_zero_approx(lateral) and is_zero_approx(forward):
		player_velocity = Vector3.ZERO
	camera.position.z = clampf(camera.position.z + (player_velocity.z+radial.z*dash_velocity.z) * delta,-2.5,2.5)
	camera.position.x = clampf(camera.position.x + (player_velocity.x+radial.x*dash_velocity.z) * delta,-2.5,2.5)
	player_step_phase = fposmod(player_step_phase+player_velocity.length()*delta*TAU/0.40,TAU)
	var bob := sin(player_step_phase)*minf(player_velocity.length()/0.55,1.0)*0.012
	camera.position.y = lerpf(camera.position.y,1.65-absf(lateral)*0.06+bob-player_drive*0.15,minf(1.0,delta*8))
	var dodge_roll := -signf(dodge_vector.x)*0.20*sin(PI*clampf(dodge_time/0.48,0.0,1.0)) if dodge_time >= 0.0 else 0.0
	camera.rotation.z = lerpf(camera.rotation.z,-lateral*0.045+punch_camera_roll+dodge_roll,minf(1.0,delta*12))
	dodge_offset = tangent*dodge_offset.x + radial*dodge_offset.z + Vector3.UP*dodge_offset.y
	camera.position += dodge_offset
	lock_camera(delta)

func find_animator(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root as AnimationPlayer
	for child in root.get_children():
		var found := find_animator(child)
		if found != null:
			return found
	return null
func model_bounds(root: Node3D) -> AABB:
	var result := AABB()
	var first := true
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var local_box: AABB = (root.global_transform.affine_inverse() * mesh.global_transform) * mesh.get_aabb()
		result = local_box if first else result.merge(local_box)
		first = false
	return result
func toggle_walk():
	if animator == null or not animator.has_animation("walk"):
		return
	moving = not moving
	if moving:
		animator.play("walk")
	else:
		animator.pause()

var enemy_gloves: Dictionary = {}
var enemy_previous: Vector3 = Vector3.ZERO

func add_glove(bone_name: String):
	var idx := bone_index(bone_name)
	if idx < 0:
		return
	var glove := glove_model(Color("#1748bd"),-1.0 if "left" in bone_name.to_lower() else 1.0)
	add_child(glove)
	enemy_gloves[bone_name] = glove
	update_enemy_gloves()

func update_enemy_gloves():
	if not is_instance_valid(skeleton):
		return
	for side in ["Left","Right"]:
		var key: String = str(side)+"Hand"
		if not enemy_gloves.has(key):
			continue
		var idx := bone_index(key)
		var fore := bone_index(side+"ForeArm")
		if idx < 0 or fore < 0:
			continue
		var glove: Node3D = enemy_gloves[key]
		var wrist := skeleton.to_global(skeleton.get_bone_global_pose(idx).origin)
		var elbow := skeleton.to_global(skeleton.get_bone_global_pose(fore).origin)
		var direction := (wrist-elbow).normalized()
		glove.global_position = wrist+direction*0.025
		if direction.length_squared() > 0.001:
			var z_axis := -direction
			var x_axis := boxer.global_basis.x - z_axis*boxer.global_basis.x.dot(z_axis)
			if x_axis.length_squared() < 0.001:
				x_axis = boxer.global_basis.y.cross(z_axis)
			x_axis = x_axis.normalized()
			glove.global_basis = Basis(x_axis,z_axis.cross(x_axis).normalized(),z_axis)
		glove.scale = Vector3.ONE

func enemy_contact() -> bool:
	if enemy_feint:
		return false
	var key := "LeftHand" if punch_side == 1 else "RightHand"
	if not enemy_gloves.has(key):
		return false
	var glove: Node3D = enemy_gloves[key]
	var finish := glove.to_global(Vector3(0,0,-0.035))
	var start := enemy_previous
	enemy_previous = finish
	if punch_time < 0.19 or punch_time > 0.43:
		return false
	var head := camera.global_position+Vector3(0,-0.06,0)
	var body := camera.global_position+Vector3(0,-0.42,0)
	var head_t := contact_fraction(start,finish,head,0.19)
	var body_t := contact_fraction(start,finish,body,0.26)
	var block_t := INF
	for i in range(fists.size()):
		if strike[i] < 0.0 and player_block(i):
			block_t = minf(block_t,contact_fraction(start,finish,fists[i].to_global(Vector3(0,0,-0.035)),0.16))
	if block_t < INF and block_t <= minf(head_t,body_t):
		play_sound("body",-9.0,start.lerp(finish,block_t))
		haptic(30)
		return true
	if minf(head_t,body_t) == INF:
		return false
	player_health = maxf(0.0,player_health-(5.0+enemy_energy*0.035+(2.0 if enemy_punch_kind != 0 else 0.0)))
	play_sound("hit",-2.0,finish)
	haptic(90)
	if player_health <= 0.0:
		player_down = true
		player_velocity = Vector3.ZERO
		dash_velocity = Vector3.ZERO
		dodge_time = -1.0
		touch_move = Vector2.ZERO
		touch_pending = Vector2.ZERO
		move_finger = -1
		strike = [-1.0,-1.0]
		touches.clear()
		player_falls += 1
		down_clock = 0.0
		recovery = 0
		breath_progress = 0.0
		breath_hold = 0.0
		if mic_capture != null:
			mic_capture.clear_buffer()
		punch_time = -1.0
	return true

var bone_cache: Dictionary = {}

func bone_index(suffix: String) -> int:
	if not is_instance_valid(skeleton):
		return -1
	var key := suffix.to_lower()
	if bone_cache.has(key):
		return int(bone_cache[key])
	for i in range(skeleton.get_bone_count()):
		if skeleton.get_bone_name(i).to_lower().ends_with(key):
			bone_cache[key] = i
			return i
	bone_cache[key] = -1
	return -1

func aim_bone(index: int, child: int, target: Vector3):
	if index < 0 or child < 0:
		return
	var pose := skeleton.get_bone_global_pose(index)
	var direction := skeleton.get_bone_global_pose(child).origin - pose.origin
	var desired := skeleton.to_local(target) - pose.origin
	if direction.length_squared() < 0.000001 or desired.length_squared() < 0.000001:
		return
	var correction := Quaternion(direction.normalized(),desired.normalized())
	var parent := skeleton.get_bone_parent(index)
	var parent_rotation := Quaternion.IDENTITY
	if parent >= 0:
		parent_rotation = skeleton.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
	var rotation := parent_rotation.inverse() * correction * pose.basis.orthonormalized().get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(index,rotation.normalized())
	skeleton.force_update_bone_child_transform(index)

func apply_guard():
	for side in ["Left","Right"]:
		var arm := bone_index(side+"Arm")
		var fore := bone_index(side+"ForeArm")
		var hand := bone_index(side+"Hand")
		if arm < 0 or fore < 0 or hand < 0:
			continue
		var lateral := 1.0 if side == "Left" else -1.0
		var shoulder := skeleton.to_global(skeleton.get_bone_global_pose(arm).origin)
		var extension := 0.0
		if punch_time >= 0.0 and lateral == float(punch_side):
			extension = sin(clampf((punch_time-0.10)/0.48,0.0,1.0)*PI)
		if enemy_feint:
			extension *= 0.35
		var elbow := shoulder + boxer.global_transform.basis * Vector3(-lateral*0.045,-0.28+extension*0.24,0.11+extension*0.26)
		var wrist := shoulder + boxer.global_transform.basis * Vector3(-lateral*0.13*(1.0-extension)-lateral*0.07*extension+defensive_bias*(1.0-extension),0.045*(1.0-extension),0.28+extension*0.43)
		if extension > 0.0:
			var basis := boxer.global_transform.basis
			if enemy_punch_kind == 1:
				elbow = shoulder+basis*Vector3(lateral*(0.08+extension*0.23),-0.24+extension*0.24,0.12+extension*0.12)
				wrist = shoulder+basis*Vector3(-lateral*(0.07+extension*0.27),-0.02+extension*0.04,0.29+extension*0.20)
			elif enemy_punch_kind == 2:
				elbow = shoulder+basis*Vector3(lateral*0.08,-0.24-extension*0.05,0.12+extension*0.16)
				wrist = shoulder+basis*Vector3(-lateral*0.07,-0.02+extension*0.22,0.29+extension*0.16)
		aim_bone(arm,fore,elbow)
		aim_bone(fore,hand,wrist)
		align_enemy_hand(hand,fore)
		curl_enemy_fingers(hand)

func test_punch():
	if clinch:
		return
	if punch_time >= 0.0 or not is_instance_valid(skeleton):
		return
	moving = false
	if animator != null:
		animator.pause()
	stop_gait()
	guard = true
	punch_side = opponent_stance * next_side
	next_side = -next_side
	var gap := Vector2(camera.global_position.x-boxer.global_position.x,camera.global_position.z-boxer.global_position.z).length()
	enemy_punch_kind = 0
	if gap < 0.82 and randf() < 0.55:
		enemy_punch_kind = 1 if randf() < 0.65 else 2
	enemy_feint = false
	punch_time = 0.0
	enemy_hit = false
	var key := "LeftHand" if punch_side == 1 else "RightHand"
	if enemy_gloves.has(key):
		var glove: Node3D = enemy_gloves[key]
		enemy_previous = glove.to_global(Vector3(0,0,-0.035))

func create_player_hands():
	for i in range(2):
		var pivot := Node3D.new()
		camera.add_child(pivot)
		fists.append(pivot)
		var side := -1.0 if i == 0 else 1.0
		var glove := glove_model(Color("#c51d29"),side)
		pivot.add_child(glove)
		glove.scale = Vector3.ONE
		var skin := StandardMaterial3D.new()
		skin.albedo_color = Color("#999999")
		skin.roughness = 0.86
		var arm := MeshInstance3D.new()
		arm.mesh = anatomical_forearm()
		arm.material_override = skin
		camera.add_child(arm)
		arm.name = "PlayerForearm"+str(i)
		var upper := MeshInstance3D.new()
		upper.mesh = upper_arm_mesh()
		upper.material_override = skin
		camera.add_child(upper)
		upper.name = "PlayerUpperArm"+str(i)
		position_forearm(upper,Vector3(side*0.23,-0.34,0.04),Vector3(side*0.25,-0.58,-0.35))
		position_forearm(arm,Vector3(side*0.25,-0.58,-0.35),Vector3(side*0.17,-0.32,-0.60))

var player_twist: float = 0.0
var player_drive: float = 0.0
var player_step_phase: float = 0.0

var blocked_return: Array[float] = [-1.0,-1.0]
var blocked_position: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO]

func update_player_hands(delta: float):
	var twist_target := 0.0
	var drive_target := 0.0
	var yaw_target := 0.0
	var roll_target := 0.0
	for i in range(fists.size()):
		var previous: Vector3 = fists[i].to_global(Vector3(0,0,-0.035))
		var side := -1.0 if i == 0 else 1.0
		var lead := (i == 0 and stance == 1) or (i == 1 and stance == -1)
		var duration := 0.34 if lead else 0.43
		if hooks[i]:
			duration = 0.52
		elif uppercuts[i]:
			duration = 0.49
		var phase := 0.0
		if strike[i] >= 0.0:
			strike[i] += delta
			phase = clampf(strike[i]/duration,0.0,1.0)
		var guard_pos := Vector3(side*0.145,-0.14,-0.40 if lead else -0.34)
		if player_block(i) and not clinch and strike[i] < 0.0:
			guard_pos = Vector3(side*0.105,-0.055,-0.30)
		var windup := guard_pos + Vector3(side*0.025,-0.015,0.045)
		var impact := Vector3(side*0.035,0.015,-0.66)
		var arc := Vector3.ZERO
		if hooks[i]:
			windup = guard_pos + Vector3(side*0.13,-0.025,0.08)
			impact = Vector3(-side*0.025,0.015,-0.53)
			arc = Vector3(side*0.19,0.035,-0.045)
		elif uppercuts[i]:
			windup = guard_pos + Vector3(side*0.025,-0.15,0.055)
			impact = Vector3(side*0.055,-0.08,-0.49)
			arc = Vector3(0,-0.07,-0.08)
		elif body_shot[i]:
			impact.y = -0.40
		if clinch:
			guard_pos = Vector3(side*0.25,-0.20,-0.40)
			windup = guard_pos+Vector3(side*0.025,-0.10,0.06)
			impact = Vector3(side*0.06,-0.34 if body_shot[i] else -0.15,-0.48)
			arc = Vector3(side*0.035,-0.035,0)
		var reach := 0.0
		var pos := guard_pos
		if phase > 0.0 and phase < 0.18:
			pos = guard_pos.lerp(windup,smoothstep(0.0,0.18,phase))
		elif phase >= 0.18 and phase < 0.56:
			reach = smoothstep(0.18,0.56,phase)
			pos = windup.lerp(impact,reach)+arc*sin(PI*reach)
		elif phase >= 0.56:
			reach = 1.0-smoothstep(0.56,1.0,phase)
			pos = guard_pos.lerp(impact,reach)
		if not clinch and not body_shot[i]:
			pos.y += reach*0.13
		if strike[i] >= 0.0:
			yaw_target += side*reach*(0.12 if hooks[i] else 0.055)
			roll_target += side*reach*0.085 if hooks[i] else 0.0
		if blocked_return[i] >= 0.0:
			blocked_return[i] += delta
			pos = blocked_position[i].lerp(guard_pos,smoothstep(0.0,0.18,blocked_return[i]))
			if blocked_return[i] >= 0.18:
				blocked_return[i] = -1.0
				strike[i] = -1.0
		var shoulder_drive := reach*(0.035 if lead else 0.075)
		var shoulder_turn := side*reach*(0.10 if lead else 0.22)
		if hooks[i]:
			shoulder_turn = side*reach*0.28
		if uppercuts[i]:
			shoulder_drive *= 0.65
		twist_target += shoulder_turn
		drive_target = maxf(drive_target,shoulder_drive)
		pos.z -= shoulder_drive
		fists[i].position = pos
		fists[i].rotation.y = -side*reach*(1.15 if hooks[i] else 0.10)
		fists[i].rotation.x = -0.10+reach*(-0.85 if uppercuts[i] else 0.12)
		fists[i].rotation.z = side*(0.10+reach*(0.65 if hooks[i] else 0.12))
		if phase >= 1.0:
			strike[i] = -1.0
			if not landed[i] and not clinch and not knocked_down and randf() < 0.55:
				counter_delay = randf_range(0.16,0.28)
		if clinch and strike[i] < 0.0:
			fists[i].position = Vector3(side * 0.22,-0.12,-0.65)
			fists[i].position.x += side*sin(clinch_time*5.0)*0.018
			fists[i].rotation.y = -side * 0.65
		if clinch and strike[i] < 0.0:
			fists[i].rotation = Vector3(0.0,0.0,0.0)
		var wrist := fists[i].transform * Vector3(0,-0.005,0.105)
		var shoulder := Vector3(side*0.20,-0.23,-0.06-shoulder_drive)
		shoulder.x -= side*absf(shoulder_turn)*0.12
		shoulder.y += reach*(0.035 if uppercuts[i] else 0.012)
		var line := wrist-shoulder
		var distance := line.length()
		var upper_length := 0.31
		var fore_length := 0.27
		var max_reach := upper_length+fore_length-0.008
		if distance > max_reach:
			fists[i].position -= line.normalized()*(distance-max_reach)
			wrist = fists[i].transform * Vector3(0,-0.005,0.105)
			line = wrist-shoulder
			distance = line.length()
		var direction := line.normalized()
		var hook_blend := reach if hooks[i] else 0.0
		var bend := Vector3(side*lerpf(0.35,1.0,hook_blend),lerpf(-1.0,-0.15,hook_blend),0.0)
		bend = (bend-direction*bend.dot(direction)).normalized()
		var solved_distance := maxf(distance,absf(upper_length-fore_length)+0.001)
		var along := (upper_length*upper_length-fore_length*fore_length+solved_distance*solved_distance)/(2.0*solved_distance)
		var elbow := shoulder+direction*along+bend*sqrt(maxf(0.0,upper_length*upper_length-along*along))
		# Align the glove's longitudinal axis with the solved forearm, preserving palm roll.
		var axis := (wrist-elbow).normalized()
		var roll_reference := Vector3.RIGHT if not hooks[i] else fists[i].basis.x
		var palm_x := roll_reference-axis*roll_reference.dot(axis)
		if palm_x.length_squared() < 0.001:
			palm_x = Vector3.UP.cross(axis)
		if palm_x.length_squared() > 0.001:
			palm_x = palm_x.normalized()
			var glove_z := -axis
			if clinch and strike[i] < 0.0:
				glove_z = Vector3.BACK
				palm_x = Vector3.RIGHT
			fists[i].basis = Basis(palm_x,glove_z.cross(palm_x).normalized(),glove_z)
			fists[i].position = wrist-fists[i].basis*Vector3(0,-0.005,0.105)
		position_forearm(camera.get_node("PlayerForearm"+str(i)) as MeshInstance3D,elbow,wrist,fists[i].transform.basis.x)
		position_forearm(camera.get_node("PlayerUpperArm"+str(i)) as MeshInstance3D,shoulder,elbow)
		if phase >= 0.25 and phase <= 0.72 and not landed[i]:
			var finish := fists[i].to_global(Vector3(0,0,-0.035))
			landed[i] = register_hit(i,previous,finish)
			if blocked_contact >= 0.0:
				fists[i].global_position += previous.lerp(finish,blocked_contact)-finish
				blocked_position[i] = fists[i].position
				blocked_return[i] = 0.0
				strike[i] = duration*0.56

	punch_camera_yaw = lerpf(punch_camera_yaw,yaw_target,1.0-exp(-delta*20.0))
	punch_camera_roll = lerpf(punch_camera_roll,roll_target,1.0-exp(-delta*20.0))
	player_twist = lerpf(player_twist,clampf(twist_target,-0.28,0.28),minf(delta*14.0,1.0))
	player_drive = lerpf(player_drive,drive_target,minf(delta*14.0,1.0))

var dodge_time: float = -1.0
var dodge_vector: Vector3 = Vector3.ZERO
var dodge_offset: Vector3 = Vector3.ZERO
var dodge_cooldown: float = 0.0
var previous_gravity: Vector3 = Vector3.ZERO
var gravity_ready: bool = false
var dash_velocity: Vector3 = Vector3.ZERO

var dodge_step_direction: Vector3 = Vector3.ZERO
var dodge_step_progress: float = 0.0

func update_dodge(delta: float):
	dodge_cooldown = maxf(0.0,dodge_cooldown-delta)
	camera.position -= dodge_offset
	dodge_offset = Vector3.ZERO
	if player_down or rising or finished or clinch:
		dodge_time = -1.0
		return
	if dodge_time >= 0.0:
		if dodge_time == 0.0:
			var radial := Vector3(camera.global_position.x-boxer.global_position.x,0,camera.global_position.z-boxer.global_position.z).normalized()
			var tangent := Vector3(radial.z,0,-radial.x)
			dodge_step_direction = tangent*dodge_vector.x+radial*dodge_vector.z
			dodge_step_progress = 0.0
		dodge_time += delta
		var phase := clampf(dodge_time/0.48,0.0,1.0)
		var progress := smoothstep(0.0,1.0,phase)
		var travel := dodge_step_direction*(progress-dodge_step_progress)
		dodge_step_progress = progress
		var next := camera.position+travel
		var separation := Vector2(next.x-boxer.global_position.x,next.z-boxer.global_position.z)
		if separation.length() >= 0.50 or separation.length() > Vector2(camera.position.x-boxer.global_position.x,camera.position.z-boxer.global_position.z).length():
			camera.position.x = clampf(next.x,-2.5,2.5)
			camera.position.z = clampf(next.z,-2.5,2.5)
		dodge_offset = Vector3(dodge_vector.x*0.16,dodge_vector.y*sin(PI*phase),dodge_vector.z*0.12)*sin(PI*phase)
		if phase >= 1.0:
			dodge_time = -1.0
			dodge_offset = Vector3.ZERO

var touch_pending: Vector2 = Vector2.ZERO
var move_started: int = 0
const TOUCH_HOLD_MS: int = 220

var block_fingers: Dictionary = {}
var block_origins: Dictionary = {}
func player_block(hand: int) -> bool:
	for k in block_fingers:
		var p: Vector2 = block_fingers[k]
		var origin: Vector2 = block_origins[k]
		if (0 if origin.x < 0.5 else 1) != hand:
			continue
		if Time.get_ticks_msec()-int(block_times.get(k,0)) >= 180 and ((origin.x < 0.15 or origin.x > 0.85) or (origin.y > 0.55 and origin.y-p.y > 0.12)):
			return true
	return false
var block_times: Dictionary = {}
func _unhandled_input(event: InputEvent):
	if event is InputEventScreenTouch:
		if event.pressed:
			block_fingers[event.index] = event.position/get_viewport().get_visible_rect().size
			block_origins[event.index] = block_fingers[event.index]
			block_times[event.index] = Time.get_ticks_msec()
		else:
			var was_block := player_block(0) or player_block(1)
			block_fingers.erase(event.index)
			block_origins.erase(event.index)
			block_times.erase(event.index)
			if was_block and not clinch:
				touches.erase(event.index)
				edge_touches.erase(event.index)
				return
	elif event is InputEventScreenDrag and block_fingers.has(event.index):
		block_fingers[event.index] = event.position/get_viewport().get_visible_rect().size

	if touch_mode:
		var screen_size := get_viewport().get_visible_rect().size
		if event is InputEventScreenTouch:
			var point: Vector2 = event.position/screen_size
			if not event.pressed and event.index == move_finger:
				move_finger = -1
				touch_pending = Vector2.ZERO
				touch_move = Vector2.ZERO
				var swipe := point-move_origin
				var elapsed := Time.get_ticks_msec()-move_started
				if not player_down and not finished and not clinch and not rising and elapsed <= TOUCH_HOLD_MS and swipe.length() >= 0.065 and dodge_cooldown <= 0.0 and stamina >= 6.0:
					if absf(swipe.x) > absf(swipe.y):
						dodge_vector = Vector3(signf(swipe.x)*0.20,-0.035,0)
						dodge_time = 0.0
					elif swipe.y < 0.0:
						dash_velocity = Vector3(0,0,-0.95)
					else:
						dodge_vector = Vector3(0,0.015,0.19)
						dodge_time = 0.0
					dodge_cooldown = 0.65
					stamina -= 6.0
				return
			if event.pressed and not player_down and not finished and not clinch and move_finger < 0 and absf(point.y-0.5) < 0.20 and absf(point.x-0.5) < 0.16:
				move_finger = event.index
				touch_pending = Vector2.ZERO
				move_origin = point
				move_started = Time.get_ticks_msec()
				return
		elif event is InputEventScreenDrag and event.index == move_finger:
			if not player_down and not finished and not clinch:
				var displacement: Vector2 = event.position/screen_size-move_origin
				touch_pending = displacement.normalized()*clampf((displacement.length()-0.025)/0.065,0.0,1.0)
				if Time.get_ticks_msec()-move_started > TOUCH_HOLD_MS:
					touch_move = displacement.normalized()*clampf((displacement.length()-0.025)/0.065,0.0,1.0)
				else:
					touch_move = Vector2.ZERO
			else:
				touch_move = Vector2.ZERO
			return

	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		if handle_clinch_gesture(event):
			return
	if finished:
		return
	if player_down:
		if event is InputEventScreenTouch and event.pressed:
			recovery += 1
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			touches[event.index] = event.position
		elif touches.has(event.index):
			var start: Vector2 = touches[event.index]
			touches.erase(event.index)
			var hand := 0 if start.x < get_viewport().get_visible_rect().size.x * 0.5 else 1
			if strike[0] < 0.0 and strike[1] < 0.0 and stamina >= 8.0 and not knocked_down and player_health > 0.0:
				var screen := get_viewport().get_visible_rect().size
				var origin := start / screen
				var motion: Vector2 = (event.position - start) / screen
				hooks[hand] = absf(origin.y-0.5) <= 0.16 and ((hand == 0 and origin.x <= 0.12 and motion.x > 0.20) or (hand == 1 and origin.x >= 0.88 and motion.x < -0.20))
				uppercuts[hand] = motion.y < -0.12 and origin.y > 0.55 and not hooks[hand]
				body_shot[hand] = motion.y > 0.12 and not hooks[hand]
				landed[hand] = false
				stamina = maxf(0.0, stamina - (12.0 if hooks[hand] else 8.0))
				strike[hand] = 0.0
				if hand == 0:
					recent_hands.x += 1.0
				else:
					recent_hands.y += 1.0
				haptic(35)

func contact_fraction(start: Vector3, finish: Vector3, center: Vector3, radius: float) -> float:
	var offset := start-center
	var motion := finish-start
	var c := offset.length_squared()-radius*radius
	if c <= 0.0:
		return 0.0
	var a := motion.length_squared()
	if a < 0.0000001:
		return INF
	var b := offset.dot(motion)
	var discriminant := b*b-a*c
	if discriminant < 0.0:
		return INF
	var t := (-b-sqrt(discriminant))/a
	return t if t >= 0.0 and t <= 1.0 else INF

func segment_hits(start: Vector3, finish: Vector3, center: Vector3, radius: float) -> bool:
	var closest := Geometry3D.get_closest_point_to_segment(center,start,finish)
	return closest.distance_squared_to(center) <= radius*radius

var blocked_contact: float = -1.0

func register_hit(hand: int, start: Vector3, finish: Vector3) -> bool:
	blocked_contact = -1.0
	if not is_instance_valid(boxer) or knocked_down or finished or player_down:
		return false
	var zone := 0
	var head := boxer.to_global(Vector3(0,1.65,0))
	if is_instance_valid(skeleton):
		var head_index := bone_index("Head")
		if head_index >= 0:
			head = skeleton.to_global(skeleton.get_bone_global_pose(head_index).origin)+Vector3(0,0.07,0)
	var head_t := contact_fraction(start,finish,head,0.19)
	var body_t := minf(contact_fraction(start,finish,boxer.to_global(Vector3(0,1.25,0.06))+enemy_evade_offset,0.29),contact_fraction(start,finish,boxer.to_global(Vector3(0,1.02,0.04))+enemy_evade_offset,0.25))
	var block_t := INF
	if not clinch:
		for key in enemy_gloves:
			var glove: Node3D = enemy_gloves[key]
			if is_instance_valid(glove):
				block_t = minf(block_t,contact_fraction(start,finish,glove.to_global(Vector3(0,0,-0.035)),0.14))
	if block_t < INF and block_t <= minf(head_t,body_t):
		blocked_contact = block_t
		play_sound("body",-10.0,start.lerp(finish,block_t))
		haptic(25)
		return true
	if minf(head_t,body_t) == INF:
		return false
	zone = 1 if head_t <= body_t else 2
	var damage := (12.0 if hooks[hand] else (11.0 if uppercuts[hand] else 8.0)) * (0.8 if zone == 2 else 1.0)
	damage *= 0.55 + stamina * 0.0045
	if clinch:
		damage *= 0.65
	health = maxf(0.0, health - damage)
	reaction = 1.0
	crowd_excitement = 1.0
	play_sound("body" if zone == 2 else "hit", -2.0, start.lerp(finish,minf(head_t,body_t)))
	haptic(60)
	if health <= 0.0:
		knocked_down = true
		crowd_excitement = 3.0
		enemy_falls += 1
		down_clock = 0.0
		fall_side = -1.0 if hand == 0 else 1.0
		begin_fall(hand,finish-start)
		moving = false
		if animator != null:
			animator.pause()

	return true

var enemy_evade_time: float = -1.0
var enemy_evade_cooldown: float = 0.0
var enemy_evade_vector: Vector3 = Vector3.ZERO
var enemy_evade_offset: Vector3 = Vector3.ZERO
var observed_strikes: Array[bool] = [false,false]
var enemy_feint: bool = false
var counter_delay: float = -1.0
var recent_hands: Vector2 = Vector2.ZERO
var defensive_bias: float = 0.0
var orbit_direction: float = 1.0
var orbit_timer: float = 0.0
var combo_remaining: int = 0
var combo_recovery: float = 0.0

func update_enemy(delta: float):
	if clinch or finished or player_down or rising or not ai_enabled or not is_instance_valid(boxer) or knocked_down or player_health <= 0.0:
		enemy_velocity = Vector3.ZERO
		stop_gait()
		combo_remaining = 0
		counter_delay = -1.0
		enemy_evade_time = -1.0
		enemy_evade_offset = Vector3.ZERO
		return
	recent_hands = recent_hands.move_toward(Vector2.ZERO,delta*0.18)
	defensive_bias = lerpf(defensive_bias,clampf((recent_hands.x-recent_hands.y)*0.018,-0.09,0.09),minf(delta*3.0,1.0))
	if punch_time < 0.0 and enemy_evade_time < 0.0:
		enemy_energy = minf(100.0, enemy_energy + delta * (8.0 if combo_recovery > 0.0 else 5.0))
		combo_recovery = maxf(0.0,combo_recovery-delta)
	var offset := camera.global_position - boxer.global_position
	offset.y = 0.0
	var distance := offset.length()
	enemy_evade_cooldown = maxf(0.0,enemy_evade_cooldown-delta)
	for i in range(2):
		if strike[i] < 0.0:
			observed_strikes[i] = false
		elif strike[i] >= 0.13 and not observed_strikes[i]:
			observed_strikes[i] = true
			if distance < 1.05 and punch_time < 0.0 and enemy_evade_time < 0.0 and enemy_evade_cooldown <= 0.0 and enemy_energy >= 18.0 and randf() < 0.40:
				var side := -1.0 if i == 0 else 1.0
				enemy_evade_vector = Vector3(side*0.17,-0.035,0)
				if hooks[i]:
					enemy_evade_vector = Vector3(side*0.08,-0.20,0)
				elif uppercuts[i]:
					enemy_evade_vector = Vector3(0,0,-0.16)
				enemy_evade_time = 0.0
				enemy_evade_cooldown = 0.95
				enemy_energy -= 6.0
				combo_remaining = 0
				counter_delay = -1.0
	if enemy_evade_time >= 0.0:
		enemy_evade_time += delta
		enemy_evade_offset = enemy_evade_vector*sin(PI*clampf(enemy_evade_time/0.46,0.0,1.0))
		enemy_velocity = Vector3.ZERO
		stop_gait()
		guard = true
		if enemy_evade_time >= 0.46:
			enemy_evade_time = -1.0
			enemy_evade_offset = Vector3.ZERO
		return
	if punch_time >= 0.0:
		enemy_velocity = Vector3.ZERO
		stop_gait()
		if not enemy_hit:
			enemy_hit = enemy_contact()
		return
	if moving:
		return
	if counter_delay >= 0.0:
		counter_delay -= delta
		if counter_delay <= 0.0:
			counter_delay = -1.0
			if distance < 0.95 and enemy_energy >= 18.0 and combo_recovery <= 0.0 and combo_remaining == 0:
				enemy_energy -= 12.0
				test_punch()
				ai_wait = 0.9
				combo_recovery = 0.45
				return
	var desired := Vector3.ZERO
	if enemy_energy < 22.0 or combo_recovery > 0.0:
		if distance < 1.05:
			desired = -offset.normalized()*0.45
	elif distance > 0.76:
		desired = offset.normalized() * minf(0.85, (distance - 0.76) * 3.0)
	elif distance < 0.58:
		desired = -offset.normalized() * 0.65
	# Tangential footwork around the opponent, with ring-boundary steering.
	orbit_timer -= delta
	if orbit_timer <= 0.0:
		orbit_timer = randf_range(1.4,3.2)
		if randf() < 0.65:
			orbit_direction = -orbit_direction
	var tangent := Vector3(-offset.z,0,offset.x).normalized()
	var player_edge := maxf(absf(camera.global_position.x),absf(camera.global_position.z))
	if distance > 0.55 and distance < 1.45 and combo_remaining == 0:
		var orbit_speed := 0.32 if combo_recovery <= 0.0 else 0.45
		if player_edge > 1.95 and enemy_energy > 40.0 and combo_recovery <= 0.0:
			orbit_speed = 0.18
			desired += offset.normalized()*0.10
		desired += tangent*orbit_direction*orbit_speed
	var edge := maxf(absf(boxer.position.x),absf(boxer.position.z))
	if edge > 1.95:
		var inward := Vector3(-boxer.position.x,0,-boxer.position.z).normalized()
		var escape := tangent if tangent.dot(inward) > 0.0 else -tangent
		desired += escape*0.55+inward*0.35
		if tangent.dot(inward)*orbit_direction < 0.0:
			orbit_direction = -orbit_direction
	desired = desired.limit_length(0.90)
	if distance < 0.48:
		desired = -offset.normalized()*0.70
	enemy_velocity = enemy_velocity.move_toward(desired, delta * 3.5)
	boxer.position += enemy_velocity * delta
	if distance > 0.01:
		boxer.rotation.y = lerp_angle(boxer.rotation.y, atan2(offset.x,offset.z) + 0.18 * opponent_stance, minf(delta * 6.0,1.0))
	update_gait(desired.dot(offset) < 0.0)
	boxer.position.x = clampf(boxer.position.x,-2.5,2.5)
	boxer.position.z = clampf(boxer.position.z,-2.5,2.5)
	ai_wait -= delta
	if combo_recovery > 0.0:
		guard = true
		return
	if ai_wait <= 0.0:
		if combo_remaining > 0:
			if distance < 1.05 and enemy_energy >= 12.0:
				enemy_energy -= 12.0
				combo_remaining -= 1
				test_punch()
				ai_wait = 0.72
				if combo_remaining == 0:
					combo_recovery = randf_range(1.0,1.8)
			else:
				combo_remaining = 0
				combo_recovery = 0.9
			return
		ai_wait = randf_range(0.75,1.65)
		guard = true
		if distance < 1.05 and enemy_energy >= 24.0 and randf() < 0.75:
			if enemy_energy >= 40.0 and randf() < 0.18:
				enemy_energy -= 4.0
				test_punch()
				enemy_feint = true
				ai_wait = 0.20
				return
			var count := 1
			if enemy_energy >= 65.0:
				count = randi_range(2,3)
			elif enemy_energy >= 40.0:
				count = randi_range(1,2)
			combo_remaining = count-1
			enemy_energy -= 12.0
			test_punch()
			ai_wait = 0.72
			if combo_remaining == 0:
				combo_recovery = randf_range(0.8,1.4)

func update_down(delta: float):
	if finished:
		return
	if not player_down and not knocked_down:
		return
	down_clock += delta
	if player_down:
		read_breath(delta)
		camera.position.y = lerpf(camera.position.y,0.38,minf(delta * 4.0,1.0))
		camera.rotation.z = lerpf(camera.rotation.z,0.65,minf(delta * 4.0,1.0))
		if recovery >= 18 and down_clock >= 2.0 and player_falls < 3 and down_clock < 10.0:
			player_down = false
			player_health = 35.0
			gravity_ready = false
			gesture_armed = false
			filtered_tilt = Vector3.ZERO
			rising = true
			touches.clear()
			ai_wait = 2.0
		elif down_clock >= 10.0:
			finished = true
			result_text = "ПОРАЖЕНИЕ — KO"
	elif knocked_down:
		if enemy_falls < 3 and down_clock >= 7.0 and enemy_energy > 20.0:
			end_fall()
			foot_locks.clear()
			foot_swinging.clear()
			foot_ground_heights.clear()
			knocked_down = false
			health = 30.0
			ai_wait = 2.0
		elif down_clock >= 10.0:
			finished = true
			result_text = "ПОБЕДА — KO"

func enable_microphone():
	if mic_requested:
		return
	if OS.get_name() == "Android" and not OS.get_granted_permissions().has("android.permission.RECORD_AUDIO"):
		OS.request_permissions()
		return
	mic_requested = true
	AudioServer.add_bus()
	var bus := AudioServer.bus_count - 1
	mic_bus_index = bus
	AudioServer.set_bus_name(bus,"BreathInput")
	mic_capture = AudioEffectCapture.new()
	AudioServer.add_bus_effect(bus,mic_capture)
	AudioServer.set_bus_volume_db(bus,-80.0)
	mic_player = AudioStreamPlayer.new()
	mic_player.stream = AudioStreamMicrophone.new()
	mic_player.bus = "BreathInput"
	add_child(mic_player)
	mic_capture.clear_buffer()
	mic_player.play()
func read_breath(delta: float):
	if mic_capture == null:
		return
	var count := mic_capture.get_frames_available()
	if count <= 0:
		return
	var frames := mic_capture.get_buffer(count)
	var power := 0.0
	for frame in frames:
		power += (frame.x * frame.x + frame.y * frame.y) * 0.5
	var rms := sqrt(power / float(count))
	var audio_seconds := float(frames.size())/maxf(AudioServer.get_mix_rate(),1.0)
	if rms > 0.045:
		breath_hold += minf(audio_seconds,0.10)
	else:
		breath_hold = 0.0
	if breath_hold >= 0.20:
		breath_progress += minf(audio_seconds,0.10) * 6.0
		while breath_progress >= 1.0:
			recovery += 1
			breath_progress -= 1.0
func _exit_tree():
	var acoustic_bus := AudioServer.get_bus_index("RingAcoustics")
	if acoustic_bus >= 0:
		AudioServer.remove_bus(acoustic_bus)
	if is_instance_valid(mic_player):
		mic_player.stop()
	if mic_bus_index >= 0 and mic_bus_index < AudioServer.bus_count and AudioServer.get_bus_name(mic_bus_index) == "BreathInput":
		AudioServer.remove_bus(mic_bus_index)
		mic_bus_index = -1

var gait_phase: float = 0.0
var gait_blend: float = 0.0
var gait_direction: float = 1.0

func update_gait(backward: bool):
	gait_direction = -1.0 if backward else 1.0
	gait_active = enemy_velocity.length() > 0.045

func stop_gait():
	gait_active = false

var foot_locks: Dictionary = {}
var foot_origins: Dictionary = {}
var foot_destinations: Dictionary = {}
var foot_swinging: Dictionary = {}

func pose_body_bone(index: int, yaw: float, lean: float, roll: float):
	if index < 0:
		return
	skeleton.reset_bone_pose(index)
	var rest := skeleton.get_bone_pose_rotation(index)
	var global_basis := skeleton.get_bone_global_pose(index).basis.orthonormalized()
	var world_basis := skeleton.global_transform.basis.orthonormalized()*global_basis
	var body_basis := boxer.global_transform.basis.orthonormalized()
	var local_axis := world_basis.inverse()*body_basis
	var turn := Quaternion(local_axis*Vector3.UP,yaw)
	var pitch := Quaternion(local_axis*Vector3.RIGHT,lean)
	var tilt := Quaternion(local_axis*Vector3.FORWARD,roll)
	skeleton.set_bone_pose_rotation(index,(rest*turn*pitch*tilt).normalized())
	skeleton.force_update_bone_child_transform(index)

func update_body_weight():
	if not is_instance_valid(skeleton) or knocked_down:
		return
	var drive := 0.0
	var hip_drive := 0.0
	var shoulder_drive := 0.0
	var rear := punch_side != opponent_stance
	if punch_time >= 0.0:
		hip_drive = sin(PI*clampf(punch_time/0.50,0.0,1.0))
		drive = sin(PI*clampf((punch_time-0.045)/0.50,0.0,1.0))
		shoulder_drive = sin(PI*clampf((punch_time-0.085)/0.48,0.0,1.0))
		if enemy_feint:
			hip_drive *= 0.35
			drive *= 0.35
			shoulder_drive *= 0.35
	var amplitude := 0.48 if enemy_punch_kind == 1 else (0.34 if rear else 0.14)
	var twist := float(punch_side)*amplitude
	var weight_shift := float(punch_side)*hip_drive*(-0.045 if rear else 0.018)
	var vertical_drive := 0.035*drive if enemy_punch_kind == 2 else -0.012*hip_drive
	var forward_drive := hip_drive*(0.055 if rear else 0.025)
	var sway := sin(gait_phase)*gait_blend
	var hips := bone_index("Hips")
	if hips >= 0:
		skeleton.reset_bone_pose(hips)
		var base := skeleton.get_bone_pose_position(hips)
		var shift := boxer.global_transform.basis.orthonormalized()*(Vector3(sway*0.025+weight_shift,-0.025-absf(sway)*0.008+vertical_drive,forward_drive)+enemy_evade_offset)
		var parent := skeleton.get_bone_parent(hips)
		var local_shift := skeleton.global_transform.basis.inverse()*shift
		if parent >= 0:
			local_shift = skeleton.get_bone_global_pose(parent).basis.inverse()*local_shift
		pose_body_bone(hips,twist*hip_drive*0.45,0.025,sway*0.025)
		skeleton.set_bone_pose_position(hips,base+local_shift)
		skeleton.force_update_bone_child_transform(hips)
	pose_body_bone(bone_index("Spine"),twist*drive*0.30,drive*0.035+enemy_evade_offset.z*0.7,-sway*0.015+enemy_evade_offset.x*0.7)
	pose_body_bone(bone_index("Spine01"),twist*shoulder_drive*0.25,drive*0.025,0.0)
	for side in ["Left","Right"]:
		var active: bool = (side == "Left" and punch_side == 1) or (side == "Right" and punch_side == -1)
		pose_body_bone(bone_index(str(side)+"Shoulder"),twist*shoulder_drive*0.12 if active else 0.0,0.0,-0.07 if side == "Left" else 0.07)

var step_lead: String = "Left"
var step_lead_locked: bool = false

var foot_ground_heights: Dictionary = {}

func update_boxing_steps(delta: float):
	if not is_instance_valid(skeleton) or knocked_down:
		foot_locks.clear()
		foot_ground_heights.clear()
		foot_swinging.clear()
		step_lead_locked = false
		return
	var speed := enemy_velocity.length() if gait_active else 0.0
	gait_blend = move_toward(gait_blend,clampf(speed/0.55,0.0,1.0),delta*5.0)
	gait_phase = fposmod(gait_phase+maxf(speed,0.18 if gait_blend>0.02 else 0.0)*delta*TAU/0.42,TAU)
	var travel_local := boxer.global_transform.basis.orthonormalized().inverse()*enemy_velocity
	if not step_lead_locked and speed > 0.045:
		if absf(travel_local.x) > absf(travel_local.z):
			step_lead = "Left" if travel_local.x > 0.0 else "Right"
		else:
			step_lead = "Left" if travel_local.z*float(opponent_stance) > 0.0 else "Right"
		gait_phase = 0.0
		step_lead_locked = true
	if speed < 0.045 and gait_blend < 0.02:
		step_lead_locked = false
	for side in ["Left","Right"]:
		var key: String = str(side)
		var thigh := bone_index(key+"UpLeg")
		var shin := bone_index(key+"Leg")
		var foot := bone_index(key+"Foot")
		if thigh < 0 or shin < 0 or foot < 0:
			continue
		skeleton.reset_bone_pose(thigh)
		skeleton.reset_bone_pose(shin)
		skeleton.reset_bone_pose(foot)
		skeleton.force_update_all_bone_transforms()
		var lateral := 1.0 if key == "Left" else -1.0
		var hip := skeleton.to_global(skeleton.get_bone_global_pose(thigh).origin)
		var knee := skeleton.to_global(skeleton.get_bone_global_pose(shin).origin)
		var ankle := skeleton.to_global(skeleton.get_bone_global_pose(foot).origin)
		var basis := boxer.global_transform.basis.orthonormalized()
		var foot_basis := skeleton.get_bone_global_pose(foot).basis.orthonormalized()
		var neutral_foot := ankle+basis*Vector3(lateral*0.035,0.0,lateral*float(opponent_stance)*0.075)
		if not foot_ground_heights.has(key):
			foot_ground_heights[key] = ankle.y-enemy_evade_offset.y+0.025
		neutral_foot.y = float(foot_ground_heights[key])
		var cycle := fposmod(gait_phase/TAU+(0.0 if key == step_lead else 0.5),1.0)
		var swinging := cycle < 0.42 and gait_blend > 0.02
		if not foot_locks.has(key):
			foot_locks[key] = neutral_foot
		var target: Vector3 = foot_locks[key]
		if swinging:
			if not foot_swinging.get(key,false):
				foot_origins[key] = target
				var destination_local := boxer.to_local(neutral_foot+enemy_velocity*0.20)
				var other_key := "Right" if key == "Left" else "Left"
				if foot_locks.has(other_key):
					var other_world: Vector3 = foot_locks[other_key]
					var other_local := boxer.to_local(other_world)
					destination_local.x = maxf(destination_local.x,other_local.x+0.14) if lateral > 0.0 else minf(destination_local.x,other_local.x-0.14)
				var destination_world := boxer.to_global(destination_local)
				destination_world.y = neutral_foot.y
				foot_destinations[key] = destination_world
			var origin: Vector3 = foot_origins[key]
			var destination: Vector3 = foot_destinations[key]
			var t := clampf(cycle/0.42,0.0,1.0)
			target = origin.lerp(destination,smoothstep(0.0,1.0,t))
			target.y += sin(t*PI)*0.045*gait_blend
			foot_locks[key] = target
		elif foot_swinging.get(key,false):
			target = foot_destinations[key]
			foot_locks[key] = target

		foot_swinging[key] = swinging
		var upper := hip.distance_to(knee)
		var lower := knee.distance_to(ankle)
		var axis := target-hip
		var distance := clampf(axis.length(),absf(upper-lower)+0.001,maxf(absf(upper-lower)+0.002,upper+lower-0.002))
		if axis.length_squared() < 0.000001 or upper < 0.001 or lower < 0.001:
			continue
		var direction := axis.normalized()
		var along := (upper*upper-lower*lower+distance*distance)/(2.0*distance)
		var bend := basis*Vector3(lateral*0.12,0,1)
		bend = (bend-direction*bend.dot(direction)).normalized()
		var knee_target := hip+direction*along+bend*sqrt(maxf(0.0,upper*upper-along*along))
		aim_bone(thigh,shin,knee_target)
		aim_bone(shin,foot,hip+direction*distance)
		var parent := skeleton.get_bone_parent(foot)
		if parent >= 0:
			var parent_basis := skeleton.get_bone_global_pose(parent).basis.orthonormalized()
			skeleton.set_bone_pose_rotation(foot,(parent_basis.inverse()*foot_basis).get_rotation_quaternion())
			skeleton.force_update_bone_child_transform(foot)

func toggle_clinch():
	if clinch:
		end_clinch()
		return
	if finished or player_down or knocked_down or rising or clinch_cooldown > 0.0 or not is_instance_valid(boxer):
		return
	var offset := boxer.global_position - camera.global_position
	offset.y = 0.0
	if offset.length() > 0.95:
		return
	clinch = true
	clinch_time = 0.0
	punch_time = -1.0
	strike = [-1.0,-1.0]
	touches.clear()
	moving = false
	enemy_velocity = Vector3.ZERO
	player_velocity = Vector3.ZERO
	dash_velocity = Vector3.ZERO
	dodge_time = -1.0
	gesture_armed = false
	gravity_ready = false
	touch_move = Vector2.ZERO
	touch_pending = Vector2.ZERO
	move_finger = -1
	combo_remaining = 0
	counter_delay = -1.0
	enemy_evade_time = -1.0
	enemy_evade_offset = Vector3.ZERO
	stop_gait()
	if animator != null:
		animator.pause()
	play_sound("shuffle", -8.0, boxer.global_position)
	haptic(45)
func update_clinch(delta: float):
	clinch_cooldown = maxf(0.0,clinch_cooldown - delta)
	if not clinch:
		return
	if finished or player_down or knocked_down or not is_instance_valid(boxer):
		end_clinch()
		return
	clinch_time += delta
	stamina = minf(100.0,stamina + delta * 5.0)
	enemy_energy = minf(100.0,enemy_energy + delta * 4.0)
	var offset := boxer.global_position - camera.global_position
	offset.y = 0.0
	if offset.length() > 0.01:
		var target := camera.global_position + offset.normalized() * 0.65
		target.x = clampf(target.x,-2.5,2.5)
		target.z = clampf(target.z,-2.5,2.5)
		target.y = boxer.global_position.y
		boxer.global_position = boxer.global_position.lerp(target,minf(delta * 6.0,1.0))
	boxer.rotation.z = sin(clinch_time*5.0)*0.045
	apply_guard()
	if clinch_time >= 3.0:
		end_clinch()
func end_clinch():
	clinch = false
	clinch_cooldown = 5.0
	ai_wait = 1.0
	touches.clear()

func handle_clinch_gesture(event: InputEvent) -> bool:
	var size := get_viewport().get_visible_rect().size
	var p: Vector2 = event.position / size
	var idx: int = event.index
	if event is InputEventScreenTouch:
		if not event.pressed:
			var consumed := consumed_touches.has(idx)
			consumed_touches.erase(idx)
			edge_touches.erase(idx)
			if consumed:
				touches.erase(idx)
			return consumed
		consumed_touches.erase(idx)
		if finished or player_down or knocked_down or rising:
			return false
		if absf(p.y - 0.5) <= 0.16 and (p.x <= 0.12 or p.x >= 0.88):
			edge_touches[idx] = {"start":p,"current":p,"time":Time.get_ticks_msec(),"side":-1 if p.x < 0.5 else 1}
			return false
	elif event is InputEventScreenDrag and edge_touches.has(idx):
		edge_touches[idx]["current"] = p
		for other in edge_touches.keys():
			if other == idx:
				continue
			var a: Dictionary = edge_touches[idx]
			var b: Dictionary = edge_touches[other]
			if a.side == b.side or absi(int(a.time)-int(b.time)) > 250:
				continue
			if Time.get_ticks_msec() - mini(int(a.time),int(b.time)) > 1100:
				continue
			var ap: Vector2 = a.current
			var bp: Vector2 = b.current
			if absf(ap.x-0.5) <= 0.18 and absf(bp.x-0.5) <= 0.18 and absf(ap.y-0.5) <= 0.22 and absf(bp.y-0.5) <= 0.22:
				consumed_touches[idx] = true
				consumed_touches[other] = true
				edge_touches.clear()
				toggle_clinch()
				break
		return true
	return consumed_touches.has(idx)

var fall_direction: Vector3 = Vector3.BACK

func begin_fall(hand: int, impact_motion: Vector3 = Vector3.ZERO):
	if is_instance_valid(fall_body):
		return
	stop_gait()
	punch_time = -1.0
	enemy_velocity = Vector3.ZERO
	limp_time = 0.0
	limp_pose.clear()
	if is_instance_valid(skeleton):
		for i in range(skeleton.get_bone_count()):
			limp_pose[i] = skeleton.get_bone_pose_rotation(i)
	fall_origin = boxer.global_position
	fall_body = RigidBody3D.new()
	fall_body.mass = 78.0
	fall_body.continuous_cd = true
	fall_body.linear_damp = 1.1
	fall_body.angular_damp = 1.6
	var collider := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.27
	shape.height = 1.75
	collider.shape = shape
	fall_body.add_child(collider)
	add_child(fall_body)
	fall_body.global_position = fall_origin + Vector3.UP * (0.9 - standing_y)
	boxer.reparent(fall_body,true)
	var direction := fall_origin - camera.global_position
	direction.y = 0.0
	direction = direction.normalized()
	var horizontal := Vector3(impact_motion.x,0,impact_motion.z)
	if horizontal.length_squared() > 0.000001:
		direction = (direction*0.25+horizontal.normalized()*0.75).normalized()
	elif hooks[hand]:
		direction = (direction * 0.35 + camera.global_transform.basis.x * (1.0 if hand == 0 else -1.0)).normalized()
	if direction.length_squared() < 0.000001:
		direction = Vector3.FORWARD
	fall_body.freeze = true
	fall_direction = direction
	play_sound("body", -3.0, fall_origin)
	fall_body.rotation = Vector3.ZERO
func end_fall():
	if not is_instance_valid(fall_body):
		return
	var p := fall_body.global_position
	boxer.reparent(self,true)
	boxer.position = Vector3(clampf(p.x,-2.5,2.5),standing_y,clampf(p.z,-2.5,2.5))
	boxer.rotation = Vector3(0,0.18 * opponent_stance,0)
	fall_body.queue_free()
	fall_body = null
	limp_pose.clear()

func update_limp_pose(delta: float):
	if not knocked_down or not is_instance_valid(skeleton) or not is_instance_valid(fall_body):
		return
	limp_time += delta
	var progress := smoothstep(0.0,0.75,limp_time)
	var can_rise := enemy_falls < 3 and enemy_energy > 20.0
	var sit := smoothstep(4.5,5.5,down_clock) if can_rise else 0.0
	var push := smoothstep(5.5,6.3,down_clock) if can_rise else 0.0
	var stand := smoothstep(6.3,7.0,down_clock) if can_rise else 0.0
	var recovery_progress := sit*0.65+push*0.25+stand*0.10
	var tilt := progress*(1.0-recovery_progress)
	var p := fall_origin+fall_direction*0.35*progress
	fall_body.global_position = Vector3(clampf(p.x,-2.1,2.1),standing_y+lerpf(0.9,0.32,tilt),clampf(p.z,-2.1,2.1))
	fall_body.global_basis = Basis(Quaternion(Vector3.UP.cross(fall_direction).normalized(),tilt*PI/2.0))
	var blend := minf(limp_time * 2.5,1.0)
	var swing := sin(limp_time * 8.0) * exp(-limp_time * 2.0)
	for i in limp_pose.keys():
		var bone_name := skeleton.get_bone_name(i).to_lower()
		var angle := 0.0
		if "forearm" in bone_name:
			angle = 0.45 + swing * 0.4
		elif "arm" in bone_name and not "forearm" in bone_name:
			angle = -0.35 + swing * 0.5
		elif "leg" in bone_name:
			angle = 0.25 + swing * 0.3
		elif "head" in bone_name:
			angle = swing * 0.35
		else:
			continue
		var initial: Quaternion = limp_pose[i]
		var rest := skeleton.get_bone_rest(i).basis.get_rotation_quaternion()
		var target := rest * Quaternion(Vector3.RIGHT,angle)
		skeleton.set_bone_pose_rotation(i,initial.slerp(target,blend))
	if sit > 0.0:
		var crouch := sit*(1.0-stand)
		for side in ["Left","Right"]:
			var sign_side := 1.0 if side == "Left" else -1.0
			var thigh := bone_index(side+"UpLeg")
			var shin := bone_index(side+"Leg")
			var foot := bone_index(side+"Foot")
			var arm := bone_index(side+"Arm")
			var fore := bone_index(side+"ForeArm")
			var hand := bone_index(side+"Hand")
			var base := fall_origin+fall_direction*0.35
			aim_bone(thigh,shin,base+Vector3(sign_side*0.18,0.36,0.24))
			aim_bone(shin,foot,base+Vector3(sign_side*0.18,0.06,0.32))
			if stand < 0.8:
				aim_bone(arm,fore,base+Vector3(sign_side*0.32,0.28+push*0.15,-0.12))
				aim_bone(fore,hand,base+Vector3(sign_side*0.34,0.06+stand*0.9,-0.12))
		fall_body.global_position.y = standing_y+lerpf(0.32,0.9,stand)+0.08*crouch

func init_sounds():
	for kind in ["hit","body","shuffle","breath","step"]:
		var duration := 0.13 if kind == "step" else 0.16 if kind == "hit" else (0.25 if kind == "body" else (0.19 if kind == "shuffle" else 0.65))
		var count := int(duration * 22050.0)
		var data := PackedByteArray()
		data.resize(count * 2)
		var filtered := 0.0
		for i in range(count):
			var t := float(i) / 22050.0
			var noise := randf_range(-1.0,1.0)
			filtered = lerpf(filtered,noise,0.12 if kind == "body" else 0.35)
			var envelope := exp(-t * 22.0)
			var sample := 0.0
			match kind:
				"hit": sample = (noise * 0.45 + sin(TAU * 110.0 * t) * 0.55) * envelope
				"body": sample = (filtered * 0.6 + sin(TAU * 65.0 * t) * 0.4) * envelope
				"shuffle": sample = filtered * sin(PI * t / duration) * 0.55
				"step": sample = (filtered*0.55+sin(TAU*85.0*t)*0.45)*exp(-t*32.0)
				"breath": sample = filtered * pow(sin(PI * t / duration),2.0) * 0.4
			data.encode_s16(i * 2,int(clampf(sample,-1.0,1.0) * 28000.0))
		var stream := AudioStreamWAV.new()
		stream.format = AudioStreamWAV.FORMAT_16_BITS
		stream.mix_rate = 22050
		stream.data = data
		sound_bank[kind] = stream
var crowd_audio: Array[AudioStreamPlayer3D] = []
var enemy_breath_clock: float = 0.0
var enemy_step_clock: float = 0.0
var sound_pool: Array[AudioStreamPlayer3D] = []
var sound_priorities: Array[int] = []

var arena_audio_bus: int = -1

func create_sound_pool():
	AudioServer.add_bus()
	arena_audio_bus = AudioServer.bus_count-1
	AudioServer.set_bus_name(arena_audio_bus,"RingAcoustics")
	var reverb := AudioEffectReverb.new()
	reverb.room_size = 0.45
	reverb.damping = 0.65
	reverb.wet = 0.12
	reverb.dry = 0.95
	AudioServer.add_bus_effect(arena_audio_bus,reverb)
	for i in range(16):
		var source := AudioStreamPlayer3D.new()
		source.max_distance = 12.0
		source.unit_size = 2.0
		source.bus = "RingAcoustics"
		add_child(source)
		sound_pool.append(source)
		sound_priorities.append(0)

func play_sound(kind: String, volume: float, location: Vector3):
	if not sound_bank.has(kind):
		return
	var priority := 2 if kind == "hit" or kind == "body" else 1
	var slot := -1
	for i in range(sound_pool.size()):
		if not sound_pool[i].playing:
			slot = i
			break
	if slot < 0:
		for i in range(sound_pool.size()):
			if sound_priorities[i] < priority:
				slot = i
				break
	if slot < 0:
		return
	var source := sound_pool[slot]
	source.stop()
	source.stream = sound_bank[kind]
	source.volume_db = volume
	source.pitch_scale = randf_range(0.9,1.1)
	source.global_position = location
	sound_priorities[slot] = priority
	source.play()

var audio_positions_ready: bool = false
var audio_player_last: Vector3
var audio_enemy_last: Vector3
var audio_player_stride: float = 0.0
var audio_enemy_stride: float = 0.0
var personal_breath: AudioStreamPlayer

func update_sounds(delta: float):
	for source in crowd_audio:
		source.volume_db = lerpf(source.volume_db,-20.0+minf(crowd_excitement,2.0)*4.0,minf(delta*3.0,1.0))
	if finished or not is_instance_valid(boxer):
		audio_positions_ready = false
		return
	var p := camera.global_position
	var e := boxer.global_position
	if not audio_positions_ready:
		audio_player_last = p
		audio_enemy_last = e
		audio_positions_ready = true
	var pd := Vector2(p.x-audio_player_last.x,p.z-audio_player_last.z).length()
	var ed := Vector2(e.x-audio_enemy_last.x,e.z-audio_enemy_last.z).length()
	audio_player_last = p
	audio_enemy_last = e
	if not player_down and not rising and not clinch and player_velocity.length() > 0.10 and dodge_time < 0.0:
		audio_player_stride += pd
		if audio_player_stride >= 0.24:
			audio_player_stride = 0.0
			play_sound("step" if player_velocity.length() > 0.35 else "shuffle",-9.0,p-Vector3.UP*1.5)
	else:
		audio_player_stride = 0.0
	if not knocked_down and not clinch and enemy_velocity.length() > 0.10:
		audio_enemy_stride += ed
		if audio_enemy_stride >= 0.24:
			audio_enemy_stride = 0.0
			play_sound("step" if enemy_velocity.length() > 0.35 else "shuffle",-12.0,e)
	else:
		audio_enemy_stride = 0.0
	enemy_breath_clock -= delta
	breath_clock -= delta
	if not knocked_down and enemy_breath_clock <= 0.0:
		enemy_breath_clock = lerpf(1.0,3.2,clampf(enemy_energy/100.0,0.0,1.0))
		play_sound("breath",lerpf(-5.0,-15.0,clampf(enemy_energy/100.0,0.0,1.0)),e+Vector3.UP*1.6)
	if breath_clock <= 0.0:
		breath_clock = lerpf(0.9,3.0,stamina/100.0)
		if not is_instance_valid(personal_breath):
			personal_breath = AudioStreamPlayer.new()
			personal_breath.stream = sound_bank["breath"]
			add_child(personal_breath)
		personal_breath.volume_db = lerpf(-4.0,-14.0,stamina/100.0)
		personal_breath.pitch_scale = randf_range(0.88,1.08)
		personal_breath.play()

func create_crowd():
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.12
	head_mesh.height = 0.24
	head_mesh.radial_segments = 8
	head_mesh.rings = 4
	var torso_mesh := CapsuleMesh.new()
	torso_mesh.radius = 0.19
	torso_mesh.height = 0.65
	torso_mesh.radial_segments = 8
	torso_mesh.rings = 4
	var arm_mesh := CapsuleMesh.new()
	arm_mesh.radius = 0.055
	arm_mesh.height = 0.48
	arm_mesh.radial_segments = 6
	arm_mesh.rings = 3
	var leg_mesh := CapsuleMesh.new()
	leg_mesh.radius = 0.085
	leg_mesh.height = 0.70
	leg_mesh.radial_segments = 6
	leg_mesh.rings = 3
	var hair_mesh := SphereMesh.new()
	hair_mesh.radius = 0.123
	hair_mesh.height = 0.14
	hair_mesh.radial_segments = 8
	hair_mesh.rings = 3
	var materials: Array[StandardMaterial3D] = []
	for shade in [0.12,0.19,0.26,0.34,0.42]:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(shade,shade,shade)
		materials.append(mat)
	for side in range(4):
		for row in range(1 if graphics_quality == 0 else 2):
			for seat in range(9):
				var person := Node3D.new()
				add_child(person)
				var along := (float(seat)-4.0)*0.72
				var depth := 4.1 + float(row)*0.85
				person.position = Vector3(along, float(row)*0.42, depth).rotated(Vector3.UP,float(side)*PI/2.0)
				person.rotation.y = float(side)*PI/2.0 + PI
				var height := randf_range(0.87,1.12)
				person.scale = Vector3(randf_range(0.82,1.18),height,randf_range(0.90,1.12))
				var mat := materials[randi_range(0,materials.size()-1)]
				crowd_part(person,torso_mesh,mat,Vector3(0,0.95,0))
				crowd_part(person,head_mesh,materials[randi_range(2,4)],Vector3(0,1.43,0))
				for hand in [-1,1]:
					var pivot := Node3D.new()
					person.add_child(pivot)
					pivot.position = Vector3(float(hand)*0.22,1.19,0)
					crowd_part(pivot,arm_mesh,mat,Vector3(0,-0.2,0))
				for leg in [-1,1]:
					crowd_part(person,leg_mesh,materials[randi_range(0,2)],Vector3(float(leg)*0.10,0.35,0))
				if randf() < 0.75:
					crowd_part(person,hair_mesh,materials[randi_range(0,1)],Vector3(0,1.49,0))
				person.set_meta("reaction",randf_range(0.35,1.0))
				person.set_meta("gesture",randi_range(0,2))
				person.set_meta("phase",randf_range(0.0,TAU))
				person.set_meta("base_y",person.position.y)
				crowd.append(person)
func crowd_part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3):
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = mat
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	part.position = pos
func update_crowd(delta: float):
	crowd_clock += delta
	crowd_excitement = move_toward(crowd_excitement,0.0,delta*0.65)
	crowd_tick += delta
	if crowd_tick < (0.066 if graphics_quality == 0 else 0.033):
		return
	crowd_tick = 0.0
	for person in crowd:
		var phase: float = person.get_meta("phase")
		var base: float = person.get_meta("base_y")
		var wave := sin(crowd_clock*2.1+phase)
		var reaction: float = person.get_meta("reaction")
		var gesture: int = person.get_meta("gesture")
		var excitement := minf(crowd_excitement,2.0)*reaction
		person.rotation.z = wave*0.035
		person.position.y = base + absf(wave)*0.025 + maxf(0.0,sin(crowd_clock*5.0+phase))*crowd_excitement*0.035
		for i in range(2,4):
			var arm := person.get_child(i) as Node3D
			arm.rotation.x = -0.15 - excitement*(0.65+0.25*wave)
			arm.rotation.z = (1.0 if i == 2 else -1.0)*(0.12+excitement*(0.22 if gesture == 0 else 0.08))
			if gesture == 1 and i == 3:
				arm.rotation.x *= 0.35
			elif gesture == 2:
				arm.rotation.x -= excitement*0.25*sin(crowd_clock*6.0+phase+float(i))

	update_crowd_batches()

func glove_model(tint: Color, side: float) -> Node3D:
	var root := Node3D.new()
	var model := preload("res://boxing-glove.glb").instantiate() as Node3D
	root.add_child(model)
	model.rotation.x = -PI/2.0
	model.scale = Vector3(-side*0.115,0.115,0.115)
	model.rotation.y = 0.0
	model.position.z = -0.025
	tint_glove(model,tint)
	return root

func tint_glove(node: Node, tint: Color):
	if node is MeshInstance3D:
		var mesh_node := node as MeshInstance3D
		for i in range(mesh_node.mesh.get_surface_count()):
			var original := mesh_node.mesh.surface_get_material(i) as StandardMaterial3D
			var mat := original.duplicate() as StandardMaterial3D if original != null else StandardMaterial3D.new()
			mat.albedo_texture = null
			mat.albedo_color = tint
			mat.metallic = 0.0
			mat.roughness = 0.65
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mesh_node.set_surface_override_material(i,mat)
	for child in node.get_children():
		tint_glove(child,tint)

func glove_lobe(parent: Node3D,pos: Vector3,radii: Vector3,mat: Material):
	var part := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 20
	mesh.rings = 12
	part.mesh = mesh
	part.material_override = mat
	parent.add_child(part)
	part.position = pos
	part.scale = radii
func position_forearm(arm: MeshInstance3D, elbow: Vector3, wrist: Vector3, roll_axis: Vector3 = Vector3.ZERO):
	var axis := wrist-elbow
	if axis.length_squared() < 0.000001:
		return
	arm.position = elbow
	var y := axis.normalized()
	var x := roll_axis-y*roll_axis.dot(y)
	if x.length_squared() > 0.000001:
		x = x.normalized()
		arm.basis = Basis(x,y,x.cross(y).normalized())
	else:
		arm.quaternion = Quaternion(Vector3.UP,y)
	arm.scale = Vector3(1,axis.length()/0.29,1)

func anatomical_forearm() -> ArrayMesh:
	var rings: Array[Vector3] = [Vector3(-0.012,0.038,0.040),Vector3(0.0,0.043,0.043),Vector3(0.035,0.050,0.047),Vector3(0.075,0.052,0.045),Vector3(0.12,0.047,0.040),Vector3(0.19,0.038,0.032),Vector3(0.25,0.030,0.026),Vector3(0.29,0.029,0.025),Vector3(0.31,0.028,0.024)]
	return smooth_arm_mesh(rings)

func smooth_arm_mesh(rings: Array[Vector3]) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(0)
	for j in range(rings.size()-1):
		for k in range(24):
			var a := forearm_vertex(rings[j],k)
			var b := forearm_vertex(rings[j],k+1)
			var c := forearm_vertex(rings[j+1],k)
			var d := forearm_vertex(rings[j+1],k+1)
			for vertex in [a,c,b,b,c,d]:
				surface.add_vertex(vertex)
	for end in [0,rings.size()-1]:
		var ring: Vector3 = rings[end]
		for k in range(24):
			var center := Vector3(0,ring.x,0)
			var a := forearm_vertex(ring,k)
			var b := forearm_vertex(ring,k+1)
			for vertex in ([center,a,b] if end == 0 else [center,b,a]):
				surface.add_vertex(vertex)
	surface.index()
	surface.generate_normals()
	return surface.commit()

func forearm_vertex(ring: Vector3, segment: int) -> Vector3:
	var angle := TAU*float(segment)/24.0
	return Vector3(cos(angle)*ring.y,ring.x,sin(angle)*ring.z)

func create_arena_lighting():
	var positions: Array[Vector3] = [Vector3(-2.2,5.0,1.8),Vector3(2.1,4.8,-2.5)]
	for i in range(positions.size()):
		var spot := SpotLight3D.new()
		add_child(spot)
		spot.position = positions[i]
		spot.look_at(Vector3(0,0.65,0),Vector3.UP)
		spot.light_color = Color.WHITE
		spot.light_energy = 5.8 if i == 0 else 4.2
		spot.spot_range = 12.0
		spot.spot_angle = 38.0
		spot.spot_angle_attenuation = 1.15
		spot.shadow_enabled = i == 0 and graphics_quality > 0
		spot.shadow_bias = 0.08
		spot.shadow_normal_bias = 0.5
		var housing := MeshInstance3D.new()
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = 0.21
		cylinder.bottom_radius = 0.30
		cylinder.height = 0.32
		housing.mesh = cylinder
		var dark := StandardMaterial3D.new()
		dark.albedo_color = Color("#181818")
		housing.material_override = dark
		add_child(housing)
		housing.position = positions[i] + Vector3.UP*0.18
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-35,145,0)
	fill.light_energy = 0.26
	add_child(fill)
func create_arena_shell():
	create_club_details()
	box(Vector3(0,-0.36,0),Vector3(15,0.3,15),Color("#171717"))
	box(Vector3(0,3.0,-7.2),Vector3(15,6,0.2),Color("#202020"))
	box(Vector3(0,3.0,7.2),Vector3(15,6,0.2),Color("#202020"))
	for x in [-7.2,7.2]:
		box(Vector3(x,3.0,0),Vector3(0.2,6,15),Color("#202020"))
	for x in [-5.8,5.8]:
		for z in [-5.8,5.8]:
			box(Vector3(x,2.8,z),Vector3(0.35,5.6,0.35),Color("#303030"))
	for z in [-3.6,3.6]:
		box(Vector3(0,5.8,z),Vector3(14,0.25,0.25),Color("#292929"))
	for side in [-1,1]:
		box(Vector3(0,-0.005,2.85*side),Vector3(5.7,0.008,0.025),Color("#999999"))
		box(Vector3(2.85*side,-0.005,0),Vector3(0.025,0.008,5.7),Color("#999999"))

func tilt_axis(value: float) -> float:
	var magnitude := absf(value)
	if magnitude <= 1.0:
		return 0.0
	return signf(value) * clampf((magnitude - 1.0) / 3.5,0.0,1.0)

# Reuse the actual source geometry in the forearm bone's bind space.
func import_player_forearms():
	var meshes := boxer.find_children("*","MeshInstance3D",true,false)
	for node in meshes:
		var source := node as MeshInstance3D
		if source.mesh == null or source.skin == null:
			continue
		for i in range(2):
			var side := "Left" if i == 0 else "Right"
			var bone := bone_index(side+"ForeArm")
			var hand := bone_index(side+"Hand")
			if bone < 0 or hand < 0:
				continue
			var bind := -1
			for j in range(source.skin.get_bind_count()):
				if str(source.skin.get_bind_name(j)) == skeleton.get_bone_name(bone) or source.skin.get_bind_bone(j) == bone:
					bind = j
					break
			if bind < 0:
				continue
			var inverse_bind := source.skin.get_bind_pose(bind)
			var length := skeleton.get_bone_rest(hand).origin.length()
			if length < 0.001:
				continue
			var factor := 0.29/length
			var surface := SurfaceTool.new()
			surface.begin(Mesh.PRIMITIVE_TRIANGLES)
			var count := 0
			for k in range(source.mesh.get_surface_count()):
				var arrays := source.mesh.surface_get_arrays(k)
				var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				if indices.is_empty():
					continue
				for t in range(0,indices.size()-2,3):
					var a := (inverse_bind*vertices[indices[t]])*factor
					var b := (inverse_bind*vertices[indices[t+1]])*factor
					var c := (inverse_bind*vertices[indices[t+2]])*factor
					if not forearm_region(a) or not forearm_region(b) or not forearm_region(c):
						continue
					surface.add_vertex(a)
					surface.add_vertex(b)
					surface.add_vertex(c)
					count += 1
			if count > 100:
				surface.generate_normals()
				var arm := camera.get_node("PlayerForearm"+str(i)) as MeshInstance3D
				arm.mesh = surface.commit()
				print("PLAYER FOREARM source triangles=",count)
		return

func forearm_region(p: Vector3) -> bool:
	return p.y >= -0.015 and p.y <= 0.295 and Vector2(p.x,p.z).length() < 0.105

func upper_arm_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array[Vector3] = [Vector3(-0.035,0.065,0.067),Vector3(0,0.080,0.078),Vector3(0.055,0.074,0.072),Vector3(0.12,0.066,0.069),Vector3(0.19,0.056,0.059),Vector3(0.25,0.046,0.049),Vector3(0.30,0.040,0.043)]
	for j in range(rings.size()-1):
		for k in range(24):
			var a := forearm_vertex(rings[j],k)
			var b := forearm_vertex(rings[j],k+1)
			var c := forearm_vertex(rings[j+1],k)
			var d := forearm_vertex(rings[j+1],k+1)
			for vertex in [a,b,c,b,d,c]:
				surface.add_vertex(vertex)
	surface.generate_normals()
	return surface.commit()

func monochrome_boxer():
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
uniform sampler2D diffuse_map : source_color, hint_default_white;
uniform vec4 tint : source_color = vec4(1.0);
uniform float rough = 0.8;
uniform sampler2D normal_tex : hint_normal;
uniform bool use_normal = false;
uniform float normal_strength = 1.0;
uniform vec2 uv_scale = vec2(1.0);
uniform vec2 uv_offset = vec2(0.0);
void fragment() {
	vec2 uv = UV * uv_scale + uv_offset;
	vec4 tex = texture(diffuse_map, uv) * tint;
	float gray = dot(tex.rgb, vec3(0.2126, 0.7152, 0.0722));
	ALBEDO = vec3(clamp((gray - 0.5) * 1.12 + 0.5, 0.0, 1.0));
	ROUGHNESS = rough;
	if (use_normal) {
		NORMAL_MAP = texture(normal_tex, uv).rgb;
		NORMAL_MAP_DEPTH = normal_strength;
	}
}
"""
	for node in boxer.find_children("*","MeshInstance3D",true,false):
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh == null:
			continue
		for i in range(mesh_node.mesh.get_surface_count()):
			var original := mesh_node.get_active_material(i) as StandardMaterial3D
			if original == null:
				continue
			var mat := ShaderMaterial.new()
			mat.shader = shader
			if original.albedo_texture != null:
				mat.set_shader_parameter("diffuse_map",original.albedo_texture)
			mat.set_shader_parameter("tint",original.albedo_color)
			mat.set_shader_parameter("rough",original.roughness)
			mat.set_shader_parameter("uv_scale",Vector2(original.uv1_scale.x,original.uv1_scale.y))
			mat.set_shader_parameter("uv_offset",Vector2(original.uv1_offset.x,original.uv1_offset.y))
			if original.normal_enabled and original.normal_texture != null:
				mat.set_shader_parameter("normal_tex",original.normal_texture)
				mat.set_shader_parameter("use_normal",true)
				mat.set_shader_parameter("normal_strength",original.normal_scale)
			mesh_node.set_surface_override_material(i,mat)

func ring_cylinder(a: Vector3,b: Vector3,radius: float,tint: Color):
	var instance := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = a.distance_to(b)
	mesh.radial_segments = 12
	mesh.rings = 1
	instance.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 0.85
	instance.material_override = mat
	add_child(instance)
	instance.position = (a+b)*0.5
	instance.quaternion = Quaternion(Vector3.UP,(b-a).normalized())

func create_ring_canvas():
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(6.6,0.3,6.6)
	instance.mesh = mesh
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
void fragment() {
	vec2 p = UV * 180.0;
	float weave = sin(p.x * 6.28318) * sin(p.y * 6.28318);
	float grain = fract(sin(dot(floor(p),vec2(12.9898,78.233)))*43758.5453);
	float detail = 1.0-smoothstep(0.1,0.8,max(length(dFdx(p)),length(dFdy(p))));
	ALBEDO = vec3(0.35 + (weave*0.018 + (grain-0.5)*0.035)*detail);
	ROUGHNESS = 0.96;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	instance.material_override = mat
	add_child(instance)
	instance.position = Vector3(0,-0.16,0)

func create_club_details():
	var steel := Color("#343434")
	for z in [-3.6,0.0,3.6]:
		box(Vector3(0,5.25,z),Vector3(14,0.12,0.12),steel)
		box(Vector3(0,5.85,z),Vector3(14,0.12,0.12),steel)
		for j in range(10):
			var x := -7.0+float(j)*1.4
			var a := Vector3(x,5.25 if j%2==0 else 5.85,z)
			var b := Vector3(x+1.4,5.85 if j%2==0 else 5.25,z)
			ring_cylinder(a,b,0.045,steel)
	for side in range(4):
		var angle := float(side)*PI/2.0
		for tier in range(1 if graphics_quality == 0 else 2):
			var depth := 4.1+float(tier)*0.85
			var height := 0.18+float(tier)*0.42
			var platform := MeshInstance3D.new()
			var shape := BoxMesh.new()
			shape.size = Vector3(6.7,height,0.84)
			platform.mesh = shape
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color("#252525")
			platform.material_override = mat
			add_child(platform)
			platform.position = Vector3(0,height*0.5-0.21,depth).rotated(Vector3.UP,angle)
			platform.rotation.y = angle
		for x in [-3.3,3.3]:
			ring_cylinder(Vector3(x,0,3.65).rotated(Vector3.UP,angle),Vector3(x,0.85,3.65).rotated(Vector3.UP,angle),0.035,steel)
		ring_cylinder(Vector3(-3.3,0.85,3.65).rotated(Vector3.UP,angle),Vector3(3.3,0.85,3.65).rotated(Vector3.UP,angle),0.035,steel)
		ring_cylinder(Vector3(-6.7,4.65,6.6).rotated(Vector3.UP,angle),Vector3(6.7,4.65,6.6).rotated(Vector3.UP,angle),0.24,Color("#3b3b3b"))
		for x in [-4.5,0.0,4.5]:
			ring_cylinder(Vector3(x-0.045,4.65,6.6).rotated(Vector3.UP,angle),Vector3(x+0.045,4.65,6.6).rotated(Vector3.UP,angle),0.26,steel)

func create_crowd_audio():
	var rate := 16000
	var count := rate*6
	var data := PackedByteArray()
	data.resize(count*2)
	var low := 0.0
	var mid := 0.0
	for i in range(count):
		var t := float(i)/float(rate)
		var noise := randf_range(-1.0,1.0)
		low = lerpf(low,noise,0.025)
		mid = lerpf(mid,noise,0.16)
		var envelope := minf(1.0,minf(t,6.0-t)*8.0)
		var murmur := (low*0.65+mid*0.35)*(0.65+0.35*sin(TAU*0.7*t)*sin(TAU*1.3*t))
		data.encode_s16(i*2,int(clampf(murmur*envelope,-1.0,1.0)*28000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = count
	for side in range(4):
		var source := AudioStreamPlayer3D.new()
		source.stream = stream
		source.volume_db = -30.0
		source.max_distance = 15.0
		source.unit_size = 5.0
		source.pitch_scale = randf_range(0.92,1.08)
		add_child(source)
		source.position = Vector3(0,1.4,4.6).rotated(Vector3.UP,float(side)*PI/2.0)
		source.play(float(side)*1.3)
		crowd_audio.append(source)

func update_diagnostics(delta: float):
	if not is_instance_valid(perf_label) or not perf_label.visible:
		return
	perf_clock += delta
	perf_worst_ms = maxf(perf_worst_ms,delta*1000.0)
	if perf_clock < 1.0:
		return
	perf_clock = 0.0
	perf_label.text = "FPS: %d / %d | max %.1f ms\nDraw calls: %d | primitives: %d\nRAM engine: %.1f MiB | video: %.1f MiB" % [
		Engine.get_frames_per_second(),Engine.max_fps,perf_worst_ms,
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.0,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576.0]
	perf_worst_ms = 0.0

var crowd_batches: Array[Dictionary] = []

func batch_crowd():
	var groups: Dictionary = {}
	for person in crowd:
		for node in person.find_children("*","MeshInstance3D",true,false):
			var part := node as MeshInstance3D
			var key := str(part.mesh.get_instance_id())+":"+str(part.material_override.get_instance_id())
			if not groups.has(key):
				groups[key] = []
			groups[key].append(part)
	for key in groups:
		var parts: Array = groups[key]
		var first := parts[0] as MeshInstance3D
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = first.mesh
		mm.instance_count = parts.size()
		var batch := MultiMeshInstance3D.new()
		batch.multimesh = mm
		batch.material_override = first.material_override
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(batch)
		for node in parts:
			var part := node as MeshInstance3D
			part.hide()
		crowd_batches.append({"batch":batch,"parts":parts})
	update_crowd_batches()

func update_crowd_batches():
	for group in crowd_batches:
		var batch := group["batch"] as MultiMeshInstance3D
		var parts: Array = group["parts"]
		var inverse := batch.global_transform.affine_inverse()
		for i in range(parts.size()):
			var part := parts[i] as MeshInstance3D
			batch.multimesh.set_instance_transform(i,inverse*part.global_transform)

func batch_static_arena():
	var groups: Dictionary = {}
	for child in get_children():
		if not child is MeshInstance3D:
			continue
		var part := child as MeshInstance3D
		var mat := part.material_override as StandardMaterial3D
		if mat == null or part.mesh == null:
			continue
		var key := str(mat.albedo_color)+":"+str(mat.roughness)+":"+str(part.cast_shadow)
		if not groups.has(key):
			groups[key] = []
		groups[key].append(part)
	for key in groups:
		var parts: Array = groups[key]
		if parts.size() < 2:
			continue
		var first := parts[0] as MeshInstance3D
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for node in parts:
			var part := node as MeshInstance3D
			var source := ArrayMesh.new()
			for i in range(part.mesh.get_surface_count()):
				source.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,part.mesh.surface_get_arrays(i))
				surface.append_from(source,i,global_transform.affine_inverse()*part.global_transform)
		var merged := MeshInstance3D.new()
		merged.mesh = surface.commit()
		merged.material_override = first.material_override
		merged.cast_shadow = first.cast_shadow
		add_child(merged)
		for node in parts:
			remove_child(node)
			node.queue_free()

func lock_camera(delta: float):
	if not is_instance_valid(boxer) or player_down or rising or finished:
		return
	var target := boxer.global_position + Vector3.UP*1.35
	if knocked_down and is_instance_valid(skeleton):
		var head := bone_index("Head")
		if head >= 0:
			target = skeleton.to_global(skeleton.get_bone_global_pose(head).origin)
	var direction := target-camera.global_position
	if direction.length_squared() < 0.001:
		return
	var yaw := atan2(-direction.x,-direction.z)
	var pitch := atan2(direction.y,Vector2(direction.x,direction.z).length())
	camera.rotation.y = yaw+punch_camera_yaw
	camera.rotation.x = pitch

func align_enemy_hand(hand: int, fore: int):
	var wrist_pose := skeleton.get_bone_global_pose(hand)
	var elbow_pose := skeleton.get_bone_global_pose(fore)
	var axis := (wrist_pose.origin-elbow_pose.origin).normalized()
	var children := skeleton.get_bone_children(hand)
	if children.is_empty() or axis.length_squared() < 0.001:
		return
	var center := Vector3.ZERO
	var count := 0
	for child in children:
		if "thumb" in skeleton.get_bone_name(child).to_lower():
			continue
		center += skeleton.get_bone_global_pose(child).origin
		count += 1
	if count == 0:
		return
	var current := (center/float(count)-wrist_pose.origin).normalized()
	if current.length_squared() < 0.001:
		return
	var correction := Quaternion(current,axis)
	var parent_basis := elbow_pose.basis.orthonormalized()
	skeleton.set_bone_pose_rotation(hand,(parent_basis.inverse()*Basis(correction)*wrist_pose.basis.orthonormalized()).get_rotation_quaternion())
	skeleton.force_update_bone_children_transforms(hand)

func curl_enemy_fingers(hand: int):
	for child in skeleton.get_bone_children(hand):
		var name := skeleton.get_bone_name(child).to_lower()
		if not ("index" in name or "middle" in name or "ring" in name or "pinky" in name or "little" in name):
			continue
		var joint: int = child
		for segment in range(3):
			var descendants := skeleton.get_bone_children(joint)
			if descendants.is_empty():
				break
			var next: int = descendants[0]
			var pose := skeleton.get_bone_global_pose(joint)
			var direction := (skeleton.get_bone_global_pose(next).origin-pose.origin).normalized()
			var palm := skeleton.get_bone_global_pose(hand).origin
			var toward := (palm-pose.origin).normalized()
			var bend := direction.cross(toward)
			if bend.length_squared() > 0.001:
				var local_axis := pose.basis.orthonormalized().inverse()*bend.normalized()
				skeleton.set_bone_pose_rotation(joint,skeleton.get_bone_rest(joint).basis.get_rotation_quaternion()*Quaternion(local_axis,0.65))
				skeleton.force_update_bone_children_transforms(joint)
			joint = next

func haptic(ms: int):
	if OS.get_name() == "Android" and Engine.has_singleton("JavaClassWrapper") and Engine.has_singleton("AndroidRuntime"):
		var wrapper = Engine.get_singleton("JavaClassWrapper")
		var runtime = Engine.get_singleton("AndroidRuntime")
		if runtime.has_method("getActivity"):
			var activity = runtime.getActivity()
			if activity != null:
				var vibrator = activity.getSystemService("vibrator")
				if vibrator != null and vibrator.hasVibrator():
					var effect = wrapper.wrap("android.os.VibrationEffect")
					if effect != null:
						vibrator.vibrate(effect.createOneShot(ms,-1))
						return
	Input.vibrate_handheld(ms)
