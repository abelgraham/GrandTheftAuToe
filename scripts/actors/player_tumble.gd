class_name PlayerTumble
extends Node
## Aaron leaving a car the hard way (bailing out, or through the windshield): ragdoll, injury,
## getting back up, and passing out if it was too much. Also owns his health and the red edge.

const BAIL_HURT := 2.6          # per m/s above a walkable exit speed
const REGEN_AFTER := 7.0
const REGEN := 7.0              # per second
const LAUNCH_LIMIT := 22.0

var player: Player
var health := 100.0
var tumbling := false
var out_cold := false
var _rag: Ragdoll
var _anchor: Node3D
var _since_hurt := 99.0
var _rise := 0.0             # seconds left climbing to his feet (still tumbling, no control)
var _layer: CanvasLayer
var _edge: ColorRect
var _bar: ProgressBar


func _ready() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 4
	add_child(_layer)
	_edge = ColorRect.new()
	_edge.set_anchors_preset(Control.PRESET_FULL_RECT)
	_edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = "shader_type canvas_item;\nuniform float k = 0.0;\nuniform float black = 0.0;\nvoid fragment() {\n\tfloat d = distance(UV, vec2(0.5)) * 1.5;\n\tvec4 red = vec4(0.55, 0.0, 0.0, smoothstep(0.35, 1.05, d) * k);\n\tCOLOR = mix(red, vec4(0.0, 0.0, 0.0, 1.0), black);\n}"
	var mat := ShaderMaterial.new()
	mat.shader = shader
	_edge.material = mat
	_layer.add_child(_edge)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.position = Vector2(48, 96)
	_bar.custom_minimum_size = Vector2(216, 10)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.85, 0.16, 0.14)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0, 0, 0, 0.55)
	_bar.add_theme_stylebox_override("fill", fill)
	_bar.add_theme_stylebox_override("background", back)
	_layer.add_child(_bar)
	_show()


func hurt(amount: float) -> void:
	if amount <= 0.0 or out_cold:
		return
	health = maxf(0.0, health - amount)
	_since_hurt = 0.0
	if player.cam_rig != null:
		player.cam_rig.add_kick(0.02, minf(0.15, amount * 0.004))
	_show()
	if health <= 0.0 and not tumbling:
		_pass_out()


func banter(category: String) -> void:
	var b := get_tree().get_first_node_in_group("banter")
	if b != null:
		b.call("want", category, "Oz", 4.0, 0.6, 1.0, 7.0)


## Out of a moving car by the door.
func bail(v: Vehicle) -> void:
	var speed := absf(v.speed)
	var ahead := -v.global_basis.z * signf(v.speed)
	var side := -v.global_basis.x
	player.leave_car(v, player.door_spot(v))
	_start(v, ahead * speed * 0.8 + side * 3.0 + Vector3.UP * 2.0, side.cross(Vector3.UP) * 4.0)
	hurt((speed - GameConfig.EXIT_MAX_SPEED) * BAIL_HURT + 6.0)
	banter("oz.bail")


## Head-on hard enough: out over the hood.
func eject(v: Vehicle, impact: float) -> void:
	if tumbling or player.in_vehicle != v:
		return
	var ahead := -v.global_basis.z
	player.leave_car(v, v.to_global(Vector3(-0.38, 1.15, -1.0)))
	_start(v, ahead * impact * 0.85 + Vector3.UP * 4.5, ahead.cross(Vector3.UP) * -5.0)
	v.speed = 0.0
	hurt(impact * 2.2)
	banter("oz.windshield")


func _start(v: Vehicle, vel: Vector3, spin: Vector3) -> void:
	tumbling = true
	_rise = 0.0
	player.input_enabled = false
	player.velocity = Vector3.ZERO
	player.set_solid(false)
	_rag = Ragdoll.start(player.model, vel.limit_length(LAUNCH_LIMIT), spin, LAUNCH_LIMIT)
	if _rag == null:
		_get_up.call_deferred()
		return
	for body: RigidBody3D in _rag.bodies.values():
		body.add_collision_exception_with(v)
	_anchor = Node3D.new()
	player.get_parent().add_child(_anchor)
	_anchor.global_position = _rag.torso_position()
	player.cam_rig.set_target(_anchor, false)


