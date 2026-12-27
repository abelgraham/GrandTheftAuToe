class_name UbcBody
extends RefCounted
## Dressed, skinned humanoid built from the CC0 Quaternius Universal Base Characters. Clothing is real geometry
## modelled by tools/blender/build_clothes.py (assets/characters/clothed/<sex>_<build>.glb): garments on the same
## skeleton, with only the visible skin kept underneath. If those files are missing, the old fallback rebuilds the
## body mesh with per-vertex clothing regions and a shader paints shirt / trousers / shoes over the skin texture.

const DIR := "res://assets/characters/ubc/"
static var _scenes := {}
static var _body_at := {}   # sex -> index of the body among the skeleton's meshes
static var _meshes := {}
static var _mats := {}
static var _shader: Shader

const SHADER := """
shader_type spatial;
render_mode cull_back, vertex_lighting, specular_disabled;   // PS2: light per vertex, matte
uniform sampler2D skin_tex : source_color, filter_linear_mipmap;
uniform vec3 skin_tint : source_color = vec3(1.0);
uniform vec3 shirt : source_color;
uniform vec3 check : source_color;
uniform float plaid = 0.0;
uniform vec3 pants : source_color;
uniform vec3 shoes : source_color;
uniform float stubble = 0.0;
void fragment() {
	vec3 c = texture(skin_tex, UV).rgb * skin_tint;
	float rough = 0.7;
	if (stubble > 0.0 && COLOR.r + COLOR.g + COLOR.b < 0.2)
		c = mix(c, c * vec3(0.66, 0.66, 0.72), stubble * smoothstep(1.535, 1.56, UV2.y) * (1.0 - smoothstep(1.605, 1.63, UV2.y)));
	float weave = 0.93 + 0.07 * fract(sin(dot(floor(UV2 * 260.0), vec2(12.9, 78.2))) * 43758.5);
	bool shirt_on = COLOR.r > 0.5;
	bool pants_on = COLOR.g > 0.5;
	bool shoes_on = COLOR.b > 0.5;
	if (COLOR.a < 0.45 && COLOR.r + COLOR.g > 0.2 && UV2.y > 0.3) { shirt_on = UV2.y > 1.01; pants_on = !shirt_on; }
	if (COLOR.g + COLOR.b > 0.3 && UV2.y < 0.6) { pants_on = UV2.y >= 0.14; shoes_on = !pants_on; shirt_on = false; }
	if (shirt_on) {
		c = shirt;
		if (plaid > 0.5) {
			vec2 q = fract(UV2 * 19.0);
			float a = step(0.5, q.x);
			float b = step(0.5, q.y);
			c = mix(shirt, check, (a + b) * 0.5);
			float line = step(0.9, fract(UV2.x * 19.0 + 0.25)) + step(0.9, fract(UV2.y * 19.0 + 0.25));
			c = mix(c, vec3(0.78, 0.77, 0.74), min(line, 1.0) * 0.45);
		}
		if (plaid > 0.5 && COLOR.a < 0.45 && abs(UV2.x) < 0.075 && UV2.y < 1.5) {
			if (abs(UV2.x - 0.02) < 0.006) c *= 0.45;
			if (length(vec2(UV2.x - 0.033, fract(UV2.y * 9.0) / 9.0 - 0.05)) < 0.008) c = vec3(0.6, 0.58, 0.54);
		}
		c *= weave; rough = 0.95;
	}
	if (pants_on) {
		c = pants * weave * (0.95 + 0.05 * sin(UV2.x * 900.0)); rough = 0.92;
		if (COLOR.a < 0.45 && UV2.y > 0.975 && UV2.y < 1.01) c = vec3(0.07, 0.045, 0.03);
	}
	if (shoes_on) { c = UV2.y < 0.028 ? shoes * 0.4 : shoes; rough = 0.55; }
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = 0.25;
}
"""


