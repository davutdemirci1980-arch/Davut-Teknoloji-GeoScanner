# GOLD HUNTER 3D — Faz 4

Godot 4.3 (GDScript, GL Compatibility) ile yapılmış, **tamamen kurgusal** bir define avcılığı simülasyonu.
Harici varlık yok: arazi, modeller, dokular, müzik ve sesler kodla üretilir; oyun tamamen çevrimdışı çalışır.

## Sistemler
| Alan | İçerik | Dosya |
|---|---|---|
| Açık dünya | Normal haritalı/detay dokulu arazi, akarsu (akan su gölgelendiricisi + köprü), mağara (kristaller), kayalık sırtı, harabe, kuyu, kulübe + araba + taş çit, rüzgârla sallanan ağaç/çalı/ot | `world.gd` |
| Atmosfer | 16 dakikalık gece-gündüz döngüsü, açık/rüzgârlı/sisli/yağmurlu hava, yağmur parçacıkları, rüzgâr/yağmur/akarsu/cırcır sesleri, gece otomatik el feneri | `atmosphere.gd`, `sfx.gd` |
| Dedektör | Salınım animasyonlu cihaz, VDI'ye göre ton, güce göre bip hızı + titreşim, demir/alüminyum/bakır/gümüş/altın ayrımı, mineral kaynaklı sahte sinyal, 3 cihaz (GH-1, GH-2 Pro, DeepMax 3) | `main.gd`, `game_state.gd` |
| Gradyometre | 9×9 / 11×11 / 13×13, zigzag veya paralel otomatik yürüyüş, canlı ızgara, hacim modeli, küme analizi (metal / boşluk / tünel / oda) | `gradiometer.gd` |
| Analiz ekranı | 2D renkli grid + derinlik kesitleri, 3D yüzey, hacimsel voksel, döndürme, yakınlaştırma (düğme/tekerlek/kıstırma), dikey kesit | `analysis_view.gd` |
| Kazı | Kürek ve kazma animasyonları, toprak → taşlı katman → ana kaya, katman renkli çukurlar, yeraltı kompleksine çöküş | `player.gd`, `world.gd` |
| Yeraltı | Giriş odası, tünel, meşaleli salon, sembol bulmacası, kayan gizli kapı, gizli oda | `underground.gd` |
| Ekonomi/kariyer | Satış merkezi (seviye bonusu), mağaza, XP/seviye, günlük + özel görevler, enerji, ekipman dayanıklılığı ve onarım, koleksiyon albümü | `game_state.gd`, `ui.gd` |
| Arayüz | Sinematik ana menü + müzik, mini harita, pusula, Türkçe HUD, iyileştirilmiş dokunmatik kontrol (koşma, hassasiyet) | `menu.gd`, `ui.gd`, `minimap.gd`, `compass.gd` |
| **Faz 3 – Dünya** | Göl (doğal çukurdan), çöl (kum + kaktüs), terk edilmiş köy, antik tapınak; her yeni oyunda farklı hazine yerleri (tohum); 24 antik eser + efsanevi hazine; keşif sisi ve 4×4 bölge ödülleri | `world.gd`, `minimap.gd` |
| **Faz 3 – Cihazlar** | VLF (GH serisi) + PulseMax PI, hassasiyet, demir eleme filtresi, kalibrasyon (zamanla bozulur, VDI kayar), batarya, cihaza özel animasyonlu ekranlar, sanal yer radarı (GPR kesiti) + 3 eksen gradyometre, analizde 4D (derinlik-zaman) oynatma. Tüm veriler dünyadaki hedeflerden hesaplanır | `device_screen.gd`, `main.gd` |
| **Faz 3 – Karakterler** | Tüccar Selim (ipucu/efsanevi harita, batarya), Profesör Ayla (6 bölümlük hikâye + dinamik yan görev), kişilikleri farklı 3 rakip: gerçek hedeflere yürür, arar, kazar ve çıkarır | `npcs.gd` |
| **Faz 3 – Araç/Ekipman** | ATV, drone (60 sn, sisi açar), çadır (uyku), jeneratör/şarj, meşale, gece görüşü, analiz bilgisayarı, 3 seviyeli Kâşif Merkezi | `vehicles.gd` |
| **Faz 3 – Hazine** | 192 kurgusal eser (6 uygarlık × 8 tür × 4 malzeme), Normal/Nadir/Epik/Efsanevi, 3D PBR inceleme, sinematik keşif, müze (sergi + satış bonusu), NPC'li açık artırma, set ödülleri | `catalog.gd`, `item_viewer.gd` |
| **Faz 3 – Kariyer** | 100 seviye, 5 dallı yetenek ağacı, 15 başarım + unvan | `game_state.gd` |
| **Faz 3 – Yeraltı** | Kazmayla açılan çökmüş geçit, su basmış oda (yavaşlatır) + sandık, yankı (reverb) | `underground.gd` |
| **Faz 3 – Grafik** | Fırtına + yıldırım/gök gürültüsü, otomatik grafik kalitesi düşürme | `atmosphere.gd` |
| **Faz 3 – Çok oyunculu altyapı** | YALNIZCA sunucu tarafı doğrulama mantığı (parti/davet kodu, ortak kazı, sahiplenme, paylaşım, takas, hile önleme). Ağ katmanı ve sunucu YOK; oyunda çok oyunculu mod sunulmaz | `coop_server.gd` |
| **Faz 4 – Analiz Laboratuvarı** | Tam ekran 4D voksel lab: 2D Grid, 3D Surface, IsoSurface, Volume, HeightField; Rank (medyan) ve Fourier (alçak/yüksek geçiren) filtreler; Klasik/Rainbow/Rainbow2; X/Y/Z kesit, eşik, şeffaflık; anomali ayırma (metal/tünel/oda/boşluk/mineral) ve derinlik/genişlik/hacim; CSV dışa aktarma; tarama kaydetme ve karşılaştırma | `lab_panel.gd`, `lab_view.gd`, `lab_data.gd` |
| **Faz 4 – Macera motoru** | Gerçek hedeflere dayanan prosedürel zincirler: şifreli mektup (Kaydırma/Ayna/Sayı), eski parşömen harita, karar (bildir / gizli tut + süre), kazı; tekrar yok | `quest_engine.gd`, `old_map.gd` |
| **Faz 4 – Kazı fiziği** | Hacim korunumlu kazı yığınları, çölde kum / akarsu yakınında çakıl, konuma bağlı yeraltı suyu (su yüzeyi, çamur, yavaşlama), Hidrolik Kırıcı, Mini Ekskavatör, çukur hacmi | `world.gd`, `main.gd` |
| **Faz 4 – Restorasyon** | Fırçalama, basılı tutmalı pas giderme (aşırısı patinaya zarar), kırık parça hizalama, 360° inceleme, uzman raporu ve değerleme, müzede sergileme | `restoration.gd`, `restore_panel.gd` |
| **Faz 4 – Drone** | Canlı kamera + termal / multispektral (bitki indeksi) / topografya görüntüsü (dünya verisinden), ilgi noktası işaretleme, otomatik eve dönüş, 3 seviyeli Drone Paketi | `drone_sensor.gd`, `drone_hud.gd`, `vehicles.gd` |
| **Faz 4 – Şirket** | Personel ve etkileri, maaş/filo gideri, Ar-Ge laboratuvarı, kurgusal uluslararası görevler, rakip şirket sıralaması, gelir-gider defteri | `company.gd` |
| **Faz 4 – Kamera** | Fotoğraf modu (arayüz gizli, yörünge kamera, filtreler, vinyet, PNG kaydı), 1./3. şahıs seçimi | `photo_mode.gd`, `player.gd` |
| **Faz 4 – Ses** | Yüzeye bağlı ayak sesleri, rakip kazılarının 3D sesi, dinamik müzik katmanları, cihazın metin okuma motoruyla isteğe bağlı Türkçe anlatım | `audio_director.gd`, `sfx.gd` |
| **Faz 4 – Öğrenme** | 8 adımlı öğretici (gerçek eylemlerle ilerler), uyarlanır yardım (boş kazı / uzun süre bulgu yok), duruma göre öneriler | `tutorial.gd` |
| Performans | Bölgesel ağaç LOD + görünürlük aralığı kırpma, occlusion culling (mağara/yeraltı), parçacık havuzu, dinamik çözünürlük, 30/60 FPS, Düşük/Orta/Yüksek/Ultra | `world.gd`, `atmosphere.gd`, `settings_panel.gd` |

