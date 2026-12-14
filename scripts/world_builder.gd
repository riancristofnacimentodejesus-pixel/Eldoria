extends RefCounted

const SIZE := 480.0
const HALF := SIZE * 0.5
const CELLS := 256
const COLLISION_TILE_CELLS := 16
var rng := RandomNumberGenerator.new()
var noise := FastNoiseLite.new()
var detail := FastNoiseLite.new()
var ground_relief := FastNoiseLite.new()
var root: Node3D

func build_world(target: Node3D) -> void:
    root = target
    rng.seed = 7132026
    noise.seed = 4117
    noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
    noise.frequency = 0.018
    noise.fractal_octaves = 4
    detail.seed = 991
    detail.noise_type = FastNoiseLite.TYPE_SIMPLEX
    detail.frequency = 0.065
    detail.fractal_octaves = 3
    ground_relief.seed = 20261214
    ground_relief.noise_type = FastNoiseLite.TYPE_SIMPLEX
    ground_relief.frequency = 0.14
    ground_relief.fractal_octaves = 3
    ground_relief.fractal_lacunarity = 2.1
    ground_relief.fractal_gain = 0.48
    _environment()
    _terrain()
    _world_boundaries()
    _river()
    _add_river_water_areas()
    _forest()
    _polyhaven_forest_debris()
    _ground_cover()
    _grass()
    _rocks()
    _swamp_biome()
    _ruins()
    _bridge()
    _trail()
    _particles(Vector3(-10.0, _height(-10.0, -70.0) + 3.0, -69.0), 180)
    _particles(Vector3(0.0, 7.0, 0.0), 220)

func get_height(x: float, z: float) -> float:
    return _height(x, z)

func _base_height(x: float, z: float) -> float:
    var broad := noise.get_noise_2d(x, z) * 8.0
    var fine := detail.get_noise_2d(x, z) * 1.7
    var ridge := pow(abs(x) / HALF, 1.55) * 23.0
    var basin := -7.0 * exp(-pow((x + 8.0) / 34.0, 2.0))
    var distant_hill := 7.0 * exp(-pow((z + 75.0) / 42.0, 2.0))
    # A localized rocky shelf creates a real elevation break across the river,
    # so the cascade has an upstream lip and a lower downstream pool.
    var waterfall_shelf := 7.0 * (1.0 - smoothstep(-2.5, 2.5, z + 164.0)) * exp(-pow((x - _river_center_x(z)) / 13.0, 2.0))
    # Low-frequency terrain displacement creates walkable earth mounds and
    # shallow depressions. This is real mesh height, not a normal-map illusion;
    # every collision sample uses the same _height() function.
    var rolling_mounds := ground_relief.get_noise_2d(x, z) * 0.34
    var fine_lumps := ground_relief.get_noise_2d(x * 1.9 + 31.0, z * 1.9 - 17.0) * 0.105
    return broad + fine + ridge + basin + distant_hill + waterfall_shelf + rolling_mounds + fine_lumps - 2.5

func _river_center_x(z: float) -> float:
    var t := clampf((z + HALF) / SIZE, 0.0, 1.0)
    return -8.0 + sin(t * TAU * 1.35) * 12.0 + sin(t * TAU * 3.1) * 3.0

func _river_half_width(z: float) -> float:
    var t := clampf((z + HALF) / SIZE, 0.0, 1.0)
    return 10.5 + sin(t * PI) * 2.8

func _height(x: float, z: float) -> float:
    var natural_height := _base_height(x, z)
    var center_x := _river_center_x(z)
    var distance := abs(x - center_x)
    var bank_blend := smoothstep(_river_half_width(z) * 0.72, _river_half_width(z) + 1.8, distance)
    var channel_cut := 2.15 * (1.0 - bank_blend)
    return natural_height - channel_cut

func _environment() -> void:
    var env := Environment.new()
    env.background_mode = Environment.BG_SKY
    var sky := Sky.new()
    var sky_material := ProceduralSkyMaterial.new()
    sky_material.sky_top_color = Color(0.055, 0.13, 0.23)
    sky_material.sky_horizon_color = Color(0.55, 0.66, 0.68)
    sky_material.ground_bottom_color = Color(0.035, 0.055, 0.045)
    sky_material.ground_horizon_color = Color(0.30, 0.39, 0.34)
    sky.sky_material = sky_material
    env.sky = sky
    env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
    env.ambient_light_energy = 0.72
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    env.tonemap_exposure = 1.05
    env.fog_enabled = true
    env.fog_light_color = Color(0.48, 0.60, 0.61)
    env.fog_density = 0.006
    env.fog_sun_scatter = 0.22
    env.adjustment_enabled = true
    env.adjustment_contrast = 1.08
    env.adjustment_saturation = 1.12
    var world_env := WorldEnvironment.new()
    world_env.name = "ValeAtmosphere"
    world_env.environment = env
    root.add_child(world_env)

    var sun := DirectionalLight3D.new()
    sun.name = "LateAfternoonSun"
    sun.rotation_degrees = Vector3(-38.0, -32.0, 0.0)
    sun.light_color = Color(1.0, 0.84, 0.66)
    sun.light_energy = 1.35
    sun.shadow_enabled = true
    sun.directional_shadow_max_distance = 105.0
    sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
    root.add_child(sun)
    var bounce := OmniLight3D.new()
    bounce.position = Vector3(18.0, 8.0, -28.0)
    bounce.light_color = Color(0.34, 0.55, 0.72)
    bounce.light_energy = 0.8
    bounce.omni_range = 30.0
    root.add_child(bounce)

func _terrain() -> void:
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for z_i in range(CELLS):
        for x_i in range(CELLS):
            var x0 := -HALF + float(x_i) * SIZE / CELLS
            var x1 := -HALF + float(x_i + 1) * SIZE / CELLS
            var z0 := -HALF + float(z_i) * SIZE / CELLS
            var z1 := -HALF + float(z_i + 1) * SIZE / CELLS
            var a := Vector3(x0, _height(x0, z0), z0)
            var b := Vector3(x1, _height(x1, z0), z0)
            var c := Vector3(x1, _height(x1, z1), z1)
            var d := Vector3(x0, _height(x0, z1), z1)
            _terrain_vertex(st, a)
            _terrain_vertex(st, c)
            _terrain_vertex(st, b)
            _terrain_vertex(st, a)
            _terrain_vertex(st, d)
            _terrain_vertex(st, c)
    st.generate_normals()
    var terrain := MeshInstance3D.new()
    terrain.name = "SculptedValleyTerrain"
    terrain.mesh = st.commit()
    terrain.material_override = _ground_pbr_material("Ground037", 0.476)
    root.add_child(terrain)

    # Keep the visual terrain continuous, but split its static collision into
    # small independent tiles. This avoids one enormous concave collider and
    # makes every tile's collision bounds explicit and easier to validate.
    for tile_z in range(int(CELLS / COLLISION_TILE_CELLS)):
        for tile_x in range(int(CELLS / COLLISION_TILE_CELLS)):
            var faces := PackedVector3Array()
            for local_z in range(COLLISION_TILE_CELLS):
                for local_x in range(COLLISION_TILE_CELLS):
                    var x_i := tile_x * COLLISION_TILE_CELLS + local_x
                    var z_i := tile_z * COLLISION_TILE_CELLS + local_z
                    var x0 := -HALF + float(x_i) * SIZE / CELLS
                    var x1 := -HALF + float(x_i + 1) * SIZE / CELLS
                    var z0 := -HALF + float(z_i) * SIZE / CELLS
                    var z1 := -HALF + float(z_i + 1) * SIZE / CELLS
                    var a := Vector3(x0, _height(x0, z0), z0)
                    var b := Vector3(x1, _height(x1, z0), z0)
                    var c := Vector3(x1, _height(x1, z1), z1)
                    var d := Vector3(x0, _height(x0, z1), z1)
                    faces.append_array(PackedVector3Array([a, c, b, a, d, c]))
            var terrain_body := StaticBody3D.new()
            terrain_body.name = "TerrainCollision_%02d_%02d" % [tile_x, tile_z]
            terrain_body.collision_layer = 1
            terrain_body.collision_mask = 1
            var terrain_shape := ConcavePolygonShape3D.new()
            terrain_shape.backface_collision = true
            terrain_shape.set_faces(faces)
            var terrain_collision := CollisionShape3D.new()
            terrain_collision.shape = terrain_shape
            terrain_body.add_child(terrain_collision)
            root.add_child(terrain_body)

