class_name LabView
extends AnalysisView
## Tam ekran laboratuvar görüntüleyici. Modlar: 2D Grid, 3D Surface, IsoSurface (eşik kabuğu),
## Volume Rendering (saydam hacim), HeightField (sütun yükseklik alanı).
## Filtre, palet, eşik, şeffaflık, X/Y/Z kesit ve tek anomali izolasyonu destekler.

var data: Array = []          # işlenmiş hacim
var surf: Array = []          # işlenmiş yüzey ızgarası
var filter := "none"          # none / rank / fourier_low / fourier_high
var pal := "classic"
var threshold := 0.45
var opacity := 0.6
var slice_axis := ""          # "", x, y, z
var slice_pos := 0
var isolate := -1
var anoms: Array = []


func set_scan(s: Gradiometer) -> void:
	scan = s
	depth = 0
	slice_pos = s.size / 2
	isolate = -1
	process()


## Filtreyi uygular, anomalileri yeniden hesaplar ve sahneyi kurar
func process() -> void:
	if scan == null:
		return
	var n := scan.size
	var L := Gradiometer.LAYERS
	match filter:
		"rank": data = LabData.rank_filter(scan.volume, n, L)
		"fourier_low": data = LabData.fourier_filter(scan.volume, n, L, "low")
		"fourier_high": data = LabData.fourier_filter(scan.volume, n, L, "high")
		_: data = LabData.copy_volume(scan)
	surf = []
	for x in n:
		var row := []
		for y in n:
			# yüzey: ilk 3 katmanın ağırlıklı ortalaması (işlenmiş veriden)
			row.append(clampf(data[x][y][0] * 0.5 + data[x][y][1] * 0.3 + data[x][y][2] * 0.2, -1.0, 1.0) * 1.4 if filter != "none" else scan.grid[x][y])
		surf.append(row)
	anoms = LabData.anomalies(data, n, L, threshold)
	if isolate >= anoms.size():
		isolate = -1
	rebuild()


func col(v: float) -> Color:
	return LabData.palette(pal, v)


func _value2d(x: int, y: int) -> float:
	if depth == 0:
		return surf[x][y]
	return data[x][y][depth - 1]


func rebuild() -> void:
	for c in content.get_children():
		c.queue_free()
	if scan == null or data.is_empty():
		return
	match mode:
		"2d": _build_2d_lab()
		"surface": _build_surface_lab()
		"iso": _build_cells(true)
		"volume": _build_cells(false)
		"height": _build_height()
	_add_frame()


func _build_2d_lab() -> void:
	var n := scan.size
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	for x in n:
		for y in n:
			img.set_pixel(x, n - 1 - y, col(_value2d(x, y)))
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	var w := n * Gradiometer.SPACING * 1.6
	pm.size = Vector2(w, w)
	mi.mesh = pm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	mi.material_override = m
	content.add_child(mi)


func _build_surface_lab() -> void:
	var n := scan.size
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for y in n:
		for x in n:
			var v := _value2d(x, y)
			var p := _cell_pos(x, y)
			st.set_color(col(v))
			st.add_vertex(Vector3(p.x, v * 2.2, p.y))
	for y in n - 1:
		for x in n - 1:
			var a := y * n + x
			for i in [a, a + n, a + 1, a + 1, a + n, a + n + 1]:
				st.add_index(i)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	content.add_child(mi)


func _build_height() -> void:
	# HeightField: her ölçüm noktası, değeriyle orantılı yükseklikte renkli sütun
	var n := scan.size
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var bm := BoxMesh.new()
	bm.size = Vector3(Gradiometer.SPACING * 1.5, 1.0, Gradiometer.SPACING * 1.5)
	mm.mesh = bm
	mm.instance_count = n * n
	var i := 0
	for x in n:
		for y in n:
			var v := _value2d(x, y)
			var h := maxf(0.05, absf(v) * 3.0)
			var p := _cell_pos(x, y)
			mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(1, h, 1)), Vector3(p.x, (h * 0.5) * signf(v if v != 0 else 1), p.y)))
			mm.set_instance_color(i, col(v))
			i += 1
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	mmi.material_override = m
	content.add_child(mmi)


func _in_slice(x: int, y: int, z: int) -> bool:
	match slice_axis:
		"x": return x == slice_pos
		"y": return y == slice_pos
		"z": return z == slice_pos
	return true


## iso=true: eşiği aşan hücrelerin dış kabuğu (opak, gölgeli) · iso=false: saydam hacim
func _build_cells(iso: bool) -> void:
	var n := scan.size
	var L := Gradiometer.LAYERS
	var only := {}
	if isolate >= 0:
		for c in anoms[isolate]["cells"]:
			only[c] = true
	var items := []
	var sx := Gradiometer.SPACING * 1.6
	var sz := Gradiometer.LAYER_H * 1.2
	for x in n:
		for y in n:
			for z in L:
				if not _in_slice(x, y, z):
					continue
				if isolate >= 0 and not only.has(Vector3i(x, y, z)):
					continue
				var v: float = data[x][y][z]
				var show := false
				if slice_axis != "":
					show = true
				elif iso:
					var inside := v > threshold or v < -threshold
					if inside:
						for d in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]:
							var q: Vector3i = Vector3i(x, y, z) + d
							if q.x < 0 or q.y < 0 or q.z < 0 or q.x >= n or q.y >= n or q.z >= L:
								show = true
								break
							var qv: float = data[q.x][q.y][q.z]
							if not (signf(qv) == signf(v) and absf(qv) > threshold):
								show = true
								break
				else:
					show = absf(v) > threshold * 0.4 or isolate >= 0
				if show:
					var p := _cell_pos(x, y)
					items.append([Vector3(p.x, -(z + 0.5) * sz, p.y), v])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var bm := BoxMesh.new()
	bm.size = Vector3(sx, sz, sx) * (0.98 if iso else 0.9)
	mm.mesh = bm
	mm.instance_count = items.size()
	for i in items.size():
		var v: float = items[i][1]
		mm.set_instance_transform(i, Transform3D(Basis(), items[i][0]))
		var c := col(v)
		c.a = 1.0 if (iso or slice_axis != "") else clampf(absf(v) * opacity * 1.4, 0.04, 1.0)
		mm.set_instance_color(i, c)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	if not iso:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mmi.material_override = m
	content.add_child(mmi)


func _update_cam() -> void:
	# 360° döndürme: açı serbest; eğim -85°..+85°
	pivot.rotation = Vector3(0, ang, 0)
	cam.position = Vector3(0, -sin(tilt) * dist, cos(tilt) * dist)
	cam.rotation = Vector3(tilt, 0, 0)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventScreenDrag and touches.size() == 1:
		touches[e.index] = e.position
		ang -= e.relative.x * 0.01
		tilt = clampf(tilt - e.relative.y * 0.006, -1.5, 1.5)
		_update_cam()
		return
	super._gui_input(e)
