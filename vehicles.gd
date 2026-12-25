class_name VehicleSystem
extends RefCounted
## Vehicle type stats, player-controllable cars and lane-based traffic AI.
## Traffic follows an intersection waypoint graph (right-hand lanes).

const TYPES := {
	"sedan":  {"max_speed": 300.0, "accel": 200.0, "turn": 2.6, "w": 62.0, "h": 33.0, "hp": 100.0},
	"sports": {"max_speed": 390.0, "accel": 290.0, "turn": 3.2, "w": 60.0, "h": 31.0, "hp": 90.0},
	"truck":  {"max_speed": 240.0, "accel": 130.0, "turn": 1.8, "w": 92.0, "h": 39.0, "hp": 220.0},
	"bus":    {"max_speed": 220.0, "accel": 110.0, "turn": 1.6, "w": 126.0, "h": 40.0, "hp": 260.0},
	"police": {"max_speed": 360.0, "accel": 280.0, "turn": 3.0, "w": 64.0, "h": 33.0, "hp": 160.0},
}

# Load external vehicle type resources
var vehicle_types: Resource = load("res://assets/vehicles/VehicleTypeResource.tres")

var cars: Array[Dictionary] = []   # every car: pos, angle, speed, type, color, ai, hp, from/to nodes, t

func _new_car(pos: Vector2, angle: float, type: String, color: Color, ai: bool) -> Dictionary:
	var t: Dictionary = TYPES[type]
	var c := {
		"pos": pos, "angle": angle, "speed": 0.0, "type": type, "color": color,
		"ai": ai, "hp": t.hp, "max_hp": t.hp, "driver": ai,
		"w": t.w, "h": t.h, "from": Vector2i.ZERO, "to": Vector2i.ZERO, "t": 0.0, "lane": 0,
	}
	
	# Apply advanced physics parameters from external resource
	if vehicle_types.has(type):
		var res = vehicle_types.types[type]
		c["mass"] = res.mass
		c["tire_friction"] = res.tire_friction
		c["drift_friction"] = res.drift_friction
		c["weight_transfer"] = res.weight_transfer
		c["inertia"] = res.inertia
		c["brake_force"] = res.brake_force
		c["max_speed"] = res.max_speed
		c["accel"] = res.accel
		c["turn"] = res.turn
	else:
		# Fallback defaults if resource not found
		c["mass"] = 1500.0
		c["tire_friction"] = 0.75
		c["drift_friction"] = 0.3
		c["weight_transfer"] = 0.15
		c["inertia"] = 0.8
		c["brake_force"] = 650.0
		c["max_speed"] = t.max_speed
		c["accel"] = t.accel
		c["turn"] = t.turn
	
	return c

func random_color(rng: RandomNumberGenerator) -> Color:
	return Color.from_hsv(rng.randf(), rng.randf_range(0.4, 0.8), rng.randf_range(0.6, 0.95))

func spawn_initial(world: World, rng: RandomNumberGenerator, count := 34) -> void:
	cars.clear()
	# traffic on road lanes
	for i in count:
		var horizontal := rng.randf() < 0.5
		var line := rng.randi_range(0, World.N)
		var along := rng.randf_range(120, World.SIZE - 120)
		var lane_off := World.ROAD * 0.25
		var pos := Vector2(along, line * World.BLOCK + World.ROAD * 0.5 + (lane_off if horizontal else -lane_off))
		if not horizontal:
			pos = Vector2(line * World.BLOCK + World.ROAD * 0.5 - lane_off, along)
		var type := "sedan"
		var r := rng.randf()
		if r < 0.55: type = "sedan"
		elif r < 0.75: type = "sports"
		elif r < 0.9: type = "truck"
		else: type = "bus"
		var angle := (0.0 if rng.randf() < 0.5 else PI) if horizontal else (PI / 2 if rng.randf() < 0.5 else -PI / 2)
		var c := _new_car(pos, angle, type, random_color(rng), true)
		c.speed = rng.randf_range(120, 220)
		_attach_to_graph(c, world)
		cars.append(c)
	# parked cars in parking lots (stealable, stationary)
	for cell in world.cell_type:
		if world.cell_type[cell] == "lot":
			var r: Rect2 = world.cell_rect(cell as Vector2i)
			var n := rng.randi_range(2, 4)
			for k in n:
				var p: Vector2 = r.grow(-50).position + Vector2(rng.randf(), k / float(n)) * Vector2(r.size.x - 100, 0) + Vector2(0, 30)
				var type2: String = ["sedan", "sports", "truck"].pick_random()
				cars.append(_new_car(p, rng.randf_range(0, PI), type2, random_color(rng), false))

