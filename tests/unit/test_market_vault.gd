extends GutTest

## The Market Vault: its two packets, the window the chest opens, and the Sell
## dialog a vault chest item brings up. Bag items are never sold: a bag drop
## offers to move them into the vault first, or to buy a chest when it is full.

var state: RealmState
var content: GameData
var client: GraveBoundClient
var transport: FakeTransport
var vault_actions: MarketVaultActions
var inventory_actions: InventoryActions
var panel: MarketVaultPanel


func before_each():
	content = GameData.new()
	await content.load_from(FileContentSource.new(ProjectSettings.globalize_path("res://tests/fixtures/datadir")))
	state = RealmState.new(content, func() -> int: return 0)
	transport = FakeTransport.new()
	client = GraveBoundClient.new()
	client.connection.transport = transport
	add_child_autofree(client)
	client.connect_to_server("h", 1)
	transport.become_connected()
	client._process(0.0)
	client.login("a", "b", "c")
	transport.deliver(WireHelper.login_response(9, 2, Vector2(5 * 32, 5 * 32)))
	client._process(0.0)
	state.local.enter_realm(client.login_response)
	transport.clear_sent()
	vault_actions = MarketVaultActions.new(state, client)
	inventory_actions = InventoryActions.new(state, client, content)
	panel = MarketVaultPanel.new()
	panel.setup(state, content, vault_actions)
	add_child_autofree(panel)
	inventory_actions.market_vault_drop = panel.take_to


func _item(item_id: int, uid: String, extra := {}) -> Dictionary:
	var item := content.item_definition(item_id).duplicate()
	item["itemId"] = item_id
	item["uid"] = uid
	item.merge(extra, true)
	return item


func _open(ready: Array = [], vault: Array = [], vault_free := 10, chest_price := 10000) -> void:
	state.apply_packet("MarketVaultPacket", {"playerId": 9, "capacity": 100, "ready": ready, "open": true,
		"vault": vault, "vaultFree": vault_free, "chestPrice": chest_price})


## A bag item in the first backpack slot, then the window drawn.
func _bag_item(uid := "bow-2") -> void:
	state.local.inventory.put(Inventory.BACKPACK_START, _item(100, uid))
	panel._process(0.0)


func _only() -> Dictionary:
	var packets := transport.sent_packets()
	assert_eq(packets.size(), 1, "exactly one packet")
	if packets.size() != 1:
		return {}
	assert_eq(packets[0]["name"], "MarketVaultActionPacket")
	return packets[0]["data"]


# --- the wire ----------------------------------------------------------------

func test_the_vault_packet_round_trips():
	var value := {"playerId": 9, "capacity": 100, "ready": [{"itemId": 105, "uid": "a", "stackCount": 3}],
		"open": true, "vault": [{"itemId": 105, "uid": "v1", "stackCount": 2}], "vaultFree": 7,
		"chestPrice": 10000}
	var decoded := NetCodec.decode_payload("MarketVaultPacket", NetCodec.encode_payload("MarketVaultPacket", value))
	assert_eq(int(decoded["playerId"]), 9)
	assert_eq(int(decoded["capacity"]), 100)
	assert_eq(decoded["ready"][0]["uid"], "a")
	assert_eq(int(decoded["ready"][0]["stackCount"]), 3)
	assert_true(decoded["open"])
	assert_eq(decoded["vault"][0]["uid"], "v1")
	assert_eq(int(decoded["vault"][0]["stackCount"]), 2)
	assert_eq(int(decoded["vaultFree"]), 7)
	assert_eq(int(decoded["chestPrice"]), 10000)


func test_the_action_packet_is_written_in_the_contract_order():
	var bytes := NetCodec.encode_payload("MarketVaultActionPacket", {"action": 4, "ref": "v1", "targetSlot": -1,
		"fromSlot": -1, "quantity": 2, "unitPrice": 300, "asks": [{"itemId": 3, "quantity": 2, "minRarity": 4}],
		"durationHours": 168, "partial": true})
	var expected := PackedByteArray([4, 0, 0, 0, 2, 0x76, 0x31, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff,
		0, 0, 0, 2, 0, 0, 0, 0, 0, 0, 1, 0x2c, 0, 0, 0, 1, 0, 0, 0, 3, 0, 0, 0, 2, 4, 0, 0, 0, 168, 1])
	assert_eq(bytes, expected)
	assert_eq(NetSchema.PACKET_IDS["MarketVaultPacket"], 67)
	assert_eq(NetSchema.PACKET_IDS["MarketVaultActionPacket"], 68)


# --- the model ---------------------------------------------------------------

