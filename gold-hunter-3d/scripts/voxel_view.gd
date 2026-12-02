class_name VoxelView
extends SubViewportContainer
## 3B voksel analiz ekranı: yeraltı sinyal yoğunluğunu küplerle gösterir. Sürükleyerek döndürülür.

var vp: SubViewport
var pivot: Node3D
var cam: Camera3D
var mmi: MultiMeshInstance3D
var ang := 0.6
var dragging := false
var grid_size := Vector2(8, 8)


func _ready() -> void:
	stretch = true
	custom_minimum_size = Vector2(560, 380)
	mouse_filter = Control.MOUSE_FILTER_STOP
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.size = Vector2i(560, 380)
	vp.msaa_3d = Viewport.MSAA_2X
	add_child(vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.05, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.55, 0.65)
	env.ambient_light_energy = 0.6
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.5, 0)
	vp.add_child(sun)
	pivot = Node3D.new()
	vp.add_child(pivot)
	cam = Camera3D.new()
	cam.fov = 50
	pivot.add_child(cam)
	cam.position = Vector3(0, 7.5, 10.5)
	cam.rotation.x = -0.6
	# Yüzey katmanı (yarı saydam)
	var plane := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(9.6, 9.6)
	plane.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.3, 0.7, 0.3, 0.18)
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.cull_mode = BaseMaterial3D.CULL_DISABLED
	plane.material_override = gm
	plane.position.y = 0.05
	vp.add_child(plane)
	# Oyuncu işareti
	var marker := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.25
	cone.height = 0.5
	marker.mesh = cone
	var mm := StandardMaterial3D.new()
	mm.albedo_color = Color(0.2, 0.8, 1.0)
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker.material_override = mm
	marker.position = Vector3(0, 0.35, 0)
	marker.rotation.x = -PI / 2
	vp.add_child(marker)
	# Kafes kenarı
	var frame_m := StandardMaterial3D.new()
	frame_m.albedo_color = Color(0.4, 0.6, 0.8)
	frame_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for p in [Vector3(-4.8, -1.7, -4.8), Vector3(4.8, -1.7, -4.8), Vector3(-4.8, -1.7, 4.8), Vector3(4.8, -1.7, 4.8)]:
		var e := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.04, 3.4, 0.04)
		e.mesh = bm
		e.material_override = frame_m
		e.position = p
		vp.add_child(e)
	mmi = MultiMeshInstance3D.new()
	var vm := StandardMaterial3D.new()
	vm.vertex_color_use_as_albedo = true
	vm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	vm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mmi.material_override = vm
	vp.add_child(mmi)


static func heat(v: float) -> Color:
	v = clampf(v, 0.0, 1.0)
	var stops := [Color(0.05, 0.1, 0.6), Color(0.0, 0.7, 0.9), Color(0.1, 0.85, 0.2), Color(1.0, 0.9, 0.1), Color(1.0, 0.15, 0.05)]
	var f := v * (stops.size() - 1)
	var i := mini(int(f), stops.size() - 2)
	return stops[i].lerp(stops[i + 1], f - i)


## vals[x][y][z] — x,y yatay (y = ileri), z = derinlik katmanı
func show_data(vals: Array, nx: int, ny: int, nz: int, spacing: float, layer: float) -> int:
	var items := []
	for x in nx:
		for y in ny:
			for z in nz:
				var v: float = vals[x][y][z]
				if v > 0.2:
					items.append([Vector3((x - (nx - 1) * 0.5) * spacing, -(z + 0.5) * layer, -(y - (ny - 1) * 0.5) * spacing), v])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var bm := BoxMesh.new()
	bm.size = Vector3(spacing, layer, spacing) * 0.92
	mm.mesh = bm
	mm.instance_count = items.size()
	for i in items.size():
		var v: float = items[i][1]
		mm.set_instance_transform(i, Transform3D(Basis(), items[i][0]))
		var c := heat(v)
		c.a = clampf(0.25 + v * 0.75, 0.0, 1.0)
		mm.set_instance_color(i, c)
	mmi.multimesh = mm
	return items.size()


func _process(delta: float) -> void:
	if not dragging and is_visible_in_tree():
		ang += delta * 0.35
	pivot.rotation.y = ang


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		dragging = e.pressed
	elif e is InputEventMouseMotion and dragging:
		ang -= e.relative.x * 0.01
		cam.rotation.x = clampf(cam.rotation.x - e.relative.y * 0.005, -1.4, -0.1)
		cam.position = Vector3(0, -sin(cam.rotation.x) * 13.0, cos(cam.rotation.x) * 13.0)