func _attach_to_graph(c: Dictionary, world: World) -> void:
	# find nearest intersection as graph node and set travel direction
	var p: Vector2 = c.pos
	var dir := Vector2.from_angle(c.angle)
	var i := clampi(roundf((p.x - World.ROAD * 0.5) / World.BLOCK), 0, World.N)
	var j := clampi(roundf((p.y - World.ROAD * 0.5) / World.BLOCK), 0, World.N)
	var node := Vector2(i * World.BLOCK + World.ROAD * 0.5, j * World.BLOCK + World.ROAD * 0.5)
	if dir.dot((node - p)) < 0:
		dir = -dir
		c.angle += PI
	c.from = Vector2i(i, j)
	# pick neighbour in direction dir
	var best := -1
	var best_dot := -2.0
	var neighbours := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for k in neighbours.size():
		var n: Vector2i = neighbours[k]
		if n.x < 0 or n.x > World.N or n.y < 0 or n.y > World.N:
			continue
		var d := Vector2(n - c.from)
		var dot := dir.dot(d)
		if dot > best_dot:
			best_dot = dot
			best = k
	if best >= 0:
		c.to = c.from + neighbours[best]
	c.t = 0.0
	c.lane = 1  # right-hand offset sign

func _node_pos(world: World, n: Vector2i) -> Vector2:
	return Vector2(n.x * World.BLOCK + World.ROAD * 0.5, n.y * World.BLOCK + World.ROAD * 0.5)

func update_traffic(delta: float, world: World, player_pos: Vector2, player_car: int, rng: RandomNumberGenerator) -> void:
	for idx in cars.size():
		var c := cars[idx]
		if not c.ai or idx == player_car or c.type == "police":
			continue
		var t: Dictionary = TYPES[c.type]
		# slow down if something is right ahead
		var dir: Vector2 = Vector2.from_angle(c.angle)
		var ahead: Vector2 = c.pos + dir * 60
		var blocked := world.blocked(ahead, 16)
		if not blocked:
			for other in cars.size():
				if other == idx:
					continue
				var o: Dictionary = cars[other]
				if o.pos.distance_to(ahead) < 64:
					blocked = true
					break
		if player_car >= 0 and cars[player_car].pos.distance_to(ahead) < 70:
			blocked = true
		if blocked:
			c.speed = move_toward(c.speed, 0, 500 * delta)
		else:
			c.speed = move_toward(c.speed, t.max_speed * 0.55, 200 * delta)
		# follow graph segment
		if c.from.x < 0 or c.to.x < 0:
			_attach_to_graph(c, world)
			continue
		var a: Vector2 = _node_pos(world, c.from)
		var b: Vector2 = _node_pos(world, c.to)
		var seg := b - a
		var seg_len := seg.length()
		var right: Vector2 = Vector2(-seg.y, seg.x).normalized() * World.ROAD * 0.25 * c.lane
		c.pos = a + right + seg.normalized() * c.t * seg_len
		c.angle = seg.normalized().angle()
		c.t += c.speed * delta / seg_len
		if c.t >= 1.0:
			c.from = c.to
			var options: Array[Vector2i] = []
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = c.from + d
				if n.x < 0 or n.x > World.N or n.y < 0 or n.y > World.N:
					continue
				if d == -(c.to - c.from):
					continue  # no U-turns
				options.append(n)
			if options.is_empty():
				options.append(c.from + (c.to - c.from))
			c.to = options.pick_random()
			c.t = 0.0
			# snap to lane of new segment
			c.lane = 1 if rng.randf() < 0.85 else -1

func nearest_car(p: Vector2, max_dist: float) -> int:
	var best := -1
	var best_d := max_dist
	for i in cars.size():
		var d: float = p.distance_to(cars[i].pos)
		if d < best_d:
			best_d = d
			best = i
	return best

func damage(c: Dictionary, amount: float) -> bool:
	c.hp -= amount
	return c.hp <= 0

