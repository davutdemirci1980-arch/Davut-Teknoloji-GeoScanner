class_name Player
extends CharacterBody3D
## Birinci şahıs oyuncu: joystick/klavye hareketi, dokunmatik bakış, elde animasyonlu
## dedektör, kürek/kazma kazı animasyonları, gradyometre ve otomatik tarama yürüyüşü.

const SPEED := 4.2
const GRAVITY := 18.0
const LOOK_SENS := 0.0045

var head: Node3D
var cam: Camera3D
var detector: Node3D
var coil: Node3D
var led_mat: StandardMaterial3D
var flashlight: SpotLight3D
var shovel: Node3D
var pickaxe: Node3D
var gradiometer: Node3D
var hero: Hero
var third_person := false
var swimming := false
var swim_v := 0.0          # -1 dal, +1 yüksel
var free_zone := false     # deniz bölgesi: ana arazi sınırları uygulanmaz
var yaw := 0.0
var pitch := -0.35
var joy := Vector2.ZERO
var frozen := false
var jump_req := false
var underground := false
var night := false
var shake := 0.0
var sens := 1.0
var walked := 0.0
var swinging := false
var speed_mul := 1.0
var torch_light: OmniLight3D
var torch_mesh: Node3D
var driving := false
var crouching := false
var auto_run := false
var climbing := false
var _bob := 0.0
var _sway := 0.0
var _sweep_amp := 0.18
# Otomatik tarama yürüyüşü
var path: Array = []
var path_i := 0
var path_speed := 2.5
var on_path_point: Callable


func _ready() -> void:
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.75
	cs.shape = cap
	cs.position.y = 0.875
	add_child(cs)
	floor_max_angle = deg_to_rad(62)
	floor_snap_length = 0.5
	head = Node3D.new()
	head.position.y = 1.62
	add_child(head)
	cam = Camera3D.new()
	cam.fov = 72
	cam.near = 0.05
	cam.far = 300
	head.add_child(cam)
	cam.current = true
	flashlight = SpotLight3D.new()
	flashlight.spot_range = 20
	flashlight.spot_angle = 32
	flashlight.light_energy = 2.4
	flashlight.light_color = Color(1.0, 0.95, 0.85)
	flashlight.shadow_enabled = true
	flashlight.position = Vector3(0.2, -0.1, 0)
	flashlight.visible = false
	cam.add_child(flashlight)
	# Meşale: sıcak, titrek, geniş ışık
	torch_mesh = Node3D.new()
	torch_mesh.position = Vector3(-0.5, -0.5, -0.85)
	torch_mesh.visible = false
	cam.add_child(torch_mesh)
	_part(torch_mesh, _cyl(0.025, 0.5), World.mat(Color(0.3, 0.2, 0.1)), Vector3(0, -0.1, 0))
	var fl := StandardMaterial3D.new()
	fl.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fl.albedo_color = Color(1.0, 0.6, 0.15)
	var flame := SphereMesh.new()
	flame.radius = 0.035
	flame.height = 0.09
	_part(torch_mesh, flame, fl, Vector3(0, 0.2, 0))
	torch_light = OmniLight3D.new()
	torch_light.light_color = Color(1.0, 0.65, 0.3)
	torch_light.light_energy = 2.0
	torch_light.omni_range = 11.0
	torch_light.position = Vector3(0, 0.3, 0)
	torch_mesh.add_child(torch_light)
	_build_detector()
	_build_tools()
	hero = Hero.new()
	hero.visible = false
	add_child(hero)