func _world_boundaries() -> void:
    # Invisible physical perimeter prevents the player leaving the playable map.
    var wall_specs := [
        [Vector3(-HALF, 0.0, 0.0), Vector3(3.0, 90.0, SIZE + 6.0)],
        [Vector3(HALF, 0.0, 0.0), Vector3(3.0, 90.0, SIZE + 6.0)],
        [Vector3(0.0, 0.0, -HALF), Vector3(SIZE + 6.0, 90.0, 3.0)],
        [Vector3(0.0, 0.0, HALF), Vector3(SIZE + 6.0, 90.0, 3.0)]
    ]
    for i in range(wall_specs.size()):
        var body := StaticBody3D.new()
        body.name = "WorldBoundary_%d" % i
        body.collision_layer = 1
        body.collision_mask = 1
        body.position = wall_specs[i][0]
        var shape := BoxShape3D.new()
        shape.size = wall_specs[i][1]
        var collision := CollisionShape3D.new()
        collision.shape = shape
        body.add_child(collision)
        root.add_child(body)

    # Emergency catch floor: a last-resort safety net beneath the valley.
    var catch_body := StaticBody3D.new()
    catch_body.name = "WorldSafetyFloor"
    catch_body.position.y = -48.0
    catch_body.collision_layer = 1
    catch_body.collision_mask = 1
    var catch_shape := BoxShape3D.new()
    catch_shape.size = Vector3(SIZE + 80.0, 2.0, SIZE + 80.0)
    var catch_collision := CollisionShape3D.new()
    catch_collision.shape = catch_shape
    catch_body.add_child(catch_collision)
    root.add_child(catch_body)

func _terrain_vertex(st: SurfaceTool, p: Vector3) -> void:
    var n := detail.get_noise_2d(p.x, p.z)
    var slope: float = abs(_height(p.x + 1.0, p.z) - _height(p.x - 1.0, p.z)) + abs(_height(p.x, p.z + 1.0) - _height(p.x, p.z - 1.0))
    var color := Color(0.13 + n * 0.025, 0.22 + n * 0.045, 0.105 + n * 0.02)
    color = color.lerp(Color(0.22, 0.29, 0.13), clampf(0.28 + n * 0.22, 0.0, 0.58))
    if slope > 2.1:
        color = color.lerp(Color(0.30, 0.32, 0.30), clampf((slope - 2.1) * 0.22, 0.0, 0.78))
    if p.y > 17.0:
        color = color.lerp(Color(0.40, 0.43, 0.42), clampf((p.y - 17.0) / 28.0, 0.0, 0.65))
    st.set_color(color)
    st.set_color(Color.WHITE)
    st.set_uv(Vector2(p.x * 0.476, p.z * 0.476))
    st.add_vertex(p)

func _river() -> void:
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in range(140):
        var t0 := float(i) / 140.0
        var t1 := float(i + 1) / 140.0
        var z0 := lerpf(-HALF, HALF, t0)
        var z1 := lerpf(-HALF, HALF, t1)
        var cx0 := _river_center_x(z0)
        var cx1 := _river_center_x(z1)
        var w0 := _river_half_width(z0)
        var w1 := _river_half_width(z1)
        # Water follows a level slightly below the natural banks while the
        # terrain mesh itself is carved down to form a real recessed channel.
        var y0 := _base_height(cx0, z0) - 0.24
        var y1 := _base_height(cx1, z1) - 0.24
        var l0 := Vector3(cx0 - w0, y0, z0)
        var r0 := Vector3(cx0 + w0, y0, z0)
        var l1 := Vector3(cx1 - w1, y1, z1)
        var r1 := Vector3(cx1 + w1, y1, z1)
        _water_vertex(st, l0, Vector2(0.0, t0 * 18.0))
        _water_vertex(st, r1, Vector2(1.0, t1 * 18.0))
        _water_vertex(st, r0, Vector2(1.0, t0 * 18.0))
        _water_vertex(st, l0, Vector2(0.0, t0 * 18.0))
        _water_vertex(st, l1, Vector2(0.0, t1 * 18.0))
        _water_vertex(st, r1, Vector2(1.0, t1 * 18.0))
    st.generate_normals()
    var river_mesh := MeshInstance3D.new()
    river_mesh.name = "WindingClearRiver"
    river_mesh.mesh = st.commit()
    river_mesh.material_override = _water_material()
    river_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    root.add_child(river_mesh)

    # A connected cascade is placed directly across the river channel at its
    # upper bend, with its top edge aligned to the water surface.
    var fall_z := -164.0
    var fall_x := _river_center_x(fall_z)
    var fall_top := _base_height(fall_x, fall_z - 3.0) - 0.24
    var fall_bottom := _base_height(fall_x, fall_z + 3.0) - 0.24
    var fall_height := maxf(4.0, fall_top - fall_bottom)
    var fall := MeshInstance3D.new()
    fall.name = "VeilwaterCascade"
    var fall_mesh := PlaneMesh.new()
    fall_mesh.size = Vector2(_river_half_width(fall_z) * 2.0, fall_height)
    fall.mesh = fall_mesh
    fall.position = Vector3(fall_x, (fall_top + fall_bottom) * 0.5, fall_z)
    fall.rotation_degrees.x = 90.0
    fall.material_override = _waterfall_material()
    root.add_child(fall)

    var pool := MeshInstance3D.new()
    pool.name = "CascadePlungePool"
    var pool_mesh := SphereMesh.new()
    pool_mesh.radius = 1.0
    pool_mesh.height = 0.7
    pool_mesh.radial_segments = 32
    pool_mesh.rings = 12
    pool.mesh = pool_mesh
    var pool_z := fall_z + 7.0
    var pool_x := _river_center_x(pool_z)
    pool.position = Vector3(pool_x, _base_height(pool_x, pool_z) - 0.35, pool_z)
    pool.scale = Vector3(_river_half_width(pool_z) * 0.88, 0.34, 5.0)
    pool.material_override = _water_material()
    root.add_child(pool)

func _add_tree_trunk_collisions(trunks: Array[Transform3D]) -> void:
    for i in range(trunks.size()):
        var trunk_transform: Transform3D = trunks[i]
        var body := StaticBody3D.new()
        body.name = "TreeTrunkCollision_%03d" % i
        body.position = trunk_transform.origin
        body.collision_layer = 1
        body.collision_mask = 1
        var scale_y: float = trunk_transform.basis.get_scale().y
        var shape := CylinderShape3D.new()
        shape.radius = 0.41 * scale_y
        shape.height = 8.2 * scale_y
        var collision := CollisionShape3D.new()
        collision.shape = shape
        body.add_child(collision)
        root.add_child(body)

func _add_river_water_areas() -> void:
    # Trigger segments follow the carved channel and sit below the water surface.
    for i in range(32):
        var z := lerpf(-HALF, HALF, (float(i) + 0.5) / 32.0)
        var cx := _river_center_x(z)
        var surface_y := _base_height(cx, z) - 0.24
        var area := Area3D.new()
        area.name = "RiverWaterVolume_%02d" % i
        area.position = Vector3(cx, surface_y - 1.0, z)
        area.collision_layer = 0
        area.collision_mask = 1
        area.monitoring = true
        area.monitorable = false
        var shape := BoxShape3D.new()
        shape.size = Vector3(_river_half_width(z) * 1.75, 2.0, SIZE / 32.0 + 0.6)
        var collision := CollisionShape3D.new()
        collision.shape = shape
        area.add_child(collision)
        area.body_entered.connect(func(body: Node3D) -> void:
            if body.has_method("enter_water_volume"):
                body.enter_water_volume()
            elif body.has_method("set_in_water"):
                body.set_in_water(true)
        )
        area.body_exited.connect(func(body: Node3D) -> void:
            if body.has_method("exit_water_volume"):
                body.exit_water_volume()
            elif body.has_method("set_in_water"):
                body.set_in_water(false)
        )
        root.add_child(area)

