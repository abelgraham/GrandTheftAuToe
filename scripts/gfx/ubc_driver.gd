class_name UbcDriver
extends Node
## Animates a dressed humanoid. Normally it plays real clips from the CC0 Universal Animation Library, picked from
## what the body is doing (speed, air, seat, gun, actions). Where the game poses the invisible pivot tree instead
## (hands up, odd scripted poses) the arms follow the pivots, and during a ragdoll the whole body follows them.
##
## One-shot or timed actions: UbcDriver.play(model, "Punch_Jab") / UbcDriver.play(model, "Idle_Talking_Loop", 2.5).

const LIB := "res://assets/characters/ual/ual.glb"
const BLEND := 0.18
## actions that only take over from the chest up, so the legs keep walking
const UPPER := ["Punch_Jab", "Punch_Cross", "Hit_Chest", "Hit_Head", "Idle_Talking_Loop", "Interact", "Pistol_Shoot",
	"Pistol_Aim_Neutral", "Pistol_Reload", "Push_Loop", "Spell_Simple_Shoot"]
## full-body actions that are dropped as soon as the body starts moving (no skating)
const STILL := ["Dance_Loop", "PickUp_Table", "Fixing_Kneeling", "Jump_Land", "Sitting_Exit", "Spell_Simple_Shoot"]
const ALIGN := {"upperarm_r": ["upperarm_r", "lowerarm_r", Vector3(0.13, -1, 0)], "lowerarm_r": ["lowerarm_r", "hand_r", Vector3(0.06, -1, -0.08)],
	"upperarm_l": ["upperarm_l", "lowerarm_l", Vector3(-0.13, -1, 0)], "lowerarm_l": ["lowerarm_l", "hand_l", Vector3(-0.06, -1, -0.08)]}

static var _anims := {}        # clip name -> Animation
static var _src_rest := {}     # bone name -> Transform3D (the library skeleton's local rest)
static var _src_grest := {}    # bone name -> global rest rotation
static var _tracks := {}       # clip name -> {bone name: [rotation track, position track]}
static var _poses := {}         # rig signature -> {clip name: [sampled pose per 1/POSE_FPS s, filled on demand]}
const POSE_FPS := 30.0          ## sampled poses are shared by every body with the same rig

var model: Node3D
var skeleton: Skeleton3D
var parts: Dictionary
var turn := Quaternion(Vector3.UP, PI)   ## model space <- skeleton space

var clip := ""
var _t := 0.0
var _prev_clip := ""
var _prev_t := 0.0
var _fade := 1.0
var _names := PackedStringArray()
var _parent := PackedInt32Array()
var _rest: Array[Quaternion] = []
var _grest: Array[Quaternion] = []
var _upper := PackedByteArray()
var _pelvis := -1
var _pelvis_pos := Vector3.ZERO
var _last_at := Vector3.INF
var _speed := 0.0
var _frame := 0
var _seed := 0.0
var _vehicle := false
var _clock := 0.0
var _stamp := 0              # start time of the full-body action being shown
var _cache: Dictionary          # this rig's share of _poses
var _aligned_q: Array[Quaternion] = []


static func play(target: Node3D, clip_name: String, seconds := 0.0) -> void:
	if target:
		target.set_meta("action", [clip_name, seconds, Time.get_ticks_msec()])


static func _load_library() -> void:
	if not _anims.is_empty() or not ResourceLoader.exists(LIB):
		return
	var scene: Node = (load(LIB) as PackedScene).instantiate()
	var player: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
	var skel: Skeleton3D = scene.find_children("*", "Skeleton3D", true, false)[0]
	for i in skel.get_bone_count():
		_src_rest[skel.get_bone_name(i)] = skel.get_bone_rest(i)
		_src_grest[skel.get_bone_name(i)] = skel.get_bone_global_rest(i).basis.get_rotation_quaternion()
	for n in player.get_animation_list():
		var anim := player.get_animation(n)
		var short := String(n).get_file()
		var map := {}
		for t in anim.get_track_count():
			var path := anim.track_get_path(t)
			if path.get_subname_count() == 0:
				continue
			var bone := String(path.get_subname(0))
			var e: Array = map.get(bone, [-1, -1])
			if anim.track_get_type(t) == Animation.TYPE_ROTATION_3D:
				e[0] = t
			elif anim.track_get_type(t) == Animation.TYPE_POSITION_3D:
				e[1] = t
			map[bone] = e
		_anims[short] = anim
		_tracks[short] = map
		if anim.loop_mode != Animation.LOOP_NONE and not short.ends_with("_Loop"):
			_anims[short + "_Loop"] = anim   # the importer strips the suffix from looping clips
			_tracks[short + "_Loop"] = map
	scene.free()


