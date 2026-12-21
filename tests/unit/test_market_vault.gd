extends GutTest

## The Market Vault: its two packets, the window the chest opens, and the Sell
## dialog a vault chest item brings up. Bag items are never sold.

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


func _reservation(id := "r1", fame := 5000, asks: Array = []) -> Dictionary:
	return {"reservationId": id, "sellerName": "Ruu", "fame": fame, "items": [_item(100, "bow-1")],
		"asks": asks, "expiresAt": 0}


func _open(ready: Array = [], reservations: Array = [], vault: Array = []) -> void:
	state.apply_packet("MarketVaultPacket", {"playerId": 9, "capacity": 100, "ready": ready,
		"reservations": reservations, "open": true, "vault": vault})


func _only() -> Dictionary:
	var packets := transport.sent_packets()
	assert_eq(packets.size(), 1, "exactly one packet")
	if packets.size() != 1:
		return {}
	assert_eq(packets[0]["name"], "MarketVaultActionPacket")
	return packets[0]["data"]


# --- the wire ----------------------------------------------------------------

func test_the_vault_packet_round_trips_with_its_reservations():
	var value := {"playerId": 9, "capacity": 100, "ready": [{"itemId": 105, "uid": "a", "stackCount": 3}],
		"reservations": [{"reservationId": "r1", "sellerName": "Ruu", "fame": 5000,
			"items": [{"itemId": 100, "uid": "b"}], "asks": [{"itemId": 105, "quantity": 2, "minRarity": -1}],
			"expiresAt": 1797863533383}], "open": true, "vault": [{"itemId": 105, "uid": "v1", "stackCount": 2}]}
	var decoded := NetCodec.decode_payload("MarketVaultPacket", NetCodec.encode_payload("MarketVaultPacket", value))
	assert_eq(int(decoded["capacity"]), 100)
	assert_eq(decoded["ready"][0]["uid"], "a")
	var reservation: Dictionary = decoded["reservations"][0]
	assert_eq(reservation["sellerName"], "Ruu")
	assert_eq(int(reservation["fame"]), 5000)
	assert_eq(int(reservation["expiresAt"]), 1797863533383)
	assert_eq(int(reservation["asks"][0]["minRarity"]), -1)
	assert_true(decoded["open"])
	assert_eq(decoded["vault"][0]["uid"], "v1")
	assert_eq(int(decoded["vault"][0]["stackCount"]), 2)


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
	_open([_item(105, "a")], [_reservation()], [_item(100, "v1")])
	assert_true(state.market_vault.is_open)
	assert_eq(state.market_vault.item_in(MarketVault.READY_BASE)["uid"], "a")
	assert_eq(state.market_vault.item_in(MarketVault.RESERVED_BASE)["uid"], "bow-1")
	assert_eq(state.market_vault.item_in(MarketVault.VAULT_BASE)["uid"], "v1")
	assert_eq(state.market_vault.vault_item("v1")["itemId"], 100)
	assert_true(state.market_vault.vault_item("gone").is_empty())
	state.apply_packet("MarketVaultPacket", {"playerId": 9, "open": false})
	assert_false(state.market_vault.is_open)


func test_another_players_vault_is_not_ours():
	state.apply_packet("MarketVaultPacket", {"playerId": 4, "capacity": 100, "open": true})
	assert_false(state.market_vault.is_open)


func test_fame_reads_in_dollars_too():
	assert_eq(MarketVault.dollars(5000), "~$5.00")
	assert_eq(MarketVault.dollars(1234), "~$1.23")
	assert_eq(MarketVault.dollars(5), "~$0.00")
	assert_eq(MarketVault.short_fame(950), "950")
	assert_eq(MarketVault.short_fame(12500), "12.5k")
	assert_eq(MarketVault.short_fame(1_200_000), "1.2m")


func test_time_left():
	assert_eq(MarketVault.time_left(0, 1), "expired")
	assert_eq(MarketVault.time_left(45 * 60_000, 0), "45m")
	assert_eq(MarketVault.time_left((23 * 60 + 5) * 60_000, 0), "23h 5m")


func test_the_accept_question_names_the_seller_and_every_payment():
	var message := MarketVault.accept_message(_reservation("r1", 5000,
		[{"itemId": 105, "quantity": 2, "minRarity": -1}]), content)
	assert_eq(message, "Accept trade? You will send Ruu 5,000 fame (~$5.00) and 2x %s" % content.item_name(105))


# --- the sell offer ----------------------------------------------------------

func test_an_offer_needs_a_price_or_a_wanted_item():
	var bow := _item(100, "bow-1")
	var offer := SellOffer.new("bow-1")
	assert_ne(offer.problem(bow), "", "no price yet")
	offer.unit_price = 20000
	assert_eq(offer.problem(bow), "")
	offer.mode = SellOffer.PRICE_ITEMS
	assert_ne(offer.problem(bow), "", "items mode with nothing wanted")
	offer.asks = [{"itemId": 105, "quantity": 2, "minRarity": -1}]
	assert_eq(offer.problem(bow), "")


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
	offer.mode = SellOffer.PRICE_ITEMS
	offer.asks = [{"itemId": 105, "quantity": 1001}]
	assert_ne(offer.problem(shards), "", "too many wanted")
	offer.asks = [{"itemId": 105, "quantity": 1}, {"itemId": 105, "quantity": 1},
		{"itemId": 105, "quantity": 1}, {"itemId": 105, "quantity": 1}]
	assert_ne(offer.problem(shards), "", "at most three wanted items")


