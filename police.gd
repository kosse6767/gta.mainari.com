class_name PoliceSystem
extends RefCounted
## Wanted level, police car pursuit, roadblocks, on-foot cops, arrest.

var heats := [0.0, 0.0]              # per-character wanted level (0..5 stars)
var active_idx := 0                  # index of the character the police chase
var contact_timer := 0.0             # time since last police contact
var cops_on_foot: Array[Dictionary] = []   # pos, angle, cool
var rng := RandomNumberGenerator.new()

const MAX_COPS := 10

# compatibility view: the wanted level of the active character
var heat: float:
	get:
		return heats[clampi(active_idx, 0, heats.size() - 1)]
	set(value):
		heats[clampi(active_idx, 0, heats.size() - 1)] = clampf(value, 0.0, 5.0)

func stars() -> int:
	return ceili(heat)

func add_heat(amount: float) -> void:
	heat = clampf(heat + amount, 0.0, 5.0)
	contact_timer = 0.0

func reset() -> void:
	heats = [0.0, 0.0]
	cops_on_foot.clear()

func update(delta: float, world: World, vehicles: VehicleSystem, player_pos: Vector2,
		player_car: int, player_speed: float, on_foot: bool, bullets: Array) -> void:
	# heat decay when out of contact
	var contact := false
	for c in vehicles.cars:
		if c.type == "police" and c.pos.distance_to(player_pos) < 700:
			contact = true
			break
	if contact:
		contact_timer = 0.0
	else:
		contact_timer += delta
		if contact_timer > 8.0:
			heat = maxf(heat - 0.25 * delta, 0.0)
	# spawn/remove police cars to match stars
	var desired := clampi(stars() * 2, 0, MAX_COPS)
	var police_count := 0
	for c in vehicles.cars:
		if c.type == "police" and c.ai:
			police_count += 1
	if police_count < desired:
		_spawn_police_car(world, vehicles, player_pos)
	elif police_count > desired:
		for i in range(vehicles.cars.size() - 1, -1, -1):
			var c: Dictionary = vehicles.cars[i]
			if c.type == "police" and c.ai and c.pos.distance_to(player_pos) > 900:
				vehicles.cars.remove_at(i)
				break
	# on-foot cops at 4+ stars (never spawn in water or inside geometry)
	if stars() >= 4 and cops_on_foot.size() < 3 and rng.randf() < delta * 0.5:
		for attempt in 10:
			var ang := randf() * TAU
			var sp: Vector2 = player_pos + Vector2.from_angle(ang) * 500
			sp.x = clampf(sp.x, 30.0, World.SIZE - 30.0)
			sp.y = clampf(sp.y, 30.0, World.TOTAL_H - 30.0)
			if not world.is_water(sp, 8) and not world.blocked(sp, 8):
				cops_on_foot.append({"pos": sp, "angle": 0.0, "cool": 0.0})
				break
	if stars() < 4:
		cops_on_foot.clear()
	# drive police cars
	for c in vehicles.cars:
		if c.type != "police" or not c.ai:
			continue
		_drive_police(c, delta, world, player_pos, player_car, player_speed, vehicles)
	# on-foot cops chase and arrest
	for cop in cops_on_foot:
		var to: Vector2 = player_pos - cop.pos
		var d := to.length()
		if d > 6:
			var step := to.normalized() * 120 * delta
			var np: Vector2 = cop.pos + step
			if not world.blocked(np + Vector2(step.x, 0), 8):
				cop.pos.x += step.x
			if not world.blocked(np + Vector2(0, step.y), 8):
				cop.pos.y += step.y
		cop.angle = to.angle()
		cop.cool = maxf(cop.cool - delta, 0.0)
		# arrest only after the cop has held on for 2 seconds: run to break free
		if d < 30 and on_foot and stars() > 0:
			cop["hold"] = cop.get("hold", 0.0) + delta
		else:
			cop["hold"] = 0.0

func check_arrest(player_pos: Vector2) -> bool:
	for cop in cops_on_foot:
		if cop.get("hold", 0.0) >= 2.0 and cop.pos.distance_to(player_pos) < 40:
			return true
	return false

func _spawn_police_car(world: World, vehicles: VehicleSystem, player_pos: Vector2) -> void:
	# spawn at a distant intersection
	for attempt in 12:
		var i := rng.randi_range(0, World.N)
		var j := rng.randi_range(0, World.N)
		var p := Vector2(i * World.BLOCK + World.ROAD * 0.5, j * World.BLOCK + World.ROAD * 0.5)
		if not world.is_water(p) and p.distance_to(player_pos) > 700 and p.distance_to(player_pos) < 1600:
			var c := vehicles._new_car(p, 0.0, "police", Color(0.1, 0.12, 0.3), true)
			c.speed = 300.0
			vehicles._attach_to_graph(c, world)
			vehicles.cars.append(c)
			return

func _drive_police(c: Dictionary, delta: float, world: World, player_pos: Vector2,
		player_car: int, player_speed: float, vehicles: VehicleSystem) -> void:
	var t: Dictionary = VehicleSystem.TYPES["police"]
	# target: player, or intercept ahead of player's car
	var target := player_pos
	if player_car >= 0 and stars() >= 3:
		var pcar: Dictionary = vehicles.cars[player_car]
		target = player_pos + Vector2.from_angle(pcar.angle) * 300
	var to: Vector2 = target - c.pos
	var d := to.length()
	if d < 4:
		return
	var desired: Vector2 = to.normalized() * t.max_speed
	var steer: Vector2 = (desired - Vector2.from_angle(c.angle) * c.speed)
	c.angle += steer.angle() * clampf(delta * 3.0, -1, 1) * minf(absf(steer.length()) / 100.0, 1.0) * 2.2
	c.speed = clampf(c.speed + signf(steer.dot(Vector2.from_angle(c.angle))) * t.accel * delta, 0, t.max_speed)
	# building avoidance
	var ahead: Vector2 = c.pos + Vector2.from_angle(c.angle) * 50
	if world.blocked(ahead, 16):
		c.angle += PI * 0.5 * delta * 10
		c.speed *= 0.9
	var next: Vector2 = c.pos + Vector2.from_angle(c.angle) * c.speed * delta
	if world.blocked(next, 16):
		c.speed *= -0.3
	else:
		c.pos = next
	# ramming damage to player car handled by caller; siren handled by main

func draw(c: CanvasItem, view: Rect2) -> void:
	for cop in cops_on_foot:
		var pos: Vector2 = cop.pos
		if not view.grow(30).has_point(pos):
			continue
		PlayerState.draw_person(c, pos, cop.angle, Color(0.12, 0.18, 0.5), Color(0.05, 0.06, 0.15), true, true)
		# arrest indicator
		if cop.cool <= 900 and stars() > 0:
			c.draw_circle(pos + Vector2(0, -13), 2, Color.CYAN)