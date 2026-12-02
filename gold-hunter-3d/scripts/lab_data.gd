class_name LabData
extends RefCounted
## Analiz laboratuvarı veri işleme: filtreler (Rank/medyan, Fourier alçak/yüksek geçiren),
## renk paletleri, eşikli anomali çıkarımı (metal / boşluk / tünel / oda / mineral),
## anomali ölçüleri (derinlik, genişlik, hacim) ve CSV dışa aktarma.
## Tüm girdiler Gradiometer'ın oyun dünyasından ölçtüğü değerlerdir.

const CELL_VOL := Gradiometer.SPACING * Gradiometer.SPACING * Gradiometer.LAYER_H


static func copy_volume(s: Gradiometer) -> Array:
	var out := []
	for x in s.size:
		var col := []
		for y in s.size:
			col.append((s.volume[x][y] as Array).duplicate())
		out.append(col)
	return out


## Rank filtresi: her derinlik katmanında 3×3 komşuluğun medyanı (tekil gürültüyü siler)
static func rank_filter(vol: Array, n: int, layers: int) -> Array:
	var out := []
	for x in n:
		var col := []
		for y in n:
			var lay := []
			for z in layers:
				var vals := []
				for dx in [-1, 0, 1]:
					for dy in [-1, 0, 1]:
						var xx: int = clampi(x + dx, 0, n - 1)
						var yy: int = clampi(y + dy, 0, n - 1)
						vals.append(vol[xx][yy][z])
				vals.sort()
				lay.append(vals[4])
			col.append(lay)
		out.append(col)
	return out


## Fourier filtresi: her katmanda 2D ayrık Fourier dönüşümü; "low" yüksek frekansları,
## "high" bölgesel trendi (düşük frekansları) atar, ters dönüşümle geri çevrilir.
static func fourier_filter(vol: Array, n: int, layers: int, kind: String) -> Array:
	var out := []
	for x in n:
		var col := []
		for y in n:
			var lay := []
			lay.resize(layers)
			col.append(lay)
		out.append(col)
	var cut := maxf(1.0, n / 4.0)
	for z in layers:
		var re := PackedFloat32Array()
		var im := PackedFloat32Array()
		re.resize(n * n)
		im.resize(n * n)
		for u in n:
			for v in n:
				var sr := 0.0
				var si := 0.0
				for x in n:
					for y in n:
						var a := -TAU * (float(u * x) / n + float(v * y) / n)
						var val: float = vol[x][y][z]
						sr += val * cos(a)
						si += val * sin(a)
				var fu: int = mini(u, n - u)
				var fv: int = mini(v, n - v)
				var r := sqrt(float(fu * fu + fv * fv))
				var keep := r <= cut if kind == "low" else r >= 1.0
				re[u * n + v] = sr if keep else 0.0
				im[u * n + v] = si if keep else 0.0
		for x in n:
			for y in n:
				var s := 0.0
				for u in n:
					for v in n:
						var a := TAU * (float(u * x) / n + float(v * y) / n)
						s += re[u * n + v] * cos(a) - im[u * n + v] * sin(a)
				out[x][y][z] = clampf(s / (n * n) * (1.6 if kind == "high" else 1.0), -1.0, 1.0)
	return out


static func palette(name: String, v: float) -> Color:
	v = clampf(v, -1.0, 1.0)
	match name:
		"rainbow":
			# mavi (boşluk) → camgöbeği → yeşil → sarı → kırmızı (metal)
			return Color.from_hsv(lerpf(0.66, 0.0, (v + 1.0) * 0.5), 0.9, 0.95)
		"rainbow2":
			# mor → mavi → yeşil → sarı → kırmızı → beyaz uçlar
			var t := (v + 1.0) * 0.5
			var c := Color.from_hsv(lerpf(0.8, 0.0, t), 0.85, 0.9)
			if t > 0.92:
				c = c.lerp(Color.WHITE, (t - 0.92) / 0.08)
			return c
	return AnalysisView.color_for(v)


## Eşiğe göre küme çıkarımı. Mineral: sığ, yaygın, orta şiddetli pozitif anomali.
static func anomalies(vol: Array, n: int, layers: int, thr: float) -> Array:
	var seen := {}
	var out := []
	for x in n:
		for y in n:
			for z in layers:
				var v: float = vol[x][y][z]
				var sign := 0
				if v > thr * 0.5:
					sign = 1
				elif v < -thr:
					sign = -1
				if sign == 0 or seen.has(Vector3i(x, y, z)):
					continue
				var stack := [Vector3i(x, y, z)]
				seen[Vector3i(x, y, z)] = true
				var cells := []
				var peak := 0.0
				while not stack.is_empty():
					var c: Vector3i = stack.pop_back()
					cells.append(c)
					peak = maxf(peak, absf(vol[c.x][c.y][c.z]))
					for d in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]:
						var nb: Vector3i = c + d
						if nb.x < 0 or nb.y < 0 or nb.z < 0 or nb.x >= n or nb.y >= n or nb.z >= layers or seen.has(nb):
							continue
						var nv: float = vol[nb.x][nb.y][nb.z]
						if (sign > 0 and nv > thr * 0.5) or (sign < 0 and nv < -thr):
							seen[nb] = true
							stack.append(nb)
				if cells.size() < 2:
					continue
				var mn := Vector3i(999, 999, 999)
				var mx := Vector3i(-1, -1, -1)
				var cen := Vector3.ZERO
				for c in cells:
					mn = Vector3i(mini(mn.x, c.x), mini(mn.y, c.y), mini(mn.z, c.z))
					mx = Vector3i(maxi(mx.x, c.x), maxi(mx.y, c.y), maxi(mx.z, c.z))
					cen += Vector3(c)
				cen /= cells.size()
				var ex := Vector3(mx - mn) + Vector3.ONE
				var kind := "metal"
				var label := ""
				if sign < 0:
					kind = "void"
					var hmax := maxf(ex.x, ex.y)
					var hmin := minf(ex.x, ex.y)
					if hmax >= 4 and hmax / hmin >= 2.0:
						label = "Tünel"
					elif cells.size() >= 30 and hmin >= 4:
						label = "Oda"
					else:
						label = "Boşluk"
				elif peak < thr and mn.z <= 1:
					kind = "mineral"
					label = "Mineral (sığ, yaygın)"
				elif peak < thr:
					continue
				else:
					label = "Büyük metal kütle" if cells.size() >= 8 else "Metal hedef"
				out.append({"kind": kind, "label": label, "cells": cells, "peak": peak,
					"right": (cen.x - (n - 1) * 0.5) * Gradiometer.SPACING, "fwd": 0.8 + cen.y * Gradiometer.SPACING,
					"depth_top": mn.z * Gradiometer.LAYER_H, "depth_bottom": (mx.z + 1) * Gradiometer.LAYER_H,
					"width": maxf(ex.x, ex.y) * Gradiometer.SPACING, "volume": cells.size() * CELL_VOL})
	out.sort_custom(func(a, b): return a["cells"].size() > b["cells"].size())
	return out


