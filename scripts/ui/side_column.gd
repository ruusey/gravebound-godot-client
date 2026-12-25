class_name SideColumn
extends RefCounted

## The left side of a desktop screen: the bag keeps the top-left corner, and the
## party and nearby lists stack in a column beside it, so players coming and going
## never move the bag. The loot window hangs under the bag, or under the lists
## while the bag is put away, so it stays off the world; the chat log keeps
## clear of them all. On a phone everything keeps the left column, the bag
## over the lists (PhoneLayout).


static func link(bag: InventoryPanel, party: PartyPanel, nearby: NearbyPanel,
		loot: LootWindow = null, chat: ChatPanel = null) -> void:
	bag.top_at = party.top
	party.left = func() -> float:
		return bag.beside().x if bag.visible and not PhoneLayout.on else float(PartyPanel.MARGIN)
	if loot != null:
		loot.at = func() -> Vector2:
			if PhoneLayout.on:
				return bag.beside()
			if bag.visible:
				return Vector2(InventoryLayout.MARGIN, bag.covered().end.y + InventoryLayout.MARGIN)
			if not nearby.visible:
				return Vector2(InventoryLayout.MARGIN, bag.top())
			var under := nearby.bottom() + InventoryLayout.MARGIN
			# A crowd's list can leave no room under it.
			if TouchScale.view_size(nearby._root).y - under < LootWindow.SLIM_ROOM:
				return Vector2(nearby.right() + InventoryLayout.MARGIN, bag.top())
			return Vector2(PartyPanel.MARGIN, under)
	if chat != null:
		chat.avoid = func() -> Array:
			var covered := [bag.covered(), party.covered(), nearby.covered()]
			if loot != null and not PhoneLayout.on:
				covered.append(loot.covered())
			return covered
