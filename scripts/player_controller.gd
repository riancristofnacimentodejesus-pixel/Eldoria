extends CharacterBody3D

signal health_changed(current: float, maximum: float)
signal attack_requested(origin: Vector3, direction: Vector3)
signal defeated

const GRAVITY := 19.6
const WALK_SPEED := 5.2
const RUN_SPEED := 8.0
const JUMP_VELOCITY := 5.6
const DODGE_SPEED := 12.0
const DODGE_DURATION := 0.32

var movement_camera: Camera3D
var visual: Node3D
var animation_player: AnimationPlayer
var current_animation := ""
var health := 100.0
var maximum_health := 100.0
var attack_cooldown := 0.0
var dodge_timer := 0.0
var dodge_direction := Vector3.ZERO
var invulnerability_timer := 0.0
var run_held := false
var in_water := false
var water_volume_count := 0
var last_move_direction := Vector3.ZERO

func _ready() -> void:
    add_to_group("player")
    collision_layer = 1
    collision_mask = 3
    floor_snap_length = 1.35
    floor_max_angle = deg_to_rad(58.0)
    floor_block_on_wall = true
    floor_constant_speed = false
    floor_stop_on_slope = false
    safe_margin = 0.035
    var shape := CapsuleShape3D.new()
    shape.radius = 0.38
    shape.height = 1.82
    var collision := CollisionShape3D.new()
    collision.shape = shape
    collision.position.y = 0.91
    add_child(collision)
    health_changed.emit(health, maximum_health)

func _physics_process(delta: float) -> void:
    if health <= 0.0:
        return
    attack_cooldown = maxf(0.0, attack_cooldown - delta)
    dodge_timer = maxf(0.0, dodge_timer - delta)
    invulnerability_timer = maxf(0.0, invulnerability_timer - delta)

    var input_vector := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
    var direction := Vector3.ZERO
    if movement_camera != null:
        var forward := -movement_camera.global_transform.basis.z
        var right := movement_camera.global_transform.basis.x
        forward.y = 0.0
        right.y = 0.0
        forward = forward.normalized()
        right = right.normalized()
        direction = right * input_vector.x - forward * input_vector.y
    else:
        direction = Vector3(input_vector.x, 0.0, -input_vector.y)

    if direction.length_squared() > 1.0:
        direction = direction.normalized()
    if direction.length_squared() > 0.01:
        last_move_direction = direction

    if Input.is_action_just_pressed("jump") and is_on_floor():
        velocity.y = JUMP_VELOCITY

    if in_water:
        velocity.y = move_toward(velocity.y, 0.8, 5.0 * delta)
        if Input.is_action_just_pressed("jump"):
            velocity.y = 4.2
    elif not is_on_floor():
        velocity.y -= GRAVITY * delta
    else:
        velocity.y = minf(velocity.y, 0.0)

    if Input.is_action_just_pressed("attack"):
        attack()
    if Input.is_action_just_pressed("dodge"):
        dodge()

    if dodge_timer > 0.0:
        direction = dodge_direction
        velocity.x = direction.x * DODGE_SPEED
        velocity.z = direction.z * DODGE_SPEED
    else:
        var target_speed := 0.0
        if direction.length_squared() > 0.001:
            target_speed = 2.8 if in_water else (RUN_SPEED if run_held or Input.is_action_pressed("run") else WALK_SPEED)
        var current_horizontal := Vector2(velocity.x, velocity.z).length()
        var acceleration := 10.0 if target_speed > current_horizontal else 17.0
        var target_velocity := direction * target_speed
        velocity.x = move_toward(velocity.x, target_velocity.x, acceleration * delta)
        velocity.z = move_toward(velocity.z, target_velocity.z, acceleration * delta)

    move_and_slide()
    if velocity.y <= 0.0 and not is_on_floor():
        apply_floor_snap()
    _align_visual_to_ground(delta)
    global_position.x = clampf(global_position.x, -176.0, 176.0)
    global_position.z = clampf(global_position.z, -176.0, 176.0)

    if direction.length_squared() > 0.01:
        var target_yaw := atan2(-direction.x, -direction.z)
        rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-12.0 * delta))

    var horizontal_speed := Vector2(velocity.x, velocity.z).length()
    if not is_on_floor():
        _play_movement_animation("jump" if velocity.y > 0.5 else "fall", 1.0)
    elif horizontal_speed < 0.18:
        _play_movement_animation("idle", 1.0)
    elif horizontal_speed > WALK_SPEED * 0.82 and (run_held or Input.is_action_pressed("run")):
        _play_movement_animation("run", horizontal_speed / RUN_SPEED)
    else:
        _play_movement_animation("walk", horizontal_speed / WALK_SPEED)

