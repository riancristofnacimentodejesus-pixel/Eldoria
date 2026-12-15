extends Node3D
## Eldoria — Protótipo Base Nova
## Cena única, sem loading bloqueante: abre direto jogável.
## Personagem terceira pessoa + joystick touch + câmera por arrastar,
## inspirado em controladores MIT de Godot 4 (ver docs/creditos.md).
## Terreno contínuo gerado com malha indexada e normais suaves.

const WORLD_SIZE := 260.0
const GRID := 96
const SPAWN := Vector3(16.0, 0.0, 82.0)

var player: CharacterBody3D
var cam_yaw := 0.0
var cam_pitch := 0.38
var cam_dist := 9.0
var camera: Camera3D
var spring: SpringArm3D
var yaw_node: Node3D
var pitch_node: Node3D

var joy_active := false
var joy_id := -1
var joy_origin := Vector2.ZERO
var joy_vec := Vector2.ZERO
var cam_touch_id := -1
var run_held := false
var jump_queued := false
var joy_base: ColorRect
var joy_knob: ColorRect
var vel_y := 0.0
var hero_visual: Node3D
var hero_anim: AnimationPlayer
var hero_loading := false
var hero_loaded := false
var move_speed_now := 0.0

func height_at(x: float, z: float) -> float:
	var h := 2.0
	h += sin(x * 0.035) * 1.6 + cos(z * 0.03) * 1.4
	h += sin((x + z) * 0.012) * 2.2
	# Montanhas nas bordas
	var edge := maxf(absf(x), absf(z)) / (WORLD_SIZE * 0.5)
	h += pow(maxf(edge - 0.62, 0.0), 2.0) * 90.0
	# Rio serpenteando pelo vale (como a foto-conceito)
	var river_x := 16.0 * sin(z * 0.045)
	var river_d := absf(x - river_x)
	h = lerpf(-0.7, h, clampf((river_d - 3.2) / 7.0, 0.0, 1.0))
	# Lago a leste
	var lake_d := Vector2(x - 62.0, z + 18.0).length()
	h = lerpf(-1.4, h, clampf((lake_d - 15.0) / 20.0, 0.0, 1.0))
	# Oceano ao sul: terreno desce para a praia
	if z > 92.0:
		h = lerpf(h, -2.2, clampf((z - 92.0) / 26.0, 0.0, 1.0))
	# Clareira plana do spawn e caminho até as ruínas
	var flat_d := Vector2(x - 16.0, z - 74.0).length()
	h = lerpf(2.0, h, clampf((flat_d - 14.0) / 30.0, 0.0, 1.0))
	return h

func mat(color: Color, rough := 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	return m

func noise_tex(c1: Color, c2: Color, freq: float, seed_value: int) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = 5
	n.seed = seed_value
	var ramp := Gradient.new()
	ramp.set_color(0, c1)
	ramp.set_color(1, c2)
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 512
	t.noise = n
	t.color_ramp = ramp
	t.seamless = true
	return t

func detailed_mat(c1: Color, c2: Color, freq: float, seed_value: int, uv_scale: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = noise_tex(c1, c2, freq, seed_value)
	m.roughness = 0.95
	m.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return m

func _ready() -> void:
	_build_environment()
	_build_terrain()
	_build_water()
	_build_vegetation()
	_build_ruins()
	_build_player()
	_build_hud()

func _build_environment() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -35.0, 0.0)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	add_child(sun)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.25, 0.5, 0.95)
	sm.sky_horizon_color = Color(0.75, 0.86, 1.0)
	sm.ground_bottom_color = Color(0.3, 0.45, 0.3)
	sm.ground_horizon_color = Color(0.75, 0.86, 1.0)
	sky.sky_material = sm
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = true
	env.fog_light_color = Color(0.78, 0.87, 1.0)
	env.fog_density = 0.0016
	we.environment = env
	add_child(we)

