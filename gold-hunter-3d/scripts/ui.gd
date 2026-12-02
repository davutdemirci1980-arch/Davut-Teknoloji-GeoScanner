class_name GameUI
extends CanvasLayer
## Türkçe arayüz: HUD, dokunmatik kontroller, tarama/voksel/envanter/mağaza panelleri.

var main
var joystick: Joystick
var joy_index := -1
var look_index := -1
var touch_blockers: Array = []

var money_lbl: Label
var signal_bar: ProgressBar
var vdi_lbl: Label
var info_lbl: Label
var depth_lbl: Label
var msg_lbl: Label
var msg_timer := 0.0
var save_lbl: Label
var interact_btn: Button
var det_btn: Button
var action_box: VBoxContainer
var dig_btn: Button
var scan_row: HBoxContainer

var scan_panel: PanelContainer
var scan_tex: TextureRect
var scan_info: Label
var voxel_panel: PanelContainer
var voxel_view: VoxelView
var voxel_info: Label
var inv_panel: PanelContainer
var inv_list: VBoxContainer
var shop_panel: PanelContainer
var shop_list: VBoxContainer
var help_panel: PanelContainer


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _make_theme()
	add_child(root)
	joystick = Joystick.new()
	root.add_child(joystick)

	# Üst bar
	var top := HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 16
	top.offset_top = 12
	top.offset_right = -16
	top.add_theme_constant_override("separation", 12)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)
	money_lbl = _chip(top, "Akçe: 0")
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(sp)
	save_lbl = Label.new()
	save_lbl.add_theme_color_override("font_color", Color(0.7, 1.0, 0.7))
	top.add_child(save_lbl)
	_btn(top, "Envanter", func(): open_inventory())
	_btn(top, "Mağaza", func(): open_shop())
	_btn(top, "?", func(): help_panel.visible = not help_panel.visible)

	# Dedektör ekranı (sol üst)
	var det := PanelContainer.new()
	det.position = Vector2(16, 70)
	det.custom_minimum_size = Vector2(330, 0)
	det.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(det)
	var dv := VBoxContainer.new()
	det.add_child(dv)
	var t := Label.new()
	t.text = "GH-1 METAL DEDEKTÖRÜ"
	t.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35))
	t.add_theme_font_size_override("font_size", 18)
	dv.add_child(t)
	signal_bar = ProgressBar.new()
	signal_bar.max_value = 100
	signal_bar.custom_minimum_size = Vector2(300, 26)
	signal_bar.show_percentage = false
	dv.add_child(signal_bar)
	vdi_lbl = Label.new()
	dv.add_child(vdi_lbl)
	info_lbl = Label.new()
	info_lbl.add_theme_font_size_override("font_size", 17)
	dv.add_child(info_lbl)
	depth_lbl = Label.new()
	depth_lbl.add_theme_font_size_override("font_size", 17)
	dv.add_child(depth_lbl)

	# Eylem düğmeleri (sağ alt)
	action_box = VBoxContainer.new()
	action_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	action_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	action_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	action_box.offset_right = -20
	action_box.offset_bottom = -20
	action_box.add_theme_constant_override("separation", 10)
	root.add_child(action_box)
	interact_btn = _btn(action_box, "Etkileşim", func(): main.do_interact(), Vector2(210, 70))
	interact_btn.add_theme_color_override("font_color", Color(1, 0.85, 0.3))
	interact_btn.visible = false
	dig_btn = _btn(action_box, "KAZ", func(): main.do_dig(), Vector2(210, 80))
	var row := HBoxContainer.new()
	scan_row = row
	row.add_theme_constant_override("separation", 10)
	action_box.add_child(row)
	_btn(row, "2D Tara", func(): main.do_scan(), Vector2(100, 64))
	_btn(row, "3D Analiz", func(): main.do_voxel(), Vector2(100, 64))
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 10)
	action_box.add_child(row2)
	det_btn = _btn(row2, "Dedektör: AÇIK", func(): main.toggle_detector(), Vector2(140, 56))
	_btn(row2, "Zıpla", func(): main.player.jump_req = true, Vector2(60, 56))

	# Mesaj
	msg_lbl = Label.new()
	msg_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	msg_lbl.position.y = 90
	msg_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg_lbl.add_theme_font_size_override("font_size", 26)
	msg_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	msg_lbl.add_theme_constant_override("outline_size", 8)
	msg_lbl.grow_horizontal = Control.GROW_DIRECTION_BOTH
	root.add_child(msg_lbl)

	_build_scan_panel(root)
	_build_voxel_panel(root)
	inv_panel = _modal(root, "Envanter")
	inv_list = _scroll_list(inv_panel)
	shop_panel = _modal(root, "Mağaza ve Ekipman Geliştirme")
	shop_list = _scroll_list(shop_panel)
	_build_help(root)
	GameState.money_changed.connect(_refresh_money)
	GameState.saved.connect(func(): save_lbl.text = "Kaydedildi"; get_tree().create_timer(1.5).timeout.connect(func(): save_lbl.text = ""))
	_refresh_money()
	if not GameState.loaded:
		help_panel.visible = true


