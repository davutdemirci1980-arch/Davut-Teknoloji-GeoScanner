# GOLD HUNTER 3D (Aşama 1 — Orman Haritası)

Godot 4.3 (GDScript, GL Compatibility) ile yapılmış, **tamamen kurgusal** bir define avcılığı simülasyonu.
Harici varlık yok: arazi, modeller, dokular ve sesler kodla üretilir; oyun tamamen çevrimdışı çalışır.

## Çalışan mekanikler
- Prosedürel orman: tepeli arazi, 170 çam ağacı, çalılar, kayalar, terk edilmiş taş yapı ve kuyu
- Birinci şahıs kamera, sol yarıda yüzen joystick, sağ yarıda sürükleyerek bakış (klavye: WASD + ok tuşları + boşluk)
- Elde metal dedektörü: sinyal gücüne göre artan bip hızı/sesi, VDI değerine göre ton, titreşim, LED
- 2D renkli tarama (gerçek hedef konumlarından) ve 3D voksel analiz ekranı (döndürülebilir)
- Dinamik kazı: arazi ağı ve çarpışma şekli gerçek zamanlı değişir, çukurlar kaydedilir
- 51 gömülü hedef (çivi, teneke, sikke, yüzük, külçe, hazine sandığı) + yapının altında yeraltı odası
- Yeraltı: giriş odası, tünel, meşaleli hazine salonu, açılabilen 3 sandık
- Envanter, satış, mağaza ve 3 kademeli ekipman geliştirme (dedektör, kürek, tarama)
- Türkçe arayüz, her 20 sn'de ve önemli olaylarda otomatik kayıt (`user://gold_hunter_save.json`)

## Çalıştırma / test
```bash
godot --path gold-hunter-3d                 # oyna
godot --headless --path gold-hunter-3d -- --autotest   # otomatik oynanış testi
```
APK: `tools/build_apk.sh` (Android SDK + JDK 17 gerekir) veya GitHub Actions `Gold Hunter 3D APK` iş akışı.
