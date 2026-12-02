# GOLD HUNTER 3D — Faz 2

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
| Performans | Bölgesel ağaç LOD + görünürlük aralığı kırpma, occlusion culling (mağara/yeraltı), parçacık havuzu, dinamik çözünürlük, 30/60 FPS, Düşük/Orta/Yüksek/Ultra | `world.gd`, `atmosphere.gd`, `settings_panel.gd` |

Kayıt `user://gold_hunter_save.json` içinde tutulur (sürüm 2); Faz 1 kayıtları otomatik taşınır.

## Çalıştırma / test
```bash
godot --path gold-hunter-3d                                              # menüden oyna
godot --headless --path gold-hunter-3d res://scenes/main.tscn -- --autotest   # 57 özellik testi
```
APK: `tools/build_apk.sh` (Android SDK + JDK 17) veya GitHub Actions `Gold Hunter 3D APK` iş akışı.
