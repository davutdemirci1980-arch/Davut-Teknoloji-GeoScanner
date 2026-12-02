class_name Underground
extends Node3D
## Yeraltı kompleksi: giriş odası, tünel, hazine salonu, sembol bulmacası,
## gizli kayan kapı ve gizli oda. Boşluk yerleşimi gradyometre verisiyle ortaktır.

const ORIGIN := Vector3(0, -60, 0)
const SYMBOLS := ["GÜNEŞ", "AY", "YILDIZ", "ŞİMŞEK"]
const SOLUTION := [1, 2, 0]   # AY - YILDIZ - GÜNEŞ
## Yerel koordinatlar (giriş odası zemini merkezi = 0). World bu düzeni harabenin altına yerleştirir.
const VOID_LAYOUT := [
	{"name": "Giriş odası", "aabb": AABB(Vector3(-3, 0, -3), Vector3(6, 3.2, 6))},
	{"name": "Tünel", "aabb": AABB(Vector3(-1.2, 0, 3), Vector3(2.4, 2.8, 6))},
	{"name": "Hazine salonu", "aabb": AABB(Vector3(-5, 0, 9), Vector3(10, 4.5, 10))},
	{"name": "Gizli oda", "aabb": AABB(Vector3(5, 0, 12), Vector3(4, 3, 4))},
	{"name": "Çökmüş geçit", "aabb": AABB(Vector3(-11, 0, 12.8), Vector3(6, 2.8, 2.4))},
	{"name": "Su basmış oda", "aabb": AABB(Vector3(-19, 0, 10), Vector3(8, 3.5, 8))},
]
const FLOOD_AABB := AABB(Vector3(-19, -1, 10), Vector3(8, 4, 8))
const RUBBLE_HITS := 4

var chests: Array = []
var torches: Array = []
var pedestals: Array = []    # [{node, top, label, pos}]
var secret_door: Node3D
var exit_pos := Vector3.ZERO
var spawn_pos := Vector3.ZERO
var _t := 0.0
var rubble: Node3D
var rubble_pos := Vector3.ZERO
var flood_water: MeshInstance3D


