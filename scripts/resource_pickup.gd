extends Area3D
signal collected(item_id: String, amount: int)

var item_id := "veil_herb"
var amount := 1
var _taken := false

func _ready() -> void:
    collision_layer = 0
    collision_mask = 1
    monitoring = true
    monitorable = false
    var shape := SphereShape3D.new()
    shape.radius = 1.15
    var collision := CollisionShape3D.new()
    collision.shape = shape
    add_child(collision)

    var mesh := MeshInstance3D.new()
    var orb := SphereMesh.new()
    orb.radius = 0.22
    orb.height = 0.44
    orb.radial_segments = 16
    orb.rings = 10
    mesh.mesh = orb
    var material := StandardMaterial3D.new()
    material.albedo_color = Color(0.38, 0.88, 0.57)
    material.emission_enabled = true
    material.emission = Color(0.12, 0.62, 0.28)
    material.roughness = 0.25
    mesh.material_override = material
    add_child(mesh)

    var label := Label3D.new()
    label.text = ItemDatabase.get_item(item_id).get("name", item_id)
    label.position.y = 0.65
    label.font_size = 28
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    label.modulate = Color(0.88, 1.0, 0.82)
    add_child(label)
    body_entered.connect(_on_body_entered)

func _process(delta: float) -> void:
    rotate_y(delta * 1.25)

func _on_body_entered(body: Node3D) -> void:
    if _taken or not body.is_in_group("player"):
        return
    _taken = true
    collected.emit(item_id, amount)
    queue_free()