func _build_terrain() -> void:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var step := WORLD_SIZE / GRID
	for iz in GRID + 1:
		for ix in GRID + 1:
			var x := -WORLD_SIZE * 0.5 + ix * step
			var z := -WORLD_SIZE * 0.5 + iz * step
			var h := height_at(x, z)
			verts.append(Vector3(x, h, z))
			uvs.append(Vector2(float(ix) / GRID, float(iz) / GRID))
			var c: Color
			if h < 0.1:
				c = Color(0.76, 0.7, 0.5) # areia
			elif h < 5.5:
				c = Color(0.32, 0.62, 0.28).lerp(Color(0.45, 0.72, 0.3), clampf(h / 5.5, 0.0, 1.0))
			elif h < 11.0:
				c = Color(0.45, 0.5, 0.42)
			else:
				c = Color(0.85, 0.87, 0.9)
			# Caminho de terra do spawn às ruínas (x perto de 0)
			if absf(x - (16.0 * sin(z * 0.045) + 9.0)) < 2.4 and z > -95.0 and z < 92.0 and h > 0.5:
				c = Color(0.62, 0.5, 0.36)
			colors.append(c)
	for iz in GRID:
		for ix in GRID:
			var a := iz * (GRID + 1) + ix
			var b := a + 1
			var c2 := a + GRID + 1
			var d := c2 + 1
			indices.append_array([a, c2, b, b, c2, d])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# Normais suaves a partir da malha indexada
	var st := SurfaceTool.new()
	st.create_from(mesh, 0)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = noise_tex(Color(0.72, 0.78, 0.66), Color(1.05, 1.08, 0.95), 0.08, 42)
	m.uv1_scale = Vector3(60.0, 60.0, 60.0)
	m.roughness = 1.0
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	add_child(mi)
	# Colisão do terreno
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var hm := HeightMapShape3D.new()
	hm.map_width = GRID + 1
	hm.map_depth = GRID + 1
	var data := PackedFloat32Array()
	for iz in GRID + 1:
		for ix in GRID + 1:
			data.append(height_at(-WORLD_SIZE * 0.5 + ix * step, -WORLD_SIZE * 0.5 + iz * step))
	hm.map_data = data
	shape.shape = hm
	shape.scale = Vector3(step, 1.0, step)
	body.add_child(shape)
	add_child(body)

func _build_water() -> void:
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.12, 0.42, 0.88, 0.82)
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.roughness = 0.12
	wm.metallic = 0.15
	wm.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Fita do rio serpenteando
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	var steps := 90
	for i in steps + 1:
		var z := lerpf(-128.0, 118.0, float(i) / steps)
		var cx := 16.0 * sin(z * 0.045)
		var y := 0.05 if z < 100.0 else -0.35
		verts.append(Vector3(cx - 3.4, y, z))
		verts.append(Vector3(cx + 3.4, y, z))
		if i < steps:
			var a := i * 2
			idx.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = idx
	var river := ArrayMesh.new()
	river.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var rmi := MeshInstance3D.new()
	rmi.mesh = river
	rmi.material_override = wm
	add_child(rmi)
	# Lago a leste
	var lake := MeshInstance3D.new()
	var lp := PlaneMesh.new()
	lp.size = Vector2(52.0, 44.0)
	lake.mesh = lp
	lake.position = Vector3(62.0, 0.0, -18.0)
	lake.material_override = wm
	add_child(lake)
	# Oceano ao sul
	var ocean := MeshInstance3D.new()
	var op := PlaneMesh.new()
	op.size = Vector2(700.0, 320.0)
	ocean.mesh = op
	ocean.position = Vector3(0.0, -0.45, 245.0)
	ocean.material_override = wm
	add_child(ocean)

func _scatter(count: int, min_h: float, seed_value: int) -> Array[Transform3D]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var out: Array[Transform3D] = []
	var tries := 0
	while out.size() < count and tries < count * 30:
		tries += 1
		var x := rng.randf_range(-115.0, 115.0)
		var z := rng.randf_range(-115.0, 115.0)
		var h := height_at(x, z)
		if h < min_h or h > 9.0:
			continue
		if absf(x - (16.0 * sin(z * 0.045) + 9.0)) < 4.5 or absf(x - 16.0 * sin(z * 0.045)) < 6.0:
			continue # fora do caminho
		if Vector2(x - 16.0, z - 82.0).length() < 9.0 or z > 96.0:
			continue # fora do spawn
		var s := rng.randf_range(0.8, 1.5)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.9, 1.25), s))
		out.append(Transform3D(basis, Vector3(x, h - 0.15, z)))
	return out

