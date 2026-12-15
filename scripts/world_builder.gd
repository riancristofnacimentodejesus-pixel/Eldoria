extends RefCounted

const SIZE := 260.0
const HALF := SIZE * 0.5
const CELLS := 112
var rng := RandomNumberGenerator.new()
var noise := FastNoiseLite.new()
var detail := FastNoiseLite.new()
var root: Node3D

func prepare(target: Node3D) -> void:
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

# Etapas da construção, na ordem. O main executa uma por vez e deixa a
# tela de carregamento respirar entre elas; antes tudo rodava de uma vez
# dentro do _ready, antes do primeiro frame, e o Android fraco ficava
# só na tela preta sem nenhum sinal de vida.
func build_steps() -> Array:
    return [
        ["Acendendo o céu do vale...", _environment],
        ["Erguendo as montanhas e o terreno...", _terrain],
        ["Fazendo o rio correr...", _river],
        ["Plantando a floresta...", _forest],
        ["Espalhando plantas e samambaias...", _ground_cover],
        ["Semeando a grama...", _grass],
        ["Colocando as pedras...", _rocks],
        ["Levantando as ruínas...", _ruins],
        ["Construindo a ponte antiga...", _bridge],
        ["Abrindo a trilha...", _trail],
        ["Soltando as partículas mágicas...", _all_particles],
    ]

func _all_particles() -> void:
    _particles(Vector3(-10.0, _height(-10.0, -70.0) + 3.0, -69.0), 90)
    _particles(Vector3(0.0, 7.0, 0.0), 110)

func build_world(target: Node3D) -> void:
    prepare(target)
    for step in build_steps():
        step[1].call()

func get_height(x: float, z: float) -> float:
    return _height(x, z)

func _height(x: float, z: float) -> float:
    var broad := noise.get_noise_2d(x, z) * 8.0
    var fine := detail.get_noise_2d(x, z) * 1.7
    var ridge := pow(abs(x) / HALF, 1.55) * 23.0
    var basin := -7.0 * exp(-pow((x + 8.0) / 34.0, 2.0))
    var distant_hill := 7.0 * exp(-pow((z + 75.0) / 42.0, 2.0))
    return broad + fine + ridge + basin + distant_hill - 2.5

func _environment() -> void:
    var env := Environment.new()
    env.background_mode = Environment.BG_SKY
    var sky := Sky.new()
    var sky_material := ProceduralSkyMaterial.new()
    sky_material.sky_top_color = Color(0.20, 0.42, 0.72)
    sky_material.sky_horizon_color = Color(0.78, 0.86, 0.88)
    sky_material.ground_bottom_color = Color(0.16, 0.22, 0.15)
    sky_material.ground_horizon_color = Color(0.55, 0.62, 0.52)
    sky.sky_material = sky_material
    env.sky = sky
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.62, 0.72, 0.78)
    env.ambient_light_energy = 0.85
    env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
    env.tonemap_exposure = 1.15
    env.fog_enabled = true
    env.fog_light_color = Color(0.72, 0.82, 0.86)
    env.fog_density = 0.00035
    env.fog_sun_scatter = 0.22
    env.adjustment_enabled = true
    env.adjustment_brightness = 1.12
    env.adjustment_contrast = 1.02
    env.adjustment_saturation = 1.12
    var world_env := WorldEnvironment.new()
    world_env.name = "ValeAtmosphere"
    world_env.environment = env
    root.add_child(world_env)

    var sun := DirectionalLight3D.new()
    sun.name = "LateAfternoonSun"
    sun.rotation_degrees = Vector3(-38.0, -32.0, 0.0)
    sun.light_color = Color(1.0, 0.84, 0.66)
    sun.light_energy = 1.7
    sun.shadow_enabled = true
    # Sombras mais leves para o Android fraco: 2 cascatas e alcance
    # menor reduzem muito o custo do primeiro frame e do jogo todo.
    sun.directional_shadow_max_distance = 48.0
    sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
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
            _terrain_vertex(st, b)
            _terrain_vertex(st, c)
            _terrain_vertex(st, b)
            _terrain_vertex(st, d)
            _terrain_vertex(st, c)
    # Indexar funde vértices repetidos: normais suaves em vez de faces
    # chapadas pretas em cada triângulo do terreno.
    st.index()
    st.generate_normals()
    var terrain := MeshInstance3D.new()
    terrain.name = "SculptedValleyTerrain"
    terrain.mesh = st.commit()
    var material := StandardMaterial3D.new()
    material.vertex_color_use_as_albedo = true
    material.roughness = 0.96
    # Sem isto, qualquer triangulo com winding invertido vira um buraco
    # cor de nevoa/ceu no terreno (o defeito visto na build 160).
    material.cull_mode = BaseMaterial3D.CULL_DISABLED
    terrain.material_override = material
    root.add_child(terrain)

    # HeightMapShape3D com os mesmos vértices da malha visual: muito mais
    # barato e estável que a colisão côncava de ~25 mil triângulos.
    # A grade tem espaçamento de 1 unidade; o nó é escalado uniformemente
    # pelo tamanho da célula e as alturas são pré-divididas por esse fator
    # (GodotPhysics3D não aceita escala não uniforme).
    var cell := SIZE / float(CELLS)
    var heights := PackedFloat32Array()
    heights.resize((CELLS + 1) * (CELLS + 1))
    for z_i in range(CELLS + 1):
        for x_i in range(CELLS + 1):
            var x := -HALF + float(x_i) * cell
            var z := -HALF + float(z_i) * cell
            heights[z_i * (CELLS + 1) + x_i] = _height(x, z) / cell
    var terrain_shape := HeightMapShape3D.new()
    terrain_shape.map_width = CELLS + 1
    terrain_shape.map_depth = CELLS + 1
    terrain_shape.map_data = heights
    var terrain_collision := CollisionShape3D.new()
    terrain_collision.shape = terrain_shape
    terrain_collision.scale = Vector3.ONE * cell
    var terrain_body := _static_body(root, "ValleyTerrainCollision")
    terrain_body.add_child(terrain_collision)

