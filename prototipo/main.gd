extends Node3D
## Eldoria — visual v2
## Mapa + personagem principal, com assets reais CC0/MIT.
## Sem loading bloqueante: terreno, herói jogável, câmera e HUD nascem
## primeiro; modelos/texturas entram em segundo plano (res:// no build
## completo, download com cache em user:// como fallback).

const WORLD_SIZE := 360.0
const GRID := 192
const SPAWN := Vector3(30.0, 0.0, 74.0)
const RUINS := Vector3(-58.0, 0.0, 4.0)
const BRIDGE_Z := 38.0
const ASSET_DIR := "res://assets/visual/"
const CACHE_DIR := "user://eldoria_visual_assets/"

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
	"paladin.glb": "https://assets.stoicsoft.com/1designtool/3d/models/paladin/a717b1868f/model.glb",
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
var fallback_visual: Node3D
var camera: Camera3D
var spring: SpringArm3D
var yaw_node: Node3D
var pitch_node: Node3D
var cam_yaw := 0.38
var cam_pitch := 0.27
var cam_dist := 6.9
var facing := Vector3(-0.37, 0.0, -0.93).normalized()
var vel_y := 0.0
var move_speed_now := 0.0
var anim_time := 0.0

var joy_active := false
var joy_id := -1
var joy_origin := Vector2.ZERO
var joy_vec := Vector2.ZERO
var cam_touch_id := -1
var run_held := false
var jump_queued := false
var joy_base: Panel
var joy_knob: Panel
var status_label: Label
var assets_ready := false
var shot_mode := ""
var shot_out := ""
var shot_frames := 0
var terrain_material: ShaderMaterial
var stone_material: StandardMaterial3D
var cobble_material: StandardMaterial3D
var crystal: MeshInstance3D
var rock_texture: Texture2D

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

func river_x(z: float) -> float:
	return 23.0 * sin(z * 0.03) + 7.0 * sin(z * 0.012 + 1.7)

func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t := clampf((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

func height_at(x: float, z: float) -> float:
	var h := 2.4 + noise_a.get_noise_2d(x, z) * 2.3 + noise_b.get_noise_2d(x, z) * 0.55
	# Montanhas recortadas ao norte, oeste e leste, como a foto-conceito.
	var north := _smoothstep(-68.0, -152.0, z)
	var west := _smoothstep(-116.0, -170.0, x) * 0.62
	var east := _smoothstep(122.0, 174.0, x) * 0.62
	var mountain := maxf(north, maxf(west, east))
	var ridge := 1.0 - absf(noise_a.get_noise_2d(x * 1.35, z * 1.35))
	ridge = ridge * ridge
	h += mountain * (13.0 + ridge * 42.0 + maxf(noise_c.get_noise_2d(x, z), 0.0) * 16.0)
	# Rio serpenteando pelo centro do vale.
	var river_d := absf(x - river_x(z))
	h = lerpf(-0.85, h, _smoothstep(3.4, 10.5, river_d))
	# Lago oval a leste.
	var lake_q := Vector2((x - 74.0) / 31.0, (z + 30.0) / 22.0).length()
	h = lerpf(-1.55, h, _smoothstep(0.82, 1.28, lake_q))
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

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(CACHE_DIR)
	_build_environment()
	_build_terrain()
	_build_water()
	_build_bridge_and_ruins_base()
	_build_player()
	_build_hud()
	_load_assets_async()

func _build_environment() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-54.0, -38.0, 0.0)
	sun.light_color = Color(1.0, 0.94, 0.84)
	sun.light_energy = 1.45
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 95.0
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
	add_child(we)
	_build_clouds()

func _build_clouds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1, 1, 1, 0.38)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in 26:
		var mi := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = rng.randf_range(9.0, 22.0)
		sphere.height = sphere.radius * rng.randf_range(0.32, 0.5)
		sphere.radial_segments = 18
		sphere.rings = 8
		mi.mesh = sphere
		mi.material_override = mat
		mi.position = Vector3(rng.randf_range(-320, 320), rng.randf_range(115, 165), rng.randf_range(-340, 60))
		mi.scale = Vector3(rng.randf_range(1.4, 2.4), 1.0, rng.randf_range(0.7, 1.1))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

