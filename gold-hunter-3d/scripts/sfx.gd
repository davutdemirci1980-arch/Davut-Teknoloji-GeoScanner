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