func set_visual(model: Node3D) -> void:
    if visual != null and is_instance_valid(visual):
        visual.queue_free()
    visual = model
    animation_player = null
    current_animation = ""
    if visual == null:
        return
    for item in visual.find_children("*", "AnimationPlayer", true, false):
        animation_player = item as AnimationPlayer
        if animation_player != null:
            break
    if animation_player != null and not animation_player.get_animation_list().is_empty():
        print("Player animation clips: ", animation_player.get_animation_list())
        _play_movement_animation("idle", 1.0)
    else:
        animation_player = null
        push_warning("MODELO SEM CLIPES DE ANIMAÇÃO: é necessário integrar um GLB humanoide rigado com idle/walk/run/jump; o controlador não inventará animações falsas.")

func _align_visual_to_ground(delta: float) -> void:
    if visual == null or not is_instance_valid(visual):
        return
    var target_x := 0.0
    var target_z := 0.0
    if is_on_floor():
        var local_normal := global_transform.basis.inverse() * get_floor_normal()
        target_x = atan2(local_normal.z, maxf(0.001, local_normal.y))
        target_z = -atan2(local_normal.x, maxf(0.001, local_normal.y))
    var blend := 1.0 - exp(-16.0 * delta)
    visual.rotation.x = lerp_angle(visual.rotation.x, target_x, blend)
    visual.rotation.z = lerp_angle(visual.rotation.z, target_z, blend)

func _play_movement_animation(state: String, speed_ratio: float = 1.0) -> void:
    if animation_player == null:
        return
    var chosen := ""
    var terms: Array[String] = []
    match state:
        "idle":
            terms = ["idle", "stand", "breath"]
        "walk":
            terms = ["walk", "locomotion", "move"]
        "run":
            terms = ["run", "sprint", "jog"]
        "jump":
            terms = ["jump", "takeoff"]
        "fall":
            terms = ["fall", "air", "jump"]
        _:
            terms = [state]
    for term in terms:
        for animation_name in animation_player.get_animation_list():
            if animation_name.to_lower().contains(term):
                chosen = animation_name
                break
        if chosen != "":
            break
    if chosen == "" and state == "run":
        for animation_name in animation_player.get_animation_list():
            if animation_name.to_lower().contains("walk"):
                chosen = animation_name
                break
    if chosen == "" and state == "fall":
        for animation_name in animation_player.get_animation_list():
            if animation_name.to_lower().contains("jump"):
                chosen = animation_name
                break
    if chosen == "":
        return
    if chosen != current_animation:
        current_animation = chosen
        animation_player.play(chosen, 0.16)
    animation_player.speed_scale = clampf(speed_ratio, 0.72, 1.55)

func attack() -> void:
    if attack_cooldown > 0.0 or health <= 0.0:
        return
    attack_cooldown = 0.48
    var direction := -global_transform.basis.z
    if movement_camera != null:
        direction = -movement_camera.global_transform.basis.z
    direction.y = 0.0
    direction = direction.normalized()
    rotation.y = atan2(-direction.x, -direction.z)
    attack_requested.emit(global_position + Vector3(0.0, 1.25, 0.0) + direction * 0.9, direction)

func dodge() -> void:
    if dodge_timer > 0.0 or health <= 0.0:
        return
    dodge_direction = last_move_direction
    if dodge_direction.length_squared() < 0.01:
        dodge_direction = -global_transform.basis.z
    dodge_direction.y = 0.0
    if dodge_direction.length_squared() < 0.01:
        dodge_direction = Vector3.FORWARD
    dodge_direction = dodge_direction.normalized()
    dodge_timer = DODGE_DURATION
    invulnerability_timer = DODGE_DURATION

func jump() -> void:
    if is_on_floor():
        velocity.y = JUMP_VELOCITY

func set_run_held(value: bool) -> void:
    run_held = value

func enter_water_volume() -> void:
    water_volume_count += 1
    _refresh_water_state()

func exit_water_volume() -> void:
    water_volume_count = maxi(0, water_volume_count - 1)
    _refresh_water_state()

func _refresh_water_state() -> void:
    in_water = water_volume_count > 0
    if in_water:
        velocity.y = maxf(velocity.y, -1.0)

func set_in_water(value: bool) -> void:
    # Compatibility for any legacy trigger that sets water state directly.
    water_volume_count = 1 if value else 0
    _refresh_water_state()

func take_damage(amount: float) -> void:
    if invulnerability_timer > 0.0 or health <= 0.0:
        return
    health = maxf(0.0, health - amount)
    invulnerability_timer = 0.55
    health_changed.emit(health, maximum_health)
    if health <= 0.0:
        defeated.emit()

func restore_health(amount: float) -> void:
    if amount <= 0.0 or health <= 0.0:
        return
    health = minf(maximum_health, health + amount)
    health_changed.emit(health, maximum_health)