func _terrain_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_schlick_ggx;
uniform sampler2D grass_diff : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grass_nor : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D forest_diff : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D forest_nor : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_diff : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_nor : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D cliff_diff : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D cobble_diff : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D cobble_nor : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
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
	grass = mix(grass, texture(grass_diff, uv2).rgb * vec3(0.58, 0.95, 0.42), 0.45);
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
	vec3 path = texture(forest_diff, wp.xz * 0.3).rgb * vec3(1.25, 1.05, 0.78);
	path = mix(path, vec3(0.58, 0.45, 0.3), 0.34);
	col = mix(col, path, mask.r * 0.92);
	ALBEDO = col;
	vec3 nmap = mix(texture(grass_nor, uv1).rgb, texture(forest_nor, uv1 * 0.8).rgb, forest_w);
	nmap = mix(nmap, texture(rock_nor, wp.xz * 0.055).rgb, rock_w);
	nmap = mix(nmap, texture(cobble_nor, wp.xz * 0.48).rgb, mask.r);
	NORMAL_MAP = nmap;
	NORMAL_MAP_DEPTH = 0.85;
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
	float flow = vnoise(wp.xz * 0.55 + vec2(TIME * 0.22, -TIME * 0.48));
	float flow2 = vnoise(wp.xz * 1.7 + vec2(-TIME * 0.35, TIME * 0.18));
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	vec3 col = mix(deep.rgb, shallow.rgb, flow * 0.55 + fres * 0.45);
	float sparkle = smoothstep(0.86, 0.99, flow2) * 0.35;
	float foam = smoothstep(0.78, 0.98, vnoise(wp.xz * 2.6 + vec2(0.0, -TIME * 0.8))) * 0.18;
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
	return m

func _build_water() -> void:
	var mat := _water_material(Color(0.015, 0.24, 0.55, 1), Color(0.12, 0.62, 0.95, 1))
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
	disc.height = 0.08
	disc.radial_segments = 48
	lake.mesh = disc
	lake.material_override = _water_material(Color(0.01, 0.22, 0.52, 1), Color(0.08, 0.48, 0.88, 1))
	lake.position = Vector3(74.0, 0.18, -30.0)
	lake.scale = Vector3(28.0, 1.0, 20.0)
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

func _build_bridge_and_ruins_base() -> void:
	stone_material = StandardMaterial3D.new()
	stone_material.albedo_color = Color(1.05, 1.02, 0.96)
	stone_material.roughness = 0.92
	stone_material.uv1_scale = Vector3(0.35, 0.35, 0.35)
	cobble_material = StandardMaterial3D.new()
	cobble_material.albedo_color = Color(1.02, 0.98, 0.92)
	cobble_material.roughness = 0.95
	cobble_material.uv1_scale = Vector3(0.5, 0.5, 0.5)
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
	# Colisão simples do tabuleiro em rampas.
	var body := StaticBody3D.new()
	bridge.add_child(body)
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
	# Plataforma circular das ruínas.
	var ruins := Node3D.new()
	ruins.position = Vector3(RUINS.x, 3.1, RUINS.z)
	ruins.name = "Ruins"
	add_child(ruins)
	_cylinder(ruins, Vector3(0, 0.28, 0), 13.5, 0.56, stone_material, 44)
	_cylinder(ruins, Vector3(0, 0.68, 0), 10.8, 0.5, cobble_material, 40)
	_cylinder(ruins, Vector3(0, 1.02, 0), 4.4, 0.42, stone_material, 32)
	# Altar e cristal do Véu.
	_box(ruins, Vector3(0, 1.55, 0), Vector3(2.5, 0.75, 1.5), stone_material)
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
	spring.spring_length = cam_dist
	spring.margin = 0.35
	pitch_node.add_child(spring)
	camera = Camera3D.new()
	camera.fov = 58.0
	camera.far = 520.0
	camera.position = Vector3(0, 0, cam_dist)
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
	title.text = "ELDORIA  •  Vale do Véu"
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
	status_label = Label.new()
	status_label.text = "Preparando o Vale do Véu…"
	status_label.position = Vector2(20, 132)
	status_label.add_theme_font_size_override("font_size", 17)
	status_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.92))
	status_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	status_label.add_theme_constant_override("shadow_offset_x", 2)
	status_label.add_theme_constant_override("shadow_offset_y", 2)
	root.add_child(status_label)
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
	buttons.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	buttons.position = Vector2(-178, -196)
	buttons.add_theme_constant_override("separation", 12)
	root.add_child(buttons)
	for spec in [["PULAR", "jump"], ["CORRER", "run"]]:
		var b := Button.new()
		b.text = spec[0]
		b.custom_minimum_size = Vector2(150, 72)
		b.add_theme_font_size_override("font_size", 21)
		b.add_theme_stylebox_override("normal", _panel_style(Color(0.04, 0.1, 0.18, 0.62), 36))
		b.add_theme_stylebox_override("pressed", _panel_style(Color(0.16, 0.42, 0.8, 0.78), 36))
		if spec[1] == "jump":
			b.button_down.connect(func() -> void: jump_queued = true)
		else:
			b.button_down.connect(func() -> void: run_held = true)
			b.button_up.connect(func() -> void: run_held = false)
		buttons.add_child(b)

