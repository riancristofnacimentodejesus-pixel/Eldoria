extends SceneTree

const WorldBuilder = preload("res://scripts/world_builder.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var world := Node3D.new()
    world.name = "TerrainPhysicsTestWorld"
    root.add_child(world)

    var builder = WorldBuilder.new()
    builder.build_world(world)

    var river_z := 0.0
    var river_x: float = builder._river_center_x(river_z)
    var river_depth: float = builder._base_height(river_x, river_z) - builder.get_height(river_x, river_z)
    if river_depth < 2.0:
        push_error("River channel is not recessed into the terrain; depth=%s" % river_depth)
        quit(1)
        return
    if world.get_node_or_null("WindingClearRiver") == null:
        push_error("River water mesh is missing.")
        quit(1)
        return
    if world.get_node_or_null("VeilwaterCascade") == null or world.get_node_or_null("CascadePlungePool") == null:
        push_error("Waterfall or connected plunge pool is missing.")
        quit(1)
        return
    if world.get_node_or_null("OpenValleyGrass") == null:
        push_error("Open valley grass cover is missing.")
        quit(1)
        return

    var scanned_visual_count := 0
    var scanned_collision_count := 0
    for child in world.get_children():
        if child.name.begins_with("PolyHaven_"):
            scanned_visual_count += 1
        elif child.name.begins_with("PolyHavenCollision_"):
            scanned_collision_count += 1
    if ResourceLoader.exists("res://assets/polyhaven/tree_stump_02/tree_stump_02.gltf"):
        if scanned_visual_count < 10 or scanned_collision_count < 10:
            push_error("Scanned forest assets were imported but not placed with collision; visuals=%s colliders=%s" % [scanned_visual_count, scanned_collision_count])
            quit(1)
            return
    await physics_frame
    await physics_frame

    var test_points := [
        Vector2(0.0, 102.0),
        Vector2(36.0, 42.0),
        Vector2(-58.0, -48.0),
        Vector2(72.0, 86.0)
    ]

    for point in test_points:
        var player := CharacterBody3D.new()
        player.collision_layer = 1
        player.collision_mask = 1
        player.floor_snap_length = 0.35
        var capsule := CapsuleShape3D.new()
        capsule.radius = 0.38
        capsule.height = 1.82
        var collision := CollisionShape3D.new()
        collision.shape = capsule
        collision.position.y = 0.91
        player.add_child(collision)
        player.position = Vector3(point.x, builder.get_height(point.x, point.y) + 0.25, point.y)
        world.add_child(player)

        for frame in range(45):
            if not player.is_on_floor():
                player.velocity.y -= 19.6 / 60.0
            else:
                player.velocity.y = 0.0
            player.move_and_slide()
            await physics_frame

        if not player.is_on_floor():
            push_error("Terrain collision failed at x=%s z=%s; player_y=%s" % [point.x, point.y, player.position.y])
            quit(1)
            return

        var expected_y: float = builder.get_height(player.position.x, player.position.z)
        if absf(player.position.y - expected_y) > 0.45:
            push_error("Player height diverged from terrain at x=%s z=%s; player_y=%s terrain_y=%s" % [point.x, point.y, player.position.y, expected_y])
            quit(1)
            return

        # Verify the capsule can travel over the terrain without tunnelling.
        player.velocity = Vector3(2.0, 0.0, 0.0)
        for frame in range(30):
            if not player.is_on_floor():
                player.velocity.y -= 19.6 / 60.0
            player.move_and_slide()
            await physics_frame

        if not player.is_on_floor():
            push_error("Player lost floor contact while moving from x=%s z=%s" % [point.x, point.y])
            quit(1)
            return

        player.queue_free()
        await physics_frame

    var road_player := CharacterBody3D.new()
    road_player.collision_layer = 1
    road_player.collision_mask = 3
    var road_capsule := CapsuleShape3D.new()
    road_capsule.radius = 0.38
    road_capsule.height = 1.82
    var road_collision := CollisionShape3D.new()
    road_collision.shape = road_capsule
    road_collision.position.y = 0.91
    road_player.add_child(road_collision)
    road_player.position = Vector3(0.75, builder.get_height(0.75, 100.5) + 1.1, 100.5)
    world.add_child(road_player)
    for frame in range(90):
        if not road_player.is_on_floor():
            road_player.velocity.y -= 19.6 / 60.0
        else:
            road_player.velocity.y = 0.0
        road_player.move_and_slide()
        await physics_frame
    if not road_player.is_on_floor():
        push_error("Trail collision failed at the starting path; player_y=%s" % road_player.position.y)
        quit(1)
        return
    var road_floor_height := builder.get_height(0.75, 100.5)
    var road_ray := PhysicsRayQueryParameters3D.create(
        Vector3(0.75, road_floor_height + 30.0, 100.5),
        Vector3(0.75, road_floor_height - 30.0, 100.5),
        2
    )
    road_ray.exclude = [road_player.get_rid()]
    var road_hit := world.get_world_3d().direct_space_state.intersect_ray(road_ray)
    if road_hit.is_empty() or road_hit.collider.name != "WornForestTrailCollision":
        push_error("Raycast did not hit the trail collider; hit=%s" % (road_hit.collider.name if not road_hit.is_empty() else "nothing"))
        quit(1)
        return
    var terrain_mesh := world.get_node_or_null("SculptedValleyTerrain") as MeshInstance3D
    if terrain_mesh == null or terrain_mesh.mesh == null or terrain_mesh.mesh.get_surface_count() == 0:
        push_error("Terrain visual mesh is missing or has no surfaces.")
        quit(1)
        return
    var terrain_arrays := terrain_mesh.mesh.surface_get_arrays(0)
    var terrain_vertices: PackedVector3Array = terrain_arrays[Mesh.ARRAY_VERTEX]
    if terrain_vertices.size() < 390000:
        push_error("Terrain mesh resolution is too low to represent the new rolling ground relief; vertices=%s" % terrain_vertices.size())
        quit(1)
        return
    if terrain_mesh.mesh.get_aabb().size.x < 479.0 or terrain_mesh.mesh.get_aabb().size.z < 479.0:
        push_error("Terrain visual mesh does not cover the expected world bounds.")
        quit(1)
        return
    for texture_path in [
        "res://assets/textures/ground/Ground037_Color.jpg",
        "res://assets/textures/ground/Ground037_NormalGL.jpg",
        "res://assets/textures/ground/Ground037_Roughness.jpg",
        "res://assets/textures/ground/Ground037_AmbientOcclusion.jpg",
        "res://assets/textures/ground/Ground106_Color.jpg",
        "res://assets/textures/ground/Ground106_NormalGL.jpg",
        "res://assets/textures/ground/Ground106_Roughness.jpg",
        "res://assets/textures/ground/Ground106_AmbientOcclusion.jpg"
    ]:
        if not ResourceLoader.exists(texture_path):
            push_error("Required ambientCG PBR ground map is missing: %s" % texture_path)
            quit(1)
            return
    var swamp_mesh := world.get_node_or_null("MurkfenSwampGround") as MeshInstance3D
    if swamp_mesh == null or not (swamp_mesh.material_override is ShaderMaterial):
        push_error("Swamp PBR ground material is missing.")
        quit(1)
        return
    var terrain_material := terrain_mesh.material_override as ShaderMaterial
    if terrain_material == null or terrain_material.shader == null or not terrain_material.shader.code.contains("cull_disabled"):
        push_error("Terrain shader must render both face orientations to avoid missing ground surfaces.")
        quit(1)
        return

    var bridge_y: float = builder.get_height(-8.0, 18.0)
    var bridge_ray := PhysicsRayQueryParameters3D.create(
        Vector3(-8.0, bridge_y + 10.0, 18.0),
        Vector3(-8.0, bridge_y - 1.0, 18.0),
        1
    )
    bridge_ray.exclude = [road_player.get_rid()]
    var bridge_hit := world.get_world_3d().direct_space_state.intersect_ray(bridge_ray)
    if bridge_hit.is_empty() or bridge_hit.collider.name != "BridgeDeckCollision_06":
        push_error("Bridge deck collision is missing; hit=%s" % (bridge_hit.collider.name if not bridge_hit.is_empty() else "nothing"))
        quit(1)
        return

    if world.get_node_or_null("OldStoneBridge/BridgeApproachRamp_NorthCollision") == null or world.get_node_or_null("OldStoneBridge/BridgeApproachRamp_SouthCollision") == null:
        push_error("Bridge approach ramps or their collision are missing.")
        quit(1)
        return
    if world.get_node_or_null("MurkfenSwampGround") == null or world.get_node_or_null("MurkfenCypressTrunks") == null or world.get_node_or_null("MurkfenReedsAndRushes") == null:
        push_error("The expanded swamp biome is missing one or more core environment layers.")
        quit(1)
        return

    var ruins_node := world.get_node_or_null("VeilwatchAncientRuins") as Node3D
    if ruins_node == null:
        push_error("Raised ancient ruins platform is missing.")
        quit(1)
        return
    var platform_y: float = ruins_node.global_position.y
    var highest_ground := -INF
    for x_step in range(25):
        for z_step in range(21):
            highest_ground = maxf(
                highest_ground,
                builder.get_height(22.0 - 9.0 + float(x_step) * 0.75, -28.0 - 7.5 + float(z_step) * 0.75)
            )
    if platform_y < highest_ground + 0.20:
        push_error("Ancient ruins platform is not sufficiently above the surrounding terrain.")
        quit(1)
        return

    var floor_ray := PhysicsRayQueryParameters3D.create(
        Vector3(27.0, platform_y + 3.0, -28.0),
        Vector3(27.0, platform_y + 0.1, -28.0),
        1
    )
    floor_ray.exclude = [road_player.get_rid()]
    var floor_hit := world.get_world_3d().direct_space_state.intersect_ray(floor_ray)
    if floor_hit.is_empty() or floor_hit.collider.name != "RaisedInnerFloorCollision":
        push_error("Raised ruins floor collision is missing; hit=%s" % (floor_hit.collider.name if not floor_hit.is_empty() else "nothing"))
        quit(1)
        return

    # Offset just beyond the capital collider radius but inside the wider
    # column shaft, so the ray crosses the shaft instead of starting inside it.
    var column_ray := PhysicsRayQueryParameters3D.create(
        Vector3(29.72, platform_y + 12.0, -28.0),
        Vector3(29.72, platform_y - 1.0, -28.0),
        1
    )
    column_ray.exclude = [road_player.get_rid()]
    var column_hit := world.get_world_3d().direct_space_state.intersect_ray(column_ray)
    if column_hit.is_empty() or column_hit.collider.name != "RuinColumnCollision_00":
        push_error("Ancient ruin column collision is missing; hit=%s" % (column_hit.collider.name if not column_hit.is_empty() else "nothing"))
        quit(1)
        return

    print("PASS: terrain mesh, ground collision, raised trail, bridge deck and ruin columns validated.")
    quit(0)