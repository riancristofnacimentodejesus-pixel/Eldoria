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
var loading_layer: CanvasLayer
var loading_label: Label
var pending_models := 0

func _ready() -> void:
    get_viewport().content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    if OS.has_feature("android"):
        DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)

    _configure_input()

    # Tela de carregamento PRIMEIRO, e só depois o trabalho pesado.
    # Antes, cenário + modelos eram construídos/carregados de forma
    # síncrona dentro do _ready, antes do primeiro frame: no Android
    # fraco o jogo abria e ficava só na tela preta, sem HUD nem aviso.
    _show_loading("Eldoria — Crônicas do Véu")
    await get_tree().process_frame
    await get_tree().process_frame

    var builder = WorldBuilder.new()
    builder.prepare(self)
    for step in builder.build_steps():
        _set_loading(step[0])
        await get_tree().process_frame
        step[1].call()
        await get_tree().process_frame

    _set_loading("Chamando o herói e o guardião...")
    await get_tree().process_frame

    model_loader = ModelLoader.new()
    model_loader.name = "RuntimeModelLoader"
    add_child(model_loader)
    model_loader.model_loaded.connect(_on_model_loaded)
    model_loader.model_failed.connect(_on_model_failed)

    player = PlayerController.new()
    player.name = "Player"
    # Spawn na margem leste, sobre a trilha e longe do rio: o ponto antigo
    # (0, 102) caía dentro do leito do rio, com a câmera embaixo da água.
    player.position = Vector3(14.0, builder.get_height(14.0, 92.0) + 0.35, 92.0)
    add_child(player)
    _add_placeholder(player, Color(0.85, 0.68, 0.35), 0.38, 1.82)
    player.attack_requested.connect(_spawn_magic)
    player.health_changed.connect(_on_player_health_changed)
    player.defeated.connect(_on_player_defeated)
    player.respawned.connect(_on_player_respawned)

    boss = BossController.new()
    boss.name = "VeilDragon"
    # Sobre o piso interno das ruínas, ao sul do altar, sem nascer
    # embutido nos colisores do altar/fundação.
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
    # Câmera já nasce atrás do herói, olhando para ele: nada de primeiro
    # frame na origem do mapa voando até o jogador.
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
    hud.set_status("Carregando modelos 3D do personagem e do guardião...")

    # Modelos carregam em segundo plano; a tela de carregamento sai
    # quando os dois terminarem (ou falharem, ou passar do tempo limite).
    pending_models = 2
    model_loader.load_model("male", player, 1.85)
    model_loader.load_model("dragon", boss, 3.35)
    _loading_timeout()

func _show_loading(text: String) -> void:
    loading_layer = CanvasLayer.new()
    loading_layer.name = "LoadingLayer"
    loading_layer.layer = 10
    add_child(loading_layer)
    var background := ColorRect.new()
    background.color = Color(0.035, 0.07, 0.06, 0.35)
    background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    loading_layer.add_child(background)
    loading_label = Label.new()
    loading_label.text = text
    loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    loading_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    loading_label.add_theme_font_size_override("font_size", 30)
    loading_label.add_theme_color_override("font_color", Color(0.91, 0.84, 0.65))
    # Faixa no topo, nao tela cheia: o veu escuro antigo (alfa 0.88)
    # cobria o HUD e deixava o vale quase preto atras do texto.
    loading_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
    loading_label.offset_top = 24.0
    loading_label.offset_bottom = 150.0
    loading_layer.add_child(loading_label)

func _set_loading(text: String) -> void:
    if loading_label != null:
        loading_label.text = "Eldoria — Crônicas do Véu\n\n" + text

func _hide_loading() -> void:
    if loading_layer != null and is_instance_valid(loading_layer):
        loading_layer.queue_free()
    loading_layer = null
    loading_label = null

func _loading_timeout() -> void:
    await get_tree().create_timer(8.0).timeout
    if loading_layer != null:
        # Nunca prender o jogador numa tela de espera: se algum modelo
        # demorar demais, libera o jogo (com os placeholders) e avisa.
        _hide_loading()
        if hud != null:
            hud.set_status("Você já pode explorar o vale; os modelos terminam de carregar em segundo plano.")

func _model_finished() -> void:
    pending_models = maxi(0, pending_models - 1)
    if pending_models == 0:
        _hide_loading()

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
    _model_finished()

func _on_model_failed(key: String, message: String) -> void:
    push_warning("%s: %s" % [key, message])
    if hud != null:
        hud.set_status("Falha ao carregar %s. Verifique a conexão." % key)
    _model_finished()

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