func test_open_fills_the_vault_and_open_false_shuts_it():
	_open([_item(105, "a")], [_item(100, "v1")])
	assert_true(state.market_vault.is_open)
	assert_eq(state.market_vault.item_in(MarketVault.READY_BASE)["uid"], "a")
	assert_eq(state.market_vault.item_in(MarketVault.VAULT_BASE)["uid"], "v1")
	assert_eq(state.market_vault.vault_item("v1")["itemId"], 100)
	assert_true(state.market_vault.vault_item("gone").is_empty())
	assert_eq(state.market_vault.vault_free, 10)
	assert_eq(state.market_vault.chest_price, 10000)
	state.apply_packet("MarketVaultPacket", {"playerId": 9, "open": false})
	assert_false(state.market_vault.is_open)


func test_another_players_vault_is_not_ours():
	state.apply_packet("MarketVaultPacket", {"playerId": 4, "capacity": 100, "open": true})
	assert_false(state.market_vault.is_open)


# --- the sell offer ----------------------------------------------------------

func test_an_offer_needs_a_price_or_a_wanted_item():
	var bow := _item(100, "bow-1")
	var offer := SellOffer.new("bow-1")
	assert_ne(offer.problem(bow), "", "no price yet")
	offer.unit_price = 20000
	assert_eq(offer.problem(bow), "", "fame only")
	offer.asks = [{"itemId": 105, "quantity": 2, "minRarity": -1}]
	assert_eq(offer.problem(bow), "", "fame and items")
	offer.unit_price = 0
	assert_eq(offer.problem(bow), "", "items only")
	offer.asks = [{"itemId": -1, "quantity": 1, "minRarity": -1}]
	assert_ne(offer.problem(bow), "", "a wanted row with no item")


func test_an_offer_is_checked_like_the_exchange_checks_it():
	var shards := _item(105, "s", {"stackCount": 5})
	var offer := SellOffer.new("s")
	offer.unit_price = 10
	offer.quantity = 6
	assert_ne(offer.problem(shards), "", "more than the stack")
	offer.quantity = 5
	assert_eq(offer.problem(shards), "")
	offer.unit_price = 30_000_000
	assert_ne(offer.problem(shards), "", "the total passes 100,000,000")
	offer.unit_price = 10
	offer.duration_hours = 48
	assert_ne(offer.problem(shards), "", "not one of the four durations")
	offer.duration_hours = 72
	assert_ne(offer.problem({}), "", "no longer in the vault")
	offer.uid = "other"
	assert_ne(offer.problem(shards), "", "a different item")
	offer.uid = "s"
	offer.asks = [{"itemId": 105, "quantity": 1001}]
	assert_ne(offer.problem(shards), "", "too many wanted")
	offer.asks = [{"itemId": 105, "quantity": 1}, {"itemId": 105, "quantity": 1},
		{"itemId": 105, "quantity": 1}, {"itemId": 105, "quantity": 1}]
	assert_ne(offer.problem(shards), "", "at most three wanted items")


func test_partial_buys_only_for_a_fame_only_price_on_more_than_one():
	var offer := SellOffer.new("s")
	offer.partial = true
	offer.unit_price = 10
	assert_false(bool(offer.to_packet()["partial"]), "one item")
	offer.quantity = 3
	assert_true(bool(offer.to_packet()["partial"]))
	offer.asks = [{"itemId": 105, "quantity": 1, "minRarity": -1}]
	assert_false(bool(offer.to_packet()["partial"]), "items asked too")
	assert_eq(int(offer.to_packet()["unitPrice"]), 10, "the fame rides with the items")
	assert_eq(offer.to_packet()["asks"].size(), 1)


# --- the actions -------------------------------------------------------------

func test_taking_a_ready_item_names_it_and_the_bag_slot():
	_open([_item(105, "a")])
	assert_true(vault_actions.take(MarketVault.READY_BASE, Inventory.BACKPACK_START + 2))
	var data := _only()
	assert_eq(int(data["action"]), MarketVault.Action.TAKE)
	assert_eq(data["ref"], "a")
	assert_eq(int(data["targetSlot"]), Inventory.BACKPACK_START + 2)


func test_a_taken_item_dropped_on_a_full_slot_goes_to_any_free_one():
	_open([_item(105, "a")])
	state.local.inventory.put(Inventory.BACKPACK_START, _item(100, "held"))
	vault_actions.take(MarketVault.READY_BASE, Inventory.BACKPACK_START)
	assert_eq(int(_only()["targetSlot"]), MarketVault.ANY_SLOT)


func test_take_all():
	_open([_item(105, "a")])
	assert_true(vault_actions.take_all())
	assert_eq(int(_only()["action"]), MarketVault.Action.TAKE_ALL)