func _terrain_vertex(st: SurfaceTool, p: Vector3) -> void:
    var n := detail.get_noise_2d(p.x, p.z)
    var slope: float = abs(_height(p.x + 1.0, p.z) - _height(p.x - 1.0, p.z)) + abs(_height(p.x, p.z + 1.0) - _height(p.x, p.z - 1.0))
    var color := Color(0.30 + n * 0.04, 0.62 + n * 0.06, 0.24 + n * 0.03)
    color = color.lerp(Color(0.48, 0.62, 0.30), clampf(0.28 + n * 0.22, 0.0, 0.58))
    if slope > 2.1:
        color = color.lerp(Color(0.30, 0.32, 0.30), clampf((slope - 2.1) * 0.22, 0.0, 0.78))
    if p.y > 17.0:
        color = color.lerp(Color(0.40, 0.43, 0.42), clampf((p.y - 17.0) / 28.0, 0.0, 0.65))
    st.set_color(color)
    st.set_uv(Vector2(p.x * 0.045, p.z * 0.045))
    st.add_vertex(p)

func _river() -> void:
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in range(100):
        var t0 := float(i) / 100.0
        var t1 := float(i + 1) / 100.0
        var z0 := lerpf(-HALF, HALF, t0)
        var z1 := lerpf(-HALF, HALF, t1)
        # Curvas suaves: o meandro antigo era tão largo que o rio invadia
        # o spawn, a trilha e passava longe da ponte.
        var cx0 := -8.0 + sin(t0 * TAU * 1.1) * 6.0 + sin(t0 * TAU * 2.3) * 2.0
        var cx1 := -8.0 + sin(t1 * TAU * 1.1) * 6.0 + sin(t1 * TAU * 2.3) * 2.0
        var w0 := 4.6 + sin(t0 * PI) * 1.6
        var w1 := 4.6 + sin(t1 * PI) * 1.6
        var l0 := Vector3(cx0 - w0, _height(cx0, z0) + 0.28, z0)
        var r0 := Vector3(cx0 + w0, _height(cx0, z0) + 0.28, z0)
        var l1 := Vector3(cx1 - w1, _height(cx1, z1) + 0.28, z1)
        var r1 := Vector3(cx1 + w1, _height(cx1, z1) + 0.28, z1)
        _water_vertex(st, l0, Vector2(0.0, t0 * 14.0))
        _water_vertex(st, r1, Vector2(1.0, t1 * 14.0))
        _water_vertex(st, r0, Vector2(1.0, t0 * 14.0))
        _water_vertex(st, l0, Vector2(0.0, t0 * 14.0))
        _water_vertex(st, l1, Vector2(0.0, t1 * 14.0))
        _water_vertex(st, r1, Vector2(1.0, t1 * 14.0))
    st.generate_normals()
    var river := MeshInstance3D.new()
    river.name = "WindingClearRiver"
    river.mesh = st.commit()
    river.material_override = _water_material()
    river.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    root.add_child(river)

    var fall := MeshInstance3D.new()
    fall.name = "VeilwaterCascade"
    var fall_mesh := PlaneMesh.new()
    fall_mesh.size = Vector2(13.0, 13.5)
    fall.mesh = fall_mesh
    fall.position = Vector3(-10.0, _height(-10.0, -72.0) + 6.6, -72.0)
    fall.rotation_degrees.x = 90.0
    fall.material_override = _waterfall_material()
    root.add_child(fall)

    var pool := MeshInstance3D.new()
    var pool_mesh := SphereMesh.new()
    pool_mesh.radius = 1.0
    pool_mesh.height = 0.7
    pool_mesh.radial_segments = 32
    pool_mesh.rings = 12
    pool.mesh = pool_mesh
    pool.position = Vector3(-10.0, _height(-10.0, -65.0) + 0.35, -65.0)
    pool.scale = Vector3(9.0, 0.3, 7.0)
    pool.material_override = _water_material()
    root.add_child(pool)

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
    var bark := _mat(Color(0.19, 0.105, 0.055), 0.96)
    var branch := CylinderMesh.new()
    branch.top_radius = 0.045
    branch.bottom_radius = 0.15
    branch.height = 2.8
    branch.radial_segments = 10
    var branch_mat := _mat(Color(0.23, 0.13, 0.07), 0.98)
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
    var roots: Array[Transform3D] = []
    var root_mesh := CylinderMesh.new()
    root_mesh.top_radius = 0.045
    root_mesh.bottom_radius = 0.18
    root_mesh.height = 2.8
    root_mesh.radial_segments = 10
    for i in range(72):
        var angle := rng.randf_range(0.0, TAU)
        var radius := rng.randf_range(48.0, 124.0)
        var x := cos(angle) * radius
        var z := sin(angle) * radius
        if abs(x) < 23.0 and abs(z) < 112.0:
            x += signf(x if x != 0.0 else 1.0) * 25.0
        if abs(x) < 22.0 and z > -88.0 and z < 88.0:
            continue
        var ground := _height(x, z)
        var s := rng.randf_range(0.78, 1.48)
        var yaw := rng.randf_range(0.0, TAU)
        trunks.append(_xform(Vector3(x, ground + 3.75 * s, z), Vector3(0.85, s, 0.85), yaw))
        for root_index in range(4):
            var root_angle := yaw + float(root_index) * TAU / 4.0 + rng.randf_range(-0.3, 0.3)
            var root_position := Vector3(x + cos(root_angle) * 0.7 * s, ground + 0.2 * s, z + sin(root_angle) * 0.7 * s)
            var root_basis := Basis(Vector3.UP, root_angle) * Basis(Vector3.RIGHT, PI / 2.3)
            roots.append(Transform3D(root_basis.scaled(Vector3(0.65, s, 0.65)), root_position))
        for j in range(4):
            var ba := yaw + float(j) * TAU / 4.0 + rng.randf_range(-0.45, 0.45)
            var bp := Vector3(x + cos(ba) * 1.15 * s, ground + rng.randf_range(3.6, 5.4) * s, z + sin(ba) * 1.15 * s)
            var bb := Basis(Vector3.UP, ba) * Basis(Vector3.RIGHT, -0.78)
            branches.append(Transform3D(bb.scaled(Vector3(0.85, 1.0, 0.85)), bp))
        for j in range(8):
            var ca := rng.randf_range(0.0, TAU)
            var cp := Vector3(x + cos(ca) * rng.randf_range(0.5, 2.7) * s, ground + rng.randf_range(5.4, 8.0) * s, z + sin(ca) * rng.randf_range(0.5, 2.7) * s)
            var cs := Vector3(rng.randf_range(1.4, 2.4), rng.randf_range(1.5, 2.5), rng.randf_range(1.4, 2.4)) * s
            var tr := _xform(cp, cs, rng.randf_range(0.0, TAU))
            if j % 3 == 0:
                lit_crowns.append(tr)
            else:
                crowns.append(tr)
    _multi("ForestTrunks", trunk, bark, trunks)
    # Colisor cilíndrico por tronco (sem colisor para galhos/copas/raízes).
    var trunk_body := _static_body(root, "ForestTrunkCollision")
    for trunk_transform in trunks:
        var trunk_shape := CylinderShape3D.new()
        trunk_shape.radius = 0.42
        trunk_shape.height = 8.2 * trunk_transform.basis.get_scale().y
        _add_shape(trunk_body, trunk_shape, trunk_transform.origin)
    _multi("ExposedTreeRoots", root_mesh, bark, roots)
    _multi("ForkedBranches", branch, branch_mat, branches)
    _multi("LayeredCanopies", crown, deep, crowns)
    _multi("SunlitCanopyClusters", crown, light, lit_crowns)

