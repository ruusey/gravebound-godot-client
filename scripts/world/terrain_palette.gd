class_name TerrainPalette
extends RefCounted

## A tile group's ground and decoration tiles that exist in the content, with their
## rarities and tall flags read once rather than per cell.

var ground := PackedInt32Array()
var ground_rarity := PackedFloat32Array()
var ground_tall := PackedByteArray()
## The group's first flat ground tile, laid under tall ground art.
var flat_floor := 0
var decorations := PackedInt32Array()
var decoration_rarity := PackedFloat32Array()


func _init(group: Dictionary, content: GameData) -> void:
	var rarities: Dictionary = group.get("rarities", {})
	for id in group.get("tileIds", []):
		var tile_id := int(id)
		if not content.tiles.has(tile_id):
			continue
		var tall := _is_tall(content.tiles[tile_id])
		ground.append(tile_id)
		ground_rarity.append(float(rarities.get(str(tile_id), 1.0)))
		ground_tall.append(1 if tall else 0)
		if not tall and flat_floor == 0:
			flat_floor = tile_id
	for id in group.get("decorationTileIds", []):
		var tile_id := int(id)
		if content.tiles.has(tile_id):
			decorations.append(tile_id)
			decoration_rarity.append(float(rarities.get(str(tile_id), 0.0)))


static func _is_tall(definition: Dictionary) -> bool:
	var size := int(definition.get("spriteSize", 8))
	if size <= 0:
		size = 8
	return int(definition.get("spriteHeight", 0)) > size
