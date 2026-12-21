class_name ShopActions
extends RefCounted

## The tiles you use, and what you do in the panels they open.
##
## F sends InteractTilePacket for the tile in reach and the server answers
## by opening something. A move between the bag and the potion store is one
## ItemStoreMovePacket with its two sides recovered from the slot indices;
## the checks before a send are the server's own, mirrored, because it
## refuses with a log line and nothing the client can see. A purchase is
## BuyFameItemPacket; the server spends and answers with the new balance. A
## transmute or rework at a store is AlchemistActionPacket naming the bag
## slots and the items seen in them.

var state: RealmState
var client: GraveBoundClient
var content: GameData
## Set by Main: the read-only box shown for a "display_text" tile (client-side).
var text_popup: TextPopup
## Set by Main: the purchase prompt a "vault_chest" tile opens (client-side).
var vault_chest_shop: VaultChestShop


func _init(realm_state: RealmState, net_client: GraveBoundClient, game_data: GameData) -> void:
	state = realm_state
	client = net_client
	content = game_data


## The interactive tile in reach, or {}.
func candidate() -> Dictionary:
	return TileInteract.nearest(state.tiles, content, state.local.centre())


## F: the tile in reach, if any. The web client tries this before a pickup.
func interact_nearby() -> bool:
	var found := candidate()
	if found.is_empty():
		return false
	state.tile_popups.anchor_tile(int(found["tile_x"]), int(found["tile_y"]))
	# "display_text" is handled entirely client-side: pop up the tile's own
	# description, no server round-trip. F is consumed either way.
	if str(found.get("type", "")) == "display_text":
		if text_popup != null:
			text_popup.show_text(str(found.get("name", "")), str(found.get("description", "")))
		return true
	# "vault_chest" buys through the data service, not the game server.
	if str(found.get("type", "")) == "vault_chest":
		if vault_chest_shop != null:
			vault_chest_shop.offer()
		return true
	return _send("InteractTilePacket", {"tileX": found["tile_x"], "tileY": found["tile_y"]})


## A drag with a store slot at either end. A bag item onto an occupied
## store slot is refused unless the two stacks merge -- the server refuses
## the same, since bag drags may only place, not displace -- and anything
## the store will not keep is never sent.
func move(from: int, to: int) -> bool:
	if not state.store.is_open or from == to or not _slot(from) or not _slot(to):
		return false
	var item := item_in(from)
	if not Inventory.holds(item):
		return false
	if ItemStore.is_slot(to) and not ItemStore.is_slot(from):
		if not ItemStore.accepts(item):
			return false
		var there := item_in(to)
		if Inventory.holds(there) and not _merges(item, there):
			return false
	# An equipment slot at either end takes only what can be worn there.
	if Inventory.is_equipment(to) and not _fits(item, to):
		return false
	if Inventory.is_equipment(from) and Inventory.holds(item_in(to)) and not _fits(item_in(to), from):
		return false
	return _send_move(from, side(from), ItemStore.slot_of(from) if ItemStore.is_slot(from) else from,
		side(to), ItemStore.slot_of(to) if ItemStore.is_slot(to) else to)


## Right-click on a bag item while the store is open: the server picks the
## slot, a mergeable stack first and the first empty one otherwise.
func stash(inventory_index: int) -> bool:
	if not state.store.is_open or ItemStore.is_slot(inventory_index):
		return false
	var item := state.local.inventory.item_at(inventory_index)
	if not Inventory.holds(item) or not ItemStore.accepts(item):
		return false
	return _send_move(inventory_index, ItemStore.SIDE_INVENTORY, inventory_index,
		ItemStore.SIDE_STORAGE, ItemStore.ANY_SLOT)


## A click on a store item: into the first free backpack slot.
func take(store_index: int) -> bool:
	if not ItemStore.is_slot(store_index) or not Inventory.holds(item_in(store_index)):
		return false
	var free := state.local.inventory.first_empty_backpack()
	if free < 0:
		return false
	return move(store_index, free)


func buy(item_id: int) -> bool:
	if not state.fame.is_open or content == null:
		return false
	if not state.fame.can_afford(state.fame.cost_of(content, item_id)):
		return false
	return _send("BuyFameItemPacket", {"itemId": item_id, "storeId": state.fame.store_id})