func _make_theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = 20
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.06, 0.72)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(10)
	th.set_stylebox("panel", "PanelContainer", sb)
	var b := StyleBoxFlat.new()
	b.bg_color = Color(0.13, 0.2, 0.13, 0.82)
	b.border_color = Color(0.85, 0.7, 0.25, 0.8)
	b.set_border_width_all(2)
	b.set_corner_radius_all(14)
	b.set_content_margin_all(8)
	var bp := b.duplicate()
	bp.bg_color = Color(0.35, 0.3, 0.1, 0.9)
	var bd := b.duplicate()
	bd.bg_color = Color(0.15, 0.15, 0.15, 0.6)
	bd.border_color = Color(0.4, 0.4, 0.4, 0.6)
	th.set_stylebox("normal", "Button", b)
	th.set_stylebox("hover", "Button", b)
	th.set_stylebox("pressed", "Button", bp)
	th.set_stylebox("disabled", "Button", bd)
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.1, 0.1, 0.1, 0.8)
	bg.set_corner_radius_all(6)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.9, 0.6, 0.1)
	fill.set_corner_radius_all(6)
	th.set_stylebox("background", "ProgressBar", bg)
	th.set_stylebox("fill", "ProgressBar", fill)
	return th


func _chip(parent: Control, text: String) -> Label:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	p.add_child(l)
	return l


func _btn(parent: Control, text: String, cb: Callable, min_size := Vector2(0, 52)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func():
		main.play_click()
		cb.call())
	parent.add_child(b)
	touch_blockers.append(b)
	return b


func _modal(root: Control, title: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.custom_minimum_size = Vector2(700, 520)
	p.visible = false
	root.add_child(p)
	touch_blockers.append(p)
	var v := VBoxContainer.new()
	v.name = "V"
	p.add_child(v)
	var h := HBoxContainer.new()
	v.add_child(h)
	var l := Label.new()
	l.text = title
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", 26)
	l.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35))
	h.add_child(l)
	_btn(h, "Kapat", func(): p.visible = false, Vector2(110, 52))
	return p


func _scroll_list(p: PanelContainer) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p.get_node("V").add_child(sc)
	var l := VBoxContainer.new()
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_constant_override("separation", 8)
	sc.add_child(l)
	return l


func _build_scan_panel(root: Control) -> void:
	scan_panel = _modal(root, "2D Renkli Yer Taraması")
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	scan_panel.get_node("V").add_child(h)
	scan_tex = TextureRect.new()
	scan_tex.custom_minimum_size = Vector2(400, 400)
	scan_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scan_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	h.add_child(scan_tex)
	var v := VBoxContainer.new()
	h.add_child(v)
	scan_info = Label.new()
	scan_info.custom_minimum_size = Vector2(240, 0)
	scan_info.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(scan_info)
	var legend := TextureRect.new()
	var gi := Image.create(200, 1, false, Image.FORMAT_RGB8)
	for x in 200:
		gi.set_pixel(x, 0, VoxelView.heat(x / 199.0))
	legend.texture = ImageTexture.create_from_image(gi)
	legend.custom_minimum_size = Vector2(220, 22)
	legend.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	v.add_child(legend)
	var ll := Label.new()
	ll.text = "Zayıf  ←  sinyal  →  Güçlü"
	ll.add_theme_font_size_override("font_size", 15)
	v.add_child(ll)


