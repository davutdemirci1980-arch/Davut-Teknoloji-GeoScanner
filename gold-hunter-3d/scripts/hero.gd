class_name Hero
extends Node3D
## Kâşif Kemal: gradyometre taramasında üçüncü şahıs kamerada görünen, çizgi film tarzı
## neşeli karakter. Zıplayarak yürür, elindeki gradyometreyi sallar, tarama bitince sevinir.

var body: Node3D
var head: Node3D
var arm_l: Node3D
var arm_r: Node3D
var leg_l: Node3D
var leg_r: Node3D
var phase := 0.0
var speed := 0.0
var celebrating := false
# NPC'ler aynı modeli farklı renk/yazıyla kullanır
var hat_text := "DAVİD"
var vest_color := Color(0.95, 0.55, 0.12)
var shirt_color := Color(0.2, 0.55, 0.35)
var hat_color := Color(0.85, 0.75, 0.5)
var carry_device := true
var arm_base := -1.1


func _ready() -> void:
	var skin := World.mat(Color(0.96, 0.76, 0.6), 0.7)
	var vest := World.mat(vest_color, 0.6)
	var shirt := World.mat(shirt_color, 0.7)
	var pants := World.mat(Color(0.45, 0.35, 0.22), 0.8)
	var boots := World.mat(Color(0.25, 0.15, 0.08), 0.6)
	var hat := World.mat(hat_color, 0.8)
	var black := World.mat(Color(0.05, 0.05, 0.05), 0.3)
	var white := World.mat(Color.WHITE, 0.3)
	body = Node3D.new()
	add_child(body)
	# Gövde: tombul, çizgi film oranları (büyük kafa, kısa bacak)
	_mesh(body, _sphere(0.36, 0.8), shirt, Vector3(0, 0.95, 0), Vector3(1, 1, 0.85))
	_mesh(body, _sphere(0.37, 0.6), vest, Vector3(0, 0.98, 0.02), Vector3(1.02, 0.9, 0.8))
	_mesh(body, _box(Vector3(0.4, 0.5, 0.2)), World.mat(Color(0.5, 0.3, 0.15), 0.8), Vector3(0, 1.0, 0.33))  # sırt çantası
	head = Node3D.new()
	head.position = Vector3(0, 1.62, 0)
	body.add_child(head)
	_mesh(head, _sphere(0.32, 0.62), skin, Vector3.ZERO)
	for x in [-0.11, 0.11]:
		_mesh(head, _sphere(0.075, 0.15), white, Vector3(x, 0.05, -0.27))
		_mesh(head, _sphere(0.04, 0.08), black, Vector3(x, 0.05, -0.33))
	_mesh(head, _sphere(0.08, 0.16), World.mat(Color(1.0, 0.6, 0.5), 0.6), Vector3(0, -0.04, -0.32))   # yuvarlak burun
	_mesh(head, _box(Vector3(0.16, 0.03, 0.02)), World.mat(Color(0.6, 0.2, 0.2), 0.6), Vector3(0, -0.15, -0.29))  # gülümseme
	for x in [-0.32, 0.32]:
		_mesh(head, _sphere(0.07, 0.14), skin, Vector3(x, 0.0, 0))
	# Safari şapkası
	_mesh(head, _cyl(0.5, 0.5, 0.04), hat, Vector3(0, 0.2, 0))
	_mesh(head, _cyl(0.24, 0.3, 0.26), hat, Vector3(0, 0.34, 0))
	_mesh(head, _cyl(0.305, 0.305, 0.06), World.mat(Color(0.4, 0.25, 0.1)), Vector3(0, 0.25, 0))
	# Şapka yazısı: önde ve arkada (arkadan bakan kamerada da okunur)
	for back in [false, true]:
		var tag := Label3D.new()
		tag.text = hat_text
		tag.font_size = 64
		tag.pixel_size = 0.0022
		tag.outline_size = 10
		tag.modulate = Color(1.0, 0.85, 0.2)
		tag.outline_modulate = Color(0.25, 0.12, 0.0)
		tag.position = Vector3(0, 0.36, 0.29 if back else -0.29)
		tag.rotation.y = 0.0 if back else PI
		tag.name = "HatTag"
		head.add_child(tag)
	# Şapkanın tepesinde (üstten bakan tarama kamerasından okunur)
	var top := Label3D.new()
	top.text = hat_text
	top.font_size = 64
	top.pixel_size = 0.0028
	top.outline_size = 10
	top.modulate = Color(1.0, 0.85, 0.2)
	top.outline_modulate = Color(0.25, 0.12, 0.0)
	top.position = Vector3(0, 0.475, 0)
	top.rotation.x = -PI / 2
	top.name = "HatTop"
	head.add_child(top)
	# Kollar (omuzdan döner)
	arm_l = _limb(Vector3(-0.38, 1.2, 0), shirt, skin, 0.09)
	arm_r = _limb(Vector3(0.38, 1.2, 0), shirt, skin, 0.09)
	# Bacaklar
	leg_l = _limb(Vector3(-0.15, 0.62, 0), pants, boots, 0.11)
	leg_r = _limb(Vector3(0.15, 0.62, 0), pants, boots, 0.11)
	# Elde gradyometre (iki sarı sensör çubuğu + kontrol kutusu)
	var dev := Node3D.new()
	dev.position = Vector3(0, 0.95, -0.55)
	body.add_child(dev)
	dev.visible = carry_device
	if not carry_device:
		arm_base = -0.15
	var yellow := World.mat(Color(0.95, 0.75, 0.1), 0.5)
	_mesh(dev, _box(Vector3(1.0, 0.04, 0.04)), black, Vector3.ZERO)
	for x in [-0.42, 0.42]:
		_mesh(dev, _cyl(0.035, 0.035, 0.75), yellow, Vector3(x, -0.35, 0))
	_mesh(dev, _box(Vector3(0.2, 0.13, 0.08)), black, Vector3(0, 0.08, 0.05))
	var scr := StandardMaterial3D.new()
	scr.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	scr.albedo_color = Color(0.2, 0.95, 0.5)
	_mesh(dev, _box(Vector3(0.15, 0.08, 0.01)), scr, Vector3(0, 0.09, 0.0))
	arm_l.rotation.x = arm_base
	arm_r.rotation.x = arm_base


