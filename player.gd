class_name PlayerState
extends RefCounted
## Player: position, health, money, weapons, ammo, vehicle possession.

const WEAPONS := ["nyrkit", "pistooli", "konepistooli", "hauletti"]
const WEAPON_AMMO_MAX := {"pistooli": 60, "konepistooli": 120, "hauletti": 24}
const WEAPON_DMG := {"pistooli": 15.0, "konepistooli": 8.0, "hauletti": 34.0}
const FIRE_RATE := {"pistooli": 0.25, "konepistooli": 0.09, "hauletti": 0.7}

var pos := Vector2(240, 240)
var angle := 0.0
var hp := 100.0
var money := 500
var weapons := {"pistooli": 30}
var current_weapon := "pistooli"
var fire_cool := 0.0
var in_car := -1            # index into VehicleSystem.cars, -1 = on foot
var speed := 0.0            # current movement speed (for ped AI reactions)
var stats := {"kills": 0, "missions": 0, "cars_stolen": 0, "deaths": 0}
# per-character identity and look (stage 2: two protagonists)
var char_id := 0
var char_name := "Aalto"
var shirt := Color(0.1, 0.65, 0.85)   # body/jacket colour
var hair := Color(0.95, 0.85, 0.4)    # hair colour

func reset(id: int = 0) -> void:
	# each protagonist has their own identity, look and spawn point
	char_id = id
	if id == 0:
		char_name = "Aalto"
		shirt = Color(0.1, 0.65, 0.85)   # surfer aqua
		hair = Color(0.95, 0.85, 0.4)    # blond
		# spawn on the beach promenade, south of the city grid
		pos = Vector2(World.SIZE * 0.5, World.SIZE + World.BEACH_H * 0.45)
	else:
		char_name = "Zara"
		shirt = Color(0.95, 0.15, 0.55)  # downtown hot pink
		hair = Color(0.12, 0.1, 0.14)    # black
		# spawn at a downtown intersection (dry land by construction)
		pos = Vector2(World.BLOCK * 2 + World.ROAD * 0.5, World.BLOCK * 3 + World.ROAD * 0.5)
	hp = 100.0
	money = 500
	weapons = {"pistooli": 30}
	current_weapon = "pistooli"
	in_car = -1
	stats = {"kills": 0, "missions": 0, "cars_stolen": 0, "deaths": 0}

static func can_switch(stars: int) -> bool:
	# you cannot swap characters while the police are chasing you
	return stars <= 0

func can_fire() -> bool:
	return fire_cool <= 0 and current_weapon != "nyrkit" and weapons.get(current_weapon, 0) > 0

func use_ammo() -> void:
	weapons[current_weapon] = weapons.get(current_weapon, 0) - 1

func add_weapon(w: String, ammo: int) -> void:
	weapons[w] = weapons.get(w, 0) + ammo
	current_weapon = w

func damage(amount: float) -> void:
	hp -= amount

func heal(amount: float) -> void:
	hp = minf(hp + amount, 100.0)

func draw(c: CanvasItem, night: float) -> void:
	PlayerState.draw_person(c, pos, angle, shirt, hair, speed > 5.0, current_weapon != "nyrkit")
	var dir := Vector2.from_angle(angle)
	# marker so the active character is easy to find
	c.draw_arc(pos, 20.0, 0.0, TAU, 24, Color(1, 1, 1, 0.45), 1.5)
	if fire_cool > 0.9 * FIRE_RATE.get(current_weapon, 0.25):
		c.draw_circle(pos + dir * 30, 6, Color(1, 0.9, 0.4, 0.8))

# top-down person, drawn facing +x and rotated to the walking direction
static func draw_person(c: CanvasItem, at: Vector2, facing: float, top: Color, hair_col: Color, moving: bool, armed: bool) -> void:
	var step := sin(Time.get_ticks_msec() / 90.0 + at.x * 0.1) * 5.0 if moving else 0.0
	var skin := Color(0.91, 0.72, 0.57)
	c.draw_circle(at + Vector2(4, 5), 12.0, Color(0, 0, 0, 0.3))
	c.draw_set_transform(at, facing, Vector2(1.45, 1.45))
	# shoes and legs
	for side in [-1.0, 1.0]:
		var fx: float = step * side
		c.draw_line(Vector2(0, side * 3.5), Vector2(fx, side * 3.5), Color(0.18, 0.2, 0.3), 4.5)
		c.draw_circle(Vector2(fx + 1.5, side * 3.5), 2.6, Color(0.1, 0.08, 0.07))
	# arms and hands
	for side in [-1.0, 1.0]:
		var hand := Vector2(-step * side * 0.8, side * 9.5)
		if armed and side > 0.0:
			hand = Vector2(9.0, 3.0)
		c.draw_line(Vector2(0, side * 7.0), hand, top.darkened(0.2), 3.5)
		c.draw_circle(hand, 2.0, skin)
	if armed:
		c.draw_line(Vector2(9, 3), Vector2(17, 3), Color(0.08, 0.08, 0.08), 3.0)
	# shoulders (ellipse), head and hair
	var torso := PackedVector2Array()
	for k in 14:
		var a := k * TAU / 14.0
		torso.append(Vector2(cos(a) * 5.5, sin(a) * 9.0))
	c.draw_colored_polygon(torso, top)
	c.draw_circle(Vector2(1.0, 0), 4.8, skin)
	c.draw_circle(Vector2(-0.3, 0), 4.6, hair_col)
	c.draw_set_transform(Vector2.ZERO)

func serialize() -> Dictionary:
	return {"pos": [pos.x, pos.y], "hp": hp, "money": money, "weapons": weapons,
		"current_weapon": current_weapon, "stats": stats}

func deserialize(d: Dictionary) -> void:
	pos = Vector2(d.pos[0], d.pos[1])
	hp = d.hp; money = d.money; weapons = d.weapons
	current_weapon = d.current_weapon; stats = d.stats
	in_car = -1   # cars are not saved, so always load on foot