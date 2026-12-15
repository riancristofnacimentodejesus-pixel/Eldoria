extends CharacterBody3D

signal health_changed(current: float, maximum: float)
signal attack_requested(origin: Vector3, direction: Vector3)
signal defeated
signal respawned

const GRAVITY := 19.6
const WALK_SPEED := 5.2
const RUN_SPEED := 8.0
const JUMP_VELOCITY := 5.6
const COYOTE_TIME := 0.12
const JUMP_BUFFER_TIME := 0.15
const DODGE_SPEED := 12.0
const DODGE_DURATION := 0.32
const TERMINAL_VELOCITY := 28.0
const KILL_PLANE_Y := -25.0

var movement_camera: Camera3D
var visual: Node3D
var animation_player: AnimationPlayer
var animation_clips := {}
var current_animation := ""
var health := 100.0
var maximum_health := 100.0
var attack_cooldown := 0.0
var dodge_timer := 0.0
var dodge_direction := Vector3.ZERO
var invulnerability_timer := 0.0
var run_held := false
var coyote_timer := 0.0
var jump_buffer_timer := 0.0
var spawn_position := Vector3.ZERO

func _ready() -> void:
    # Camadas: 1=Mundo, 2=Jogador, 3=Inimigo, 4=Projétil.
    # O jogador colide com o mundo e com o dragão (simétrico ao boss).
    collision_layer = 2
    collision_mask = 1 | 4
    floor_snap_length = 0.45
    floor_max_angle = deg_to_rad(55.0)
    safe_margin = 0.04
    spawn_position = global_position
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
        # Morto não congela no ar: continua caindo até o chão, sem input.
        velocity.x = move_toward(velocity.x, 0.0, 10.0 * delta)
        velocity.z = move_toward(velocity.z, 0.0, 10.0 * delta)
        if not is_on_floor():
            velocity.y = maxf(velocity.y - GRAVITY * delta, -TERMINAL_VELOCITY)
        else:
            velocity.y = minf(velocity.y, 0.0)
        move_and_slide()
        if global_position.y < KILL_PLANE_Y:
            respawn(true)
        return
    attack_cooldown = maxf(0.0, attack_cooldown - delta)
    dodge_timer = maxf(0.0, dodge_timer - delta)
    invulnerability_timer = maxf(0.0, invulnerability_timer - delta)
    coyote_timer = maxf(0.0, coyote_timer - delta)
    jump_buffer_timer = maxf(0.0, jump_buffer_timer - delta)
    if is_on_floor():
        coyote_timer = COYOTE_TIME
    if Input.is_action_just_pressed("jump"):
        jump_buffer_timer = JUMP_BUFFER_TIME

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

    if not is_on_floor():
        velocity.y = maxf(velocity.y - GRAVITY * delta, -TERMINAL_VELOCITY)
    else:
        velocity.y = minf(velocity.y, 0.0)

    # O impulso é aplicado depois da gravidade/clamp, senão o clamp
    # acima zerava o pulo no mesmo tick em que ele era pedido.
    if jump_buffer_timer > 0.0 and (is_on_floor() or coyote_timer > 0.0):
        velocity.y = JUMP_VELOCITY
        jump_buffer_timer = 0.0
        coyote_timer = 0.0

    if Input.is_action_just_pressed("attack"):
        attack()
    if Input.is_action_just_pressed("dodge"):
        dodge()

    if dodge_timer > 0.0:
        direction = dodge_direction
        velocity.x = direction.x * DODGE_SPEED
        velocity.z = direction.z * DODGE_SPEED
    else:
        var speed := RUN_SPEED if run_held or Input.is_action_pressed("run") else WALK_SPEED
        velocity.x = direction.x * speed
        velocity.z = direction.z * speed

    move_and_slide()
    global_position.x = clampf(global_position.x, -126.0, 126.0)
    global_position.z = clampf(global_position.z, -126.0, 126.0)
    if global_position.y < KILL_PLANE_Y:
        respawn(false)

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
    # Reseta o estado para não reutilizar o AnimationPlayer (liberado)
    # nem o nome do clipe do personagem anterior.
    animation_player = null
    animation_clips.clear()
    current_animation = ""
    if visual == null:
        return
    for item in visual.find_children("*", "AnimationPlayer", true, false):
        animation_player = item as AnimationPlayer
        if animation_player != null:
            break
    if animation_player != null:
        _map_animation_clips()
    _play_movement_animation("idle")

func _map_animation_clips() -> void:
    var available := animation_player.get_animation_list()
    for state in ["idle", "walk", "run"]:
        var chosen := ""
        for animation_name in available:
            if animation_name.to_lower().contains(state):
                chosen = animation_name
                break
        if chosen != "":
            animation_clips[state] = chosen
            var animation := animation_player.get_animation(chosen)
            if animation != null:
                animation.loop_mode = Animation.LOOP_LINEAR
    if not animation_clips.has("run") and animation_clips.has("walk"):
        animation_clips["run"] = animation_clips["walk"]
    if not animation_clips.has("idle") and available.size() > 0:
        animation_clips["idle"] = available[0]

func _play_movement_animation(state: String) -> void:
    if animation_player == null or not is_instance_valid(animation_player):
        animation_player = null
        current_animation = ""
        return
    var chosen: String = animation_clips.get(state, "")
    if chosen == "":
        return
    # Reinicia também quando o clipe atual terminou (ex.: fallback sem loop),
    # em vez de deixar o personagem congelado deslizando.
    if chosen != current_animation or not animation_player.is_playing():
        current_animation = chosen
        animation_player.play(chosen, 0.15)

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
    dodge_direction = -global_transform.basis.z
    dodge_direction.y = 0.0
    if dodge_direction.length_squared() < 0.01:
        dodge_direction = Vector3.FORWARD
    dodge_direction = dodge_direction.normalized()
    dodge_timer = DODGE_DURATION
    invulnerability_timer = DODGE_DURATION

func jump() -> void:
    # Só registra o pedido; quem aplica o impulso é o _physics_process,
    # na ordem certa em relação à gravidade e ao clamp de velocity.y.
    jump_buffer_timer = JUMP_BUFFER_TIME

func set_run_held(value: bool) -> void:
    run_held = value

func take_damage(amount: float) -> void:
    if invulnerability_timer > 0.0 or health <= 0.0:
        return
    health = maxf(0.0, health - amount)
    invulnerability_timer = 0.55
    health_changed.emit(health, maximum_health)
    if health <= 0.0:
        defeated.emit()

func respawn(restore_health: bool) -> void:
    global_position = spawn_position
    velocity = Vector3.ZERO
    dodge_timer = 0.0
    jump_buffer_timer = 0.0
    coyote_timer = 0.0
    invulnerability_timer = maxf(invulnerability_timer, 1.0)
    if restore_health:
        health = maximum_health
        health_changed.emit(health, maximum_health)
    respawned.emit()
