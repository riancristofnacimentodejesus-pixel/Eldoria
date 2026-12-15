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
var hero_model_requested := false
var dragon_model_requested := false
var world_ready := false

func _ready() -> void:
    get_viewport().content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    if OS.has_feature("android"):
        DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
    _configure_input()

    var builder = WorldBuilder.new()
    builder.prepare(self)

    # JOGAVEL PRIMEIRO: heroi, camera e HUD nascem antes de qualquer
    # trabalho pesado. Nao existe tela de espera bloqueante: a build 160
    # congelava no "Chamando o heroi..." porque a importacao dos GLBs
    # travava a thread principal e nem o timer de 8s conseguia rodar.
    model_loader = ModelLoader.new()
    model_loader.name = "RuntimeModelLoader"
    add_child(model_loader)
    model_loader.model_loaded.connect(_on_model_loaded)
    model_loader.model_failed.connect(_on_model_failed)

    player = PlayerController.new()
    player.name = "Player"
    player.position = Vector3(14.0, builder.get_height(14.0, 92.0) + 0.35, 92.0)
    add_child(player)
    _add_placeholder(player, Color(0.85, 0.68, 0.35), 0.38, 1.82)
    player.attack_requested.connect(_spawn_magic)
    player.health_changed.connect(_on_player_health_changed)
    player.defeated.connect(_on_player_defeated)
    player.respawned.connect(_on_player_respawned)

    boss = BossController.new()
    boss.name = "VeilDragon"
    boss.position = Vector3(22.0, builder.get_height(22.0, -28.0) + 1.05, -24.5)
    boss.target = player
    add_child(boss)
    _add_placeholder(boss, Color(0.45, 0.30, 0.65), 1.05, 3.6)
    boss.health_changed.connect(_on_boss_health_changed)
    boss.defeated.connect(_on_boss_defeated)

    var camera_rig = FollowCamera.new()
    camera_rig.name = "ThirdPersonCameraRig"
    camera_rig.target = player
    add_child(camera_rig)
    player.movement_camera = camera_rig.camera
    var focus := player.global_position + Vector3(0.0, 1.25, 0.0)
    camera_rig.camera.global_position = focus + Vector3(0.0, 3.2, 8.2)
    camera_rig.camera.look_at(focus, Vector3.UP)

    var hud_layer := CanvasLayer.new()
    hud_layer.name = "GameHUDLayer"
    hud_layer.layer = 5
    add_child(hud_layer)
    hud = TouchControls.new()
    hud_layer.add_child(hud)
    hud.attack_pressed.connect(player.attack)
    hud.dodge_pressed.connect(player.dodge)
    hud.jump_pressed.connect(player.jump)
    hud.run_changed.connect(player.set_run_held)
    hud.hero_selected.connect(_select_hero)
    hud.restart_pressed.connect(_restart_expedition)
    hud.set_status("Explore o vale! O cenario termina de nascer ao seu redor.")
    await get_tree().process_frame
    await get_tree().process_frame

    # Mundo nasce em etapas, um respiro por etapa, com o jogo ja jogavel.
    for step in builder.build_steps():
        step[1].call()
        await get_tree().process_frame
    world_ready = true
    hud.set_status("Vale pronto. Siga a trilha ate a ponte e as ruinas.")

    # Modelos pesados SO depois, um de cada vez e fora da abertura:
    # heroi apos 2s de jogo rodando; dragao so quando o jogador
    # se aproximar das ruinas (ver _process). Se um modelo travar a
    # importacao, o placeholder jogavel continua no lugar dele.
    await get_tree().create_timer(2.0).timeout
    if not hero_model_requested:
        hero_model_requested = true
        model_loader.load_model("male", player, 1.85)

func _process(_delta: float) -> void:
    if world_ready and not dragon_model_requested and player != null and boss != null:
        if player.global_position.distance_to(boss.global_position) < 55.0:
            dragon_model_requested = true
            model_loader.load_model("dragon", boss, 3.35)

func _add_placeholder(parent: Node3D, color: Color, radius: float, height: float) -> void:
    # Cápsula simples enquanto o modelo 3D não chega: o herói e o dragão
    # nunca ficam invisíveis esperando o carregamento.
    var mesh := CapsuleMesh.new()
    mesh.radius = radius
    mesh.height = height
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.emission_enabled = true
    material.emission = color * 0.9
    mesh.material = material
    var instance := MeshInstance3D.new()
    instance.name = "PlaceholderVisual"
    instance.mesh = mesh
    instance.position.y = height * 0.5
    parent.add_child(instance)

func _remove_placeholder(parent: Node3D) -> void:
    if parent == null:
        return
    var placeholder := parent.get_node_or_null("PlaceholderVisual")
    if placeholder != null:
        placeholder.queue_free()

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
    hero_model_requested = true
    if model_loader != null and player != null:
        hud.set_status("Trocando para %s..." % ("guerreiro" if key == "male" else "guerreira"))
        model_loader.load_model(key, player, 1.85)

func _on_model_loaded(key: String, model: Node3D) -> void:
    if key == "male" or key == "female":
        _remove_placeholder(player)
        player.set_visual(model)
        hud.set_status("Personagem 3D carregado. Explore o vale e enfrente o guardião.")
    elif key == "dragon":
        _remove_placeholder(boss)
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

func _restart_expedition() -> void:
    if player != null:
        player.respawn(true)

func _on_player_respawned() -> void:
    if hud != null:
        hud.hide_defeat()
        hud.set_status("Você voltou ao início do vale. Explore e enfrente o guardião.")

func _on_boss_defeated() -> void:
    if hud != null:
        hud.show_victory()

