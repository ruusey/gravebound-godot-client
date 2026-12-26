class_name GemCatalog
extends RefCounted

## What each gemstone does, where it fits, and what it does to a shot --
## the server's GemstoneRegistry as the web client's tables spell it
## (game.js GEMSTONE_DESCRIPTIONS, GEM_SOCKET_SLOTS, GEM_SHOT_EFFECTS). The
## names are ForgeRules.GEM_NAMES. Keyed by gemstoneType; 0 is no gem.

const DESCRIPTIONS := {
	1: "A hit taken from full health deals only half; the rest is banked. Further hits bank half too and restart the 10s timer. Basic attacks siphon 3% of damage dealt off the bank; what is left when the timer runs out lands. With nothing banked, heals 0.1% of damage dealt.",
	2: "+20% chance per shot to deal triple damage.",
	3: "Splits your basic attack into 2 spread projectiles at 75% damage each.",
	4: "Each basic attack hit adds a stack of venom, up to 100, and poisons for 0.6% of its damage per stack over 1s. Stacks fade 4s after your last hit.",
	5: "Basic attacks slow targets for 2s and add a stack of Freeze. At 10 stacks the next basic attack shatters them for 300% damage.",
	6: "Reflects 20% of damage taken back to enemy attackers.",
	7: "Basic attacks deal 200% damage at 70% attack speed.",
	8: "+10% Wisdom while equipped.",
	9: "+10% Speed while equipped.",
	10: "+10% Strength while equipped.",
	11: "+10% Defense while equipped.",
	12: "+10% Dexterity while equipped.",
	13: "+10% Vitality while equipped.",
	14: "+10% Max HP while equipped.",
	15: "+10% Max MP while equipped.",
	16: "Projectiles fly 30% faster. Basic attack hits arc to up to 5 nearby enemies for 10% damage each.",
}
## How long the Vampiric Gem holds banked damage before it lands: the server's BloodBank.HOLD_MS.
const BANK_HOLD_MS := 10000
## Gemstone.canSocketInto: equipment slots 0 weapon .. 4 ring. On-hit gems
## are weapon-only; scaling ones fit anywhere; thorns fits the armour.
const SOCKET_SLOTS := {
	1: [0], 2: [0], 3: [0], 4: [0], 5: [0], 6: [1, 2, 3], 7: [0],
	8: [0, 1, 2, 3, 4], 9: [0, 1, 2, 3, 4], 10: [0, 1, 2, 3, 4], 11: [0, 1, 2, 3, 4],
	12: [0, 1, 2, 3, 4], 13: [0, 1, 2, 3, 4], 14: [0, 1, 2, 3, 4], 15: [0, 1, 2, 3, 4],
	16: [0],
}
## Gemstone.modifyShot and attackSpeedMul for the gems that change a shot. The scaling gems
## are left out on purpose: their bonus is already in the stats the server
## sends, and counting it here would count it twice.
const SHOT_EFFECTS := {
	2: {"crit_pct": 20, "crit_multiplier": 3.0},
	3: {"extra_projectiles": 1, "damage_pct": -25},
	7: {"damage_pct": 100, "attack_speed": 0.7},
	16: {"projectile_speed": 1.3},
}


static func name_of(gem_type: int) -> String:
	return TranslationServer.translate(ForgeRules.GEM_NAMES[gem_type]) if ForgeRules.GEM_NAMES.has(gem_type) \
		else TranslationServer.translate("Gem %d") % gem_type


static func description(gem_type: int) -> String:
	return TranslationServer.translate(DESCRIPTIONS[gem_type]) if DESCRIPTIONS.has(gem_type) else ""


## The catalog's socketSlots when the item names them, the table's otherwise.
static func sockets(gem_type: int, definition: Dictionary) -> Array:
	var slots: Array = definition.get("socketSlots", [])
	return slots if not slots.is_empty() else SOCKET_SLOTS.get(gem_type, [])


static func shot_effect(gem_type: int) -> Dictionary:
	return SHOT_EFFECTS.get(gem_type, {})


## What a gem multiplies the weapon's fire rate by.
static func attack_speed(gem_type: int) -> float:
	return float(shot_effect(gem_type).get("attack_speed", 1.0))
