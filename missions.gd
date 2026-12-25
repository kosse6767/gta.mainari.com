class_name MissionSystem
extends RefCounted
## Flexible mission scripting: delivery, vehicle theft, elimination, escape.
## Missions are offered from gang phone booths, gated by respect.

enum Type { DELIVERY, THEFT, ELIMINATE, ESCAPE }
enum Stage { NONE, ACTIVE, DONE, FAILED }

var active := false
var type := Type.DELIVERY
var gang := 0
var stage := Stage.NONE
var target := Vector2.ZERO
var time_left := 0.0
var time_total := 0.0
var reward := 0
var mission_text := ""
var data := {}
var rng := RandomNumberGenerator.new()
var completed := 0

const TYPE_NAMES := {Type.DELIVERY: "Paketinkuljetus", Type.THEFT: "Autovarkaus",
	Type.ELIMINATE: "Teloitus", Type.ESCAPE: "Pakomatka"}

func offer(world: World, gangs: GangSystem, g: int, vehicles: VehicleSystem) -> bool:
	if active:
		return false
	if gangs.respect[g] <= -50:
		return false
	type = _pick_type(gangs, g)
	gang = g
	data = {}   # no kills or car_taken left over from the previous job
	match type:
		Type.DELIVERY:
			target = _random_road_point(world)
			time_total = 25.0 + world.buildings.size() * 0.0 + target.distance_to(_player_ref_pos(world)) / 140.0
			reward = 400 + int(target.distance_to(_player_ref_pos(world)) / 10)
			mission_text = "%s: vie paketti %s" % [GangSystem.NAMES[g], _fmt(target)]
		Type.THEFT:
			# spawn a marked sports car somewhere
			var p := _random_road_point(world)
			_spawn_mission_car(world, vehicles, p)
			data["car_pos"] = p
			target = _random_road_point(world)
			time_total = 60.0 + p.distance_to(target) / 120.0
			reward = 900
			mission_text = "%s: varasta keltainen urheiluauto ja vie se %s" % [GangSystem.NAMES[g], _fmt(target)]
		Type.ELIMINATE:
			var rival := (g + 1 + rng.randi_range(0, GangSystem.COUNT - 2)) % GangSystem.COUNT
			target = _random_territory_point(world, gangs, rival)
			data["rival"] = rival
			data["needed"] = 3
			time_total = 100.0
			reward = 800
			mission_text = "%s: tapa 3 %s Jengi -jäsentä %s" % [GangSystem.NAMES[g], GangSystem.NAMES[rival], _fmt(target)]
		Type.ESCAPE:
			target = Vector2.ZERO
			time_total = 60.0
			reward = 1000
			mission_text = "%s: pako poliisilta 60 sekuntia!" % GangSystem.NAMES[g]
	stage = Stage.ACTIVE
	time_left = time_total
	active = true
	return true

func _spawn_mission_car(world: World, vehicles: VehicleSystem, p: Vector2) -> void:
	for old in vehicles.cars:
		old.erase("mission_car")
	var car := vehicles._new_car(p, 0.0, "sports", Color.GOLD, true)
	car.speed = 200.0
	car.mission_car = true
	vehicles._attach_to_graph(car, world)
	vehicles.cars.append(car)

func _pick_type(gangs: GangSystem, g: int) -> Type:
	var r := rng.randf()
	if gangs.respect[g] >= 30 and r < 0.3:
		return Type.ELIMINATE
	if r < 0.45:
		return Type.DELIVERY
	if r < 0.75:
		return Type.THEFT
	return Type.ESCAPE

func _random_road_point(world: World) -> Vector2:
	for attempt in 30:
		var i := rng.randi_range(0, World.N)
		var j := rng.randi_range(0, World.N)
		var p := Vector2(i * World.BLOCK + World.ROAD * 0.5, j * World.BLOCK + World.ROAD * 0.5)
		if not world.blocked(p, 20):
			return p
	return Vector2(World.SIZE * 0.5, World.SIZE * 0.5)

func _random_territory_point(world: World, gangs: GangSystem, g: int) -> Vector2:
	# never put the target in water or inside a building (swamp ponds, etc.)
	var cells: Array = gangs.territory_cells[g]
	for attempt in 12:
		var cell: Vector2i = cells.pick_random()
		var r := world.cell_rect(cell)
		var p := r.get_center() + Vector2(rng.randf_range(-50, 50), rng.randf_range(-50, 50))
		if not world.blocked(p, 16):
			return p
	var cell2: Vector2i = cells[0]
	return world.nearest_safe_point(world.cell_rect(cell2).get_center(), 16)

