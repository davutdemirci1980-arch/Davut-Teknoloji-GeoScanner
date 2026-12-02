class_name DroneHud
extends Control
## Drone uçuş ekranı: canlı kamera üstünde batarya/mesafe, algılayıcı modu, ilgi noktası işaretleme, eve dönüş.

var veh
var info: Label
var sensor: TextureRect
var legend: Label
var mode_box: HBoxContainer
var mark_btn: Button
var _t := 0.0
var pois: Array = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top := VBoxContainer.new()
	top.position = Vector2(12, 340)
	add_child(top)
	info = Label.new()
	info.add_theme_font_size_override("font_size", 18)
	info.add_theme_color_override("font_outline_color", Color.BLACK)
	info.add_theme_constant_override("outline_size", 5)
	top.add_child(info)
	mode_box = HBoxContainer.new()
	top.add_child(mode_box)
	var row := HBoxContainer.new()
	top.add_child(row)
	mark_btn = _b(row, "İlgi noktalarını işaretle", func(): _mark())
	_b(row, "Eve dön", func(): veh.begin_return())
	_b(row, "İn (hemen)", func(): veh.start_drone())
	sensor = TextureRect.new()
	sensor.custom_minimum_size = Vector2(300, 300)
	sensor.size = Vector2(300, 300)
	sensor.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sensor.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sensor.position = Vector2(486, 88)
	sensor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sensor)
	legend = Label.new()
	legend.position = Vector2(486, 392)
	legend.size = Vector2(300, 60)
	legend.autowrap_mode = TextServer.AUTOWRAP_WORD
	legend.add_theme_font_size_override("font_size", 14)
	legend.add_theme_color_override("font_outline_color", Color.BLACK)
	legend.add_theme_constant_override("outline_size", 4)
	add_child(legend)
	_modes()


func _b(p: Control, t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(0, 50)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	p.add_child(b)
	return b


func _modes() -> void:
	for c in mode_box.get_children():
		c.queue_free()
	var lv: int = GameState.upgrades["drone"]
	for m in [["camera", "Kamera", 0], ["thermal", "Termal", 1], ["multi", "Multispektral", 2], ["topo", "Topografya", 0]]:
		var mv: String = m[0]
		var b := _b(mode_box, m[1] if lv >= int(m[2]) else "%s (Paket Sv%d)" % [m[1], m[2]], func():
			veh.drone_mode = mv
			_t = 99.0
			_modes())
		b.toggle_mode = true
		b.button_pressed = veh.drone_mode == mv
		b.disabled = lv < int(m[2])


func _mark() -> void:
	var n := 0
	for p in pois:
		var dup := false
		for q in GameState.drone_pois:
			if Vector2(q[0], q[1]).distance_to(p) < 5.0:
				dup = true
		if not dup:
			GameState.drone_pois.append([p.x, p.y, veh.drone_mode])
			n += 1
	while GameState.drone_pois.size() > 16:
		GameState.drone_pois.remove_at(0)
	veh.main.ui.toast("%d ilgi noktası haritaya işlendi." % n if n > 0 else "Yeni ilgi noktası yok.")


func _process(delta: float) -> void:
	if veh == null or veh.drone == null:
		return
	var dp: Vector3 = veh.drone.global_position
	var home: Vector3 = veh.main.player.global_position
	var bat: float = veh.drone_left / veh.drone_time()
	info.text = "DRONE · Batarya %%%d · Eve %d m · İrtifa 30 m%s" % [int(bat * 100), int(Vector2(dp.x - home.x, dp.z - home.z).length()),
		"\nOTOMATİK EVE DÖNÜŞ" if veh.returning else ""]
	info.add_theme_color_override("font_color", Color(1, 0.4, 0.3) if bat < 0.25 else Color.WHITE)
	var m: String = veh.drone_mode
	sensor.visible = m != "camera"
	legend.visible = sensor.visible
	mark_btn.disabled = m in ["camera", "topo"]
	if m == "camera":
		return
	_t += delta
	if _t < 0.5:
		return
	_t = 0.0
	var warm := [Vector2(home.x, home.z)]
	for n in veh.main.npcs.list:
		var np: Vector3 = n["node"].global_position
		warm.append(Vector2(np.x, np.z))
	var r := DroneSensor.render(veh.world, m, Vector2(dp.x, dp.z), GameState.time_of_day, warm)
	sensor.texture = ImageTexture.create_from_image(r["img"])
	pois = r["pois"]
	legend.text = {"thermal": "Termal: mavi soğuk → kırmızı/beyaz sıcak. Gömülü boşluk üstü farklı ısınır. Aday: %d",
		"multi": "Multispektral (bitki indeksi): kahverengi stresli bitki = gömülü yapı izi olabilir. Aday: %d",
		"topo": "Topografya: mikro rölyef, koyu çizgiler 1 m kontur. %s"}[m] % (pois.size() if m != "topo" else "")
