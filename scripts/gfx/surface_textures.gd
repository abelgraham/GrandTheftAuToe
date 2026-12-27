class_name SurfaceTextures
extends RefCounted
## Surface detail for the flat-coloured world: snow grain and ruts, cracked salted asphalt, concrete slabs, brick,
## siding and shingles. One world-space shader multiplies each surface's OWN colour by a greyscale pattern picked from
## its colour and facing, so the palette is unchanged and every material stays one material (no extra draw calls).
## All patterns are generated here (two 256 px RGBA textures, mipmapped).
##
## One call, in WorldBuilder.build right before StaticMerge.apply(self):   SurfaceTextures.apply(self)
## It marks small props (no pattern) and road direction in the material alpha, which StaticMerge bakes into the vertex
## colours, then swaps the materials once the whole build (merge and South Metro included) is done.

const SIZE := 256
const SMALL := 1.6   # longest side (m) below which a mesh stays plain

## Codes carried in albedo / vertex alpha (opaque materials ignore it otherwise).
const CODE_AUTO := 1.0
const CODE_ROAD_X := 0.9
const CODE_ROAD_Z := 0.8
const CODE_PLAIN := 0.5

## TextureKit tiles that get replaced, and the pattern each one maps to.
const TILE_KINDS := {"snow": 1, "asphalt": 2, "sidewalk": 3, "concrete": 3, "brick": 4, "clapboard": 5, "shingle": 6}

static var enabled := true   # tests set false to compare

static var _detail_a: ImageTexture   # r snow, g asphalt, b concrete slabs, a soft mottling (raw mask)
static var _detail_b: ImageTexture   # r brick, g siding, b shingles, a plaster
static var _shader: Shader
static var _shader_double: Shader   # same, for two-sided flat ribbons (metro roads)
static var _mats := {}       # source material instance id -> ShaderMaterial (or null = leave alone)
static var _tagged := {}     # "id|code" -> duplicated source material
static var _keep: Array = []
static var _means := {}


