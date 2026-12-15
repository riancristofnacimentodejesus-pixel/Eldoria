extends CharacterBody3D

signal health_changed(current: float, maximum: float)
signal defeated

const GRAVITY := 19.6
const TERMINAL_VELOCITY := 24.0
const KILL_PLANE_Y := -25.0
var target: Node3D
var health := 300.0
var maximum_health := 300.0
var movement_speed := 1.8
var attack_range := 4.3
var attack_cooldown := 1.6
var attack_timer := 1.0
var visual: Node3D
var animation_player: AnimationPlayer
var animation_clips := {}
var current_animation := ""
var spawn_position := Vector3.ZERO

func _ready() -> void:
    # Camadas: 1=Mundo, 2=Jogador, 3=Inimigo, 4=Projétil.
    # O dragão colide com o mundo e com o jogador (simétrico ao player);
    # a magia detecta a camada do inimigo.
    collision_layer = 4
    collision_mask = 1 | 2
    floor_snap_length = 0.4
    floor_max_angle = deg_to_rad(50.0)
    safe_margin = 0.04
    spawn_position = global_position
    var shape := CapsuleShape3D.new()
    shape.radius = 1.05
    shape.height = 3.6
    var collision := CollisionShape3D.new()
    collision.shape = shape
    collision.position.y = 1.8
    add_child(collision)
    health_changed.emit(health, maximum_health)

func _physics_process(delta: float) -> void:
    if target == null or health <= 0.0:
        return

    attack_timer = maxf(0.0, attack_timer - delta)
    var offset := target.global_position - global_position
    offset.y = 0.0
    var distance := offset.length()
    # Aggro com limite: o guardião só persegue quem chega perto das
    # ruínas; longe demais, ele volta para o posto em vez de atravessar
    # o mapa inteiro atrás do jogador desde o spawn.
    if distance > 42.0:
        var home := spawn_position - global_position
        home.y = 0.0
        if home.length() > 1.2:
            velocity.x = home.normalized().x * movement_speed
            velocity.z = home.normalized().z * movement_speed
            rotation.y = lerp_angle(rotation.y, atan2(-home.x, -home.z), 1.0 - exp(-5.0 * delta))
        else:
            velocity.x = move_toward(velocity.x, 0.0, 7.0 * delta)
            velocity.z = move_toward(velocity.z, 0.0, 7.0 * delta)
        if not is_on_floor():
            velocity.y = maxf(velocity.y - GRAVITY * delta, -TERMINAL_VELOCITY)
        else:
            velocity.y = minf(velocity.y, 0.0)
        move_and_slide()
        _play_animation("move" if home.length() > 1.2 else "idle")
        return
    var direction := Vector3.ZERO
    var moving := false
    var attacked := false

    if distance > attack_range * 0.72:
        direction = offset.normalized()
        velocity.x = direction.x * movement_speed
        velocity.z = direction.z * movement_speed
        rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), 1.0 - exp(-5.0 * delta))
        moving = true
    else:
        velocity.x = move_toward(velocity.x, 0.0, 7.0 * delta)
        velocity.z = move_toward(velocity.z, 0.0, 7.0 * delta)
        if attack_timer <= 0.0:
            attack_timer = attack_cooldown
            attacked = true
            if target.has_method("take_damage"):
                target.take_damage(9.0)

    if not is_on_floor():
        velocity.y = maxf(velocity.y - GRAVITY * delta, -TERMINAL_VELOCITY)
    else:
        velocity.y = minf(velocity.y, 0.0)
    move_and_slide()
    if global_position.y < KILL_PLANE_Y:
        global_position = spawn_position
        velocity = Vector3.ZERO

    if attacked:
        _play_animation("attack", true)
    elif moving:
        _play_animation("move")
    else:
        _play_animation("idle")

func set_visual(model: Node3D) -> void:
    if visual != null and is_instance_valid(visual):
        visual.queue_free()
    visual = model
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
    _play_animation("idle")

func _map_animation_clips() -> void:
    var keywords := {
        "idle": ["idle", "stand", "rest"],
        "move": ["walk", "run", "fly", "move", "locomotion"],
        "attack": ["attack", "bite", "claw", "breath", "strike"],
    }
    var available := animation_player.get_animation_list()
    for state in keywords:
        for animation_name in available:
            var lower := animation_name.to_lower()
            var matched := false
            for keyword in keywords[state]:
                if lower.contains(keyword):
                    matched = true
                    break
            if matched:
                animation_clips[state] = animation_name
                var animation := animation_player.get_animation(animation_name)
                if animation != null:
                    animation.loop_mode = Animation.LOOP_NONE if state == "attack" else Animation.LOOP_LINEAR
                break
    # Fallbacks seguros quando o GLB não tem todos os clipes.
    if not animation_clips.has("move") and animation_clips.has("idle"):
        animation_clips["move"] = animation_clips["idle"]
    if not animation_clips.has("idle") and available.size() > 0:
        animation_clips["idle"] = available[0]
        var fallback := animation_player.get_animation(available[0])
        if fallback != null and animation_clips.get("attack", "") != available[0]:
            fallback.loop_mode = Animation.LOOP_LINEAR

func _play_animation(state: String, force_restart := false) -> void:
    if animation_player == null or not is_instance_valid(animation_player):
        animation_player = null
        current_animation = ""
        return
    var chosen: String = animation_clips.get(state, "")
    if chosen == "":
        return
    # Não interrompe o clipe de ataque no meio, exceto num novo ataque.
    var attack_clip: String = animation_clips.get("attack", "")
    if not force_restart and current_animation == attack_clip and chosen != attack_clip and animation_player.is_playing():
        return
    if force_restart or chosen != current_animation or not animation_player.is_playing():
        current_animation = chosen
        animation_player.play(chosen, 0.15)

func apply_damage(amount: float) -> void:
    if health <= 0.0:
        return
    health = maxf(0.0, health - amount)
    health_changed.emit(health, maximum_health)
    if health <= 0.0:
        defeated.emit()
        queue_free()