func _ground_pbr_material(asset_id: String, uv_scale: float) -> ShaderMaterial:
    var material := ShaderMaterial.new()
    var shader := Shader.new()
    shader.code = """
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D ground_color : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D ground_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D ground_roughness : repeat_enable, filter_linear_mipmap;
uniform sampler2D ground_ao : repeat_enable, filter_linear_mipmap;
uniform float normal_strength = 0.72;
uniform float ao_strength = 0.72;
void fragment() {
    vec2 tiled_uv = UV;
    vec3 base_color = texture(ground_color, tiled_uv).rgb;
    vec3 normal_sample = texture(ground_normal, tiled_uv).rgb;
    NORMAL_MAP = normal_sample;
    NORMAL_MAP_DEPTH = normal_strength;
    ALBEDO = base_color;
    ROUGHNESS = texture(ground_roughness, tiled_uv).r;
    AO = mix(1.0, texture(ground_ao, tiled_uv).r, ao_strength);
}
"""
    material.shader = shader
    var base_path := "res://assets/textures/ground/%s" % asset_id
    var color_tex := load(base_path + "_Color.jpg") as Texture2D
    var normal_tex := load(base_path + "_NormalGL.jpg") as Texture2D
    var rough_tex := load(base_path + "_Roughness.jpg") as Texture2D
    var ao_tex := load(base_path + "_AmbientOcclusion.jpg") as Texture2D
    if color_tex != null and normal_tex != null and rough_tex != null and ao_tex != null:
        material.set_shader_parameter("ground_color", color_tex)
        material.set_shader_parameter("ground_normal", normal_tex)
        material.set_shader_parameter("ground_roughness", rough_tex)
        material.set_shader_parameter("ground_ao", ao_tex)
    else:
        push_warning("PBR ground maps missing for %s; using procedural fallback." % asset_id)
        material = _terrain_detail_material() if asset_id == "Ground037" else _swamp_fallback_material()
    return material

func _swamp_fallback_material() -> ShaderMaterial:
    var shader := Shader.new()
    shader.code = """
shader_type spatial;
render_mode cull_disabled;
void fragment() {
    ALBEDO = vec3(0.105, 0.15, 0.085);
    ROUGHNESS = 0.98;
}
"""
    var material := ShaderMaterial.new()
    material.shader = shader
    return material

func _terrain_detail_material() -> ShaderMaterial:
    var shader := Shader.new()
    shader.code = """
shader_type spatial;
render_mode cull_disabled;
float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}
float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
               mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
    vec2 p = UV * 150.0;
    float broad = noise2(p * 0.035);
    float medium = noise2(p * 0.21);
    float fine = noise2(p * 1.8);
    float soil = smoothstep(0.38, 0.68, noise2(p * 0.055 + 17.0));
    vec3 deep_grass = vec3(0.075, 0.145, 0.052);
    vec3 fresh_grass = vec3(0.19, 0.285, 0.095);
    vec3 dry_soil = vec3(0.20, 0.155, 0.092);
    vec3 color = mix(deep_grass, fresh_grass, broad * 0.72 + medium * 0.28);
    color = mix(color, dry_soil, soil * 0.26);
    color *= 0.86 + fine * 0.22;
    ALBEDO = color;
    ROUGHNESS = 0.96;
}
"""
    var material := ShaderMaterial.new()
    material.shader = shader
    return material

func _trail_detail_material() -> ShaderMaterial:
    var shader := Shader.new()
    shader.code = """
shader_type spatial;
render_mode cull_disabled;
float hash21(vec2 p) {
    p = fract(p * vec2(127.1, 311.7));
    p += dot(p, p + 19.19);
    return fract(p.x * p.y);
}
void fragment() {
    vec2 p = UV * 220.0;
    float grit = hash21(floor(p));
    float variation = sin(p.x * 0.11 + sin(p.y * 0.07)) * 0.035;
    vec3 earth = vec3(0.19, 0.125, 0.068) * (0.82 + grit * 0.34 + variation);
    ALBEDO = earth;
    ROUGHNESS = 1.0;
}
"""
    var material := ShaderMaterial.new()
    material.shader = shader
    return material

func _bark_material() -> ShaderMaterial:
    var shader := Shader.new()
    shader.code = """
shader_type spatial;
uniform vec4 bark_tint : source_color = vec4(0.29, 0.16, 0.085, 1.0);
float hash21(vec2 p) {
    p = fract(p * vec2(127.1, 311.7));
    p += dot(p, p + 19.19);
    return fract(p.x * p.y);
}
void fragment() {
    vec2 p = UV * vec2(42.0, 9.0);
    float grooves = sin(p.x * 2.2 + sin(p.y * 1.7) * 1.6);
    float flecks = hash21(floor(p * 3.0));
    float grain = 0.78 + grooves * 0.10 + flecks * 0.22;
    ALBEDO = bark_tint.rgb * grain;
    ROUGHNESS = 0.98;
}
"""
    var material := ShaderMaterial.new()
    material.shader = shader
    return material

func _water_vertex(st: SurfaceTool, p: Vector3, uv: Vector2) -> void:
    st.set_uv(uv)
    st.add_vertex(p)

func _water_material() -> ShaderMaterial:
    var shader := Shader.new()
    shader.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;
uniform vec4 water_tint : source_color = vec4(0.08, 0.36, 0.43, 0.94);
void fragment() {
    float a = sin(UV.y * 28.0 - TIME * 1.7 + sin(UV.x * 19.0) * 0.7);
    float b = sin(UV.y * 53.0 - TIME * 2.4 + UV.x * 8.0);
    float ripple = a * 0.035 + b * 0.018;
    ALBEDO = water_tint.rgb + vec3(ripple * 0.6, ripple, ripple * 1.1);
    METALLIC = 0.16;
    ROUGHNESS = 0.14;
    ALPHA = water_tint.a;
    EMISSION = vec3(0.015, 0.075, 0.09);
}
"""
    var mat := ShaderMaterial.new()
    mat.shader = shader
    return mat

func _waterfall_material() -> ShaderMaterial:
    var shader := Shader.new()
    shader.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;
uniform vec4 fall_color : source_color = vec4(0.58, 0.83, 0.88, 0.62);
void fragment() {
    float flow = sin(UV.y * 42.0 - TIME * 3.2 + sin(UV.x * 18.0) * 1.8);
    float streaks = smoothstep(0.05, 0.95, flow * 0.5 + 0.5);
    float edge = smoothstep(0.0, 0.18, UV.x) * smoothstep(1.0, 0.82, UV.x);
    ALBEDO = fall_color.rgb * (0.82 + streaks * 0.22);
    ALPHA = fall_color.a * edge;
    EMISSION = fall_color.rgb * 0.12;
}
"""
    var mat := ShaderMaterial.new()
    mat.shader = shader
    return mat

