extends Node

func _ready() -> void:
    var args := OS.get_cmdline_user_args()
    var sensor := args.has("--sensor")
    var directory := ProjectSettings.globalize_path("res://../../outputs/village-godot/600")
    if args.size() > 0:
        directory = args[-1]
    if not FileAccess.file_exists(directory.path_join("mesh.bin")) or (
            not sensor and not FileAccess.file_exists(directory.path_join("godot.json"))):
        push_error("Run the sensor trial first. Missing village data in " + directory)
        get_tree().quit(1)
        return
    var entry = load("res://sensor.gd" if sensor else "res://viewer.gd")
    if entry == null or not entry.can_instantiate():
        get_tree().quit(1)
        return
    var village = entry.new()
    add_child(village)
    village.setup(directory)
