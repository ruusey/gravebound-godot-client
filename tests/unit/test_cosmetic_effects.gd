extends GutTest

## Auras: cosmetic effects drawn round a player (not status effects). The wire's
## ids, the simulation that emits and moves them, the Wardrobe's Auras tab and
## the Fame Store's tabs.

class FakeClient:
	extends GraveBoundClient
	var sent: Array = []

	func is_in_game() -> bool:
		return true

	func send_server_command(line: String) -> void:
		sent.append(line)


var data: GameData
var state: RealmState
var effects: CosmeticEffects


func before_each():
	data = GameData.new()
	await data.load_from(FileContentSource.new(ProjectSettings.globalize_path("res://tests/fixtures/datadir")))
	state = RealmState.new(data, func() -> int: return 0)
	state.local.id = 1
	state.apply_packet("LoadPacket", {"players": [WireHelper.player(1, "Ruu", Vector2.ZERO)]})
	effects = CosmeticEffects.new()
	effects.state = state
	effects.content = data


func _wear(ids: Array) -> void:
	state.entities.players[1]["cosmetic_effect_ids"] = ids


func test_the_effects_load_with_the_content():
	assert_eq(String(data.cosmetic_effect(24).get("name", "")), "Toxic Miasma")
	assert_true(data.cosmetic_effect(999).is_empty())


func test_wire_ids_become_ints():
	assert_eq(CosmeticEffects.ids_from_wire([1, 24.0]), [1, 24])
	assert_eq(CosmeticEffects.ids_from_wire(null), [])


func test_an_update_carries_the_worn_auras():
	state.apply_packet("UpdatePacket", {"playerId": 1, "cosmeticEffectIds": [24, 1]})
	assert_eq(state.entities.players[1].get("cosmetic_effect_ids"), [24, 1])


func test_nothing_worn_draws_nothing():
	_wear([])
	effects.advance(0.5, Rect2(-500, -500, 1000, 1000))
	assert_eq(effects.count, 0)
	assert_true(effects.players.is_empty())


func test_a_worn_aura_emits_and_its_flies_follow_the_wearer():
	_wear([24])
	effects.advance(0.5, Rect2(-500, -500, 1000, 1000))
	assert_gt(effects.count, 0, "gas and flies")
	var flies := 0
	for i in effects.count:
		if effects.motion[i] == CosmeticEffects.BUZZ:
			flies += 1
			assert_eq(effects.owner[i], 1, "a fly keeps to its wearer")
	assert_gt(flies, 0)
	# Taken off: the wearer's record goes this frame, so the swarm goes the next.
	_wear([])
	effects.advance(0.016, Rect2(-500, -500, 1000, 1000))
	effects.advance(0.016, Rect2(-500, -500, 1000, 1000))
	for i in effects.count:
		assert_ne(effects.motion[i], CosmeticEffects.BUZZ)


func test_only_three_are_drawn():
	_wear([1, 24, 26, 1])
	effects.advance(0.1, Rect2(-500, -500, 1000, 1000))
	assert_eq(effects.players[1]["ids"].size(), 4)
	assert_eq(CosmeticEffects.MAX_WORN, 3)


func test_lightning_arcs_are_made_and_fade():
	_wear([26])
	effects.advance(0.016, Rect2(-500, -500, 1000, 1000))
	var arcs: Dictionary = effects.players[1]["arcs"]
	assert_eq(arcs.size(), 1)
	assert_eq(arcs.values()[0]["bolts"].size(), 2)


func test_other_players_auras_can_be_hidden():
	state.apply_packet("LoadPacket", {"players": [WireHelper.player(2, "Other", Vector2(64, 0))]})
	state.entities.players[2]["cosmetic_effect_ids"] = [1]
	state.settings.set_on("show_other_auras", false)
	effects.advance(0.1, Rect2(-500, -500, 1000, 1000))
	assert_false(effects.players.has(2))


func test_footprints_step_left_and_right_of_the_way_walked():
	var preview := CosmeticEffects.new()
	preview.content = data
	# The ground scrolls left, so the wearer walks right: steps land above and below the path.
	preview.preview(0.5, [60], Vector2(50, 50), 28.0, Vector2(-36, 0))
	var sides := {}
	for i in preview.count:
		if preview.shape[i] == CosmeticEffects.FOOTPRINT:
			sides[signf(preview.py[i] - (50.0 + 28.0 * 0.5))] = true
			assert_almost_eq(preview.turn[i], PI * 0.5, 0.01, "toes the way walked")
	assert_eq(sides.size(), 2, "both feet")