func test_partial_buys_only_for_a_fame_price_on_more_than_one():
	var offer := SellOffer.new("s")
	offer.partial = true
	offer.unit_price = 10
	assert_false(bool(offer.to_packet()["partial"]), "one item")
	offer.quantity = 3
	assert_true(bool(offer.to_packet()["partial"]))
	offer.mode = SellOffer.PRICE_ITEMS
	assert_false(bool(offer.to_packet()["partial"]), "items price")
	assert_eq(int(offer.to_packet()["unitPrice"]), 0)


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


func test_accept_decline_and_take_all():
	_open([_item(105, "a")], [_reservation("r1")])
	assert_false(vault_actions.accept("gone"), "a reservation no longer in the vault")
	vault_actions.accept("r1")
	vault_actions.decline("r1")
	vault_actions.take_all()
	var packets := transport.sent_packets()
	assert_eq(packets.size(), 3)
	assert_eq(int(packets[0]["data"]["action"]), MarketVault.Action.ACCEPT)
	assert_eq(packets[0]["data"]["ref"], "r1")
	assert_eq(int(packets[1]["data"]["action"]), MarketVault.Action.DECLINE)
	assert_eq(int(packets[2]["data"]["action"]), MarketVault.Action.TAKE_ALL)


func test_nothing_is_sent_while_the_vault_is_shut():
	assert_false(vault_actions.take_all())
	assert_false(vault_actions.take(MarketVault.READY_BASE))
	assert_eq(transport.sent_packets().size(), 0)


# --- the window --------------------------------------------------------------

func test_the_window_shows_while_the_vault_is_open():
	panel._process(0.0)
	assert_false(panel.visible)
	_open([_item(105, "a")], [_reservation()])
	panel._process(0.0)
	assert_true(panel.visible)
	assert_eq(panel.reserved_slot(0).item["uid"], "bow-1")
	assert_eq(panel.ready_slot(0).item["uid"], "a")
	state.apply_packet("MarketVaultPacket", {"playerId": 9, "open": false})
	panel._process(0.0)
	assert_false(panel.visible)


func test_a_ready_item_dragged_to_the_bag_is_taken():
	_open([_item(105, "a")])
	panel._process(0.0)
	assert_true(inventory_actions.move(MarketVault.READY_BASE, Inventory.BACKPACK_START + 1))
	assert_eq(_only()["ref"], "a")


func test_a_reserved_item_asks_before_paying():
	_open([], [_reservation("r1")])
	panel._process(0.0)
	assert_true(inventory_actions.move(MarketVault.RESERVED_BASE, Inventory.BACKPACK_START))
	assert_eq(transport.sent_packets().size(), 0, "nothing paid before the answer")
	assert_true(panel._confirm.is_showing())
	panel._confirm._answer(true)
	assert_eq(_only()["ref"], "r1")


func test_the_window_lists_the_vault_chest_items():
	_open([], [], [_item(100, "v1"), _item(105, "v2", {"stackCount": 3})])
	panel._process(0.0)
	assert_eq(panel.vault_slot(0).item["uid"], "v1")
	assert_eq(panel.vault_slot(1).item["uid"], "v2")
	assert_false(panel._vault_note.visible)
	_open()
	panel._process(0.0)
	assert_true(panel._vault_note.visible, "the empty note")


func test_a_bag_item_dropped_on_the_window_is_refused_with_a_hint():
	_open()
	panel._process(0.0)
	state.local.inventory.put(Inventory.BACKPACK_START, _item(100, "bow-2"))
	var lines := state.chat.lines.size()
	panel.refuse_drop(Inventory.BACKPACK_START)
	assert_false(panel.sell_dialog.visible)
	assert_eq(state.chat.lines.size(), lines + 1)
	assert_eq(state.chat.lines[-1]["message"], MarketVaultPanel.BAG_REFUSED)
	assert_eq(transport.sent_packets().size(), 0)
	assert_false(inventory_actions.move(Inventory.BACKPACK_START, MarketVault.READY_BASE))
	assert_false(inventory_actions.move(Inventory.BACKPACK_START, MarketVault.VAULT_BASE))


func test_a_ready_item_dropped_back_on_the_window_says_nothing():
	_open([_item(105, "a")])
	panel._process(0.0)
	var lines := state.chat.lines.size()
	panel.refuse_drop(MarketVault.READY_BASE)
	assert_eq(state.chat.lines.size(), lines)


func test_a_vault_item_is_never_dragged():
	_open([], [], [_item(100, "v1")])
	panel._process(0.0)
	assert_null(panel.vault_slot(0).drag_payload())


func test_the_sell_dialog_sends_a_fame_listing():
	_open([], [], [_item(105, "s", {"stackCount": 4})])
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


func test_the_sell_dialog_refuses_without_a_price():
	_open([], [], [_item(100, "bow-3")])
	panel._process(0.0)
	assert_true(panel.collect(MarketVault.VAULT_BASE))
	panel.sell_dialog.submit()
	assert_eq(transport.sent_packets().size(), 0)
	assert_true(panel.sell_dialog.visible)


func test_the_sell_dialog_shuts_once_the_item_leaves_the_vault():
	_open([], [], [_item(100, "bow-4")])
	panel._process(0.0)
	panel.collect(MarketVault.VAULT_BASE)
	panel.sell_dialog._on_price_typed("100")
	_open()
	panel.sell_dialog.submit()
	assert_eq(transport.sent_packets().size(), 0)
	assert_false(panel.sell_dialog.visible)
	_open([], [], [_item(100, "bow-4")])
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
