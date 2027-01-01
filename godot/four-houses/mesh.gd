extends RefCounted

# Same non-indexed triangles and sRGB values as RGBDCamera.load_mesh.
# UV.x holds only a lossless palette index. Faces with the same RGB
# always have the same code, irrespective of object/position.
static func build(path: String, palette: Array = []) -> ArrayMesh:
    var rows := FileAccess.get_file_as_bytes(path).to_float32_array()
    assert(rows.size() > 0 and rows.size() % 10 == 0)
    var vertices := PackedVector3Array()
    var colors := PackedColorArray()
    var codes := PackedVector2Array()
    var by_rgb := {}
    var linear: Array[Color] = [Color.BLACK]
    palette.clear()
    palette.append(0) # clear pixel
    for i in range(0, rows.size(), 10):
        var rgb := int(rows[i+9])
        if not by_rgb.has(rgb):
            by_rgb[rgb] = palette.size()
            palette.append(rgb)
            linear.append(Color.hex((rgb << 8) | 255).srgb_to_linear())
        var code: int = by_rgb[rgb]
        for j in [i, i+3, i+6]:
            vertices.append(Vector3(rows[j], rows[j+1], -rows[j+2]))
            colors.append(linear[code])
            codes.append(Vector2(code / 255.0, 0.0))
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = vertices
    arrays[Mesh.ARRAY_COLOR] = colors
    arrays[Mesh.ARRAY_TEX_UV] = codes
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    return mesh
