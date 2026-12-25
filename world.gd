class_name World
extends RefCounted
## Procedurally generated coastal city: roads, sidewalks, districts
## (residential, downtown, swamp, harbor, beach), parks, lots, buildings,
## trees, containers, swamp ponds, ocean, piers. Pure data + drawing helpers.
## Water blocks all land movement; piers are walkable over the ocean.

const BLOCK := 480.0
const ROAD := 160.0
const N := 8
const SIZE := BLOCK * N + ROAD          # city grid extent (x and y up to here)
const SIDEWALK := 26.0
const COAST_H := 640.0                  # beach + ocean strip south of the city
const BEACH_H := 240.0
const TOTAL_H := SIZE + COAST_H         # full world height including the coast
const OCEAN_Y := SIZE + BEACH_H

enum District { RESIDENTIAL, DOWNTOWN, SWAMP, HARBOR, BEACH }

var buildings: Array[Rect2] = []
var building_kind: Array[int] = []          # parallel to buildings: 0 house, 1 tower, 2 shed, 3 warehouse, 4 container
var trees: Array[Vector2] = []
var tree_kind: Array[int] = []              # parallel to trees: 0 tree, 1 palm, 2 cypress
var lamps: Array[Vector2] = []
var parasols: Array[Dictionary] = []        # {pos, color} beach/promenade decor
var ponds: Array[Rect2] = []                # swamp water (blocks movement)
var piers: Array[Rect2] = []                # walkable docks over the ocean
var cell_type := {}                          # Vector2i -> "city" | "park" | "lot" | "swamp" | "beach"
var cell_district := {}                      # Vector2i -> District
var rng := RandomNumberGenerator.new()

const DISTRICT_COLORS := [
	Color(0.32, 0.46, 0.30),   # residential greenish
	Color(0.38, 0.38, 0.46),   # downtown blue-gray
	Color(0.24, 0.30, 0.18),   # swamp olive
	Color(0.30, 0.40, 0.48),   # harbor blue
	Color(0.87, 0.78, 0.57),   # beach sand
]

func generate(seed_value := 12345) -> void:
	rng.seed = seed_value
	buildings.clear(); building_kind.clear(); trees.clear(); tree_kind.clear()
	lamps.clear(); parasols.clear(); ponds.clear(); piers.clear()
	cell_type.clear(); cell_district.clear()
	for y in N:
		for x in N:
			var cell := Vector2i(x, y)
			var d := _district_of(x, y)
			cell_district[cell] = d
			var r := rng.randf()
			if d == District.RESIDENTIAL and r < 0.20:
				cell_type[cell] = "park"
			elif d == District.HARBOR and r < 0.16:
				cell_type[cell] = "lot"
			elif d == District.SWAMP:
				cell_type[cell] = "swamp"
			elif d == District.BEACH:
				cell_type[cell] = "beach"
			else:
				cell_type[cell] = "city"
			_build_cell(cell, d)
	_build_lamps()
	_build_coast()
	_build_piers()

func _district_of(x: int, y: int) -> District:
	if y <= 2:
		return District.RESIDENTIAL      # north: leafy suburbs
	if x <= 1:
		return District.SWAMP            # west: cypress swamp
	if x >= 6:
		return District.HARBOR           # east: warehouses and docks by the sea
	if y <= 5:
		return District.DOWNTOWN         # centre: towers
	return District.BEACH                # south: sand and palms

