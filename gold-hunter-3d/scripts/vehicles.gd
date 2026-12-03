class_name Vehicles
extends Node3D
## Araç ve ekipman: sürülebilir ATV, kamp çadırı + jeneratör/şarj istasyonu, keşif drone'u
## ve satın alınıp geliştirilebilen merkez binası (müze ve açık artırma burada).

const HQ_POS := Vector2(-12.0, -12.0)
const DRONE_TIME := 60.0

var main
var world: World
var atv: Node3D
var tent: Node3D
var generator: Node3D
var hq: Node3D
var drone: Node3D
var drone_cam: Camera3D
var drone_left := 0.0
var drone_mode := "camera"
var returning := false
var hud: DroneHud
var flying := false


func setup(m) -> void:
	main = m
	world = m.world
	refresh()


## Sahip olunan ekipmana göre dünyadaki nesneleri oluşturur
func refresh() -> void:
	if GameState.has_eq("atv") and atv == null:
		_build_atv()
	if not GameState.camp.is_empty() and tent == null:
		_build_tent(Vector3(GameState.camp[0], GameState.camp[1], GameState.camp[2]))
	if tent != null and GameState.has_eq("generator") and generator == null:
		_build_generator()
	if GameState.hq_level > 0:
		_build_hq()


func _wheel(parent: Node3D, p: Vector3) -> void:
	var c := CylinderMesh.new()
	c.top_radius = 0.33
	c.bottom_radius = 0.33
	c.height = 0.28
	var mi := MeshInstance3D.new()
	mi.mesh = c
	mi.material_override = World.mat(Color(0.08, 0.08, 0.08), 0.9)
	mi.position = p
	mi.rotation.z = PI / 2
	parent.add_child(mi)


func _build_atv() -> void:
	atv = Node3D.new()
	atv.name = "ATV"
	add_child(atv)
	var red := World.mat(Color(0.75, 0.12, 0.08), 0.35, 0.3)
	var dark := World.mat(Color(0.12, 0.12, 0.12), 0.6)
	world.add_box(atv, Vector3(0, 0.6, 0), Vector3(0.95, 0.35, 1.7), red, false)
	world.add_box(atv, Vector3(0, 0.85, 0.25), Vector3(0.55, 0.22, 0.75), dark, false)
	world.add_box(atv, Vector3(0, 0.8, -0.7), Vector3(0.9, 0.18, 0.4), red, false)
	world.add_box(atv, Vector3(0, 1.1, -0.5), Vector3(0.9, 0.06, 0.06), dark, false)
	for p in [Vector3(-0.58, 0.33, 0.6), Vector3(0.58, 0.33, 0.6), Vector3(-0.58, 0.33, -0.6), Vector3(0.58, 0.33, -0.6)]:
		_wheel(atv, p)
	var head_l := SpotLight3D.new()
	head_l.spot_range = 18
	head_l.light_energy = 2.0
	head_l.position = Vector3(0, 0.8, -0.95)
	head_l.visible = false
	head_l.name = "Head"
	atv.add_child(head_l)
	if GameState.atv_pos.size() == 4:
		var a: Array = GameState.atv_pos
		atv.global_position = Vector3(a[0], world.height_at(a[0], a[2]), a[2])
		atv.rotation.y = a[3]
	else:
		var p := World.SPAWN + Vector2(-3.0, 3.0)
		atv.global_position = Vector3(p.x, world.height_at(p.x, p.y), p.y)


func atv_near(p: Vector3) -> bool:
	return atv != null and not main.player.driving and atv.global_position.distance_to(p) < 2.6


func toggle_drive() -> void:
	var pl: Player = main.player
	if pl.driving:
		pl.driving = false
		pl.speed_mul = 1.0
		pl.detector.visible = true
		var side := atv.global_transform.basis.x * 1.3
		pl.global_position = atv.global_position + side + Vector3(0, 0.4, 0)
		GameState.atv_pos = [atv.global_position.x, atv.global_position.y, atv.global_position.z, atv.rotation.y]
		atv.get_node("Head").visible = false
		main.detector_on = true
		main.ui.toast("ATV'den indin.")
	else:
		pl.driving = true
		pl.speed_mul = 2.9
		pl.detector.visible = false
		pl.global_position = atv.global_position + Vector3(0, 0.5, 0)
		pl.yaw = atv.rotation.y
		atv.get_node("Head").visible = main.atmo.is_night()
		main.detector_on = false
		main.ui.toast("ATV'ye bindin. Sürerken dedektör ve kazı kapalı.")
	main.ui.det_btn.text = "Dedektör" if main.detector_on else "Kapalı"


