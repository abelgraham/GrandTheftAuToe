class_name RadioPlayer
extends Node
## Live internet radio for WHMH-FM "Rockin' 101" (101.7 MHz).
##
## Godot cannot decode AAC/ICY streams, so an external `ffmpeg` process downloads and
## decodes https://ice5.securenetsystems.net/WHMH to raw 44.1 kHz stereo PCM on its stdout.
## A worker thread reads that pipe and converts it to float frames; the main thread only
## moves ready frames into an AudioStreamGenerator, so network or decoder stalls never
## block gameplay. A watchdog restarts ffmpeg with exponential back-off when it exits or
## stops delivering data. Turning the radio off, tuning away, or leaving the tree kills it.
##
## Tuning is real: only 101.7 plays the stream; any other FM frequency plays static.

enum State { OFF, CONNECTING, BUFFERING, PLAYING, RECONNECTING, STATIC, UNAVAILABLE }

signal state_changed(state: int)
signal tuned(freq: float)

const STREAM_URL := "https://ice5.securenetsystems.net/WHMH"
const STATION_FREQ := 101.7
const FREQ_MIN := 88.1
const FREQ_MAX := 107.9
const FREQ_STEP := 0.2
const BUS_NAME := "Radio"
const RATE := 44100
const CHUNK_FRAMES := 1024
const PREBUFFER_SEC := 0.8
const MAX_QUEUE_SEC := 8.0
const TRIM_QUEUE_SEC := 3.0
const STALL_SEC := 8.0
const BACKOFF_MIN := 1.0
const BACKOFF_MAX := 30.0
const SETTINGS_PATH := "user://radio.cfg"

# Text mirrored onto every car's dashboard display.
static var display_text := "101.7"

var enabled := false
var volume := 0.7
var frequency := STATION_FREQ
var state: int = State.OFF
var url := STREAM_URL
var ffmpeg_path := "ffmpeg"
var persist := true
var capture_enabled := false          # tests: tap the radio bus with AudioEffectCapture
var capture: AudioEffectCapture

# diagnostics (read by the HUD and tests)
var bytes_received := 0
var frames_pushed := 0
var reconnects := 0
var last_error := ""
var retry_in := 0.0

var _web_audio: JavaScriptObject
var _pid := -1
var _pipe: FileAccess
var _err: FileAccess
var _thread: Thread
var _old_threads: Array[Thread] = []
var _mutex := Mutex.new()
var _queue: Array[PackedVector2Array] = []
var _queue_frames := 0
var _keep_reading := false
var _last_data_msec := 0
var _backoff := BACKOFF_MIN
var _retry_at_msec := 0
var _bus := -1
var _player: AudioStreamPlayer
var _capacity := 0
var _playback: AudioStreamGeneratorPlayback
var _static_player: AudioStreamPlayer
var _starved_msec := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # the radio keeps playing while paused
	add_to_group("radio")
	_make_bus()
	_make_players()
	if persist:
		_load_settings()
	_apply_volume()
	_publish()


func _exit_tree() -> void:
	_shutdown()
	if _bus >= 0 and _bus < AudioServer.bus_count and AudioServer.get_bus_name(_bus) == BUS_NAME:
		AudioServer.remove_bus(_bus)
	_bus = -1


# ----------------------------------------------------------------- control
func is_on_station() -> bool:
	return absf(frequency - STATION_FREQ) < 0.05


func set_enabled(on: bool) -> void:
	if on == enabled:
		return
	enabled = on
	_save_settings()
	if on:
		_apply_tuning()
	else:
		_stop_stream()
		_static_player.stop()
		_player.stop()
		_set_state(State.OFF)


func toggle() -> void:
	set_enabled(not enabled)


func set_volume(v: float) -> void:
	volume = clampf(v, 0.0, 1.0)
	_apply_volume()
	_save_settings()


func nudge_volume(delta: float) -> void:
	set_volume(snappedf(volume + delta, 0.05))


func tune(freq: float) -> void:
	frequency = snappedf(clampf(freq, FREQ_MIN, FREQ_MAX), 0.1)
	_save_settings()
	tuned.emit(frequency)
	if enabled:
		_apply_tuning()
	_publish()