func _build_detector() -> void:
	detector = Node3D.new()
	detector.position = Vector3(0.3, -0.3, -0.3)
	detector.rotation.x = -0.42
	cam.add_child(detector)
	var metal := World.mat(Color(0.7, 0.72, 0.75), 0.35, 0.8)
	var black := World.mat(Color(0.06, 0.06, 0.07), 0.6)
	_part(detector, _cyl(0.014, 1.25), metal, Vector3(0, 0, -0.6), Vector3(PI / 2, 0, 0))
	_part(detector, _box(Vector3(0.11, 0.07, 0.18)), black, Vector3(0, 0.05, -0.12))
	_part(detector, _box(Vector3(0.04, 0.12, 0.04)), black, Vector3(0, -0.02, 0.02))
	var led := MeshInstance3D.new()
	var lm := SphereMesh.new()
	lm.radius = 0.012
	lm.height = 0.024
	led.mesh = lm
	led_mat = StandardMaterial3D.new()
	led_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	led_mat.albedo_color = Color(0.1, 0.4, 0.1)
	led.material_override = led_mat
	led.position = Vector3(0.03, 0.09, -0.08)
	detector.add_child(led)
	coil = Node3D.new()
	coil.position.z = -1.22
	coil.rotation.x = 0.75
	detector.add_child(coil)
	var tor := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.13
	tm.outer_radius = 0.17
	tor.mesh = tm
	tor.material_override = black
	coil.add_child(tor)
	_part(coil, _cyl(0.15, 0.012), World.mat(Color(0.75, 0.55, 0.1), 0.5), Vector3.ZERO)


func _build_tools() -> void:
	var wood := World.mat(Color(0.45, 0.32, 0.18), 0.8)
	var steel := World.mat(Color(0.55, 0.57, 0.6), 0.4, 0.8)
	shovel = Node3D.new()
	shovel.position = Vector3(0.35, -0.45, -0.6)
	shovel.visible = false
	cam.add_child(shovel)
	_part(shovel, _cyl(0.02, 1.1), wood, Vector3(0, 0.2, 0), Vector3(0.2, 0, 0))
	_part(shovel, _box(Vector3(0.24, 0.3, 0.02)), steel, Vector3(0, -0.45, -0.1), Vector3(0.2, 0, 0))
	_part(shovel, _box(Vector3(0.14, 0.03, 0.03)), wood, Vector3(0, 0.74, 0.1))
	pickaxe = Node3D.new()
	pickaxe.position = Vector3(0.35, -0.4, -0.6)
	pickaxe.visible = false
	cam.add_child(pickaxe)
	_part(pickaxe, _cyl(0.022, 0.95), wood, Vector3(0, 0, 0))
	_part(pickaxe, _box(Vector3(0.62, 0.05, 0.05)), steel, Vector3(0, 0.45, 0))
	_part(pickaxe, _box(Vector3(0.12, 0.04, 0.04)), steel, Vector3(0.34, 0.42, 0), Vector3(0, 0, -0.5))
	_part(pickaxe, _box(Vector3(0.12, 0.04, 0.04)), steel, Vector3(-0.34, 0.42, 0), Vector3(0, 0, 0.5))
	gradiometer = Node3D.new()
	gradiometer.position = Vector3(0, -0.55, -0.7)
	gradiometer.visible = false
	cam.add_child(gradiometer)
	var yellow := World.mat(Color(0.95, 0.75, 0.1), 0.5)
	var black := World.mat(Color(0.08, 0.08, 0.08), 0.6)
	_part(gradiometer, _box(Vector3(1.1, 0.04, 0.04)), black, Vector3(0, 0, 0))
	for x in [-0.45, 0.45]:
		_part(gradiometer, _cyl(0.035, 0.7), yellow, Vector3(x, -0.25, -0.05))
	_part(gradiometer, _box(Vector3(0.22, 0.14, 0.04)), black, Vector3(0, 0.1, 0.05), Vector3(-0.5, 0, 0))
	var scr := StandardMaterial3D.new()
	scr.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	scr.albedo_color = Color(0.2, 0.9, 0.5)
	_part(gradiometer, _box(Vector3(0.17, 0.09, 0.005)), scr, Vector3(0, 0.11, 0.075), Vector3(-0.5, 0, 0))