func _process(delta: float) -> void:
	if main == null:
		return
	var pl: Player = main.player
	if pl.driving and atv != null and (main.machines == null or main.machines.cur == ""):
		var g := pl.global_position
		atv.global_position = Vector3(g.x, world.height_at(g.x, g.z), g.z)
		atv.rotation.y = pl.yaw
		var spd := Vector2(pl.velocity.x, pl.velocity.z).length()
		for c in atv.get_children():
			if c is MeshInstance3D and c.mesh is CylinderMesh:
				c.rotation.x += spd * delta * 3.0
	if flying:
		_drone_step(delta)


# --- Kamp ---
func can_camp() -> bool:
	return GameState.has_eq("tent") and not main.in_cave

func set_camp() -> String:
	if not can_camp():
		return "Çadırın yok."
	var p: Vector3 = main.player.global_position + main.player.global_transform.basis.z * -2.0
	p.y = world.height_at(p.x, p.z)
	GameState.camp = [p.x, p.y, p.z]
	if tent != null:
		tent.queue_free()
		tent = null
	if generator != null:
		generator.queue_free()
		generator = null
	_build_tent(p)
	if GameState.has_eq("generator"):
		_build_generator()
	GameState.save_game()
	return "Kamp kuruldu."


func _build_tent(p: Vector3) -> void:
	tent = Node3D.new()
	tent.name = "Tent"
	add_child(tent)
	tent.global_position = p
	var pm := PrismMesh.new()
	pm.size = Vector3(2.4, 1.6, 2.6)
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = World.mat(Color(0.2, 0.45, 0.3), 0.8)
	mi.position.y = 0.8
	tent.add_child(mi)
	var fire := OmniLight3D.new()
	fire.light_color = Color(1.0, 0.55, 0.2)
	fire.light_energy = 1.5
	fire.omni_range = 7.0
	fire.position = Vector3(2.0, 0.6, 0.5)
	tent.add_child(fire)
	world.add_box(tent, Vector3(2.0, 0.1, 0.5), Vector3(0.6, 0.2, 0.6), World.mat(Color(0.25, 0.15, 0.08)), false)


func _build_generator() -> void:
	generator = Node3D.new()
	generator.name = "Generator"
	tent.add_child(generator)
	generator.position = Vector3(-2.0, 0, 0.6)
	world.add_box(generator, Vector3(0, 0.35, 0), Vector3(0.9, 0.7, 0.6), World.mat(Color(0.85, 0.65, 0.1), 0.5, 0.3), true)
	world.add_box(generator, Vector3(0, 0.75, 0), Vector3(0.5, 0.1, 0.3), World.mat(Color(0.1, 0.1, 0.1)), false)
	var led := OmniLight3D.new()
	led.light_color = Color(0.3, 1.0, 0.4)
	led.light_energy = 0.6
	led.omni_range = 2.0
	led.position = Vector3(0, 0.9, 0)
	generator.add_child(led)


func near_camp(p: Vector3) -> bool:
	return tent != null and tent.global_position.distance_to(p) < 3.5


func sleep() -> String:
	GameState.energy = GameState.MAX_ENERGY
	GameState.time_of_day = fmod(GameState.time_of_day + 8.0, 24.0)
	var msg := "Uyudun: enerji doldu, 8 saat geçti."
	if generator != null:
		GameState.battery = 100.0
		msg += " Jeneratör bataryayı şarj etti."
	GameState.stats_changed.emit()
	GameState.save_game()
	return msg


func charge() -> String:
	if generator == null:
		return "Jeneratör yok."
	GameState.battery = 100.0
	GameState.stats_changed.emit()
	return "Batarya şarj edildi (%100)."


