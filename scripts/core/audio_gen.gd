class_name AudioGen
extends RefCounted
## Procedural placeholder audio (original, no external assets).

const RATE := 22050


static func _make(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w


static var _motor_loop: AudioStreamWAV


static func engine() -> AudioStreamWAV:
	if _motor_loop != null:
		return _motor_loop
	# Four seconds of overlapping combustion pulses. Wrap each decay across
	# the loop boundary so the exhaust never cuts off at the seam.
	var rng := RandomNumberGenerator.new()
	rng.seed = 1017
	var samples := PackedFloat32Array()
	samples.resize(RATE * 4)
	var strengths := [1.0, 0.84, 0.94, 0.78]
	for beat in 160:
		var start := roundi(beat * RATE / 40.0 + 14.0 * sin(TAU * beat / 32.0) + rng.randf_range(-5, 5))
		var power := float(strengths[beat % 4]) * rng.randf_range(0.88, 1.1)
		var air := 0.0
		for i in int(RATE * 0.115):
			var t := float(i) / RATE
			air = lerpf(air, rng.randf_range(-1, 1), 0.18)
			var rumble := 0.42 * sin(TAU * 79.0 * t) * exp(-38.0 * t)
			var exhaust := (0.26 * sin(TAU * 126.0 * t) + 0.3 * air) * exp(-85.0 * t)
			samples[posmod(start + i, samples.size())] += power * (rumble + exhaust) * (1.0 - exp(-1600.0 * t))
	_motor_loop = _make(samples, true)
	return _motor_loop


static func siren() -> AudioStreamWAV:
	var n := RATE * 2
	var s := PackedFloat32Array()
	s.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := 700.0 + 300.0 * (0.5 + 0.5 * sin(TAU * t * 1.0 - PI / 2.0))
		phase += TAU * f / RATE
		s[i] = 0.18 * signf(sin(phase))
	return _make(s, true)


static func bark() -> AudioStreamWAV:
	var n := int(RATE * 0.28)
	var s := PackedFloat32Array()
	s.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var env := exp(-t * 12.0)
		var f := 420.0 - 700.0 * t
		phase += TAU * f / RATE
		s[i] = (0.5 * signf(sin(phase)) + randf_range(-0.25, 0.25)) * env
	return _make(s, false)


static func blip() -> AudioStreamWAV:
	var n := int(RATE * 0.05)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		s[i] = 0.25 * sin(TAU * 880.0 * t) * (1.0 - float(i) / n)
	return _make(s, false)


static func music() -> AudioStreamWAV:
	# Short moody bass loop: a minor-key riff, 8 steps at ~84 bpm.
	var notes := [55.0, 55.0, 65.4, 55.0, 49.0, 49.0, 58.3, 65.4]
	var step := 0.36
	var n := int(RATE * step * notes.size())
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		var idx := int(t / step) % notes.size()
		var lt := fmod(t, step)
		var env := exp(-lt * 4.0)
		var f: float = notes[idx]
		s[i] = (sin(TAU * f * t) * 0.5 + sin(TAU * f * 2.0 * t) * 0.15) * env * 0.45
	return _make(s, true)