## The Aura drawn into a layer, whole or only what lies on the ground; what it drew.
func _drawn(ids: Array, ground_only := false) -> int:
	_wear(ids)
	effects.advance(0.3, Rect2(-500, -500, 1000, 1000))
	var layer := CosmeticEffectLayer.new()
	layer.effects = effects
	layer.ground_only = ground_only
	add_child_autofree(layer)
	await wait_process_frames(2)
	return layer.drawn


func test_every_planet_is_drawn_in_the_one_pass_under_the_body():
	assert_eq(await _drawn([70]), 3, "three planets")


func test_in_25d_the_orbit_splits_into_a_far_half_behind_and_a_near_half_in_front():
	_wear([70])
	effects.advance(0.3, Rect2(-500, -500, 1000, 1000))
	assert_true(effects.wears_orbit(1))
	var canvas := Node2D.new()
	var view := Rect2(-500, -500, 1000, 1000)
	var counts := []
	canvas.draw.connect(func() -> void:
		counts.assign([effects.draw_standing(canvas, 1, view, Transform2D.IDENTITY), effects.draw_front(canvas, 1)]))
	add_child_autofree(canvas)
	await wait_process_frames(2)
	assert_eq(counts[0] + counts[1], 3, "each planet on one board or the other")


func test_a_standing_ring_is_not_laid_on_the_ground():
	# Standing still: no footprints, and the fixture's ring is not flattened.
	assert_eq(await _drawn([60]), 2, "both rings, under the body")
	assert_eq(await _drawn([60], true), 0, "none on the 2.5D floor")


func test_only_footprints_and_flattened_rings_lie_on_the_ground():
	assert_true(CosmeticEffects.on_ground({"type": "ring", "squash": 0.42}))
	assert_false(CosmeticEffects.on_ground({"type": "ring"}))
	assert_false(CosmeticEffects.on_ground({"type": "glow"}))


func test_a_board_draws_a_shed_particle_where_its_floor_shows():
	_wear([24])
	effects.advance(0.3, Rect2(-500, -500, 1000, 1000))
	assert_gt(effects.count, 0)
	var canvas := Node2D.new()
	var view := Rect2(-500, -500, 1000, 1000)
	var counts := []
	canvas.draw.connect(func() -> void:
		counts.assign([effects.draw(canvas, view), effects.draw_standing(canvas, 1, view, Transform2D.IDENTITY),
			effects.draw_ground(canvas, view)]))
	add_child_autofree(canvas)
	await wait_process_frames(2)
	# Turned by nothing, a board shows the flat view's picture.
	assert_eq(counts[1], counts[0])
	assert_eq(counts[2], 0, "no footprints or flat rings")


func test_the_preview_shows_an_aura_without_a_world():
	var preview := CosmeticEffects.new()
	preview.content = data
	preview.preview(0.5, [24], Vector2(50, 50), 28.0, Vector2(-36, 0))
	assert_gt(preview.count, 0)


func test_the_wardrobe_auras_tab_equips_and_buys():
	var client := FakeClient.new()
	var panel := WardrobePanel.new()
	panel.setup(state, data, client)
	add_child_autofree(panel)
	state.apply_packet("WardrobeStatePacket", {"playerId": 1, "open": true, "json": JSON.stringify({
		"fame": 20000, "classId": 0, "badges": [], "skins": [],
		"cosmeticEffects": [{"id": 1, "owned": true, "cost": 2000}, {"id": 24, "owned": false, "cost": 10000}],
		"wornCosmeticEffects": [], "maxWornCosmeticEffects": 3})})
	assert_eq(state.progress.auras.size(), 2)
	assert_eq(state.progress.max_worn_auras, 3)
	panel._process(0.0)
	panel._tab = WardrobePanel.TAB_AURAS
	panel._picked_aura = 1
	panel.refresh()
	assert_eq(panel._list.get_child_count(), 2)
	var equip := _button(panel._detail, "Equip Aura")
	assert_not_null(equip)
	equip.pressed.emit()
	assert_eq(client.sent, ["/wardrobe aura 1"])
	panel._picked_aura = 24
	panel.refresh()
	assert_not_null(_button(panel._detail, "Buy for 10,000 fame"))


