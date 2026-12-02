class_name LabPanel
extends PanelContainer
## Tam ekran 4D voksel analiz laboratuvarı (oyundan ayrı ekran).

var main
var view: LabView
var side: VBoxContainer
var info: Label
var status: Label
var cmp_idx := -1
var _anim := false
var _anim_t := 0.0


func _ready() -> void:
	get_viewport().size_changed.connect(func(): if visible: size = get_viewport_rect().size)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.03, 0.05, 0.98)
	add_theme_stylebox_override("panel", sb)
	visible = false
	var h := HBoxContainer.new()
	add_child(h)
	view = LabView.new()
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	h.add_child(view)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(430, 0)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	h.add_child(sc)
	side = VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 6)
	sc.add_child(side)


func open(scan: Gradiometer) -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	view.custom_minimum_size = Vector2(400, 300)
	view.set_scan(scan)
	if view.mode == "2d":
		view.set_mode("2d")
	visible = true
	_fill()


func _lbl(t: String, sz := 16, c := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", c)
	side.add_child(l)
	return l


func _row(opts: Array, cur: String, cb: Callable) -> void:
	var h := HFlowContainer.new()
	side.add_child(h)
	for o in opts:
		var b := Button.new()
		b.text = o[1]
		b.toggle_mode = true
		b.button_pressed = cur == o[0]
		b.custom_minimum_size = Vector2(0, 46)
		b.focus_mode = Control.FOCUS_NONE
		var val: String = o[0]
		b.pressed.connect(func():
			cb.call(val)
			_fill())
		h.add_child(b)


func _btn(t: String, cb: Callable, parent: Control = null) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(0, 46)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	(parent if parent else side).add_child(b)
	return b


func _slider(t: String, mn: float, mx: float, v: float, cb: Callable) -> void:
	var l := _lbl("%s: %.2f" % [t, v], 15)
	var s := HSlider.new()
	s.min_value = mn
	s.max_value = mx
	s.step = 0.05
	s.value = v
	s.custom_minimum_size = Vector2(380, 38)
	s.value_changed.connect(func(x):
		l.text = "%s: %.2f" % [t, x]
		cb.call(x))
	side.add_child(s)


func _fill() -> void:
	for c in side.get_children():
		c.queue_free()
	var top := HBoxContainer.new()
	side.add_child(top)
	var t := Label.new()
	t.text = "Analiz Laboratuvarı"
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_theme_font_size_override("font_size", 22)
	t.add_theme_color_override("font_color", Color(1, 0.85, 0.35))
	top.add_child(t)
	_btn("Kapat", func(): close(), top)
	_lbl("Görünüm", 15, Color(0.7, 0.9, 1))
	_row([["2d", "2D Grid"], ["surface", "3D Surface"], ["iso", "IsoSurface"], ["volume", "Volume"], ["height", "HeightField"]], view.mode,
		func(v): view.set_mode(v))
	_lbl("Filtre", 15, Color(0.7, 0.9, 1))
	_row([["none", "Ham"], ["rank", "Rank (medyan)"], ["fourier_low", "Fourier alçak"], ["fourier_high", "Fourier yüksek"]], view.filter,
		func(v):
			view.filter = v
			view.process())
	_lbl("Palet", 15, Color(0.7, 0.9, 1))
	_row([["classic", "Klasik"], ["rainbow", "Rainbow"], ["rainbow2", "Rainbow2"]], view.pal, func(v):
		view.pal = v
		view.rebuild())
	_lbl("Kesit ekseni", 15, Color(0.7, 0.9, 1))
	_row([["", "Yok"], ["x", "X"], ["y", "Y"], ["z", "Z (derinlik)"]], view.slice_axis, func(v):
		view.slice_axis = v
		view.slice_pos = 0 if v == "z" else view.scan.size / 2
		if v != "" and view.mode not in ["iso", "volume"]:
			view.set_mode("volume")
		view.rebuild())
	if view.slice_axis != "":
		var sh := HBoxContainer.new()
		side.add_child(sh)
		var mx := Gradiometer.LAYERS - 1 if view.slice_axis == "z" else view.scan.size - 1
		_btn("◀", func():
			view.slice_pos = maxi(0, view.slice_pos - 1)
			view.rebuild()
			_fill(), sh)
		var pl := Label.new()
		pl.text = (" %.2f m derinlik " % ((view.slice_pos + 0.5) * Gradiometer.LAYER_H)) if view.slice_axis == "z" else " kesit %d/%d " % [view.slice_pos + 1, mx + 1]
		sh.add_child(pl)
		_btn("▶", func():
			view.slice_pos = mini(mx, view.slice_pos + 1)
			view.rebuild()
			_fill(), sh)
	if view.mode in ["2d", "surface", "height"]:
		var dh := HBoxContainer.new()
		side.add_child(dh)
		_btn("Derinlik ▲", func():
			view.depth = maxi(0, view.depth - 1)
			view.rebuild()
			_fill(), dh)
		_btn("▼", func():
			view.depth = mini(Gradiometer.LAYERS, view.depth + 1)
			view.rebuild()
			_fill(), dh)
		_btn("4D ▶" if not _anim else "4D ■", func():
			_anim = not _anim
			_fill(), dh)
		var dl := Label.new()
		dl.text = " yüzey" if view.depth == 0 else " %.1f m" % ((view.depth - 0.5) * Gradiometer.LAYER_H)
		dh.add_child(dl)
	_slider("Eşik", 0.15, 0.9, view.threshold, func(x):
		view.threshold = x
		view.process())
	_slider("Şeffaflık (Volume)", 0.1, 1.0, view.opacity, func(x):
		view.opacity = x
		view.rebuild())
	var zr := HBoxContainer.new()
	side.add_child(zr)
	_btn("Yakınlaştır +", func(): view.zoom(0.85), zr)
	_btn("Uzaklaştır −", func(): view.zoom(1.18), zr)
	_btn("Döndür 90°", func():
		view.ang += PI / 2
		view._update_cam(), zr)
	_lbl("Anomaliler (%d) — eşik %.2f" % [view.anoms.size(), view.threshold], 17, Color(1, 0.85, 0.35))
	if view.isolate >= 0:
		_btn("Tüm anomalileri göster", func():
			view.isolate = -1
			view.rebuild()
			_fill())
	for i in mini(view.anoms.size(), 10):
		var a: Dictionary = view.anoms[i]
		var c := Color(1, 0.5, 0.4) if a["kind"] == "metal" else (Color(0.5, 0.7, 1) if a["kind"] == "void" else Color(0.9, 0.8, 0.5))
		_lbl("%d) %s · %.1f m ileri, %.1f m %s\n   derinlik %.1f–%.1f m · genişlik %.1f m · hacim %.2f m³ · tepe %.2f" % [
			i + 1, a["label"], a["fwd"], absf(a["right"]), "sağ" if a["right"] >= 0 else "sol",
			a["depth_top"], a["depth_bottom"], a["width"], a["volume"], a["peak"]], 14, c)
		var idx := i
		_btn("Yalnızca bunu göster", func():
			view.isolate = idx
			if view.mode not in ["iso", "volume"]:
				view.set_mode("iso")
			view.rebuild()
			_fill())
	_lbl("Veri", 17, Color(1, 0.85, 0.35))
	var dr := HBoxContainer.new()
	side.add_child(dr)
	_btn("CSV Dışa Aktar", func(): status.text = export_csv(), dr)
	_btn("Taramayı Kaydet", func():
		status.text = save_scan()
		_fill(), dr)
	status = _lbl("", 14, Color(0.6, 1, 0.6))
	_lbl("Kayıtlı taramalar (%d/8)" % GameState.saved_scans.size(), 15)
	for i in GameState.saved_scans.size():
		var d: Dictionary = GameState.saved_scans[i]
		var h := HBoxContainer.new()
		side.add_child(h)
		var l := Label.new()
		l.text = "%s (%d×%d)" % [d["title"], d["size"], d["size"]]
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		var ii := i
		_btn("Aç", func():
			view.set_scan(LabData.deserialize(GameState.saved_scans[ii]))
			_fill(), h)
		_btn("Karşılaştır", func():
			info.text = LabData.compare(view.scan, LabData.deserialize(GameState.saved_scans[ii])), h)
		_btn("Sil", func():
			GameState.saved_scans.remove_at(ii)
			_fill(), h)
	info = _lbl("", 14, Color(0.85, 0.85, 0.85))


func export_csv() -> String:
	DirAccess.make_dir_recursive_absolute("user://taramalar")
	var path := "user://taramalar/tarama_%s.csv" % Time.get_datetime_string_from_system().replace(":", "-")
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return "CSV yazılamadı."
	f.store_string(LabData.to_csv(view.scan))
	f.close()
	return "CSV kaydedildi: %s" % ProjectSettings.globalize_path(path)


func save_scan() -> String:
	if GameState.saved_scans.size() >= 8:
		return "En fazla 8 tarama kaydedilebilir; önce birini sil."
	GameState.saved_scans.append(LabData.serialize(view.scan, "Tarama %d" % (GameState.saved_scans.size() + 1)))
	GameState.save_game()
	return "Tarama kaydedildi."


func close() -> void:
	visible = false
	_anim = false


func _process(delta: float) -> void:
	if _anim and visible:
		_anim_t += delta
		if _anim_t > 0.6:
			_anim_t = 0.0
			view.depth = 1 + (view.depth % Gradiometer.LAYERS)
			view.rebuild()
