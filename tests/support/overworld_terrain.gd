class_name TestOverworldTerrain
extends RefCounted

## A small NOISE_2D terrain over the shared fixture's tiles and enemies: a
## highland band of swamp with tall walls and anvils, a grass shore, and the sea.

const GRASS := 1
const SWAMP := 3
const TALL_WALL := 6
const ANVIL := 9
const WATER := 10


static func terrain() -> Dictionary:
	return {
		"terrainId": 23, "name": "Fixture Overworld", "biomeMode": "NOISE_2D",
		"width": 128, "height": 128, "tileSize": 32,
		"seaLevel": 0.25, "islandStrength": 0.62, "waterTileId": WATER, "enemyDensity": 0.02,
		"tileGroups": [
			{"ordinal": 0, "name": "Beach", "tileIds": [GRASS], "rarities": {"1": 1.0},
				"decorationTileIds": []},
			{"ordinal": 1, "name": "Highlands", "tileIds": [SWAMP, TALL_WALL],
				"rarities": {"3": 1.0, "6": 0.2, "9": 0.05}, "decorationTileIds": [ANVIL]},
		],
		"enemyGroups": [{"ordinal": 0, "enemyIds": [1]}, {"ordinal": 1, "enemyIds": [2]},
			{"ordinal": 9, "enemyIds": []}],
		"zones": [
			{"zoneId": "highlands", "bandWeight": 0.5, "tileGroupOrdinal": 1, "enemyGroupOrdinal": 1},
			{"zoneId": "beach", "bandWeight": 0.5, "tileGroupOrdinal": 0, "enemyGroupOrdinal": 0},
			{"zoneId": "water", "tileGroupOrdinal": 0, "enemyGroupOrdinal": 9},
		],
	}
