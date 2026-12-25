class_name HUD
extends CanvasLayer
## HUD: money/health/wanted/weapons, message line, minimap, day-night overlay.

var world: World
var player: PlayerState
var gangs: GangSystem
var police: PoliceSystem
var missions: MissionSystem
var vehicles: VehicleSystem
var peds: PedestrianSystem

var info_label: Label
var message_label: Label
var minimap: Control
var night_rect: ColorRect
var message_time := 0.0

func setup(w: World, p: PlayerState, g: GangSystem, pol: PoliceSystem, m: MissionSystem,
		v: VehicleSystem, ped: PedestrianSystem) -> void:
	world = w; player = p; gangs = g; police = pol; missions = m; vehicles = v; peds = ped
	layer = 10
	night_rect = ColorRect.new()
	night_rect.color = Color(0.02, 0.03, 0.1, 0)
	night_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	night_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(night_rect)
	info_label = Label.new()
	info_label.position = Vector2(16, 12)
	info_label.add_theme_font_size_override("font_size", 18)
	info_label.add_theme_color_override("font_outline_color", Color.BLACK)
	info_label.add_theme_constant_override("outline_size", 6)
	add_child(info_label)
	message_label = Label.new()
	message_label.position = Vector2(16, 150)
	message_label.add_theme_font_size_override("font_size", 20)
	message_label.add_theme_color_override("font_color", Color.GOLD)
	message_label.add_theme_color_override("font_outline_color", Color.BLACK)
	message_label.add_theme_constant_override("outline_size", 6)
	add_child(message_label)
	minimap = Control.new()
	minimap.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	minimap.offset_left = -252
	minimap.offset_top = -252
	minimap.offset_right = -12
	minimap.offset_bottom = -12
	minimap.draw.connect(_draw_minimap)
	add_child(minimap)

func show_message(msg: String, duration := 4.0) -> void:
	message_label.text = msg
	message_time = duration

func update(delta: float, night: float) -> void:
	night_rect.color = Color(0.02, 0.03, 0.12, night * 0.45)
	if message_time > 0:
		message_time -= delta
		if message_time <= 0:
			message_label.text = ""
	var stars := "★".repeat(police.stars()) if police.stars() > 0 else "-"
	var ammo: int = player.weapons.get(player.current_weapon, 0)
	info_label.text = "%d $    Kunto %d    %s\n%s — %s (%d)\n%s" % [
		player.money, int(player.hp), stars,
		player.char_name, player.current_weapon, ammo,
		"WASD liiku | F auto | T vaihda hahmo | E toiminto | Hiiri ampuu | 1-4 ase | F5 tallenna | F9 lataa | R sade"
	]
	minimap.queue_redraw()

func _draw_minimap() -> void:
	if world == null:
		return
	var size := minimap.size
	var scale := size.y / World.TOTAL_H
	var c := minimap
	c.draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.05, 0.08, 0.92))
	# coast: sand strip and ocean
	c.draw_rect(Rect2(0, World.SIZE * scale, size.x, World.BEACH_H * scale), Color(0.72, 0.64, 0.44, 0.9))
	c.draw_rect(Rect2(0, World.OCEAN_Y * scale, size.x, (World.TOTAL_H - World.OCEAN_Y) * scale), Color(0.10, 0.30, 0.48, 0.95))
	# roads
	for i in World.N + 1:
		var m := (i * World.BLOCK + World.ROAD * 0.5) * scale
		c.draw_line(Vector2(m, 0), Vector2(m, World.SIZE * scale), Color(0.35, 0.35, 0.4), 2)
		c.draw_line(Vector2(0, m), Vector2(World.SIZE * scale, m), Color(0.35, 0.35, 0.4), 2)
	# swamp ponds
	for pond in world.ponds:
		c.draw_rect(Rect2(pond.position * scale, pond.size * scale), Color(0.12, 0.24, 0.22))
	# piers over the ocean
	for pier in world.piers:
		c.draw_rect(Rect2(pier.position * scale, pier.size * scale), Color(0.38, 0.27, 0.18))
	# gang territories
	for g in GangSystem.COUNT:
		for cell in gangs.territory_cells[g]:
			var r := world.cell_rect(cell as Vector2i)
			c.draw_rect(Rect2(r.position * scale, r.size * scale), GangSystem.COLORS[g] * Color(1, 1, 1, 0.18))
	# buildings
	for b in world.buildings:
		c.draw_rect(Rect2(b.position * scale, b.size * scale), Color(0.25, 0.25, 0.3))
	# police
	for car in vehicles.cars:
		if car.type == "police":
			c.draw_circle(car.pos * scale, 3, Color.RED)
	for cop in police.cops_on_foot:
		c.draw_circle(cop.pos * scale, 2.5, Color.CRIMSON)
	# mission target
	if missions.stage == MissionSystem.Stage.ACTIVE and missions.type != MissionSystem.Type.ESCAPE:
		c.draw_circle(missions.target * scale, 5, Color.LIME)
	# player
	c.draw_circle(player.pos * scale, 4, Color.WHITE)
	c.draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.4), false, 2.0)