class_name TreasureMoment
extends Node3D
## Hazine anları (Faz 5): gömülü sandık topraktan yavaşça yükselir (toz), sinematik kamera etrafında
## döner, hazine müziği (prosedürel, lisanssız) çalar, kapak açılınca içi parlar, fiziksel altın
## sikkeler ve mücevherler saçılır, zemine düşer ve oyuncuya toplanır. Kamera sonra oyuncuya döner.

const COIN_N := 14
const GEM_N := 6

var main
var cam: Camera3D
var active := false
var chest: Dictionary = {}
var loot: Array = []           # RigidBody3D
var glow: OmniLight3D
var _t := 0.0
var _center := Vector3.ZERO
var _on_open: Callable
var _phase := ""
var music: AudioStreamPlayer
var collected := 0


func _ready() -> void:
	cam = Camera3D.new()
	cam.fov = 55
	add_child(cam)
	music = AudioStreamPlayer.new()
	music.stream = fanfare(0)
	add_child(music)


## Prosedürel hazine fanfarı: yükselen arpej + parıltı (uygarlığa göre gam)
static func fanfare(culture: int) -> AudioStreamWAV:
	var rate := 22050
	var scales := [[0, 4, 7, 12, 16, 19, 24], [0, 3, 7, 10, 12, 15, 19], [0, 2, 5, 7, 9, 12, 14], [0, 5, 7, 12, 17, 19, 24], [0, 1, 5, 7, 8, 12, 13], [0, 4, 6, 11, 12, 16, 18]]
	var sc: Array = scales[culture % scales.size()]
	var base := 220.0 * pow(2.0, (culture % 4) / 12.0)
	var dur := 3.2
	var s := PackedFloat32Array()
	s.resize(int(rate * dur))
	for n in sc.size():
		var f := base * pow(2.0, sc[n] / 12.0)
		var t0 := n * 0.22
		for i in range(int(t0 * rate), s.size()):
			var t := i / float(rate) - t0
			var env := exp(-t * 2.2) * minf(1.0, t * 60.0)
			s[i] += (sin(TAU * f * t) * 0.6 + sin(TAU * f * 2.0 * t) * 0.25 + sin(TAU * f * 3.0 * t) * 0.1) * env * 0.16
	# son akor + parıltı
	for i in range(int(1.6 * rate), s.size()):
		var t := i / float(rate) - 1.6
		var env := exp(-t * 1.2)
		for k in [0, 4, 7]:
			s[i] += sin(TAU * base * 2.0 * pow(2.0, (sc[k % sc.size()]) / 12.0) * t) * env * 0.08
		s[i] += sin(TAU * 3520.0 * t) * exp(-fmod(t, 0.18) * 30.0) * 0.03 * env
	return Sfx.make_wav(s)


## Gömülü sandık anını başlat. on_open: kapak açılınca çağrılır (eşyaları verir)
func play(m, pos: Vector3, on_open: Callable, culture := 0) -> void:
	main = m
	active = true
	_t = 0.0
	_phase = "rise"
	_center = pos
	_on_open = on_open
	collected = 0
	for b in loot:
		if is_instance_valid(b):
			b.queue_free()
	loot.clear()
	chest = Underground.make_chest(main.world, self, pos - Vector3(0, 0.9, 0), 7000 + randi() % 1000, false)
	music.stream = fanfare(culture)
	music.play()
	glow = OmniLight3D.new()
	glow.light_color = Color(1.0, 0.78, 0.3)
	glow.light_energy = 0.0
	glow.omni_range = 5.0
	glow.position = pos + Vector3(0, 0.7, 0)
	add_child(glow)
	if main.get("dirt_pool") != null:
		main._emit(main.dirt_pool, pos)
	cam.current = true
	main.player.frozen = true