func _forest() -> void:
    var trunk := CylinderMesh.new()
    trunk.top_radius = 0.17
    trunk.bottom_radius = 0.48
    trunk.height = 8.2
    trunk.radial_segments = 16
    var bark := _bark_material()
    var branch := CylinderMesh.new()
    branch.top_radius = 0.045
    branch.bottom_radius = 0.15
    branch.height = 2.8
    branch.radial_segments = 10
    var branch_mat := _wind_branch_material()
    var crown := SphereMesh.new()
    crown.radius = 1.0
    crown.height = 2.0
    crown.radial_segments = 20
    crown.rings = 12
    var deep := _mat(Color(0.10, 0.25, 0.105), 0.92)
    var light := _mat(Color(0.16, 0.32, 0.13), 0.9)
    var trunks: Array[Transform3D] = []
    var branches: Array[Transform3D] = []
    var crowns: Array[Transform3D] = []
    var lit_crowns: Array[Transform3D] = []
    var leaves: Array[Transform3D] = []
    var roots: Array[Transform3D] = []
    var root_mesh := CylinderMesh.new()
    root_mesh.top_radius = 0.045
    root_mesh.bottom_radius = 0.18
    root_mesh.height = 2.8
    root_mesh.radial_segments = 10
    for i in range(100):
        var angle := rng.randf_range(0.0, TAU)
        var radius := rng.randf_range(68.0, 174.0)
        var x := cos(angle) * radius
        var z := sin(angle) * radius
        if abs(x) < 23.0 and abs(z) < 112.0:
            x += signf(x if x != 0.0 else 1.0) * 25.0
        if abs(x) < 22.0 and z > -88.0 and z < 88.0:
            continue
        var ground := _height(x, z)
        var s := rng.randf_range(0.78, 1.48)
        var yaw := rng.randf_range(0.0, TAU)
        trunks.append(_xform(Vector3(x, ground + 4.1 * s, z), Vector3(0.85, s, 0.85), yaw))
        for root_index in range(4):
            var root_angle := yaw + float(root_index) * TAU / 4.0 + rng.randf_range(-0.3, 0.3)
            var root_position := Vector3(x + cos(root_angle) * 0.7 * s, ground + 0.025 * s, z + sin(root_angle) * 0.7 * s)
            var root_basis := Basis(Vector3.UP, root_angle) * Basis(Vector3.RIGHT, PI / 2.55)
            roots.append(Transform3D(root_basis.scaled(Vector3(0.65, s, 0.65)), root_position))
        for j in range(4):
            var ba := yaw + float(j) * TAU / 4.0 + rng.randf_range(-0.45, 0.45)
            var bp := Vector3(x + cos(ba) * 1.15 * s, ground + rng.randf_range(3.6, 5.4) * s, z + sin(ba) * 1.15 * s)
            var bb := Basis(Vector3.UP, ba) * Basis(Vector3.RIGHT, -0.78)
            branches.append(Transform3D(bb.scaled(Vector3(0.85, 1.0, 0.85)), bp))
        for j in range(8):
            var ca := rng.randf_range(0.0, TAU)
            var cp := Vector3(x + cos(ca) * rng.randf_range(0.5, 2.7) * s, ground + rng.randf_range(6.0, 9.0) * s, z + sin(ca) * rng.randf_range(0.5, 2.7) * s)
            var cs := Vector3(rng.randf_range(1.4, 2.4), rng.randf_range(1.5, 2.5), rng.randf_range(1.4, 2.4)) * s
            var tr := _xform(cp, cs, rng.randf_range(0.0, TAU))
            if j % 3 == 0:
                lit_crowns.append(tr)
            else:
                crowns.append(tr)
        # Individual leaf meshes are instanced separately so the wind shader can
        # sway each leaf subtly while nearby leaves share the same gust direction.
        for leaf_index in range(44):
            var leaf_angle := rng.randf_range(0.0, TAU)
            var leaf_radius := rng.randf_range(1.0, 3.5) * s
            var leaf_position := Vector3(
                x + cos(leaf_angle) * leaf_radius,
                ground + rng.randf_range(6.2, 9.8) * s,
                z + sin(leaf_angle) * leaf_radius
            )
            var leaf_scale := rng.randf_range(0.42, 0.78) * s
            leaves.append(_xform(leaf_position, Vector3.ONE * leaf_scale, rng.randf_range(0.0, TAU)))
    _multi("ForestTrunks", trunk, bark, trunks)
    _multi("ExposedTreeRoots", root_mesh, bark, roots)
    _multi("ForkedBranches", branch, branch_mat, branches)
    _multi("LayeredCanopies", crown, deep, crowns)
    _multi("SunlitCanopyClusters", crown, light, lit_crowns)
    _multi("IndividualWindLeaves", _leaf_mesh(), _wind_leaf_material(), leaves)
    _add_tree_trunk_collisions(trunks)


func _leaf_mesh() -> ArrayMesh:
    # Pointed leaf silhouette with a raised central vein.
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var base := Vector3(0.0, 0.0, 0.0)
    var left := Vector3(0.15, 0.23, 0.0)
    var middle := Vector3(0.0, 0.43, 0.055)
    var right := Vector3(-0.15, 0.23, 0.0)
    var tip := Vector3(0.0, 0.76, 0.0)
    st.add_vertex(base)
    st.add_vertex(left)
    st.add_vertex(middle)
    st.add_vertex(base)
    st.add_vertex(middle)
    st.add_vertex(right)
    st.add_vertex(left)
    st.add_vertex(tip)
    st.add_vertex(middle)
    st.add_vertex(middle)
    st.add_vertex(tip)
    st.add_vertex(right)
    st.generate_normals()
    return st.commit()

func _wind_leaf_material() -> ShaderMaterial:
    var shader := Shader.new()
    shader.code = """
shader_type spatial;
render_mode cull_disabled;
uniform vec4 leaf_color : source_color = vec4(0.16, 0.34, 0.12, 1.0);
void vertex() {
    float phase = TIME * 1.25 + MODEL_MATRIX[3].x * 0.17 + MODEL_MATRIX[3].z * 0.13;
    float height_factor = clamp(VERTEX.y / 0.76, 0.0, 1.0);
    VERTEX.x += sin(phase + VERTEX.y * 1.7) * height_factor * 0.075;
    VERTEX.z += cos(phase * 0.78 + VERTEX.y * 1.25) * height_factor * 0.035;
}
void fragment() {
    ALBEDO = leaf_color.rgb;
    ROUGHNESS = 0.84;
}
"""
    var material := ShaderMaterial.new()
    material.shader = shader
    return material


func _wind_branch_material() -> ShaderMaterial:
    var shader := Shader.new()
    shader.code = """
shader_type spatial;
uniform vec4 bark_color : source_color = vec4(0.23, 0.13, 0.07, 1.0);
void vertex() {
    float phase = TIME * 0.82 + MODEL_MATRIX[3].x * 0.11 + MODEL_MATRIX[3].z * 0.09;
    float bend = sin(phase + VERTEX.y * 0.32) * VERTEX.y * VERTEX.y * 0.006;
    VERTEX.x += bend;
    VERTEX.z += cos(phase * 0.74) * VERTEX.y * VERTEX.y * 0.0025;
}
void fragment() {
    ALBEDO = bark_color.rgb;
    ROUGHNESS = 0.98;
}
"""
    var material := ShaderMaterial.new()
    material.shader = shader
    return material


func _polyhaven_forest_debris() -> void:
    # Scanned CC0 assets add real bark, exposed roots and decayed wood to the
    # procedural forest. Source meshes remain untouched; placement is deterministic.
    var specs := [
        {"slug": "tree_stump_02", "count": 5},
        {"slug": "dead_tree_trunk_02", "count": 4},
        {"slug": "single_root", "count": 5},
        {"slug": "root_cluster_02", "count": 4}
    ]
    var placed := 0
    for spec in specs:
        var slug: String = spec["slug"]
        var asset_path := "res://assets/polyhaven/%s/%s.gltf" % [slug, slug]
        if not ResourceLoader.exists(asset_path):
            push_warning("Asset Poly Haven ausente: %s" % asset_path)
            continue
        var packed := load(asset_path) as PackedScene
        if packed == null:
            push_warning("Não foi possível importar o asset Poly Haven: %s" % asset_path)
            continue
        var probe := packed.instantiate() as Node3D
        if probe == null:
            continue
        var bounds_list: Array[AABB] = []
        _collect_model_bounds(probe, Transform3D.IDENTITY, bounds_list)
        probe.free()
        if bounds_list.is_empty():
            push_warning("Asset sem malha renderizável: %s" % slug)
            continue
        var bounds := bounds_list[0]
        for bounds_index in range(1, bounds_list.size()):
            bounds = bounds.merge(bounds_list[bounds_index])
        if bounds.size.length() < 0.05:
            continue

        for instance_index in range(int(spec["count"])):
            var x := rng.randf_range(-160.0, 160.0)
            var z := rng.randf_range(-112.0, 112.0)
            var river_t := clampf((z + HALF) / SIZE, 0.0, 1.0)
            var river_x := -8.0 + sin(river_t * TAU * 1.35) * 12.0 + sin(river_t * TAU * 3.1) * 3.0
            if abs(x) < 20.0 and abs(z) < 105.0:
                continue
            if abs(x - river_x) < 13.0:
                continue
            if Vector2(x - 22.0, z + 28.0).length() < 18.0:
                continue
            if Vector2(x + 8.0, z - 18.0).length() < 15.0:
                continue

            var scale_factor := rng.randf_range(0.78, 1.22)
            if slug == "dead_tree_trunk_02":
                scale_factor = rng.randf_range(0.82, 1.12)
            var yaw := rng.randf_range(0.0, TAU)
            var ground := _height(x, z)
            var model := packed.instantiate() as Node3D
            if model == null:
                continue
            model.name = "PolyHaven_%s_%02d" % [slug, placed]
            model.scale = Vector3.ONE * scale_factor
            model.rotation.y = yaw
            model.position = Vector3(x, ground - bounds.position.y * scale_factor, z)
            root.add_child(model)

            # A fitted static box follows the scanned mesh bounds. It is a
            # physical obstacle, not a simulated rigid body, preserving mobile performance.
            var body := StaticBody3D.new()
            body.name = "PolyHavenCollision_%s_%02d" % [slug, placed]
            var center_local := bounds.position + bounds.size * 0.5
            var yaw_basis := Basis(Vector3.UP, yaw)
            body.position = model.position + yaw_basis * (center_local * scale_factor)
            body.rotation.y = yaw
            body.collision_layer = 1
            body.collision_mask = 1
            var shape := BoxShape3D.new()
            shape.size = bounds.size * scale_factor
            shape.size = Vector3(maxf(shape.size.x, 0.2), maxf(shape.size.y, 0.18), maxf(shape.size.z, 0.2))
            var collision := CollisionShape3D.new()
            collision.shape = shape
            body.add_child(collision)
            root.add_child(body)
            placed += 1
    print("Poly Haven scanned forest assets placed: ", placed)


