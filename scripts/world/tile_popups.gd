class_name TilePopups
extends RefCounted

## Every popup an interactive tile opens -- a store, the forge, the market, a
## guild dialog, the wardrobe, the Market Vault -- shuts once the player is more
## than REACH_TILES from the centre of the tile that opened it.
##
## F anchors the tile (anchor_tile); each popup registers how to ask whether it
## shows and how to shut it (add). watch() runs every frame. A popup the server
## opened with no tile anchored (a command, a late answer) anchors where the
## player stood when it appeared.

const REACH_TILES := TileInteract.REACH_TILES

## World-pixel centre of the anchoring tile; INF when none.
var anchor := Vector2.INF
var _popups: Array = []


## The tile the player just used.
func anchor_tile(tile_x: int, tile_y: int) -> void:
	var size := float(GameConstants.TILE_SIZE)
	anchor = Vector2((tile_x + 0.5) * size, (tile_y + 0.5) * size)


## `is_open` answers whether the popup shows; `close` shuts it.
func add(is_open: Callable, close: Callable) -> void:
	_popups.append([is_open, close])


func any_open() -> bool:
	for popup in _popups:
		if popup[0].call():
			return true
	return false


func close_all() -> void:
	for popup in _popups:
		if popup[0].call():
			popup[1].call()


## Shuts every open popup once `position` (the player's centre) is out of reach,
## and drops the anchor. True when it shut something.
func watch(position: Vector2) -> bool:
	if anchor == Vector2.INF:
		if any_open():
			anchor = position
		return false
	if position.distance_to(anchor) <= REACH_TILES * GameConstants.TILE_SIZE:
		return false
	anchor = Vector2.INF
	if not any_open():
		return false
	close_all()
	return true


func clear() -> void:
	anchor = Vector2.INF
