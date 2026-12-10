class_name FameStore
extends RefCounted

## What a store says when it opens: which store, and your balance.
##
## The catalogues are content -- `stores.json`, each store's item id to cost, where 0
## is free -- and the server reads the same file, so the prices shown are the prices
## charged. A tile opens the store its interactionType names. A purchase is answered
## with a fresh balance, or with a SYSTEM line in the chat saying why not; the server
## is the only one that spends.

var balance := 0
var is_open := false
## The open store's id in `stores.json`.
var store_id := ""
var version := 0


func clear() -> void:
	balance = 0
	is_open = false
	store_id = ""
	version += 1


func apply_open(data: Dictionary, local_id: int) -> void:
	if int(data.get("playerId", 0)) != local_id:
		return
	balance = int(data.get("accountFame", 0))
	store_id = String(data.get("storeId", ""))
	is_open = true
	version += 1


func close() -> void:
	is_open = false
	version += 1


## The open store's {name, wardrobe, items}, or {} when the content doesn't have it.
func store(content: GameData) -> Dictionary:
	return {} if content == null else content.library.stores.get(store_id, {})


## What the open store charges for an item; -1 when it doesn't sell it.
func cost_of(content: GameData, item_id: int) -> int:
	return int(store(content).get("items", {}).get(item_id, -1))


## A free item (cost 0) is always affordable; an item not for sale (-1) never is.
func can_afford(cost: int) -> bool:
	return cost >= 0 and balance >= cost


## [item id, cost] pairs of a store, cheapest first and then by id -- the web client's
## order -- for every catalogue entry the item table actually knows.
static func catalogue(content: GameData, id: String) -> Array:
	var out: Array = []
	if content == null:
		return out
	var prices: Dictionary = content.library.stores.get(id, {}).get("items", {})
	for item_id in prices:
		if not content.item_definition(item_id).is_empty():
			out.append([item_id, int(prices[item_id])])
	out.sort_custom(func(a: Array, b: Array) -> bool:
		return a[1] < b[1] if a[1] != b[1] else a[0] < b[0])
	return out
