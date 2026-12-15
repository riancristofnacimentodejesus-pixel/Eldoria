extends Control

signal attack_pressed
signal dodge_pressed
signal jump_pressed
signal hero_selected(key: String)
signal run_changed(pressed: bool)
signal restart_pressed

var joystick_touch := -1
var joystick_vector := Vector2.ZERO
var joystick_center := Vector2.ZERO
var joystick_radius := 58.0
var status_label: Label
var player_bar: ProgressBar
var boss_bar: ProgressBar
var player_value_label: Label
var boss_value_label: Label
var restart_button: Button

func _ready() -> void:
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    _apply_safe_area()
    get_tree().root.size_changed.connect(_apply_safe_area)
    _create_hud()
    _create_buttons()
    queue_redraw()

func _apply_safe_area() -> void:
    # Recua o HUD inteiro para dentro da área segura (notch, bordas
    # arredondadas). Filhos ancorados acompanham; o desenho e o toque
    # do joystick usam coordenadas locais deste Control.
    var window_size := Vector2(DisplayServer.window_get_size())
    if window_size.x <= 0.0 or window_size.y <= 0.0:
        return
    var safe := DisplayServer.get_display_safe_area()
    if safe.size.x <= 0 or safe.size.y <= 0:
        return
    var viewport_size := get_viewport_rect().size
    # Trava de segurança: se a área segura vier em outra orientação ou
    # com valores absurdos, ignorar — HUD fora da tela é pior que notch.
    if safe.size.x < window_size.x * 0.6 or safe.size.y < window_size.y * 0.6:
        offset_left = 0.0
        offset_top = 0.0
        offset_right = 0.0
        offset_bottom = 0.0
        queue_redraw()
        return
    var scale := viewport_size / window_size
    var max_inset_x := viewport_size.x * 0.08
    var max_inset_y := viewport_size.y * 0.08
    offset_left = clampf(safe.position.x * scale.x, 0.0, max_inset_x)
    offset_top = clampf(safe.position.y * scale.y, 0.0, max_inset_y)
    offset_right = -clampf((window_size.x - safe.end.x) * scale.x, 0.0, max_inset_x)
    offset_bottom = -clampf((window_size.y - safe.end.y) * scale.y, 0.0, max_inset_y)
    queue_redraw()

func _process(_delta: float) -> void:
    queue_redraw()

func _draw() -> void:
    joystick_center = Vector2(104.0, size.y - 108.0)
    draw_circle(joystick_center, joystick_radius, Color(0.025, 0.055, 0.06, 0.54))
    draw_arc(joystick_center, joystick_radius, 0.0, TAU, 64, Color(0.82, 0.72, 0.48, 0.62), 2.0, true)
    draw_circle(joystick_center + joystick_vector * 48.0, 24.0, Color(0.78, 0.68, 0.43, 0.88))
    draw_arc(joystick_center + joystick_vector * 48.0, 24.0, 0.0, TAU, 40, Color(1.0, 0.91, 0.68, 0.95), 2.0, true)

func _input(event: InputEvent) -> void:
    if event is InputEventScreenTouch:
        var local_position := event.position - global_position
        if event.pressed and joystick_touch == -1 and local_position.x < size.x * 0.34 and local_position.y > size.y * 0.54:
            joystick_touch = event.index
            _update_joystick(local_position)
            get_viewport().set_input_as_handled()
        elif not event.pressed and event.index == joystick_touch:
            joystick_touch = -1
            joystick_vector = Vector2.ZERO
            _apply_joystick_actions()
            get_viewport().set_input_as_handled()
    elif event is InputEventScreenDrag and event.index == joystick_touch:
        _update_joystick(event.position - global_position)
        get_viewport().set_input_as_handled()

func _update_joystick(position: Vector2) -> void:
    var delta := position - joystick_center
    if delta.length() > joystick_radius:
        delta = delta.normalized() * joystick_radius
    joystick_vector = delta / joystick_radius
    _apply_joystick_actions()