static func apply(root: Node3D, parts: Dictionary, female: bool, spec: Dictionary, build := "average", heavyset := false) -> Skeleton3D:
	var sex := "Female" if female else "Male"
	var path := DIR + "Superhero_%s_FullBody.gltf" % sex
	if not _scenes.has(sex):
		_scenes[sex] = load(path) if ResourceLoader.exists(path) else null
	if _scenes[sex] == null:
		return null
	var inst: Node3D = (_scenes[sex] as PackedScene).instantiate()
	var skels := inst.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		inst.free()
		return null
	var skel: Skeleton3D = skels[0]
	var body: MeshInstance3D = null
	var meshes := skel.find_children("*", "MeshInstance3D", true, false)
	if not _body_at.has(sex):   # get_faces() copies the whole mesh: find the body once per sex
		var most := -1
		for i in meshes.size():
			var faces: int = (meshes[i] as MeshInstance3D).mesh.get_faces().size()
			if faces > most:
				most = faces
				_body_at[sex] = i
	body = meshes[_body_at[sex]]
	var clothed := _clothed_parts(sex, heavyset or build == "heavy")
	if clothed.is_empty():
		var key := sex + ("_heavyset" if heavyset else "")
		if not _meshes.has(key):
			_meshes[key] = _dress_mesh(body, skel, heavyset)
		body.mesh = _meshes[key]
		body.material_override = _material(sex, spec)
	else:
		body.get_parent().remove_child(body)
		body.free()
	inst.rotation.y = PI
	var wide: float = {"thin": 0.95, "average": 1.0, "athletic": 1.02, "heavy": 1.08}.get(build, 1.0)
	if not clothed.is_empty() and build == "heavy":
		wide = 1.02   # the heavy mesh already carries the weight
	var brow: Color = (spec.get("hair", {}) as Dictionary).get("color", Color(0.2, 0.13, 0.08))
	for m in skel.find_children("*", "MeshInstance3D", true, false):
		if String(m.name).begins_with("Eyebrow"):
			var bm := (m as MeshInstance3D).mesh.surface_get_material(0).duplicate() as BaseMaterial3D
			bm.albedo_color = brow.lerp(Color(0.45, 0.3, 0.22), 0.45)
			bm.albedo_texture = null
			(m as MeshInstance3D).material_override = bm
	inst.scale = Vector3(wide, 1.0, wide * 1.02)
	inst.name = "Body"
	root.add_child(inst)
	if clothed.is_empty():
		add_shoes(skel, (spec.get("shoes", {}) as Dictionary).get("color", Color(0.14, 0.11, 0.09)))
	else:
		skel.set_meta("clothed", [sex, heavyset or build == "heavy"])
		var top: Dictionary = spec.get("top", {})
		var bottom: Dictionary = spec.get("bottom", {})
		var shoe: Dictionary = spec.get("shoes", {})
		var kind := String(top.get("kind", "tee"))
		var wear: Array = OUTFITS.get(kind, OUTFITS["tee"]).duplicate()
		wear.append_array(["workpants" if bottom.get("kind", "jeans") != "jeans" else "jeans", "jeans_trim",
			"boots" if shoe.get("kind", "boots") == "boots" else "sneakers", "skin_short" if kind == "tee" else "skin_long"])
		for piece in wear:
			wear_piece(skel, String(piece), spec)
	return skel


const CLOTHED := "res://assets/characters/clothed/"
const OUTFITS := {"tee": ["tee", "tee_trim"], "flannel": ["flannel", "flannel_trim", "flannel_cuffs"],
	"coat": ["flannel", "flannel_trim", "flannel_cuffs"], "sweater": ["flannel", "flannel_cuffs"],
	"hoodie": ["hoodie", "hoodie_trim", "hoodie_hood"], "puffer": ["puffer", "puffer_trim"],
	"parka": ["puffer", "puffer_trim", "parka_extra"]}

