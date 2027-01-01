extends SceneTree

# Exercise the real main scene with the completed recordings, after timing.
func _initialize() -> void:
    call_deferred("_check")

func _snapshot(folder: String, label: String) -> void:
    for i in 5:
        await RenderingServer.frame_post_draw
    var image := root.get_texture().get_image()
    var status := image.save_png(folder.path_join(label + ".png"))
    assert(status == OK)

func _check() -> void:
    var folder := OS.get_cmdline_user_args()[-1]
    var scene = load("res://main.tscn").instantiate()
    root.add_child(scene)
    var replay = scene.get_child(0)
    assert(replay.tracked.size() == 4 and replay.duration == 600)
    await _snapshot(folder, "village")
    assert(replay.scrub.get_parent().get_parent().size.y < root.size.y / 4.0)
    replay._seek(33)
    await _snapshot(folder, "square")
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
