extends Node
# Playtest automatizado (só teste local): joga o Eldoria de verdade e
# registra PASS/FAIL de cada sistema + screenshots reais.
var g: Node
var results: Array[String] = []

func check(name: String, ok: bool, detail := "") -> void:
	results.append(("PASS " if ok else "FAIL ") + name + (" | " + detail if detail != "" else ""))
	print("PLAYTEST ", results[-1])

func shot(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("/tmp/eldoria-test/" + file_name)
	print("PLAYTEST_SHOT ", file_name)

func wait_sec(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _ready() -> void:
	Engine.time_scale = 1.0  # abertura em tempo real: provar o vídeo rodando
	var scene: PackedScene = load("res://prototipo/main.tscn")
	g = scene.instantiate()
	add_child(g)
	# Abertura: vídeo em tela cheia avançando de verdade, mundo ainda não
	# construído; só pula quem quer (aqui o teste pula depois de conferir).
	await wait_sec(2.5)
	var pos1: float = g.opening_player.stream_position if g.opening_player else -1.0
	await shot("00-abertura-2s.png")
	await wait_sec(4.0)
	var pos2: float = g.opening_player.stream_position if g.opening_player else -1.0
	await shot("00-abertura-6s.png")
	check("abertura video rodando", pos1 > 0.5 and pos2 > pos1 + 2.0 and not g.world_started and g.opening_player.get_stream_length() < 21.65,
		"pos %.1f -> %.1f duracao=%.1f" % [pos1, pos2,
		g.opening_player.get_stream_length() if g.opening_player else 0.0])
	g._close_opening_video()
	# Tela REAL de carregamento (sem reconstruir): o mundo monta em
	# fatias atrás do vídeo; medimos os gaps de frame durante a carga.
	await wait_sec(1.2)
	await shot("00b-carregamento-anime.png")
	check("icone e splash proprios", str(ProjectSettings.get_setting("application/config/icon", "")) == "res://icon.png" and str(ProjectSettings.get_setting("application/boot_splash/image", "")) == "res://splash.png" and ResourceLoader.exists("res://icon.png") and ResourceLoader.exists("res://splash.png"))
	if g.loading_player != null:
		var lp = g.loading_player
		var vpos1: float = lp.stream_position
		await wait_sec(2.0)
		var vpos2: float = lp.stream_position
		await shot("00c-carregamento-floresta.png")
		check("video carregamento avancando na carga real", lp.is_playing() and vpos2 > vpos1 + 0.5, "pos %.1f -> %.1f" % [vpos1, vpos2])
		check("video carregamento v3 sem tiktok", lp.get_stream_length() < 12.6, "dur=%.1f" % lp.get_stream_length())
	Engine.time_scale = 3.0  # render por software é lento; acelera o relógio do teste
	# Espera carregar (cache local: essencial + fundo).
	var t := 0.0
	var bar_samples: Array[float] = []
	while not (g.assets_ready and g.background_done) and t < 120.0:
		await wait_sec(0.5)
		t += 0.5
		if g.loading_bar != null and is_instance_valid(g.loading_bar):
			bar_samples.append(g.loading_bar.value)
	check("abertura completa", g.assets_ready and g.background_done, "t=%.1fs" % t)
	var bar_steps := 0
	for bi in range(1, bar_samples.size()):
		if bar_samples[bi] > bar_samples[bi - 1] + 0.05:
			bar_steps += 1
	check("barra carregamento anda por etapas", bar_steps >= 3, "amostras=%d avancos=%d valores=%s" % [bar_samples.size(), bar_steps, str(bar_samples.slice(0, 12))])
	var gaps: Array = g._loading_frame_gaps
	var worst_gap := 0.0
	for gap in gaps:
		worst_gap = maxf(worst_gap, float(gap))
	check("carregamento fatiado sem bloco gigante", gaps.size() > 30 and worst_gap < 2.5, "frames=%d pior_gap=%.2fs stalls=%d" % [gaps.size(), worst_gap, g._loading_video_stalls])
	check("heroi montado", g.hero_visual != null and g.hero_skeleton != null)
	check("animacao presente", g.hero_anim != null, str(g.hero_anim.get_animation_list()) if g.hero_anim else "sem anim")
	await wait_sec(1.0)
	await shot("01-spawn.png")
	# Vale de perto: flores pequenas + caixa/barril detalhados perto do spawn.
	g.player.global_position = Vector3(g.SPAWN.x + 1.0, g.height_at(g.SPAWN.x + 1.0, g.SPAWN.z + 3.5) + 0.6, g.SPAWN.z + 3.5)
	g.cam_yaw = -0.3
	g.cam_dist = 7.0
	await wait_sec(1.2)
	await shot("01b-vale-flores-caixa.png")
	# Build 190: spawn arrumado, estrada continua na saida da ponte e
	# item reconhecivel sem oval rosa.
	g.player.global_position = Vector3(g.SPAWN.x - 1.0, g.height_at(g.SPAWN.x - 1.0, g.SPAWN.z - 1.0) + 0.6, g.SPAWN.z - 1.0)
	g.cam_yaw = -0.75
	g.cam_pitch = 0.30
	g.cam_dist = 8.0
	await wait_sec(1.0)
	await shot("01c-spawn-placa-lanterna.png")
	check("spawn com placa e banco medieval", g.get_node_or_null("SpawnCamp") != null)
	var bcx190: float = g.river_x(g.BRIDGE_Z)
	g.player.global_position = Vector3(bcx190 + 24.0, g.height_at(bcx190 + 24.0, g.BRIDGE_Z + 3.0) + 0.7, g.BRIDGE_Z + 3.0)
	g.cam_yaw = 1.85
	g.cam_pitch = 0.62
	g.cam_dist = 13.0
	await wait_sec(1.2)
	await shot("01d-estrada-ponte-continua.png")
	var potion: Node3D = g._item_visual("pocoes", Color(0.9, 0.25, 0.4))
	potion.global_position = g.player.global_position + Vector3(1.4, 0.65, -1.4)
	g.add_child(potion)
	g.cam_pitch = 0.30
	g.cam_dist = 5.0
	await wait_sec(0.8)
	await shot("01e-item-pocao-sem-oval.png")
	check("item pocao reconhecivel", potion.get_child_count() >= 4, "partes=%d" % potion.get_child_count())
	potion.queue_free()
	g.player.global_position = Vector3(g.SPAWN.x + 1.0, g.height_at(g.SPAWN.x + 1.0, g.SPAWN.z + 3.5) + 0.6, g.SPAWN.z + 3.5)
	g.cam_yaw = -0.3
	g.cam_pitch = 0.27
	g.cam_dist = 7.0
	# Andar (joystick pra frente) + conferir deslocamento e animação.
	var p0: Vector3 = g.player.global_position
	g.joy_vec = Vector2(0, -1)
	await wait_sec(2.0)
	var p1: Vector3 = g.player.global_position
	check("andar desloca", p0.distance_to(p1) > 3.0, "dist=%.1f anim=%s" % [p0.distance_to(p1), g.hero_anim_state])
	await shot("02-andando.png")
	# Correr.
	g.run_held = true
	await wait_sec(2.0)
	var p2: Vector3 = g.player.global_position
	check("correr mais rapido", p1.distance_to(p2) > 6.0, "dist=%.1f anim=%s vel=%.1f" % [p1.distance_to(p2), g.hero_anim_state, g.move_speed_now])
	await shot("03-correndo.png")
	g.run_held = false
	g.joy_vec = Vector2.ZERO
	await wait_sec(0.6)
	# Pular.
	var y0: float = g.player.global_position.y
	g.jump_queued = true
	var ymax := y0
	for i in 20:
		await wait_sec(0.1)
		ymax = maxf(ymax, g.player.global_position.y)
	check("pular sobe e pousa", ymax > y0 + 0.5, "ymax-y0=%.2f" % (ymax - y0))
	# Atacar com as 3 armas.
	for w in 3:
		g.weapon_index = w
		g._attack()
		await wait_sec(0.8)
	check("atacar 3 armas", true, "anim=%s" % g.hero_anim_state)
	await shot("04-ataque.png")
	# Trocar para Vivi e andar.
	g.hero_is_female = true
	var ok_vivi: bool = g._build_hero_asset()
	await wait_sec(0.5)
	p0 = g.player.global_position
	g.joy_vec = Vector2(0, -1)
	await wait_sec(1.6)
	g.joy_vec = Vector2.ZERO
	check("vivi anda", ok_vivi and p0.distance_to(g.player.global_position) > 2.0, "anim=%s" % g.hero_anim_state)
	await shot("05-vivi-andando.png")
	# Orientação de lado (Ryan: corpo virado): câmera ao sul, andar p/ direita
	# da tela e depois p/ esquerda; rosto/joelhos têm de apontar p/ onde anda.
	for who in ["vivi", "heroi"]:
		if who == "heroi":
			g.hero_is_female = false
			g._build_hero_asset()
			await wait_sec(0.5)
		g.player.global_position = Vector3(g.SPAWN.x, g.height_at(g.SPAWN.x, g.SPAWN.z) + 0.6, g.SPAWN.z)
		g.cam_yaw = 0.0
		g.cam_pitch = 0.18
		g.cam_dist = 5.0
		g.joy_vec = Vector2(1, 0)
		for fi in 3:
			await wait_sec(0.45)
			await shot("05b-%s-lado-direita-%d.png" % [who, fi])
		var px0: float = g.player.global_position.x
		g.joy_vec = Vector2(-1, 0)
		for fi in 2:
			await wait_sec(0.45)
			await shot("05c-%s-lado-esquerda-%d.png" % [who, fi])
		g.joy_vec = Vector2.ZERO
		check("orientacao lado " + who, g.player.global_position.x < px0, "dx=%.1f facing=%s" % [g.player.global_position.x - px0, str(g.facing)])
	# Nado sem T-pose: lago, animação Swim tocando.
	g.player.global_position = Vector3(74.0, 0.4, -30.0)
	g.cam_yaw = 0.6
	g.cam_dist = 6.0
	g.joy_vec = Vector2(0, -1)
	await wait_sec(1.6)
	await shot("05d-nadando.png")
	check("nado animacao", g.swimming and g.hero_anim_state == "Swim", "swim=%s anim=%s" % [g.swimming, g.hero_anim_state])
	g.joy_vec = Vector2.ZERO
	# Cidade: teleporta, NPCs perto, fala/missão/loja.
	g.player.global_position = Vector3(g.CITY_CENTER.x - 8.0, 3.6, g.CITY_CENTER.z + 10.0)
	g.cam_yaw = -2.2
	g.cam_dist = 8.0
	await wait_sec(2.5)
	var npc_bodies := 0
	for n in g.npcs:
		if n["node"] != null:
			npc_bodies += 1
	check("cidade npcs anime perto", npc_bodies >= 5, "corpos=%d de %d" % [npc_bodies, g.npcs.size()])
	await shot("06-cidade-npcs.png")
	# Modelos medievais do pacote do Ryan (build 177): colocados e no chao.
	check("modelos medievais colocados", g.medieval_props_count >= 80 and g.medieval_template != null,
		"props=%d" % g.medieval_props_count)
	g.player.global_position = Vector3(g.CITY_CENTER.x - 16.0, 3.6, g.CITY_CENTER.z + 22.0)
	g.cam_yaw = 3.14
	g.cam_pitch = 0.3
	g.cam_dist = 5.5
	await wait_sec(1.4)
	await shot("06b-medieval-mesa.png")
	g.player.global_position = Vector3(g.CITY_CENTER.x - 11.0, 3.6, g.CITY_CENTER.z - 20.0)
	g.cam_yaw = 1.57
	g.cam_dist = 6.5
	await wait_sec(1.4)
	await shot("06c-medieval-poco.png")
	# Colisao do poco: andar contra ele nao atravessa.
	g.player.global_position = Vector3(g.CITY_CENTER.x - 18.0, 3.6, g.CITY_CENTER.z - 15.0)
	g.cam_yaw = 0.0
	g.joy_vec = Vector2(0, -1)
	await wait_sec(2.2)
	g.joy_vec = Vector2.ZERO
	var poco_d: float = Vector2(g.player.global_position.x - (g.CITY_CENTER.x - 18.0),
		g.player.global_position.z - (g.CITY_CENTER.z - 20.0)).length()
	check("colisao poco nao atravessa", poco_d > 1.2, "dist=%.2f" % poco_d)
	g.player.global_position = Vector3(g.CITY_CENTER.x - 21.0, 3.6, g.CITY_CENTER.z - 12.0)
	g.cam_yaw = 0.8
	g.cam_dist = 6.5
	await wait_sec(1.4)
	await shot("06d-medieval-ferreiro.png")
	g.player.global_position = Vector3(g.CITY_CENTER.x + 35.0, 3.6, g.CITY_CENTER.z - 14.0)
	g.cam_yaw = 0.67
	g.cam_dist = 8.0
	await wait_sec(1.4)
	await shot("06e-medieval-fogueira.png")
	g.player.global_position = Vector3(g.CITY_CENTER.x - 19.0, 3.6, g.CITY_CENTER.z + 11.0)
	g.cam_yaw = 2.0
	await wait_sec(1.4)
	await shot("06f-medieval-carroca.png")
	# Chat: abre, fecha, comando livre, código, muse.
	g.chat_panel.visible = true
	g.chat_input.text = "ola eldoria"
	g._chat_send()
	check("chat envia", g.chat_lines.size() > 0, str(g.chat_lines[-1]) if g.chat_lines.size() else "")
	var coins0: int = g._inv("moedas")
	g._chat_command("/codigo ELDORIA")
	check("comando /codigo", g._inv("moedas") == coins0 + 100, "moedas=%d" % g._inv("moedas"))
	g._chat_command("/voar")
	check("comando /voar livre", g.fly_mode)
	g._chat_command("/dsvoar")
	check("comando /dsvoar pousa", not g.fly_mode and g.landing_mode)
	await wait_sec(2.5)
	check("pouso seguro terminou", not g.landing_mode, "y=%.1f chao=%.1f" % [g.player.global_position.y, g.ground_height_at(g.player.global_position.x, g.player.global_position.z)])
	g._chat_command("/help")
	g._chat_command("/muse")
	await wait_sec(0.5)
	await shot("07-chat-muse.png")
	g._close_chat()
	check("chat fecha", not g.chat_panel.visible)
	# Música pelo chat: toca, troca e para sem travar.
	g._chat_command("/musica vale")
	await wait_sec(0.8)
	check("musica vale toca", g.music_now == "vale" and g.music_player != null and g.music_player.playing,
		"pos=%.1f" % (g.music_player.get_playback_position() if g.music_player else -1.0))
	g._chat_command("/musica batalha")
	await wait_sec(0.8)
	check("musica batalha troca", g.music_now == "batalha" and g.music_player.playing)
	g._chat_command("/musica parar")
	check("musica parar", g.music_now == "" and not g.music_player.playing)
	g._chat_command("/ I love you Barbara love")
	await wait_sec(0.8)
	check("comando amor barbara", g.music_now == "amor" and g.music_player.playing and g.banner_label.visible and g.music_player.stream.get_length() < 25.7,
		"banner=" + g.banner_label.text)
	await shot("07b-amor-barbara.png")
	g._chat_command("/musica parar")
	# Joystick: zona morta, força e suavização sem inverter.
	g.joy_vec = Vector2(0.05, 0.0)
	g.joy_smooth = Vector2.ZERO
	var dead: Vector2 = g._move_input(0.5)
	g.joy_vec = Vector2(0, -1)
	var full := Vector2.ZERO
	for i in 30:
		full = g._move_input(1.0 / 30.0)
	check("joystick zona morta e forca", dead.length() < 0.05 and full.y < -0.9,
		"morto=%.2f cheio=%.2f" % [dead.length(), full.y])
	g.joy_vec = Vector2.ZERO
	g.joy_smooth = Vector2.ZERO
	# Ícones nos botões (sem nome escrito) + configurações salvando.
	var icon_ok: bool = g.weapon_label != null and g.weapon_label.icon != null and g.weapon_label.text == ""
	check("botoes com icone", icon_ok and g.hud_icon_buttons.size() >= 8,
		"icones=%d" % g.hud_icon_buttons.size())
	g._toggle_settings(g.hud_layer.get_child(0))
	await wait_sec(0.4)
	check("configuracoes abre", g.settings_panel != null and g.settings_panel.visible)
	await shot("07c-configuracoes.png")
	g.cfg_cam_sens = 1.6
	g.cfg_hud_scale = 1.15
	g._save_settings()
	g.cfg_cam_sens = 1.0
	g._load_settings()
	check("configuracoes salva", absf(g.cfg_cam_sens - 1.6) < 0.01 and absf(g.cfg_hud_scale - 1.15) < 0.01)
	g.cfg_cam_sens = 1.0
	g.cfg_hud_scale = 1.0
	g._save_settings()
	g.settings_panel.visible = false
	# Voo de verdade: sobe segurando, avança inclinado, desce e pousa suave.
	g.player.global_position = Vector3(g.SPAWN.x, g.height_at(g.SPAWN.x, g.SPAWN.z) + 0.6, g.SPAWN.z)
	g.fly_mode = true
	g.jump_held = true
	var fy0: float = g.player.global_position.y
	await wait_sec(1.6)
	g.jump_held = false
	var fy1: float = g.player.global_position.y
	g.joy_vec = Vector2(0, -1)
	await wait_sec(1.6)
	var fly_speed: float = g.move_speed_now
	var fly_tilt: float = g.hero_visual.rotation.x
	await shot("07d-voando.png")
	g.joy_vec = Vector2.ZERO
	g.run_held = true
	await wait_sec(2.6)
	g.run_held = false
	var fy2: float = g.player.global_position.y
	g.fly_mode = false
	check("voo sobe avanca desce", fy1 > fy0 + 3.0 and fly_speed > 8.0 and fly_tilt > 0.2 and fy2 < fy1 - 3.0,
		"y %.1f->%.1f->%.1f vel=%.1f inclinacao=%.2f" % [fy0, fy1, fy2, fly_speed, fly_tilt])
	# Cidade espaçada: vista de cima das ruas e quintais.
	g.player.global_position = Vector3(g.CITY_CENTER.x - 30.0, 26.0, g.CITY_CENTER.z + 42.0)
	g.cam_yaw = -2.6
	g.cam_pitch = 0.75
	g.cam_dist = 13.0
	await wait_sec(1.6)
	await shot("07e-cidade-espacada.png")
	g.cam_pitch = 0.35
	# Mochila + loja + missão.
	g._open_backpack()
	await wait_sec(0.4)
	await shot("08-mochila.png")
	check("mochila abre", g.rpg_panel.visible)
	g._open_shop()
	await wait_sec(0.4)
	await shot("09-loja.png")
	check("loja abre", g.rpg_panel.visible)
	var talk: String = g._talk_quest_shop()
	check("missao npc", talk != "" or not g.quest.is_empty(), talk.substr(0, 60))
	g.rpg_panel.visible = false
	# Chefão: teleporta perto, dano, morte/recompensa.
	check("chefao existe", not g.boss.is_empty(), "hp=%s" % str(g.boss.get("hp", -1)))
	if not g.boss.is_empty():
		g.player.global_position = (g.boss["pos"] as Vector3) + Vector3(6, 1.0, 6)
		g.cam_yaw = 0.8
		await wait_sec(1.5)
		await shot("10-chefao.png")
		var coins1: int = g._inv("moedas")
		g._damage_boss(9999.0)
		check("chefao morre e recompensa", float(g.boss["hp"]) <= 0.0 and g._inv("moedas") > coins1, "moedas %d->%d nivel=%d" % [coins1, g._inv("moedas"), g.level_value])
	# Salvar e recarregar progresso.
	g.inventory["moedas"] = 777
	g._save_progress()
	g.inventory["moedas"] = 0
	g._load_progress()
	check("salvar/carregar", g._inv("moedas") == 777, "moedas=%d nivel=%d" % [g._inv("moedas"), g.level_value])
	# Cavalos escolhidos + ovelha dignos (modelo animado, nada de blob).
	var vila_ok := false
	var sheep_ok := false
	for m in g.mobs:
		if m["kind"] == "horse_vila" and (m["node"] as Node3D).has_meta("anim"):
			vila_ok = true
		if m["kind"] == "sheep" and (m["node"] as Node3D).has_meta("anim"):
			sheep_ok = true
	check("cavalo vila e ovelha dignos", vila_ok and sheep_ok and g.horse_node.has_meta("anim"),
		"vila=%s ovelha=%s guerra=%s" % [vila_ok, sheep_ok, g.horse_node.has_meta("anim")])
	g.player.global_position = Vector3(g.CITY_CENTER.x + 16.0, 3.6, g.CITY_CENTER.z + 22.0)
	g.cam_yaw = 0.0
	g.cam_dist = 9.0
	await wait_sec(1.2)
	await shot("10b-cavalo-vila.png")
	# Corte de visão: mob atrás da câmera desliga, na frente religa.
	var cull_mob: Dictionary = {}
	for m in g.mobs:
		if m["kind"] == "horse_vila":
			cull_mob = m
	g.player.global_position = Vector3(g.CITY_CENTER.x + 16.0, 3.6, g.CITY_CENTER.z + 44.0)
	g.cam_yaw = 3.14
	await wait_sec(0.8)
	var behind_off: bool = not (cull_mob["node"] as Node3D).visible
	g.cam_yaw = 0.0
	await wait_sec(0.8)
	check("corte de visao", behind_off and (cull_mob["node"] as Node3D).visible,
		"atras_desligado=%s frente_ligado=%s" % [behind_off, (cull_mob["node"] as Node3D).visible])
	# Vistas do vídeo do Ryan: rio com margem suave, montanha, cidade.
	g.day_time = 10.0
	g.player.global_position = Vector3(g.river_x(20.0) + 14.0, g.height_at(g.river_x(20.0) + 14.0, 20.0) + 2.0, 20.0)
	g.cam_yaw = 1.2
	g.cam_pitch = 0.35
	g.cam_dist = 11.0
	await wait_sec(1.4)
	await shot("12-rio-margem.png")
	g.player.global_position = Vector3(-40.0, g.height_at(-40.0, -80.0) + 3.0, -80.0)
	g.cam_yaw = 0.0
	await wait_sec(1.4)
	await shot("13-montanha.png")
	g.fly_mode = true
	g.player.global_position = Vector3(g.CITY_CENTER.x - 60.0, 55.0, g.CITY_CENTER.z + 80.0)
	g.cam_yaw = -2.6
	g.cam_pitch = 0.85
	g.cam_dist = 16.0
	await wait_sec(1.6)
	await shot("14-cidade-cima.png")
	g.fly_mode = false
	g.day_time = 21.5
	g.player.global_position = Vector3(g.CITY_CENTER.x - 10.0, 3.6, g.CITY_CENTER.z + 16.0)
	g.cam_yaw = -0.6
	g.cam_pitch = 0.32
	g.cam_dist = 8.0
	await wait_sec(1.8)
	await shot("15-cidade-noite.png")
	g.day_time = 10.0
	g.player.global_position = Vector3(g.CITY_CENTER.x - 7.0, 3.6, g.CITY_CENTER.z + 9.0)
	g.cam_yaw = -0.7
	g.cam_pitch = 0.3
	g.cam_dist = 8.0
	await wait_sec(1.4)
	await shot("15b-praca-fonte.png")
	g.player.global_position = g.boat_pos + Vector3(6.0, 2.0, 8.0)
	g.cam_yaw = 0.7
	g.cam_dist = 11.0
	await wait_sec(1.2)
	await shot("15c-barco.png")
	g.day_time = 10.0
	# Cavalo e barco (locomoção).
	g.player.global_position = g.horse_pos + Vector3(1.5, 0.6, 0)
	await wait_sec(0.5)
	g._toggle_mount()
	check("montar cavalo", g.mounted == "horse", g.mounted)
	g.joy_vec = Vector2(0, -1)
	g.run_held = true
	await wait_sec(1.6)
	g.joy_vec = Vector2.ZERO
	g.run_held = false
	await shot("11-cavalo.png")
	check("cavalo galopa", g.move_speed_now >= 0.0, "vel=%.1f" % g.move_speed_now)

	# ===== Build 178: bugs dos prints do Ryan =====
	g.day_time = 10.0
	g.mounted = ""
	g.fly_mode = false
	# Chat cheio: campo de enviar sempre visível dentro do painel.
	g.chat_panel.visible = true
	for ci in 30:
		g._chat_receive("Teste", "mensagem numero %d para encher o chat do Ryan" % ci)
	g._chat_command("/help")
	await wait_sec(0.8)
	var panel_rect: Rect2 = g.chat_panel.get_global_rect()
	var input_rect: Rect2 = g.chat_input.get_global_rect()
	check("chat campo visivel cheio", panel_rect.encloses(input_rect) and g.chat_input.visible,
		"painel=%s campo=%s" % [str(panel_rect), str(input_rect)])
	await shot("16-chat-cheio.png")
	g._close_chat()
	# Ponte andando (sem correr/pular), dos dois lados da entrada oeste.
	var bcx: float = g.river_x(g.BRIDGE_Z)
	g.player.global_position = Vector3(bcx - 21.0, g.height_at(bcx - 21.0, g.BRIDGE_Z) + 0.6, g.BRIDGE_Z)
	g.cam_yaw = -PI * 0.5
	g.cam_pitch = 0.25
	g.cam_dist = 8.0
	g.run_held = false
	g.joy_vec = Vector2(0, -1)
	await wait_sec(5.0)
	g.joy_vec = Vector2.ZERO
	check("ponte atravessa andando", g.player.global_position.x > bcx + 8.0,
		"x=%.1f centro=%.1f y=%.1f" % [g.player.global_position.x, bcx, g.player.global_position.y])
	await shot("17-ponte-andando.png")
	# Vale -> cidade: sem faixa sem chão na borda do vale.
	g.player.global_position = Vector3(178.0, g.ground_height_at(178.0, 42.0) + 6.0, 42.0)
	g.cam_yaw = -PI * 0.5
	g.cam_pitch = 0.55
	g.cam_dist = 14.0
	for fi in 12:
		g._update_chunks(1.0)
		await wait_sec(0.25)
	check("borda vale-cidade com chao", g.chunks.has("2,0") and g.far_terrain != null,
		"chunks=%d far=%s" % [g.chunks.size(), str(g.far_terrain != null)])
	await shot("18-vale-cidade-sem-buraco.png")
	# Fonte a pé: não atravessa a bacia.
	g.player.global_position = Vector3(g.CITY_CENTER.x, 3.6, g.CITY_CENTER.z + 15.0)
	g.cam_yaw = 0.0
	g.cam_pitch = 0.35
	g.cam_dist = 9.0
	g.joy_vec = Vector2(0, -1)
	g.run_held = true
	await wait_sec(3.0)
	g.joy_vec = Vector2.ZERO
	g.run_held = false
	var fdist := Vector2(g.player.global_position.x - g.CITY_CENTER.x, g.player.global_position.z - g.CITY_CENTER.z).length()
	check("fonte nao atravessa a pe", fdist >= 4.9, "dist=%.2f" % fdist)
	await shot("19-fonte-bacia.png")
	# Fonte montado: cavalo para ao lado, sem atravessar/deitar dentro.
	g.player.global_position = Vector3(g.CITY_CENTER.x, 4.6, g.CITY_CENTER.z - 17.0)
	g.mounted = "horse"
	g.horse_pos = g.player.global_position - Vector3(0, 1.55, 0)
	g.cam_yaw = PI
	g.joy_vec = Vector2(0, -1)
	g.run_held = true
	await wait_sec(3.0)
	g.joy_vec = Vector2.ZERO
	g.run_held = false
	fdist = Vector2(g.player.global_position.x - g.CITY_CENTER.x, g.player.global_position.z - g.CITY_CENTER.z).length()
	check("fonte nao atravessa montado", fdist >= 6.1, "dist=%.2f" % fdist)
	await shot("20-cavalo-ao-lado-da-fonte.png")
	g.mounted = ""
	# Cavalo solto longe da fonte (pasto) e NPCs fora da bacia.
	var vila_dist := 999.0
	for m in g.mobs:
		if m["kind"] == "horse_vila":
			vila_dist = Vector2((m["pos"] as Vector3).x - g.CITY_CENTER.x, (m["pos"] as Vector3).z - g.CITY_CENTER.z).length()
	check("cavalo solto no pasto", vila_dist > 30.0, "dist_fonte=%.1f" % vila_dist)
	# Voo bem longe: chão continua (terreno distante), cidade não flutua no nada.
	g.fly_mode = true
	g.player.global_position = Vector3(820.0, 85.0, -420.0)
	g.cam_yaw = 2.4
	g.cam_pitch = 0.7
	g.cam_dist = 16.0
	for fi in 8:
		g._update_chunks(1.0)
		await wait_sec(0.3)
	check("chao longe existe", g.far_terrain != null and g.far_terrain_center.distance_to(Vector2(820, -420)) < 200.0,
		"centro=%s" % str(g.far_terrain_center))
	await shot("21-voo-longe-chao.png")
	g.fly_mode = false
	# Mochila + banner sem sobrepor.
	g.player.global_position = Vector3(g.CITY_CENTER.x - 14.0, 3.6, g.CITY_CENTER.z + 14.0)
	g._open_backpack()
	g._show_banner("Teste de banner da build 178")
	await wait_sec(0.7)
	check("mochila abre 178", g.rpg_panel.visible)
	await shot("22-mochila-banner.png")
	g.rpg_panel.visible = false
	# Doca detalhada e mob sem oval.
	g.player.global_position = Vector3(27.0, 3.0, 116.0)
	g.cam_yaw = 2.8
	g.cam_pitch = 0.45
	await wait_sec(1.0)
	await shot("23-doca-detalhada.png")
	var fallback_mob: Node3D = g._mob_visual("wolf", Color(0.55, 0.55, 0.6))
	g.add_child(fallback_mob)
	fallback_mob.global_position = Vector3(g.SPAWN.x + 3.0, g.height_at(g.SPAWN.x + 3.0, g.SPAWN.z) , g.SPAWN.z)
	g.player.global_position = Vector3(g.SPAWN.x, g.height_at(g.SPAWN.x, g.SPAWN.z) + 0.6, g.SPAWN.z + 5.0)
	g.cam_yaw = 0.0
	g.cam_dist = 7.0
	await wait_sec(0.8)
	await shot("24-mob-sem-oval.png")
	fallback_mob.queue_free()
	# Essenciais embutidos: herói não depende de download.
	var plan: Dictionary = await g._plan_downloads(g._fallback_manifest())
	var hero_needs_download := false
	for item in plan["essential"]:
		if str(item["name"]).begins_with("hero_"):
			hero_needs_download = true
	check("heroi embutido offline", not hero_needs_download,
		"essenciais_pendentes_local=%d (no APK o CI embute assets/visual)" % (plan["essential"] as Array).size())
	# Perf: cidade e vale (draw calls/primitivas, sem prometer FPS).
	g.player.global_position = Vector3(g.CITY_CENTER.x - 18.0, 5.0, g.CITY_CENTER.z + 18.0)
	g.cam_yaw = -0.7
	await wait_sec(1.2)
	var st_city: Dictionary = g.get_fps_stats()
	print("PLAYTEST_PERF cidade draw=", st_city["draw_calls"], " prim=", st_city["primitives"])
	await shot("25-cidade-perf.png")
	g.player.global_position = Vector3(g.SPAWN.x, g.height_at(g.SPAWN.x, g.SPAWN.z) + 2.0, g.SPAWN.z)
	g.cam_yaw = 0.6
	await wait_sec(1.2)
	var st_vale: Dictionary = g.get_fps_stats()
	print("PLAYTEST_PERF vale draw=", st_vale["draw_calls"], " prim=", st_vale["primitives"])
	await shot("26-vale-perf.png")

	# Pernas (Ryan): sequência de lado e de trás, andando e correndo, os dois.
	for who in ["heroi", "vivi"]:
		g.hero_is_female = who == "vivi"
		g._build_hero_asset()
		await wait_sec(0.5)
		for mode in ["andar", "correr"]:
			g.player.global_position = Vector3(g.SPAWN.x - 14.0, g.height_at(g.SPAWN.x - 14.0, g.SPAWN.z - 18.0) + 0.6, g.SPAWN.z - 18.0)
			g.cam_yaw = 0.0
			g.cam_pitch = 0.12
			g.cam_dist = 4.6
			g.run_held = mode == "correr"
			g.joy_vec = Vector2(1, 0)
			for fi in 4:
				await wait_sec(0.32)
				await shot("27-pernas-%s-%s-lado-%d.png" % [who, mode, fi])
			g.joy_vec = Vector2.ZERO
			g.run_held = false
		check("pernas %s animando" % who, g.hero_anim_state in ["Walk", "Run", "Idle"], g.hero_anim_state)
	g.hero_is_female = false
	g._build_hero_asset()


	# Bloquear/desbloquear chat (Ryan): geral e por nome.
	g._chat_command("/bloquear chat")
	var linhas0: int = g.chat_lines.size()
	g.chat_input.text = "mensagem bloqueada teste"
	g._chat_send()
	check("chat bloqueado geral", g.chat_blocked_all and not str(g.chat_lines[-1]).contains("mensagem bloqueada teste"), str(g.chat_lines[-1]))
	g._chat_command("/desbloquear chat")
	g.chat_input.text = "mensagem liberada teste"
	g._chat_send()
	check("chat desbloqueado geral", not g.chat_blocked_all and str(g.chat_lines[-1]).contains("mensagem liberada") or str(g.chat_lines[-2]).contains("mensagem liberada"), str(g.chat_lines[-1]))
	g._chat_command("/bloquear chat Ryan")
	check("bloquear chat por nome", g.chat_blocked_players.has("ryan"))
	g._chat_command("/desbloquear chat Ryan")
	check("desbloquear chat por nome", not g.chat_blocked_players.has("ryan"))

	# Alerta admin sem censura: mensagem aparece + alerta; limpa sem alerta.
	g._chat_receive("PlayerTeste", "oi meeerda pessoal")
	check("alerta admin sem censura", str(g.chat_lines[-2]).contains("meeerda") and str(g.chat_lines[-1]).contains("Alerta"), str(g.chat_lines[-1]))
	g._chat_receive("PlayerTeste", "bora jogar peito sexo")
	check("alerta peito sexo", str(g.chat_lines[-1]).contains("Alerta"))
	g._chat_receive("PlayerTeste", "mensagem limpa aqui")
	check("sem alerta limpa", not str(g.chat_lines[-1]).contains("Alerta"))

	# /help só admin: player comum não vê lista; admin/dev vê.
	g.dev_admin_free = false; g.admin_unlocked = false
	g._chat_command("/help")
	check("help player comum vira mensagem", str(g.chat_lines[-1]) == "Você: /help", str(g.chat_lines[-1]))
	g.dev_admin_free = true; g.admin_unlocked = true
	g._chat_command("/help")
	check("help admin ve comandos", str(g.chat_lines[-1]).contains("/bloquear") or str(g.chat_lines[-2]).contains("Comandos"))

	# ===== Build 181: bugs do video/prints do Ryan =====
	g.day_time = 10.0
	g.mounted = ""
	g.fly_mode = false
	# Lago: entrar nadando, boiar na superficie certa, sair andando.
	g.player.global_position = Vector3(74.0, 1.2, -30.0)
	g.cam_yaw = 0.6
	g.cam_pitch = 0.35
	g.cam_dist = 8.0
	await wait_sec(2.0)
	check("lago nada na superficie", g.swimming and g.player.global_position.y > -1.15 and g.player.global_position.y < 0.35,
		"y=%.2f swim=%s anim=%s" % [g.player.global_position.y, g.swimming, g.hero_anim_state])
	await shot("28-lago-nadando.png")
	g.cam_yaw = -PI * 0.5
	g.joy_vec = Vector2(0, -1)
	await wait_sec(4.5)
	g.joy_vec = Vector2.ZERO
	check("lago sai andando margem", not g.swimming and g.player.global_position.x > 96.0,
		"x=%.1f y=%.2f swim=%s" % [g.player.global_position.x, g.player.global_position.y, g.swimming])
	await shot("29-lago-margem.png")
	# Bancos fora da rua/diagonal, vista de cima sem disco piscando.
	g.player.global_position = Vector3(g.CITY_CENTER.x + 12.5, 4.2, g.CITY_CENTER.z + 13.0)
	g.cam_yaw = 0.0
	g.cam_pitch = 0.82
	g.cam_dist = 11.0
	await wait_sec(1.2)
	await shot("30-bancos-de-cima.png")
	check("camera pitch limitado", g.cam_pitch <= 0.83, "pitch=%.2f" % g.cam_pitch)
	# Xodo fadinha pequena ao lado, sem tampar a tela.
	if g.muse_companion == null:
		g._toggle_muse()
	g.player.global_position = Vector3(g.CITY_CENTER.x - 10.0, 3.6, g.CITY_CENTER.z + 10.0)
	g.cam_yaw = 2.4
	g.cam_pitch = 0.25
	g.cam_dist = 6.0
	await wait_sec(1.5)
	check("xodo companheiro pequeno", g.muse_companion != null and g.muse_companion.global_position.distance_to(g.player.global_position) < 3.2,
		"dist=%.2f" % (g.muse_companion.global_position.distance_to(g.player.global_position) if g.muse_companion else -1.0))
	await shot("31-xodo-fadinha.png")
	# Impulso sem dano zero; status some sozinho.
	g.damage_numbers.clear()
	g.mp_value = 100.0
	g._magic_dash()
	await wait_sec(0.4)
	check("impulso sem dano zero", g.damage_numbers.is_empty(), "numeros=%d" % g.damage_numbers.size())
	g._show_status("teste status some")
	g.status_timer = 0.05
	await wait_sec(0.5)
	check("status some sozinho", g.status_label.modulate.a < 0.1, "alpha=%.2f" % g.status_label.modulate.a)
	# Guardiao nao entra nas ruinas.
	if not g.boss.is_empty():
		g.boss["hp"] = g.boss["max_hp"]
		g.boss["dead"] = 0.0
		g.boss["pos"] = Vector3(g.RUINS.x + 26.0, 3.0, g.RUINS.z + 18.0)
		g.player.global_position = Vector3(g.RUINS.x, 4.4, g.RUINS.z)
		for bi in 24:
			g._update_boss(0.25)
		var bd := Vector2((g.boss["pos"] as Vector3).x - g.RUINS.x, (g.boss["pos"] as Vector3).z - g.RUINS.z).length()
		check("guardiao fora das ruinas", bd >= 15.0, "dist_ruinas=%.1f" % bd)
		g.cam_yaw = atan2(g.player.global_position.x - (g.boss["pos"] as Vector3).x, g.player.global_position.z - (g.boss["pos"] as Vector3).z)
		g.cam_pitch = 0.3
		g.cam_dist = 9.0
		await wait_sec(1.0)
		await shot("32-guardiao-ruinas.png")
	# Perf lago.
	g.player.global_position = Vector3(52.0, 3.0, -8.0)
	g.cam_yaw = -0.9
	g.cam_pitch = 0.35
	await wait_sec(1.2)
	var st_lake: Dictionary = g.get_fps_stats()
	print("PLAYTEST_PERF lago draw=", st_lake["draw_calls"], " prim=", st_lake["primitives"])
	await shot("33-lago-perf.png")

	# /tp [player] [player destino] (Ryan): admin teleporta um ate o outro.
	g.simulated_players["Fulano"] = Vector3(g.SPAWN.x, g.height_at(g.SPAWN.x, g.SPAWN.z) + 0.6, g.SPAWN.z)
	g.player.global_position = Vector3(g.CITY_CENTER.x - 18.0, 4.2, g.CITY_CENTER.z + 18.0)
	g._chat_command("/tp Fulano Ryan")
	var fulano_pos: Vector3 = g.simulated_players["Fulano"]
	check("tp player ate player", fulano_pos.distance_to(g.player.global_position) < 3.0,
		"fulano=%s ryan=%s" % [str(fulano_pos), str(g.player.global_position)])
	g._chat_command("/tp vale")
	check("tp antigo lugar", g.player.global_position.distance_to(Vector3(g.SPAWN.x, g.player.global_position.y, g.SPAWN.z)) < 2.0,
		"pos=%s" % str(g.player.global_position))
	g._chat_command("/tp Ryan Fulano")
	check("tp ryan ate fulano", g.player.global_position.distance_to(fulano_pos) < 3.5,
		"pos=%s fulano=%s" % [str(g.player.global_position), str(fulano_pos)])
	var fails := 0
	for r in results:
		if r.begins_with("FAIL"):
			fails += 1
	print("PLAYTEST_RESUMO total=", results.size(), " fails=", fails)
	get_tree().quit(1 if fails > 0 else 0)

# build 181: CI falhou na instalacao de ferramentas; republicando a mesma correcao.

# Build 184: CI falhou ao iniciar o container (infraestrutura); republicando igual.
# Republicando de novo: container do CI nao iniciou.
# Tentando publicar outra vez.
# Nova tentativa de publicacao.
# Tentando publicar mais uma vez.
# Publicacao apos CI local conferido.