func build(world: World) -> void:
	position = ORIGIN
	var stone := World.stone_mat(Color(0.42, 0.38, 0.33))
	stone.uv1_scale = Vector3(0.5, 0.5, 0.5)
	var floor_m := World.stone_mat(Color(0.33, 0.27, 0.2))
	var wood := World.mat(Color(0.30, 0.2, 0.12), 0.9)
	_room(world, Vector3(0, 0, 0), Vector3(6, 3.2, 6), stone, floor_m, [1], Vector2.ZERO)
	_room(world, Vector3(0, 0, 14), Vector3(10, 4.5, 10), stone, floor_m, [-1], Vector2(12.8, 15.2), Vector2(12.8, 15.2))
	_build_west_wing(world, stone, floor_m, wood)
	var tc := Vector3(0, 0, 6)
	world.add_box(self, tc + Vector3(0, -0.1, 0), Vector3(2.4, 0.2, 6), floor_m)
	world.add_box(self, tc + Vector3(0, 2.95, 0), Vector3(2.4, 0.3, 6), stone)
	world.add_box(self, tc + Vector3(-1.35, 1.4, 0), Vector3(0.3, 2.8, 6), stone)
	world.add_box(self, tc + Vector3(1.35, 1.4, 0), Vector3(0.3, 2.8, 6), stone)
	for z in [4.0, 6.0, 8.0]:
		world.add_box(self, Vector3(-1.1, 1.25, z), Vector3(0.2, 2.5, 0.2), wood, false)
		world.add_box(self, Vector3(1.1, 1.25, z), Vector3(0.2, 2.5, 0.2), wood, false)
		world.add_box(self, Vector3(0, 2.45, z), Vector3(2.4, 0.2, 0.2), wood, false)
	var plaque := Label3D.new()
	plaque.text = "Soldan sağa:\nÖnce gece doğar,\nsonra gökte bin göz parlar,\nen son sabah yükselir."
	plaque.font_size = 40
	plaque.pixel_size = 0.004
	plaque.modulate = Color(0.95, 0.85, 0.6)
	plaque.position = Vector3(-1.18, 1.6, 6)
	plaque.rotation.y = PI / 2
	add_child(plaque)
	for i in 6:
		world.add_box(self, Vector3(0, (i + 1) * 0.15, -1.0 - i * 0.35), Vector3(1.6, (i + 1) * 0.3, 0.35), stone, false)
	exit_pos = ORIGIN + Vector3(0, 0, -2.2)
	spawn_pos = ORIGIN + Vector3(0, 0.2, -0.6)
	var ladder_light := OmniLight3D.new()
	ladder_light.light_color = Color(0.7, 0.8, 1.0)
	ladder_light.light_energy = 0.8
	ladder_light.omni_range = 4.0
	ladder_light.position = Vector3(0, 2.8, -2.4)
	add_child(ladder_light)
	for p in [Vector3(-3.5, 0, 10.5), Vector3(-3.5, 0, 17.5), Vector3(3.5, 0, 17.5)]:
		world.add_box(self, p + Vector3(0, 2.25, 0), Vector3(0.7, 4.5, 0.7), stone)
	var gold := World.mat(Color(1.0, 0.78, 0.25), 0.3, 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for i in 26:
		var c := CylinderMesh.new()
		c.top_radius = 0.06
		c.bottom_radius = 0.06
		c.height = 0.02
		var mi := MeshInstance3D.new()
		mi.mesh = c
		mi.material_override = gold
		mi.position = Vector3(rng.randf_range(-4, 4), 0.04, rng.randf_range(15.5, 18.5))
		mi.rotation = Vector3(rng.randf() * 0.4, 0, rng.randf() * 0.4)
		add_child(mi)
	for p in [Vector3(-2.7, 1.8, 0), Vector3(2.7, 1.8, 0), Vector3(-4.7, 2.2, 11), Vector3(4.7, 2.2, 10),
			Vector3(-4.7, 2.2, 17), Vector3(4.7, 2.2, 18), Vector3(0, 1.8, 6), Vector3(7, 2.0, 15.7)]:
		_torch(world, p, wood)
	for i in 3:
		var pp := Vector3(-3.0 + i * 3.0, 0, 11.6)
		var n := Node3D.new()
		n.position = pp
		add_child(n)
		world.add_box(n, Vector3(0, 0.5, 0), Vector3(0.7, 1.0, 0.7), stone)
		var top := Node3D.new()
		top.position = Vector3(0, 1.15, 0)
		n.add_child(top)
		world.add_box(top, Vector3.ZERO, Vector3(0.6, 0.3, 0.6), World.mat(Color(0.55, 0.45, 0.25), 0.6, 0.4), false)
		var lbl := Label3D.new()
		lbl.font_size = 48
		lbl.pixel_size = 0.0028
		lbl.modulate = Color(1.0, 0.85, 0.4)
		lbl.outline_size = 8
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.position = Vector3(0, 0.55, 0)
		n.add_child(lbl)
		lbl.position = Vector3(0, 1.75, 0)
		pedestals.append({"node": n, "top": top, "label": lbl, "pos": ORIGIN + pp})
	_refresh_pedestals()
	secret_door = Node3D.new()
	secret_door.position = Vector3(5, 0, 14)
	add_child(secret_door)
	world.add_box(secret_door, Vector3(0, 1.4, 0), Vector3(0.45, 2.8, 2.4), stone)
	if GameState.puzzle_solved:
		secret_door.position.y = -3.0
	world.add_box(self, Vector3(7, -0.1, 14), Vector3(4, 0.2, 4), floor_m)
	world.add_box(self, Vector3(7, 3.15, 14), Vector3(4, 0.3, 4), stone)
	world.add_box(self, Vector3(9.2, 1.5, 14), Vector3(0.4, 3.0, 4.4), stone)
	world.add_box(self, Vector3(7, 1.5, 11.8), Vector3(4.4, 3.0, 0.4), stone)
	world.add_box(self, Vector3(7, 1.5, 16.2), Vector3(4.4, 3.0, 0.4), stone)
	var ids := [1001, 1002, 1003, 1004]
	var cpos := [Vector3(-3, 0, 18), Vector3(0, 0, 18.4), Vector3(3, 0, 18), Vector3(8.2, 0, 14)]
	for i in 4:
		var c := make_chest(world, self, cpos[i], ids[i], GameState.opened_chests.has(ids[i]))
		if i == 3:
			c["node"].rotation.y = -PI / 2
		chests.append(c)
	# Su basmış odadaki sandık (chests[4])
	var c5 := make_chest(world, self, Vector3(-17.0, 0, 16.0), 1005, GameState.opened_chests.has(1005))
	c5["node"].rotation.y = PI / 2
	chests.append(c5)
	world.add_occluder(self, Vector3(0, 4.8, 14), Vector3(10, 0.3, 10))
	world.add_occluder(self, Vector3(0, 3.5, 0), Vector3(6, 0.3, 6))


func _room(world: World, c: Vector3, size: Vector3, wall: Material, floor_m: Material, zdoors: Array, xdoor: Vector2, xdoor_neg := Vector2.ZERO) -> void:
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	world.add_box(self, c + Vector3(0, -0.1, 0), Vector3(size.x, 0.2, size.z), floor_m)
	world.add_box(self, c + Vector3(0, size.y + 0.15, 0), Vector3(size.x, 0.3, size.z), wall)
	for sgn in [-1, 1]:
		var z: float = c.z + sgn * hz
		if zdoors.has(sgn):
			var seg := (size.x - 2.4) * 0.5
			world.add_box(self, Vector3(c.x - hx + seg * 0.5, size.y * 0.5, z), Vector3(seg, size.y, 0.4), wall)
			world.add_box(self, Vector3(c.x + hx - seg * 0.5, size.y * 0.5, z), Vector3(seg, size.y, 0.4), wall)
			world.add_box(self, Vector3(c.x, (size.y + 2.8) * 0.5, z), Vector3(2.4, size.y - 2.8, 0.4), wall)
		else:
			world.add_box(self, Vector3(c.x, size.y * 0.5, z), Vector3(size.x, size.y, 0.4), wall)
	if xdoor_neg == Vector2.ZERO:
		world.add_box(self, Vector3(c.x - hx, size.y * 0.5, c.z), Vector3(0.4, size.y, size.z), wall)
	else:
		var z0 := c.z - hz
		var z1 := c.z + hz
		world.add_box(self, Vector3(c.x - hx, size.y * 0.5, (z0 + xdoor_neg.x) * 0.5), Vector3(0.4, size.y, xdoor_neg.x - z0), wall)
		world.add_box(self, Vector3(c.x - hx, size.y * 0.5, (xdoor_neg.y + z1) * 0.5), Vector3(0.4, size.y, z1 - xdoor_neg.y), wall)
		world.add_box(self, Vector3(c.x - hx, (size.y + 2.8) * 0.5, (xdoor_neg.x + xdoor_neg.y) * 0.5), Vector3(0.4, size.y - 2.8, xdoor_neg.y - xdoor_neg.x), wall)
	if xdoor == Vector2.ZERO:
		world.add_box(self, Vector3(c.x + hx, size.y * 0.5, c.z), Vector3(0.4, size.y, size.z), wall)
	else:
		var z0 := c.z - hz
		var z1 := c.z + hz
		world.add_box(self, Vector3(c.x + hx, size.y * 0.5, (z0 + xdoor.x) * 0.5), Vector3(0.4, size.y, xdoor.x - z0), wall)
		world.add_box(self, Vector3(c.x + hx, size.y * 0.5, (xdoor.y + z1) * 0.5), Vector3(0.4, size.y, z1 - xdoor.y), wall)
		world.add_box(self, Vector3(c.x + hx, (size.y + 2.8) * 0.5, (xdoor.x + xdoor.y) * 0.5), Vector3(0.4, size.y - 2.8, xdoor.y - xdoor.x), wall)


## Batı kanadı: kazmayla açılan çökmüş geçit ve su basmış oda (içinde sandık)
func _build_west_wing(world: World, stone: Material, floor_m: Material, wood: Material) -> void:
	var cz := 14.0
	world.add_box(self, Vector3(-8, -0.1, cz), Vector3(6, 0.2, 2.4), floor_m)
	world.add_box(self, Vector3(-8, 2.95, cz), Vector3(6, 0.3, 2.4), stone)
	world.add_box(self, Vector3(-8, 1.4, cz - 1.35), Vector3(6, 2.8, 0.3), stone)
	world.add_box(self, Vector3(-8, 1.4, cz + 1.35), Vector3(6, 2.8, 0.3), stone)
	# çökmüş tavan parçaları ve kırık kirişler
	world.add_box(self, Vector3(-9.5, 2.5, cz), Vector3(0.2, 0.2, 2.4), wood, false, 0.4)
	rubble_pos = ORIGIN + Vector3(-7.5, 0.5, cz)
	if not GameState.rubble_cleared:
		rubble = Node3D.new()
		rubble.position = Vector3(-7.5, 0, cz)
		add_child(rubble)
		var rm := World.stone_mat(Color(0.36, 0.32, 0.27))
		world.add_box(rubble, Vector3(0, 0.6, 0), Vector3(1.2, 1.2, 2.3), rm)
		world.add_box(rubble, Vector3(0.3, 1.6, -0.4), Vector3(0.9, 0.8, 1.2), rm, true, 0.5)
		world.add_box(rubble, Vector3(-0.2, 1.8, 0.5), Vector3(0.8, 0.9, 1.0), rm, true, -0.3)
		world.add_box(rubble, Vector3(0.1, 2.5, 0), Vector3(1.0, 0.6, 2.2), rm, true, 0.2)
	# su basmış oda
	_room(world, Vector3(-15, 0, 14), Vector3(8, 3.5, 8), stone, floor_m, [], Vector2(12.8, 15.2))
	flood_water = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(7.6, 7.6)
	flood_water.mesh = pm
	flood_water.material_override = world.water_mat
	flood_water.position = Vector3(-15, 0.85, 14)
	add_child(flood_water)
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.3, 0.6, 0.9)
	glow.light_energy = 0.7
	glow.omni_range = 7.0
	glow.position = Vector3(-15, 2.6, 14)
	add_child(glow)
	_torch(world, Vector3(-11.4, 1.8, 11.0), wood)


