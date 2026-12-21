class_name SignFit
extends RefCounted
## Build-time pass: shrink every fixed (non-billboard) sign Label3D so its text fits the board or facade behind it,
## and nudge it in front of that face (no z-fighting). Run BEFORE StaticMerge (boards must still be BoxMeshes).
## Boards that are not BoxMeshes pass their size with `label.set_meta("sign_max", Vector2(w, h))`.

const MARGIN := 0.9      # share of the board the text may use
const GAP := 0.025       # text stands this far off the board face


## Backing board (sized to the text) for a label that would otherwise float; `posts` run down to `ground` height
## in the parent's space. Call before apply(); the label is then boarded like any other.
static func back(l: Label3D, color := Color(0.1, 0.11, 0.14), posts := false, ground := 0.0) -> void:
	var size := text_size(l) / MARGIN + Vector2(0.2, 0.16)
	var parent := l.get_parent() as Node3D
	var n := l.basis.z.normalized()
	var board := CharacterBuilder.mesh(parent, CharacterBuilder.box(Vector3(size.x, size.y, 0.08)), l.position - n * 0.07, _paint(color))
	board.basis = l.basis.orthonormalized()
	if posts:
		var top := l.position.y - size.y * 0.5
		for side in [-0.4, 0.4]:
			var at: Vector3 = l.position - n * 0.07 + l.basis.x.normalized() * size.x * side
			at.y = (top + ground) * 0.5
			CharacterBuilder.mesh(parent, CharacterBuilder.box(Vector3(0.1, maxf(top - ground, 0.05), 0.1)), at, _paint(Color(0.3, 0.3, 0.34)))
	l.set_meta("sign_max", size)


static func _paint(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.8
	return m


## World-space (relative to `root`) size of the text including its outline.
static func text_size(l: Label3D) -> Vector2:
	var font: Font = l.font if l.font else ThemeDB.fallback_font
	var px := font.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_CENTER, -1, l.font_size)
	return (px + Vector2.ONE * l.outline_size) * l.pixel_size


static func apply(root: Node3D) -> void:
	var labels: Array = []
	var boards: Array = []   # [world AABB, transform, local AABB]
	_collect(root, Transform3D.IDENTITY, labels, boards)
	for e in labels:
		_fit(e[0], e[1], boards)


static func _collect(n: Node, xf: Transform3D, labels: Array, boards: Array) -> void:
	for c in n.get_children():
		var cx := xf
		if c is Node3D:
			cx = xf * (c as Node3D).transform
		if c is Label3D:
			if (c as Label3D).billboard == BaseMaterial3D.BILLBOARD_DISABLED:
				labels.append([c, cx])
		elif c is MeshInstance3D and (c as MeshInstance3D).mesh is BoxMesh and (c as MeshInstance3D).visible:
			var box: AABB = (c as MeshInstance3D).mesh.get_aabb()
			boards.append([(cx * box).grow(0.6), cx, box])
		_collect(c, cx, labels, boards)


static func _fit(l: Label3D, xf: Transform3D, boards: Array) -> void:
	if absf(xf.basis.z.normalized().y) > 0.5:   # painted on the ground
		return
	var limit: Vector2 = l.get_meta("sign_max", Vector2.ZERO)
	if limit == Vector2.ZERO:
		if text_size(l).y < 0.15:   # number plates and other tiny decals
			return
		var inv := xf.affine_inverse()
		var front := -INF
		for b: Array in boards:
			if not (b[0] as AABB).has_point(xf.origin):
				continue
			var a: AABB = (inv * (b[1] as Transform3D)) * (b[2] as AABB)
			if a.position.x > -0.15 or a.end.x < 0.15 or a.position.y > -0.15 or a.end.y < 0.15:
				continue
			if a.size.x < 0.5 or a.size.y < 0.35 or a.end.z < -0.15 or a.end.z > 0.5 or a.end.z <= front:
				continue
			front = a.end.z
			# room is measured around the label's own centre so off-centre text cannot spill over an edge
			limit = Vector2(minf(-a.position.x, a.end.x), minf(-a.position.y, a.end.y)) * 2.0
		if limit == Vector2.ZERO:
			return
		if front > -GAP:
			l.position += l.basis.z.normalized() * (front + GAP)
	var room := limit * MARGIN
	var size := text_size(l)
	var k := minf(1.0, minf(room.x / size.x, room.y / size.y))
	if k < 1.0:
		l.pixel_size *= k
	l.set_meta("sign_room", room)
	l.set_meta("sign_k", minf(k, 1.0))
