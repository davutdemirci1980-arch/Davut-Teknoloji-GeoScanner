class_name Gradiometer
extends RefCounted
## Sanal gradyometre: oyuncu ızgara boyunca zigzag ya da paralel çizgilerde yürür,
## her ölçüm noktasında dünyanın gerçek hedef/boşluk verisinden okuma yapılır.
## Bitince hacim (voksel) modeli çıkarılır ve kümeler sınıflandırılır.

const SPACING := 0.5
const LAYERS := 12
const LAYER_H := 0.5

var size := 9
var pattern := "zigzag"
var origin := Vector3.ZERO
var fwd := Vector3.FORWARD
var right := Vector3.RIGHT
var grid: Array = []          # [line][i] yüzey okuması (-1..1)
var volume: Array = []        # [x][y][z]  x=çizgi(sağ), y=ileri, z=derinlik
var path: Array = []          # dünya noktaları
var path_meta: Array = []     # [line, i] veya null (geçiş noktası)
var samples := 0
var noise_amp := 0.05
var complete := false
var clusters: Array = []
var _rng := RandomNumberGenerator.new()


func setup(p_origin: Vector3, yaw: float, p_size: int, p_pattern: String, p_noise: float, world: World) -> void:
	size = p_size
	pattern = p_pattern
	noise_amp = p_noise
	fwd = Vector3(0, 0, -1).rotated(Vector3.UP, yaw)
	right = Vector3(1, 0, 0).rotated(Vector3.UP, yaw)
	origin = p_origin - right * (size - 1) * 0.5 * SPACING + fwd * 0.8
	grid = []
	for l in size:
		var row := []
		row.resize(size)
		row.fill(0.0)
		grid.append(row)
	path = []
	path_meta = []
	for l in size:
		var reverse := pattern == "zigzag" and l % 2 == 1
		if pattern == "parallel" and l > 0:
			# Bir önceki çizginin sonundan, yeni çizginin başına geri yürü (ölçümsüz)
			var a := cell_world(l, 0, world)
			path.append(a - fwd * 0.6)
			path_meta.append(null)
		for k in size:
			var i := size - 1 - k if reverse else k
			path.append(cell_world(l, i, world))
			path_meta.append([l, i])


func cell_world(line: int, i: int, world: World) -> Vector3:
	var p := origin + right * line * SPACING + fwd * i * SPACING
	p.y = world.height_at(p.x, p.z)
	return p


func total_samples() -> int:
	return size * size


## Oyuncu bir yol noktasına ulaştığında çağrılır.
func record(idx: int, world: World) -> void:
	var m = path_meta[idx]
	if m == null:
		return
	var line: int = m[0]
	var i: int = m[1]
	var p: Vector3 = path[idx]
	# Dikey gradyan benzeri okuma: sığ katmanlar daha ağırlıklı
	var v := 0.0
	var wsum := 0.0
	for k in 8:
		var d := 0.3 + k * 0.45
		var w := 1.0 / (1.0 + d * 0.6)
		v += world.volume_value(Vector3(p.x, world.base_height_at(p.x, p.z) - d, p.z)) * w
		wsum += w
	v = v / wsum * 1.8
	# Zigzag'da ters yönde yürünen çizgilerde küçük yön (heading) hatası oluşur
	if pattern == "zigzag" and line % 2 == 1:
		v += 0.03
	v += _rng.randf_range(-noise_amp, noise_amp)
	grid[line][i] = clampf(v, -1.0, 1.0)
	samples += 1


## Tarama bitince hacim modeli + küme analizi
func finish(world: World) -> void:
	volume = []
	for x in size:
		var col := []
		for y in size:
			var p := origin + right * x * SPACING + fwd * y * SPACING
			var ground := world.base_height_at(p.x, p.z)
			var lay := []
			for z in LAYERS:
				var q := Vector3(p.x, ground - (z + 0.5) * LAYER_H, p.z)
				lay.append(clampf(world.volume_value(q) + _rng.randf_range(-noise_amp, noise_amp) * 0.6, -1.0, 1.0))
			col.append(lay)
		volume.append(col)
	clusters = analyze()
	complete = true


func analyze() -> Array:
	var seen := {}
	var out := []
	for x in size:
		for y in size:
			for z in LAYERS:
				var v: float = volume[x][y][z]
				var kind := ""
				if v > 0.45:
					kind = "metal"
				elif v < -0.45:
					kind = "void"
				if kind == "" or seen.has(Vector3i(x, y, z)):
					continue
				var stack := [Vector3i(x, y, z)]
				seen[Vector3i(x, y, z)] = true
				var cells := []
				while not stack.is_empty():
					var c: Vector3i = stack.pop_back()
					cells.append(c)
					for d in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]:
						var n: Vector3i = c + d
						if n.x < 0 or n.y < 0 or n.z < 0 or n.x >= size or n.y >= size or n.z >= LAYERS or seen.has(n):
							continue
						var nv: float = volume[n.x][n.y][n.z]
						if (kind == "metal" and nv > 0.45) or (kind == "void" and nv < -0.45):
							seen[n] = true
							stack.append(n)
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
				var label := ""
				if kind == "void":
					var hmax := maxf(ex.x, ex.y)
					var hmin := minf(ex.x, ex.y)
					if hmax >= 4 and hmin <= 6 and hmax / hmin >= 2.0:
						label = "Tünel"
					elif cells.size() >= 30 and hmin >= 4:
						label = "Oda / büyük boşluk"
					else:
						label = "Boşluk"
				else:
					label = "Büyük metal kütle" if cells.size() >= 8 else "Metal hedef"
				out.append({"kind": kind, "label": label, "cells": cells.size(),
					"right": (cen.x - (size - 1) * 0.5) * SPACING, "fwd": 0.8 + cen.y * SPACING,
					"depth_top": mn.z * LAYER_H, "depth_bottom": (mx.z + 1) * LAYER_H,
					"size": Vector3(ex.x * SPACING, ex.y * SPACING, ex.z * LAYER_H)})
	out.sort_custom(func(a, b): return a["cells"] > b["cells"])
	return out


func report() -> String:
	var s := "Izgara: %d×%d (%.1f m aralık), %s tarama\nÖlçüm: %d nokta, derinlik modeli: %.0f m\n\n" % [
		size, size, SPACING, "zigzag" if pattern == "zigzag" else "paralel", samples, LAYERS * LAYER_H]
	if clusters.is_empty():
		s += "Belirgin anomali bulunamadı."
		return s
	var n := 0
	for c in clusters:
		n += 1
		if n > 6:
			s += "… ve %d anomali daha" % (clusters.size() - 6)
			break
		s += "• %s: %.1f m ileri, %.1f m %s\n   derinlik %.1f–%.1f m, boyut %.1f×%.1f×%.1f m\n" % [
			c["label"], c["fwd"], absf(c["right"]), "sağda" if c["right"] >= 0 else "solda",
			c["depth_top"], c["depth_bottom"], c["size"].x, c["size"].y, c["size"].z]
	return s
