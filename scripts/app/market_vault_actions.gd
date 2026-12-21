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


## The whole stack in backpack slot `from` into our vault chests, so it can be sold.
func move_to_vault(from: int) -> bool:
	var item := state.local.inventory.item_at(from)
	if not state.market_vault.is_open or not Inventory.is_backpack(from) or not Inventory.holds(item):
		return false
	return _send({"action": MarketVault.Action.MOVE_TO_VAULT, "ref": String(item.get("uid", "")), "fromSlot": from})


## One more vault chest, paid in fame.
func buy_chest() -> bool:
	if not state.market_vault.is_open or state.market_vault.chest_price <= 0:
		return false
	return _send({"action": MarketVault.Action.BUY_CHEST})


func sell(offer: SellOffer) -> bool:
	if not state.market_vault.is_open or offer.problem(state.market_vault.vault_item(offer.uid)) != "":
		return false
	return _send(offer.to_packet())


## A drop target the server can fill: an empty backpack slot, else any free one.
func bag_slot(target: int) -> int:
	if Inventory.is_backpack(target) and not Inventory.holds(state.local.inventory.item_at(target)):
		return target
	return MarketVault.ANY_SLOT


func _send(data: Dictionary) -> bool:
	if client == null or not client.is_in_game():
		return false
	var packet := {"action": MarketVault.Action.REFRESH, "ref": "", "targetSlot": MarketVault.ANY_SLOT,
		"fromSlot": -1, "quantity": 0, "unitPrice": 0, "asks": [], "durationHours": 0, "partial": false}
	packet.merge(data, true)
	client.send("MarketVaultActionPacket", packet)
	return true
