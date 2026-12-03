class_name SeabedMap
extends PanelContainer
## Deniz tabanı 3D haritası: YALNIZCA sonarla taranmış hücrelerden kurulur (taranmamış alan boş kalır).
## Renk derinliği gösterir; sonar temasları sarı işaretlerle. Sürükleyerek döndürülür.

var view: SubViewportContainer
var vp: SubViewport
var pivot: Node3D
var cam: Camera3D
var lbl: Label
var dragging := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.01, 0.03, 0.06, 0.97)
	add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	add_child(v)
	var h := HBoxContainer.new()
	v.add_child(h)
	lbl = Label.new()
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 18)
	h.add_child(lbl)
	var b := Button.new()
	b.text = "Kapat"
	b.custom_minimum_size = Vector2(110, 50)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func(): visible = false)
	h.add_child(b)
	view = SubViewportContainer.new()
	view.stretch = true
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.gui_input.connect(_input_view)
	v.add_child(view)
	vp = SubViewport.new()
	vp.own_world_3d = true
	view.add_child(vp)
	var l := DirectionalLight3D.new()
	l.rotation = Vector3(-0.9, 0.5, 0)
	vp.add_child(l)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.03, 0.06)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.6, 0.7)
	we.environment = env
	vp.add_child(we)
	pivot = Node3D.new()
	vp.add_child(pivot)
	cam = Camera3D.new()
	cam.position = Vector3(0, 70, 80)
	cam.rotation.x = -0.72
	vp.add_child(cam)


func open(sea: Sea) -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	for c in pivot.get_children():
		c.queue_free()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := Sea.N
	var cells := 0
	for iz in n:
		for ix in n:
			var ids := [sea._idx(ix, iz), sea._idx(ix + 1, iz), sea._idx(ix, iz + 1), sea._idx(ix + 1, iz + 1)]
			var ok := true
			for k in ids:
				if sea.revealed[k] == 0:
					ok = false
			if not ok:
				continue
			cells += 1
			var vs := [Vector2i(ix, iz), Vector2i(ix + 1, iz), Vector2i(ix, iz + 1), Vector2i(ix + 1, iz), Vector2i(ix + 1, iz + 1), Vector2i(ix, iz + 1)]
			for q in vs:
				var d: float = sea.depth[sea._idx(q.x, q.y)]
				st.set_color(LabData.palette("rainbow", 1.0 - d / 12.0))
				st.add_vertex(Vector3(q.x - Sea.HALF, -d * 1.5, q.y - Sea.HALF))
	if cells > 0:
		st.generate_normals()
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = m
		pivot.add_child(mi)
	var contacts := sea.sonar_contacts()
	for t in contacts:
		var mk := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.8
		sm.height = 1.6
		mk.mesh = sm
		var mm := StandardMaterial3D.new()
		mm.albedo_color = Color(1, 0.85, 0.2)
		mm.emission_enabled = true
		mm.emission = Color(1, 0.7, 0.1)
		mk.material_override = mm
		var lp: Vector2 = t["lp"]
		mk.position = Vector3(lp.x, -sea.depth_at(lp) * 1.5 + 1.2, lp.y)
		pivot.add_child(mk)
	lbl.text = "Deniz tabanı haritası · taranan alan %%%d · %d sonar teması (sarı) · sürükle: döndür" % [int(sea.revealed_ratio() * 100), contacts.size()]
	visible = true


func _input_view(e: InputEvent) -> void:
	if e is InputEventScreenTouch or e is InputEventMouseButton:
		dragging = e.pressed
	elif e is InputEventScreenDrag or (e is InputEventMouseMotion and dragging):
		pivot.rotation.y += e.relative.x * 0.01