func _update_joy_visual() -> void:
	var viewport := get_viewport().get_visible_rect().size
	var base_pos := Vector2(34, viewport.y - 184) if not joy_active else joy_origin - Vector2(75, 75)
	joy_base.position = base_pos
	joy_knob.position = base_pos + Vector2(44, 44) + joy_vec * 42.0

func _unhandled_input(event: InputEvent) -> void:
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
			joy_vec = delta / 58.0
			if joy_vec.length() > 1.0:
				joy_vec = joy_vec.normalized()
			_update_joy_visual()
		elif d.index == cam_touch_id:
			cam_yaw -= d.relative.x * 0.005
			cam_pitch = clampf(cam_pitch + d.relative.y * 0.004, 0.05, 1.05)
	elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		var m := event as InputEventMouseMotion
		cam_yaw -= m.relative.x * 0.005
		cam_pitch = clampf(cam_pitch + m.relative.y * 0.004, 0.05, 1.05)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			cam_dist = clampf(cam_dist - 0.7, 4.5, 14.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			cam_dist = clampf(cam_dist + 0.7, 4.5, 14.0)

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

func _physics_process(delta: float) -> void:
	if player == null:
		return
	var input := _input_vector()
	var forward := Vector3(-sin(cam_yaw), 0, -cos(cam_yaw))
	var right := Vector3(cos(cam_yaw), 0, -sin(cam_yaw))
	var wish := (right * input.x - forward * input.y)
	if wish.length() > 1.0:
		wish = wish.normalized()
	var running := run_held or Input.is_key_pressed(KEY_SHIFT)
	var speed := 8.6 if running else 5.2
	var horizontal := wish * speed
	if player.is_on_floor():
		vel_y = -1.0
		if jump_queued or Input.is_key_pressed(KEY_SPACE):
			vel_y = 7.4
	else:
		vel_y = maxf(vel_y - 21.0 * delta, -28.0)
	jump_queued = false
	player.velocity = Vector3(horizontal.x, vel_y, horizontal.z)
	player.move_and_slide()
	if player.global_position.y < -4.0:
		player.global_position = Vector3(SPAWN.x, height_at(SPAWN.x, SPAWN.z) + 0.5, SPAWN.z)
		vel_y = 0.0
	move_speed_now = Vector2(player.velocity.x, player.velocity.z).length()
	if wish.length() > 0.12:
		facing = facing.slerp(wish.normalized(), clampf(delta * 10.0, 0.0, 1.0)).normalized()
	hero_visual.rotation.y = lerp_angle(hero_visual.rotation.y, atan2(facing.x, facing.z), clampf(delta * 12.0, 0.0, 1.0))
	anim_time += delta * (1.0 + move_speed_now * 1.35)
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
	spring.spring_length = cam_dist
	camera.position = Vector3(0, 0, cam_dist)
	camera.rotation = Vector3.ZERO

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
	var wanted := {
		"hips": "mixamorig_Hips", "spine": "mixamorig_Spine", "chest": "mixamorig_Spine1",
		"head": "mixamorig_Head", "arm_l": "mixamorig_LeftArm", "arm_r": "mixamorig_RightArm",
		"fore_l": "mixamorig_LeftForeArm", "fore_r": "mixamorig_RightForeArm",
		"leg_l": "mixamorig_LeftUpLeg", "leg_r": "mixamorig_RightUpLeg",
		"shin_l": "mixamorig_LeftLeg", "shin_r": "mixamorig_RightLeg",
		"foot_l": "mixamorig_LeftFoot", "foot_r": "mixamorig_RightFoot",
	}
	for key in wanted:
		var idx := hero_skeleton.find_bone(wanted[key])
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

func _animate_hero(_delta: float) -> void:
	if hero_skeleton == null:
		if fallback_visual != null:
			fallback_visual.position.y = absf(sin(anim_time * 2.0)) * 0.035 * clampf(move_speed_now / 5.0, 0.0, 1.0)
		return
	var speed_factor := clampf(move_speed_now / 8.6, 0.0, 1.0)
	var stride := sin(anim_time * 3.15)
	var stride2 := cos(anim_time * 3.15)
	var swing := stride * lerpf(0.04, 0.78, speed_factor)
	var idle := sin(Time.get_ticks_msec() * 0.0016) * 0.025
	_pose_bone("leg_l", Vector3.RIGHT, swing)
	_pose_bone("leg_r", Vector3.RIGHT, -swing)
	_pose_bone("shin_l", Vector3.RIGHT, maxf(-stride2, 0.0) * 0.72 * speed_factor + 0.03)
	_pose_bone("shin_r", Vector3.RIGHT, maxf(stride2, 0.0) * 0.72 * speed_factor + 0.03)
	_pose_bone("foot_l", Vector3.RIGHT, -swing * 0.35)
	_pose_bone("foot_r", Vector3.RIGHT, swing * 0.35)
	_pose_bone_euler("arm_l", Vector3(-swing * 0.72 + idle, 0.0, -1.18))
	_pose_bone_euler("arm_r", Vector3(swing * 0.72 - idle, 0.0, 1.18))
	_pose_bone("fore_l", Vector3.RIGHT, -0.22 - maxf(stride, 0.0) * 0.35 * speed_factor)
	_pose_bone("fore_r", Vector3.RIGHT, -0.22 - maxf(-stride, 0.0) * 0.35 * speed_factor)
	_pose_bone("spine", Vector3.RIGHT, 0.05 + speed_factor * 0.12 + idle * 0.4)
	_pose_bone("chest", Vector3.UP, stride * 0.07 * speed_factor)
	_pose_bone("head", Vector3.RIGHT, -0.04 - speed_factor * 0.05)
	if hero_bones.has("hips"):
		var idx: int = hero_bones["hips"]
		var rest: Transform3D = hero_rest["hips"]
		var bob := absf(stride2) * 0.055 * speed_factor + sin(Time.get_ticks_msec() * 0.0016) * 0.008
		hero_skeleton.set_bone_pose_position(idx, rest.origin + Vector3(0, bob, 0))
		_pose_bone("hips", Vector3.UP, -stride * 0.06 * speed_factor)

func _process(_delta: float) -> void:
	if crystal != null:
		crystal.rotation.y += _delta * 0.8
		crystal.position.y = 3.15 + sin(Time.get_ticks_msec() * 0.0018) * 0.16
	_update_joy_visual()
	if shot_mode != "" and assets_ready:
		shot_frames += 1
		_update_camera(0.0)
		if shot_frames == 10:
			_capture_shot()

func _asset_path(file_name: String) -> String:
	var res_path := ASSET_DIR + file_name
	if ResourceLoader.exists(res_path) or FileAccess.file_exists(res_path):
		return res_path
	var cache_path := CACHE_DIR + file_name
	if FileAccess.file_exists(cache_path):
		return cache_path
	return ""

func _download(url: String, dest: String) -> bool:
	var http := HTTPRequest.new()
	http.timeout = 90.0
	add_child(http)
	var err := http.request(url)
	if err != OK:
		http.queue_free()
		return false
	var result: Array = await http.request_completed
	http.queue_free()
	if result[0] != HTTPRequest.RESULT_SUCCESS or int(result[1]) != 200:
		return false
	var body: PackedByteArray = result[3]
	if body.size() < 1024:
		return false
	var file := FileAccess.open(dest, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(body)
	file.close()
	return true

func _ensure_assets() -> void:
	var missing: Array[String] = []
	for file_name in ASSET_URLS:
		if _asset_path(file_name) == "":
			missing.append(file_name)
	var kaykit_missing := false
	for file_name in KAYKIT_FILES:
		if _asset_path(file_name) == "":
			kaykit_missing = true
	var total := missing.size() + (1 if kaykit_missing else 0)
	var done := 0
	for file_name in missing:
		status_label.text = "Baixando o Vale do Véu… %d/%d" % [done, total]
		await _download(ASSET_URLS[file_name], CACHE_DIR + file_name)
		done += 1
	if kaykit_missing:
		status_label.text = "Baixando as ruínas antigas…"
		var zip_path := CACHE_DIR + "kaykit_dungeon.zip"
		if await _download(KAYKIT_ZIP_URL, zip_path):
			var zip := ZIPReader.new()
			if zip.open(zip_path) == OK:
				for member in zip.get_files():
					var base := member.get_file()
					var normalized := base.replace(".gltf.glb", ".glb")
					if normalized in KAYKIT_FILES:
						var data := zip.read_file(member)
						var out := FileAccess.open(CACHE_DIR + normalized, FileAccess.WRITE)
						if out != null:
							out.store_buffer(data)
							out.close()
				zip.close()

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
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

func _apply_textures() -> void:
	var grass := _load_texture("leafy_grass_diff.jpg")
	var grass_n := _load_texture("leafy_grass_nor_gl.jpg")
	var forest := _load_texture("forest_ground_04_diff.jpg")
	var forest_n := _load_texture("forest_ground_04_nor_gl.jpg")
	var rock := _load_texture("rock_face_03_diff.jpg")
	var rock_n := _load_texture("rock_face_03_nor_gl.jpg")
	var cliff := _load_texture("cliff_side_diff.jpg")
	var cobble := _load_texture("cobble_diff.jpg")
	var cobble_n := _load_texture("cobble_nor.jpg")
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
	if path.begins_with("res://"):
		var res := load(path)
		if res is PackedScene:
			return (res as PackedScene).instantiate() as Node3D
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(path, state) != OK:
		return null
	var scene := doc.generate_scene(state)
	return scene as Node3D

func _node_aabb(root: Node3D) -> AABB:
	var result := AABB()
	var first := true
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			var local := mi.get_aabb()
			var xf := root.global_transform.affine_inverse() * mi.global_transform if root.is_inside_tree() and mi.is_inside_tree() else mi.transform
			var transformed := xf * local
			if first:
				result = transformed
				first = false
			else:
				result = result.merge(transformed)
		for child in node.get_children():
			stack.append(child)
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

func _scatter_multimesh(file_name: String, transforms: Array[Transform3D], visibility_end: float, shadows: bool, tint := Color.WHITE, only_material := "") -> void:
	if transforms.is_empty():
		return
	var scene := _load_glb_scene(file_name)
	if scene == null:
		return
	var surfaces := _extract_surfaces(scene)
	scene.queue_free()
	# Divide em quadrantes para o Android descartar floresta fora da tela.
	var chunks: Dictionary = {}
	for xf in transforms:
		var key := Vector2i(floori((xf.origin.x + 180.0) / 90.0), floori((xf.origin.z + 180.0) / 90.0))
		if not chunks.has(key):
			chunks[key] = []
		chunks[key].append(xf)
	for key in chunks:
		var list: Array = chunks[key]
		for surface in surfaces:
			if only_material != "":
				var mat0: Material = surface["mesh"].surface_get_material(0)
				if mat0 == null or not mat0.resource_name.to_lower().contains(only_material):
					continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = surface["mesh"]
			mm.instance_count = list.size()
			for i in list.size():
				mm.set_instance_transform(i, list[i] * surface["transform"])
			if file_name == "rock.glb" and rock_texture != null and surface["mesh"].surface_get_material(0) is StandardMaterial3D:
				var rocky := (surface["mesh"].surface_get_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
				rocky.albedo_texture = rock_texture
				rocky.albedo_color = Color(1.0, 0.98, 0.94)
				rocky.uv1_scale = Vector3(0.6, 0.6, 0.6)
				surface["mesh"].surface_set_material(0, rocky)
			if tint != Color.WHITE and surface["mesh"].surface_get_material(0) is StandardMaterial3D:
				var tinted := (surface["mesh"].surface_get_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
				tinted.albedo_color *= tint
				surface["mesh"].surface_set_material(0, tinted)
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.visibility_range_end = visibility_end
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mmi)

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

func _build_vegetation() -> void:
	# Árvores reais detalhadas; escalas conferidas pelos bounds dos GLBs.
	_scatter_multimesh("tree_a.glb", _make_transforms(92, 1.25, 2.0, 101, true), 230.0, true, Color(0.82, 0.98, 0.8))
	_scatter_multimesh("tree_b.glb", _make_transforms(84, 1.25, 1.95, 202, true), 230.0, true, Color(0.85, 1.0, 0.82))
	_scatter_multimesh("tree_c.glb", _make_transforms(66, 1.2, 1.9, 303, true), 225.0, true, Color(0.8, 0.97, 0.78))
	_scatter_multimesh("pine.glb", _make_transforms(54, 1.2, 1.95, 404, true), 240.0, true, Color(0.78, 0.95, 0.8))
	_scatter_multimesh("bush.glb", _make_transforms(64, 0.75, 1.5, 505, false), 120.0, true)
	_scatter_multimesh("fern.glb", _make_transforms(300, 0.32, 0.58, 606, false), 82.0, false)
	_scatter_multimesh("grass.glb", _make_transforms(1450, 0.75, 1.45, 707, false), 72.0, false)
	_scatter_multimesh("rock.glb", _make_transforms(52, 0.32, 0.95, 808, false), 165.0, true)
	# Massa de copa escura entre as árvores detalhadas: fecha a floresta
	# como na foto-conceito sem multiplicar árvores caras.
	var canopy := _make_transforms(240, 1.5, 2.3, 1111, true)
	for i in canopy.size():
		var xf := canopy[i]
		xf.origin.y += 0.4
		canopy[i] = xf
	_scatter_multimesh("tree_b.glb", canopy, 190.0, true, Color(0.58, 0.88, 0.58), "leaves")
	# Árvore ancestral torta junto às ruínas, como referência visual do Ryan.
	_place_asset("twisted_tree.glb", Vector3(RUINS.x - 19.0, height_at(RUINS.x - 19.0, RUINS.z - 13.0) - 0.15, RUINS.z - 13.0), 13.5, 0.7)
	_place_asset("twisted_tree.glb", Vector3(48.0, height_at(48.0, 58.0) - 0.15, 58.0), 11.5, 2.4)
	# Rochas grandes nas margens do rio, lago e oceano.
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	var shore: Array[Transform3D] = []
	for i in 90:
		var z := rng.randf_range(-120.0, 118.0)
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var x := river_x(z) + side * rng.randf_range(5.2, 8.5)
		var s := rng.randf_range(0.28, 0.85)
		shore.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3.ONE * s), Vector3(x, maxf(height_at(x, z), 0.05) - 0.18, z)))
	_scatter_multimesh("rock.glb", shore, 170.0, true)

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
	# Paredes arqueadas e quebradas atrás do altar.
	_place_asset("wall_arched.glb", Vector3(-6.8, 0.92, -7.4), 5.4, 0.55, ruins)
	_place_asset("wall_arched.glb", Vector3(0.0, 0.92, -9.6), 6.0, 0.0, ruins)
	_place_asset("wall_broken.glb", Vector3(7.0, 0.92, -7.2), 4.4, -0.55, ruins)
	_place_asset("wall_cracked.glb", Vector3(-9.8, 0.92, 1.5), 4.8, PI * 0.5, ruins)
	_place_asset("wall_broken.glb", Vector3(9.8, 0.92, 2.2), 3.8, -PI * 0.5, ruins)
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