func draw(c: CanvasItem, view: Rect2, night: float) -> void:
	for car in cars:
		var pos: Vector2 = car.pos
		if not view.grow(90).has_point(pos):
			continue
		var w: float = car.w
		var h: float = car.h
		var col: Color = car.color
		if car.type == "police":
			col = Color(0.1, 0.12, 0.3)
		c.draw_set_transform(pos + Vector2(4, 5), car.angle)
		c.draw_colored_polygon(_body(w, h, 9.0), Color(0, 0, 0, 0.35))
		c.draw_set_transform(pos, car.angle)
		# wheels
		for wx in [-w * 0.32, w * 0.28]:
			for wy in [-h * 0.5 - 2.0, h * 0.5 - 4.0]:
				c.draw_rect(Rect2(wx - 6.0, wy, 13.0, 6.0), Color(0.05, 0.05, 0.05))
		c.draw_colored_polygon(_body(w, h, 9.0), col.darkened(0.3))
		c.draw_colored_polygon(_body(w - 4.0, h - 5.0, 8.0), col)
		var glass := Color(0.16, 0.24, 0.32)
		if car.type == "truck":
			c.draw_rect(Rect2(-w * 0.48, -h * 0.46, w * 0.66, h * 0.92), Color(0.72, 0.72, 0.7))
			for k in 6:
				c.draw_line(Vector2(-w * 0.44 + k * w * 0.11, -h * 0.44), Vector2(-w * 0.44 + k * w * 0.11, h * 0.44), Color(0.5, 0.5, 0.5), 1.5)
			c.draw_rect(Rect2(w * 0.28, -h * 0.38, w * 0.12, h * 0.76), glass)
		elif car.type == "bus":
			c.draw_rect(Rect2(-w * 0.44, -h * 0.34, w * 0.82, h * 0.68), col.lightened(0.25))
			for k in 8:
				var bx := -w * 0.44 + k * w * 0.105
				c.draw_rect(Rect2(bx, -h * 0.46, w * 0.08, 4.0), glass)
				c.draw_rect(Rect2(bx, h * 0.46 - 4.0, w * 0.08, 4.0), glass)
			c.draw_rect(Rect2(w * 0.4, -h * 0.4, w * 0.06, h * 0.8), glass)
		else:
			# windscreen, roof, rear window, bonnet crease
			c.draw_colored_polygon(PackedVector2Array([Vector2(w * 0.2, -h * 0.4), Vector2(w * 0.08, -h * 0.32), Vector2(w * 0.08, h * 0.32), Vector2(w * 0.2, h * 0.4)]), glass)
			c.draw_rect(Rect2(-w * 0.18, -h * 0.34, w * 0.26, h * 0.68), col.lightened(0.18))
			c.draw_colored_polygon(PackedVector2Array([Vector2(-w * 0.18, -h * 0.32), Vector2(-w * 0.28, -h * 0.38), Vector2(-w * 0.28, h * 0.38), Vector2(-w * 0.18, h * 0.32)]), glass)
			c.draw_line(Vector2(w * 0.24, -h * 0.2), Vector2(w * 0.46, -h * 0.16), col.darkened(0.25), 1.0)
			c.draw_line(Vector2(w * 0.24, h * 0.2), Vector2(w * 0.46, h * 0.16), col.darkened(0.25), 1.0)
		# mirrors and lights
		for side in [-1.0, 1.0]:
			c.draw_rect(Rect2(w * 0.14, side * (h * 0.5 + 1.0) - 2.0, 5.0, 4.0), col.darkened(0.4))
			c.draw_rect(Rect2(w * 0.5 - 5.0, side * h * 0.28 - 3.0, 4.0, 6.0), Color(1, 0.97, 0.8))
			c.draw_rect(Rect2(-w * 0.5 + 1.0, side * h * 0.28 - 3.0, 3.0, 6.0), Color(0.85, 0.08, 0.05))
			if night > 0.35 and car.ai:
				c.draw_colored_polygon(PackedVector2Array([Vector2(w * 0.5, side * h * 0.28), Vector2(w * 0.5 + 60.0, side * h * 0.28 - 14.0), Vector2(w * 0.5 + 60.0, side * h * 0.28 + 14.0)]), Color(1, 0.95, 0.7, 0.13))
		if car.type == "police":
			var flash := fmod(Time.get_ticks_msec() / 100.0, 2.0) < 1.0
			c.draw_rect(Rect2(-5, -h * 0.3, 9, h * 0.3), Color.RED if flash else Color.WHITE)
			c.draw_rect(Rect2(-5, 0, 9, h * 0.3), Color.WHITE if flash else Color.BLUE)
		if car.hp < car.max_hp * 0.4:
			c.draw_circle(Vector2(w * 0.3, 0), 8, Color(0.2, 0.2, 0.2, 0.55))
	c.draw_set_transform(Vector2.ZERO)

func _body(w: float, h: float, r: float) -> PackedVector2Array:
	var x := w * 0.5
	var y := h * 0.5
	return PackedVector2Array([Vector2(-x + r, -y), Vector2(x - r, -y), Vector2(x, -y + r), Vector2(x, y - r),
		Vector2(x - r, y), Vector2(-x + r, y), Vector2(-x, y - r), Vector2(-x, -y + r)])