func _apply_joystick_actions() -> void:
    _set_action("move_left", maxf(0.0, -joystick_vector.x))
    _set_action("move_right", maxf(0.0, joystick_vector.x))
    _set_action("move_forward", maxf(0.0, -joystick_vector.y))
    _set_action("move_back", maxf(0.0, joystick_vector.y))

func _set_action(action: String, strength: float) -> void:
    if strength > 0.12:
        Input.action_press(action, strength)
    else:
        Input.action_release(action)

func _create_hud() -> void:
    var title := Label.new()
    title.text = "CRÔNICAS DO VÉU  /  VALE DO VÉU"
    title.position = Vector2(20.0, 14.0)
    title.add_theme_font_size_override("font_size", 18)
    title.add_theme_color_override("font_color", Color(0.91, 0.84, 0.65))
    add_child(title)

    status_label = Label.new()
    status_label.text = "Preparando a expedição..."
    status_label.position = Vector2(22.0, 40.0)
    status_label.add_theme_font_size_override("font_size", 12)
    status_label.add_theme_color_override("font_color", Color(0.80, 0.85, 0.78))
    add_child(status_label)

    player_value_label = Label.new()
    player_value_label.text = "VITALIDADE  100 / 100"
    player_value_label.position = Vector2(22.0, 66.0)
    player_value_label.add_theme_font_size_override("font_size", 11)
    player_value_label.add_theme_color_override("font_color", Color(0.91, 0.84, 0.65))
    add_child(player_value_label)

    player_bar = ProgressBar.new()
    player_bar.position = Vector2(22.0, 84.0)
    player_bar.size = Vector2(220.0, 9.0)
    player_bar.max_value = 100.0
    player_bar.value = 100.0
    player_bar.show_percentage = false
    add_child(player_bar)

    boss_value_label = Label.new()
    boss_value_label.text = "GUARDIÃO  300 / 300"
    boss_value_label.anchor_left = 1.0
    boss_value_label.anchor_right = 1.0
    boss_value_label.offset_left = -244.0
    boss_value_label.offset_right = -22.0
    boss_value_label.offset_top = 18.0
    boss_value_label.offset_bottom = 38.0
    boss_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    boss_value_label.add_theme_font_size_override("font_size", 11)
    boss_value_label.add_theme_color_override("font_color", Color(0.91, 0.84, 0.65))
    add_child(boss_value_label)

    boss_bar = ProgressBar.new()
    boss_bar.anchor_left = 1.0
    boss_bar.anchor_right = 1.0
    boss_bar.offset_left = -244.0
    boss_bar.offset_right = -22.0
    boss_bar.offset_top = 40.0
    boss_bar.offset_bottom = 49.0
    boss_bar.max_value = 300.0
    boss_bar.value = 300.0
    boss_bar.show_percentage = false
    add_child(boss_bar)