func _collect_model_bounds(node: Node, parent_transform: Transform3D, output: Array[AABB]) -> void:
    var current_transform := parent_transform
    if node is Node3D:
        current_transform = parent_transform * (node as Node3D).transform
    if node is MeshInstance3D:
        var mesh_instance := node as MeshInstance3D
        if mesh_instance.mesh != null:
            output.append(current_transform * mesh_instance.get_aabb())
    for child in node.get_children():
        _collect_model_bounds(child, current_transform, output)


func _ground_cover() -> void:
    var shrub := SphereMesh.new()
    shrub.radius = 1.0
    shrub.height = 1.2
    shrub.radial_segments = 16
    shrub.rings = 8
    var shrub_mat := _mat(Color(0.16, 0.29, 0.12), 0.96)
    var shrubs: Array[Transform3D] = []
    for i in range(260):
        var x := rng.randf_range(-169.0, 169.0)
        var z := rng.randf_range(-119.0, 119.0)
        if abs(x) < 19.0 and abs(z) < 100.0:
            continue
        var s := rng.randf_range(0.55, 1.4)
        shrubs.append(_xform(Vector3(x, _height(x, z) + 0.45 * s, z), Vector3(s * 1.6, s, s * 1.5), rng.randf_range(0.0, TAU)))
    _multi("ForestUnderbrush", shrub, shrub_mat, shrubs)

    var fern := _fern_mesh()
    var fern_mat := _mat(Color(0.19, 0.36, 0.16), 0.92)
    var ferns: Array[Transform3D] = []
    for i in range(150):
        var x := rng.randf_range(-166.0, 166.0)
        var z := rng.randf_range(-116.0, 116.0)
        if abs(x) < 21.0 and abs(z) < 95.0:
            continue
        var s := rng.randf_range(0.55, 1.25)
        ferns.append(_xform(Vector3(x, _height(x, z) + 0.05, z), Vector3.ONE * s, rng.randf_range(0.0, TAU)))
    _multi("FernPatches", fern, fern_mat, ferns)

    var cap := SphereMesh.new()
    cap.radius = 0.34
    cap.height = 0.25
    cap.radial_segments = 16
    cap.rings = 8
    var stem := CylinderMesh.new()
    stem.top_radius = 0.07
    stem.bottom_radius = 0.10
    stem.height = 0.55
    stem.radial_segments = 10
    var caps: Array[Transform3D] = []
    var stems: Array[Transform3D] = []
    for i in range(32):
        var x := rng.randf_range(-158.0, 158.0)
        var z := rng.randf_range(-108.0, 108.0)
        var y := _height(x, z)
        var s := rng.randf_range(0.55, 1.0)
        stems.append(_xform(Vector3(x, y + 0.28 * s, z), Vector3.ONE * s, 0.0))
        caps.append(_xform(Vector3(x, y + 0.58 * s, z), Vector3(s, s * 0.8, s), 0.0))
    _multi("MushroomStems", stem, _mat(Color(0.77, 0.70, 0.52), 0.72), stems)
    _multi("MushroomCaps", cap, _mat(Color(0.58, 0.20, 0.12), 0.72), caps)

func _fern_mesh() -> ArrayMesh:
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for blade in range(9):
        var angle := float(blade) * TAU / 9.0
        var direction := Vector3(cos(angle), 0.0, sin(angle))
        var side := Vector3(-direction.z, 0.0, direction.x)
        var length: float = 1.0 - abs(float(blade) - 4.0) * 0.045
        var tip: Vector3 = direction * 1.25 * length + Vector3.UP * (0.45 + length * 0.35)
        for segment in range(5):
            var t0 := float(segment) / 5.0
            var t1 := float(segment + 1) / 5.0
            var p0: Vector3 = tip * t0
            var p1: Vector3 = tip * t1
            var w0 := sin(t0 * PI) * 0.24
            var w1 := sin(t1 * PI) * 0.24
            st.add_vertex(p0 - side * w0)
            st.add_vertex(p0 + side * w0)
            st.add_vertex(p1 + side * w1)
            st.add_vertex(p0 - side * w0)
            st.add_vertex(p1 + side * w1)
            st.add_vertex(p1 - side * w1)
    st.generate_normals()
    return st.commit()


func _grass() -> void:
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for blade in range(7):
        var angle := float(blade) * TAU / 7.0
        var direction := Vector3(cos(angle), 0.0, sin(angle))
        var side := Vector3(-direction.z, 0.0, direction.x) * 0.10
        var base := direction * 0.12
        var tip := direction * rng.randf_range(0.30, 0.52) + Vector3.UP * rng.randf_range(0.55, 0.95)
        st.add_vertex(base - side)
        st.add_vertex(base + side)
        st.add_vertex(tip)
    st.generate_normals()
    var grass_mesh := st.commit()
    var grass_material := _mat(Color(0.20, 0.34, 0.13), 0.94)
    grass_material.cull_mode = BaseMaterial3D.CULL_DISABLED
    var instances: Array[Transform3D] = []
    for i in range(15000):
        var x := rng.randf_range(-172.0, 172.0)
        var z := rng.randf_range(-122.0, 122.0)
        if abs(x) < 18.0 and abs(z) < 104.0:
            continue
        var scale := rng.randf_range(0.65, 1.65)
        instances.append(_xform(Vector3(x, _height(x, z) + 0.04, z), Vector3.ONE * scale, rng.randf_range(0.0, TAU)))
    _multi("WildGrassClumps", grass_mesh, grass_material, instances)

    # Fill the open valley floor with shorter natural grass while keeping the
    # actual river channel clear. This removes the broad, bare green patches.
    var valley_grass: Array[Transform3D] = []
    for i in range(6200):
        var x := rng.randf_range(-34.0, 34.0)
        var z := rng.randf_range(-112.0, 112.0)
        if abs(x - _river_center_x(z)) < _river_half_width(z) + 2.0:
            continue
        var scale := rng.randf_range(0.45, 1.12)
        valley_grass.append(_xform(Vector3(x, _height(x, z) + 0.035, z), Vector3.ONE * scale, rng.randf_range(0.0, TAU)))
    _multi("OpenValleyGrass", grass_mesh, grass_material, valley_grass)

    var flower := SphereMesh.new()
    flower.radius = 0.12
    flower.height = 0.12
    flower.radial_segments = 10
    flower.rings = 6
    var flowers: Array[Transform3D] = []
    for i in range(42):
        var x := rng.randf_range(-162.0, 162.0)
        var z := rng.randf_range(-112.0, 112.0)
        var scale := rng.randf_range(0.55, 1.1)
        flowers.append(_xform(Vector3(x, _height(x, z) + 0.48 * scale, z), Vector3.ONE * scale, 0.0))
    _multi("SmallWildflowers", flower, _mat(Color(0.84, 0.76, 0.48), 0.78), flowers)