func _build_voxel_panel(root: Control) -> void:
	voxel_panel = _modal(root, "3D Voksel Yeraltı Analizi")
	voxel_panel.custom_minimum_size = Vector2(900, 540)
	var h := HBoxContainer.new()
	voxel_panel.get_node("V").add_child(h)
	voxel_view = VoxelView.new()
	h.add_child(voxel_view)
	voxel_info = Label.new()
	voxel_info.custom_minimum_size = Vector2(260, 0)
	voxel_info.autowrap_mode = TextServer.AUTOWRAP_WORD
	h.add_child(voxel_info)


func _build_help(root: Control) -> void:
	help_panel = _modal(root, "Nasıl Oynanır?")
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.custom_minimum_size = Vector2(660, 0)
	l.text = """Bu oyun tamamen kurgusal bir define avcılığı simülasyonudur.

• Sol alt: joystick ile yürü. Ekranın sağını sürükleyerek etrafa bak.
• Dedektör bobini önünde. Bir metale yaklaştıkça bip sesi hızlanır, yükselir ve telefon titrer.
• VDI değeri metal türünü ipucu verir: düşük = demir/çöp, 55-80 = değerli metaller.
• 2D Tara: çevrenin renkli sinyal haritası. 3D Analiz: yeraltındaki hedefleri voksel olarak gösterir.
• Sinyalin en güçlü olduğu yerde KAZ düğmesine bas. Derindeki hedefler için kürek geliştir.
• Bulduklarını Envanter'den satıp Mağaza'dan ekipman geliştir.
• Terk edilmiş yapının altında bir şeyler gizli olabilir...
• Oyun her 20 saniyede ve önemli olaylarda otomatik kaydedilir."""
	help_panel.get_node("V").add_child(l)


# --- Güncelleme ---
func _refresh_money() -> void:
	money_lbl.text = "Akçe: %d" % GameState.money


func toast(text: String, dur := 3.0) -> void:
	msg_lbl.text = text
	msg_timer = dur


func any_modal_open() -> bool:
	return scan_panel.visible or voxel_panel.visible or inv_panel.visible or shop_panel.visible or help_panel.visible


func update_detector(s: float, t, on: bool, hole: float, underground: bool) -> void:
	signal_bar.value = s * 100.0
	var fill: StyleBoxFlat = signal_bar.get_theme_stylebox("fill")
	fill.bg_color = Color(0.2, 0.8, 0.3).lerp(Color(1.0, 0.2, 0.1), s)
	dig_btn.visible = not underground
	scan_row.visible = not underground
	if underground:
		vdi_lbl.text = "Yeraltındasın"
		info_lbl.text = "Meşalelerin ışığını takip et."
		depth_lbl.text = ""
		return
	if not on:
		vdi_lbl.text = "Dedektör kapalı"
		info_lbl.text = ""
	elif t == null or s < 0.08:
		vdi_lbl.text = "VDI: --"
		info_lbl.text = "Sinyal yok, taramaya devam et"
	else:
		var td: Dictionary = World.TYPES[t["type"]]
		var vdi: int = td["vdi"] + int(randf_range(-3, 3) * (1.0 - s))
		vdi_lbl.text = "VDI: %d   Güç: %d%%" % [vdi, int(s * 100)]
		var guess := "Demir / çöp" if vdi < 25 else ("Alüminyum / folyo" if vdi < 40 else ("Büyük kütle / karışık metal" if vdi < 56 else ("Bronz / bakır" if vdi < 64 else ("Altın olabilir!" if vdi < 75 else "Gümüş olabilir"))))
		var est: float = t["depth"] * (1.0 + randf_range(-0.15, 0.15) * (1.0 - s))
		info_lbl.text = "%s%s" % [guess, "  ◆ MERKEZ" if s > 0.85 else ""]
		depth_lbl.text = "Tahmini derinlik: %.1f m" % est
		return
	depth_lbl.text = "Çukur derinliği: %.1f m" % hole if hole > 0.05 else ""


func set_interact(text: String) -> void:
	interact_btn.visible = text != ""
	interact_btn.text = text


func _process(delta: float) -> void:
	if msg_timer > 0.0:
		msg_timer -= delta
		if msg_timer <= 0.0:
			msg_lbl.text = ""
	var vs := get_viewport().get_visible_rect().size
	joystick.set_rest(Vector2(150, vs.y - 150))
	if main and main.player:
		main.player.joy = joystick.value()