func _build_hero_asset() -> bool:
	var scene := _load_glb_scene("paladin.glb")
	if scene == null:
		return false
	if fallback_visual != null:
		fallback_visual.queue_free()
		fallback_visual = null
	var holder := Node3D.new()
	holder.name = "Paladin"
	hero_visual.add_child(holder)
	holder.add_child(scene)
	var aabb := _node_aabb(scene)
	if aabb.size.y > 0.001:
		var s := 1.88 / aabb.size.y
		scene.scale = Vector3.ONE * s
		scene.position = Vector3(-aabb.get_center().x * s, -aabb.position.y * s, -aabb.get_center().z * s)
	_setup_hero_bones(scene)
	_animate_hero(0.0)
	return hero_skeleton != null

func _load_assets_async() -> void:
	await get_tree().process_frame
	await _ensure_assets()
	status_label.text = "Vestindo o vale com floresta e pedra…"
	await get_tree().process_frame
	_apply_textures()
	_build_hero_asset()
	await get_tree().process_frame
	_build_vegetation()
	_build_ruins_assets()
	assets_ready = true
	status_label.text = "Vale do Véu"
	var tween := create_tween()
	tween.tween_interval(2.6)
	tween.tween_property(status_label, "modulate:a", 0.0, 0.8)

func _capture_shot() -> void:
	var image := get_viewport().get_texture().get_image()
	var out := shot_out
	if out == "":
		out = "user://eldoria-shot-%s.png" % shot_mode
	var err := image.save_png(out)
	print("ELDORIA_SHOT ", shot_mode, " ", out, " err=", err, " size=", image.get_size())
	get_tree().quit()
