extends SceneTree

# Exercise the real main scene with the completed recordings, after timing.
func _initialize() -> void:
    call_deferred("_check")

func _snapshot(folder: String, label: String) -> void:
    if DisplayServer.get_name() == "headless":
        await process_frame
        return
    for i in 5:
        await RenderingServer.frame_post_draw
    var image := root.get_texture().get_image()
    var status := image.save_png(folder.path_join(label + ".png"))
    assert(status == OK)

func _check_lighting(replay, folder: String) -> void:
    assert(replay.light_menu.selected == 1 and replay.sun.visible)
    assert(replay.fire_lights.size() == replay.lighting.lights.size())
    var torches := 0
    for i in replay.fire_lights.size():
        var lamp: Dictionary = replay.lighting.lights[i]
        var light: OmniLight3D = replay.fire_lights[i]
        assert(light.position.is_equal_approx(Vector3(lamp.x, lamp.y, -lamp.z)))
        assert(is_equal_approx(light.omni_range, lamp.radius))
        if lamp.kind == "torch":
            torches += 1
            assert(light.get_child_count() == 1)
    assert(torches > 0 and torches + 1 == replay.fire_lights.size())
    var press := InputEventKey.new()
    press.keycode = KEY_L
    press.pressed = true
    for menu_index in [2, 3, 4, 0, 1]:
        replay._unhandled_input(press)
        assert(replay.light_menu.selected == menu_index)
        assert(replay.clock == 33 and not replay.playing and replay.focus == 0)
        var phase: Dictionary = replay.lighting.phases[replay.LIGHT_PHASES[menu_index]]
        assert(replay.sun.visible == (phase.sun > 0))
        assert(is_equal_approx(replay.sun.light_energy, phase.sun))
        assert(is_equal_approx(replay.camera.environment.ambient_light_energy, phase.ambient))
        assert(replay.village_surface.get_shader_parameter("fire_lit") == (menu_index != 4))
        for light in replay.fire_lights:
            assert(light.is_visible_in_tree() == (menu_index != 4))
            if menu_index in [0, 2, 3]:
                assert(light.light_energy > 0)
        if menu_index != 1:
            await _snapshot(folder, ["morning", "square", "evening", "night", "unlit"][menu_index])
    replay.light_menu.item_selected.emit(3)
    assert(not replay.sun.visible and replay.fire_lights[0].visible)
    replay.light_menu.item_selected.emit(1)
    assert(replay.sun.visible and replay.clock == 33)
    print("Lighting checked, torches ", torches)

func _check() -> void:
    var folder := OS.get_cmdline_user_args()[-1]
    var scene = load("res://main.tscn").instantiate()
    root.add_child(scene)
    var replay = scene.get_child(0)
    assert(replay.tracked.size() == 4 and replay.duration == 600)
    await _snapshot(folder, "village")
    # In headless mode the OS window has no usable physical dimensions.
    assert(replay.scrub.get_parent().get_parent().size.y < root.get_visible_rect().size.y / 4.0)
    replay._seek(33)
    await _snapshot(folder, "square")
    await _check_lighting(replay, folder)
    for key in ["godot", "gpu"]:
        assert(replay.recording == key)
        if replay.difference.is_inside_tree():
            replay.difference.pressed.emit()
            assert(replay.focus > 0)
            var t := int(replay.clock)
            var i := int(replay.focus)-1
            assert(replay.recordings.gpu.trial[t].actions[i] != replay.recordings.godot.trial[t].actions[i])
            await _snapshot(folder, "difference-" + key)
        var pickup := -1
        for i in replay.receipts.size():
            if replay.receipts[i][2] == 0:
                pickup = i
                break
        if pickup >= 0:
            var event = replay.receipts[pickup]
            replay.events.item_selected.emit(pickup + 1)
            assert(replay.focus == event[1]+1 and is_equal_approx(replay.clock, event[0]-.35))
            await _snapshot(folder, "pickup-" + key)
        replay._seek(replay.duration)
        replay._pose()
        for i in 4:
            var expected = replay.trial.resolved[-1].paths[i][-1]
            var actual = replay.tracked[i].position
            assert(Vector2(actual.x, -actual.z).distance_to(Vector2(expected[0], expected[1])) < .0001)
        print(key, " ", replay.counts.text)
        replay.source.pressed.emit()
        assert(replay.clock == replay.duration)
    replay._toggle()
    assert(replay.playing and replay.clock == 0)
    replay._seek(0)
    replay._pose()
    assert(not replay.playing)
    print("Viewer checked")
    quit()
