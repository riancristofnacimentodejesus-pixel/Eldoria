extends Control

signal attack_pressed
signal dodge_pressed
signal jump_pressed
signal hero_selected(key: String)
signal run_changed(pressed: bool)
signal inventory_action_requested(slot_index: int)
var inventory_slots: Array[Button] = []
var selected_inventory_slot := -1
var inventory_action_button: Button

var inventory_panel: PanelContainer
var inventory_open := false

var joystick_touch := -1
var joystick_vector := Vector2.ZERO
var joystick_center := Vector2.ZERO
var joystick_radius := 58.0
var status_label: Label
var player_bar: ProgressBar
var boss_bar: ProgressBar
var player_value_label: Label
var boss_value_label: Label
var quest_status_label: Label

func _ready() -> void:
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    _update_joystick_center()
    get_viewport().size_changed.connect(_update_joystick_center)
    _create_hud()
    _create_buttons()
    queue_redraw()

func _update_joystick_center() -> void:
    var view_size := get_viewport_rect().size
    joystick_center = Vector2(104.0, view_size.y - 108.0)
    queue_redraw()

func _draw() -> void:
    draw_circle(joystick_center, joystick_radius, Color(0.025, 0.055, 0.06, 0.54))
    draw_arc(joystick_center, joystick_radius, 0.0, TAU, 64, Color(0.82, 0.72, 0.48, 0.62), 2.0, true)
    draw_circle(joystick_center + joystick_vector * 48.0, 24.0, Color(0.78, 0.68, 0.43, 0.88))
    draw_arc(joystick_center + joystick_vector * 48.0, 24.0, 0.0, TAU, 40, Color(1.0, 0.91, 0.68, 0.95), 2.0, true)

func _input(event: InputEvent) -> void:
    var view_size := get_viewport_rect().size
    if event is InputEventScreenTouch:
        if event.pressed and joystick_touch == -1 and event.position.x < view_size.x * 0.38 and event.position.y > view_size.y * 0.48:
            joystick_touch = event.index
            _update_joystick(event.position)
            get_viewport().set_input_as_handled()
        elif not event.pressed and event.index == joystick_touch:
            joystick_touch = -1
            joystick_vector = Vector2.ZERO
            _apply_joystick_actions()
            queue_redraw()
            get_viewport().set_input_as_handled()
    elif event is InputEventScreenDrag and event.index == joystick_touch:
        _update_joystick(event.position)
        get_viewport().set_input_as_handled()

func _update_joystick(position: Vector2) -> void:
    var delta := position - joystick_center
    if delta.length() > joystick_radius:
        delta = delta.normalized() * joystick_radius
    joystick_vector = delta / joystick_radius
    _apply_joystick_actions()
    queue_redraw()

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

    quest_status_label = Label.new()
    quest_status_label.text = "MISSÕES  Sinais na margem: 0/3"
    quest_status_label.position = Vector2(22.0, 98.0)
    quest_status_label.size = Vector2(310.0, 34.0)
    quest_status_label.add_theme_font_size_override("font_size", 10)
    quest_status_label.add_theme_color_override("font_color", Color(0.83, 0.84, 0.72))
    quest_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    add_child(quest_status_label)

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

    var inventory_button := _make_button("INVENTÁRIO", -142.0, 58.0, 120.0, 42.0)
    inventory_button.name = "InventoryButton"
    inventory_button.anchor_top = 0.0
    inventory_button.anchor_bottom = 0.0
    inventory_button.offset_top = 108.0
    inventory_button.offset_bottom = 150.0
    inventory_button.tooltip_text = "Abrir ou fechar inventário"
    inventory_button.pressed.connect(_toggle_inventory)
    _create_inventory_panel()

