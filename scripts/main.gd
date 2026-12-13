extends Node3D

## Eldoria entry point. The first production environment and character assets
## will be integrated here as validated, optimized game-ready resources.

func _ready() -> void:
    get_viewport().content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    if OS.has_feature("android"):
        DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