static func to_csv(s: Gradiometer) -> String:
	var lines := PackedStringArray()
	var hdr := "cizgi,nokta,dunya_x,dunya_z,yuzey"
	for z in Gradiometer.LAYERS:
		hdr += ",d%.2fm" % ((z + 0.5) * Gradiometer.LAYER_H)
	lines.append(hdr)
	for x in s.size:
		for y in s.size:
			var p := s.origin + s.right * x * Gradiometer.SPACING + s.fwd * y * Gradiometer.SPACING
			var row := "%d,%d,%.2f,%.2f,%.4f" % [x, y, p.x, p.z, s.grid[x][y]]
			for z in Gradiometer.LAYERS:
				row += ",%.4f" % s.volume[x][y][z]
			lines.append(row)
	return "\n".join(lines)


## Kayıt için sıkıştırılmış biçim
static func serialize(s: Gradiometer, title: String) -> Dictionary:
	var flat := PackedFloat32Array()
	for x in s.size:
		for y in s.size:
			flat.append(s.grid[x][y])
			for z in Gradiometer.LAYERS:
				flat.append(s.volume[x][y][z])
	return {"title": title, "size": s.size, "pattern": s.pattern, "ox": s.origin.x, "oz": s.origin.z,
		"fx": s.fwd.x, "fz": s.fwd.z, "data": Marshalls.raw_to_base64(flat.to_byte_array().compress(FileAccess.COMPRESSION_DEFLATE)),
		"date": Time.get_datetime_string_from_system()}


static func deserialize(d: Dictionary) -> Gradiometer:
	var g := Gradiometer.new()
	g.size = int(d["size"])
	g.pattern = str(d["pattern"])
	g.origin = Vector3(float(d["ox"]), 0, float(d["oz"]))
	g.fwd = Vector3(float(d["fx"]), 0, float(d["fz"]))
	g.right = Vector3(-g.fwd.z, 0, g.fwd.x)
	var per := 1 + Gradiometer.LAYERS
	var raw := Marshalls.base64_to_raw(str(d["data"])).decompress(g.size * g.size * per * 4, FileAccess.COMPRESSION_DEFLATE)
	var flat := raw.to_float32_array()
	g.grid = []
	g.volume = []
	for x in g.size:
		var row := []
		var col := []
		for y in g.size:
			var b := (x * g.size + y) * per
			row.append(flat[b])
			var lay := []
			for z in Gradiometer.LAYERS:
				lay.append(flat[b + 1 + z])
			col.append(lay)
		g.grid.append(row)
		g.volume.append(col)
	g.samples = g.size * g.size
	g.complete = true
	g.clusters = g.analyze()
	return g


## İki taramanın karşılaştırması
static func compare(a: Gradiometer, b: Gradiometer) -> String:
	var aa := anomalies(a.volume, a.size, Gradiometer.LAYERS, 0.45)
	var bb := anomalies(b.volume, b.size, Gradiometer.LAYERS, 0.45)
	var s := "Karşılaştırma\nA: %d×%d, %d anomali · B: %d×%d, %d anomali\n" % [a.size, a.size, aa.size(), b.size, b.size, bb.size()]
	var dist := Vector2(a.origin.x - b.origin.x, a.origin.z - b.origin.z).length()
	s += "Başlangıç noktaları arası: %.1f m\n" % dist
	if a.size == b.size and dist < 1.0:
		var sum := 0.0
		var mx := 0.0
		for x in a.size:
			for y in a.size:
				for z in Gradiometer.LAYERS:
					var d := absf(float(a.volume[x][y][z]) - float(b.volume[x][y][z]))
					sum += d
					mx = maxf(mx, d)
		s += "Aynı alan: ortalama fark %.3f, en büyük fark %.2f\n" % [sum / (a.size * a.size * Gradiometer.LAYERS), mx]
		s += "→ %s" % ("Hedef kazılmış ya da değişmiş olabilir." if mx > 0.5 else "Alan değişmemiş (fark gürültü düzeyinde).")
	else:
		s += "Farklı alanlar: yalnızca anomali sayıları karşılaştırılabilir."
	return s