func _swamp_biome() -> void:
    # A distinct eastern wetland region, built on the same sampled terrain so
    # its surface and collision remain continuous with the expanded world.
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var x_steps := 34
    var z_steps := 112
    for zi in range(z_steps):
        var z0 := -205.0 + float(zi) * 410.0 / z_steps
        var z1 := -205.0 + float(zi + 1) * 410.0 / z_steps
        var left0 := 164.0 + sin(z0 * 0.027) * 8.0
        var left1 := 164.0 + sin(z1 * 0.027) * 8.0
        var right0 := 237.0 + sin(z0 * 0.019 + 1.2) * 10.0
        var right1 := 237.0 + sin(z1 * 0.019 + 1.2) * 10.0
        for xi in range(x_steps):
            var u0 := float(xi) / x_steps
            var u1 := float(xi + 1) / x_steps
            var a := Vector3(lerpf(left0, right0, u0), 0.0, z0)
            var b := Vector3(lerpf(left0, right0, u1), 0.0, z0)
            var c := Vector3(lerpf(left1, right1, u1), 0.0, z1)
            var d := Vector3(lerpf(left1, right1, u0), 0.0, z1)
            a.y = _height(a.x, a.z) + 0.045
            b.y = _height(b.x, b.z) + 0.045
            c.y = _height(c.x, c.z) + 0.045
            d.y = _height(d.x, d.z) + 0.045
            st.set_uv(Vector2(a.x, a.z) * 0.4)
            st.add_vertex(a)
            st.set_uv(Vector2(c.x, c.z) * 0.4)
            st.add_vertex(c)
            st.set_uv(Vector2(b.x, b.z) * 0.4)
            st.add_vertex(b)
            st.set_uv(Vector2(a.x, a.z) * 0.055)
            st.add_vertex(a)
            st.set_uv(Vector2(d.x, d.z) * 0.4)
            st.add_vertex(d)
            st.set_uv(Vector2(c.x, c.z) * 0.055)
            st.add_vertex(c)
    st.generate_normals()
    var wetland := MeshInstance3D.new()
    wetland.name = "MurkfenSwampGround"
    wetland.mesh = st.commit()
    var swamp_shader := Shader.new()
    swamp_shader.code = """
shader_type spatial;
render_mode cull_disabled;
float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}
float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
               mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
    vec2 p = UV * 115.0;
    float mud = noise2(p * 0.08);
    float moss = noise2(p * 0.42);
    float grit = noise2(p * 2.8);
    vec3 peat = vec3(0.105, 0.105, 0.067);
    vec3 moss_green = vec3(0.105, 0.19, 0.095);
    vec3 wet_silt = vec3(0.19, 0.16, 0.105);
    vec3 color = mix(peat, moss_green, moss * 0.68);
    color = mix(color, wet_silt, smoothstep(0.48, 0.76, mud) * 0.48);
    ALBEDO = color * (0.91 + grit * 0.15);
    ROUGHNESS = 0.94;
}
"""
    var swamp_mat := ShaderMaterial.new()
    swamp_mat.shader = swamp_shader
    wetland.material_override = _ground_pbr_material("Ground106", 0.4)
    wetland.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    root.add_child(wetland)

    var cypress_trunk := CylinderMesh.new()
    cypress_trunk.top_radius = 0.12
    cypress_trunk.bottom_radius = 0.42
    cypress_trunk.height = 9.0
    cypress_trunk.radial_segments = 14
    var cypress_bark := _bark_material()
    var trunks: Array[Transform3D] = []
    var crowns: Array[Transform3D] = []
    var root_mesh := CylinderMesh.new()
    root_mesh.top_radius = 0.035
    root_mesh.bottom_radius = 0.20
    root_mesh.height = 3.2
    var roots: Array[Transform3D] = []
    var crown_mesh := SphereMesh.new()
    crown_mesh.radius = 1.0
    crown_mesh.height = 2.0
    crown_mesh.radial_segments = 18
    crown_mesh.rings = 10
    var crown_mat := _mat(Color(0.075, 0.17, 0.105), 0.96)
    for i in range(34):
        var x := rng.randf_range(174.0, 228.0)
        var z := rng.randf_range(-190.0, 190.0)
        var ground := _height(x, z)
        var scale_y := rng.randf_range(0.82, 1.42)
        var yaw := rng.randf_range(0.0, TAU)
        trunks.append(_xform(Vector3(x, ground + 4.5 * scale_y, z), Vector3(0.9, scale_y, 0.9), yaw))
        crowns.append(_xform(Vector3(x, ground + 8.2 * scale_y, z), Vector3(1.8, 2.7 * scale_y, 1.8), yaw))
        for root_i in range(5):
            var angle := yaw + float(root_i) * TAU / 5.0
            roots.append(_xform(Vector3(x + cos(angle) * 1.15, ground + 0.06, z + sin(angle) * 1.15), Vector3(0.34, 0.22, 1.8), angle))
    _multi("MurkfenCypressTrunks", cypress_trunk, cypress_bark, trunks)
    for i in range(trunks.size()):
        var trunk_transform: Transform3D = trunks[i]
        var trunk_body := StaticBody3D.new()
        trunk_body.name = "MurkfenCypressCollision_%03d" % i
        trunk_body.position = trunk_transform.origin
        trunk_body.collision_layer = 1
        trunk_body.collision_mask = 1
        var trunk_scale: float = trunk_transform.basis.get_scale().y
        var trunk_shape := CylinderShape3D.new()
        trunk_shape.radius = 0.38 * trunk_scale
        trunk_shape.height = 9.0 * trunk_scale
        var trunk_collision := CollisionShape3D.new()
        trunk_collision.shape = trunk_shape
        trunk_body.add_child(trunk_collision)
        root.add_child(trunk_body)
    _multi("MurkfenCypressCrowns", crown_mesh, crown_mat, crowns)
    _multi("MurkfenExposedRoots", root_mesh, _mat(Color(0.20, 0.15, 0.095), 1.0), roots)

    var reeds := _fern_mesh()
    var reed_transforms: Array[Transform3D] = []
    for i in range(1450):
        var x := rng.randf_range(166.0, 235.0)
        var z := rng.randf_range(-198.0, 198.0)
        var scale := rng.randf_range(0.55, 1.35)
        reed_transforms.append(_xform(Vector3(x, _height(x, z) + 0.04, z), Vector3(scale * 0.8, scale * 1.5, scale * 0.8), rng.randf_range(0.0, TAU)))
    _multi("MurkfenReedsAndRushes", reeds, _mat(Color(0.25, 0.31, 0.13), 0.98), reed_transforms)

    var pond_specs := [
        Vector3(190.0, 0.0, -118.0),
        Vector3(214.0, 0.0, -34.0),
        Vector3(184.0, 0.0, 72.0),
        Vector3(218.0, 0.0, 146.0)
    ]
    for i in range(pond_specs.size()):
        var pond := MeshInstance3D.new()
        pond.name = "MurkfenPond_%02d" % i
        var pond_mesh := PlaneMesh.new()
        pond_mesh.size = Vector2(15.0 + float(i % 2) * 5.0, 20.0 + float(i % 3) * 4.0)
        pond.mesh = pond_mesh
        pond.position = Vector3(pond_specs[i].x, _height(pond_specs[i].x, pond_specs[i].z) + 0.12, pond_specs[i].z)
        pond.material_override = _water_material()
        pond.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        root.add_child(pond)

    _particles(Vector3(198.0, 4.0, -25.0), 260)
    _particles(Vector3(215.0, 3.0, 125.0), 220)