func _build_cell(cell: Vector2i, d: District) -> void:
	var rect := cell_rect(cell)
	match cell_type[cell]:
		"park":
			for i in 14:
				trees.append(rect.grow(-30).position + Vector2(rng.randf(), rng.randf()) * rect.grow(-30).size)
				tree_kind.append(0)
			return
		"lot":
			return  # parked cars are spawned by the traffic system on top of lots
		"swamp":
			_build_swamp(rect)
			return
		"beach":
			_build_beach(rect)
			return
	var kind := 0
	match d:
		District.RESIDENTIAL: kind = 0
		District.DOWNTOWN: kind = 1
		District.HARBOR: kind = 3
	var inner := rect.grow(-SIDEWALK - 14.0)
	if kind == 1:
		# downtown: 2x2 towers with alleys between
		var gap := 26.0
		var w := (inner.size.x - gap) * 0.5
		var h := (inner.size.y - gap) * 0.5
		for gy in 2:
			for gx in 2:
				var o := inner.position + Vector2(gx, gy) * Vector2(w + gap, h + gap)
				_add_building(Rect2(o, Vector2(w, h)), 1)
	elif kind == 0:
		# residential: two houses with a yard/alley
		var gap := 34.0
		var w := (inner.size.x - gap) * 0.5
		_add_building(Rect2(inner.position, Vector2(w, inner.size.y * rng.randf_range(0.55, 0.8))), 0)
		_add_building(Rect2(inner.position + Vector2(w + gap, inner.size.y * 0.25), Vector2(w, inner.size.y * rng.randf_range(0.45, 0.7))), 0)
	else:
		# harbor: one big shed + containers
		var w := inner.size.x * rng.randf_range(0.55, 0.75)
		_add_building(Rect2(inner.position, Vector2(w, inner.size.y * rng.randf_range(0.6, 0.85))), kind)
		if kind == 3:
			for i in rng.randi_range(3, 6):
				var cw := rng.randf_range(40.0, 70.0)
				var ch := rng.randf_range(24.0, 34.0)
				var o := inner.position + Vector2(rng.randf(), rng.randf_range(0.5, 1.0)) * (inner.size - Vector2(cw, ch))
				_add_building(Rect2(o, Vector2(cw, ch)), 4)

func _build_swamp(rect: Rect2) -> void:
	# murky ponds with cypress trees around them; ponds stay off the sidewalk ring
	var inner := rect.grow(-SIDEWALK - 30.0)
	for i in rng.randi_range(2, 3):
		var pw := rng.randf_range(80.0, 150.0)
		var ph := rng.randf_range(60.0, 110.0)
		var p := inner.position + Vector2(rng.randf(), rng.randf()) * (inner.size - Vector2(pw, ph))
		var pond := Rect2(p, Vector2(pw, ph))
		ponds.append(pond)
		for k in rng.randi_range(2, 4):
			var tp := Vector2(rng.randf_range(pond.position.x - 24.0, pond.end.x + 24.0),
				rng.randf_range(pond.position.y - 24.0, pond.end.y + 24.0))
			trees.append(tp)
			tree_kind.append(2)

func _build_beach(rect: Rect2) -> void:
	# palms and parasols on the sand, nothing that blocks the roads
	var inner := rect.grow(-SIDEWALK - 16.0)
	for i in rng.randi_range(5, 8):
		trees.append(inner.position + Vector2(rng.randf(), rng.randf()) * inner.size)
		tree_kind.append(1)
	var cols := [Color.HOT_PINK, Color.GOLD, Color.AQUA, Color.ORANGE]
	for i in rng.randi_range(3, 5):
		parasols.append({"pos": inner.position + Vector2(rng.randf(), rng.randf()) * inner.size,
			"color": cols[rng.randi_range(0, cols.size() - 1)]})

func _add_building(r: Rect2, kind: int) -> void:
	buildings.append(r)
	building_kind.append(kind)

func cell_rect(cell: Vector2i) -> Rect2:
	var o := Vector2(cell.x, cell.y) * BLOCK + Vector2(ROAD, ROAD)
	return Rect2(o, Vector2(BLOCK - ROAD, BLOCK - ROAD))

func _build_lamps() -> void:
	for i in N + 1:
		for j in N + 1:
			lamps.append(Vector2(i * BLOCK + ROAD * 0.5, j * BLOCK + ROAD * 0.5))

