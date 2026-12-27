class_name Vault
extends RefCounted
## Jumping at something waist to head high goes over it, or up onto it, instead of bouncing off.
## `plan` reads the world; `step` carries Aaron along the arc with his collision switched off.

const REACH := 1.1        # how far ahead an obstacle is noticed
const MIN_H := 0.45       # lower than this a jump clears it anyway
const MAX_H := 2.0        # higher than this he cannot get a hand on it
const OVER_DEPTH := 1.3   # thinner than this he vaults over, deeper he climbs on top

var active := false
var climbing := false     # true: ends standing on top
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _peak := 0.0
var _t := 0.0
var _time := 0.5


## Returns true and starts moving if there is something ahead of `who` (facing `dir`) worth vaulting.
func plan(who: CharacterBody3D, dir: Vector3) -> bool:
	var space := who.get_world_3d().direct_space_state
	var feet := who.global_position
	var fwd := Vector3(dir.x, 0, dir.z).normalized()
	if fwd == Vector3.ZERO:
		return false
	var ray := func(a: Vector3, b: Vector3) -> Dictionary:
		var q := PhysicsRayQueryParameters3D.create(a, b, 1)
		q.exclude = [who.get_rid()]
		return space.intersect_ray(q)
	var face: Dictionary = {}
	for h in [MIN_H, 0.9, 1.4]:
		face = ray.call(feet + Vector3(0, h, 0), feet + Vector3(0, h, 0) + fwd * REACH)
		if not face.is_empty():
			break
	if face.is_empty() or face["collider"] is CharacterBody3D or absf((face["normal"] as Vector3).y) > 0.4:
		return false
	var hit: Vector3 = face["position"]
	var edge := Vector3(hit.x, feet.y, hit.z) + fwd * 0.15
	var down: Dictionary = ray.call(edge + Vector3(0, MAX_H + 0.4, 0), edge + Vector3(0, 0.1, 0))
	if down.is_empty():
		return false
	var top: float = (down["position"] as Vector3).y - feet.y
	if top < MIN_H or top > MAX_H:
		return false
	# room for his head over the lip
	if not ray.call(feet + Vector3(0, 0.3, 0), feet + Vector3(0, top + 1.7, 0)).is_empty():
		return false
	var beyond := edge + fwd * OVER_DEPTH
	var far: Dictionary = ray.call(beyond + Vector3(0, top + 0.3, 0), beyond + Vector3(0, -0.5, 0))
	var clear: bool = ray.call(edge + Vector3(0, top + 0.5, 0), beyond + Vector3(0, top + 0.5, 0)).is_empty()
	var thin: bool = clear and (far.is_empty() or (far["position"] as Vector3).y < feet.y + top - 0.35)
	climbing = not thin
	if thin:
		_to = Vector3(beyond.x, feet.y if far.is_empty() else maxf(feet.y - 0.2, (far["position"] as Vector3).y), beyond.z) + fwd * 0.25
		_time = 0.5
	else:
		_to = edge + fwd * 0.45 + Vector3(0, top + 0.02, 0)
		if not ray.call(_to + Vector3(0, 0.2, 0), _to + Vector3(0, 1.7, 0)).is_empty():
			return false
		_time = 0.45 + top * 0.2
	# and nothing solid where he ends up
	var body := SphereShape3D.new()
	body.radius = 0.28
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = body
	q.collision_mask = 1
	q.transform = Transform3D(Basis.IDENTITY, _to + Vector3(0, 0.8, 0))
	q.exclude = [who.get_rid()]
	if not space.intersect_shape(q, 1).is_empty():
		return false
	_from = feet
	_peak = feet.y + top + 0.25
	_t = 0.0
	active = true
	return true


## One physics step. Returns the position for this step; `active` goes false on arrival.
func step(delta: float) -> Vector3:
	_t += delta
	var u := clampf(_t / _time, 0.0, 1.0)
	var flat := _from.lerp(_to, u * u * (3.0 - 2.0 * u))
	# up quickly to the lip, then settle down to wherever it ends
	var y := lerpf(_from.y, _peak, sin(minf(u * 1.8, 1.0) * PI * 0.5)) if u < 0.6 else lerpf(_peak, _to.y, (u - 0.6) / 0.4)
	if u >= 1.0:
		active = false
		return _to
	return Vector3(flat.x, y, flat.z)


func cancel() -> void:
	active = false