func _create_buttons() -> void:
    var male_button := _make_button("GUERREIRO", -270.0, 16.0, 112.0, 38.0)
    male_button.anchor_top = 0.0
    male_button.anchor_bottom = 0.0
    male_button.offset_top = 58.0
    male_button.offset_bottom = 96.0
    male_button.pressed.connect(func(): hero_selected.emit("male"))
    var female_button := _make_button("GUERREIRA", -150.0, 16.0, 112.0, 38.0)
    female_button.anchor_top = 0.0
    female_button.anchor_bottom = 0.0
    female_button.offset_top = 58.0
    female_button.offset_bottom = 96.0
    female_button.pressed.connect(func(): hero_selected.emit("female"))

    var dodge_button := _make_button("ESQUIVA", -204.0, -102.0, 82.0, 70.0)
    dodge_button.pressed.connect(func(): dodge_pressed.emit())
    var attack_button := _make_button("MAGIA", -112.0, -118.0, 88.0, 86.0)
    attack_button.pressed.connect(func(): attack_pressed.emit())
    var jump_button := _make_button("PULAR", -204.0, -176.0, 82.0, 62.0)
    jump_button.pressed.connect(func(): jump_pressed.emit())

    var run_button := _make_button("CORRER", -296.0, -102.0, 82.0, 70.0)
    run_button.button_down.connect(func(): run_changed.emit(true))
    run_button.button_up.connect(func(): run_changed.emit(false))

    # Botão de reiniciar: só aparece na tela de derrota, no centro.
    restart_button = Button.new()
    restart_button.text = "REINICIAR EXPEDIÇÃO"
    restart_button.anchor_left = 0.5
    restart_button.anchor_right = 0.5
    restart_button.anchor_top = 0.5
    restart_button.anchor_bottom = 0.5
    restart_button.offset_left = -120.0
    restart_button.offset_right = 120.0
    restart_button.offset_top = 24.0
    restart_button.offset_bottom = 84.0
    restart_button.add_theme_font_size_override("font_size", 16)
    restart_button.add_theme_color_override("font_color", Color(0.94, 0.87, 0.69))
    var restart_style := StyleBoxFlat.new()
    restart_style.bg_color = Color(0.035, 0.065, 0.065, 0.92)
    restart_style.border_color = Color(0.76, 0.63, 0.38, 0.95)
    restart_style.set_border_width_all(2)
    restart_style.set_corner_radius_all(14)
    restart_button.add_theme_stylebox_override("normal", restart_style)
    restart_button.add_theme_stylebox_override("hover", restart_style)
    restart_button.add_theme_stylebox_override("pressed", restart_style)
    restart_button.visible = false
    restart_button.pressed.connect(func(): restart_pressed.emit())
    add_child(restart_button)

func _make_button(text_value: String, left: float, top: float, width: float, height: float) -> Button:
    var button := Button.new()
    button.text = text_value
    button.anchor_left = 1.0
    button.anchor_right = 1.0
    button.anchor_top = 1.0
    button.anchor_bottom = 1.0
    button.offset_left = left
    button.offset_right = left + width
    button.offset_top = top
    button.offset_bottom = top + height
    button.add_theme_font_size_override("font_size", 11)
    button.add_theme_color_override("font_color", Color(0.94, 0.87, 0.69))
    var style := StyleBoxFlat.new()
    style.bg_color = Color(0.035, 0.065, 0.065, 0.88)
    style.border_color = Color(0.76, 0.63, 0.38, 0.88)
    style.set_border_width_all(1)
    style.set_corner_radius_all(12)
    style.content_margin_left = 8.0
    style.content_margin_right = 8.0
    style.content_margin_top = 6.0
    style.content_margin_bottom = 6.0
    button.add_theme_stylebox_override("normal", style)
    button.add_theme_stylebox_override("hover", style)
    button.add_theme_stylebox_override("pressed", style)
    add_child(button)
    return button

func set_status(value: String) -> void:
    if status_label != null:
        status_label.text = value

func set_player_health(current: float, maximum: float) -> void:
    if player_bar == null:
        return
    player_bar.max_value = maximum
    player_bar.value = current
    player_value_label.text = "VITALIDADE  %d / %d" % [roundi(current), roundi(maximum)]

func set_boss_health(current: float, maximum: float) -> void:
    if boss_bar == null:
        return
    boss_bar.max_value = maximum
    boss_bar.value = current
    boss_value_label.text = "GUARDIÃO  %d / %d" % [roundi(current), roundi(maximum)]

func show_victory() -> void:
    set_status("VITÓRIA — o guardião do Véu foi derrotado.")

func show_defeat() -> void:
    set_status("DERROTA — você foi vencido. Toque em REINICIAR para voltar ao início do vale.")
    if restart_button != null:
        restart_button.visible = true

func hide_defeat() -> void:
    if restart_button != null:
        restart_button.visible = false