func _build_coast() -> void:
	# promenade furniture on the beach strip south of the city
	var cols := [Color.HOT_PINK, Color.GOLD, Color.AQUA, Color.ORANGE, Color.MEDIUM_PURPLE]
	for i in 10:
		var x := 220.0 + i * (SIZE - 440.0) / 9.0
		parasols.append({"pos": Vector2(x, SIZE + 80.0), "color": cols[i % cols.size()]})
	for i in 9:
		var x := 320.0 + i * (SIZE - 640.0) / 8.0
		trees.append(Vector2(x, SIZE + 180.0))
		tree_kind.append(1)

func _build_piers() -> void:
	# walkable docks for the two harbour cells that touch the sea
	for px in [6, 7]:
		var cx: float = float(px) * BLOCK + ROAD + (BLOCK - ROAD) * 0.5
		var w: float = 56.0
		var top: float = SIZE + 40.0
		piers.append(Rect2(Vector2(cx - w * 0.5, top), Vector2(w, (OCEAN_Y + 140.0) - top)))

func is_water(p: Vector2, r := 0.0) -> bool:
	for pond in ponds:
		if pond.grow(r).has_point(p):
			return true
	if p.y >= OCEAN_Y - r:
		for pier in piers:
			if pier.grow(r + 4.0).has_point(p):
				return false
		return true
	return false

func blocked(p: Vector2, r: float) -> bool:
	if p.x < r or p.y < r or p.x > SIZE - r or p.y > TOTAL_H - r:
		return true
	for b in buildings:
		if b.grow(r).has_point(p):
			return true
	if is_water(p, r):
		return true
	return false

func nearest_safe_point(p: Vector2, r := 12.0) -> Vector2:
	# closest point that is not water and not inside geometry (used to rescue
	# old saves and any spawn that ended up in the wrong place)
	if not blocked(p, r):
		return p
	for ring in range(1, 60):
		var rad := ring * 40.0
		for a in 16:
			var q := p + Vector2.from_angle(a * TAU / 16.0) * rad
			q.x = clampf(q.x, r + 20.0, SIZE - r - 20.0)
			q.y = clampf(q.y, r + 20.0, TOTAL_H - r - 20.0)
			if not blocked(q, r):
				return q
	return Vector2(ROAD * 0.5, ROAD * 0.5)

func is_on_sidewalk(p: Vector2) -> bool:
	# inside a cell but within SIDEWALK px of its edge
	for cell in cell_type:
		var r := cell_rect(cell as Vector2i)
		if r.has_point(p):
			var inner := r.grow(-SIDEWALK)
			return not inner.has_point(p)
	return false

func nearest_intersection(p: Vector2) -> Vector2:
	var i := clampi(roundf((p.x - ROAD * 0.5) / BLOCK), 0, N)
	var j := clampi(roundf((p.y - ROAD * 0.5) / BLOCK), 0, N)
	return Vector2(i * BLOCK + ROAD * 0.5, j * BLOCK + ROAD * 0.5)

