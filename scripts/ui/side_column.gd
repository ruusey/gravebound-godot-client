class_name SideColumn
extends RefCounted

## The left side of a desktop screen: the bag keeps the top-left corner, and the
## party and nearby lists stack in a column beside it, so players coming and going
## never move the bag. The loot window opens beside that column, and the chat log
## steps clear of all three. On a phone everything keeps the left column, the bag
## over the lists (PhoneLayout).


static func link(bag: InventoryPanel, party: PartyPanel, nearby: NearbyPanel,
		loot: LootWindow = null, chat: ChatPanel = null) -> void:
	bag.top_at = party.top
	party.left = func() -> float:
		return bag.beside().x if bag.visible and not PhoneLayout.on else float(PartyPanel.MARGIN)
	if loot != null:
		loot.at = func() -> Vector2:
			if PhoneLayout.on or not nearby.visible:
				return bag.beside()
			return Vector2(nearby.right() + InventoryLayout.MARGIN, bag.top())
	if chat != null:
		chat.avoid = func() -> Array: return [bag.covered(), party.covered(), nearby.covered()]
