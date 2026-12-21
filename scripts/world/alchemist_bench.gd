class_name AlchemistBench
extends RefCounted

## The bag slots laid on a store's Transmute and Rework tabs.
##
## Like the forge bench, nothing moves: each zone remembers the bag slot dropped on it and
## the item stays in the bag until the server acts. A zone whose slot has emptied -- the
## second item a transmute used up -- is let go on the next look.

const ZONES := ["first", "second", "rework"]
const NONE := -1

var version := 0
var slots := {"first": NONE, "second": NONE, "rework": NONE}


func clear() -> void:
	for zone in ZONES:
		slots[zone] = NONE
	version += 1


func is_empty() -> bool:
	return slots.values().all(func(slot: int) -> bool: return slot == NONE)


func assign(zone: String, bag_index: int) -> void:
	slots[zone] = bag_index
	version += 1


func unassign(zone: String) -> void:
	assign(zone, NONE)


func index_of(zone: String) -> int:
	return int(slots.get(zone, NONE))


## The item on a zone, read from the bag right now.
func item_on(zone: String, inventory: Inventory) -> Dictionary:
	return inventory.item_at(index_of(zone))


## Drops any zone whose bag slot no longer holds a thing.
func prune(inventory: Inventory) -> void:
	for zone in ZONES:
		if index_of(zone) != NONE and not Inventory.holds(inventory.item_at(index_of(zone))):
			unassign(zone)