func _create_inventory_panel() -> void:
    inventory_panel = PanelContainer.new()
    inventory_panel.name = "InventoryPanel"
    inventory_panel.anchor_left = 0.5
    inventory_panel.anchor_right = 0.5
    inventory_panel.anchor_top = 0.5
    inventory_panel.anchor_bottom = 0.5
    inventory_panel.offset_left = -230.0
    inventory_panel.offset_right = 230.0
    inventory_panel.offset_top = -220.0
    inventory_panel.offset_bottom = 220.0
    inventory_panel.visible = false
    inventory_panel.mouse_filter = Control.MOUSE_FILTER_STOP
    inventory_panel.z_index = 20
    var panel_style := StyleBoxFlat.new()
    panel_style.bg_color = Color(0.025, 0.045, 0.047, 0.97)
    panel_style.border_color = Color(0.76, 0.63, 0.38, 0.95)
    panel_style.set_border_width_all(2)
    panel_style.set_corner_radius_all(14)
    panel_style.content_margin_left = 18.0
    panel_style.content_margin_right = 18.0
    panel_style.content_margin_top = 14.0
    panel_style.content_margin_bottom = 14.0
    inventory_panel.add_theme_stylebox_override("panel", panel_style)
    add_child(inventory_panel)

    var layout := VBoxContainer.new()
    layout.add_theme_constant_override("separation", 12)
    inventory_panel.add_child(layout)
    var header := HBoxContainer.new()
    layout.add_child(header)
    var title := Label.new()
    title.text = "INVENTÁRIO"
    title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    title.add_theme_font_size_override("font_size", 19)
    title.add_theme_color_override("font_color", Color(0.94, 0.85, 0.65))
    header.add_child(title)
    var close_button := Button.new()
    close_button.text = "FECHAR"
    close_button.pressed.connect(_toggle_inventory)
    header.add_child(close_button)

    var subtitle := Label.new()
    subtitle.text = "Equipamentos e itens carregados"
    subtitle.add_theme_font_size_override("font_size", 12)
    subtitle.add_theme_color_override("font_color", Color(0.76, 0.81, 0.76))
    layout.add_child(subtitle)

    var slots := GridContainer.new()
    slots.columns = 5
    slots.size_flags_vertical = Control.SIZE_EXPAND_FILL
    slots.add_theme_constant_override("h_separation", 8)
    slots.add_theme_constant_override("v_separation", 8)
    layout.add_child(slots)
    for slot_index in range(30):
        var slot := Button.new()
        slot.custom_minimum_size = Vector2(76.0, 42.0)
        slot.text = "%02d\nVazio" % (slot_index + 1)
        slot.add_theme_font_size_override("font_size", 10)
        slot.focus_mode = Control.FOCUS_NONE
        slot.pressed.connect(_select_inventory_slot.bind(slot_index))
        var slot_style := StyleBoxFlat.new()
        slot_style.bg_color = Color(0.08, 0.105, 0.095, 0.96)
        slot_style.border_color = Color(0.36, 0.39, 0.31, 0.9)
        slot_style.set_border_width_all(1)
        slot_style.set_corner_radius_all(6)
        slot.add_theme_stylebox_override("normal", slot_style)
        slot.add_theme_stylebox_override("hover", slot_style)
        slot.add_theme_stylebox_override("pressed", slot_style)
        slots.add_child(slot)
        inventory_slots.append(slot)

    inventory_action_button = Button.new()
    inventory_action_button.text = "USAR / EQUIPAR ITEM SELECIONADO"
    inventory_action_button.custom_minimum_size.y = 34.0
    inventory_action_button.disabled = true
    inventory_action_button.pressed.connect(func():
        if selected_inventory_slot >= 0:
            inventory_action_requested.emit(selected_inventory_slot)
    )
    layout.add_child(inventory_action_button)

func _toggle_inventory() -> void:
    inventory_open = not inventory_open
    if inventory_panel != null:
        inventory_panel.visible = inventory_open

func _make_button(text_value: String, left: float, top: float, width: float, height: float) -> Button:
    var button := Button.new()
    button.text = text_value
    button.mouse_filter = Control.MOUSE_FILTER_STOP
    button.focus_mode = Control.FOCUS_NONE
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
    set_status("DERROTA — você foi vencido. Reinicie a expedição.")
 
func _select_inventory_slot(index: int) -> void:
    selected_inventory_slot = index
    if inventory_action_button == null:
        return
    var has_item := false
    if index >= 0 and index < inventory_slots.size():
        var lines := inventory_slots[index].text.split("\n")
        has_item = lines.size() > 1 and lines[1] != "Vazio"
    inventory_action_button.disabled = not has_item

func refresh_inventory(slot_data: Array, item_database: Dictionary, total_weight: float) -> void:
    for index in range(inventory_slots.size()):
        var button := inventory_slots[index]
        if index >= slot_data.size():
            button.text = "%02d\nVazio" % (index + 1)
            continue
        var entry: Dictionary = slot_data[index]
        var item_id := str(entry.get("item_id", ""))
        var amount := int(entry.get("amount", 0))
        if item_id.is_empty() or amount <= 0:
            button.text = "%02d\nVazio" % (index + 1)
        else:
            var definition: Dictionary = item_database.get(item_id, {})
            button.text = "%s\nx%d" % [str(definition.get("name", item_id)), amount]
    var subtitle := inventory_panel.get_child(0).get_child(1) as Label
    if subtitle != null:
        subtitle.text = "Peso carregado: %.1f kg | Toque em um item e use/equipe" % total_weight
    if selected_inventory_slot < 0 or selected_inventory_slot >= slot_data.size():
        inventory_action_button.disabled = true
    else:
        var selected_entry: Dictionary = slot_data[selected_inventory_slot]
        inventory_action_button.disabled = str(selected_entry.get("item_id", "")).is_empty() or int(selected_entry.get("amount", 0)) <= 0

func set_quest_status(value: String) -> void:
    if quest_status_label != null:
        quest_status_label.text = "MISSÕES  " + value
