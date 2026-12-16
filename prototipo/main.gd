extends Node3D
## Eldoria — visual v3
## Primeira abertura: tela de carregamento em tela cheia cobre o jogo até
## os assets essenciais (personagem, árvores, ruínas, texturas do terreno)
## estarem prontos — nada de cápsula azul em mapa vazio. Downloads em
## paralelo (6 simultâneos), por prioridade, com progresso real em bytes.
## Atualização de conteúdo sem reinstalar o APK: manifesto JSON versionado
## no GitHub; só arquivos novos/alterados (sha256 diferente) baixam para
## user://eldoria_content/. Assets embutidos em res:// com hash igual ao
## do manifesto têm prioridade e não baixam nada. O restante (não
## essencial) entra em segundo plano depois que o jogo abre.
## Limite honesto: isto atualiza CONTEÚDO (modelos/texturas). Mudança de
## código do jogo continua exigindo APK novo.

signal loading_retry_requested

## Arte da tela de carregamento desenhada com formas (sem depender de
## nenhum asset baixado): céu em gradiente, lua, montanhas, rio e pinheiros.
class LoadingArt:
	extends Control
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)
	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 10.0 or h < 10.0:
			return
		# Céu: gradiente do azul-noite ao dourado do horizonte.
		var top := Color(0.05, 0.10, 0.28)
		var mid := Color(0.16, 0.34, 0.62)
		var low := Color(0.98, 0.72, 0.42)
		var bands := 48
		for i in bands:
			var t := float(i) / float(bands - 1)
			var c := top.lerp(mid, clampf(t * 1.7, 0.0, 1.0)).lerp(low, clampf((t - 0.55) * 2.4, 0.0, 1.0))
			draw_rect(Rect2(0, h * t, w, h / bands + 1.0), c)
		# Estrelas (posições fixas pseudo-aleatórias).
		var rng := RandomNumberGenerator.new()
		rng.seed = 4242
		for i in 110:
			var sx := rng.randf() * w
			var sy := rng.randf() * h * 0.42
			var a := clampf(1.0 - sy / (h * 0.42), 0.0, 1.0) * rng.randf_range(0.35, 0.95)
			draw_circle(Vector2(sx, sy), rng.randf_range(1.0, 2.2), Color(1, 1, 1, a))
		# Lua com halo.
		var moon := Vector2(w * 0.80, h * 0.20)
		draw_circle(moon, h * 0.085, Color(1.0, 0.95, 0.80, 0.18))
		draw_circle(moon, h * 0.055, Color(1.0, 0.96, 0.85, 0.95))
		draw_circle(moon + Vector2(h * 0.022, -h * 0.012), h * 0.047, Color(0.13, 0.27, 0.52, 0.85))
		# Montanhas ao fundo e colinas.
		var far := PackedVector2Array()
		var peaks := [0.52, 0.34, 0.46, 0.28, 0.44, 0.36, 0.50, 0.40, 0.54]
		for i in peaks.size():
			far.append(Vector2(w * float(i) / float(peaks.size() - 1), h * peaks[i]))
		far.append(Vector2(w, h))
		far.append(Vector2(0, h))
		draw_colored_polygon(far, Color(0.14, 0.24, 0.42, 0.92))
		var near := PackedVector2Array()
		var hills := [0.66, 0.58, 0.64, 0.56, 0.63, 0.59, 0.67]
		for i in hills.size():
			near.append(Vector2(w * float(i) / float(hills.size() - 1), h * hills[i]))
		near.append(Vector2(w, h))
		near.append(Vector2(0, h))
		draw_colored_polygon(near, Color(0.10, 0.30, 0.22, 0.97))
		# Rio serpenteando até o horizonte.
		var river := PackedVector2Array([
			Vector2(w * 0.44, h), Vector2(w * 0.50, h * 0.80), Vector2(w * 0.47, h * 0.68),
			Vector2(w * 0.52, h * 0.60), Vector2(w * 0.55, h * 0.60), Vector2(w * 0.52, h * 0.70),
			Vector2(w * 0.58, h * 0.82), Vector2(w * 0.64, h)])
		draw_colored_polygon(river, Color(0.55, 0.78, 0.98, 0.75))
		# Chão escuro na base (atrás da barra de progresso).
		draw_rect(Rect2(0, h * 0.86, w, h * 0.14), Color(0.04, 0.10, 0.10, 0.88))
		# Pinheiros em silhueta nas laterais.
		for spec in [[0.06, 0.86, 0.30], [0.13, 0.88, 0.22], [0.02, 0.90, 0.18],
				[0.94, 0.86, 0.30], [0.87, 0.88, 0.22], [0.98, 0.90, 0.18]]:
			var bx: float = w * spec[0]
			var by: float = h * spec[1]
			var th: float = h * spec[2]
			var tw := th * 0.34
			var pine_col := Color(0.05, 0.16, 0.13, 0.98)
			draw_rect(Rect2(bx - tw * 0.06, by - th * 0.18, tw * 0.12, th * 0.18), pine_col)
			for layer in 3:
				var ly := by - th * (0.14 + 0.26 * layer)
				var lw := tw * (1.0 - 0.26 * layer)
				draw_colored_polygon(PackedVector2Array([
					Vector2(bx - lw * 0.5, ly), Vector2(bx + lw * 0.5, ly),
					Vector2(bx, ly - th * 0.34)]), pine_col)

const WORLD_SIZE := 360.0
const GRID := 192
const SPAWN := Vector3(30.0, 0.0, 74.0)
const RUINS := Vector3(-58.0, 0.0, 4.0)
const BRIDGE_Z := 38.0
const ASSET_DIR := "res://assets/visual/"
const CACHE_DIR := "user://eldoria_visual_assets/"  # cache legado (builds antigos)
# --- Atualização de conteúdo (manifesto versionado no GitHub) ---
# Troque a URL aqui se o manifesto mudar de lugar. Formato:
# {"version": 1, "files": [{"name","url","sha256","size","essential","priority"}]}
const MANIFEST_URL := "https://raw.githubusercontent.com/riancristofnacimentodejesus-pixel/Eldoria/main/content/manifest.json"
const CONTENT_DIR := "user://eldoria_content/"
const CONTENT_FILES_DIR := "user://eldoria_content/files/"
const LOCAL_MANIFEST_PATH := "user://eldoria_content/manifest_local.json"
const MAX_PARALLEL_DOWNLOADS := 6
const MANIFEST_TIMEOUT_SEC := 6.0
const DOWNLOAD_TIMEOUT_SEC := 60.0
const DOWNLOAD_MAX_ATTEMPTS := 3
# Camadas de colisão: 1=mundo sólido, 2=jogador, 4=objetos físicos, 8=água.
const LAYER_WORLD := 1
const LAYER_PLAYER := 2
const LAYER_PROPS := 4
const LAYER_WATER := 8
const QUALITY_NAMES := ["Baixa", "Média", "Alta"]
const SETTINGS_PATH := "user://eldoria_settings.cfg"
const KAYKIT_BASE_URL := "https://raw.githubusercontent.com/KayKit-Game-Assets/KayKit-Dungeon-Remastered-1.0/main/addons/kaykit_dungeon_remastered/Assets/gltf/"
# Hashes/tamanhos dos assets embutidos neste APK: se o manifesto pedir o
# mesmo hash, o arquivo embutido é usado e nada baixa. Se pedir hash
# diferente, baixa a versão nova para o cache (que passa a ter prioridade).
const EMBEDDED_ASSETS := {
	"hero_male.glb": {"sha256": "3c56cfdc1027edd0e4059beaf25016de46dc1ffaa769d10b7037bdf0a23aa542", "size": 1966356, "essential": true, "priority": 0},
	"hero_vivi.glb": {"sha256": "64c867167c73e62a6db23ea6d95dc02f809fe2296a47b6c4453c139d9bfc6d46", "size": 2301280, "essential": true, "priority": 0},
	"pine.glb": {"sha256": "4902bbecd22a9503871f48e5815f33dd7d51f4077299c16e0dd968217e46d435", "size": 2228032, "essential": true, "priority": 1},
	"tree_a.glb": {"sha256": "f38d3e28803609be98fc0fe2d3315f505ae2cd338168f12fec1f93299b4d39b6", "size": 2430844, "essential": true, "priority": 1},
	"tree_b.glb": {"sha256": "2bbb3d68b88f9d05cddcc1d6d9cd1ec83c8652eda62bc26e973dee2b870415a9", "size": 2385192, "essential": true, "priority": 1},
	"tree_c.glb": {"sha256": "b591827c6aad32ec9fd964d878f3925c302d2a144597f1d5e84068df99b880ba", "size": 2479888, "essential": true, "priority": 1},
	"twisted_tree.glb": {"sha256": "01c7f5b15d1df6485fd90ce050b015a2023d2717f8c7c535dd12a91cd8a81c73", "size": 3075984, "essential": true, "priority": 1},
	"barrel_large.glb": {"sha256": "9fae6a79056241baf253fe9272dc7a7ddb174e1caf153eb5013c58a596722148", "size": 44292, "essential": false, "priority": 4},
	"chest.glb": {"sha256": "f72fd2201cd42ad399928a0b7bcc34d5b0e6d0624aeaf824fef81852109955f8", "size": 81412, "essential": false, "priority": 4},
	"column.glb": {"sha256": "761adf0fcc1a86ab1c42740b7a8ad340d73982f94257e7892b2c7998f98c304e", "size": 20260, "essential": true, "priority": 2},
	"stairs_wide.glb": {"sha256": "f3301f11a6bb6d9e64fbe625fbc2f0b61ba4f7e1de1ceba348d53c93325d4754", "size": 43372, "essential": true, "priority": 2},
	"torch_lit.glb": {"sha256": "45fcfeb3b129722019d42aef0acae8f6c5f8f6dbdf5d3346ceea1f084b69b396", "size": 31244, "essential": false, "priority": 4},
	"wall_arched.glb": {"sha256": "916a7d81b8d6ebddb069440a0f9ecb14c9c2a1e5cd7769acf2218d630bd56cb8", "size": 69124, "essential": true, "priority": 2},
	"wall_broken.glb": {"sha256": "ee7598ef2b88aaeb7b61e46d5f1da1a059de3860b080b38b7a507ca2f461302c", "size": 69276, "essential": true, "priority": 2},
	"wall_cracked.glb": {"sha256": "344fb9a709a51b7f04131fded75a5ad38e829d74fcf1784d848f3df0703f804c", "size": 138396, "essential": true, "priority": 2},
	"cliff_side_diff.jpg": {"sha256": "5c6858541108fc34e5726ecf4d8d942d6301155c489e7341619260f2909570c5", "size": 859756, "essential": true, "priority": 3},
	"cliff_side_nor_gl.jpg": {"sha256": "28583860810a7d6d8ffddeaaff463408fc580338fd5a92c67b058207e75375a3", "size": 1007837, "essential": true, "priority": 3},
	"cobble_diff.jpg": {"sha256": "9e7ba40919fd1bb4b98397b9522de0e6e537be8ea4121344772238d63fe50fcc", "size": 742841, "essential": true, "priority": 3},
	"cobble_nor.jpg": {"sha256": "f9721ccd828523edbb19b3f391ad706efe3f5fe142133ea9c137bfd2f7751cd9", "size": 1040297, "essential": true, "priority": 3},
	"forest_ground_04_diff.jpg": {"sha256": "50a4dda30875020c64385261aa7e00e2155b592302fa6794165f58fae73cbd2c", "size": 1113899, "essential": true, "priority": 3},
	"forest_ground_04_nor_gl.jpg": {"sha256": "9c3a0200e02ce40edffbbf9f5f623ef08ea9b1b7812b556182ec978f88887151", "size": 1326812, "essential": true, "priority": 3},
	"leafy_grass_diff.jpg": {"sha256": "cfa40bc9d9417d1852db8753a8d5917f110c40101179f63543c382e39bc05e4a", "size": 1195394, "essential": true, "priority": 3},
	"leafy_grass_nor_gl.jpg": {"sha256": "832328216adc0a7e1f70a31d5ee48c9ab7f2152d83816122736cf42ac4b2ebd6", "size": 1466049, "essential": true, "priority": 3},
	"rock_face_03_diff.jpg": {"sha256": "ea48e0e47ad42c8bd312476178b1248ec66f0eb19156a26a1c222f2a40caaf2d", "size": 927082, "essential": true, "priority": 3},
	"rock_face_03_nor_gl.jpg": {"sha256": "c6423169583f31715cf0636954bad524e806848a5f2861fcea6794275f726ff0", "size": 1146788, "essential": true, "priority": 3},
	"bush.glb": {"sha256": "1e73125867d602884365e891158c4ed80772ea1a1ed764a5ae267f3687568d28", "size": 164712, "essential": false, "priority": 4},
	"fern.glb": {"sha256": "800c02671b865fd3f524a58fa72b498185a8f43dfe627ef546092027ee73d468", "size": 692724, "essential": false, "priority": 4},
	"grass.glb": {"sha256": "aaeb71f0d56dcd7b952ea9341d222ea3cd76525b6fc0afddf0a6321502ccaab5", "size": 79796, "essential": false, "priority": 4},
	"rock.glb": {"sha256": "c2ab966f16264b4e77de53b61a8a310028eb0a0a74ee40603dba7cf23ca3f322", "size": 1060940, "essential": false, "priority": 4},
}

const ASSET_URLS := {
	"tree_a.glb": "https://static.poly.pizza/2c5938cb-4005-4958-829b-e191be39b3b9.glb",
	"tree_b.glb": "https://static.poly.pizza/856b5db4-21c1-406b-a800-d96843d1ec69.glb",
	"tree_c.glb": "https://static.poly.pizza/7bf2aa94-cc44-40d9-a93c-9489eb09e008.glb",
	"pine.glb": "https://static.poly.pizza/3fc02c15-0e5e-4757-a553-2d065e3d0f44.glb",
	"twisted_tree.glb": "https://static.poly.pizza/229336e6-4632-4bc7-af2e-ec1f3c8245f7.glb",
	"bush.glb": "https://static.poly.pizza/5d3066f4-58ac-46d4-899c-39d9e566e9df.glb",
	"fern.glb": "https://static.poly.pizza/f94d836f-4eb4-4db0-aa53-3ecdddffa527.glb",
	"rock.glb": "https://static.poly.pizza/aaf0aaa7-c244-430a-908b-2ac57567d81c.glb",
	"grass.glb": "https://static.poly.pizza/0a84d74b-eb09-4794-ad58-dd10eed6b11e.glb",
	# Personagens anime VRoid CC0 otimizados, hospedados no repo em base64
	# (o conector do GitHub só publica texto); o jogo decodifica ao baixar.
	"hero_male.glb": "https://raw.githubusercontent.com/riancristofnacimentodejesus-pixel/Eldoria/main/content/files/hero_male.glb.gz.b64",
	"hero_vivi.glb": "https://raw.githubusercontent.com/riancristofnacimentodejesus-pixel/Eldoria/main/content/files/hero_vivi.glb.gz.b64",
	"leafy_grass_diff.jpg": "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/leafy_grass/leafy_grass_diff_1k.jpg",
	"leafy_grass_nor_gl.jpg": "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/leafy_grass/leafy_grass_nor_gl_1k.jpg",
	"forest_ground_04_diff.jpg": "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/forest_ground_04/forest_ground_04_diff_1k.jpg",
	"forest_ground_04_nor_gl.jpg": "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/forest_ground_04/forest_ground_04_nor_gl_1k.jpg",
	"cliff_side_diff.jpg": "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/cliff_side/cliff_side_diff_1k.jpg",
	"cliff_side_nor_gl.jpg": "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/cliff_side/cliff_side_nor_gl_1k.jpg",
	"rock_face_03_diff.jpg": "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/rock_face_03/rock_face_03_diff_1k.jpg",
	"rock_face_03_nor_gl.jpg": "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/rock_face_03/rock_face_03_nor_gl_1k.jpg",
	"cobble_diff.jpg": "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/grassy_cobblestone/grassy_cobblestone_diff_1k.jpg",
	"cobble_nor.jpg": "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/grassy_cobblestone/grassy_cobblestone_nor_gl_1k.jpg",
}
const LIFE_ASSET_URLS := {
	"bird_hummingbird.glb": "https://raw.githubusercontent.com/riancristofnacimentodejesus-pixel/Eldoria/main/content/files/bird_hummingbird.glb.b64",
	"bird_goldfinch.glb": "https://raw.githubusercontent.com/riancristofnacimentodejesus-pixel/Eldoria/main/content/files/bird_goldfinch.glb.b64",
	"butterfly_monarch.glb": "https://raw.githubusercontent.com/riancristofnacimentodejesus-pixel/Eldoria/main/content/files/butterfly_monarch.glb.b64",
	"flower_red.glb": "https://raw.githubusercontent.com/riancristofnacimentodejesus-pixel/Eldoria/main/content/files/flower_red.glb.b64",
	"ambience_birds.ogg": "https://opengameart.org/sites/default/files/birds-isaiah658_0.ogg",
	"ambience_rain.mp3": "https://opengameart.org/sites/default/files/1_7.mp3",
	"ambience_river.ogg": "https://raw.githubusercontent.com/riancristofnacimentodejesus-pixel/Eldoria/main/content/files/ambience_river.ogg.b64",
	"footstep_grass_1.ogg": "https://raw.githubusercontent.com/riancristofnacimentodejesus-pixel/Eldoria/main/content/files/footstep_grass_1.ogg.b64",
	"footstep_grass_2.ogg": "https://raw.githubusercontent.com/riancristofnacimentodejesus-pixel/Eldoria/main/content/files/footstep_grass_2.ogg.b64",
}
const EXPANSION_ASSET_URLS := {
	"npc_sakurada.glb": "https://raw.githubusercontent.com/riancristofnacimentodejesus-pixel/Eldoria/main/content/files/npc_sakurada.glb.gz.b64",
	"npc_shino.glb": "https://raw.githubusercontent.com/riancristofnacimentodejesus-pixel/Eldoria/main/content/files/npc_shino.glb.gz.b64",
	"npc_shibu.glb": "https://raw.githubusercontent.com/riancristofnacimentodejesus-pixel/Eldoria/main/content/files/npc_shibu.glb.gz.b64",
	"npc_vita.glb": "https://raw.githubusercontent.com/riancristofnacimentodejesus-pixel/Eldoria/main/content/files/npc_vita.glb.gz.b64",
	"npc_victoria.glb": "https://raw.githubusercontent.com/riancristofnacimentodejesus-pixel/Eldoria/main/content/files/npc_victoria.glb.gz.b64",
	"npc_hair_female.glb": "https://raw.githubusercontent.com/riancristofnacimentodejesus-pixel/Eldoria/main/content/files/npc_hair_female.glb.gz.b64",
	"mob_horse.glb": "https://static.poly.pizza/d37dbc87-ca61-4b2c-a2da-d2f0c4240bef.glb",
	"mob_deer.glb": "https://static.poly.pizza/a9c69fbc-bf7c-4585-9a49-a82e0be1ac6b.glb",
	"mob_fox.glb": "https://static.poly.pizza/e18e86df-1692-48d8-ac6e-1e25ab4ad574.glb",
	"mob_wolf.glb": "https://static.poly.pizza/f1d12388-e39b-4157-b32a-646a1d089fc4.glb",
	"mob_sheep.glb": "https://static.poly.pizza/d42145b6-ae20-48cd-ba36-63b03f901c32.glb",
	"mob_chicken.glb": "https://static.poly.pizza/9ba093a4-6525-4f3b-927d-98dca72e1e40.glb",
	"mob_rabbit.glb": "https://static.poly.pizza/ee445a10-2e3d-45c6-84c0-e7d2348f50c9.glb",
	"boat_sailship.glb": "https://static.poly.pizza/941391c3-04a0-43fe-9f7a-c8e7d3b3a77d.glb",
}
const KAYKIT_ZIP_URL := "https://codeload.github.com/KayKit-Game-Assets/KayKit-Dungeon-Remastered-1.0/zip/refs/heads/main"
const KAYKIT_FILES := [
	"column.glb", "wall_arched.glb", "wall_broken.glb", "wall_cracked.glb",
	"stairs_wide.glb", "barrel_large.glb", "chest.glb", "torch_lit.glb",
]

var noise_a := FastNoiseLite.new()
var noise_b := FastNoiseLite.new()
var noise_c := FastNoiseLite.new()

var player: CharacterBody3D
var hero_visual: Node3D
var hero_skeleton: Skeleton3D
var hero_rest: Dictionary = {}
var hero_bones: Dictionary = {}
var hero_anim: AnimationPlayer
var hero_anim_state := ""
var fallback_visual: Node3D
var camera: Camera3D
var spring: SpringArm3D
var yaw_node: Node3D
var pitch_node: Node3D
var cam_yaw := 0.38
var cam_pitch := 0.27
var cam_dist := 5.3
var facing := Vector3(-0.37, 0.0, -0.93).normalized()
var vel_y := 0.0
var move_speed_now := 0.0
var anim_time := 0.0
var gait_phase := 0.0
var move_blend := 0.0
var air_blend := 0.0
var swim_blend := 0.0
var land_timer := 0.0
var was_on_floor := true
var cloud_mat: StandardMaterial3D

var joy_active := false
var joy_id := -1
var joy_origin := Vector2.ZERO
var joy_vec := Vector2.ZERO
var cam_touch_id := -1
var run_held := false
var jump_queued := false
var jump_held := false
var joy_smooth := Vector2.ZERO
var fly_hvel := Vector3.ZERO
var fly_bank := 0.0
# Configurações (salvas): sons, câmera e HUD.
var cfg_vol_musica := 0.8
var cfg_vol_ambiente := 0.8
var cfg_cam_sens := 1.0
var cfg_cam_invert := false
var cfg_hud_scale := 1.0
var cfg_hud_alpha := 1.0
var cfg_hud_y := 0.0
var settings_panel: PanelContainer
var action_buttons_box: VBoxContainer
var hud_icon_buttons: Array = []
var joy_base: Panel
var joy_knob: Panel
var status_label: Label
var hud_layer: CanvasLayer
var assets_ready := false
var background_done := false
var loading_active := true
var loading_layer: CanvasLayer
var loading_bar: ProgressBar
var loading_stage_label: Label
var loading_detail_label: Label
var loading_error_label: Label
var loading_retry_button: Button
var loading_player: VideoStreamPlayer
var loading_bg: TextureRect
var _loading_slice_start := 0
var _loading_frame_gaps: Array[float] = []
var _loading_video_start_pos := -1.0
var _loading_video_last_pos := -1.0
var _loading_video_stalls := 0
var _loading_last_tick := 0

## Orçamento por frame durante o carregamento: a construção do mundo
## cede a vez para o vídeo anime continuar fluido no Redmi fraco.
## Sem isto, montar cidade/NPC/modelos num bloco só fazia o vídeo
## travar e pular de cena (relato do Ryan na build 183).
func _loading_yield(force := false) -> void:
	if not loading_active:
		return
	var now := Time.get_ticks_msec()
	if _loading_slice_start == 0:
		_loading_slice_start = now
	if force or now - _loading_slice_start >= 8:
		await get_tree().process_frame
		_loading_slice_start = Time.get_ticks_msec()
var manifest_url := MANIFEST_URL
var ignore_embedded := false  # só p/ teste: simula APK sem assets embutidos
var wait_background := false
var fps_probe_sec := 0.0  # só p/ teste: screenshot espera o 2º plano
var built_groups: Dictionary = {}
var _dl_queue: Array = []
var _dl_active: Dictionary = {}
var _dl_failed: Array = []
var _dl_retrying := 0
var _dl_total_bytes := 0
var _dl_done_bytes := 0
var _dl_total_files := 0
var _dl_done_files := 0
var sun_light: DirectionalLight3D
var quality := 0  # 0 Baixa (padrão p/ Redmi A5), 1 Média, 2 Alta
var quality_button: Button
var fps_label: Label
var cloud_nodes: Array = []
var mmi_registry: Array = []  # {node, group, base_range, base_shadow, full_count}
var tree_collider_positions: Array[Vector3] = []
var prop_bodies: Array = []
var swimming := false
var swim_boost_timer := 0.0
var in_shallow_water := false
var _frame_times: Array[float] = []
var _frame_time_sum := 0.0
var _frame_worst := 0.001
var _fps_log_timer := 0.0
var _fps_label_timer := 0.0
var _dyn_res_timer := 0.0
var shot_mode := ""
var shot_out := ""
var shot_frames := 0
var terrain_material: ShaderMaterial
var stone_material: StandardMaterial3D
var cobble_material: StandardMaterial3D
var crystal: MeshInstance3D
var rock_texture: Texture2D
var hero_is_female := false
var hero_holder: Node3D
var weapon_index := 0
var weapon_names := ["Espada", "Magia", "Arco"]
var weapon_label: Button
var attack_timer := 0.0
var dash_timer := 0.0
var projectiles: Array = []
var slash_effect: MeshInstance3D
# --- Vida do vale: correnteza, dia/noite, clima, fauna, sons, dano ---
var sky_material: ProceduralSkyMaterial
var world_env: Environment
var water_materials: Array = []
var day_time := 9.5  # horas; ciclo completo em ~8 min
var weather_rain := 0.0  # 0 limpo .. 1 chuva forte
var weather_target := 0.0
var weather_timer := 100.0
var rain_particles: GPUParticles3D
var dust_particles: CPUParticles3D
var wildlife: Array = []  # {node, center, radius, height, speed, phase, kind}
var damage_numbers: Array = []  # {node, life}
var hp_value := 92.0
var mp_value := 78.0
var hp_bar: ProgressBar
var mp_bar: ProgressBar
var step_timer := 0.0
var step_alt := false
var audio_birds: AudioStreamPlayer
var audio_river: AudioStreamPlayer
var audio_rain: AudioStreamPlayer
var audio_steps: Array = []
var life_built := false
var _life_env_timer := 0.0
var force_weather := ""

func _init() -> void:
	noise_a.seed = 12345
	noise_a.frequency = 0.016
	noise_a.fractal_octaves = 5
	noise_b.seed = 777
	noise_b.frequency = 0.045
	noise_b.fractal_octaves = 4
	noise_c.seed = 4242
	noise_c.frequency = 0.008
	noise_c.fractal_octaves = 3
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			shot_mode = arg.trim_prefix("--shot=")
		elif arg.begins_with("--out="):
			shot_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--manifest-url="):
			manifest_url = arg.trim_prefix("--manifest-url=")
		elif arg == "--ignore-embedded":
			ignore_embedded = true
		elif arg == "--wait-background":
			wait_background = true
		elif arg.begins_with("--fps-probe="):
			fps_probe_sec = float(arg.trim_prefix("--fps-probe="))
		elif arg.begins_with("--time="):
			day_time = float(arg.trim_prefix("--time="))
		elif arg.begins_with("--weather="):
			force_weather = arg.trim_prefix("--weather=")
		elif arg.begins_with("--quality="):
			var q := arg.trim_prefix("--quality=").to_lower()
			quality = 0 if q == "baixa" else (2 if q == "alta" else 1)
	var env_manifest := OS.get_environment("ELDORIA_MANIFEST_URL")
	if env_manifest != "":
		manifest_url = env_manifest

func river_x(z: float) -> float:
	return 23.0 * sin(z * 0.03) + 7.0 * sin(z * 0.012 + 1.7)

func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t := clampf((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

func height_at(x: float, z: float) -> float:
	var h := 2.4 + noise_a.get_noise_2d(x, z) * 2.3 + noise_b.get_noise_2d(x, z) * 0.55
	# Montanhas recortadas ao norte, oeste e leste, como a foto-conceito.
	var north := _smoothstep(-58.0, -178.0, z)
	var west := _smoothstep(-116.0, -170.0, x) * 0.62
	var east := _smoothstep(122.0, 174.0, x) * 0.62
	var mountain := maxf(north, maxf(west, east))
	# Montanha natural: crista larga de baixa frequência, sem serrilhado.
	var ridge := 1.0 - absf(noise_c.get_noise_2d(x * 0.55, z * 0.55))
	ridge = ridge * ridge * ridge
	h += mountain * (9.0 + ridge * 24.0 + maxf(noise_c.get_noise_2d(x, z), 0.0) * 8.0)
	# Rio serpenteando pelo centro do vale.
	var river_d := absf(x - river_x(z))
	# Margem natural: vale largo e suave, sem parede vertical.
	var river_h := lerpf(-0.85, h, _smoothstep(2.6, 17.0, river_d))
	h = lerpf(river_h, h, _smoothstep(-55.0, -105.0, z))
	# Lago oval a leste.
	var lake_q := Vector2((x - 74.0) / 34.0, (z + 30.0) / 24.0).length()
	h = lerpf(-1.35, h, _smoothstep(0.70, 1.20, lake_q))
	# Oceano ao sul.
	h = lerpf(h, -2.5, _smoothstep(112.0, 142.0, z))
	# Platô das ruínas e clareira do spawn.
	var ruins_d := Vector2(x - RUINS.x, z - RUINS.z).length()
	h = lerpf(3.1, h, _smoothstep(17.0, 34.0, ruins_d))
	var spawn_d := Vector2(x - SPAWN.x, z - SPAWN.z).length()
	h = lerpf(2.7, h, _smoothstep(12.0, 30.0, spawn_d))
	# Margens da ponte transitáveis.
	var bridge_d := Vector2(x - river_x(BRIDGE_Z), z - BRIDGE_Z).length()
	if bridge_d > 7.0:
		h = lerpf(2.55, h, 1.0 - (1.0 - _smoothstep(15.0, 26.0, bridge_d)) * 0.65)
	return h

func path_mask(x: float, z: float) -> float:
	var east_path := absf(x - (river_x(z) + 11.0))
	var m := 1.0 - _smoothstep(1.15, 2.6, east_path)
	if z > -30.0 and z < 104.0:
		m = maxf(m, 0.0)
	else:
		m = 0.0
	# Ramal da ponte até as ruínas.
	var branch := absf(z - (BRIDGE_Z - 8.0)) if x < river_x(BRIDGE_Z) + 11.0 and x > RUINS.x - 4.0 else 999.0
	m = maxf(m, 1.0 - _smoothstep(1.15, 2.7, branch))
	var ruins_path := absf(x - (RUINS.x + 14.0)) if z > RUINS.z and z < BRIDGE_Z - 8.0 else 999.0
	m = maxf(m, 1.0 - _smoothstep(1.4, 3.2, ruins_path))
	return clampf(m, 0.0, 1.0)

var world_started := false

func _ready() -> void:
	Engine.max_fps = 120
	Engine.physics_ticks_per_second = 30
	_load_settings()
	if shot_mode == "heroine":
		hero_is_female = true
	DirAccess.make_dir_recursive_absolute(CACHE_DIR)
	DirAccess.make_dir_recursive_absolute(CONTENT_FILES_DIR)
	# Abertura em vídeo PRIMEIRO, rodando sozinha em tela cheia: o mundo
	# só começa a construir quando o vídeo termina ou o Ryan pula.
	# (Antes o mundo construía antes/junto e o vídeo congelava no Redmi.)
	get_viewport().disable_3d = true
	if _build_opening_video():
		return
	_start_world()

func _start_world() -> void:
	if world_started:
		return
	world_started = true
	_build_loading_screen()
	# Deixa o vídeo de carregamento começar e respirar antes de montar
	# o mundo; cada etapa cede frames para ele não travar/pular.
	await _loading_yield(true)
	await _loading_yield(true)
	_set_loading_progress(4.0, "Acendendo o céu do Vale do Véu…")
	_build_environment()
	await _loading_yield(true)
	_set_loading_progress(8.0, "Levantando o chão e as montanhas…")
	_build_terrain()
	await _loading_yield(true)
	_set_loading_progress(10.0, "Enchendo o rio, o lago e o oceano…")
	_build_water()
	await _loading_yield(true)
	_set_loading_progress(12.0, "Erguendo a ponte e as ruínas…")
	_build_bridge_and_ruins_base()
	await _loading_yield(true)
	_set_loading_progress(14.0, "Chamando o herói…")
	_build_player()
	await _loading_yield(true)
	_set_loading_progress(16.0, "Preparando os botões…")
	_build_hud()
	await _loading_yield(true)
	_set_loading_progress(18.0, "Preparando o vento e a chuva…")
	_build_weather_fx()
	_apply_quality()
	await _loading_yield(true)
	# Não renderiza o mundo 3D atrás da tela de carregamento: abertura mais
	# rápida e download sem disputar CPU/GPU com a cena.
	get_viewport().disable_3d = true
	_load_assets_async()
	if shot_mode == "loading":
		_loading_shot()

# ---------- Abertura em vídeo (pedido do Ryan) ----------
# Vídeo em tela cheia por cima do carregamento, com botão Pular.
# Não trava a abertura: o mundo carrega atrás; se o vídeo falhar,
# some sozinho. NOTA: vídeo de terceiros (edit de anime) — trocar
# por abertura própria antes de lançamento público.
var opening_layer: CanvasLayer
var opening_player: VideoStreamPlayer

func _build_opening_video() -> bool:
	if shot_mode != "" and shot_mode != "abertura":
		return false
	var ogv_path := "user://abertura_v5.ogv"
	if not FileAccess.file_exists(ogv_path):
		# Abertura v5 em 4 partes, reenquadrada fechada sem marca/@ do TikTok.
		var b64_text := ""
		for part_i in 4:
			var part_path := "res://content/files/abertura_v5_part" + str(part_i) + ".b64"
			if not FileAccess.file_exists(part_path):
				print("ELDORIA_ABERTURA sem parte ", part_i, ", pulando")
				return false
			b64_text += FileAccess.get_file_as_string(part_path)
		var decoded := Marshalls.base64_to_raw(b64_text)
		decoded = decoded.decompress_dynamic(16 * 1024 * 1024, FileAccess.COMPRESSION_GZIP)
		if decoded.size() < 1024:
			print("ELDORIA_ABERTURA decode falhou, pulando")
			return false
		var out := FileAccess.open(ogv_path, FileAccess.WRITE)
		if out == null:
			return false
		out.store_buffer(decoded)
		out.close()
	var stream := VideoStreamTheora.new()
	stream.file = ogv_path
	opening_layer = CanvasLayer.new()
	opening_layer.layer = 50
	add_child(opening_layer)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	opening_layer.add_child(bg)
	opening_player = VideoStreamPlayer.new()
	opening_player.stream = stream
	opening_player.expand = true
	opening_layer.add_child(opening_player)
	# Âncoras DEPOIS de entrar na árvore + offsets zerados: tela cheia
	# de verdade (antes o vídeo ocupava só a metade de cima da tela).
	opening_player.set_anchors_preset(Control.PRESET_FULL_RECT)
	opening_player.offset_left = 0.0
	opening_player.offset_top = 0.0
	opening_player.offset_right = 0.0
	opening_player.offset_bottom = 0.0
	var title := Label.new()
	title.text = "CRÔNICA VÉU"
	title.add_theme_font_size_override("font_size", 54)
	title.add_theme_color_override("font_color", Color(1.0, 0.92, 0.7))
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	title.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	title.position = Vector2(-110, -110)
	opening_layer.add_child(title)
	var skip := Button.new()
	skip.text = "Pular ▸"
	skip.add_theme_font_size_override("font_size", 24)
	skip.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	skip.position = Vector2(-170, -80)
	skip.size = Vector2(140, 52)
	skip.pressed.connect(_close_opening_video)
	opening_layer.add_child(skip)
	opening_player.finished.connect(_close_opening_video)
	opening_player.play()
	print("ELDORIA_ABERTURA tocando duracao=", opening_player.get_stream_length())
	# Segurança: nunca fica preso na abertura (vídeo tem 21,55 s inteiros,
	# só fecha sozinho no fim ou se o Ryan tocar em Pular).
	get_tree().create_timer(30.0).timeout.connect(_close_opening_video)
	return true

func _close_opening_video() -> void:
	if opening_layer != null and is_instance_valid(opening_layer):
		if opening_player != null:
			print("ELDORIA_ABERTURA fechada pos=", snappedf(opening_player.stream_position, 0.1))
		opening_layer.queue_free()
		opening_layer = null
		opening_player = null
	# Vídeo acabou ou foi pulado: agora sim constrói o mundo.
	_start_world.call_deferred()

func _build_environment() -> void:
	var sun := DirectionalLight3D.new()
	sun_light = sun
	sun.rotation_degrees = Vector3(-54.0, -38.0, 0.0)
	sun.light_color = Color(1.0, 0.94, 0.84)
	sun.light_energy = 1.45
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 60.0  # preset Média; Alta=95, Baixa=sem sombra
	sun.directional_shadow_split_1 = 0.22
	add_child(sun)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.16, 0.42, 0.92)
	sm.sky_horizon_color = Color(0.72, 0.85, 1.0)
	sm.sky_curve = 0.09
	sm.sky_energy_multiplier = 1.25
	sm.ground_bottom_color = Color(0.22, 0.36, 0.24)
	sm.ground_horizon_color = Color(0.72, 0.85, 1.0)
	sm.sun_angle_max = 18.0
	sm.sun_curve = 0.06
	sky.sky_material = sm
	sky_material = sm
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.82
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.08
	env.tonemap_white = 1.1
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.04
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.12
	env.fog_enabled = true
	env.fog_light_color = Color(0.74, 0.84, 1.0)
	env.fog_density = 0.00026
	env.fog_sky_affect = 0.25
	we.environment = env
	world_env = env
	add_child(we)
	_build_clouds()

func _build_clouds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	cloud_mat = StandardMaterial3D.new()
	cloud_mat.albedo_color = Color(1, 1, 1, 0.30)
	cloud_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cloud_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cloud_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	cloud_mat.no_depth_test = false
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 0.42
	sphere.radial_segments = 12
	sphere.rings = 6
	sphere.material = cloud_mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = sphere
	mm.instance_count = 78
	var idx := 0
	for i in 26:
		var center := Vector3(rng.randf_range(-320, 320), rng.randf_range(118, 165), rng.randf_range(-340, 60))
		var base_r := rng.randf_range(10.0, 20.0)
		for j in 3:
			var pos := center + Vector3((j - 1) * base_r * 0.85, rng.randf_range(-1.5, 1.5), rng.randf_range(-3.0, 3.0))
			var sc := Vector3(base_r * rng.randf_range(1.5, 2.1), base_r * 0.42, base_r * rng.randf_range(0.8, 1.05))
			mm.set_instance_transform(idx, Transform3D(Basis.from_scale(sc), pos))
			idx += 1
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	cloud_nodes.append(mmi)

func _terrain_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_schlick_ggx;
uniform sampler2D grass_diff : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D grass_nor : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D forest_diff : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D forest_nor : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D rock_diff : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D rock_nor : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D cliff_diff : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D cobble_diff : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D cobble_nor : hint_normal, repeat_enable, filter_linear_mipmap;
uniform bool low_quality = false;
varying vec3 wp;
varying vec3 wn;
varying vec4 mask;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1,0)), f.x),
		mix(hash(i + vec2(0,1)), hash(i + vec2(1,1)), f.x), f.y);
}
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	mask = COLOR;
}
void fragment() {
	vec2 uv1 = wp.xz * 0.16;
	vec2 uv2 = wp.xz * 0.031;
	float macro = vnoise(wp.xz * 0.035) * 0.65 + vnoise(wp.xz * 0.16) * 0.35;
	vec3 grass = texture(grass_diff, uv1).rgb * vec3(0.72, 1.08, 0.52);
	if (!low_quality) {
		grass = mix(grass, texture(grass_diff, uv2).rgb * vec3(0.58, 0.95, 0.42), 0.45);
	}
	vec3 forest = texture(forest_diff, uv1 * 0.8).rgb * vec3(0.62, 0.78, 0.45);
	float forest_w = smoothstep(0.55, 0.85, macro) * 0.55;
	vec3 col = mix(grass, forest, forest_w);
	vec3 rock = texture(rock_diff, wp.xz * 0.04 + wp.yy * 0.025).rgb * vec3(0.86, 0.84, 0.82);
	vec3 cliff = texture(cliff_diff, vec2((wp.x + wp.z) * 0.045, wp.y * 0.06)).rgb;
	float slope = 1.0 - clamp(wn.y, 0.0, 1.0);
	float rock_w = smoothstep(0.16, 0.42, slope + smoothstep(14.0, 42.0, wp.y) * 0.28);
	col = mix(col, mix(rock, cliff, 0.28), rock_w);
	float snow_w = smoothstep(34.0, 52.0, wp.y + macro * 7.0) * (1.0 - smoothstep(0.35, 0.72, slope));
	col = mix(col, vec3(0.93, 0.96, 1.0), snow_w);
	float sand_w = mask.g * (1.0 - rock_w);
	vec3 sand = mix(vec3(0.76, 0.68, 0.48), texture(forest_diff, uv1 * 1.4).rgb * vec3(1.15, 1.0, 0.72), 0.35);
	col = mix(col, sand, sand_w);
	// Estrada calculada por pixel (build 190): antes a mascara vinha dos
	// vertices do terreno e a borda saia rasgada/serrilhada, com pedacos
	// faltando na saida da ponte. Agora o caminho e continuo, com ombro
	// de terra e borda natural levemente irregular.
	float river_cx = 23.0 * sin(wp.z * 0.03) + 7.0 * sin(wp.z * 0.012 + 1.7);
	float edge_noise = (vnoise(wp.xz * 0.55) - 0.5) * 0.55;
	float path_d = 999.0;
	if (wp.z > -32.0 && wp.z < 106.0) {
		path_d = min(path_d, abs(wp.x - (river_cx + 11.0)));
	}
	float bridge_cx = 23.0 * sin(38.0 * 0.03) + 7.0 * sin(38.0 * 0.012 + 1.7);
	if (wp.x < bridge_cx + 13.0 && wp.x > -64.0) {
		path_d = min(path_d, abs(wp.z - 30.0));
	}
	if (wp.z > 2.0 && wp.z < 32.0) {
		path_d = min(path_d, abs(wp.x + 44.0));
	}
	if (wp.x > 98.0 && wp.x < 264.0) {
		path_d = min(path_d, abs(wp.z - (58.0 - (wp.x - 100.0) * 0.16)) * 0.99);
	}
	float city_d = length(wp.xz - vec2(336.0, 28.0));
	if (city_d < 114.0) {
		float gx = abs(mod(wp.x - 336.0 + 204.0, 34.0) - 17.0);
		float gz = abs(mod(wp.z - 28.0 + 204.0, 34.0) - 17.0);
		path_d = min(path_d, min(gx, gz));
	}
	// Avental de pedra nas duas saidas da ponte: liga rampa e estrada
	// sem buraco nem degrau visual.
	vec2 apron_e = (wp.xz - vec2(bridge_cx + 19.0, 38.0)) / vec2(9.0, 5.2);
	vec2 apron_w = (wp.xz - vec2(bridge_cx - 19.0, 38.0)) / vec2(9.0, 5.2);
	float apron = 1.0 - smoothstep(0.72, 1.0, min(length(apron_e), length(apron_w)));
	float shoulder_w = (1.0 - smoothstep(2.7, 4.3, path_d + edge_noise)) * 0.72;
	float path_w = max(1.0 - smoothstep(1.85, 3.05, path_d + edge_noise), apron);
	vec3 shoulder = texture(forest_diff, wp.xz * 0.34).rgb * vec3(1.18, 0.98, 0.72);
	shoulder = mix(shoulder, vec3(0.55, 0.43, 0.29), 0.38);
	col = mix(col, shoulder, shoulder_w * (1.0 - rock_w));
	vec3 path = texture(cobble_diff, wp.xz * 0.42).rgb * vec3(1.16, 1.10, 1.0);
	path = mix(path, texture(forest_diff, wp.xz * 0.3).rgb * vec3(1.08, 0.94, 0.74), 0.18);
	col = mix(col, path, path_w * 0.96);
	ALBEDO = col;
	if (!low_quality) {
		vec3 nmap = mix(texture(grass_nor, uv1).rgb, texture(forest_nor, uv1 * 0.8).rgb, forest_w);
		nmap = mix(nmap, texture(rock_nor, wp.xz * 0.055).rgb, rock_w);
		nmap = mix(nmap, texture(cobble_nor, wp.xz * 0.48).rgb, path_w);
		NORMAL_MAP = nmap;
		NORMAL_MAP_DEPTH = 0.85;
	}
	ROUGHNESS = mix(0.96, 0.82, rock_w);
	SPECULAR = 0.18;
}
"""
	return sh

func _build_terrain() -> void:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var half := WORLD_SIZE * 0.5
	var step := WORLD_SIZE / float(GRID)
	var heights: Array[float] = []
	heights.resize((GRID + 1) * (GRID + 1))
	for iz in GRID + 1:
		for ix in GRID + 1:
			var x := -half + ix * step
			var z := -half + iz * step
			heights[iz * (GRID + 1) + ix] = height_at(x, z)
	for iz in GRID + 1:
		for ix in GRID + 1:
			var x := -half + ix * step
			var z := -half + iz * step
			var h := heights[iz * (GRID + 1) + ix]
			var hx := height_at(x + 1.5, z) - height_at(x - 1.5, z)
			var hz := height_at(x, z + 1.5) - height_at(x, z - 1.5)
			var n := Vector3(-hx / 3.0, 1.0, -hz / 3.0).normalized()
			verts.append(Vector3(x, h, z))
			normals.append(n)
			var sand := 0.0
			if h < 0.75:
				sand = 1.0 - _smoothstep(0.05, 0.75, h)
			colors.append(Color(path_mask(x, z), sand, 0.0, 1.0))
			uvs.append(Vector2(x, z) * 0.05)
	for iz in GRID:
		for ix in GRID:
			var a := iz * (GRID + 1) + ix
			var b := a + 1
			var c := a + GRID + 1
			var d := c + 1
			indices.append_array([a, c, b, b, c, d])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	terrain_material = ShaderMaterial.new()
	terrain_material.shader = _terrain_shader()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = terrain_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var body := StaticBody3D.new()
	body.collision_layer = LAYER_WORLD
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var hm := HeightMapShape3D.new()
	hm.map_width = GRID + 1
	hm.map_depth = GRID + 1
	var map_data := PackedFloat32Array()
	map_data.resize(heights.size())
	for i in heights.size():
		map_data[i] = heights[i]
	hm.map_data = map_data
	shape.shape = hm
	shape.scale = Vector3(step, 1.0, step)
	body.add_child(shape)
	add_child(body)

func _water_material(deep: Color, shallow: Color) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_disabled, diffuse_lambert, specular_schlick_ggx;
uniform vec4 deep : source_color;
uniform vec4 shallow : source_color;
uniform vec4 sky_reflect : source_color = vec4(0.45, 0.68, 0.95, 1.0);
uniform float flow_speed = 0.0;
varying vec3 wp;
varying vec2 wuv;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1,0)), f.x),
		mix(hash(i + vec2(0,1)), hash(i + vec2(1,1)), f.x), f.y);
}
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wuv = UV;
	VERTEX.y += sin(TIME * 1.4 + wp.x * 0.35 + wp.z * 0.22) * 0.035;
}
void fragment() {
	// Correnteza: faixas alongadas descendo o rio (uv.y cresce rio abaixo).
	float streak = vnoise(vec2(wuv.x * 7.0, wuv.y * 22.0 - TIME * flow_speed * 2.4));
	float streak2 = vnoise(vec2(wuv.x * 16.0 + 3.7, wuv.y * 46.0 - TIME * flow_speed * 3.6));
	float flow = vnoise(wp.xz * 0.55 + vec2(TIME * 0.22, -TIME * (0.48 + flow_speed)));
	float flow2 = vnoise(wp.xz * 1.7 + vec2(-TIME * 0.35, TIME * 0.18));
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	vec3 col = mix(deep.rgb, shallow.rgb, flow * 0.55 + fres * 0.45);
	// Reflexo do céu na água (fresnel): de raspão, vira espelho do céu.
	col = mix(col, sky_reflect.rgb, clamp(fres * 0.85, 0.0, 0.85));
	float sparkle = smoothstep(0.86, 0.99, flow2) * 0.35;
	float foam = smoothstep(0.72, 0.97, streak) * 0.22 * flow_speed
		+ smoothstep(0.82, 0.99, streak2) * 0.16 * flow_speed;
	ALBEDO = col + sparkle + foam;
	ALPHA = 0.88;
	ROUGHNESS = 0.08;
	SPECULAR = 0.9;
	NORMAL_MAP = vec3(0.5 + (flow - 0.5) * 0.28, 0.5 + (flow2 - 0.5) * 0.28, 1.0);
	NORMAL_MAP_DEPTH = 0.65;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("deep", deep)
	m.set_shader_parameter("shallow", shallow)
	water_materials.append(m)
	return m

func _build_water() -> void:
	var mat := _water_material(Color(0.015, 0.24, 0.55, 1), Color(0.12, 0.62, 0.95, 1))
	mat.set_shader_parameter("flow_speed", 1.0)  # rio: correnteza visível
	# Rio em fita seguindo a curva.
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var rows := 150
	for i in rows + 1:
		var z := lerpf(-178.0, 150.0, float(i) / rows)
		var cx := river_x(z)
		var dx := (river_x(z + 1.0) - river_x(z - 1.0)) * 0.5
		var side := Vector3(1.0, 0.0, -dx).normalized() * 4.4
		var y := 0.22 if z < 112.0 else lerpf(0.22, 0.05, _smoothstep(112.0, 140.0, z))
		verts.append(Vector3(cx, y, z) - side)
		verts.append(Vector3(cx, y, z) + side)
		normals.append(Vector3.UP)
		normals.append(Vector3.UP)
		uvs.append(Vector2(0, z * 0.08))
		uvs.append(Vector2(1, z * 0.08))
	for i in rows:
		var a := i * 2
		indices.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var river := MeshInstance3D.new()
	var river_mesh := ArrayMesh.new()
	river_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	river.mesh = river_mesh
	river.material_override = mat
	river.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(river)
	# Lago.
	var lake := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.04
	disc.radial_segments = 64
	lake.mesh = disc
	lake.material_override = _water_material(Color(0.01, 0.22, 0.52, 1), Color(0.08, 0.48, 0.88, 1))
	lake.position = Vector3(74.0, 0.16, -30.0)
	lake.scale = Vector3(30.5, 1.0, 21.5)
	lake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lake)
	# Oceano.
	var ocean := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(760.0, 300.0)
	plane.subdivide_width = 24
	plane.subdivide_depth = 12
	ocean.mesh = plane
	ocean.material_override = _water_material(Color(0.01, 0.2, 0.52, 1), Color(0.08, 0.52, 0.9, 1))
	ocean.position = Vector3(0.0, 0.02, 258.0)
	ocean.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ocean)

func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func _cylinder(parent: Node3D, pos: Vector3, radius: float, height: float, mat: Material, segments := 28) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.material = mat
	mi.mesh = mesh
	mi.position = pos
	parent.add_child(mi)
	return mi

## Colisores estáticos simples (caixa/cilindro): baratos e suficientes.
func _static_body(parent: Node3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = LAYER_WORLD
	body.collision_mask = 0
	parent.add_child(body)
	return body

func _add_static_box(parent: Node3D, pos: Vector3, size: Vector3, rot := Vector3.ZERO) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = pos
	cs.rotation = rot
	_static_body(parent).add_child(cs)

func _add_static_cylinder(parent: Node3D, pos: Vector3, radius: float, height: float) -> void:
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius
	cyl.height = height
	cs.shape = cyl
	cs.position = pos
	_static_body(parent).add_child(cs)

func _build_bridge_and_ruins_base() -> void:
	stone_material = StandardMaterial3D.new()
	stone_material.albedo_color = Color(1.05, 1.02, 0.96)
	stone_material.roughness = 0.92
	stone_material.uv1_scale = Vector3(0.35, 0.35, 0.35)
	cobble_material = StandardMaterial3D.new()
	cobble_material.albedo_color = Color(1.02, 0.98, 0.92)
	cobble_material.roughness = 0.95
	cobble_material.uv1_scale = Vector3(0.45, 0.45, 0.45)
	cobble_material.uv1_triplanar = true
	cobble_material.albedo_color = Color(1.18, 1.12, 1.02)
	var cx := river_x(BRIDGE_Z)
	var bridge := Node3D.new()
	bridge.position = Vector3(cx, 0.0, BRIDGE_Z)
	add_child(bridge)
	# Tabuleiro arqueado em segmentos de pedra.
	var segments := 15
	var length := 25.0
	for i in segments:
		var t := float(i) / float(segments - 1)
		var x := lerpf(-length * 0.5, length * 0.5, t)
		var y := 2.35 + sin(t * PI) * 1.65
		var slope := cos(t * PI) * PI * 1.65 / length
		var seg := _box(bridge, Vector3(x, y, 0), Vector3(length / segments + 0.16, 0.55, 5.4), cobble_material)
		seg.rotation.z = atan(slope)
		for side in [-2.55, 2.55]:
			var rail := _box(bridge, Vector3(x, y + 0.72, side), Vector3(length / segments + 0.12, 0.9, 0.42), stone_material)
			rail.rotation.z = atan(slope)
			if i % 3 == 0:
				_box(bridge, Vector3(x, y + 1.32, side), Vector3(0.55, 0.42, 0.62), stone_material)
	# Arcos de pedra sob o tabuleiro.
	for zoff in [-2.35, 2.35]:
		for i in 17:
			var a := lerpf(PI * 0.06, PI * 0.94, float(i) / 16.0)
			var pos := Vector3(cos(a) * 8.2, 0.05 + sin(a) * 2.55, zoff)
			var stone := _box(bridge, pos, Vector3(2.05, 1.05, 0.72), stone_material)
			stone.rotation.z = a - PI * 0.5
	for xoff in [-10.8, 10.8]:
		_box(bridge, Vector3(xoff, 1.05, 0), Vector3(3.4, 2.7, 6.0), stone_material)
	# Rampas de aproximação encostando no chão (build 178/QA: andando
	# travava na entrada; agora sobe andando, sem correr/pular).
	for end_side in [-1.0, 1.0]:
		var gy_end: float = height_at(cx + end_side * 21.0, BRIDGE_Z)
		for ri in 6:
			var rt := float(ri) / 5.0
			var rx: float = end_side * (length * 0.5 + 0.8 + ri * 1.6)
			var ry: float = lerpf(2.42, gy_end - 0.08, rt)
			var ramp := _box(bridge, Vector3(rx, ry, 0), Vector3(1.95, 0.32, 5.2), cobble_material)
			ramp.rotation.z = -end_side * atan2(2.63 - gy_end, 9.5)
	# Colisão simples do tabuleiro em rampas + guarda-corpos sólidos.
	var body := _static_body(bridge)
	# Uma rampa de colisão longa e contínua de cada lado: sem degrau
	# vertical para travar quem atravessa andando (QA build 176).
	for end_side in [-1.0, 1.0]:
		var ground_y: float = height_at(cx + end_side * 21.0, BRIDGE_Z)
		var deck_y := 2.63
		var run := 9.5
		var rise: float = deck_y - ground_y
		var rcs := CollisionShape3D.new()
		var rbs := BoxShape3D.new()
		rbs.size = Vector3(sqrt(run * run + rise * rise) + 1.5, 0.35, 5.2)
		rcs.shape = rbs
		rcs.position = Vector3(end_side * (length * 0.5 + run * 0.5 - 0.5), (deck_y + ground_y) * 0.5 - 0.10, 0)
		rcs.rotation.z = -end_side * atan2(rise, run)
		body.add_child(rcs)
	for i in 5:
		var t := (float(i) + 0.5) / 5.0
		var x := lerpf(-length * 0.5, length * 0.5, t)
		var y := 2.35 + sin(t * PI) * 1.65 + 0.28
		var slope := cos(t * PI) * PI * 1.65 / length
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(length / 5.0 + 0.4, 0.5, 5.2)
		cs.shape = bs
		cs.position = Vector3(x, y, 0)
		cs.rotation.z = atan(slope)
		body.add_child(cs)
		for side in [-2.55, 2.55]:
			var rail_cs := CollisionShape3D.new()
			var rail_bs := BoxShape3D.new()
			rail_bs.size = Vector3(length / 5.0 + 0.4, 1.05, 0.42)
			rail_cs.shape = rail_bs
			rail_cs.position = Vector3(x, y + 0.55, side)
			rail_cs.rotation.z = atan(slope)
			body.add_child(rail_cs)
	# Fitas de pedra densas sobre o terreno (build 190): a estrada nao
	# depende mais da cor dos vertices, entao nao rasga na saida da ponte
	# nem ao longo do caminho. Ombro de terra largo + pedra por cima.
	var shoulder_mat := StandardMaterial3D.new()
	shoulder_mat.albedo_color = Color(0.48, 0.38, 0.25)
	shoulder_mat.roughness = 0.98
	var road_routes: Array = []
	var east_route: Array[Vector2] = []
	for rz in range(-30, 105, 3):
		east_route.append(Vector2(river_x(float(rz)) + 11.0, float(rz)))
	road_routes.append(east_route)
	var branch_route: Array[Vector2] = []
	for rx in range(-62, int(cx + 14.0), 3):
		branch_route.append(Vector2(float(rx), BRIDGE_Z - 8.0))
	road_routes.append(branch_route)
	var ruins_route: Array[Vector2] = []
	for rz2 in range(4, 31, 3):
		ruins_route.append(Vector2(RUINS.x + 14.0, float(rz2)))
	road_routes.append(ruins_route)
	var city_route: Array[Vector2] = []
	for rx2 in range(100, 263, 4):
		city_route.append(Vector2(float(rx2), 58.0 - (float(rx2) - 100.0) * 0.16))
	road_routes.append(city_route)
	for route in road_routes:
		for layer in [[7.2, 0.035, shoulder_mat], [5.5, 0.075, cobble_material]]:
			var rverts := PackedVector3Array()
			var rnormals := PackedVector3Array()
			var ruvs := PackedVector2Array()
			var rindices := PackedInt32Array()
			var pts: Array = route
			for i in pts.size():
				var pt: Vector2 = pts[i]
				var nxt: Vector2 = pts[mini(i + 1, pts.size() - 1)]
				var prv: Vector2 = pts[maxi(i - 1, 0)]
				var dir := (nxt - prv).normalized()
				var side := Vector2(-dir.y, dir.x) * float(layer[0]) * 0.5
				for sgn in [-1.0, 1.0]:
					var q: Vector2 = pt + side * sgn
					var qy := ground_height_at(q.x, q.y) + float(layer[1])
					# Perto da ponte, a fita acompanha a rampa sem afundar.
					if absf(q.y - BRIDGE_Z) < 4.2 and q.x > cx + 8.0 and q.x < cx + 24.0:
						qy = maxf(qy, lerpf(2.72, height_at(cx + 21.0, BRIDGE_Z) + 0.10, clampf((q.x - cx - 8.0) / 16.0, 0.0, 1.0)))
					rverts.append(Vector3(q.x, qy, q.y))
					rnormals.append(Vector3.UP)
					ruvs.append(Vector2(0.0 if sgn < 0.0 else 1.0, float(i) * 0.55))
			for i in pts.size() - 1:
				var a := i * 2
				rindices.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])
			var rarr: Array = []
			rarr.resize(Mesh.ARRAY_MAX)
			rarr[Mesh.ARRAY_VERTEX] = rverts
			rarr[Mesh.ARRAY_NORMAL] = rnormals
			rarr[Mesh.ARRAY_TEX_UV] = ruvs
			rarr[Mesh.ARRAY_INDEX] = rindices
			var rmesh := ArrayMesh.new()
			rmesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, rarr)
			var rmi := MeshInstance3D.new()
			rmi.name = "EstradaPedra"
			rmi.mesh = rmesh
			rmi.material_override = layer[2]
			rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(rmi)
	# Aventais fisicos nas saidas da ponte (build 190): trapezio de pedra
	# da rampa ate a terra, cobrindo o recorte que aparecia na foto do Ryan.
	for sgn in [-1.0, 1.0]:
		var av := PackedVector3Array()
		var an := PackedVector3Array()
		var auv := PackedVector2Array()
		var ai := PackedInt32Array()
		for step in 7:
			var f := float(step) / 6.0
			var ax: float = cx + sgn * lerpf(15.0, 24.5, f)
			var half_w := lerpf(2.75, 3.35, f)
			var ay := lerpf(2.78, ground_height_at(cx + sgn * 24.5, BRIDGE_Z) + 0.04, f)
			for side in [-1.0, 1.0]:
				var az: float = BRIDGE_Z + side * half_w
				var gy := ground_height_at(ax, az) + 0.10
				av.append(Vector3(ax, maxf(ay, gy), az))
				an.append(Vector3.UP)
				auv.append(Vector2(0.0 if side < 0.0 else 1.6, f * 3.2))
		for step in 6:
			var a0 := step * 2
			ai.append_array([a0, a0 + 2, a0 + 1, a0 + 1, a0 + 2, a0 + 3])
		var aarr: Array = []
		aarr.resize(Mesh.ARRAY_MAX)
		aarr[Mesh.ARRAY_VERTEX] = av
		aarr[Mesh.ARRAY_NORMAL] = an
		aarr[Mesh.ARRAY_TEX_UV] = auv
		aarr[Mesh.ARRAY_INDEX] = ai
		var amesh := ArrayMesh.new()
		amesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, aarr)
		var ami := MeshInstance3D.new()
		ami.name = "SaidaPontePedra"
		ami.mesh = amesh
		ami.material_override = cobble_material
		ami.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ami)
	# Plataforma circular das ruínas.
	var ruins := Node3D.new()
	ruins.position = Vector3(RUINS.x, 3.1, RUINS.z)
	ruins.name = "Ruins"
	add_child(ruins)
	_cylinder(ruins, Vector3(0, 0.28, 0), 13.5, 0.56, stone_material, 44)
	_cylinder(ruins, Vector3(0, 0.68, 0), 10.8, 0.5, cobble_material, 40)
	_cylinder(ruins, Vector3(0, 1.02, 0), 4.4, 0.42, stone_material, 32)
	# Colisão da plataforma (com rampa de entrada pelo sul, lado do caminho)
	# e do altar.
	_add_static_cylinder(ruins, Vector3(0, 0.28, 0), 13.5, 0.56)
	_add_static_cylinder(ruins, Vector3(0, 0.68, 0), 10.8, 0.5)
	_add_static_box(ruins, Vector3(0, 0.05, 15.2), Vector3(4.2, 0.3, 4.6), Vector3(deg_to_rad(13.0), 0, 0))
	_add_static_box(ruins, Vector3(0, 0.62, 11.9), Vector3(4.2, 0.3, 3.4), Vector3(deg_to_rad(11.0), 0, 0))
	# Altar e cristal do Véu.
	_box(ruins, Vector3(0, 1.55, 0), Vector3(2.5, 0.75, 1.5), stone_material)
	_add_static_box(ruins, Vector3(0, 1.55, 0), Vector3(2.5, 0.75, 1.5))
	crystal = MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(0.85, 2.3, 0.85)
	crystal.mesh = prism
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color(0.35, 0.85, 1.0, 0.9)
	cm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cm.emission_enabled = true
	cm.emission = Color(0.15, 0.65, 1.0)
	cm.emission_energy_multiplier = 2.4
	cm.metallic = 0.1
	cm.roughness = 0.15
	crystal.material_override = cm
	crystal.position = Vector3(0, 3.15, 0)
	ruins.add_child(crystal)
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.35, 0.75, 1.0)
	glow.light_energy = 1.6
	glow.omni_range = 13.0
	glow.position = Vector3(0, 3.4, 0)
	ruins.add_child(glow)

func _build_player() -> void:
	player = CharacterBody3D.new()
	player.position = Vector3(SPAWN.x, height_at(SPAWN.x, SPAWN.z) + 0.4, SPAWN.z)
	player.floor_snap_length = 0.45
	player.floor_max_angle = deg_to_rad(52.0)
	player.collision_layer = LAYER_PLAYER
	player.collision_mask = LAYER_WORLD | LAYER_PROPS
	player.safe_margin = 0.08
	var cs := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.38
	capsule.height = 1.78
	cs.shape = capsule
	cs.position.y = 0.92
	player.add_child(cs)
	hero_visual = Node3D.new()
	player.add_child(hero_visual)
	_build_fallback_hero()
	add_child(player)
	yaw_node = Node3D.new()
	add_child(yaw_node)
	pitch_node = Node3D.new()
	yaw_node.add_child(pitch_node)
	spring = SpringArm3D.new()
	spring.spring_length = cam_dist + (1.6 if fly_mode else 0.0)
	spring.margin = 0.45
	spring.collision_mask = LAYER_WORLD | LAYER_PROPS
	pitch_node.add_child(spring)
	camera = Camera3D.new()
	camera.fov = 58.0
	camera.far = 6500.0  # horizonte dos continentes
	camera.position = Vector3(0, 0, spring.get_hit_length())
	camera.near = 0.08
	spring.add_child(camera)
	_update_camera(0.0)

func _build_fallback_hero() -> void:
	# Silhueta temporária só enquanto o paladino detalhado carrega.
	fallback_visual = Node3D.new()
	var armor := StandardMaterial3D.new()
	armor.albedo_color = Color(0.62, 0.68, 0.78)
	armor.metallic = 0.75
	armor.roughness = 0.35
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.12, 0.28, 0.72)
	cloth.roughness = 0.8
	_cylinder(fallback_visual, Vector3(0, 0.52, 0), 0.24, 1.04, cloth, 14)
	_cylinder(fallback_visual, Vector3(0, 1.28, 0), 0.31, 0.62, armor, 16)
	var head := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.21
	sphere.height = 0.42
	sphere.radial_segments = 18
	sphere.rings = 10
	sphere.material = armor
	head.mesh = sphere
	head.position.y = 1.82
	fallback_visual.add_child(head)
	_box(fallback_visual, Vector3(0, 1.18, -0.3), Vector3(0.72, 1.15, 0.08), cloth)
	hero_visual.add_child(fallback_visual)
	hero_visual.rotation.y = atan2(facing.x, facing.z)

func _panel_style(color: Color, radius := 18) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.corner_radius_top_left = radius
	s.corner_radius_top_right = radius
	s.corner_radius_bottom_left = radius
	s.corner_radius_bottom_right = radius
	s.border_color = Color(1, 1, 1, 0.28)
	s.set_border_width_all(1)
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 9
	s.content_margin_bottom = 9
	return s

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	hud_layer = layer
	layer.visible = false  # HUD só aparece quando o essencial estiver pronto
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	var top := PanelContainer.new()
	top.position = Vector2(18, 16)
	top.add_theme_stylebox_override("panel", _panel_style(Color(0.03, 0.07, 0.13, 0.68)))
	root.add_child(top)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	top.add_child(vb)
	var title := Label.new()
	title.text = "CRÔNICA VÉU  •  Eldoria"
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(1.0, 0.9, 0.62))
	vb.add_child(title)
	for spec in [["HP", Color(0.2, 0.9, 0.38), 0.92], ["MP", Color(0.2, 0.55, 1.0), 0.78]]:
		var bar := ProgressBar.new()
		bar.min_value = 0
		bar.max_value = 100
		bar.value = spec[2] * 100.0
		bar.custom_minimum_size = Vector2(250, 16)
		bar.show_percentage = false
		bar.add_theme_stylebox_override("background", _panel_style(Color(0, 0, 0, 0.55), 8))
		bar.add_theme_stylebox_override("fill", _panel_style(spec[1], 8))
		vb.add_child(bar)
		if spec[0] == "HP":
			hp_bar = bar
		else:
			mp_bar = bar
	status_label = Label.new()
	status_label.text = "Preparando o Vale do Véu…"
	status_label.position = Vector2(20, 132)
	status_label.add_theme_font_size_override("font_size", 17)
	status_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.92))
	status_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	status_label.add_theme_constant_override("shadow_offset_x", 2)
	status_label.add_theme_constant_override("shadow_offset_y", 2)
	root.add_child(status_label)
	var hero_btn := Button.new()
	hero_btn.text = "Personagem: Mulher" if hero_is_female else "Personagem: Homem"
	hero_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	hero_btn.position = Vector2(-238, 16)
	hero_btn.custom_minimum_size = Vector2(220, 52)
	hero_btn.add_theme_font_size_override("font_size", 19)
	hero_btn.add_theme_stylebox_override("normal", _panel_style(Color(0.04, 0.1, 0.18, 0.62), 26))
	hero_btn.pressed.connect(func() -> void:
		hero_is_female = not hero_is_female
		hero_btn.text = "Personagem: Mulher" if hero_is_female else "Personagem: Homem"
		_build_hero_asset()
	)
	root.add_child(hero_btn)
	quality_button = Button.new()
	quality_button.text = "Qualidade: " + QUALITY_NAMES[quality]
	quality_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	quality_button.position = Vector2(-238, 76)
	quality_button.custom_minimum_size = Vector2(220, 48)
	quality_button.add_theme_font_size_override("font_size", 18)
	quality_button.add_theme_stylebox_override("normal", _panel_style(Color(0.04, 0.1, 0.18, 0.62), 24))
	quality_button.pressed.connect(func() -> void:
		quality = (quality + 1) % 3
		_apply_quality()
		_save_settings())
	root.add_child(quality_button)
	fps_label = Label.new()
	fps_label.text = ""
	fps_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	fps_label.position = Vector2(-238, 130)
	fps_label.custom_minimum_size = Vector2(220, 28)
	fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fps_label.add_theme_font_size_override("font_size", 16)
	fps_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	fps_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	fps_label.add_theme_constant_override("shadow_offset_x", 1)
	fps_label.add_theme_constant_override("shadow_offset_y", 1)
	root.add_child(fps_label)
	joy_base = Panel.new()
	joy_base.size = Vector2(150, 150)
	joy_base.position = Vector2(34, 720 - 184)
	joy_base.add_theme_stylebox_override("panel", _panel_style(Color(0.02, 0.05, 0.1, 0.42), 75))
	root.add_child(joy_base)
	joy_knob = Panel.new()
	joy_knob.size = Vector2(62, 62)
	joy_knob.add_theme_stylebox_override("panel", _panel_style(Color(1, 1, 1, 0.55), 31))
	root.add_child(joy_knob)
	_update_joy_visual()
	var buttons := VBoxContainer.new()
	action_buttons_box = buttons
	buttons.anchor_left = 1.0
	buttons.anchor_right = 1.0
	buttons.anchor_top = 1.0
	buttons.anchor_bottom = 1.0
	buttons.offset_left = -124.0
	buttons.offset_right = -28.0
	buttons.offset_top = -448.0
	buttons.offset_bottom = -28.0
	buttons.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	buttons.grow_vertical = Control.GROW_DIRECTION_BEGIN
	buttons.add_theme_constant_override("separation", 12)
	root.add_child(buttons)
	for spec in [["atacar", "attack", "Atacar"], ["espada", "weapon", "Trocar arma"],
			["pular", "jump", "Pular / subir voando"], ["correr", "run", "Correr / descer voando"]]:
		var b := Button.new()
		b.custom_minimum_size = Vector2(96, 96)
		b.add_theme_stylebox_override("normal", _panel_style(Color(0.04, 0.1, 0.18, 0.62), 48))
		b.add_theme_stylebox_override("pressed", _panel_style(Color(0.16, 0.42, 0.8, 0.78), 48))
		_set_button_icon(b, spec[0], spec[2])
		if spec[1] == "attack":
			b.button_down.connect(func() -> void: _attack())
		elif spec[1] == "weapon":
			weapon_label = b
			b.button_down.connect(func() -> void: _cycle_weapon())
		elif spec[1] == "jump":
			b.button_down.connect(func() -> void:
				jump_queued = true
				jump_held = true)
			b.button_up.connect(func() -> void: jump_held = false)
		else:
			b.button_down.connect(func() -> void: run_held = true)
			b.button_up.connect(func() -> void: run_held = false)
		buttons.add_child(b)
	_build_settings_button(root)


## Ícones livres do game-icons.net (CC BY 3.0, crédito em docs/creditos.md):
## botão vira desenho, sem nome escrito; o nome fica no tooltip.
func _set_button_icon(b: Button, icon_name: String, label: String) -> void:
	var path := "res://prototipo/icons/" + icon_name + ".svg"
	if ResourceLoader.exists(path):
		b.icon = load(path) as Texture2D
	b.expand_icon = true
	b.add_theme_constant_override("icon_max_width", 62)
	b.clip_contents = true
	b.text = ""
	b.tooltip_text = label
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if not hud_icon_buttons.has(b):
		hud_icon_buttons.append(b)
		b.set_meta("base_size", b.custom_minimum_size)


func _build_settings_button(root: Control) -> void:
	var btn := Button.new()
	btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	btn.position = Vector2(-92, 140)
	btn.custom_minimum_size = Vector2(72, 64)
	btn.add_theme_stylebox_override("normal", _panel_style(Color(0.04, 0.1, 0.18, 0.66), 30))
	_set_button_icon(btn, "config", "Configurações")
	btn.pressed.connect(func() -> void: _toggle_settings(root))
	root.add_child(btn)
	_apply_settings()

func _settings_slider(vb: VBoxContainer, titulo: String, min_v: float, max_v: float,
		valor: float, ao_mudar: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var lab := Label.new()
	lab.text = titulo
	lab.custom_minimum_size = Vector2(300, 0)
	lab.add_theme_font_size_override("font_size", 20)
	row.add_child(lab)
	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = 0.01
	slider.value = valor
	slider.custom_minimum_size = Vector2(280, 44)
	slider.value_changed.connect(ao_mudar)
	row.add_child(slider)
	vb.add_child(row)

func _toggle_settings(root: Control) -> void:
	if settings_panel != null:
		settings_panel.visible = not settings_panel.visible
		return
	settings_panel = PanelContainer.new()
	settings_panel.set_anchors_preset(Control.PRESET_CENTER)
	settings_panel.position = Vector2(-340, -320)
	settings_panel.custom_minimum_size = Vector2(680, 640)
	settings_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.03, 0.06, 0.12, 0.95), 20))
	root.add_child(settings_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	settings_panel.add_child(vb)
	var header := HBoxContainer.new()
	var title := Label.new()
	title.text = "⚙️ Configurações"
	title.add_theme_font_size_override("font_size", 28)
	header.add_child(title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(56, 48)
	close_btn.add_theme_font_size_override("font_size", 22)
	close_btn.pressed.connect(func() -> void: settings_panel.visible = false)
	header.add_child(close_btn)
	vb.add_child(header)
	var gfx := HBoxContainer.new()
	gfx.add_theme_constant_override("separation", 10)
	var gfx_lab := Label.new()
	gfx_lab.text = "Gráficos"
	gfx_lab.custom_minimum_size = Vector2(300, 0)
	gfx_lab.add_theme_font_size_override("font_size", 20)
	gfx.add_child(gfx_lab)
	for q in 3:
		var qb := Button.new()
		qb.text = QUALITY_NAMES[q]
		qb.custom_minimum_size = Vector2(88, 48)
		qb.add_theme_font_size_override("font_size", 18)
		qb.pressed.connect(func() -> void:
			quality = q
			_apply_quality()
			_save_settings())
		gfx.add_child(qb)
	vb.add_child(gfx)
	_settings_slider(vb, "Volume da música", 0.0, 1.0, cfg_vol_musica,
		func(v: float) -> void: cfg_vol_musica = v; _save_settings())
	_settings_slider(vb, "Volume do ambiente", 0.0, 1.0, cfg_vol_ambiente,
		func(v: float) -> void: cfg_vol_ambiente = v; _save_settings())
	_settings_slider(vb, "Sensibilidade da câmera", 0.4, 2.2, cfg_cam_sens,
		func(v: float) -> void: cfg_cam_sens = v; _save_settings())
	var inv := CheckBox.new()
	inv.text = "Inverter câmera (vertical)"
	inv.button_pressed = cfg_cam_invert
	inv.add_theme_font_size_override("font_size", 20)
	inv.toggled.connect(func(on: bool) -> void: cfg_cam_invert = on; _save_settings())
	vb.add_child(inv)
	_settings_slider(vb, "Tamanho dos botões (HUD)", 0.75, 1.35, cfg_hud_scale,
		func(v: float) -> void: cfg_hud_scale = v; _save_settings())
	_settings_slider(vb, "Transparência dos botões", 0.35, 1.0, cfg_hud_alpha,
		func(v: float) -> void: cfg_hud_alpha = v; _save_settings())
	_settings_slider(vb, "Posição dos botões (altura)", -140.0, 60.0, cfg_hud_y,
		func(v: float) -> void: cfg_hud_y = v; _save_settings())
	var note := Label.new()
	note.text = "Tudo salva sozinho e fica do seu jeito na próxima abertura 💛"
	note.add_theme_font_size_override("font_size", 17)
	vb.add_child(note)

func _update_joy_visual() -> void:
	if joy_base == null or joy_knob == null:
		return  # HUD ainda montando em fatias atrás do vídeo
	var viewport := get_viewport().get_visible_rect().size
	var base_pos := Vector2(34, viewport.y - 184) if not joy_active else joy_origin - Vector2(75, 75)
	joy_base.position = base_pos
	joy_knob.position = base_pos + Vector2(44, 44) + joy_vec * 40.0

func _unhandled_input(event: InputEvent) -> void:
	if loading_active:
		return
	var viewport := get_viewport().get_visible_rect().size
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed and t.position.x < viewport.x * 0.45 and t.position.y > viewport.y * 0.38 and joy_id == -1:
			joy_active = true
			joy_id = t.index
			joy_origin = t.position
			joy_vec = Vector2.ZERO
		elif t.pressed and cam_touch_id == -1:
			cam_touch_id = t.index
		elif not t.pressed:
			if t.index == joy_id:
				joy_active = false
				joy_id = -1
				joy_vec = Vector2.ZERO
			if t.index == cam_touch_id:
				cam_touch_id = -1
		_update_joy_visual()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == joy_id:
			var delta := d.position - joy_origin
			# Origem acompanha o dedo além do raio: nunca trava na borda
			# nem inverte quando o dedo passa do centro.
			if delta.length() > 52.0:
				joy_origin += delta - delta.normalized() * 52.0
				delta = d.position - joy_origin
			joy_vec = delta / 52.0
			if joy_vec.length() > 1.0:
				joy_vec = joy_vec.normalized()
			_update_joy_visual()
		elif d.index == cam_touch_id:
			cam_yaw -= d.relative.x * 0.005 * cfg_cam_sens
			var pitch_dir := -1.0 if cfg_cam_invert else 1.0
			cam_pitch = clampf(cam_pitch + d.relative.y * 0.004 * cfg_cam_sens * pitch_dir, -0.18, 0.82)
	elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		var m := event as InputEventMouseMotion
		cam_yaw -= m.relative.x * 0.005 * cfg_cam_sens
		var pitch_dir2 := -1.0 if cfg_cam_invert else 1.0
		cam_pitch = clampf(cam_pitch + m.relative.y * 0.004 * cfg_cam_sens * pitch_dir2, -0.18, 0.82)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			cam_dist = clampf(cam_dist - 0.7, 4.0, 11.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			cam_dist = clampf(cam_dist + 0.7, 4.0, 11.0)

func _move_input(delta: float) -> Vector2:
	var raw := _input_vector()
	var mag := raw.length()
	var target := Vector2.ZERO
	if mag > 0.14:  # zona morta: dedo parado não anda sozinho
		target = raw.normalized() * clampf((mag - 0.14) / 0.86, 0.0, 1.0)
	# Suavização: resposta firme sem tranco nem atraso perceptível.
	joy_smooth = joy_smooth.lerp(target, clampf(delta * 14.0, 0.0, 1.0))
	if target == Vector2.ZERO and joy_smooth.length() < 0.03:
		joy_smooth = Vector2.ZERO
	return joy_smooth

func _input_vector() -> Vector2:
	var v := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		v.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		v.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		v.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		v.y += 1.0
	if v.length() > 0.01:
		return v.normalized()
	return joy_vec

## Nível da água na posição (rio, lago, oceano); -999 se não há água.
func water_level_at(x: float, z: float) -> float:
	if absf(x - river_x(z)) < 4.6 and z < 138.0:
		return 0.22 if z < 112.0 else lerpf(0.22, 0.05, _smoothstep(112.0, 140.0, z))
	if Vector2((x - 74.0) / 30.5, (z + 30.0) / 21.5).length() < 1.0:
		return 0.16
	if z > 122.0 and height_at(x, z) < 0.25:
		return 0.05
	return -999.0

func _physics_process(delta: float) -> void:
	if player == null or loading_active:
		return
	var input := _move_input(delta)
	var forward := Vector3(-sin(cam_yaw), 0, -cos(cam_yaw))
	var right := Vector3(cos(cam_yaw), 0, -sin(cam_yaw))
	var wish := (right * input.x - forward * input.y)
	if wish.length() > 1.0:
		wish = wish.normalized()
	var joy_mag := input.length()
	var running := (run_held and not fly_mode) or Input.is_key_pressed(KEY_SHIFT) or joy_mag > 0.92
	var speed := 8.6 if running else 5.2
	if fly_mode:
		speed = 19.0 if Input.is_key_pressed(KEY_SHIFT) else 13.5
	if mounted == "horse":
		speed = 14.5 if running else 9.0
	speed *= speed_mult * (1.0 + int(skills.get("velocidade", 0)) * 0.06)
	if mounted == "boat":
		if wish.length() > 0.12:
			boat_yaw = lerp_angle(boat_yaw, atan2(wish.x, wish.z), clampf(delta * 1.6, 0.0, 1.0))
			boat_speed = move_toward(boat_speed, 11.0 if running else 7.0, delta * 3.0)
		else:
			boat_speed = move_toward(boat_speed, 0.0, delta * 2.0)
		var boat_dir := Vector3(sin(boat_yaw), 0, cos(boat_yaw))
		boat_pos += boat_dir * boat_speed * delta
		boat_pos.y = 0.05
		if boat_node != null:
			boat_node.global_position = boat_pos
			boat_node.rotation.y = boat_yaw
		player.global_position = boat_pos + Vector3(0, 1.55, 0)
		player.velocity = Vector3.ZERO
		facing = facing.slerp(boat_dir, clampf(delta * 4.0, 0.0, 1.0)).normalized()
		hero_visual.rotation.y = lerp_angle(hero_visual.rotation.y, atan2(facing.x, facing.z) + PI, clampf(delta * 8.0, 0.0, 1.0))
		move_speed_now = boat_speed
		_update_camera(delta)
		return
	# Água: raso freia (resistência); fundo vira nado com flutuação.
	var water_y := water_level_at(player.global_position.x, player.global_position.z)
	var depth := water_y - player.global_position.y if water_y > -100.0 else -1.0
	in_shallow_water = depth > 0.12 and depth <= 0.62
	if depth > 0.62 and mounted == "":
		swimming = true
	elif swimming and (depth < 0.35 or (player.is_on_floor() and depth < 0.62)):
		swimming = false
	if swimming:
		speed *= 0.85 if depth < 0.95 else 0.55  # perto da margem, sobe andando
	elif in_shallow_water:
		speed *= 0.62
	var horizontal := wish * speed
	# Correnteza do rio: empurra rio abaixo, forte no meio, fraca nas
	# margens; nadando contra ou para a margem o jogador escapa.
	if swimming or in_shallow_water:
		horizontal += river_current_at(player.global_position) * (1.0 if swimming else 0.45)
	if fly_mode:
		# Voo de verdade: subir segurando PULAR, descer segurando CORRER,
		# pairar suave no meio e pouso macio perto do chão.
		var target_vy := 0.0
		if jump_held or Input.is_key_pressed(KEY_SPACE):
			target_vy = 7.5
		elif run_held or Input.is_key_pressed(KEY_CTRL):
			target_vy = -7.0
		else:
			# Olhar pra cima sobe, pra baixo desce (pedido do Ryan).
			target_vy = clampf(-cam_pitch, -1.0, 1.0) * 7.5 + sin(Time.get_ticks_msec() * 0.0022) * 0.3
		var ground_d := player.global_position.y - ground_height_at(player.global_position.x, player.global_position.z)
		if target_vy < 0.0 and ground_d < 2.4:
			target_vy = maxf(target_vy, -0.6 - ground_d * 1.4)
		vel_y = move_toward(vel_y, target_vy, 16.0 * delta)
		fly_hvel = fly_hvel.lerp(horizontal, clampf(delta * 3.2, 0.0, 1.0))
		horizontal = fly_hvel
	elif landing_mode:
		# Pouso seguro do /dsvoar: desce devagar, sem cair de uma vez.
		horizontal = horizontal * 0.35
		var gh_land := ground_height_at(player.global_position.x, player.global_position.z)
		var alt := player.global_position.y - gh_land
		vel_y = move_toward(vel_y, -clampf(alt * 0.55, 0.7, 2.6), 10.0 * delta)
		if player.is_on_floor() or alt < 0.25:
			landing_mode = false
			vel_y = -1.0
			_show_status("Pousou! 🪂")
	elif swimming:
		var float_y := water_y - 0.82  # peito na água, cabeça fora
		swim_boost_timer = maxf(swim_boost_timer - delta, 0.0)
		if jump_queued or Input.is_key_pressed(KEY_SPACE):
			swim_boost_timer = 0.38  # impulso sustentado p/ subir/sair
		# Ajuda a subir na margem: nadando contra a encosta rasa, sobe junto.
		var ahead := player.global_position + facing * 1.3
		if wish.length() > 0.1 and depth < 1.05 and height_at(ahead.x, ahead.z) > water_y - 0.6:
			swim_boost_timer = maxf(swim_boost_timer, 0.2)
		if swim_boost_timer > 0.0:
			vel_y = 3.4
		else:
			# Flutuação com amortecimento: freia a queda ao entrar na
			# água (não afunda fundo) e sobe suave até boiar.
			vel_y = clampf((float_y - player.global_position.y) * 4.5, -0.85, 2.2)
	elif player.is_on_floor():
		vel_y = -1.0
		if jump_queued or Input.is_key_pressed(KEY_SPACE):
			vel_y = 7.4
	else:
		vel_y = maxf(vel_y - 21.0 * delta, -28.0)
	jump_queued = false
	if not fly_mode:
		fly_hvel = horizontal
	player.velocity = Vector3(horizontal.x, vel_y, horizontal.z)
	player.move_and_slide()
	# Trava da fonte: nem a pé nem montado atravessa a bacia (voando
	# por cima pode). A colisão física segura; isto garante o cavalo.
	if not fly_mode and player.global_position.y > 1.5 and player.global_position.y < 7.5:
		var fdelta := Vector2(player.global_position.x - CITY_CENTER.x, player.global_position.z - CITY_CENTER.z)
		var fmin := 6.35 if mounted == "horse" else 5.05
		if fdelta.length() < fmin and fdelta.length() > 0.01:
			var pushed := CITY_CENTER + Vector3(fdelta.normalized().x * fmin, 0, fdelta.normalized().y * fmin)
			player.global_position.x = pushed.x
			player.global_position.z = pushed.z
	if mounted == "horse":
		horse_pos = player.global_position - Vector3(0, 1.55, 0)
		horse_pos.y = ground_height_at(horse_pos.x, horse_pos.z)
		horse_yaw = atan2(facing.x, facing.z)
		if horse_node != null:
			horse_node.global_position = horse_pos + Vector3(0, absf(sin(gait_phase * 2.0)) * clampf(move_speed_now * 0.012, 0.0, 0.14), 0)
			horse_node.rotation.y = horse_yaw
			_play_mob_anim(horse_node, "Gallop" if move_speed_now > 10.0 else ("Walk" if move_speed_now > 1.0 else "Idle"))
			if horse_node.has_meta("legs"):
				var hlegs: Array = horse_node.get_meta("legs")
				var hswing := sin(gait_phase * 2.0) * clampf(move_speed_now * 0.055, 0.0, 0.75)
				for li in hlegs.size():
					(hlegs[li] as Node3D).rotation.x = hswing if li % 2 == 0 else -hswing
	# Empurrar objetos físicos leves (barris/caixas) andando contra eles.
	for i in player.get_slide_collision_count():
		var collision := player.get_slide_collision(i)
		var collider := collision.get_collider()
		if collider is RigidBody3D:
			var push_dir := -collision.get_normal()
			push_dir.y = 0.0
			if push_dir.length() > 0.01 and horizontal.length() > 0.4:
				(collider as RigidBody3D).apply_central_impulse(
					push_dir.normalized() * 85.0 * delta * clampf(horizontal.length() / 5.2, 0.5, 1.6))
	# Objetos leves na água são levados pela correnteza.
	for body in prop_bodies:
		if is_instance_valid(body):
			var bp := (body as RigidBody3D).global_position
			var cur := river_current_at(bp)
			if cur.length() > 0.05 and water_level_at(bp.x, bp.z) > bp.y - 0.7:
				(body as RigidBody3D).apply_central_force(cur * 26.0)
	if player.global_position.y < -4.0:
		player.global_position = Vector3(SPAWN.x, height_at(SPAWN.x, SPAWN.z) + 0.5, SPAWN.z)
		vel_y = 0.0
	elif mounted == "" and not fly_mode and not swimming:
		# Trava anti-queda: chunk ainda construindo não vira buraco.
		var gh := ground_height_at(player.global_position.x, player.global_position.z)
		if gh > 0.2 and player.global_position.y < gh - 2.2:
			player.global_position.y = gh + 0.1
			vel_y = 0.0
	move_speed_now = Vector2(player.velocity.x, player.velocity.z).length()
	if wish.length() > 0.12:
		facing = facing.slerp(wish.normalized(), clampf(delta * 10.0, 0.0, 1.0)).normalized()
	var swim_tilt := -0.52 if swimming and not landing_mode else 0.0
	var fly_tilt := 0.0
	if fly_mode:
		fly_tilt = clampf(move_speed_now * 0.038, 0.0, 0.62) - clampf(vel_y, -7.0, 7.0) * 0.022
		var bank_target := clampf(-input.x * clampf(move_speed_now / 13.5, 0.0, 1.0) * 0.55, -0.55, 0.55)
		fly_bank = lerpf(fly_bank, bank_target, clampf(delta * 5.0, 0.0, 1.0))
	else:
		fly_bank = lerpf(fly_bank, 0.0, clampf(delta * 6.0, 0.0, 1.0))
	hero_visual.rotation.x = lerpf(hero_visual.rotation.x, swim_tilt + fly_tilt, clampf(delta * 5.0, 0.0, 1.0))
	hero_visual.rotation.z = fly_bank if not landing_mode else lerpf(hero_visual.rotation.z, 0.0, clampf(delta * 8.0, 0.0, 1.0))
	hero_visual.position.y = lerpf(hero_visual.position.y, 1.22 if mounted == "horse" else (-0.18 if swimming else 0.0), clampf(delta * 6.0, 0.0, 1.0))
	hero_visual.rotation.y = lerp_angle(hero_visual.rotation.y, atan2(facing.x, facing.z) + PI, clampf(delta * 12.0, 0.0, 1.0))
	if player.is_on_floor() and not was_on_floor and vel_y <= 0.0:
		land_timer = 0.22
	was_on_floor = player.is_on_floor()
	_animate_hero(delta)
	_update_camera(delta)

func _update_camera(delta: float) -> void:
	if yaw_node == null:
		return
	if shot_mode == "aerial" and assets_ready:
		yaw_node.global_position = Vector3(0, 0, 0)
		yaw_node.rotation = Vector3.ZERO
		pitch_node.rotation = Vector3.ZERO
		spring.spring_length = 0.0
		camera.global_position = Vector3(6.0, 96.0, 208.0)
		camera.look_at(Vector3(-4.0, 0.0, -28.0), Vector3.UP)
		return
	if shot_mode == "ruins" and assets_ready:
		yaw_node.global_position = Vector3(RUINS.x + 25.0, 8.0, RUINS.z + 31.0)
		yaw_node.rotation = Vector3.ZERO
		pitch_node.rotation = Vector3.ZERO
		spring.spring_length = 0.0
		camera.global_position = yaw_node.global_position
		camera.look_at(Vector3(RUINS.x, 5.0, RUINS.z), Vector3.UP)
		return
	var target := player.global_position + Vector3(0, 1.72, 0)
	yaw_node.global_position = target if delta == 0.0 else yaw_node.global_position.lerp(target, clampf(delta * 18.0, 0.0, 1.0))
	yaw_node.rotation.y = cam_yaw
	pitch_node.rotation.x = -cam_pitch
	spring.spring_length = cam_dist + (1.6 if fly_mode else 0.0)
	camera.position = Vector3(0, 0, spring.get_hit_length())
	camera.rotation = Vector3.ZERO
	# Camera nunca embaixo do terreno nem da agua (bug do lago invertido).
	var cp := camera.global_position
	var min_y := ground_height_at(cp.x, cp.z) + 0.45
	var wy := water_level_at(cp.x, cp.z)
	if wy > -100.0:
		min_y = maxf(min_y, wy + 0.35)
	if cp.y < min_y:
		camera.global_position = Vector3(cp.x, min_y, cp.z)

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

func _setup_hero_bones(root: Node3D) -> void:
	hero_skeleton = _find_skeleton(root)
	hero_rest.clear()
	hero_bones.clear()
	if hero_skeleton == null:
		return
	# Rig humanoide VRoid (J_Bip_*), com fallback para nomes Mixamo.
	var wanted := {
		"hips": ["J_Bip_C_Hips", "mixamorig_Hips"], "spine": ["J_Bip_C_Spine", "mixamorig_Spine"],
		"chest": ["J_Bip_C_Chest", "mixamorig_Spine1"], "head": ["J_Bip_C_Head", "mixamorig_Head"],
		"arm_l": ["J_Bip_L_UpperArm", "mixamorig_LeftArm"], "arm_r": ["J_Bip_R_UpperArm", "mixamorig_RightArm"],
		"fore_l": ["J_Bip_L_LowerArm", "mixamorig_LeftForeArm"], "fore_r": ["J_Bip_R_LowerArm", "mixamorig_RightForeArm"],
		"leg_l": ["J_Bip_L_UpperLeg", "mixamorig_LeftUpLeg"], "leg_r": ["J_Bip_R_UpperLeg", "mixamorig_RightUpLeg"],
		"shin_l": ["J_Bip_L_LowerLeg", "mixamorig_LeftLeg"], "shin_r": ["J_Bip_R_LowerLeg", "mixamorig_RightLeg"],
		"foot_l": ["J_Bip_L_Foot", "mixamorig_LeftFoot"], "foot_r": ["J_Bip_R_Foot", "mixamorig_RightFoot"],
	}
	for key in wanted:
		var idx := -1
		for bone_name in wanted[key]:
			idx = hero_skeleton.find_bone(bone_name)
			if idx >= 0:
				break
		if idx >= 0:
			hero_bones[key] = idx
			hero_rest[key] = hero_skeleton.get_bone_rest(idx)

func _pose_bone(key: String, axis: Vector3, angle: float) -> void:
	if not hero_bones.has(key):
		return
	var idx: int = hero_bones[key]
	var rest: Transform3D = hero_rest[key]
	var q := Quaternion(axis.normalized(), angle) * rest.basis.get_rotation_quaternion()
	hero_skeleton.set_bone_pose_rotation(idx, q)

func _pose_bone_euler(key: String, angles: Vector3) -> void:
	if not hero_bones.has(key):
		return
	var idx: int = hero_bones[key]
	var rest: Transform3D = hero_rest[key]
	var q := Basis.from_euler(angles).get_rotation_quaternion() * rest.basis.get_rotation_quaternion()
	hero_skeleton.set_bone_pose_rotation(idx, q)


func _hero_anim_update(delta: float) -> void:
	var want := "Idle"
	var spd := 1.0
	if dash_timer > 0.0:
		want = "Jump"
		spd = 0.35
	elif attack_timer > 0.0:
		want = ["Attack", "Magic", "Bow"][weapon_index]
		spd = 1.15
	elif swimming:
		want = "Swim"
		spd = 0.9
	elif fly_mode and player != null and not player.is_on_floor():
		want = "Jump"
		spd = 0.55
	elif player != null and not player.is_on_floor() and mounted == "" and not fly_mode:
		want = "Jump"
		spd = 1.0
	elif move_speed_now > 6.4:
		want = "Run"
		spd = clampf(move_speed_now / 6.0, 0.95, 1.55)  # pernas: passada casa com a velocidade
	elif move_speed_now > 0.4:
		want = "Walk"
		spd = clampf(move_speed_now / 3.4, 0.9, 1.6)  # pernas: sem deslizar
	if hero_anim_state != want:
		hero_anim_state = want
		var anim := hero_anim.get_animation(want)
		if anim != null:
			anim.loop_mode = Animation.LOOP_NONE if want in ["Attack", "Magic", "Bow"] else Animation.LOOP_LINEAR
		hero_anim.play(want, 0.18)
	hero_anim.speed_scale = spd

func _animate_hero(delta: float) -> void:
	if hero_anim != null and hero_anim.has_animation("Walk"):
		_hero_anim_update(delta)
		# Bracos junto ao corpo balancando opostos as pernas (sem rigido/aberto).
		if hero_skeleton != null and hero_anim_state in ["Walk", "Run"]:
			gait_phase = fmod(gait_phase + move_speed_now * maxf(delta, 0.001) * TAU / lerpf(1.55, 2.75, clampf(move_speed_now / 8.6, 0.0, 1.0)), TAU)
			var sw := sin(gait_phase) * (0.42 if hero_anim_state == "Walk" else 0.62)
			_pose_bone_euler("arm_l", Vector3(-sw, 0.0, 1.02))
			_pose_bone_euler("arm_r", Vector3(sw, 0.0, -1.02))
			_pose_bone("fore_l", Vector3.RIGHT, -0.45 - maxf(sin(gait_phase), 0.0) * 0.35)
			_pose_bone("fore_r", Vector3.RIGHT, -0.45 - maxf(-sin(gait_phase), 0.0) * 0.35)
		return
	if hero_skeleton == null:
		if fallback_visual != null:
			fallback_visual.position.y = absf(sin(anim_time * 2.0)) * 0.035 * clampf(move_speed_now / 5.0, 0.0, 1.0)
		return
	var d := maxf(delta, 0.001)
	var speed_factor := clampf(move_speed_now / 8.6, 0.0, 1.0)
	var grounded := player != null and player.is_on_floor()
	var airborne := player != null and not grounded and not swimming
	move_blend = move_toward(move_blend, clampf(move_speed_now / 4.6, 0.0, 1.0) if grounded else 0.0, d * 5.5)
	air_blend = move_toward(air_blend, 1.0 if airborne else 0.0, d * 7.0)
	swim_blend = move_toward(swim_blend, 1.0 if swimming else 0.0, d * 4.5)
	land_timer = maxf(land_timer - d, 0.0)
	# Fase da passada pela DISTÂNCIA percorrida: o pé não desliza no chão.
	if grounded and move_speed_now > 0.25:
		var cycle_len := lerpf(1.55, 2.75, speed_factor)
		gait_phase = fmod(gait_phase + move_speed_now * d * TAU / cycle_len, TAU)
	if swimming:
		gait_phase = fmod(gait_phase + d * 4.6, TAU)
	var ph := gait_phase
	var s1 := sin(ph)
	var c1 := cos(ph)
	var amp := lerpf(0.42, 0.72, speed_factor) * move_blend
	var idle := sin(Time.get_ticks_msec() * 0.0016) * 0.022
	var land := sin(clampf(land_timer / 0.22, 0.0, 1.0) * PI) if land_timer > 0.0 else 0.0
	# Pernas: balanço + joelho dobrando só na fase de avanço da perna.
	var leg_l := s1 * amp
	var leg_r := -s1 * amp
	var knee_l := (maxf(-c1, 0.0) * lerpf(0.55, 1.05, speed_factor) + 0.04) * move_blend
	var knee_r := (maxf(c1, 0.0) * lerpf(0.55, 1.05, speed_factor) + 0.04) * move_blend
	# No ar: perna da frente dobrada, de trás estendida; caindo, abre os braços.
	var air_leg_l := 0.62 if vel_y > 0.5 else 0.30
	var air_leg_r := -0.38 if vel_y > 0.5 else 0.12
	leg_l = lerpf(leg_l, air_leg_l, air_blend)
	leg_r = lerpf(leg_r, air_leg_r, air_blend)
	knee_l = lerpf(knee_l, 1.05 if vel_y > 0.5 else 0.55, air_blend)
	knee_r = lerpf(knee_r, 0.35, air_blend)
	# Nado: pernada alternada curta.
	leg_l = lerpf(leg_l, s1 * 0.38, swim_blend)
	leg_r = lerpf(leg_r, -s1 * 0.38, swim_blend)
	knee_l = lerpf(knee_l, 0.25 + maxf(-c1, 0.0) * 0.3, swim_blend)
	knee_r = lerpf(knee_r, 0.25 + maxf(c1, 0.0) * 0.3, swim_blend)
	leg_l += land * 0.38
	leg_r += land * 0.38
	knee_l += land * 0.75
	knee_r += land * 0.75
	_pose_bone("leg_l", Vector3.RIGHT, leg_l)
	_pose_bone("leg_r", Vector3.RIGHT, leg_r)
	_pose_bone("shin_l", Vector3.RIGHT, knee_l)
	_pose_bone("shin_r", Vector3.RIGHT, knee_r)
	_pose_bone("foot_l", Vector3.RIGHT, -leg_l * 0.45 + knee_l * 0.18)
	_pose_bone("foot_r", Vector3.RIGHT, -leg_r * 0.45 + knee_r * 0.18)
	# Braços opostos às pernas, cotovelo dobrando no avanço.
	var arm_amp := amp * 0.82
	var arm_l_x := -s1 * arm_amp + idle
	var arm_r_x := s1 * arm_amp - idle
	var arm_z := lerpf(1.18, 1.02, speed_factor * move_blend)
	var fore_l := -0.28 - maxf(s1, 0.0) * 0.45 * move_blend
	var fore_r := -0.28 - maxf(-s1, 0.0) * 0.45 * move_blend
	# Ataque: arma o braço atrás e corta pra frente com giro do tronco.
	var attack_twist := 0.0
	if attack_timer > 0.0:
		var at := clampf((0.38 - attack_timer) / 0.38, 0.0, 1.0)
		var wind := sin(clampf(at / 0.32, 0.0, 1.0) * PI * 0.5) if at < 0.32 else 0.0
		var slash := sin(clampf((at - 0.32) / 0.68, 0.0, 1.0) * PI) if at >= 0.32 else 0.0
		arm_r_x = lerpf(arm_r_x, 0.85, wind) + slash * -2.15
		fore_r = lerpf(fore_r, -0.9, wind) + slash * 0.55
		attack_twist = wind * 0.32 - slash * 0.42
	# No ar / caindo: braços sobem e abrem.
	arm_l_x = lerpf(arm_l_x, -0.55 if vel_y > 0.5 else -0.25, air_blend)
	arm_r_x = lerpf(arm_r_x, -0.85 if vel_y > 0.5 else -0.45, air_blend)
	arm_z = lerpf(arm_z, 0.55, air_blend)
	# Nado crawl: braços girando alternados.
	var crawl_l := sin(ph)
	var crawl_r := sin(ph + PI)
	arm_l_x = lerpf(arm_l_x, crawl_l * 2.4 - 0.6, swim_blend)
	arm_r_x = lerpf(arm_r_x, crawl_r * 2.4 - 0.6, swim_blend)
	arm_z = lerpf(arm_z, 0.92, swim_blend)
	fore_l = lerpf(fore_l, -0.35 - maxf(cos(ph), 0.0) * 0.5, swim_blend)
	fore_r = lerpf(fore_r, -0.35 - maxf(-cos(ph), 0.0) * 0.5, swim_blend)
	_pose_bone_euler("arm_l", Vector3(arm_l_x, 0.0, arm_z + land * 0.25))
	_pose_bone_euler("arm_r", Vector3(arm_r_x, 0.0, -arm_z - land * 0.25))
	_pose_bone("fore_l", Vector3.RIGHT, fore_l)
	_pose_bone("fore_r", Vector3.RIGHT, fore_r)
	# Tronco: inclina correndo, gira oposto ao quadril, respira parado.
	_pose_bone("spine", Vector3.RIGHT, 0.04 + speed_factor * 0.14 * move_blend + idle * 0.5 + land * 0.30 - swim_blend * 0.12)
	_pose_bone("chest", Vector3.UP, s1 * 0.09 * move_blend + attack_twist)
	_pose_bone("head", Vector3.RIGHT, -0.05 - speed_factor * 0.04 * move_blend - land * 0.12)
	if hero_bones.has("hips"):
		var idx: int = hero_bones["hips"]
		var rest: Transform3D = hero_rest["hips"]
		var bob := (absf(c1) - 0.62) * 0.045 * move_blend + sin(Time.get_ticks_msec() * 0.0016) * 0.006 - land * 0.085
		hero_skeleton.set_bone_pose_position(idx, rest.origin + Vector3(0, bob, 0))
		_pose_bone_euler("hips", Vector3(0.0, -s1 * 0.07 * move_blend, c1 * 0.035 * move_blend))

func get_fps_stats() -> Dictionary:
	if _frame_times.is_empty():
		return {"avg_fps": 0.0, "min_fps": 0.0, "draw_calls": 0, "primitives": 0, "objects": 0}
	return {
		"avg_fps": _frame_times.size() / maxf(_frame_time_sum, 0.001),
		"min_fps": 1.0 / maxf(_frame_worst, 0.001),
		"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"primitives": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		"objects": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
	}

var opening_log_timer := 0.0
var opening_last_pos := -1.0
var opening_stall := 0.0
var opening_stall_tries := 0

func _process(_delta: float) -> void:
	if not world_started:
		if opening_player != null and is_instance_valid(opening_player):
			opening_log_timer += _delta
			if opening_log_timer > 2.0:
				opening_log_timer = 0.0
				print("ELDORIA_ABERTURA pos=", snappedf(opening_player.stream_position, 0.1),
					" tocando=", opening_player.is_playing())
			# Anti-congelamento: se o vídeo parar de avançar no celular
			# fraco, empurra pra frente; se travar de novo, vai direto
			# pro carregamento — nunca tela morta.
			var pos_now: float = opening_player.stream_position
			if opening_last_pos >= 0.0 and pos_now <= opening_last_pos + 0.01 and pos_now < 20.5:
				opening_stall += _delta
			else:
				opening_stall = 0.0
			opening_last_pos = pos_now
			if opening_stall > 2.5:
				opening_stall = 0.0
				opening_stall_tries += 1
				print("ELDORIA_ABERTURA travou em ", snappedf(pos_now, 0.1), " tentativa ", opening_stall_tries)
				if opening_stall_tries >= 2:
					_close_opening_video()
				else:
					opening_player.stream_position = pos_now + 0.6
					opening_player.play()
		return
	if assets_ready and not loading_active:
		_update_life(_delta)
		_update_expansion(_delta)
		var rt := Time.get_ticks_msec() * 0.001
		for ri in fountain_ripples.size():
			var ring := fountain_ripples[ri] as MeshInstance3D
			if is_instance_valid(ring):
				var ph := fmod(rt * 0.32 + float(ri) / 3.0, 1.0)
				var sc := lerpf(1.3, 4.05, ph)
				ring.scale = Vector3(sc, 1.0, sc)
				(ring.material_override as StandardMaterial3D).albedo_color.a = 0.5 * (1.0 - ph)
	if assets_ready and _delta > 0.0:
		_frame_times.append(_delta)
		_frame_time_sum += _delta
		_frame_worst = maxf(_frame_worst * 0.995, _delta)
		if _frame_times.size() > 240:
			_frame_time_sum -= _frame_times[0]
			_frame_times.remove_at(0)
		_fps_log_timer += _delta
		_fps_label_timer += _delta
		_dyn_res_timer += _delta
		if _fps_label_timer > 0.5 and fps_label != null:
			_fps_label_timer = 0.0
			var s := get_fps_stats()
			fps_label.text = "%d FPS" % int(round(float(s["avg_fps"])))
		if _dyn_res_timer > 1.0 and _frame_times.size() > 40:
			_dyn_res_timer = 0.0
			# Resolução dinâmica: segura o FPS sem sumir detalhe nenhum.
			var avg: float = float(get_fps_stats()["avg_fps"])
			var vp2 := get_viewport()
			var cap := 0.62 if quality == 0 else (0.78 if quality == 1 else 1.0)
			if avg < 24.0 and vp2.scaling_3d_scale > 0.50:
				vp2.scaling_3d_scale = maxf(vp2.scaling_3d_scale - 0.05, 0.50)
			elif avg > 29.0 and vp2.scaling_3d_scale < cap:
				vp2.scaling_3d_scale = minf(vp2.scaling_3d_scale + 0.05, cap)
		if _fps_log_timer > 10.0:
			_fps_log_timer = 0.0
			var s := get_fps_stats()
			print("ELDORIA_FPS quality=", QUALITY_NAMES[quality],
				" avg=", snappedf(float(s["avg_fps"]), 0.1),
				" min=", snappedf(float(s["min_fps"]), 0.1),
				" draw_calls=", s["draw_calls"], " primitives=", s["primitives"],
				" objects=", s["objects"])
	if status_timer > 0.0:
		status_timer -= _delta
		if status_timer <= 0.0 and status_label != null:
			status_label.modulate.a = 0.0
	dash_timer = maxf(dash_timer - _delta, 0.0)
	if attack_timer > 0.0:
		attack_timer = maxf(attack_timer - _delta, 0.0)
		if slash_effect != null:
			slash_effect.visible = weapon_index == 0
			slash_effect.rotation.y = hero_visual.rotation.y + (0.38 - attack_timer) * 7.0
			slash_effect.global_position = player.global_position + Vector3(0, 1.25, 0) + facing * 1.15
	elif slash_effect != null:
		slash_effect.visible = false
	for i in range(projectiles.size() - 1, -1, -1):
		var pr: Dictionary = projectiles[i]
		pr["life"] = float(pr["life"]) - _delta
		var node := pr["node"] as Node3D
		if float(pr["life"]) <= 0.0 or node == null:
			if node != null:
				node.queue_free()
			projectiles.remove_at(i)
			continue
		var vel: Vector3 = pr["vel"]
		if pr["kind"] == "arrow":
			vel.y -= 7.0 * _delta
			pr["vel"] = vel
			node.look_at(node.global_position + vel, Vector3.UP)
		node.global_position += vel * _delta
		projectiles[i] = pr
	if fps_probe_sec > 0.0 and assets_ready:
		cam_yaw += _delta * 0.25
	if loading_active:
		if loading_player != null and is_instance_valid(loading_player) and loading_player.is_playing():
			var tick_now := Time.get_ticks_msec()
			if _loading_last_tick > 0:
				_loading_frame_gaps.append(float(tick_now - _loading_last_tick) / 1000.0)
			_loading_last_tick = tick_now
			var vpos: float = loading_player.stream_position
			if loading_bg != null and _loading_frame_gaps.size() > 90:
				loading_bg.visible = false
			if _loading_video_start_pos < 0.0:
				_loading_video_start_pos = vpos
			if _loading_video_last_pos >= 0.0 and vpos <= _loading_video_last_pos + 0.001 and not _loading_frame_gaps.is_empty() and _loading_frame_gaps[-1] > 0.12:
				_loading_video_stalls += 1
			_loading_video_last_pos = vpos
		_update_loading_progress()
	if crystal != null:
		crystal.rotation.y += _delta * 0.8
		crystal.position.y = 3.15 + sin(Time.get_ticks_msec() * 0.0018) * 0.16
	_update_joy_visual()
	if shot_mode != "" and shot_mode != "loading" and assets_ready and not loading_active and (not wait_background or background_done):
		shot_frames += 1
		_update_camera(0.0)
		if shot_frames == 45:
			_capture_shot()

func _embedded_b64_exists(file_name: String) -> bool:
	return FileAccess.file_exists("res://content/files/" + file_name + ".gz.b64") \
		or FileAccess.file_exists("res://content/files/" + file_name + ".b64")

func _asset_path(file_name: String) -> String:
	# Versão baixada/atualizada tem prioridade sobre a embutida no APK.
	var content_path := CONTENT_FILES_DIR + file_name
	if FileAccess.file_exists(content_path):
		return content_path
	# Embutido no APK em .b64: extrai na hora (primeira abertura
	# funciona sem internet; download vira só atualização).
	if _embedded_b64_exists(file_name):
		_extract_embedded_model(file_name)
		if FileAccess.file_exists(content_path):
			return content_path
	var res_path := ASSET_DIR + file_name
	if not ignore_embedded and (ResourceLoader.exists(res_path) or FileAccess.file_exists(res_path)):
		return res_path
	var cache_path := CACHE_DIR + file_name
	if FileAccess.file_exists(cache_path):
		return cache_path
	return ""

# ================= Qualidade / otimização (Redmi A5 4 GB) =================
# Baixa: sem sombras, menos grama/folhagem, desenho mais curto, render 75%.
# Média (padrão): sombras curtas (60 m), vegetação reduzida, render 90%.
# Alta: sombras 95 m, vegetação cheia, desenho longo, render 100%.
# Árvores nunca somem por preset (têm colisão de tronco).

func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		quality = clampi(int(cfg.get_value("video", "quality", quality)), 0, 2)
		cfg_vol_musica = clampf(float(cfg.get_value("audio", "musica", cfg_vol_musica)), 0.0, 1.0)
		cfg_vol_ambiente = clampf(float(cfg.get_value("audio", "ambiente", cfg_vol_ambiente)), 0.0, 1.0)
		cfg_cam_sens = clampf(float(cfg.get_value("camera", "sensibilidade", cfg_cam_sens)), 0.4, 2.2)
		cfg_cam_invert = bool(cfg.get_value("camera", "inverter_y", cfg_cam_invert))
		cfg_hud_scale = clampf(float(cfg.get_value("hud", "tamanho", cfg_hud_scale)), 0.75, 1.35)
		cfg_hud_alpha = clampf(float(cfg.get_value("hud", "transparencia", cfg_hud_alpha)), 0.35, 1.0)
		cfg_hud_y = clampf(float(cfg.get_value("hud", "posicao_y", cfg_hud_y)), -140.0, 60.0)

func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("video", "quality", quality)
	cfg.set_value("audio", "musica", cfg_vol_musica)
	cfg.set_value("audio", "ambiente", cfg_vol_ambiente)
	cfg.set_value("camera", "sensibilidade", cfg_cam_sens)
	cfg.set_value("camera", "inverter_y", cfg_cam_invert)
	cfg.set_value("hud", "tamanho", cfg_hud_scale)
	cfg.set_value("hud", "transparencia", cfg_hud_alpha)
	cfg.set_value("hud", "posicao_y", cfg_hud_y)
	cfg.save(SETTINGS_PATH)
	_apply_settings()

func _apply_settings() -> void:
	if music_player != null:
		music_player.volume_db = lerpf(-36.0, -6.0, cfg_vol_musica) if cfg_vol_musica > 0.02 else -80.0
	for b in hud_icon_buttons:
		if is_instance_valid(b):
			var base_size: Vector2 = b.get_meta("base_size", b.custom_minimum_size)
			b.custom_minimum_size = base_size * cfg_hud_scale
			b.modulate.a = cfg_hud_alpha
	if action_buttons_box != null:
		action_buttons_box.offset_bottom = -28.0 + cfg_hud_y
		action_buttons_box.offset_top = -28.0 + cfg_hud_y - 420.0 * cfg_hud_scale
		action_buttons_box.offset_left = -28.0 - 96.0 * cfg_hud_scale
	if joy_base != null:
		joy_base.modulate.a = cfg_hud_alpha
		joy_knob.modulate.a = cfg_hud_alpha

func _density_factor(_file_name: String) -> float:
	# Detalhe do mapa continua em TODA qualidade (pedido do Ryan):
	# o preset fraco baixa resolução/sombra/efeito, nunca some com o mundo.
	return 1.0

func _apply_quality(log_it := true) -> void:
	if terrain_material != null:
		terrain_material.set_shader_parameter("low_quality", quality == 0)
	if quality_button != null:
		quality_button.text = "Qualidade: " + QUALITY_NAMES[quality]
	if sun_light != null:
		sun_light.shadow_enabled = quality > 0
		sun_light.directional_shadow_max_distance = 36.0 if quality == 1 else 70.0
	var range_factor := 0.82 if quality == 0 else (1.0 if quality == 1 else 1.35)
	for entry in mmi_registry:
		var mmi := entry["node"] as MultiMeshInstance3D
		if not is_instance_valid(mmi):
			continue
		mmi.visibility_range_end = float(entry["base_range"]) * range_factor
		mmi.visibility_range_begin = float(entry.get("base_begin", 0.0)) * range_factor
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON \
			if quality == 2 and bool(entry["base_shadow"]) \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var is_canopy := mmi.multimesh != null and int(entry["full_count"]) > 200 and str(entry["file"]) == "tree_b.glb"
		var factor := _density_factor(str(entry["file"])) if (is_canopy or str(entry["file"]) != "tree_b.glb") else 1.0
		if mmi.multimesh != null:
			mmi.multimesh.visible_instance_count = maxi(1, int(int(entry["full_count"]) * factor))
	for i in cloud_nodes.size():
		(cloud_nodes[i] as Node3D).visible = true  # nuvem é 1 draw call (MultiMesh)
	var vp := get_viewport()
	if vp != null:
		vp.scaling_3d_scale = 0.62 if quality == 0 else (0.78 if quality == 1 else 1.0)
		Engine.max_fps = [60, 90, 120][quality]  # tela 125 Hz do Ryan: fluido sem teto baixo
		vp.msaa_3d = Viewport.MSAA_DISABLED if quality < 2 else Viewport.MSAA_2X
	if rain_particles != null:
		rain_particles.amount = [220, 550, 1100][quality]
	for i in wildlife.size():
		var w: Dictionary = wildlife[i]
		if is_instance_valid(w["node"]):
			(w["node"] as Node3D).visible = true  # fauna continua em toda qualidade
	if log_it:
		print("ELDORIA_QUALITY ", QUALITY_NAMES[quality])

# ================= Tela de carregamento =================

func _build_loading_screen() -> void:
	loading_layer = CanvasLayer.new()
	loading_layer.layer = 100
	add_child(loading_layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP  # bloqueia o jogo atrás
	loading_layer.add_child(root)
	# Fundo anime em alta resolução (foto-conceito aprovada, 1920px) com
	# zoom lento em loop + partículas de luz — nada de vetor chapado.
	var bg := TextureRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.pivot_offset = Vector2(640, 360)
	var has_loading_video := FileAccess.file_exists("user://carregamento_anime_v3.ogv") or FileAccess.file_exists("res://content/files/carregamento_v3_part0.b64")
	var b64_path := "res://content/files/loading_anime.jpg.gz.b64"
	# Foto atras do video (build 190): enquanto o Theora nao entrega o
	# primeiro frame, a tela mostra a cena anime em vez de preto.
	if FileAccess.file_exists(b64_path):
		var raw := Marshalls.base64_to_raw(FileAccess.get_file_as_string(b64_path))
		raw = raw.decompress_dynamic(8 * 1024 * 1024, FileAccess.COMPRESSION_GZIP)
		var img := Image.new()
		if img.load_jpg_from_buffer(raw) == OK:
			bg.texture = ImageTexture.create_from_image(img)
	bg.offset_left = 0.0; bg.offset_top = 0.0; bg.offset_right = 0.0; bg.offset_bottom = 0.0
	bg.custom_minimum_size = Vector2(1280, 720)
	bg.size = Vector2(1280, 720)
	root.add_child(bg)
	loading_bg = bg
	# Vídeo anime que o Ryan mandou como fundo animado do carregamento
	# (v3: só cenas limpas, sem marca/@/logo/tela final do TikTok;
	# vídeo de terceiros, uso privado — trocar antes de publicar).
	# Se falhar, fica a imagem provisória atrás.
	var load_ogv := "user://carregamento_anime_v3.ogv"
	if not FileAccess.file_exists(load_ogv):
		var b64_text := ""
		for part_i in 4:
			var part_path := "res://content/files/carregamento_v3_part" + str(part_i) + ".b64"
			if FileAccess.file_exists(part_path):
				b64_text += FileAccess.get_file_as_string(part_path)
		if b64_text.length() > 1000:
			var decoded := Marshalls.base64_to_raw(b64_text)
			decoded = decoded.decompress_dynamic(16 * 1024 * 1024, FileAccess.COMPRESSION_GZIP)
			if decoded.size() > 1024:
				var out := FileAccess.open(load_ogv, FileAccess.WRITE)
				if out != null:
					out.store_buffer(decoded)
					out.close()
	if FileAccess.file_exists(load_ogv):
		var load_stream := VideoStreamTheora.new()
		load_stream.file = load_ogv
		var load_player := VideoStreamPlayer.new()
		load_player.stream = load_stream
		load_player.expand = true
		load_player.loop = true
		load_player.volume_db = -80.0
		root.add_child(load_player)
		loading_player = load_player
		_loading_frame_gaps.clear()
		_loading_video_start_pos = -1.0
		_loading_video_last_pos = -1.0
		_loading_video_stalls = 0
		load_player.set_anchors_preset(Control.PRESET_FULL_RECT)
		load_player.offset_left = 0.0; load_player.offset_top = 0.0
		load_player.offset_right = 0.0; load_player.offset_bottom = 0.0
		load_player.play()
		loading_layer.set_meta("video", load_player)
		if loading_bg != null:
			root.move_child(loading_bg, root.get_child_count() - 1)
	if not has_loading_video:
		var zoom := create_tween().set_loops()
		zoom.tween_property(bg, "scale", Vector2(1.10, 1.10), 9.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		zoom.tween_property(bg, "scale", Vector2(1.0, 1.0), 9.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.04, 0.10, 0.18)  # discreto: não tapa a cena do vídeo
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(shade)
	var sparks := CPUParticles2D.new()
	sparks.amount = 28  # leve: vídeo é a estrela do carregamento
	sparks.lifetime = 5.0
	sparks.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	sparks.emission_rect_extents = Vector2(640, 360)
	sparks.position = Vector2(640, 360)
	sparks.direction = Vector2(0, -1)
	sparks.spread = 24.0
	sparks.initial_velocity_min = 9.0
	sparks.initial_velocity_max = 30.0
	sparks.scale_amount_min = 1.4
	sparks.scale_amount_max = 3.2
	sparks.color = Color(1.0, 0.92, 0.66, 0.75)
	root.add_child(sparks)
	var center := VBoxContainer.new()
	center.set_anchors_preset(Control.PRESET_CENTER)
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_theme_constant_override("separation", 10)
	center.position = Vector2(-340, -230)
	center.size = Vector2(680, 460)
	root.add_child(center)
	var title := Label.new()
	title.text = "C R Ô N I C A   V É U"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var title_settings := LabelSettings.new()
	title_settings.font_size = 76
	title_settings.font_color = Color(1.0, 0.88, 0.55)
	title_settings.outline_size = 10
	title_settings.outline_color = Color(0.10, 0.06, 0.02, 0.85)
	title_settings.shadow_color = Color(0, 0, 0, 0.6)
	title_settings.shadow_offset = Vector2(3, 4)
	title.label_settings = title_settings
	center.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "—  Vale do Véu  —"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 26)
	subtitle.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0, 0.95))
	subtitle.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	subtitle.add_theme_constant_override("shadow_offset_x", 2)
	subtitle.add_theme_constant_override("shadow_offset_y", 2)
	center.add_child(subtitle)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(1, 150)
	center.add_child(spacer)
	loading_stage_label = Label.new()
	loading_stage_label.text = "Verificando atualizações…"
	loading_stage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loading_stage_label.add_theme_font_size_override("font_size", 23)
	loading_stage_label.add_theme_color_override("font_color", Color.WHITE)
	loading_stage_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	loading_stage_label.add_theme_constant_override("shadow_offset_x", 2)
	loading_stage_label.add_theme_constant_override("shadow_offset_y", 2)
	center.add_child(loading_stage_label)
	loading_bar = ProgressBar.new()
	loading_bar.min_value = 0
	loading_bar.max_value = 100
	loading_bar.value = 0
	loading_bar.show_percentage = false
	loading_bar.custom_minimum_size = Vector2(620, 26)
	loading_bar.add_theme_stylebox_override("background", _panel_style(Color(0.02, 0.05, 0.10, 0.85), 13))
	loading_bar.add_theme_stylebox_override("fill", _panel_style(Color(0.98, 0.76, 0.30, 1.0), 13))
	center.add_child(loading_bar)
	loading_detail_label = Label.new()
	loading_detail_label.text = ""
	loading_detail_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loading_detail_label.add_theme_font_size_override("font_size", 19)
	loading_detail_label.add_theme_color_override("font_color", Color(0.90, 0.95, 1.0, 0.95))
	loading_detail_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	loading_detail_label.add_theme_constant_override("shadow_offset_x", 1)
	loading_detail_label.add_theme_constant_override("shadow_offset_y", 1)
	center.add_child(loading_detail_label)
	loading_error_label = Label.new()
	loading_error_label.visible = false
	loading_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	loading_error_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loading_error_label.add_theme_font_size_override("font_size", 21)
	loading_error_label.add_theme_color_override("font_color", Color(1.0, 0.80, 0.72))
	loading_error_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	loading_error_label.add_theme_constant_override("shadow_offset_x", 2)
	loading_error_label.add_theme_constant_override("shadow_offset_y", 2)
	center.add_child(loading_error_label)
	loading_retry_button = Button.new()
	loading_retry_button.text = "Tentar de novo"
	loading_retry_button.visible = false
	loading_retry_button.custom_minimum_size = Vector2(300, 64)
	loading_retry_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	loading_retry_button.add_theme_font_size_override("font_size", 24)
	loading_retry_button.add_theme_stylebox_override("normal", _panel_style(Color(0.55, 0.36, 0.08, 0.95), 32))
	loading_retry_button.add_theme_stylebox_override("pressed", _panel_style(Color(0.85, 0.58, 0.14, 1.0), 32))
	loading_retry_button.pressed.connect(func() -> void:
		loading_retry_button.visible = false
		loading_error_label.visible = false
		loading_retry_requested.emit())
	center.add_child(loading_retry_button)

func _set_loading_stage(text: String) -> void:
	if loading_stage_label != null:
		loading_stage_label.text = text
	print("ELDORIA_LOADING ", text)

## Progresso real por etapa (build 190): a barra anda durante toda a
## montagem, sem pular para perto do fim e ficar presa. Só avança.
func _set_loading_progress(value: float, stage := "") -> void:
	if loading_bar == null or not loading_active:
		return
	var next := clampf(value, 0.0, 99.0)
	if next > loading_bar.value:
		loading_bar.value = next
	if loading_detail_label != null:
		loading_detail_label.text = "%d%%" % int(round(loading_bar.value))
	if stage != "":
		_set_loading_stage(stage)

func _priority_stage_text(priority: int) -> String:
	match priority:
		0: return "Chamando o personagem…"
		1: return "Plantando a floresta do Vale do Véu…"
		2: return "Levantando as ruínas antigas…"
		3: return "Pintando o chão, as pedras e os caminhos…"
		_: return "Espalhando os detalhes do vale…"

func _update_loading_progress() -> void:
	if loading_bar == null or not loading_active:
		return
	if _dl_total_bytes <= 0:
		return
	var in_flight := 0
	var current_priority := 99
	for http in _dl_active:
		var item: Dictionary = _dl_active[http]
		var got := (http as HTTPRequest).get_downloaded_bytes()
		in_flight += mini(got, int(item.get("size", got)))
		current_priority = mini(current_priority, int(item.get("priority", 4)))
	if current_priority == 99 and not _dl_queue.is_empty():
		current_priority = int((_dl_queue[0] as Dictionary).get("priority", 4))
	var done := mini(_dl_done_bytes + in_flight, _dl_total_bytes)
	# Download ocupa 30–58%; antes é conferência e depois montagem do mundo.
	var frac := float(done) / float(_dl_total_bytes)
	loading_bar.value = maxf(loading_bar.value, 30.0 + frac * 28.0)
	loading_detail_label.text = "%d%%  •  %.1f MB de %.1f MB  •  %d de %d arquivos" % [
		int(round(loading_bar.value)), done / 1048576.0, _dl_total_bytes / 1048576.0,
		_dl_done_files, _dl_total_files]
	if current_priority != 99:
		loading_stage_label.text = _priority_stage_text(current_priority)

func _show_loading_error(message: String) -> void:
	_set_loading_stage("Não consegui preparar o Vale do Véu")
	loading_error_label.text = message
	loading_error_label.visible = true
	loading_retry_button.visible = true
	print("ELDORIA_LOADING_ERROR ", message)

func _finish_loading_screen() -> void:
	if not _loading_frame_gaps.is_empty():
		var worst := 0.0
		var over_100 := 0
		var total := 0.0
		for gap in _loading_frame_gaps:
			worst = maxf(worst, gap)
			total += gap
			if gap > 0.1:
				over_100 += 1
		print("ELDORIA_LOADING_VIDEO frames=", _loading_frame_gaps.size(),
			" avg_fps=", snappedf(_loading_frame_gaps.size() / maxf(total, 0.001), 0.1),
			" worst_ms=", int(round(worst * 1000.0)), " over100ms=", over_100,
			" stalls=", _loading_video_stalls,
			" video_pos=", snappedf(_loading_video_last_pos, 0.1))
	loading_bar.value = 100.0
	loading_detail_label.text = "100%"
	_set_loading_stage("Entrando no Vale do Véu…")
	await get_tree().create_timer(0.35).timeout
	loading_active = false
	get_viewport().disable_3d = false
	if hud_layer != null:
		hud_layer.visible = true
	var tween := create_tween()
	tween.tween_property(loading_layer, "offset:y", -40.0, 0.45)
	# CanvasLayer não tem modulate: some de uma vez após o deslize curto.
	await tween.finished
	loading_layer.visible = false
	loading_layer.queue_free()
	loading_layer = null
	loading_player = null

func _loading_shot() -> void:
	await get_tree().create_timer(2.2).timeout
	await get_tree().process_frame
	await get_tree().process_frame
	_capture_shot()

# ================= Manifesto / atualização de conteúdo =================

func _fallback_url(file_name: String) -> String:
	if EXPANSION_ASSET_URLS.has(file_name):
		return EXPANSION_ASSET_URLS[file_name]
	if ASSET_URLS.has(file_name):
		return ASSET_URLS[file_name]
	if file_name in KAYKIT_FILES:
		# chest.glb e a excecao no KayKit: nao tem o sufixo .gltf
		if file_name == "chest.glb":
			return KAYKIT_BASE_URL + "chest.glb"
		return KAYKIT_BASE_URL + file_name.replace(".glb", ".gltf.glb")
	return ""

func _fallback_manifest() -> Dictionary:
	var files: Array = []
	for file_name in EMBEDDED_ASSETS:
		var meta: Dictionary = EMBEDDED_ASSETS[file_name]
		files.append({
			"name": file_name, "url": _fallback_url(file_name),
			"sha256": meta["sha256"], "size": meta["size"],
			"essential": meta["essential"], "priority": meta["priority"]})
	return {"version": 0, "files": files}

func _read_local_manifest() -> Dictionary:
	if not FileAccess.file_exists(LOCAL_MANIFEST_PATH):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(LOCAL_MANIFEST_PATH))
	if parsed is Dictionary and (parsed as Dictionary).has("files"):
		return parsed
	return {}

func _fetch_remote_manifest() -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = MANIFEST_TIMEOUT_SEC
	http.use_threads = true
	add_child(http)
	var err := http.request(manifest_url)
	if err != OK:
		http.queue_free()
		print("ELDORIA_CONTENT manifest fetch failed err=", err)
		return {}
	var result: Array = await http.request_completed
	http.queue_free()
	if result[0] != HTTPRequest.RESULT_SUCCESS or int(result[1]) != 200:
		print("ELDORIA_CONTENT manifest fetch failed result=", result[0], " code=", result[1])
		return {}
	var parsed: Variant = JSON.parse_string((result[3] as PackedByteArray).get_string_from_utf8())
	if parsed is Dictionary and (parsed as Dictionary).get("files") is Array:
		return parsed
	print("ELDORIA_CONTENT manifest invalid")
	return {}

func _save_local_manifest(manifest: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(CONTENT_DIR)
	var file := FileAccess.open(LOCAL_MANIFEST_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(manifest, "\t"))
		file.close()

func _file_sha256(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	return FileAccess.get_sha256(path).to_lower()

## Hash em pedaços cedendo frames: conferir dezenas de arquivos em
## cache num bloco só travava o vídeo de carregamento.
func _file_sha256_chunked(path: String, expected_size: int) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	if expected_size > 0 and f.get_length() != expected_size:
		f.close()
		return ""
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	while f.get_position() < f.get_length():
		ctx.update(f.get_buffer(262144))
		await _loading_yield()
	f.close()
	return ctx.finish().hex_encode().to_lower()

## Decide o que precisa baixar. Zero download quando: cache já tem o hash
## do manifesto, ou o asset embutido no APK tem o mesmo hash do manifesto.
func _plan_downloads(manifest: Dictionary) -> Dictionary:  # assíncrono: cede frames p/ o vídeo
	var essential: Array = []
	var background: Array = []
	var satisfied := 0
	var plan_total := maxi((manifest.get("files", []) as Array).size(), 1)
	var plan_done := 0
	for raw in manifest.get("files", []):
		plan_done += 1
		_set_loading_progress(20.0 + 10.0 * float(plan_done) / float(plan_total), "Conferindo os arquivos do vale…")
		if not (raw is Dictionary):
			continue
		var entry: Dictionary = raw
		var file_name := str(entry.get("name", "")).get_file()
		if file_name == "" or file_name != str(entry.get("name", "")):
			continue  # nome inválido / tentativa de caminho: ignora
		var meta: Dictionary = EMBEDDED_ASSETS.get(file_name, {})
		var sha := str(entry.get("sha256", meta.get("sha256", ""))).to_lower()
		var size := int(entry.get("size", meta.get("size", 0)))
		var is_essential := bool(entry.get("essential", meta.get("essential", true)))
		var priority := int(entry.get("priority", meta.get("priority", 3 if is_essential else 4)))
		var url := str(entry.get("url", ""))
		if url == "":
			url = _fallback_url(file_name)
		var item := {"name": file_name, "url": url, "sha256": sha, "size": size,
			"essential": is_essential, "priority": priority, "attempts": 0}
		if sha != "" and await _file_sha256_chunked(CONTENT_FILES_DIR + file_name, size) == sha:
			satisfied += 1
			continue
		if not ignore_embedded and sha != "" and str(meta.get("sha256", "")) == sha \
				and (ResourceLoader.exists(ASSET_DIR + file_name) or FileAccess.file_exists(ASSET_DIR + file_name)):
			satisfied += 1  # embutido no APK e atualizado: zero download
			continue
		if not ignore_embedded and _embedded_b64_exists(file_name) \
				and (meta.is_empty() or str(meta.get("sha256", "")) == sha):
			satisfied += 1  # .b64 embutido no APK: abre offline
			continue
		if sha != "" and await _file_sha256_chunked(CACHE_DIR + file_name, size) == sha:
			satisfied += 1
			continue
		if url == "":
			continue
		if is_essential:
			essential.append(item)
		else:
			background.append(item)
		await _loading_yield()
	var by_priority := func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["priority"]) != int(b["priority"]):
			return int(a["priority"]) < int(b["priority"])
		return int(a["size"]) > int(b["size"])
	essential.sort_custom(by_priority)
	background.sort_custom(by_priority)
	return {"essential": essential, "background": background, "satisfied": satisfied}

# ================= Downloads paralelos com progresso real =================

func _download_queue(items: Array) -> Array:
	_dl_queue = items.duplicate()
	_dl_active.clear()
	_dl_failed.clear()
	_dl_retrying = 0
	_dl_total_files = items.size()
	_dl_done_files = 0
	_dl_total_bytes = 0
	_dl_done_bytes = 0
	for item in items:
		_dl_total_bytes += maxi(int((item as Dictionary).get("size", 0)), 1)
	while not _dl_queue.is_empty() or not _dl_active.is_empty() or _dl_retrying > 0:
		while _dl_active.size() < MAX_PARALLEL_DOWNLOADS and not _dl_queue.is_empty():
			_start_download(_dl_queue.pop_front())
		await get_tree().process_frame
	return _dl_failed.duplicate()

func _start_download(item: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(CONTENT_FILES_DIR)
	var part_path := CONTENT_FILES_DIR + str(item["name"]) + ".part"
	var http := HTTPRequest.new()
	http.timeout = DOWNLOAD_TIMEOUT_SEC
	http.use_threads = true
	http.download_chunk_size = 262144
	http.download_file = ProjectSettings.globalize_path(part_path)
	add_child(http)
	_dl_active[http] = item
	http.request_completed.connect(_on_download_completed.bind(http))
	var err := http.request(str(item["url"]))
	if err != OK:
		_on_download_completed(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray(), http)

func _on_download_completed(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray, http: HTTPRequest) -> void:
	if not _dl_active.has(http):
		return
	var item: Dictionary = _dl_active[http]
	_dl_active.erase(http)
	http.queue_free()
	var file_name := str(item["name"])
	var part_path := CONTENT_FILES_DIR + file_name + ".part"
	var dest_path := CONTENT_FILES_DIR + file_name
	var ok := result == HTTPRequest.RESULT_SUCCESS and code == 200 and FileAccess.file_exists(part_path)
	if ok:
		var f := FileAccess.open(part_path, FileAccess.READ)
		ok = f != null and f.get_length() > 1024
		if f != null:
			f.close()
	if ok and str(item["url"]).ends_with(".b64"):
		# Conteúdo hospedado em base64 no repo: decodifica e só então valida.
		var decoded := Marshalls.base64_to_raw(FileAccess.get_file_as_string(part_path))
		if ok and str(item["url"]).ends_with(".gz.b64"):
			decoded = decoded.decompress_dynamic(32 * 1024 * 1024, FileAccess.COMPRESSION_GZIP)
		ok = decoded.size() > 1024
		if ok:
			var out := FileAccess.open(part_path, FileAccess.WRITE)
			ok = out != null
			if ok:
				out.store_buffer(decoded)
				out.close()
	if ok and str(item["sha256"]) != "":
		ok = _file_sha256(part_path) == str(item["sha256"])
	if ok:
		if FileAccess.file_exists(dest_path):
			DirAccess.remove_absolute(dest_path)
		ok = DirAccess.rename_absolute(part_path, dest_path) == OK
	if ok:
		_dl_done_bytes += maxi(int(item["size"]), 1)
		_dl_done_files += 1
		print("ELDORIA_CONTENT downloaded ", file_name, " bytes=", item["size"])
		return
	if FileAccess.file_exists(part_path):
		DirAccess.remove_absolute(part_path)
	item["attempts"] = int(item["attempts"]) + 1
	print("ELDORIA_CONTENT download failed ", file_name, " attempt=", item["attempts"],
		" result=", result, " code=", code)
	if int(item["attempts"]) < DOWNLOAD_MAX_ATTEMPTS:
		_dl_retrying += 1
		await get_tree().create_timer(1.0 * int(item["attempts"])).timeout
		_dl_retrying -= 1
		_dl_queue.push_front(item)
	else:
		_dl_done_bytes += maxi(int(item["size"]), 1)
		_dl_done_files += 1
		_dl_failed.append(item)

func _load_texture(file_name: String) -> Texture2D:
	var path := _asset_path(file_name)
	if path == "":
		return null
	if path.begins_with("res://"):
		var res := load(path)
		if res is Texture2D:
			return res
	var image := Image.load_from_file(path)
	if image == null:
		return null
	# Teto de 1K: textura maior que isso só pesa no Redmi A5.
	if image.get_width() > 1024 or image.get_height() > 1024:
		var scale := 1024.0 / float(maxi(image.get_width(), image.get_height()))
		image.resize(int(image.get_width() * scale), int(image.get_height() * scale), Image.INTERPOLATE_LANCZOS)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

func _apply_textures() -> void:  # assíncrono: 1 textura por fatia
	var grass := _load_texture("leafy_grass_diff.jpg")
	await _loading_yield(true)
	var grass_n := _load_texture("leafy_grass_nor_gl.jpg")
	await _loading_yield(true)
	var forest := _load_texture("forest_ground_04_diff.jpg")
	await _loading_yield(true)
	var forest_n := _load_texture("forest_ground_04_nor_gl.jpg")
	await _loading_yield(true)
	var rock := _load_texture("rock_face_03_diff.jpg")
	await _loading_yield(true)
	var rock_n := _load_texture("rock_face_03_nor_gl.jpg")
	await _loading_yield(true)
	var cliff := _load_texture("cliff_side_diff.jpg")
	await _loading_yield(true)
	var cobble := _load_texture("cobble_diff.jpg")
	await _loading_yield(true)
	var cobble_n := _load_texture("cobble_nor.jpg")
	await _loading_yield(true)
	if grass != null:
		terrain_material.set_shader_parameter("grass_diff", grass)
	if grass_n != null:
		terrain_material.set_shader_parameter("grass_nor", grass_n)
	if forest != null:
		terrain_material.set_shader_parameter("forest_diff", forest)
	if forest_n != null:
		terrain_material.set_shader_parameter("forest_nor", forest_n)
	if rock != null:
		rock_texture = rock
		terrain_material.set_shader_parameter("rock_diff", rock)
		stone_material.albedo_texture = rock
	if rock_n != null:
		terrain_material.set_shader_parameter("rock_nor", rock_n)
		stone_material.normal_enabled = true
		stone_material.normal_texture = rock_n
	if cliff != null:
		terrain_material.set_shader_parameter("cliff_diff", cliff)
	if cobble != null:
		terrain_material.set_shader_parameter("cobble_diff", cobble)
		cobble_material.albedo_texture = cobble
	if cobble_n != null:
		terrain_material.set_shader_parameter("cobble_nor", cobble_n)
		cobble_material.normal_enabled = true
		cobble_material.normal_texture = cobble_n

func _load_glb_scene(file_name: String) -> Node3D:
	var path := _asset_path(file_name)
	if path == "":
		return null
	if path.begins_with("res://") and not file_name.begins_with("mob_") and not file_name.contains("_anim"):
		var res := load(path)
		if res is PackedScene:
			return (res as PackedScene).instantiate() as Node3D
	if path.begins_with("res://"):
		path = ProjectSettings.globalize_path(path)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(path, state) != OK:
		return null
	var scene := doc.generate_scene(state)
	return scene as Node3D

func _node_aabb(root: Node3D) -> AABB:
	# Acumula transformações dos pais mesmo fora da árvore: modelos com
	# armature em escala 100 (Poly Pizza) viravam gigantes sem isso.
	var result := AABB()
	var first := true
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var entry: Array = stack.pop_back()
		var node: Node = entry[0]
		var xf: Transform3D = entry[1]
		if node is Node3D and node != root:
			xf = xf * (node as Node3D).transform
		if node is MeshInstance3D:
			var transformed := xf * (node as MeshInstance3D).get_aabb()
			if first:
				result = transformed
				first = false
			else:
				result = result.merge(transformed)
		for child in node.get_children():
			stack.append([child, xf])
	return result

func _place_asset(file_name: String, pos: Vector3, target_height: float, rot_y := 0.0, parent: Node3D = null) -> Node3D:
	var scene := _load_glb_scene(file_name)
	if scene == null:
		return null
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = rot_y
	(parent if parent != null else self).add_child(holder)
	holder.add_child(scene)
	if file_name in ["column.glb", "wall_arched.glb", "wall_broken.glb", "wall_cracked.glb", "stairs_wide.glb"]:
		var stack: Array[Node] = [scene]
		while not stack.is_empty():
			var node: Node = stack.pop_back()
			if node is MeshInstance3D:
				(node as MeshInstance3D).material_override = stone_material
			for child in node.get_children():
				stack.append(child)
	var aabb := _node_aabb(scene)
	if aabb.size.y > 0.001:
		var s := target_height / aabb.size.y
		scene.scale = Vector3.ONE * s
		scene.position = Vector3(-aabb.get_center().x * s, -aabb.position.y * s, -aabb.get_center().z * s)
	return holder


## Fiscal de performance: funde superfícies do mesmo material (e mesmo
## esqueleto) num modelo só. Herói/NPC VRoid vêm com 65–131 primitivas;
## fundidas viram ~14–17 draw calls, com o MESMO visual e skinning.
## Só funde instâncias com transform identidade e sem blend shapes;
## o resto fica intacto.
func _merge_model_surfaces(root: Node3D) -> void:
	var mis: Array = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			mis.append(node)
		for child in node.get_children():
			stack.append(child)
	var groups: Dictionary = {}
	for mi_v in mis:
		var mi := mi_v as MeshInstance3D
		if mi.mesh == null or mi.mesh.get_blend_shape_count() > 0:
			continue
		if not mi.transform.is_equal_approx(Transform3D.IDENTITY):
			continue
		for surf_i in mi.mesh.get_surface_count():
			var mat: Material = mi.get_surface_override_material(surf_i)
			if mat == null:
				mat = mi.mesh.surface_get_material(surf_i)
			if mat == null:
				mat = mi.material_override
			var key := str(mi.skeleton) + "|" + str(mat.get_instance_id() if mat != null else 0)
			if not groups.has(key):
				groups[key] = {"mat": mat, "parts": []}
			(groups[key]["parts"] as Array).append([mi, surf_i])
	var merged_surfaces: Dictionary = {}  # instance_id -> {surf_i: true}
	for key in groups:
		var parts: Array = groups[key]["parts"]
		if parts.size() < 2:
			continue
		var verts := PackedVector3Array()
		var normals := PackedVector3Array()
		var tangents := PackedFloat32Array()
		var colors := PackedColorArray()
		var uvs := PackedVector2Array()
		var uv2s := PackedVector2Array()
		var bones := PackedInt32Array()
		var weights := PackedFloat32Array()
		var indices := PackedInt32Array()
		var has_tangent := true
		var has_color := true
		var has_uv2 := true
		var has_skin := true
		for part in parts:
			var arrs: Array = (part[0] as MeshInstance3D).mesh.surface_get_arrays(int(part[1]))
			if arrs[Mesh.ARRAY_TANGENT] == null:
				has_tangent = false
			if arrs[Mesh.ARRAY_COLOR] == null:
				has_color = false
			if arrs[Mesh.ARRAY_TEX_UV2] == null:
				has_uv2 = false
			if arrs[Mesh.ARRAY_BONES] == null or arrs[Mesh.ARRAY_WEIGHTS] == null:
				has_skin = false
		for part in parts:
			var mi := part[0] as MeshInstance3D
			var arrs: Array = mi.mesh.surface_get_arrays(int(part[1]))
			var pv: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
			var offset := verts.size()
			verts.append_array(pv)
			if arrs[Mesh.ARRAY_NORMAL] != null:
				normals.append_array(arrs[Mesh.ARRAY_NORMAL])
			else:
				for i in pv.size():
					normals.append(Vector3.UP)
			if has_tangent:
				tangents.append_array(arrs[Mesh.ARRAY_TANGENT])
			if has_color:
				colors.append_array(arrs[Mesh.ARRAY_COLOR])
			if arrs[Mesh.ARRAY_TEX_UV] != null:
				uvs.append_array(arrs[Mesh.ARRAY_TEX_UV])
			else:
				for i in pv.size():
					uvs.append(Vector2.ZERO)
			if has_uv2:
				uv2s.append_array(arrs[Mesh.ARRAY_TEX_UV2])
			if has_skin:
				bones.append_array(arrs[Mesh.ARRAY_BONES])
				weights.append_array(arrs[Mesh.ARRAY_WEIGHTS])
			if arrs[Mesh.ARRAY_INDEX] != null:
				for idx in arrs[Mesh.ARRAY_INDEX]:
					indices.append(offset + int(idx))
			else:
				for i in pv.size():
					indices.append(offset + i)
			if not merged_surfaces.has(mi.get_instance_id()):
				merged_surfaces[mi.get_instance_id()] = {}
			merged_surfaces[mi.get_instance_id()][int(part[1])] = true
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		if has_tangent:
			arrays[Mesh.ARRAY_TANGENT] = tangents
		if has_color:
			arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		if has_uv2:
			arrays[Mesh.ARRAY_TEX_UV2] = uv2s
		if has_skin:
			arrays[Mesh.ARRAY_BONES] = bones
			arrays[Mesh.ARRAY_WEIGHTS] = weights
		arrays[Mesh.ARRAY_INDEX] = indices
		var merged := ArrayMesh.new()
		merged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		merged.surface_set_material(0, groups[key]["mat"])
		var first_mi := parts[0][0] as MeshInstance3D
		var extra := MeshInstance3D.new()
		extra.mesh = merged
		extra.skeleton = first_mi.skeleton
		extra.skin = first_mi.skin
		extra.cast_shadow = first_mi.cast_shadow
		extra.visibility_range_end = first_mi.visibility_range_end
		first_mi.get_parent().add_child(extra)
	# Reconstrói cada instância original só com o que não foi fundido;
	# se fundiu tudo, ela sai de cena (a fundida já está no lugar).
	for mi_v in mis:
		var mi3 := mi_v as MeshInstance3D
		if not merged_surfaces.has(mi3.get_instance_id()):
			continue
		var gone: Dictionary = merged_surfaces[mi3.get_instance_id()]
		var keep: Array = []
		for surf_i in mi3.mesh.get_surface_count():
			if not gone.has(surf_i):
				keep.append(surf_i)
		if keep.is_empty():
			if mi3.get_parent() != null:
				mi3.get_parent().remove_child(mi3)
			mi3.queue_free()
		else:
			var rebuilt := ArrayMesh.new()
			for surf_i in keep:
				rebuilt.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,
					mi3.mesh.surface_get_arrays(surf_i))
				var mat3: Material = mi3.get_surface_override_material(surf_i)
				if mat3 == null:
					mat3 = mi3.mesh.surface_get_material(surf_i)
				rebuilt.surface_set_material(rebuilt.get_surface_count() - 1, mat3)
			mi3.mesh = rebuilt
			for surf_i in rebuilt.get_surface_count():
				mi3.set_surface_override_material(surf_i, null)

## Alcance de desenho por tamanho: bicho pequeno longe nem entra no
## desenho (de perto continua igual). Não remove nada do mundo.
## Fiscal: versão leve de uma malha por agrupamento de vértices
## (detalhe por distância). Perto continua o modelo completo; longe,
## a mesma silhueta com bem menos triângulos. Nada some do mapa.
func _simplified_mesh(mesh: Mesh, surface: int, cell: float) -> ArrayMesh:
	var arrs: Array = mesh.surface_get_arrays(surface)
	var pv: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
	var pn: PackedVector3Array = arrs[Mesh.ARRAY_NORMAL] if arrs[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
	var pu: PackedVector2Array = arrs[Mesh.ARRAY_TEX_UV] if arrs[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	var pc: PackedColorArray = arrs[Mesh.ARRAY_COLOR] if arrs[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	var cluster_of: Dictionary = {}
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var remap := PackedInt32Array()
	remap.resize(pv.size())
	for i in pv.size():
		var v := pv[i]
		var key := Vector3i(floori(v.x / cell), floori(v.y / cell), floori(v.z / cell))
		if cluster_of.has(key):
			remap[i] = int(cluster_of[key])
		else:
			remap[i] = verts.size()
			cluster_of[key] = verts.size()
			verts.append(v)
			normals.append(pn[i] if i < pn.size() else Vector3.UP)
			uvs.append(pu[i] if i < pu.size() else Vector2.ZERO)
			if pc.size() == pv.size():
				colors.append(pc[i])
	var indices := PackedInt32Array()
	var seen: Dictionary = {}
	var src: Array = []
	if arrs[Mesh.ARRAY_INDEX] != null:
		src = arrs[Mesh.ARRAY_INDEX]
	else:
		for i in pv.size():
			src.append(i)
	for t in range(0, src.size() - 2, 3):
		var a := remap[int(src[t])]
		var b := remap[int(src[t + 1])]
		var c := remap[int(src[t + 2])]
		if a == b or b == c or a == c:
			continue
		var tri_key := str(mini(a, mini(b, c))) + "," + str(maxi(a, maxi(b, c))) + "," + str(a + b + c)
		if seen.has(tri_key):
			continue
		seen[tri_key] = true
		indices.append_array([a, b, c])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	if colors.size() == verts.size():
		arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	out.surface_set_material(0, mesh.surface_get_material(surface))
	return out

func _set_visibility_range(root: Node3D, range_end: float) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is GeometryInstance3D:
			(node as GeometryInstance3D).visibility_range_end = range_end
		for child in node.get_children():
			stack.append(child)

func _extract_surfaces(root: Node3D) -> Array:
	var surfaces: Array = []
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var node: Node = item[0]
		var xf: Transform3D = item[1]
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			if mi.mesh != null:
				for s in mi.mesh.get_surface_count():
					var arrays := mi.mesh.surface_get_arrays(s)
					var am := ArrayMesh.new()
					am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
					var mat := mi.mesh.surface_get_material(s)
					if mat == null:
						mat = mi.material_override
					am.surface_set_material(0, mat)
					surfaces.append({"mesh": am, "transform": xf})
		for child in node.get_children():
			var child_xf := xf
			if child is Node3D:
				child_xf = xf * (child as Node3D).transform
			stack.append([child, child_xf])
	return surfaces

var _surface_cache: Dictionary = {}
var _simple_cache: Dictionary = {}

## Malha simplificada com cache por arquivo/superfície (LOD longe).
func _cached_simple(file_name: String, surf_index: int, src_mesh: Mesh) -> ArrayMesh:
	var key := file_name + "#" + str(surf_index)
	if _simple_cache.has(key):
		return (_simple_cache[key] as ArrayMesh).duplicate() as ArrayMesh
	var cell := src_mesh.get_aabb().size.length() * 0.045
	var simple := _simplified_mesh(src_mesh, 0, maxf(cell, 0.05))
	simple.surface_set_material(0, src_mesh.surface_get_material(0))
	_simple_cache[key] = simple
	return simple.duplicate() as ArrayMesh

## Superfícies extraídas de um modelo, com cache: chunk novo não
## reabre nem reprocessa o mesmo .glb toda vez (carregar sem travar).
func _cached_surfaces(file_name: String) -> Array:
	if _surface_cache.has(file_name):
		return _surface_cache[file_name]
	var scene := _load_glb_scene(file_name)
	if scene == null:
		return []
	var surfaces := _extract_surfaces(scene)
	scene.queue_free()
	_surface_cache[file_name] = surfaces
	return surfaces

func _scatter_multimesh(file_name: String, transforms: Array[Transform3D], visibility_end: float, shadows: bool, tint := Color.WHITE, only_material := "") -> void:
	if transforms.is_empty():
		return
	var surfaces := _cached_surfaces(file_name)
	if surfaces.is_empty():
		return
	# Divide em quadrantes para o Android descartar floresta fora da tela.
	var chunks: Dictionary = {}
	for xf in transforms:
		var key := Vector2i(floori((xf.origin.x + 180.0) / 45.0), floori((xf.origin.z + 180.0) / 45.0))  # quadrantes de 45 m: fora da tela, não desenha
		if not chunks.has(key):
			chunks[key] = []
		chunks[key].append(xf)
	# Detalhe por distância (regra do Ryan): perto modelo completo,
	# longe a mesma silhueta simplificada. Só p/ vegetação grande.
	var lod_dist := 46.0 if visibility_end > 55.0 else 0.0
	for key in chunks:
		var list: Array = chunks[key]
		for surf_idx in surfaces.size():
			var surface: Dictionary = surfaces[surf_idx]
			if only_material != "":
				var mat0: Material = surface["mesh"].surface_get_material(0)
				if mat0 == null or not mat0.resource_name.to_lower().contains(only_material):
					continue
			# Duplica (barato, arrays compartilhados) p/ tintura/wind
			# não vazarem para o cache compartilhado entre grupos.
			var full_mesh: Mesh = (surface["mesh"] as Mesh).duplicate()
			var mesh_variants: Array = [[full_mesh, 0.0, visibility_end]]
			if lod_dist > 0.0:
				var simple := _cached_simple(file_name, surf_idx, surface["mesh"])
				mesh_variants = [[full_mesh, 0.0, lod_dist], [simple, lod_dist * 0.94, visibility_end]]
			for variant in mesh_variants:
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.mesh = variant[0]
				mm.instance_count = list.size()
				var bounds := AABB()
				var first_b := true
				for i in list.size():
					var xf2: Transform3D = list[i] * surface["transform"]
					mm.set_instance_transform(i, xf2)
					var inst_aabb: AABB = xf2 * (variant[0] as Mesh).get_aabb()
					bounds = inst_aabb if first_b else bounds.merge(inst_aabb)
					first_b = false
				# AABB certo do quadrante: o corte de visão descarta de
				# verdade o que está atrás/fora da câmera.
				mm.custom_aabb = bounds
				if file_name == "rock.glb" and rock_texture != null and variant[0].surface_get_material(0) is StandardMaterial3D:
					var rocky := (variant[0].surface_get_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
					rocky.albedo_texture = rock_texture
					rocky.albedo_color = Color(1.0, 0.98, 0.94)
					rocky.uv1_scale = Vector3(0.6, 0.6, 0.6)
					variant[0].surface_set_material(0, rocky)
				if tint != Color.WHITE and variant[0].surface_get_material(0) is StandardMaterial3D:
					var tinted := (variant[0].surface_get_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
					tinted.albedo_color *= tint
					variant[0].surface_set_material(0, tinted)
				if file_name in ["grass.glb", "flower_red.glb", "fern.glb"]:
					variant[0].surface_set_material(0, _wind_material(variant[0].surface_get_material(0)))
				var mmi := MultiMeshInstance3D.new()
				mmi.multimesh = mm
				mmi.custom_aabb = bounds
				mmi.visibility_range_begin = float(variant[1])
				mmi.visibility_range_end = float(variant[2])
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mmi.set_meta("group", file_name)
				add_child(mmi)
				mmi_registry.append({"node": mmi, "file": file_name,
					"base_range": float(variant[2]), "base_begin": float(variant[1]),
					"base_shadow": shadows, "full_count": list.size()})
	_apply_quality(false)

func _valid_scatter(x: float, z: float, allow_steep := false) -> bool:
	var h := height_at(x, z)
	if h < 0.45 or h > 24.0:
		return false
	if absf(x - river_x(z)) < 7.5:
		return false
	if Vector2((x - 74.0) / 31.0, (z + 30.0) / 22.0).length() < 1.22:
		return false
	if Vector2(x - RUINS.x, z - RUINS.z).length() < 17.0:
		return false
	if Vector2(x - SPAWN.x, z - SPAWN.z).length() < 7.0:
		return false
	if absf(z - BRIDGE_Z) < 5.0 and absf(x - river_x(BRIDGE_Z)) < 18.0:
		return false
	if path_mask(x, z) > 0.25:
		return false
	if Vector2(x - 94.0, z - 66.0).length() < 24.0:
		return false
	if Vector2(x + 40.0, z - 88.0).length() < 22.0:
		return false
	if not allow_steep:
		var slope := absf(height_at(x + 2.0, z) - height_at(x - 2.0, z)) + absf(height_at(x, z + 2.0) - height_at(x, z - 2.0))
		if slope > 3.4:
			return false
	return true

func _make_transforms(count: int, min_scale: float, max_scale: float, seed_value: int, forest_bias: bool) -> Array[Transform3D]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var result: Array[Transform3D] = []
	var attempts := 0
	while result.size() < count and attempts < count * 60:
		attempts += 1
		var x := rng.randf_range(-165.0, 165.0)
		var z := rng.randf_range(-165.0, 112.0)
		if forest_bias and rng.randf() < 0.78:
			var centers := [
				Vector2(-88, 58), Vector2(-96, -8), Vector2(-78, -62), Vector2(-42, 88),
				Vector2(62, 72), Vector2(96, 28), Vector2(104, -58), Vector2(48, -78),
				Vector2(-24, -92), Vector2(24, -104), Vector2(118, 82), Vector2(-118, 96),
			]
			var center: Vector2 = centers[rng.randi_range(0, centers.size() - 1)]
			x = center.x + rng.randfn(0.0, 21.0)
			z = center.y + rng.randfn(0.0, 21.0)
		if forest_bias:
			var density := 0.16
			if x < -34.0:
				density += 0.5
			if x > 38.0:
				density += 0.42
			if z < -52.0:
				density += 0.34
			if Vector2(x - 74.0, z + 30.0).length() < 55.0:
				density += 0.22
			if rng.randf() > density:
				continue
		if not _valid_scatter(x, z):
			continue
		var s := rng.randf_range(min_scale, max_scale)
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s * rng.randf_range(0.92, 1.12), s))
		result.append(Transform3D(basis, Vector3(x, height_at(x, z) - 0.12, z)))
	return result

func _scatter_group(key: String, file_name: String, transforms: Array[Transform3D],
		visibility_end: float, shadows: bool, tint := Color.WHITE, only_material := "") -> void:
	if built_groups.has(key) or _asset_path(file_name) == "":
		return
	built_groups[key] = true
	_scatter_multimesh(file_name, transforms, visibility_end, shadows, tint, only_material)

## Troncos sólidos: um corpo estático com um cilindro por árvore.
func _add_trunk_colliders(transforms: Array[Transform3D], radius_factor := 0.30) -> void:
	var body := _static_body(self)
	for xf in transforms:
		var s := xf.basis.get_scale().x
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = clampf(radius_factor * s, 0.28, 0.62)
		cyl.height = 4.0
		cs.shape = cyl
		cs.position = xf.origin + Vector3(0, 1.8, 0)
		body.add_child(cs)
		tree_collider_positions.append(xf.origin)

func _add_rock_colliders(transforms: Array[Transform3D]) -> void:
	var body := _static_body(self)
	for xf in transforms:
		var s := xf.basis.get_scale().x
		if s < 0.62:
			continue  # pedra pequena: passa por cima, sem colisor
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = clampf(0.62 * s, 0.32, 0.7)
		cyl.height = clampf(1.5 * s, 0.7, 1.6)
		cs.shape = cyl
		cs.position = xf.origin + Vector3(0, cyl.height * 0.32, 0)
		body.add_child(cs)

## Árvores (essencial): o vale já abre com floresta de verdade.
func _build_vegetation_essential() -> void:
	for spec in [["tree_a", "tree_a.glb", 92, 1.25, 2.0, 101, Color(0.82, 0.98, 0.8)],
			["tree_b", "tree_b.glb", 84, 1.25, 1.95, 202, Color(0.85, 1.0, 0.82)],
			["tree_c", "tree_c.glb", 66, 1.2, 1.9, 303, Color(0.8, 0.97, 0.78)],
			["pine", "pine.glb", 54, 1.2, 1.95, 404, Color(0.78, 0.95, 0.8)]]:
		if built_groups.has(spec[0]) or _asset_path(spec[1]) == "":
			continue
		var transforms := _make_transforms(spec[2], spec[3], spec[4], spec[5], true)
		await _loading_yield(true)
		_scatter_group(spec[0], spec[1], transforms, 135.0, true, spec[6])
		_add_trunk_colliders(transforms)
		await _loading_yield(true)
	# Massa de copa escura entre as árvores detalhadas: fecha a floresta
	# como na foto-conceito sem multiplicar árvores caras.
	if not built_groups.has("canopy") and _asset_path("tree_b.glb") != "":
		var canopy := _make_transforms(170, 1.5, 2.3, 1111, true)
		for i in canopy.size():
			var xf := canopy[i]
			xf.origin.y += 0.4
			canopy[i] = xf
		await _loading_yield(true)
		_scatter_group("canopy", "tree_b.glb", canopy, 88.0, true, Color(0.58, 0.88, 0.58), "leaves")
		await _loading_yield(true)
	# Árvore ancestral torta junto às ruínas, como referência visual do Ryan.
	if not built_groups.has("twisted_ruins") and _asset_path("twisted_tree.glb") != "":
		built_groups["twisted_ruins"] = true
		_place_asset("twisted_tree.glb", Vector3(RUINS.x - 19.0, height_at(RUINS.x - 19.0, RUINS.z - 13.0) - 0.15, RUINS.z - 13.0), 13.5, 0.7)
		_add_static_cylinder(self, Vector3(RUINS.x - 19.0, height_at(RUINS.x - 19.0, RUINS.z - 13.0) + 1.8, RUINS.z - 13.0), 0.75, 4.0)
		_place_asset("twisted_tree.glb", Vector3(48.0, height_at(48.0, 58.0) - 0.15, 58.0), 11.5, 2.4)
		_add_static_cylinder(self, Vector3(48.0, height_at(48.0, 58.0) + 1.8, 58.0), 0.7, 4.0)

## Detalhes (2º plano): entram quando baixarem, sem travar a abertura.
func _build_vegetation_background() -> void:
	_scatter_group("bush", "bush.glb", _make_transforms(64, 0.5, 1.0, 505, false), 70.0, false, Color(0.72, 0.95, 0.62))
	await _loading_yield(true)
	_scatter_group("fern", "fern.glb", _make_transforms(300, 0.035, 0.06, 606, false), 45.0, false, Color(0.45, 0.85, 0.42))
	await _loading_yield(true)
	_scatter_group("grass", "grass.glb", _make_transforms(1450, 0.055, 0.11, 707, false), 38.0, false, Color(0.58, 0.95, 0.48))
	# Flor pequena e natural: pétala de poucos cm, proporcional ao herói
	# de 1,72 m (antes virava estrela branca gigante e plana no chão).
	await _loading_yield(true)
	_scatter_group("flowers", "flower_red.glb", _make_transforms(420, 0.06, 0.115, 1212, false), 42.0, false)
	await _loading_yield(true)
	if not built_groups.has("rock") and _asset_path("rock.glb") != "":
		var rock_transforms := _make_transforms(52, 0.32, 0.95, 808, false)
		_scatter_group("rock", "rock.glb", rock_transforms, 120.0, true)
		_add_rock_colliders(rock_transforms)
	# Rochas grandes nas margens do rio, lago e oceano.
	if not built_groups.has("shore_rocks") and _asset_path("rock.glb") != "":
		var rng := RandomNumberGenerator.new()
		rng.seed = 909
		var shore: Array[Transform3D] = []
		for i in 90:
			var z := rng.randf_range(-120.0, 118.0)
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			var x := river_x(z) + side * rng.randf_range(5.2, 8.5)
			var s := rng.randf_range(0.28, 0.85)
			shore.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3.ONE * s), Vector3(x, maxf(height_at(x, z), 0.05) - 0.18, z)))
		_scatter_group("shore_rocks", "rock.glb", shore, 120.0, true)
		_add_rock_colliders(shore)

func _build_ruins_assets() -> void:
	var ruins := get_node_or_null("Ruins") as Node3D
	if ruins == null:
		return
	# Colunas em círculo, algumas quebradas.
	for i in 10:
		var a := TAU * float(i) / 10.0 + 0.18
		var pos := Vector3(cos(a) * 9.2, 0.92, sin(a) * 9.2)
		var h: float = 5.8 if i not in [2, 6, 8] else [3.1, 4.2, 2.4][[2, 6, 8].find(i)]
		_place_asset("column.glb", pos, h, -a, ruins)
		_add_static_cylinder(ruins, pos + Vector3(0, h * 0.5, 0), 0.58, h)
		await _loading_yield()
	# Paredes arqueadas e quebradas atrás do altar.
	_place_asset("wall_arched.glb", Vector3(-6.8, 0.92, -7.4), 5.4, 0.55, ruins)
	_place_asset("wall_arched.glb", Vector3(0.0, 0.92, -9.6), 6.0, 0.0, ruins)
	_place_asset("wall_broken.glb", Vector3(7.0, 0.92, -7.2), 4.4, -0.55, ruins)
	_place_asset("wall_cracked.glb", Vector3(-9.8, 0.92, 1.5), 4.8, PI * 0.5, ruins)
	_place_asset("wall_broken.glb", Vector3(9.8, 0.92, 2.2), 3.8, -PI * 0.5, ruins)
	for wall_spec in [[Vector3(-6.8, 0.92, -7.4), 0.55], [Vector3(0.0, 0.92, -9.6), 0.0],
			[Vector3(7.0, 0.92, -7.2), -0.55], [Vector3(-9.8, 0.92, 1.5), PI * 0.5],
			[Vector3(9.8, 0.92, 2.2), -PI * 0.5]]:
		_add_static_box(ruins, wall_spec[0] + Vector3(0, 2.2, 0), Vector3(4.4, 4.6, 0.8), Vector3(0, wall_spec[1], 0))
	_place_asset("stairs_wide.glb", Vector3(0.0, 0.15, 14.8), 1.15, PI, ruins)
	_place_asset("chest.glb", Vector3(3.4, 1.22, 2.8), 0.85, -0.5, ruins)
	_place_asset("barrel_large.glb", Vector3(-4.4, 1.22, 3.4), 1.05, 0.3, ruins)
	_place_asset("torch_lit.glb", Vector3(-3.2, 1.22, -3.0), 1.65, 0.0, ruins)
	_place_asset("torch_lit.glb", Vector3(3.2, 1.22, -3.0), 1.65, 0.0, ruins)
	# Colunas caídas.
	for spec in [[-13.0, 8.0, 1.1], [12.0, 10.0, -0.7], [15.0, -5.0, 2.2]]:
		var holder := _place_asset("column.glb", Vector3(RUINS.x + spec[0], height_at(RUINS.x + spec[0], RUINS.z + spec[1]) + 0.55, RUINS.z + spec[1]), 5.2, spec[2])
		if holder != null:
			holder.rotation.z = PI * 0.5
			_add_static_box(self, Vector3(RUINS.x + spec[0], height_at(RUINS.x + spec[0], RUINS.z + spec[1]) + 0.55, RUINS.z + spec[1]), Vector3(1.1, 1.1, 5.0), Vector3(0, spec[2], 0))

func _build_hero_asset() -> bool:
	var scene := _load_glb_scene("hero_vivi_anim.glb" if hero_is_female else "hero_male_anim.glb")
	if scene == null:
		scene = _load_glb_scene("hero_vivi.glb" if hero_is_female else "hero_male.glb")
	if scene == null:
		return false
	if fallback_visual != null:
		fallback_visual.queue_free()
		fallback_visual = null
	if hero_holder != null:
		hero_holder.queue_free()
	var holder := Node3D.new()
	hero_holder = holder
	holder.name = "Vivi" if hero_is_female else "HeroiMoletom"
	hero_visual.add_child(holder)
	holder.add_child(scene)
	_merge_model_surfaces(scene)
	var aabb := _node_aabb(scene)
	if aabb.size.y > 0.001:
		var s := (1.62 if hero_is_female else 1.72) / aabb.size.y
		scene.scale = Vector3.ONE * s
		scene.position = Vector3(-aabb.get_center().x * s, -aabb.position.y * s, -aabb.get_center().z * s)
	_setup_hero_bones(scene)
	hero_anim = _find_anim_player(scene)
	hero_anim_state = ""
	_animate_hero(0.0)
	return hero_skeleton != null

func _cycle_weapon() -> void:
	weapon_index = (weapon_index + 1) % weapon_names.size()
	if weapon_label != null:
		_set_button_icon(weapon_label, ["espada", "magia-arma", "arco"][weapon_index],
			"Arma: " + weapon_names[weapon_index] + " (toque para trocar)")
	status_label.modulate.a = 1.0
	status_label.text = "Arma: " + weapon_names[weapon_index]

func _attack() -> void:
	if attack_timer > 0.08:
		return
	attack_timer = 0.38
	if weapon_index == 1:
		mp_value = maxf(mp_value - 6.0, 0.0)
	var dmg: float = [18.0, 26.0, 22.0][weapon_index] * randf_range(0.85, 1.25)
	var crit := randf() < 0.15
	if crit:
		dmg *= 1.8
	_spawn_damage_number(player.global_position + Vector3(0, 1.7, 0) + facing * (2.2 if weapon_index == 0 else 5.0), int(round(dmg)), crit)
	_expansion_attack()
	if weapon_index == 0:
		if slash_effect == null:
			slash_effect = MeshInstance3D.new()
			var torus := TorusMesh.new()
			torus.inner_radius = 0.85
			torus.outer_radius = 1.25
			torus.rings = 24
			torus.ring_segments = 6
			slash_effect.mesh = torus
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.65, 0.9, 1.0, 0.55)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.emission_enabled = true
			m.emission = Color(0.4, 0.8, 1.0)
			m.emission_energy_multiplier = 1.8
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			slash_effect.material_override = m
			add_child(slash_effect)
		return
	var node := MeshInstance3D.new()
	var start := player.global_position + Vector3(0, 1.45, 0) + facing * 0.8
	if weapon_index == 1:
		var sphere := SphereMesh.new()
		sphere.radius = 0.24
		sphere.height = 0.48
		sphere.radial_segments = 16
		sphere.rings = 8
		node.mesh = sphere
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.45, 0.75, 1.0)
		m.emission_enabled = true
		m.emission = Color(0.2, 0.55, 1.0)
		m.emission_energy_multiplier = 3.2
		node.material_override = m
		var light := OmniLight3D.new()
		light.light_color = Color(0.35, 0.65, 1.0)
		light.light_energy = 1.4
		light.omni_range = 6.0
		node.add_child(light)
		node.global_position = start
		add_child(node)
		projectiles.append({"node": node, "vel": facing * 24.0 + Vector3.UP * 1.2, "life": 2.4, "kind": "magic"})
	else:
		var shaft := CylinderMesh.new()
		shaft.top_radius = 0.025
		shaft.bottom_radius = 0.025
		shaft.height = 0.95
		shaft.radial_segments = 8
		node.mesh = shaft
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.55, 0.38, 0.2)
		node.material_override = m
		node.rotation.x = PI * 0.5
		var holder := Node3D.new()
		holder.add_child(node)
		holder.global_position = start
		add_child(holder)
		holder.look_at(start + facing, Vector3.UP)
		projectiles.append({"node": holder, "vel": facing * 30.0 + Vector3.UP * 2.4, "life": 2.6, "kind": "arrow"})

func _build_settlement() -> void:
	# Castelo a leste e vila a sudoeste: cidade + castelo + praia no mesmo mapa.
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.62, 0.46, 0.3)
	wood.roughness = 0.9
	var roof := StandardMaterial3D.new()
	roof.albedo_color = Color(0.16, 0.3, 0.72)
	roof.roughness = 0.65
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.94, 0.88, 0.76)
	wall_mat.roughness = 0.92
	# Castelo removido do vale a pedido do Ryan (build 168): castelo
	# de verdade só nas cidades do Continente Normal, bem feito.
	var village := Node3D.new()
	village.position = Vector3(-40.0, 0, 88.0)
	add_child(village)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var house_store: Dictionary = {}
	for i in 9:
		var hx := rng.randf_range(-15.0, 15.0)
		var hz := rng.randf_range(-12.0, 12.0)
		var w := rng.randf_range(4.6, 6.4)
		var d := rng.randf_range(4.2, 5.6)
		var floors := 1 + (1 if rng.randf() < 0.35 else 0)
		var origin := Vector3(hx, height_at(-40.0 + hx, 88.0 + hz) - 0.25, hz)
		var rot_y := rng.randf_range(-0.5, 0.5)
		_build_house_detailed(house_store, rng, origin, rot_y, w, d, floors, false)
		_add_static_box(village, origin + Vector3(0, 1.7 * floors, 0), Vector3(w, 3.4 * floors, d), Vector3(0, rot_y, 0))
		await _loading_yield()
	_flush_parts(village, house_store, "vila_casas")
	# Praia ao sul: palmeiras tortas, rochas e baú do tesouro.
	_place_asset("twisted_tree.glb", Vector3(-24.0, height_at(-24.0, 104.0) - 0.1, 104.0), 10.5, 1.2)
	_place_asset("twisted_tree.glb", Vector3(38.0, height_at(38.0, 106.0) - 0.1, 106.0), 9.5, -0.6)
	_place_asset("chest.glb", Vector3(8.0, height_at(8.0, 108.0) + 0.05, 108.0), 0.9, 0.4)
	_add_static_box(self, Vector3(8.0, height_at(8.0, 108.0) + 0.45, 108.0), Vector3(1.1, 0.9, 0.8), Vector3(0, 0.4, 0))

## Objetos leves físicos: barris e caixas que o personagem empurra andando.
func _build_props() -> void:
	if built_groups.has("props"):
		return
	built_groups["props"] = true
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.58, 0.42, 0.26)
	wood.roughness = 0.9
	var phys := PhysicsMaterial.new()
	phys.friction = 0.85
	phys.rough = true
	phys.bounce = 0.05
	var spots := [
		{"kind": "barrel", "pos": Vector3(SPAWN.x + 5.4, 0, SPAWN.z - 4.2)},
		{"kind": "crate", "pos": Vector3(SPAWN.x + 6.7, 0, SPAWN.z - 3.1)},
		{"kind": "barrel", "pos": Vector3(-36.0, 0, 84.0)},
		{"kind": "crate", "pos": Vector3(-34.5, 0, 85.5)},
		{"kind": "barrel", "pos": Vector3(86.0, 0, 76.0)},
	]
	for spot in spots:
		var pos: Vector3 = spot["pos"]
		pos.y = height_at(pos.x, pos.z) + 0.75
		var body := RigidBody3D.new()
		body.mass = 7.0 if spot["kind"] == "barrel" else 9.0
		body.physics_material_override = phys
		body.linear_damp = 0.35
		body.angular_damp = 1.6
		body.continuous_cd = 1  # CCD cast ray: não atravessa parede em alta velocidade
		body.collision_layer = LAYER_PROPS
		body.collision_mask = LAYER_WORLD | LAYER_PLAYER | LAYER_PROPS
		body.position = pos
		body.rotation.y = randf_range(0.0, TAU)
		var cs := CollisionShape3D.new()
		if spot["kind"] == "barrel":
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.36
			cyl.height = 1.0
			cs.shape = cyl
			var visual := _load_glb_scene("barrel_large.glb")
			if visual != null:
				var aabb := _node_aabb(visual)
				if aabb.size.y > 0.001:
					var s := 1.05 / aabb.size.y
					visual.scale = Vector3.ONE * s
					visual.position = Vector3(-aabb.get_center().x * s, -0.52 - aabb.position.y * s, -aabb.get_center().z * s)
				body.add_child(visual)
			else:
				_build_barrel_visual(body)
		else:
			var bs := BoxShape3D.new()
			bs.size = Vector3(0.85, 0.85, 0.85)
			cs.shape = bs
			_build_crate_visual(body)
		body.add_child(cs)
		add_child(body)
		prop_bodies.append(body)
		await _loading_yield()
	# Spawn digno (build 190): placa de madeira, lanterna e banco medieval
	# fora do caminho, em vez de so pedras/barril/caixa soltos.
	var camp := Node3D.new()
	camp.name = "SpawnCamp"
	camp.position = Vector3(SPAWN.x - 5.6, height_at(SPAWN.x - 5.6, SPAWN.z - 5.8), SPAWN.z - 5.8)
	add_child(camp)
	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = Color(0.42, 0.29, 0.17)
	post_mat.roughness = 0.92
	_cylinder(camp, Vector3(0, 1.15, 0), 0.09, 2.3, post_mat, 10)
	var board := _box(camp, Vector3(0.55, 1.95, 0), Vector3(1.9, 0.42, 0.09), post_mat)
	board.rotation.z = -0.06
	var board2 := _box(camp, Vector3(-0.45, 1.48, 0), Vector3(1.55, 0.36, 0.09), post_mat)
	board2.rotation.z = 0.08
	_sign(camp, Vector3(0.55, 1.98, 0.08), "Vale do Véu")
	_sign(camp, Vector3(-0.45, 1.51, 0.08), "Lume do Porto →")
	_add_static_cylinder(camp, Vector3(0, 1.1, 0), 0.16, 2.2)
	_medieval_prop(camp, "lanterna", Vector3(1.35, 0.02, 0.65), 0.4, 1.15, Vector3.ZERO, 85.0, false)
	_medieval_prop(camp, "banco_tronco", Vector3(-1.7, 0.02, 1.15), 0.45, 1.0, Vector3.ZERO, 95.0)
	_medieval_prop(camp, "vaso1", Vector3(1.15, 0.02, -0.75), 0.0, 1.0, Vector3.ZERO, 85.0)
	print("ELDORIA_PROPS ", prop_bodies.size())


## Barril detalhado sem depender de download: aduelas + aros de ferro.
func _build_barrel_visual(body: Node3D) -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.52, 0.36, 0.20)
	wood.roughness = 0.9
	var wood_dark := StandardMaterial3D.new()
	wood_dark.albedo_color = Color(0.40, 0.26, 0.14)
	wood_dark.roughness = 0.92
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.22, 0.22, 0.26)
	iron.metallic = 0.75
	iron.roughness = 0.45
	for i in 12:
		var a := TAU * float(i) / 12.0
		var stave := _box(body, Vector3(cos(a) * 0.335, 0, sin(a) * 0.335),
			Vector3(0.175, 1.0, 0.045), wood if i % 2 == 0 else wood_dark)
		stave.rotation.y = -a + PI * 0.5
	for y in [-0.38, 0.0, 0.38]:
		_cylinder(body, Vector3(0, y, 0), 0.375, 0.07, iron, 20)
	_cylinder(body, Vector3(0, 0.505, 0), 0.33, 0.03, wood_dark, 20)

## Caixa detalhada: tábuas, moldura nas arestas e diagonal em cada face.
func _build_crate_visual(body: Node3D) -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.62, 0.45, 0.27)
	wood.roughness = 0.9
	var wood_dark := StandardMaterial3D.new()
	wood_dark.albedo_color = Color(0.47, 0.32, 0.18)
	wood_dark.roughness = 0.92
	_box(body, Vector3.ZERO, Vector3(0.82, 0.82, 0.82), wood)
	for face in 4:
		var a := PI * 0.5 * float(face)
		var n := Vector3(sin(a), 0, cos(a))
		var t := Vector3(cos(a), 0, -sin(a))
		for y in [-0.36, 0.36]:
			var rail := _box(body, n * 0.425 + Vector3(0, y, 0), Vector3(0.88, 0.13, 0.04), wood_dark)
			rail.rotation.y = a
		for side in [-0.36, 0.36]:
			var post := _box(body, n * 0.425 + t * side, Vector3(0.13, 0.88, 0.04), wood_dark)
			post.rotation.y = a
		var diag := _box(body, n * 0.425, Vector3(1.05, 0.13, 0.04), wood_dark)
		diag.rotation.y = a
		diag.rotate_object_local(Vector3.BACK, deg_to_rad(42.0))
	for x in [-0.28, 0.0, 0.28]:
		_box(body, Vector3(x, 0.425, 0), Vector3(0.24, 0.04, 0.86), wood_dark)

func _load_assets_async() -> void:
	var t0 := Time.get_ticks_msec()
	await get_tree().process_frame
	var background_items: Array = []
	var manifest: Dictionary = {}
	# Tenta até o essencial estar pronto; falha mostra erro + "Tentar de
	# novo" na tela de carregamento — nunca abre mapa vazio jogável.
	while true:
		_set_loading_progress(19.0, "Verificando atualizações…")
		loading_detail_label.text = ""
		var local_manifest := _read_local_manifest()
		manifest = await _fetch_remote_manifest()
		var remote_ok := not manifest.is_empty()
		if not remote_ok:
			# Offline/sem manifesto: usa o último manifesto salvo ou a lista
			# embutida. Se já houver cache/assets embutidos, abre normal.
			manifest = local_manifest if not local_manifest.is_empty() else _fallback_manifest()
		print("ELDORIA_CONTENT manifest version=", manifest.get("version", "?"),
			" remote=", remote_ok, " local_version=", local_manifest.get("version", "none"))
		var plan: Dictionary = await _plan_downloads(manifest)
		background_items = plan["background"]
		var essential_items: Array = plan["essential"]
		print("ELDORIA_CONTENT plan satisfied=", plan["satisfied"],
			" essential_downloads=", essential_items.size(),
			" background_downloads=", background_items.size())
		var failed: Array = []
		if not essential_items.is_empty():
			failed = await _download_queue(essential_items)
		if not failed.is_empty():
			var names: Array[String] = []
			for item in failed:
				names.append(str((item as Dictionary)["name"]))
			_show_loading_error("Faltaram arquivos essenciais (%s). Confira sua internet e tente de novo — seu progresso já baixado fica guardado." % ", ".join(names))
			await loading_retry_requested
			continue
		# Montagem do mundo em etapas reais (58–99% da barra).
		_set_loading_progress(58.0, "Pintando o chão, as pedras e os caminhos…")
		await get_tree().process_frame
		await _apply_textures()
		_set_loading_progress(62.0, "Chamando o personagem…")
		if not _build_hero_asset():
			# Personagem não montou: apaga a cópia baixada e tenta de novo.
			var hero_name := "hero_vivi.glb" if hero_is_female else "hero_male.glb"
			if FileAccess.file_exists(CONTENT_FILES_DIR + hero_name):
				DirAccess.remove_absolute(CONTENT_FILES_DIR + hero_name)
			_show_loading_error("O personagem não carregou direito. Toque em Tentar de novo para baixar outra vez.")
			await loading_retry_requested
			continue
		_set_loading_progress(65.0, "Plantando a floresta do Vale do Véu…")
		await get_tree().process_frame
		await _build_vegetation_essential()
		_set_loading_progress(72.0, "Levantando as ruínas antigas…")
		await _loading_yield(true)
		await _build_ruins_assets()
		_set_loading_progress(76.0, "Arrumando a vila do vale…")
		await _loading_yield(true)
		await _build_settlement()
		_set_loading_progress(79.0, "Espalhando flores, grama e pedras…")
		await _loading_yield(true)
		await _build_vegetation_background()  # o que já estiver presente entra já
		_set_loading_progress(82.0, "Colocando barris, baús e detalhes…")
		await _loading_yield(true)
		await _build_props()
		_set_loading_progress(84.0, "Abrindo a estrada para Lume do Porto…")
		await _loading_yield(true)
		await _build_expansion()
		await _loading_yield(true)
		_apply_quality()
		break
	if not manifest.is_empty() and int(manifest.get("version", 0)) > 0:
		_save_local_manifest(manifest)
	assets_ready = true
	print("ELDORIA_READY essential ready, background pending=", background_items.size(),
		" elapsed_ms=", Time.get_ticks_msec() - t0)
	await _finish_loading_screen()
	status_label.text = "Vale do Véu"
	status_label.modulate.a = 1.0
	var tween := create_tween()
	tween.tween_interval(2.6)
	tween.tween_property(status_label, "modulate:a", 0.0, 0.8)
	# Restante em segundo plano: jogador já está no mundo.
	if not background_items.is_empty():
		var bg_failed := await _download_queue(background_items)
		await _build_vegetation_background()
		await _apply_textures()
		if not bg_failed.is_empty():
			print("ELDORIA_CONTENT background failed=", bg_failed.size())
			status_label.modulate.a = 1.0
			status_label.text = "Alguns detalhes do vale não baixaram; tento de novo na próxima abertura."
			var t2 := create_tween()
			t2.tween_interval(3.5)
			t2.tween_property(status_label, "modulate:a", 0.0, 0.8)
	_build_wildlife_and_audio()
	background_done = true
	print("ELDORIA_BACKGROUND_DONE elapsed_ms=", Time.get_ticks_msec() - t0)
	if fps_probe_sec > 0.0:
		_frame_times.clear()
		_frame_time_sum = 0.0
		await get_tree().create_timer(fps_probe_sec).timeout
		var s := get_fps_stats()
		print("ELDORIA_FPS_PROBE quality=", QUALITY_NAMES[quality],
			" avg=", snappedf(float(s["avg_fps"]), 0.1),
			" min=", snappedf(float(s["min_fps"]), 0.1),
			" draw_calls=", s["draw_calls"], " primitives=", s["primitives"],
			" objects=", s["objects"])
		get_tree().quit()

func _capture_shot() -> void:
	var image := get_viewport().get_texture().get_image()
	var out := shot_out
	if out == "":
		out = "user://eldoria-shot-%s.png" % shot_mode
	var err := image.save_png(out)
	var st := get_fps_stats()
	print("ELDORIA_SHOT ", shot_mode, " ", out, " err=", err, " size=", image.get_size(),
		" quality=", QUALITY_NAMES[quality], " avg_fps=", snappedf(float(st["avg_fps"]), 0.1),
		" draw_calls=", st["draw_calls"], " primitives=", st["primitives"], " objects=", st["objects"])
	get_tree().quit()

# ================= Vida do vale =================
# Correnteza, ciclo dia/noite, chuva/clima, vento na grama/flores,
# pássaros e borboletas (modelos prontos CC0), número de dano, poeira
# e som nos passos, sons da natureza (sem música) e reflexo na água.
# Sem minimapa (escolha do Ryan). Presets controlam densidade/efeitos.

## Correnteza do rio na posição: direção rio abaixo (para o oceano, +z
## seguindo a curva), forte no meio e fraca nas margens.
func river_current_at(pos: Vector3) -> Vector3:
	if pos.z > 132.0:
		return Vector3.ZERO
	var d := absf(pos.x - river_x(pos.z))
	if d > 4.6:
		return Vector3.ZERO
	var center := clampf(1.0 - (d / 4.6) * (d / 4.6), 0.0, 1.0)
	var dx := (river_x(pos.z + 1.0) - river_x(pos.z - 1.0)) * 0.5
	var dir := Vector3(dx, 0.0, 1.0).normalized()
	return dir * (2.7 * center)

func _wind_material(orig: Material) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;
uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform bool use_tex = false;
uniform float sway = 0.14;
void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float bend = clamp(VERTEX.y, 0.0, 1.2);
	float w = sin(TIME * 1.9 + wp.x * 0.45 + wp.z * 0.38)
		+ 0.55 * sin(TIME * 3.1 + wp.z * 0.9);
	VERTEX.x += w * sway * bend;
	VERTEX.z += cos(TIME * 1.4 + wp.x * 0.5) * sway * 0.6 * bend;
}
void fragment() {
	vec4 col = albedo;
	if (use_tex) {
		col *= texture(albedo_tex, UV);
	}
	if (col.a < 0.35) {
		discard;
	}
	ALBEDO = col.rgb;
	ROUGHNESS = 0.9;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	if orig is StandardMaterial3D:
		var sm := orig as StandardMaterial3D
		m.set_shader_parameter("albedo", sm.albedo_color)
		if sm.albedo_texture != null:
			m.set_shader_parameter("albedo_tex", sm.albedo_texture)
			m.set_shader_parameter("use_tex", true)
	return m

func _build_weather_fx() -> void:
	# Chuva: partículas seguindo o jogador (quantidade por preset).
	rain_particles = GPUParticles3D.new()
	rain_particles.amount = 900
	rain_particles.lifetime = 0.85
	rain_particles.local_coords = false
	rain_particles.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.12, -1.0, 0.05)
	pm.spread = 4.0
	pm.initial_velocity_min = 17.0
	pm.initial_velocity_max = 22.0
	pm.gravity = Vector3(0, -9.0, 0)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(26.0, 1.0, 26.0)
	pm.scale_min = 0.7
	pm.scale_max = 1.15
	rain_particles.process_material = pm
	var drop := QuadMesh.new()
	drop.size = Vector2(0.02, 0.42)
	var drop_mat := StandardMaterial3D.new()
	drop_mat.albedo_color = Color(0.75, 0.86, 1.0, 0.5)
	drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	drop.material = drop_mat
	rain_particles.draw_pass_1 = drop
	rain_particles.visibility_aabb = AABB(Vector3(-40, -25, -40), Vector3(80, 50, 80))
	add_child(rain_particles)
	# Poeira nos passos.
	dust_particles = CPUParticles3D.new()
	dust_particles.amount = 14
	dust_particles.lifetime = 0.55
	dust_particles.one_shot = false
	dust_particles.emitting = false
	dust_particles.direction = Vector3(0, 1, 0)
	dust_particles.spread = 55.0
	dust_particles.initial_velocity_min = 0.35
	dust_particles.initial_velocity_max = 0.9
	dust_particles.gravity = Vector3(0, 0.55, 0)
	dust_particles.scale_amount_min = 0.05
	dust_particles.scale_amount_max = 0.13
	dust_particles.color = Color(0.82, 0.76, 0.62, 0.4)
	var puff := SphereMesh.new()
	puff.radius = 0.5
	puff.height = 1.0
	puff.radial_segments = 8
	puff.rings = 4
	var puff_mat := StandardMaterial3D.new()
	puff_mat.albedo_color = Color(0.82, 0.76, 0.62, 0.35)
	puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff.material = puff_mat
	dust_particles.mesh = puff
	add_child(dust_particles)
	if force_weather == "rain":
		weather_target = 1.0
		weather_rain = 1.0
		weather_timer = 99999.0

func _load_audio(file_name: String, loop: bool) -> AudioStream:
	var path := _asset_path(file_name)
	if path == "":
		return null
	var stream: AudioStream = null
	if file_name.ends_with(".ogg"):
		stream = AudioStreamOggVorbis.load_from_file(path)
		if stream != null:
			(stream as AudioStreamOggVorbis).loop = loop
	elif file_name.ends_with(".mp3"):
		stream = AudioStreamMP3.load_from_file(path)
		if stream != null:
			(stream as AudioStreamMP3).loop = loop
	return stream

func _make_player(file_name: String, volume_db: float, loop := true) -> AudioStreamPlayer:
	var stream := _load_audio(file_name, loop)
	if stream == null:
		return null
	var ap := AudioStreamPlayer.new()
	ap.stream = stream
	ap.volume_db = volume_db
	add_child(ap)
	ap.play()
	return ap

## Pássaros, borboletas e sons da natureza: modelos/sons prontos CC0
## baixados em segundo plano (nunca travam a abertura).
func _build_wildlife_and_audio() -> void:
	if life_built:
		return
	life_built = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	# Pássaros voando em círculos sobre o vale e o rio.
	var bird_files := ["bird_hummingbird.glb", "bird_goldfinch.glb"]
	for i in 8:
		var scene := _load_glb_scene(bird_files[i % 2])
		if scene == null:
			continue
		var holder := Node3D.new()
		var aabb := _node_aabb(scene)
		var target := 0.55 if i % 2 == 0 else 0.42
		if aabb.size.length() > 0.001:
			var s := target / maxf(aabb.size.x, aabb.size.z)
			scene.scale = Vector3.ONE * s
			scene.position = Vector3(-aabb.get_center().x * s, -aabb.get_center().y * s, -aabb.get_center().z * s)
		_merge_model_surfaces(scene)
		_set_visibility_range(scene, 85.0)
		holder.add_child(scene)
		add_child(holder)
		var center := Vector3(rng.randf_range(-70.0, 80.0), 0.0, rng.randf_range(-70.0, 90.0))
		if i < 3:
			center = Vector3(river_x(rng.randf_range(-20.0, 80.0)), 0.0, rng.randf_range(-20.0, 80.0))
		wildlife.append({"node": holder, "center": center,
			"radius": rng.randf_range(9.0, 26.0), "height": rng.randf_range(7.0, 15.0),
			"speed": rng.randf_range(0.16, 0.3) * (1.0 if i % 2 == 0 else -1.0),
			"phase": rng.randf_range(0.0, TAU), "kind": "bird"})
	# Borboletas perto das flores e do spawn.
	for i in 12:
		var scene := _load_glb_scene("butterfly_monarch.glb")
		if scene == null:
			continue
		var holder := Node3D.new()
		var aabb := _node_aabb(scene)
		if aabb.size.length() > 0.001:
			var s := 0.34 / maxf(aabb.size.x, aabb.size.z)
			scene.scale = Vector3.ONE * s
			scene.position = Vector3(-aabb.get_center().x * s, -aabb.get_center().y * s, -aabb.get_center().z * s)
		_merge_model_surfaces(scene)
		_set_visibility_range(scene, 42.0)
		holder.add_child(scene)
		add_child(holder)
		var center := Vector3(SPAWN.x + rng.randf_range(-38.0, 38.0), 0.0, SPAWN.z + rng.randf_range(-38.0, 30.0))
		wildlife.append({"node": holder, "center": center,
			"radius": rng.randf_range(2.5, 7.0), "height": rng.randf_range(0.8, 2.0),
			"speed": rng.randf_range(0.5, 0.95) * (1.0 if i % 2 == 0 else -1.0),
			"phase": rng.randf_range(0.0, TAU), "kind": "butterfly"})
	# Sons da natureza (sem música): pássaros, rio e chuva.
	audio_birds = _make_player("ambience_birds.ogg", -17.0)
	audio_river = _make_player("ambience_river.ogg", -30.0)
	audio_rain = _make_player("ambience_rain.mp3", -60.0)
	for step_name in ["footstep_grass_1.ogg", "footstep_grass_2.ogg"]:
		var ap := _make_player(step_name, -13.0, false)
		if ap != null:
			ap.stop()
			audio_steps.append(ap)
	_apply_quality(false)
	print("ELDORIA_LIFE wildlife=", wildlife.size(),
		" birds_audio=", audio_birds != null, " river_audio=", audio_river != null,
		" rain_audio=", audio_rain != null, " steps=", audio_steps.size())

func _spawn_damage_number(pos: Vector3, value: int, crit: bool) -> void:
	var label := Label3D.new()
	label.text = str(value) + ("!" if crit else "")
	label.font_size = 96 if crit else 72
	label.pixel_size = 0.006
	label.modulate = Color(1.0, 0.55, 0.2) if crit else Color(1.0, 0.92, 0.55)
	label.outline_size = 14
	label.outline_modulate = Color(0.15, 0.05, 0.0, 0.9)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position = pos + Vector3(randf_range(-0.3, 0.3), 0.0, randf_range(-0.3, 0.3))
	add_child(label)
	damage_numbers.append({"node": label, "life": 0.95})

func _update_life(delta: float) -> void:
	# --- Ciclo dia/noite (~8 min o dia inteiro) ---
	day_time = fmod(day_time + delta * (24.0 / 480.0), 24.0)
	_life_env_timer -= delta
	var env_tick := _life_env_timer <= 0.0
	if env_tick:
		_life_env_timer = 0.1
	var daylight := clampf(sin((day_time - 6.0) / 12.0 * PI) * 1.6 + 0.18, 0.0, 1.0)
	if env_tick:
		var sun_angle := (day_time - 6.0) / 12.0 * PI  # nasce 6h, põe 18h
		var elevation := sin(sun_angle)
		var dusk := clampf(1.0 - absf(elevation) * 2.6, 0.0, 1.0)
		if sun_light != null:
			sun_light.rotation_degrees = Vector3(-maxf(rad_to_deg(sun_angle), -12.0), -38.0, 0.0)
			sun_light.light_energy = lerpf(0.58, 1.45, daylight) * (1.0 - weather_rain * 0.35)
			sun_light.light_color = Color(0.62, 0.74, 1.0).lerp(Color(1.0, 0.94, 0.84), daylight).lerp(Color(1.0, 0.52, 0.3), dusk * 0.75)
		if sky_material != null:
			sky_material.sky_top_color = Color(0.10, 0.16, 0.38).lerp(Color(0.16, 0.42, 0.92), daylight).lerp(Color(0.32, 0.3, 0.55), dusk * 0.45)
			sky_material.sky_horizon_color = Color(0.24, 0.32, 0.55).lerp(Color(0.72, 0.85, 1.0), daylight).lerp(Color(0.98, 0.55, 0.32), dusk * 0.7)
			sky_material.ground_horizon_color = sky_material.sky_horizon_color
			sky_material.sky_energy_multiplier = lerpf(0.85, 1.25, daylight)
		if world_env != null:
			world_env.ambient_light_energy = lerpf(1.12, 0.82, daylight)
			world_env.tonemap_exposure = lerpf(1.58, 1.08, daylight)
			world_env.fog_light_color = Color(0.20, 0.27, 0.48).lerp(Color(0.74, 0.84, 1.0), daylight)
			world_env.fog_density = 0.00026 + weather_rain * 0.0011 + (1.0 - daylight) * 0.00012
		if cloud_mat != null:
			cloud_mat.albedo_color = Color(0.55, 0.62, 0.85, 0.16).lerp(Color(1, 1, 1, 0.30), daylight).lerp(Color(1.0, 0.72, 0.58, 0.30), dusk * 0.6)
		for m in water_materials:
			(m as ShaderMaterial).set_shader_parameter("sky_reflect",
				Color(0.16, 0.24, 0.48).lerp(Color(0.45, 0.68, 0.95), daylight).lerp(Color(0.95, 0.55, 0.35), dusk * 0.55))
	# --- Clima: alterna limpo/chuva sozinho ---
	weather_timer -= delta
	if weather_timer <= 0.0 and force_weather == "":
		if weather_target > 0.5:
			weather_target = 0.0
			weather_timer = randf_range(100.0, 190.0)
		else:
			weather_target = 1.0
			weather_timer = randf_range(45.0, 85.0)
	weather_rain = move_toward(weather_rain, weather_target, delta * 0.14)
	if rain_particles != null and player != null:
		rain_particles.emitting = weather_rain > 0.08
		rain_particles.global_position = player.global_position + Vector3(0, 13.0, 0)
	# --- Fauna voando ---
	var t := Time.get_ticks_msec() * 0.001
	for w in wildlife:
		var node := w["node"] as Node3D
		if not is_instance_valid(node):
			continue
		if player != null:
			var wdist := player.global_position.distance_squared_to(w["center"])
			var wlimit := 110.0 if w["kind"] == "bird" else 55.0
			node.visible = wdist < wlimit * wlimit
			if not node.visible:
				continue
		var phase := float(w["phase"]) + t * float(w["speed"])
		var center: Vector3 = w["center"]
		var radius := float(w["radius"])
		var pos := center + Vector3(cos(phase) * radius, 0.0, sin(phase) * radius)
		if w["kind"] == "bird":
			pos.y = float(w["height"]) + sin(t * 0.9 + float(w["phase"])) * 1.1
		else:
			pos.y = height_at(pos.x, pos.z) + float(w["height"]) + sin(t * 3.4 + float(w["phase"]) * 3.0) * 0.28
		var ahead := center + Vector3(cos(phase + 0.08 * signf(float(w["speed"]))) * radius, 0.0,
			sin(phase + 0.08 * signf(float(w["speed"]))) * radius)
		ahead.y = pos.y
		node.global_position = pos
		if ahead.distance_squared_to(pos) > 0.001:
			node.look_at(ahead, Vector3.UP)
		# Bater de asas: balanço do corpo inteiro (modelo sem rig).
		var flap := sin(t * (13.0 if w["kind"] == "butterfly" else 7.0) + float(w["phase"]) * 5.0)
		node.rotation.z += flap * (0.38 if w["kind"] == "butterfly" else 0.16)
		node.position.y += absf(flap) * 0.05
	# --- Números de dano subindo ---
	for i in range(damage_numbers.size() - 1, -1, -1):
		var d: Dictionary = damage_numbers[i]
		d["life"] = float(d["life"]) - delta
		var node := d["node"] as Label3D
		if float(d["life"]) <= 0.0 or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			damage_numbers.remove_at(i)
			continue
		node.position.y += delta * 1.35
		node.modulate.a = clampf(float(d["life"]) / 0.45, 0.0, 1.0)
		damage_numbers[i] = d
	# --- Vida/mana regenerando e barras ---
	hp_value = minf(hp_value + delta * 1.1, 100.0)
	mp_value = minf(mp_value + delta * 3.2, 100.0)
	if env_tick and hp_bar != null:
		hp_bar.value = hp_value
	if env_tick and mp_bar != null:
		mp_bar.value = mp_value
	# --- Passos: poeira + som ---
	if player != null and dust_particles != null:
		var moving := move_speed_now > 1.2 and player.is_on_floor() and not swimming
		dust_particles.emitting = moving
		dust_particles.global_position = player.global_position + Vector3(0, 0.12, 0)
		step_timer -= delta * clampf(move_speed_now / 5.2, 0.0, 1.8)
		if moving and step_timer <= 0.0:
			step_timer = 0.42
			if not audio_steps.is_empty():
				step_alt = not step_alt
				var ap := audio_steps[1 if step_alt and audio_steps.size() > 1 else 0] as AudioStreamPlayer
				ap.pitch_scale = randf_range(0.92, 1.08)
				ap.play()
	# --- Volumes da natureza ---
	if env_tick and audio_birds != null:
		audio_birds.volume_db = lerpf(-34.0, -17.0, daylight) - weather_rain * 9.0 + lerpf(-24.0, 0.0, cfg_vol_ambiente)
	if env_tick and audio_river != null and player != null:
		var rd := absf(player.global_position.x - river_x(player.global_position.z))
		audio_river.volume_db = clampf(-8.0 - rd * 0.55, -34.0, -9.0) + lerpf(-24.0, 0.0, cfg_vol_ambiente)
	if env_tick and audio_rain != null:
		audio_rain.volume_db = lerpf(-60.0, -15.0, weather_rain) + lerpf(-24.0, 0.0, cfg_vol_ambiente)

# ================= Expansão do mundo (continentes / chunks) =================
# Mundo em chunks estilo Minecraft: terreno/vegetação carregam em pedaços
# de 64 m ao redor do jogador e descarregam longe. Distância generosa
# (Baixa ~448 m, Média ~576 m, Alta ~704 m de raio de chunks), detalhes
# presentes em toda qualidade. Vale do Véu é a região inicial; a leste,
# pela estrada, fica Lume do Porto, 1ª cidade do Continente Normal.
# Continentes de 30 km separados por 3 km+ de oceano entram em fases:
# o sistema de chunks + barco já é a base dessa travessia.
const CHUNK_SIZE := 64.0
const CITY_CENTER := Vector3(336.0, 0.0, 28.0)
const CITY_NAME := "Lume do Porto"
var chunks: Dictionary = {}  # "cx,cz" -> Node3D
var chunk_queue: Array = []
var chunk_timer := 0.0
var expansion_built := false
var npcs: Array = []  # dados de 100 NPCs únicos da cidade
var npc_pool: Array = []  # nós ativos (pool por proximidade)
var npc_timer := 0.0
var npc_flip := false
var npc_active: Array = []  # indices com corpo em cena
var mobs: Array = []
var mob_scene_cache: Dictionary = {}
var horse_node: Node3D
var horse_pos := Vector3(40.0, 0.0, 64.0)
var horse_yaw := 0.6
var mounted := ""  # "", "horse", "boat"
var boat_node: Node3D
var boat_pos := Vector3(18.0, 0.0, 138.0)
var boat_yaw := 0.0
var boat_speed := 0.0
var items: Array = []
var inventory := {"moedas": 0, "pocoes": 0, "macas": 0, "cristais": 0, "madeira": 0, "ferro": 0, "couro": 0, "erva": 0}
var talk_button: Button
var mount_button: Button
var dialogue_panel: PanelContainer
var dialogue_label: Label
var inventory_label: Label
var nearest_npc: Dictionary = {}
var mat_cache: Dictionary = {}

func _mat(color: Color, rough := 0.85, emission := 0.0) -> StandardMaterial3D:
	var key := str(color) + str(rough) + str(emission)
	if mat_cache.has(key):
		return mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	mat_cache[key] = m
	return m

## Altura do mundo expandido (fora do vale). Dentro/na borda do vale,
## mistura com height_at para não criar degrau no mapa aprovado.
func world_height_at(x: float, z: float) -> float:
	if absf(x) <= 180.0 and absf(z) <= 180.0:
		return height_at(x, z)
	var h := 2.6 + noise_a.get_noise_2d(x * 0.7, z * 0.7) * 2.6 + noise_b.get_noise_2d(x, z) * 0.6
	# Montanhas ao norte e longe a oeste (continente da floresta).
	h += _smoothstep(-240.0, -620.0, z) * (14.0 + pow(1.0 - absf(noise_c.get_noise_2d(x * 0.5, z * 0.5)), 3.0) * 30.0)
	h += _smoothstep(-420.0, -760.0, x) * 14.0
	# Deserto longe a leste: dunas suaves.
	if x > 620.0:
		h = lerpf(h, 3.2 + sin(x * 0.045 + z * 0.02) * 2.4 + noise_b.get_noise_2d(x, z) * 1.2, _smoothstep(620.0, 760.0, x))
	# Oceano ao sul e a leste da cidade (porto).
	h = lerpf(h, -2.6, _smoothstep(150.0, 210.0, z))
	h = lerpf(h, -2.6, _smoothstep(452.0, 520.0, x) * (1.0 - _smoothstep(60.0, 150.0, -z)))
	# Platô da cidade.
	var city_d := Vector2(x - CITY_CENTER.x, z - CITY_CENTER.z).length()
	h = lerpf(3.0, h, _smoothstep(96.0, 150.0, city_d))
	# Estrada do vale até a cidade (corredor transitável).
	if x > 100.0 and x < 262.0:
		var road_d := absf(z - (58.0 - (x - 100.0) * 0.16))
		h = lerpf(2.85, h, _smoothstep(5.0, 16.0, road_d))
	# Mistura na borda do vale.
	var edge := maxf(absf(x), absf(z))
	if edge < 235.0:
		h = lerpf(height_at(clampf(x, -180.0, 180.0), clampf(z, -180.0, 180.0)), h, _smoothstep(180.0, 235.0, edge))
	return h

func ground_height_at(x: float, z: float) -> float:
	return height_at(x, z) if absf(x) <= 180.0 and absf(z) <= 180.0 else world_height_at(x, z)

func _chunk_radius() -> int:
	return [5, 7, 9][quality]  # Baixa 320 m de chunks: longe o bastante, sem fritar o Redmi

var far_terrain: MeshInstance3D
var far_terrain_center := Vector2(1e9, 1e9)
var fountain_ripples: Array = []

## Terreno distante grosseiro e contínuo (build 178): 1 draw call,
## ~4,6 mil triângulos, cobre o horizonte inteiro ao redor do jogador
## para o chão nunca sumir longe enquanto a cidade continua visível.
## Fica 0,35 m abaixo do terreno detalhado (sem briga de desenho).
func _update_far_terrain() -> void:
	if player == null or terrain_material == null:
		return
	var pc := Vector2(snappedf(player.global_position.x, 64.0), snappedf(player.global_position.z, 64.0))
	if far_terrain != null and pc.distance_to(far_terrain_center) < 96.0:
		return
	far_terrain_center = pc
	var seg := 48
	var span := 2600.0
	var step := span / float(seg)
	var verts := PackedVector3Array(); var normals := PackedVector3Array()
	var colors := PackedColorArray(); var uvs := PackedVector2Array(); var idx := PackedInt32Array()
	var hs: Array[float] = []; hs.resize((seg + 1) * (seg + 1))
	for iz in seg + 1:
		for ix in seg + 1:
			var x := pc.x - span * 0.5 + ix * step
			var z := pc.y - span * 0.5 + iz * step
			var dc := Vector2(x - pc.x, z - pc.y).length()
			var drop := lerpf(3.4, 0.35, _smoothstep(190.0, 430.0, dc))
			hs[iz * (seg + 1) + ix] = world_height_at(x, z) - drop
	for iz in seg + 1:
		for ix in seg + 1:
			var x := pc.x - span * 0.5 + ix * step
			var z := pc.y - span * 0.5 + iz * step
			var h := hs[iz * (seg + 1) + ix]
			var hx := hs[iz * (seg + 1) + mini(ix + 1, seg)] - hs[iz * (seg + 1) + maxi(ix - 1, 0)]
			var hz := hs[mini(iz + 1, seg) * (seg + 1) + ix] - hs[maxi(iz - 1, 0) * (seg + 1) + ix]
			verts.append(Vector3(x, h, z))
			normals.append(Vector3(-hx / (2.0 * step), 1.0, -hz / (2.0 * step)).normalized())
			var sand := 1.0 if h < 0.45 or x > 640.0 else 0.0
			var path := 0.0
			if x > 100.0 and x < 262.0 and absf(z - (58.0 - (x - 100.0) * 0.16)) < 4.5:
				path = 1.0
			colors.append(Color(path, sand, 0.0, 1.0))
			uvs.append(Vector2(x, z) * 0.05)
	for iz in seg:
		for ix in seg:
			var a := iz * (seg + 1) + ix
			idx.append_array([a, a + seg + 1, a + 1, a + 1, a + seg + 1, a + seg + 2])
	var arrays: Array = []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts; arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors; arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if far_terrain == null:
		far_terrain = MeshInstance3D.new()
		far_terrain.name = "TerrenoDistante"
		far_terrain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(far_terrain)
	far_terrain.mesh = mesh
	far_terrain.material_override = terrain_material
	far_terrain.custom_aabb = AABB(Vector3(pc.x - span * 0.5, -30, pc.y - span * 0.5), Vector3(span, 160, span))

func _update_chunks(delta: float) -> void:
	if player == null or not expansion_built:
		return
	_update_far_terrain()
	chunk_timer -= delta
	if chunk_timer <= 0.0:
		chunk_timer = 0.35
		var pc := Vector2i(floori(player.global_position.x / CHUNK_SIZE), floori(player.global_position.z / CHUNK_SIZE))
		var r := _chunk_radius()
		var wanted: Dictionary = {}
		for cz in range(pc.y - r, pc.y + r + 1):
			for cx in range(pc.x - r, pc.x + r + 1):
				if Vector2(cx - pc.x, cz - pc.y).length() > float(r) + 0.4:
					continue
				var key := str(cx) + "," + str(cz)
				# Só pula chunk TOTALMENTE dentro do vale (build 178: o
				# teste antigo pelo centro pulava chunk da borda e abria
				# faixa sem chão entre o vale e a cidade).
				if cx * CHUNK_SIZE >= -180.0 and (cx + 1) * CHUNK_SIZE <= 180.0 \
						and cz * CHUNK_SIZE >= -180.0 and (cz + 1) * CHUNK_SIZE <= 180.0:
					continue
				wanted[key] = Vector2i(cx, cz)
		for key in chunks.keys():
			if not wanted.has(key):
				(chunks[key] as Node3D).queue_free()
				chunks.erase(key)
		chunk_queue.clear()
		for key in wanted.keys():
			if not chunks.has(key):
				chunk_queue.append(wanted[key])
		chunk_queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return Vector2(a - pc).length_squared() < Vector2(b - pc).length_squared())
	# Constrói chunks com orçamento de tempo por frame: rápido o
	# bastante p/ não cair em buraco, sem travar o frame inteiro.
	var budget_start := Time.get_ticks_usec()
	while not chunk_queue.is_empty():
		var c: Vector2i = chunk_queue.pop_front()
		_build_chunk(c.x, c.y)
		if Time.get_ticks_usec() - budget_start > 3500:  # frame estavel: sem travadinha de chunk
			break

func _build_chunk(cx: int, cz: int) -> void:
	var key := str(cx) + "," + str(cz)
	if chunks.has(key):
		return
	var root := Node3D.new()
	root.name = "Chunk_" + key
	add_child(root)
	chunks[key] = root
	var seg := 16
	var step := CHUNK_SIZE / float(seg)
	var x0 := cx * CHUNK_SIZE
	var z0 := cz * CHUNK_SIZE
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var heights: Array[float] = []
	heights.resize((seg + 1) * (seg + 1))
	for iz in seg + 1:
		for ix in seg + 1:
			var x := x0 + ix * step
			var z := z0 + iz * step
			heights[iz * (seg + 1) + ix] = world_height_at(x, z)
	for iz in seg + 1:
		for ix in seg + 1:
			var x := x0 + ix * step
			var z := z0 + iz * step
			var h := heights[iz * (seg + 1) + ix]
			# Normal da própria grade de alturas (fiscal: antes eram
			# 4 chamadas extras de height_at por vértice do chunk).
			var hx := heights[iz * (seg + 1) + mini(ix + 1, seg)] - heights[iz * (seg + 1) + maxi(ix - 1, 0)]
			var hz := heights[mini(iz + 1, seg) * (seg + 1) + ix] - heights[maxi(iz - 1, 0) * (seg + 1) + ix]
			verts.append(Vector3(x, h, z))
			normals.append(Vector3(-hx / (2.0 * step), 1.0, -hz / (2.0 * step)).normalized())
			var sand := 0.0
			if h < 0.8 or x > 640.0:
				sand = 1.0
			var path := 0.0
			if x > 100.0 and x < 262.0 and absf(z - (58.0 - (x - 100.0) * 0.16)) < 3.4:
				path = 1.0
			var city_d := Vector2(x - CITY_CENTER.x, z - CITY_CENTER.z).length()
			if city_d < 112.0 and (absf(fmod(x - CITY_CENTER.x + 204.0, 34.0) - 17.0) < 3.6 or absf(fmod(z - CITY_CENTER.z + 204.0, 34.0) - 17.0) < 3.6):
				path = 0.9
			colors.append(Color(path, sand, 0.0, 1.0))
			uvs.append(Vector2(x, z) * 0.05)
	for iz in seg:
		for ix in seg:
			var a := iz * (seg + 1) + ix
			indices.append_array([a, a + seg + 1, a + 1, a + 1, a + seg + 1, a + seg + 2])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = terrain_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var body := StaticBody3D.new()
	body.collision_layer = LAYER_WORLD
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var hm := HeightMapShape3D.new()
	hm.map_width = seg + 1
	hm.map_depth = seg + 1
	var map_data := PackedFloat32Array()
	map_data.resize(heights.size())
	for i in heights.size():
		map_data[i] = heights[i]
	hm.map_data = map_data
	shape.shape = hm
	shape.scale = Vector3(step, 1.0, step)
	shape.position = Vector3(x0 + CHUNK_SIZE * 0.5, 0, z0 + CHUNK_SIZE * 0.5)
	body.add_child(shape)
	root.add_child(body)
	_scatter_chunk_vegetation(root, cx, cz)

func _scatter_chunk_vegetation(root: Node3D, cx: int, cz: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90000 + cx * 131 + cz * 17
	var center := Vector2((cx + 0.5) * CHUNK_SIZE, (cz + 0.5) * CHUNK_SIZE)
	var city_d := (center - Vector2(CITY_CENTER.x, CITY_CENTER.z)).length()
	var desert := center.x > 640.0
	var ocean := center.y > 190.0 or center.x > 500.0
	var count := 0 if ocean else (4 if desert else (7 if city_d < 110.0 else 30))
	if count == 0:
		return
	var transforms: Array[Transform3D] = []
	var tries := 0
	while transforms.size() < count and tries < count * 6:
		tries += 1
		var x := cx * CHUNK_SIZE + rng.randf_range(3.0, CHUNK_SIZE - 3.0)
		var z := cz * CHUNK_SIZE + rng.randf_range(3.0, CHUNK_SIZE - 3.0)
		var h := world_height_at(x, z)
		if h < 0.7 or h > 16.0:
			continue
		if Vector2(x - CITY_CENTER.x, z - CITY_CENTER.z).length() < 82.0:
			continue
		if x > 100.0 and x < 262.0 and absf(z - (58.0 - (x - 100.0) * 0.16)) < 6.0:
			continue
		var s := rng.randf_range(0.8, 1.35)
		transforms.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * s), Vector3(x, h - 0.25, z)))
	if transforms.is_empty():
		return
	var files := ["tree_a.glb", "tree_b.glb", "pine.glb"] if not desert else ["twisted_tree.glb"]
	var file_name: String = files[absi(cx * 3 + cz) % files.size()]
	var surfaces := _cached_surfaces(file_name)
	if surfaces.is_empty():
		return
	var aabb := AABB()
	var first_a := true
	for surf0 in surfaces:
		var sa: AABB = surf0["transform"] * (surf0["mesh"] as Mesh).get_aabb()
		aabb = sa if first_a else aabb.merge(sa)
		first_a = false
	var target_h := 9.5 if file_name != "pine.glb" else 12.0
	var base_scale := target_h / maxf(aabb.size.y, 0.01)
	for surf_idx in surfaces.size():
		var surf: Dictionary = surfaces[surf_idx]
		var src_mesh: Mesh = surf["mesh"]
		var simple := _cached_simple(file_name, surf_idx, src_mesh)
		for variant in [[src_mesh, 0.0, 46.0], [simple, 43.0, 330.0]]:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = variant[0]
			mm.instance_count = transforms.size()
			var bounds := AABB()
			var first_b := true
			for i in transforms.size():
				var t := transforms[i]
				var local := Transform3D(Basis.from_scale(Vector3.ONE * base_scale), Vector3(-aabb.get_center().x * base_scale, -aabb.position.y * base_scale, -aabb.get_center().z * base_scale))
				var xf2: Transform3D = t * local * surf["transform"]
				mm.set_instance_transform(i, xf2)
				var inst_aabb: AABB = xf2 * (variant[0] as Mesh).get_aabb()
				bounds = inst_aabb if first_b else bounds.merge(inst_aabb)
				first_b = false
			mm.custom_aabb = bounds
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.custom_aabb = bounds
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_begin = float(variant[1])
			mmi.visibility_range_end = float(variant[2])
			root.add_child(mmi)
	# Troncos sólidos só nos chunks perto do jogador (colisão barata).
	if player != null and Vector2(player.global_position.x, player.global_position.z).distance_to(center) < 150.0:
		for t in transforms:
			_add_static_cylinder(root, t.origin + Vector3(0, 2.2, 0), 0.42, 4.4)

# ---------- Casas coloridas, variadas e detalhadas ----------
# Peças de todas as casas são fundidas por material (SurfaceTool): a cidade
# ganha centenas de detalhes sem virar centenas de draw calls no Redmi A5.
# Detalhe continua em qualquer qualidade; o preset fraco só baixa
# resolução/sombra, nunca some com cor, janela, varanda ou floreira.
const HOUSE_PALETTES := [
	[Color(0.98, 0.90, 0.74), Color(0.72, 0.25, 0.16), Color(0.10, 0.45, 0.48), Color(0.55, 0.20, 0.14)],
	[Color(0.99, 0.78, 0.62), Color(0.78, 0.36, 0.20), Color(0.16, 0.36, 0.68), Color(0.20, 0.30, 0.58)],
	[Color(0.78, 0.92, 0.80), Color(0.36, 0.24, 0.16), Color(0.85, 0.45, 0.20), Color(0.62, 0.28, 0.16)],
	[Color(0.86, 0.80, 0.98), Color(0.42, 0.26, 0.62), Color(0.98, 0.78, 0.30), Color(0.48, 0.30, 0.70)],
	[Color(0.99, 0.88, 0.52), Color(0.12, 0.48, 0.52), Color(0.78, 0.30, 0.22), Color(0.14, 0.42, 0.46)],
	[Color(0.99, 0.76, 0.82), Color(0.62, 0.24, 0.38), Color(0.30, 0.62, 0.55), Color(0.55, 0.22, 0.36)],
	[Color(0.72, 0.86, 0.99), Color(0.18, 0.34, 0.72), Color(0.98, 0.62, 0.24), Color(0.20, 0.38, 0.66)],
	[Color(0.99, 0.70, 0.54), Color(0.55, 0.30, 0.18), Color(0.18, 0.55, 0.45), Color(0.66, 0.30, 0.20)],
	[Color(0.82, 0.90, 0.68), Color(0.30, 0.48, 0.28), Color(0.80, 0.42, 0.20), Color(0.38, 0.52, 0.30)],
	[Color(0.66, 0.92, 0.90), Color(0.14, 0.42, 0.58), Color(0.95, 0.55, 0.25), Color(0.16, 0.48, 0.52)],
	[Color(0.97, 0.84, 0.68), Color(0.30, 0.55, 0.38), Color(0.72, 0.28, 0.42), Color(0.34, 0.50, 0.34)],
	[Color(0.92, 0.72, 0.95), Color(0.50, 0.30, 0.55), Color(0.25, 0.65, 0.70), Color(0.58, 0.34, 0.62)],
	[Color(0.99, 0.94, 0.84), Color(0.20, 0.52, 0.62), Color(0.85, 0.38, 0.24), Color(0.22, 0.46, 0.56)],
	[Color(0.88, 0.68, 0.52), Color(0.48, 0.22, 0.16), Color(0.30, 0.58, 0.42), Color(0.52, 0.26, 0.18)],
	[Color(0.76, 0.84, 0.99), Color(0.62, 0.34, 0.20), Color(0.95, 0.75, 0.28), Color(0.66, 0.38, 0.22)],
	[Color(0.99, 0.82, 0.58), Color(0.24, 0.44, 0.34), Color(0.68, 0.30, 0.55), Color(0.28, 0.48, 0.38)],
]
var house_palette_cursor := 0

func _queue_mesh(store: Dictionary, mat: Material, mesh: Mesh, xform: Transform3D) -> void:
	if not store.has(mat):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		store[mat] = st
	(store[mat] as SurfaceTool).append_from(mesh, 0, xform)

func _queue_box(store: Dictionary, mat: Material, base: Transform3D, pos: Vector3, size: Vector3, rot := Vector3.ZERO) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_queue_mesh(store, mat, mesh, base * Transform3D(Basis.from_euler(rot), pos))

func _queue_cylinder(store: Dictionary, mat: Material, base: Transform3D, pos: Vector3, radius: float, height: float, segments := 14, top_radius := -1.0, rot := Vector3.ZERO) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius if top_radius < 0.0 else top_radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	_queue_mesh(store, mat, mesh, base * Transform3D(Basis.from_euler(rot), pos))

func _queue_sphere(store: Dictionary, mat: Material, base: Transform3D, pos: Vector3, radius: float, squash := 1.0) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 8
	var xf := base * Transform3D(Basis.from_scale(Vector3(1.0, squash, 1.0)), pos)
	_queue_mesh(store, mat, mesh, xf)

func _queue_prism(store: Dictionary, mat: Material, base: Transform3D, pos: Vector3, size: Vector3, rot := Vector3.ZERO) -> void:
	var mesh := PrismMesh.new()
	mesh.size = size
	_queue_mesh(store, mat, mesh, base * Transform3D(Basis.from_euler(rot), pos))

func _flush_parts(parent: Node3D, store: Dictionary, prefix: String) -> int:
	var count := 0
	for mat in store:
		var mi := MeshInstance3D.new()
		mi.name = prefix + "_" + str(count)
		mi.mesh = (store[mat] as SurfaceTool).commit()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		parent.add_child(mi)
		count += 1
	return count

func _house_window(store: Dictionary, base: Transform3D, center: Vector3, rot_y: float, trim: Material, shutter: Material, flower: Color, rng: RandomNumberGenerator, with_flowers: bool) -> void:
	var frame := base * Transform3D(Basis(Vector3.UP, rot_y), center)
	var glass := _mat(Color(0.55, 0.78, 0.95), 0.18, 0.35)
	var warm := _mat(Color(1.0, 0.80, 0.42), 0.3, 0.75)
	_queue_box(store, trim, frame, Vector3(0, 0, 0.02), Vector3(1.06, 1.34, 0.14))
	_queue_box(store, warm if rng.randf() < 0.45 else glass, frame, Vector3(0, 0, 0.08), Vector3(0.88, 1.16, 0.10))
	_queue_box(store, trim, frame, Vector3(0, 0, 0.15), Vector3(0.09, 1.16, 0.06))
	_queue_box(store, trim, frame, Vector3(0, 0, 0.15), Vector3(0.88, 0.09, 0.06))
	_queue_box(store, trim, frame, Vector3(0, -0.74, 0.12), Vector3(1.24, 0.14, 0.30))
	# Venezianas coloridas abertas, com ripas.
	for side in [-1.0, 1.0]:
		var sx: float = float(side) * 0.78
		_queue_box(store, shutter, frame, Vector3(sx, 0, 0.10), Vector3(0.42, 1.28, 0.07), Vector3(0, side * 0.22, 0))
		for r in 4:
			_queue_box(store, shutter, frame, Vector3(sx, -0.45 + r * 0.3, 0.16), Vector3(0.36, 0.07, 0.04), Vector3(0, side * 0.22, 0))
	if with_flowers:
		_queue_box(store, _mat(Color(0.42, 0.28, 0.17), 0.9), frame, Vector3(0, -0.92, 0.24), Vector3(1.05, 0.24, 0.34))
		for i in 6:
			var fx := -0.42 + i * 0.17
			_queue_sphere(store, _mat(Color(0.24, 0.55, 0.28), 0.95), frame, Vector3(fx, -0.76, 0.26), 0.11, 0.75)
			_queue_sphere(store, _mat(flower, 0.65), frame, Vector3(fx + 0.05, -0.68, 0.32), 0.075, 0.8)

## Constrói uma casa detalhada e única na origem local (frente = +Z).
## Retorna a altura total. Colisão é responsabilidade do chamador.
func _build_house_detailed(store: Dictionary, rng: RandomNumberGenerator, origin: Vector3, rot_y: float, w: float, d: float, floors: int, is_shop: bool) -> float:
	house_palette_cursor += 1
	var pal: Array = HOUSE_PALETTES[(house_palette_cursor * 7 + rng.randi_range(0, 5)) % HOUSE_PALETTES.size()]
	var wall_col: Color = pal[0]
	var roof_col: Color = pal[1]
	var trim_col: Color = pal[2]
	var door_col: Color = pal[3]
	var wall := _mat(wall_col, 0.92)
	var wall_upper := _mat(wall_col.lightened(0.10) if rng.randf() < 0.5 else wall_col.darkened(0.07), 0.92)
	var roof := _mat(roof_col, 0.72)
	var roof_dark := _mat(roof_col.darkened(0.22), 0.78)
	var trim := _mat(trim_col, 0.82)
	var door_mat := _mat(door_col, 0.8)
	var wood := _mat(Color(0.45, 0.30, 0.18), 0.9)
	var wood_dark := _mat(Color(0.34, 0.22, 0.13), 0.92)
	var cream := _mat(Color(0.99, 0.96, 0.88), 0.88)
	var gold := _mat(Color(0.95, 0.72, 0.25), 0.35, 0.25)
	var flower_cols := [Color(0.95, 0.30, 0.38), Color(0.98, 0.72, 0.22), Color(0.75, 0.42, 0.95), Color(0.98, 0.55, 0.72), Color(0.45, 0.75, 0.98)]
	var flower: Color = flower_cols[rng.randi_range(0, flower_cols.size() - 1)]
	var base := Transform3D(Basis(Vector3.UP, rot_y), origin)
	var floor_h := 3.25
	var hh := floor_h * floors
	var style := rng.randi_range(0, 4)
	# Fundação de pedra texturizada + degrau de entrada.
	_queue_box(store, stone_material, base, Vector3(0, 0.32, 0), Vector3(w + 0.45, 0.65, d + 0.45))
	_queue_box(store, stone_material, base, Vector3(0, 0.16, d * 0.5 + 0.55), Vector3(1.9, 0.32, 0.9))
	# Corpo: térreo e andares com leve avanço/recuo (variação de formato).
	_queue_box(store, wall, base, Vector3(0, floor_h * 0.5 + 0.35, 0), Vector3(w, floor_h, d))
	for f in range(1, floors):
		var inset := rng.randf_range(-0.22, 0.30)
		_queue_box(store, wall_upper, base, Vector3(0, 0.35 + floor_h * f + floor_h * 0.5, 0), Vector3(w + inset, floor_h, d + inset * 0.7))
		_queue_box(store, trim, base, Vector3(0, 0.35 + floor_h * f, 0), Vector3(w + 0.28, 0.24, d + 0.28))
	# Cantos de pedra/madeira e vigas enxaimel frente, fundo e laterais.
	for cx in [-w * 0.5, w * 0.5]:
		for cz in [-d * 0.5, d * 0.5]:
			_queue_box(store, wood_dark, base, Vector3(cx, hh * 0.5 + 0.3, cz), Vector3(0.30, hh, 0.30))
	for f in floors:
		var y0 := 0.35 + floor_h * f
		for zside in [-1.0, 1.0]:
			_queue_box(store, wood, base, Vector3(0, y0 + 0.18, zside * (d * 0.5 + 0.04)), Vector3(w, 0.20, 0.10))
			_queue_box(store, wood, base, Vector3(0, y0 + floor_h - 0.18, zside * (d * 0.5 + 0.04)), Vector3(w, 0.20, 0.10))
			for vx in [-w * 0.32, 0.0, w * 0.32]:
				_queue_box(store, wood, base, Vector3(vx, y0 + floor_h * 0.5, zside * (d * 0.5 + 0.04)), Vector3(0.18, floor_h - 0.3, 0.10))
			# Diagonais enxaimel alternadas.
			var diag_rot := 0.62 if (f + (1 if zside > 0.0 else 0)) % 2 == 0 else -0.62
			_queue_box(store, wood, base, Vector3(-w * 0.16, y0 + floor_h * 0.5, zside * (d * 0.5 + 0.05)), Vector3(0.16, floor_h * 0.92, 0.09), Vector3(0, 0, diag_rot))
			_queue_box(store, wood, base, Vector3(w * 0.16, y0 + floor_h * 0.5, zside * (d * 0.5 + 0.05)), Vector3(0.16, floor_h * 0.92, 0.09), Vector3(0, 0, -diag_rot))
	# Porta detalhada: moldura, painéis, maçaneta, luminária ao lado.
	var door_x := rng.randf_range(-w * 0.22, w * 0.22)
	_queue_box(store, cream, base, Vector3(door_x, 1.62, d * 0.5 + 0.05), Vector3(1.42, 2.85, 0.16))
	_queue_box(store, door_mat, base, Vector3(door_x, 1.58, d * 0.5 + 0.12), Vector3(1.16, 2.62, 0.14))
	_queue_box(store, door_mat, base, Vector3(door_x, 2.18, d * 0.5 + 0.20), Vector3(0.82, 0.92, 0.06))
	_queue_box(store, door_mat, base, Vector3(door_x, 1.02, d * 0.5 + 0.20), Vector3(0.82, 1.05, 0.06))
	_queue_sphere(store, gold, base, Vector3(door_x + 0.42, 1.55, d * 0.5 + 0.28), 0.09)
	_queue_box(store, wood_dark, base, Vector3(door_x + 0.95, 2.55, d * 0.5 + 0.22), Vector3(0.12, 0.5, 0.12))
	_queue_sphere(store, _mat(Color(1.0, 0.78, 0.38), 0.3, 1.5), base, Vector3(door_x + 0.95, 2.28, d * 0.5 + 0.30), 0.17)
	# Janelas em todos os andares e lados (frente completa, fundo/laterais variadas).
	for f in floors:
		var wy := 0.35 + floor_h * f + 1.95
		var front_xs := [-w * 0.32, w * 0.32]
		if f > 0:
			front_xs.append(0.0)
		for wx in front_xs:
			if f == 0 and absf(wx - door_x) < 1.25:
				continue
			_house_window(store, base, Vector3(wx, wy, d * 0.5 + 0.03), 0.0, cream, trim, flower, rng, rng.randf() < 0.75)
		for wx in [-w * 0.3, w * 0.3]:
			_house_window(store, base, Vector3(wx, wy, -d * 0.5 - 0.03), PI, cream, trim, flower, rng, rng.randf() < 0.4)
		for side in [-1.0, 1.0]:
			if rng.randf() < 0.82:
				_house_window(store, base, Vector3(side * (w * 0.5 + 0.03), wy, rng.randf_range(-d * 0.22, d * 0.22)), side * PI * 0.5, cream, trim, flower, rng, rng.randf() < 0.45)
	# Varanda no andar de cima em parte das casas.
	if floors > 1 and rng.randf() < 0.62:
		var by := 0.35 + floor_h + 0.08
		_queue_box(store, wood, base, Vector3(0, by, d * 0.5 + 0.72), Vector3(w * 0.72, 0.18, 1.45))
		for px in [-w * 0.34, w * 0.34]:
			_queue_cylinder(store, wood_dark, base, Vector3(px, by - 1.55, d * 0.5 + 1.32), 0.11, 3.1, 10)
		_queue_box(store, trim, base, Vector3(0, by + 0.92, d * 0.5 + 1.40), Vector3(w * 0.72, 0.12, 0.12))
		var balusters := int(w * 2.2)
		for i in balusters + 1:
			var bx := lerpf(-w * 0.35, w * 0.35, float(i) / float(maxi(balusters, 1)))
			_queue_box(store, trim, base, Vector3(bx, by + 0.48, d * 0.5 + 1.40), Vector3(0.09, 0.82, 0.09))
		for i in 5:
			var fx := lerpf(-w * 0.28, w * 0.28, float(i) / 4.0)
			_queue_sphere(store, _mat(Color(0.26, 0.56, 0.30), 0.95), base, Vector3(fx, by + 0.28, d * 0.5 + 1.28), 0.16, 0.8)
			_queue_sphere(store, _mat(flower, 0.65), base, Vector3(fx + 0.08, by + 0.42, d * 0.5 + 1.34), 0.10, 0.85)
	# Toldo listrado de loja / alpendre de casa.
	if is_shop or rng.randf() < 0.45:
		var awn_w := w * (0.82 if is_shop else 0.46)
		var awn_x := 0.0 if is_shop else door_x
		for i in 7:
			var stripe_mat := trim if i % 2 == 0 else cream
			var sx := awn_x + lerpf(-awn_w * 0.5, awn_w * 0.5, (float(i) + 0.5) / 7.0)
			_queue_box(store, stripe_mat, base, Vector3(sx, 3.18, d * 0.5 + 0.85), Vector3(awn_w / 7.0 + 0.03, 0.10, 1.85), Vector3(0.30, 0, 0))
		for px in [-awn_w * 0.48, awn_w * 0.48]:
			_queue_cylinder(store, wood_dark, base, Vector3(awn_x + px, 1.45, d * 0.5 + 1.55), 0.09, 2.9, 10)
	if is_shop:
		# Vitrine larga + placa pendurada (o nome vai em Label3D no chamador).
		_queue_box(store, cream, base, Vector3(-w * 0.27, 1.55, d * 0.5 + 0.06), Vector3(w * 0.36, 2.15, 0.16))
		_queue_box(store, _mat(Color(0.62, 0.85, 0.98), 0.16, 0.4), base, Vector3(-w * 0.27, 1.55, d * 0.5 + 0.14), Vector3(w * 0.32, 1.95, 0.10))
		_queue_cylinder(store, wood_dark, base, Vector3(w * 0.42, 3.55, d * 0.5 + 0.75), 0.07, 1.5, 8, -1.0, Vector3(PI * 0.5, 0, 0))
		_queue_box(store, wood, base, Vector3(w * 0.42, 2.95, d * 0.5 + 1.35), Vector3(1.25, 0.85, 0.10))
		_queue_box(store, trim, base, Vector3(w * 0.42, 2.95, d * 0.5 + 1.42), Vector3(1.05, 0.65, 0.06))
	# Telhado variado: duas águas, mansarda, plano com platibanda ou torre.
	var roof_y := 0.35 + hh
	var roof_h := rng.randf_range(2.1, 3.4)
	if style == 2:
		_queue_box(store, roof, base, Vector3(0, roof_y + 0.22, 0), Vector3(w + 0.7, 0.45, d + 0.7))
		_queue_box(store, trim, base, Vector3(0, roof_y + 0.58, d * 0.5 + 0.28), Vector3(w + 0.7, 0.35, 0.18))
		_queue_box(store, trim, base, Vector3(0, roof_y + 0.58, -d * 0.5 - 0.28), Vector3(w + 0.7, 0.35, 0.18))
		_queue_box(store, wall_upper, base, Vector3(-w * 0.22, roof_y + 1.05, -d * 0.12), Vector3(w * 0.42, 1.25, d * 0.45))
		_queue_prism(store, roof_dark, base, Vector3(-w * 0.22, roof_y + 2.05, -d * 0.12), Vector3(w * 0.52, 0.85, d * 0.55))
		roof_h = 2.5
	else:
		_queue_prism(store, roof, base, Vector3(0, roof_y + roof_h * 0.5, 0), Vector3(w + 1.15, roof_h, d + 1.15))
		if style == 1:
			_queue_prism(store, roof_dark, base, Vector3(0, roof_y + roof_h + 0.42, 0), Vector3(w * 0.58, 0.95, d + 0.75))
			roof_h += 0.9
		# Cumeeira, beirais e fileiras de telha nas duas águas.
		_queue_cylinder(store, roof_dark, base, Vector3(0, roof_y + roof_h + 0.05, 0), 0.17, d + 1.25, 10, -1.0, Vector3(PI * 0.5, 0, 0))
		for side in [-1.0, 1.0]:
			_queue_box(store, trim, base, Vector3(side * (w * 0.5 + 0.55), roof_y + 0.10, 0), Vector3(0.20, 0.28, d + 1.2))
			for r in 4:
				var t := 0.18 + r * 0.22
				_queue_box(store, roof_dark, base, Vector3(side * (w * 0.5 + 0.55) * (1.0 - t), roof_y + roof_h * t + 0.06, 0), Vector3(0.34, 0.10, d + 1.05), Vector3(0, 0, side * atan2(roof_h, w * 0.5)))
		# Águas-furtadas (janelinhas no telhado).
		if style in [0, 3] and rng.randf() < 0.75:
			for dx in [-w * 0.27, w * 0.27]:
				_queue_box(store, wall, base, Vector3(dx, roof_y + roof_h * 0.42, d * 0.30), Vector3(1.05, 1.25, 1.15))
				_queue_prism(store, roof_dark, base, Vector3(dx, roof_y + roof_h * 0.42 + 0.85, d * 0.30), Vector3(1.35, 0.62, 1.4))
				_house_window(store, base, Vector3(dx, roof_y + roof_h * 0.42, d * 0.30 + 0.60), 0.0, cream, trim, flower, rng, false)
	if style == 4:
		# Torre de canto com telhado cônico (variação de silhueta).
		var tx := w * 0.5 - 0.35
		var tz := d * 0.5 - 0.35
		_queue_cylinder(store, wall_upper, base, Vector3(tx, hh * 0.62, tz), 1.25, hh + 1.6, 18)
		_queue_cylinder(store, trim, base, Vector3(tx, hh + 1.35, tz), 1.42, 0.30, 18)
		_queue_cylinder(store, roof, base, Vector3(tx, hh + 2.85, tz), 1.62, 2.9, 18, 0.05)
		_queue_sphere(store, gold, base, Vector3(tx, hh + 4.45, tz), 0.20)
		_house_window(store, base, Vector3(tx, hh * 0.72, tz + 1.22), 0.0, cream, trim, flower, rng, true)
		roof_h = maxf(roof_h, 4.6)
	# Chaminé de pedra com chapéu.
	if rng.randf() < 0.8:
		var chx := rng.randf_range(-w * 0.32, w * 0.32)
		_queue_box(store, stone_material, base, Vector3(chx, roof_y + roof_h * 0.72, -d * 0.18), Vector3(0.85, 2.3, 0.85))
		_queue_box(store, roof_dark, base, Vector3(chx, roof_y + roof_h * 0.72 + 1.28, -d * 0.18), Vector3(1.12, 0.28, 1.12))
		_queue_cylinder(store, _mat(Color(0.72, 0.38, 0.28), 0.85), base, Vector3(chx, roof_y + roof_h * 0.72 + 1.62, -d * 0.18), 0.30, 0.45, 12)
	# Jardim da frente: cerca baixa, arbustos floridos, caixas e barril.
	if rng.randf() < 0.78:
		for i in 9:
			var fx := lerpf(-w * 0.52, w * 0.52, float(i) / 8.0)
			if absf(fx - door_x) < 1.0:
				continue
			_queue_box(store, cream, base, Vector3(fx, 0.48, d * 0.5 + 2.05), Vector3(0.14, 0.95, 0.14))
			_queue_prism(store, cream, base, Vector3(fx, 1.02, d * 0.5 + 2.05), Vector3(0.20, 0.22, 0.20))
		_queue_box(store, cream, base, Vector3(-w * 0.30, 0.62, d * 0.5 + 2.05), Vector3(w * 0.42, 0.12, 0.10))
		_queue_box(store, cream, base, Vector3(w * 0.30, 0.62, d * 0.5 + 2.05), Vector3(w * 0.42, 0.12, 0.10))
	for i in 4:
		var bx := rng.randf_range(-w * 0.48, w * 0.48)
		if absf(bx - door_x) < 1.2:
			bx += 1.8
		_queue_sphere(store, _mat(Color(0.22, 0.52, 0.28).lightened(rng.randf_range(0.0, 0.18)), 0.95), base, Vector3(bx, 0.55, d * 0.5 + rng.randf_range(0.75, 1.35)), rng.randf_range(0.42, 0.68), 0.82)
		for j in 4:
			_queue_sphere(store, _mat(flower, 0.65), base, Vector3(bx + rng.randf_range(-0.4, 0.4), rng.randf_range(0.72, 1.05), d * 0.5 + rng.randf_range(0.95, 1.55)), 0.09, 0.85)
	if rng.randf() < 0.55:
		_queue_cylinder(store, wood, base, Vector3(-w * 0.42, 0.62, d * 0.5 + 0.85), 0.42, 1.05, 14)
		_queue_cylinder(store, wood_dark, base, Vector3(-w * 0.42, 0.95, d * 0.5 + 0.85), 0.45, 0.12, 14)
		_queue_box(store, wood, base, Vector3(w * 0.42, 0.45, d * 0.5 + 0.85), Vector3(0.85, 0.85, 0.85), Vector3(0, rng.randf_range(-0.3, 0.3), 0))
	return roof_y + roof_h

# ---------- Cidade: Lume do Porto (1ª do Continente Normal) ----------
func _sign(parent: Node3D, pos: Vector3, text: String, color := Color(1.0, 0.92, 0.7)) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 48
	label.pixel_size = 0.0026
	label.visibility_range_end = 70.0
	label.modulate = color
	label.outline_size = 10
	label.outline_modulate = Color(0.08, 0.05, 0.02, 0.9)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = pos
	parent.add_child(label)


## Quintal da casa: cerca viva ao redor, arbustos floridos e caminho de
## pedra até a rua — espaço de verdade entre uma casa e outra.
func _build_yard(store: Dictionary, rng: RandomNumberGenerator, origin: Vector3,
		rot_y: float, w: float, d: float) -> void:
	var base := Transform3D(Basis(Vector3.UP, rot_y), origin)
	var hedge := _mat(Color(0.30, 0.58, 0.26), 0.95)
	var stone := _mat(Color(0.62, 0.60, 0.55), 0.9)
	var hw := w * 0.5 + 2.6
	var hd := d * 0.5 + 2.6
	# Cerca viva em tufos pequenos agrupados (build 178: nada de oval
	# gigante sobre o caminho; quintal recuado da rua).
	for side in [-1.0, 1.0]:
		for seg_i in 7:
			var t := -0.85 + seg_i * 0.283
			_queue_sphere(store, hedge, base, Vector3(side * hw, 0.30, t * hd), 0.46, 0.78)
			_queue_sphere(store, _mat(Color(0.36, 0.64, 0.30), 0.95), base, Vector3(side * hw + 0.22, 0.48, t * hd + 0.25), 0.32, 0.8)
			if not (side > 0.0 and seg_i == 3):
				_queue_sphere(store, hedge, base, Vector3(t * hw, 0.30, side * hd), 0.46, 0.78)
				_queue_sphere(store, _mat(Color(0.36, 0.64, 0.30), 0.95), base, Vector3(t * hw + 0.25, 0.48, side * hd - 0.2), 0.32, 0.8)
	for i in 6:
		var gx := rng.randf_range(-hw + 0.8, hw - 0.8)
		var gz := (hd - rng.randf_range(0.7, 1.6)) * (1.0 if i % 2 == 0 else -1.0)
		_queue_sphere(store, hedge, base, Vector3(gx, 0.42, gz), rng.randf_range(0.4, 0.62), 0.8)
		_queue_sphere(store, _mat(Color(0.95, 0.45, 0.6), 0.7), base,
			Vector3(gx + 0.3, 0.72, gz), 0.13, 0.85)
	for i in 4:
		_queue_box(store, stone, base, Vector3(0, 0.06, d * 0.5 + 0.9 + i * 0.95),
			Vector3(1.15, 0.12, 0.8))

func _build_city() -> void:
	var city := Node3D.new()
	city.name = "CidadeLumeDoPorto"
	add_child(city)
	var rng := RandomNumberGenerator.new()
	rng.seed = 34034
	var shops := ["Estalagem do Farol", "Ferreiro Brasa Viva", "Mercado das Marés", "Alquimia da Lume", "Pão & Mel", "Tecidos da Aurora", "Armas do Porto", "Ervas da Serra", "Joias do Véu", "Mapas & Rotas", "Couro & Sela", "Vinhos da Colina"]
	var shop_i := 0
	var buildings := 0
	# Grade de ruas largas: quarteirões de 34 m, praça no centro, casas
	# espaçadas com quintal (pedido do Ryan: nada de casa colada na outra).
	for gx in range(-3, 4):
		for gz in range(-3, 4):
			if gx == 0 and gz == 0:
				continue  # praça
			var bx := CITY_CENTER.x + gx * 44.0 + rng.randf_range(-6.0, 6.0)
			var bz := CITY_CENTER.z + gz * 44.0 + rng.randf_range(-6.0, 6.0)
			if Vector2(bx - CITY_CENTER.x, bz - CITY_CENTER.z).length() > 132.0:
				continue
			if (gx + gz) % 5 == 3:
				continue  # pracinha vazia entre os quarteirões
			var house_store: Dictionary = {}
			var per_block := 1 if rng.randf() < 0.86 else 2
			for b in per_block:
				var hx := bx + (11.0 if b == 1 else (-11.0 if per_block == 2 else rng.randf_range(-3.5, 3.5)))
				var hz := bz + (11.0 if b == 1 else (-11.0 if per_block == 2 else rng.randf_range(-3.5, 3.5)))
				# Auditoria casa x rua (pedido do Ryan): parede, varanda e
				# quintal fora das avenidas e da diagonal, com faixa de
				# grama entre o lote e o caminho de pedra.
				var placed := false
				for shift in [Vector2.ZERO, Vector2(9, 9), Vector2(-9, -9), Vector2(9, -9),
						Vector2(-9, 9), Vector2(15, 0), Vector2(-15, 0), Vector2(0, 15),
						Vector2(0, -15), Vector2(15, 15), Vector2(-15, -15),
						Vector2(15, -15), Vector2(-15, 15)]:
					var rx: float = hx + shift.x - CITY_CENTER.x
					var rz: float = hz + shift.y - CITY_CENTER.z
					if absf(rx) < 16.5 and absf(rz) < 125.0:
						continue
					if absf(rz) < 16.5 and absf(rx) < 125.0:
						continue
					if absf(rx + rz) / 1.4142 < 15.5 and absf(rx - rz) / 1.4142 < 115.0:
						continue
					hx += shift.x
					hz += shift.y
					placed = true
					break
				if not placed:
					continue
				var w := rng.randf_range(5.8, 8.6)
				var d := rng.randf_range(5.2, 7.8)
				var floors := 1 + (1 if rng.randf() < 0.45 else 0) + (1 if rng.randf() < 0.12 else 0)
				var rot_y: float = [0.0, PI * 0.5, PI, -PI * 0.5][rng.randi_range(0, 3)] + rng.randf_range(-0.14, 0.14)
				var is_shop := shop_i < shops.size() and (gx + gz) % 2 == 0 and b == 0
				var origin := Vector3(hx, 2.75, hz)
				var total_h := _build_house_detailed(house_store, rng, origin, rot_y, w, d, floors, is_shop)
				_build_yard(house_store, rng, origin, rot_y, w, d)
				_add_static_box(city, origin + Vector3(0, total_h * 0.42, 0), Vector3(w, total_h * 0.84, d), Vector3(0, rot_y, 0))
				buildings += 1
				if is_shop:
					var front := Vector3(sin(rot_y), 0, cos(rot_y))
					_sign(city, origin + front * (d * 0.5 + 1.6) + Vector3(0, 4.1, 0), shops[shop_i])
					shop_i += 1
			# Funde por quarteirão: casa fora da tela não desenha (corte de visão).
			var block_node := Node3D.new()
			city.add_child(block_node)
			_flush_parts(block_node, house_store, "quarteirao")
			await _loading_yield()
	print("ELDORIA_HOUSES buildings=", buildings)
	# Avenidas de pedra cruzando a praça + calçadas: cidade com rua de
	# verdade, não só gramado entre casas (barato: 4 caixas achatadas).
	var road_mat: Material = cobble_material if cobble_material != null else _mat(Color(0.62, 0.56, 0.47), 0.95)
	_box(city, Vector3(CITY_CENTER.x, 3.04, CITY_CENTER.z), Vector3(250.0, 0.10, 7.0), road_mat)
	_box(city, Vector3(CITY_CENTER.x, 3.04, CITY_CENTER.z), Vector3(7.0, 0.10, 250.0), road_mat)
	var diag := _box(city, Vector3(CITY_CENTER.x - 55.0, 3.03, CITY_CENTER.z + 55.0), Vector3(150.0, 0.10, 5.5), road_mat)
	diag.rotation.y = PI * 0.25
	var diag2 := _box(city, Vector3(CITY_CENTER.x + 55.0, 3.03, CITY_CENTER.z - 55.0), Vector3(150.0, 0.10, 5.5), road_mat)
	diag2.rotation.y = PI * 0.25
	# Praça: fonte, poço, bancas de mercado, lampiões.
	var plaza := Node3D.new()
	plaza.position = Vector3(CITY_CENTER.x, 3.0, CITY_CENTER.z)
	city.add_child(plaza)
	_extract_embedded_model("fonte_praca.glb")
	var fonte := _load_glb_scene("fonte_praca.glb")
	if fonte != null:
		var faabb := _node_aabb(fonte)
		var fs := 5.6 / maxf(faabb.size.y, 0.01)
		fonte.scale = Vector3.ONE * fs
		fonte.position = Vector3(-faabb.get_center().x * fs, -faabb.position.y * fs, -faabb.get_center().z * fs)
		plaza.add_child(fonte)
	else:
		_cylinder(plaza, Vector3(0, 2.4, 0), 0.45, 3.4, stone_material, 14)
	# Bacia de pedra com borda segurando a água (build 178): nada de
	# disco azul chapado fora da fonte. Água animada dentro da bacia,
	# cascatas dos andares, respingo leve e ondinhas expandindo.
	var basin_stone: Material = stone_material if stone_material != null else _mat(Color(0.72, 0.68, 0.6), 0.9)
	_cylinder(plaza, Vector3(0, 0.14, 0), 5.05, 0.28, basin_stone, 36)  # base
	var basin_wall := MeshInstance3D.new()
	var wall_mesh := CylinderMesh.new()
	wall_mesh.top_radius = 4.62; wall_mesh.bottom_radius = 4.78; wall_mesh.height = 1.05
	wall_mesh.radial_segments = 36; wall_mesh.cap_top = false; wall_mesh.cap_bottom = false
	basin_wall.mesh = wall_mesh; basin_wall.material_override = basin_stone
	basin_wall.position = Vector3(0, 0.62, 0)
	plaza.add_child(basin_wall)
	_cylinder(plaza, Vector3(0, 0.30, 0), 4.45, 0.12, _mat(Color(0.16, 0.30, 0.42), 0.6), 36)  # fundo da bacia
	var rim := MeshInstance3D.new()
	var rim_mesh := TorusMesh.new()
	rim_mesh.inner_radius = 4.28; rim_mesh.outer_radius = 4.86
	rim_mesh.rings = 40; rim_mesh.ring_segments = 10
	rim.mesh = rim_mesh; rim.material_override = basin_stone
	rim.position = Vector3(0, 1.16, 0)
	plaza.add_child(rim)
	var fwater_mat := _water_material(Color(0.02, 0.30, 0.62, 1), Color(0.25, 0.72, 0.98, 1))
	fwater_mat.set_shader_parameter("flow_speed", 0.55)
	var fwater := _cylinder(plaza, Vector3(0, 1.02, 0), 4.30, 0.10, fwater_mat, 36)
	fwater.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Cascatas translúcidas caindo dos andares para a bacia.
	var cascade_mat := StandardMaterial3D.new()
	cascade_mat.albedo_color = Color(0.55, 0.85, 1.0, 0.42)
	cascade_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cascade_mat.roughness = 0.1
	cascade_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for ci in 8:
		var ca := TAU * float(ci) / 8.0 + 0.2
		var fall := _cylinder(plaza, Vector3(cos(ca) * 1.85, 2.15, sin(ca) * 1.85), 0.09, 2.2, cascade_mat, 8)
		fall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var fall2 := _cylinder(plaza, Vector3(cos(ca + 0.39) * 2.9, 1.45, sin(ca + 0.39) * 2.9), 0.07, 0.95, cascade_mat, 8)
		fall2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Respingo leve (poucas partículas, custo baixo no Redmi).
	var splash := CPUParticles3D.new()
	splash.amount = 90; splash.lifetime = 0.85; splash.one_shot = false
	splash.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	splash.emission_ring_axis = Vector3.UP
	splash.emission_ring_radius = 2.6; splash.emission_ring_height = 0.1
	splash.direction = Vector3.UP; splash.spread = 26.0
	splash.initial_velocity_min = 1.6; splash.initial_velocity_max = 2.8
	splash.gravity = Vector3(0, -7.5, 0)
	splash.scale_amount_min = 0.02; splash.scale_amount_max = 0.045
	splash.color = Color(0.75, 0.93, 1.0, 0.85)
	splash.position = Vector3(0, 1.12, 0)
	plaza.add_child(splash)
	# Ondinhas: anéis finos expandindo sobre a água (animados no _process).
	fountain_ripples.clear()
	for ri in 3:
		var ring := MeshInstance3D.new()
		var rm := TorusMesh.new()
		rm.inner_radius = 0.96; rm.outer_radius = 1.0; rm.rings = 36; rm.ring_segments = 4
		ring.mesh = rm
		var rmat := StandardMaterial3D.new()
		rmat.albedo_color = Color(0.85, 0.96, 1.0, 0.5)
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ring.material_override = rmat
		ring.position = Vector3(0, 1.09, 0)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plaza.add_child(ring)
		fountain_ripples.append(ring)
	# Colisão SÓLIDA da bacia (Ryan: "o cavalo atravessou a fonte"):
	# jogador a pé/montado bate na borda; NPC/animal têm desvio de rota.
	_add_static_cylinder(plaza, Vector3(0, 0.85, 0), 4.86, 1.7)
	_sign(plaza, Vector3(0, 6.4, 0), CITY_NAME + " — Continente dos Reinos", Color(1.0, 0.9, 0.55))
	# Area de mercado ao sul da praca, sobre piso proprio e fora das
	# ruas (pedido do Ryan: tenda nao fica no caminho de pedra).
	for floor_x in [-11.0, 11.0]:
		var mf := _box(city, Vector3(CITY_CENTER.x + floor_x, 3.06, CITY_CENTER.z + 19.5),
			Vector3(13.0, 0.12, 13.0), _mat(Color(0.72, 0.62, 0.47), 0.95))
		mf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stall_positions.clear()
	# Bancas fundidas por material (poucos desenhos, fiscal agradece).
	var stall_store: Dictionary = {}
	for i in 8:
		var stall_x: float = [-12.0, -5.5, 5.5, 12.0][i % 4]
		var stall_z := 16.5 if i < 4 else 22.5
		var base := Transform3D(Basis(Vector3.UP, PI),
			Vector3(CITY_CENTER.x + stall_x, 3.05, CITY_CENTER.z + stall_z))
		stall_positions.append(base.origin)
		var wood_m := _mat(Color(0.55, 0.38, 0.22), 0.9)
		var wood_d := _mat(Color(0.4, 0.27, 0.16), 0.92)
		_queue_box(stall_store, wood_m, base, Vector3(0, 0.9, 0), Vector3(3.4, 0.18, 1.7))
		for plank in 5:
			_queue_box(stall_store,
				_mat(Color(0.48, 0.33, 0.19) if plank % 2 == 0 else Color(0.58, 0.41, 0.25), 0.92),
				base, Vector3(-1.36 + plank * 0.68, 0.45, 0.86), Vector3(0.62, 0.9, 0.06))
		for px in [-1.55, 1.55]:
			_queue_cylinder(stall_store, wood_d, base, Vector3(px, 1.5, 0.7), 0.07, 3.0, 8)
			_queue_cylinder(stall_store, wood_d, base, Vector3(px, 1.5, -0.7), 0.07, 3.0, 8)
		var canvas_cols := [Color(0.87, 0.78, 0.62), Color(0.62, 0.28, 0.2), Color(0.42, 0.5, 0.34), Color(0.35, 0.45, 0.58)]
		_queue_box(stall_store, _mat(canvas_cols[i % 4], 0.85), base,
			Vector3(0, 3.05, 0), Vector3(3.9, 0.12, 2.4), Vector3(0.16, 0, 0))
		for stripe in 4:
			_queue_box(stall_store, _mat(Color(0.92, 0.87, 0.74), 0.85), base,
				Vector3(-1.46 + stripe * 0.97, 3.12, 0), Vector3(0.48, 0.13, 2.42), Vector3(0.16, 0, 0))
		for crate_i in 3:
			var crate_x := -1.1 + crate_i * 1.1
			_queue_box(stall_store, _mat(Color(0.5, 0.36, 0.21), 0.92), base,
				Vector3(crate_x, 1.08, 0.15), Vector3(0.95, 0.22, 0.8))
			for c in 4:
				var crate_col: Color = [Color(0.85, 0.3, 0.2), Color(0.95, 0.7, 0.2), Color(0.4, 0.75, 0.3), Color(0.85, 0.55, 0.2)][(i + crate_i + c) % 4]
				_queue_sphere(stall_store, _mat(crate_col, 0.55), base,
					Vector3(crate_x - 0.3 + (c % 2) * 0.55, 1.26, (c / 2) * 0.34), 0.11, 1.0)
	var market_node := Node3D.new()
	market_node.name = "MercadoLume"
	city.add_child(market_node)
	_flush_parts(market_node, stall_store, "banca")
	# Lampioes nos cantos da praca, fora das avenidas e da diagonal.
	for lamp_rel in [Vector2(14, 7), Vector2(7, 14), Vector2(-14, 7), Vector2(-7, 14),
			Vector2(14, -7), Vector2(7, -14), Vector2(-14, -7), Vector2(-7, -14),
			Vector2(30, 7), Vector2(-30, 7), Vector2(30, -7), Vector2(-30, -7),
			Vector2(7, 30), Vector2(-7, -30)]:
		var lamp_pos := Vector3(CITY_CENTER.x + lamp_rel.x, 3.0, CITY_CENTER.z + lamp_rel.y)
		_cylinder(city, lamp_pos + Vector3(0, 1.6, 0), 0.08, 3.2, _mat(Color(0.16, 0.16, 0.2), 0.6), 8)
		_add_static_cylinder(city, lamp_pos + Vector3(0, 1.6, 0), 0.22, 3.2)
		var bulb := MeshInstance3D.new()
		var bm := SphereMesh.new()
		bm.radius = 0.24
		bm.height = 0.48
		bm.radial_segments = 12
		bm.rings = 8
		bm.material = _mat(Color(1.0, 0.8, 0.42), 0.3, 1.6)
		bulb.mesh = bm
		bulb.position = lamp_pos + Vector3(0, 3.35, 0)
		city.add_child(bulb)
	# Torre do farol no porto (o que só Lume do Porto tem) + doca.
	var tower := Node3D.new()
	tower.position = Vector3(438.0, 2.2, 74.0)
	city.add_child(tower)
	_cylinder(tower, Vector3(0, 9.0, 0), 3.4, 18.0, _mat(Color(0.94, 0.92, 0.88), 0.85), 20)
	_cylinder(tower, Vector3(0, 12.0, 0), 3.55, 3.0, _mat(Color(0.75, 0.2, 0.16), 0.8), 20)
	_cylinder(tower, Vector3(0, 19.2, 0), 2.0, 2.4, _mat(Color(1.0, 0.85, 0.4), 0.3, 2.2), 16)
	_add_static_cylinder(tower, Vector3(0, 9.0, 0), 3.4, 18.0)
	_sign(tower, Vector3(0, 23.0, 0), "Farol de Lume")
	_build_dock(Vector3(452.0, 1.1, 74.0), Vector3(1, 0, 0), 27.0)
	# Portão oeste (entrada pela estrada do vale).
	var gate := Node3D.new()
	gate.position = Vector3(246.0, 2.85, 34.0)
	city.add_child(gate)
	for gx in [-5.0, 5.0]:
		_cylinder(gate, Vector3(gx, 4.5, 0), 1.7, 9.0, stone_material, 16)
		_add_static_cylinder(gate, Vector3(gx, 4.5, 0), 1.7, 9.0)
	_box(gate, Vector3(0, 9.3, 0), Vector3(13.5, 1.6, 2.6), stone_material)
	_sign(gate, Vector3(0, 11.6, 0), CITY_NAME)
	print("ELDORIA_CITY buildings=", buildings, " shops=", shop_i)
	await _loading_yield(true)
	await _build_medieval_props(city)

# ---------- Pacote medieval do Ryan (MedievalPackSTY, build 177) ----------
# Modelos principais do pacote que o Ryan enviou, convertidos do .blend,
# decimados preservando silhueta e com texturas reduzidas (difusa ate
# 768, normal 384) num GLB unico embutido. Cada modelo ja vem em escala
# humana com a base no chao; aqui so posiciona, com alcance de desenho
# por porte (corte de visao) e colisao nos grandes. Origem/licenca do
# pacote ainda a confirmar com o Ryan: uso privado em desenvolvimento,
# registrar/trocar antes de qualquer publicacao publica.
var medieval_template: Node3D
var stall_positions: Array[Vector3] = []
var medieval_props_count := 0

func _medieval_prop(parent: Node3D, prop_name: String, pos: Vector3, rot_y := 0.0,
		scale_f := 1.0, tilt := Vector3.ZERO, vis := 110.0, shadow := true) -> Node3D:
	if medieval_template == null:
		_extract_embedded_model("medieval_pack.glb")
		medieval_template = _load_glb_scene("medieval_pack.glb")
	if medieval_template == null:
		return null
	var src := medieval_template.get_node_or_null(prop_name) as Node3D
	if src == null:
		print("ELDORIA_MEDIEVAL missing=", prop_name)
		return null
	var holder := Node3D.new()
	holder.name = "med_" + prop_name
	holder.position = pos
	holder.rotation = tilt + Vector3(0, rot_y, 0)
	holder.scale = Vector3.ONE * scale_f
	parent.add_child(holder)
	holder.add_child(src.duplicate())
	_set_visibility_range(holder, vis)
	if not shadow:
		var stack: Array[Node] = [holder]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is GeometryInstance3D:
				(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for c in n.get_children():
				stack.append(c)
	medieval_props_count += 1
	return holder

func _build_medieval_props(city: Node3D) -> void:
	var c := CITY_CENTER
	var gy := 3.0  # plato da cidade
	# Poco de pedra no canto da praca, perto das casas e do ferreiro,
	# fora das avenidas e da diagonal, com espaco para andar ao redor.
	_medieval_prop(city, "poco", Vector3(c.x - 18.0, gy, c.z - 20.0), 0.9, 1.12, Vector3.ZERO, 175.0)
	await _loading_yield()
	_add_static_cylinder(city, Vector3(c.x - 18.0, gy + 0.55, c.z - 20.0), 1.6, 1.1)
	_medieval_prop(city, "balde", Vector3(c.x - 15.4, gy, c.z - 17.8), 0.4, 1.1, Vector3.ZERO, 95.0)
	await _loading_yield()
	_medieval_prop(city, "lanterna", Vector3(c.x - 20.6, gy, c.z - 17.6), 0.0, 1.1, Vector3.ZERO, 75.0, false)
	await _loading_yield()
	_medieval_prop(city, "bau", Vector3(c.x - 21.5, gy, c.z - 22.5), -0.4, 1.15, Vector3.ZERO, 110.0)
	await _loading_yield()
	# Carrocas: uma na entrada oeste, outra perto do porto.
	_medieval_prop(city, "carroca", Vector3(c.x - 24.0, gy, c.z + 15.0), 0.5, 1.1, Vector3.ZERO, 175.0)
	await _loading_yield()
	_add_static_box(city, Vector3(c.x - 24.0, gy + 0.7, c.z + 15.0), Vector3(3.4, 1.5, 1.7), Vector3(0, 0.5, 0))
	_medieval_prop(city, "carroca", Vector3(428.0, ground_height_at(428.0, 58.0), 58.0), -0.5, 1.0, Vector3.ZERO, 175.0)
	await _loading_yield()
	_add_static_box(city, Vector3(428.0, ground_height_at(428.0, 58.0) + 0.7, 58.0), Vector3(3.1, 1.4, 1.6), Vector3(0, -0.5, 0))
	_medieval_prop(city, "bau", Vector3(c.x - 25.5, gy, c.z + 18.0), 0.9, 1.15, Vector3.ZERO, 110.0)
	await _loading_yield()
	_medieval_prop(city, "bau", Vector3(c.x + 8.0, gy, c.z + 13.5), -0.6, 1.15, Vector3.ZERO, 110.0)
	await _loading_yield()
	_add_static_box(city, Vector3(c.x + 8.0, gy + 0.4, c.z + 13.5), Vector3(1.3, 0.8, 0.85), Vector3(0, -0.6, 0))
	# Bancos em volta da fonte, virados para ela.
	var bench_spots := [Vector2(12.5, 5.5), Vector2(-12.5, 5.5), Vector2(12.5, -5.5), Vector2(-12.5, -5.5)]
	for i in 4:
		var bp := Vector3(c.x + bench_spots[i].x, gy, c.z + bench_spots[i].y)
		var slab := _box(city, bp + Vector3(0, 0.06, 0), Vector3(3.6, 0.12, 2.4), _mat(Color(0.72, 0.62, 0.47), 0.95))
		slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_medieval_prop(city, "banco" if i % 2 == 0 else "banco_tronco", bp + Vector3(0, 0.12, 0),
			atan2(-bench_spots[i].y, bench_spots[i].x), 1.0, Vector3.ZERO, 110.0)
		await _loading_yield()
	# Mesa de taverna na praca: cadeiras, garrafas, caneca, prato, vela, livros.
	var mesa1 := Vector3(c.x - 16.0, gy, c.z + 26.5)
	var mesa_slab := _box(city, mesa1 + Vector3(0, 0.06, 0), Vector3(5.6, 0.12, 5.6), _mat(Color(0.72, 0.62, 0.47), 0.95))
	mesa_slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_medieval_prop(city, "mesa", mesa1, 0.3, 1.12, Vector3.ZERO, 120.0)
	await _loading_yield()
	_add_static_cylinder(city, mesa1 + Vector3(0, 0.4, 0), 0.85, 0.8)
	for i in 3:
		var ang2 := i * TAU / 3.0 + 0.5
		_medieval_prop(city, "cadeira", mesa1 + Vector3(cos(ang2) * 1.35, 0, sin(ang2) * 1.35), -ang2 - PI * 0.5, 1.12, Vector3.ZERO, 100.0)
		await _loading_yield()
	_medieval_prop(city, "banquinho", mesa1 + Vector3(1.5, 0, -0.9), 0.8, 1.0, Vector3.ZERO, 95.0)
	await _loading_yield()
	var top1 := mesa1 + Vector3(0, 0.88, 0)
	_medieval_prop(city, "garrafa1", top1 + Vector3(0.35, 0, 0.2), 0.0, 1.0, Vector3.ZERO, 70.0, false)
	await _loading_yield()
	_medieval_prop(city, "garrafa3", top1 + Vector3(-0.3, 0, -0.35), 0.0, 1.0, Vector3.ZERO, 70.0, false)
	await _loading_yield()
	_medieval_prop(city, "caneca", top1 + Vector3(0.05, 0, 0.45), 0.0, 1.0, Vector3.ZERO, 65.0, false)
	await _loading_yield()
	_medieval_prop(city, "prato", top1 + Vector3(-0.45, 0, 0.25), 0.0, 1.0, Vector3.ZERO, 65.0, false)
	await _loading_yield()
	_medieval_prop(city, "vela", top1 + Vector3(0.0, 0, -0.05), 0.0, 1.0, Vector3.ZERO, 70.0, false)
	await _loading_yield()
	_medieval_prop(city, "livros", top1 + Vector3(0.5, 0, -0.4), 0.5, 1.0, Vector3.ZERO, 70.0, false)
	await _loading_yield()
	# Segunda mesa a leste, com guitarra encostada no banco de tronco.
	var mesa2 := Vector3(c.x + 25.0, gy, c.z + 13.0)
	_medieval_prop(city, "mesa", mesa2, -0.2, 1.12, Vector3.ZERO, 120.0)
	await _loading_yield()
	_add_static_cylinder(city, mesa2 + Vector3(0, 0.4, 0), 0.85, 0.8)
	_medieval_prop(city, "cadeira", mesa2 + Vector3(-1.45, 0, 0.3), PI * 0.5, 1.12, Vector3.ZERO, 100.0)
	await _loading_yield()
	_medieval_prop(city, "cadeira", mesa2 + Vector3(0.4, 0, 1.5), PI, 1.12, Vector3.ZERO, 100.0)
	await _loading_yield()
	_medieval_prop(city, "banco_tronco", mesa2 + Vector3(2.6, 0, -1.2), 0.4, 1.0, Vector3.ZERO, 110.0)
	await _loading_yield()
	_medieval_prop(city, "guitarra", mesa2 + Vector3(2.2, 0.06, -0.55), 0.4, 1.0, Vector3(-0.28, 0, 0), 80.0, false)
	await _loading_yield()
	var top2 := mesa2 + Vector3(0, 0.88, 0)
	_medieval_prop(city, "garrafa2", top2 + Vector3(-0.3, 0, 0.3), 0.0, 1.0, Vector3.ZERO, 70.0, false)
	await _loading_yield()
	_medieval_prop(city, "lanterna", top2 + Vector3(0.4, 0, -0.2), 0.0, 1.0, Vector3.ZERO, 75.0, false)
	await _loading_yield()
	_medieval_prop(city, "caneca", top2 + Vector3(0.15, 0, 0.5), 0.0, 1.0, Vector3.ZERO, 65.0, false)
	await _loading_yield()
	# Canto do ferreiro: bigorna, ferramentas, barril e balde.
	var fer := Vector3(c.x - 25.0, gy, c.z - 16.0)
	_cylinder(city, fer + Vector3(0, 0.21, 0), 0.34, 0.42, _mat(Color(0.45, 0.32, 0.2), 0.95), 14)
	_medieval_prop(city, "bigorna", fer + Vector3(0, 0.42, 0), 0.5, 1.35, Vector3.ZERO, 95.0)
	await _loading_yield()
	_add_static_box(city, fer + Vector3(0, 0.25, 0), Vector3(0.95, 0.5, 0.5), Vector3(0, 0.5, 0))
	_medieval_prop(city, "martelo", fer + Vector3(0.8, 0.03, 0.6), 1.1, 1.4, Vector3.ZERO, 65.0, false)
	await _loading_yield()
	_medieval_prop(city, "alicate", fer + Vector3(-0.7, 0.03, 0.8), -0.4, 1.4, Vector3.ZERO, 65.0, false)
	await _loading_yield()
	_medieval_prop(city, "machado", fer + Vector3(1.35, 0.05, -0.5), 0.2, 1.15, Vector3(0, 0, 0.32), 80.0, false)
	await _loading_yield()
	_medieval_prop(city, "barril", fer + Vector3(1.9, 0, -0.9), 0.0, 1.0, Vector3.ZERO, 110.0)
	await _loading_yield()
	_medieval_prop(city, "balde", fer + Vector3(-1.2, 0, -0.6), 0.9, 1.0, Vector3.ZERO, 95.0)
	await _loading_yield()
	_medieval_prop(city, "tocha", fer + Vector3(-1.8, 0, 0.9), 0.0, 1.15, Vector3(0, 0, 0.1), 85.0, false)
	await _loading_yield()
	# Fogueira com caldeirao, banco e vasos (canto de descanso).
	var fog := Vector3(c.x + 31.0, gy, c.z - 19.0)
	_medieval_prop(city, "fogueira", fog, 0.7, 1.0, Vector3.ZERO, 125.0)
	await _loading_yield()
	_add_static_cylinder(city, fog + Vector3(0, 0.3, 0), 0.95, 0.6)
	_medieval_prop(city, "caldeirao", fog + Vector3(1.7, 0, 0.8), 0.0, 1.0, Vector3.ZERO, 105.0)
	await _loading_yield()
	_medieval_prop(city, "banco_tronco", fog + Vector3(-0.4, 0, 2.6), 0.1, 1.0, Vector3.ZERO, 110.0)
	await _loading_yield()
	_medieval_prop(city, "vaso1", fog + Vector3(-2.0, 0, -0.8), 0.0, 1.0, Vector3.ZERO, 95.0)
	await _loading_yield()
	_medieval_prop(city, "vaso3", fog + Vector3(-2.7, 0, 0.2), 0.0, 1.0, Vector3.ZERO, 95.0)
	await _loading_yield()
	_medieval_prop(city, "ancinho", fog + Vector3(2.6, 0.05, -0.9), -0.6, 1.0, Vector3(0.3, 0, 0), 80.0, false)
	await _loading_yield()
	_medieval_prop(city, "lanterna", fog + Vector3(1.1, 0, 2.2), 0.0, 1.0, Vector3.ZERO, 75.0, false)
	await _loading_yield()
	# Barris e vasos junto as bancas e lojas da praca.
	var barris := [Vector3(14.5, 0, 9.0), Vector3(15.4, 0, 7.8), Vector3(-14.0, 0, -9.0),
		Vector3(-30.0, 0, 12.0), Vector3(34.0, 0, -11.0), Vector3(10.0, 0, -27.0)]
	for bp2 in barris:
		_medieval_prop(city, "barril", Vector3(c.x + bp2.x, gy + 0.02, c.z + bp2.z), bp2.x * 0.37, 1.0, Vector3.ZERO, 110.0)
		await _loading_yield()
		_add_static_cylinder(city, Vector3(c.x + bp2.x, gy + 0.45, c.z + bp2.z), 0.42, 0.9)
	var vasos := [["vaso2", -13.0, 6.0], ["vaso1", 14.0, 9.5], ["vaso3", -18.0, -11.0], ["vaso2", 30.0, 18.0]]
	for v in vasos:
		_medieval_prop(city, v[0], Vector3(c.x + v[1], gy, c.z + v[2]), 0.0, 1.0, Vector3.ZERO, 95.0)
		await _loading_yield()
	# Vestir as bancas com modelos medievais: prop ao lado e garrafa no balcao.
	for i in stall_positions.size():
		var sp: Vector3 = stall_positions[i]
		var side_prop: String = ["barril", "bau", "vaso1", "balde"][i % 4]
		_medieval_prop(city, side_prop, sp + Vector3(2.7, 0, 0.6), 0.4, 1.05, Vector3.ZERO, 105.0)
		await _loading_yield()
		_medieval_prop(city, ["garrafa1", "garrafa2", "garrafa3", "garrafa4"][i % 4],
			sp + Vector3(-1.35, 1.0, -0.35), 0.0, 1.0, Vector3.ZERO, 70.0, false)
		await _loading_yield()
	# Porta encostada, escada apoiada e tochas no portao oeste.
	_medieval_prop(city, "porta", Vector3(c.x - 28.2, gy + 0.02, c.z + 19.0), PI * 0.5, 1.0, Vector3.ZERO, 140.0)
	await _loading_yield()
	_medieval_prop(city, "escada", Vector3(c.x + 21.0, gy + 0.05, c.z + 18.0), -0.35, 1.0, Vector3(0.24, 0, 0), 140.0)
	await _loading_yield()
	_medieval_prop(city, "tocha", Vector3(241.0, gy + 2.1, 34.0), 0.0, 1.25, Vector3(0, 0, 0.18), 100.0, false)
	await _loading_yield()
	_medieval_prop(city, "tocha", Vector3(251.0, gy + 2.1, 34.0), 0.0, 1.25, Vector3(0, 0, -0.18), 100.0, false)
	await _loading_yield()
	_medieval_prop(city, "lanterna", Vector3(c.x - 6.0, gy, c.z - 18.0), 0.0, 1.0, Vector3.ZERO, 75.0, false)
	await _loading_yield()
	# Cercas de quintal: dois trechos curtos fora das ruas.
	for i in 5:
		_medieval_prop(city, "cerca", Vector3(c.x - 34.0 + i * 1.16, gy, c.z + 19.0), PI * 0.5, 1.0, Vector3.ZERO, 105.0)
		await _loading_yield()
	for i in 4:
		_medieval_prop(city, "cerca", Vector3(c.x + 38.0, gy, c.z + 4.0 + i * 1.16), 0.0, 1.0, Vector3.ZERO, 105.0)
		await _loading_yield()
	# Vila do vale: bau, barris, fogueira, banco, cerca e vasos.
	var vila := Vector3(-40.0, 0, 88.0)
	var vila_props := [
		["bau", 6.0, 4.0, 0.5], ["barril", 7.6, 3.0, 0.0], ["barril", 8.3, 4.1, 0.0],
		["fogueira", -2.0, 9.0, 0.3], ["banco", -2.0, 11.6, 0.0], ["vaso1", 3.0, -5.0, 0.0],
		["balde", 5.0, 5.6, 0.0], ["lanterna", 6.0, 5.4, 0.0], ["caldeirao", -0.2, 9.8, 0.0],
	]
	for vp in vila_props:
		var px: float = vila.x + vp[1]
		var pz: float = vila.z + vp[2]
		_medieval_prop(city, vp[0], Vector3(px, height_at(px, pz) + 0.03, pz), vp[3], 1.0, Vector3.ZERO, 115.0)
		await _loading_yield()
	for i in 4:
		var fx := vila.x - 8.0 + i * 1.16
		_medieval_prop(city, "cerca", Vector3(fx, height_at(fx, vila.z + 13.0) + 0.03, vila.z + 13.0), PI * 0.5, 1.0, Vector3.ZERO, 105.0)
		await _loading_yield()
	# Porto: barris e bau perto da doca.
	var porto := [[442.0, 66.0, "barril"], [443.0, 67.2, "barril"], [441.2, 67.4, "bau"], [446.0, 70.0, "balde"]]
	for pp in porto:
		_medieval_prop(city, pp[2], Vector3(pp[0], ground_height_at(pp[0], pp[1]) + 0.03, pp[1]), 0.4, 1.0, Vector3.ZERO, 115.0)
		await _loading_yield()
	print("ELDORIA_MEDIEVAL props=", medieval_props_count)

# ---------- NPCs únicos (100 na cidade, pool por proximidade) ----------
# NPCs anime detalhados: amostras VRoid CC0 (pixiv) variadas, mesma
# qualidade dos heróis — nada de cápsula/low poly. Cada NPC combina modelo,
# tintura de roupa/cabelo/pele/olhos, escala, nome, função e fala próprios.
const NPC_MODELS_MALE := ["hero_male_anim.glb", "npc_sakurada.glb"]
const NPC_MODELS_FEMALE := ["hero_vivi_anim.glb", "npc_shino.glb", "npc_shibu.glb", "npc_vita.glb", "npc_victoria.glb", "npc_hair_female.glb"]
var npc_scene_cache: Dictionary = {}

func _npc_tint_material(mat: Material, data: Dictionary) -> Material:
	if not (mat is StandardMaterial3D):
		return mat
	var mname := mat.resource_name.to_lower()
	var tint := Color.WHITE
	if mname.contains("_hair"):
		tint = (data["hair"] as Color).lerp(Color.WHITE, 0.30) * 1.25
	elif mname.contains("_cloth"):
		tint = (data["cloth"] as Color).lerp(Color.WHITE, 0.38) * 1.30
	elif mname.contains("_skin"):
		tint = (data["skin"] as Color).lerp(Color.WHITE, 0.45) * 1.18
	elif mname.contains("eyeiris"):
		tint = (data["eye"] as Color).lerp(Color.WHITE, 0.25) * 1.35
	else:
		return mat
	var dup := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
	dup.albedo_color = dup.albedo_color * tint
	return dup

func _npc_anime_body(data: Dictionary) -> Node3D:
	var file_name := str(data["model"])
	var model: Node3D = null
	if npc_scene_cache.has(file_name):
		model = (npc_scene_cache[file_name] as Node3D).duplicate() as Node3D
	else:
		var fresh := _load_glb_scene(file_name)
		if fresh == null:
			# Modelo ainda baixando em segundo plano: sem corpo feio de
			# reserva — o pool tenta de novo quando o arquivo chegar.
			return null
		_merge_model_surfaces(fresh)
		npc_scene_cache[file_name] = fresh
		model = fresh.duplicate() as Node3D
	if model == null:
		return null
	var root := Node3D.new()
	root.add_child(model)
	var aabb := _node_aabb(model)
	if aabb.size.y > 0.001:
		var target_h := (1.62 if bool(data["dress"]) else 1.72) * float(data["scale"])
		var s := target_h / aabb.size.y
		model.scale = Vector3.ONE * s
		model.position = Vector3(-aabb.get_center().x * s, -aabb.position.y * s, -aabb.get_center().z * s)
	# Tintura única + sem sombra nos NPCs (proteção do Redmi A5).
	var stack: Array[Node] = [model]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if mi.mesh != null:
				for surf in mi.mesh.get_surface_count():
					var mat := mi.mesh.surface_get_material(surf)
					if mat != null:
						mi.set_surface_override_material(surf, _npc_tint_material(mat, data))
		for child in node.get_children():
			stack.append(child)
	var ap := _find_anim_player(model)
	if ap != null:
		root.set_meta("anim", ap)
		root.set_meta("anim_state", "")
		for anim_name in ["Idle", "Walk"]:
			if ap.has_animation(anim_name):
				var anim := ap.get_animation(anim_name)
				if anim != null:
					anim.loop_mode = Animation.LOOP_LINEAR
		ap.play("Idle", 0.2)
		if ap.has_animation("Idle"):
			ap.seek(fmod(float(data["phase"]), maxf(ap.get_animation("Idle").length, 0.1)), true)
	var label := Label3D.new()
	label.text = str(data["name"]) + "\n" + str(data["role"])
	label.font_size = 32
	label.pixel_size = 0.0026
	label.visibility_range_end = 20.0
	label.modulate = Color(1, 1, 1, 0.92)
	label.outline_size = 8
	label.outline_modulate = Color(0, 0, 0, 0.75)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 2.35 * float(data["scale"])
	root.add_child(label)
	return root


func _build_npcs() -> void:
	var firsts := ["Aldo", "Bia", "Caio", "Dora", "Enzo", "Fefa", "Gael", "Hilda", "Ivo", "Jade", "Kaique", "Lia", "Milo", "Nina", "Otto", "Pietra", "Ravi", "Sofia", "Téo", "Uma", "Vera", "Wagner", "Ximena", "Yuri", "Zeca", "Alice", "Bruno", "Cecília", "Dante", "Elisa", "Fábio", "Gabi", "Heitor", "Íris", "Jonas", "Kira", "Lucas", "Marta", "Natan", "Olga", "Paulo", "Queila", "Rosa", "Samuel", "Tânia", "Uelton", "Valéria", "Wesley", "Yasmin", "Zilda"]
	var lasts := ["do Porto", "Ferreira", "da Maré", "Lume", "Barros", "do Farol", "Cardoso", "das Ervas", "Monteiro", "do Véu", "Salgado", "Pereira", "da Colina", "Ribeiro", "do Mercado", "Teixeira", "da Ponte", "Vieira", "do Bosque", "Almeida"]
	var roles := ["Ferreiro", "Padeira", "Mercador", "Guarda", "Pescadora", "Alquimista", "Tecelã", "Carpinteiro", "Herborista", "Bardo", "Moleiro", "Ourives", "Cozinheira", "Marinheiro", "Escriba", "Curandeira", "Caçador", "Vendedora de flores", "Taverneiro", "Aprendiz de mago"]
	var traits := ["acordou antes do galo", "conhece cada pedra do porto", "coleciona conchas raras", "tem medo de tempestade", "canta enquanto trabalha", "já viu um dragão de longe", "guarda um mapa antigo", "faz o melhor chá da cidade", "treina com espada de madeira", "sonha em navegar até as Fadas"]
	var role_lines := {
		"Ferreiro": "Se a lâmina cantar, é porque o aço aprovou você.",
		"Padeira": "Pão quente sai daqui a pouco, fica mais um tiquinho.",
		"Mercador": "Preço bom é preço que volta com cliente feliz.",
		"Guarda": "Cidade tranquila hoje. O farol cuida do resto.",
		"Pescadora": "A maré de hoje promete peixe graúdo.",
		"Alquimista": "Não mistura poção azul com vermelha. Confia.",
		"Tecelã": "Esse fio veio do continente da Floresta, acredita?",
		"Carpinteiro": "Madeira boa fala com a gente, é só escutar.",
		"Herborista": "Erva certa, na hora certa, cura quase tudo.",
		"Bardo": "Quer ouvir a balada do Dragão Primordial?",
		"Moleiro": "O moinho não para, e eu também não.",
		"Ourives": "Ouro dos anões brilha diferente, repara só.",
		"Cozinheira": "Segredo do ensopado? Paciência e cheiro-verde.",
		"Marinheiro": "Três dias de barco até o deserto, se o vento ajudar.",
		"Escriba": "Estou registrando os 34 nomes das cidades dos Reinos.",
		"Curandeira": "Respira fundo. O vale cuida de quem cuida dele.",
		"Caçador": "Vi pegadas de lobo gigante perto da floresta.",
		"Vendedora de flores": "Flores do vale, colhidas hoje cedinho!",
		"Taverneiro": "Na Estalagem do Farol a sopa nunca acaba.",
		"Aprendiz de mago": "Um dia eu teleporto igual aos mestres. Um dia.",
	}
	var rng := RandomNumberGenerator.new()
	rng.seed = 100100
	var skins := [Color(0.96, 0.8, 0.66), Color(0.88, 0.66, 0.5), Color(0.72, 0.5, 0.36), Color(0.55, 0.38, 0.27), Color(0.98, 0.85, 0.72)]
	var cloths := [Color(0.65, 0.25, 0.2), Color(0.2, 0.4, 0.7), Color(0.25, 0.55, 0.35), Color(0.75, 0.55, 0.2), Color(0.5, 0.3, 0.65), Color(0.8, 0.45, 0.55), Color(0.3, 0.6, 0.65), Color(0.55, 0.4, 0.28)]
	var hairs := [Color(0.12, 0.09, 0.07), Color(0.35, 0.2, 0.1), Color(0.75, 0.58, 0.3), Color(0.65, 0.25, 0.12), Color(0.8, 0.8, 0.82), Color(0.2, 0.2, 0.45)]
	var used_names: Dictionary = {}
	for i in 100:
		var name := ""
		var guard := 0
		while name == "" or used_names.has(name):
			name = firsts[rng.randi_range(0, firsts.size() - 1)] + " " + lasts[rng.randi_range(0, lasts.size() - 1)]
			guard += 1
			if guard > 40:
				name = firsts[i % firsts.size()] + " " + lasts[(i * 7) % lasts.size()] + " " + str(i)
		used_names[name] = true
		if i % 10 == 9:
			await _loading_yield()
		var role: String = roles[i % roles.size()]
		var ang := rng.randf_range(0.0, TAU)
		var rad := rng.randf_range(10.0, 78.0)
		var home := Vector3(CITY_CENTER.x + cos(ang) * rad, 3.0, CITY_CENTER.z + sin(ang) * rad)
		npcs.append({
			"name": name, "role": role, "trait": traits[rng.randi_range(0, traits.size() - 1)],
			"line": role_lines.get(role, "Bom dia, viajante!"),
			"pos": home, "home": home, "target": home, "wait": rng.randf_range(0.0, 4.0),
			"speed": rng.randf_range(1.1, 1.9), "phase": rng.randf_range(0.0, TAU),
			"skin": skins[rng.randi_range(0, skins.size() - 1)],
			"cloth": cloths[rng.randi_range(0, cloths.size() - 1)],
			"pants": cloths[rng.randi_range(0, cloths.size() - 1)].darkened(0.35),
			"hair": hairs[rng.randi_range(0, hairs.size() - 1)],
			"hat": cloths[rng.randi_range(0, cloths.size() - 1)],
			"hair_style": rng.randi_range(0, 3), "beard": rng.randf() < 0.28,
			"dress": rng.randf() < 0.42, "scale": rng.randf_range(0.9, 1.08),
			"eye": [Color(0.25, 0.45, 0.85), Color(0.3, 0.65, 0.4), Color(0.55, 0.35, 0.2), Color(0.6, 0.4, 0.8), Color(0.85, 0.6, 0.25)][rng.randi_range(0, 4)],
			"node": null,
		})
	# Modelo anime por NPC: 8 bases VRoid CC0 + tintura única de
	# roupa/cabelo/pele/olhos = nenhum NPC igual ao outro.
	for i in npcs.size():
		var n: Dictionary = npcs[i]
		var pool: Array = NPC_MODELS_FEMALE if bool(n["dress"]) else NPC_MODELS_MALE
		n["model"] = pool[(i * 5 + 2) % pool.size()]
		npcs[i] = n
	print("ELDORIA_NPCS total=", npcs.size(), " unique_names=", used_names.size())

func _update_npcs(delta: float) -> void:
	if npcs.is_empty():
		return
	# Fiscal: a lógica dos 100 NPCs roda em metades alternadas (cada
	# um pensa a cada 2 frames com delta dobrado); quem tem corpo em
	# cena anda suave todo frame. Longe ninguém percebe, perto não muda.
	npc_flip = not npc_flip
	var rng_points := [Vector3(CITY_CENTER.x, 3.0, CITY_CENTER.z), Vector3(246, 3.0, 34), Vector3(420, 3.0, 70)]
	for i in npcs.size():
		var n: Dictionary = npcs[i]
		var has_body: bool = n["node"] != null
		if not has_body and (i % 2 == 0) != npc_flip:
			continue
		var step := delta if has_body else delta * 2.0
		var pos: Vector3 = n["pos"]
		var target: Vector3 = n["target"]
		if float(n["wait"]) > 0.0:
			n["wait"] = float(n["wait"]) - step
		elif pos.distance_squared_to(target) < 1.44:
			var pick := randf()
			if pick < 0.55:
				var ang := randf_range(0.0, TAU)
				var rad := randf_range(10.0, 80.0)  # alvo nunca dentro da fonte
				n["target"] = Vector3(CITY_CENTER.x + cos(ang) * rad, 3.0, CITY_CENTER.z + sin(ang) * rad)
			elif pick < 0.8:
				n["target"] = n["home"]
			else:
				n["target"] = rng_points[randi_range(0, rng_points.size() - 1)] + Vector3(randf_range(9, 14) * (1.0 if randf() < 0.5 else -1.0), 0, randf_range(-8, 8))
			n["wait"] = randf_range(1.5, 6.0)
		else:
			var dir := (target - pos)
			dir.y = 0.0
			pos += dir.normalized() * float(n["speed"]) * step
			# Contorna a fonte: NPC nunca atravessa a bacia.
			var fd := Vector2(pos.x - CITY_CENTER.x, pos.z - CITY_CENTER.z)
			if fd.length() < 6.1 and fd.length() > 0.01:
				pos.x = CITY_CENTER.x + fd.normalized().x * 6.1
				pos.z = CITY_CENTER.z + fd.normalized().y * 6.1
			n["pos"] = pos
			n["yaw"] = atan2(dir.x, dir.z)
		npcs[i] = n
	npc_timer -= delta
	if npc_timer <= 0.0:
		npc_timer = 0.8
		_refresh_npc_pool()
	# Anima só os corpos ativos (pool), não varre os 100.
	for i in npc_active:
		var n: Dictionary = npcs[i]
		if n["node"] == null or not is_instance_valid(n["node"]):
			continue
		var pos: Vector3 = n["pos"]
		var moving := float(n["wait"]) <= 0.0
		var node := n["node"] as Node3D
		var dist_p := player.global_position.distance_to(pos) if player != null else 0.0
		node.visible = camera == null or player == null or dist_p < 12.0 or camera.is_position_in_frustum(pos + Vector3(0, 1.2, 0))
		if not node.visible:
			continue
		node.global_position = pos
		node.rotation.x = 0.0
		node.rotation.z = 0.0
		node.rotation.y = lerp_angle(node.rotation.y, float(n.get("yaw", 0.0)) + PI, clampf(delta * 6.0, 0.0, 1.0))
		if node.has_meta("anim"):
			var ap := node.get_meta("anim") as AnimationPlayer
			var want := "Walk" if moving else "Idle"
			if ap != null and str(node.get_meta("anim_state")) != want and ap.has_animation(want):
				node.set_meta("anim_state", want)
				ap.play(want, 0.25)
			if ap != null:
				ap.speed_scale = (clampf(float(n["speed"]) / 1.55, 0.7, 1.35) if moving else 1.0) * (0.45 if dist_p > 34.0 else 1.0)

func _refresh_npc_pool() -> void:
	if player == null:
		return
	var order: Array = []
	for i in npcs.size():
		order.append([player.global_position.distance_squared_to(npcs[i]["pos"]), i])
	order.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var active_max: int = [7, 11, 16][quality]
	nearest_npc = {}
	npc_active.clear()
	for rank in order.size():
		var i: int = order[rank][1]
		var n: Dictionary = npcs[i]
		var dist := sqrt(float(order[rank][0]))
		if rank == 0 and dist < 4.0:
			nearest_npc = n
		# Histerese: quem já tem corpo fica um pouco mais (evita
		# criar/apagar corpo VRoid toda hora na borda do pool).
		var has_body: bool = n["node"] != null
		var rank_max := active_max + (3 if has_body else 0)
		var dist_max := float([52.0, 72.0, 95.0][quality]) * (1.3 if has_body else 1.0)
		var should: bool = rank < rank_max and dist < dist_max
		if should and n["node"] == null:
			var node := _npc_anime_body(n)
			if node != null:
				node.global_position = n["pos"]
				add_child(node)
				n["node"] = node
				npcs[i] = n
		elif not should and n["node"] != null:
			if is_instance_valid(n["node"]):
				(n["node"] as Node3D).queue_free()
			n["node"] = null
			npcs[i] = n
	for i in npcs.size():
		if npcs[i]["node"] != null:
			npc_active.append(i)
	if talk_button != null:
		talk_button.visible = not nearest_npc.is_empty()

# ---------- Mobs pacíficos / floresta ----------
func _mob_visual(kind: String, tint: Color) -> Node3D:
	var model: Node3D = null
	# Cavalos escolhidos pelo Ryan: 1 guerra marrom com sela (montar),
	# 2 castanho de crina loira solto na vila.
	var file_name: String = {"horse": "horse_war.glb", "horse_vila": "horse_vila.glb"}.get(kind, "mob_" + kind + ".glb")
	if mob_scene_cache.has(kind):
		model = (mob_scene_cache[kind] as Node3D).duplicate() as Node3D
	else:
		var fresh := _load_glb_scene(file_name)
		if fresh != null:
			_merge_model_surfaces(fresh)
			mob_scene_cache[kind] = fresh
			model = fresh.duplicate() as Node3D
	if model != null:
		var aabb := _node_aabb(model)
		var target_h = {"deer": 1.55, "rabbit": 0.5, "fox": 0.75, "sheep": 0.95, "chicken": 0.55, "wolf": 0.95, "horse": 2.05, "horse_vila": 2.0}.get(kind, 1.0)
		# Modelos Poly Pizza vêm em centímetros; os cavalos novos, em metros.
		var unit := 100.0 if aabb.size.y > 10.0 else 1.0
		var s := float(target_h) / maxf(aabb.size.y * unit, 0.01)
		var holder := Node3D.new()
		model.scale = Vector3.ONE * s
		model.position = Vector3(-aabb.get_center().x * s * unit, -aabb.position.y * s * unit, -aabb.get_center().z * s * unit)
		var mob_range: float = {"rabbit": 55.0, "chicken": 55.0, "fox": 75.0, "sheep": 90.0, "wolf": 95.0, "deer": 110.0, "horse": 140.0, "horse_vila": 140.0}.get(kind, 90.0)
		var stack2: Array[Node] = [model]
		while not stack2.is_empty():
			var nd: Node = stack2.pop_back()
			if nd is MeshInstance3D:
				(nd as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				(nd as MeshInstance3D).visibility_range_end = mob_range
			for ch in nd.get_children():
				stack2.append(ch)
		holder.add_child(model)
		var ap := _find_anim_player(model)
		if ap != null:
			holder.set_meta("anim", ap)
			_play_mob_anim(holder, "Idle")
		return holder
	# Corpo procedural detalhado (fallback se o modelo não baixar).
	var root := Node3D.new()
	var body_m := _mat(tint, 0.9)
	var dark := _mat(tint.darkened(0.35), 0.92)
	var sizes := {"deer": Vector3(0.55, 0.62, 1.25), "rabbit": Vector3(0.32, 0.34, 0.55), "fox": Vector3(0.4, 0.42, 0.95), "sheep": Vector3(0.62, 0.66, 1.05), "chicken": Vector3(0.34, 0.42, 0.55), "wolf": Vector3(0.48, 0.55, 1.15), "horse": Vector3(0.62, 0.78, 1.85)}
	var bs: Vector3 = sizes.get(kind, Vector3(0.5, 0.5, 1.0))
	var leg_h = {"deer": 0.85, "rabbit": 0.18, "fox": 0.42, "sheep": 0.45, "chicken": 0.22, "wolf": 0.55, "horse": 0.95}.get(kind, 0.5)
	var body_y := float(leg_h) + bs.y * 0.5
	var body := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 18
	sm.rings = 12
	sm.material = _mat(Color(0.94, 0.92, 0.88), 0.95) if kind == "sheep" else body_m
	body.mesh = sm
	body.scale = bs  # build 178: era bs*2 e virava oval gigante sem cabeça
	body.position.y = body_y
	root.add_child(body)
	var legs: Array = []
	for lx in [-bs.x * 0.32, bs.x * 0.32]:
		for lz in [-bs.z * 0.36, bs.z * 0.36]:
			var hip := Node3D.new()
			hip.position = Vector3(lx, float(leg_h), lz)
			root.add_child(hip)
			_cylinder(hip, Vector3(0, -float(leg_h) * 0.5, 0), 0.055 if kind != "horse" else 0.085, float(leg_h), dark, 10)
			legs.append(hip)
	var head := Node3D.new()
	head.position = Vector3(0, body_y + bs.y * 0.55, bs.z * 0.62)
	var neck := _cylinder(root, Vector3(0, body_y + bs.y * 0.30, bs.z * 0.48), bs.x * 0.20, bs.y * 0.75, body_m, 10)
	neck.rotation.x = 0.55
	root.add_child(head)
	var skull := MeshInstance3D.new()
	var skm := SphereMesh.new()
	skm.radius = bs.x * 0.42
	skm.height = bs.x * 0.9
	skm.radial_segments = 16
	skm.rings = 10
	skm.material = body_m
	skull.mesh = skm
	head.add_child(skull)
	for ex2 in [-bs.x * 0.20, bs.x * 0.20]:
		var eye := MeshInstance3D.new()
		var em2 := SphereMesh.new(); em2.radius = 0.035; em2.height = 0.07; em2.radial_segments = 8; em2.rings = 6
		em2.material = _mat(Color(0.05, 0.04, 0.04), 0.4)
		eye.mesh = em2; eye.position = Vector3(ex2, bs.x * 0.10, bs.x * 0.38)
		head.add_child(eye)
	_box(head, Vector3(0, -bs.x * 0.12, bs.x * 0.5), Vector3(bs.x * 0.5, bs.x * 0.42, bs.x * 0.85), dark)
	for ex in [-bs.x * 0.3, bs.x * 0.3]:
		var ear := MeshInstance3D.new()
		var em := CylinderMesh.new()
		em.top_radius = 0.01
		em.bottom_radius = bs.x * 0.16
		em.height = bs.x * (1.5 if kind == "rabbit" else 0.65)
		em.radial_segments = 10
		em.material = dark
		ear.mesh = em
		ear.position = Vector3(ex, bs.x * 0.55, -bs.x * 0.1)
		ear.rotation.z = -signf(ex) * 0.25
		head.add_child(ear)
	if kind == "deer":
		for ax in [-0.16, 0.16]:
			var antler := _cylinder(head, Vector3(ax, 0.42, -0.08), 0.03, 0.75, _mat(Color(0.72, 0.6, 0.42), 0.9), 8)
			antler.rotation.z = -signf(ax) * 0.5
			var branch := _cylinder(head, Vector3(ax * 1.9, 0.62, -0.08), 0.02, 0.42, _mat(Color(0.72, 0.6, 0.42), 0.9), 8)
			branch.rotation.z = -signf(ax) * 1.0
	if kind == "chicken":
		_box(head, Vector3(0, 0.24, 0.05), Vector3(0.08, 0.2, 0.28), _mat(Color(0.85, 0.18, 0.14), 0.7))
		var beak := MeshInstance3D.new()
		var bm2 := CylinderMesh.new()
		bm2.top_radius = 0.0
		bm2.bottom_radius = 0.07
		bm2.height = 0.24
		bm2.radial_segments = 8
		bm2.material = _mat(Color(0.95, 0.65, 0.15), 0.7)
		beak.mesh = bm2
		beak.rotation.x = PI * 0.5
		beak.position = Vector3(0, -0.02, 0.34)
		head.add_child(beak)
	var tail := _cylinder(root, Vector3(0, body_y + bs.y * 0.25, -bs.z * 0.62), 0.07, bs.z * 0.55, dark, 10)
	tail.rotation.x = 0.9
	if kind == "horse":
		_box(root, Vector3(0, body_y + bs.y * 0.62, bs.z * 0.18), Vector3(0.16, 0.55, 0.9), _mat(Color(0.16, 0.1, 0.07), 0.95))
		_box(root, Vector3(0, body_y + bs.y * 0.52, -0.05), Vector3(0.72, 0.16, 0.72), _mat(Color(0.45, 0.22, 0.12), 0.85))
		_box(root, Vector3(0, body_y + bs.y * 0.42, -0.05), Vector3(0.84, 0.1, 0.84), _mat(Color(0.65, 0.18, 0.2), 0.85))
	root.set_meta("legs", legs)
	root.set_meta("head", head)
	return root


func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var found := _find_anim_player(child)
		if found != null:
			return found
	return null

func _play_mob_anim(holder: Node3D, want: String) -> void:
	if holder == null or not holder.has_meta("anim"):
		return
	var ap := holder.get_meta("anim") as AnimationPlayer
	if ap == null:
		return
	var pick := ""
	for anim_name in ap.get_animation_list():
		var short := str(anim_name).split("|")[-1]
		if short == want:
			pick = str(anim_name)
			break
	if pick == "" and want == "Gallop":
		_play_mob_anim(holder, "Run")
		return
	if pick != "" and ap.current_animation != pick:
		var anim := ap.get_animation(pick)
		if anim != null:
			anim.loop_mode = Animation.LOOP_LINEAR
		ap.play(pick, 0.25)

func _build_mobs() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 777001
	var plan := [
		["deer", 8, Color(0.62, 0.44, 0.3)], ["rabbit", 10, Color(0.78, 0.74, 0.7)],
		["fox", 5, Color(0.85, 0.45, 0.18)], ["sheep", 8, Color(0.6, 0.52, 0.44)],
		["chicken", 8, Color(0.95, 0.92, 0.86)], ["wolf", 4, Color(0.42, 0.44, 0.48)],
	]
	for entry in plan:
		for i in int(entry[1]):
			var kind: String = entry[0]
			var pos := Vector3.ZERO
			for attempt in 30:
				if kind in ["sheep", "chicken"]:
					pos = Vector3(rng.randf_range(210.0, 300.0), 0, rng.randf_range(-40.0, 110.0))
				else:
					pos = Vector3(rng.randf_range(-150.0, 190.0), 0, rng.randf_range(-130.0, 95.0))
				var h := ground_height_at(pos.x, pos.z)
				if h > 0.8 and h < 12.0 and absf(pos.x - river_x(pos.z)) > 8.0:
					pos.y = h
					break
			var node := _mob_visual(kind, entry[2])
			node.global_position = pos
			add_child(node)
			mobs.append({"kind": kind, "node": node, "pos": pos, "home": pos, "target": pos,
				"wait": rng.randf_range(0.0, 3.0), "hp": 40.0 if kind == "wolf" else 25.0,
				"phase": rng.randf_range(0.0, TAU), "yaw": rng.randf_range(0.0, TAU), "dead": 0.0})
			await _loading_yield()
	print("ELDORIA_MOBS total=", mobs.size())

func _update_mobs(delta: float) -> void:
	var base_delta := delta
	var t := Time.get_ticks_msec() * 0.001
	for i in mobs.size():
		delta = base_delta
		var m: Dictionary = mobs[i]
		var node := m["node"] as Node3D
		if not is_instance_valid(node):
			continue
		if float(m["dead"]) > 0.0:
			m["dead"] = float(m["dead"]) - delta
			node.rotation.z = lerpf(node.rotation.z, PI * 0.5, delta * 4.0)
			if float(m["dead"]) <= 0.0:
				m["hp"] = 40.0 if m["kind"] == "wolf" else 25.0
				m["pos"] = m["home"]
				node.rotation.z = 0.0
			mobs[i] = m
			continue
		var pos: Vector3 = m["pos"]
		var dist_player := player.global_position.distance_to(pos) if player != null else 999.0
		# Corte de visão (ideia do Ryan): fora do campo da câmera, desliga.
		node.visible = dist_player < 150.0 and (camera == null or dist_player < 14.0 or camera.is_position_in_frustum(pos + Vector3(0, 1.0, 0)))
		# Longe ou fora da tela: pensa a ~5 Hz (delta acumulado, o
		# bicho continua andando o mesmo tanto, só decide menos vezes).
		var step := delta
		if not node.visible or dist_player > 55.0:
			m["acc"] = float(m.get("acc", 0.0)) + delta
			if float(m["acc"]) < 0.2:
				mobs[i] = m
				continue
			step = float(m["acc"])
			m["acc"] = 0.0
			delta = step
		if node.has_meta("anim"):
			var spd_now := 0.0
			_play_mob_anim(node, "Gallop" if dist_player < 7.0 and m["kind"] in ["rabbit", "deer", "chicken"] else ("Walk" if float(m["wait"]) <= 0.0 else "Idle"))
		var flee := dist_player < (7.0 if m["kind"] in ["rabbit", "deer", "chicken"] else 0.0)
		var speed := 0.0
		if flee:
			var away := (pos - player.global_position)
			away.y = 0.0
			pos += away.normalized() * 4.6 * delta
			m["yaw"] = atan2(away.x, away.z)
			speed = 4.6
		elif float(m["wait"]) > 0.0:
			m["wait"] = float(m["wait"]) - delta
		elif pos.distance_to(m["target"]) < 1.0:
			var wander := 9.0 if m["kind"] == "horse_vila" else 26.0
			m["target"] = m["home"] + Vector3(randf_range(-wander, wander), 0, randf_range(-wander, wander))
			m["wait"] = randf_range(1.0, 5.0)
		else:
			var dir: Vector3 = (m["target"] as Vector3) - pos
			dir.y = 0.0
			pos += dir.normalized() * 1.5 * delta
			m["yaw"] = atan2(dir.x, dir.z)
			speed = 1.5
		# Nenhum animal atravessa/deita na fonte (Ryan, build 177).
		var mfd := Vector2(pos.x - CITY_CENTER.x, pos.z - CITY_CENTER.z)
		var mmin := 7.0 if m["kind"] in ["horse_vila", "horse"] else 6.0
		if mfd.length() < mmin and mfd.length() > 0.01:
			pos.x = CITY_CENTER.x + mfd.normalized().x * mmin
			pos.z = CITY_CENTER.z + mfd.normalized().y * mmin
			m["target"] = m["home"]
		pos.y = ground_height_at(pos.x, pos.z)
		m["pos"] = pos
		node.global_position = pos
		node.rotation.y = lerp_angle(node.rotation.y, float(m["yaw"]), clampf(delta * 5.0, 0.0, 1.0))
		if node.has_meta("legs"):
			var legs: Array = node.get_meta("legs")
			var swing := sin(t * (9.0 if speed > 3.0 else 6.0) + float(m["phase"])) * clampf(speed * 0.16, 0.0, 0.65)
			for li in legs.size():
				(legs[li] as Node3D).rotation.x = swing if li % 2 == 0 else -swing
			var head := node.get_meta("head") as Node3D
			if head != null:
				head.rotation.x = 0.55 if speed < 0.1 and m["kind"] in ["deer", "sheep", "rabbit"] else sin(t * 2.2 + float(m["phase"])) * 0.08
		mobs[i] = m

func _expansion_attack() -> void:
	if player == null:
		return
	var best: Dictionary = {}
	var best_d := 4.2 if weapon_index == 0 else 26.0
	for i in mobs.size():
		var m: Dictionary = mobs[i]
		if float(m["dead"]) > 0.0:
			continue
		var to: Vector3 = (m["pos"] as Vector3) - player.global_position
		var d := to.length()
		if d < best_d and to.normalized().dot(facing) > 0.35:
			best = m
			best_d = d
	if not boss.is_empty() and float(boss.get("hp", 0.0)) > 0.0:
		var to_boss: Vector3 = (boss["pos"] as Vector3) - player.global_position
		if to_boss.length() < best_d + 2.5 and to_boss.normalized().dot(facing) > 0.2:
			_damage_boss([18.0, 26.0, 22.0][weapon_index] * dmg_mult)
			return
	if best.is_empty():
		return
	var dmg: float = [18.0, 26.0, 22.0][weapon_index] * dmg_mult
	_damage_mob(best, dmg)

func _mob_name(kind: String) -> String:
	return {"deer": "cervo", "rabbit": "coelho", "fox": "raposa", "sheep": "ovelha", "chicken": "galinha", "wolf": "lobo"}.get(kind, kind)

# ---------- Locomoção: cavalo, barco, impulso mágico, itens ----------
## Doca de verdade: tábuas separadas com cor variada, vigas laterais,
## postes na água e corda — nada de caixa marrom chapada.
func _build_dock(start: Vector3, dir: Vector3, length: float) -> void:
	var dock := Node3D.new()
	dock.position = start
	dock.rotation.y = atan2(dir.x, dir.z)
	add_child(dock)
	var woods := [_mat(Color(0.56, 0.41, 0.26), 0.92), _mat(Color(0.47, 0.34, 0.21), 0.94), _mat(Color(0.62, 0.46, 0.30), 0.9)]
	var planks := int(length / 0.62)
	for i in planks:
		_box(dock, Vector3(0, 0, i * 0.62), Vector3(3.6, 0.16, 0.52), woods[i % 3])
	for side in [-1.65, 1.65]:
		_box(dock, Vector3(side, -0.22, length * 0.5), Vector3(0.28, 0.34, length), woods[1])
		for pi in range(0, int(length), 4):
			_cylinder(dock, Vector3(side, -0.9, float(pi) + 0.6), 0.17, 2.4, woods[1], 10)
			_cylinder(dock, Vector3(side, 0.55, float(pi) + 0.6), 0.11, 1.1, woods[0], 10)
	_add_static_box(dock, Vector3(0, -0.05, length * 0.5), Vector3(3.6, 0.3, length))

## Item coletavel reconhecivel (build 190): nada de esfera/oval rosa
## solta na grama. Frasco, maca, toras, lingote e erva com forma propria.
func _item_visual(kind: String, col: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "item_" + kind
	if kind == "moedas":
		for i in 3:
			var coin := _cylinder(root, Vector3((i - 1) * 0.16, (i % 2) * 0.08, 0), 0.24, 0.07, _mat(col, 0.28, 0.75), 20)
			coin.rotation.x = PI * 0.5
			coin.rotation.z = i * 0.35
	elif kind == "pocoes":
		var glass := _mat(Color(0.95, 0.45, 0.58, 0.82), 0.18, 0.55)
		glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var body := MeshInstance3D.new()
		var sm := SphereMesh.new(); sm.radius = 0.27; sm.height = 0.54; sm.radial_segments = 18; sm.rings = 12; sm.material = glass
		body.mesh = sm; body.scale = Vector3(1.0, 1.12, 1.0); body.position.y = -0.05; root.add_child(body)
		_cylinder(root, Vector3(0, 0.34, 0), 0.10, 0.34, glass, 14)
		_cylinder(root, Vector3(0, 0.56, 0), 0.13, 0.14, _mat(Color(0.55, 0.38, 0.22), 0.9), 12)
		var shine := MeshInstance3D.new()
		var shm := SphereMesh.new(); shm.radius = 0.07; shm.height = 0.14; shm.radial_segments = 10; shm.rings = 6
		shm.material = _mat(Color(1, 1, 1), 0.2, 0.8); shine.mesh = shm; shine.position = Vector3(-0.11, 0.08, 0.22); root.add_child(shine)
	elif kind == "macas":
		var apple := MeshInstance3D.new()
		var am := SphereMesh.new(); am.radius = 0.27; am.height = 0.54; am.radial_segments = 18; am.rings = 12; am.material = _mat(col, 0.42, 0.22)
		apple.mesh = am; apple.scale = Vector3(1.0, 0.92, 1.0); root.add_child(apple)
		var stem := _cylinder(root, Vector3(0.03, 0.34, 0), 0.035, 0.28, _mat(Color(0.35, 0.22, 0.12), 0.9), 8)
		stem.rotation.z = -0.25
		var leaf := _box(root, Vector3(0.20, 0.42, 0), Vector3(0.34, 0.05, 0.18), _mat(Color(0.25, 0.68, 0.30), 0.8))
		leaf.rotation.z = 0.45
	elif kind == "cristais":
		for i in 3:
			var pm := PrismMesh.new(); pm.size = Vector3(0.30 - i * 0.05, 0.85 - i * 0.16, 0.30 - i * 0.05); pm.material = _mat(col, 0.2, 1.35)
			var shard := MeshInstance3D.new(); shard.mesh = pm
			shard.position = Vector3((i - 1) * 0.20, -0.05 + (i % 2) * 0.08, 0)
			shard.rotation.z = (i - 1) * 0.28; root.add_child(shard)
	elif kind == "madeira":
		for i in 3:
			var log := _cylinder(root, Vector3(0, -0.16 + (0.24 if i == 2 else 0.0), (i - 1) * 0.24 if i < 2 else 0.0), 0.13, 0.85, _mat(col, 0.92), 12)
			log.rotation.z = PI * 0.5
	elif kind == "ferro":
		_box(root, Vector3(0, -0.10, 0), Vector3(0.72, 0.24, 0.34), _mat(col, 0.35, 0.25))
		_box(root, Vector3(0, 0.10, 0), Vector3(0.56, 0.20, 0.28), _mat(col.lightened(0.18), 0.32, 0.3))
	else:  # erva
		for i in 7:
			var a := TAU * float(i) / 7.0
			var blade := _box(root, Vector3(cos(a) * 0.13, 0.12, sin(a) * 0.13), Vector3(0.07, 0.62, 0.03), _mat(col, 0.85, 0.18))
			blade.rotation = Vector3(sin(a) * 0.42, -a, cos(a) * 0.42)
	return root

func _build_locomotion_and_items() -> void:
	horse_node = _mob_visual("horse", Color(0.48, 0.3, 0.18))
	horse_pos.y = ground_height_at(horse_pos.x, horse_pos.z)
	horse_node.global_position = horse_pos
	horse_node.rotation.y = horse_yaw
	add_child(horse_node)
	_sign(horse_node, Vector3(0, 2.7, 0), "Cavalo — chegue perto e toque MONTAR", Color(1, 0.95, 0.8))
	# Cavalo castanho solto na vila (escolha do Ryan), pastando na praça.
	var vila := _mob_visual("horse_vila", Color(0.62, 0.4, 0.24))
	var vila_pos := Vector3(CITY_CENTER.x + 40.0, 0.0, CITY_CENTER.z - 34.0)  # pasto fora da praça/fonte
	vila_pos.y = ground_height_at(vila_pos.x, vila_pos.z)
	vila.global_position = vila_pos
	vila.rotation.y = 2.4
	add_child(vila)
	mobs.append({"kind": "horse_vila", "node": vila, "pos": vila_pos, "home": vila_pos,
		"target": vila_pos, "wait": 2.0, "hp": 60.0, "phase": 1.3, "yaw": 2.4, "dead": 0.0})
	# Barco na praia ao sul (doca simples) para cruzar o oceano.
	boat_node = Node3D.new()
	_extract_embedded_model("barco_cog.glb")
	var boat_model := _load_glb_scene("barco_cog.glb")
	if boat_model != null:
		var baabb := _node_aabb(boat_model)
		var bs2 := 10.5 / maxf(baabb.size.z, 0.01)
		boat_model.scale = Vector3.ONE * bs2
		boat_model.position = Vector3(-baabb.get_center().x * bs2, -baabb.position.y * bs2 - 0.55, -baabb.get_center().z * bs2)
		boat_node.add_child(boat_model)
	else:
		var hull_m := _mat(Color(0.45, 0.28, 0.15), 0.85)
		_box(boat_node, Vector3(0, 0.55, 0), Vector3(2.6, 1.0, 7.2), hull_m)
		_cylinder(boat_node, Vector3(0, 4.0, 0.4), 0.11, 6.4, _mat(Color(0.4, 0.27, 0.16), 0.9), 10)
		for si in 4:
			var sail_seg := _box(boat_node, Vector3(sin(float(si) * 0.7) * 0.22, 4.5, -1.28 + si * 0.85), Vector3(0.07, 4.4, 0.88), _mat(Color(0.96, 0.93, 0.85) if si % 2 == 0 else Color(0.72, 0.3, 0.24), 0.85))
			sail_seg.rotation.y = sin(float(si) * 0.7) * 0.18
	boat_pos.y = 0.05
	boat_node.global_position = boat_pos
	add_child(boat_node)
	_sign(boat_node, Vector3(0, 8.6, 0), "Barco — MONTAR para navegar", Color(0.85, 0.95, 1.0))
	_build_dock(Vector3(18.0, 0.75, 124.0), Vector3(0, 0, 1), 16.0)
	# Itens coletáveis espalhados (moedas, poções, maçãs, cristais).
	var rng := RandomNumberGenerator.new()
	rng.seed = 555
	var kinds := ["moedas", "pocoes", "macas", "cristais", "madeira", "ferro", "erva"]
	var cols := {"moedas": Color(1.0, 0.8, 0.2), "pocoes": Color(0.9, 0.25, 0.4), "macas": Color(0.85, 0.15, 0.15), "cristais": Color(0.45, 0.8, 1.0), "madeira": Color(0.55, 0.38, 0.22), "ferro": Color(0.62, 0.66, 0.72), "erva": Color(0.3, 0.8, 0.4)}
	for i in 64:
		var kind: String = kinds[i % kinds.size()]
		var pos: Vector3
		if i < 22:
			pos = Vector3(CITY_CENTER.x + rng.randf_range(-78, 78), 3.0, CITY_CENTER.z + rng.randf_range(-78, 78))
		else:
			pos = Vector3(rng.randf_range(-90, 210), 0, rng.randf_range(-60, 100))
			pos.y = ground_height_at(pos.x, pos.z)
			if pos.y < 0.7:
				continue
		var node := _item_visual(kind, cols[kind])
		node.global_position = pos + Vector3(0, 0.75, 0)
		add_child(node)
		items.append({"kind": kind, "node": node, "pos": node.global_position, "phase": rng.randf_range(0, TAU)})
	print("ELDORIA_ITEMS total=", items.size())

var status_timer := 0.0

func _show_status(text: String) -> void:
	if status_label == null:
		return
	status_label.modulate.a = 1.0
	status_label.text = text
	status_timer = 3.5

func _update_inventory_label() -> void:
	if inventory_label != null:
		inventory_label.text = "🪙 %d   🧪 %d   🍎 %d   💎 %d" % [inventory["moedas"], inventory["pocoes"], inventory["macas"], inventory["cristais"]]

func _build_expansion_hud() -> void:
	if hud_layer == null:
		return
	var root := hud_layer.get_child(0) as Control
	inventory_label = Label.new()
	inventory_label.position = Vector2(20, 158)
	inventory_label.add_theme_font_size_override("font_size", 19)
	inventory_label.add_theme_color_override("font_color", Color(1, 0.95, 0.8))
	inventory_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	inventory_label.add_theme_constant_override("shadow_offset_x", 2)
	inventory_label.add_theme_constant_override("shadow_offset_y", 2)
	root.add_child(inventory_label)
	_update_inventory_label()
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	col.position = Vector2(196, -226)
	col.add_theme_constant_override("separation", 10)
	root.add_child(col)
	mount_button = Button.new()
	mount_button.custom_minimum_size = Vector2(84, 72)
	_set_button_icon(mount_button, "montar", "Montar / desmontar")
	mount_button.add_theme_font_size_override("font_size", 20)
	mount_button.add_theme_stylebox_override("normal", _panel_style(Color(0.1, 0.3, 0.14, 0.7), 30))
	mount_button.visible = false
	mount_button.button_down.connect(func() -> void: _toggle_mount())
	col.add_child(mount_button)
	talk_button = Button.new()
	talk_button.custom_minimum_size = Vector2(84, 72)
	_set_button_icon(talk_button, "falar", "Falar")
	talk_button.add_theme_font_size_override("font_size", 20)
	talk_button.add_theme_stylebox_override("normal", _panel_style(Color(0.35, 0.22, 0.5, 0.7), 30))
	talk_button.visible = false
	talk_button.button_down.connect(func() -> void: _talk_to_npc())
	col.add_child(talk_button)
	var dash := Button.new()
	dash.custom_minimum_size = Vector2(84, 72)
	_set_button_icon(dash, "impulso", "Impulso do Véu")
	dash.add_theme_font_size_override("font_size", 19)
	dash.add_theme_stylebox_override("normal", _panel_style(Color(0.12, 0.3, 0.62, 0.7), 30))
	dash.button_down.connect(func() -> void: _magic_dash())
	col.add_child(dash)
	dialogue_panel = PanelContainer.new()
	dialogue_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	dialogue_panel.position = Vector2(-330, -196)
	dialogue_panel.custom_minimum_size = Vector2(660, 0)
	dialogue_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.03, 0.06, 0.12, 0.88), 18))
	dialogue_panel.visible = false
	root.add_child(dialogue_panel)
	dialogue_label = Label.new()
	dialogue_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialogue_label.add_theme_font_size_override("font_size", 21)
	dialogue_panel.add_child(dialogue_label)

func _talk_to_npc() -> void:
	if nearest_npc.is_empty():
		return
	dialogue_label.text = "%s (%s)\n“%s”\n— %s, que %s." % [nearest_npc["name"], nearest_npc["role"], nearest_npc["line"], nearest_npc["name"], nearest_npc["trait"]] + _talk_quest_shop()
	if nearest_npc["role"] in ["Mercador", "Padeira", "Ferreiro", "Alquimista", "Tecelã", "Ourives"]:
		_open_shop()
	dialogue_panel.visible = true
	var tw := create_tween()
	tw.tween_interval(5.5)
	tw.tween_callback(func() -> void: dialogue_panel.visible = false)

func _magic_dash() -> void:
	if player == null or mounted != "" or mp_value < 12.0:
		if mp_value < 12.0:
			_show_status("Mana insuficiente para o Impulso do Véu ✨")
		return
	mp_value -= 12.0
	dash_timer = 0.5
	var target := player.global_position + facing * 13.0
	target.y = ground_height_at(target.x, target.z) + 0.6
	player.global_position = target
	vel_y = 1.5
	_show_status("Impulso do Véu! ✨")

func _toggle_mount() -> void:
	if mounted != "":
		var side := Vector3(cos(horse_yaw), 0, -sin(horse_yaw)) * 1.6
		player.global_position += side + Vector3(0, 0.4, 0)
		mounted = ""
		mount_button.text = "MONTAR"
		_show_status("Você desmontou.")
		return
	if player.global_position.distance_to(horse_pos) < 4.5:
		mounted = "horse"
		mount_button.text = "DESCER"
		_show_status("Montado! CORRER galopa. Toque DESCER para desmontar.")
	elif player.global_position.distance_to(boat_pos) < 6.5:
		mounted = "boat"
		mount_button.text = "DESCER"
		_show_status("No barco! Joystick navega — o oceano leva aos continentes.")
	# Teleporte de teste/screenshot.
	if shot_mode == "horse":
		mounted = "horse"
	elif shot_mode == "boat":
		mounted = "boat"

func _update_expansion(delta: float) -> void:
	_update_muse(delta)
	if not expansion_built or player == null:
		return
	_update_chunks(delta)
	_update_npcs(delta)
	_update_mobs(delta)
	_update_rpg(delta)
	var t := Time.get_ticks_msec() * 0.001
	# Itens girando/flutuando e coleta por proximidade.
	for i in range(items.size() - 1, -1, -1):
		var it: Dictionary = items[i]
		var node := it["node"] as Node3D
		if not is_instance_valid(node):
			items.remove_at(i)
			continue
		node.rotation.y += delta * 2.2
		node.position.y = (it["pos"] as Vector3).y + sin(t * 2.6 + float(it["phase"])) * 0.14
		if player.global_position.distance_to(it["pos"]) < 1.7:
			var kind: String = it["kind"]
			inventory[kind] = int(inventory[kind]) + (randi_range(3, 9) if kind == "moedas" else 1)
			_show_status("Pegou: " + {"moedas": "moedas 🪙", "pocoes": "poção 🧪", "macas": "maçã 🍎", "cristais": "cristal do Véu 💎", "madeira": "madeira 🪵", "ferro": "ferro ⛏️", "erva": "erva 🌿"}.get(kind, kind))
			_update_inventory_label()
			node.queue_free()
			items.remove_at(i)
	# Botão montar aparece perto do cavalo/barco (ou sempre, se montado).
	if mount_button != null:
		mount_button.visible = mounted != "" or player.global_position.distance_to(horse_pos) < 5.0 or player.global_position.distance_to(boat_pos) < 7.5
	# Cavalo parado pastando quando sem cavaleiro.
	if mounted != "horse" and horse_node != null:
		if horse_node.has_meta("head"):
			(horse_node.get_meta("head") as Node3D).rotation.x = 0.5 + sin(t * 0.7) * 0.16
	if mounted == "boat" and boat_node != null:
		boat_node.position.y = 0.05 + sin(t * 1.1) * 0.09
		boat_node.rotation.z = sin(t * 0.9) * 0.025

## Modelos dignos embutidos no APK (cavalos escolhidos pelo Ryan e ovelha):
## extrai do .b64 para o cache na primeira vez — nunca aparece blob oval
## esperando download, nem sem internet.
func _extract_embedded_model(file_name: String) -> void:
	var dest := CONTENT_FILES_DIR + file_name
	if FileAccess.file_exists(dest):
		return
	var b64_path := "res://content/files/" + file_name + ".gz.b64"
	var gz := true
	if not FileAccess.file_exists(b64_path):
		b64_path = "res://content/files/" + file_name + ".b64"
		gz = false
	if not FileAccess.file_exists(b64_path):
		return
	DirAccess.make_dir_recursive_absolute(CONTENT_FILES_DIR)
	var decoded := Marshalls.base64_to_raw(FileAccess.get_file_as_string(b64_path))
	if gz:
		decoded = decoded.decompress_dynamic(16 * 1024 * 1024, FileAccess.COMPRESSION_GZIP)
	if decoded.size() < 1024:
		return
	var out := FileAccess.open(dest, FileAccess.WRITE)
	if out != null:
		out.store_buffer(decoded)
		out.close()
	print("ELDORIA_EMBEDDED ", file_name, " bytes=", decoded.size())

func _build_expansion() -> void:
	if expansion_built:
		return
	expansion_built = true
	for embedded in ["horse_war.glb", "horse_vila.glb", "mob_sheep.glb", "guardiao_dragao.glb", "mob_deer.glb", "barco_cog.glb", "fonte_praca.glb", "medieval_pack.glb"]:
		_extract_embedded_model(embedded)
		await _loading_yield()
	# Oceano gigante (o vale tinha só a faixa sul).
	var ocean := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(7000.0, 7000.0)
	plane.subdivide_width = 8
	plane.subdivide_depth = 8
	ocean.mesh = plane
	ocean.material_override = _water_material(Color(0.01, 0.2, 0.52, 1), Color(0.08, 0.52, 0.9, 1))
	ocean.position = Vector3(600.0, -0.12, 900.0)
	ocean.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ocean)
	# Silhuetas dos continentes distantes no horizonte (fases futuras):
	# floresta a oeste, deserto a leste, fadas a noroeste, anões ao norte.
	var silhouettes := [
		[Vector3(-2600, 0, -600), Color(0.16, 0.38, 0.22), "Continente da Floresta"],
		[Vector3(2900, 0, -300), Color(0.85, 0.68, 0.4), "Continente do Deserto"],
		[Vector3(-1900, 0, -2400), Color(0.45, 0.75, 0.6), "Floresta das Fadas"],
		[Vector3(300, 0, -3000), Color(0.5, 0.52, 0.58), "Montanhas dos Anões"],
	]
	for s in silhouettes:
		var pos: Vector3 = s[0]
		for i in 7:
			var cone := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 40.0
			cm.bottom_radius = randf_range(420.0, 760.0)
			cm.height = randf_range(190.0, 380.0)
			cm.radial_segments = 12
			cm.material = _mat(s[1], 1.0)
			cone.mesh = cm
			cone.position = pos + Vector3(randf_range(-650, 650), cm.height * 0.32, randf_range(-350, 350))
			cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(cone)
		_sign(self, pos + Vector3(0, 430, 0), s[2], Color(1, 1, 1, 0.85))
	await _loading_yield(true)
	_set_loading_progress(87.0, "Levantando Lume do Porto…")
	await _build_city()
	_set_loading_progress(90.0, "Chamando os moradores da cidade…")
	await _loading_yield(true)
	await _build_npcs()
	_set_loading_progress(93.0, "Acordando os animais e criaturas…")
	await _loading_yield(true)
	await _build_mobs()
	_set_loading_progress(95.0, "Preparando cavalo, barco e itens…")
	await _loading_yield(true)
	_build_locomotion_and_items()
	_set_loading_progress(96.0, "Preparando conversa, chat e comandos…")
	await _loading_yield(true)
	_build_expansion_hud()
	_build_chat()
	await _loading_yield(true)
	_rpg_panel_build()
	_build_boss()
	_set_loading_progress(98.0, "Carregando os pedaços do mapa…")
	_load_progress()
	await _loading_yield(true)
	# Chunks iniciais ao redor do spawn e da cidade (sem esperar andar).
	chunk_timer = 0.0
	_update_chunks(0.0)
	for i in 40:
		if chunk_queue.is_empty():
			break
		var c: Vector2i = chunk_queue.pop_front()
		_build_chunk(c.x, c.y)
		_set_loading_progress(98.0 + float(i + 1) / 40.0)
		if i % 2 == 1:
			await _loading_yield()
	print("ELDORIA_EXPANSION chunks=", chunks.size(), " npcs=", npcs.size(), " mobs=", mobs.size(), " items=", items.size())
	if OS.get_environment("ELDORIA_CHAT_TEST") == "1":
		chat_panel.visible = true
		for cmd in ["/help", "/play", "/adm", "/play", "/play1", "/adm", "/play day", "/eldoria", "/item moeda 50", "/xp 120", "/codigo ELDORIA", "/muse", "/mensagem Aviso de teste", "/spawn lobo", "/list play"]:
			_chat_command(cmd)
		print("ELDORIA_CHAT_TEST admin=", admin_unlocked, " coins=", inventory["moedas"], " level=", level_value, " muse=", muse_companion != null, " mobs=", mobs.size())
	if shot_mode in ["city", "horse", "boat", "world", "animwalk", "animrun", "animidle", "medieval", "poco", "ferreiro", "rua", "carroca", "fogueira", "geral"]:
		_expansion_shot_setup()

func _expansion_shot_setup() -> void:
	day_time = 10.0
	if shot_mode == "city":
		player.global_position = Vector3(CITY_CENTER.x - 16.0, 3.6, CITY_CENTER.z + 20.0)
		cam_yaw = -2.2
		cam_dist = 11.0
		cam_pitch = 0.34
		cam_dist = 9.0
	elif shot_mode == "medieval":
		player.global_position = Vector3(CITY_CENTER.x - 16.0, 3.6, CITY_CENTER.z + 22.0)
		cam_yaw = 3.14
		cam_pitch = 0.26
		cam_dist = 5.5
	elif shot_mode == "poco":
		player.global_position = Vector3(CITY_CENTER.x - 11.0, 3.6, CITY_CENTER.z - 20.0)
		cam_yaw = 1.57
		cam_pitch = 0.26
		cam_dist = 6.5
	elif shot_mode == "ferreiro":
		player.global_position = Vector3(CITY_CENTER.x - 21.0, 3.6, CITY_CENTER.z - 12.0)
		cam_yaw = 0.8
		cam_pitch = 0.28
		cam_dist = 5.5
	elif shot_mode == "rua":
		player.global_position = Vector3(CITY_CENTER.x - 34.0, 3.6, CITY_CENTER.z)
		cam_yaw = -1.57
		cam_pitch = 0.3
		cam_dist = 9.0
	elif shot_mode == "carroca":
		player.global_position = Vector3(CITY_CENTER.x - 19.0, 3.6, CITY_CENTER.z + 11.0)
		cam_yaw = 2.0
		cam_pitch = 0.3
		cam_dist = 8.0
	elif shot_mode == "fogueira":
		player.global_position = Vector3(CITY_CENTER.x + 35.0, 3.6, CITY_CENTER.z - 14.0)
		cam_yaw = 0.67
		cam_pitch = 0.3
		cam_dist = 6.5
	elif shot_mode == "geral":
		fly_mode = true
		player.global_position = Vector3(CITY_CENTER.x - 38.0, 26.0, CITY_CENTER.z + 48.0)
		cam_yaw = -0.67
		cam_pitch = 0.8
		cam_dist = 15.0
	elif shot_mode == "horse":
		player.global_position = horse_pos + Vector3(0, 1.9, 0)
		mounted = "horse"
		cam_yaw = 2.6
		cam_dist = 8.0
	elif shot_mode == "boat":
		boat_pos = Vector3(18.0, 0.05, 210.0)
		boat_node.global_position = boat_pos
		player.global_position = boat_pos + Vector3(0, 1.6, 0)
		mounted = "boat"
		cam_yaw = 3.1
		cam_dist = 11.0
	elif shot_mode in ["animwalk", "animrun", "animidle"]:
		player.global_position = Vector3(SPAWN.x, height_at(SPAWN.x, SPAWN.z) + 0.4, SPAWN.z)
		facing = Vector3(1, 0, 0)
		cam_yaw = 1.57
		cam_pitch = 0.12
		cam_dist = 4.6
		var anim_name := "Walk" if shot_mode == "animwalk" else ("Run" if shot_mode == "animrun" else "Idle")
		if hero_anim != null:
			hero_anim.play(anim_name)
			hero_anim.seek(float(OS.get_environment("ELDORIA_ANIM_T")), true)
			hero_anim.speed_scale = 0.0
			hero_anim_state = anim_name
	elif shot_mode == "world":
		player.global_position = Vector3(180.0, 60.0, 190.0)
		cam_yaw = -2.35
		cam_pitch = 0.62
		cam_dist = 14.0
	vel_y = 0.0

# ---------- Chat do jogo + comandos de admin ----------
# Chat local funcional (preparado para online: mensagens passam por
# _chat_receive, que depois pode vir do servidor). Admin desbloqueia
# por sequência secreta de comandos — não aparece em nenhum menu.
var chat_panel: PanelContainer
var chat_history: Label
var chat_input: LineEdit
var chat_lines: Array[String] = []
# Fase de criação: comandos livres (pedido do Ryan). Na versão
# final/online volta a sequência secreta — basta trocar para false.
const DEV_ADMIN_FREE := true
var dev_admin_free := DEV_ADMIN_FREE  # var p/ teste simular player comum
var admin_unlocked := DEV_ADMIN_FREE
var admin_seq: Array[String] = []
var admin_seq_time := 0.0
var fly_mode := false
var landing_mode := false
var chat_blocked_all := false  # /bloquear chat (sem nome): todo mundo
var chat_blocked_players: Dictionary = {}
var simulated_players: Dictionary = {}  # nome -> Vector3 (teste offline; online usa o servidor)  # /bloquear chat [nome]: só aquele player  # /dsvoar: desce devagar até pousar
var speed_mult := 1.0
var invincible := false

func _build_chat() -> void:
	if hud_layer == null or chat_panel != null:
		return
	var root := hud_layer.get_child(0) as Control
	var btn := Button.new()
	btn.set_anchors_preset(Control.PRESET_TOP_LEFT)
	btn.position = Vector2(18, 196)
	btn.custom_minimum_size = Vector2(72, 60)
	_set_button_icon(btn, "chat", "Chat")
	btn.add_theme_font_size_override("font_size", 20)
	btn.add_theme_stylebox_override("normal", _panel_style(Color(0.04, 0.1, 0.18, 0.66), 26))
	btn.pressed.connect(func() -> void:
		chat_panel.visible = not chat_panel.visible
		if chat_panel.visible:
			chat_input.grab_focus())
	root.add_child(btn)
	chat_panel = PanelContainer.new()
	chat_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	# Tamanho FIXO (build 178): mensagem acumulando não empurra mais
	# o campo de digitar para fora da tela.
	chat_panel.position = Vector2(104, 84)
	chat_panel.size = Vector2(560, 430)
	chat_panel.custom_minimum_size = Vector2(560, 430)
	chat_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.02, 0.05, 0.1, 0.88), 18))
	chat_panel.visible = false
	root.add_child(chat_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	chat_panel.add_child(vb)
	var header := HBoxContainer.new()
	vb.add_child(header)
	var title := Label.new()
	title.text = "Chat de Eldoria"
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(1.0, 0.9, 0.62))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(56, 48)
	close_btn.add_theme_font_size_override("font_size", 24)
	close_btn.add_theme_stylebox_override("normal", _panel_style(Color(0.55, 0.16, 0.16, 0.9), 14))
	close_btn.pressed.connect(func() -> void: _close_chat())
	header.add_child(close_btn)
	var chat_scroll := ScrollContainer.new()
	chat_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chat_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(chat_scroll)
	chat_panel.set_meta("scroll", chat_scroll)
	chat_history = Label.new()
	chat_history.custom_minimum_size = Vector2(480, 0)
	chat_history.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chat_history.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	chat_history.add_theme_font_size_override("font_size", 17)
	chat_scroll.add_child(chat_history)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vb.add_child(row)
	chat_input = LineEdit.new()
	chat_input.placeholder_text = "Digite e aperte Enviar…"
	chat_input.custom_minimum_size = Vector2(380, 52)
	chat_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chat_input.add_theme_font_size_override("font_size", 18)
	chat_input.text_submitted.connect(func(_t: String) -> void: _chat_send())
	row.add_child(chat_input)
	var send := Button.new()
	send.text = "Enviar"
	send.custom_minimum_size = Vector2(104, 52)
	send.add_theme_font_size_override("font_size", 18)
	send.pressed.connect(func() -> void: _chat_send())
	row.add_child(send)
	_chat_receive("Sistema", "Bem-vindo a Eldoria! Comandos livres nesta fase de criação — digite /help. Feche no ✕.")

func _close_chat() -> void:
	if chat_panel != null:
		chat_panel.visible = false
	if chat_input != null:
		chat_input.release_focus()



# Alerta ao admin (decisão do Ryan): NÃO censura a mensagem. Se um
# player falar palavra da lista dele, a mensagem aparece normal e só
# o admin recebe o alerta com nome e mensagem, pra decidir bloquear.
const CHAT_ALERT_WORDS := ["porno", "sexo", "peito", "vagina", "buceta",
	"bucetinha", "bucetao", "porra", "desgraca", "desgracado", "desgracada", "merda"]

func _chat_normalize(word: String) -> String:
	var accents := {"á":"a","à":"a","ã":"a","â":"a","ä":"a","é":"e","è":"e","ê":"e","ë":"e",
		"í":"i","ì":"i","î":"i","ó":"o","ò":"o","õ":"o","ô":"o","ö":"o","ú":"u","ù":"u","û":"u",
		"ç":"c","ñ":"n","0":"o","1":"i","3":"e","4":"a","5":"s","7":"t","@":"a","$":"s","!":"i"}
	var out := ""
	for ch in word.to_lower():
		var c: String = accents.get(ch, ch)
		if c >= "a" and c <= "z":
			if out == "" or out[out.length() - 1] != c:
				out += c
	return out

func _chat_has_alert_word(text: String) -> bool:
	var tokens: Array = []
	var cur := ""
	for ch in text:
		var is_word := ch.to_lower() != ch.to_upper() or (ch >= "0" and ch <= "9") or ch in "@$!.-_*"
		if is_word:
			cur += ch
		elif cur != "":
			tokens.append(cur); cur = ""
	if cur != "":
		tokens.append(cur)
	# letras espaçadas juntas também contam
	var singles := ""
	for t in tokens:
		if _chat_normalize(t).length() == 1:
			singles += t
		else:
			if singles.length() >= 4:
				tokens.append(singles)
			singles = ""
	if singles.length() >= 4:
		tokens.append(singles)
	for t in tokens:
		var norm := _chat_normalize(t)
		for w in CHAT_ALERT_WORDS:
			var b := _chat_normalize(w)
			if norm == b or norm == b + "s":
				return true
	return false

func _chat_receive(author: String, text: String) -> void:
	chat_lines.append(author + ": " + text)
	if author not in ["Sistema", "Admin"] and (admin_unlocked or dev_admin_free) and _chat_has_alert_word(text):
		chat_lines.append("Admin: ⚠️ Alerta: %s falou \"%s\" — se quiser: /bloquear chat %s ou /ban %s" % [author, text, author, author])
	while chat_lines.size() > 40:
		chat_lines.pop_front()
	if chat_history != null:
		chat_history.text = "\n".join(chat_lines)
		call_deferred("_chat_scroll_bottom")

func _chat_scroll_bottom() -> void:
	if chat_panel != null and chat_panel.has_meta("scroll"):
		var sc := chat_panel.get_meta("scroll") as ScrollContainer
		if sc != null:
			sc.scroll_vertical = int(sc.get_v_scroll_bar().max_value)


# ---------- Músicas do Eldoria (temas originais embutidos) ----------
const MUSIC_TRACKS := {
	"vale": {"arquivo": "musica_vale", "titulo": "Tema do Vale do Véu 🌿"},
	"cidade": {"arquivo": "musica_cidade", "titulo": "Tema de Lume do Porto 🏙️"},
	"batalha": {"arquivo": "musica_batalha", "titulo": "Tema de Batalha ⚔️"},
	"abertura": {"arquivo": "musica_abertura", "titulo": "Tema da Abertura 🌧️"},
	# Música do vídeo que o Ryan escolheu (uso privado, sem publicar).
	# Substituta livre pronta p/ postar: musica_amor_livre (tema original).
	"amor": {"arquivo": "musica_amor_v2", "titulo": "Garota, eu te amo 💖"},
}
var music_player: AudioStreamPlayer
var music_now := ""

func _play_music(nome: String) -> bool:
	var arquivo := str(MUSIC_TRACKS[nome]["arquivo"])
	var ogg_path := "user://" + arquivo + ".ogg"
	if not FileAccess.file_exists(ogg_path):
		var b64_path := "res://content/files/" + arquivo + ".ogg.gz.b64"
		if not FileAccess.file_exists(b64_path):
			print("ELDORIA_MUSICA sem arquivo ", arquivo)
			return false
		var decoded := Marshalls.base64_to_raw(FileAccess.get_file_as_string(b64_path))
		decoded = decoded.decompress_dynamic(4 * 1024 * 1024, FileAccess.COMPRESSION_GZIP)
		if decoded.size() < 1024:
			return false
		var out := FileAccess.open(ogg_path, FileAccess.WRITE)
		if out == null:
			return false
		out.store_buffer(decoded)
		out.close()
	var stream := AudioStreamOggVorbis.load_from_file(ogg_path)
	if stream == null:
		return false
	stream.loop = true
	if music_player == null:
		music_player = AudioStreamPlayer.new()
		music_player.volume_db = lerpf(-36.0, -6.0, cfg_vol_musica) if cfg_vol_musica > 0.02 else -80.0
		add_child(music_player)
	music_player.stream = stream
	music_player.play()
	music_now = nome
	print("ELDORIA_MUSICA tocando ", nome)
	return true

func _stop_music() -> void:
	if music_player != null:
		music_player.stop()
	music_now = ""
	print("ELDORIA_MUSICA parada")

func _chat_send() -> void:
	var text := chat_input.text.strip_edges()
	chat_input.text = ""
	if text == "":
		return
	if text.begins_with("/"):
		_chat_command(text)  # comandos (admin) funcionam mesmo bloqueado
		return
	if chat_blocked_all or chat_blocked_players.has("voce") or chat_blocked_players.has("ryan"):
		_chat_receive("Sistema", "🔒 Chat bloqueado pelo admin")
		return
	_chat_receive("Você", text)
	# Resposta ambiente de NPC próximo (local; online virá de jogadores).
	if not nearest_npc.is_empty():
		_chat_receive(str(nearest_npc["name"]), str(nearest_npc["line"]))

## Acha player pelo nome: voce/Ryan, player simulado/online ou NPC da cidade.
func _tp_find(nome: String) -> Dictionary:
	var chave := _chat_normalize(nome.strip_edges().to_lower())
	if chave in ["ryan", "voce", "eu", "admin"]:
		return {"kind": "player", "name": "Ryan", "pos": player.global_position}
	for k in simulated_players.keys():
		if _chat_normalize(str(k).to_lower()) == chave:
			return {"kind": "sim", "name": str(k), "pos": simulated_players[k]}
	for i in npcs.size():
		var full := _chat_normalize(str(npcs[i]["name"]).to_lower())
		var first := full.split(" ")[0]
		if chave == full or chave == first:
			return {"kind": "npc", "name": str(npcs[i]["name"]), "pos": npcs[i]["pos"], "index": i}
	return {}

func _tp_move(alvo: Dictionary, destino: Vector3) -> void:
	if alvo["kind"] == "player":
		player.global_position = destino
		vel_y = 0.0
	elif alvo["kind"] == "sim":
		simulated_players[str(alvo["name"])] = destino
	elif alvo["kind"] == "npc":
		var i: int = alvo["index"]
		npcs[i]["pos"] = destino
		npcs[i]["target"] = destino
		if npcs[i]["node"] != null and is_instance_valid(npcs[i]["node"]):
			(npcs[i]["node"] as Node3D).global_position = destino

func _chat_command(text: String) -> void:
	var parts := text.split(" ", false)
	var cmd := parts[0].to_lower()
	# Sequência secreta de admin definida pelo Ryan (não aparece no jogo).
	# Ordem exata; qualquer erro reinicia a sequência.
	var secret := ["/play", "/play1", "/adm", "/play day", "/eldoria"]
	var full := text.strip_edges().to_lower()
	if not dev_admin_free and full == secret[admin_seq.size()]:
		admin_seq.append(full)
		if admin_seq.size() == secret.size():
			admin_unlocked = true
			admin_seq.clear()
			_chat_receive("Sistema", "👑 Modo admin desbloqueado. Comandos: /voar /dsvoar /bloquear chat [nome] /desbloquear chat [nome] /tp [player] [destino] /tempo /clima /vida /mana /velocidade /invencivel /spawn")
		return  # silencioso durante a sequência
	admin_seq.clear()
	if not dev_admin_free and full in secret:
		# Errou a ordem, mas recomeça se for o primeiro comando.
		if full == secret[0]:
			admin_seq.append(full)
		return
	if cmd == "/help":
		if not admin_unlocked and not dev_admin_free:
			# Player comum: /help é só uma mensagem normal no chat.
			_chat_receive("Você", text)
			return
		_chat_receive("Sistema", "Comandos: /help, /mensagem [player] [texto], /adm help [texto], /codigo [código], /muse, /musica [vale|cidade|batalha|abertura|parar]")
		if admin_unlocked:
			_chat_receive("Admin", "/voar /dsvoar /bloquear chat [nome] /desbloquear chat [nome] /tp [player] [destino] /tempo /clima /vida /mana /velocidade /invencivel /spawn /item /xp /curar /matar /chuva /sol /montar /list play /ban /clear /kill /fill /texte /mensagem [aviso]")
		return
	if cmd in ["/bloquear", "/desbloquear"]:
		var bloquear := cmd == "/bloquear"
		if parts.size() < 2 or parts[1].to_lower() != "chat":
			_chat_receive("Sistema", "Uso: /bloquear chat [nome] ou /desbloquear chat [nome] — sem nome vale pra todo mundo")
			return
		var alvo := " ".join(parts.slice(2)).strip_edges()
		if alvo == "":
			chat_blocked_all = bloquear
			if not bloquear:
				chat_blocked_players.clear()
			_chat_receive("Sistema", "🔒 Chat bloqueado pelo admin" if bloquear else "🔓 Chat liberado pelo admin")
			_show_banner("🔒 Chat bloqueado pelo admin" if bloquear else "🔓 Chat liberado!")
		else:
			var chave := alvo.to_lower()
			if bloquear:
				chat_blocked_players[chave] = true
			else:
				chat_blocked_players.erase(chave)
			_chat_receive("Sistema", ("🔒 Chat de %s bloqueado pelo admin" % alvo) if bloquear else ("🔓 Chat de %s liberado pelo admin" % alvo))
		return
	# Comando especial criado pelo Ryan para a Barbara/Babi 💖
	if full in ["/ i love you barbara love", "/i love you barbara love",
			"/ i love you babi love", "/i love you babi love"]:
		_play_music("amor")
		_show_banner("💖 Barbara, eu te amo! 💖")
		_chat_receive("Sistema", "💖 Tocando para a Barbara: Garota, eu te amo 💖 (use /musica parar)")
		return
	if cmd == "/musica" or cmd == "/música":
		var nome := parts[1].to_lower() if parts.size() > 1 else ""
		if nome == "parar" or nome == "stop":
			_stop_music()
			_chat_receive("Sistema", "🎵 Música parada.")
		elif nome in MUSIC_TRACKS:
			if _play_music(nome):
				_chat_receive("Sistema", "🎵 Tocando: " + str(MUSIC_TRACKS[nome]["titulo"]) + " (use /musica parar)")
			else:
				_chat_receive("Sistema", "Não consegui tocar essa música agora.")
		else:
			_chat_receive("Sistema", "🎵 Uso: /musica vale | cidade | batalha | abertura | parar")
		return
	if cmd == "/codigo":
		var code := parts[1].to_upper() if parts.size() > 1 else ""
		if code in used_codes:
			_chat_receive("Sistema", "Esse código já foi resgatado.")
		elif code == "ELDORIA":
			used_codes.append(code)
			inventory["moedas"] = int(inventory["moedas"]) + 100
			_update_inventory_label()
			_chat_receive("Sistema", "🎁 Código resgatado: +100 moedas!")
		elif code == "BEMVINDO":
			used_codes.append(code)
			inventory["pocoes"] = int(inventory["pocoes"]) + 3
			_update_inventory_label()
			_chat_receive("Sistema", "🎁 Código resgatado: +3 poções!")
		else:
			_chat_receive("Sistema", "Código inválido.")
		return
	if cmd == "/muse":
		if parts.size() > 1:
			var q := text.substr(6).strip_edges()
			_chat_receive("Você → Xodó", q)
			_chat_receive("Xodó", "Anotado, Ryan! No online eu respondo de verdade; por agora tô voando do seu lado 💛")
			if muse_companion == null:
				_toggle_muse()
		else:
			_toggle_muse()
		return
	if cmd == "/adm" and parts.size() > 1 and parts[1].to_lower() == "help":
		_chat_receive("Sistema", "🆘 Pedido de ajuda enviado ao admin.")
		return
	if cmd == "/mensagem" and not admin_unlocked:
		if parts.size() >= 3:
			_chat_receive("Você → " + parts[1], text.split(" ", false, 2)[2])
			_chat_receive("Sistema", "(mensagem privada — chega quando o online abrir)")
		else:
			_chat_receive("Sistema", "Uso: /mensagem [player] [texto]")
		return
	if not admin_unlocked:
		_chat_receive("Sistema", "Comando desconhecido. Use /help")
		return
	match cmd:
		"/voar":
			fly_mode = true
			landing_mode = false
			vel_y = 0.0
			_chat_receive("Admin", "Voo ligado 🪽 — analógico voa, olhar pra cima sobe, pra baixo desce. /dsvoar pousa.")
		"/dsvoar":
			if fly_mode:
				fly_mode = false
				landing_mode = true
				_chat_receive("Admin", "Pousando devagar… 🪂")
			else:
				_chat_receive("Admin", "Você já está no chão. /voar para voar.")
		"/tp":
			# /tp [player] [player destino]: teleporta o primeiro ate o segundo.
			# /tp [lugar|player] ou /tp X Z: teleporta voce mesmo (antigo).
			var args := parts.slice(1)
			var feito := false
			if args.size() >= 2 and not (args[0].is_valid_float() and args[1].is_valid_float()):
				for split_i in range(1, args.size()):
					var nome_a := " ".join(args.slice(0, split_i))
					var nome_b := " ".join(args.slice(split_i))
					var alvo_a := _tp_find(nome_a)
					var alvo_b := _tp_find(nome_b)
					if not alvo_a.is_empty() and not alvo_b.is_empty():
						var destino: Vector3 = alvo_b["pos"]
						destino.y = ground_height_at(destino.x, destino.z) + 0.6
						_tp_move(alvo_a, destino + Vector3(1.2, 0, 0))
						_chat_receive("Admin", "Teleportou %s ate %s ✨" % [alvo_a["name"], alvo_b["name"]])
						feito = true
						break
			if feito:
				return
			var dest := ""
			if parts.size() > 1:
				dest = parts[1].to_lower()
			if dest == "cidade":
				player.global_position = Vector3(CITY_CENTER.x - 18.0, 4.2, CITY_CENTER.z + 18.0)
			elif dest == "vale":
				player.global_position = Vector3(SPAWN.x, height_at(SPAWN.x, SPAWN.z) + 0.6, SPAWN.z)
			elif dest == "ruinas":
				player.global_position = Vector3(RUINS.x + 16.0, height_at(RUINS.x + 16.0, RUINS.z) + 0.6, RUINS.z)
			elif dest == "porto":
				player.global_position = Vector3(430.0, 4.0, 74.0)
			elif parts.size() >= 3 and parts[1].is_valid_float() and parts[2].is_valid_float():
				var tx := float(parts[1])
				var tz := float(parts[2])
				player.global_position = Vector3(tx, ground_height_at(tx, tz) + 1.0, tz)
			elif parts.size() > 1 and not _tp_find(" ".join(args)).is_empty():
				var alvo := _tp_find(" ".join(args))
				var destino2: Vector3 = alvo["pos"]
				player.global_position = destino2 + Vector3(1.2, 0.6, 0)
			else:
				_chat_receive("Admin", "Uso: /tp [player] [player destino], /tp cidade|vale|ruinas|porto, /tp [player] ou /tp X Z")
				return
			vel_y = 0.0
			_chat_receive("Admin", "Teleportado ✨")
		"/tempo":
			if parts.size() > 1:
				day_time = 10.0 if parts[1].to_lower() == "dia" else (21.0 if parts[1].to_lower() == "noite" else float(parts[1]))
			_chat_receive("Admin", "Hora do mundo: %.1fh" % day_time)
		"/clima":
			if parts.size() > 1:
				weather_target = 1.0 if parts[1].to_lower() == "chuva" else 0.0
			_chat_receive("Admin", "Clima ajustado 🌦️")
		"/vida":
			hp_value = 100.0
			_chat_receive("Admin", "Vida cheia ❤️")
		"/mana":
			mp_value = 100.0
			_chat_receive("Admin", "Mana cheia 💙")
		"/velocidade":
			speed_mult = clampf(float(parts[1]) if parts.size() > 1 else 2.0, 0.5, 6.0)
			_chat_receive("Admin", "Velocidade x%.1f" % speed_mult)
		"/invencivel":
			invincible = not invincible
			_chat_receive("Admin", "Invencível " + ("ligado 🛡️" if invincible else "desligado"))
		"/spawn":
			var kind := parts[1].to_lower() if parts.size() > 1 else "deer"
			var kinds := {"cervo": "deer", "coelho": "rabbit", "raposa": "fox", "ovelha": "sheep", "galinha": "chicken", "lobo": "wolf", "dragao": "wolf"}
			kind = kinds.get(kind, kind)
			if kind in ["deer", "rabbit", "fox", "sheep", "chicken", "wolf"]:
				var pos := player.global_position + facing * 5.0
				pos.y = ground_height_at(pos.x, pos.z)
				var node := _mob_visual(kind, Color(0.7, 0.55, 0.4))
				node.global_position = pos
				add_child(node)
				mobs.append({"kind": kind, "node": node, "pos": pos, "home": pos, "target": pos, "wait": 0.0, "hp": 40.0, "phase": 0.0, "yaw": 0.0, "dead": 0.0})
				_chat_receive("Admin", "Spawnou: " + _mob_name(kind))
			else:
				_chat_receive("Admin", "Uso: /spawn cervo|coelho|raposa|ovelha|galinha|lobo")
		"/item":
			var item := parts[1].to_lower() if parts.size() > 1 else "moeda"
			var qty := int(parts[2]) if parts.size() > 2 else 1
			var keys := {"moeda": "moedas", "moedas": "moedas", "pocao": "pocoes", "poção": "pocoes", "maca": "macas", "maçã": "macas", "cristal": "cristais"}
			if keys.has(item):
				inventory[keys[item]] = int(inventory[keys[item]]) + qty
				_update_inventory_label()
				_chat_receive("Admin", "🎒 +%d %s" % [qty, item])
			else:
				_chat_receive("Admin", "Uso: /item moeda|pocao|maca|cristal [qtd]")
		"/xp":
			var gain := int(parts[1]) if parts.size() > 1 else 50
			_gain_xp(gain)
			_chat_receive("Admin", "⭐ +%d XP — nível %d (%d/%d)" % [gain, level_value, xp_value, level_value * 120])
		"/curar":
			hp_value = 100.0
			mp_value = 100.0
			_chat_receive("Admin", "💚 Curado por completo")
		"/matar", "/kill":
			var killed := 0
			for m in mobs:
				var node := m["node"] as Node3D
				if float(m["dead"]) <= 0.0 and node.global_position.distance_to(player.global_position) < 18.0:
					m["hp"] = 0.0
					m["dead"] = 14.0
					node.visible = false
					killed += 1
			_chat_receive("Admin", "💀 %d criaturas derrotadas ao redor" % killed)
		"/chuva":
			weather_target = 1.0
			_chat_receive("Admin", "🌧️ Chuva chegando")
		"/sol":
			weather_target = 0.0
			day_time = 10.0
			_chat_receive("Admin", "☀️ Sol e céu limpo")
		"/montar":
			if mounted != "":
				_toggle_mount()
			elif horse_node != null and player.global_position.distance_to(horse_node.global_position) < 30.0:
				horse_node.global_position = player.global_position + facing * 2.5
				horse_node.global_position.y = ground_height_at(horse_node.global_position.x, horse_node.global_position.z)
				_toggle_mount()
			_chat_receive("Admin", "🐴 " + ("Montado!" if mounted == "horse" else "Desmontado"))
		"/list":
			_chat_receive("Admin", "👥 Jogadores online: 1 (você) — online em breve")
		"/ban":
			_chat_receive("Admin", "🔨 Ban registrado para quando o online abrir: " + (parts[1] if parts.size() > 1 else "?"))
		"/clear":
			inventory = {"moedas": 0, "pocoes": 0, "macas": 0, "cristais": 0, "madeira": 0, "ferro": 0, "couro": 0, "erva": 0}
			_update_inventory_label()
			_chat_receive("Admin", "🧹 Inventário limpo")
		"/fill":
			_chat_receive("Admin", "🧱 /fill preparado — construção de blocos chega com o modo criativo")
		"/texte", "/texte_tele":
			_show_banner(text.substr(cmd.length()).strip_edges() if parts.size() > 1 else "Eldoria ✨")
			_chat_receive("Admin", "📢 Texto na tela")
		"/mensagem":
			var aviso := text.substr(10).strip_edges()
			_show_banner("📢 " + aviso)
			_chat_receive("Admin", "📢 Aviso enviado para todos")
		"/adm":
			if parts.size() > 1 and parts[1].to_lower() == "abuse":
				hp_value = 100.0
				mp_value = 100.0
				speed_mult = 1.6
				_show_banner("🧪 Efeito de poção para todos!")
				_chat_receive("Admin", "🧪 Efeito aplicado (vida/mana cheias, velocidade x1.6)")
		_:
			_chat_receive("Admin", "Comandos: /voar /dsvoar /bloquear chat [nome] /desbloquear chat [nome] /tp [player] [destino] /tempo /clima /vida /mana /velocidade /invencivel /spawn /item /xp /curar /matar /chuva /sol /montar — /help lista tudo")

var xp_value := 0
var level_value := 1
var muse_companion: Node3D
var banner_label: Label
var used_codes: Array[String] = []

func _show_banner(text: String) -> void:
	if banner_label == null and hud_layer != null:
		banner_label = Label.new()
		banner_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
		banner_label.position = Vector2(-320, 24)  # acima da mochila, sem cobrir o painel
		banner_label.custom_minimum_size = Vector2(640, 54)
		banner_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		banner_label.add_theme_font_size_override("font_size", 30)
		banner_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.6))
		banner_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
		banner_label.add_theme_constant_override("shadow_offset_x", 2)
		banner_label.add_theme_constant_override("shadow_offset_y", 2)
		(hud_layer.get_child(0) as Control).add_child(banner_label)
	if banner_label != null:
		# Com a mochila aberta, banner vai para baixo: nunca cobre o painel.
		var vp_h := get_viewport().get_visible_rect().size.y
		banner_label.position = Vector2(-320, vp_h - 82.0) if rpg_panel != null and rpg_panel.visible else Vector2(-320, 96)
		banner_label.text = text
		banner_label.modulate.a = 1.0
		var tw := create_tween()
		tw.tween_interval(3.2)
		tw.tween_property(banner_label, "modulate:a", 0.0, 0.8)

func _toggle_muse() -> void:
	if muse_companion != null:
		muse_companion.queue_free()
		muse_companion = null
		_chat_receive("Xodó", "Até já, Ryan! 💛")
		return
	muse_companion = Node3D.new()
	var orb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.13
	sm.height = 0.26
	sm.radial_segments = 24
	sm.rings = 16
	orb.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.82, 0.35)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.72, 0.25)
	mat.emission_energy_multiplier = 2.2
	orb.material_override = mat
	muse_companion.add_child(orb)
	# Asinhas de fadinha (esferas achatadas translucidas) + halo fino.
	for wing_side in [-1.0, 1.0]:
		var wing := MeshInstance3D.new()
		var wm := SphereMesh.new()
		wm.radius = 0.16
		wm.height = 0.32
		wm.radial_segments = 14
		wm.rings = 8
		wing.mesh = wm
		wing.scale = Vector3(1.5, 0.55, 0.18)
		wing.position = Vector3(wing_side * 0.20, 0.05, -0.06)
		wing.rotation_degrees = Vector3(0, wing_side * 28.0, wing_side * 24.0)
		var wmat := StandardMaterial3D.new()
		wmat.albedo_color = Color(0.65, 0.9, 1.0, 0.55)
		wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		wmat.emission_enabled = true
		wmat.emission = Color(0.45, 0.75, 1.0)
		wmat.emission_energy_multiplier = 0.9
		wing.material_override = wmat
		wing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		muse_companion.add_child(wing)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.17
	tm.outer_radius = 0.21
	ring.mesh = tm
	ring.rotation_degrees = Vector3(72, 0, 0)
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.55, 0.85, 1.0)
	rmat.emission_enabled = true
	rmat.emission = Color(0.4, 0.7, 1.0)
	rmat.emission_energy_multiplier = 1.6
	ring.material_override = rmat
	muse_companion.add_child(ring)
	var label := Label3D.new()
	label.text = "Xodó ✨"
	label.font_size = 48
	label.pixel_size = 0.003
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0, 0.34, 0)
	label.modulate = Color(1.0, 0.9, 0.6)
	label.outline_size = 10
	muse_companion.add_child(label)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.85, 0.5)
	light.light_energy = 0.7
	light.omni_range = 5.0
	muse_companion.add_child(light)
	add_child(muse_companion)
	muse_companion.global_position = player.global_position + Vector3(1.2, 2.0, 0)
	_chat_receive("Xodó", "Oi, Ryan! Tô aqui com você 💛 Pergunta com /muse [pergunta].")

func _update_muse(delta: float) -> void:
	if muse_companion == null or player == null:
		return
	var target := player.global_position + Vector3(-facing.z, 0, facing.x) * 1.35 - facing * 0.55 + Vector3(0, 2.2 + sin(Time.get_ticks_msec() * 0.003) * 0.12, 0)
	muse_companion.global_position = muse_companion.global_position.lerp(target, clampf(delta * 3.2, 0.0, 1.0))
	muse_companion.rotation.y += delta * 1.4

# ---------- Sistemas RPG: mochila, nível/XP, missões, lojas,
# habilidades/magias, criação de itens/armas, chefão e salvar ----------
const SAVE_PATH := "user://eldoria_save.cfg"
var skill_points := 0
var skills := {"forca": 0, "magia": 0, "vitalidade": 0, "velocidade": 0}
var dmg_mult := 1.0
var crafted: Array[String] = []
var quest: Dictionary = {}
var kills_by_kind: Dictionary = {}
var boss: Dictionary = {}
var save_timer := 0.0
var rpg_panel: PanelContainer
var rpg_box: VBoxContainer
var rpg_title: Label

func _inv(key: String) -> int:
	return int(inventory.get(key, 0))

func _gain_xp(amount: int) -> void:
	xp_value += amount
	var need := level_value * 120
	while xp_value >= need:
		xp_value -= need
		level_value += 1
		skill_points += 1
		need = level_value * 120
		_show_banner("⭐ Nível %d! +1 ponto de habilidade (mochila 🎒)" % level_value)
		hp_value = 100.0
		mp_value = 100.0
	_show_status("+%d XP — nível %d (%d/%d)" % [amount, level_value, xp_value, need])
	_save_progress()

func _save_progress() -> void:
	var cfg := ConfigFile.new()
	for key in inventory:
		cfg.set_value("inv", key, int(inventory[key]))
	cfg.set_value("hero", "level", level_value)
	cfg.set_value("hero", "xp", xp_value)
	cfg.set_value("hero", "skill_points", skill_points)
	cfg.set_value("hero", "dmg_mult", dmg_mult)
	cfg.set_value("hero", "crafted", crafted)
	for key in skills:
		cfg.set_value("skills", key, int(skills[key]))
	if not quest.is_empty():
		for key in quest:
			cfg.set_value("quest", key, quest[key])
	if player != null:
		cfg.set_value("hero", "pos", player.global_position)
	cfg.save(SAVE_PATH)

func _load_progress() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	for key in inventory:
		inventory[key] = int(cfg.get_value("inv", key, inventory[key]))
	level_value = int(cfg.get_value("hero", "level", 1))
	xp_value = int(cfg.get_value("hero", "xp", 0))
	skill_points = int(cfg.get_value("hero", "skill_points", 0))
	dmg_mult = float(cfg.get_value("hero", "dmg_mult", 1.0))
	crafted.assign(cfg.get_value("hero", "crafted", []))
	for key in skills:
		skills[key] = int(cfg.get_value("skills", key, 0))
	if cfg.has_section("quest"):
		quest = {}
		for key in cfg.get_section_keys("quest"):
			quest[key] = cfg.get_value("quest", key)
	var pos: Vector3 = cfg.get_value("hero", "pos", Vector3.ZERO)
	if player != null and pos != Vector3.ZERO and shot_mode == "":
		player.global_position = pos + Vector3(0, 0.6, 0)
	_update_inventory_label()
	_show_status("Progresso carregado — nível %d ⭐" % level_value)

func _rpg_panel_build() -> void:
	if hud_layer == null or rpg_panel != null:
		return
	var root := hud_layer.get_child(0) as Control
	var btn := Button.new()
	btn.set_anchors_preset(Control.PRESET_TOP_LEFT)
	btn.position = Vector2(18, 266)
	btn.custom_minimum_size = Vector2(72, 60)
	_set_button_icon(btn, "mochila", "Mochila")
	btn.add_theme_font_size_override("font_size", 19)
	btn.add_theme_stylebox_override("normal", _panel_style(Color(0.16, 0.10, 0.04, 0.72), 26))
	btn.pressed.connect(func() -> void: _open_backpack())
	root.add_child(btn)
	var spell_btn := Button.new()
	spell_btn.set_anchors_preset(Control.PRESET_TOP_LEFT)
	spell_btn.position = Vector2(18, 336)
	spell_btn.custom_minimum_size = Vector2(72, 60)
	_set_button_icon(spell_btn, "magia", "Magia")
	spell_btn.add_theme_font_size_override("font_size", 19)
	spell_btn.add_theme_stylebox_override("normal", _panel_style(Color(0.35, 0.10, 0.30, 0.72), 26))
	spell_btn.pressed.connect(func() -> void: _cast_spell())
	root.add_child(spell_btn)
	rpg_panel = PanelContainer.new()
	rpg_panel.set_anchors_preset(Control.PRESET_CENTER)
	rpg_panel.position = Vector2(-330, -330)
	rpg_panel.custom_minimum_size = Vector2(660, 660)
	rpg_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.04, 0.05, 0.10, 0.94), 20))
	rpg_panel.visible = false
	root.add_child(rpg_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	rpg_panel.add_child(vb)
	var header := HBoxContainer.new()
	vb.add_child(header)
	rpg_title = Label.new()
	rpg_title.add_theme_font_size_override("font_size", 24)
	rpg_title.add_theme_color_override("font_color", Color(1.0, 0.9, 0.62))
	rpg_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(rpg_title)
	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(56, 48)
	close_btn.add_theme_font_size_override("font_size", 24)
	close_btn.add_theme_stylebox_override("normal", _panel_style(Color(0.55, 0.16, 0.16, 0.9), 14))
	close_btn.pressed.connect(func() -> void: rpg_panel.visible = false)
	header.add_child(close_btn)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(616, 552)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	rpg_box = VBoxContainer.new()
	rpg_box.add_theme_constant_override("separation", 7)
	rpg_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rpg_box)

func _rpg_label(text: String, size := 19) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(596, 0)
	l.add_theme_font_size_override("font_size", size)
	rpg_box.add_child(l)

func _rpg_button(text: String, action: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(596, 52)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.clip_text = false
	b.add_theme_font_size_override("font_size", 18)
	b.add_theme_stylebox_override("normal", _panel_style(Color(0.10, 0.16, 0.28, 0.9), 14))
	b.pressed.connect(action)
	rpg_box.add_child(b)

func _rpg_clear() -> void:
	for child in rpg_box.get_children():
		child.queue_free()

func _open_backpack() -> void:
	_rpg_panel_build()
	if rpg_panel == null:
		return
	rpg_title.text = "🎒 Mochila — nível %d ⭐ (%d/%d XP)" % [level_value, xp_value, level_value * 120]
	_rpg_clear()
	_rpg_label("🪙 %d moedas   🧪 %d poções   🍎 %d maçãs   💎 %d cristais" % [_inv("moedas"), _inv("pocoes"), _inv("macas"), _inv("cristais")])
	_rpg_label("Materiais: 🪵 %d madeira   ⛏️ %d ferro   🐺 %d couro   🌿 %d ervas" % [_inv("madeira"), _inv("ferro"), _inv("couro"), _inv("erva")])
	if not crafted.is_empty():
		_rpg_label("Equipamentos criados: " + ", ".join(crafted))
	if not quest.is_empty():
		_rpg_label("📜 Missão: %s (%d/%d) — volte a %s" % [quest["text"], _quest_progress(), int(quest["need"]), quest["giver"]])
	_rpg_button("Usar poção 🧪 (+60 vida)", func() -> void:
		if _inv("pocoes") > 0:
			inventory["pocoes"] = _inv("pocoes") - 1
			hp_value = minf(hp_value + 60.0, 100.0 + int(skills["vitalidade"]) * 12.0)
			_update_inventory_label(); _save_progress(); _open_backpack())
	_rpg_button("Comer maçã 🍎 (+25 vida)", func() -> void:
		if _inv("macas") > 0:
			inventory["macas"] = _inv("macas") - 1
			hp_value = minf(hp_value + 25.0, 100.0 + int(skills["vitalidade"]) * 12.0)
			_update_inventory_label(); _save_progress(); _open_backpack())
	_rpg_label("— Árvore de habilidades (pontos: %d) —" % skill_points, 21)
	var skill_info := {
		"forca": "💪 Força — +12% dano por nível",
		"magia": "🔮 Magia — desbloqueia magias (2: Bola de Fogo, 4: Raio do Véu, difícil!)",
		"vitalidade": "❤️ Vitalidade — +12 vida máxima por nível",
		"velocidade": "💨 Velocidade — +6% velocidade por nível",
	}
	for key in skill_info:
		var k: String = key
		var cost := int(skills[k]) + 1  # cada nível custa mais: upar é difícil
		_rpg_button("%s [nível %d] — subir custa %d ponto(s)" % [skill_info[k], int(skills[k]), cost], func() -> void:
			if skill_points >= cost:
				skill_points -= cost
				skills[k] = int(skills[k]) + 1
				if k == "forca":
					dmg_mult += 0.12
				_show_banner("Habilidade %s nível %d!" % [k, int(skills[k])])
				_save_progress(); _open_backpack()
			else:
				_show_status("Pontos insuficientes — suba de nível derrotando criaturas e missões."))
	_rpg_label("— Criar itens e armas (materiais) —", 21)
	_rpg_button("⚔️ Espada de Ferro (3 ferro + 2 madeira) — +35% dano", func() -> void: _craft("Espada de Ferro", {"ferro": 3, "madeira": 2}, 0.35))
	_rpg_button("🏹 Arco Reforçado (4 madeira + 2 couro) — +25% dano", func() -> void: _craft("Arco Reforçado", {"madeira": 4, "couro": 2}, 0.25))
	_rpg_button("🛡️ Armadura de Couro (5 couro) — vida máxima +30", func() -> void: _craft("Armadura de Couro", {"couro": 5}, 0.0))
	_rpg_button("🧪 Poção de Vida (2 ervas)", func() -> void: _craft("Poção de Vida", {"erva": 2}, 0.0))
	_rpg_button("💾 Salvar progresso agora", func() -> void:
		_save_progress()
		_show_status("Progresso salvo! 💾"))
	rpg_panel.visible = true

func _craft(item_name: String, cost: Dictionary, dmg_bonus: float) -> void:
	for key in cost:
		if _inv(key) < int(cost[key]):
			_show_status("Faltam materiais para %s." % item_name)
			return
	for key in cost:
		inventory[key] = _inv(key) - int(cost[key])
	if item_name == "Poção de Vida":
		inventory["pocoes"] = _inv("pocoes") + 1
	else:
		if item_name not in crafted:
			crafted.append(item_name)
		dmg_mult += dmg_bonus
		if item_name == "Armadura de Couro":
			skills["vitalidade"] = int(skills["vitalidade"]) + 2
	_show_banner("Criado: %s! 🔨" % item_name)
	_gain_xp(15)
	_update_inventory_label()
	_save_progress()
	_open_backpack()

func _cast_spell() -> void:
	var magia := int(skills["magia"])
	if magia >= 4 and mp_value >= 35.0:
		mp_value -= 35.0
		_show_banner("⚡ RAIO DO VÉU!")
		_spell_hit(90.0 * dmg_mult, 30.0)
	elif magia >= 2 and mp_value >= 20.0:
		mp_value -= 20.0
		_show_banner("🔥 Bola de Fogo!")
		_spell_hit(55.0 * dmg_mult, 26.0)
	elif magia >= 1 and mp_value >= 15.0:
		mp_value -= 15.0
		hp_value = minf(hp_value + 45.0, 100.0 + int(skills["vitalidade"]) * 12.0)
		_show_banner("💚 Cura do Véu!")
	else:
		_show_status("Magia fraca ainda: suba 🔮 Magia na mochila (nível 1 cura, 2 fogo, 4 raio).")

func _spell_hit(dmg: float, reach: float) -> void:
	weapon_index = 1
	attack_timer = 0.4
	var best: Dictionary = {}
	var best_d := reach
	for i in mobs.size():
		var m: Dictionary = mobs[i]
		if float(m["dead"]) > 0.0:
			continue
		var d := player.global_position.distance_to(m["pos"])
		if d < best_d:
			best = m
			best_d = d
	if not boss.is_empty() and float(boss.get("hp", 0.0)) > 0.0:
		if player.global_position.distance_to(boss["pos"]) < best_d:
			_damage_boss(dmg)
			return
	if best.is_empty():
		_show_status("A magia voou… nenhum alvo perto.")
		return
	_damage_mob(best, dmg)

func _damage_mob(m: Dictionary, dmg: float) -> void:
	m["hp"] = float(m["hp"]) - dmg
	_spawn_damage_number((m["pos"] as Vector3) + Vector3(0, 1.5, 0), int(dmg), dmg > 40.0)
	if float(m["hp"]) <= 0.0 and float(m["dead"]) <= 0.0:
		m["dead"] = 14.0
		var kind: String = m["kind"]
		kills_by_kind[kind] = int(kills_by_kind.get(kind, 0)) + 1
		var coins := randi_range(2, 7)
		inventory["moedas"] = _inv("moedas") + coins
		var drop: String = str({"wolf": "couro", "deer": "couro", "sheep": "couro", "rabbit": "erva", "chicken": "erva", "fox": "couro"}.get(kind, ""))
		if drop != "":
			inventory[drop] = _inv(drop) + 1
		_show_status("Derrotou %s! +%d moedas, +1 %s" % [_mob_name(kind), coins, drop])
		_gain_xp({"wolf": 35, "fox": 25, "deer": 18, "sheep": 12, "rabbit": 10, "chicken": 8}.get(kind, 12))
		_update_inventory_label()
	for i in mobs.size():
		if mobs[i]["node"] == m["node"]:
			mobs[i] = m

func _quest_progress() -> int:
	if quest.is_empty():
		return 0
	if str(quest.get("kind", "")) == "kill":
		return int(kills_by_kind.get(str(quest["target"]), 0)) - int(quest.get("start", 0))
	return _inv(str(quest.get("target", ""))) - int(quest.get("start", 0))

func _talk_quest_shop() -> String:
	# Retorna texto extra de missão/loja ao falar com o NPC.
	var role: String = str(nearest_npc.get("role", "morador"))
	var giver: String = str(nearest_npc.get("name", "Morador"))
	if not quest.is_empty() and str(quest.get("giver", "")) == giver:
		if _quest_progress() >= int(quest["need"]):
			var reward := int(quest["reward"])
			inventory["moedas"] = _inv("moedas") + reward
			quest = {}
			_update_inventory_label()
			_gain_xp(60)
			return "\n📜 Missão completa! +%d moedas e +60 XP. Obrigado, herói!" % reward
		return "\n📜 Sua missão: %s (%d/%d)." % [quest["text"], _quest_progress(), int(quest["need"])]
	if quest.is_empty():
		var options := [
			{"kind": "kill", "target": "wolf", "need": 3, "text": "Derrote 3 lobos da floresta", "reward": 80},
			{"kind": "kill", "target": "fox", "need": 2, "text": "Derrote 2 raposas", "reward": 60},
			{"kind": "collect", "target": "cristais", "need": 3, "text": "Junte 3 cristais do Véu", "reward": 90},
			{"kind": "collect", "target": "erva", "need": 4, "text": "Colha 4 ervas (coelhos/galinhas e itens no mapa)", "reward": 55},
			{"kind": "collect", "target": "couro", "need": 4, "text": "Traga 4 couros de animais", "reward": 70},
		]
		var pick: Dictionary = options[abs(hash(giver + role)) % options.size()]
		quest = pick.duplicate()
		quest["giver"] = giver
		quest["start"] = int(kills_by_kind.get(str(pick["target"]), 0)) if pick["kind"] == "kill" else _inv(str(pick["target"]))
		_save_progress()
		return "\n📜 Nova missão de %s: %s. Recompensa: %d moedas." % [giver, pick["text"], int(pick["reward"])]
	return "\n📜 (Você já tem uma missão de %s.)" % str(quest.get("giver", ""))

func _open_shop() -> void:
	_rpg_panel_build()
	if rpg_panel == null:
		return
	rpg_title.text = "🛒 Loja de %s — 🪙 %d" % [str(nearest_npc.get("name", "Lume do Porto")), _inv("moedas")]
	_rpg_clear()
	var goods := [
		["🧪 Poção de Vida", "pocoes", 15], ["🍎 Maçã", "macas", 5],
		["🪵 Madeira", "madeira", 4], ["⛏️ Ferro", "ferro", 12], ["🌿 Erva", "erva", 6],
	]
	for g in goods:
		var item_name: String = g[0]
		var key: String = g[1]
		var price: int = g[2]
		_rpg_button("Comprar %s — %d moedas" % [item_name, price], func() -> void:
			if _inv("moedas") >= price:
				inventory["moedas"] = _inv("moedas") - price
				inventory[key] = _inv(key) + 1
				_update_inventory_label(); _save_progress(); _open_shop()
			else:
				_show_status("Moedas insuficientes."))
	var sells := [["💎 Cristal do Véu", "cristais", 20], ["🐺 Couro", "couro", 8], ["🍎 Maçã", "macas", 2], ["🌿 Erva", "erva", 3]]
	for g in sells:
		var item_name: String = g[0]
		var key: String = g[1]
		var price: int = g[2]
		_rpg_button("Vender %s (você tem %d) — +%d moedas" % [item_name, _inv(key), price], func() -> void:
			if _inv(key) > 0:
				inventory[key] = _inv(key) - 1
				inventory["moedas"] = _inv("moedas") + price
				_update_inventory_label(); _save_progress(); _open_shop())
	rpg_panel.visible = true

# ---------- Chefão do vale ----------
func _build_boss() -> void:
	_extract_embedded_model("guardiao_dragao.glb")
	var node := Node3D.new()
	var dragon := _load_glb_scene("guardiao_dragao.glb")
	if dragon != null:
		var daabb := _node_aabb(dragon)
		var ds := 7.5 / maxf(daabb.size.y, 0.01)
		dragon.scale = Vector3.ONE * ds
		dragon.position = Vector3(-daabb.get_center().x * ds, -daabb.position.y * ds, -daabb.get_center().z * ds)
		node.add_child(dragon)
	else:
		var fallback := _mob_visual("wolf", Color(0.25, 0.18, 0.38))
		if fallback == null:
			return
		fallback.scale = Vector3.ONE * 2.7
		node.add_child(fallback)
	var pos := Vector3(RUINS.x + 26.0, 0, RUINS.z + 18.0)
	pos.y = ground_height_at(pos.x, pos.z)
	node.global_position = pos
	add_child(node)
	_sign(node, Vector3(0, 8.6, 0), "👑 GUARDIÃO DO VÉU — chefão do vale", Color(1.0, 0.55, 0.5))
	boss = {"node": node, "pos": pos, "home": pos, "hp": 950.0, "max_hp": 950.0, "dead": 0.0, "attack_cd": 0.0, "yaw": 0.0}

func _damage_boss(dmg: float) -> void:
	if boss.is_empty() or float(boss["hp"]) <= 0.0:
		return
	boss["hp"] = float(boss["hp"]) - dmg
	_spawn_damage_number((boss["pos"] as Vector3) + Vector3(0, 4.2, 0), int(dmg), true)
	_show_status("👑 Guardião do Véu: %d/%d de vida" % [maxi(int(boss["hp"]), 0), int(boss["max_hp"])])
	if float(boss["hp"]) <= 0.0:
		boss["dead"] = 180.0
		(boss["node"] as Node3D).rotation.z = PI * 0.5
		inventory["moedas"] = _inv("moedas") + 350
		inventory["cristais"] = _inv("cristais") + 5
		_show_banner("👑 CHEFÃO DERROTADO! +350 moedas, +5 cristais!")
		_gain_xp(320)
		_update_inventory_label()
		_save_progress()

func _update_boss(delta: float) -> void:
	if boss.is_empty() or player == null:
		return
	var node := boss["node"] as Node3D
	if float(boss["dead"]) > 0.0:
		boss["dead"] = float(boss["dead"]) - delta
		if float(boss["dead"]) <= 0.0:
			boss["hp"] = boss["max_hp"]
			boss["pos"] = boss["home"]
			node.rotation.z = 0.0
		return
	var pos: Vector3 = boss["pos"]
	var dist := player.global_position.distance_to(pos)
	if dist < 42.0 and dist > 5.6:
		var dir := player.global_position - pos
		dir.y = 0.0
		pos += dir.normalized() * 3.1 * delta
		# Nao entra na plataforma das ruinas nem foge longe de casa.
		var rd := Vector2(pos.x - RUINS.x, pos.z - RUINS.z)
		if rd.length() < 15.5 and rd.length() > 0.01:
			pos.x = RUINS.x + rd.normalized().x * 15.5
			pos.z = RUINS.z + rd.normalized().y * 15.5
		var hd: Vector3 = pos - (boss["home"] as Vector3)
		hd.y = 0.0
		if hd.length() > 36.0:
			pos = (boss["home"] as Vector3) + hd.normalized() * 36.0
		boss["yaw"] = atan2(dir.x, dir.z)
		_play_mob_anim(node, "Gallop")
	elif dist <= 5.6:
		boss["attack_cd"] = float(boss["attack_cd"]) - delta
		if float(boss["attack_cd"]) <= 0.0 and not invincible:
			boss["attack_cd"] = 1.4
			hp_value -= 14.0
			_show_status("👑 O Guardião te acertou! Vida: %d" % maxi(int(hp_value), 0))
			if hp_value <= 0.0:
				hp_value = 60.0
				player.global_position = Vector3(SPAWN.x, height_at(SPAWN.x, SPAWN.z) + 0.6, SPAWN.z)
				_show_banner("Você desmaiou e acordou no spawn…")
	else:
		_play_mob_anim(node, "Idle")
	pos.y = ground_height_at(pos.x, pos.z)
	boss["pos"] = pos
	var hover := 0.55 + sin(Time.get_ticks_msec() * 0.0016) * 0.35
	node.global_position = pos + Vector3(0, hover, 0)
	node.rotation.y = lerp_angle(node.rotation.y, float(boss["yaw"]), clampf(delta * 4.0, 0.0, 1.0))
	node.rotation.x = lerpf(node.rotation.x, 0.16 if dist < 42.0 and dist > 5.6 else 0.0, clampf(delta * 3.0, 0.0, 1.0))

func _update_rpg(delta: float) -> void:
	_update_boss(delta)
	save_timer -= delta
	if save_timer <= 0.0:
		save_timer = 20.0
		_save_progress()
