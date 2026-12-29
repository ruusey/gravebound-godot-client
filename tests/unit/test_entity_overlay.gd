extends GutTest

## The UI pinned to the world: tags, captions and numbers as pooled Controls.

var state: RealmState
var overlay: EntityOverlay
var now := 5000


func before_each():
	now = 5000
	state = RealmState.new(null, func() -> int: return now)
	overlay = EntityOverlay.new()
	overlay.setup(state)
	add_child_autofree(overlay)


func _tag(kind: String, id: int) -> EntityTag:
	var pool: ControlPool = overlay._player_tags if kind == "player" else overlay._enemy_tags
	return pool._live.get(id)


func test_a_player_gets_a_tag_at_its_screen_position_with_the_web_clients_layout():
	state.local.id = 1
	state.local.name = "Ruu"
	state.local.health = 50
	state.local.mana = 25
	state.local.stats = {"hp": 100, "mp": 50}
	state.local.position = Vector2(10.3, 20.6)
	state.apply_packet("LoadPacket", {"players": [WireHelper.player(1, "", Vector2.ZERO)]})
	overlay.refresh()
	var tag := _tag("player", 1)
	assert_not_null(tag)
	assert_eq(tag.position, Vector2(10.0, 21.0), "the world point on a whole pixel (no camera: 1x)")
	assert_eq(tag.size, Vector2(32.0, 32.0), "PLAYER_RENDER_SIZE at 1x")
	assert_eq(tag._name.text, "Ruu")
	# What draws is the LabelSettings colour -- a theme override is ignored --
	# which is how the local green once passed here and drew white.
	assert_eq(tag._name.label_settings.font_color, Color(0.6, 1.0, 0.6), "our own name, green")
	assert_eq(tag._name.label_settings.font_size, 16)
	assert_eq(tag._name.label_settings.outline_size, 3)
	assert_eq(tag._hp_back.position, Vector2(0.0, 32.0 + EntityTag.BAR_DROP))
	assert_eq(tag._hp.size, Vector2(16.0, EntityTag.BAR_HEIGHT), "half health, half width")
	assert_eq(tag._mp.size, Vector2(16.0, EntityTag.BAR_HEIGHT))
	assert_lt(tag._name.position.y + tag._name.size.y, tag._hp_back.position.y, "the name sits over the bars")


func test_a_remote_player_is_named_from_the_roster_in_off_white_and_culled_off_camera():
	state.local.id = 1
	state.apply_packet("LoadPacket", {"players": [WireHelper.player(1, "Ruu", Vector2.ZERO),
		WireHelper.player(2, "Mingau", Vector2(40, 0)), WireHelper.player(3, "Far", Vector2(9000, 9000))]})
	overlay.refresh()
	assert_eq(overlay.tag_count(), 2, "the far one has no tag")
	assert_eq(_tag("player", 2)._name.text, "Mingau")
	assert_eq(_tag("player", 2)._name.label_settings.font_color, Color("eeeeee"), "the web's no-role colour")
	assert_same(_tag("player", 2)._name.label_settings, EntityTag.name_settings(Color("eeeeee")),
		"one style a colour, shared by every tag")
	assert_null(_tag("player", 3))


func test_a_name_over_a_head_is_its_chat_roles_colour_ours_included():
	state.local.id = 1
	var us := WireHelper.player(1, "Ruu", Vector2.ZERO)
	var mod := WireHelper.player(2, "Mingau", Vector2(40, 0))
	mod["chatRole"] = "mod"
	state.apply_packet("LoadPacket", {"players": [us, mod]})
	overlay.refresh()
	assert_eq(_tag("player", 2)._name.label_settings.font_color, Color("40c040"), "a moderator, green")
	assert_eq(_tag("player", 1)._name.label_settings.font_color, Color(0.6, 1.0, 0.6), "no role: our own green")
	us["chatRole"] = "sysadmin"
	state.apply_packet("LoadPacket", {"players": [us]})
	overlay.refresh()
	assert_eq(_tag("player", 1)._name.label_settings.font_color, Color("ff4040"),
		"a role outranks our green, as the web shows an admin their own colour")


