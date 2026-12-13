extends CharacterBody3D

signal health_changed(current: float, maximum: float)
signal defeated

const GRAVITY := 19.6
var target: Node3D
var health := 300.0
var maximum_health := 300.0
var movement_speed := 1.8
var attack_range := 4.3
var attack_cooldown := 1.6
var attack_timer := 1.0
var visual: Node3D

func _ready() -> void:
    collision_layer = 2
    collision_mask = 1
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
    var direction := Vector3.ZERO

    if distance > attack_range * 0.72:
        direction = offset.normalized()
        velocity.x = direction.x * movement_speed
        velocity.z = direction.z * movement_speed
        rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), 1.0 - exp(-5.0 * delta))
    else:
        velocity.x = move_toward(velocity.x, 0.0, 7.0 * delta)
        velocity.z = move_toward(velocity.z, 0.0, 7.0 * delta)
        if attack_timer <= 0.0:
            attack_timer = attack_cooldown
            if target.has_method("take_damage"):
                target.take_damage(9.0)

    if not is_on_floor():
        velocity.y -= GRAVITY * delta
    else:
        velocity.y = minf(velocity.y, 0.0)
    move_and_slide()

func set_visual(model: Node3D) -> void:
    if visual != null and is_instance_valid(visual):
        visual.queue_free()
    visual = model

func apply_damage(amount: float) -> void:
    if health <= 0.0:
        return
    health = maxf(0.0, health - amount)
    health_changed.emit(health, maximum_health)
    if health <= 0.0:
        defeated.emit()
        queue_free()
