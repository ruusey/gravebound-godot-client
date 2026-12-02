class_name LootArt
extends RefCounted

## What a loot container on the ground looks like: the web client's
## renderLootContainer.
##
## loot-containers.json, keyed by the container's tier, names each bag's
## sprite and whether it fills its tile or sits in the middle at half a
## tile -- a chest (tier -1) and a grave fill it, a bag does not. A tier the
## table lacks falls back: a chest to the vault chest the table gives tier -1,
## a bag to row 0 of gravebound-misc.png, one column a tier. Only the tier and
## the chest flag travel on the wire.

const CHEST_TIER := -1
## The untiered bag (server LootTier.BLACK, value 4): rendered black, so it glows
## white -- there is no black glow.
const BLACK_TIER := 4
## Every bag but the public brown one glows in its own colour so it stands out on
## the ground: the bag sprite's main colour, lightened. Tier ids are the wire's (the
## server enum's names are stale: 2 is the blue bag, 3 the green, 6 the red boosted
## one). Chests and graves are not bags and don't glow.
const GLOWS := {
	1: Color(0.71, 0.33, 0.8),    # purple, #951cb0 lightened
	2: Color(0.35, 0.67, 1.0),    # blue, #1091f6
	3: Color(0.55, 0.76, 0.33),   # green, #709b2e
	BLACK_TIER: Color(1.0, 1.0, 1.0),
	6: Color(0.86, 0.3, 0.45),    # red boosted, #b01c48
}
## Glow alpha: a gentle halo, not a flare.
const GLOW_ALPHA := 0.7
const NO_GLOW := Color(0.0, 0.0, 0.0, 0.0)
const CHEST_FALLBACK := {"spriteKey": "interior10x.png", "col": 2, "row": 1, "spriteSize": 10,
	"fullSize": true}
const BAG_SHEET := "gravebound-misc.png"
const BAG_ROW := 0
const BAG_COLUMNS := 5


static func definition(library: ContentLibrary, tier: int, is_chest: bool) -> Dictionary:
	var found: Dictionary = library.loot_containers.get(tier, {})
	if not found.is_empty():
		return found
	if is_chest or tier == CHEST_TIER:
		return CHEST_FALLBACK
	return {"spriteKey": BAG_SHEET, "row": BAG_ROW, "col": tier if tier >= 0 and tier < BAG_COLUMNS else 0,
		"fullSize": false}


## A vault chest, as the registry holds a container.
static func is_chest(container: Dictionary) -> bool:
	return bool(container.get("is_chest", false)) or int(container.get("tier", 0)) == CHEST_TIER


## The halo behind a bag on the ground, or NO_GLOW (alpha 0) for none.
static func glow(tier: int, is_chest: bool) -> Color:
	if is_chest or not GLOWS.has(tier):
		return NO_GLOW
	var colour: Color = GLOWS[tier]
	return Color(colour, GLOW_ALPHA)


## Whether it keeps facing south in the 2.5D view (loot-containers.json
## `fixedFacing`): a chest or a grave, not a bag.
static func fixed_facing(content: GameData, tier: int, is_chest: bool) -> bool:
	return bool(definition(content.library, tier, is_chest).get("fixedFacing", false))


## How deep a fixed-facing container stands (loot-containers.json `solidDepth`),
## 0 for as deep as it is wide.
static func solid_depth(content: GameData, tier: int, is_chest: bool) -> float:
	return maxf(float(definition(content.library, tier, is_chest).get("solidDepth", 0)), 0.0)


static func texture(content: GameData, tier: int, is_chest: bool) -> AtlasTexture:
	return content.sprites.atlas_for(definition(content.library, tier, is_chest))


## The rect it is drawn in: the whole tile, or half of it in the middle.
static func rect(content: GameData, position: Vector2, tier: int, is_chest: bool) -> Rect2:
	var tile := float(GameConstants.TILE_SIZE)
	if bool(definition(content.library, tier, is_chest).get("fullSize", false)):
		return Rect2(position, Vector2.ONE * tile)
	return Rect2(position + Vector2.ONE * tile / 4.0, Vector2.ONE * tile / 2.0)
