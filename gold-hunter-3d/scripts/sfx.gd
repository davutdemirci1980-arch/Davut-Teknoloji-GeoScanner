class_name Sfx
## Prosedürel ses üretimi (harici ses dosyası gerektirmez, çevrimdışı çalışır).

const RATE := 22050


static func make_wav(s: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(s.size() * 2)
	for i in s.size():
		data.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = s.size()
	return w


static func dig() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var n := int(RATE * 0.45)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var env := exp(-t * 9.0) * (1.0 - exp(-t * 300.0))
		lp = lerpf(lp, rng.randf_range(-1, 1), 0.25)
		var crunch := rng.randf_range(-1, 1) * 0.25 * exp(-t * 30.0)
		s[i] = (lp * 1.6 + crunch + sin(t * TAU * 70.0) * 0.4 * exp(-t * 14.0)) * env
	return make_wav(s)


static func chime() -> AudioStreamWAV:
	var notes := [523.25, 659.25, 783.99, 1046.5, 1318.5]
	var n := int(RATE * 1.6)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		for k in notes.size():
			var st: float = k * 0.09
			if t >= st:
				var tt := t - st
				v += sin(TAU * notes[k] * tt) * exp(-tt * 3.0) * 0.18
				v += sin(TAU * notes[k] * 2.0 * tt) * exp(-tt * 6.0) * 0.05
		s[i] = v
	return make_wav(s)


static func find_small() -> AudioStreamWAV:
	var n := int(RATE * 0.5)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		var f := 880.0 if t < 0.12 else 1320.0
		s[i] = sin(TAU * f * t) * exp(-fmod(t, 0.12) * 8.0) * 0.3
	return make_wav(s)


static func creak() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var n := int(RATE * 0.9)
	var s := PackedFloat32Array()
	s.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := 90.0 + sin(t * 9.0) * 30.0 + t * 60.0
		ph += f / RATE
		var saw := fmod(ph, 1.0) * 2.0 - 1.0
		s[i] = (saw * 0.25 + rng.randf_range(-0.05, 0.05)) * sin(PI * t / 0.9)
	return make_wav(s)


static func click() -> AudioStreamWAV:
	var n := int(RATE * 0.05)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		s[i] = sin(TAU * 1800.0 * t) * exp(-t * 80.0) * 0.3
	return make_wav(s)


static func wind() -> AudioStreamWAV:
	# Döngülü orman ambiyansı: rüzgâr + ara sıra kuş cıvıltısı
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var dur := 8.0
	var n := int(RATE * dur)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / RATE
		lp = lerpf(lp, rng.randf_range(-1, 1), 0.03)
		lp2 = lerpf(lp2, lp, 0.1)
		var gust := 0.55 + 0.45 * sin(TAU * t / dur) * sin(TAU * t * 2.0 / dur + 1.0)
		var v := lp2 * 2.2 * gust
		# kuşlar
		for b in [[1.3, 3200.0], [1.5, 3600.0], [4.7, 2800.0], [4.85, 3000.0], [6.2, 3900.0]]:
			var bt: float = t - b[0]
			if bt > 0.0 and bt < 0.12:
				v += sin(TAU * (b[1] + bt * 6000.0) * bt) * sin(PI * bt / 0.12) * 0.08
		s[i] = v
	# döngü kenarlarını yumuşat
	var fade := 2000
	for i in fade:
		var a := float(i) / fade
		s[i] = s[i] * a + s[n - fade + i] * (1.0 - a)
	return make_wav(s.slice(0, n - fade), true)


static func cave() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var n := int(RATE * 6.0)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp = lerpf(lp, rng.randf_range(-1, 1), 0.008)
		var v := lp * 1.5
		for d in [0.8, 2.9, 4.4]:
			var dt: float = t - d
			if dt > 0.0 and dt < 0.4:
				v += sin(TAU * (1400.0 - dt * 800.0) * dt) * exp(-dt * 18.0) * 0.12
		s[i] = v
	return make_wav(s, true)


static func _noise_loop(dur: float, seed_v: int, f: Callable) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var n := int(RATE * dur)
	var s := PackedFloat32Array()
	s.resize(n)
	var st := [0.0, 0.0]
	for i in n:
		s[i] = f.call(float(i) / RATE, rng, st)
	var fade := 1500
	for i in fade:
		var a := float(i) / fade
		s[i] = s[i] * a + s[n - fade + i] * (1.0 - a)
	return make_wav(s.slice(0, n - fade), true)


static func rain() -> AudioStreamWAV:
	return _noise_loop(4.0, 21, func(t: float, rng: RandomNumberGenerator, st: Array) -> float:
		st[0] = lerpf(st[0], rng.randf_range(-1, 1), 0.5)
		var drop := 0.0
		if rng.randf() < 0.004:
			st[1] = 1.0
		st[1] *= 0.93
		drop = st[1] * rng.randf_range(-1, 1)
		return st[0] * 0.35 + drop * 0.5)


static func river() -> AudioStreamWAV:
	return _noise_loop(5.0, 23, func(t: float, rng: RandomNumberGenerator, st: Array) -> float:
		st[0] = lerpf(st[0], rng.randf_range(-1, 1), 0.12)
		st[1] = lerpf(st[1], st[0], 0.3)
		return st[1] * (1.4 + 0.5 * sin(t * 3.1) * sin(t * 1.7)))


static func crickets() -> AudioStreamWAV:
	return _noise_loop(4.0, 25, func(t: float, rng: RandomNumberGenerator, st: Array) -> float:
		var v := 0.0
		for c in [[0.0, 4300.0], [1.3, 4700.0], [2.4, 4100.0]]:
			var ph: float = fmod(t + c[0], 1.1)
			if ph < 0.35:
				var g := 1.0 if fmod(ph, 0.05) < 0.03 else 0.0
				v += sin(TAU * c[1] * t) * g * 0.12
		return v)


static func pick_hit() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 13
	var n := int(RATE * 0.35)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		s[i] = (sin(TAU * 1250.0 * t) * 0.5 + sin(TAU * 2310.0 * t) * 0.3) * exp(-t * 22.0) + rng.randf_range(-1, 1) * 0.4 * exp(-t * 40.0)
	return make_wav(s)


static func scan_tick() -> AudioStreamWAV:
	var n := int(RATE * 0.04)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		s[i] = sin(TAU * 2600.0 * t) * exp(-t * 90.0) * 0.25
	return make_wav(s)


static func music() -> AudioStreamWAV:
	# Ana menü için yavaş, gizemli ambiyans (Re minör akorları)
	var chords := [[146.83, 174.61, 220.0], [116.54, 146.83, 174.61], [130.81, 164.81, 196.0], [110.0, 138.59, 164.81]]
	var dur := 16.0
	var n := int(RATE * dur)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		var ci := int(t / 4.0) % 4
		var lt := fmod(t, 4.0)
		var env := smoothstep(0.0, 1.2, lt) * (1.0 - smoothstep(3.0, 4.0, lt)) * 0.6 + 0.15
		var v := 0.0
		for f in chords[ci]:
			v += sin(TAU * f * t) * 0.09 + sin(TAU * f * 2.003 * t) * 0.025
		var mel_notes := [587.33, 523.25, 440.0, 523.25, 466.16, 440.0, 392.0, 440.0]
		var mi := int(t / 2.0) % 8
		var mt := fmod(t, 2.0)
		v += sin(TAU * mel_notes[mi] * t) * exp(-mt * 1.5) * 0.06
		s[i] = v * env
	return make_wav(s, true)


## Gök gürültüsü: alçak frekanslı, yavaş sönen gürleme
static func thunder() -> AudioStreamWAV:
	var n := int(RATE * 3.2)
	var s := PackedFloat32Array()
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += (rng.randf_range(-1, 1) - lp) * 0.04
		lp2 += (lp - lp2) * 0.08
		var env := (1.0 - exp(-t * 30.0)) * exp(-t * 1.1) * (0.7 + 0.3 * sin(t * 7.0))
		s[i] = lp2 * env * 9.0
	return make_wav(s)


## Yüzeye göre ayak sesi: grass (yumuşak hışırtı), sand (uzun kumlu sürtünme), gravel (çıtırtılı),
## stone (sert tık + yankı), water (şıpırtı)
static func step(surface: String, variant: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(surface) + variant * 7
	var dur: float = {"grass": 0.16, "sand": 0.22, "gravel": 0.18, "stone": 0.12, "water": 0.28}[surface]
	var n := int(RATE * dur)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var nz := rng.randf_range(-1, 1)
		var v := 0.0
		match surface:
			"grass":
				lp = lerpf(lp, nz, 0.25)
				v = lp * exp(-t * 28.0) * 0.6
			"sand":
				lp = lerpf(lp, nz, 0.12)
				v = lp * sin(PI * t / dur) * 0.55
			"gravel":
				lp = lerpf(lp, nz, 0.6)
				v = lp * exp(-t * 18.0) * (0.5 + 0.5 * float(rng.randf() < 0.08)) * 0.8
			"stone":
				v = (sin(TAU * 180.0 * t) * 0.5 + nz * 0.5) * exp(-t * 55.0) * 0.8
			"water":
				lp = lerpf(lp, nz, 0.35)
				v = (lp * 0.5 + sin(TAU * (600.0 - t * 1500.0) * t) * 0.2) * exp(-t * 12.0)
		s[i] = v
	return make_wav(s)


## Dinamik müziğin gerilim katmanı: alçak, nabız gibi atan drone (döngü)
static func tension() -> AudioStreamWAV:
	var dur := 8.0
	var n := int(RATE * dur)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		var pulse := 0.55 + 0.45 * pow(absf(sin(PI * t * 1.0)), 6.0)
		s[i] = (sin(TAU * 73.42 * t) * 0.2 + sin(TAU * 110.0 * t) * 0.08 + sin(TAU * 146.83 * t + sin(t) * 2.0) * 0.05) * pulse
	return make_wav(s, true)
