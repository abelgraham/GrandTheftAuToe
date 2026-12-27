class_name AudioGen
extends RefCounted
## Procedural audio (original, no external assets). Everything is synthesised on first use and cached.
## Loops are built circularly (whole cycles, circular filters) so they have no seam, and every clip is
## levelled to a set loudness with a soft ceiling so nothing clips.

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


# ---------------------------------------------------------------- synthesis helpers
static func _buf(secs: float) -> PackedFloat32Array:
	var s := PackedFloat32Array()
	s.resize(int(RATE * secs))
	return s


static func _noise(n: int, seed_value: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		s[i] = rng.randf() * 2.0 - 1.0
	return s


## Two-pole band-pass (peak gain 1). `circ` runs in from the tail first, so a loop stays seamless.
static func _bp(x: PackedFloat32Array, hz: float, q: float, circ := false) -> PackedFloat32Array:
	var n := x.size()
	var w := TAU * hz / RATE
	var al := sin(w) / (2.0 * q)
	var b0 := al / (1.0 + al)
	var a1 := -2.0 * cos(w) / (1.0 + al)
	var a2 := (1.0 - al) / (1.0 + al)
	var out := PackedFloat32Array()
	out.resize(n)
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	for i in range(-mini(n, 1500) if circ else 0, n):
		var k := i if i >= 0 else n + i
		var v := x[k]
		var y := b0 * (v - x2) - a1 * y1 - a2 * y2
		x2 = x1
		x1 = v
		y2 = y1
		y1 = y
		out[k] = y
	return out


## One-pole low-pass at `hz`.
static func _lp(x: PackedFloat32Array, hz: float, circ := false) -> PackedFloat32Array:
	var n := x.size()
	var c := 1.0 - exp(-TAU * hz / RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var y := 0.0
	for i in range(-mini(n, 1500) if circ else 0, n):
		var k := i if i >= 0 else n + i
		y += c * (x[k] - y)
		out[k] = y
	return out


static func _mix(dst: PackedFloat32Array, src: PackedFloat32Array, gain: float) -> void:
	for i in mini(dst.size(), src.size()):
		dst[i] += src[i] * gain


## Lay `k` into `dst` at `at`. In a loop it wraps round the seam; in a one-shot it is cut off.
static func _add(dst: PackedFloat32Array, k: PackedFloat32Array, at: int, gain: float, wrap: bool) -> void:
	var n := dst.size()
	if wrap:
		var j := posmod(at, n)
		for i in k.size():
			dst[j] += k[i] * gain
			j += 1
			if j == n:
				j = 0
	else:
		for i in mini(k.size(), n - at):
			dst[at + i] += k[i] * gain


## A struck resonance: damped sine, optionally sliding from `hz` to `to_hz`.
static func _ping(hz: float, decay: float, amp := 1.0, to_hz := 0.0) -> PackedFloat32Array:
	var s := _buf(minf(5.0 / decay, 1.2))
	var n := s.size()
	var ph := 0.0
	var end := to_hz if to_hz > 0.0 else hz
	for i in n:
		var u := float(i) / n
		ph += TAU * lerpf(hz, end, u) / RATE
		s[i] = amp * sin(ph) * exp(-decay * i / RATE) * minf(1.0, i / 20.0) * (1.0 - u)
	return s


## A burst of band-limited noise with a fast attack and an exponential tail.
static func _puff(seed_value: int, secs: float, hz: float, q: float, decay: float, attack := 0.001) -> PackedFloat32Array:
	var s := _bp(_noise(int(RATE * secs), seed_value), hz, q)
	var n := s.size()
	for i in n:
		var t := float(i) / RATE
		s[i] *= minf(1.0, t / attack) * exp(-decay * t) * (1.0 - float(i) / n)
	return s


## Many tiny broken-off grains (snow, grit, crumpling metal, glass) between `from` and `to` seconds.
static func _grains(dst: PackedFloat32Array, seed_value: int, count: int, from: float, to: float, lo: float, hi: float, amp: float, wrap: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var kit: Array[PackedFloat32Array] = []
	for i in 7:
		kit.append(_puff(seed_value * 31 + i, 0.012, lo * pow(hi / lo, i / 6.0), 1.6, 380.0))
	for i in count:
		var v := rng.randf()
		_add(dst, kit[rng.randi() % 7], int(RATE * rng.randf_range(from, to)), amp * (0.25 + v * v * 1.5), wrap)


## Level to `rms_db` (loudest 100 ms for one-shots), take out DC, round off anything near full scale.
static func _done(s: PackedFloat32Array, loop: bool, rms_db: float, rate := RATE) -> AudioStreamWAV:
	var n := s.size()
	var mean := 0.0
	for v in s:
		mean += v
	mean /= n
	var win := n if loop else mini(n, rate / 10)
	var best := 0.0
	var at := 0
	while at < n:
		var e := 0.0
		var end := mini(at + win, n)
		for i in range(at, end):
			e += (s[i] - mean) * (s[i] - mean)
		best = maxf(best, e / win)
		at = end
	var gain := db_to_linear(rms_db) / maxf(sqrt(best), 0.000001)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	var fade := 0 if loop else mini(n / 4, 330)
	for i in n:
		var v := (s[i] - mean) * gain
		var a := absf(v)
		if a > 0.6:   # soft knee: approaches 0.95, never reaches it
			v = signf(v) * (0.6 + 0.35 * tanh((a - 0.6) / 0.35))
		if not loop:
			v *= minf(1.0, i / 12.0)
			if i >= n - fade:
				v *= float(n - 1 - i) / fade
		bytes.encode_s16(i * 2, int(v * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = n
	return w


static var _cache: Dictionary = {}
static var _motor_loop: AudioStreamWAV


## Road car. 50 firings a second at pitch 1 (the car scales this with revs): each is a thump down the
## exhaust with a rasp of gas, and the eight cylinders are not equal, which is the burble.
static func engine() -> AudioStreamWAV:
	if _motor_loop != null:
		return _motor_loop
	var s := _buf(2.0)
	var kit: Array[PackedFloat32Array] = []
	for v in 4:
		var k := _buf(0.055)
		var rasp := _puff(1017 + v, 0.055, 520.0 + v * 90.0, 0.8, 110.0)
		for i in k.size():
			var t := float(i) / RATE
			k[i] = (0.75 * sin(TAU * 96.0 * t) * exp(-60.0 * t) + 0.55 * sin(TAU * (178.0 + v * 7.0) * t) * exp(-75.0 * t)
				+ 0.3 * sin(TAU * 345.0 * t) * exp(-110.0 * t) + 1.3 * rasp[i]) * minf(1.0, t * 900.0) * (1.0 - float(i) / k.size())
		kit.append(k)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1017
	var bank := [1.0, 0.62, 0.86, 0.55, 0.95, 0.7, 0.74, 0.6]
	for beat in 100:
		_add(s, kit[beat % 4], beat * 441 + rng.randi_range(-9, 9), float(bank[beat % 8]) * rng.randf_range(0.9, 1.1), true)
	var air := _bp(_noise(s.size(), 9), 900.0, 0.6, true)   # intake and fan
	for i in s.size():
		s[i] = tanh(1.5 * s[i]) + air[i] * 0.12 * (1.0 + 0.5 * sin(TAU * 50.0 * i / RATE))
	_motor_loop = _done(s, true, -13.0)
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


## Supercar engine: a 110 Hz firing cycle (8 cylinders, uneven) with exhaust formants, tiled for an exact
## whole number of cycles so the loop is seamless at any pitch_scale.
static func engine_gt() -> AudioStreamWAV:
	if _gt_loop != null:
		return _gt_loop
	var cyc := 200
	var one := PackedFloat32Array()
	one.resize(cyc)
	for h in range(1, 25):
		var f := 110.25 * h
		var amp := (1.0 / pow(float(h), 0.9)) * (1.0 + 1.6 * exp(-pow((f - 440.0) / 130.0, 2.0)) + 1.3 * exp(-pow((f - 1250.0) / 280.0, 2.0)))
		for i in cyc:
			one[i] += amp * sin(TAU * float(h * i) / cyc + h * h * 0.37)
	var out := PackedFloat32Array()
	out.resize(cyc * 112)
	var air := _bp(_noise(out.size(), 5150), 1500.0, 0.7, true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	var pat := [1.0, 0.7, 0.92, 0.62, 0.86, 0.78, 0.97, 0.66]
	for c in 112:
		var amp: float = pat[c % 8] * rng.randf_range(0.92, 1.07)
		for i in cyc:
			var j := c * cyc + i
			out[j] = tanh(amp * one[i] * 0.55) + air[j] * amp * 0.5 * (1.0 - float(i) / cyc)
	_gt_loop = _done(out, true, -16.0)
	return _gt_loop


## Rushing air (turbo boost, and the slipstream round an aircraft): broad noise that buffets.
static func whoosh() -> AudioStreamWAV:
	if _whoosh_loop != null:
		return _whoosh_loop
	var raw := _noise(RATE * 6 / 5, 808)
	var s := _bp(raw, 620.0, 0.55, true)
	_mix(s, _bp(raw, 1900.0, 1.1, true), 0.35)
	for i in s.size():
		var p := TAU * i / s.size()
		s[i] *= 1.0 + 0.22 * sin(p * 5.0) + 0.14 * sin(p * 13.0 + 1.0) + 0.08 * sin(p * 29.0 + 2.0)
	_whoosh_loop = _done(s, true, -15.0)
	return _whoosh_loop


## Tyre squeal: two stick-slip tones that wander, over scrubbing rubber.
static func squeal() -> AudioStreamWAV:
	if _squeal_loop != null:
		return _squeal_loop
	var s := _bp(_noise(RATE, 33), 2100.0, 1.2, true)
	for i in s.size():
		var t := float(i) / RATE
		var a := TAU * 940.0 * t + 6.0 * sin(TAU * 4.0 * t) + 2.5 * sin(TAU * 11.0 * t)
		var tone := sin(a) + 0.45 * sin(2.0 * a) + 0.25 * sin(3.0 * a) + 0.5 * sin(TAU * 1180.0 * t + 5.0 * sin(TAU * 7.0 * t))
		s[i] = tone * (0.7 + 0.3 * sin(TAU * 17.0 * t)) * 0.3 + s[i] * 0.9
	_squeal_loop = _done(s, true, -18.0)
	return _squeal_loop


static var _prop_loop: AudioStreamWAV
static var _rotor_loop: AudioStreamWAV


## Bush plane under power: the blade-pass drone of the propeller (73.5 Hz and a long ladder of overtones),
## the exhaust bark of the piston engine at three firings to two blades, and prop wash chopped by the blades.
static func propeller() -> AudioStreamWAV:
	if _prop_loop != null:
		return _prop_loop
	var blade := PackedFloat32Array()   # one blade period, 300 samples
	blade.resize(300)
	for h in range(1, 17):
		var amp := 1.0 / pow(float(h), 0.8)
		for i in 300:
			blade[i] += amp * sin(TAU * float(h * i) / 300.0 + h * 0.45)
	var s := _buf(2.0)
	var wash := _bp(_noise(s.size(), 185), 700.0, 0.5, true)
	for i in s.size():
		var t := float(i) / RATE
		var b := blade[i % 300]
		s[i] = (b * 0.34 + wash[i] * (0.62 + 0.18 * b)) * (1.0 + 0.07 * sin(TAU * 6.0 * t) + 0.05 * sin(TAU * 1.5 * t))
	var bark_hit := _puff(186, 0.02, 420.0, 0.9, 160.0)
	_mix(bark_hit, _ping(155.0, 190.0, 0.6), 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 185
	for k in 220:   # 110 Hz
		_add(s, bark_hit, k * 44100 / 220 + rng.randi_range(-5, 5), 1.25 * rng.randf_range(0.7, 1.15), true)
	for i in s.size():
		s[i] = tanh(s[i] * 0.9)
	_prop_loop = _done(s, true, -13.5)
	return _prop_loop


## The same engine ticking over: separate coughs with the blades swishing between them.
static func propeller_idle() -> AudioStreamWAV:
	if _cache.has("prop_idle"):
		return _cache["prop_idle"]
	var s := _buf(2.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var cough := _puff(42, 0.07, 340.0, 0.8, 60.0)
	_mix(cough, _ping(84.0, 55.0, 0.7), 1.0)
	_mix(cough, _ping(168.0, 80.0, 0.35), 1.0)
	for k in 56:   # 28 a second, unevenly strong
		_add(s, cough, k * 44100 / 56 + rng.randi_range(-70, 70), rng.randf_range(0.35, 1.2), true)
	var swish := _bp(_noise(s.size(), 43), 520.0, 0.8, true)
	for i in s.size():
		var u := 0.5 + 0.5 * sin(TAU * 19.0 * i / RATE)
		s[i] += swish[i] * 0.5 * u * u
	_cache["prop_idle"] = _done(s, true, -17.0)
	return _cache["prop_idle"]


## Helicopter: eleven blade slaps a second (a thump with a flat whap on it), the tail rotor's buzz, a
## turbine whine behind them and the downwash rising and falling with each blade.
static func rotor() -> AudioStreamWAV:
	if _rotor_loop != null:
		return _rotor_loop
	var s := _buf(2.0)
	var slap := _puff(206, 0.075, 330.0, 0.7, 55.0, 0.004)
	_mix(slap, _puff(207, 0.075, 1100.0, 1.0, 90.0, 0.004), 0.5)
	for i in slap.size():
		slap[i] *= 2.2
	_mix(slap, _ping(68.0, 45.0, 1.0, 46.0), 1.0)
	for k in 22:
		_add(s, slap, k * 44100 / 22, 1.0 if k % 2 == 0 else 0.84, true)
	var wash := _lp(_noise(s.size(), 208), 900.0, true)
	for i in s.size():
		var t := float(i) / RATE
		var ph := fposmod(t * 11.0, 1.0)
		var u := (1.0 - ph) * minf(1.0, ph * 14.0)
		var tail := sin(TAU * 93.0 * t) + 0.7 * sin(TAU * 186.0 * t) + 0.5 * sin(TAU * 279.0 * t) + 0.3 * sin(TAU * 372.0 * t)
		var whine := (sin(TAU * 1180.0 * t) + 0.6 * sin(TAU * 1771.0 * t) + 0.3 * sin(TAU * 3540.0 * t)) * (1.0 + 0.2 * sin(TAU * 3.0 * t))
		s[i] += wash[i] * (0.18 + 0.75 * u * u * u) + tail * 0.05 * (0.6 + 0.4 * u) + whine * 0.014
	_rotor_loop = _done(s, true, -16.0)
	return _rotor_loop


## One exhaust pop / crackle (not looped).
static func pop() -> AudioStreamWAV:
	if _pop_one != null:
		return _pop_one
	var s := _buf(0.2)
	_add(s, _puff(77, 0.03, 2200.0, 0.5, 190.0), 0, 2.2, false)
	_add(s, _puff(78, 0.18, 420.0, 0.8, 34.0), 40, 1.6, false)
	_add(s, _ping(115.0, 32.0, 0.8, 70.0), 0, 1.0, false)
	_pop_one = _done(s, false, -15.0)
	return _pop_one


# ---------------------------------------------------------------- feel: steps, doors, weather, guns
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
	var key := "step_%s%d" % [surface, variant]
	if _cache.has(key):
		return _cache[key]
	var sd := hash(key)
	var s := _buf(0.24)
	var level := -22.0
	match surface:
		"wood":   # heel then sole on boards that answer
			for hit in [[0, 1.0], [1100, 0.45]]:
				var at: int = hit[0]
				var amp: float = hit[1]
				_add(s, _ping(108.0 + variant * 11.0, 34.0, 0.9), at, amp, false)
				_add(s, _ping(236.0 + variant * 17.0, 48.0, 0.6), at, amp, false)
				_add(s, _ping(455.0 + variant * 23.0, 75.0, 0.3), at, amp, false)
				_add(s, _puff(sd + at, 0.02, 1500.0, 0.8, 240.0), at, amp * 0.8, false)
		"hard":   # cleared concrete: a sharp heel click and the scuff of the sole
			_add(s, _puff(sd, 0.014, 2600.0, 1.0, 300.0), 0, 1.8, false)
			_add(s, _ping(820.0 + variant * 70.0, 110.0, 0.5), 0, 1.0, false)
			_add(s, _ping(190.0, 80.0, 0.45), 0, 1.0, false)
			_add(s, _puff(sd + 1, 0.07, 1900.0, 0.8, 55.0, 0.012), 1500, 0.6, false)
			level = -25.0
		"road":   # plowed asphalt: a dull slap with grit and road salt grinding under it
			_add(s, _puff(sd, 0.05, 380.0, 0.7, 90.0), 0, 2.0, false)
			_add(s, _ping(115.0 + variant * 9.0, 60.0, 0.5), 0, 1.0, false)
			_grains(s, sd, 26, 0.0, 0.14, 2200.0, 6500.0, 0.55, false)
			level = -23.0
		_:   # snow: a long soft compression, heel first then the roll onto the toe
			_add(s, _puff(sd, 0.1, 750.0, 0.7, 30.0, 0.012), 0, 0.9, false)
			_add(s, _puff(sd + 1, 0.12, 1050.0, 0.7, 26.0, 0.02), 1900, 0.7, false)
			_add(s, _ping(72.0, 45.0, 0.3), 0, 1.0, false)
			_grains(s, sd, 70, 0.005, 0.1, 700.0, 3600.0, 0.4, false)
			_grains(s, sd + 2, 55, 0.085, 0.2, 900.0, 4200.0, 0.3, false)
			level = -22.0
	_cache[key] = _done(s, false, level)
	return _cache[key]


static var _tyre := {}


## Rolling noise under a car. Packed snow squeaks and crunches, plowed asphalt hisses through the slush,
## cleared concrete hums with the tread and knocks over the slab joints.
static func tyres(surface: String) -> AudioStreamWAV:
	if _tyre.has(surface):
		return _tyre[surface]
	var s := _buf(2.0)
	var n := s.size()
	var raw := _noise(n, 4040)
	var rumble := _lp(raw, 130.0, true)
	var level := -18.0
	match surface:
		"snow":
			var body := _bp(raw, 650.0, 0.7, true)
			for i in n:
				var p := TAU * i / n
				s[i] = body[i] * (0.55 + 0.2 * sin(p * 9.0) * sin(p * 23.0)) + rumble[i] * 1.1
			_grains(s, 4041, 340, 0.0, 2.0, 500.0, 2800.0, 0.55, true)
			var rng := RandomNumberGenerator.new()
			rng.seed = 4042
			for k in 22:   # cold snow creaking as it packs
				var hz := rng.randf_range(380.0, 640.0)
				var creak := _buf(0.07)
				for i in creak.size():
					var t := float(i) / RATE
					creak[i] = sin(TAU * hz * t + 3.0 * sin(TAU * 71.0 * t)) * sin(PI * float(i) / creak.size())
				_add(s, creak, rng.randi_range(0, n - 1), rng.randf_range(0.1, 0.28), true)
		"road":
			var hiss := _bp(raw, 1500.0, 0.6, true)
			var spray := _bp(raw, 4200.0, 1.0, true)
			for i in n:
				var p := TAU * i / n
				s[i] = hiss[i] * (0.8 + 0.12 * sin(p * 7.0)) + spray[i] * (0.22 + 0.12 * sin(p * 17.0 + 2.0)) + rumble[i] * 1.5
			_grains(s, 4043, 40, 0.0, 2.0, 2500.0, 5000.0, 0.22, true)
			level = -19.0
		_:
			var roll := _bp(raw, 320.0, 0.8, true)
			for i in n:
				var t := float(i) / RATE
				var tread := sin(TAU * 96.0 * t) + 0.6 * sin(TAU * 192.0 * t) + 0.4 * sin(TAU * 288.0 * t + 1.0) + 0.2 * sin(TAU * 480.0 * t)
				s[i] = rumble[i] * 1.6 + roll[i] * 0.55 + tread * 0.085
			var joint := _puff(4044, 0.05, 210.0, 1.0, 80.0)
			for k in 3:
				_add(s, joint, k * n / 3, 1.3, true)
				_add(s, joint, k * n / 3 + 2400, 0.9, true)
	_tyre[surface] = _done(s, true, level)
	return _tyre[surface]


## A body landing: low punch, cloth and snow.
static func thud() -> AudioStreamWAV:
	if _cache.has("thud"):
		return _cache["thud"]
	var s := _buf(0.32)
	_add(s, _ping(105.0, 20.0, 1.0, 48.0), 0, 1.0, false)
	_add(s, _puff(61, 0.14, 300.0, 0.7, 32.0, 0.003), 0, 2.0, false)
	_grains(s, 62, 30, 0.004, 0.11, 600.0, 2400.0, 0.2, false)
	_cache["thud"] = _done(s, false, -15.0)
	return _cache["thud"]


## Latch pulls, then the door slams home: sheet-metal thunk, seal, and the striker's click.
static func car_door() -> AudioStreamWAV:
	if _cache.has("car_door"):
		return _cache["car_door"]
	var s := _buf(0.42)
	_add(s, _puff(91, 0.02, 2400.0, 1.4, 260.0), 0, 0.7, false)
	_add(s, _ping(1350.0, 130.0, 0.2), 0, 1.0, false)
	var at := int(RATE * 0.13)
	_add(s, _ping(92.0, 24.0, 0.9, 70.0), at, 1.0, false)
	_add(s, _ping(214.0, 30.0, 0.55), at, 1.0, false)
	_add(s, _ping(530.0, 42.0, 0.2), at, 1.0, false)
	_add(s, _puff(92, 0.08, 700.0, 0.7, 60.0), at, 1.5, false)
	_add(s, _puff(93, 0.012, 3200.0, 1.5, 350.0), at + 90, 1.0, false)
	_cache["car_door"] = _done(s, false, -18.0)
	return _cache["car_door"]


static func hit_tick() -> AudioStreamWAV:
	return _burst("tick", 0.07, 0.6, 60.0, 1250.0, 0.35, 0.25)


## A report: the supersonic crack, the muzzle blast, a chest thump, and the slap back off the buildings.
## `kind` is a weapon id; "" is the general one (short, because GunFx frees its player after 0.4 s).
static func gunshot(kind := "") -> AudioStreamWAV:
	var key := "gun_" + kind
	if _cache.has(key):
		return _cache[key]
	# length, blast Hz, blast decay, thump from, thump amp, crack amp, echo amp, level
	var g: Array = {
		"mitten_popper": [0.5, 1300.0, 34.0, 190.0, 0.6, 1.1, 0.22, -14.0],
		"walleye_scattergun": [0.9, 600.0, 13.0, 130.0, 1.4, 0.9, 0.3, -11.0],
		"hotdish_hose": [0.16, 1600.0, 55.0, 170.0, 0.5, 0.9, 0.0, -15.0],
		"opener_rifle": [1.2, 1000.0, 18.0, 160.0, 1.0, 1.5, 0.45, -11.0],
		"tot_mortar": [0.7, 320.0, 15.0, 110.0, 1.8, 0.25, 0.18, -12.0],
	}.get(kind, [0.36, 850.0, 24.0, 160.0, 1.0, 1.2, 0.25, -13.0])
	var sd := hash(key)
	var shot := _puff(sd, minf(g[0], 0.4), g[1], 0.45, g[2], 0.0005)
	for i in shot.size():
		shot[i] *= 2.6
	_add(shot, _puff(sd + 1, 0.012, 3800.0, 0.5, 320.0, 0.0002), 0, float(g[5]) * 3.0, false)
	_add(shot, _ping(g[3], 26.0, g[4], 45.0), 0, 1.0, false)
	for i in shot.size():
		shot[i] = tanh(shot[i] * 1.3)
	var s := _buf(g[0])
	_add(s, shot, 0, 1.0, false)
	if float(g[6]) > 0.0:
		var far := _lp(shot, 900.0)
		_add(s, far, int(RATE * 0.085), g[6], false)
		_add(s, far, int(RATE * 0.19), float(g[6]) * 0.6, false)
		if float(g[0]) > 0.8:
			_add(s, _lp(far, 600.0), int(RATE * 0.41), float(g[6]) * 0.5, false)
	_cache[key] = _done(s, false, g[7])
	return _cache[key]


## Magazine out, magazine in, action racked, spread over the reload time.
static func reload_gun(secs := 1.2) -> AudioStreamWAV:
	var key := "reload%d" % roundi(secs * 10.0)
	if _cache.has(key):
		return _cache[key]
	var s := _buf(secs)
	for e in [[0.02, 2600.0, 640.0, 0.8], [0.14, 1500.0, 320.0, 0.5], [0.58, 1900.0, 430.0, 1.0], [0.63, 3000.0, 900.0, 0.6], [0.82, 2200.0, 700.0, 0.8], [0.9, 2900.0, 1100.0, 1.0]]:
		var at := int(RATE * secs * float(e[0]))
		_add(s, _puff(int(float(e[1])), 0.025, e[1], 1.6, 200.0), at, float(e[3]) * 1.6, false)
		_add(s, _ping(e[2], 70.0, 0.25), at, e[3], false)
	_add(s, _puff(95, secs * 0.07, 1300.0, 1.0, 14.0, 0.03), int(RATE * secs * 0.8), 0.5, false)   # the slide
	_cache[key] = _done(s, false, -20.0)
	return _cache[key]


## The hammer falling on nothing.
static func dry_click() -> AudioStreamWAV:
	if _cache.has("dry"):
		return _cache["dry"]
	var s := _buf(0.09)
	_add(s, _puff(96, 0.02, 3000.0, 1.5, 300.0), 0, 1.0, false)
	_add(s, _ping(1900.0, 120.0, 0.3), 0, 1.0, false)
	_cache["dry"] = _done(s, false, -22.0)
	return _cache["dry"]


## A building door: hinge creak, then the latch and the slab meeting the frame.
static func door() -> AudioStreamWAV:
	if _cache.has("door"):
		return _cache["door"]
	var s := _buf(0.62)
	var ticks := _buf(0.34)   # stick-slip: a train of clicks, speeding up then slowing
	var at := 0.0
	while at < ticks.size() - 1:
		ticks[int(at)] = 1.0
		at += RATE / (55.0 + 90.0 * sin(PI * at / ticks.size()))
	var creak := _bp(ticks, 640.0, 9.0)
	_mix(creak, _bp(ticks, 1520.0, 12.0), 0.7)
	for i in creak.size():
		creak[i] *= sin(PI * float(i) / creak.size())
	_add(s, creak, 0, 1.1, false)
	var shut := int(RATE * 0.4)
	_add(s, _ping(125.0, 30.0, 0.8), shut, 1.0, false)
	_add(s, _puff(97, 0.06, 550.0, 0.8, 70.0), shut, 1.2, false)
	_add(s, _puff(98, 0.012, 2600.0, 2.0, 300.0), shut + 500, 0.7, false)
	_cache["door"] = _done(s, false, -25.0)
	return _cache["door"]


# ---------------------------------------------------------------- collisions
static func _metal(s: PackedFloat32Array, at: int, seed_value: int, amp: float, modes: int, decay: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for k in modes:
		_add(s, _ping(rng.randf_range(160.0, 2400.0), decay * rng.randf_range(0.7, 1.8), rng.randf_range(0.15, 0.5)), at, amp, false)


static func _shards(s: PackedFloat32Array, at: int, seed_value: int, count: int, spread: float, amp: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var kit: Array[PackedFloat32Array] = []
	for k in 8:
		kit.append(_ping(rng.randf_range(2400.0, 8200.0), rng.randf_range(60.0, 140.0)))
	for k in count:
		var u := rng.randf()
		_add(s, kit[rng.randi() % 8], at + int(RATE * spread * u * u), amp * rng.randf_range(0.15, 1.0) * (1.0 - 0.6 * u), false)


## Sheet metal hitting something. `hard` adds the long crumple, the ringing panels and a little glass.
static func crash(hard := true) -> AudioStreamWAV:
	var key := "crash_hard" if hard else "crash_soft"
	if _cache.has(key):
		return _cache[key]
	var s := _buf(1.1 if hard else 0.45)
	_add(s, _ping(95.0, 18.0, 1.0, 40.0), 0, 1.4, false)
	_add(s, _puff(111, 0.2, 500.0, 0.4, 24.0, 0.0005), 0, 3.0, false)
	_add(s, _puff(112, 0.03, 2800.0, 0.5, 160.0, 0.0003), 0, 2.0, false)
	_metal(s, 120, 113, 0.8, 9 if hard else 5, 12.0 if hard else 24.0)
	_grains(s, 114, 130 if hard else 35, 0.01, 0.5 if hard else 0.18, 300.0, 3800.0, 0.8, false)
	if hard:
		_add(s, _puff(115, 0.3, 320.0, 0.6, 14.0), int(RATE * 0.11), 1.6, false)   # second bounce
		_metal(s, int(RATE * 0.12), 116, 0.45, 6, 9.0)
		_shards(s, int(RATE * 0.08), 117, 45, 0.7, 0.3)
	for i in s.size():
		s[i] = tanh(s[i])
	_cache[key] = _done(s, false, -10.0 if hard else -14.0)
	return _cache[key]


## A window going: the burst, then pieces raining down.
static func glass() -> AudioStreamWAV:
	if _cache.has("glass"):
		return _cache["glass"]
	var s := _buf(1.0)
	_add(s, _puff(121, 0.09, 5200.0, 0.5, 50.0, 0.0003), 0, 2.4, false)
	_add(s, _puff(122, 0.03, 1700.0, 0.8, 150.0), 0, 1.2, false)
	_shards(s, 0, 123, 150, 0.85, 0.45)
	_cache["glass"] = _done(s, false, -16.0)
	return _cache["glass"]


## An aeroplane or helicopter breaking up: two big impacts, tearing metal, debris settling.
static func aircraft_crash() -> AudioStreamWAV:
	if _cache.has("air_crash"):
		return _cache["air_crash"]
	var s := _buf(2.4)
	_add(s, crash_floats(), 0, 1.0, false)
	_add(s, crash_floats(), int(RATE * 0.34), 0.6, false)
	_add(s, _puff(131, 1.6, 150.0, 0.5, 2.6, 0.01), 0, 3.2, false)   # the boom rolling away
	_grains(s, 132, 90, 0.4, 1.9, 250.0, 2500.0, 0.3, false)
	_metal(s, int(RATE * 0.9), 133, 0.3, 4, 10.0)
	_metal(s, int(RATE * 1.45), 134, 0.18, 3, 14.0)
	_cache["air_crash"] = _done(s, false, -9.0)
	return _cache["air_crash"]


static func crash_floats() -> PackedFloat32Array:
	var data := crash().data
	var out := PackedFloat32Array()
	out.resize(data.size() / 2)
	for i in out.size():
		out[i] = data.decode_s16(i * 2) / 32000.0
	return out


# ---------------------------------------------------------------- parachute and flight warnings
## Cloth streaming out, then the canopy filling with a crack and a heavy whump.
static func chute_open() -> AudioStreamWAV:
	if _cache.has("chute"):
		return _cache["chute"]
	var s := _buf(1.2)
	_add(s, _puff(141, 0.3, 1700.0, 0.7, 2.0, 0.2), 0, 0.5, false)
	var fill := int(RATE * 0.27)
	_add(s, _puff(142, 0.05, 1200.0, 0.5, 100.0, 0.0005), fill, 2.6, false)
	_add(s, _ping(90.0, 13.0, 1.0, 42.0), fill, 1.0, false)
	_add(s, _puff(143, 0.45, 380.0, 0.6, 9.0, 0.006), fill, 2.2, false)
	var k := 0
	for t in [0.42, 0.53, 0.66, 0.82, 1.0]:
		_add(s, _puff(150 + k, 0.09, 800.0, 0.7, 40.0, 0.008), int(RATE * float(t)), 0.9 - k * 0.15, false)
		k += 1
	_cache["chute"] = _done(s, false, -13.0)
	return _cache["chute"]


## Under the open canopy: fabric fluttering in the airflow.
static func chute_flutter() -> AudioStreamWAV:
	if _cache.has("flutter"):
		return _cache["flutter"]
	var s := _buf(2.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 161
	var flap := _puff(162, 0.07, 700.0, 0.7, 45.0, 0.01)
	for k in 26:
		_add(s, flap, k * 44100 / 26 + rng.randi_range(-500, 500), rng.randf_range(0.3, 1.0), true)
	_mix(s, _bp(_noise(s.size(), 163), 450.0, 0.6, true), 0.5)
	_cache["flutter"] = _done(s, true, -20.0)
	return _cache["flutter"]


## The stall warner: a reedy buzzer, on and off.
static func stall_horn() -> AudioStreamWAV:
	if _cache.has("horn"):
		return _cache["horn"]
	var s := _buf(0.5)
	for i in s.size():
		var t := float(i) / RATE
		var on := clampf(minf(t, 0.34 - t) * 200.0, 0.0, 1.0)
		s[i] = on * (sin(TAU * 620.0 * t) + 0.6 * sin(TAU * 1240.0 * t) + 0.5 * sin(TAU * 1860.0 * t) + 0.3 * sin(TAU * 3100.0 * t))
	_cache["horn"] = _done(s, true, -20.0)
	return _cache["horn"]


## The airframe shaking as the wing lets go.
static func airframe_buffet() -> AudioStreamWAV:
	if _cache.has("buffet"):
		return _cache["buffet"]
	var s := _buf(1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 171
	var knock := _puff(172, 0.08, 120.0, 0.9, 40.0, 0.004)
	_mix(knock, _puff(173, 0.08, 900.0, 2.0, 90.0), 0.2)
	for k in 13:
		_add(s, knock, k * 22050 / 13 + rng.randi_range(-300, 300), rng.randf_range(0.4, 1.0), true)
	_cache["buffet"] = _done(s, true, -16.0)
	return _cache["buffet"]


# ---------------------------------------------------------------- ambience
# The beds hold nothing above 5 kHz, so they are made at half rate (half the work). Filter frequencies
# are therefore written doubled, and tone times use HALF.
const HALF := RATE / 2


## Prairie wind: gusts that open up and brighten, with a thin whistle round the eaves at their height.
static func wind() -> AudioStreamWAV:
	if _cache.has("wind"):
		return _cache["wind"]
	var s := _buf(3.0)
	var n := s.size()
	var raw := _noise(n, 191)
	var low := _lp(raw, 520.0, true)
	var mid := _bp(raw, 1040.0, 1.4, true)
	var high := _bp(raw, 2500.0, 7.0, true)
	for i in n:
		var p := TAU * i / n
		var g := clampf(0.5 + 0.3 * sin(p * 2.0) + 0.2 * sin(p * 5.0 + 1.7) + 0.1 * sin(p * 11.0 + 0.4), 0.0, 1.0)
		s[i] = low[i] * (0.9 + 0.8 * g) + mid[i] * g * g * 1.3 + high[i] * g * g * g * 0.55
	_cache["wind"] = _done(s, true, -17.0, HALF)
	return _cache["wind"]


## Indoors: the furnace fan moving air and a trace of mains hum.
static func room_tone() -> AudioStreamWAV:
	if _cache.has("room"):
		return _cache["room"]
	var s := _lp(_lp(_noise(HALF * 3, 192), 380.0, true), 900.0, true)
	for i in s.size():
		var t := float(i) / HALF
		s[i] += 0.03 * sin(TAU * 60.0 * t) + 0.018 * sin(TAU * 120.0 * t)
	_cache["room"] = _done(s, true, -23.0, HALF)
	return _cache["room"]


## Downtown: far traffic, two cars going by on wet road and one distant horn.
static func city_ambience() -> AudioStreamWAV:
	if _cache.has("city"):
		return _cache["city"]
	var s := _buf(4.0)
	var n := s.size()
	var raw := _noise(n, 193)
	var far := _lp(raw, 440.0, true)
	var wet := _bp(raw, 1800.0, 0.6, true)
	for i in n:
		var u := float(i) / n
		var a := exp(-pow((u - 0.24) / 0.07, 2.0))
		var b := exp(-pow((u - 0.71) / 0.1, 2.0))
		s[i] = far[i] * (1.0 + 0.3 * sin(TAU * u * 3.0)) + wet[i] * (0.05 + 0.4 * a + 0.25 * b)
	var horn := _buf(0.275)
	for i in horn.size():
		var t := float(i) / HALF
		horn[i] = (sin(TAU * 370.0 * t) + sin(TAU * 466.0 * t) + 0.3 * sin(TAU * 740.0 * t)) * clampf(minf(t, 0.55 - t) * 25.0, 0.0, 1.0)
	var soft := _lp(horn, 1400.0)
	_add(s, soft, int(HALF * 5.1), 0.035, false)
	_add(s, _lp(soft, 1000.0), int(HALF * 5.28), 0.018, false)
	_cache["city"] = _done(s, true, -24.0, HALF)
	return _cache["city"]


## The airfield: a turbine whining somewhere across the apron, a prop running up and a tug reversing.
static func airport_ambience() -> AudioStreamWAV:
	if _cache.has("airport"):
		return _cache["airport"]
	var s := _buf(4.0)
	var n := s.size()
	var roar := _bp(_noise(n, 194), 680.0, 0.5, true)
	for i in n:
		var t := float(i) / HALF
		var u := float(i) / n
		var whine := sin(TAU * 1650.0 * t + 1.5 * sin(TAU * 0.25 * t)) + 0.5 * sin(TAU * 2475.0 * t)
		var drone := sin(TAU * 82.0 * t) + 0.6 * sin(TAU * 164.0 * t) + 0.35 * sin(TAU * 246.0 * t)
		var run := exp(-pow((u - 0.62) / 0.17, 2.0))
		var beep := sin(TAU * 1100.0 * t) if t > 1.0 and t < 3.8 and fmod(t, 0.9) < 0.4 else 0.0
		s[i] = roar[i] * 0.55 + whine * 0.012 * (1.0 + 0.4 * sin(TAU * u * 2.0)) + drone * 0.11 * run + beep * 0.022 * minf(1.0, fmod(t, 0.9) * 60.0) * clampf((0.4 - fmod(t, 0.9)) * 60.0, 0.0, 1.0)
	_cache["airport"] = _done(s, true, -24.0, HALF)
	return _cache["airport"]