func _process(delta: float) -> void:
	if not active:
		return
	_t += delta
	# sinematik yörünge kamera
	var a := _t * 0.55
	var r := 3.4 - minf(_t, 3.0) * 0.3
	cam.global_position = _center + Vector3(cos(a) * r, 1.6 + sin(_t * 0.7) * 0.2, sin(a) * r)
	cam.look_at(_center + Vector3(0, 0.4, 0))
	match _phase:
		"rise":
			var root: Node3D = chest["node"]
			root.position.y = lerpf(_center.y - 0.9, _center.y, smoothstep(0.0, 1.0, _t / 1.8))
			root.rotation.z = sin(_t * 18.0) * 0.02 * (1.0 - _t / 1.8)
			if _t >= 1.8:
				_phase = "open"
				_t_mark = _t
				var tw := create_tween()
				tw.tween_property(glow, "light_energy", 3.5, 0.8)
				_spawn_loot()
				if _on_open.is_valid():
					_on_open.call()
		"open":
			if _t - _t_mark > 3.2:
				_phase = "collect"
				_t_mark = _t
		"collect":
			var target: Vector3 = main.player.global_position + Vector3(0, 1.0, 0)
			for b in loot:
				if not is_instance_valid(b):
					continue
				b.freeze = true
				b.global_position = b.global_position.lerp(target, minf(1.0, delta * 4.0))
				if b.global_position.distance_to(target) < 0.4:
					b.queue_free()
					collected += 1
			glow.light_energy = maxf(glow.light_energy - delta * 2.0, 0.0)
			if _t - _t_mark > 1.6:
				finish()

var _t_mark := 0.0

func _spawn_loot() -> void:
	var gold := World.mat(Color(1.0, 0.78, 0.25), 0.25, 1.0)
	gold.emission_enabled = true
	gold.emission = Color(0.5, 0.35, 0.05)
	var gem_cols := [Color(0.9, 0.1, 0.2), Color(0.1, 0.5, 1.0), Color(0.1, 0.85, 0.35)]
	for i in COIN_N + GEM_N:
		var b := RigidBody3D.new()
		var cs := CollisionShape3D.new()
		var mi := MeshInstance3D.new()
		if i < COIN_N:
			var cm := CylinderMesh.new()
			cm.top_radius = 0.06
			cm.bottom_radius = 0.06
			cm.height = 0.015
			mi.mesh = cm
			mi.material_override = gold
			var sh := CylinderShape3D.new()
			sh.radius = 0.06
			sh.height = 0.02
			cs.shape = sh
			b.mass = 0.05
		else:
			var pm := PrismMesh.new()
			pm.size = Vector3(0.09, 0.11, 0.09)
			mi.mesh = pm
			var gm := World.mat(gem_cols[i % 3], 0.05, 0.2)
			gm.emission_enabled = true
			gm.emission = gem_cols[i % 3] * 0.6
			mi.material_override = gm
			var sh2 := BoxShape3D.new()
			sh2.size = Vector3(0.08, 0.1, 0.08)
			cs.shape = sh2
			b.mass = 0.08
		b.add_child(cs)
		b.add_child(mi)
		add_child(b)
		b.global_position = _center + Vector3(randf_range(-0.2, 0.2), 0.75, randf_range(-0.15, 0.15))
		b.linear_velocity = Vector3(randf_range(-1.6, 1.6), randf_range(3.0, 4.5), randf_range(-1.6, 1.6))
		b.angular_velocity = Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))
		loot.append(b)

func finish() -> void:
	active = false
	_phase = ""
	for b in loot:
		if is_instance_valid(b):
			b.queue_free()
	loot.clear()
	if chest.has("node") and is_instance_valid(chest["node"]):
		var root: Node3D = chest["node"]
		var tw := create_tween()
		tw.tween_interval(6.0)
		tw.tween_callback(root.queue_free)
	if glow and is_instance_valid(glow):
		glow.queue_free()
	main.player.cam.current = true
	main.player.frozen = false
