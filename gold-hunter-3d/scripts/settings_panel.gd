class_name SettingsPanel
extends VBoxContainer
## Ayarlar: grafik kalitesi (Düşük/Orta/Yüksek/Ultra), FPS (30/60), dinamik çözünürlük,
## bakış hassasiyeti, ses düzeyi. Değişiklikler anında uygulanır ve kaydedilir.

signal changed

var _btns := {}


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	_row("Grafik kalitesi", "quality", [[0, "Düşük"], [1, "Orta"], [2, "Yüksek"], [3, "Ultra"]])
	_row("Kare hızı (FPS) — 120, ekran destekliyorsa", "fps", [[30, "30 FPS"], [60, "60 FPS"], [120, "120 FPS"]])
	_row("Dinamik çözünürlük", "dynres", [[true, "Açık"], [false, "Kapalı"]])
	_row("Otomatik grafik optimizasyonu", "autoq", [[true, "Açık"], [false, "Kapalı"]])
	_slider("Bakış hassasiyeti", "sens", 0.3, 2.5)
	_slider("Ses düzeyi", "volume", 0.0, 1.0)
	_row("Dinamik müzik", "music", [[true, "Açık"], [false, "Kapalı"]])
	_row("Türkçe sesli anlatım (cihazın metin okuma sesi)", "narration", [[true, "Açık"], [false, "Kapalı"]])
	_row("Öğretici, uyarlanır yardım ve öneriler", "tutorial", [[true, "Açık"], [false, "Kapalı"]])
	_row("Solak düzen (joystick sağda, düğmeler solda)", "left_hand", [[false, "Kapalı"], [true, "Açık"]])
	_slider("Joystick boyutu", "joy_size", 0.7, 1.5)
	_row("Jiroskopla bakış (cihazı çevirerek)", "gyro", [[false, "Kapalı"], [true, "Açık"]])
	_slider("Jiroskop hassasiyeti", "gyro_sens", 0.3, 2.5)
	var l := Label.new()
	l.text = "Oyun kumandası (Bluetooth/USB): sol çubuk yürü · sağ çubuk bak · A zıpla · X kaz · Y etkileşim · B çömel · LB oto-koş · RB dedektör · Back görünüm · Start ayarlar"
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.custom_minimum_size = Vector2(420, 0)
	add_child(l)
	_refresh()


func _row(title: String, key: String, opts: Array) -> void:
	var l := Label.new()
	l.text = title
	add_child(l)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	add_child(h)
	_btns[key] = []
	for o in opts:
		var b := Button.new()
		b.text = o[1]
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(120, 50)
		b.focus_mode = Control.FOCUS_NONE
		var val = o[0]
		b.pressed.connect(func():
			GameState.settings[key] = val
			GameState.save_settings()
			_refresh()
			changed.emit())
		h.add_child(b)
		_btns[key].append([b, val])


func _slider(title: String, key: String, mn: float, mx: float) -> void:
	var l := Label.new()
	l.text = title
	add_child(l)
	var s := HSlider.new()
	s.min_value = mn
	s.max_value = mx
	s.step = 0.05
	s.value = GameState.settings[key]
	s.custom_minimum_size = Vector2(420, 40)
	s.value_changed.connect(func(v):
		GameState.settings[key] = v
		GameState.save_settings()
		changed.emit())
	add_child(s)


func _refresh() -> void:
	for key in _btns.keys():
		for pair in _btns[key]:
			pair[0].button_pressed = GameState.settings[key] == pair[1]