func test_chips_stack_over_the_head_in_table_order_and_are_counted():
	state.local.id = 1
	state.local.stats = {"hp": 100, "mp": 50}
	state.apply_packet("LoadPacket", {"players": [WireHelper.player(1, "Ruu", Vector2.ZERO),
		WireHelper.player(2, "You", Vector2(40, 0))]})
	state.apply_packet("PlayerStatePacket", {"playerId": 1, "health": 50, "mana": 10,
		"effectIds": [6, 17], "effectTimes": [], "effectStacks": [1, 3]})
	state.apply_packet("PlayerStatePacket", {"playerId": 2, "health": 50, "mana": 10,
		"effectIds": [21], "effectTimes": [], "effectStacks": [1]})
	overlay.refresh()
	assert_eq(overlay.chips, 3, "two on us, one on them")
	var head: HeadStack = _tag("player", 1)._head
	assert_eq(head._chips.get_child(0).get_child(0).text, "Invuln")
	assert_eq(head._chips.get_child(1).get_child(0).text, "Pois x3")
	assert_eq(head._chips.get_child(0).custom_minimum_size, HeadStack.CHIP_SIZE)
	assert_lt(head._chips.position.y, 0.0, "stacked upward from the head")
	assert_eq(head.position, Vector2(16.0, -EntityTag.CHIP_LIFT), "18 over the head, centred")
	# The same set again rebuilds nothing.
	var first_chip := head._chips.get_child(0)
	overlay.refresh()
	assert_eq(head._chips.get_child(0), first_chip)
	state.apply_packet("PlayerStatePacket", {"playerId": 1, "health": 50, "mana": 10,
		"effectIds": [], "effectTimes": [], "effectStacks": []})
	overlay.refresh()
	assert_eq(overlay.chips, 1)
	assert_false(head._chips.visible)


func test_unknown_ids_and_empty_slots_are_no_chip():
	state.local.id = 1
	state.apply_packet("LoadPacket", {"players": [WireHelper.player(1, "Ruu", Vector2.ZERO)]})
	state.apply_packet("PlayerStatePacket", {"playerId": 1, "health": 50, "mana": 10,
		"effectIds": [-1, 99], "effectTimes": [], "effectStacks": []})
	overlay.refresh()
	assert_eq(overlay.chips, 0)


func test_what_a_player_said_floats_over_their_head_and_only_theirs():
	state.local.id = 1
	state.local.name = "Ruu"
	state.apply_packet("LoadPacket", {"players": [WireHelper.player(1, "Ruu", Vector2.ZERO),
		WireHelper.player(2, "Mingau", Vector2(40, 0)), WireHelper.player(3, "Far", Vector2(9000, 9000))]})
	state.apply_packet("TextPacket", {"from": "Mingau", "to": "", "message": "hi"})
	state.apply_packet("TextPacket", {"from": "Far", "to": "", "message": "unseen"})
	state.apply_packet("TextPacket", {"from": "SYSTEM", "to": "", "message": "Welcome"})
	overlay.refresh()
	assert_eq(overlay.bubbles, 1, "one over Mingau; Far is off camera, SYSTEM has no head")
	var head: HeadStack = _tag("player", 2)._head
	assert_eq(head._bubble_text.text, "hi")
	assert_lt(head._bubble.position.y, 0.0, "over the head")
	state.apply_packet("TextPacket", {"from": "Ruu", "to": "", "message": "a line long enough to wrap onto a second row of the bubble, easily"})
	overlay.refresh()
	assert_eq(overlay.bubbles, 2, "and ours over us")
	var ours: HeadStack = _tag("player", 1)._head
	assert_lte(ours._bubble_text.custom_minimum_size.x, HeadStack.BUBBLE_WRAP, "wrapped at 180")
	now += ChatBubbles.BASE_MS + 2 * ChatBubbles.PER_CHAR_MS - 250
	overlay.refresh()
	assert_almost_eq(head._bubble.modulate.a, 0.5, 0.01, "fading through its last half second")
	now += 5000
	overlay.refresh()
	assert_eq(overlay.bubbles, 0, "gone when their time is up")