func setup(p_model: Node3D, p_skel: Skeleton3D, p_parts: Dictionary) -> void:
	_load_library()
	model = p_model
	skeleton = p_skel
	parts = p_parts
	_seed = randf() * 10.0
	var upper_root := skeleton.find_bone("spine_02")
	for i in skeleton.get_bone_count():
		_names.append(skeleton.get_bone_name(i))
		_parent.append(skeleton.get_bone_parent(i))
		_rest.append(skeleton.get_bone_rest(i).basis.get_rotation_quaternion())
		_grest.append(skeleton.get_bone_global_rest(i).basis.get_rotation_quaternion())
		var up := 0
		var j := i
		while j >= 0:
			if j == upper_root:
				up = 1
			j = skeleton.get_bone_parent(j)
		_upper.append(up)
	_pelvis = skeleton.find_bone("pelvis")
	_pelvis_pos = skeleton.get_bone_rest(_pelvis).origin
	var sig := hash([_names, _rest])
	if not _poses.has(sig):
		_poses[sig] = {}
	_cache = _poses[sig]
	for i in _names.size():
		_aligned_q.append(_aligned(i))
	_frame = randi() % 8   # spread the reduced-rate updates over different frames
	var p := model.get_parent()
	while p:
		_vehicle = _vehicle or p.has_method("_integrate_slip")
		p = p.get_parent()
	clip = "Idle_Loop"
	_t = _seed
	refresh_now()


## Full rate close by; further away (or off screen) the pose is refreshed every 2nd..16th frame. The skipped
## time accumulates, so clips and speed estimates stay correct.
func _process(dt: float) -> void:
	if model == null or not model.is_visible_in_tree():
		return
	_clock += dt
	_frame += 1
	var cam := get_viewport().get_camera_3d()
	var torso: Node3D = parts.get("torso")
	if cam and not (is_instance_valid(torso) and torso.get_parent() is RigidBody3D):   # ragdolls fly: full rate
		var at := model.global_position
		var d2 := cam.global_position.distance_squared_to(at)
		var every := 1
		if d2 > 8100.0:        # > 90 m
			every = 8
		elif d2 > 2500.0:      # > 50 m
			every = 4
		elif d2 > 625.0:       # > 25 m
			every = 2
		# well outside the view (the margin keeps limbs and shadows at the screen edge moving)
		if d2 > 100.0 and every < 8:
			var seen := false
			for plane in cam.get_frustum():
				if plane.distance_to(at + Vector3.UP) > 2.0:
					seen = true
					break
			if seen:
				every = 16
		if _frame % every != 0:
			return
	_advance(_clock)
	_clock = 0.0


## Deterministic step, also used by tests.
func refresh_now(dt := 0.0) -> void:
	_advance(dt)


func _pivot_x(key: String) -> float:
	var n: Node3D = parts.get(key)
	return n.rotation.x if is_instance_valid(n) else 0.0


func _action() -> String:
	if not model.has_meta("action"):
		return ""
	var a: Array = model.get_meta("action")
	var name: String = a[0]
	var length: float = a[1] if float(a[1]) > 0.0 else ((_anims[name] as Animation).length if _anims.has(name) else 0.0)
	if (Time.get_ticks_msec() - int(a[2])) / 1000.0 > length:
		model.remove_meta("action")
		return ""
	return name