static var _clothes := {}      # "male_heavy" -> {piece name: [mesh, skin]}
static var _skins := {}        # "male_heavy/piece" -> Skin bound to the body's own rest pose
static var _cloth_shader: Shader
static var _skin_shader: Shader

const CLOTH_SHADER := """
shader_type spatial;
render_mode cull_disabled, vertex_lighting, specular_disabled;
uniform vec3 color : source_color;
uniform vec3 color2 : source_color;
uniform int pattern = 0;   // 0 plain cloth, 1 plaid, 2 denim, 3 paisley, 4 rib knit, 5 smooth (leather, metal)
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec3 c = color;
	float grain = hash(floor(UV * 240.0));
	if (pattern == 1) {
		vec2 q = fract(UV / 0.085);
		float a = step(0.5, q.x);
		float b = step(0.5, q.y);
		c = mix(color, color2, (a + b) * 0.5);
		vec2 l = step(abs(q - 0.25), vec2(0.022));
		c = mix(c, vec3(0.8, 0.8, 0.77), min(l.x + l.y, 1.0) * 0.6);
		c *= 0.92 + 0.1 * grain;
	} else if (pattern == 2) {
		c *= 0.86 + 0.2 * grain;
	} else if (pattern == 3) {
		vec2 cell = floor(UV / 0.026);
		vec2 q = fract(UV / 0.026) - 0.5 - 0.3 * (vec2(hash(cell), hash(cell + 7.0)) - 0.5);
		float d = length(q * vec2(1.0, 1.4) + vec2(q.y * q.y, 0.0));
		if (abs(d - 0.26) < 0.05 || length(q) < 0.08 || hash(floor(UV * 130.0)) > 0.94) c = color2;
	} else if (pattern == 4) {
		c *= 0.82 + 0.18 * step(0.4, fract(UV.x * 130.0));
	} else if (pattern == 0) {
		c *= 0.93 + 0.1 * grain;
	}
	ALBEDO = FRONT_FACING ? c : c * 0.45;
}
"""

const SKIN_SHADER := """
shader_type spatial;
render_mode cull_back, vertex_lighting, specular_disabled;
uniform sampler2D skin_tex : source_color, filter_linear_mipmap;
uniform vec3 skin_tint : source_color = vec3(1.0);
uniform float stubble = 0.0;
void fragment() {
	vec3 c = texture(skin_tex, UV).rgb * skin_tint;
	float dots = step(0.55, fract(sin(dot(floor(UV * 700.0), vec2(12.9, 78.2))) * 43758.5));
	ALBEDO = mix(c, c * vec3(0.55, 0.57, 0.62), stubble * UV2.x * (0.45 + 0.4 * dots));
}
"""


static func _clothed_parts(sex: String, heavy: bool) -> Dictionary:
	var key := "%s_%s" % [sex.to_lower(), "heavy" if heavy else "average"]
	if not _clothes.has(key):
		var found := {}
		var path := CLOTHED + key + ".glb"
		if ResourceLoader.exists(path):
			var scene: Node = (load(path) as PackedScene).instantiate()
			for n in scene.find_children("*", "MeshInstance3D", true, false):
				var mi := n as MeshInstance3D
				found[String(mi.name)] = [mi.mesh, mi.skin]
			scene.free()
		_clothes[key] = found
	return _clothes[key]


## Adds one modelled garment to a clothed skeleton (see skel meta "clothed"); no-op on the painted fallback.
static func wear_piece(skel: Skeleton3D, piece: String, spec: Dictionary) -> void:
	if not skel.has_meta("clothed"):
		return
	var who: Array = skel.get_meta("clothed")
	var parts := _clothed_parts(who[0], who[1])
	if not parts.has(piece):
		return
	var mesh: Mesh = parts[piece][0]
	var key := "%s/%s/%s" % [who[0], who[1], piece]
	if not _skins.has(key):
		# bind against the body skeleton's own rest, whatever orientations the export gave its joints
		var skin: Skin = (parts[piece][1] as Skin).duplicate()
		for i in skin.get_bind_count():
			var bi := skel.find_bone(skin.get_bind_name(i))
			if bi >= 0:
				skin.set_bind_pose(i, skel.get_bone_global_rest(bi).affine_inverse())
		_skins[key] = skin
	var mi := MeshInstance3D.new()
	mi.name = piece
	mi.mesh = mesh
	mi.skin = _skins[key]
	for s in mesh.get_surface_count():
		var m := mesh.surface_get_material(s)
		mi.set_surface_override_material(s, _piece_material(m.resource_name if m else "", who[0], spec))
	skel.add_child(mi)
	mi.skeleton = NodePath("..")