func _ground_cover() -> void:
    var shrub := SphereMesh.new()
    shrub.radius = 1.0
    shrub.height = 1.2
    shrub.radial_segments = 16
    shrub.rings = 8
    var shrub_mat := _mat(Color(0.16, 0.29, 0.12), 0.96)
    var shrubs: Array[Transform3D] = []
    for i in range(180):
        var x := rng.randf_range(-119.0, 119.0)
        var z := rng.randf_range(-119.0, 119.0)
        if abs(x) < 19.0 and abs(z) < 100.0:
            continue
        var s := rng.randf_range(0.55, 1.4)
        shrubs.append(_xform(Vector3(x, _height(x, z) + 0.45 * s, z), Vector3(s * 1.6, s, s * 1.5), rng.randf_range(0.0, TAU)))
    _multi("ForestUnderbrush", shrub, shrub_mat, shrubs, false)

    var fern := _fern_mesh()
    var fern_mat := _mat(Color(0.19, 0.36, 0.16), 0.92)
    fern_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
    var ferns: Array[Transform3D] = []
    for i in range(95):
        var x := rng.randf_range(-116.0, 116.0)
        var z := rng.randf_range(-116.0, 116.0)
        if abs(x) < 21.0 and abs(z) < 95.0:
            continue
        var s := rng.randf_range(0.55, 1.25)
        ferns.append(_xform(Vector3(x, _height(x, z) + 0.05, z), Vector3.ONE * s, rng.randf_range(0.0, TAU)))
    _multi("FernPatches", fern, fern_mat, ferns, false)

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
        var x := rng.randf_range(-108.0, 108.0)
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
    for i in range(420):
        var x := rng.randf_range(-122.0, 122.0)
        var z := rng.randf_range(-122.0, 122.0)
        if abs(x) < 18.0 and abs(z) < 104.0:
            continue
        var scale := rng.randf_range(0.65, 1.65)
        instances.append(_xform(Vector3(x, _height(x, z) + 0.04, z), Vector3.ONE * scale, rng.randf_range(0.0, TAU)))
    _multi("WildGrassClumps", grass_mesh, grass_material, instances, false)

    var flower := SphereMesh.new()
    flower.radius = 0.12
    flower.height = 0.12
    flower.radial_segments = 10
    flower.rings = 6
    var flowers: Array[Transform3D] = []
    for i in range(42):
        var x := rng.randf_range(-112.0, 112.0)
        var z := rng.randf_range(-112.0, 112.0)
        var scale := rng.randf_range(0.55, 1.1)
        flowers.append(_xform(Vector3(x, _height(x, z) + 0.48 * scale, z), Vector3.ONE * scale, 0.0))
    _multi("SmallWildflowers", flower, _mat(Color(0.84, 0.76, 0.48), 0.78), flowers, false)

