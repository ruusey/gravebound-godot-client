class_name MarketVault
extends RefCounted

## The Market Vault chest's window (MarketVaultPacket): what the Exchange holds
## for you. Ready goods are paid for and only need taking. Vault holds what is
## in your own vault chests, the only items that can be sold here. The server
## sends the whole vault on open and after every action, and `open` false shuts
## the window.
##
## Its slots share the bag's index space like the potion store's, Ready from
## READY_BASE and the vault chests' items from VAULT_BASE, so a drag out of the
## window to a bag slot is one integer pair like any other.

## Wire ids; 2 and 3 are retired.
enum Action { REFRESH = 0, TAKE = 1, SELL = 4, TAKE_ALL = 5, MOVE_TO_VAULT = 6, BUY_CHEST = 7 }

const READY_BASE := 2000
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
## The items in our vault chests, chest order then slot order.
var vault: Array = []
## Free slots across our vault chests.
var vault_free := 0
## Fame for one more vault chest; 0 once we have the most allowed.
var chest_price := 0
var version := 0


func clear() -> void:
	is_open = false
	capacity = DEFAULT_CAPACITY
	ready = []
	vault = []
	vault_free = 0
	chest_price = 0
	version += 1


func apply(data: Dictionary, local_id: int) -> void:
	if int(data.get("playerId", 0)) != local_id:
		return
	if not bool(data.get("open", false)):
		close()
		return
	capacity = maxi(int(data.get("capacity", DEFAULT_CAPACITY)), 0)
	ready = (data.get("ready", []) as Array).filter(func(item: Variant) -> bool: return Inventory.holds(item))
	vault = (data.get("vault", []) as Array).filter(func(item: Variant) -> bool: return Inventory.holds(item))
	vault_free = maxi(int(data.get("vaultFree", 0)), 0)
	chest_price = maxi(int(data.get("chestPrice", 0)), 0)
	is_open = true
	version += 1


func close() -> void:
	is_open = false
	version += 1


static func is_ready_slot(index: int) -> bool:
	return index >= READY_BASE and index < READY_BASE + SECTION_SIZE


static func is_vault_slot(index: int) -> bool:
	return index >= VAULT_BASE and index < VAULT_BASE + SECTION_SIZE


static func is_slot(index: int) -> bool:
	return is_ready_slot(index) or is_vault_slot(index)


func ready_at(index: int) -> Dictionary:
	var at := index - READY_BASE
	return ready[at] if is_ready_slot(index) and at < ready.size() else {}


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


## The item a slot shows: a Ready or vault item.
func item_in(index: int) -> Dictionary:
	return ready_at(index) if is_ready_slot(index) else vault_at(index)


## "~$5.00" for 5,000 fame.
static func dollars(fame: int) -> String:
	return "~$%d.%02d" % [fame / FAME_PER_DOLLAR, (fame % FAME_PER_DOLLAR) / 10]

