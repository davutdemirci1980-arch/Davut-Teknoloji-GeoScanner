class_name ItemViewer
extends SubViewportContainer
## Hazine eşyalarının 3D incelemesi: ayrı bir 3D sahnede PBR metal/mücevher modeli,
## stüdyo ışıkları ve gökyüzü yansıması. Parmakla döndürülür, kendiliğinden yavaşça döner.

var vp: SubViewport
var pivot: Node3D
var model: Node3D
var spin := 0.8
var dragging := false
var brush_mode := false
signal brushed(amount: float, pos: Vector2)


func _ready() -> void:
	stretch = true
	custom_minimum_size = Vector2(420, 320)
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = false
	vp.msaa_3d = Viewport.MSAA_2X
	add_child(vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.12, 0.1, 0.08)
	sm.sky_horizon_color = Color(0.9, 0.75, 0.5)
	sm.ground_bottom_color = Color(0.05, 0.04, 0.03)
	sm.ground_horizon_color = Color(0.5, 0.4, 0.3)
	sky.sky_material = sm
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.06, 0.05, 0.04)
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.6
	we.environment = env
	vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(-0.7, 0.6, 0)
	key.light_energy = 1.6
	key.light_color = Color(1.0, 0.95, 0.85)
	vp.add_child(key)
	var rim := OmniLight3D.new()
	rim.position = Vector3(-1.5, 1.0, -1.5)
	rim.light_color = Color(1.0, 0.8, 0.5)
	rim.light_energy = 2.0
	rim.omni_range = 6.0
	vp.add_child(rim)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0.4, 2.6)
	cam.rotation.x = -0.12
	cam.fov = 45
	vp.add_child(cam)
	pivot = Node3D.new()
	vp.add_child(pivot)


func show_item(item: Dictionary) -> void:
	if model != null:
		model.queue_free()
	var c := Catalog.find(str(item.get("name", "")))
	if c.is_empty():
		c = item.duplicate()
		if not c.has("obj"):
			c["obj"] = abs(hash(str(item.get("name", "")))) % 8
		if not c.has("mat"):
			c["mat"] = clampi(Catalog.rarity_of(item), 0, 3)
	model = Catalog.build_mesh(c)
	pivot.add_child(model)
	pivot.rotation = Vector3(0.2, 0, 0)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if not dragging and not brush_mode:
		pivot.rotation.y += delta * spin


func _gui_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch or e is InputEventMouseButton:
		dragging = e.pressed
		accept_event()
	elif brush_mode and (e is InputEventScreenDrag or (e is InputEventMouseMotion and dragging)):
		brushed.emit(e.relative.length(), e.position)
		accept_event()
	elif e is InputEventScreenDrag or (e is InputEventMouseMotion and dragging):
		pivot.rotation.y += e.relative.x * 0.01
		pivot.rotation.x = clampf(pivot.rotation.x + e.relative.y * 0.01, -1.2, 1.2)
		accept_event()