func _cyl(r: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	c.radial_segments = 10
	return c

func _box(s: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = s
	return b

func _part(parent: Node3D, m: Mesh, material: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func set_signal_visual(s: float) -> void:
	led_mat.albedo_color = Color(0.1, 0.35, 0.1).lerp(Color(1.0, 0.2, 0.1), s)


func add_look(d: Vector2) -> void:
	yaw -= d.x * LOOK_SENS * sens
	pitch = clampf(pitch - d.y * LOOK_SENS * sens, -1.35, 1.1)


func set_underground(v: bool) -> void:
	underground = v
	_update_light()
	detector.visible = not v and not gradiometer.visible

func set_night(v: bool) -> void:
	night = v
	_update_light()

func _update_light() -> void:
	var need := underground or night
	var mode: String = GameState.light_mode
	if mode == "torch" and not GameState.has_eq("torch"):
		mode = "flashlight"
	flashlight.visible = need and mode == "flashlight"
	torch_mesh.visible = need and mode == "torch"

func refresh_light() -> void:
	_update_light()


## Kazı animasyonu: alet kalkar, iner; çarpma anında on_hit çağrılır.
func swing(tool_name: String, on_hit: Callable) -> void:
	if swinging:
		return
	swinging = true
	var t: Node3D = pickaxe if tool_name == "pickaxe" else shovel
	detector.visible = false
	t.visible = true
	t.rotation = Vector3.ZERO
	var tw := create_tween()
	if tool_name == "pickaxe":
		tw.tween_property(t, "rotation:x", 1.1, 0.22).set_ease(Tween.EASE_OUT)
		tw.tween_property(t, "rotation:x", -0.9, 0.14).set_ease(Tween.EASE_IN)
	else:
		tw.tween_property(t, "position", Vector3(0.3, -0.35, -0.45), 0.18)
		tw.parallel().tween_property(t, "rotation:x", -0.5, 0.18)
		tw.tween_property(t, "position", Vector3(0.3, -0.7, -0.8), 0.14).set_ease(Tween.EASE_IN)
	tw.tween_callback(on_hit)
	tw.tween_interval(0.12)
	tw.tween_callback(func():
		t.visible = false
		t.position = Vector3(0.35, -0.45 if t == shovel else -0.4, -0.6)
		t.rotation = Vector3.ZERO
		detector.visible = not underground and not gradiometer.visible
		swinging = false)


func show_gradiometer(v: bool) -> void:
	# Gradyometre taraması üçüncü şahıs kamerayla, Kâşif Kemal karakteriyle yapılır.
	third_person = v
	hero.visible = v
	gradiometer.visible = false
	detector.visible = not v and not underground
	if v:
		cam.position = Vector3(0.0, 2.6, 3.4)
		cam.rotation = Vector3(-0.62, 0, 0)
	else:
		cam.position = Vector3.ZERO
		cam.rotation = Vector3.ZERO


## Birinci / üçüncü şahıs görünüm (tarama dışında oyuncu seçer)
func toggle_view() -> void:
	if not path.is_empty():
		return
	show_gradiometer(not third_person)


func save_position() -> Dictionary:
	return {"valid": not underground and not free_zone, "pos": global_position, "yaw": yaw}


## Belirtilen noktalar boyunca otomatik yürüme (gradyometre taraması)
func follow_path(points: Array, speed: float, cb: Callable) -> void:
	path = points
	path_i = 0
	path_speed = speed
	on_path_point = cb


func _physics_process(delta: float) -> void:
	var inp := joy
	var k := Vector2(
		float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
		float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W)))
	if k != Vector2.ZERO:
		inp = k.normalized()
	var kl := Vector2(
		float(Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_LEFT)),
		float(Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_UP)))
	if kl != Vector2.ZERO:
		add_look(kl * 400.0 * delta)
	if Input.is_key_pressed(KEY_SPACE):
		jump_req = true
	if auto_run and inp == Vector2.ZERO:
		inp = Vector2(0, -1)
	elif auto_run and inp.y > 0.5:
		auto_run = false          # geri çekince otomatik koşu durur
	if frozen:
		inp = Vector2.ZERO
	rotation.y = yaw
	var dir := transform.basis * Vector3(inp.x, 0, inp.y)
	dir.y = 0
	var spd: float = SPEED * (1.35 if inp.length() > 0.95 and not crouching else 1.0) * speed_mul * (1.0 + GameState.skills["kasif"] * 0.04)
	if crouching:
		spd *= 0.45
	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	if not path.is_empty():
		_path_step(delta)
	if swimming:
		velocity.x *= 0.55
		velocity.z *= 0.55
		var up := swim_v + (1.0 if jump_req else 0.0) - (1.0 if Input.is_key_pressed(KEY_C) else 0.0)
		velocity.y = lerpf(velocity.y, clampf(up, -1.0, 1.0) * 2.2 + 0.08, minf(1.0, delta * 3.0))
	elif climbing:
		velocity.y = 2.4
	elif not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif jump_req and not crouching:
		velocity.y = 6.0
	jump_req = false
	var before := global_position
	if not path.is_empty() and GameState.world != null and not underground:
		# Tarama yürüyüşü: çarpışma çözümü yapılmaz, arazi yüksekliği izlenir (kaya/ağaç üstünde takılmaz)
		global_position.y = GameState.world.height_at(global_position.x, global_position.z)
		velocity.y = 0.0
	else:
		move_and_slide()
		# tırmanma: ileri basılıyken önündeki engel (kaya/duvar) dikse yukarı tırman (en çok 3 m)
		climbing = not swimming and not driving and inp.y < -0.5 and is_on_wall() and get_wall_normal().y < 0.3 \
			and _climb_room()
	var moved := Vector2(global_position.x - before.x, global_position.z - before.z).length()
	if moved < 1.0:
		walked += moved
	if swimming and global_position.y > -1.45:
		global_position.y = -1.45       # yüzeyde yüzerken baş suyun üstünde
		velocity.y = minf(velocity.y, 0.0)
	if not underground and not free_zone:
		global_position.x = clampf(global_position.x, -60, 60)
		global_position.z = clampf(global_position.z, -60, 60)
	if torch_light.visible:
		torch_light.light_energy = 1.8 + sin(_sway * 13.0) * 0.15 + sin(_sway * 29.0) * 0.1
	var speed_n := minf(1.4, Vector2(velocity.x, velocity.z).length() / SPEED) * (0.25 if driving else 1.0)
	var moving := speed_n > 0.1 and is_on_floor()
	_bob += delta * (9.0 * speed_n if moving else 0.0)
	_sway += delta * (1.0 + speed_n * 0.6)
	_sweep_amp = lerpf(_sweep_amp, 0.24 if moving else 0.16, delta * 2.0)
	shake = maxf(0.0, shake - delta * 3.0)
	var sh := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * shake * 0.04
	head.position = Vector3(sin(_bob * 0.5) * 0.02 * speed_n, (1.0 if crouching else 1.62) + absf(sin(_bob)) * 0.045 * speed_n, 0) + sh
	head.rotation.x = -0.15 if third_person else pitch
	hero.speed = path_speed if not path.is_empty() else Vector2(velocity.x, velocity.z).length()
	head.rotation.z = sin(_bob * 0.5) * 0.006 * speed_n
	# Dedektör salınımı (sağ-sol tarama hareketi) ve hafif kalkma
	detector.rotation.y = sin(_sway * 1.6) * _sweep_amp
	detector.rotation.z = sin(_sway * 1.6) * 0.05
	detector.position.y = -0.3 + sin(_bob) * 0.012 * speed_n
	gradiometer.rotation.z = sin(_bob * 0.5) * 0.03