func _player_ref_pos(world: World) -> Vector2:
	# fallback used before player pos is known; main passes real pos via set_player_pos
	return player_pos

var player_pos := Vector2(240, 240)

func set_player_pos(p: Vector2) -> void:
	player_pos = p

func _fmt(p: Vector2) -> String:
	return "(%.0f, %.0f)" % [p.x, p.y]

## Called every frame by main. Returns event string or "".
func update(delta: float, world: World, gangs: GangSystem, vehicles: VehicleSystem,
		peds: PedestrianSystem, police: PoliceSystem, player_car: int, player_pos: Vector2) -> String:
	set_player_pos(player_pos)
	if stage != Stage.ACTIVE:
		return ""
	time_left -= delta
	match type:
		Type.DELIVERY:
			if player_pos.distance_to(target) < 70:
				return _finish(world, gangs, true)
		Type.THEFT:
			# after loading a save the car does not exist yet: create it again
			if _mission_car_index(vehicles) < 0:
				_spawn_mission_car(world, vehicles, _random_road_point(world))
				data["car_taken"] = false
				mission_text = "%s: varasta keltainen urheiluauto ja vie se %s" % [GangSystem.NAMES[gang], _fmt(target)]
			if data.get("car_taken", false):
				# find the mission car: it may now be player-driven
				var mi := _mission_car_index(vehicles)
				if mi >= 0 and mi == player_car and vehicles.cars[mi].pos.distance_to(target) < 80:
					return _finish(world, gangs, true)
			else:
				var mi := _mission_car_index(vehicles)
				if mi >= 0 and player_car == mi:
					data["car_taken"] = true
					mission_text = "Viety! Toimita auto kohteeseen %s" % _fmt(target)
		Type.ELIMINATE:
			var kills := int(data.get("kills", 0))
			if kills >= int(data.get("needed", 3)):
				return _finish(world, gangs, true)
		Type.ESCAPE:
			if police.stars() == 0:
				return _finish(world, gangs, true)
	if time_left <= 0:
		return _finish(world, gangs, false)
	return ""

func _mission_car_index(vehicles: VehicleSystem) -> int:
	for i in vehicles.cars.size():
		if vehicles.cars[i].get("mission_car", false):
			return i
	return -1

func on_gang_member_killed(world: World, gangs: GangSystem, kind: String, ped_gang: int) -> void:
	if stage == Stage.ACTIVE and type == Type.ELIMINATE and kind == "gang" and ped_gang == int(data.get("rival", -1)):
		data["kills"] = int(data.get("kills", 0)) + 1

func on_car_stolen(vehicles: VehicleSystem, idx: int) -> void:
	if idx >= 0 and vehicles.cars[idx].get("mission_car", false):
		data["car_taken"] = true

func _finish(world: World, gangs: GangSystem, success: bool) -> String:
	var msg := ""
	if success:
		gangs.add(gang, 15)
		gangs.add((gang + 1) % GangSystem.COUNT, -8)
		completed += 1
		msg = "Keikka valmis! +%d $" % reward
	else:
		gangs.add(gang, -6)
		msg = "Keikka epäonnistui."
	stage = Stage.DONE if success else Stage.FAILED
	active = false
	return msg

func serialize() -> Dictionary:
	if stage != Stage.ACTIVE:
		return {}
	return {"type": type, "gang": gang, "target": [target.x, target.y],
		"time_left": time_left, "time_total": time_total, "reward": reward, "data": data}

func deserialize(d: Dictionary) -> void:
	if d.is_empty():
		stage = Stage.NONE
		active = false
		data = {}
		return
	type = int(d.type); gang = int(d.gang)
	target = Vector2(d.target[0], d.target[1])
	time_left = d.time_left; time_total = d.time_total; reward = d.reward; data = d.data
	stage = Stage.ACTIVE; active = true
	mission_text = "%s: %s %s" % [GangSystem.NAMES[gang], TYPE_NAMES[type], _fmt(target)]

func draw(c: CanvasItem, view: Rect2, player_pos: Vector2) -> void:
	if stage != Stage.ACTIVE:
		return
	if type == Type.ESCAPE:
		return
	if view.grow(200).has_point(target):
		var pulse := 0.25 + 0.15 * sin(Time.get_ticks_msec() / 200.0)
		c.draw_circle(target, 60, Color(0, 1, 0.4, pulse))
		c.draw_circle(target, 10, Color(0, 1, 0.4, 0.8))
		# direction arrow
		var dir := player_pos.direction_to(target)
		c.draw_line(player_pos + dir * 40, target, Color(0, 1, 0.4, 0.35), 3)