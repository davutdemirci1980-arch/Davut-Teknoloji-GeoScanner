# GOLD HUNTER 3D — Faz 3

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
| Performans | Bölgesel ağaç LOD + görünürlük aralığı kırpma, occlusion culling (mağara/yeraltı), parçacık havuzu, dinamik çözünürlük, 30/60 FPS, Düşük/Orta/Yüksek/Ultra | `world.gd`, `atmosphere.gd`, `settings_panel.gd` |

Kayıt `user://gold_hunter_save.json` içinde tutulur (sürüm 3); Faz 1 ve Faz 2 kayıtları otomatik taşınır (eski kayıtlarda hazine yerleri değişmez).

## Çalıştırma / test
```bash
godot --path gold-hunter-3d                                              # menüden oyna
godot --headless --path gold-hunter-3d res://scenes/main.tscn -- --autotest   # 128 özellik testi
xvfb-run godot --path gold-hunter-3d res://scenes/main.tscn -- --shots3=/tmp/shots   # Faz 3 ekran görüntüleri
```
APK: `tools/build_apk.sh` (Android SDK + JDK 17) veya GitHub Actions `Gold Hunter 3D APK` iş akışı.
