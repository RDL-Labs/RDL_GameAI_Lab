extends Node3D

# One local LW process, one batch of independent eye panels per observation.
# Cameras share this World3D. Only the sensor pass uses packed unlit colors.
const VillageMesh = preload("res://mesh.gd")
const MAX_PANELS := 8
const POSE_BYTES := 16 # x, z, yaw degrees, width as Float32
const SENSOR_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
uniform float far_lw;
void fragment() {
    // Depth in the camera frame, not ray length. Square root allocates
    // more of the 16-bit range to the nearby edges of doors and trunks.
    float d = round(65535.0 * sqrt(clamp(-VERTEX.z / far_lw, 0.0, 1.0)));
    vec3 packed = vec3(UV.x, floor(d / 256.0) / 255.0, mod(d, 256.0) / 255.0);
    ALBEDO = mix(pow((packed + 0.055) / 1.055, vec3(2.4)), packed / 12.92,
                 lessThanEqual(packed, vec3(0.04045)));
}
"""
var server := TCPServer.new()
var peer: StreamPeerTCP
var panels: Array[SubViewport] = []
var cameras: Array[Camera3D] = []
var lens: Dictionary
var batches := 0
var geometry := MeshInstance3D.new()
var standard_canopy: ArrayMesh
const USE_STANDARD_CANOPY := -1 # one-shot replay command between camera batches

func fail(reason: String) -> void:
    push_error(reason)
    get_tree().quit(1)

func setup(folder: String) -> void:
    lens = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("lens.json")))
    var palette := []
    geometry.mesh = VillageMesh.build(folder.path_join("mesh.bin"), palette)
    if palette.size() > 256:
        fail("Unsupported village palette")
        return
    var surface := ShaderMaterial.new()
    surface.shader = Shader.new()
    surface.shader.code = SENSOR_SHADER
    surface.set_shader_parameter("far_lw", lens.far)
    geometry.material_override = surface
    geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(geometry)
    for i in MAX_PANELS:
        var panel := SubViewport.new()
        panel.world_3d = get_world_3d()
        panel.render_target_update_mode = SubViewport.UPDATE_DISABLED
        panel.disable_3d = false
        add_child(panel)
        var eye := Camera3D.new()
        eye.keep_aspect = Camera3D.KEEP_WIDTH
        eye.set_perspective(lens.hfov, lens.near, lens.far)
        panel.add_child(eye)
        eye.current = true
        panels.append(panel)
        cameras.append(eye)
    if server.listen(0, "127.0.0.1") != OK:
        fail("Loopback bind failed")
        return
    var info := {"port":server.get_local_port(), "palette":palette,
        "mesh_sha":FileAccess.get_sha256(folder.path_join("mesh.bin")),
        "engine":Engine.get_version_info().string, "device":RenderingServer.get_video_adapter_name()}
    var standard_path := folder.path_join("standard.bin")
    if FileAccess.file_exists(standard_path):
        var next_palette := []
        standard_canopy = VillageMesh.build(standard_path, next_palette)
        if next_palette != palette:
            fail("Canopy replay requires the same ordered palette")
            return
        info["standard_sha"] = FileAccess.get_sha256(standard_path)
    var endpoint := FileAccess.open(folder.path_join("endpoint.json"), FileAccess.WRITE)
    endpoint.store_string(JSON.stringify(info))
    endpoint.close()
    print("Sensor ready ", info.engine, " ", info.device)

func _process(_delta: float) -> void:
    if not peer:
        if not server.is_connection_available():
            OS.delay_msec(5)
            return
        peer = server.take_connection()
        peer.set_no_delay(true)
        server.stop()
    peer.poll()
    if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
        fail("LW disconnected")
        return
    if peer.get_available_bytes() < 4:
        OS.delay_usec(200)
        return
    var n := peer.get_32()
    if n == USE_STANDARD_CANOPY and standard_canopy != null:
        geometry.mesh = standard_canopy
        standard_canopy = null
        peer.put_32(USE_STANDARD_CANOPY)
        print("Standard canopy after ", batches, " batches")
        return
    if n == 0:
        print("Completed ", batches, " batches")
        get_tree().quit()
        return
    if n < 0 or n > MAX_PANELS:
        fail("Invalid panel count")
        return
    var packet := peer.get_data(n * POSE_BYTES)
    if packet[0] != OK:
        fail("Missing camera poses")
        return
    var poses: PackedFloat32Array = packet[1].to_float32_array()
    for i in n:
        var w := int(poses[4*i+3])
        if not lens.widths.has(float(w)):
            fail("Unknown eye resolution")
            return
        panels[i].size = Vector2i(w, w >> 1)
        cameras[i].position = Vector3(poses[4*i], lens.eye, -poses[4*i+1])
        cameras[i].rotation_degrees = Vector3(-lens.down, -poses[4*i+2], 0)
        # force_draw runs inside this frame, before the usual transform flush.
        cameras[i].force_update_transform()
        panels[i].render_target_update_mode = SubViewport.UPDATE_ONCE
    RenderingServer.force_draw(false)
    var reply := PackedByteArray()
    for i in n:
        var image := panels[i].get_texture().get_image()
        if image.get_format() == Image.FORMAT_RGB8:
            image.convert(Image.FORMAT_RGBA8)
        if image.get_size() != panels[i].size or image.get_format() != Image.FORMAT_RGBA8:
            fail("Invalid camera readback %s format %d" % [image.get_size(), image.get_format()])
            return
        reply.append_array(image.get_data())
    batches += 1
    if peer.put_data(reply) != OK:
        fail("LW readback failed")
