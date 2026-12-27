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


# ---------------------------------------------------------------- supercar voices
static var _gt_loop: AudioStreamWAV
static var _whoosh_loop: AudioStreamWAV
static var _squeal_loop: AudioStreamWAV
static var _pop_one: AudioStreamWAV


## Supercar engine: one 110 Hz firing cycle built from harmonics (hard, high-revving, 8 cylinders
## with uneven firing), tiled for an exact whole number of cycles so the loop is seamless at any
## pitch_scale. Intake noise rides on top. Cheap to generate (web-safe): one cycle of maths.
static func engine_gt() -> AudioStreamWAV:
	if _gt_loop != null:
		return _gt_loop
	var f0 := 110.0
	var cyc := int(round(RATE / f0))   # 200 samples
	var cycles := 55
	var one := PackedFloat32Array()
	one.resize(cyc)
	for i in cyc:
		var ph := TAU * float(i) / cyc
		var v := 0.0
		for h in range(1, 13):
			var amp := 1.0 / pow(float(h), 0.85)
			if h % 2 == 0:
				amp *= 1.15   # exhaust-note bite
			v += amp * sin(ph * h + 0.6 * sin(ph * 2.0) * (1.0 if h < 4 else 0.0))
		one[i] = v * 0.16
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	var out := PackedFloat32Array()
	out.resize(cyc * cycles)
	var air := 0.0
	var pat := [1.0, 0.82, 0.95, 0.78, 0.9, 0.86, 1.0, 0.8]
	for c in cycles:
		var amp: float = pat[c % 8] * rng.randf_range(0.93, 1.05)
		for i in cyc:
			air = lerpf(air, rng.randf_range(-1, 1), 0.35)
			out[c * cyc + i] = amp * one[i] + 0.05 * air
	_gt_loop = _make(out, true)
	return _gt_loop


## Turbo / intake whoosh: low-passed noise with a slow flutter, crossfaded at the seam.
static func whoosh() -> AudioStreamWAV:
	if _whoosh_loop != null:
		return _whoosh_loop
	var n := RATE
	var rng := RandomNumberGenerator.new()
	rng.seed = 808
	var raw := PackedFloat32Array()
	raw.resize(n)
	var a := 0.0
	var b := 0.0
	for i in n:
		a = lerpf(a, rng.randf_range(-1, 1), 0.22)
		b = lerpf(b, a, 0.35)
		raw[i] = b * (0.7 + 0.3 * sin(TAU * 7.0 * float(i) / n)) * 1.6
	var fade := RATE / 10
	var s := PackedFloat32Array()
	s.resize(n - fade)
	for i in n - fade:
		s[i] = raw[i]
	for i in fade:   # fade the tail into the head so the loop has no click
		var t := float(i) / fade
		s[i] = raw[i] * t + raw[n - fade + i] * (1.0 - t)
	_whoosh_loop = _make(s, true)
	return _whoosh_loop


## Tyre squeal: 1.5 kHz + 2.25 kHz tones with scrub noise and a stick-slip flutter (whole cycles).
static func squeal() -> AudioStreamWAV:
	if _squeal_loop != null:
		return _squeal_loop
	var n := RATE
	var rng := RandomNumberGenerator.new()
	rng.seed = 33
	var s := PackedFloat32Array()
	s.resize(n)
	var a := 0.0
	for i in n:
		var t := float(i) / RATE
		a = lerpf(a, rng.randf_range(-1, 1), 0.5)
		var flutter := 0.75 + 0.25 * sin(TAU * 13.0 * t)
		s[i] = (0.2 * sin(TAU * 1500.0 * t + 2.0 * sin(TAU * 5.0 * t)) + 0.1 * sin(TAU * 2250.0 * t) + 0.12 * a) * flutter
	_squeal_loop = _make(s, true)
	return _squeal_loop


static var _prop_loop: AudioStreamWAV
static var _rotor_loop: AudioStreamWAV


