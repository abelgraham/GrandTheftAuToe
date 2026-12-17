extends SceneTree
## Verify the shared character geometry, including triangles invisible from the front.
const Profiles := preload("res://scripts/gfx/character_contours.gd")
var errors := 0
var triangles := 0


func _check(valid: bool, why: String) -> void:
	if not valid:
		print("FAIL ", why)
		errors += 1


func _validate(id: String, shape: ArrayMesh) -> void:
	var surface := shape.surface_get_arrays(0)
	var vertices: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = surface[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = surface[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = surface[Mesh.ARRAY_INDEX]
	_check(vertices.size() == normals.size() and uv.size() == vertices.size(), id + " attributes")
	_check(not indices.is_empty(), id + " indexed")
	for i in vertices.size():
		_check(vertices[i].is_finite() and uv[i].is_finite(), id + " valid data")
		_check(absf(normals[i].length() - 1) < .002, id + " unit normals")
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		var n := (vertices[c] - vertices[a]).cross(vertices[b] - vertices[a])
		_check(n.length() > 1e-8 and n.dot(normals[a] + normals[b] + normals[c]) > 0, id + " winding")
		triangles += 1


func _initialize() -> void:
	for id in Profiles.SHAPES:
		var m := Profiles.shape(id)
		_check(m == Profiles.shape(id), id + " mesh should be reused")
		_validate(id, m)
	for id in ["tee", "pocket", "vneck", "apron", "zip"]:
		var m := Profiles.panel(id)
		_validate(id, m)
		for normal in m.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]:
			_check(normal.z < 0, id + " panel faces out")
	_validate("stripe", Profiles.layer(.41, .47))
	for key in CharacterBuilder.TILES:
		var tex: Texture2D = CharacterBuilder.TILES[key]
		_check(tex.get_width() <= 128 and tex.get_image().has_mipmaps(), key + " filtered texture")
	var oz := CharacterBuilder.build_oz()
	var jaw: Node3D = oz.get_meta("parts")["mouth"]
	_check(jaw.scale.is_equal_approx(Vector3.ONE), "speech expects unit mouth scale")
	oz.free()
	var aaron := CharacterBuilder.build_aaron()
	var parts: Dictionary = aaron.get_meta("parts")
	for weight in [0.0, .5, 1.0]:
		CharacterBuilder.apply_weight(aaron, weight)
		for side in ["L", "R"]:
			var shoulder: Node3D = parts["arm" + side]
			var basis: Basis = parts.torso.basis * shoulder.basis
			_check(basis.get_scale().is_equal_approx(Vector3.ONE), "weight preserves sleeve width")
	aaron.free()
	print("Checked ", triangles, " shared triangles and ", CharacterBuilder.TILES.size(), " materials, failures ", errors)
	quit(1 if errors else 0)