func test_a_bubble_sits_over_the_chips_when_there_are_any():
	state.local.id = 1
	state.local.name = "Ruu"
	state.apply_packet("LoadPacket", {"players": [WireHelper.player(1, "Ruu", Vector2.ZERO)]})
	state.apply_packet("TextPacket", {"from": "Ruu", "to": "", "message": "hi"})
	overlay.refresh()
	var head: HeadStack = _tag("player", 1)._head
	var alone := head._bubble.position.y
	state.apply_packet("PlayerStatePacket", {"playerId": 1, "health": 50, "mana": 10,
		"effectIds": [6], "effectTimes": [], "effectStacks": []})
	overlay.refresh()
	assert_lt(head._bubble.position.y, alone, "lifted by a chip")
	assert_lt(head._bubble.position.y + head._bubble.size.y, head._chips.position.y + 0.01)


func test_an_enemy_gets_a_bar_only_while_hurt_and_chips_the_moment_effects_arrive():
	state.apply_packet("LoadPacket", {"enemies": [WireHelper.enemy(3, 1, Vector2.ZERO, 0, 100)]})
	overlay.refresh()
	assert_null(_tag("enemy", 3), "nothing over a whole enemy with no status")
	assert_eq(overlay.bar_count(), 0, "the bar is the wound, not the creature")
	state.entities.enemies[3]["health"] = 40
	state.entities.enemies[3]["effects"] = [21]
	overlay.refresh()
	assert_eq(overlay.bar_count(), 1)
	assert_almost_eq(overlay._bars._filled[0], 0.4, 0.001)
	var tag := _tag("enemy", 3)
	assert_not_null(tag, "a tag for the chips")
	assert_false(tag._hp.visible, "its bar is EnemyBars', not the tag's")
	assert_false(tag._name.visible)
	assert_eq(overlay._bars._at[0], tag.position, "the bar sits on the tag's anchor")
	assert_eq(overlay.chips, 1)


func test_what_an_enemy_is_immune_to_is_a_row_of_icons_under_it_and_no_chip():
	state.apply_packet("LoadPacket", {"enemies": [WireHelper.enemy(3, 1, Vector2.ZERO, 0, 100)]})
	state.entities.enemies[3]["immune_effects"] = [2.0, 3.0]
	overlay.refresh()
	assert_eq(overlay.mark_count(), 2, "one icon a status")
	assert_eq(overlay.chips, 0)
	assert_null(_tag("enemy", 3), "no tag of its own")
	var size := float(state.entities.enemies[3]["size"])
	var row := Rect2(overlay._marks._at[0], Vector2(EnemyMarks.SIDE * 2 + EnemyMarks.GAP, EnemyMarks.SIDE))
	assert_almost_eq(row.get_center().x, size * 0.5, 1.0, "centred")
	assert_gte(row.position.y, size, "below the body")


func test_an_invulnerable_enemy_shows_a_shield_alone():
	state.apply_packet("LoadPacket", {"enemies": [WireHelper.enemy(3, 1, Vector2.ZERO, 0, 100)]})
	state.entities.enemies[3]["immune_effects"] = [2, 3, 15]
	state.entities.enemies[3]["effects"] = [-1, 6, 21]
	overlay.refresh()
	assert_eq(overlay._marks._icons, [EnemyMarks.texture_for(EnemyMarks.INVINCIBLE)])
	assert_eq(overlay.chips, 1, "its other statuses keep their chips")
	state.settings.set_on("show_status_chips", false)
	overlay.refresh()
	assert_eq(overlay.mark_count(), 0, "the setting hides the icons too")


func test_every_immunity_icon_is_drawn_whole():
	for mark in EnemyMarks.ART:
		var rows: Array = EnemyMarks.ART[mark]
		assert_eq(rows.size(), EnemyMarks.GRID)
		for row: String in rows:
			assert_eq(row.length(), EnemyMarks.GRID)
	assert_eq(EnemyMarks.of([], [2, 77, 78, -1]), [2, EnemyMarks.OTHER], "one cross for any status without an icon")