## A bag item dropped on a Transmute or Rework zone of the open store. Returns what to tell
## the player, or "" when it was taken; the item stays in the bag.
func place_on_bench(bench: AlchemistBench, zone: String, bag_index: int) -> String:
	var item := state.local.inventory.item_at(bag_index)
	if not state.fame.is_open or not Inventory.holds(item) or not AlchemistBench.ZONES.has(zone):
		return "Drag an item from the bag."
	if not ForgeRules.is_equipment(item):
		return "Only weapons and armor can go here."
	# The same item can't be both halves of a transmute.
	var pair := {"first": "second", "second": "first"}
	if pair.has(zone) and bench.index_of(pair[zone]) == bag_index:
		bench.unassign(pair[zone])
	bench.assign(zone, bag_index)
	return ""


## Transmute at the open store, as AlchemistActionPacket: the two bag items become one of
## the next rarity. Only when the server would accept it.
func transmute(first: int, second: int) -> bool:
	var a := state.local.inventory.item_at(first)
	var b := state.local.inventory.item_at(second)
	if not state.fame.is_open or not AlchemistRules.offers_transmute(state.fame.store(content)) \
			or first == second or AlchemistRules.transmute_problem(a, b) != "":
		return false
	return _send("AlchemistActionPacket", {"action": AlchemistRules.TRANSMUTE, "storeId": state.fame.store_id,
		"firstSlot": first, "firstUid": str(a.get("uid", "")), "secondSlot": second,
		"secondUid": str(b.get("uid", ""))})


## Rework at the open store: the bag item's affix is rolled again, for fame.
func rework(index: int) -> bool:
	var item := state.local.inventory.item_at(index)
	var store := state.fame.store(content)
	if not state.fame.is_open or not AlchemistRules.offers_rework(store) \
			or AlchemistRules.rework_problem(item, AlchemistRules.rework_cost(store, item), state.fame.balance) != "":
		return false
	return _send("AlchemistActionPacket", {"action": AlchemistRules.REWORK, "storeId": state.fame.store_id,
		"firstSlot": index, "firstUid": str(item.get("uid", "")), "secondSlot": -1, "secondUid": ""})


## The exchange the panel has set up, as ExchangeItemsPacket: give
## `quantity` of the source for one fewer of the target. Only when the
## server would accept it, since a refusal is a SYSTEM line and nothing
## else.
func exchange() -> bool:
	var market := state.market
	if not market.is_open or not market.ready(int(ExchangeMarket.owned(state.local.inventory, content).get(market.source, 0))):
		return false
	return _send("ExchangeItemsPacket", {"sourceItemId": market.source,
		"targetItemId": market.target, "quantity": market.quantity})


## Anything a slot index can name, in the bag or on the shelf.
func item_in(index: int) -> Dictionary:
	if ItemStore.is_slot(index):
		return state.store.item_at(ItemStore.slot_of(index))
	return state.local.inventory.item_at(index)


static func side(index: int) -> int:
	return ItemStore.SIDE_STORAGE if ItemStore.is_slot(index) else ItemStore.SIDE_INVENTORY


## The server's isValidIdx: any bag slot, equipment included, or a store slot.
static func _slot(index: int) -> bool:
	return ItemStore.is_slot(index) or Inventory.is_equipment(index) or Inventory.is_backpack(index)


func _fits(item: Dictionary, slot: int) -> bool:
	return ItemRules.can_equip(item, slot, state.local.class_id, content)


static func _merges(incoming: Dictionary, resident: Dictionary) -> bool:
	return int(incoming.get("itemId", -1)) == int(resident.get("itemId", -2)) \
		and bool(incoming.get("stackable", false)) and bool(resident.get("stackable", false)) \
		and int(resident.get("stackCount", 1)) < int(resident.get("maxStack", 1))


func _send_move(_from: int, from_side: int, from_idx: int, to_side: int, to_idx: int) -> bool:
	return _send("ItemStoreMovePacket", {"storeKind": state.store.kind, "fromSide": from_side,
		"fromIdx": from_idx, "toSide": to_side, "toIdx": to_idx})


func _send(packet: String, data: Dictionary) -> bool:
	if client == null or not client.is_in_game():
		return false
	client.send(packet, data)
	return true
