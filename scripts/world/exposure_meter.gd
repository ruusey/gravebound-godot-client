class_name ExposureMeter
extends RefCounted

## The local player's exposure to a speed tile with an exposure curve: which tile
## they last stood on and for how many ticks. Stepping onto a different curve tile
## starts over. Stepped once per predicted movement tick; each position ack hands
## back the server's copy as of the acked input, and the unacked inputs replay
## from it.
##
## Mirror of the server's ExposureMeter.

var tile_id := 0
var ticks := 0


func _init(start_tile_id: int = 0, start_ticks: int = 0) -> void:
	tile_id = start_tile_id
	ticks = start_ticks


## One movement tick standing on `underfoot` (-1 off the map).
func step(underfoot: int, content: GameData) -> void:
	var curve: String = content.tile_exposure_curve(underfoot) if underfoot > 0 else ""
	if curve != "":
		if underfoot != tile_id:
			ticks = 0
		tile_id = underfoot
		ticks = mini(ExposureCurve.ramp_ticks(curve), ticks + 1)
		return
	var held: String = content.tile_exposure_curve(tile_id) if tile_id > 0 else ""
	ticks = 0 if held == "" else maxi(0, ticks - ExposureCurve.drain_per_tick(held))
	if ticks == 0:
		tile_id = 0


## The ticks of exposure counted toward `tile`: 0 unless it is the tile the meter holds.
func ticks_on(tile: int) -> int:
	return ticks if tile == tile_id else 0
