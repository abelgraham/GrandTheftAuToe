extends RefCounted
## Procedural soundboard for the live show (original, no external assets).

const RATE := 22050
static var _cache: Dictionary = {}


static func get_stream(name: String) -> AudioStreamWAV:
	if _cache.has(name):
		return _cache[name]
	var secs: float = {"horn": 0.75, "rim": 0.7, "crickets": 0.9, "trombone": 1.4, "bleep": 0.45, "cash": 0.22, "buzz": 0.25, "ring": 0.5}[name]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(name)
	var n := int(RATE * secs)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		match name:
			"horn":   # two short blasts and a long one, detuned reeds
				var gate := 1.0 if (t < 0.1 or (t > 0.14 and t < 0.24) or t > 0.28) else 0.0
				for f: float in [415.0, 523.0, 419.0]:
					v += fmod(t * f, 1.0) - 0.5
				v *= 0.3 * gate
			"rim":   # ba-dum, tss
				for at: float in [0.0, 0.14]:
					if t >= at:
						var d := t - at
						v += sin(TAU * (170.0 - at * 300.0) * d) * exp(-28.0 * d) * 0.7
				if t >= 0.3:
					v += rng.randf_range(-1, 1) * exp(-9.0 * (t - 0.3)) * 0.35
			"crickets":
				var chirp := 1.0 if fmod(t, 0.3) < 0.14 and fmod(t, 0.035) < 0.02 else 0.0
				v = sin(TAU * 4300.0 * t) * chirp * 0.2
			"trombone":   # wah wah wah waaah
				var k := mini(int(t / 0.26), 3)
				var f: float = [233.0, 220.0, 207.0, 196.0][k]
				var lt := t - k * 0.26
				if k == 3:
					f += 5.0 * sin(TAU * 6.0 * lt) - 14.0 * lt
				ph += f / RATE
				var env := minf(lt * 18.0, 1.0) * (clampf((0.24 - lt) * 14.0, 0.0, 1.0) if k < 3 else clampf((0.62 - lt) * 4.0, 0.0, 1.0))
				v = (sin(TAU * ph) + 0.5 * sin(TAU * 2.0 * ph) + 0.25 * sin(TAU * 3.0 * ph)) * 0.3 * env
			"bleep":
				v = sin(TAU * 1000.0 * t) * 0.28
			"cash":
				v = sin(TAU * (1320.0 if t < 0.07 else 1760.0) * t) * 0.25 * (1.0 - t / secs)
			"buzz":
				v = signf(sin(TAU * 110.0 * t)) * 0.18 * (1.0 - t / secs)
			"ring":
				v = sin(TAU * 880.0 * t) * 0.18 * (1.0 if fmod(t, 0.06) < 0.03 else 0.0)
		bytes.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = bytes
	_cache[name] = w
	return w