const SHADER := """
shader_type spatial;
uniform sampler2D detail_a : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_b : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo : source_color = vec4(1.0);
uniform float roughness = 0.9;
uniform bool use_vcol = false;
uniform bool vcol_srgb = false;
uniform int fixed_kind = 0;
varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	if (use_vcol && vcol_srgb && !OUTPUT_IS_SRGB) {
		COLOR.rgb = mix(pow((COLOR.rgb + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), COLOR.rgb * (1.0 / 12.92), lessThan(COLOR.rgb, vec3(0.04045)));
	}
}

void fragment() {
	// read here, not in vertex(): the Compatibility renderer adds MultiMesh instance colours after vertex()
	vec3 base_srgb = albedo.rgb;
	float code = albedo.a;
	if (use_vcol) {
		// classify in sRGB; linear sources (MultiMesh tints) are converted back
		base_srgb *= vcol_srgb ? COLOR.rgb : pow(max(COLOR.rgb, vec3(0.0)), vec3(1.0 / 2.2));
		code = COLOR.a;
	}
	vec3 n = normalize(wnrm);
	vec3 an = abs(n);
	vec2 flat_uv = wpos.xz;
	vec2 wall_uv = vec2(an.x > an.z ? wpos.z : wpos.x, -wpos.y);
	bool wall = an.y < 0.3;
	bool slope = !wall && an.y < 0.93;
	vec2 face_uv = wall ? wall_uv : (slope ? vec2(an.x > an.z ? wpos.z : wpos.x, (an.x > an.z ? wpos.x : wpos.z) * 1.25) : flat_uv);
	bool along_x = code > 0.85 && code < 0.95;
	bool road = code > 0.75 && code < 0.95;
	vec2 run = along_x ? wpos.xz : wpos.zx;   // x = along the road, y = across it

	// every sample is taken for every pixel so mip selection stays clean at kind boundaries
	vec4 snow_s = texture(detail_a, flat_uv / 3.0);
	vec4 asph_s = texture(detail_a, flat_uv / 4.0);
	vec4 slab_s = texture(detail_a, flat_uv / 4.0);
	vec4 face_s = texture(detail_b, face_uv / 2.0);
	float drift = texture(detail_a, flat_uv / 29.0).a;
	float patchy = texture(detail_a, flat_uv / 11.0 + vec2(0.37, 0.61)).a;
	float ruts = texture(detail_a, flat_uv / 47.0 + vec2(0.13, 0.29)).a;
	// unknown direction (metro roads, runways): patches instead of streaks
	float salt = texture(detail_a, road ? vec2(run.x / 23.0, run.y / 3.1) : flat_uv / 9.0).a;

	int kind = fixed_kind;
	float lum = dot(base_srgb, vec3(0.299, 0.587, 0.114));
	float hi = max(base_srgb.r, max(base_srgb.g, base_srgb.b));
	float lo = min(base_srgb.r, min(base_srgb.g, base_srgb.b));
	float warm = base_srgb.r - base_srgb.b;
	if (kind == 0) {
		if (!wall && !slope) {
			if (lum > 0.78 && warm < 0.02) kind = 1;
			else if (lum < 0.3 && hi - lo < 0.12) kind = 2;
			else if (lum > 0.4 && lum < 0.82 && hi - lo < 0.18) kind = 3;
			else kind = 7;
		} else if (slope) {
			kind = lum > 0.78 ? 1 : 6;
		} else {
			if (base_srgb.r > base_srgb.g * 1.25 && lum < 0.5) kind = 4;
			else if ((warm > 0.04 && lum > 0.25) || (lum > 0.72 && warm > -0.05)) kind = 5;
			else kind = 7;
		}
	}
	if (code < 0.65) kind = 0;

	vec3 mul = vec3(1.0);
	float frost = 0.0;   // added, so near-black asphalt still shows salt and grit
	if (kind == 1) {
		// the low sun already lifts snow close to white, so the detail mostly darkens
		mul = vec3(1.0 + (snow_s.r * 1.5 - 1.0) * 1.6) * 0.93;
		mul *= mix(vec3(0.85, 0.89, 0.98), vec3(1.03, 1.02, 1.01), smoothstep(0.25, 0.75, drift));
		// plough and tyre tracks: two thin grooves following a slow wandering line
		float d = abs(abs(ruts - 0.5) - 0.022);
		float groove = (1.0 - smoothstep(0.004, 0.011, d)) * smoothstep(0.42, 0.62, patchy);
		if (an.y > 0.93) mul *= mix(vec3(1.0), vec3(0.68, 0.72, 0.83), groove);
	} else if (kind == 2) {
		mul = vec3(asph_s.g * 1.5);
		mul *= 0.88 + 0.26 * patchy;
		float s = smoothstep(0.48, 0.72, salt) * (road ? 1.0 : 0.6);
		mul = mix(mul, mul * vec3(2.0, 2.0, 1.95), s * 0.45);
		frost = s * 0.035 + max(asph_s.g * 1.5 - 1.1, 0.0) * 0.05;
		float t = smoothstep(0.55, 0.75, texture(detail_a, vec2(run.x / 61.0, run.y / 1.9)).a);
		mul *= 1.0 - 0.14 * t * (road ? 1.0 : 0.0);
	} else if (kind == 3) {
		mul = vec3(slab_s.b * 1.5) * (0.92 + 0.16 * patchy);
		mul = mix(mul, vec3(1.14), smoothstep(0.6, 0.8, drift) * 0.6);   // blown snow and salt
	} else if (kind == 4) {
		mul = vec3(face_s.r * 1.5);
	} else if (kind == 5) {
		mul = vec3(face_s.g * 1.5);
	} else if (kind == 6) {
		mul = vec3(face_s.b * 1.5);
	} else if (kind == 7) {
		mul = vec3(face_s.a * 1.5) * (0.95 + 0.1 * patchy);
	}
	vec3 c = albedo.rgb;
	if (use_vcol) c *= COLOR.rgb;
	// near-black tints (metro runways) need a bigger lift to show anything at all
	frost *= 1.0 + 2.5 * clamp(1.0 - max(c.r, max(c.g, c.b)) / 0.08, 0.0, 1.0);
	ALBEDO = clamp(c * mul + frost, 0.0, 1.0);
	ROUGHNESS = roughness;
}
"""


static func apply(wb: Node3D) -> void:
	if not enabled:
		return
	for n in wb.find_children("*", "MeshInstance3D", true, false):
		_tag(n as MeshInstance3D)
	_finalize.call_deferred(wb)


# ------------------------------------------------------------------ before the merge
static func _plain_material(m: Material) -> StandardMaterial3D:
	var s := m as StandardMaterial3D
	if s == null or s.next_pass != null or s.emission_enabled or s.normal_enabled or s.metallic > 0.05 or s.roughness < 0.6 \
			or s.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or s.cull_mode == BaseMaterial3D.CULL_FRONT \
			or s.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED or s.blend_mode != BaseMaterial3D.BLEND_MODE_MIX \
			or s.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED:
		return null
	return s