func test_the_action_ids_keep_their_wire_values():
	assert_eq(MarketVault.Action.REFRESH, 0)
	assert_eq(MarketVault.Action.TAKE, 1)
	assert_eq(MarketVault.Action.SELL, 4)
	assert_eq(MarketVault.Action.TAKE_ALL, 5)
	assert_eq(MarketVault.Action.MOVE_TO_VAULT, 6)
	assert_eq(MarketVault.Action.BUY_CHEST, 7)


func test_nothing_is_sent_while_the_vault_is_shut():
	assert_false(vault_actions.take_all())
	assert_false(vault_actions.take(MarketVault.READY_BASE))
	assert_eq(transport.sent_packets().size(), 0)


# --- the window --------------------------------------------------------------

func test_the_window_shows_while_the_vault_is_open():
	panel._process(0.0)
	assert_false(panel.visible)
	_open([_item(105, "a")])
	panel._process(0.0)
	assert_true(panel.visible)
	assert_eq(panel.ready_slot(0).item["uid"], "a")
	state.apply_packet("MarketVaultPacket", {"playerId": 9, "open": false})
	panel._process(0.0)
	assert_false(panel.visible)


func test_a_ready_item_dragged_to_the_bag_is_taken():
	_open([_item(105, "a")])
	panel._process(0.0)
	assert_true(inventory_actions.move(MarketVault.READY_BASE, Inventory.BACKPACK_START + 1))
	assert_eq(_only()["ref"], "a")


func test_the_window_lists_the_vault_chest_items():
	_open([], [_item(100, "v1"), _item(105, "v2", {"stackCount": 3})])
	panel._process(0.0)
	assert_eq(panel.vault_slot(0).item["uid"], "v1")
	assert_eq(panel.vault_slot(1).item["uid"], "v2")
	assert_false(panel._vault_note.visible)
	_open()
	panel._process(0.0)
	assert_true(panel._vault_note.visible, "the empty note")


func test_a_bag_item_dropped_on_the_window_asks_to_move_it_to_the_vault():
	_open()
	_bag_item()
	panel.offer_drop(Inventory.BACKPACK_START)
	assert_true(panel._confirm.is_showing())
	assert_eq(panel._confirm._message.text, "Move %s to your vault so you can sell it?" % content.item_name(100))
	assert_eq(transport.sent_packets().size(), 0, "nothing moves before the answer")
	assert_false(inventory_actions.move(Inventory.BACKPACK_START, MarketVault.READY_BASE))
	assert_false(inventory_actions.move(Inventory.BACKPACK_START, MarketVault.VAULT_BASE))


func test_a_moved_item_opens_its_sell_dialog_once_it_is_in_the_vault():
	_open()
	_bag_item()
	panel.offer_drop(Inventory.BACKPACK_START)
	panel._confirm._answer(true)
	var data := _only()
	assert_eq(int(data["action"]), MarketVault.Action.MOVE_TO_VAULT)
	assert_eq(data["ref"], "bow-2")
	assert_eq(int(data["fromSlot"]), Inventory.BACKPACK_START)
	_open([], [_item(100, "other")], 9)
	panel._process(0.0)
	assert_false(panel.sell_dialog.visible, "not until our item is in the vault")
	_open([], [_item(100, "bow-2")], 9)
	panel._process(0.0)
	assert_true(panel.sell_dialog.visible)
	assert_eq(panel.sell_dialog.offer().uid, "bow-2")


func test_a_cancelled_move_sends_nothing():
	_open()
	_bag_item()
	panel.offer_drop(Inventory.BACKPACK_START)
	panel._confirm._answer(false)
	assert_eq(transport.sent_packets().size(), 0)


func test_the_wait_for_a_moved_item_gives_up():
	_open()
	_bag_item()
	panel.offer_drop(Inventory.BACKPACK_START)
	panel._confirm._answer(true)
	panel._process(MarketVaultPanel.WAIT_SECONDS + 1.0)
	_open([], [_item(100, "bow-2")], 9)
	panel._process(0.0)
	assert_false(panel.sell_dialog.visible)


func test_a_full_vault_offers_a_chest_then_moves_and_sells():
	_open([], [], 0, 10000)
	_bag_item()
	panel.offer_drop(Inventory.BACKPACK_START)
	assert_eq(panel._confirm._message.text,
		"Your vault chests are full. Buy another vault chest for 10,000 fame?")
	panel._confirm._answer(true)
	assert_eq(int(_only()["action"]), MarketVault.Action.BUY_CHEST)
	transport.clear_sent()
	_open([], [], 0, 10000)
	panel._process(0.0)
	assert_eq(transport.sent_packets().size(), 0, "no chest yet")
	_open([], [], 10, 10000)
	panel._process(0.0)
	var data := _only()
	assert_eq(int(data["action"]), MarketVault.Action.MOVE_TO_VAULT, "no second question")
	assert_eq(data["ref"], "bow-2")
	assert_false(panel._confirm.is_showing())
	_open([], [_item(100, "bow-2")], 9, 10000)
	panel._process(0.0)
	assert_true(panel.sell_dialog.visible)