static func _piece_material(part: String, sex: String, spec: Dictionary) -> Material:
	if part == "skin":
		var tint := _tint(spec)
		var stubble := float(spec.get("stubble", float((spec.get("face", {}) as Dictionary).get("stubble", 0.0)) * 0.6))
		var sk := "skin|%s|%s|%s" % [sex, tint, stubble]
		if not _mats.has(sk):
			if _skin_shader == null:
				_skin_shader = Shader.new()
				_skin_shader.code = SKIN_SHADER
			var sm := ShaderMaterial.new()
			sm.shader = _skin_shader
			sm.set_shader_parameter("skin_tex", load(DIR + ("T_Superhero_Female_Light_BaseColor.png" if sex == "Female" else "T_Superhero_Male_Ligh.png")))
			sm.set_shader_parameter("skin_tint", tint)
			sm.set_shader_parameter("stubble", stubble)
			_mats[sk] = sm
		return _mats[sk]
	var top: Dictionary = spec.get("top", {})
	var bottom: Dictionary = spec.get("bottom", {})
	var shoe: Dictionary = spec.get("shoes", {})
	var c: Color = top.get("color", Color(0.25, 0.3, 0.4))
	var c2: Color = top.get("color2", c.lightened(0.3))
	var cloth := 1 if top.get("pattern", "") == "plaid" else (4 if top.get("kind", "") == "sweater" else 0)
	var pattern := 5
	var color := c
	match part:
		"cloth_top":
			pattern = cloth
		"pocket":
			pattern = cloth
			color = c.darkened(0.12)
			c2 = c2.darkened(0.12)
		"trim":
			pattern = 1 if cloth == 1 else 4
			color = c.lightened(0.07) if cloth == 1 else c.darkened(0.15)
			c2 = c2.lightened(0.07) if cloth == 1 else c2.darkened(0.15)
		"under":
			pattern = 0
			color = top.get("under", Color(0.8, 0.8, 0.77) if c.v < 0.6 else Color(0.14, 0.14, 0.16))
		"button":
			color = Color(0.45, 0.44, 0.41) if c.v < 0.3 else c.darkened(0.55)
		"cloth_bottom":
			color = bottom.get("color", Color(0.12, 0.16, 0.26))
			pattern = 2 if bottom.get("kind", "jeans") == "jeans" else 0
		"belt":
			color = Color(0.09, 0.06, 0.04)
		"shoe":
			color = shoe.get("color", Color(0.14, 0.11, 0.09))
		"sole":
			color = shoe.get("sole", (shoe.get("color", Color(0.14, 0.11, 0.09)) as Color).darkened(0.5))
		"silver":
			color = Color(0.82, 0.84, 0.88)
		"ink", "frame":
			color = Color(0.09, 0.09, 0.11)
		"bandana":
			color = Color(0.035, 0.035, 0.045)
			c2 = Color(0.7, 0.7, 0.72)
			pattern = 3
		"beanie":
			color = spec.get("hat_color", Color(0.05, 0.05, 0.06))
			pattern = 4
		"hair":
			color = (spec.get("hair", {}) as Dictionary).get("color", Color(0.15, 0.1, 0.07))
		"fur":
			color = Color(0.55, 0.45, 0.33)
			pattern = 0
	var mk := "cloth|%s|%s|%d" % [color, c2, pattern]
	if not _mats.has(mk):
		if _cloth_shader == null:
			_cloth_shader = Shader.new()
			_cloth_shader.code = CLOTH_SHADER
		var m := ShaderMaterial.new()
		m.shader = _cloth_shader
		m.set_shader_parameter("color", color)
		m.set_shader_parameter("color2", c2)
		m.set_shader_parameter("pattern", pattern)
		_mats[mk] = m
	return _mats[mk]


