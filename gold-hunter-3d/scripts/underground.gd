class_name Underground
extends Node3D
## Yeraltı kompleksi: giriş odası, tünel, hazine salonu, sandıklar ve meşaleler.

const ORIGIN := Vector3(0, -60, 0)

var chests: Array = []     # [{id, node, lid, opened}]
var torches: Array = []    # OmniLight3D
var exit_pos := Vector3.ZERO
var spawn_pos := Vector3.ZERO
var _t := 0.0


func build(world: World) -> void:
	position = ORIGIN
	var stone := World.mat(Color(0.42, 0.38, 0.33), 0.97)
	var nt := NoiseTexture2D.new()
	var nn := FastNoiseLite.new()
	nn.frequency = 0.15
	nt.noise = nn
	nt.seamless = true
	var g := Gradient.new()
	g.set_color(0, Color(0.55, 0.55, 0.55))
	g.set_color(1, Color(1, 1, 1))
	nt.color_ramp = g
	stone.albedo_texture = nt
	stone.uv1_triplanar = true
	stone.uv1_scale = Vector3(0.5, 0.5, 0.5)
	var floor_m := World.mat(Color(0.33, 0.27, 0.2), 0.98)
	floor_m.albedo_texture = nt
	floor_m.uv1_triplanar = true
	var wood := World.mat(Color(0.30, 0.2, 0.12), 0.9)
	# Giriş odası (6x6), tünel (z yönünde 12m), hazine salonu (10x10)
	_room(world, Vector3(0, 0, 0), Vector3(6, 3.2, 6), stone, floor_m, [Vector3(0, 0, 3)])
	_room(world, Vector3(0, 0, 9 + 5), Vector3(10, 4.5, 10), stone, floor_m, [Vector3(0, 0, -5)])
	# Tünel
	var tz0 := 3.0
	var tz1 := 9.0
	var tl := tz1 - tz0
	var tc := Vector3(0, 0, (tz0 + tz1) * 0.5)
	world.add_box(self, tc + Vector3(0, -0.1, 0), Vector3(2.4, 0.2, tl), floor_m)
	world.add_box(self, tc + Vector3(0, 2.7, 0), Vector3(2.4, 0.3, tl), stone)
	world.add_box(self, tc + Vector3(-1.35, 1.3, 0), Vector3(0.3, 2.8, tl), stone)
	world.add_box(self, tc + Vector3(1.35, 1.3, 0), Vector3(0.3, 2.8, tl), stone)
	# Tünel destek kirişleri
	for z in [4.0, 6.0, 8.0]:
		world.add_box(self, Vector3(-1.1, 1.25, z), Vector3(0.2, 2.5, 0.2), wood, false)
		world.add_box(self, Vector3(1.1, 1.25, z), Vector3(0.2, 2.5, 0.2), wood, false)
		world.add_box(self, Vector3(0, 2.45, z), Vector3(2.4, 0.2, 0.2), wood, false)
	# Merdiven (çıkış)
	for i in 6:
		world.add_box(self, Vector3(0, (i + 1) * 0.15, -1.0 - i * 0.35), Vector3(1.6, (i + 1) * 0.3, 0.35), stone, false)
	exit_pos = ORIGIN + Vector3(0, 0, -2.2)
	spawn_pos = ORIGIN + Vector3(0, 0.2, -0.8)
	var ladder_light := OmniLight3D.new()
	ladder_light.light_color = Color(0.7, 0.8, 1.0)
	ladder_light.light_energy = 0.8
	ladder_light.omni_range = 4.0
	ladder_light.position = Vector3(0, 2.8, -2.4)
	add_child(ladder_light)
	# Sütunlar ve dekor
	for p in [Vector3(-3.5, 0, 10.5), Vector3(3.5, 0, 10.5), Vector3(-3.5, 0, 17.5), Vector3(3.5, 0, 17.5)]:
		world.add_box(self, p + Vector3(0, 2.25, 0), Vector3(0.7, 4.5, 0.7), stone)
	var gold := World.mat(Color(1.0, 0.78, 0.25), 0.3, 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for i in 26:
		var p := Vector3(rng.randf_range(-4, 4), 0.04, rng.randf_range(15.5, 18.5))
		var c := CylinderMesh.new()
		c.top_radius = 0.06
		c.bottom_radius = 0.06
		c.height = 0.02
		var mi := MeshInstance3D.new()
		mi.mesh = c
		mi.material_override = gold
		mi.position = p
		mi.rotation = Vector3(rng.randf() * 0.4, 0, rng.randf() * 0.4)
		add_child(mi)
	# Meşaleler
	for p in [Vector3(-2.7, 1.8, 0), Vector3(2.7, 1.8, 0), Vector3(-4.7, 2.2, 11), Vector3(4.7, 2.2, 11),
			Vector3(-4.7, 2.2, 17), Vector3(4.7, 2.2, 17), Vector3(0, 1.8, 6)]:
		_torch(world, p, wood)
	# Sandıklar
	var ids := [1001, 1002, 1003]
	var cpos := [Vector3(-3, 0, 18), Vector3(0, 0, 18.4), Vector3(3, 0, 18)]
	for i in 3:
		chests.append(make_chest(world, self, cpos[i], ids[i], GameState.opened_chests.has(ids[i])))


func _room(world: World, c: Vector3, size: Vector3, wall: Material, floor_m: Material, doors: Array) -> void:
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	world.add_box(self, c + Vector3(0, -0.1, 0), Vector3(size.x, 0.2, size.z), floor_m)
	world.add_box(self, c + Vector3(0, size.y + 0.15, 0), Vector3(size.x, 0.3, size.z), wall)
	# z duvarları (kapı payı ile)
	for sgn in [-1.0, 1.0]:
		var has_door := false
		for d in doors:
			if signf(d.z) == sgn:
				has_door = true
		var z: float = c.z + sgn * hz
		if has_door:
			var seg := (size.x - 2.4) * 0.5
			world.add_box(self, Vector3(c.x - hx + seg * 0.5, size.y * 0.5, z), Vector3(seg, size.y, 0.4), wall)
			world.add_box(self, Vector3(c.x + hx - seg * 0.5, size.y * 0.5, z), Vector3(seg, size.y, 0.4), wall)
			world.add_box(self, Vector3(c.x, (size.y + 2.8) * 0.5, z), Vector3(2.4, size.y - 2.8, 0.4), wall)
		else:
			world.add_box(self, Vector3(c.x, size.y * 0.5, z), Vector3(size.x, size.y, 0.4), wall)
	world.add_box(self, Vector3(c.x - hx, size.y * 0.5, c.z), Vector3(0.4, size.y, size.z), wall)
	world.add_box(self, Vector3(c.x + hx, size.y * 0.5, c.z), Vector3(0.4, size.y, size.z), wall)


func _torch(world: World, p: Vector3, wood: Material) -> void:
	world.add_box(self, p, Vector3(0.08, 0.5, 0.08), wood, false)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.62, 0.28)
	l.light_energy = 1.6
	l.omni_range = 7.5
	l.shadow_enabled = false
	l.position = p + Vector3(0, 0.45, 0)
	add_child(l)
	torches.append(l)
	var f := CPUParticles3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.05
	fm.height = 0.1
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.55, 0.15)
	m.vertex_color_use_as_albedo = true
	fm.material = m
	f.mesh = fm
	f.amount = 24
	f.lifetime = 0.6
	f.direction = Vector3.UP
	f.spread = 15
	f.initial_velocity_min = 0.3
	f.initial_velocity_max = 0.7
	f.gravity = Vector3(0, 0.6, 0)
	f.scale_amount_min = 0.6
	f.scale_amount_max = 1.4
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.85, 0.3))
	grad.set_color(1, Color(0.8, 0.15, 0.02, 0.0))
	f.color_ramp = grad
	f.position = p + Vector3(0, 0.3, 0)
	add_child(f)