# --- Merkez binası ---
func _build_hq() -> void:
	if hq != null:
		hq.queue_free()
	hq = Node3D.new()
	hq.name = "HQ"
	add_child(hq)
	var y := world.height_at(HQ_POS.x, HQ_POS.y)
	hq.global_position = Vector3(HQ_POS.x, y, HQ_POS.y)
	var wall := World.stone_mat(Color(0.75, 0.7, 0.6))
	var roof := World.mat(Color(0.55, 0.2, 0.12), 0.7)
	var lv := GameState.hq_level
	var w := 5.0 + lv * 1.5
	world.add_box(hq, Vector3(0, -0.2, 0), Vector3(w + 1.0, 0.6, 6.0), wall)
	world.add_box(hq, Vector3(0, 1.4, -2.6), Vector3(w, 2.8, 0.3), wall)
	world.add_box(hq, Vector3(-w * 0.5, 1.4, 0), Vector3(0.3, 2.8, 5.2), wall)
	world.add_box(hq, Vector3(w * 0.5, 1.4, 0), Vector3(0.3, 2.8, 5.2), wall)
	world.add_box(hq, Vector3(0, 2.95, 0), Vector3(w + 0.6, 0.3, 5.8), roof, false)
	if lv >= 2:
		world.add_box(hq, Vector3(0, 3.8, -1.0), Vector3(w * 0.6, 1.4, 3.0), wall, false)
	if lv >= 3:
		var dome := SphereMesh.new()
		dome.radius = 1.4
		dome.height = 1.4
		var dm := MeshInstance3D.new()
		dm.mesh = dome
		dm.material_override = World.mat(Color(0.95, 0.75, 0.25), 0.2, 1.0)
		dm.position = Vector3(0, 4.6, -1.0)
		hq.add_child(dm)
	var l := Label3D.new()
	l.text = "Kâşif Merkezi (Sv %d)" % lv
	l.font_size = 48
	l.pixel_size = 0.006
	l.outline_size = 8
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position = Vector3(0, 5.6, 0)
	hq.add_child(l)
	# Müzedeki eserlerden ilk 6'sı vitrinde döner
	for i in mini(6, GameState.museum.size()):
		var it: Dictionary = GameState.museum[GameState.museum.size() - 1 - i]
		var c := Catalog.find(str(it["name"]))
		if c.is_empty():
			c = {"obj": i % 8, "mat": clampi(Catalog.rarity_of(it), 0, 3)}
		var mesh := Catalog.build_mesh(c)
		mesh.scale = Vector3.ONE * 0.35
		mesh.position = Vector3(-w * 0.35 + i * (w * 0.7 / 5.0), 1.3, -2.1)
		mesh.name = "Exhibit%d" % i
		hq.add_child(mesh)
		world.add_box(hq, Vector3(mesh.position.x, 0.5, -2.1), Vector3(0.5, 1.0, 0.5), wall, false)


func near_hq(p: Vector3) -> bool:
	return hq != null and Vector2(p.x - HQ_POS.x, p.z - HQ_POS.y).length() < 4.5


# --- Drone ---
func start_drone() -> String:
	if not GameState.has_eq("drone"):
		return "Drone'un yok."
	if main.in_cave:
		return "Yeraltında drone uçurulamaz."
	if flying:
		stop_drone()
		return "Drone geri döndü."
	flying = true
	returning = false
	drone_left = drone_time()
	main.player.frozen = true
	drone = Node3D.new()
	add_child(drone)
	drone.global_position = main.player.global_position + Vector3(0, 30, 0)
	world.add_box(drone, Vector3.ZERO, Vector3(0.6, 0.15, 0.6), World.mat(Color(0.2, 0.2, 0.22)), false)
	drone_cam = Camera3D.new()
	drone_cam.fov = 70
	drone_cam.far = 300
	drone.add_child(drone_cam)
	drone_cam.rotation = Vector3(-PI / 2 + 0.25, 0, 0)
	drone_cam.position = Vector3(0, 0, 6)
	drone_cam.current = true
	hud = DroneHud.new()
	hud.veh = self
	main.ui.root.add_child(hud)
	return "Drone havalandı. Joystick ile uçur; keşfettiğin alanlar haritada açılır."


func drone_time() -> float:
	return [DRONE_TIME, 90.0, 120.0, 170.0][GameState.upgrades["drone"]]


func drone_speed() -> float:
	return [14.0, 16.0, 18.0, 21.0][GameState.upgrades["drone"]]


func begin_return() -> void:
	returning = true


func _drone_step(delta: float) -> void:
	drone_left -= delta
	var home: Vector3 = main.player.global_position
	var p := drone.global_position
	var to := Vector2(home.x - p.x, home.z - p.z)
	# Batarya, eve dönüşe yetecek kadar azaldıysa (+4 sn pay) otomatik dönüş
	if not returning and drone_left <= to.length() / drone_speed() + 4.0:
		returning = true
		main.ui.toast("Batarya azaldı: drone otomatik olarak eve dönüyor.", 4.0)
	var j: Vector2 = main.ui.joystick.value()
	var k := Vector2(
		float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
		float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W)))
	if k != Vector2.ZERO:
		j = k
	if returning:
		if to.length() < 1.5:
			stop_drone()
			main.ui.toast("Drone eve indi.")
			return
		j = to.normalized()
	p += Vector3(j.x, 0, j.y) * drone_speed() * delta
	p.x = clampf(p.x, -60, 60)
	p.z = clampf(p.z, -60, 60)
	p.y = world.height_at(p.x, p.z) + 30.0
	drone.global_position = p
	GameState.reveal(p.x, p.z, 22.0)
	if drone_left <= 0.0:
		stop_drone()
		main.ui.toast("Drone bataryası bitti, eve indirildi.")


func stop_drone() -> void:
	flying = false
	returning = false
	if hud != null:
		hud.queue_free()
		hud = null
	main.player.frozen = false
	if drone != null:
		drone.queue_free()
		drone = null
	main.player.cam.current = true
