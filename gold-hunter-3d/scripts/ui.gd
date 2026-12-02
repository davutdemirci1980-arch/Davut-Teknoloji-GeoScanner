class_name GameUI
extends CanvasLayer
## Türkçe arayüz: HUD (para, seviye/XP, enerji, saat/hava, pusula, mini harita, dedektör),
## dokunmatik kontroller ve paneller (gradyometre, analiz, satış merkezi, mağaza, görevler, ayarlar).

var main
var root: Control
var joystick: Joystick
var joy_index := -1
var look_index := -1
var touch_blockers: Array = []

var money_lbl: Label
var level_lbl: Label
var xp_bar: ProgressBar
var energy_bar: ProgressBar
var clock_lbl: Label
var signal_bar: ProgressBar
var dev_lbl: Label
var vdi_lbl: Label
var info_lbl: Label
var depth_lbl: Label
var dur_lbl: Label
var msg_lbl: Label
var msg_timer := 0.0
var save_lbl: Label
var interact_btn: Button
var det_btn: Button
var tool_btn: Button
var dig_btn: Button
var tool_row: HBoxContainer
var scan_row2: HBoxContainer
var compass: Compass
var minimap: MiniMap

var grad_panel: PanelContainer
var grad_body: VBoxContainer
var grad_size := 9
var grad_pattern := "zigzag"
var progress_panel: PanelContainer
var progress_bar: ProgressBar
var progress_tex: TextureRect
var progress_lbl: Label
var an_panel: PanelContainer
var an_view: AnalysisView
var an_info: Label
var an_state: Label
var inv_panel: PanelContainer
var inv_list: VBoxContainer
var inv_tab := "items"
var shop_panel: PanelContainer
var shop_list: VBoxContainer
var quest_panel: PanelContainer
var quest_list: VBoxContainer
var settings_modal: PanelContainer
var help_panel: PanelContainer


func _ready() -> void:
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = make_theme()
	add_child(root)
	joystick = Joystick.new()
	root.add_child(joystick)
	_build_top()
	_build_detector_panel()
	_build_actions()
	msg_lbl = Label.new()
	msg_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	msg_lbl.position.y = 120
	msg_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg_lbl.add_theme_font_size_override("font_size", 26)
	msg_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	msg_lbl.add_theme_constant_override("outline_size", 8)
	msg_lbl.grow_horizontal = Control.GROW_DIRECTION_BOTH
	root.add_child(msg_lbl)
	_build_grad_panel()
	_build_progress_panel()
	_build_analysis_panel()
	inv_panel = _modal("Hazine Satış Merkezi")
	inv_list = _scroll_list(inv_panel)
	shop_panel = _modal("Cihaz ve Ekipman Mağazası")
	shop_list = _scroll_list(shop_panel)
	quest_panel = _modal("Görevler ve Kariyer")
	quest_list = _scroll_list(quest_panel)
	settings_modal = _modal("Ayarlar")
	var sp := SettingsPanel.new()
	sp.changed.connect(func(): main.atmo.apply_settings())
	settings_modal.get_node("V").add_child(sp)
	_btn(settings_modal.get_node("V"), "Kaydet ve Ana Menüye Dön", func(): main.to_menu(), Vector2(0, 56))
	_build_help()
	GameState.money_changed.connect(_refresh_stats)
	GameState.stats_changed.connect(_refresh_stats)
	GameState.message.connect(func(t): toast(t, 4.0))
	GameState.saved.connect(func():
		save_lbl.text = "Kaydedildi"
		get_tree().create_timer(1.5).timeout.connect(func(): save_lbl.text = ""))
	_refresh_stats()
	if not GameState.loaded:
		help_panel.visible = true