func _open_fame_store() -> FameStorePanel:
	var shop := ShopActions.new(state, FakeClient.new(), data)
	var fame := FameStorePanel.new()
	fame.setup(state, data, shop)
	add_child_autofree(fame)
	state.apply_packet("WardrobeStatePacket", {"playerId": 1, "open": false, "json": JSON.stringify({
		"fame": 20000, "classId": 0, "badges": [], "skins": [],
		"cosmeticEffects": [{"id": 1, "owned": false, "cost": 2000}], "wornCosmeticEffects": []})})
	state.apply_packet("OpenFameStorePacket", {"playerId": 1, "accountFame": 20000, "storeId": "fame_store"})
	fame._process(0.0)
	return fame


func test_the_fame_store_has_tabs_and_a_cosmetics_tab_for_auras():
	var fame := _open_fame_store()
	assert_eq(fame._tabs[0], FameStorePanel.COSMETICS)
	assert_eq(fame._cosmetic_rows.size(), 1, "the Aura for sale, under Cosmetics")
	assert_false(fame._cosmetic_rows[0]["button"].disabled)
	assert_true(fame._preview_pane.visible, "the preview sits beside the list, out of its scroll")
	assert_eq(fame._preview.effect_ids, [1])
	assert_false(fame._list.is_ancestor_of(fame._preview))
	assert_eq(FameStorePanel.tab_for({"category": "crystal"}), FameStorePanel.ENCHANTING)
	assert_eq(FameStorePanel.tab_for({"category": "generic", "name": "Aquapolis Key"}), FameStorePanel.KEYS)
	assert_eq(FameStorePanel.tab_for({"category": "dye"}), FameStorePanel.COSMETICS)


func test_the_fame_store_cosmetics_have_a_subtab_per_kind():
	var fame := _open_fame_store()
	state.apply_packet("WardrobeStatePacket", {"playerId": 1, "open": false, "json": JSON.stringify({
		"fame": 20000, "classId": 0, "skins": [],
		"badges": [{"id": 3, "owned": false, "cost": 1500}, {"id": 4, "owned": true, "cost": 1500}],
		"cosmeticEffects": [{"id": 1, "owned": false, "cost": 2000}], "wornCosmeticEffects": []})})
	fame._process(0.0)
	assert_eq(fame._subs, [FameStorePanel.AURAS, FameStorePanel.BADGES], "only the kinds for sale, in order")
	assert_true(fame._sub_bar.visible)
	assert_eq(fame._sub, FameStorePanel.AURAS)
	assert_true(fame._preview_pane.visible)
	fame._sub_bar.current_tab = 1
	fame._process(0.0)
	assert_eq(fame._sub, FameStorePanel.BADGES)
	assert_eq(fame._cosmetic_rows.size(), 2, "just the badges")
	assert_false(fame._preview_pane.visible, "the preview is for Auras only")
	fame._tab_bar.current_tab = 1
	fame._process(0.0)
	assert_false(fame._sub_bar.visible, "the subtabs belong to Cosmetics")


func test_the_fame_store_switches_tabs_away_from_cosmetics_and_back():
	var fame := _open_fame_store()
	assert_gt(fame._tabs.size(), 1, "the fixture's catalogue items make a second tab")
	fame._tab_bar.current_tab = 1
	fame._process(0.0)
	assert_eq(fame._tab, fame._tabs[1], "a click on another tab stays there")
	assert_eq(fame._tab_bar.current_tab, 1)
	assert_true(fame._cosmetic_rows.is_empty())
	assert_false(fame._rows.is_empty())
	assert_false(fame._preview_pane.visible)
	fame._tab_bar.current_tab = 0
	fame._process(0.0)
	assert_eq(fame._tab, FameStorePanel.COSMETICS)
	assert_eq(fame._cosmetic_rows.size(), 1)
	assert_true(fame._preview_pane.visible)


func _button(root: Node, text: String) -> Button:
	for child in root.find_children("*", "Button", true, false):
		if (child as Button).text == text:
			return child
	return null