func _multimesh(mesh: Mesh, material: Material, transforms: Array[Transform3D]) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = material
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

func _build_vegetation() -> void:
	var trees := _scatter(460, 0.6, 12345)
	# Troncos
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.22
	trunk.bottom_radius = 0.38
	trunk.height = 2.6
	trunk.radial_segments = 7
	var trunk_t: Array[Transform3D] = []
	var canopy_t: Array[Transform3D] = []
	for t in trees:
		trunk_t.append(Transform3D(t.basis, t.origin + Vector3(0, 1.3, 0)))
		canopy_t.append(Transform3D(t.basis.scaled(Vector3(1.0, 1.15, 1.0)), t.origin + Vector3(0, 3.9, 0)))
	_multimesh(trunk, detailed_mat(Color(0.23, 0.15, 0.09), Color(0.48, 0.34, 0.2), 0.12, 7, 2.0), trunk_t)
	# Copas largas e densas (referência do Ryan)
	var canopy := SphereMesh.new()
	canopy.radius = 1.9
	canopy.height = 3.4
	canopy.radial_segments = 14
	canopy.rings = 9
	var leaf_mat := detailed_mat(Color(0.08, 0.32, 0.1), Color(0.38, 0.68, 0.24), 0.16, 11, 3.0)
	_multimesh(canopy, leaf_mat, canopy_t)
	# Segunda camada de copa deslocada = árvore cheia, nada de bolinha low poly
	var canopy2_t: Array[Transform3D] = []
	for t in trees:
		canopy2_t.append(Transform3D(t.basis.scaled(Vector3(0.72, 0.8, 0.72)), t.origin + Vector3(1.1, 4.9, 0.5)))
	_multimesh(canopy, leaf_mat, canopy2_t)
	# Pinheiros nas encostas
	var pines := _scatter(90, 4.0, 777)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.05
	cone.bottom_radius = 1.5
	cone.height = 4.6
	cone.radial_segments = 8
	var pine_t: Array[Transform3D] = []
	for t in pines:
		pine_t.append(Transform3D(t.basis, t.origin + Vector3(0, 2.6, 0)))
	_multimesh(cone, detailed_mat(Color(0.06, 0.26, 0.14), Color(0.2, 0.5, 0.28), 0.14, 13, 3.0), pine_t)
	# Pedras
	var rocks := _scatter(70, 0.4, 999)
	var rock := SphereMesh.new()
	rock.radius = 0.9
	rock.height = 1.2
	rock.radial_segments = 7
	rock.rings = 4
	_multimesh(rock, detailed_mat(Color(0.32, 0.33, 0.35), Color(0.68, 0.68, 0.66), 0.1, 17, 2.0), rocks)
	# Grama densa em tufos (instanciada, leve)
	var grass_pts := _scatter(2600, 0.7, 31337)
	var blade := CylinderMesh.new()
	blade.top_radius = 0.01
	blade.bottom_radius = 0.16
	blade.height = 0.55
	blade.radial_segments = 5
	var grass_t: Array[Transform3D] = []
	for t in grass_pts:
		grass_t.append(Transform3D(t.basis.scaled(Vector3(1.0, 1.0, 1.0)), t.origin + Vector3(0, 0.28, 0)))
	_multimesh(blade, detailed_mat(Color(0.14, 0.42, 0.14), Color(0.45, 0.72, 0.26), 0.2, 19, 1.0), grass_t)
	# Flores coloridas espalhadas
	var flower_pts := _scatter(420, 0.8, 4242)
	var flower := SphereMesh.new()
	flower.radius = 0.13
	flower.height = 0.26
	flower.radial_segments = 8
	flower.rings = 5
	var flower_t: Array[Transform3D] = []
	for t in flower_pts:
		flower_t.append(Transform3D(Basis.IDENTITY, t.origin + Vector3(0, 0.42, 0)))
	_multimesh(flower, mat(Color(0.95, 0.75, 0.25), 0.6), flower_t)
	# Colisão simples só nos troncos próximos ao caminho é omitida no protótipo;
	# o jogador atravessa copas, mas o terreno segura o movimento.