static func make_theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = 20
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.06, 0.78)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(10)
	th.set_stylebox("panel", "PanelContainer", sb)
	var b := StyleBoxFlat.new()
	b.bg_color = Color(0.13, 0.2, 0.13, 0.85)
	b.border_color = Color(0.85, 0.7, 0.25, 0.8)
	b.set_border_width_all(2)
	b.set_corner_radius_all(14)
	b.set_content_margin_all(8)
	var bp := b.duplicate()
	bp.bg_color = Color(0.45, 0.36, 0.1, 0.95)
	var bd := b.duplicate()
	bd.bg_color = Color(0.15, 0.15, 0.15, 0.6)
	bd.border_color = Color(0.4, 0.4, 0.4, 0.6)
	th.set_stylebox("normal", "Button", b)
	th.set_stylebox("hover", "Button", b)
	th.set_stylebox("pressed", "Button", bp)
	th.set_stylebox("hover_pressed", "Button", bp)
	th.set_stylebox("disabled", "Button", bd)
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	th.set_color("font_disabled_color", "Button", Color(0.6, 0.6, 0.6))
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.1, 0.1, 0.1, 0.8)
	bg.set_corner_radius_all(6)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.9, 0.6, 0.1)
	fill.set_corner_radius_all(6)
	th.set_stylebox("background", "ProgressBar", bg)
	th.set_stylebox("fill", "ProgressBar", fill)
	return th


func _bar(parent: Control, w: float, col: Color) -> ProgressBar:
	var p := ProgressBar.new()
	p.custom_minimum_size = Vector2(w, 16)
	p.show_percentage = false
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var f := StyleBoxFlat.new()
	f.bg_color = col
	f.set_corner_radius_all(6)
	p.add_theme_stylebox_override("fill", f)
	parent.add_child(p)
	return p


func _build_top() -> void:
	var top := HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 12
	top.offset_top = 8
	top.offset_right = -12
	top.add_theme_constant_override("separation", 10)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)
	var stats := PanelContainer.new()
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(stats)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 2)
	stats.add_child(sv)
	var r1 := HBoxContainer.new()
	sv.add_child(r1)
	money_lbl = Label.new()
	money_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	r1.add_child(money_lbl)
	level_lbl = Label.new()
	level_lbl.add_theme_font_size_override("font_size", 16)
	r1.add_child(level_lbl)
	var r2 := HBoxContainer.new()
	sv.add_child(r2)
	var xl := Label.new()
	xl.text = "XP"
	xl.add_theme_font_size_override("font_size", 13)
	r2.add_child(xl)
	xp_bar = _bar(r2, 90, Color(0.4, 0.7, 1.0))
	var el := Label.new()
	el.text = " Enerji"
	el.add_theme_font_size_override("font_size", 13)
	r2.add_child(el)
	energy_bar = _bar(r2, 90, Color(0.3, 0.9, 0.4))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(spacer)
	compass = Compass.new()
	top.add_child(compass)
	var spacer2 := Control.new()
	spacer2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(spacer2)
	var clk := PanelContainer.new()
	clk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(clk)
	clock_lbl = Label.new()
	clock_lbl.add_theme_font_size_override("font_size", 17)
	clk.add_child(clock_lbl)
	save_lbl = Label.new()
	save_lbl.add_theme_color_override("font_color", Color(0.7, 1.0, 0.7))
	save_lbl.add_theme_font_size_override("font_size", 14)
	top.add_child(save_lbl)
	_btn(top, "Görevler", func(): open_quests(), Vector2(0, 48))
	_btn(top, "Satış", func(): open_inventory(), Vector2(0, 48))
	_btn(top, "Mağaza", func(): open_shop(), Vector2(0, 48))
	_btn(top, "Ayarlar", func(): _toggle(settings_modal), Vector2(0, 48))
	_btn(top, "?", func(): _toggle(help_panel), Vector2(44, 48))
	minimap = MiniMap.new()
	minimap.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	minimap.position = Vector2(-196, 70)
	minimap.size = Vector2(180, 180)
	root.add_child(minimap)


