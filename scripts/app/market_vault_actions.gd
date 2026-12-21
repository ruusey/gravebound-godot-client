class_name MarketVaultActions
extends RefCounted

## What the player does in the Market Vault window, as MarketVaultActionPacket.
## Every action is answered with a fresh MarketVaultPacket and a chat line, so
## nothing here changes the vault or the bag.

var state: RealmState
var client: GraveBoundClient


func _init(realm_state: RealmState, net_client: GraveBoundClient) -> void:
	state = realm_state
	client = net_client


## A Ready item into the bag: `target` when it is a free backpack slot, else the first free one.
func take(index: int, target := MarketVault.ANY_SLOT) -> bool:
	var item := state.market_vault.ready_at(index)
	if not state.market_vault.is_open or not Inventory.holds(item):
		return false
	return _send({"action": MarketVault.Action.TAKE, "ref": String(item.get("uid", "")),
		"targetSlot": bag_slot(target)})


func take_all() -> bool:
	if not state.market_vault.is_open or state.market_vault.ready.is_empty():
		return false
	return _send({"action": MarketVault.Action.TAKE_ALL})


## Pays for the reservation `reservation_id`; the goods go to `target` as with take.
func accept(reservation_id: String, target := MarketVault.ANY_SLOT) -> bool:
	if not _reserved(reservation_id):
		return false
	return _send({"action": MarketVault.Action.ACCEPT, "ref": reservation_id, "targetSlot": bag_slot(target)})


## Releases a reservation; the item goes back on sale.
func decline(reservation_id: String) -> bool:
	if not _reserved(reservation_id):
		return false
	return _send({"action": MarketVault.Action.DECLINE, "ref": reservation_id})


func sell(offer: SellOffer) -> bool:
	if not state.market_vault.is_open or offer.problem(state.local.inventory.item_at(offer.from_slot)) != "":
		return false
	return _send(offer.to_packet())


## A drop target the server can fill: an empty backpack slot, else any free one.
func bag_slot(target: int) -> int:
	if Inventory.is_backpack(target) and not Inventory.holds(state.local.inventory.item_at(target)):
		return target
	return MarketVault.ANY_SLOT


func _reserved(reservation_id: String) -> bool:
	return state.market_vault.is_open and reservation_id != "" and state.market_vault.reservations.any(
		func(row: Dictionary) -> bool: return String(row.get("reservationId", "")) == reservation_id)


func _send(data: Dictionary) -> bool:
	if client == null or not client.is_in_game():
		return false
	var packet := {"action": MarketVault.Action.REFRESH, "ref": "", "targetSlot": MarketVault.ANY_SLOT,
		"fromSlot": -1, "quantity": 0, "unitPrice": 0, "asks": [], "durationHours": 0, "partial": false}
	packet.merge(data, true)
	client.send("MarketVaultActionPacket", packet)
	return true
