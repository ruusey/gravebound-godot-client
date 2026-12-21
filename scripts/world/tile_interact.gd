class_name TileInteract
extends RefCounted

## The forge, the fame store, the potion shelves: the tiles you use with F.
##
## The nearest tile with an `interactionType`, on either layer, no further than
## REACH_TILES from the player's centre to the tile's centre. That is also the
## server's check (ServerForgeHelper.TILE_INTERACT_REACH); it refuses anything
## further with a log line and nothing the client can see. The five-by-five
## window keeps a tile exactly at the reach on a tile boundary in the search.

const WINDOW := 2
const REACH_TILES := 1.5


## {tile_x, tile_y, type, name}, or {} when nothing is in reach. `position` is the
## player's centre.
static func nearest(tiles: TileMapState, content: GameData, position: Vector2) -> Dictionary:
	if content == null:
		return {}
	var size := float(GameConstants.TILE_SIZE)
	var px := floori(position.x / size)
	var py := floori(position.y / size)
	var found := {}
	var best := REACH_TILES * REACH_TILES * size * size
	for dy in range(-WINDOW, WINDOW + 1):
		for dx in range(-WINDOW, WINDOW + 1):
			var tx := px + dx
			var ty := py + dy
			if tx < 0 or ty < 0:
				continue
			for layer in [GameConstants.COLLISION_LAYER, TileMapState.BASE_LAYER]:
				var definition: Dictionary = content.tiles.get(tiles.tile_at(layer, tx, ty), {})
				# Every shipped tile carries the key, null on all but the few that
				# matter, and str(null) is "<null>", not "".
				var kind: Variant = definition.get("interactionType")
				if kind == null or str(kind) == "":
					continue
				var d2 := position.distance_squared_to(Vector2((tx + 0.5) * size, (ty + 0.5) * size))
				if d2 <= best:
					best = d2
					found = {"tile_x": tx, "tile_y": ty, "type": str(kind),
						"name": _text(definition.get("name"), str(kind)),
						"description": _text(definition.get("description")),
						"label": _text(definition.get("label"))}
	return found


## A model field is often present-but-null; str(null) is "<null>", so null and
## absent both collapse to the fallback.
static func _text(value: Variant, fallback: String = "") -> String:
	return fallback if value == null else str(value)


## What the prompt says, in the web client's words. `guild_name` is the
## player's own guild, "" when they have none.
static func verb(candidate: Dictionary, guild_name := "") -> String:
	match str(candidate.get("type", "")):
		"create_guild":
			if guild_name != "":
				return TranslationServer.translate("Your Guild: %s") % guild_name
			return TranslationServer.translate("Create Guild")
		"guild_roster": return TranslationServer.translate("Open Guild Roster")
		"guild_edit_hall": return TranslationServer.translate("Edit Guild Hall")
		"forge": return TranslationServer.translate("Use Forge")
		"fame_store": return TranslationServer.translate("Open Fame Store")
		"alchemist": return TranslationServer.translate("Visit the Alchemist")
		"wardrobe": return TranslationServer.translate("Open Wardrobe")
		"potion_storage": return TranslationServer.translate("Open Potion Storage")
		"guild_potion_storage": return TranslationServer.translate("Open Guild Potion Storage")
		"exchange_market": return TranslationServer.translate("Open Exchange Market")
		"market_vault": return TranslationServer.translate("Open Market Vault")
		"arena": return TranslationServer.translate("Enter the Colosseum")
		"display_text": return TranslationServer.translate("Read")
		"vault_chest": return TranslationServer.translate("Buy Chests")
	var label := str(candidate.get("label", ""))
	return TranslationServer.translate("Use %s") % (label if label != "" else candidate.get("name", ""))
