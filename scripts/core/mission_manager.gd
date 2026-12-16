extends Node
## Runs reusable step-based missions: objectives, subtitles, checkpoints, completion.

signal objective_changed(text: String)
signal subtitle(speaker: String, text: String, duration: float)
signal banner(title: String, sub: String)
signal mission_started(id: String)
signal mission_completed(id: String)
signal mission_failed(id: String, reason: String)
signal checkpoint_restored(spawn: Vector3)

var completed: Dictionary = {}
var active: Dictionary = {}
var step_index := -1
var checkpoint: Dictionary = {}
var hooks: Dictionary = {}
var game: Node = null  # set by the game scene (for player lookup)

var _say_queue: Array = []
var _say_timer := 0.0
var _step_time := 0.0
var _had_heat := false
var _done_flag := false
var _mission_start_snapshot: Dictionary = {}
var _payout_pending := 0


func is_active() -> bool:
	return not active.is_empty()


func current_step() -> Dictionary:
	if active.is_empty() or step_index < 0 or step_index >= (active["steps"] as Array).size():
		return {}
	return (active["steps"] as Array)[step_index]


func current_step_id() -> String:
	return str(current_step().get("id", ""))


func is_job() -> bool:
	return is_active() and not bool(active.get("rollback", false))


func start(mission: Dictionary) -> void:
	_say_queue.clear()
	_say_timer = 0.0
	active = mission
	checkpoint = {}
	_mission_start_snapshot = Economy.snapshot()
	mission_started.emit(str(mission["id"]))
	_enter_step(0, false)


func abort() -> void:
	active = {}
	step_index = -1
	_say_queue.clear()
	objective_changed.emit("")


func register_hook(name: String, c: Callable) -> void:
	hooks[name] = c


func _call_hook(name: String) -> void:
	if name != "" and hooks.has(name):
		(hooks[name] as Callable).call()


func say(lines: Array) -> void:
	for l in lines:
		_say_queue.append(l)


# Keep optional companion comments out of ongoing mission conversations.
func say_if_quiet(speaker: String, text: String) -> bool:
	if _say_timer <= 0.0 and _say_queue.is_empty():
		say([[speaker, text]])
		return true
	return false


func clear_subtitles() -> void:
	_say_queue.clear()
	_say_timer = 0.0


func notify(event: String) -> void:
	var s := current_step()
	if s.is_empty() or s.get("type", "") != "event":
		return
	if s.get("event", "") == event:
		_complete_step()


func target_position() -> Variant:
	var s := current_step()
	if s.has("pos_vec"):
		return s["pos_vec"]
	if s.has("pos"):
		return GameConfig.loc(str(s["pos"]))
	return null


func _enter_step(i: int, silent: bool) -> void:
	step_index = i
	_step_time = 0.0
	_had_heat = Wanted.heat > 0
	var s := current_step()
	if s.is_empty():
		return
	if s.get("checkpoint", false):
		_save_checkpoint(s)
	_call_hook(str(s.get("on_enter", "")))
	objective_changed.emit(str(s.get("text", "")))
	if not silent and s.has("say"):
		say(s["say"])


func _save_checkpoint(s: Dictionary) -> void:
	checkpoint = {
		"step": step_index,
		"spawn": GameConfig.loc(str(s.get("spawn", "safehouse"))),
		"economy": Economy.snapshot(),
	}


func _complete_step() -> void:
	var s := current_step()
	_call_hook(str(s.get("on_exit", "")))
	var next := step_index + 1
	if next >= (active["steps"] as Array).size():
		_finish()
	else:
		_enter_step(next, false)


func _finish() -> void:
	var m := active
	var id := str(m["id"])
	var reward := int(m.get("reward", 0))
	if reward > 0:
		Economy.add_cash(reward)
	var is_story := bool(m.get("rollback", false))
	if is_story:
		completed[id] = true
	active = {}
	step_index = -1
	objective_changed.emit("")
	banner.emit("MISSION COMPLETE" if is_story else "JOB DONE", "%s  +$%d" % [str(m["title"]), reward])
	mission_completed.emit(id)
	SaveManager.save_game()


## Called when Aaron is arrested. Story missions rewind to the last checkpoint;
## jobs simply end. Returns the spawn point to use (or null for default).
func on_arrest() -> Variant:
	if active.is_empty():
		return null
	if not bool(active.get("rollback", false)):
		var id := str(active["id"])
		abort()
		banner.emit("JOB FAILED", "Busted. Ask Johnny (J) for another.")
		mission_failed.emit(id, "busted")
		return null
	return restore_checkpoint()


## Rewinds mission state + money to the checkpoint. Returns spawn position.
func restore_checkpoint() -> Variant:
	if active.is_empty() or checkpoint.is_empty():
		return null
	_say_queue.clear()
	_say_timer = 0.0
	Economy.restore(checkpoint["economy"])
	var spawn: Vector3 = checkpoint["spawn"]
	_enter_step(int(checkpoint["step"]), true)
	checkpoint_restored.emit(spawn)
	return spawn


func restart_mission() -> Variant:
	if active.is_empty():
		return null
	var m := active
	Economy.restore(_mission_start_snapshot)
	start(m)
	return GameConfig.loc("start")


func _physics_process(delta: float) -> void:
	_update_subtitles(delta)
	if active.is_empty():
		return
	_step_time += delta
	var s := current_step()
	match str(s.get("type", "")):
		"dialogue":
			if _say_queue.is_empty() and _say_timer <= 0.0 and _step_time > 0.2:
				_complete_step()
		"reach":
			_check_reach(s)
		"clear_heat":
			if Wanted.heat > 0:
				_had_heat = true
			elif Wanted.pending_reports.is_empty() and (_had_heat or _step_time > 6.0):
				_complete_step()


func _check_reach(s: Dictionary) -> void:
	var p: Node3D = Wanted.player
	if p == null:
		return
	if p.in_vehicle != null and not s.get("vehicle_ok", false):
		return
	var tp: Variant = target_position()
	if tp == null:
		return
	var d := Vector2(p.global_position.x - tp.x, p.global_position.z - tp.z).length()
	if d <= float(s.get("radius", 4.0)):
		_complete_step()


func _update_subtitles(delta: float) -> void:
	if _say_timer > 0.0:
		_say_timer -= delta
		return
	if _say_queue.is_empty():
		return
	var line: Array = _say_queue.pop_front()
	var text := str(line[1])
	var dur := clampf(1.6 + text.length() * 0.045, 2.2, 5.5)
	var clip: AudioStream = MissionData.voice_for(str(line[0]), text)
	if clip:
		dur = clip.get_length() + 0.15 if line[0] in MissionData.MANIFESTS else maxf(dur, clip.get_length() + 0.15)
	_say_timer = dur
	subtitle.emit(str(line[0]), text, dur)