func _build_detector_panel() -> void:
	var det := PanelContainer.new()
	det.position = Vector2(12, 84)
	det.custom_minimum_size = Vector2(320, 0)
	det.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(det)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 2)
	det.add_child(dv)
	dev_lbl = Label.new()
	dev_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35))
	dev_lbl.add_theme_font_size_override("font_size", 17)
	dv.add_child(dev_lbl)
	signal_bar = ProgressBar.new()
	signal_bar.max_value = 100
	signal_bar.custom_minimum_size = Vector2(290, 22)
	signal_bar.show_percentage = false
	dv.add_child(signal_bar)
	vdi_lbl = Label.new()
	vdi_lbl.add_theme_font_size_override("font_size", 18)
	dv.add_child(vdi_lbl)
	info_lbl = Label.new()
	info_lbl.add_theme_font_size_override("font_size", 16)
	dv.add_child(info_lbl)
	depth_lbl = Label.new()
	depth_lbl.add_theme_font_size_override("font_size", 16)
	dv.add_child(depth_lbl)
	dur_lbl = Label.new()
	dur_lbl.add_theme_font_size_override("font_size", 13)
	dur_lbl.add_theme_color_override("font_color", Color(0.75, 0.75, 0.75))
	dv.add_child(dur_lbl)


func _build_actions() -> void:
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.offset_right = -16
	box.offset_bottom = -16
	box.add_theme_constant_override("separation", 8)
	root.add_child(box)
	interact_btn = _btn(box, "Etkileşim", func(): main.do_interact(), Vector2(230, 66))
	interact_btn.add_theme_color_override("font_color", Color(1, 0.85, 0.3))
	interact_btn.visible = false
	dig_btn = _btn(box, "KAZ", func(): main.do_dig(), Vector2(230, 80))
	dig_btn.add_theme_font_size_override("font_size", 28)
	tool_row = HBoxContainer.new()
	tool_row.add_theme_constant_override("separation", 8)
	box.add_child(tool_row)
	tool_btn = _btn(tool_row, "Kürek", func(): main.toggle_tool(), Vector2(110, 58))
	_btn(tool_row, "Gradyometre", func(): open_grad(), Vector2(112, 58))
	scan_row2 = HBoxContainer.new()
	scan_row2.add_theme_constant_override("separation", 8)
	box.add_child(scan_row2)
	_btn(scan_row2, "Analiz", func(): open_analysis(), Vector2(70, 54))
	det_btn = _btn(scan_row2, "Dedektör", func(): main.toggle_detector(), Vector2(92, 54))
	_btn(scan_row2, "Zıpla", func(): main.player.jump_req = true, Vector2(60, 54))


func _btn(parent: Control, text: String, cb: Callable, min_size := Vector2(0, 52)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func():
		if main:
			main.play_click()
		cb.call())
	parent.add_child(b)
	touch_blockers.append(b)
	return b