func _rocks() -> void:
    var rock := SphereMesh.new()
    rock.radius = 1.0
    rock.height = 2.0
    rock.radial_segments = 20
    rock.rings = 12
    var rocks: Array[Transform3D] = []
    var moss: Array[Transform3D] = []
    for i in range(160):
        var x := rng.randf_range(-174.0, 174.0)
        var z := rng.randf_range(-124.0, 124.0)
        if abs(x) < 17.0 and abs(z) < 110.0:
            continue
        var y := _height(x, z)
        var s := rng.randf_range(0.35, 2.2)
        rocks.append(_xform(Vector3(x, y + s * 0.45, z), Vector3(s * rng.randf_range(0.8, 1.5), s * 0.75, s), rng.randf_range(0.0, TAU)))
        if i % 2 == 0:
            moss.append(_xform(Vector3(x + 0.1, y + s * 0.9, z), Vector3(s * 0.38, s * 0.08, s * 0.34), rng.randf_range(0.0, TAU)))
    _multi("WeatheredBoulders", rock, _mat(Color(0.27, 0.30, 0.29), 0.98), rocks)
    _add_rock_collisions(rocks)
    _multi("MossOnStone", rock, _mat(Color(0.20, 0.27, 0.14), 1.0), moss)

func _add_rock_collisions(rock_transforms: Array[Transform3D]) -> void:
    for i in range(rock_transforms.size()):
        var body := StaticBody3D.new()
        body.name = "RockCollision_%03d" % i
        body.transform = rock_transforms[i]
        body.collision_layer = 1
        body.collision_mask = 1
        var shape := SphereShape3D.new()
        # Match the visual sphere mesh instead of leaving an undersized collision shell.
        shape.radius = 0.96
        var collision := CollisionShape3D.new()
        collision.shape = shape
        body.add_child(collision)
        root.add_child(body)

func get_ruin_platform_height(center_x: float, center_z: float) -> float:
    # Sample the entire foundation footprint and lift it above the highest terrain
    # point so the floor and column bases cannot be buried by the hillside.
    var highest_ground := -INF
    for x_step in range(25):
        for z_step in range(21):
            var sample_x := center_x - 9.0 + float(x_step) * 0.75
            var sample_z := center_z - 7.5 + float(z_step) * 0.75
            highest_ground = maxf(highest_ground, _height(sample_x, sample_z))
    return highest_ground + 0.25

func _ruins() -> void:
    var ruins := Node3D.new()
    ruins.name = "VeilwatchAncientRuins"
    ruins.position = Vector3(22.0, get_ruin_platform_height(22.0, -28.0), -28.0)
    root.add_child(ruins)
    var stone := _mat(Color(0.38, 0.40, 0.37), 0.94)
    var dark := _mat(Color(0.25, 0.29, 0.28), 0.98)
    var moss := _mat(Color(0.17, 0.27, 0.13), 1.0)
    _box(ruins, "BrokenFoundation", Vector3(0, 0.35, 0), Vector3(18, 0.7, 15), dark)
    # Four masonry piers connect the raised, level foundation to the uneven hillside.
    for i in range(4):
        var side_x := -1.0 if i % 2 == 0 else 1.0
        var side_z := -1.0 if i < 2 else 1.0
        var pier_x := side_x * 7.5
        var pier_z := side_z * 6.0
        var ground_y := _height(22.0 + pier_x, -28.0 + pier_z)
        var pier_height := maxf(0.35, ruins.position.y - ground_y)
        _box(
            ruins,
            "FoundationPier_%02d" % i,
            Vector3(pier_x, -pier_height * 0.5, pier_z),
            Vector3(1.3, pier_height, 1.3),
            dark
        )
    _box(ruins, "RaisedInnerFloor", Vector3(0, 0.82, 0), Vector3(12, 0.35, 9), stone)
    for i in range(6):
        var a := float(i) * TAU / 6.0
        var x := cos(a) * 7.0
        var z := sin(a) * 5.5
        var column := MeshInstance3D.new()
        var cm := CylinderMesh.new()
        cm.top_radius = 0.58
        cm.bottom_radius = 0.76
        cm.height = rng.randf_range(4.5, 6.0)
        cm.radial_segments = 18
        column.mesh = cm
        column.material_override = stone
        var column_base_y := 0.70
        column.position = Vector3(x, column_base_y + cm.height * 0.5, z)
        column.rotation.y = a
        ruins.add_child(column)
        var column_body := StaticBody3D.new()
        column_body.name = "RuinColumnCollision_%02d" % i
        column_body.position = column.position
        column_body.rotation.y = a
        column_body.collision_layer = 1
        column_body.collision_mask = 1
        var column_shape := CylinderShape3D.new()
        column_shape.radius = cm.bottom_radius
        column_shape.height = cm.height
        var column_collision := CollisionShape3D.new()
        column_collision.shape = column_shape
        column_body.add_child(column_collision)
        ruins.add_child(column_body)
        var capital := MeshInstance3D.new()
        var cap := CylinderMesh.new()
        cap.top_radius = 0.95
        cap.bottom_radius = 0.66
        cap.height = 0.5
        cap.radial_segments = 18
        capital.mesh = cap
        capital.material_override = moss if i % 2 == 0 else stone
        capital.position = Vector3(x, column_base_y + cm.height + 0.25, z)
        ruins.add_child(capital)
        var capital_body := StaticBody3D.new()
        capital_body.name = "RuinCapitalCollision_%02d" % i
        capital_body.position = capital.position
        capital_body.collision_layer = 1
        capital_body.collision_mask = 1
        var capital_shape := CylinderShape3D.new()
        capital_shape.radius = cap.bottom_radius
        capital_shape.height = cap.height
        var capital_collision := CollisionShape3D.new()
        capital_collision.shape = capital_shape
        capital_body.add_child(capital_collision)
        ruins.add_child(capital_body)
    _box(ruins, "CollapsedLintel", Vector3(-2.4, 6.0, -5.0), Vector3(8, 0.8, 1.1), stone)
    _box(ruins, "FallenLintel", Vector3(8, 1.4, 2.0), Vector3(5, 0.7, 1.2), dark, Vector3(0, 0, 0.34))
    _box(ruins, "MossCoveredWall", Vector3(0, 2.1, -7.0), Vector3(12, 2.8, 0.8), stone)
    _box(ruins, "WallMossBand", Vector3(0, 3.4, -7.48), Vector3(10, 0.22, 0.08), moss)
    _box(ruins, "AncientAltar", Vector3(0, 1.65, -0.5), Vector3(2.8, 1.2, 2.0), dark)
    var rune := OmniLight3D.new()
    rune.position = Vector3(0, 3.0, -0.5)
    rune.light_color = Color(0.22, 0.72, 0.92)
    rune.light_energy = 1.8
    rune.omni_range = 13.0
    ruins.add_child(rune)