func _choose(dt: float) -> Array:   # [clip, playback rate]
	var at := model.global_position if model.is_inside_tree() else Vector3.INF   # built before entering the world
	if _last_at != Vector3.INF and at != Vector3.INF and dt > 0.0:
		var v := Vector2(at.x - _last_at.x, at.z - _last_at.z).length() / dt
		_speed = lerpf(_speed, v if v < 20.0 else 0.0, 1.0 - exp(-10.0 * dt))
	if at != Vector3.INF:
		_last_at = at
	if _pivot_x("legR") > 1.2 and _pivot_x("legL") > 1.2:
		var seat := model.get_parent()   # online cars are plain nodes, and bodies move into them after setup
		var riding := seat != null and seat.get_parent() != null and seat.get_parent().has_meta("car_id")
		return ["Driving_Loop" if _vehicle or riding else "Sitting_Idle_Loop", 1.0]
	var meta: Dictionary = model.get_meta("anim", {})
	if float(meta.get("air", 0.0)) > 0.55:
		return ["Jump_Loop", 1.0]
	if _speed < 0.25:
		return ["Idle_Loop", 0.85 + fposmod(_seed, 0.3)]
	if _speed < 2.4:
		var formal := int(_seed) % 4 == 0 and _anims.has("Walk_Formal_Loop")
		return ["Walk_Formal_Loop" if formal else "Walk_Loop", clampf(_speed / 1.45, 0.6, 1.6)]
	if _speed < 6.0:
		return ["Jog_Fwd_Loop", clampf(_speed / 3.8, 0.75, 1.4)]
	return ["Sprint_Loop", clampf(_speed / 7.0, 0.85, 1.3)]


## Local bone rotations of a clip at `time`, retargeted to this rig; computed once per 1/POSE_FPS s and shared.
func _pose(name: String, time: float) -> Array:
	var anim: Animation = _anims[name]
	var loops := anim.loop_mode != Animation.LOOP_NONE or name.ends_with("_Loop")
	var count := maxi(1, int(ceil(anim.length * POSE_FPS)))
	var f := int(fposmod(time, anim.length) * POSE_FPS) if loops else int(clampf(time, 0.0, anim.length) * POSE_FPS)
	f = mini(f, count) if not loops else mini(f, count - 1)
	var frames: Array = _cache.get(name, [])
	if frames.is_empty():
		frames.resize(count + 1)
		_cache[name] = frames
	if frames[f] == null:
		var at := minf(f / POSE_FPS, anim.length)
		var out: Array[Quaternion] = []
		var map: Dictionary = _tracks[name]
		for i in _names.size():
			var e: Array = map.get(_names[i], [-1, -1])
			if int(e[0]) < 0:
				out.append(_rest[i])
				continue
			# retarget through the two rest poses (identical rigs give the track back unchanged)
			var src: Transform3D = _src_rest.get(_names[i], Transform3D())
			out.append((_rest[i] * src.basis.get_rotation_quaternion().inverse() * anim.rotation_track_interpolate(int(e[0]), at)).normalized())
		frames[f] = out
	return frames[f]


func _hips(name: String, time: float) -> Vector3:
	var e: Array = (_tracks[name] as Dictionary).get("pelvis", [-1, -1])
	if int(e[1]) < 0:
		return _pelvis_pos
	var anim: Animation = _anims[name]
	var p: Vector3 = anim.position_track_interpolate(int(e[1]), fposmod(time, anim.length))
	var src: Transform3D = _src_rest["pelvis"]
	var ratio := _pelvis_pos.length() / maxf(src.origin.length(), 0.001)
	return _pelvis_pos + (p - src.origin) * ratio