func _physics_process(delta: float) -> void:
	_since_hurt += delta
	if not out_cold and health < 100.0 and _since_hurt > REGEN_AFTER:
		health = minf(100.0, health + REGEN * delta)
		_show()
	if not tumbling:
		return
	if _rag == null:
		if _rise > 0.0:
			_rise -= delta
			player.velocity = Vector3.ZERO
			if _rise <= 0.0:
				tumbling = false
				player.input_enabled = true
				if health <= 0.0:
					_pass_out()
		return
	var at := _rag.torso_position()
	_anchor.global_position = at
	player.global_position = Vector3(at.x, maxf(at.y - 0.9, 0.0), at.z)
	if _rag.settled():
		if health > 0.0:
			_get_up()
		elif not out_cold:
			_pass_out()   # stays down where he lies until the screen is black


## Ends the ragdoll or get-up at once (also used when an arrest or teleport interrupts).
func cancel() -> void:
	if not tumbling:
		return
	tumbling = false
	_rise = 0.0
	Ragdoll.stop_get_up(player.model)
	if _rag != null:
		_rag.finish(false)
		_rag = null
	player.model.position = Vector3.ZERO
	player.set_solid(true)
	player.input_enabled = true
	_release_camera()


func _get_up() -> void:
	if _rag == null:   # no rig to fall with: just stand there
		cancel()
		if health <= 0.0:
			_pass_out()
		return
	var at := _rag.torso_position()
	var yaw := _rag.get_up_yaw()
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * 4.0, 1)
	var ground := player.get_world_3d().direct_space_state.intersect_ray(q)
	_rag.finish()   # blends from the lying pose to standing
	_rag = null
	_release_camera()
	player.input_enabled = false
	player.set_solid(true)
	player.model.position = Vector3.ZERO
	player.model.rotation = Vector3(0.0, yaw - player.global_rotation.y, 0.0)
	player.global_position = (ground["position"] as Vector3) + Vector3.UP * 0.05 if not ground.is_empty() else Vector3(at.x, 0.1, at.z)
	player.reset_physics_interpolation()
	_rise = Ragdoll.GETUP_TIME


func _release_camera() -> void:
	if _anchor != null:
		_anchor.queue_free()
		_anchor = null
	player.cam_rig.set_target(player, false)


func _pass_out() -> void:
	out_cold = true
	player.input_enabled = false
	player.hint.emit("Aaron is out cold.")
	banter("oz.down")
	var mat := _edge.material as ShaderMaterial
	var fade := create_tween()
	fade.tween_method(func(k: float) -> void: mat.set_shader_parameter("black", k), 0.0, 1.0, 1.6)
	fade.tween_callback(func() -> void:
		Wanted.reset()
		player.teleport_to(player.home_spot)
		player.input_enabled = false   # teleporting ends the tumble, but he is not awake yet
		if player.dog:
			player.dog.place_near(player.home_spot)
		var bill := mini(Economy.cash, 20)
		Economy.add_cash(-bill)
		health = 70.0
		_show()
		player.hint.emit("Woke up at home. Somebody billed you $%d." % bill))
	fade.tween_interval(0.6)
	fade.tween_method(func(k: float) -> void: mat.set_shader_parameter("black", k), 1.0, 0.0, 1.2)
	fade.tween_callback(func() -> void:
		out_cold = false
		player.input_enabled = true)


func _show() -> void:
	_bar.visible = health < 100.0
	_bar.value = health
	(_edge.material as ShaderMaterial).set_shader_parameter("k", clampf((100.0 - health) / 90.0, 0.0, 0.85))