func _rocks() -> void:
    var rock := SphereMesh.new()
    rock.radius = 1.0
    rock.height = 2.0
    rock.radial_segments = 20
    rock.rings = 12
    var rocks: Array[Transform3D] = []
    var moss: Array[Transform3D] = []
    var large_rocks: Array[Transform3D] = []
    for i in range(115):
        var x := rng.randf_range(-124.0, 124.0)
        var z := rng.randf_range(-124.0, 124.0)
        if abs(x) < 17.0 and abs(z) < 110.0:
            continue
        var y := _height(x, z)
        var s := rng.randf_range(0.35, 2.2)
        var rock_transform := _xform(Vector3(x, y + s * 0.45, z), Vector3(s * rng.randf_range(0.8, 1.5), s * 0.75, s), rng.randf_range(0.0, TAU))
        rocks.append(rock_transform)
        if s >= 1.15:
            large_rocks.append(rock_transform)
        if i % 2 == 0:
            moss.append(_xform(Vector3(x + 0.1, y + s * 0.9, z), Vector3(s * 0.38, s * 0.08, s * 0.34), rng.randf_range(0.0, TAU)))
    _multi("WeatheredBoulders", rock, _mat(Color(0.27, 0.30, 0.29), 0.98), rocks)
    # Só pedras grandes colidem; pedrinhas e musgo são só visuais.
    var rock_body := _static_body(root, "LargeRockCollision")
    for rock_transform in large_rocks:
        var rock_scale := rock_transform.basis.get_scale()
        var rock_shape := SphereShape3D.new()
        rock_shape.radius = maxf(rock_scale.x, rock_scale.z) * 0.82
        _add_shape(rock_body, rock_shape, rock_transform.origin)
    _multi("MossOnStone", rock, _mat(Color(0.20, 0.27, 0.14), 1.0), moss, false)