func _advance(dt: float) -> void:
	var torso: Node3D = parts.get("torso")
	if is_instance_valid(torso) and torso.get_parent() is RigidBody3D:
		_follow_ragdoll()
		return
	if _anims.is_empty():
		return
	var pick := _choose(dt)
	var action := _action()
	var full := action != "" and not (action in UPPER) and _anims.has(action)
	var seated := String(pick[0]).begins_with("Sitting") or String(pick[0]).begins_with("Driving")
	if full and ((seated and not action.begins_with("Sitting")) or (action in STILL and _speed > 1.0)):
		full = false
		action = ""
	var posing := model.has_meta("pose_arms")   # eating, drinking, cupped hands: the pivots drive the arms
	var next: String = action if full else pick[0]
	if _pivot_x("armR") > 1.2 and _pivot_x("armL") < 1.2 and action == "" and not posing and _anims.has("Pistol_Aim_Neutral"):
		action = "Pistol_Aim_Neutral"
	if next != clip and _anims.has(next):
		_prev_clip = clip
		_prev_t = _t
		clip = next
		_t = _seed if next.ends_with("Idle_Loop") else 0.0
		_fade = 0.0
	if full and model.has_meta("action"):
		var started := int(model.get_meta("action")[2])
		if started != _stamp:
			_stamp = started
			_t = 0.0   # the same one-shot played again starts over
	_t += dt * (1.0 if full else float(pick[1]))
	_prev_t += dt
	_fade = minf(1.0, _fade + dt / BLEND)
	var upper := action if (action != "" and not full and _anims.has(action)) else ""
	var upper_t := 0.0
	var gun_pose: String = model.get_meta("gun_pose", "") if upper == "" and not full else ""
	if gun_pose != "" and _anims.has(gun_pose):
		upper = gun_pose
	if upper != "" and upper == gun_pose:
		upper_t = fposmod(_t, maxf(0.05, _anims[upper].length))
	elif upper != "":
		var a: Variant = model.get_meta("action") if model.has_meta("action") else null
		upper_t = (Time.get_ticks_msec() - int(a[2])) / 1000.0 if a != null else _anims[upper].length * 0.5
	# hands up, carrying, eating: the pivots say so and the arms obey them
	var posed := {}
	for side in ["R", "L"]:
		var arm: Node3D = parts.get("arm" + side)
		if is_instance_valid(arm) and upper == "" and (posing or model.has_meta("rolling") or absf(arm.rotation.z) > 0.55 or arm.rotation.x > 1.9):
			var s: String = side.to_lower()
			posed["upperarm_" + s] = ["torso", "arm" + side]
			posed["lowerarm_" + s] = ["torso", "arm" + side, "elbow" + side]
	var main := _pose(clip, _t)
	var top: Array = _pose(upper, upper_t) if upper != "" else []
	var prev: Array = _pose(_prev_clip, _prev_t) if _fade < 1.0 and _prev_clip != "" else []
	var look := model.has_meta("look_yaw")
	var lean := _lean()   # [pitch, roll] of the upper back: drunk sway, shivers
	var chain := look or not posed.is_empty() or lean != Vector2.ZERO
	var global_q: Array[Quaternion] = []   # only needed for posed arms and head turns
	if chain:
		global_q.resize(_names.size())
	for i in _names.size():
		var q: Quaternion
		if upper != "" and _upper[i] == 1:
			q = top[i]
		else:
			q = main[i]
			if not prev.is_empty():
				q = (prev[i] as Quaternion).slerp(q, _fade)
		if chain:
			var parent := _parent[i]
			var pg: Quaternion = global_q[parent] if parent >= 0 else Quaternion.IDENTITY
			if posed.has(_names[i]):
				q = (pg.inverse() * _from_pivots(i, posed[_names[i]])).normalized()
			if look and _names[i] == "Head":
				# PedSocial turns the head toward events and people (model and skeleton share the up axis)
				q = (pg.inverse() * Quaternion(Vector3.UP, float(model.get_meta("look_yaw"))) * pg * q).normalized()
			if lean != Vector2.ZERO and _names[i] == "spine_01":
				q = (pg.inverse() * Quaternion(Vector3.BACK, lean.y) * Quaternion(Vector3.RIGHT, lean.x) * pg * q).normalized()
			global_q[i] = pg * q
		skeleton.set_bone_pose_rotation(i, q)
	var hips := _hips(clip, _t)
	if _fade < 1.0 and _prev_clip != "":
		hips = _hips(_prev_clip, _prev_t).lerp(hips, _fade)
	if clip.begins_with("Sitting") or clip.begins_with("Driving"):
		# The game seats people by where the old doll's hips were (0.94 up, over the origin). The clip sits lower
		# and behind, so lift and bring the hips forward; chairs, stools, benches and car seats then all line up.
		var up := skeleton.get_bone_global_rest(_parent[_pelvis]).basis.inverse()
		hips += up * Vector3(0, 0.38, 0.32)
	skeleton.set_bone_pose_position(_pelvis, hips)
	_tuck_legs(clip.begins_with("Driving") or (clip.begins_with("Sitting") and _riding()))


