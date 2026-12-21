class_name SellOffer
extends RefCounted

## A listing the Sell dialog is putting together for an item in one of our
## vault chests (never the bag), checked the way the Exchange
## checks it (MarketRules/MarketValidation) so the common mistakes are caught
## before the round trip. The server checks again and returns a refused item to
## the Market Vault, so nothing here can lose one.

const PRICE_FAME := 0
const PRICE_ITEMS := 1
const MAX_PRICE := 100_000_000
const MAX_ASKS := 3
const MAX_ASK_QUANTITY := 1000
const DURATIONS := [24, 72, 168, 336]
const DURATION_NAMES := ["1 day", "3 days", "7 days", "14 days"]
const DEFAULT_DURATION := 168

## The vault chest item's uid.
var uid := ""
var quantity := 1
var mode := PRICE_FAME
var unit_price := 0
## [{itemId, quantity, minRarity}], minRarity -1 for any.
var asks: Array = []
var duration_hours := DEFAULT_DURATION
var partial := false


func _init(item_uid := "") -> void:
	uid = item_uid


## How many of `item` can be offered: the stack, or one.
static func most(item: Dictionary) -> int:
	return maxi(int(item.get("stackCount", 1)), 1) if bool(item.get("stackable", false)) else 1


## Why the offer can't be sent for `item` (the vault item with uid), or "".
func problem(item: Dictionary) -> String:
	if uid == "" or not Inventory.holds(item) or String(item.get("uid", "")) != uid:
		return "Only items in your vault chests can be sold."
	if quantity < 1 or quantity > most(item):
		return TranslationServer.translate("Quantity runs from 1 to %d.") % most(item)
	if not duration_hours in DURATIONS:
		return "Pick how long the listing runs."
	if mode == PRICE_FAME:
		if unit_price <= 0:
			return "Enter a fame price."
		if unit_price > MAX_PRICE or unit_price * quantity > MAX_PRICE:
			return TranslationServer.translate("The total can't pass %s fame.") % Mastery.thousands(MAX_PRICE)
		return ""
	if asks.is_empty():
		return "Pick at least one item you want."
	if asks.size() > MAX_ASKS:
		return TranslationServer.translate("Ask for at most %d items.") % MAX_ASKS
	for ask in asks:
		if int(ask.get("itemId", -1)) < 0:
			return "Pick an item for every wanted row."
		var count := int(ask.get("quantity", 0))
		if count < 1 or count > MAX_ASK_QUANTITY:
			return TranslationServer.translate("Wanted amounts run from 1 to %d.") % MAX_ASK_QUANTITY
	return ""


## Partial buys only make sense for a fame price on more than one.
func allows_partial() -> bool:
	return mode == PRICE_FAME and quantity > 1


## The MarketVaultActionPacket fields of a SELL.
func to_packet() -> Dictionary:
	var wanted: Array = []
	if mode == PRICE_ITEMS:
		for ask in asks:
			wanted.append({"itemId": int(ask.get("itemId", -1)), "quantity": int(ask.get("quantity", 1)),
				"minRarity": int(ask.get("minRarity", MarketVault.ANY_RARITY))})
	return {"action": MarketVault.Action.SELL, "ref": uid, "targetSlot": MarketVault.ANY_SLOT,
		"fromSlot": -1, "quantity": quantity,
		"unitPrice": unit_price if mode == PRICE_FAME else 0, "asks": wanted,
		"durationHours": duration_hours, "partial": partial and allows_partial()}