static func _tint(spec: Dictionary) -> Color:
	var skin: Color = spec.get("skin", Color(0.85, 0.66, 0.54))
	var base := Color(0.82, 0.62, 0.5)
	return Color(minf(skin.r / base.r, 1.1), minf(skin.g / base.g, 1.1), minf(skin.b / base.b, 1.1))


static func _dress_mesh(body: MeshInstance3D, skel: Skeleton3D, heavyset := false) -> ArrayMesh:
	var src := body.mesh
	var skin := body.skin
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var a := src.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / v.size()
		var col := PackedColorArray()
		var uv2 := PackedVector2Array()
		col.resize(v.size())
		uv2.resize(v.size())
		for i in v.size():
			var reg := Color(0, 0, 0, 1)
			for k in per:
				var w := weights[i * per + k]
				if w <= 0.0:
					continue
				var bind := bones[i * per + k]
				var nm := String(skin.get_bind_name(bind))
				if nm == "":
					nm = skel.get_bone_name(skin.get_bind_bone(bind))
				if nm.begins_with("spine") or nm.begins_with("clavicle") or nm.begins_with("upperarm") or nm.begins_with("lowerarm"):
					reg.r += w
				elif nm == "pelvis" or nm.begins_with("thigh") or nm.begins_with("calf"):
					reg.g += w
				elif nm.begins_with("foot") or nm.begins_with("ball"):
					reg.b += w
			col[i] = reg
			col[i].a = 0.0
			for k in per:
				var b2 := bones[i * per + k]
				var nm2 := _bind_name(skin, skel, b2)
				if nm2.begins_with("upperarm") or nm2.begins_with("lowerarm"):
					col[i].a += weights[i * per + k]
			uv2[i] = Vector2(v[i].x + v[i].z * 0.18, v[i].y)
			var push := (0.022 if reg.r > 0.5 else 0.0) + (0.016 if reg.g > 0.5 else 0.0) + (0.014 if reg.b > 0.5 else 0.0)
			v[i] += n[i] * push
		_shape(v, bones, weights, per, skin, skel)
		_smooth(v, n, col, a[Mesh.ARRAY_INDEX])
		if heavyset:
			_fill_out(v, col)
		for c in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]:
			a[c] = null
		for i in v.size():
			uv2[i] = Vector2(v[i].x + v[i].z * 0.08, v[i].y)   # cloth coordinates follow the smoothed surface
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_COLOR] = col
		a[Mesh.ARRAY_TEX_UV2] = uv2
		var flags := Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, flags)
	return out