func _modal(title: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.custom_minimum_size = Vector2(760, 540)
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


func _label(parent: Control, text: String, size := 20, col := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	parent.add_child(l)
	return l


func _toggle(p: PanelContainer) -> void:
	var v := not p.visible
	close_all()
	p.visible = v


func _build_help() -> void:
	help_panel = _modal("Nasıl Oynanır?")
	var l := _label(help_panel.get_node("V"), """Bu oyun tamamen kurgusal bir define avcılığı simülasyonudur.

• Sol alt: joystick (tam itince koşar). Ekranın sağını sürükleyerek bak.
• Dedektör: metale yaklaştıkça bip hızlanır, ton metal türüne göre değişir, telefon titrer. Ayrım gücü cihaza bağlıdır; mineralli toprak sahte sinyal verebilir.
• KAZ: seçili aletle kazar (enerji harcar). Toprak → taşlı katman → ana kaya. Kayada kazma gerekir.
• Gradyometre: 9×9 / 11×11 / 13×13 ızgarada zigzag ya da paralel yürüyerek tarar. Analiz ekranında 2D grid, 3D yüzey ve voksel görünüm; döndür, yakınlaştır, derinlik ve kesit incele. Kırmızı = metal, mavi = boşluk.
• Satış merkezinde bulduklarını sat (seviye arttıkça daha iyi fiyat), mağazadan cihaz al, aletleri onar.
• Günlük ve özel görevler XP ve Akçe kazandırır.
• Terk edilmiş yapının altında, mağarada ve akarsu çevresinde sırlar var...
• Oyun her 20 saniyede ve önemli olaylarda otomatik kaydedilir.""", 18)
	l.custom_minimum_size = Vector2(720, 0)


# --- Gradyometre ---
func _build_grad_panel() -> void:
	grad_panel = _modal("Gradyometre Taraması")
	grad_body = VBoxContainer.new()
	grad_body.add_theme_constant_override("separation", 10)
	grad_panel.get_node("V").add_child(grad_body)


func open_grad() -> void:
	close_all()
	for c in grad_body.get_children():
		c.queue_free()
	if main.in_cave:
		_label(grad_body, "Yeraltında tarama yapılamaz.")
	elif not GameState.has_gradiometer:
		_label(grad_body, "Gradyometre cihazın yok. Mağazadan %d Akçe'ye satın alabilirsin." % GameState.GRADIOMETER_PRICE)
		_btn(grad_body, "Mağazaya Git", func(): open_shop(), Vector2(0, 56))
	else:
		_label(grad_body, "Izgara boyutu (0.5 m aralık):", 20, Color(1, 0.85, 0.4))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		grad_body.add_child(h)
		var avail := GameState.scan_sizes()
		for s in [9, 11, 13]:
			var sz: int = s
			var b := _btn(h, "%d×%d" % [s, s], func():
				grad_size = sz
				open_grad(), Vector2(130, 60))
			b.toggle_mode = true
			b.button_pressed = grad_size == s
			if not avail.has(s):
				b.disabled = true
				b.text += " (Modül Sv%d)" % (1 if s == 11 else 2)
		_label(grad_body, "Tarama deseni:", 20, Color(1, 0.85, 0.4))
		var h2 := HBoxContainer.new()
		h2.add_theme_constant_override("separation", 10)
		grad_body.add_child(h2)
		for pat in [["zigzag", "Zigzag (hızlı, hafif yön hatası)"], ["parallel", "Paralel (yavaş, daha temiz)"]]:
			var pv: String = pat[0]
			var b := _btn(h2, pat[1], func():
				grad_pattern = pv
				open_grad(), Vector2(0, 60))
			b.toggle_mode = true
			b.button_pressed = grad_pattern == pv
		_label(grad_body, "Izgara oyuncunun önünde, baktığı yöne doğru kurulur. Tarama boyunca cihaz otomatik yürür; istediğin an iptal edebilirsin. Cihaz dayanıklılığı: %%%d" % int(GameState.durability["gradiometer"]), 16)
		var go := _btn(grad_body, "TARAMAYI BAŞLAT", func(): main.start_grad_scan(grad_size, grad_pattern), Vector2(0, 70))
		go.add_theme_font_size_override("font_size", 26)
		if not avail.has(grad_size):
			grad_size = 9
	grad_panel.visible = true


func _build_progress_panel() -> void:
	progress_panel = PanelContainer.new()
	progress_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	progress_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	progress_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	progress_panel.offset_bottom = -16
	progress_panel.visible = false
	root.add_child(progress_panel)
	touch_blockers.append(progress_panel)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	progress_panel.add_child(h)
	progress_tex = TextureRect.new()
	progress_tex.custom_minimum_size = Vector2(130, 130)
	progress_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	progress_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	h.add_child(progress_tex)
	var v := VBoxContainer.new()
	h.add_child(v)
	progress_lbl = _label(v, "Taranıyor...", 18)
	progress_lbl.custom_minimum_size = Vector2(260, 0)
	progress_bar = ProgressBar.new()
	progress_bar.custom_minimum_size = Vector2(260, 22)
	v.add_child(progress_bar)
	_btn(v, "İptal", func(): main.cancel_grad_scan(), Vector2(0, 50))


func update_progress(scan: Gradiometer) -> void:
	progress_bar.value = 100.0 * scan.samples / scan.total_samples()
	progress_lbl.text = "%d×%d %s tarama\n%d / %d ölçüm" % [scan.size, scan.size,
		"zigzag" if scan.pattern == "zigzag" else "paralel", scan.samples, scan.total_samples()]
	var n := scan.size
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	img.fill(Color(0.08, 0.08, 0.1))
	for x in n:
		for y in n:
			if scan.grid[x][y] != 0.0:
				img.set_pixel(x, n - 1 - y, AnalysisView.color_for(scan.grid[x][y]))
	progress_tex.texture = ImageTexture.create_from_image(img)


# --- Analiz ---
func _build_analysis_panel() -> void:
	an_panel = _modal("3D Yeraltı Analizi")
	an_panel.custom_minimum_size = Vector2(1060, 600)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	an_panel.get_node("V").add_child(h)
	var left := VBoxContainer.new()
	h.add_child(left)
	an_view = AnalysisView.new()
	left.add_child(an_view)
	var modes := HBoxContainer.new()
	modes.add_theme_constant_override("separation", 6)
	left.add_child(modes)
	for m in [["2d", "2D Grid"], ["surface", "3D Yüzey"], ["voxel", "Voksel"]]:
		var mv: String = m[0]
		_btn(modes, m[1], func():
			an_view.set_mode(mv)
			_an_refresh(), Vector2(112, 50))
	_btn(modes, "+", func(): an_view.zoom(0.85), Vector2(48, 50))
	_btn(modes, "−", func(): an_view.zoom(1.18), Vector2(48, 50))
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	h.add_child(right)
	an_state = _label(right, "", 16, Color(1, 0.85, 0.4))
	an_state.custom_minimum_size = Vector2(400, 0)
	var dr := HBoxContainer.new()
	right.add_child(dr)
	_label(dr, "Derinlik", 16)
	_btn(dr, "▲", func():
		an_view.depth = maxi(0, an_view.depth - 1)
		an_view.rebuild()
		_an_refresh(), Vector2(56, 46))
	_btn(dr, "▼", func():
		an_view.depth = mini(Gradiometer.LAYERS, an_view.depth + 1)
		an_view.rebuild()
		_an_refresh(), Vector2(56, 46))
	var sr := HBoxContainer.new()
	right.add_child(sr)
	_label(sr, "Kesit", 16)
	_btn(sr, "Aç/Kapa", func():
		an_view.slice_on = not an_view.slice_on
		if an_view.slice_on and an_view.mode != "voxel":
			an_view.set_mode("voxel")
		an_view.rebuild()
		_an_refresh(), Vector2(100, 46))
	_btn(sr, "◀", func():
		an_view.slice_idx = maxi(0, an_view.slice_idx - 1)
		an_view.rebuild()
		_an_refresh(), Vector2(50, 46))
	_btn(sr, "▶", func():
		if an_view.scan:
			an_view.slice_idx = mini(an_view.scan.size - 1, an_view.slice_idx + 1)
		an_view.rebuild()
		_an_refresh(), Vector2(50, 46))
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(400, 300)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(sc)
	an_info = _label(sc, "", 15)
	an_info.custom_minimum_size = Vector2(390, 0)


func _an_refresh() -> void:
	var v := an_view
	var dtxt := ""
	if v.mode == "2d":
		dtxt = "Yüzey okuması" if v.depth == 0 else "Yatay kesit: %.1f–%.1f m" % [(v.depth - 1) * 0.5, v.depth * 0.5]
	elif v.mode == "surface":
		dtxt = "Yüzey okuması (yükseklik = sinyal)" if v.depth == 0 else "Katman %.1f m yüzey grafiği" % ((v.depth - 0.5) * 0.5)
	else:
		dtxt = "Gösterilen derinlik: 0–%.1f m" % ((Gradiometer.LAYERS if v.depth == 0 else v.depth) * 0.5)
	var mname: String = {"2d": "2D Grid", "surface": "3D Yüzey", "voxel": "Voksel"}[v.mode]
	an_state.text = "Mod: %s\n%s%s\nKırmızı/sarı = metal, mavi = boşluk" % [mname, dtxt,
		("\nDikey kesit: çizgi %d" % (v.slice_idx + 1)) if v.slice_on else ""]


func open_analysis() -> void:
	close_all()
	if main.last_scan == null or not main.last_scan.complete:
		toast("Henüz tamamlanmış bir gradyometre taraması yok.")
		return
	if an_view.scan != main.last_scan:
		an_view.set_scan(main.last_scan)
	an_info.text = main.last_scan.report()
	_an_refresh()
	an_panel.visible = true


# --- Güncelleme ---
func _refresh_stats() -> void:
	money_lbl.text = "Akçe: %d  " % GameState.money
	var lv := GameState.level()
	level_lbl.text = "Sv %d" % lv
	var a := GameState.xp_for(lv)
	var b := GameState.xp_for(lv + 1)
	xp_bar.value = 100.0 * (GameState.xp - a) / maxf(1.0, b - a)
	energy_bar.value = GameState.energy
	tool_btn.text = "Kazma" if GameState.tool == "pickaxe" else "Kürek"
	var d: Dictionary = GameState.durability
	dur_lbl.text = "Dayanıklılık  Dedektör %%%d · Kürek %%%d%s" % [int(d["detector"]), int(d["shovel"]),
		(" · Kazma %%%d" % int(d["pickaxe"])) if GameState.has_pickaxe else ""]
	dev_lbl.text = GameState.det()["name"]


func toast(text: String, dur := 3.0) -> void:
	msg_lbl.text = text
	msg_timer = dur


func any_modal_open() -> bool:
	for p in [grad_panel, an_panel, inv_panel, shop_panel, quest_panel, settings_modal, help_panel]:
		if p.visible:
			return true
	return false


func close_all() -> void:
	for p in [grad_panel, an_panel, inv_panel, shop_panel, quest_panel, settings_modal, help_panel]:
		p.visible = false


func update_detector(s: float, t, on: bool, hole: float, underground: bool) -> void:
	signal_bar.value = s * 100.0
	var fill: StyleBoxFlat = signal_bar.get_theme_stylebox("fill")
	fill.bg_color = Color(0.2, 0.8, 0.3).lerp(Color(1.0, 0.2, 0.1), s)
	dig_btn.visible = not underground
	tool_row.visible = not underground
	energy_bar.value = GameState.energy
	clock_lbl.text = "%s  %s" % [main.atmo.time_text(), main.atmo.weather_name()] if not underground else "Yeraltı"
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
		var r: Dictionary = main.classify(t, s)
		vdi_lbl.text = "VDI: %d   Güç: %d%%" % [r["vdi"], int(s * 100)]
		info_lbl.text = "%s%s" % [r["guess"], "  ◆ MERKEZ" if s > 0.85 else ""]
		depth_lbl.text = "Tahmini derinlik: %.1f m" % r["depth"]
		return
	depth_lbl.text = ("Çukur: %.1f m (%s)" % [hole, World.LAYERS[World.layer_index(hole)]["name"]]) if hole > 0.05 else ""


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
			if e.position.x < vs.x * 0.45 and e.position.y > vs.y * 0.4 and joy_index == -1:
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


# --- Satış merkezi ---
func open_inventory() -> void:
	close_all()
	for c in inv_list.get_children():
		c.queue_free()
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	inv_list.add_child(tabs)
	for tb in [["items", "Eşyalar"], ["collection", "Koleksiyon (%d/%d)" % [GameState.collection.size(), GameState.COLLECTIBLES.size()]]]:
		var tv: String = tb[0]
		var b := _btn(tabs, tb[1], func():
			inv_tab = tv
			open_inventory(), Vector2(200, 50))
		b.toggle_mode = true
		b.button_pressed = inv_tab == tv
	if inv_tab == "collection":
		for c in GameState.COLLECTIBLES:
			var has: bool = GameState.collection.has(c)
			_label(inv_list, ("✔ " if has else "? ") + (c if has else "Bilinmeyen eser"), 20, Color(1, 0.85, 0.4) if has else Color(0.6, 0.6, 0.6))
		_label(inv_list, "Koleksiyon eşyaları satılsa bile albümde kalır.", 15)
	elif GameState.inventory.is_empty():
		_label(inv_list, "Satılacak eşya yok. Dedektörle bir şeyler bul!")
	else:
		var bonus := int(round((GameState.sell_price(1000) - 1000) / 10.0))
		_label(inv_list, "Seviye bonusu: +%%%d" % bonus, 16, Color(0.6, 1.0, 0.6))
		var total := 0
		for it in GameState.inventory:
			total += GameState.sell_price(int(it["value"]))
		_btn(inv_list, "Tümünü Sat (%d Akçe)" % total, func():
			var v := GameState.sell_all()
			toast("%d Akçe kazandın!" % v)
			open_inventory(), Vector2(0, 56))
		for i in GameState.inventory.size():
			var it: Dictionary = GameState.inventory[i]
			var h := HBoxContainer.new()
			inv_list.add_child(h)
			var col := Color(1, 0.85, 0.4) if GameState.COLLECTIBLES.has(it["name"]) else Color.WHITE
			_label(h, "%s  —  %d Akçe" % [it["name"], GameState.sell_price(int(it["value"]))], 19, col)
			var idx := i
			_btn(h, "Sat", func():
				var v := GameState.sell_item(idx)
				toast("+%d Akçe" % v)
				open_inventory(), Vector2(90, 48))
	_label(inv_list, "\nToplam bulunan nesne: %d" % GameState.total_found, 16)
	inv_panel.visible = true


# --- Mağaza ---
func _shop_row(title: String, desc: String, btn_text: String, enabled: bool, cb: Callable) -> void:
	var h := HBoxContainer.new()
	shop_list.add_child(h)
	_label(h, "%s\n%s" % [title, desc], 17)
	var b := _btn(h, btn_text, func():
		cb.call()
		open_shop(), Vector2(170, 60))
	b.disabled = not enabled


func _section(t: String) -> void:
	_label(shop_list, t, 22, Color(1, 0.85, 0.4))


func open_shop() -> void:
	close_all()
	for c in shop_list.get_children():
		c.queue_free()
	_label(shop_list, "Akçe: %d   Seviye: %d" % [GameState.money, GameState.level()], 18)
	_section("Dedektörler")
	for id in GameState.DETECTORS.keys():
		var d: Dictionary = GameState.DETECTORS[id]
		var owned: bool = GameState.owned_detectors.has(id)
		var eq: bool = GameState.detector == id
		var txt := "Takılı" if eq else ("Tak" if owned else "%d Akçe" % d["price"])
		var ok: bool = not eq and (owned or (GameState.money >= d["price"] and GameState.level() >= d["level"]))
		var did: String = id
		_shop_row("%s%s" % [d["name"], "" if owned else "  (Sv %d)" % d["level"]],
			"%s Menzil %.1f · Ayrım %%%d · Mineral filtresi %%%d" % [d["desc"], d["range"], int(d["disc"] * 100), int(d["mineral_rej"] * 100)],
			txt, ok, func(): toast(GameState.buy(did)))
	_section("Ekipman")
	_shop_row("Gradyometre", "Izgara taraması ve 3D yeraltı analizi.", "Sahipsin" if GameState.has_gradiometer else "%d Akçe" % GameState.GRADIOMETER_PRICE,
		not GameState.has_gradiometer and GameState.money >= GameState.GRADIOMETER_PRICE, func(): toast(GameState.buy("gradiometer")))
	_shop_row("Kazma", "Taşlı katmanda hızlı, ana kayada tek seçenek.", "Sahipsin" if GameState.has_pickaxe else "%d Akçe" % GameState.PICKAXE_PRICE,
		not GameState.has_pickaxe and GameState.money >= GameState.PICKAXE_PRICE, func(): toast(GameState.buy("pickaxe")))
	_shop_row("Enerji İçeceği", "+%d enerji (şu an %d/100)" % [int(GameState.ENERGY_DRINK["energy"]), int(GameState.energy)], "%d Akçe" % GameState.ENERGY_DRINK["price"],
		GameState.money >= GameState.ENERGY_DRINK["price"] and GameState.energy < 99.0, func(): toast(GameState.buy("energy")))
	_section("Geliştirmeler")
	for key in GameState.UPGRADES.keys():
		var u: Dictionary = GameState.UPGRADES[key]
		var price := GameState.upgrade_price(key)
		var k: String = key
		_shop_row("%s (Seviye %d/3)" % [u["name"], GameState.upgrades[key]], u["desc"], "MAKS" if price < 0 else "%d Akçe" % price,
			price >= 0 and GameState.money >= price, func():
				if GameState.buy_upgrade(k):
					toast("%s geliştirildi!" % u["name"])
					main.play_chime())
	_label(shop_list, "Kazı derinliği: %.1f m · Tarama: %s" % [GameState.max_dig_depth(), ", ".join(GameState.scan_sizes().map(func(s): return "%d×%d" % [s, s]))], 15)
	_section("Onarım")
	for item in [["detector", "Dedektör"], ["shovel", "Kürek"], ["pickaxe", "Kazma"], ["gradiometer", "Gradyometre"]]:
		if item[0] == "pickaxe" and not GameState.has_pickaxe:
			continue
		if item[0] == "gradiometer" and not GameState.has_gradiometer:
			continue
		var it: String = item[0]
		var p := GameState.repair_price(it)
		_shop_row("%s onarımı" % item[1], "Dayanıklılık: %%%d" % int(GameState.durability[it]), "Sağlam" if p <= 0 else "%d Akçe" % p,
			p > 0 and GameState.money >= p, func():
				if GameState.repair(it):
					toast("%s onarıldı." % item[1]))
	var rs := _btn(shop_list, "Yeni Oyun (kaydı sıfırla)", func():
		GameState.reset_game()
		get_tree().reload_current_scene(), Vector2(0, 50))
	rs.add_theme_color_override("font_color", Color(1, 0.5, 0.5))
	shop_panel.visible = true


# --- Görevler ---
func open_quests() -> void:
	close_all()
	GameState.refresh_daily()
	for c in quest_list.get_children():
		c.queue_free()
	var lv := GameState.level()
	_label(quest_list, "Seviye %d · XP %d / %d · Toplam bulunan: %d" % [lv, GameState.xp, GameState.xp_for(lv + 1), GameState.total_found], 18)
	_label(quest_list, "Günlük Görevler (%s)" % GameState.daily_date, 22, Color(1, 0.85, 0.4))
	for i in GameState.daily.size():
		var q: Dictionary = GameState.daily[i]
		var h := HBoxContainer.new()
		quest_list.add_child(h)
		_label(h, "%s  [%d/%d]  Ödül: 150 Akçe + 80 XP" % [q["text"], q["progress"], q["n"]], 17)
		var idx := i
		var b := _btn(h, "Alındı" if q["claimed"] else "Ödülü Al", func():
			if GameState.claim_daily(idx):
				toast("Görev ödülü alındı!")
				main.play_chime()
			open_quests(), Vector2(140, 52))
		b.disabled = q["claimed"] or q["progress"] < q["n"]
	_label(quest_list, "Özel Görevler", 22, Color(1, 0.85, 0.4))
	for id in GameState.SPECIAL_QUESTS.keys():
		var sq: Dictionary = GameState.SPECIAL_QUESTS[id]
		var done: bool = GameState.special_done.has(id)
		var claimed: bool = GameState.special_claimed.has(id)
		var h := HBoxContainer.new()
		quest_list.add_child(h)
		_label(h, "%s %s  (Ödül: %d Akçe + %d XP)" % ["✔" if done else "•", sq["text"], sq["money"], sq["xp"]], 17)
		var sid: String = id
		var b := _btn(h, "Alındı" if claimed else "Ödülü Al", func():
			if GameState.claim_special(sid):
				toast("Özel görev ödülü alındı!")
				main.play_chime()
			open_quests(), Vector2(140, 52))
		b.disabled = claimed or not done
	quest_panel.visible = true
