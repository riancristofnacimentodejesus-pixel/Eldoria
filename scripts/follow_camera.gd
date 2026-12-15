extends Node3D

var target: Node3D
var camera: Camera3D
var yaw := 0.0
var pitch := 0.36
var distance := 8.6
var mouse_dragging := false
var active_look_touch := -1

func _ready() -> void:
    camera = Camera3D.new()
    camera.name = "ThirdPersonCamera"
    camera.fov = 58.0
    add_child(camera)
    camera.make_current()

func _process(delta: float) -> void:
    if target == null or camera == null:
        return
    var focus := target.global_position + Vector3(0.0, 1.25, 0.0)
    var horizontal := cos(pitch)
    var offset := Vector3(sin(yaw) * horizontal, sin(pitch), cos(yaw) * horizontal) * distance
    var desired := focus + offset
    # Colisão da câmera com o mundo: sem isto ela atravessa encostas,
    # entra embaixo do terreno/água e a tela vira geometria quebrada.
    var query := PhysicsRayQueryParameters3D.create(focus, desired, 1)
    if target is CollisionObject3D:
        query.exclude = [(target as CollisionObject3D).get_rid()]
    var hit := get_world_3d().direct_space_state.intersect_ray(query)
    if not hit.is_empty():
        var hit_position: Vector3 = hit["position"]
        var back := (focus - desired).normalized()
        desired = hit_position + back * 0.4
        if desired.distance_to(focus) < 1.6:
            desired = focus + back * -1.6 + Vector3.UP * 0.4
    camera.global_position = camera.global_position.lerp(desired, 1.0 - exp(-10.0 * delta))
    if camera.global_position.distance_to(focus) > 0.05:
        camera.look_at(focus, Vector3.UP)

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventMouseButton:
        if event.button_index == MOUSE_BUTTON_RIGHT:
            mouse_dragging = event.pressed
        elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
            distance = clampf(distance - 0.6, 4.2, 12.0)
        elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
            distance = clampf(distance + 0.6, 4.2, 12.0)
    elif event is InputEventMouseMotion and mouse_dragging:
        _orbit(event.relative)
    elif event is InputEventScreenTouch:
        var width := get_viewport().get_visible_rect().size.x
        if event.pressed and event.position.x > width * 0.42:
            active_look_touch = event.index
        elif not event.pressed and event.index == active_look_touch:
            active_look_touch = -1
    elif event is InputEventScreenDrag and event.index == active_look_touch:
        _orbit(event.relative)

func _orbit(delta: Vector2) -> void:
    yaw -= delta.x * 0.0045
    pitch = clampf(pitch + delta.y * 0.003, -0.12, 0.78)