static func _tag(mi: MeshInstance3D) -> void:
	if mi.mesh == null or mi.skin != null or mi.mesh.get_surface_count() != 1 or not String(mi.name).begins_with("@"):
		return
	var s := _plain_material(mi.get_active_material(0))
	if s == null or s.vertex_color_use_as_albedo:
		return
	var size := mi.mesh.get_aabb().size * mi.scale.abs()
	var code := CODE_AUTO
	# door-sized thin panels (doors, shutters, sign boards) are painted wood or metal, never brick or siding
	var panel := minf(size.x, size.z) < 0.3 and size.y < 3.2 and maxf(size.x, size.z) < 2.6
	if size[size.max_axis_index()] < SMALL or panel:
		code = CODE_PLAIN
	elif size.y < 0.2 and minf(size.x, size.z) >= 3.0 and maxf(size.x, size.z) > minf(size.x, size.z) * 2.5:
		code = CODE_ROAD_X if size.x > size.z else CODE_ROAD_Z
	if code == CODE_AUTO:
		return
	var k := "%d|%s" % [s.get_instance_id(), code]
	if not _tagged.has(k):
		var d := s.duplicate() as StandardMaterial3D
		d.albedo_color.a = code
		_tagged[k] = d
		_keep.append(s)
	mi.material_override = _tagged[k]


# ------------------------------------------------------------------ after the build
static func _finalize(wb: Variant) -> void:
	if not is_instance_valid(wb):
		return
	_walk(wb as Node)


static func _walk(n: Node) -> void:
	if n is SwingDoor or n is Skeleton3D or n is CharacterBody3D or n is RigidBody3D or n.is_in_group("scenery_cars"):
		return
	var mm := n as MultiMeshInstance3D
	if mm != null and mm.material_override != null:
		var r := replacement(mm.material_override)
		if r != null:
			mm.material_override = r
	var mi := n as MeshInstance3D
	if mi != null and mi.mesh != null and mi.skin == null:
		if mi.material_override != null:
			var r := replacement(mi.material_override)
			if r != null:
				mi.material_override = r
		else:
			for i in mi.mesh.get_surface_count():
				var r := replacement(mi.get_active_material(i))
				if r != null:
					mi.set_surface_override_material(i, r)
	for c in n.get_children():
		_walk(c)


## The detail shader for a source material, or null when that material must stay as it is.
static func replacement(m: Material) -> ShaderMaterial:
	if m == null:
		return null
	var id := m.get_instance_id()
	if _mats.has(id):
		return _mats[id]
	_keep.append(m)
	_mats[id] = null
	var s := _plain_material(m)
	if s == null:
		return null
	var color := s.albedo_color
	var kind := 0
	if s.albedo_texture != null:
		var tile := s.albedo_texture.resource_path.get_file().get_basename()
		if not (s.uv1_triplanar and s.uv1_world_triplanar and TILE_KINDS.has(tile)):
			return null
		kind = TILE_KINDS[tile]
		var mean := _mean(s.albedo_texture)
		color = Color(color.r * mean.r, color.g * mean.g, color.b * mean.b, color.a)
	_ensure_textures()
	var out := ShaderMaterial.new()
	out.shader = _shader_double if s.cull_mode == BaseMaterial3D.CULL_DISABLED else _shader
	out.set_shader_parameter("detail_a", _detail_a)
	out.set_shader_parameter("detail_b", _detail_b)
	out.set_shader_parameter("albedo", color)
	out.set_shader_parameter("roughness", s.roughness)
	out.set_shader_parameter("use_vcol", s.vertex_color_use_as_albedo)
	out.set_shader_parameter("vcol_srgb", s.vertex_color_is_srgb)
	out.set_shader_parameter("fixed_kind", kind)
	_mats[id] = out
	return out


## Average colour of a tile being replaced, so the new surface keeps its brightness.
static func _mean(t: Texture2D) -> Color:
	if not _means.has(t):
		var img := t.get_image()
		if img == null or img.is_empty():
			_means[t] = Color.WHITE
		else:
			if img.is_compressed():
				img.decompress()
			img.resize(1, 1, Image.INTERPOLATE_TRILINEAR)
			_means[t] = img.get_pixel(0, 0)
	return _means[t]


