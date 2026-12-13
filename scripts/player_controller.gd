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
    collision_layer = 1
    collision_mask = 3
    floor_snap_length = 0.45
    floor_max_angle = deg_to_rad(55.0)
    floor_block_on_wall = true
    safe_margin = 0.05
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
        var speed := 2.8 if in_water else WALK_SPEED
        if not in_water and (run_held or Input.is_action_pressed("run")):
            speed = RUN_SPEED
        velocity.x = direction.x * speed
        velocity.z = direction.z * speed

    move_and_slide()
    global_position.x = clampf(global_position.x, -126.0, 126.0)
    global_position.z = clampf(global_position.z, -126.0, 126.0)

    if direction.length_squared() > 0.01:
        var target_yaw := atan2(-direction.x, -direction.z)
        rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-12.0 * delta))
        _play_movement_animation("run" if run_held or Input.is_action_pressed("run") else "walk")
    else:
        _play_movement_animation("idle")

func set_visual(model: Node3D) -> void:
    if visual != null and is_instance_valid(visual):
        visual.queue_free()
    visual = model
    if visual == null:
        return
    for item in visual.find_children("*", "AnimationPlayer", true, false):
        animation_player = item as AnimationPlayer
        if animation_player != null:
            break
    _play_movement_animation("idle")

func _play_movement_animation(state: String) -> void:
    if animation_player == null:
        return
    var chosen := ""
    for animation_name in animation_player.get_animation_list():
        var lower := animation_name.to_lower()
        if lower.contains(state):
            chosen = animation_name
            break
    if chosen == "" and state == "run":
        for animation_name in animation_player.get_animation_list():
            if animation_name.to_lower().contains("walk"):
                chosen = animation_name
                break
    if chosen == "" and state != "idle":
        return
    if chosen == "" and animation_player.get_animation_list().size() > 0:
        chosen = animation_player.get_animation_list()[0]
    if chosen != "" and chosen != current_animation:
        current_animation = chosen
        animation_player.play(chosen)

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