Kayıt `user://gold_hunter_save.json` içinde tutulur (sürüm 3); Faz 1–3 kayıtları otomatik taşınır, Faz 4 alanları eksikse varsayılanla başlar.

**Faz 4'te olmayanlar (dürüst not):** video kaydı (Godot'un film yazıcısı oyun içinde/Android'de çalışmaz), alan derinliği (GL Compatibility desteklemez), kırıcı ve ekskavatör için ayrı 3D model (kazma/kürek animasyonu kullanılır), yeni yeraltı şehirleri/mekanizmaları, sıcaklığa göre kalite (Android sıcaklık API'si Godot'ta yok; FPS'e göre otomatik kalite var).

### Faz 5 (v0.5.0)

| Sistem | Ne yapar | Dosya |
|---|---|---|
| Su altı | Deniz bölgesi, dalış, oksijen, tekne, ROV, batıklar, deniz tabanı haritası | `sea.gd`, `sea_hud.gd`, `seabed_map.gd` |
| Yaşayan dünya | Mevsimler, kar, kum fırtınası, su birikintisi, deprem, yarıklar | `living_world.gd` |
| Tarama merkezi / holografik oda | 6 sensör füzyonu, geçmiş karşılaştırma, 3B holografik analiz | `scan_center.gd`, `holo_room.gd` |
| Hazine anları | Sinematik kamera, sandık yükselir, fiziksel altın/mücevher, uygarlık müziği | `treasure_moment.gd` |
| Ekonomi | Piyasa endeksleri, ticaret merkezleri, yatırımlar, kendi dedektör modelin, grafikler | `economy.gd`, `line_chart.gd` |
| YZ karakterler | İlişki/itibar, itibar görevleri, dinamik diyalog, rutinler, tüccar kararları, davranış ağacı | `ai_social.gd`, `npcs.gd` |
| İş makineleri | Ekskavatör, paletli, vinç, kamyon (fiziksel yük), mobil lab; yakıt, bakım, parça | `machines.gd` |
| Kayıp uygarlıklar | 6 uygarlık: yeraltı sarayı, piramit, altın tapınak, dağ şehri, çok katlı kompleks, rasathane; şifreli tablet, halka mekanizması, kasa, bağlı hikâye, uygarlığa özgü müzik ve mühür | `civilizations.gd` |
| Kontroller / tanı | Gamepad, jiroskop, düzen editörü, 120 FPS, tanı paneli | `controls.gd`, `diag_panel.gd` |

**Faz 5'te eksik kalanlar (dürüst not):** fiziksel cihaz testi yapılamadı (bağlı telefon yok); gerçek PBR/ekran-uzayı yansıma, GPU parçacık ve bölgesel akış (GL Compatibility/mobil sınırları nedeniyle mevcut LOD + CPU parçacık havuzu kullanılıyor); su altında uzak karanın oluşturduğu açık renkli bant düzeltilmedi.

## Çalıştırma / test
```bash
godot --path gold-hunter-3d                                              # menüden oyna
godot --headless --path gold-hunter-3d res://scenes/main.tscn -- --autotest   # 231 özellik testi
xvfb-run godot --path gold-hunter-3d res://scenes/main.tscn -- --shots3=/tmp/shots   # Faz 3 ekran görüntüleri
xvfb-run godot --path gold-hunter-3d res://scenes/main.tscn -- --shots4=/tmp/shots   # Faz 4 ekran görüntüleri
```
APK: `tools/build_apk.sh` (Android SDK + JDK 17) veya GitHub Actions `Gold Hunter 3D APK` iş akışı.
