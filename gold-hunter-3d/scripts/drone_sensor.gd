class_name DroneSensor
extends RefCounted
## Drone algılayıcıları (kurgusal). Görüntüler oyun dünyasının gerçek verilerinden üretilir:
##  thermal  : gömülü boşluklar ve tüneller üstündeki toprak farklı ısınır/soğur (gün saatine bağlı),
##             su soğuk, kazılmış gevşek toprak ve canlılar (NPC/oyuncu) sıcak.
##  multi    : bitki indeksi (NDVI benzeri) — gömülü duvar/boşluk üstünde "bitki izi" (crop mark),
##             metal/mineral hedeflerin çok sığ olanları zayıf iz bırakır; çöl çıplak toprak.
##  topo     : mikro rölyef — taban yüksekliğinden yerel ortalama çıkarılır, kontur çizgileri.

const RES := 72
const AREA := 48.0     # görüntülenen kare alan (m)


static func sample(w: World, mode: String, x: float, z: float, hour: float, warm: Array) -> float:
	match mode:
		"thermal":
			var day := clampf(sin((hour - 6.0) / 12.0 * PI), -0.3, 1.0)     # gündüz pozitif
			var t := 0.5 + day * 0.15
			var v := w.volume_value(Vector3(x, w.height_at(x, z) - 0.6, z))
			if v < -0.15:
				t += v * 0.45 * (1.0 if day > 0.0 else -1.0)   # boşluk üstü toprak yalıtılmış: gündüz daha serin, gece daha ılık görünür
			if World.river_dist(x, z) < 3.5 or (w.lake_r > 0.0 and Vector2(x, z).distance_to(w.lake_center) < w.lake_r):
				t = 0.15
			var dug := w.base_height_at(x, z) - w.height_at(x, z)
			if absf(dug) > 0.05:
				t += 0.12 * day
			for p in warm:
				var d: float = Vector2(x - p.x, z - p.y).length()
				if d < 1.6:
					t = maxf(t, 0.95 - d * 0.1)
			return clampf(t, 0.0, 1.0)
		"multi":
			if Vector2(x, z).distance_to(World.DESERT) < World.DESERT_R:
				return 0.12
			if World.river_dist(x, z) < 3.5:
				return 0.0
			var ndvi := 0.62 + 0.08 * sin(x * 0.7) * cos(z * 0.6)
			# kök bölgesi (0.4–1.6 m): altında boşluk/yapı varsa kök derinliği sınırlı → stres
			var gy := w.height_at(x, z)
			var v := 0.0
			for dd in [0.4, 0.8, 1.2, 1.6]:
				var vv := w.volume_value(Vector3(x, gy - dd, z))
				if absf(vv) > absf(v):
					v = vv
			if v < -0.1:
				ndvi -= minf(0.4, -v * 0.8)
			elif v > 0.2:
				ndvi -= v * 0.12
			if w.base_height_at(x, z) - w.height_at(x, z) > 0.05:
				ndvi = 0.15
			return clampf(ndvi, 0.0, 1.0)
		"topo":
			var h := w.height_at(x, z)
			var avg := (w.height_at(x + 3, z) + w.height_at(x - 3, z) + w.height_at(x, z + 3) + w.height_at(x, z - 3)) * 0.25
			return clampf(0.5 + (h - avg) * 1.5, 0.0, 1.0)
	return 0.0


static func color(mode: String, v: float, h: float) -> Color:
	match mode:
		"thermal":
			return LabData.palette("rainbow2", v * 2.0 - 1.0)
		"multi":
			return Color(0.55, 0.35, 0.2).lerp(Color(0.1, 0.85, 0.2), v) if v > 0.05 else Color(0.1, 0.2, 0.5)
		"topo":
			var c := Color(0.25, 0.22, 0.2).lerp(Color(0.95, 0.9, 0.8), v)
			if fmod(absf(h), 1.0) < 0.08:
				c = c.darkened(0.45)    # 1 m kontur
			return c
	return Color.BLACK


## Görüntü + ilgi noktası adayları (yerel aykırı değerler)
static func render(w: World, mode: String, center: Vector2, hour: float, warm: Array) -> Dictionary:
	var img := Image.create(RES, RES, false, Image.FORMAT_RGB8)
	var vals := PackedFloat32Array()
	vals.resize(RES * RES)
	var sum := 0.0
	for j in RES:
		for i in RES:
			var x := center.x + (i / float(RES - 1) - 0.5) * AREA
			var z := center.y + (j / float(RES - 1) - 0.5) * AREA
			var v := sample(w, mode, x, z, hour, warm)
			vals[j * RES + i] = v
			sum += v
			img.set_pixel(i, j, color(mode, v, w.height_at(x, z)))
	var mean := sum / (RES * RES)
	var pois := []
	if mode != "topo":
		var thr := 0.14
		for j in range(2, RES - 2, 3):
			for i in range(2, RES - 2, 3):
				var v := vals[j * RES + i]
				if absf(v - mean) < thr or v < 0.05:
					continue
				var p := Vector2(center.x + (i / float(RES - 1) - 0.5) * AREA, center.y + (j / float(RES - 1) - 0.5) * AREA)
				if World.river_dist(p.x, p.y) < 4.0:
					continue
				var dup := false
				for q in pois:
					if q.distance_to(p) < 6.0:
						dup = true
				if not dup and pois.size() < 6:
					pois.append(p)
	return {"img": img, "pois": pois, "mean": mean}
