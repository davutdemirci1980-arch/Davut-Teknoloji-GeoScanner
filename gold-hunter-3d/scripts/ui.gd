class_name GameUI
extends CanvasLayer
## Türkçe arayüz: HUD (para, seviye/XP, enerji, saat/hava, pusula, mini harita, dedektör),
## dokunmatik kontroller ve paneller (gradyometre, analiz, satış merkezi, mağaza, görevler, ayarlar).

var main
var root: Control
var joystick: Joystick
var joy_index := -1
var action_box: VBoxContainer
var crouch_btn: Button
var autorun_btn: Button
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
var det_panel: PanelContainer
var _sea_hud_state := false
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
# Faz 3
var hud_screen: DeviceScreen
var bat_lbl: Label
var dev_panel: PanelContainer
var dev_body: VBoxContainer
var dev_screen: DeviceScreen
var dialog_panel: PanelContainer
var dialog_body: VBoxContainer
var camp_panel: PanelContainer
var camp_body: VBoxContainer
var hq_panel: PanelContainer
var hq_list: VBoxContainer
var hq_tab := "museum"
var inspect_panel: PanelContainer
var inspect_view: ItemViewer
var inspect_lbl: Label
var cine_layer: Control
var cine_view: ItemViewer
var cine_lbl: Label
var nv_rect: ColorRect
var drone_btn: Button
var light_btn: Button
var calibrating := false
var career_tab := "quests"
var _an4d_t := 0.0
var an4d := false
var lab: LabPanel
var holo: HoloRoom
var fusion: ScanCenter
var diag: DiagPanel
var restore: RestorePanel
var photo: PhotoMode
var adv_method := "caesar"
var adv_shift := 0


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
	sp.changed.connect(func():
		main.atmo.apply_settings()
		if main.controls:
			main.controls.apply_layout())
	settings_modal.get_node("V").add_child(sp)
	var prof_lbl := _label(settings_modal.get_node("V"), "", 14, Color(0.7, 0.9, 1))
	settings_modal.visibility_changed.connect(func(): prof_lbl.text = "Cihaz profili: %s" % str(GameState.settings.get("profile", "")))
	_btn(settings_modal.get_node("V"), "Otomatik Cihaz Profilini Uygula", func():
		main.controls.apply_auto_profile()
		prof_lbl.text = "Cihaz profili: %s" % str(GameState.settings.get("profile", ""))
		toast("Grafik profili: " + str(GameState.settings["profile"]), 3.0), Vector2(0, 56))
	_btn(settings_modal.get_node("V"), "Kontrol Düzenini Düzenle (düğmeleri taşı)", func(): main.controls.begin_edit(), Vector2(0, 56))
	_btn(settings_modal.get_node("V"), "Geliştirici Tanılama Paneli", func():
		close_all()
		diag.open(main), Vector2(0, 56))
	_btn(settings_modal.get_node("V"), "Kaydet ve Ana Menüye Dön", func(): main.to_menu(), Vector2(0, 56))
	_build_help()
	_build_phase3()
	lab = LabPanel.new()
	lab.main = main
	root.add_child(lab)
	touch_blockers.append(lab)
	holo = HoloRoom.new()
	root.add_child(holo)
	touch_blockers.append(holo)
	fusion = ScanCenter.new()
	root.add_child(fusion)
	touch_blockers.append(fusion)
	diag = DiagPanel.new()
	root.add_child(diag)
	touch_blockers.append(diag)
	restore = RestorePanel.new()
	restore.ui = self
	root.add_child(restore)
	touch_blockers.append(restore)
	photo = PhotoMode.new()
	photo.main = main
	root.add_child(photo)
	touch_blockers.append(photo)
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
	det_panel = det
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
	bat_lbl = Label.new()
	bat_lbl.add_theme_font_size_override("font_size", 14)
	dv.add_child(bat_lbl)
	hud_screen = DeviceScreen.new()
	hud_screen.custom_minimum_size = Vector2(290, 58)
	dv.add_child(hud_screen)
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
	action_box = box
	var mv := HBoxContainer.new()
	mv.add_theme_constant_override("separation", 8)
	box.add_child(mv)
	crouch_btn = _btn(mv, "Çömel", func():
		main.player.crouching = not main.player.crouching
		crouch_btn.button_pressed = main.player.crouching, Vector2(111, 48))
	crouch_btn.toggle_mode = true
	autorun_btn = _btn(mv, "Oto Koş", func():
		main.player.auto_run = not main.player.auto_run
		autorun_btn.button_pressed = main.player.auto_run, Vector2(111, 48))
	autorun_btn.toggle_mode = true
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
	_btn(scan_row2, "Lab", func(): open_lab(), Vector2(56, 54))
	_btn(scan_row2, "Füzyon", func(): open_fusion(), Vector2(76, 54))
	det_btn = _btn(scan_row2, "Dedektör", func(): main.toggle_detector(), Vector2(92, 54))
	_btn(scan_row2, "Zıpla", func(): main.player.jump_req = true, Vector2(60, 54))
	var row3 := HBoxContainer.new()
	row3.add_theme_constant_override("separation", 8)
	box.add_child(row3)
	_btn(row3, "Cihaz", func(): open_device(), Vector2(76, 54))
	light_btn = _btn(row3, "Işık", func(): cycle_light(), Vector2(70, 54))
	_btn(row3, "1./3. Şahıs", func(): main.player.toggle_view(), Vector2(96, 54))
	_btn(row3, "Foto", func(): photo.enter(), Vector2(66, 54))
	drone_btn = _btn(row3, "Drone", func(): toast(main.vehicles.start_drone(), 4.0), Vector2(76, 54))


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
	var l := _label(_scroll_list(help_panel), """Bu oyun tamamen kurgusal bir define avcılığı simülasyonudur.

• Sol alt: joystick (tam itince koşar). Ekranın sağını sürükleyerek bak.
• Dedektör: metale yaklaştıkça bip hızlanır, ton metal türüne göre değişir, telefon titrer. Ayrım gücü cihaza bağlıdır; mineralli toprak sahte sinyal verebilir.
• KAZ: seçili aletle kazar (enerji harcar). Toprak → taşlı katman → ana kaya. Kayada kazma gerekir.
• Gradyometre: 9×9 / 11×11 / 13×13 ızgarada zigzag ya da paralel yürüyerek tarar. Analiz ekranında 2D grid, 3D yüzey ve voksel görünüm; döndür, yakınlaştır, derinlik ve kesit incele. Kırmızı = metal, mavi = boşluk.
• Satış merkezinde bulduklarını sat (seviye arttıkça daha iyi fiyat), mağazadan cihaz al, aletleri onar.
• Günlük ve özel görevler XP ve Akçe kazandırır.
• Terk edilmiş yapının altında, mağarada ve akarsu çevresinde sırlar var...
• Faz 3: Cihaz düğmesi → hassasiyet, demir eleme, kalibrasyon, batarya ve yer radarı (GPR). Yeni cihazlar: PulseMax PI.
• NPC'lerle konuş: Tüccar Selim (ipucu/efsanevi harita, batarya), Profesör Ayla (hikâye ve yan görevler). Rakipler hedefleri senden önce çıkarabilir!
• Mağazadan ATV, drone, çadır, jeneratör, meşale, gece görüşü, analiz bilgisayarı ve Kâşif Merkezi (müze + açık artırma) al.
• Haritanın keşfedilmemiş yerleri karanlıktır; yürüyerek ya da drone ile aç, bölge ödüllerini topla.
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
	var b4 := _btn(modes, "4D", func():
		if not GameState.has_eq("laptop"):
			toast("4D animasyon için Taşınabilir Analiz Bilgisayarı gerekir (Mağaza).")
			return
		an4d = not an4d
		if an4d and an_view.mode == "surface":
			an_view.set_mode("2d"), Vector2(60, 50))
	b4.tooltip_text = "Derinlik katmanlarını zaman içinde oynatır"
	_btn(modes, "LAB", func(): open_lab(), Vector2(70, 50))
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
	an_state.text = "Mod: %s%s\n%s%s\nKırmızı/sarı = metal, mavi = boşluk" % [mname, "  ▶ 4D" if an4d else "", dtxt,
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
	tool_btn.text = {"shovel": "Kürek", "pickaxe": "Kazma", "breaker": "Kırıcı", "excavator": "Ekskavatör"}[GameState.tool]
	var d: Dictionary = GameState.durability
	dur_lbl.text = "Dayanıklılık  Dedektör %%%d · Kürek %%%d%s" % [int(d["detector"]), int(d["shovel"]),
		(" · Kazma %%%d" % int(d["pickaxe"])) if GameState.has_pickaxe else ""]
	dev_lbl.text = "%s  [%s]%s" % [GameState.det()["name"], GameState.det()["tech"], ("  · " + GameState.title) if GameState.title != "" else ""]


func toast(text: String, dur := 3.0) -> void:
	msg_lbl.text = text
	msg_timer = dur


func any_modal_open() -> bool:
	for p in _modals():
		if p.visible:
			return true
	return false


func _modals() -> Array:
	var a := [grad_panel, an_panel, inv_panel, shop_panel, quest_panel, settings_modal, help_panel,
		dev_panel, dialog_panel, camp_panel, hq_panel, inspect_panel]
	if lab != null:
		a.append(lab)
	if holo != null:
		a.append(holo)
	if fusion != null:
		a.append(fusion)
	if diag != null:
		a.append(diag)
	if restore != null:
		a.append(restore)
	return a


func close_all() -> void:
	for p in _modals():
		p.visible = false
	an4d = false


func update_detector(s: float, t, on: bool, hole: float, underground: bool) -> void:
	signal_bar.value = s * 100.0
	hud_screen.main = main
	bat_lbl.text = "Batarya %%%d · Kalibrasyon %%%d%s" % [int(GameState.battery), int(GameState.calibration * 100),
		"  ⚠ ŞARJ ET" if GameState.battery < 15.0 else ("  ⚠ KALİBRE ET" if GameState.calibration < 0.8 else "")]
	bat_lbl.add_theme_color_override("font_color", Color(1, 0.4, 0.3) if GameState.battery < 15.0 or GameState.calibration < 0.8 else Color(0.75, 0.95, 0.75))
	drone_btn.visible = GameState.has_eq("drone") and not underground
	light_btn.visible = underground or main.atmo.is_night()
	nv_rect.visible = GameState.light_mode == "nightvision" and GameState.has_eq("nightvision") and (underground or main.atmo.is_night())
	var fill: StyleBoxFlat = signal_bar.get_theme_stylebox("fill")
	fill.bg_color = Color(0.2, 0.8, 0.3).lerp(Color(1.0, 0.2, 0.1), s)
	dig_btn.visible = not underground and not main.in_sea
	tool_row.visible = not underground and not main.in_sea
	if main.in_sea != _sea_hud_state:
		_sea_hud_state = main.in_sea
		scan_row2.visible = not main.in_sea
		det_panel.visible = not main.in_sea
	energy_bar.value = GameState.energy
	clock_lbl.text = ("%s  %s · %s" % [main.atmo.time_text(), main.atmo.weather_name(), main.living.season_name()] if main.living else "%s  %s" % [main.atmo.time_text(), main.atmo.weather_name()]) if not underground else "Yeraltı"
	if underground:
		vdi_lbl.text = "Yeraltındasın"
		info_lbl.text = "Meşalelerin ışığını takip et."
		depth_lbl.text = ""
		return
	if on and GameState.battery <= 0.0:
		vdi_lbl.text = "Batarya bitti!"
		info_lbl.text = "Tüccardan batarya al ya da kampta şarj et."
	elif not on:
		vdi_lbl.text = "Dedektör kapalı" if not main.player.driving else ("%s sürülüyor" % Machines.DEFS[main.machines.cur]["name"] if main.machines and main.machines.cur != "" else "ATV sürülüyor")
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
	depth_lbl.text = ""
	if hole > 0.05:
		var cp: Vector3 = main.coil_pos()
		depth_lbl.text = "Çukur: %.1f m (%s) · %.1f m³%s" % [hole, World.LAYERS[main.world.layer_index_at(cp.x, cp.z, hole)]["name"],
			main.world.hole_volume(cp.x, cp.z), " · SU/ÇAMUR" if main.world.in_groundwater(cp.x, cp.z) else ""]


func set_interact(text: String) -> void:
	interact_btn.visible = text != ""
	interact_btn.text = text


func _process(delta: float) -> void:
	if msg_timer > 0.0:
		msg_timer -= delta
		if msg_timer <= 0.0:
			msg_lbl.text = ""
	if an4d and an_panel.visible and an_view.scan != null:
		_an4d_t += delta
		if _an4d_t > 0.7:
			_an4d_t = 0.0
			an_view.depth = 1 + (an_view.depth % Gradiometer.LAYERS)
			an_view.rebuild()
			_an_refresh()
	var vs := get_viewport().get_visible_rect().size
	if main and main.controls:
		joystick.set_rest(main.controls.joy_rest())
	else:
		joystick.set_rest(Vector2(150, vs.y - 150))
	if main and main.player:
		main.player.joy = joystick.value() if joystick.active or main.controls == null else main.controls.pad_move()
		if crouch_btn:
			crouch_btn.button_pressed = main.player.crouching
			autorun_btn.button_pressed = main.player.auto_run


# --- Dokunmatik girdi ---
func _over_ui(p: Vector2) -> bool:
	for c in touch_blockers:
		if is_instance_valid(c) and c.is_visible_in_tree() and c.get_global_rect().has_point(p):
			return true
	return false


func _input(e: InputEvent) -> void:
	if main and main.controls and main.controls.edit_input(e):
		get_viewport().set_input_as_handled()
		return
	if e is InputEventScreenTouch:
		var vs := get_viewport().get_visible_rect().size
		if e.pressed:
			if any_modal_open() or _over_ui(e.position):
				return
			var in_joy: bool = main.controls.joy_zone(e.position) if main and main.controls else (e.position.x < vs.x * 0.45 and e.position.y > vs.y * 0.4)
			if in_joy and joy_index == -1:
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
	for tb in [["items", "Eşyalar"], ["collection", "Koleksiyon (%d)" % GameState.collection.size()]]:
		var tv: String = tb[0]
		var b := _btn(tabs, tb[1], func():
			inv_tab = tv
			open_inventory(), Vector2(200, 50))
		b.toggle_mode = true
		b.button_pressed = inv_tab == tv
	if inv_tab == "collection":
		_label(inv_list, "Uygarlık setleri (8 tür → %d Akçe, 32 eşyanın tamamı → %d Akçe)" % [Catalog.SET_SMALL["money"], Catalog.SET_FULL["money"]], 18, Color(1, 0.85, 0.4))
		for ci in Catalog.CULTURES.size():
			var pr := Catalog.culture_progress(GameState.collection, ci)
			_label(inv_list, "%s: %d/8 tür · %d/32 eşya%s" % [Catalog.CULTURES[ci], pr["objects"], pr["total"],
				"  ✔ set ödülü" if GameState.set_rewards.has("%d:small" % ci) else ""], 17)
		var cat_n := 0
		for x in GameState.collection:
			if not Catalog.find(x).is_empty():
				cat_n += 1
		_label(inv_list, "Katalog: %d/%d eser bulundu" % [cat_n, Catalog.all_items().size()], 17, Color(0.6, 1, 0.6))
		_label(inv_list, "Eski koleksiyon", 18, Color(1, 0.85, 0.4))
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
			total += Economy.price(it)
		_btn(inv_list, "Tümünü Sat (%d Akçe)" % total, func():
			var v := GameState.sell_all()
			toast("%d Akçe kazandın!" % v)
			open_inventory(), Vector2(0, 56))
		for i in GameState.inventory.size():
			var it: Dictionary = GameState.inventory[i]
			var h := HBoxContainer.new()
			inv_list.add_child(h)
			var rar := Catalog.rarity_of(it)
			var col: Color = Catalog.RARITY_COLORS[rar] if rar > 0 else (Color(1, 0.85, 0.4) if GameState.COLLECTIBLES.has(it["name"]) else Color.WHITE)
			_label(h, "%s [%s]  —  %d Akçe" % [it["name"], Catalog.RARITY[rar], Economy.price(it)], 18, col)
			var idx := i
			_btn(h, "İncele", func(): open_inspect(GameState.inventory[idx]), Vector2(96, 48))
			if Restoration.needs(it):
				_btn(h, "Restore", func():
					close_all()
					restore.open(idx), Vector2(100, 48))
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
	_shop_row("Gradyometre", "Izgara taraması ve 3D yeraltı analizi.", "Ücretsiz ✔",
		not GameState.has_gradiometer and GameState.money >= GameState.GRADIOMETER_PRICE, func(): toast(GameState.buy("gradiometer")))
	_shop_row("Kazma", "Taşlı katmanda hızlı, ana kayada tek seçenek.", "Ücretsiz ✔",
		not GameState.has_pickaxe and GameState.money >= GameState.PICKAXE_PRICE, func(): toast(GameState.buy("pickaxe")))
	_shop_row("Enerji İçeceği", "+%d enerji (şu an %d/100)" % [int(GameState.ENERGY_DRINK["energy"]), int(GameState.energy)], "%d Akçe" % GameState.ENERGY_DRINK["price"],
		GameState.money >= GameState.ENERGY_DRINK["price"] and GameState.energy < 99.0, func(): toast(GameState.buy("energy")))
	_section("Araçlar ve Ekipman")
	for id in GameState.EQUIPMENT.keys():
		var e: Dictionary = GameState.EQUIPMENT[id]
		var owned: bool = GameState.has_eq(id) and not e.get("consumable", false)
		var eid: String = id
		_shop_row("%s%s" % [e["name"], "" if owned else "  (Sv %d)" % e["level"]], e["desc"],
			"Sahipsin ✔" if owned else "%d Akçe" % e["price"],
			not owned and GameState.money >= int(e["price"]) and GameState.level() >= int(e["level"]), func():
				var r := GameState.buy_equipment(eid)
				toast("%s alındı." % e["name"] if r == "OK" else r)
				main.vehicles.refresh())
	if GameState.has_eq("tent"):
		_shop_row("Kamp Kur", "Çadırı önüne kur (eski kampın yeri değişir).", "Kur", true, func(): toast(main.vehicles.set_camp()))
	var hp := GameState.hq_price()
	if GameState.hq_level == 0:
		_shop_row("Kâşif Merkezi (Sv 3)", "Doğuş noktasının yanında merkez binası: müze, açık artırma, +%5 satış.", "%d Akçe" % hp,
			GameState.money >= hp and GameState.level() >= 3, func():
				var r := GameState.buy_hq()
				if r == "OK":
					main.vehicles._build_hq()
					toast("Kâşif Merkezi inşa edildi! Haritada turuncu kare.")
				else:
					toast(r))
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
	for item in [["detector", "Dedektör"], ["shovel", "Kürek"], ["pickaxe", "Kazma"], ["gradiometer", "Gradyometre"], ["breaker", "Kırıcı"], ["excavator", "Ekskavatör"]]:
		if item[0] in ["breaker", "excavator"] and not GameState.equipment.has(item[0]):
			continue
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
	_label(quest_list, "Seviye %d/%d · XP %d / %d · Yetenek puanı: %d · Unvan: %s" % [lv, GameState.MAX_LEVEL, GameState.xp, GameState.xp_for(lv + 1),
		GameState.skill_points(), GameState.title if GameState.title != "" else "-"], 18)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	quest_list.add_child(tabs)
	for tb in [["quests", "Görevler"], ["adv", "Macera"], ["story", "Hikâye"], ["skills", "Yetenekler"], ["ach", "Başarımlar"], ["map", "Keşif"]]:
		var tv: String = tb[0]
		var b := _btn(tabs, tb[1], func():
			career_tab = tv
			open_quests(), Vector2(130, 50))
		b.toggle_mode = true
		b.button_pressed = career_tab == tv
	if career_tab == "adv":
		_adventure_tab()
		quest_panel.visible = true
		return
	if career_tab != "quests":
		_career_tab()
		quest_panel.visible = true
		return
	var recs: Array = main.tutor.recommendations() if main.tutor != null else []
	if not recs.is_empty():
		_label(quest_list, "Öneriler", 20, Color(0.6, 1, 0.6))
		for rc in recs:
			_label(quest_list, "• " + rc, 16, Color(0.8, 1, 0.8))
	if not GameState.side_quest.is_empty():
		_label(quest_list, "Yan görev: " + GameState.side_quest["text"], 17, Color(0.5, 0.8, 1.0))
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


# ================= Faz 3 panelleri =================
func _build_phase3() -> void:
	dev_panel = _modal("Cihaz Paneli")
	dev_body = _scroll_list(dev_panel)
	dev_screen = DeviceScreen.new()
	dev_screen.custom_minimum_size = Vector2(700, 200)
	dev_panel.get_node("V").add_child(dev_screen)
	dev_panel.get_node("V").move_child(dev_screen, 1)
	dialog_panel = _modal("Konuşma")
	dialog_panel.custom_minimum_size = Vector2(760, 420)
	dialog_body = _scroll_list(dialog_panel)
	camp_panel = _modal("Kamp")
	camp_panel.custom_minimum_size = Vector2(620, 360)
	camp_body = _scroll_list(camp_panel)
	hq_panel = _modal("Kâşif Merkezi")
	hq_panel.custom_minimum_size = Vector2(900, 580)
	hq_list = _scroll_list(hq_panel)
	inspect_panel = _modal("Eser İnceleme")
	inspect_panel.custom_minimum_size = Vector2(560, 500)
	inspect_view = ItemViewer.new()
	inspect_panel.get_node("V").add_child(inspect_view)
	inspect_lbl = _label(inspect_panel.get_node("V"), "", 18)
	# Sinematik keşif katmanı
	cine_layer = Control.new()
	cine_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	cine_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cine_layer.visible = false
	root.add_child(cine_layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cine_layer.add_child(dim)
	cine_view = ItemViewer.new()
	cine_view.set_anchors_preset(Control.PRESET_CENTER)
	cine_view.custom_minimum_size = Vector2(460, 360)
	cine_view.position = Vector2(-230, -220)
	cine_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cine_layer.add_child(cine_view)
	cine_lbl = Label.new()
	cine_lbl.set_anchors_preset(Control.PRESET_CENTER)
	cine_lbl.position = Vector2(-400, 150)
	cine_lbl.custom_minimum_size = Vector2(800, 0)
	cine_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cine_lbl.add_theme_font_size_override("font_size", 34)
	cine_lbl.add_theme_constant_override("outline_size", 10)
	cine_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	cine_layer.add_child(cine_lbl)
	# Gece görüşü: ekranı okuyup parlaklaştıran yeşil filtre
	nv_rect = ColorRect.new()
	nv_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	nv_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	l = clamp(pow(l, 0.45) * 1.6, 0.0, 1.0);
	float vig = 1.0 - smoothstep(0.35, 0.75, distance(SCREEN_UV, vec2(0.5)));
	float scan = 0.92 + 0.08 * sin(SCREEN_UV.y * 600.0 + TIME * 8.0);
	COLOR = vec4(vec3(0.15, 1.0, 0.3) * l * vig * scan, 1.0);
}
"""
	var nm := ShaderMaterial.new()
	nm.shader = sh
	nv_rect.material = nm
	nv_rect.visible = false
	root.add_child(nv_rect)
	root.move_child(nv_rect, 1)


## Destansı / efsanevi buluntularda sinematik gösterim
func cinematic(item: Dictionary) -> void:
	cine_view.show_item(item)
	cine_view.spin = 2.5
	var rar := int(item.get("rarity", 2))
	cine_lbl.text = "%s!\n%s — %d Akçe" % [Catalog.RARITY[rar].to_upper(), item["name"], item["value"]]
	cine_lbl.add_theme_color_override("font_color", Catalog.RARITY_COLORS[rar])
	cine_layer.visible = true
	cine_layer.modulate.a = 0.0
	cine_view.scale = Vector2(0.6, 0.6)
	if main:
		main.play_chime()
	var tw := create_tween()
	tw.tween_property(cine_layer, "modulate:a", 1.0, 0.4)
	tw.parallel().tween_property(cine_view, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.6)
	tw.tween_property(cine_layer, "modulate:a", 0.0, 0.5)
	tw.tween_callback(func(): cine_layer.visible = false)


func open_inspect(item: Dictionary) -> void:
	close_all()
	inspect_view.show_item(item)
	var rar := Catalog.rarity_of(item)
	inspect_lbl.text = "%s\nNadirlik: %s · Değer: %d Akçe\nParmağınla sürükleyerek döndür." % [item["name"], Catalog.RARITY[rar], int(item["value"])]
	inspect_lbl.add_theme_color_override("font_color", Catalog.RARITY_COLORS[rar])
	inspect_panel.visible = true


func cycle_light() -> void:
	var modes := ["flashlight"]
	if GameState.has_eq("torch"):
		modes.append("torch")
	if GameState.has_eq("nightvision"):
		modes.append("nightvision")
	modes.append("off")
	var i := modes.find(GameState.light_mode)
	GameState.light_mode = modes[(i + 1) % modes.size()]
	main.player.refresh_light()
	toast("Işık: %s" % {"flashlight": "El feneri", "torch": "Meşale", "nightvision": "Gece görüşü", "off": "Kapalı"}[GameState.light_mode])


# --- Cihaz paneli ---
func open_device() -> void:
	close_all()
	dev_screen.main = main
	dev_screen.mode = "auto"
	_fill_device()
	dev_panel.visible = true


func _fill_device() -> void:
	for c in dev_body.get_children():
		c.queue_free()
	var d: Dictionary = GameState.det()
	_label(dev_body, "%s [%s] · Batarya %%%d · Kalibrasyon %%%d · Dayanıklılık %%%d" % [d["name"], d["tech"], int(GameState.battery),
		int(GameState.calibration * 100), int(GameState.durability["detector"])], 17, Color(1, 0.85, 0.4))
	var sh := HBoxContainer.new()
	dev_body.add_child(sh)
	_label(sh, "Hassasiyet %.2f (yüksek = derin ama gürültülü)" % GameState.sensitivity, 16)
	var sl := HSlider.new()
	sl.min_value = 0.5
	sl.max_value = 1.5
	sl.step = 0.05
	sl.value = GameState.sensitivity
	sl.custom_minimum_size = Vector2(260, 44)
	sl.value_changed.connect(func(v):
		GameState.sensitivity = v
		sh.get_child(0).text = "Hassasiyet %.2f (yüksek = derin ama gürültülü)" % v)
	sh.add_child(sl)
	var fr := HBoxContainer.new()
	dev_body.add_child(fr)
	var fb := _btn(fr, "Demir eleme: %s" % ("AÇIK" if GameState.iron_filter else "KAPALI"), func():
		GameState.iron_filter = not GameState.iron_filter
		_fill_device(), Vector2(260, 52))
	fb.disabled = GameState.is_pi()
	var cb := _btn(fr, "Kalibre Et" if not calibrating else "Kalibre ediliyor...", func(): calibrate(), Vector2(220, 52))
	cb.disabled = calibrating or GameState.battery <= 0.0
	if GameState.is_pi():
		_label(dev_body, "PI cihazlarda ayrım filtresi yoktur.", 14, Color(0.7, 0.8, 1))
	var gr := HBoxContainer.new()
	dev_body.add_child(gr)
	var gb := _btn(gr, "Radar Taraması (GPR)", func():
		if GameState.battery < 2.0:
			toast("Batarya yetersiz.")
			return
		GameState.battery -= 2.0
		dev_screen.scan_gpr()
		_fill_device(), Vector2(260, 52))
	gb.disabled = not GameState.has_eq("gpr") or main.in_cave
	_btn(gr, "Dedektör Ekranı", func():
		dev_screen.mode = "auto", Vector2(200, 52))
	if not GameState.has_eq("gpr"):
		_label(dev_body, "Yer radarı ve 3 eksen gradyometre: Mağazadan Sanal Yer Radarı al.", 14, Color(0.7, 0.7, 0.7))
	elif dev_screen.gpr_info != "":
		var g3 := dev_screen.grad3
		_label(dev_body, "GPR: %s\n3 eksen gradyometre (0.8 m): Gx %+.2f · Gy %+.2f · Gz %+.2f · |G| %.2f" % [
			dev_screen.gpr_info, g3.x, g3.y, g3.z, g3.length()], 16, Color(0.8, 1, 0.8))


## Kalibrasyon: 3 saniye cihazı yere tutar; kalibrasyon %100'e döner
func calibrate() -> void:
	if calibrating:
		return
	calibrating = true
	main.player.frozen = true
	_fill_device()
	toast("Kalibrasyon: cihazı sabit tut...", 3.0)
	get_tree().create_timer(3.0).timeout.connect(func():
		calibrating = false
		main.player.frozen = false
		GameState.calibration = 1.0
		GameState.drain_battery(1.0, 1.0)
		toast("Kalibrasyon tamamlandı (%100).")
		if dev_panel.visible:
			_fill_device())


# --- Diyalog ---
func open_dialog(n: Dictionary, last := "") -> void:
	close_all()
	for c in dialog_body.get_children():
		c.queue_free()
	var dlg: Array = main.npcs.dialog_for(n)
	dialog_panel.get_node("V").get_child(0).get_child(0).text = n["name"]
	_label(dialog_body, dlg[0], 19)
	if last != "":
		_label(dialog_body, "» " + last, 17, Color(0.6, 1.0, 0.6))
	for o in dlg[1]:
		var cbk: Callable = o[2]
		var b := _btn(dialog_body, o[0], func():
			var r = cbk.call()
			open_dialog(n, str(r)), Vector2(0, 54))
		b.disabled = not o[1]
	_btn(dialog_body, "Hoşça kal", func(): dialog_panel.visible = false, Vector2(0, 50))
	dialog_panel.visible = true


# --- Kamp ---
func open_camp() -> void:
	close_all()
	for c in camp_body.get_children():
		c.queue_free()
	_label(camp_body, "Enerji %d/100 · Batarya %%%d" % [int(GameState.energy), int(GameState.battery)], 18)
	_btn(camp_body, "Uyu (enerji dolar, 8 saat geçer)", func():
		toast(main.vehicles.sleep(), 4.0)
		camp_panel.visible = false, Vector2(0, 56))
	var gb := _btn(camp_body, "Bataryayı Şarj Et (jeneratör)", func():
		toast(main.vehicles.charge())
		open_camp(), Vector2(0, 56))
	gb.disabled = main.vehicles.generator == null
	if main.vehicles.generator == null:
		_label(camp_body, "Jeneratör yok: mağazadan alabilirsin.", 15, Color(0.7, 0.7, 0.7))
	camp_panel.visible = true


# --- Kâşif Merkezi: müze, açık artırma, bina geliştirme ---
func open_fusion() -> void:
	close_all()
	fusion.open(main)


func open_holo() -> void:
	close_all()
	holo.open(main)


func open_hq() -> void:
	close_all()
	for c in hq_list.get_children():
		c.queue_free()
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	hq_list.add_child(tabs)
	for tb in [["museum", "Müze (%d)" % GameState.museum.size()], ["auction", "Açık Artırma"], ["company", "Şirket"], ["economy", "Ekonomi"], ["machines", "Makineler"], ["civ", "Uygarlıklar"], ["build", "Bina"]]:
		var tv: String = tb[0]
		var b := _btn(tabs, tb[1], func():
			hq_tab = tv
			open_hq(), Vector2(200, 50))
		b.toggle_mode = true
		b.button_pressed = hq_tab == tv
	_btn(tabs, "Holografik Analiz", func(): open_holo(), Vector2(220, 50))
	_btn(tabs, "Tarama Merkezi", func(): open_fusion(), Vector2(200, 50))
	match hq_tab:
		"museum":
			_label(hq_list, "Müze bonusu: satışlarda +%%%.1f (eser başına %%0.5, en çok %%25). Son 6 eser binada sergilenir." % (minf(0.25, GameState.museum.size() * 0.005) * 100), 16, Color(0.6, 1, 0.6))
			_label(hq_list, "Bağışlanabilir eşyalar", 20, Color(1, 0.85, 0.4))
			for i in GameState.inventory.size():
				var it: Dictionary = GameState.inventory[i]
				var h := HBoxContainer.new()
				hq_list.add_child(h)
				var rar := Catalog.rarity_of(it)
				_label(h, "%s [%s] %d Akçe" % [it["name"], Catalog.RARITY[rar], int(it["value"])], 17, Catalog.RARITY_COLORS[rar])
				var idx := i
				_btn(h, "İncele", func(): open_inspect(GameState.inventory[idx]), Vector2(100, 48))
				_btn(h, "Bağışla", func():
					GameState.donate(idx)
					main.vehicles._build_hq()
					open_hq(), Vector2(110, 48))
			_label(hq_list, "Sergilenen eserler", 20, Color(1, 0.85, 0.4))
			for it in GameState.museum:
				var h := HBoxContainer.new()
				hq_list.add_child(h)
				var rar := Catalog.rarity_of(it)
				_label(h, "%s [%s]" % [it["name"], Catalog.RARITY[rar]], 17, Catalog.RARITY_COLORS[rar])
				var item: Dictionary = it
				_btn(h, "İncele", func(): open_inspect(item), Vector2(100, 48))
		"auction":
			_label(hq_list, "Teklif verenler çevrimdışı NPC koleksiyonculardır (gerçek oyuncu değil). Teklifler eşyanın değerine ve nadirliğine göre yükselir. Süre: %d sn. Açık slot: %d/%d" % [
				int(GameState.AUCTION_TIME), GameState.auction_slots() - GameState.auctions.size(), GameState.auction_slots()], 15, Color(0.8, 0.8, 0.8))
			for a in GameState.auctions:
				var it: Dictionary = a["item"]
				_label(hq_list, "⏳ %s — en yüksek teklif: %s (%s) · kalan %d sn" % [it["name"],
					str(a["bid"]) if int(a["bid"]) > 0 else "yok", a["bidder"] if a["bidder"] != "" else "-", int(a["left"])], 17, Color(1, 0.85, 0.4))
			_btn(hq_list, "Teklifleri Yenile", func(): open_hq(), Vector2(0, 48))
			for i in GameState.inventory.size():
				var it: Dictionary = GameState.inventory[i]
				var h := HBoxContainer.new()
				hq_list.add_child(h)
				var rar := Catalog.rarity_of(it)
				_label(h, "%s [%s] değer %d" % [it["name"], Catalog.RARITY[rar], int(it["value"])], 17, Catalog.RARITY_COLORS[rar])
				var idx := i
				var b := _btn(h, "Artırmaya Çıkar", func():
					GameState.start_auction(idx)
					open_hq(), Vector2(190, 48))
				b.disabled = GameState.auctions.size() >= GameState.auction_slots()
		"company":
			_company_tab()
		"economy":
			_economy_tab()
		"machines":
			_machines_tab()
		"civ":
			_civ_tab()
		"build":
			_label(hq_list, "Merkez seviyesi: %d/3\n• Her seviye: satışlarda +%%5, +1 açık artırma slotu\n• Seviye 2: üst kat · Seviye 3: altın kubbe" % GameState.hq_level, 18)
			var p := GameState.hq_price()
			var b := _btn(hq_list, "Geliştir (%d Akçe)" % p if p > 0 else "En üst seviye", func():
				var r := GameState.buy_hq()
				if r == "OK":
					main.vehicles._build_hq()
					main.play_chime()
					toast("Merkez geliştirildi!")
				else:
					toast(r)
				open_hq(), Vector2(0, 56))
			b.disabled = p < 0 or GameState.money < p
	hq_panel.visible = true


func _civ_tab() -> void:
	_label(hq_list, "Kayıp uygarlıklar: %d/6 kasa açıldı. Her kasa bir sonraki uygarlığın mührünü verir." % Civilizations.opened_count(), 18, Color(1, 0.85, 0.4))
	for e in main.civs.summary():
		var col := Color(1, 1, 1) if e["found"] else Color(0.65, 0.65, 0.65)
		_label(hq_list, "%s %s · %s · konum %s" % ["●" if e["found"] else "○", e["title"], e["status"], e["pos"]], 17, col)
		if e["story"] != "":
			_label(hq_list, "   „%s“" % e["story"], 15, Color(0.75, 0.9, 1.0))


## Uygarlık tableti / halka mekanizması ekranı (diyalog panelini kullanır)
func open_civ(kind: String, i: int, last := "") -> void:
	close_all()
	for c in dialog_body.get_children():
		c.queue_free()
	var r: Array = main.civs.tablet_menu(i) if kind == "civ_tab" else main.civs.mech_menu(i)
	dialog_panel.get_node("V").get_child(0).get_child(0).text = "%s — %s" % [Catalog.CULTURES[i], "Şifreli Tablet" if kind == "civ_tab" else "Halka Mekanizması"]
	_label(dialog_body, r[0], 19)
	if last != "":
		_label(dialog_body, "» " + last, 17, Color(0.6, 1.0, 0.6))
	for o in r[1]:
		var cbk: Callable = o[2]
		var b := _btn(dialog_body, o[0], func():
			open_civ(kind, i, str(cbk.call())), Vector2(0, 54))
		b.disabled = not o[1]
	_btn(dialog_body, "Kapat", func(): dialog_panel.visible = false, Vector2(0, 50))
	dialog_panel.visible = true


func _machines_tab() -> void:
	var mc: Machines = main.machines
	var any := false
	for id in Machines.DEFS:
		var mid: String = id
		if not Machines.owned(id):
			var eq: Dictionary = GameState.EQUIPMENT["m_" + id]
			_label(hq_list, "○ %s — Mağazadan alınır (%d Akçe, Sv %d): %s" % [Machines.DEFS[id]["name"], eq["price"], eq["level"], eq["desc"]], 15, Color(0.7, 0.7, 0.7))
			continue
		any = true
		var s: Dictionary = Machines.st(id)
		_label(hq_list, "● %s · Yakıt %.0f/%.0f · Bakım %%%.0f" % [Machines.DEFS[id]["name"], s["fuel"], Machines.fuel_cap(id), s["cond"]], 18, Color(1, 0.85, 0.4))
		var h := HBoxContainer.new()
		hq_list.add_child(h)
		_btn(h, "Yakıt Al", func():
			toast(mc.refuel(mid), 3.0)
			open_hq(), Vector2(150, 48))
		_btn(h, "Bakım", func():
			toast(mc.repair(mid), 3.0)
			open_hq(), Vector2(130, 48))
		for part in Machines.PARTS:
			var pt: String = part
			var lv: int = int(s[part])
			var prices: Array = Machines.PARTS[part][1]
			var b := _btn(h, "%s Sv%d%s" % [Machines.PARTS[part][0], lv, (" → %d" % prices[lv + 1]) if lv < prices.size() - 1 else ""], func():
				toast(mc.upgrade(mid, pt), 3.0)
				open_hq(), Vector2(200, 48))
			b.disabled = lv >= prices.size() - 1
	if not any:
		_label(hq_list, "Henüz iş makinen yok. Mağaza → Ekipman bölümünden alabilirsin; makine parkı merkezin yanında.", 16)


var econ_chart: LineChart
var econ_chart2: LineChart

func _economy_tab() -> void:
	var ec := Economy.e()
	_label(hq_list, "Piyasa (bugün)%s" % ("  ·  " + ec["event"] if ec["event"] != "" else ""), 20, Color(1, 0.85, 0.4))
	var last: Dictionary = ec["idx_hist"][-2] if ec["idx_hist"].size() >= 2 else {}
	for k in Economy.CATS:
		var v: float = ec["idx"][k]
		var arrow := ""
		if last.has(k):
			arrow = "▲" if v > float(last[k]) + 0.005 else ("▼" if v < float(last[k]) - 0.005 else "■")
		_label(hq_list, "%s %s: ×%.2f" % [arrow, Economy.CATS[k], v], 16, Color(0.6, 1, 0.6) if v >= 1.0 else Color(1, 0.6, 0.5))
	_label(hq_list, "Ticaret merkezi", 20, Color(1, 0.85, 0.4))
	var hr := HBoxContainer.new()
	hq_list.add_child(hr)
	for h in Economy.HUBS:
		var hh: String = h
		var b := _btn(hr, Economy.HUBS[h]["name"], func():
			toast(Economy.set_hub(hh), 3.0)
			open_hq(), Vector2(230, 50))
		b.toggle_mode = true
		b.button_pressed = ec["hub"] == h
		b.tooltip_text = Economy.HUBS[h]["desc"]
	_label(hq_list, Economy.HUBS[ec["hub"]]["desc"] + " · komisyon %%%d" % int(float(Economy.HUBS[ec["hub"]]["fee"]) * 100), 14)
	_label(hq_list, "Bölge yatırımları (günlük getiri + bölge fiyat bonusu)", 20, Color(1, 0.85, 0.4))
	for r in Economy.REGIONS:
		var rr: String = r
		var lv: int = int(ec["inv"].get(r, 0))
		var h2 := HBoxContainer.new()
		hq_list.add_child(h2)
		_label(h2, "%s: seviye %d/5 · getiri %%%.1f/gün" % [Economy.REGIONS[r]["name"], lv, float(Economy.REGIONS[r]["ret"]) * 100 * lv], 16)
		var b2 := _btn(h2, "Yatır (%d)" % (int(Economy.REGIONS[r]["cost"]) * (lv + 1)) if lv < 5 else "Tam", func():
			toast(Economy.invest(rr), 3.0)
			open_hq(), Vector2(170, 48))
		b2.disabled = lv >= 5
	_label(hq_list, "Kendi dedektör modellerin (pazar payı %%%.1f)" % (float(ec["share"]) * 100), 20, Color(1, 0.85, 0.4))
	for i in range(ec["models"].size()):
		var md: Dictionary = ec["models"][i]
		var ii: int = i
		var h3 := HBoxContainer.new()
		hq_list.add_child(h3)
		_label(h3, "%s · kalite %.2f · maliyet %d · fiyat %d · satılan %d" % [md["name"], md["q"], md["unit_cost"], md["price"], md["sold"]], 15)
		_btn(h3, "−%10", func():
			Economy.set_model_price(ii, int(int(ec["models"][ii]["price"]) * 0.9))
			open_hq(), Vector2(80, 46))
		_btn(h3, "+%10", func():
			Economy.set_model_price(ii, int(int(ec["models"][ii]["price"]) * 1.1))
			open_hq(), Vector2(80, 46))
	if ec["models"].size() < 3:
		var dz := HBoxContainer.new()
		hq_list.add_child(dz)
		var sel := {"coil": "dd", "freq": "vlf", "body": "plastik"}
		for part in [["coil", Economy.COILS], ["freq", Economy.FREQS], ["body", Economy.BODIES]]:
			var ob := OptionButton.new()
			ob.custom_minimum_size = Vector2(200, 46)
			ob.focus_mode = Control.FOCUS_NONE
			var keys: Array = part[1].keys()
			for k in keys:
				ob.add_item(part[1][k][0])
			var pk: String = part[0]
			ob.item_selected.connect(func(ix): sel[pk] = keys[ix])
			dz.add_child(ob)
		_btn(dz, "Tasarla", func():
			toast(Economy.design("GH-%d Özel" % (ec["models"].size() + 2), sel["coil"], sel["freq"], sel["body"]), 4.0)
			open_hq(), Vector2(140, 46))
	_label(hq_list, "Grafikler (son %d gün)" % Economy.HISTORY, 20, Color(1, 0.85, 0.4))
	econ_chart = LineChart.new()
	econ_chart.custom_minimum_size = Vector2(0, 200)
	hq_list.add_child(econ_chart)
	econ_chart.set_series("Gelir / Gider (Akçe)", [
		{"name": "Gelir", "color": Color(0.4, 1, 0.4), "values": ec["hist"].map(func(h): return h["inc"])},
		{"name": "Gider", "color": Color(1, 0.45, 0.4), "values": ec["hist"].map(func(h): return h["exp"])}])
	econ_chart2 = LineChart.new()
	econ_chart2.custom_minimum_size = Vector2(0, 200)
	hq_list.add_child(econ_chart2)
	var rows := Company.ranking()
	econ_chart2.set_series("Şirket değeri ve altın fiyat endeksi", [
		{"name": "Şirket değeri", "color": Color(1, 0.85, 0.3), "values": ec["hist"].map(func(h): return h["value"])},
		{"name": "Altın ×1000", "color": Color(0.5, 0.8, 1), "values": ec["idx_hist"].map(func(h): return float(h["altin"]) * 1000.0)}])
	_label(hq_list, "Rakip şirketler: " + ", ".join(rows.map(func(r): return "%s %d" % [r[0], r[1]])), 14)


func _career_tab() -> void:
	match career_tab:
		"story":
			_label(quest_list, "Hikâye: Kayıp Vadi'nin Sırrı (Profesör Ayla ile konuş)", 20, Color(1, 0.85, 0.4))
			for i in GameState.STORY.size():
				var st: Dictionary = GameState.STORY[i]
				var mark := "✔" if i < GameState.story_step else ("▶" if i == GameState.story_step else "•")
				_label(quest_list, "%s Bölüm %d: %s  (%d Akçe + %d XP)" % [mark, i + 1, st["text"], st["money"], st["xp"]], 17,
					Color(0.6, 1, 0.6) if i < GameState.story_step else Color.WHITE)
		"skills":
			_label(quest_list, "Her seviyede 1 yetenek puanı. Her dal en fazla %d kademe." % GameState.SKILL_MAX, 16)
			for k in GameState.SKILLS.keys():
				var sk: Dictionary = GameState.SKILLS[k]
				var h := HBoxContainer.new()
				quest_list.add_child(h)
				var r: int = GameState.skills[k]
				_label(h, "%s  [%s]\n%s" % [sk["name"], "■".repeat(r) + "□".repeat(GameState.SKILL_MAX - r), sk["desc"]], 17)
				var kk: String = k
				var b := _btn(h, "Geliştir", func():
					if GameState.learn_skill(kk):
						main.play_chime()
					open_quests(), Vector2(140, 52))
				b.disabled = r >= GameState.SKILL_MAX or GameState.skill_points() <= 0
		"ach":
			_label(quest_list, "Başarımlar %d/%d — bir unvan seç:" % [GameState.achievements.size(), GameState.ACHIEVEMENTS.size()], 18)
			for id in GameState.ACHIEVEMENTS.keys():
				var a: Dictionary = GameState.ACHIEVEMENTS[id]
				var has: bool = GameState.achievements.has(id)
				var h := HBoxContainer.new()
				quest_list.add_child(h)
				_label(h, "%s %s — unvan: \"%s\"" % ["🏆" if has else "🔒", a["text"], a["title"]], 17, Color(1, 0.85, 0.4) if has else Color(0.6, 0.6, 0.6))
				if has:
					var tt: String = a["title"]
					var b := _btn(h, "Takılı" if GameState.title == tt else "Unvanı Kullan", func():
						GameState.title = tt
						_refresh_stats()
						open_quests(), Vector2(170, 48))
					b.disabled = GameState.title == tt
		"map":
			_label(quest_list, "Keşfedilen harita: %%%d" % int(GameState.explored_ratio() * 100), 20, Color(1, 0.85, 0.4))
			_label(quest_list, "Bölgesel keşif ödülleri: her bölge (harita 4×4 bölgeye ayrılır) %%70 keşfedildiğinde 250 Akçe + 100 XP.", 16)
			for rz in 4:
				var line := ""
				for rx in 4:
					var r := region_ratio(rx, rz)
					line += ("✔%3d%%  " if GameState.region_rewards.has("%d,%d" % [rx, rz]) else " %3d%%  ") % int(r * 100)
				_label(quest_list, line, 17)
			_label(quest_list, "Efsanevi hazine haritası: %s" % ("var (haritada altın X)" if GameState.legend_map else "yok — Tüccar Selim satıyor (Sv 6)"), 16)


func region_ratio(rx: int, rz: int) -> float:
	if GameState.explored.size() != GameState.FOG_N * GameState.FOG_N:
		return 0.0
	var n := 0
	var q := GameState.FOG_N / 4
	for z in range(rz * q, (rz + 1) * q):
		for x in range(rx * q, (rx + 1) * q):
			n += GameState.explored[z * GameState.FOG_N + x]
	return n / float(q * q)


func open_lab() -> void:
	var sc = main.last_scan
	if (sc == null or not sc.complete) and not GameState.saved_scans.is_empty():
		sc = LabData.deserialize(GameState.saved_scans[-1])
	if sc == null or not sc.complete:
		toast("Laboratuvar için önce bir gradyometre taraması yap.")
		return
	close_all()
	lab.open(sc)


func _adventure_tab() -> void:
	main.quest.ensure()
	var a: Dictionary = GameState.adventure
	if a.is_empty():
		_label(quest_list, "Bölgede çözülmemiş iz kalmadı. Yeni hedefler için bölgeyi sıfırla ya da başka bölgeye geç.", 18)
		return
	_label(quest_list, a["title"], 22, Color(1, 0.85, 0.4))
	_label(quest_list, "Tamamlanan bölüm: %d" % GameState.adv_chain, 16, Color(0.8, 0.8, 0.8))
	var step := int(a["step"])
	var names := ["1 Şifreli mektup", "2 Eski harita", "3 Karar", "4 Kazı"]
	var sl := ""
	for i in 4:
		sl += ("✔ " if i < step else ("▶ " if i == step else "· ")) + names[i] + "   "
	_label(quest_list, sl, 16)
	if step == 0:
		_label(quest_list, "\"%s\" — %s\nAltında şifreli bir satır var:" % [a["opening"], a["sender"]], 17, Color(0.9, 0.85, 0.7))
		_label(quest_list, a["cipher"], 20, Color(1, 0.6, 0.3))
		if main.audio.narration_available() and GameState.settings.get("narration", false):
			var op: String = a["opening"] + " " + a["sender"]
			_btn(quest_list, "Mektubu sesli oku", func(): main.audio.narrate(op))
		_label(quest_list, "Çözüm yöntemi:", 16, Color(0.7, 0.9, 1))
		var mh := HBoxContainer.new()
		quest_list.add_child(mh)
		for mm in [["caesar", "Kaydırma"], ["atbash", "Ayna (A↔Z)"], ["number", "Sayı → Harf"]]:
			var mv: String = mm[0]
			var b := _btn(mh, mm[1], func():
				adv_method = mv
				open_quests(), Vector2(150, 50))
			b.toggle_mode = true
			b.button_pressed = adv_method == mv
		if adv_method == "caesar":
			var sh := HBoxContainer.new()
			quest_list.add_child(sh)
			_btn(sh, "◀", func():
				adv_shift = posmod(adv_shift - 1, QuestEngine.ALPHA.length())
				open_quests(), Vector2(70, 50))
			_label(sh, "  kaydırma %d  " % adv_shift, 18)
			_btn(sh, "▶", func():
				adv_shift = posmod(adv_shift + 1, QuestEngine.ALPHA.length())
				open_quests(), Vector2(70, 50))
		_label(quest_list, "Okunan: " + QuestEngine.decode(a["cipher"], adv_method, adv_shift), 19, Color(0.6, 1, 0.6))
		_label(quest_list, "Alfabe: " + QuestEngine.ALPHA, 14, Color(0.7, 0.7, 0.7))
		_btn(quest_list, "Çözdüm!", func():
			if main.quest.try_solve(adv_method, adv_shift):
				toast("Şifre çözüldü! Eski harita açıldı. +60 XP")
				main.play_chime()
			else:
				toast("Metin anlamlı değil, tekrar dene.")
			open_quests())
	if step >= 1:
		_label(quest_list, "Çözülen ipucu: " + a["plain"], 17, Color(0.6, 1, 0.6))
		var om := OldMap.new()
		om.adv = a
		quest_list.add_child(om)
	if step == 1:
		_label(quest_list, "Haritadaki X'e git (karargâh güneybatıda, minimapte kare). Yaklaşınca sonraki adım açılır.", 16)
	elif step == 2:
		_label(quest_list, "Yeri buldun. Ne yapacaksın?", 18, Color(1, 0.85, 0.4))
		_btn(quest_list, "Profesöre bildir (+150 XP, normal ödül, süre yok)", func():
			main.quest.choose("report")
			open_quests())
		_btn(quest_list, "Gizli tut (×1.6 Akçe, %d sn içinde kazmazsan rakip kapar)" % int(QuestEngine.SECRET_TIME), func():
			main.quest.choose("secret")
			open_quests())
	elif step == 3:
		var tx := "Hedefi dedektörle bul ve kaz."
		if a["choice"] == "secret":
			tx += "  Kalan süre: %d sn" % int(a["timer"])
		_label(quest_list, tx, 17, Color(1, 0.7, 0.5))


func _company_tab() -> void:
	var cc := Company.c()
	var res := func(r: String):
		toast("Tamam." if r == "OK" else r)
		open_hq()
	_label(hq_list, "Gün %d · Şirket değeri %d Akçe · Kadro %d/%d" % [cc["day"], Company.company_value(), Company.total_staff(),
		Company.MAX_STAFF + GameState.hq_level * 2], 18, Color(1, 0.85, 0.4))
	_label(hq_list, "Personel (maaşlar her oyun gününde ödenir; ödenemezse biri ayrılır)", 18, Color(0.7, 0.9, 1))
	for k in Company.STAFF:
		var st: Dictionary = Company.STAFF[k]
		var h := HBoxContainer.new()
		hq_list.add_child(h)
		_label(h, "%s: %d (görevde %d) · maaş %d/gün · %s" % [st["name"], Company.staff(k), Company.busy(k), st["salary"], st["desc"]], 16)
		var kk: String = k
		_btn(h, "İşe al (%d)" % st["hire"], func(): res.call(Company.hire(kk)), Vector2(150, 46))
		_btn(h, "Çıkar", func(): res.call(Company.fire(kk)), Vector2(90, 46))
	_label(hq_list, "Araştırma Laboratuvarı (Merkez Sv2 + mühendis)", 18, Color(0.7, 0.9, 1))
	if cc["rnd"] != "":
		var r: Dictionary = Company.RND[cc["rnd"]]
		_label(hq_list, "Süren proje: %s — %d/%d puan" % [r["name"], cc["rnd_pts"], r["pts"]], 16, Color(0.6, 1, 0.6))
	for id in Company.RND:
		var r: Dictionary = Company.RND[id]
		var h := HBoxContainer.new()
		hq_list.add_child(h)
		_label(h, "%s · %s · %d Akçe, %d puan%s" % [r["name"], r["desc"], r["cost"], r["pts"], " ✔" if Company.has_rnd(id) else ""], 16)
		var rid: String = id
		var b := _btn(h, "Başlat", func(): res.call(Company.start_rnd(rid)), Vector2(110, 46))
		b.disabled = Company.has_rnd(id) or cc["rnd"] != ""
	_label(hq_list, "Filo: %s (bakım %d Akçe/gün/araç)" % [", ".join(Company.fleet()) if not Company.fleet().is_empty() else "yok", Company.FLEET_UPKEEP], 16)
	_label(hq_list, "Uluslararası görevler (kurgusal bölgeler)", 18, Color(0.7, 0.9, 1))
	for m in cc["missions"]:
		_label(hq_list, "Yolda: %s — %d gün kaldı" % [m["name"], m["left"]], 16, Color(0.6, 1, 0.6))
	for i in Company.MISSIONS.size():
		var ms: Dictionary = Company.MISSIONS[i]
		var need := PackedStringArray()
		for k in ms["need"]:
			need.append("%d %s" % [ms["need"][k], Company.STAFF[k]["name"]])
		var h := HBoxContainer.new()
		hq_list.add_child(h)
		_label(h, "%s · %d gün · %s · masraf %d · ödül %d–%d + eser" % [ms["name"], ms["days"], ", ".join(need), ms["cost"], ms["reward"][0], ms["reward"][1]], 15)
		var mi := i
		_btn(h, "Gönder", func(): res.call(Company.start_mission(mi)), Vector2(110, 46))
	_label(hq_list, "Rakip şirketler sıralaması", 18, Color(0.7, 0.9, 1))
	var rank := 1
	for row in Company.ranking():
		_label(hq_list, "%d. %s — %d Akçe" % [rank, row[0], row[1]], 16, Color(1, 0.85, 0.4) if row[0] == "Senin şirketin" else Color.WHITE)
		rank += 1
	_label(hq_list, "Gelir-gider defteri", 18, Color(0.7, 0.9, 1))
	var led: Array = cc["ledger"]
	for i in range(led.size() - 1, -1, -1):
		var e: Array = led[i]
		_label(hq_list, "Gün %d · %s · %s%d" % [e[0], e[1], "+" if int(e[2]) >= 0 else "", e[2]], 15, Color(0.6, 1, 0.6) if int(e[2]) >= 0 else Color(1, 0.6, 0.5))
