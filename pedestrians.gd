class_name PedestrianSystem
extends RefCounted
## Autonomous pedestrians: sidewalk walkers, crossers, panic/flee reactions.

const WALK_SPEED := 55.0
const RUN_SPEED := 130.0

var peds: Array[Dictionary] = []  # pos, angle, speed, target, kind, gang, hp, state, panic

func spawn_initial(world: World, gangs: GangSystem, rng: RandomNumberGenerator, count := 46) -> void:
	peds.clear()
	for i in count:
		var cell := Vector2i(rng.randi_range(0, World.N - 1), rng.randi_range(0, World.N - 1))
		var r := world.cell_rect(cell)
		var p := world.nearest_safe_point(
			r.grow(-14).position + Vector2(rng.randf(), rng.randf()) * r.grow(-14).size, 10)
		# retry a few times before falling back, so peds avoid ponds and buildings
		var tries := 0
		while world.blocked(p, 8) and tries < 6:
			cell = Vector2i(rng.randi_range(0, World.N - 1), rng.randi_range(0, World.N - 1))
			var r2 := world.cell_rect(cell)
			p = world.nearest_safe_point(
				r2.grow(-14).position + Vector2(rng.randf(), rng.randf()) * r2.grow(-14).size, 10)
			tries += 1
		var kind := "civ"
		var g := -1
		if rng.randf() < 0.35:
			var owner := gangs.gang_of_cell(cell)
			if owner < 0:
				owner = rng.randi_range(0, GangSystem.COUNT - 1)
			if rng.randf() < 0.7:
				kind = "gang"
				g = owner
		peds.append(_new_ped(p, kind, g))

func _new_ped(p: Vector2, kind: String, gang: int) -> Dictionary:
	return {
		"pos": p, "angle": randf() * TAU, "speed": WALK_SPEED, "target": _random_sidewalk_target(p),
		"kind": kind, "gang": gang, "hp": 30.0, "state": "walk", "panic": 0.0, "cool": 0.0,
	}

func _random_sidewalk_target(p: Vector2) -> Vector2:
	# random point on the sidewalk ring of a neighbouring cell (forces road crossings)
	var cell := _cell_of(p)
	var opts: Array[Vector2i] = []
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n: Vector2i = cell + d
		if n.x >= 0 and n.x < World.N and n.y >= 0 and n.y < World.N:
			opts.append(n)
	if opts.is_empty():
		opts.append(cell)
	var target_cell: Vector2i = opts.pick_random()
	return sidewalk_point(target_cell, randf())

func sidewalk_point(cell: Vector2i, t: float) -> Vector2:
	# a point on the sidewalk ring of a cell, parameterised by t in [0,1)
	var o := Vector2(cell.x, cell.y) * World.BLOCK + Vector2(World.ROAD, World.ROAD)
	var s := World.BLOCK - World.ROAD
	var inset := World.SIDEWALK * 0.5
	var per := (s - inset * 2) * 4
	var d := t * per
	if d < s - inset * 2:
		return o + Vector2(inset + d, inset)
	d -= s - inset * 2
	if d < s - inset * 2:
		return o + Vector2(s - inset, inset + d)
	d -= s - inset * 2
	if d < s - inset * 2:
		return o + Vector2(s - inset - d, s - inset)
	d -= s - inset * 2
	return o + Vector2(inset, s - inset - d)

func _cell_of(p: Vector2) -> Vector2i:
	var cx := clampi(floorf((p.x - World.ROAD) / World.BLOCK) + 1, 0, World.N - 1)
	var cy := clampi(floorf((p.y - World.ROAD) / World.BLOCK) + 1, 0, World.N - 1)
	return Vector2i(cx, cy)

