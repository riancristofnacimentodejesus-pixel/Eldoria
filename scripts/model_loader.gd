extends Node

signal model_loaded(key: String, model: Node3D)
signal model_failed(key: String, message: String)

const MODEL_URLS := {
    "male": "https://cdn.mint.gg/owned-artifacts/69ee0af9b2a54f2d908997a6ea8147e5448b18d485596e30084f0660f6f75158",
    "female": "https://cdn.mint.gg/owned-artifacts/6135f6ac1b74d76cf3b802d55043dabc5c53d0f8c1a765247b5cb88a692661e8",
    "dragon": "https://cdn.mint.gg/owned-artifacts/5dae7637e179d0c865150008bbb59e64bdd92f03f2a0a114689c535790e79ea3"
}

var cached_bytes: Dictionary = {}
var pending_threaded: Dictionary = {}
# Tempo maximo por modelo: passou disso, avisa falha e libera o jogo
# (o placeholder fica visivel). Sem isto, texturas grandes dos GLBs
# prendiam o jogador na tela de carregamento no Android fraco.
const MODEL_TIMEOUT_SECONDS := 6.0

func _process(_delta: float) -> void:
    if pending_threaded.is_empty():
        return
    for key in pending_threaded.keys():
        var entry: Dictionary = pending_threaded[key]
        if Time.get_ticks_msec() - int(entry.get("started_msec", 0)) > int(MODEL_TIMEOUT_SECONDS * 1000.0):
            pending_threaded.erase(key)
            model_failed.emit(key, "O modelo demorou demais para carregar; seguindo com o substituto visível.")
            continue
        var status := ResourceLoader.load_threaded_get_status(entry["path"])
        if status == ResourceLoader.THREAD_LOAD_LOADED:
            pending_threaded.erase(key)
            var packed := ResourceLoader.load_threaded_get(entry["path"]) as PackedScene
            if packed == null or not is_instance_valid(entry["parent"]):
                model_failed.emit(key, "O arquivo 3D não pôde ser importado pelo Godot.")
            else:
                _attach_and_fit(key, packed.instantiate() as Node3D, entry["parent"], entry["target_height"])
        elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
            pending_threaded.erase(key)
            model_failed.emit(key, "O arquivo 3D não pôde ser importado pelo Godot.")

func load_model(key: String, parent: Node3D, target_height: float) -> void:
    if not MODEL_URLS.has(key):
        model_failed.emit(key, "Modelo não cadastrado.")
        return

    var resource_path := "res://assets/models/%s.glb" % key
    if ResourceLoader.exists(resource_path):
        # Carregamento em segundo plano: o ResourceLoader.load síncrono
        # travava a abertura do jogo (texturas grandes dos GLBs) com a
        # tela ainda preta, antes de qualquer frame ser desenhado.
        if pending_threaded.has(key):
            return
        var request_error := ResourceLoader.load_threaded_request(resource_path, "", true)
        if request_error != OK:
            model_failed.emit(key, "Não foi possível iniciar o carregamento do modelo 3D.")
            return
        pending_threaded[key] = {
            "started_msec": Time.get_ticks_msec(),
            "path": resource_path,
            "parent": parent,
            "target_height": target_height,
        }
        return

    if cached_bytes.has(key):
        _create_from_buffer(key, cached_bytes[key], parent, target_height)
        return

    var cache_path := "user://models/%s.glb" % key
    if FileAccess.file_exists(cache_path):
        var cached := FileAccess.get_file_as_bytes(cache_path)
        cached_bytes[key] = cached
        _create_from_buffer(key, cached, parent, target_height)
        return

    var request := HTTPRequest.new()
    request.timeout = 60.0
    add_child(request)
    request.request_completed.connect(_on_request_completed.bind(key, parent, target_height, request), CONNECT_ONE_SHOT)
    var error := request.request(MODEL_URLS[key])
    if error != OK:
        request.queue_free()
        model_failed.emit(key, "Não foi possível iniciar o download do modelo 3D.")

func _on_request_completed(
    result: int,
    response_code: int,
    _headers: PackedStringArray,
    body: PackedByteArray,
    key: String,
    parent: Node3D,
    target_height: float,
    request: HTTPRequest
) -> void:
    request.queue_free()
    if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300 or body.size() < 1024:
        model_failed.emit(key, "O servidor não entregou o modelo 3D. Verifique a conexão.")
        return

    cached_bytes[key] = body
    DirAccess.make_dir_recursive_absolute("user://models")
    var file := FileAccess.open("user://models/%s.glb" % key, FileAccess.WRITE)
    if file != null:
        file.store_buffer(body)
        file.close()
    _create_from_buffer(key, body, parent, target_height)

func _create_from_buffer(key: String, bytes: PackedByteArray, parent: Node3D, target_height: float) -> void:
    var document := GLTFDocument.new()
    var state := GLTFState.new()
    var error := document.append_from_buffer(bytes, "", state)
    if error != OK:
        model_failed.emit(key, "O modelo 3D usa um formato que esta versão do Godot não conseguiu importar.")
        return
    var model := document.generate_scene(state)
    if model == null:
        model_failed.emit(key, "O Godot não conseguiu montar a cena do modelo 3D.")
        return
    _attach_and_fit(key, model, parent, target_height)

func _attach_and_fit(key: String, model: Node3D, parent: Node3D, target_height: float) -> void:
    if model == null:
        model_failed.emit(key, "O arquivo não contém uma cena 3D válida.")
        return
    parent.add_child(model)
    model.scale = Vector3.ONE
    model.position = Vector3.ZERO
    model.force_update_transform()

    var bounds := AABB()
    var has_bounds := false
    var mesh_nodes := model.find_children("*", "MeshInstance3D", true, false)
    for item in mesh_nodes:
        var mesh_node := item as MeshInstance3D
        if mesh_node == null or mesh_node.mesh == null:
            continue
        var relative_transform := model.global_transform.affine_inverse() * mesh_node.global_transform
        var mesh_bounds: AABB = _transform_aabb(mesh_node.get_aabb(), relative_transform)
        if has_bounds:
            bounds = bounds.merge(mesh_bounds)
        else:
            bounds = mesh_bounds
            has_bounds = true

    if has_bounds and bounds.size.y > 0.001:
        var scale_factor := target_height / bounds.size.y
        model.scale = Vector3.ONE * scale_factor
        model.position.y = -bounds.position.y * scale_factor

    for item in model.find_children("*", "MeshInstance3D", true, false):
        var mesh_node := item as MeshInstance3D
        mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

    model_loaded.emit(key, model)

func _transform_aabb(box: AABB, transform: Transform3D) -> AABB:
    var minimum := Vector3(INF, INF, INF)
    var maximum := Vector3(-INF, -INF, -INF)
    var end_point := box.position + box.size
    for x in [box.position.x, end_point.x]:
        for y in [box.position.y, end_point.y]:
            for z in [box.position.z, end_point.z]:
                var point: Vector3 = transform * Vector3(x, y, z)
                minimum.x = minf(minimum.x, point.x)
                minimum.y = minf(minimum.y, point.y)
                minimum.z = minf(minimum.z, point.z)
                maximum.x = maxf(maximum.x, point.x)
                maximum.y = maxf(maximum.y, point.y)
                maximum.z = maxf(maximum.z, point.z)
    return AABB(minimum, maximum - minimum)

