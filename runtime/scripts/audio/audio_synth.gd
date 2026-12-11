class_name AudioSynth
extends RefCounted
## Procedural placeholder audio for slots that have no file yet (docs/audio-slots.md section 4).
## Deterministic per slot id, mono 16-bit PCM. Looping presets are exactly periodic (tones are
## quantized to whole cycles per loop, noise is cross-faded at the seam), so they loop without clicks.
##
## Presets: silence | pad | pulse | noise_bed | warm_bed | lute | drone | bells (looping),
## blip | dice | chime (one-shot). Any looping preset can mix in an ambient `bed` layer
## (fire, rain, surf, wind, crowd, drip, river) at `bed_level`.

const RATE := 22050
const LOOPING := ["silence", "pad", "pulse", "noise_bed", "warm_bed", "lute", "drone", "bells"]
const ONE_SHOT := ["blip", "dice", "chime"]
const PRESETS := LOOPING + ONE_SHOT
const CHORDS := {"major": [0, 4, 7], "minor": [0, 3, 7]}
const SCALES := {"major": [0, 2, 4, 5, 7, 9, 11], "minor": [0, 2, 3, 5, 7, 8, 10]}
const BEDS := ["fire", "rain", "surf", "wind", "crowd", "drip", "river"]
const PULSE_STYLES := ["drive", "war", "tense"]
## Second voice of `drone` by tension: open fifth, minor-second rub, tritone.
const DRONE_INTERVALS := [7, 1, 6]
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
		"lute":
			buf = _lute(rec, secs, rng)
		"drone":
			buf = _drone(rec, secs, rng)
		"bells":
			buf = _bells(rec, secs, rng)
		"blip":
			buf = _blip(rec)
		"dice":
			buf = _dice(rec, rng)
		"chime":
			buf = _chime(rec)
		_:
			buf = PackedFloat32Array()
			buf.resize(int(secs * RATE))
	var bed := str(rec.get("bed", ""))
	if bed in BEDS and preset in LOOPING:
		if preset == "silence":
			buf.fill(0.0)
		_normalize(buf, 1.0)
		var layer := _bed(bed, buf.size(), secs, rng)
		_normalize(layer, 1.0)
		var lv := clampf(float(rec.get("bed_level", 0.35)), 0.0, 1.0)
		for i in buf.size():
			buf[i] += layer[i] * lv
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
	if rec.get("progression", []).size() >= 2:
		return _prog_pad(rec, secs, level)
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