## Bush plane: a lazy radial engine under a propeller's blade buzz. Every tone completes whole cycles
## in the two seconds, so the loop has no seam.
static func propeller() -> AudioStreamWAV:
	if _prop_loop != null:
		return _prop_loop
	var rng := RandomNumberGenerator.new()
	rng.seed = 185
	var s := PackedFloat32Array()
	s.resize(RATE * 2)
	var air := 0.0
	for i in s.size():
		var t := float(i) / RATE
		var blade := 0.0
		for h in range(1, 9):   # 52 Hz blade pass and its overtones
			blade += sin(TAU * 52.0 * h * t + h * h * 0.7) / pow(float(h), 1.15)
		var fire := sin(TAU * 39.0 * t) + 0.5 * sin(TAU * 78.0 * t + 1.3)
		air = lerpf(air, rng.randf_range(-1, 1), 0.2)
		var chop := 0.75 + 0.25 * sin(TAU * 52.0 * t)
		var lope := 1.0 + 0.08 * sin(TAU * 6.5 * t)
		s[i] = (0.2 * blade + 0.16 * fire + 0.16 * air * chop) * lope
	_prop_loop = _make(s, true)
	return _prop_loop


## Helicopter: eleven blade slaps a second, a soft turbine whine behind them.
static func rotor() -> AudioStreamWAV:
	if _rotor_loop != null:
		return _rotor_loop
	var rng := RandomNumberGenerator.new()
	rng.seed = 206
	var s := PackedFloat32Array()
	s.resize(RATE * 2)
	var low := 0.0
	for i in s.size():
		var t := float(i) / RATE
		var phase := fposmod(t * 11.0, 1.0)
		var slap := exp(-7.0 * phase) * (1.0 - exp(-90.0 * phase))
		low = lerpf(low, rng.randf_range(-1, 1), 0.09)
		var thump := sin(TAU * 55.0 * t) * 0.55 + low * 1.5
		var whine := 0.035 * sin(TAU * 410.0 * t) + 0.02 * sin(TAU * 823.0 * t)
		s[i] = thump * slap * 0.85 + low * 0.18 + whine
	_rotor_loop = _make(s, true)
	return _rotor_loop


## One exhaust pop / crackle (not looped).
static func pop() -> AudioStreamWAV:
	if _pop_one != null:
		return _pop_one
	var n := int(RATE * 0.16)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		s[i] = (0.7 * rng.randf_range(-1, 1) * exp(-60.0 * t) + 0.6 * sin(TAU * 95.0 * t) * exp(-30.0 * t)) * (1.0 - exp(-3000.0 * t))
	_pop_one = _make(s, false)
	return _pop_one


# ---------------------------------------------------------------- feel: steps, doors, weather, guns
static var _cache: Dictionary = {}


## Short filtered-noise burst with an optional body tone. `lp` is the low-pass coefficient (1 = bright).
static func _burst(key: String, secs: float, lp: float, decay: float, tone: float, tone_amp: float, noise_amp: float, grain := 0.0) -> AudioStreamWAV:
	if _cache.has(key):
		return _cache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var n := int(RATE * secs)
	var s := PackedFloat32Array()
	s.resize(n)
	var a := 0.0
	var g := 1.0
	for i in n:
		var t := float(i) / RATE
		a = lerpf(a, rng.randf_range(-1, 1), lp)
		if grain > 0.0 and i % 90 == 0:
			g = 1.0 - grain * rng.randf()   # crunching snow: uneven little grains
		s[i] = (a * noise_amp * g + tone_amp * sin(TAU * tone * t)) * exp(-decay * t) * (1.0 - exp(-900.0 * t)) * (1.0 - float(i) / n)
	_cache[key] = _make(s, false)
	return _cache[key]


static func step(surface: String, variant: int) -> AudioStreamWAV:
	match surface:
		"wood":   # hollow knock of boards
			return _burst("wood%d" % variant, 0.12, 0.12, 38.0, 115.0 + variant * 14.0, 0.45, 0.8)
		"hard":   # cleared pavement and concrete: a sharp, bright click of the heel
			return _burst("hard%d" % variant, 0.07, 0.3, 85.0, 420.0 + variant * 45.0, 0.3, 0.55)
		"road":   # plowed asphalt: a duller slap with grit and road salt under it
			return _burst("road%d" % variant, 0.11, 0.85, 34.0, 120.0 + variant * 12.0, 0.18, 0.7, 0.35)
	return _burst("snow%d" % variant, 0.2, 0.55, 14.0, 62.0, 0.1, 0.8, 0.9)   # snow: a long soft crunch