func _limb(pos: Vector3, upper: Material, end: Material, r: float) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	body.add_child(n)
	_mesh(n, _cyl(r, r, 0.45), upper, Vector3(0, -0.22, 0))
	_mesh(n, _sphere(r * 1.35, r * 2.2), end, Vector3(0, -0.47, -0.03), Vector3(1, 1, 1.4))
	return n


func _sphere(r: float, h: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = h
	s.radial_segments = 16
	s.rings = 8
	return s

func _cyl(top: float, bottom: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = 14
	return c

func _box(s: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = s
	return b

func _mesh(parent: Node3D, m: Mesh, material: Material, pos: Vector3, scl := Vector3.ONE) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = material
	mi.position = pos
	mi.scale = scl
	parent.add_child(mi)


## Tarama bitince sevinç zıplaması
func celebrate() -> void:
	celebrating = true
	var tw := create_tween()
	for i in 2:
		tw.tween_property(body, "position:y", 0.7, 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw.parallel().tween_property(arm_l, "rotation:x", -2.9, 0.22)
		tw.parallel().tween_property(arm_r, "rotation:x", -2.9, 0.22)
		tw.tween_property(body, "position:y", 0.0, 0.22).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(body, "rotation:y", TAU, 0.4)
	tw.tween_callback(func():
		body.rotation.y = 0
		arm_l.rotation.x = arm_base
		arm_r.rotation.x = arm_base
		celebrating = false)


func _process(delta: float) -> void:
	if not visible or celebrating:
		return
	phase += delta * (4.0 + speed * 3.5)
	var walk := clampf(speed / 2.0, 0.0, 1.0)
	# Zıplayan, sevimli yürüyüş
	body.position.y = absf(sin(phase)) * 0.16 * walk
	body.rotation.z = sin(phase) * 0.08 * walk
	leg_l.rotation.x = sin(phase) * 0.7 * walk
	leg_r.rotation.x = -sin(phase) * 0.7 * walk
	arm_l.rotation.x = arm_base + sin(phase) * 0.12 * walk
	arm_r.rotation.x = arm_base - sin(phase) * 0.12 * walk
	head.rotation.y = sin(phase * 0.5) * 0.15