# ------------------------------------------------------------------ pattern generation
static func _ensure_textures() -> void:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
		_shader_double = Shader.new()
		_shader_double.code = SHADER.replace("shader_type spatial;", "shader_type spatial;\nrender_mode cull_disabled;")
	if _detail_a != null:
		return
	var fine := _noise(11, 0.22, 3)
	var soft := _noise(23, 0.018, 4)
	var cells := _cracks(5)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2003
	var shade := PackedFloat32Array()   # per brick / tab / slab variation
	for i in 512:
		shade.append(rng.randf_range(-1.0, 1.0))
	var n := SIZE * SIZE
	var a: Array[PackedFloat32Array] = []
	var b: Array[PackedFloat32Array] = []
	for c in 4:
		var pa := PackedFloat32Array()
		pa.resize(n)
		a.append(pa)
		var pb := PackedFloat32Array()
		pb.resize(n)
		b.append(pb)
	for y in SIZE:
		for x in SIZE:
			var i := y * SIZE + x
			var g := (fine[i] - 128) / 128.0
			var w := rng.randf() - 0.5
			# snow: soft lumps, grain, the odd bright crystal
			a[0][i] = 1.0 + g * 0.11 + w * 0.07 + (0.22 if rng.randf() < 0.006 else 0.0)
			# asphalt: aggregate and dark cracks
			var stone := 0.0
			var r := rng.randf()
			if r < 0.07:
				stone = 0.38
			elif r < 0.14:
				stone = -0.3
			var cracked := cells[i] < 9 and soft[i] > 134   # only in some patches, not crazy paving
			a[1][i] = (1.0 + stone + w * 0.22 + g * 0.1) * (0.7 if cracked else 1.0)
			# concrete: 2 m slabs with joints
			var joint := (x % 128) < 2 or (y % 128) < 2
			a[2][i] = 0.5 if joint else 1.0 + shade[(x / 128) + (y / 128) * 2] * 0.06 + w * 0.09 + g * 0.07
			a[3][i] = soft[i] / 255.0
			# brick: 25 x 12.5 cm running bond
			var row := y / 16
			var bx := (x + (16 if row % 2 else 0)) % SIZE
			if (y % 16) < 2 or (bx % 32) < 2:
				b[0][i] = 1.3 + w * 0.12
			else:
				b[0][i] = 0.96 + shade[(row * 8 + bx / 32) % 512] * 0.17 + w * 0.14 + g * 0.08 - (0.08 if (y % 16) > 13 else 0.0)
			# siding: 25 cm laps, each with a shadow line, staggered butt joints
			var ly := y % 32
			var lap := y / 32
			var butt := (x + lap * 97) % SIZE < 2
			b[1][i] = (0.66 if ly < 3 else 1.08 - ly * 0.0042) * (0.8 if butt else 1.0) + w * 0.05 + shade[100 + lap] * 0.035
			# shingles: offset tabs, shadow under each course
			var course := y / 32
			var sx := (x + course * 13) % SIZE
			var v := 1.0 + shade[(200 + course * 8 + sx / 32) % 512] * 0.15 + w * 0.2
			if ly < 4:
				v *= 0.62
			elif (sx % 32) < 2 and ly > 12:
				v *= 0.7
			b[2][i] = v
			b[3][i] = 1.0 + g * 0.09 + w * 0.07
	_detail_a = _pack(a, 3)
	_detail_b = _pack(b, -1)


## Packs four channels as multiplier / 1.5, each scaled to average 1 (channel `raw` is kept as a 0..1 mask).
static func _pack(ch: Array[PackedFloat32Array], raw: int) -> ImageTexture:
	var data := PackedByteArray()
	data.resize(SIZE * SIZE * 4)
	for c in 4:
		var p := ch[c]
		var k := 255.0
		if c != raw:
			var sum := 0.0
			for v in p:
				sum += v
			k = 255.0 / 1.5 * p.size() / sum
		for i in p.size():
			data[i * 4 + c] = clampi(roundi(p[i] * k), 0, 255)
	var img := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, data)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _noise(seed_: int, frequency: float, octaves: int) -> PackedByteArray:
	var f := FastNoiseLite.new()
	f.seed = seed_
	f.frequency = frequency
	f.fractal_octaves = octaves
	var img := f.get_seamless_image(SIZE, SIZE)
	img.convert(Image.FORMAT_L8)
	return img.get_data()


## Cell edges of a seamless cellular noise: dark where two cells meet.
static func _cracks(seed_: int) -> PackedByteArray:
	var f := FastNoiseLite.new()
	f.seed = seed_
	f.noise_type = FastNoiseLite.TYPE_CELLULAR
	f.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	f.frequency = 0.015
	f.fractal_type = FastNoiseLite.FRACTAL_NONE
	f.domain_warp_enabled = true
	f.domain_warp_amplitude = 9.0
	f.domain_warp_frequency = 0.05
	var img := f.get_seamless_image(SIZE, SIZE)
	img.convert(Image.FORMAT_L8)
	return img.get_data()
