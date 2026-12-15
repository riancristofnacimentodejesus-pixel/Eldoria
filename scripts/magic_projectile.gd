extends Area3D

var direction := Vector3.FORWARD
var speed := 18.0
var damage := 28.0
var remaining_life := 2.2

func _ready() -> void:
    # Camadas: 1=Mundo, 2=Jogador, 3=Inimigo, 4=Projétil.
    collision_layer = 8
    collision_mask = 1 | 4  # mundo + inimigo: a magia não atravessa mais o cenário
    monitoring = true
    var shape := SphereShape3D.new()
    shape.radius = 0.38
    var collision := CollisionShape3D.new()
    collision.shape = shape
    add_child(collision)

    var orb := MeshInstance3D.new()
    var sphere := SphereMesh.new()
    sphere.radius = 0.22
    sphere.height = 0.44
    sphere.radial_segments = 20
    sphere.rings = 12
    orb.mesh = sphere
    var material := StandardMaterial3D.new()
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.albedo_color = Color(0.38, 0.83, 1.0, 0.92)
    material.emission_enabled = true
    material.emission = Color(0.18, 0.72, 1.0)
    material.emission_energy_multiplier = 2.4
    material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    orb.material_override = material
    add_child(orb)

    var light := OmniLight3D.new()
    light.light_color = Color(0.28, 0.72, 1.0)
    light.light_energy = 1.4
    light.omni_range = 3.8
    add_child(light)
    body_entered.connect(_on_body_entered)

func _physics_process(delta: float) -> void:
    global_position += direction * speed * delta
    remaining_life -= delta
    if remaining_life <= 0.0:
        queue_free()

func _on_body_entered(body: Node3D) -> void:
    if body.has_method("apply_damage"):
        body.apply_damage(damage)
    queue_free()