static func make_chest(world: World, parent: Node3D, pos: Vector3, id: int, opened: bool) -> Dictionary:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	var wood := World.mat(Color(0.38, 0.22, 0.10), 0.8)
	var metal := World.mat(Color(0.85, 0.65, 0.2), 0.35, 0.9)
	world.add_box(root, Vector3(0, 0.3, 0), Vector3(1.1, 0.6, 0.7), wood)
	world.add_box(root, Vector3(-0.45, 0.3, 0), Vector3(0.06, 0.62, 0.72), metal, false)
	world.add_box(root, Vector3(0.45, 0.3, 0), Vector3(0.06, 0.62, 0.72), metal, false)
	world.add_box(root, Vector3(0, 0.55, 0.36), Vector3(0.15, 0.15, 0.03), metal, false)
	var gold := World.mat(Color(1.0, 0.8, 0.3), 0.25, 1.0)
	gold.emission_enabled = true
	gold.emission = Color(0.6, 0.4, 0.05)
	world.add_box(root, Vector3(0, 0.58, 0), Vector3(1.0, 0.06, 0.6), gold, false)
	var lid := Node3D.new()
	lid.position = Vector3(0, 0.6, -0.35)
	root.add_child(lid)
	world.add_box(lid, Vector3(0, 0.1, 0.35), Vector3(1.12, 0.2, 0.72), wood, false)
	world.add_box(lid, Vector3(-0.45, 0.1, 0.35), Vector3(0.06, 0.22, 0.74), metal, false)
	world.add_box(lid, Vector3(0.45, 0.1, 0.35), Vector3(0.06, 0.22, 0.74), metal, false)
	if opened:
		lid.rotation.x = -1.9
	return {"id": id, "node": root, "lid": lid, "opened": opened}


func _process(delta: float) -> void:
	_t += delta
	for i in torches.size():
		torches[i].light_energy = 1.5 + sin(_t * 13.0 + i * 1.7) * 0.15 + sin(_t * 7.3 + i) * 0.1