func tune_step(dir: int) -> void:
	var f := frequency + FREQ_STEP * dir
	if f > FREQ_MAX + 0.01:
		f = FREQ_MIN
	elif f < FREQ_MIN - 0.01:
		f = FREQ_MAX
	tune(f)


func status_text() -> String:
	match state:
		State.OFF:
			return "OFF"
		State.CONNECTING:
			return "Connecting..."
		State.BUFFERING:
			return "Buffering..."
		State.PLAYING:
			return "LIVE"
		State.RECONNECTING:
			return "Reconnecting in %ds" % int(ceil(retry_in))
		State.STATIC:
			return "Static - tune to %s" % GameConfig.STATION_FREQ
		State.UNAVAILABLE:
			return "Unavailable (%s)" % last_error
	return ""


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("radio_toggle"):
		toggle()
	elif event.is_action_pressed("radio_tune_up"):
		tune_step(1)
	elif event.is_action_pressed("radio_tune_down"):
		tune_step(-1)
	elif event.is_action_pressed("radio_vol_up"):
		nudge_volume(0.1)
	elif event.is_action_pressed("radio_vol_down"):
		nudge_volume(-0.1)


# ---------------------------------------------------------------- plumbing
func _make_bus() -> void:
	_bus = AudioServer.get_bus_index(BUS_NAME)
	if _bus < 0:
		AudioServer.add_bus()
		_bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(_bus, BUS_NAME)
		AudioServer.set_bus_send(_bus, "Master")
	if capture_enabled:
		capture = AudioEffectCapture.new()
		capture.buffer_length = 2.0
		AudioServer.add_bus_effect(_bus, capture)


func _make_players() -> void:
	_player = AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = 1.5
	_player.stream = gen
	_player.bus = BUS_NAME
	add_child(_player)
	_static_player = AudioStreamPlayer.new()
	_static_player.stream = _make_static()
	_static_player.volume_db = -10.0
	_static_player.bus = BUS_NAME
	add_child(_static_player)