## Cloth does not follow every muscle: welded Laplacian smoothing of the dressed areas (hardest on the shoes, to
## swallow the toes), then fresh normals there. Seam duplicates move together so the surface cannot split.
static func _smooth(v: PackedVector3Array, n: PackedVector3Array, col: PackedColorArray, idx: PackedInt32Array) -> void:
	var id := {}
	var of := PackedInt32Array()
	of.resize(v.size())
	var pos: Array[Vector3] = []
	var dressed: Array[int] = []   ## passes wanted per welded vertex
	for i in v.size():
		var key := Vector3i((v[i] * 2000.0).round())
		if not id.has(key):
			id[key] = pos.size()
			pos.append(v[i])
			var c := col[i]
			dressed.append(30 if c.b > 0.5 else (12 if c.r > 0.5 or c.g > 0.5 else 0))
		of[i] = id[key]
	var near: Array = []
	near.resize(pos.size())
	for i in pos.size():
		near[i] = {}
	for t in range(0, idx.size(), 3):
		for e in 3:
			var x := of[idx[t + e]]
			var y := of[idx[t + (e + 1) % 3]]
			if x != y:
				near[x][y] = true
				near[y][x] = true
	for it in 30:
		var next := pos.duplicate()
		for i in pos.size():
			if it >= dressed[i] or near[i].is_empty():
				continue
			var mean := Vector3.ZERO
			for j in near[i]:
				mean += pos[j]
			next[i] = pos[i].lerp(mean / near[i].size(), 0.55)
		pos = next
	var nrm: Array[Vector3] = []
	nrm.resize(pos.size())
	nrm.fill(Vector3.ZERO)
	for t in range(0, idx.size(), 3):
		var a := of[idx[t]]
		var b := of[idx[t + 1]]
		var c := of[idx[t + 2]]
		var face := (pos[c] - pos[a]).cross(pos[b] - pos[a])
		nrm[a] += face
		nrm[b] += face
		nrm[c] += face
	for i in v.size():
		var w := of[i]
		if dressed[w] > 0:
			# smoothing shrinks: give the cloth and leather a little volume back
			n[i] = nrm[w].normalized()
			v[i] = pos[w] + n[i] * (0.012 if dressed[w] > 20 else 0.011)


## A solid, middle-aged build: a soft belly, a thicker neck and a fuller, rounder face (glTF space faces +Z).
static func _fill_out(v: PackedVector3Array, col: PackedColorArray) -> void:
	for i in v.size():
		var p := v[i]
		var dressed := col[i].r + col[i].g
		if dressed > 0.5 and col[i].a < 0.3 and p.y > 0.9 and p.y < 1.45:
			var belly := exp(-pow((p.y - 1.1) / 0.14, 2.0))
			p.z += 0.055 * belly * clampf(p.z / 0.08 + 0.3, 0.0, 1.0)
			p.x *= 1.0 + 0.09 * belly
		elif dressed < 0.3 and p.y > 1.5 and absf(p.x) < 0.14:
			var cheek := exp(-pow((p.y - 1.62) / 0.075, 2.0))
			var jaw := exp(-pow((p.y - 1.575) / 0.04, 2.0))   # soft, wide jaw rather than a chiselled one
			p.x *= 1.0 + 0.11 * cheek + 0.09 * jaw
			p.z *= 1.0 + 0.03 * cheek
			if p.z > 0.06:
				p.y += 0.008 * jaw
		v[i] = p


static func _bind_name(skin: Skin, skel: Skeleton3D, bind: int) -> String:
	var nm := String(skin.get_bind_name(bind))
	return nm if nm != "" else skel.get_bone_name(skin.get_bind_bone(bind))


## Turns the superhero base into an ordinary person in clothes: thinner arms, shoulders and legs, and bare feet
## rounded off into shoes (slices along each foot become half ellipses with a flat sole).
static func _shape(v: PackedVector3Array, bones: PackedInt32Array, weights: PackedFloat32Array, per: int, skin: Skin, skel: Skeleton3D) -> void:
	var limbs := {"upperarm": ["lowerarm", 0.12], "lowerarm": ["hand", 0.0], "thigh": ["calf", -0.1], "calf": ["foot", -0.3]}
	for i in v.size():
		var p := v[i]
		var moved := Vector3.ZERO
		var foot_w := 0.0
		for k in per:
			var w := weights[i * per + k]
			if w <= 0.0:
				continue
			var nm := _bind_name(skin, skel, bones[i * per + k])
			if nm.begins_with("foot") or nm.begins_with("ball"):
				foot_w += w
			var stem := nm.get_slice("_", 0)
			if limbs.has(stem):
				var a := skel.get_bone_global_rest(skel.find_bone(nm)).origin
				var b := skel.get_bone_global_rest(skel.find_bone(String(limbs[stem][0]) + nm.right(2))).origin
				var q := Geometry3D.get_closest_point_to_segment(p, a, b)
				moved += (q - p) * w * float(limbs[stem][1])
		v[i] = p + moved
		if foot_w > 0.5 and p.y < 0.11:
			# the bare foot shrinks into the heel so the shoe mesh can enclose it
			v[i] = v[i].lerp(Vector3(signf(p.x) * 0.1, 0.07, -0.02), 0.72)