func test_a_tag_is_freed_with_its_entity():
	state.apply_packet("LoadPacket", {"enemies": [WireHelper.enemy(3, 1, Vector2.ZERO, 0, 100)]})
	state.entities.enemies[3]["effects"] = [21]
	overlay.refresh()
	assert_eq(overlay.tag_count(), 1)
	state.apply_packet("UnloadPacket", {"enemies": [3]})
	overlay.refresh()
	assert_eq(overlay.tag_count(), 0, "swept, not left behind")


func test_a_caption_is_placed_under_the_near_portal_only():
	state.apply_packet("LoadPacket", {"portals": [
		WireHelper.portal(6, 1, Vector2(12, 12), "Deep Beach", 2),
		WireHelper.portal(7, 1, Vector2(9000, 9000), "Far Beach", 1),
		WireHelper.portal(8, 1, Vector2(50, 12)),
	]})
	overlay.refresh()
	assert_eq(overlay.captions, 1, "the near one with a realm behind it")
	var label: Label = overlay._labels._captions._live[6]
	assert_eq(label.text, "Deep Beach  -  T2")
	assert_eq(label.label_settings.font_color, PortalCard.TIERED)
	assert_false(label.has_theme_stylebox_override("normal"), "no card unless we stand on it")
	assert_gt(label.position.y, 12.0 + GameConstants.TILE_SIZE, "under the portal")
	assert_eq(label.label_settings.font_size, FloatingLabels.CAPTION_SIZE)


func test_the_portal_we_stand_on_expands_into_its_card():
	state.local.id = 1
	state.local.position = Vector2(12, 12)
	state.apply_packet("LoadPacket", {"portals": [
		WireHelper.portal(6, 1, Vector2(12, 12), "Deep Beach", 2),
		WireHelper.portal(7, 1, Vector2(300, 12), "Far Beach", 1),
	]})
	overlay.refresh()
	var near: Label = overlay._labels._captions._live[6]
	assert_string_contains(near.text, "Deep Beach   [T2]")
	assert_string_contains(near.text, "0 in realm")
	assert_string_contains(near.text, "Modifiers revealed on entry")
	assert_true(near.has_theme_stylebox_override("normal"), "boxed")
	assert_eq(near.horizontal_alignment, HORIZONTAL_ALIGNMENT_CENTER)
	var far: Label = overlay._labels._captions._live[7]
	assert_eq(far.text, "Far Beach", "tier 1 and no difficulty: no badge")
	assert_false(far.has_theme_stylebox_override("normal"))
	# Walk away: the card folds back into the line and the box goes.
	state.local.position = Vector2(200, 200)
	overlay.refresh()
	assert_eq(near.text, "Deep Beach  -  T2")
	assert_false(near.has_theme_stylebox_override("normal"))


func test_combat_numbers_are_centred_fade_and_shrink_and_are_culled():
	state.apply_packet("TextEffectPacket", {"textEffectId": 0, "entityType": 1,
		"targetEntityId": 0, "text": "42", "posX": 12.0, "posY": 12.0})
	state.apply_packet("TextEffectPacket", {"textEffectId": 0, "entityType": 1,
		"targetEntityId": 0, "text": "7", "posX": 9000.0, "posY": 9000.0})
	overlay.refresh()
	assert_eq(overlay.texts, 1, "the one in view")
	var label: Label = overlay._labels._numbers._live.values()[0]
	assert_eq(label.text, "42")
	assert_eq(label.label_settings.font_size, 24)
	assert_almost_eq(label.scale.x, 1.2, 0.0001, "fresh: a fifth bigger")
	assert_almost_eq(label.modulate.a, 1.0, 0.0001)
	assert_almost_eq(label.position.x + label.size.x * 0.5, 12.0, 1.0, "centred on the hit")
	state.advance(DamageText.LIFE + 0.1, Vector2.ZERO, 0.0)
	overlay.refresh()
	assert_eq(overlay.texts, 0, "gone when spent")
	assert_eq(overlay._labels._numbers.size(), 0, "and its label with it")


func test_without_a_state_there_is_nothing():
	var bare := EntityOverlay.new()
	add_child_autofree(bare)
	bare.refresh()
	assert_eq(bare.tag_count(), 0)
	assert_eq(bare.chips + bare.bubbles + bare.captions + bare.texts, 0)


