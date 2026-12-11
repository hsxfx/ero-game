class_name AudioSynth
extends RefCounted
## Procedural placeholder audio for slots that have no file yet (docs/audio-slots.md section 4).
## Deterministic per slot id, mono 16-bit PCM. Looping presets are exactly periodic (tones are
## quantized to whole cycles per loop, noise is cross-faded at the seam), so they loop without clicks.
##
## Presets: silence | pad | pulse | noise_bed | warm_bed (looping), blip | dice | chime (one-shot).

const RATE := 22050
const LOOPING := ["silence", "pad", "pulse", "noise_bed", "warm_bed"]
const ONE_SHOT := ["blip", "dice", "chime"]
const PRESETS := LOOPING + ONE_SHOT
const CHORDS := {"major": [0, 4, 7], "minor": [0, 3, 7]}
const MAX_SECONDS := 30.0
const SEAM := 0.5


static func render(rec: Dictionary, seed_key: String = "") -> AudioStreamWAV:
	var preset := str(rec.get("preset", "silence"))
	if not preset in PRESETS:
		preset = "silence"
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed_key + "|" + preset)
	var secs := clampf(float(rec.get("seconds", 8.0)), 1.0, MAX_SECONDS)
	var buf: PackedFloat32Array
	match preset:
		"pad":
			buf = _pad(rec, secs, 1.0)
		"pulse":
			buf = _pulse(rec, secs, rng)
		"noise_bed":
			buf = _noise_bed(rec, secs, rng)
		"warm_bed":
			buf = _warm_bed(rec, secs, rng)
		"blip":
			buf = _blip(rec)
		"dice":
			buf = _dice(rec, rng)
		"chime":
			buf = _chime(rec)
		_:
			buf = PackedFloat32Array()
			buf.resize(int(secs * RATE))
	_normalize(buf, clampf(float(rec.get("gain", 0.5)), 0.0, 1.0))
	if preset in ONE_SHOT:
		var tail := mini(buf.size(), int(0.005 * RATE))
		for i in tail:
			buf[buf.size() - 1 - i] *= float(i) / tail
	return to_wav(buf, preset in LOOPING)


