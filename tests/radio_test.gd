extends SceneTree
## Live radio verification (needs ffmpeg + network). Run in real time, NOT with --fixed-fps:
##   godot --headless --path . -s tests/radio_test.gd
## Checks that decoded audio of WHMH-FM reaches the game's audio bus, that controls and
## tuning drive real playback, that reconnects never block frames, and nothing outlives quit.

var fails := 0
var worst_frame_ms := 0.0
var _last_ms := 0


func check(c: bool, msg: String) -> void:
	print(("PASS  " if c else "FAIL  ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _wait(sec: float, cond: Callable = Callable()) -> bool:
	var end := Time.get_ticks_msec() + int(sec * 1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame
		var now := Time.get_ticks_msec()
		if _last_ms > 0:
			worst_frame_ms = maxf(worst_frame_ms, float(now - _last_ms))
		_last_ms = now
		if cond.is_valid() and cond.call():
			return true
	return not cond.is_valid()


func _rms(r: Object) -> float:
	var n: int = r.capture.get_frames_available()
	if n <= 0:
		return 0.0
	var buf: PackedVector2Array = r.capture.get_buffer(n)
	var acc := 0.0
	for f in buf:
		acc += f.x * f.x + f.y * f.y
	return sqrt(acc / (buf.size() * 2.0))


func _stream_procs() -> int:
	var out: Array = []
	OS.execute("pgrep", ["-P", str(OS.get_process_id()), "-f", "securenetsystems.net/WHM[H]"], out)
	var txt := String(out[0] if out.size() > 0 else "").strip_edges()
	return 0 if txt == "" else txt.split("\n").size()


func _run() -> void:
	var r: RadioPlayer = RadioPlayer.new()
	r.persist = false
	r.capture_enabled = true
	root.add_child(r)
	check(r.state == RadioPlayer.State.OFF and _stream_procs() == 0, "radio starts off with no stream process")
	check(RadioPlayer.STREAM_URL == "https://ice5.securenetsystems.net/WHMH" and absf(RadioPlayer.STATION_FREQ - 101.7) < 0.01, "stream URL and 101.7 MHz configured")

	# --- live playback reaches the audio bus
	worst_frame_ms = 0.0
	r.set_enabled(true)
	await process_frame
	check(r.state == RadioPlayer.State.CONNECTING or r.state == RadioPlayer.State.BUFFERING, "enable -> connecting without blocking")
	check(await _wait(25.0, func() -> bool: return r.state == RadioPlayer.State.PLAYING), "stream reaches PLAYING (state %d, err '%s')" % [r.state, r.last_error])
	await _wait(3.0)
	var rms := _rms(r)
	var peak := maxf(AudioServer.get_bus_peak_volume_left_db(AudioServer.get_bus_index("Radio"), 0), AudioServer.get_bus_peak_volume_right_db(AudioServer.get_bus_index("Radio"), 0))
	print("bytes=%d frames_pushed=%d rms=%.4f peak_db=%.1f worst_frame=%.0fms" % [r.bytes_received, r.frames_pushed, rms, peak, worst_frame_ms])
	check(r.bytes_received > 100000, "decoded PCM received from ffmpeg (%d bytes)" % r.bytes_received)
	check(r.frames_pushed > 44100 * 2, "frames pushed into the generator (%d)" % r.frames_pushed)
	check(rms > 0.003, "audio energy captured on the Radio bus (rms %.4f)" % rms)
	check(worst_frame_ms < 250.0, "no gameplay frame blocked while connecting/playing (worst %.0f ms)" % worst_frame_ms)
	check(_stream_procs() >= 1, "ffmpeg stream process is running")

	# --- volume
	r.set_volume(0.0)
	await _wait(0.6)
	_rms(r)
	await _wait(0.6)
	check(_rms(r) < 0.0005 or AudioServer.is_bus_mute(AudioServer.get_bus_index("Radio")), "volume 0 silences the bus")
	r.set_volume(0.5)
	check(absf(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Radio")) - linear_to_db(0.5)) < 0.1 and not AudioServer.is_bus_mute(AudioServer.get_bus_index("Radio")), "volume 0.5 applied to the bus")
	r.set_volume(0.8)

	# --- tuning is real
	r.tune(99.1)
	await _wait(1.0)
	check(r.state == RadioPlayer.State.STATIC and r._pid < 0, "tuning away stops the stream and plays static")
	check(await _wait(3.0, func() -> bool: return _stream_procs() == 0), "no ffmpeg left after tuning away")
	_rms(r)
	await _wait(0.8)
	check(_rms(r) > 0.002, "static audible off-station")
	r.tune(101.7)
	check(await _wait(25.0, func() -> bool: return r.state == RadioPlayer.State.PLAYING), "tuning back to 101.7 resumes live audio")
	r.tune_step(1)
	check(absf(r.frequency - 101.9) < 0.01 and r.state == RadioPlayer.State.STATIC, "tune up -> 101.9 static")
	r.tune_step(-1)
	check(absf(r.frequency - 101.7) < 0.01, "tune down -> 101.7")
	check(await _wait(25.0, func() -> bool: return r.state == RadioPlayer.State.PLAYING), "live again after stepping back")

	# --- reconnect: kill the decoder under it
	worst_frame_ms = 0.0
	var pid0: int = r._pid
	OS.execute("kill", ["-9", str(pid0)])
	await process_frame
	check(await _wait(5.0, func() -> bool: return r.state == RadioPlayer.State.RECONNECTING or r._pid != pid0), "decoder death detected")
	check(await _wait(30.0, func() -> bool: return r.state == RadioPlayer.State.PLAYING and r._pid != pid0), "automatic reconnect to live audio (reconnects=%d)" % r.reconnects)
	check(worst_frame_ms < 250.0, "reconnect never blocked a frame (worst %.0f ms)" % worst_frame_ms)

	# --- off stops streaming
	r.set_enabled(false)
	check(r.state == RadioPlayer.State.OFF, "off -> OFF")
	check(await _wait(3.0, func() -> bool: return _stream_procs() == 0), "off kills the stream process")
	var b0: int = r.bytes_received
	await _wait(1.5)
	check(r.bytes_received == b0, "no data after off")

	# --- offline server: backoff, no blocking
	var r2: RadioPlayer = RadioPlayer.new()
	r2.persist = false
	r2.url = "http://127.0.0.1:9/none"
	root.add_child(r2)
	worst_frame_ms = 0.0
	r2.set_enabled(true)
	check(await _wait(15.0, func() -> bool: return r2.state == RadioPlayer.State.RECONNECTING and r2.reconnects >= 1), "dead server -> RECONNECTING with back-off (retry %.1fs)" % r2.retry_in)
	check(worst_frame_ms < 250.0, "offline retry loop never blocks (worst %.0f ms)" % worst_frame_ms)
	check(r2.status_text().begins_with("Reconnecting"), "status text shows reconnecting")
	r2.queue_free()
	await process_frame
	var r3: RadioPlayer = RadioPlayer.new()
	r3.persist = false
	r3.ffmpeg_path = "/nonexistent/ffmpeg"
	root.add_child(r3)
	r3.set_enabled(true)
	check(r3.state == RadioPlayer.State.UNAVAILABLE, "missing ffmpeg -> UNAVAILABLE, game continues")
	r3.queue_free()
	await process_frame

	# --- leaving the tree (quit) stops everything
	r.set_enabled(true)
	check(await _wait(25.0, func() -> bool: return r.state == RadioPlayer.State.PLAYING), "re-enabled and live")
	r.queue_free()
	await process_frame
	check(await _wait(3.0, func() -> bool: return _stream_procs() == 0), "freeing the radio (quit) leaves no stream process")
	print("RESULT: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)