func _climb_room() -> bool:
	if GameState.world == null:
		return true
	return global_position.y < GameState.world.height_at(global_position.x, global_position.z) + 3.0


func _path_step(delta: float) -> void:
	# Tarama yürüyüşü kinematiktir: ağaç/kaya gibi engellere takılıp kalmaz.
	velocity.x = 0
	velocity.z = 0
	if path_i >= path.size():
		path = []
		return
	var target: Vector3 = path[path_i]
	var to := Vector2(target.x - global_position.x, target.z - global_position.z)
	var step := path_speed * delta
	if to.length() > 0.01:
		yaw = lerp_angle(yaw, atan2(-to.x, -to.y), 0.15)
	if to.length() <= step + 0.001:
		global_position.x = target.x
		global_position.z = target.z
		if global_position.y < target.y:
			global_position.y = target.y + 0.05
		if on_path_point.is_valid():
			on_path_point.call(path_i)
		path_i += 1
		if path_i >= path.size():
			path = []
		return
	var mv := to.normalized() * step
	global_position.x += mv.x
	global_position.z += mv.y


## Bobinin zemindeki x,z konumu (salınım dahil).
func coil_ground_xz() -> Vector2:
	var local := Vector3(0.3 + sin(_sway * 1.6) * -_sweep_amp * 1.2, 0, -1.0)
	var w := global_position + local.rotated(Vector3.UP, yaw)
	return Vector2(w.x, w.z)
