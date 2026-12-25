class_name SaveSystem
extends RefCounted
## Reliable JSON save/load to user://.

const SAVE_PATH := "user://newhaven_save.json"
const SAVE_VERSION := 1

static func save(player: PlayerState, world: World, gangs: GangSystem,
		police: PoliceSystem, missions: MissionSystem, day_time: float,
		players: Array = [], active_idx: int = 0) -> bool:
	var data := {
		"version": SAVE_VERSION,
		"timestamp": Time.get_datetime_string_from_system(),
		"player": player.serialize(),
		"respect": gangs.respect,
		"heat": police.heat,
		"mission": missions.serialize(),
		"day_time": day_time,
	}
	# stage 2: keep both protagonists (position, money, health, wanted level)
	if players.size() >= 2:
		var plist: Array = []
		for pl in players:
			plist.append(pl.serialize())
		data["players"] = plist
		data["active"] = active_idx
		data["heats"] = police.heats.duplicate()
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		push_error("Save failed: %s" % FileAccess.get_open_error())
		return false
	f.store_string(JSON.stringify(data))
	f.close()
	return true

static func load_game(player: PlayerState, gangs: GangSystem,
		police: PoliceSystem, missions: MissionSystem, world: World = null,
		players: Array = []) -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {}
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return {}
	var data: Dictionary = parsed
	if int(data.get("version", 0)) != SAVE_VERSION:
		return {}
	var plist: Array = data.get("players", [])
	if players.size() >= 2 and plist.size() >= players.size():
		# stage 2 save: restore every protagonist, then rescue bad positions
		for i in players.size():
			players[i].deserialize(plist[i])
			_rescue(players[i], world)
	else:
		# legacy single-character save still loads
		player.deserialize(data.player)
		_rescue(player, world)
	for i in GangSystem.COUNT:
		gangs.respect[i] = int(data.respect[i])
	if data.has("heats"):
		police.heats = data["heats"]
	else:
		police.heats = [data.get("heat", 0.0), 0.0]
	police.active_idx = clampi(int(data.get("active", 0)), 0, maxi(police.heats.size() - 1, 0))
	missions.deserialize(data.mission)
	return data

## rescue old saves: never leave a character in water or inside a wall
static func _rescue(p: PlayerState, world: World) -> void:
	if world == null:
		return
	var q: Vector2 = p.pos
	if world.is_water(q) or world.blocked(q, 10):
		p.pos = world.nearest_safe_point(q, 10)

static func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)