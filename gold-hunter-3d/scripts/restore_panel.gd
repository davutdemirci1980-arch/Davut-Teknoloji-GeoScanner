class_name RestorePanel
extends PanelContainer
## Restorasyon atölyesi: fırçalama (sürükle), pas giderme (basılı tut), parça birleştirme (açı ayarı),
## 360° inceleme ve uzman raporu.

var ui
var item: Dictionary = {}
var idx := -1
var viewer: ItemViewer
var info: Label
var tools: VBoxContainer
var dust: CPUParticles2D
var stage := "brush"
var chem_held := false
var frag_angle := 0.0


func _ready() -> void:
	get_viewport().size_changed.connect(func(): if visible: size = get_viewport_rect().size)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.06, 0.05, 0.98)
	add_theme_stylebox_override("panel", sb)
	visible = false
	var h := HBoxContainer.new()
	add_child(h)
	viewer = ItemViewer.new()
	viewer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	viewer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	viewer.brushed.connect(_on_brush)
	h.add_child(viewer)
	dust = CPUParticles2D.new()
	dust.emitting = false
	dust.one_shot = false
	dust.amount = 24
	dust.lifetime = 0.7
	dust.direction = Vector2(0, -1)
	dust.spread = 70
	dust.initial_velocity_min = 40
	dust.initial_velocity_max = 110
	dust.gravity = Vector2(0, 180)
	dust.scale_amount_min = 2
	dust.scale_amount_max = 5
	dust.color = Restoration.DIRT_COL.lightened(0.3)
	viewer.add_child(dust)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(420, 0)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	h.add_child(sc)
	tools = VBoxContainer.new()
	tools.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tools.add_theme_constant_override("separation", 8)
	sc.add_child(tools)


func open(i: int) -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	idx = i
	item = GameState.inventory[i]
	viewer.show_item(item)
	Restoration.apply_look(viewer.model, item)
	stage = "brush"
	visible = true
	_fill()