func test_a_full_vault_at_the_chest_limit_says_so():
	_open([], [], 0, 0)
	_bag_item()
	var lines := state.chat.lines.size()
	panel.offer_drop(Inventory.BACKPACK_START)
	assert_false(panel._confirm.is_showing())
	assert_eq(state.chat.lines.size(), lines + 1)
	assert_eq(state.chat.lines[-1]["message"], MarketVaultPanel.VAULTS_MAXED)
	assert_eq(transport.sent_packets().size(), 0)


func test_a_ready_item_dropped_back_on_the_window_says_nothing():
	_open([_item(105, "a")])
	panel._process(0.0)
	var lines := state.chat.lines.size()
	panel.offer_drop(MarketVault.READY_BASE)
	assert_eq(state.chat.lines.size(), lines)
	assert_false(panel._confirm.is_showing())


func test_a_vault_item_is_never_dragged():
	_open([], [_item(100, "v1")])
	panel._process(0.0)
	assert_null(panel.vault_slot(0).drag_payload())


func test_the_sell_dialog_sends_a_fame_listing():
	_open([], [_item(105, "s", {"stackCount": 4})])
	panel._process(0.0)
	panel.vault_slot(0).activated.emit(MarketVault.VAULT_BASE)
	assert_true(panel.sell_dialog.visible)
	assert_true(panel.is_typing(), "keys go to the dialog")
	panel.sell_dialog._on_price_typed("25a0")
	assert_eq(panel.sell_dialog.offer().unit_price, 250, "digits only")
	panel.sell_dialog.submit()
	var data := _only()
	assert_eq(int(data["action"]), MarketVault.Action.SELL)
	assert_eq(data["ref"], "s")
	assert_eq(int(data["fromSlot"]), -1)
	assert_eq(int(data["quantity"]), 4)
	assert_eq(int(data["unitPrice"]), 250)
	assert_eq(int(data["durationHours"]), 168)
	assert_false(panel.sell_dialog.visible)


func test_the_sell_dialog_sends_fame_and_wanted_items_together():
	_open([], [_item(100, "bow-4")])
	panel._process(0.0)
	assert_true(panel.collect(MarketVault.VAULT_BASE))
	assert_true(panel.sell_dialog._fame_box.visible, "both prices show at once")
	assert_true(panel.sell_dialog._items_box.visible)
	panel.sell_dialog._on_price_typed("5000")
	panel.sell_dialog._add_wanted()
	panel.sell_dialog._pick(105)
	panel.sell_dialog.submit()
	var data := _only()
	assert_eq(int(data["unitPrice"]), 5000)
	assert_eq(data["asks"].size(), 1)
	assert_eq(int(data["asks"][0]["itemId"]), 105)
	assert_false(panel.sell_dialog.visible)


func test_the_sell_dialog_refuses_without_a_price():
	_open([], [_item(100, "bow-3")])
	panel._process(0.0)
	assert_true(panel.collect(MarketVault.VAULT_BASE))
	panel.sell_dialog.submit()
	assert_eq(transport.sent_packets().size(), 0)
	assert_true(panel.sell_dialog.visible)


func test_the_sell_dialog_shuts_once_the_item_leaves_the_vault():
	_open([], [_item(100, "bow-4")])
	panel._process(0.0)
	panel.collect(MarketVault.VAULT_BASE)
	panel.sell_dialog._on_price_typed("100")
	_open()
	panel.sell_dialog.submit()
	assert_eq(transport.sent_packets().size(), 0)
	assert_false(panel.sell_dialog.visible)
	_open([], [_item(100, "bow-4")])
	panel.collect(MarketVault.VAULT_BASE)
	_open()
	panel.sell_dialog._process(0.0)
	assert_false(panel.sell_dialog.visible)


func test_the_item_picker_searches_the_catalogue():
	var found: Array = panel.sell_dialog.matching("shard", 10)
	assert_true(105 in found)
	assert_false(100 in found)


func test_walking_away_from_the_chest_shuts_the_window():
	state.tile_popups.anchor_tile(5, 5)
	_open([_item(105, "a")])
	state.local.position = Vector2(10 * 32, 5 * 32)
	state.tile_popups.watch(state.local.centre())
	assert_false(state.market_vault.is_open)