## A lofted boot: rounded toe, raised ankle and a darker sole, carried by each foot bone.
static func _shoe_mesh(color: Color) -> ArrayMesh:
	# [z (toe is +), half width, height]
	var rings := [[-0.105, 0.03, 0.07], [-0.085, 0.054, 0.125], [-0.04, 0.062, 0.14], [0.02, 0.06, 0.1],
		[0.08, 0.064, 0.072], [0.135, 0.058, 0.058], [0.165, 0.035, 0.038]]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEG := 10
	var at := func(r: int, k: int) -> Array:
		var a := TAU * k / SEG
		var c := cos(a)
		var sn := sin(a)
		var y: float = sn * float(rings[r][2]) if sn > 0.0 else 0.0
		var x: float = c * rings[r][1]
		var col := color * 0.45 if y < 0.018 else color
		col.a = 1.0
		return [Vector3(x, y, rings[r][0]), col]
	var quad := func(p: Array, q: Array, r2: Array, t: Array) -> void:
		for vtx in [p, q, r2, p, r2, t]:
			st.set_color(vtx[1])
			st.add_vertex(vtx[0])
	for r in rings.size() - 1:
		for k in SEG:
			quad.call(at.call(r, k), at.call(r + 1, k), at.call(r + 1, k + 1), at.call(r, k + 1))
	for end in [0, rings.size() - 1]:
		var centre := [Vector3(0, rings[end][2] * 0.4, rings[end][0]), color]
		for k in SEG:
			var a1: Array = at.call(end, k)
			var a2: Array = at.call(end, k + 1)
			for vtx in ([centre, a1, a2] if end == 0 else [centre, a2, a1]):
				st.set_color(vtx[1])
				st.add_vertex(vtx[0])
	st.index()
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.6
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	return st.commit()


static func add_shoes(skel: Skeleton3D, color: Color) -> void:
	for side in ["_r", "_l"]:
		var bi := skel.find_bone("foot" + side)
		if bi < 0:
			continue
		var ba := BoneAttachment3D.new()
		ba.name = "Shoe" + side
		ba.bone_name = "foot" + side
		skel.add_child(ba)
		var mi := MeshInstance3D.new()
		mi.mesh = _shoe_mesh(color)
		var rest := skel.get_bone_global_rest(bi)
		mi.transform = rest.affine_inverse() * Transform3D(Basis(), Vector3(rest.origin.x, 0.0, rest.origin.z + 0.01))
		ba.add_child(mi)


## `flat` swaps in the version pressed under a hat line (built by tools/blender/build_headwear.py).
static func add_hair(skel: Skeleton3D, female: bool, color: Color, style: String, seed_value: int, flat := false) -> void:
	if style == "bald":
		return
	var names: Array = ["Hair_Long", "Hair_Buns"] if female else ["Hair_SimpleParted", "Hair_Buzzed"]
	var pick: String = names[absi(seed_value) % 2]
	if style == "buzz":
		pick = "Hair_Buzzed"
	if style in ["sidepart", "shag", "short"]:
		pick = "Hair_SimpleParted"
	if flat and not female:
		pick = "Hair_Buzzed"   # an even crop is what shows round the edge of a hat
	elif flat and style != "buzz":
		pick = "Hair_Long"     # buns vanish under a hat; long hair still falls below it
	var scene := load(DIR + pick + ".gltf") as PackedScene
	if scene == null:
		return
	var src := scene.instantiate()
	for n in src.find_children("*", "MeshInstance3D", true, false):
		var key := "hair|%s|%s" % [pick, color]
		if not _mats.has(key):
			var m := n.mesh.surface_get_material(0).duplicate() as BaseMaterial3D
			m.albedo_color = color.lightened(0.25)
			m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
			m.normal_enabled = false
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			_mats[key] = m
		if flat:
			wear_headwear(skel, "Female" if female else "Male", "under_" + pick, {"hair": _mats[key]}, "Hair")
			break
		var mi := MeshInstance3D.new()
		mi.name = "Hair"
		mi.mesh = n.mesh
		mi.skin = n.skin
		mi.material_override = _mats[key]
		skel.add_child(mi)
		mi.skeleton = NodePath("..")
	src.free()