func _box(pos: Vector3, size: Vector3, color: Color, rot_y := 0.0) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.rotation.y = rot_y
	mi.material_override = detailed_mat(color.darkened(0.35), color.lightened(0.18), 0.09, 23, 1.6)
	add_child(mi)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.position = pos
	body.rotation.y = rot_y
	body.add_child(cs)
	add_child(body)

func _build_ruins() -> void:
	var base := Vector3(-42.0, height_at(-42.0, -6.0), -6.0)
	var stone := Color(0.72, 0.7, 0.66)
	_box(base + Vector3(0, 0.3, 0), Vector3(16, 0.6, 12), stone)
	for i in 6:
		var x := -6.5 + i * 2.6
		var hgt := 4.5 if i % 2 == 0 else 2.6
		_box(base + Vector3(x, 0.6 + hgt * 0.5, -4.5), Vector3(0.9, hgt, 0.9), stone)
		_box(base + Vector3(x, 0.6 + hgt * 0.5, 4.5), Vector3(0.9, hgt * 0.7, 0.9), stone)
	_box(base + Vector3(0, 5.4, -4.5), Vector3(15, 0.7, 1.1), stone)
	_box(base + Vector3(0, 1.1, 0), Vector3(3.2, 1.0, 1.6), Color(0.6, 0.58, 0.55)) # altar
	# Cristal mágico sobre o altar
	var crystal := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(0.7, 1.6, 0.7)
	crystal.mesh = prism
	crystal.position = base + Vector3(0, 2.6, 0)
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color(0.4, 0.85, 1.0)
	cm.emission_enabled = true
	cm.emission = Color(0.3, 0.75, 1.0)
	cm.emission_energy_multiplier = 1.6
	crystal.material_override = cm
	crystal.name = "Crystal"
	add_child(crystal)
	# Ponte de pedra arqueada sobre o rio (z=20, rio em x≈12)
	var bx := 16.0 * sin(20.0 * 0.045)
	for i in 9:
		var t := float(i) / 8.0
		var px := bx + lerpf(-9.0, 9.0, t)
		var py := 1.1 + sin(t * PI) * 1.7
		_box(Vector3(px, py, 20.0), Vector3(2.4, 0.55, 4.6), stone)
	_box(Vector3(bx - 4.5, 0.7, 20.0), Vector3(1.4, 2.6, 4.2), stone)
	_box(Vector3(bx + 4.5, 0.7, 20.0), Vector3(1.4, 2.6, 4.2), stone)
	_box(Vector3(bx, 3.15, 17.9), Vector3(18.5, 0.5, 0.45), stone)
	_box(Vector3(bx, 3.15, 22.1), Vector3(18.5, 0.5, 0.45), stone)

func _build_player() -> void:
	player = CharacterBody3D.new()
	player.collision_layer = 2
	player.collision_mask = 1
	player.floor_snap_length = 0.5
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.38
	cap.height = 1.75
	cs.shape = cap
	cs.position.y = 0.9
	player.add_child(cs)
	# Corpo visível: túnica + cabeça + espada nas costas
	var body_mi := MeshInstance3D.new()
	var body_mesh := CapsuleMesh.new()
	body_mesh.radius = 0.36
	body_mesh.height = 1.35
	body_mi.mesh = body_mesh
	body_mi.position.y = 0.85
	body_mi.material_override = mat(Color(0.16, 0.32, 0.62), 0.7)
	body_mi.name = "FallbackBody"
	player.add_child(body_mi)
	var head := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.27
	head_mesh.height = 0.54
	head.mesh = head_mesh
	head.position.y = 1.78
	head.material_override = mat(Color(0.92, 0.72, 0.58), 0.6)
	head.name = "FallbackHead"
	player.add_child(head)
	var hair := MeshInstance3D.new()
	var hair_mesh := SphereMesh.new()
	hair_mesh.radius = 0.29
	hair_mesh.height = 0.42
	hair.mesh = hair_mesh
	hair.position = Vector3(0, 1.9, 0.05)
	hair.material_override = mat(Color(0.12, 0.1, 0.1), 0.8)
	hair.name = "FallbackHair"
	player.add_child(hair)
	var sword := MeshInstance3D.new()
	var sword_mesh := BoxMesh.new()
	sword_mesh.size = Vector3(0.07, 1.15, 0.16)
	sword.mesh = sword_mesh
	sword.position = Vector3(0.22, 1.25, 0.34)
	sword.rotation.z = 0.5
	sword.material_override = mat(Color(0.8, 0.83, 0.88), 0.35)
	sword.name = "FallbackSword"
	player.add_child(sword)
	player.position = SPAWN + Vector3(0, height_at(SPAWN.x, SPAWN.z) + 0.2, 0)
	add_child(player)
	# Câmera terceira pessoa com colisão (SpringArm)
	yaw_node = Node3D.new()
	add_child(yaw_node)
	pitch_node = Node3D.new()
	yaw_node.add_child(pitch_node)
	spring = SpringArm3D.new()
	spring.spring_length = cam_dist
	spring.collision_mask = 1
	spring.margin = 0.4
	pitch_node.add_child(spring)
	camera = Camera3D.new()
	camera.fov = 62.0
	spring.add_child(camera)
	_load_hero_model()

