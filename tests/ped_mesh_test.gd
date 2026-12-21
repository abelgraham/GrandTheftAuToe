extends SceneTree
## Headless checks for PedMesh. Run: godot --headless --path . -s tests/ped_mesh_test.gd
var fails := 0

func check(ok: bool, msg: String) -> void:
	if ok:
		print("PASS ", msg)
	else:
		print("FAIL ", msg)
		fails += 1

func _skinned_aabb(r: Dictionary) -> AABB:
	var sk: Skeleton3D = r["skeleton"]
	var arr: Array = (r["mesh"] as ArrayMesh).surface_get_arrays(0)
	var P: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var BI: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var BW: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var xf: Array = []
	for i in sk.get_bone_count():
		var rest := Transform3D()
		var par := i
		var chain: Array = []
		while par >= 0:
			chain.push_front(par)
			par = sk.get_bone_parent(par)
		var rg := Transform3D()
		var gp := Transform3D()
		for b in chain:
			rg = rg * sk.get_bone_rest(b)
			gp = gp * Transform3D(Basis(sk.get_bone_pose_rotation(b)), sk.get_bone_pose_position(b))
		xf.append(gp * rg.affine_inverse())
	var bb := AABB()
	for v in P.size():
		var q := Vector3.ZERO
		for k in 4:
			q += (xf[BI[v * 4 + k]] as Transform3D) * P[v] * BW[v * 4 + k]
		if v == 0:
			bb = AABB(q, Vector3.ZERO)
		else:
			bb = bb.expand(q)
	return bb

func _initialize() -> void:
	var t0 := Time.get_ticks_usec()
	var r := PedMesh.build({})
	var t_first := (Time.get_ticks_usec() - t0) / 1000.0
	var t1 := Time.get_ticks_usec()
	for i in 20:
		var rr := PedMesh.build({})
		rr["skeleton"].free()
	var t_cached := (Time.get_ticks_usec() - t1) / 20000.0
	print("first build %.1f ms, cached build %.2f ms" % [t_first, t_cached])
	check(t_cached < 5.0, "cached build < 5 ms")
	var sk: Skeleton3D = r["skeleton"]
	check(sk.get_bone_count() == PedAtlas.BONES.size(), "bone count")
	var okb := true
	for i in PedAtlas.BONES.size():
		var n: String = PedAtlas.BONES[i]
		okb = okb and sk.get_bone_name(i) == n
		var pn := sk.get_bone_parent(i)
		var want: String = PedAtlas.PARENT.get(n, "")
		okb = okb and ((pn == -1 and want == "") or (pn >= 0 and sk.get_bone_name(pn) == want))
	check(okb, "bone names and parents match PedAtlas")
	check(r["instance"].skeleton == NodePath(".."), "instance bound to skeleton")
	check(r["instance"].skin != null and r["instance"].skin.get_bind_count() == 17, "skin binds")
	var tris: int = r["tris"]
	print("tris = ", tris)
	check(tris >= 600 and tris <= 1300, "tri count 600..1300")
	var arr: Array = (r["mesh"] as ArrayMesh).surface_get_arrays(0)
	var P: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var UV: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var BW: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var BI: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	check((r["mesh"] as ArrayMesh).get_surface_count() == 1, "single surface")
	check(arr[Mesh.ARRAY_NORMAL] != null and arr[Mesh.ARRAY_COLOR] != null, "normals + colors")
	var wok := true
	var bok := true
	for v in P.size():
		var s := 0.0
		for k in 4:
			s += BW[v * 4 + k]
			bok = bok and BI[v * 4 + k] >= 0 and BI[v * 4 + k] < 17
		wok = wok and absf(s - 1.0) < 1e-4
	check(wok, "weights sum to 1")
	check(bok, "bone indices valid")
	var uok := true
	var panels := [PedAtlas.HEAD, PedAtlas.HEAD_TOP, PedAtlas.NECK, PedAtlas.TORSO, PedAtlas.ARM, PedAtlas.LEG, PedAtlas.HAND, PedAtlas.SHOE]
	var bad := 0
	for uv in UV:
		var px := uv * float(PedAtlas.SIZE)
		var inside := false
		for pn in panels:
			var rc := Rect2(pn)
			if rc.grow(0.01).has_point(px):
				inside = true
		if not inside:
			bad += 1
		uok = uok and uv.x >= 0.0 and uv.x <= 1.0 and uv.y >= 0.0 and uv.y <= 1.0
	check(uok and bad == 0, "UVs in 0..1 and inside panels (outside: %d)" % bad)
	var bb := AABB(P[0], Vector3.ZERO)
	for q in P:
		bb = bb.expand(q)
	print("bbox ", bb)
	check(bb.size.y >= 1.7 and bb.size.y <= 1.85, "height 1.7..1.85 (%.3f)" % bb.size.y)
	check(absf(bb.position.y) < 0.01, "feet at y=0")
	check(bb.position.z + bb.size.z * 0.5 < 0.0 or absf(bb.position.z + bb.size.z * 0.5) < 0.1, "roughly centered")
	# deformation
	var rest_bb := _skinned_aabb(r)
	for pair in [["Spine", Vector3(deg_to_rad(40), 0, 0)], ["UpperArm_R", Vector3(0, 0, deg_to_rad(-80))], ["LowerLeg_L", Vector3(deg_to_rad(70), 0, 0)]]:
		sk.reset_bone_poses()
		var bi := sk.find_bone(pair[0])
		sk.set_bone_pose_rotation(bi, Quaternion.from_euler(pair[1]))
		var bb2 := _skinned_aabb(r)
		print(pair[0], " ", rest_bb, " -> ", bb2)
		check(not bb2.is_equal_approx(rest_bb), "pose %s changes AABB" % pair[0])
	sk.reset_bone_poses()
	check(_skinned_aabb(r).is_equal_approx(rest_bb), "reset restores AABB")
	for tr in [{"build": "thin"}, {"build": "heavy"}, {"build": "athletic", "female": true}, {"female": true, "shoulder": 1.0, "height_scale": 1.1}, {"height_scale": 0.9}]:
		var rx := PedMesh.build(tr)
		var tt: int = rx["tris"]
		print("traits ", tr, " tris ", tt)
		check(tt >= 600 and tt <= 1300, "trait variant tri count")
	print("RESULT fails=", fails)
	quit(1 if fails > 0 else 0)
