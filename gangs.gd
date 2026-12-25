class_name GangSystem
extends RefCounted
## Gang territories, respect levels and territory queries.

const NAMES := ["Satama", "Neon", "Romu", "Torni", "Kanava", "Tehdas", "Yö"]
const COLORS := [Color.DODGER_BLUE, Color.HOT_PINK, Color.ORANGE, Color.GOLD, Color.AQUA, Color.FIREBRICK, Color.MEDIUM_PURPLE]
const COUNT := 7

var respect := [0, 0, 0, 0, 0, 0, 0]
var territory_cells := []          # Array[Array[Vector2i]]
var booths := []                   # Array[Dictionary] {pos, gang}

func setup(world: World) -> void:
	territory_cells.clear(); booths.clear()
	for g in COUNT:
		var cells: Array[Vector2i] = []
		# each gang owns a spread of cells: deterministic but non-trivial layout
		for k in 4:
			var cx := (g * 3 + k * 2 + 1) % World.N
			var cy := (g * 5 + k * 3 + 2) % World.N
			var cell := Vector2i(cx, cy)
			if cell not in cells:
				cells.append(cell)
		territory_cells.append(cells)
		var c: Vector2i = cells[0]
		var r := world.cell_rect(c)
		booths.append({"pos": r.position + Vector2(20, 20), "gang": g})

func gang_of_cell(cell: Vector2i) -> int:
	for g in COUNT:
		if cell in territory_cells[g]:
			return g
	return -1

func is_in_territory(p: Vector2, world: World, g: int) -> bool:
	for c in territory_cells[g]:
		if world.cell_rect(c).grow(ROAD_MARGIN()).has_point(p):
			return true
	return false

func ROAD_MARGIN() -> float:
	return World.ROAD * 0.5

func hostile(g: int) -> bool:
	return respect[g] <= -40

func add(g: int, amount: int) -> void:
	respect[g] = clampi(respect[g] + amount, -100, 100)

func draw_territory(c: CanvasItem, world: World, view: Rect2) -> void:
	for g in COUNT:
		for cell in territory_cells[g]:
			var r := world.cell_rect(cell as Vector2i)
			if r.intersects(view):
				c.draw_rect(r, COLORS[g] * Color(1, 1, 1, 0.06))