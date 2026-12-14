extends Node3D

const WorldBuilder = preload("res://scripts/world_builder.gd")
const ModelLoader = preload("res://scripts/model_loader.gd")
const PlayerController = preload("res://scripts/player_controller.gd")
const BossController = preload("res://scripts/boss_controller.gd")
const FollowCamera = preload("res://scripts/follow_camera.gd")
const MagicProjectile = preload("res://scripts/magic_projectile.gd")
const TouchControls = preload("res://scripts/touch_controls.gd")

var model_loader: ModelLoader
var player: PlayerController
var boss: BossController
var hud: TouchControls
var selected_hero_key := "male"

func _ready() -> void:
    get_viewport().content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    if OS.has_feature("android"):
        DisplayServer.screen_set_orientation(DisplayServer.SCREEN_LANDSCAPE)
        DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)

    _configure_input()
    var builder = WorldBuilder.new()
    builder.build_world(self)
    _tune_cinematic_lighting()

    model_loader = ModelLoader.new()
    model_loader.name = "RuntimeModelLoader"
    add_child(model_loader)
    model_loader.model_loaded.connect(_on_model_loaded)
    model_loader.model_failed.connect(_on_model_failed)

    player = PlayerController.new()
    player.name = "Player"
    player.position = Vector3(0.0, builder.get_height(0.0, 102.0) + 0.025, 102.0)
    add_child(player)
    player.attack_requested.connect(_spawn_magic)
    player.health_changed.connect(_on_player_health_changed)
    player.defeated.connect(_on_player_defeated)

    boss = BossController.new()
    boss.name = "VeilDragon"
    # Spawn the guardian on the raised ruins floor, clear of the central altar.
    boss.position = Vector3(22.0, builder.get_ruin_platform_height(22.0, -28.0) + 0.995, -33.5)
    boss.target = player
    add_child(boss)
    boss.health_changed.connect(_on_boss_health_changed)
    boss.defeated.connect(_on_boss_defeated)

    var camera_rig = FollowCamera.new()
    camera_rig.name = "ThirdPersonCameraRig"
    camera_rig.target = player
    add_child(camera_rig)
    player.movement_camera = camera_rig.camera

    var hud_layer := CanvasLayer.new()
    hud_layer.name = "GameHUDLayer"
    add_child(hud_layer)
    hud = TouchControls.new()
    hud_layer.add_child(hud)
    hud.attack_pressed.connect(player.attack)
    hud.dodge_pressed.connect(player.dodge)
    hud.jump_pressed.connect(player.jump)
    hud.run_changed.connect(player.set_run_held)
    hud.hero_selected.connect(_select_hero)
    hud.set_status("Carregando modelos 3D do personagem e do guardião...")

    model_loader.load_model("male", player, 1.85)
    model_loader.load_model("dragon", boss, 3.35)

func _tune_cinematic_lighting() -> void:
    # Keep the warm late-afternoon sun, but reduce the flat ambient fill so
    # foliage, rocks and characters retain readable natural shadow depth.
    var world_env := get_node_or_null("ValeAtmosphere") as WorldEnvironment
    if world_env != null and world_env.environment != null:
        var env := world_env.environment
        env.ambient_light_energy = 0.46
        env.tonemap_exposure = 0.96
        env.adjustment_contrast = 1.15
        env.adjustment_saturation = 1.06
        env.fog_density = 0.0048
        env.fog_sun_scatter = 0.16

    var sun := get_node_or_null("LateAfternoonSun") as DirectionalLight3D
    if sun != null:
        sun.light_energy = 1.12
        sun.shadow_enabled = true
        sun.directional_shadow_max_distance = 88.0
        sun.angular_distance = 0.45
        sun.shadow_bias = 0.035
        sun.shadow_normal_bias = 1.0

    var bounce := get_node_or_null("OmniLight3D") as OmniLight3D
    if bounce != null:
        bounce.light_energy = 0.32
        bounce.omni_range = 24.0

func _configure_input() -> void:
    _ensure_action("move_left")
    _ensure_action("move_right")
    _ensure_action("move_forward")
    _ensure_action("move_back")
    _ensure_action("jump")
    _ensure_action("run")
    _ensure_action("attack")
    _ensure_action("dodge")
    _bind_key("move_left", KEY_A)
    _bind_key("move_left", KEY_LEFT)
    _bind_key("move_right", KEY_D)
    _bind_key("move_right", KEY_RIGHT)
    _bind_key("move_forward", KEY_W)
    _bind_key("move_forward", KEY_UP)
    _bind_key("move_back", KEY_S)
    _bind_key("move_back", KEY_DOWN)
    _bind_key("jump", KEY_SPACE)
    _bind_key("run", KEY_SHIFT)
    _bind_key("attack", KEY_F)
    _bind_key("dodge", KEY_Q)

func _ensure_action(action: String) -> void:
    if not InputMap.has_action(action):
        InputMap.add_action(action)

func _bind_key(action: String, key_code: Key) -> void:
    var event := InputEventKey.new()
    event.keycode = key_code
    InputMap.action_add_event(action, event)

func _select_hero(key: String) -> void:
    if model_loader != null and player != null and (key == "male" or key == "female"):
        selected_hero_key = key
        hud.set_status("Trocando para %s..." % ("guerreiro" if key == "male" else "guerreira"))
        model_loader.load_model(key, player, 1.85)

func _on_model_loaded(key: String, model: Node3D) -> void:
    if key == "male" or key == "female":
        # A slower previous download must not replace the character the player
        # selected most recently.
        if key != selected_hero_key:
            model.queue_free()
            return
        player.set_visual(model)
        if player.animation_player == null:
            hud.set_status("Modelo carregado, mas o arquivo 3D não contém animações. O personagem precisa de um rig e clipes reais.")
        else:
            hud.set_status("Personagem 3D e animações carregados. Explore o vale e enfrente o guardião.")
    elif key == "dragon":
        boss.set_visual(model)
        hud.set_status("O guardião do Véu despertou. Aproxime-se com cuidado.")

func _on_model_failed(key: String, message: String) -> void:
    push_warning("%s: %s" % [key, message])
    if hud != null:
        hud.set_status("Falha ao carregar %s. Verifique a conexão." % key)

func _spawn_magic(origin: Vector3, direction: Vector3) -> void:
    var projectile = MagicProjectile.new()
    projectile.direction = direction.normalized()
    add_child(projectile)
    projectile.global_position = origin

func _on_player_health_changed(current: float, maximum: float) -> void:
    if hud != null:
        hud.set_player_health(current, maximum)

func _on_boss_health_changed(current: float, maximum: float) -> void:
    if hud != null:
        hud.set_boss_health(current, maximum)

func _on_player_defeated() -> void:
    if hud != null:
        hud.show_defeat()

func _on_boss_defeated() -> void:
    if hud != null:
        hud.show_victory()