func in_flood(p: Vector3) -> bool:
	return FLOOD_AABB.has_point(p - ORIGIN)


## Kazma darbesi: enkaz yeterince vurulunca geçit açılır
func hit_rubble() -> bool:
	if rubble == null:
		return false
	GameState.rubble_hits += 1
	var tw := create_tween()
	tw.tween_property(rubble, "position:x", rubble.position.x + 0.08, 0.05)
	tw.tween_property(rubble, "position:x", rubble.position.x, 0.05)
	if GameState.rubble_hits >= RUBBLE_HITS:
		GameState.rubble_cleared = true
		var r := rubble
		rubble = null
		for b in r.find_children("*", "StaticBody3D", true, false):
			b.queue_free()
		var t2 := create_tween()
		t2.tween_property(r, "position:y", -3.0, 1.5).set_trans(Tween.TRANS_QUAD)
		t2.tween_callback(r.queue_free)
		return true
	return false


func _refresh_pedestals() -> void:
	for i in pedestals.size():
		var s: int = GameState.puzzle_state[i]
		pedestals[i]["label"].text = SYMBOLS[s]
		pedestals[i]["top"].rotation.y = s * PI / 2


## Kaide sembolünü çevirir. Dönüş: bulmaca bu hamleyle çözüldüyse true.
func rotate_symbol(i: int) -> bool:
	if GameState.puzzle_solved:
		return false
	GameState.puzzle_state[i] = (GameState.puzzle_state[i] + 1) % SYMBOLS.size()
	_refresh_pedestals()
	if GameState.puzzle_state == SOLUTION:
		GameState.puzzle_solved = true
		var tw := create_tween()
		tw.tween_property(secret_door, "position:y", -3.0, 3.0).set_trans(Tween.TRANS_SINE)
		return true
	return false


func _torch(world: World, p: Vector3, wood: Material) -> void:
	world.add_box(self, p, Vector3(0.08, 0.5, 0.08), wood, false)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.62, 0.28)
	l.light_energy = 1.6
	l.omni_range = 7.5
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
