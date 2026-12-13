extends Node3D

var yaw := 0.0
var pitch := 0.48
var distance := 48.0
var mouse_drag := false
var touches: Dictionary = {}
var pinch_distance := 0.0
var camera: Camera3D

func _ready() -> void:
    camera = Camera3D.new()
    camera.name = "FreeExploreCamera"
    camera.fov = 62.0
    add_child(camera)
    camera.make_current()
    _update_camera()

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventMouseButton:
        if event.button_index == MOUSE_BUTTON_LEFT:
            mouse_drag = event.pressed
        elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
            distance = clampf(distance - 4.0, 18.0, 100.0)
            _update_camera()
        elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
            distance = clampf(distance + 4.0, 18.0, 100.0)
            _update_camera()
    elif event is InputEventMouseMotion and mouse_drag:
        _orbit(event.relative)
    elif event is InputEventScreenTouch:
        if event.pressed:
            touches[event.index] = event.position
        else:
            touches.erase(event.index)
            pinch_distance = 0.0
    elif event is InputEventScreenDrag:
        touches[event.index] = event.position
        if touches.size() >= 2:
            var points: Array = touches.values()
            var current: float = points[0].distance_to(points[1])
            if pinch_distance > 0.0:
                distance = clampf(distance + (pinch_distance - current) * 0.055, 18.0, 100.0)
            pinch_distance = current
            _update_camera()
        else:
            _orbit(event.relative)

func _orbit(delta: Vector2) -> void:
    yaw -= delta.x * 0.004
    pitch = clampf(pitch + delta.y * 0.003, 0.16, 1.05)
    _update_camera()

func _update_camera() -> void:
    if camera == null:
        return
    rotation.y = yaw
    camera.position = Vector3(0.0, sin(pitch) * distance, cos(pitch) * distance)
    camera.look_at(Vector3(0.0, 4.0, 0.0), Vector3.UP)