func _load_hero_model() -> void:
	# Modelo bonito do herói já existente no projeto; carrega em segundo
	# plano sem travar a abertura. Se falhar, o visual simples continua.
	if ResourceLoader.exists("res://assets/models/male.glb"):
		var err := ResourceLoader.load_threaded_request("res://assets/models/male.glb", "", true)
		hero_loading = err == OK

func _poll_hero_model() -> void:
	if not hero_loading or hero_loaded:
		return
	var status := ResourceLoader.load_threaded_get_status("res://assets/models/male.glb")
	if status == ResourceLoader.THREAD_LOAD_LOADED:
		hero_loading = false
		var scene := ResourceLoader.load_threaded_get("res://assets/models/male.glb") as PackedScene
		if scene:
			hero_visual = scene.instantiate() as Node3D
			player.add_child(hero_visual)
			# Ajusta escala para ~1,8 m de altura
			var aabb := AABB()
			var first := true
			for node in hero_visual.find_children("*", "MeshInstance3D", true, false):
				var mi := node as MeshInstance3D
				var box: AABB = mi.global_transform * mi.get_aabb()
				aabb = box if first else aabb.merge(box)
				first = false
			if aabb.size.y > 0.1:
				var k := 1.8 / aabb.size.y
				hero_visual.scale = Vector3(k, k, k)
				hero_visual.position.y = -aabb.position.y * k
			hero_visual.rotation.y = PI
			for n in ["FallbackBody", "FallbackHead", "FallbackHair", "FallbackSword"]:
				var fb := player.get_node_or_null(n) as Node3D
				if fb:
					fb.visible = false
			var players := hero_visual.find_children("*", "AnimationPlayer", true, false)
			if players.size() > 0:
				hero_anim = players[0] as AnimationPlayer
			hero_loaded = true
	elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		hero_loading = false

func _update_hero_anim() -> void:
	if not hero_anim:
		return
	var want := ""
	var names := hero_anim.get_animation_list()
	for n in names:
		var low := n.to_lower()
		if move_speed_now > 6.5 and ("run" in low or "sprint" in low):
			want = n
			break
		if move_speed_now > 0.6 and ("walk" in low or "jog" in low):
			want = n
		if move_speed_now <= 0.6 and want == "" and "idle" in low:
			want = n
	if want != "" and hero_anim.current_animation != want:
		var anim := hero_anim.get_animation(want)
		if anim:
			anim.loop_mode = Animation.LOOP_LINEAR
		hero_anim.play(want)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var title := Label.new()
	title.text = "ELDORIA — Protótipo Base Nova"
	title.position = Vector2(24, 18)
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color.WHITE)
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	layer.add_child(title)
	var hint := Label.new()
	hint.text = "Joystick à esquerda • arraste à direita p/ câmera • siga o caminho até as ruínas"
	hint.position = Vector2(24, 58)
	hint.add_theme_font_size_override("font_size", 20)
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	layer.add_child(hint)
	joy_base = ColorRect.new()
	joy_base.color = Color(1, 1, 1, 0.16)
	joy_base.size = Vector2(170, 170)
	joy_base.visible = false
	layer.add_child(joy_base)
	joy_knob = ColorRect.new()
	joy_knob.color = Color(1, 1, 1, 0.4)
	joy_knob.size = Vector2(72, 72)
	joy_knob.visible = false
	layer.add_child(joy_knob)
	_make_button(layer, "PULAR", Vector2(-190, -210), func() -> void: jump_queued = true)
	var run_btn := _make_button(layer, "CORRER", Vector2(-360, -150), func() -> void: pass)
	run_btn.button_down.connect(func() -> void: run_held = true)
	run_btn.button_up.connect(func() -> void: run_held = false)