static var _tyre := {}


## Rolling noise under a car: packed snow creaks and crunches, asphalt hisses, concrete hums.
static func tyres(surface: String) -> AudioStreamWAV:
	if _tyre.has(surface):
		return _tyre[surface]
	var rng := RandomNumberGenerator.new()
	rng.seed = 4040
	var s := PackedFloat32Array()
	s.resize(RATE)
	var low := 0.0
	var grain := 0.0
	for i in s.size():
		var t := float(i) / RATE
		var white := rng.randf_range(-1, 1)
		match surface:
			"snow":
				if rng.randf() < 0.004:
					grain = rng.randf_range(0.5, 1.0)
				grain *= 0.992
				low = lerpf(low, white, 0.16)
				s[i] = low * (0.45 + grain * 1.5)
			"road":
				low = lerpf(low, white, 0.5)
				s[i] = (white - low) * 0.22 + low * 0.18
			_:
				low = lerpf(low, white, 0.08)
				s[i] = low * 0.9 + 0.07 * sin(TAU * 96.0 * t)
	for i in 1500:   # blend the tail into the head so the loop does not click
		var k := float(i) / 1500.0
		s[i] = s[i] * k + s[s.size() - 1500 + i] * (1.0 - k)
	s.resize(s.size() - 1500)
	_tyre[surface] = _make(s, true)
	return _tyre[surface]


static func thud() -> AudioStreamWAV:
	return _burst("thud", 0.28, 0.08, 17.0, 68.0, 0.7, 1.4)


static func car_door() -> AudioStreamWAV:
	return _burst("car_door", 0.3, 0.2, 22.0, 92.0, 0.55, 1.0)


static func hit_tick() -> AudioStreamWAV:
	return _burst("tick", 0.07, 0.6, 60.0, 1250.0, 0.35, 0.25)


static func gunshot() -> AudioStreamWAV:
	return _burst("gunshot", 0.32, 0.4, 19.0, 85.0, 0.5, 1.6)


static func door() -> AudioStreamWAV:
	if _cache.has("door"):
		return _cache["door"]
	var n := int(RATE * 0.5)
	var s := PackedFloat32Array()
	s.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		ph += TAU * (340.0 + 190.0 * t + 25.0 * sin(TAU * 11.0 * t)) / RATE
		var creak := 0.09 * sin(ph) * signf(sin(TAU * 34.0 * t)) * maxf(sin(PI * minf(t / 0.32, 1.0)), 0.0)
		var latch := 0.4 * sin(TAU * 110.0 * t) * exp(-35.0 * maxf(t - 0.34, 0.0)) if t > 0.34 else 0.0
		s[i] = creak + latch * (1.0 - float(i) / n)
	_cache["door"] = _make(s, false)
	return _cache["door"]


## Looping noise bed, tail crossfaded into the head. `gust` swells it slowly (whole cycles per loop).
static func _bed(key: String, secs: float, lp: float, amp: float, gust: float, hum: float) -> AudioStreamWAV:
	if _cache.has(key):
		return _cache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var n := int(RATE * secs)
	var fade := RATE / 4
	var raw := PackedFloat32Array()
	raw.resize(n + fade)
	var a := 0.0
	var b := 0.0
	for i in n + fade:
		a = lerpf(a, rng.randf_range(-1, 1), lp)
		b = lerpf(b, a, lp)
		var p := float(i % n) / n
		raw[i] = b * amp * (1.0 - gust + gust * (0.5 + 0.5 * sin(TAU * p * 2.0) * cos(TAU * p * 3.0))) + hum * sin(TAU * 60.0 * float(i % n) / RATE)
	var s := raw.slice(0, n)
	for i in fade:
		var t := float(i) / fade
		s[i] = raw[i] * t + raw[n + i] * (1.0 - t)
	_cache[key] = _make(s, true)
	return _cache[key]


static func wind() -> AudioStreamWAV:
	return _bed("wind", 6.0, 0.09, 2.6, 0.75, 0.0)


static func room_tone() -> AudioStreamWAV:
	return _bed("room", 3.0, 0.03, 1.2, 0.0, 0.05)