func test_in_2_5d_a_players_tag_is_centred_on_its_hit_point_at_its_full_size():
	overlay.project_3d = true
	# A stand-in camera: double scale, shifted, as a turned 3D camera might map it.
	overlay.world_point = func(world: Vector2, height: float) -> Variant:
		return world * 2.0 + Vector2(7.0, -3.0) if height == 0.0 else null
	overlay.world_scale = func(_world: Vector2, _height: float) -> float: return 2.0
	var render := float(GameConstants.PLAYER_RENDER_SIZE)
	var body := float(GameConstants.PLAYER_SIZE)
	var box: Rect2 = overlay._box(Transform2D(), Vector2(40, 60), render, false, body)
	var hit := Vector2(40, 60) + Vector2(body, body) * 0.5
	assert_almost_eq(box.get_center(), hit * 2.0 + Vector2(7.0, -3.0), Vector2.ONE * 0.001)
	assert_almost_eq(box.size, Vector2(render, render) * 2.0, Vector2.ONE * 0.001)


func test_in_2_5d_a_bags_preview_hangs_straight_down_the_screen_from_its_tile_at_any_height():
	state.apply_packet("LoadPacket", {"containers": [{"lootContainerId": 7, "tier": 0, "isChest": false,
		"items": [{"itemId": 1}], "pos": {"x": 40.0, "y": 60.0}}]})
	overlay.project_3d = true
	overlay.exact = true
	# A stand-in turned camera: world +x runs down the screen.
	overlay.world_point = func(world: Vector2, _height: float) -> Variant:
		return Vector2(-world.y, world.x) * 2.0 + Vector2(300.0, 100.0)
	overlay.world_scale = func(_world: Vector2, _height: float) -> float: return 2.0
	overlay.refresh()
	assert_eq(overlay._loot.shown, 1, "shown with the camera lowered too")
	var tile := float(GameConstants.TILE_SIZE)
	var spot := Vector2(40.0, 60.0) + Vector2(tile, tile) * 0.5
	var expected: Vector2 = (Vector2(-spot.y, spot.x) * 2.0 + Vector2(300.0, 100.0)
		+ Vector2(0.0, tile * 0.5 * 2.0)).round()
	var grid := overlay._loot.preview(7)
	var probe := LootPreview.new()
	add_child_autofree(probe)
	probe.show_items([null])
	probe.place(expected)
	assert_eq(grid.position, probe.position, "under the bag on screen, not off along the world's y")


## A stand-in turned 3D camera for the 2.5D number tests: world +x runs down the
## screen and world -y (the flat view's up) runs right, at twice the scale.
func _turned_camera() -> void:
	overlay.project_3d = true
	overlay.world_view = Rect2(-1000.0, -1000.0, 2000.0, 2000.0)
	overlay.world_point = func(world: Vector2, height: float) -> Variant:
		return Vector2(-world.y, world.x) * 2.0 + Vector2(300.0, 100.0) - Vector2(0.0, height * 2.0)
	overlay.world_scale = func(_world: Vector2, _height: float) -> float: return 2.0


func _number_centre() -> Vector2:
	var label: Label = overlay._labels._numbers._live.values()[0]
	return label.position + label.size * 0.5


func test_in_2_5d_a_number_shows_over_its_targets_head_at_any_orbit():
	state.apply_packet("LoadPacket", {"enemies": [WireHelper.enemy(5, 1, Vector2(40, 60))]})
	# A shot that landed on the enemy's side: the number still goes over its head.
	state.apply_packet("TextEffectPacket", {"textEffectId": 0, "entityType": GameConstants.ENTITY_ENEMY,
		"targetEntityId": 5, "text": "42", "posX": 30.0, "posY": 70.0})
	_turned_camera()
	overlay.refresh()
	assert_eq(overlay.texts, 1)
	var enemy: Dictionary = state.entities.enemies[5]
	var box: Rect2 = overlay._box(Transform2D(), state.entities.render_position(enemy), float(enemy.get("size", 16)))
	var over_head := Vector2(box.get_center().x, box.position.y - EntityOverlay.NUMBER_CLEAR)
	assert_almost_eq(_number_centre(), over_head, Vector2.ONE * 1.0, "centred over its body, clear of its bar")


