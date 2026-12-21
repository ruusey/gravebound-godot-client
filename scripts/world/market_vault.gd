class_name MarketVault
extends RefCounted

## The Market Vault chest's window (MarketVaultPacket): what the Exchange holds
## for you. Reserved goods wait for payment (fame and any asked items); Ready
## goods are paid for and only need taking. Vault holds what is in your own
## vault chests, the only items that can be sold here. The server sends the
## whole vault on open and after every action, and `open` false shuts the window.
##
## Its slots share the bag's index space like the potion store's, Ready from
## READY_BASE, Reserved from RESERVED_BASE and the vault chests' items from
## VAULT_BASE, so a drag out of the window to a bag slot is one integer pair
## like any other.

enum Action { REFRESH, TAKE, ACCEPT, DECLINE, SELL, TAKE_ALL }

const READY_BASE := 2000
const RESERVED_BASE := 3000
const VAULT_BASE := 4000
## Index room per section, past any capacity the server sends.
const SECTION_SIZE := 1000
const DEFAULT_CAPACITY := 100
const FAME_PER_DOLLAR := 1000
const ANY_RARITY := -1
## Where the server puts a taken item: the first free bag slot.
const ANY_SLOT := -1

var is_open := false
var capacity := DEFAULT_CAPACITY
var ready: Array = []
## [{reservationId, sellerName, fame, items, asks: [{itemId, quantity, minRarity}], expiresAt}]
var reservations: Array = []
## The items in our vault chests, chest order then slot order.
var vault: Array = []
var version := 0


func clear() -> void:
	is_open = false
	capacity = DEFAULT_CAPACITY
	ready = []
	reservations = []
	vault = []
	version += 1


func apply(data: Dictionary, local_id: int) -> void:
	if int(data.get("playerId", 0)) != local_id:
		return
	if not bool(data.get("open", false)):
		close()
		return
	capacity = maxi(int(data.get("capacity", DEFAULT_CAPACITY)), 0)
	ready = (data.get("ready", []) as Array).filter(func(item: Variant) -> bool: return Inventory.holds(item))
	reservations = (data.get("reservations", []) as Array).filter(
		func(row: Variant) -> bool: return row is Dictionary)
	vault = (data.get("vault", []) as Array).filter(func(item: Variant) -> bool: return Inventory.holds(item))
	is_open = true
	version += 1


func close() -> void:
	is_open = false
	version += 1


static func is_ready_slot(index: int) -> bool:
	return index >= READY_BASE and index < READY_BASE + SECTION_SIZE


static func is_reserved_slot(index: int) -> bool:
	return index >= RESERVED_BASE and index < RESERVED_BASE + SECTION_SIZE


static func is_vault_slot(index: int) -> bool:
	return index >= VAULT_BASE and index < VAULT_BASE + SECTION_SIZE


static func is_slot(index: int) -> bool:
	return is_ready_slot(index) or is_reserved_slot(index) or is_vault_slot(index)


func ready_at(index: int) -> Dictionary:
	var at := index - READY_BASE
	return ready[at] if is_ready_slot(index) and at < ready.size() else {}


func reservation_at(index: int) -> Dictionary:
	var at := index - RESERVED_BASE
	return reservations[at] if is_reserved_slot(index) and at < reservations.size() else {}


func vault_at(index: int) -> Dictionary:
	var at := index - VAULT_BASE
	return vault[at] if is_vault_slot(index) and at < vault.size() else {}


## The vault chest item with `uid`, or {} once it has left the vault.
func vault_item(uid: String) -> Dictionary:
	if uid == "":
		return {}
	for item in vault:
		if String(item.get("uid", "")) == uid:
			return item
	return {}


## The item a slot shows: a Ready or vault item, or the first of a reservation's goods.
func item_in(index: int) -> Dictionary:
	if is_ready_slot(index):
		return ready_at(index)
	if is_vault_slot(index):
		return vault_at(index)
	var goods: Array = reservation_at(index).get("items", [])
	return goods[0] if not goods.is_empty() and Inventory.holds(goods[0]) else {}


## "~$5.00" for 5,000 fame.
static func dollars(fame: int) -> String:
	return "~$%d.%02d" % [fame / FAME_PER_DOLLAR, (fame % FAME_PER_DOLLAR) / 10]


## "5,000 fame (~$5.00)".
static func fame_with_dollars(fame: int) -> String:
	return TranslationServer.translate("%s fame (%s)") % [Mastery.thousands(fame), dollars(fame)]


## A price badge small enough for a slot corner: 950, 5k, 12.5k, 1.2m.
static func short_fame(fame: int) -> String:
	if fame >= 1_000_000:
		return _trimmed(fame / 1_000_000.0) + "m"
	if fame >= 1000:
		return _trimmed(fame / 1000.0) + "k"
	return str(fame)


static func _trimmed(value: float) -> String:
	var text := "%.1f" % (floorf(value * 10.0) / 10.0)
	return text.trim_suffix(".0")


## "23h 5m", "45m", "expired" until `expires_at` (epoch ms) from `now_ms`.
static func time_left(expires_at: int, now_ms: int) -> String:
	var minutes := (expires_at - now_ms) / 60_000
	if minutes <= 0:
		return "expired"
	if minutes < 60:
		return "%dm" % minutes
	return "%dh %dm" % [minutes / 60, minutes % 60]


## "2x Potion of Speed", with " (Rare+)" when the ask sets a lowest rarity.
static func ask_text(ask: Dictionary, content: GameData) -> String:
	var item_id := int(ask.get("itemId", -1))
	var name := content.item_name(item_id) if content != null else "Item_%d" % item_id
	var text := "%dx %s" % [int(ask.get("quantity", 1)), name]
	var rarity := int(ask.get("minRarity", ANY_RARITY))
	if rarity >= 0 and rarity < ItemTooltip.RARITY_NAMES.size():
		text += " (%s+)" % ItemTooltip.RARITY_NAMES[rarity]
	return text


## Everything a reservation costs: "5,000 fame (~$5.00) and 2x Potion of Speed".
static func payment_text(reservation: Dictionary, content: GameData) -> String:
	var parts: Array = []
	var fame := int(reservation.get("fame", 0))
	if fame > 0:
		parts.append(fame_with_dollars(fame))
	for ask in reservation.get("asks", []):
		if ask is Dictionary:
			parts.append(ask_text(ask, content))
	if parts.is_empty():
		return TranslationServer.translate("nothing")
	if parts.size() == 1:
		return parts[0]
	return ", ".join(parts.slice(0, parts.size() - 1)) + TranslationServer.translate(" and ") + parts[-1]


## The question before paying for a reservation.
static func accept_message(reservation: Dictionary, content: GameData) -> String:
	return TranslationServer.translate("Accept trade? You will send %s %s") % [
		String(reservation.get("sellerName", "?")), payment_text(reservation, content)]