static func to_wav(buf: PackedFloat32Array, looping: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(buf.size() * 2)
	for i in buf.size():
		data.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if looping:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = buf.size()
	return w


## Frequency rounded to a whole number of cycles in `secs`, so the loop seam is phase-continuous.
static func _q(hz: float, secs: float) -> float:
	return maxf(1.0, roundf(hz * secs)) / secs


static func _semi(hz: float, semis: float) -> float:
	return hz * pow(2.0, semis / 12.0)


static func _normalize(buf: PackedFloat32Array, peak: float) -> void:
	var m := 0.0
	for x in buf:
		m = maxf(m, absf(x))
	if m < 0.000001:
		return
	var k := peak / m
	for i in buf.size():
		buf[i] *= k


## Two chords cross-faded over the loop (I -> vi in major, i -> VI in minor), slow tremolo.
static func _pad(rec: Dictionary, secs: float, level: float) -> PackedFloat32Array:
	var n := int(secs * RATE)
	var root := float(rec.get("root_hz", 196.0))
	var mode := str(rec.get("mode", "major"))
	var a_iv: Array = CHORDS.get(mode, CHORDS.major)
	var b_root := _semi(root, -3.0 if mode == "major" else -4.0)
	var b_iv: Array = CHORDS.minor if mode == "major" else CHORDS.major
	var fa: Array = []
	var fb: Array = []
	for s in a_iv:
		fa.append(TAU * _q(_semi(root, s), secs))
	for s in b_iv:
		fb.append(TAU * _q(_semi(b_root, s), secs))
	var bass_a := TAU * _q(root * 0.5, secs)
	var bass_b := TAU * _q(b_root * 0.5, secs)
	var trem := TAU * 4.0 / secs
	var half := PI / secs
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var wa := cos(half * t)
		wa *= wa
		var wb := 1.0 - wa
		var va := sin(fa[0] * t) + sin(fa[1] * t) + sin(fa[2] * t) + 0.6 * sin(bass_a * t)
		var vb := sin(fb[0] * t) + sin(fb[1] * t) + sin(fb[2] * t) + 0.6 * sin(bass_b * t)
		out[i] = level * (wa * va + wb * vb) * (0.85 + 0.15 * sin(trem * t))
	return out


## Minor pad under a kick on every beat and a noise hat on the off-beat.
static func _pulse(rec: Dictionary, secs: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var r := rec.duplicate()
	r.mode = str(rec.get("mode", "minor"))
	var out := _pad(r, secs, 0.35)
	var beats := maxi(1, roundi(secs * float(rec.get("bpm", 120)) / 60.0))
	var beat := secs / beats
	for i in out.size():
		var t := float(i) / RATE
		var tb := fmod(t, beat)
		var kick := sin(TAU * 52.0 * tb + 6.0 * (1.0 - exp(-tb * 35.0))) * exp(-tb * 9.0)
		var hat := 0.0
		if tb > beat * 0.5:
			hat = rng.randf_range(-1.0, 1.0) * exp(-(tb - beat * 0.5) * 70.0) * 0.25
		out[i] += kick * 0.9 + hat
	return out


static func _brown(n: int, rng: RandomNumberGenerator, dark: bool) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	var a := 0.995 if dark else 0.96
	var y := 0.0
	for i in n:
		y = y * a + rng.randf_range(-1.0, 1.0) * (1.0 - a)
		out[i] = y
	return out


## Cross-fades the SEAM tail past `n` into the head, so the loop wraps without a click.
static func _seam(buf: PackedFloat32Array, n: int) -> PackedFloat32Array:
	var fade := buf.size() - n
	for i in fade:
		var x := float(i) / fade
		buf[i] = buf[i] * x + buf[n + i] * (1.0 - x)
	buf.resize(n)
	return buf


## Filtered noise swelling twice per loop (wind, river, crowd murmur).
static func _noise_bed(rec: Dictionary, secs: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n := int(secs * RATE)
	var buf := _brown(n + int(SEAM * RATE), rng, str(rec.get("color", "dark")) == "dark")
	var swell := TAU * float(rec.get("swells", 2)) / secs
	for i in buf.size():
		buf[i] *= 0.6 + 0.4 * sin(swell * float(i) / RATE)
	return _seam(buf, n)


## Low open-fifth drone, slow breathing noise swells and an optional soft heartbeat.
static func _warm_bed(rec: Dictionary, secs: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n := int(secs * RATE)
	var total := n + int(SEAM * RATE)
	var buf := _brown(total, rng, true)
	var root := float(rec.get("root_hz", 130.81))
	var f1 := TAU * _q(root, secs)
	var f2 := TAU * _q(root * 1.5, secs)
	var f3 := TAU * _q(root * 2.0, secs)
	var breath := TAU * float(rec.get("breaths", 4)) / secs
	var bpm := float(rec.get("heartbeat_bpm", 64))
	var beats := maxi(1, roundi(secs * bpm / 60.0)) if bpm > 0 else 0
	var beat := secs / beats if beats > 0 else 0.0
	for i in total:
		var t := float(i) / RATE
		var b := 0.5 - 0.5 * cos(breath * t)
		var v := buf[i] * 6.0 * b * b + 0.25 * (sin(f1 * t) + 0.6 * sin(f2 * t) + 0.3 * sin(f3 * t))
		if beats > 0:
			var tb := fmod(t, beat)
			v += 0.5 * sin(TAU * 48.0 * tb) * exp(-tb * 14.0) + 0.35 * sin(TAU * 44.0 * maxf(0.0, tb - 0.22)) * exp(-maxf(0.0, tb - 0.22) * 16.0) * (1.0 if tb > 0.22 else 0.0)
		buf[i] = v
	return _seam(buf, n)


static func _blip(rec: Dictionary) -> PackedFloat32Array:
	var n := int(clampf(float(rec.get("ms", 70)), 10.0, 1000.0) / 1000.0 * RATE)
	var f := TAU * float(rec.get("root_hz", 880.0))
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		out[i] = sin(f * t) * minf(1.0, t * 500.0) * exp(-t * 40.0)
	return out


static func _dice(rec: Dictionary, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n := int(clampf(float(rec.get("ms", 380)), 50.0, 2000.0) / 1000.0 * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var clicks := int(rec.get("clicks", 4))
	var at := 0.0
	for c in clicks:
		var start := int(at * RATE)
		var click_n := int(0.012 * RATE)
		var amp := 1.0 - 0.15 * c
		var y := 0.0
		for j in click_n:
			if start + j >= n:
				break
			y = rng.randf_range(-1.0, 1.0) - y * 0.6
			out[start + j] += y * amp * exp(-float(j) / click_n * 5.0)
		at += rng.randf_range(0.05, 0.11)
	return out


static func _chime(rec: Dictionary) -> PackedFloat32Array:
	var notes: Array = rec.get("notes", [0, 4, 7])
	var root := float(rec.get("root_hz", 523.25))
	var step := 0.14
	var ring := 0.6
	var n := int((step * notes.size() + ring) * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for k in notes.size():
		var f := TAU * _semi(root, float(notes[k]))
		var start := int(k * step * RATE)
		for j in int(ring * RATE):
			if start + j >= n:
				break
			var t := float(j) / RATE
			out[start + j] += (sin(f * t) + 0.2 * sin(3.0 * f * t)) * minf(1.0, t * 300.0) * exp(-t * 6.0)
	return out
