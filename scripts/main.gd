extends Node3D

const WorldBuilder = preload("res://scripts/world_builder.gd")
const ExplorationCamera = preload("res://scripts/exploration_camera.gd")

func _ready() -> void:
    get_viewport().content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    if OS.has_feature("android"):
        DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
    var builder = WorldBuilder.new()
    builder.build_world(self)
    _create_camera_and_hud()

func _create_camera_and_hud() -> void:
    var rig = ExplorationCamera.new()
    rig.name = "ExplorationCameraRig"
    rig.position = Vector3(0.0, 4.0, 0.0)
    add_child(rig)
    var hud := CanvasLayer.new()
    hud.name = "ExplorationHUD"
    add_child(hud)
    var panel := PanelContainer.new()
    panel.position = Vector2(22.0, 18.0)
    panel.custom_minimum_size = Vector2(340.0, 92.0)
    var style := StyleBoxFlat.new()
    style.bg_color = Color(0.025, 0.055, 0.06, 0.78)
    style.border_color = Color(0.45, 0.65, 0.56, 0.65)
    style.set_border_width_all(1)
    style.set_corner_radius_all(8)
    style.content_margin_left = 16.0
    style.content_margin_right = 16.0
    style.content_margin_top = 10.0
    style.content_margin_bottom = 10.0
    panel.add_theme_stylebox_override("panel", style)
    hud.add_child(panel)
    var labels := VBoxContainer.new()
    panel.add_child(labels)
    var title := Label.new()
    title.text = "ELDORIA  /  VALE DO VÉU"
    title.add_theme_font_size_override("font_size", 20)
    title.add_theme_color_override("font_color", Color(0.86, 0.91, 0.79))
    labels.add_child(title)
    var subtitle := Label.new()
    subtitle.text = "Arraste para orbitar  •  Dois dedos para aproximar"
    subtitle.add_theme_font_size_override("font_size", 13)
    subtitle.add_theme_color_override("font_color", Color(0.69, 0.78, 0.75))
    labels.add_child(subtitle)
    var marker := Label.new()
    marker.text = "ETAPA GRÁFICA 01  |  EXPLORAÇÃO LIVRE"
    marker.anchor_left = 1.0
    marker.anchor_right = 1.0
    marker.offset_left = -300.0
    marker.offset_right = -20.0
    marker.offset_top = 22.0
    marker.offset_bottom = 48.0
    marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    marker.add_theme_font_size_override("font_size", 12)
    marker.add_theme_color_override("font_color", Color(0.82, 0.88, 0.79, 0.85))
    hud.add_child(marker)
