class_name AnalysisView
extends SubViewportContainer
## Gradyometre analiz görüntüleyici: 2D renkli grid / derinlik kesiti, 3D yüzey ve
## hacimsel voksel modu. Döndürme (sürükle), yakınlaştırma (tekerlek/kıstırma/düğme),
## derinlik sınırı ve dikey kesit (X düzlemi) incelemesi.

var vp: SubViewport
var pivot: Node3D
var cam: Camera3D
var content: Node3D
var scan: Gradiometer
var mode := "2d"
var depth := 0           # 2d: 0=yüzey, k=k. katman kesiti | voksel: gösterilen en derin katman
var slice_on := false
var slice_idx := 0
var dist := 13.0
var ang := 0.7
var tilt := -0.65
var dragging := false
var touches := {}


func _ready() -> void:
	stretch = true
	custom_minimum_size = Vector2(560, 400)
	mouse_filter = Control.MOUSE_FILTER_STOP
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.size = Vector2i(560, 400)
	vp.msaa_3d = Viewport.MSAA_2X
	add_child(vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.05, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.65, 0.75)
	env.ambient_light_energy = 0.7
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.5, 0)
	vp.add_child(sun)
	pivot = Node3D.new()
	vp.add_child(pivot)
	cam = Camera3D.new()
	cam.fov = 45
	pivot.add_child(cam)
	content = Node3D.new()
	vp.add_child(content)
	_update_cam()


static func color_for(v: float) -> Color:
	v = clampf(v, -1.0, 1.0)
	if v < 0.0:
		return Color(0.18, 0.25, 0.22).lerp(Color(0.1, 0.35, 1.0), -v)
	var stops := [Color(0.18, 0.25, 0.22), Color(0.2, 0.75, 0.25), Color(1.0, 0.9, 0.1), Color(1.0, 0.15, 0.05)]
	var f := v * (stops.size() - 1)
	var i := mini(int(f), stops.size() - 2)
	return stops[i].lerp(stops[i + 1], f - i)


func set_scan(s: Gradiometer) -> void:
	scan = s
	depth = 0
	slice_idx = s.size / 2
	rebuild()


func set_mode(m: String) -> void:
	mode = m
	if m == "2d":
		tilt = -1.5
		ang = 0.0
	else:
		tilt = -0.65
		ang = 0.7
	_update_cam()
	rebuild()


func zoom(f: float) -> void:
	dist = clampf(dist * f, 4.0, 30.0)
	_update_cam()


func _update_cam() -> void:
	pivot.rotation = Vector3(0, ang, 0)
	cam.position = Vector3(0, -sin(tilt) * dist, cos(tilt) * dist)
	cam.rotation = Vector3(tilt, 0, 0)


func rebuild() -> void:
	for c in content.get_children():
		c.queue_free()
	if scan == null or not scan.complete:
		return
	match mode:
		"2d": _build_2d()
		"surface": _build_surface()
		_: _build_voxels()
	_add_frame()


func _cell_pos(x: float, y: float) -> Vector2:
	var half := (scan.size - 1) * 0.5
	return Vector2((x - half) * Gradiometer.SPACING * 1.6, -(y - half) * Gradiometer.SPACING * 1.6)


func _value2d(x: int, y: int) -> float:
	if depth == 0:
		return scan.grid[x][y]
	return scan.volume[x][y][depth - 1]


func _build_2d() -> void:
	var n := scan.size
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	for x in n:
		for y in n:
			img.set_pixel(x, n - 1 - y, color_for(_value2d(x, y)))
	var tex := ImageTexture.create_from_image(img)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	var w := n * Gradiometer.SPACING * 1.6
	pm.size = Vector2(w, w)
	mi.mesh = pm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mi.material_override = m
	content.add_child(mi)
	# Izgara çizgileri
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.albedo_color = Color(0, 0, 0, 0.5)
	lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for i in n + 1:
		var t := -w * 0.5 + i * w / n
		for horiz in [true, false]:
			var l := MeshInstance3D.new()
			var b := BoxMesh.new()
			b.size = Vector3(w, 0.01, 0.015) if horiz else Vector3(0.015, 0.01, w)
			l.mesh = b
			l.material_override = lm
			l.position = Vector3(0, 0.01, t) if horiz else Vector3(t, 0.01, 0)
			content.add_child(l)