func test_in_2_5d_a_number_floats_straight_up_the_screen():
	state.apply_packet("LoadPacket", {"enemies": [WireHelper.enemy(5, 1, Vector2(40, 60))]})
	state.apply_packet("TextEffectPacket", {"textEffectId": 0, "entityType": GameConstants.ENTITY_ENEMY,
		"targetEntityId": 5, "text": "42", "posX": 0.0, "posY": 0.0})
	_turned_camera()
	overlay.refresh()
	var before := _number_centre()
	state.advance(0.5, Vector2.ZERO, 0.0)
	overlay.refresh()
	var moved := _number_centre() - before
	assert_almost_eq(moved.x, 0.0, 1.0, "not off along the world's y")
	assert_almost_eq(moved.y, -DamageText.RISE_PX_PER_SEC * 0.5 * 2.0, 1.0, "up the screen at the view's scale")


func test_in_2_5d_numbers_on_one_target_stack_up_the_screen():
	state.apply_packet("LoadPacket", {"enemies": [WireHelper.enemy(5, 1, Vector2(40, 60))]})
	for text in ["42", "17"]:
		state.apply_packet("TextEffectPacket", {"textEffectId": 0, "entityType": GameConstants.ENTITY_ENEMY,
			"targetEntityId": 5, "text": text, "posX": 0.0, "posY": 0.0})
	_turned_camera()
	overlay.refresh()
	var first: Label = overlay._labels._numbers._live[1]
	var second: Label = overlay._labels._numbers._live[2]
	var first_centre := first.position + first.size * 0.5
	var second_centre := second.position + second.size * 0.5
	assert_almost_eq(second_centre.x, first_centre.x, 1.0)
	assert_almost_eq(first_centre.y - second_centre.y, DamageText.STACK_STEP * 2.0, 1.0,
		"the later one a step higher on screen")


func test_in_2_5d_a_number_whose_target_is_gone_shows_over_its_spot():
	state.apply_packet("TextEffectPacket", {"textEffectId": 0, "entityType": GameConstants.ENTITY_ENEMY,
		"targetEntityId": 99, "text": "42", "posX": 30.0, "posY": 70.0})
	_turned_camera()
	overlay.refresh()
	var spot: Vector2 = overlay.world_point.call(Vector2(30.0, 70.0), EntityOverlay.NUMBER_LIFT)
	assert_almost_eq(_number_centre(), spot, Vector2.ONE * 1.0)


func test_the_worn_badge_from_the_wire_shows_beside_the_name_ours_included():
	var content := GameData.new()
	var sheet := ImageTexture.create_from_image(Image.create(16, 16, false, Image.FORMAT_RGBA8))
	content.sprites.store("badges.png", sheet)
	content.library.badges[1] = {"badgeId": 1, "spriteKey": "badges.png", "row": 0, "col": 0, "spriteSize": 16}
	overlay.setup(state, content)
	state.local.id = 1
	var us := WireHelper.player(1, "Ruu", Vector2.ZERO)
	us["badgeId"] = 1
	var other := WireHelper.player(2, "Mingau", Vector2(40, 0))
	state.apply_packet("LoadPacket", {"players": [us, other]})
	overlay.refresh()
	assert_true(_tag("player", 1)._badge.visible, "our own badge")
	assert_same(_tag("player", 1)._badge.texture.atlas, sheet, "cut from the badge's sheet")
	assert_false(_tag("player", 2)._badge.visible, "nothing beside a name wearing no badge")