func _lbl(t: String, sz := 17, c := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", c)
	tools.add_child(l)
	return l


func _btn(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(0, 52)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	tools.add_child(b)
	return b


func _fill() -> void:
	for c in tools.get_children():
		c.queue_free()
	var c: Dictionary = item["cond"]
	_lbl("Restorasyon Atölyesi", 22, Color(1, 0.85, 0.35))
	_lbl(item["name"], 17)
	var stages := [["brush", "1 Fırçalama"], ["rust", "2 Pas Giderme"], ["frag", "3 Birleştirme"], ["report", "4 Uzman Raporu"]]
	var hb := HFlowContainer.new()
	tools.add_child(hb)
	for st in stages:
		var b := Button.new()
		b.text = st[1]
		b.toggle_mode = true
		b.button_pressed = stage == st[0]
		b.custom_minimum_size = Vector2(0, 46)
		b.focus_mode = Control.FOCUS_NONE
		var sv: String = st[0]
		b.pressed.connect(func():
			stage = sv
			viewer.brush_mode = sv == "brush"
			_fill())
		hb.add_child(b)
	viewer.brush_mode = stage == "brush"
	info = _lbl("", 16, Color(0.8, 1, 0.8))
	match stage:
		"brush":
			_lbl("Eşyanın üzerinde parmağını sürükleyerek toprağı fırçala. Döndürmek için aşağıdaki 360° düğmesine bas.", 15, Color(0.85, 0.85, 0.85))
			_btn("360° Döndür / Fırçala geçişi", func():
				viewer.brush_mode = not viewer.brush_mode
				info.text = "Mod: %s" % ("Fırça" if viewer.brush_mode else "360° döndürme"))
		"rust":
			if float(c["rust0"]) <= 0.0:
				_lbl("Bu eşya altın/mücevher: pas tutmaz. Kimyasal uygularsan yalnızca patinaya zarar verir.", 15, Color(1, 0.8, 0.5))
			else:
				_lbl("Kimyasalı basılı tutarak uygula. Pas bitince bırak: fazlası patinayı bozar!", 15, Color(0.85, 0.85, 0.85))
			var b := Button.new()
			b.text = "Kimyasal uygula (basılı tut)"
			b.custom_minimum_size = Vector2(0, 64)
			b.focus_mode = Control.FOCUS_NONE
			b.button_down.connect(func(): chem_held = true)
			b.button_up.connect(func(): chem_held = false)
			tools.add_child(b)
		"frag":
			var nf := int(c["frags"])
			if nf == 0:
				_lbl("Eşya tek parça bulundu; birleştirme gerekmiyor.", 15)
			else:
				var next := -1
				for i in nf:
					if not c["placed"].has(i):
						next = i
						break
				if next < 0:
					_lbl("Tüm parçalar yerine oturdu.", 16, Color(0.6, 1, 0.6))
				else:
					_lbl("Parça %d/%d: açıyı kırık yüzeyle hizala (±%d°)." % [next + 1, nf, int(Restoration.SNAP_DEG)], 15)
					var s := HSlider.new()
					s.min_value = -180
					s.max_value = 180
					s.step = 1
					s.value = frag_angle
					s.custom_minimum_size = Vector2(380, 40)
					var al := _lbl("", 15)
					var diff := func(): return float(c["angles"][next]) - frag_angle
					var upd := func():
						var d: float = diff.call()
						al.text = "Açı %d° · kırık yüzey uyumu: %s" % [int(frag_angle), "TAM" if absf(d) <= Restoration.SNAP_DEG else ("yakın" if absf(d) < 25 else "uyumsuz")]
						var meshes := viewer.model.get_children().filter(func(k): return k is MeshInstance3D)
						var piece: MeshInstance3D = meshes[meshes.size() - 1 - next]
						var h: Array = piece.get_meta("home")
						piece.rotation = h[1] + Vector3(0, deg_to_rad(d), 0.4 * clampf(absf(d) / 60.0, 0.0, 1.0))
					s.value_changed.connect(func(v):
						frag_angle = v
						upd.call())
					tools.add_child(s)
					upd.call()
					_btn("Parçayı yerleştir", func():
						if Restoration.try_place(item, next, frag_angle):
							ui.main.play_chime()
							Restoration.apply_look(viewer.model, item)
							frag_angle = 0.0
							_fill()
						else:
							info.text = "Parça oturmadı: açı uyumsuz.")
		"report":
			_lbl(Restoration.report(item), 16, Color(0.95, 0.9, 0.75))
			_btn("Restorasyonu tamamla ve değerle", func():
				var v := Restoration.finalize(item)
				GameState.add_xp(40)
				GameState.save_game()
				ui.toast("Restorasyon tamamlandı: yeni değer %d Akçe" % v)
				_fill())
	if item.get("restored", false):
		_lbl("Restore edildi.", 16, Color(0.6, 1, 0.6))
		var d := _btn("Müzede sergile (karargâh gerekir)", func():
			if GameState.donate(idx):
				ui.toast("Eser müzede sergileniyor.")
				close())
		d.disabled = GameState.hq_level < 1
	_btn("Kapat", func(): close())
	_status()


func _status() -> void:
	if info == null:
		return
	var c: Dictionary = item["cond"]
	info.text = "Kir %%%d · Pas %%%d · Kalite %d/100" % [int(float(c["dirt"]) * 100), int(float(c["rust"]) * 100), int(Restoration.quality(item) * 100)]


func _on_brush(amount: float, pos: Vector2) -> void:
	if item.is_empty() or item.get("restored", false):
		return
	Restoration.brush(item, amount * 0.0015)
	Restoration.apply_look(viewer.model, item)
	dust.position = pos
	dust.emitting = float(item["cond"]["dirt"]) > 0.0
	_status()


func _process(delta: float) -> void:
	if not visible:
		return
	if chem_held and not item.get("restored", false):
		Restoration.chemical(item, delta)
		Restoration.apply_look(viewer.model, item)
		_status()
	if dust.emitting and not viewer.dragging:
		dust.emitting = false


func close() -> void:
	visible = false
	chem_held = false
	GameState.save_game()
	ui.open_inventory()