func _ruins() -> void:
    var ruins := Node3D.new()
    ruins.name = "VeilwatchAncientRuins"
    ruins.position = Vector3(22.0, _height(22.0, -28.0), -28.0)
    root.add_child(ruins)
    var stone := _mat(Color(0.38, 0.40, 0.37), 0.94)
    var dark := _mat(Color(0.25, 0.29, 0.28), 0.98)
    var moss := _mat(Color(0.17, 0.27, 0.13), 1.0)
    _box(ruins, "BrokenFoundation", Vector3(0, 0.35, 0), Vector3(18, 0.7, 15), dark, Vector3.ZERO, true)
    _box(ruins, "RaisedInnerFloor", Vector3(0, 0.82, 0), Vector3(12, 0.35, 9), stone, Vector3.ZERO, true)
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
        column.position = Vector3(x, 0.9 + cm.height * 0.5, z)
        column.rotation.y = a
        ruins.add_child(column)
        var column_shape := CylinderShape3D.new()
        column_shape.radius = 0.72
        column_shape.height = cm.height
        _add_shape(_static_body(ruins, "ColumnCollision"), column_shape, column.position)
        var capital := MeshInstance3D.new()
        var cap := CylinderMesh.new()
        cap.top_radius = 0.95
        cap.bottom_radius = 0.66
        cap.height = 0.5
        cap.radial_segments = 18
        capital.mesh = cap
        capital.material_override = moss if i % 2 == 0 else stone
        capital.position = Vector3(x, 1.15 + cm.height, z)
        ruins.add_child(capital)
    _box(ruins, "CollapsedLintel", Vector3(-2.4, 6.0, -5.0), Vector3(8, 0.8, 1.1), stone, Vector3.ZERO, true)
    _box(ruins, "FallenLintel", Vector3(8, 1.4, 2.0), Vector3(5, 0.7, 1.2), dark, Vector3(0, 0, 0.34), true)
    _box(ruins, "MossCoveredWall", Vector3(0, 2.1, -7.0), Vector3(12, 2.8, 0.8), stone, Vector3.ZERO, true)
    _box(ruins, "WallMossBand", Vector3(0, 3.4, -7.48), Vector3(10, 0.22, 0.08), moss)
    _box(ruins, "AncientAltar", Vector3(0, 1.65, -0.5), Vector3(2.8, 1.2, 2.0), dark, Vector3.ZERO, true)
    # Rampas invisíveis de entrada: sem elas, a fundação (0,7 m) e o piso
    # interno seriam degraus verticais intransponíveis a pé.
    var ruins_body := _static_body(ruins, "RuinsRampCollision")
    _add_ramp(ruins_body, Vector3(0, 0.35, 9.0), Vector3(4.5, 0.3, 3.4), atan2(0.7, 3.0))
    _add_ramp(ruins_body, Vector3(0, 0.85, 5.4), Vector3(4.5, 0.3, 2.2), atan2(0.3, 1.8))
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
    var stone := _mat(Color(0.42, 0.44, 0.41), 0.95)
    var bridge_body := _static_body(bridge, "BridgeCollision")
    # Tabuleiro atravessando o rio de leste a oeste (eixo X). Antes as
    # tábuas eram placas gigantes de 13,5 m no eixo errado, virando uma
    # plataforma enorme atravessada na tela.
    for i in range(15):
        var plank := MeshInstance3D.new()
        var mesh := BoxMesh.new()
        mesh.size = Vector3(1.18, 0.42, 5.2)
        plank.mesh = mesh
        plank.material_override = stone
        plank.position = Vector3(-8.4 + float(i) * 1.2, 1.6 + sin(float(i) / 14.0 * PI) * 1.0, 0)
        bridge.add_child(plank)
        var plank_shape := BoxShape3D.new()
        plank_shape.size = mesh.size
        _add_shape(bridge_body, plank_shape, plank.position)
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
            post.position = Vector3(-7.8 + float(i) * 2.6, 2.35, side * 2.45)
            bridge.add_child(post)
            var post_shape := CylinderShape3D.new()
            post_shape.radius = 0.32
            post_shape.height = mesh.height
            _add_shape(bridge_body, post_shape, post.position)
    # Rampas invisíveis nas duas pontas (leste e oeste): o tabuleiro fica
    # ~1,8 m acima do terreno, alto demais para o pulo.
    _add_ramp_z(bridge_body, Vector3(10.6, 0.85, 0), Vector3(4.6, 0.3, 5.0), -atan2(1.7, 4.2))
    _add_ramp_z(bridge_body, Vector3(-10.6, 0.85, 0), Vector3(4.6, 0.3, 5.0), atan2(1.7, 4.2))