const HEADWEAR := "res://assets/characters/headwear/"
static var _headwear := {}   # sex -> {name: Mesh}, in the body's bind space


static func _headwear_meshes(sex: String) -> Dictionary:
	if not _headwear.has(sex):
		var out := {}
		var path := HEADWEAR + sex.to_lower() + ".glb"
		if ResourceLoader.exists(path):
			var scene: Node = (load(path) as PackedScene).instantiate()
			for n in scene.find_children("*", "MeshInstance3D", true, false):
				out[String(n.name)] = (n as MeshInstance3D).mesh
			scene.free()
		_headwear[sex] = out
	return _headwear[sex]


## Hangs a fitted piece on the Head bone. `materials` maps the Blender material names to what to draw them with.
static func wear_headwear(skel: Skeleton3D, sex: String, piece: String, materials: Dictionary, node_name := "") -> void:
	var mesh: Mesh = _headwear_meshes(sex).get(piece)
	var head := skel.find_bone("Head")
	if mesh == null or head < 0:
		return
	var at := skel.get_node_or_null("Att_head") as BoneAttachment3D
	if at == null:
		at = BoneAttachment3D.new()
		at.name = "Att_head"
		at.bone_name = "Head"
		skel.add_child(at)
	var mi := MeshInstance3D.new()
	mi.name = piece if node_name == "" else node_name
	mi.mesh = mesh
	# the mesh is in the space of the glb; the bone rests are in the skeleton's: take out what sits between them
	var up := Transform3D()
	var n: Node3D = skel
	while n != null and n.name != &"Body" and n.get_parent() is Node3D:
		up = n.transform * up
		n = n.get_parent() as Node3D
	mi.transform = skel.get_bone_global_rest(head).affine_inverse() * up.affine_inverse()
	for s in mesh.get_surface_count():
		var m := mesh.surface_get_material(s)
		var key := m.resource_name if m else ""
		if materials.has(key):
			mi.set_surface_override_material(s, materials[key])
	at.add_child(mi)


static func _material(sex: String, spec: Dictionary) -> ShaderMaterial:
	var key := sex + var_to_str(spec)
	if _mats.has(key):
		return _mats[key]
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("stubble", float(spec.get("stubble", 0.0)))
	var tex := "T_Superhero_Female_Light_BaseColor.png" if sex == "Female" else "T_Superhero_Male_Ligh.png"
	m.set_shader_parameter("skin_tex", load(DIR + tex))
	m.set_shader_parameter("skin_tint", _tint(spec))
	var top: Dictionary = spec.get("top", {})
	var c: Color = top.get("color", Color(0.25, 0.3, 0.4))
	m.set_shader_parameter("shirt", c)
	m.set_shader_parameter("check", top.get("color2", c.lightened(0.3)))
	m.set_shader_parameter("plaid", 1.0 if top.get("pattern", "") == "plaid" or top.get("kind", "") == "flannel" else 0.0)
	m.set_shader_parameter("pants", (spec.get("bottom", {}) as Dictionary).get("color", Color(0.12, 0.16, 0.26)))
	m.set_shader_parameter("shoes", (spec.get("shoes", {}) as Dictionary).get("color", Color(0.14, 0.11, 0.09)))
	_mats[key] = m
	return m
