class_name LootPreviews
extends RefCounted

## A LootPreview under every loot container on screen with anything in it,
## and under every vault chest, empty or not: the web client's
## renderLootPreviews, driven by EntityOverlay each frame.
##
## Every container, not just the one at your feet -- the web walks all of
## `gameState.lootContainers` and culls only what is well off the screen,
## so a bag across the room shows its contents before you walk to it, and
## the one you stand on shows them under it as well as in the bag panel.
## The anchor is the bag's tile's bottom-middle (the wire carries no size,
## so the web's `loot.size || tileSize` is always the tile), pushed through
## the camera and rounded. In 2.5D, where the bag stands up centred on its tile,
## it is that far straight down the screen from the tile's centre instead (see
## EntityOverlay._place_under). The "lootBagPreview" switch turns the lot off.

const SETTING := "loot_preview"
## How far off the screen, in screen pixels, a bag still gets its grid.
const MARGIN := 80.0

var shown := 0

var _root: Control
var _pool: ControlPool


func _init(root: Control) -> void:
	_root = root
	_pool = ControlPool.new(root, func() -> Control: return LootPreview.new())


## `under` (2.5D only) takes a world point and a world distance to the screen
## point that far straight down the screen from it, or null off camera.
func show_all(state: RealmState, content: GameData, to_screen: Transform2D, screen_size: Vector2,
		under := Callable()) -> void:
	shown = 0
	if state != null and state.settings.is_on(SETTING):
		var on_screen := Rect2(Vector2.ZERO, screen_size).grow(MARGIN)
		for id in state.entities.containers:
			_show(id, state, content, to_screen, on_screen, under)
	_pool.sweep()


func size() -> int:
	return _pool.size()


func preview(id: int) -> LootPreview:
	return _pool._live.get(id)


func preview_parent() -> Control:
	return _root


## Under the container's art: `drop` world pixels below its tile's centre.
static func anchor(to_screen: Transform2D, position: Vector2,
		drop := float(GameConstants.TILE_SIZE) / 2.0) -> Vector2:
	var half := float(GameConstants.TILE_SIZE) / 2.0
	return EntityOverlay.screen(to_screen, position + Vector2(half, half + drop))


func _show(id: int, state: RealmState, content: GameData, to_screen: Transform2D, on_screen: Rect2,
		under: Callable) -> void:
	var container: Dictionary = state.entities.containers[id]
	var chest := LootArt.is_chest(container)
	var items := LootPreview.shown_items(container.get("items", []))
	if items.is_empty() and not chest:
		return
	var position := state.entities.render_position(container)
	var drop := LootArt.drop(content, container)
	var at := anchor(to_screen, position, drop)
	if under.is_valid():
		var half := float(GameConstants.TILE_SIZE) / 2.0
		var placed: Variant = under.call(position + Vector2(half, half), drop)
		if not placed is Vector2:
			return
		at = placed
	# A grave's name hangs right under it; its items go under the name.
	if not (container.get("grave", {}) as Dictionary).is_empty():
		at += Vector2(0.0, FloatingLabels.caption_room())
	if not on_screen.has_point(at):
		return
	var grid: LootPreview = _pool.acquire(id)
	# Rebuild the grid only when its contents changed; most frames just reposition.
	if chest:
		var slots: Array = container.get("items", [])
		if grid.needs_fill(id, _chest_sig(slots)):
			grid.show_slots(chest_textures(slots, content))
	else:
		if grid.needs_fill(id, _items_sig(items)):
			grid.show_items(items.map(func(item: Dictionary) -> Texture2D: return _texture(item, content)))
	grid.place(at)
	shown += 1


## The shown items' ids, in order: a bag's whole preview signature.
static func _items_sig(items: Array) -> PackedInt32Array:
	var sig := PackedInt32Array()
	for item in items:
		sig.append(int(item.get("itemId", -1)))
	return sig


## Each chest slot's item id, -1 where empty: the chest's preview signature.
static func _chest_sig(items: Array) -> PackedInt32Array:
	var sig := PackedInt32Array()
	for i in Inventory.LOOT_SIZE:
		var item: Variant = items[i] if i < items.size() else null
		sig.append(int(item.get("itemId", -1)) if Inventory.holds(item) else -1)
	return sig


## One a chest slot, null where the slot is empty.
static func chest_textures(items: Array, content: GameData) -> Array:
	var textures := []
	for i in Inventory.LOOT_SIZE:
		var item: Variant = items[i] if i < items.size() else null
		textures.append(_texture(item, content) if Inventory.holds(item) else null)
	return textures


static func _texture(item: Dictionary, content: GameData) -> Texture2D:
	return content.item_texture(int(item.get("itemId", -1))) if content != null else null