func _trail() -> void:
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var points := [Vector3(14, 0, 92), Vector3(10, 0, 66), Vector3(4, 0, 42), Vector3(1, 0, 18), Vector3(-17, 0, 18), Vector3(-2, 0, -6), Vector3(22, 0, -28)]
    for i in range(points.size() - 1):
        var p0: Vector3 = points[i]
        var p1: Vector3 = points[i + 1]
        var direction := (p1 - p0).normalized()
        var side := Vector3(-direction.z, 0, direction.x) * 1.35
        var a := Vector3(p0.x, _height(p0.x, p0.z) + 0.16, p0.z)
        var b := Vector3(p1.x, _height(p1.x, p1.z) + 0.16, p1.z)
        # Ordem dos vértices com a normal para CIMA (antes a trilha era
        # desenhada de costas: invisível de cima e preta por baixo).
        st.add_vertex(a - side)
        st.add_vertex(a + side)
        st.add_vertex(b + side)
        st.add_vertex(a - side)
        st.add_vertex(b + side)
        st.add_vertex(b - side)
    st.index()
    st.generate_normals()
    var path := MeshInstance3D.new()
    path.name = "WornForestTrail"
    path.mesh = st.commit()
    var trail_material := _mat(Color(0.62, 0.52, 0.36), 1.0)
    trail_material.cull_mode = BaseMaterial3D.CULL_DISABLED
    path.material_override = trail_material
    root.add_child(path)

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

func _multi(label: String, mesh: Mesh, material: Material, transforms: Array[Transform3D], cast_shadow: bool = true) -> void:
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
    instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    root.add_child(instance)

func _xform(position: Vector3, scale: Vector3, yaw: float) -> Transform3D:
    return Transform3D(Basis(Vector3.UP, yaw).scaled(scale), position)

func _mat(color: Color, roughness: float) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = roughness
    return material

func _box(parent: Node3D, label: String, position: Vector3, size: Vector3, material: Material, rotation: Vector3 = Vector3.ZERO, collide: bool = false) -> void:
    var node := MeshInstance3D.new()
    node.name = label
    var mesh := BoxMesh.new()
    mesh.size = size
    node.mesh = mesh
    node.material_override = material
    node.position = position
    node.rotation = rotation
    parent.add_child(node)
    if collide:
        var shape := BoxShape3D.new()
        shape.size = size
        _add_shape(_static_body(parent, label + "Collision"), shape, position, rotation)

# Camadas de física: 1=Mundo, 2=Jogador, 3=Inimigo, 4=Projétil.
# O cenário fica só na camada do mundo e não detecta ninguém (mask=0);
# quem decide colidir é o jogador/dragão pelas máscaras deles.
func _static_body(parent: Node3D, label: String) -> StaticBody3D:
    var body := StaticBody3D.new()
    body.name = label
    body.collision_layer = 1
    body.collision_mask = 0
    parent.add_child(body)
    return body

func _add_shape(body: StaticBody3D, shape: Shape3D, position: Vector3, rotation: Vector3 = Vector3.ZERO) -> void:
    var collision := CollisionShape3D.new()
    collision.shape = shape
    collision.position = position
    collision.rotation = rotation
    body.add_child(collision)

# Rampa invisível inclinada no eixo X: angle positivo desce em direção a +Z.
func _add_ramp(body: StaticBody3D, position: Vector3, size: Vector3, angle: float) -> void:
    var shape := BoxShape3D.new()
    shape.size = size
    _add_shape(body, shape, position, Vector3(angle, 0.0, 0.0))

# Rampa invisível inclinada no eixo Z: angle positivo desce em direção a -X.
func _add_ramp_z(body: StaticBody3D, position: Vector3, size: Vector3, angle: float) -> void:
    var shape := BoxShape3D.new()
    shape.size = size
    _add_shape(body, shape, position, Vector3(0.0, 0.0, angle))