func _build_surface() -> void:
	var n := scan.size
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for y in n:
		for x in n:
			var v := _value2d(x, y)
			var p := _cell_pos(x, y)
			st.set_color(color_for(v))
			st.add_vertex(Vector3(p.x, v * 2.2, p.y))
	for y in n - 1:
		for x in n - 1:
			var a := y * n + x
			st.add_index(a)
			st.add_index(a + n)
			st.add_index(a + 1)
			st.add_index(a + 1)
			st.add_index(a + n)
			st.add_index(a + n + 1)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.5
	mi.material_override = m
	content.add_child(mi)


func _build_voxels() -> void:
	var n := scan.size
	var lay := Gradiometer.LAYERS
	var maxz := lay if depth == 0 else depth
	var items := []
	var sx := Gradiometer.SPACING * 1.6
	var sz := Gradiometer.LAYER_H * 1.2
	for x in n:
		if slice_on and x != slice_idx:
			continue
		for y in n:
			for z in maxz:
				var v: float = scan.volume[x][y][z]
				if slice_on or absf(v) > 0.3:
					var p := _cell_pos(x, y)
					items.append([Vector3(p.x, -(z + 0.5) * sz, p.y), v])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var bm := BoxMesh.new()
	bm.size = Vector3(sx, sz, sx) * 0.92
	mm.mesh = bm
	mm.instance_count = items.size()
	for i in items.size():
		var v: float = items[i][1]
		mm.set_instance_transform(i, Transform3D(Basis(), items[i][0]))
		var c := color_for(v)
		c.a = 0.95 if slice_on else clampf(0.2 + absf(v) * 0.8, 0.0, 1.0)
		mm.set_instance_color(i, c)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mmi.material_override = m
	content.add_child(mmi)


func _add_frame() -> void:
	var w := scan.size * Gradiometer.SPACING * 1.6
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(0.4, 0.6, 0.8)
	var hgt := Gradiometer.LAYERS * Gradiometer.LAYER_H * 1.2 if mode == "voxel" else 0.1
	for p in [Vector3(-w / 2, 0, -w / 2), Vector3(w / 2, 0, -w / 2), Vector3(-w / 2, 0, w / 2), Vector3(w / 2, 0, w / 2)]:
		var e := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.04, hgt, 0.04)
		e.mesh = bm
		e.material_override = fm
		e.position = p + Vector3(0, -hgt * 0.5, 0)
		content.add_child(e)
	# Başlangıç noktası (oyuncu) işareti
	var marker := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.22
	cone.height = 0.45
	marker.mesh = cone
	var mm := StandardMaterial3D.new()
	mm.albedo_color = Color(0.2, 0.9, 1.0)
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker.material_override = mm
	marker.rotation.x = -PI / 2
	marker.position = Vector3(0, 0.3, w * 0.5 + 0.8)
	content.add_child(marker)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			touches[e.index] = e.position
		else:
			touches.erase(e.index)
	elif e is InputEventScreenDrag:
		if touches.size() >= 2 and touches.has(e.index):
			var other := Vector2.ZERO
			for k in touches.keys():
				if k != e.index:
					other = touches[k]
			var before: float = (touches[e.index] - other).length()
			var after: float = (e.position - other).length()
			if before > 1.0:
				zoom(before / maxf(after, 1.0))
			touches[e.index] = e.position
		elif touches.size() == 1:
			touches[e.index] = e.position
			ang -= e.relative.x * 0.01
			tilt = clampf(tilt - e.relative.y * 0.006, -1.55, -0.05)
			_update_cam()
	elif e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom(0.9)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom(1.1)
	elif e is InputEventMagnifyGesture:
		zoom(1.0 / e.factor)