func _make_static() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1017
	var n := 22050
	var data := PackedByteArray()
	data.resize(n * 2)
	var lp := 0.0
	for i in n:
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.6)
		data.encode_s16(i * 2, int(clampf(lp * 0.5, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.stereo = false
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = n
	return w


func _apply_volume() -> void:
	if _web_audio != null:
		_web_audio.volume = volume
	if _bus < 0:
		return
	AudioServer.set_bus_volume_db(_bus, linear_to_db(maxf(volume, 0.0001)) if volume > 0.0 else -80.0)
	AudioServer.set_bus_mute(_bus, volume <= 0.0)


func _apply_tuning() -> void:
	if is_on_station():
		_static_player.stop()
		if _pid < 0:
			_backoff = BACKOFF_MIN
			_start_stream()
	else:
		_stop_stream()
		_player.stop()
		_static_player.play()
		_set_state(State.STATIC)
	_publish()


func _set_state(s: int) -> void:
	if s == state:
		return
	state = s
	state_changed.emit(s)
	_publish()


## Mirrors tuning/state onto each car's dashboard display.
func _publish() -> void:
	var t := "%.1f" % frequency if enabled else "OFF"
	if t != display_text:
		display_text = t
	if is_inside_tree():
		get_tree().call_group("vehicles", "set_radio_display", display_text)


# ------------------------------------------------------------------ stream
var _dead := false


func _start_stream() -> void:
	_stop_stream()
	if state != State.RECONNECTING:
		_set_state(State.CONNECTING)
	if OS.has_feature("web"):
		# Browser builds cannot launch the native decoder.
		_web_audio = JavaScriptBridge.create_object("Audio")
		_web_audio.volume = volume
		_web_audio.src = url
		_web_audio.play()
		_last_data_msec = Time.get_ticks_msec()
		return
	var args := PackedStringArray([
		"-hide_banner", "-loglevel", "error", "-nostdin",
		"-rw_timeout", "10000000", "-user_agent", "StCloudGame/1.0",
		"-probesize", "65536", "-analyzeduration", "1000000",
		"-i", url, "-vn", "-f", "s16le", "-ac", "2", "-ar", str(RATE), "-",
	])
	if ffmpeg_path.is_absolute_path() and not FileAccess.file_exists(ffmpeg_path):
		last_error = "ffmpeg not found"
		_set_state(State.UNAVAILABLE)
		return
	# A nonblocking read returns empty before the first packet, just like EOF.
	# Only the worker reads stdout. Let it wait for actual samples.
	var info := OS.execute_with_pipe(ffmpeg_path, args, true)
	if info.is_empty():
		last_error = "ffmpeg not found"
		_set_state(State.UNAVAILABLE)  # permanent: nothing to retry until the player re-tunes
		return
	_pid = int(info["pid"])
	_dead = false
	_pipe = info["stdio"]
	_err = info["stderr"]
	_last_data_msec = Time.get_ticks_msec()
	_mutex.lock()
	_queue.clear()
	_queue_frames = 0
	_keep_reading = true
	_mutex.unlock()
	_thread = Thread.new()
	_thread.start(_reader.bind(_pipe))
	if _player.stream is AudioStreamGenerator:
		_player.play()
		_playback = _player.get_stream_playback() as AudioStreamGeneratorPlayback
		_capacity = _playback.get_frames_available()
	_starved_msec = Time.get_ticks_msec()


## Worker thread: blocking pipe reads -> float frames. Never touches the scene tree.
func _reader(pipe: FileAccess) -> void:
	var carry := PackedByteArray()
	var want := CHUNK_FRAMES * 4
	while true:
		_mutex.lock()
		var go := _keep_reading
		_mutex.unlock()
		if not go:
			break
		var got := pipe.get_buffer(want)
		if got.is_empty():
			OS.delay_msec(15)  # engine pipes are non-blocking; the main thread detects EOF/death
			continue
		carry.append_array(got)
		var frames := carry.size() / 4
		if frames <= 0:
			continue
		var out := PackedVector2Array()
		out.resize(frames)
		for i in frames:
			out[i] = Vector2(carry.decode_s16(i * 4), carry.decode_s16(i * 4 + 2)) / 32768.0
		carry = carry.slice(frames * 4)
		_mutex.lock()
		_queue.append(out)
		_queue_frames += frames
		bytes_received += frames * 4
		_last_data_msec = Time.get_ticks_msec()
		_mutex.unlock()


func _stop_stream() -> void:
	if _web_audio != null:
		_web_audio.pause()
		_web_audio.removeAttribute("src")
		_web_audio.load()
		_web_audio = null
	_mutex.lock()
	_keep_reading = false
	_mutex.unlock()
	if _pid > 0:
		# ffmpeg traps SIGTERM and can linger while blocked on the network, so hard-kill it
		OS.execute("kill", PackedStringArray(["-9", str(_pid)]))
		OS.kill(_pid)  # reaps the child
	if _thread != null:
		_old_threads.append(_thread)
		_thread = null
	_pid = -1
	_pipe = null
	_err = null
	_playback = null
	_mutex.lock()
	_queue.clear()
	_queue_frames = 0
	_mutex.unlock()


## Final cleanup on exit: the process is already killed, so the join is immediate.
func _shutdown() -> void:
	_stop_stream()
	var deadline := Time.get_ticks_msec() + 1500
	for t in _old_threads:
		while t.is_alive() and Time.get_ticks_msec() < deadline:
			OS.delay_msec(5)
		if not t.is_alive():
			t.wait_to_finish()
	_old_threads.clear()


func _reap_threads() -> void:
	for i in range(_old_threads.size() - 1, -1, -1):
		if not _old_threads[i].is_alive():
			_old_threads[i].wait_to_finish()
			_old_threads.remove_at(i)


func _process(delta: float) -> void:
	_reap_threads()
	if not enabled or state == State.UNAVAILABLE:
		return
	if not is_on_station():
		return
	var now := Time.get_ticks_msec()
	if _web_audio != null:
		if _web_audio.error != null and int(_web_audio.error.code) == 4:
			last_error = "AAC unsupported"
			_stop_stream()
			_set_state(State.UNAVAILABLE)
		elif _web_audio.error != null or _web_audio.ended or now - _last_data_msec > 20000:
			_stop_stream()
			_retry_at_msec = now + int(_backoff * 1000)
			_backoff = minf(_backoff * 2.0, BACKOFF_MAX)
			_set_state(State.RECONNECTING)
		elif not _web_audio.paused and _web_audio.readyState >= 3:
			_last_data_msec = now
			_backoff = BACKOFF_MIN
			_set_state(State.PLAYING)
		elif _web_audio.paused and now - _last_data_msec > 3000:
			last_error = "press T twice"
			_stop_stream()
			_set_state(State.UNAVAILABLE)
		else:
			_set_state(State.BUFFERING)
		return
	if _pid < 0:
		retry_in = maxf(0.0, (_retry_at_msec - now) / 1000.0)
		if retry_in <= 0.0:
			_start_stream()
		return
	# the decoder died or stopped delivering: schedule a reconnect without blocking
	if not _dead:
		_dead = not OS.is_process_running(_pid)  # waitpid reaps once; never ask again
	var dead := _dead
	var limit := STALL_SEC * (2.5 if state == State.CONNECTING or state == State.RECONNECTING else 1.0)
	var stalled := (now - _last_data_msec) > limit * 1000.0
	if dead or stalled:
		_mutex.lock()
		var pending := _queue_frames
		_mutex.unlock()
		if dead and pending > 0 and state == State.PLAYING:
			_pump()  # drain what was already decoded before reconnecting
			return
		if dead:
			last_error = "decoder exited"
			_pid = -1
		elif stalled:
			last_error = "stream stalled"
		_stop_stream()
		_player.stop()
		reconnects += 1
		_retry_at_msec = now + int(_backoff * 1000.0)
		retry_in = _backoff
		_backoff = minf(_backoff * 2.0, BACKOFF_MAX)
		_set_state(State.RECONNECTING)
		return
	_pump()


## Moves decoded frames into the generator without ever waiting.
func _pump() -> void:
	if _playback == null:
		return
	var cap := _capacity
	_mutex.lock()
	if _queue_frames > int(MAX_QUEUE_SEC * RATE):  # too far behind live: drop the oldest audio
		while _queue_frames > int(TRIM_QUEUE_SEC * RATE) and not _queue.is_empty():
			_queue_frames -= _queue[0].size()
			_queue.remove_at(0)
	var ready := state == State.PLAYING or _queue_frames + (cap - _playback.get_frames_available()) >= int(PREBUFFER_SEC * RATE)
	var has_data := _queue_frames > 0
	if ready:
		while not _queue.is_empty() and _playback.get_frames_available() >= _queue[0].size():
			var chunk: PackedVector2Array = _queue[0]
			_queue.remove_at(0)
			_queue_frames -= chunk.size()
			_playback.push_buffer(chunk)
			frames_pushed += chunk.size()
	var buffered := cap - _playback.get_frames_available()
	_mutex.unlock()
	var now := Time.get_ticks_msec()
	if not ready:
		if has_data and state != State.BUFFERING:
			_set_state(State.BUFFERING)
	elif buffered > 800:
		_starved_msec = now
		if state != State.PLAYING:
			_backoff = BACKOFF_MIN
			_set_state(State.PLAYING)
	elif state == State.PLAYING and now - _starved_msec > 400:
		_set_state(State.BUFFERING)  # underrun: refill before resuming


# ---------------------------------------------------------------- settings
func _load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) != OK:
		return
	volume = clampf(float(cf.get_value("radio", "volume", volume)), 0.0, 1.0)
	frequency = clampf(float(cf.get_value("radio", "frequency", frequency)), FREQ_MIN, FREQ_MAX)
	_pending_enabled = bool(cf.get_value("radio", "enabled", true))


var _pending_enabled := true


## Called once by the game: applies the remembered on/off state and starts playback.
func start(auto_connect: bool) -> void:
	var want := _pending_enabled if auto_connect else false
	if want:
		enabled = false
		set_enabled(true)


func _save_settings() -> void:
	if not persist:
		return
	var cf := ConfigFile.new()
	cf.set_value("radio", "enabled", enabled)
	cf.set_value("radio", "volume", volume)
	cf.set_value("radio", "frequency", frequency)
	cf.save(SETTINGS_PATH)
