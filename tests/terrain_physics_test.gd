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

    print("PASS: terrain collision held at all spawn points and during movement.")
    quit(0)