func test_the_supporter_badge_shows_only_beside_a_supporters_name_never_on_an_enemy():
	var badge := ImageTexture.create_from_image(Image.create(16, 16, false, Image.FORMAT_RGBA8))
	var tag := EntityTag.new()
	add_child_autofree(tag)
	assert_false(tag._badge.visible, "hidden until a supporter is shown")
	tag.show_enemy(Vector2.ZERO, 32.0, 50, 100, [], [])
	assert_false(tag._badge.visible, "never on an enemy or NPC")
	tag.show_player(Vector2.ZERO, 32.0, "Ruu", Color.WHITE, 1, 1, 1, 1, [], [], {}, 0, "", badge)
	assert_true(tag._badge.visible, "a supporter's badge")
	assert_same(tag._badge.texture, badge)
	assert_eq(tag._badge.size, Vector2(EntityTag.BADGE_SIZE, EntityTag.BADGE_SIZE), "drawn 16 px")
	assert_lt(tag._badge.position.x + EntityTag.BADGE_SIZE, tag._name.position.x, "left of the name")
	var group_left := tag._badge.position.x
	var group_right := tag._name.position.x + tag._name.size.x
	assert_almost_eq((group_left + group_right) * 0.5, 16.0, 1.0, "badge and name centred under the sprite together")
	assert_almost_eq(tag._badge.position.y + EntityTag.BADGE_SIZE * 0.5,
		tag._name.position.y + EntityTag.letter_middle(tag._name), 1.0, "level with the letters")
	assert_gt(tag._badge.position.y + EntityTag.BADGE_SIZE * 0.5, tag._name.position.y + tag._name.size.y * 0.5,
		"lower than the label box's middle, which sits above the lowercase letters")
	tag.show_enemy(Vector2.ZERO, 30.0, 40, 100, [], [])
	assert_false(tag._badge.visible, "gone when the pooled tag turns into an enemy's")
	tag.show_player(Vector2.ZERO, 32.0, "Other", Color.WHITE, 1, 1, 1, 1, [], [], {}, 0, "", null)
	assert_false(tag._badge.visible, "not for a player who isn't a supporter")


## A player standing in a column of buffs with a number about it.
func _buffed_player_hit() -> void:
	state.local.id = 1
	state.local.stats = {"hp": 100, "mp": 50}
	state.apply_packet("LoadPacket", {"players": [WireHelper.player(1, "Ruu", Vector2(40, 60))]})
	state.apply_packet("PlayerStatePacket", {"playerId": 1, "health": 50, "mana": 10,
		"effectIds": [4, 19, 14, 18, 6], "effectTimes": [], "effectStacks": [1, 1, 1, 1, 1]})
	state.apply_packet("TextEffectPacket", {"textEffectId": 0, "entityType": GameConstants.ENTITY_PLAYER,
		"targetEntityId": 1, "text": "42", "posX": 0.0, "posY": 0.0})


func _assert_number_beside_the_chips() -> void:
	var column := _tag("player", 1).chip_column()
	assert_true(column.has_area(), "the buffs are up")
	var label: Label = overlay._labels._numbers._live.values()[0]
	var left := label.position.x + label.size.x * 0.5 * (1.0 - label.scale.x)
	assert_gte(left, column.end.x, "right of the chips, not over them")


func test_a_number_on_a_buffed_player_floats_beside_the_chips():
	_buffed_player_hit()
	overlay.refresh()
	_assert_number_beside_the_chips()
	state.advance(0.5, Vector2.ZERO, 0.0)
	overlay.refresh()
	_assert_number_beside_the_chips()


func test_in_2_5d_a_number_on_a_buffed_player_floats_beside_the_chips():
	_buffed_player_hit()
	_turned_camera()
	overlay.refresh()
	_assert_number_beside_the_chips()


func test_a_number_without_chips_stays_centred():
	state.local.id = 1
	state.local.stats = {"hp": 100, "mp": 50}
	state.apply_packet("LoadPacket", {"players": [WireHelper.player(1, "Ruu", Vector2(40, 60))]})
	state.apply_packet("TextEffectPacket", {"textEffectId": 0, "entityType": GameConstants.ENTITY_PLAYER,
		"targetEntityId": 1, "text": "42", "posX": 50.0, "posY": 70.0})
	overlay.refresh()
	assert_almost_eq(_number_centre().x, 50.0, 1.0)


func test_numbers_draw_over_every_tag_made_after_them():
	_buffed_player_hit()
	overlay.refresh()
	state.apply_packet("LoadPacket", {"players": [WireHelper.player(2, "Late", Vector2(80, 60))]})
	overlay.refresh()
	var label: Label = overlay._labels._numbers._live.values()[0]
	var late := _tag("player", 2)
	assert_true(late.get_parent().get_index() < label.get_parent().get_index(),
		"the numbers' layer sits after the tags' layer")