func update(delta: float, world: World, gangs: GangSystem, player_pos: Vector2, player_in_car: bool,
		player_speed: float, gunshots: Array, rng: RandomNumberGenerator) -> void:
	for ped in peds:
		var pos: Vector2 = ped.pos
		var danger := false
		# react to gunfire
		for gs in gunshots:
			if pos.distance_to(gs.pos) < 260:
				danger = true
				ped.panic = 3.0
		# react to fast cars nearby
		if player_in_car and player_speed > 160 and pos.distance_to(player_pos) < 130:
			danger = true
			ped.panic = 2.0
		# police nearby at high heat
		ped.panic = maxf(ped.panic - delta, 0.0)
		ped.cool = maxf(ped.cool - delta, 0.0)
		if ped.kind == "gang" and gangs.hostile(ped.gang) and pos.distance_to(player_pos) < 420 and ped.cool <= 0:
			# gang member attacks the player (damage applied by main via can_attack())
			ped.state = "attack"
			ped.target = player_pos
			if pos.distance_to(player_pos) < 26:
				ped.cool = 0.8
		elif ped.state == "attack" and pos.distance_to(player_pos) > 600:
			ped.state = "walk"
		if danger and ped.panic > 0:
			ped.state = "flee"
			var away := (pos - player_pos).normalized()
			ped.target = pos + away * 300
		if ped.state == "flee" and ped.panic <= 0:
			ped.state = "walk"
			ped.target = _random_sidewalk_target(pos)
		# never flee into water or onto the beach strip: retarget if the flee
		# point is blocked, wet, or outside the city grid
		var tgt: Vector2 = ped.target
		if world.is_water(tgt, 6) or world.blocked(tgt, 8) \
				or tgt.x < 20 or tgt.y < 20 or tgt.x > World.SIZE - 20 or tgt.y > World.SIZE - 20:
			ped.target = _random_sidewalk_target(pos)
		var speed := RUN_SPEED if ped.state != "walk" else WALK_SPEED
		var to_target: Vector2 = ped.target - pos
		if to_target.length() < 18:
			ped.target = _random_sidewalk_target(pos)
			to_target = ped.target - pos
		var step := to_target.normalized() * speed * delta
		# avoid buildings: try axis-separated movement
		if not world.blocked(pos + Vector2(step.x, 0), 8):
			pos.x += step.x
		if not world.blocked(pos + Vector2(0, step.y), 8):
			pos.y += step.y
		ped.pos = pos
		ped.angle = to_target.angle()
		# keep peds inside city
		ped.pos.x = clampf(ped.pos.x, 20, World.SIZE - 20)
		ped.pos.y = clampf(ped.pos.y, 20, World.SIZE - 20)

## Returns true if a hostile gang ped is about to hit the player this frame.
func try_gang_attack(player_pos: Vector2, gangs: GangSystem) -> bool:
	for ped in peds:
		if ped.kind == "gang" and ped.state == "attack" and ped.cool <= 0.01:
			if ped.pos.distance_to(player_pos) < 30:
				ped.cool = 0.9
				return true
	return false

func nearest(p: Vector2, max_dist: float, filter_kind := "") -> int:
	var best := -1
	var best_d := max_dist
	for i in peds.size():
		if filter_kind != "" and peds[i].kind != filter_kind:
			continue
		var d: float = p.distance_to(peds[i].pos)
		if d < best_d:
			best_d = d
			best = i
	return best

func draw(c: CanvasItem, view: Rect2) -> void:
	var hairs := [Color(0.12, 0.08, 0.05), Color(0.4, 0.25, 0.12), Color(0.85, 0.7, 0.35), Color(0.55, 0.55, 0.55)]
	for i in peds.size():
		var ped: Dictionary = peds[i]
		var pos: Vector2 = ped.pos
		if not view.grow(30).has_point(pos):
			continue
		# colours come from the walking speed slot, so they stay the same while moving
		if not ped.has("look"):
			ped["look"] = randi()
		var look: int = ped.look
		var col := Color.from_hsv(float(look % 100) / 100.0, 0.45, 0.75)
		if ped.kind == "gang":
			col = GangSystem.COLORS[ped.gang]
		var hair_col: Color = hairs[look % hairs.size()]
		PlayerState.draw_person(c, pos, ped.angle, col, hair_col, true, false)
		if ped.state == "flee":
			c.draw_circle(pos + Vector2(0, -20), 3, Color.WHITE)