func _lean() -> Vector2:
	var out := Vector2.ZERO
	var now := Time.get_ticks_msec() / 1000.0
	var drunk := float(model.get_meta("drunk", 0.0))
	if drunk > 0.05:
		out = Vector2(sin(now * 1.1 + _seed) * 0.12, sin(now * 1.7 + _seed) * 0.22) * drunk
	if Time.get_ticks_msec() < int(model.get_meta("shiver_until", 0)):
		out += Vector2(-0.14 + sin(now * 31.0) * 0.015, sin(now * 27.0) * 0.035)   # skeleton space faces +Z
	return out


func _riding() -> bool:
	var holder := model.get_parent()
	return _vehicle or (holder != null and holder.get("in_vehicle") != null)


## Behind a car door nobody sees below the knees, and boots must never poke out under the floor pan.
func _tuck_legs(on: bool) -> void:
	for bone in ["calf_r", "calf_l"]:
		var i := skeleton.find_bone(bone)
		if i >= 0:
			var k := float(model.get_meta("belly", 0.0))
			skeleton.set_bone_pose_scale(i, Vector3.ONE * 0.02 if on else Vector3(1.0 / (1.0 + 0.12 * k), 1.0, 1.0 / (1.0 + 0.22 * k)))


## Skeleton-space global rotation that matches a chain of pivot rotations.
func _from_pivots(i: int, chain: Array) -> Quaternion:
	var d := Quaternion.IDENTITY
	for key in chain:
		var n: Node3D = parts.get(key)
		if is_instance_valid(n):
			d = d * n.quaternion
	return turn.inverse() * d * turn * _aligned_q[i]


## Rest global rotation with the arms turned to hang like the pivot tree's rest pose.
func _aligned(i: int) -> Quaternion:
	var nm := _names[i]
	if not ALIGN.has(nm):
		return _grest[i]
	var a: Array = ALIGN[nm]
	var from := skeleton.get_bone_global_rest(skeleton.find_bone(a[0])).origin
	var to := skeleton.get_bone_global_rest(skeleton.find_bone(a[1])).origin
	return Quaternion((to - from).normalized(), (turn.inverse() * (a[2] as Vector3)).normalized()) * _grest[i]


func _follow_ragdoll() -> void:
	var chains := {"spine_01": "torso", "Head": "head", "upperarm_r": "armR", "lowerarm_r": "elbowR", "upperarm_l": "armL",
		"lowerarm_l": "elbowL", "thigh_r": "legR", "calf_r": "kneeR", "thigh_l": "legL", "calf_l": "kneeL"}
	var to_model := model.global_transform.basis.orthonormalized().get_rotation_quaternion().inverse()
	var global_q := {}
	# the hips travel with the torso body: place the pelvis first, in its parent's space
	var torso: Node3D = parts["torso"]
	var want := skeleton.global_transform.affine_inverse() * (torso.global_transform * Vector3(0, 0.02, 0))
	var root_i := _parent[_pelvis]
	var root_xf := skeleton.get_bone_global_pose(root_i) if root_i >= 0 else Transform3D()
	skeleton.set_bone_pose_position(_pelvis, root_xf.affine_inverse() * want)
	for i in _names.size():
		var pg: Quaternion = global_q.get(_parent[i], Quaternion.IDENTITY)
		var q := _rest[i]
		var key: String = chains.get(_names[i], "torso" if i == _pelvis else "")
		if key != "" and is_instance_valid(parts.get(key)):
			var n: Node3D = parts[key]
			var d := to_model * n.global_transform.basis.orthonormalized().get_rotation_quaternion()
			q = (pg.inverse() * (turn.inverse() * d * turn * _aligned_q[i])).normalized()
		global_q[i] = pg * q
		skeleton.set_bone_pose_rotation(i, q)