func draw(c: CanvasItem, view: Rect2, night: float) -> void:
	var dark := night * 0.45
	# ground
	c.draw_rect(Rect2(0, 0, SIZE, SIZE), Color(0.13, 0.13, 0.15))
	# coast strip: promenade sand + ocean
	if view.end.y > SIZE:
		c.draw_rect(Rect2(0, SIZE, SIZE, BEACH_H), Color(0.87, 0.78, 0.57).darkened(dark))
		c.draw_rect(Rect2(0, SIZE, SIZE, 10.0), Color(0.72, 0.66, 0.5).darkened(dark))  # promenade edge
	if view.end.y > OCEAN_Y:
		c.draw_rect(Rect2(0, OCEAN_Y, SIZE, TOTAL_H - OCEAN_Y), Color(0.10, 0.36, 0.56).darkened(dark))
		c.draw_rect(Rect2(0, OCEAN_Y + 130.0, SIZE, TOTAL_H - OCEAN_Y - 130.0), Color(0.07, 0.28, 0.46).darkened(dark))
		c.draw_rect(Rect2(0, OCEAN_Y, SIZE, 6.0), Color(0.85, 0.92, 0.95, 0.5).darkened(dark))  # foam line
		# animated wave dashes
		var t := Time.get_ticks_msec() / 1000.0
		for i in 9:
			var wy := OCEAN_Y + 30.0 + i * 36.0
			var x0 := fposmod(t * 40.0 + i * 90.0, 240.0) - 240.0
			while x0 < SIZE:
				var seg := Rect2(x0, wy + sin(t * 0.9 + i + x0 * 0.01) * 5.0, 90.0, 3.0)
				if view.intersects(seg):
					c.draw_rect(seg, Color(0.6, 0.85, 0.95, 0.22))
				x0 += 260.0
	# cells: kerb, lane edge line, sidewalk tiles and textured ground
	for cell in cell_type:
		var cv: Vector2i = cell
		var r := cell_rect(cv)
		if not r.grow(16).intersects(view):
			continue
		c.draw_rect(r.grow(11), Color(0.75, 0.75, 0.75, 0.35), false, 2.0)
		c.draw_rect(r.grow(3), Color(0.62, 0.62, 0.6).darkened(dark))
		c.draw_rect(r, Color(0.5, 0.49, 0.47).darkened(dark))
		var tx := 0.0
		while tx <= r.size.x:
			c.draw_line(r.position + Vector2(tx, 0), r.position + Vector2(tx, r.size.y), Color(0, 0, 0, 0.14), 1.0)
			c.draw_line(r.position + Vector2(0, tx), r.position + Vector2(r.size.x, tx), Color(0, 0, 0, 0.14), 1.0)
			tx += 32.0
		var inner := r.grow(-SIDEWALK)
		var kind_name: String = cell_type[cv]
		var d: District = cell_district[cv]
		var ground: Color = DISTRICT_COLORS[d] * 0.9
		if kind_name == "park" or (kind_name == "city" and d == District.RESIDENTIAL):
			ground = Color(0.24, 0.42, 0.17)
		elif kind_name == "lot":
			ground = Color(0.22, 0.22, 0.24)
		elif kind_name == "swamp":
			ground = Color(0.21, 0.26, 0.14)
		elif kind_name == "beach":
			ground = Color(0.88, 0.79, 0.58)
		c.draw_rect(inner, ground.darkened(dark))
		for i in 70:
			var n := absi(hash(Vector3i(cv.x, cv.y, i)))
			var q := inner.position + Vector2(n % 1000, (n / 1000) % 1000) / 1000.0 * (inner.size - Vector2(6, 6))
			var tone := ground.lightened(0.12) if n % 2 == 0 else ground.darkened(0.18)
			c.draw_rect(Rect2(q, Vector2(2 + n % 4, 2 + n % 3)), tone.darkened(dark))
		if kind_name == "lot":
			for k in 8:
				c.draw_line(inner.position + Vector2(20 + k * 34, 20), inner.position + Vector2(20 + k * 34, 90), Color(0.85, 0.85, 0.85, 0.6), 2.0)
	# asphalt grain
	for i in 900:
		var n := absi(hash(i))
		var q := Vector2(n % 4000, (n / 4000) % 4000)
		var lane := float((n % 9) * BLOCK)
		for at in [Vector2(q.x, lane + q.y / 25.0), Vector2(lane + q.x / 25.0, q.y)]:
			if view.has_point(at):
				c.draw_rect(Rect2(at, Vector2(3, 2)), Color(0.24, 0.24, 0.26))
	# road markings
	for i in N + 1:
		var m := i * BLOCK + ROAD * 0.5
		if view.intersects(Rect2(Vector2(0, m - 3), Vector2(SIZE, 6))):
			_dash(c, Vector2(0, m), Vector2(SIZE, m), Color(0.75, 0.65, 0.2))
		if view.intersects(Rect2(Vector2(m - 3, 0), Vector2(6, SIZE))):
			_dash(c, Vector2(m, 0), Vector2(m, SIZE), Color(0.75, 0.65, 0.2))
	# crosswalk stripes at intersections
	for i in N + 1:
		for j in N + 1:
			var p := Vector2(i * BLOCK + ROAD * 0.5, j * BLOCK + ROAD * 0.5)
			if view.grow(120).has_point(p):
				for s in 4:
					var off := Vector2.RIGHT.rotated(s * PI * 0.5) * (ROAD * 0.5 + 14)
					for k in 3:
						var q := p + off.rotated(PI * 0.5) * (k - 1) * 14 + off.normalized() * 10
						c.draw_rect(Rect2(q - Vector2(9, 3), Vector2(18, 6)), Color(0.8, 0.8, 0.8, 0.5))
	# swamp ponds
	for pond in ponds:
		if not view.intersects(pond):
			continue
		c.draw_rect(pond, Color(0.15, 0.30, 0.27).darkened(dark))
		c.draw_rect(pond.grow(-8.0), Color(0.11, 0.23, 0.22).darkened(dark))
	# piers over the ocean
	for pier in piers:
		if not view.intersects(pier):
			continue
		c.draw_rect(pier, Color(0.42, 0.30, 0.20).darkened(dark))
		c.draw_rect(pier, Color(0.30, 0.21, 0.13).darkened(dark), false, 2.0)
		var py := pier.position.y + 8.0
		while py < pier.end.y:
			c.draw_line(Vector2(pier.position.x, py), Vector2(pier.end.x, py), Color(0.30, 0.21, 0.13).darkened(dark), 2.0)
			py += 18.0
	# buildings: long shadow, dark outline and a roof that shows the type
	var roofs := [Color(0.66, 0.27, 0.2), Color(0.3, 0.34, 0.45), Color(0.5, 0.34, 0.24), Color(0.45, 0.5, 0.52)]
	for i in buildings.size():
		var b: Rect2 = buildings[i]
		if not b.grow(24).intersects(view):
			continue
		var kind: int = building_kind[i]
		var lift := 22.0 if kind == 1 else 11.0
		c.draw_rect(Rect2(b.position + Vector2(lift, lift), b.size), Color(0, 0, 0, 0.35))
		if kind == 0:
			var roof: Color = roofs[0] if i % 3 != 0 else roofs[2]
			c.draw_rect(b, roof.darkened(dark))
			c.draw_rect(Rect2(b.position, Vector2(b.size.x * 0.5, b.size.y)), roof.lightened(0.16).darkened(dark))
			var ty := 10.0
			while ty < b.size.y:
				c.draw_line(b.position + Vector2(0, ty), b.position + Vector2(b.size.x, ty), Color(0, 0, 0, 0.18), 1.0)
				ty += 10.0
			c.draw_line(b.position + Vector2(b.size.x * 0.5, 0), b.position + Vector2(b.size.x * 0.5, b.size.y), roof.darkened(0.45), 4.0)
			c.draw_rect(Rect2(b.position + Vector2(12, 14), Vector2(14, 14)), Color(0.35, 0.18, 0.15))
			c.draw_rect(Rect2(b.position + Vector2(b.size.x * 0.5 - 9, b.size.y - 4), Vector2(18, 10)), Color(0.3, 0.18, 0.08))
		elif kind == 4:
			var box := Color.from_hsv(fmod(i * 0.23, 1.0), 0.6, 0.65)
			c.draw_rect(b, box.darkened(dark))
			var rx := 6.0
			while rx < b.size.x:
				c.draw_line(b.position + Vector2(rx, 2), b.position + Vector2(rx, b.size.y - 2), box.darkened(0.35), 2.0)
				rx += 8.0
		else:
			var flat: Color = roofs[1] if kind == 1 else roofs[3]
			c.draw_rect(b, flat.lightened(0.25).darkened(dark))
			c.draw_rect(b.grow(-7), flat.darkened(dark))
			for k in 3:
				var unit := b.position + Vector2(20 + k * 30, 20 + (i + k) % 3 * 18)
				c.draw_rect(Rect2(unit + Vector2(4, 4), Vector2(20, 16)), Color(0, 0, 0, 0.3))
				c.draw_rect(Rect2(unit, Vector2(20, 16)), Color(0.68, 0.7, 0.72).darkened(dark))
				c.draw_circle(unit + Vector2(10, 8), 5, Color(0.25, 0.27, 0.3))
			# windows along the south wall
			var wx := 8.0
			while wx + 14.0 < b.size.x:
				var lit := night > 0.3 and int(wx + i * 7) % 3 != 0
				var glass := Color(1, 0.9, 0.5) if lit else Color(0.45, 0.65, 0.8)
				c.draw_rect(Rect2(b.position + Vector2(wx, b.size.y - 16), Vector2(12, 11)), glass)
				wx += 20.0
		c.draw_rect(b, Color(0.08, 0.07, 0.07), false, 3.0)
	# trees
	for i in trees.size():
		var tpos: Vector2 = trees[i]
		if not view.grow(60).has_point(tpos):
			continue
		var tk: int = tree_kind[i]
		c.draw_circle(tpos + Vector2(10, 11), 18, Color(0, 0, 0, 0.28))
		if tk == 1:
			var top := tpos + Vector2(5, -18)
			c.draw_line(tpos, top, Color(0.45, 0.32, 0.19).darkened(dark), 6)
			for k in 7:
				var a := k * TAU / 7.0 + tpos.x * 0.01
				var tip := top + Vector2.from_angle(a) * 30.0
				c.draw_colored_polygon(PackedVector2Array([top, top + Vector2.from_angle(a - 0.35) * 17.0, tip, top + Vector2.from_angle(a + 0.35) * 17.0]),
					Color(0.15, 0.45, 0.17).lightened(0.1 * (k % 2)).darkened(dark))
				c.draw_line(top, tip, Color(0.1, 0.3, 0.1), 1.0)
			c.draw_circle(top, 4, Color(0.4, 0.28, 0.14))
		else:
			var leaf := Color(0.14, 0.32, 0.12) if tk == 0 else Color(0.11, 0.23, 0.15)
			c.draw_circle(tpos, 17, leaf.darkened(0.3 + dark * 0.5))
			for k in 7:
				var off := Vector2.from_angle(k * TAU / 7.0 + i) * 12.0
				c.draw_circle(tpos + off, 9, leaf.darkened(dark))
				c.draw_circle(tpos + off * 0.7 + Vector2(-3, -4), 4, leaf.lightened(0.16).darkened(dark))
			c.draw_circle(tpos + Vector2(-3, -4), 8, leaf.lightened(0.1).darkened(dark))
	# beach parasols
	for p in parasols:
		var pp: Vector2 = p.pos
		if not view.grow(30).has_point(pp):
			continue
		c.draw_circle(pp + Vector2(2, 2), 14, Color(0, 0, 0, 0.25))
		c.draw_circle(pp, 14, (p.color as Color).darkened(dark))
		c.draw_circle(pp, 7, Color(0.95, 0.95, 0.9).darkened(dark))
	# street lamp glow at night
	if night > 0.35:
		for l in lamps:
			if view.grow(60).has_point(l):
				c.draw_circle(l, 26, Color(1, 0.85, 0.4, night * 0.10))
				c.draw_circle(l, 5, Color(1, 0.9, 0.6, night * 0.8))

func _dash(c: CanvasItem, a: Vector2, b: Vector2, col: Color) -> void:
	var dir := b - a
	var dist: float = dir.length()
	dir = dir.normalized()
	var t := 0.0
	while t < dist:
		var p0 := a + dir * t
		var p1 := a + dir * minf(t + 26, dist)
		c.draw_line(p0, p1, col, 3)
		t += 44