func _make_button(layer: CanvasLayer, text: String, offset: Vector2, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(150, 84)
	b.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	b.position = offset
	b.add_theme_font_size_override("font_size", 24)
	b.pressed.connect(on_press)
	layer.add_child(b)
	return b

func _unhandled_input(event: InputEvent) -> void:
	var vp := get_viewport().get_visible_rect().size
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			if t.position.x < vp.x * 0.45 and joy_id == -1:
				joy_id = t.index
				joy_active = true
				joy_origin = t.position
				joy_vec = Vector2.ZERO
				joy_base.visible = true
				joy_knob.visible = true
				joy_base.position = joy_origin - joy_base.size * 0.5
				joy_knob.position = joy_origin - joy_knob.size * 0.5
			elif cam_touch_id == -1:
				cam_touch_id = t.index
		else:
			if t.index == joy_id:
				joy_id = -1
				joy_active = false
				joy_vec = Vector2.ZERO
				joy_base.visible = false
				joy_knob.visible = false
			if t.index == cam_touch_id:
				cam_touch_id = -1
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == joy_id:
			var delta := d.position - joy_origin
			if delta.length() > 70.0:
				delta = delta.normalized() * 70.0
			joy_vec = delta / 70.0
			if joy_vec.length() < 0.14:
				joy_vec = Vector2.ZERO
			joy_knob.position = joy_origin + delta - joy_knob.size * 0.5
		elif d.index == cam_touch_id:
			cam_yaw -= d.relative.x * 0.005
			cam_pitch = clampf(cam_pitch + d.relative.y * 0.004, -0.15, 1.15)

func _physics_process(delta: float) -> void:
	var input_vec := joy_vec
	if Input.is_key_pressed(KEY_A): input_vec.x -= 1.0
	if Input.is_key_pressed(KEY_D): input_vec.x += 1.0
	if Input.is_key_pressed(KEY_W): input_vec.y -= 1.0
	if Input.is_key_pressed(KEY_S): input_vec.y += 1.0
	if input_vec.length() > 1.0:
		input_vec = input_vec.normalized()
	var running := run_held or Input.is_key_pressed(KEY_SHIFT)
	var speed := 9.5 if running else 5.2
	var basis_yaw := Basis(Vector3.UP, cam_yaw)
	var dir := (basis_yaw * Vector3(input_vec.x, 0.0, input_vec.y))
	if dir.length() > 0.01:
		dir = dir.normalized()
		var target_yaw := atan2(-dir.x, -dir.z)
		player.rotation.y = lerp_angle(player.rotation.y, target_yaw, delta * 10.0)
	if player.is_on_floor():
		vel_y = -2.0
		if jump_queued or Input.is_key_pressed(KEY_SPACE):
			vel_y = 8.2
	else:
		vel_y -= 22.0 * delta
	jump_queued = false
	move_speed_now = speed * input_vec.length()
	player.velocity = Vector3(dir.x * move_speed_now, vel_y, dir.z * move_speed_now)
	player.move_and_slide()
	if player.position.y < -10.0:
		player.position = SPAWN + Vector3(0, height_at(SPAWN.x, SPAWN.z) + 1.0, 0)
		vel_y = 0.0
	# Câmera segue atrás/acima do herói
	yaw_node.position = player.position + Vector3(0, 1.7, 0)
	yaw_node.rotation.y = cam_yaw
	pitch_node.rotation.x = -cam_pitch
	_poll_hero_model()
	_update_hero_anim()
	var crystal := get_node_or_null("Crystal") as Node3D
	if crystal:
		crystal.rotation.y += delta * 1.4
		crystal.position.y += sin(Time.get_ticks_msec() * 0.002) * delta * 0.25