func _bridge() -> void:
    var bridge := Node3D.new()
    bridge.name = "OldStoneBridge"
    bridge.position = Vector3(-8.0, _height(-8.0, 18.0), 18.0)
    root.add_child(bridge)
    var stone := _mat(Color(0.39, 0.41, 0.38), 0.95)
    for i in range(13):
        var plank := MeshInstance3D.new()
        var mesh := BoxMesh.new()
        mesh.size = Vector3(13.5, 0.42, 1.18)
        plank.mesh = mesh
        plank.material_override = stone
        plank.position = Vector3(0, 1.6 + sin(float(i) / 12.0 * PI) * 1.1, -7.2 + float(i) * 1.2)
        bridge.add_child(plank)
        var plank_body := StaticBody3D.new()
        plank_body.name = "BridgeDeckCollision_%02d" % i
        plank_body.position = plank.position
        plank_body.collision_layer = 1
        plank_body.collision_mask = 1
        var plank_shape := BoxShape3D.new()
        plank_shape.size = mesh.size
        var plank_collision := CollisionShape3D.new()
        plank_collision.shape = plank_shape
        plank_body.add_child(plank_collision)
        bridge.add_child(plank_body)
    for side in [-1.0, 1.0]:
        for i in range(7):
            var post := MeshInstance3D.new()
            var mesh := CylinderMesh.new()
            mesh.top_radius = 0.24
            mesh.bottom_radius = 0.34
            mesh.height = 1.8
            mesh.radial_segments = 12
            post.mesh = mesh
            post.material_override = stone
            post.position = Vector3(side * 6.2, 2.35, -6.4 + float(i) * 2.1)
            bridge.add_child(post)
            var post_body := StaticBody3D.new()
            post_body.name = "BridgePostCollision_%s_%02d" % [str(side), i]
            post_body.position = post.position
            post_body.collision_layer = 1
            post_body.collision_mask = 1
            var post_shape := CylinderShape3D.new()
            post_shape.radius = 0.34
            post_shape.height = 1.8
            var post_collision := CollisionShape3D.new()
            post_collision.shape = post_shape
            post_body.add_child(post_collision)
            bridge.add_child(post_body)


    # Walkable stone approach ramps join both banks to the elevated deck.
    for side_sign in [-1.0, 1.0]:
        var ramp_length := 5.2
        var deck_top := 1.81
        var outer_z := 18.0 + side_sign * 13.0
        var outer_ground := _height(-8.0, outer_z) - bridge.position.y + 0.12
        var ramp_angle := atan2(deck_top - outer_ground, ramp_length)
        var ramp := MeshInstance3D.new()
        ramp.name = "BridgeApproachRamp_%s" % ("North" if side_sign < 0.0 else "South")
        var ramp_mesh := BoxMesh.new()
        ramp_mesh.size = Vector3(13.5, 0.42, ramp_length)
        ramp.mesh = ramp_mesh
        ramp.material_override = stone
        ramp.position = Vector3(0.0, (deck_top + outer_ground) * 0.5 - 0.21, side_sign * 10.4)
        ramp.rotation.x = ramp_angle * side_sign
        bridge.add_child(ramp)
        var ramp_body := StaticBody3D.new()
        ramp_body.name = ramp.name + "Collision"
        ramp_body.position = ramp.position
        ramp_body.rotation = ramp.rotation
        ramp_body.collision_layer = 1
        ramp_body.collision_mask = 1
        var ramp_shape := BoxShape3D.new()
        ramp_shape.size = ramp_mesh.size
        var ramp_collision := CollisionShape3D.new()
        ramp_collision.shape = ramp_shape
        ramp_body.add_child(ramp_collision)
        bridge.add_child(ramp_body)

func _trail() -> void:
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var road_body := StaticBody3D.new()
    road_body.name = "WornForestTrailCollision"
    road_body.collision_layer = 2
    road_body.collision_mask = 1
    var points := [Vector3(0, 0, 105), Vector3(5, 0, 75), Vector3(-4, 0, 48), Vector3(-8, 0, 18), Vector3(6, 0, -2), Vector3(22, 0, -28)]
    for i in range(points.size() - 1):
        var p0: Vector3 = points[i]
        var p1: Vector3 = points[i + 1]
        var horizontal := Vector2(p1.x - p0.x, p1.z - p0.z)
        var steps := maxi(2, int(ceil(horizontal.length() / 1.5)))
        for step in range(steps):
            var t0 := float(step) / float(steps)
            var t1 := float(step + 1) / float(steps)
            var c0 := p0.lerp(p1, t0)
            var c1 := p0.lerp(p1, t1)
            var direction := Vector3(c1.x - c0.x, 0.0, c1.z - c0.z).normalized()
            var side := Vector3(-direction.z, 0.0, direction.x) * 2.35
            var left0 := Vector3(c0.x - side.x, _height(c0.x - side.x, c0.z - side.z) + 0.10, c0.z - side.z)
            var right0 := Vector3(c0.x + side.x, _height(c0.x + side.x, c0.z + side.z) + 0.10, c0.z + side.z)
            var left1 := Vector3(c1.x - side.x, _height(c1.x - side.x, c1.z - side.z) + 0.10, c1.z - side.z)
            var right1 := Vector3(c1.x + side.x, _height(c1.x + side.x, c1.z + side.z) + 0.10, c1.z + side.z)
            st.set_uv(Vector2(left0.x, left0.z) * 0.12)
            st.add_vertex(left0)
            st.set_uv(Vector2(right0.x, right0.z) * 0.12)
            st.add_vertex(right0)
            st.set_uv(Vector2(right1.x, right1.z) * 0.12)
            st.add_vertex(right1)
            st.set_uv(Vector2(left0.x, left0.z) * 0.12)
            st.add_vertex(left0)
            st.set_uv(Vector2(right1.x, right1.z) * 0.12)
            st.add_vertex(right1)
            st.set_uv(Vector2(left1.x, left1.z) * 0.12)
            st.add_vertex(left1)

            var collision_center := (left0 + right0 + left1 + right1) * 0.25
            var collision_points := PackedVector3Array()
            for surface_point in [left0, right0, right1, left1]:
                collision_points.append(surface_point - collision_center)
            for surface_point in [left0, right0, right1, left1]:
                collision_points.append(surface_point - collision_center - Vector3(0.0, 0.28, 0.0))
            var road_shape := ConvexPolygonShape3D.new()
            road_shape.points = collision_points
            var road_collision := CollisionShape3D.new()
            road_collision.position = collision_center
            road_collision.shape = road_shape
            road_body.add_child(road_collision)
    st.generate_normals()
    var path := MeshInstance3D.new()
    path.name = "WornForestTrail"
    path.mesh = st.commit()
    path.material_override = _trail_detail_material()
    root.add_child(path)

    root.add_child(road_body)

func _particles(at: Vector3, count: int) -> void:
    var particles := GPUParticles3D.new()
    particles.position = at
    particles.amount = count
    particles.lifetime = 5.5
    particles.emitting = true
    particles.visibility_aabb = AABB(Vector3(-18, -8, -18), Vector3(36, 24, 36))
    var process := ParticleProcessMaterial.new()
    process.direction = Vector3.UP
    process.spread = 48.0
    process.initial_velocity_min = 0.08
    process.initial_velocity_max = 0.65
    process.gravity = Vector3(0, 0.12, 0)
    process.scale_min = 0.025
    process.scale_max = 0.075
    process.color = Color(0.76, 0.90, 0.78, 0.72)
    particles.process_material = process
    var particle_mesh := SphereMesh.new()
    particle_mesh.radius = 0.08
    particle_mesh.height = 0.16
    particle_mesh.radial_segments = 6
    particle_mesh.rings = 4
    var pm := StandardMaterial3D.new()
    pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    pm.albedo_color = Color(0.75, 0.92, 0.82, 0.7)
    pm.emission_enabled = true
    pm.emission = Color(0.38, 0.72, 0.55)
    pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    particle_mesh.material = pm
    particles.draw_pass_1 = particle_mesh
    root.add_child(particles)

func _multi(label: String, mesh: Mesh, material: Material, transforms: Array[Transform3D]) -> void:
    if transforms.is_empty():
        return
    var mm := MultiMesh.new()
    mm.transform_format = MultiMesh.TRANSFORM_3D
    mm.mesh = mesh
    mm.instance_count = transforms.size()
    for i in range(transforms.size()):
        mm.set_instance_transform(i, transforms[i])
    var instance := MultiMeshInstance3D.new()
    instance.name = label
    instance.multimesh = mm
    instance.material_override = material
    instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
    root.add_child(instance)

func _xform(position: Vector3, scale: Vector3, yaw: float) -> Transform3D:
    return Transform3D(Basis(Vector3.UP, yaw).scaled(scale), position)

func _mat(color: Color, roughness: float) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = roughness
    return material

func _box(parent: Node3D, label: String, position: Vector3, size: Vector3, material: Material, rotation: Vector3 = Vector3.ZERO) -> void:
    var node := MeshInstance3D.new()
    node.name = label
    var mesh := BoxMesh.new()
    mesh.size = size
    node.mesh = mesh
    node.material_override = material
    node.position = position
    node.rotation = rotation
    parent.add_child(node)

    var body := StaticBody3D.new()
    body.name = label + "Collision"
    body.position = position
    body.rotation = rotation
    body.collision_layer = 1
    body.collision_mask = 1
    var shape := BoxShape3D.new()
    shape.size = size
    var collision := CollisionShape3D.new()
    collision.shape = shape
    body.add_child(collision)
    parent.add_child(body)