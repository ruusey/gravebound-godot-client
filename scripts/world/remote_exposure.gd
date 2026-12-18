class_name RemoteExposure
extends RefCounted

## Exposure meters for the players other clients move, so they sink into a sinking
## tile as we do. The server keeps each player's meter but never sends it; a copy
## stepped at the server's tick rate from where each one is drawn builds and drains
## along the same curve, a render delay behind theirs.

## The most ticks one frame catches up on, so a long hitch does not replay seconds of
## standing still in one go.
const MAX_STEPS := 64


## Steps every remote player's meter by `delta` seconds at where they are drawn now.
static func advance(entities: EntityRegistry, tiles: TileMapState, local_id: int, delta: float) -> void:
	for id in entities.players:
		if id == local_id:
			continue
		var player: Dictionary = entities.players[id]
		if player["snaps"].is_empty():
			continue
		if not player.has("exposure"):
			player["exposure"] = ExposureMeter.new()
			player["exposure_carry"] = 0.0
		var carry: float = player["exposure_carry"] + delta * GameConstants.TICK_RATE
		player["exposure_carry"] = carry - floorf(carry)
		var meter: ExposureMeter = player["exposure"]
		var at := entities.render_position(player)
		for step in mini(int(carry), MAX_STEPS):
			tiles.step_exposure(meter, at, GameConstants.PLAYER_SIZE)
