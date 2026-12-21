class_name AlchemistRules
extends RefCounted

## What a store's Transmute and Rework will do, before anything is sent.
##
## ServerAlchemistHelper mirrored: it refuses with a SYSTEM line, so the panel says the
## first reason here instead. Transmute takes two of the same item at the same rarity and
## gives one of the next rarity with a new affix, for free; crystals and a gem on either are
## lost. Rework re-rolls an item's affix for the store's reworkBaseFame plus
## reworkFamePerRarity times its rarity (Mundane 0). Both are switched on per store in
## `stores.json`.

## AlchemistActionPacket actions.
const TRANSMUTE := 0
const REWORK := 1
const LEGENDARY := 5


static func offers_transmute(store: Dictionary) -> bool:
	return bool(store.get("transmute", false))


static func offers_rework(store: Dictionary) -> bool:
	return bool(store.get("rework", false))


static func rework_cost(store: Dictionary, item: Dictionary) -> int:
	return int(store.get("reworkBaseFame", 0)) + int(store.get("reworkFamePerRarity", 0)) * ForgeRules.rarity(item)


## The first reason a transmute would be refused, or "".
static func transmute_problem(first: Dictionary, second: Dictionary) -> String:
	if not Inventory.holds(first) or not Inventory.holds(second):
		return "Place two of the same item."
	if not ForgeRules.is_equipment(first) or not ForgeRules.is_equipment(second):
		return "Only weapons and armor can be transmuted."
	if int(first.get("itemId", -1)) != int(second.get("itemId", -2)):
		return "Transmute needs two of the same item."
	if ForgeRules.rarity(first) != ForgeRules.rarity(second):
		return "Both items must be the same rarity."
	if ForgeRules.rarity(first) >= LEGENDARY:
		return "Legendary items can't be transmuted any higher."
	return ""


## The first reason a rework would be refused, or "".
static func rework_problem(item: Dictionary, cost: int, balance: int) -> String:
	if not Inventory.holds(item):
		return "Place an item to rework."
	if not ForgeRules.is_equipment(item):
		return "Only weapons and armor can be reworked."
	if balance < cost:
		return TranslationServer.translate("Not enough fame (%s needed).") % Mastery.thousands(cost)
	return ""


## Whether a transmute would destroy crystals or a gem put into either item.
static func loses_enchantments(first: Dictionary, second: Dictionary) -> bool:
	return ForgeRules.can_disenchant(first) or ForgeRules.can_disenchant(second)


## "Legendary Iron Sword": what a transmute of `item` makes.
static func transmuted_name(item: Dictionary) -> String:
	var next := mini(ForgeRules.rarity(item) + 1, LEGENDARY)
	return "%s %s" % [TranslationServer.translate(ItemTooltip.RARITY_NAMES[next]), ServerText.of(str(item.get("name", "?")))]