# --- Dokunmatik girdi ---
func _over_ui(p: Vector2) -> bool:
	for c in touch_blockers:
		if is_instance_valid(c) and c.is_visible_in_tree() and c.get_global_rect().has_point(p):
			return true
	return false


func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		var vs := get_viewport().get_visible_rect().size
		if e.pressed:
			if any_modal_open() or _over_ui(e.position):
				return
			if e.position.x < vs.x * 0.4 and e.position.y > vs.y * 0.35 and joy_index == -1:
				joy_index = e.index
				joystick.begin(e.position)
			elif look_index == -1:
				look_index = e.index
		else:
			if e.index == joy_index:
				joy_index = -1
				joystick.finish()
			if e.index == look_index:
				look_index = -1
	elif e is InputEventScreenDrag:
		if e.index == joy_index:
			joystick.move(e.position)
		elif e.index == look_index and main and main.player:
			main.player.add_look(e.relative)


# --- Paneller ---
func show_scan(img: Image, info: String) -> void:
	scan_tex.texture = ImageTexture.create_from_image(img)
	scan_info.text = info
	_close_all()
	scan_panel.visible = true


func show_voxel(info: String) -> void:
	voxel_info.text = info
	_close_all()
	voxel_panel.visible = true


func _close_all() -> void:
	for p in [scan_panel, voxel_panel, inv_panel, shop_panel, help_panel]:
		p.visible = false


func open_inventory() -> void:
	_close_all()
	for c in inv_list.get_children():
		c.queue_free()
	if GameState.inventory.is_empty():
		var l := Label.new()
		l.text = "Envanter boş. Dedektörle bir şeyler bul!"
		inv_list.add_child(l)
	else:
		var total := 0
		for it in GameState.inventory:
			total += int(it["value"])
		var sa := _btn(inv_list, "Tümünü Sat (%d Akçe)" % total, func():
			var v := GameState.sell_all()
			toast("%d Akçe kazandın!" % v)
			open_inventory())
		sa.custom_minimum_size = Vector2(0, 56)
		for i in GameState.inventory.size():
			var it: Dictionary = GameState.inventory[i]
			var h := HBoxContainer.new()
			inv_list.add_child(h)
			var l := Label.new()
			l.text = "%s  —  %d Akçe" % [it["name"], it["value"]]
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(l)
			var idx := i
			_btn(h, "Sat", func():
				var v := GameState.sell_item(idx)
				toast("+%d Akçe" % v)
				open_inventory(), Vector2(90, 48))
	var st := Label.new()
	st.text = "\nToplam bulunan nesne: %d" % GameState.total_found
	inv_list.add_child(st)
	inv_panel.visible = true


func open_shop() -> void:
	_close_all()
	for c in shop_list.get_children():
		c.queue_free()
	var stats := Label.new()
	stats.text = "Algılama menzili: %.2f   Kazı derinliği: %.1f m   Tarama çözünürlüğü: %dx%d" % [
		GameState.detector_range(), GameState.max_dig_depth(), GameState.scan_res(), GameState.scan_res()]
	stats.autowrap_mode = TextServer.AUTOWRAP_WORD
	shop_list.add_child(stats)
	for key in GameState.UPGRADES.keys():
		var u: Dictionary = GameState.UPGRADES[key]
		var lvl: int = GameState.upgrades[key]
		var price := GameState.upgrade_price(key)
		var h := HBoxContainer.new()
		shop_list.add_child(h)
		var l := Label.new()
		l.text = "%s  (Seviye %d/3)\n%s" % [u["name"], lvl, u["desc"]]
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		var k: String = key
		var b := _btn(h, "MAKS" if price < 0 else "%d Akçe" % price, func():
			if GameState.buy_upgrade(k):
				toast("%s geliştirildi!" % u["name"])
				main.play_chime()
			else:
				toast("Yeterli Akçe yok.")
			open_shop(), Vector2(150, 60))
		b.disabled = price < 0 or GameState.money < price
	var rs := _btn(shop_list, "Yeni Oyun (kaydı sıfırla)", func():
		GameState.reset_game()
		get_tree().reload_current_scene(), Vector2(0, 50))
	rs.add_theme_color_override("font_color", Color(1, 0.5, 0.5))
	shop_panel.visible = true