## Minor pad under drums. Styles: drive (kick every beat, off-beat hat), war (kick on 1 and 3,
## low tom on 2-and and 4, eighth hats), tense (quiet pad, kick on 1 and 3, ticking sixteenths).
static func _pulse(rec: Dictionary, secs: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var r := rec.duplicate()
	r.mode = str(rec.get("mode", "minor"))
	var style := str(rec.get("style", "drive"))
	var out := _pad(r, secs, 0.2 if style == "tense" else 0.35)
	var beats := maxi(1, roundi(secs * float(rec.get("bpm", 120)) / 60.0))
	if style != "drive":
		beats = maxi(4, roundi(beats / 4.0) * 4)
	var beat := secs / beats
	for i in out.size():
		var t := float(i) / RATE
		var bi := int(t / beat) % 4
		var tb := fmod(t, beat)
		var kick := sin(TAU * 52.0 * tb + 6.0 * (1.0 - exp(-tb * 35.0))) * exp(-tb * 9.0)
		var v := 0.0
		match style:
			"war":
				if bi == 0 or bi == 2:
					v += kick * 1.0
				var th := tb - beat * 0.5 if bi == 1 else (tb if bi == 3 else -1.0)
				if th >= 0.0:
					v += sin(TAU * (70.0 + 40.0 * exp(-th * 20.0)) * th) * exp(-th * 11.0) * 0.8
				var t8 := fmod(t, beat * 0.5)
				v += rng.randf_range(-1.0, 1.0) * exp(-t8 * 90.0) * 0.18
			"tense":
				if bi == 0 or bi == 2:
					v += kick * 0.8
				var t16 := fmod(t, beat * 0.25)
				v += sin(TAU * 1800.0 * t16) * exp(-t16 * 260.0) * (0.22 if int(t / (beat * 0.25)) % 4 == 2 else 0.1)
			_:
				v += kick * 0.9
				if tb > beat * 0.5:
					v += rng.randf_range(-1.0, 1.0) * exp(-(tb - beat * 0.5) * 70.0) * 0.25
		out[i] += v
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


## Triad on a scale degree (1-7) of the mode, as semitones above the key root.
static func _triad(degree: int, mode: String) -> Array:
	var sc: Array = SCALES.get(mode, SCALES.major)
	var d := posmod(degree - 1, 7)
	var out: Array = []
	for k in [0, 2, 4]:
		out.append(int(sc[(d + k) % 7]) + 12 * int((d + k) / 7))
	return out


## Pad through a chord progression (scale degrees), cross-fading at each change and from the
## last chord back to the first, so the loop wraps on a chord change.
static func _prog_pad(rec: Dictionary, secs: float, level: float) -> PackedFloat32Array:
	var n := int(secs * RATE)
	var root := float(rec.get("root_hz", 196.0))
	var mode := str(rec.get("mode", "major"))
	var prog: Array = rec.progression
	var k := prog.size()
	var chords: Array = []
	for deg in prog:
		var tri := _triad(int(deg), mode)
		var fs: Array = []
		for st in tri:
			fs.append(TAU * _q(_semi(root, st), secs))
		fs.append(TAU * _q(_semi(root, tri[0]) * 0.5, secs))
		chords.append(fs)
	var seg := secs / k
	var trem := TAU * 4.0 / secs
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var x := t / seg
		var ci := int(x) % k
		var f := x - floorf(x)
		# Fade into the next chord over the last 30% of each segment.
		var wn := smoothstep(0.7, 1.0, f)
		var a: Array = chords[ci]
		var b: Array = chords[(ci + 1) % k]
		var va := sin(a[0] * t) + sin(a[1] * t) + sin(a[2] * t) + 0.6 * sin(a[3] * t)
		var vb := 0.0
		if wn > 0.0:
			vb = sin(b[0] * t) + sin(b[1] * t) + sin(b[2] * t) + 0.6 * sin(b[3] * t)
		out[i] = level * ((1.0 - wn) * va + wn * vb) * (0.85 + 0.15 * sin(trem * t))
	return out


## Adds a decaying note into a looping buffer; the tail past the end wraps to the start.
static func _add_wrapped(buf: PackedFloat32Array, start: int, note: PackedFloat32Array, amp: float) -> void:
	var n := buf.size()
	for j in note.size():
		var idx := (start + j) % n
		buf[idx] += note[j] * amp


static func _pluck(hz: float, secs: float) -> PackedFloat32Array:
	var m := int(secs * RATE)
	var out := PackedFloat32Array()
	out.resize(m)
	var w := TAU * hz
	var decay := 3.0 + hz / 220.0
	for j in m:
		var t := float(j) / RATE
		out[j] = (sin(w * t) + 0.5 * sin(2.0 * w * t) * exp(-t * 6.0) + 0.25 * sin(3.0 * w * t) * exp(-t * 10.0)) * minf(1.0, t * 800.0) * exp(-t * decay)
	return out


## Plucked arpeggio (lute / guitar / harp stand-in) over a progression of scale degrees,
## eighth notes at `bpm`, bass note on each chord change.
static func _lute(rec: Dictionary, secs: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n := int(secs * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var root := float(rec.get("root_hz", 196.0))
	var mode := str(rec.get("mode", "major"))
	var prog: Array = rec.get("progression", [1, 4, 5, 1])
	if prog.is_empty():
		prog = [1]
	var k := prog.size()
	var eighths := maxi(k * 4, roundi(secs * float(rec.get("bpm", 96)) / 60.0 * 2.0 / (k * 4)) * k * 4)
	var step := secs / eighths
	var per := eighths / k
	var pattern := [0, 1, 2, 3, 2, 1, 2, 1]
	var cache := {}
	for e in eighths:
		var tri := _triad(int(prog[e / per]), mode)
		var tones := [tri[0], tri[1], tri[2], tri[0] + 12]
		var st: int = tones[pattern[(e % per) % pattern.size()]]
		var hz := _semi(root, st)
		if not cache.has(st):
			cache[st] = _pluck(hz, minf(1.4, secs))
		var start := int(e * step * RATE + rng.randf_range(0.0, 0.008) * RATE)
		_add_wrapped(out, start, cache[st], 0.55 + rng.randf_range(-0.08, 0.08) + (0.12 if e % 2 == 0 else 0.0))
		if e % per == 0:
			_add_wrapped(out, int(e * step * RATE), _pluck(_semi(root, tri[0]) * 0.5, minf(2.0, secs)), 0.8)
	return out


## Low sustained drone: root with a slow-beating double, a second voice by `tension`
## (0 fifth, 1 minor-second rub, 2 tritone) that swells in and out, and dark noise underneath.
static func _drone(rec: Dictionary, secs: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n := int(secs * RATE)
	var total := n + int(SEAM * RATE)
	var buf := _brown(total, rng, true)
	var root := float(rec.get("root_hz", 98.0))
	var tension := clampi(int(rec.get("tension", 0)), 0, 2)
	var f1 := TAU * _q(root, secs)
	var f1b := TAU * _q(root, secs) + TAU * maxf(1.0, roundf(0.7 * secs)) / secs
	var f2 := TAU * _q(_semi(root, DRONE_INTERVALS[tension]), secs)
	var sub := TAU * _q(root * 0.5, secs)
	var swell := TAU * 2.0 / secs
	for i in total:
		var t := float(i) / RATE
		var sw := 0.5 - 0.5 * cos(swell * t)
		buf[i] = 0.5 * sin(f1 * t) + 0.35 * sin(f1b * t) + 0.35 * sw * sin(f2 * t) + 0.45 * sin(sub * t) + buf[i] * 4.0
	return _seam(buf, n)


## Sparse bell strikes (inharmonic partials, long ring that wraps the loop) over a soft fifth.
## `strikes` per loop; `notes` are semitones above the root (default: tones of the tonic triad).
static func _bells(rec: Dictionary, secs: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n := int(secs * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var root := float(rec.get("root_hz", 220.0))
	var mode := str(rec.get("mode", "minor"))
	var notes: Array = rec.get("notes", _triad(1, mode) + [12])
	var strikes := clampi(int(rec.get("strikes", 4)), 1, 16)
	var d1 := TAU * _q(root * 0.5, secs)
	var d2 := TAU * _q(root * 0.75, secs)
	for i in n:
		var t := float(i) / RATE
		out[i] = 0.12 * sin(d1 * t) + 0.08 * sin(d2 * t)
	var partials := [[1.0, 1.0, 0.9], [2.76, 0.45, 1.6], [5.4, 0.22, 3.0]]
	var m := int(minf(secs, 4.5) * RATE)
	var cache := {}
	for s in strikes:
		var st := float(notes[rng.randi_range(0, notes.size() - 1)])
		if not cache.has(st):
			cache[st] = _bell(_semi(root, st), m, partials)
		var start := int((s + rng.randf_range(0.0, 0.25)) * secs / strikes * RATE)
		_add_wrapped(out, start, cache[st], 0.5 + rng.randf_range(-0.1, 0.1))
	return out


## One bell strike: partials [ratio, amplitude, decay per second], envelopes by recurrence.
static func _bell(hz: float, m: int, partials: Array) -> PackedFloat32Array:
	var note := PackedFloat32Array()
	note.resize(m)
	for p in partials:
		var w := TAU * hz * float(p[0]) / RATE
		var k := exp(-float(p[2]) / RATE)
		var env := float(p[1])
		for j in m:
			note[j] += env * sin(w * j)
			env *= k
	var atk := mini(m, int(RATE / 400.0))
	for j in atk:
		note[j] *= float(j) / atk
	return note


## Ambient layer mixed under a looping preset. Event-based beds (fire, rain, drip) place
## their events across the seam so the loop has no gap.
static func _bed(kind: String, n: int, secs: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var total := n + int(SEAM * RATE)
	var buf: PackedFloat32Array
	match kind:
		"wind":
			buf = _brown(total, rng, true)
			var a := TAU * 2.0 / secs
			var b := TAU * 3.0 / secs
			for i in total:
				var t := float(i) / RATE
				buf[i] *= 0.35 + 0.35 * (0.5 + 0.5 * sin(a * t)) + 0.3 * (0.5 + 0.5 * sin(b * t + 1.3))
		"river":
			buf = _brown(total, rng, false)
			var a := TAU * 5.0 / secs
			for i in total:
				buf[i] *= 0.8 + 0.2 * sin(a * float(i) / RATE)
		"surf":
			buf = _brown(total, rng, true)
			var hiss := _brown(total, rng, false)
			var waves := maxi(1, roundi(secs / 6.0))
			var a := TAU * waves / secs
			for i in total:
				var e := 0.5 - 0.5 * cos(a * float(i) / RATE)
				e *= e
				buf[i] = buf[i] * (0.25 + 0.75 * e) + hiss[i] * 0.4 * e * e
		"crowd":
			buf = _brown(total, rng, false)
			var m1 := TAU * _q(3.1, secs)
			var m2 := TAU * _q(4.7, secs)
			var m3 := TAU * _q(6.3, secs)
			for i in total:
				var t := float(i) / RATE
				buf[i] *= 0.4 + 0.2 * absf(sin(m1 * t)) + 0.2 * absf(sin(m2 * t + 0.7)) + 0.2 * absf(sin(m3 * t + 2.1))
		"fire":
			buf = _brown(total, rng, true)
			for i in total:
				buf[i] *= 0.5
			_events(buf, rng, roundi(secs * 7.0), 0.004, 0.012, func(j: int, len_j: int): return rng.randf_range(-1.0, 1.0) * exp(-float(j) / len_j * 4.0) * 0.12)
		"rain":
			buf = _brown(total, rng, false)
			for i in total:
				buf[i] *= 0.6
			_events(buf, rng, roundi(secs * 40.0), 0.002, 0.005, func(j: int, len_j: int): return rng.randf_range(-1.0, 1.0) * exp(-float(j) / len_j * 3.0) * 0.03)
		"drip":
			buf = _brown(total, rng, true)
			for i in total:
				buf[i] *= 0.15
			var drips := maxi(1, roundi(secs * 0.8))
			for d in drips:
				var at := rng.randi_range(0, total - 1)
				var f0 := rng.randf_range(900.0, 1400.0)
				for echo in [[0, 1.0], [int(0.19 * RATE), 0.35], [int(0.41 * RATE), 0.12]]:
					var m := int(0.06 * RATE)
					for j in m:
						var t := float(j) / RATE
						var idx: int = (at + echo[0] + j) % total
						buf[idx] += sin(TAU * (f0 + 9000.0 * t) * t) * exp(-t * 70.0) * 0.05 * echo[1]
		_:
			buf = PackedFloat32Array()
			buf.resize(total)
	return _seam(buf, n)


## Scatters `count` short events of random length (seconds) over the buffer, wrapping at the end.
static func _events(buf: PackedFloat32Array, rng: RandomNumberGenerator, count: int, min_s: float, max_s: float, shape: Callable) -> void:
	var total := buf.size()
	for c in count:
		var at := rng.randi_range(0, total - 1)
		var m := maxi(1, int(rng.randf_range(min_s, max_s) * RATE))
		var amp := rng.randf_range(0.3, 1.0)
		for j in m:
			buf[(at + j) % total] += float(shape.call(j, m)) * amp
