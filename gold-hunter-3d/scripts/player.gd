class_name Player
extends CharacterBody3D
## Birinci şahıs oyuncu: joystick / klavye hareketi, dokunmatik bakış, elde dedektör.

const SPEED := 4.2
const GRAVITY := 18.0
const LOOK_SENS := 0.0045

var head: Node3D
var cam: Camera3D
var detector: Node3D
var coil: Node3D
var led_mat: StandardMaterial3D
var flashlight: SpotLight3D
var yaw := 0.0
var pitch := -0.35
var joy := Vector2.ZERO
var frozen := false
var jump_req := false
var underground := false
var shake := 0.0
var _bob := 0.0
var _sway := 0.0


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
	flashlight.spot_range = 18
	flashlight.spot_angle = 32
	flashlight.light_energy = 2.2
	flashlight.light_color = Color(1.0, 0.95, 0.85)
	flashlight.shadow_enabled = true
	flashlight.position = Vector3(0.2, -0.1, 0)
	flashlight.visible = false
	cam.add_child(flashlight)
	_build_detector()


func _build_detector() -> void:
	detector = Node3D.new()
	detector.position = Vector3(0.3, -0.3, -0.3)
	detector.rotation.x = -0.42
	cam.add_child(detector)
	var metal := World.mat(Color(0.7, 0.72, 0.75), 0.35, 0.8)
	var black := World.mat(Color(0.06, 0.06, 0.07), 0.6)
	var shaft := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.014
	cyl.bottom_radius = 0.014
	cyl.height = 1.25
	shaft.mesh = cyl
	shaft.material_override = metal
	shaft.rotation.x = PI / 2
	shaft.position.z = -0.6
	detector.add_child(shaft)
	# Kontrol kutusu
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.11, 0.07, 0.18)
	box.mesh = bm
	box.material_override = black
	box.position = Vector3(0, 0.05, -0.12)
	detector.add_child(box)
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
	# Bobin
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
	var disc := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 0.15
	dm.bottom_radius = 0.15
	dm.height = 0.012
	disc.mesh = dm
	disc.material_override = World.mat(Color(0.75, 0.55, 0.1), 0.5)
	coil.add_child(disc)


func set_signal_visual(s: float) -> void:
	led_mat.albedo_color = Color(0.1, 0.35, 0.1).lerp(Color(1.0, 0.2, 0.1), s)


func add_look(d: Vector2) -> void:
	yaw -= d.x * LOOK_SENS
	pitch = clampf(pitch - d.y * LOOK_SENS, -1.35, 1.1)


func set_underground(v: bool) -> void:
	underground = v
	flashlight.visible = v
	detector.visible = not v


func save_position() -> Dictionary:
	return {"valid": not underground, "pos": global_position, "yaw": yaw}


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
	if frozen:
		inp = Vector2.ZERO
	rotation.y = yaw
	var dir := transform.basis * Vector3(inp.x, 0, inp.y)
	dir.y = 0
	velocity.x = dir.x * SPEED
	velocity.z = dir.z * SPEED
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif jump_req:
		velocity.y = 6.0
	jump_req = false
	move_and_slide()
	if not underground:
		global_position.x = clampf(global_position.x, -60, 60)
		global_position.z = clampf(global_position.z, -60, 60)
	# Kafa sallanması, dedektör salınımı, sarsıntı
	var moving := inp.length() > 0.1 and is_on_floor()
	_bob += delta * (9.0 if moving else 0.0)
	_sway += delta
	shake = maxf(0.0, shake - delta * 3.0)
	var sh := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * shake * 0.04
	head.position = Vector3(0, 1.62 + sin(_bob) * 0.04 * inp.length(), 0) + sh
	head.rotation.x = pitch
	detector.rotation.y = sin(_sway * 1.6) * 0.18


## Bobinin zemindeki x,z konumu (salınım dahil).
func coil_ground_xz() -> Vector2:
	var local := Vector3(0.3 + sin(_sway * 1.6) * -0.22, 0, -1.0)
	var w := global_position + local.rotated(Vector3.UP, yaw)
	return Vector2(w.x, w.z)
