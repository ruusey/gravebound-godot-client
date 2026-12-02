extends GutTest

## The 2.5D view draws shots and effects as the flat view does; orbiting the camera
## only changes how they are seen.

var state: RealmState
var content: GameData
var view: WorldView3D
var now := 1000


func before_each():
	now = 1000
	content = GameData.new()
	await content.load_from(FileContentSource.new(ProjectSettings.globalize_path("res://tests/fixtures/datadir")))
	state = RealmState.new(content, func() -> int: return now)
	state.local.id = 1
	view = WorldView3D.new()
	view.setup(state, content)
	add_child_autofree(view)


static func _texture(width: int, height: int) -> ImageTexture:
	return ImageTexture.create_from_image(Image.create(width, height, false, Image.FORMAT_RGBA8))


## The world vectors a sprite's right and top edges span, from its local quad.
static func _edges(texture: Texture2D, basis: Basis) -> Array:
	var pixel := 1.0 / float(texture.get_height())
	return [basis * Vector3(float(texture.get_width()) * pixel, 0.0, 0.0), basis * Vector3(0.0, 1.0, 0.0)]


func test_a_flat_shot_lies_on_the_floor_turned_as_the_flat_view_turns_it():
	var texture := _texture(8, 8)
	var turn := 0.6
	var edges := _edges(texture, view._projectile_basis(texture, Transform2D(turn, Vector2(10, 10), 0.0, Vector2.ZERO), Vector2.ZERO))
	# The flat view's x axis (cos, sin) and up (-y) axis, with 2D y as 3D z.
	assert_almost_eq(edges[0], Vector3(cos(turn), 0.0, sin(turn)) * 10.0, Vector3.ONE * 0.001)
	assert_almost_eq(edges[1], Vector3(sin(turn), 0.0, -cos(turn)) * 10.0, Vector3.ONE * 0.001)


func test_a_non_square_sprite_is_stretched_into_its_square_as_in_the_flat_view():
	var texture := _texture(8, 16)
	var edges := _edges(texture, view._projectile_basis(texture, Transform2D(0.0, Vector2(10, 10), 0.0, Vector2.ZERO), Vector2.ZERO))
	assert_almost_eq(edges[0].length(), 10.0, 0.001)
	assert_almost_eq(edges[1].length(), 10.0, 0.001)


func test_an_upright_shot_faces_the_camera_pointing_where_its_heading_points_on_screen():
	var texture := _texture(8, 8)
	var turn := 2.2
	view._bullets_upright = true
	var camera := Basis.from_euler(Vector3(-deg_to_rad(20.0), 1.1, 0.0))
	view._camera.transform = Transform3D(camera, Vector3(0, 300, 600))
	var edges := _edges(texture, view._projectile_basis(texture, Transform2D(turn, Vector2(10, 10), 0.0, Vector2.ZERO), Vector2(cos(turn), sin(turn))))
	var seen: Vector3 = camera.transposed() * edges[0]
	var heading := camera.transposed() * Vector3(cos(turn), 0.0, sin(turn))
	assert_almost_eq(seen.z, 0.0, 0.001, "in the screen plane")
	assert_almost_eq(Vector2(seen.x, seen.y).angle_to(Vector2(heading.x, heading.y)), 0.0, 0.001)
	assert_almost_eq(seen.length(), 10.0, 0.001, "full size, not foreshortened")


func _effect(at: Vector2, target := Vector2.ZERO) -> void:
	state.apply_packet("CreateEffectPacket", {"effectType": 0, "posX": at.x, "posY": at.y,
		"radius": 40.0, "duration": 1000, "targetPosX": target.x, "targetPosY": target.y,
		"tier": 2, "ownerId": 1})


func test_an_effect_round_its_owner_turns_with_the_orbit_so_its_up_stays_up_on_screen():
	view._yaw = 0.9
	_effect(Vector2(40, 60))
	view._place_effect_slots(Vector2.ZERO)
	var slot: WorldView3D.EffectSlot = view._fx_slots[0]
	assert_almost_eq(slot.transform * Vector2(40, 60), Vector2(40, 60), Vector2.ONE * 0.001, "turned about its anchor")
	# Up the flat screen lands on the floor straight away from the camera.
	var raised: Vector2 = slot.transform * Vector2(40, 50) - Vector2(40, 60)
	assert_almost_eq(raised, Vector2(-sin(0.9), -cos(0.9)) * 10.0, Vector2.ONE * 0.001)


func test_an_aimed_effect_stays_fixed_to_the_world():
	view._yaw = 0.9
	_effect(Vector2(40, 60), Vector2(200, 60))
	view._place_effect_slots(Vector2.ZERO)
	assert_eq(view._fx_slots[0].transform, Transform2D.IDENTITY)


func test_a_cast_bar_stands_over_the_casters_head_and_not_on_the_floor():
	state.apply_packet("LoadPacket", {"players": [WireHelper.player(2, "them", Vector2(30, 30))]})
	state.apply_packet("AbilityCastStartPacket", {"playerId": 2, "abilityId": 13006, "slot": 0,
		"durationMs": 1000, "worldTargetX": 80.0, "worldTargetY": 30.0})
	view._place_cast_bars()
	assert_true(view._cast_bars[0].visible)
	assert_gt(view._cast_bars[0].position.y, float(GameConstants.PLAYER_RENDER_SIZE) * 0.5)
	assert_false(view._fx_renderer.cast_bars, "the floor's copy is off")


func _standing_effect(kind: int, at: Vector2, radius := 40.0) -> void:
	state.apply_packet("CreateEffectPacket", {"effectType": kind, "posX": at.x, "posY": at.y,
		"radius": radius, "duration": 1000, "targetPosX": 0.0, "targetPosY": 0.0, "tier": 0, "ownerId": 1})


func test_a_holy_beam_stands_on_its_spot_while_its_impact_stays_on_the_floor():
	_standing_effect(EffectType.HOLY_BEAM, Vector2(40, 60))
	view._place_effect_slots(Vector2.ZERO)
	assert_eq(view._fx_slots[0].part, Callable(FxHolyBeam.ground), "the floor draws only the ground half")
	var standing: WorldView3D.StandingEffect = view._standing[0]
	assert_true(standing.sprite.visible)
	assert_eq(standing.slot.part, Callable(FxHolyBeam.raised))
	assert_eq(standing.sprite.position, Vector3(40, 0, 60), "planted at the effect's spot")
	assert_eq(standing.sprite.billboard, BaseMaterial3D.BILLBOARD_ENABLED, "facing the camera like the props")
	# The effect's pos is the canvas's ground line, which the offset puts at the node.
	var reach := FxHolyBeam.standing_size(state.abilities.effects[0])
	var scale := 1.0 / standing.sprite.pixel_size
	var ground_line: Vector2 = standing.slot.transform * Vector2(40, 60)
	assert_almost_eq(ground_line, Vector2(reach.x, reach.y) * scale, Vector2.ONE * 0.01)
	var size := Vector2(standing.viewport.size)
	# Sprite space runs up from the node: the canvas's bottom edge is at offset - h/2,
	# and the ground line is (h - its row) above that, which must land on 0.
	var bottom := standing.sprite.offset.y - size.y * 0.5
	assert_almost_eq(bottom + (size.y - ground_line.y), 0.0, 1.0, "the ground line sits on the floor")


func test_an_effect_that_does_not_stand_is_drawn_whole_on_the_floor():
	_effect(Vector2(40, 60))
	view._place_effect_slots(Vector2.ZERO)
	assert_false(view._fx_slots[0].part.is_valid())
	assert_true(view._standing.is_empty())


func test_standing_effects_past_the_cap_lie_whole_on_the_floor_and_go_when_they_end():
	for i in view._max_standing + 1:
		_standing_effect(EffectType.DRUID_MOONLIGHT, Vector2(i * 10, 0))
	view._place_effect_slots(Vector2.ZERO)
	var split := view._fx_slots.filter(func(slot: WorldView3D.EffectSlot) -> bool: return slot.part.is_valid())
	assert_eq(split.size(), view._max_standing)
	assert_eq(view._standing.size(), view._max_standing)
	state.abilities.effects.clear()
	view._update_effects(Vector2.ZERO)
	for standing: WorldView3D.StandingEffect in view._standing:
		assert_false(standing.sprite.visible)
		assert_eq(standing.viewport.render_target_update_mode, SubViewport.UPDATE_DISABLED)


func test_every_standing_type_draws_both_halves_without_error():
	var log := ErrorLog.new()
	OS.add_logger(log)
	for kind in [EffectType.HOLY_BEAM, EffectType.DRUID_MOONLIGHT, EffectType.DIVINE_BEAM,
			EffectType.PALADIN_DIVINE_BEAM, EffectType.FIRE_PILLAR, EffectType.WIZARD_FROST_SPIKE,
			EffectType.WIZARD_SUPERNOVA, EffectType.BANNER_RAISE, EffectType.SMITE_FLASH,
			EffectType.KNIGHT_HOLD_YOUR_GROUND]:
		assert_false(FxStanding.parts(kind).is_empty(), EffectType.NAMES[kind])
		for progress in [0.0, 0.2, 0.5, 0.9]:
			state.abilities.effects.clear()
			_standing_effect(kind, Vector2(20, 20))
			state.abilities.effects[-1]["started"] = now - int(progress * 1000)
			view._place_effect_slots(Vector2.ZERO)
			await wait_process_frames(1)
		var reach: Vector2 = FxStanding.parts(kind)[2].call(state.abilities.effects[0])
		assert_gt(reach.x, 0.0, EffectType.NAMES[kind])
		assert_gt(reach.y, 0.0, EffectType.NAMES[kind])
	OS.remove_logger(log)
	assert_eq(log.errors, [], "no half errored")


func test_water_on_the_floor_animates_like_the_flat_view():
	state.apply_packet("LoadMapPacket", {"realmId": 1, "tiles": [WireHelper.tile(10, 0, 0, 0), WireHelper.tile(1, 0, 1, 0)]})
	await wait_process_frames(4)
	assert_true(view._ground_liquid.visible, "the animated liquid layer is on")
	assert_true(view._ground_renderer.skip_liquids, "the ground leaves the water to it")
	assert_eq(view._ground_viewport.render_target_update_mode, SubViewport.UPDATE_ALWAYS,
		"the floor re-renders every frame while water is on it")


func test_a_floor_without_liquid_stays_rendered_once():
	state.apply_packet("LoadMapPacket", {"realmId": 1, "tiles": [WireHelper.tile(1, 0, 0, 0), WireHelper.tile(1, 0, 1, 0)]})
	await wait_process_frames(4)
	assert_ne(view._ground_viewport.render_target_update_mode, SubViewport.UPDATE_ALWAYS)


func test_static_liquids_setting_paints_water_into_the_still_ground():
	state.settings.set_on("animated_liquids", false)
	state.apply_packet("LoadMapPacket", {"realmId": 1, "tiles": [WireHelper.tile(10, 0, 0, 0)]})
	await wait_process_frames(4)
	assert_false(view._ground_liquid.visible)
	assert_false(view._ground_renderer.skip_liquids)
	assert_ne(view._ground_viewport.render_target_update_mode, SubViewport.UPDATE_ALWAYS)
	state.settings.set_on("animated_liquids", true)


const WALL := 2


func _load_walls(cells: Array) -> void:
	var tiles: Array = []
	for cell: Vector2i in cells:
		tiles.append(WireHelper.tile(WALL, GameConstants.COLLISION_LAYER, cell.x, cell.y))
	state.apply_packet("LoadMapPacket", {"realmId": 1, "tiles": tiles})


## Builds until every chunk in reach is up (a few are built a frame), clearing
## the tile change flags after each frame as the projected ground does.
func _settle(centre: Vector2) -> void:
	for i in 20:
		view._update_map(centre)
		state.tiles.cleared = false
		state.tiles.changed_cells.clear()


func _wall_vertices() -> int:
	var total := 0
	for instance: MeshInstance3D in view._map_root.find_children("*", "MeshInstance3D", true, false):
		# The shells only, not their outline strips.
		if instance.material_override == view._wall_outline:
			continue
		if not instance.is_queued_for_deletion() and not instance.get_parent().is_queued_for_deletion():
			total += instance.mesh.surface_get_array_len(0)
	return total


func test_walls_past_the_floors_reach_are_not_built_and_go_when_left_behind():
	var near := Vector2i(2, 2)
	var far := Vector2i(400, 2)
	_load_walls([near, far])
	_settle(Vector2(near) * GameConstants.TILE_SIZE)
	assert_true(view._chunks.has(WorldView3D._chunk_of(near)))
	assert_false(view._chunks.has(WorldView3D._chunk_of(far)), "far past the floor: nothing to stand on")
	var left: Node3D = view._chunks[WorldView3D._chunk_of(near)]
	_settle(Vector2(far) * GameConstants.TILE_SIZE)
	assert_true(view._chunks.has(WorldView3D._chunk_of(far)))
	assert_false(view._chunks.has(WorldView3D._chunk_of(near)))
	assert_true(left.is_queued_for_deletion(), "the chunk left behind is freed")


func test_a_changed_cell_rebuilds_only_its_own_chunk():
	_load_walls([Vector2i(2, 2), Vector2i(20, 2)])
	_settle(Vector2(64, 64))
	var untouched: Node3D = view._chunks[WorldView3D._chunk_of(Vector2i(20, 2))]
	var touched: Node3D = view._chunks[WorldView3D._chunk_of(Vector2i(2, 2))]
	_load_walls([Vector2i(3, 2)])
	_settle(Vector2(64, 64))
	assert_true(touched.is_queued_for_deletion())
	assert_same(view._chunks[WorldView3D._chunk_of(Vector2i(20, 2))], untouched)


func test_touching_walls_in_two_chunks_still_hide_the_face_between_them():
	var last := WorldView3D.MAP_CHUNK - 1
	_load_walls([Vector2i(last, 0), Vector2i(last + 1, 0)])
	_settle(Vector2.ZERO)
	# Two cubes, each a top and three open sides: 8 quads of 6 vertices.
	assert_eq(_wall_vertices(), 8 * 6)


## Orbit, tilt and lower the camera over `at` as the player's own wheel and keys do.
func _aim_camera(at: Vector2, yaw: float, pitch: float, descent: float) -> void:
	view._yaw = yaw
	view._pitch = pitch
	view._descent = descent
	view._descent_goal = descent
	view._cam_follow = at
	view._follow_camera(at, 0.0)


const CAMERAS := [[0.0, 55.0, 0.0], [0.9, 55.0, 0.0], [2.4, 25.0, 0.0], [-1.7, 80.0, 0.0],
	[0.6, 55.0, 0.3], [3.0, 40.0, 0.7]]


func test_a_character_is_drawn_centred_on_its_hitbox_from_every_camera():
	state.apply_packet("LoadPacket", {"players": [WireHelper.player(2, "them", Vector2(100, 100))]})
	var player: Dictionary = state.entities.players[2]
	var body := float(player.get("size", GameConstants.PLAYER_SIZE))
	var hit := state.entities.render_position(player) + Vector2(body, body) * 0.5
	var ground := Vector3(hit.x, 0.0, hit.y)
	for camera in CAMERAS:
		_aim_camera(hit, camera[0], camera[1], camera[2])
		assert_eq(view._place_entities(hit), 1, "the other player is placed")
		var sprite: Sprite3D = view._entities[0]
		assert_eq(sprite.offset.y, 0.0, "the art is centred on the node")
		var seen := view._camera.unproject_position(sprite.position)
		assert_almost_eq(seen, view._camera.unproject_position(ground), Vector2.ONE * 0.01,
			"art centre on the hit centre at %s" % [camera])
		# The whole quad: the art and, with outlines on, the ring round it.
		var drawn := sprite.pixel_size * float(sprite.texture.get_height())
		var bottom := sprite.position.y - view._camera.global_transform.basis.y.y * drawn * 0.5
		assert_almost_eq(bottom, WorldView3D.STAND_LIFT, 0.01, "its bottom row just over the floor at %s" % [camera])


func test_a_character_keeps_its_screen_size_when_drawn_nearer_a_low_camera():
	var hit := Vector2(200, 200)
	var ground := Vector3(hit.x, 0.0, hit.y)
	_aim_camera(hit, 1.2, 55.0, 0.6)
	var height := float(GameConstants.PLAYER_RENDER_SIZE)
	var stand := view._hitbox_stand(ground, height)
	var up := view._camera.global_transform.basis.y
	var at_ground := view._camera.unproject_position(ground).distance_to(view._camera.unproject_position(ground + up * height))
	var drawn := height * view._stand_scale(stand, ground)
	var at_stand := view._camera.unproject_position(stand).distance_to(view._camera.unproject_position(stand + up * drawn))
	assert_almost_eq(at_stand, at_ground, 0.05)


func test_a_cast_bar_sits_over_the_head_of_the_body_centred_on_its_hitbox():
	state.apply_packet("LoadPacket", {"players": [WireHelper.player(2, "them", Vector2(30, 30))]})
	state.apply_packet("AbilityCastStartPacket", {"playerId": 2, "abilityId": 13006, "slot": 0,
		"durationMs": 1000, "worldTargetX": 80.0, "worldTargetY": 30.0})
	var player: Dictionary = state.entities.players[2]
	var size := float(player.get("size", 0))
	var render := float(GameConstants.PLAYER_RENDER_SIZE) * size / float(GameConstants.PLAYER_SIZE)
	var hit := state.entities.render_position(player) + Vector2(size, size) * 0.5
	for camera in CAMERAS:
		_aim_camera(hit, camera[0], camera[1], camera[2])
		view._place_cast_bars()
		var body := view._hitbox_stand(Vector3(hit.x, 0.0, hit.y), render)
		var rise: Vector3 = view._cast_bars[0].position - body
		var up := view._camera.global_transform.basis.y
		assert_almost_eq(rise.normalized(), up, Vector3.ONE * 0.001, "straight up the screen at %s" % [camera])
		assert_gt(rise.length(), render * view._stand_scale(body, Vector3(hit.x, 0.0, hit.y)) * 0.5,
			"clear of the head at %s" % [camera])



static func _foot_only(mesh: ArrayMesh, bottom: float) -> int:
	var points: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var flat := 0
	for i in range(0, points.size(), 3):
		if absf(points[i].y - bottom) < 0.01 and absf(points[i + 1].y - bottom) < 0.01 \
				and absf(points[i + 2].y - bottom) < 0.01:
			flat += 1
	return flat


func test_a_wall_is_outlined_round_its_top_and_corners_but_not_its_foot():
	var lone := view._build_wall_outline([Vector2i(0, 0)], func(cell: Vector2i) -> bool: return cell == Vector2i.ZERO)
	var points: PackedVector3Array = lone.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	# Per side: a roof strip, a face strip and two corner strips, two triangles each.
	assert_eq(points.size(), 4 * 4 * 6)
	assert_eq(_foot_only(lone, 0.0), 0, "no strip lies along the foot")


func test_two_walls_in_a_row_have_no_corner_where_they_meet():
	var run := [Vector2i(0, 0), Vector2i(1, 0)]
	var mesh := view._build_wall_outline(run, func(cell: Vector2i) -> bool: return cell in run)
	var points: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	# Six exposed faces (2 north, 2 south, the two ends); the four long faces each
	# lose the corner at the shared edge.
	assert_eq(points.size(), (6 * 4 - 4) * 6)


func test_a_glowing_bag_lights_a_pool_of_its_colour_under_it_in_2_5d():
	# The fixture draws only the brown bag; a purple one borrows its sprite.
	content.library.loot_containers[1] = content.library.loot_containers[0]
	state.apply_packet("LoadPacket", {"containers": [{"lootContainerId": 7, "tier": 1, "isChest": false,
		"items": [], "pos": {"x": 100.0, "y": 100.0}}]})
	assert_eq(view._place_entities(Vector2(100, 100)), 1)
	var bag: Sprite3D = view._entities[0]
	assert_eq(bag.get_child_count(), 2, "shadow and glow")
	var pool: Sprite3D = bag.get_child(1)
	assert_true(pool.visible)
	assert_eq(pool.modulate, LootArt.glow(1, false))
	state.apply_packet("LoadPacket", {"containers": [{"lootContainerId": 7, "tier": 0, "isChest": false,
		"items": [], "pos": {"x": 100.0, "y": 100.0}}]})
	view._place_entities(Vector2(100, 100))
	assert_false(pool.visible, "a brown bag in the same slot shows no glow")


func test_a_bags_glow_and_shadow_lie_under_its_bottom_edge_not_across_it():
	_aim_camera(Vector2(100, 100), 0.0, WorldView3D.PITCH_DEFAULT, 0.0)
	content.library.loot_containers[1] = content.library.loot_containers[0]
	state.apply_packet("LoadPacket", {"containers": [{"lootContainerId": 7, "tier": 1, "isChest": false,
		"items": [], "pos": {"x": 100.0, "y": 100.0}}]})
	view._place_entities(Vector2(100, 100))
	var bag: Sprite3D = view._entities[0]
	# Centred on its spot: the art's bottom row is half its height under the node.
	var art := bag.pixel_size * float(bag.texture.get_height())
	var bottom := bag.global_position.y - view._camera.global_transform.basis.y.y * art * 0.5
	assert_lt(bag.get_child(0).global_position.y, bottom, "the shadow is under the bag")
	assert_lt(bag.get_child(1).global_position.y, bottom, "the glow is under the bag")
	assert_almost_eq(bag.get_child(1).global_position.y, WorldView3D.BAG_GLOW_LIFT, 0.001, "the glow stays on the floor")


func test_the_screen_turn_maps_a_world_direction_where_the_camera_shows_it():
	var at := Vector2(300, 300)
	for camera in CAMERAS:
		_aim_camera(at, camera[0], camera[1], 0.0)
		var turn := view._screen_turn()
		var origin := view._camera.unproject_position(Vector3(at.x, 0.0, at.y))
		for direction in [Vector2.RIGHT, Vector2.DOWN, Vector2(0.6, -0.8)]:
			var seen: Vector2 = view._camera.unproject_position(Vector3(at.x + direction.x * 50.0, 0.0,
				at.y + direction.y * 50.0)) - origin
			var mapped := turn.basis_xform(direction)
			assert_almost_eq(mapped.normalized(), seen.normalized(), Vector2.ONE * 0.001,
				"%s at %s" % [direction, camera])


func test_walking_world_left_with_the_camera_turned_round_plays_the_screen_right_clip():
	state.apply_packet("LoadPacket", {"players": [WireHelper.player(2, "them", Vector2(100, 100))]})
	state.entities.players[2]["facing_toward"] = Vector2.LEFT
	state.entities.players[2]["facing"] = "side"
	state.entities.players[2]["facing_left"] = true
	_aim_camera(Vector2(100, 100), PI, 55.0, 0.0)
	view._place_entities(Vector2(100, 100))
	assert_false(view._entities[0].flip_h, "world-left is screen-right with the view turned round")
	_aim_camera(Vector2(100, 100), 0.0, 55.0, 0.0)
	view._place_entities(Vector2(100, 100))
	assert_true(view._entities[0].flip_h, "and screen-left from the default view")


func test_loot_is_drawn_centred_on_its_spot_with_its_glow_there_from_every_camera():
	content.library.loot_containers[1] = content.library.loot_containers[0]
	state.apply_packet("LoadPacket", {"containers": [{"lootContainerId": 7, "tier": 1, "isChest": false,
		"items": [], "pos": {"x": 100.0, "y": 100.0}}]})
	var tile := float(GameConstants.TILE_SIZE)
	var spot := Vector3(100.0 + tile * 0.5, 0.0, 100.0 + tile * 0.5)
	for camera in CAMERAS:
		_aim_camera(Vector2(spot.x, spot.z), camera[0], camera[1], camera[2])
		view._place_entities(Vector2(spot.x, spot.z))
		var bag: Sprite3D = view._entities[0]
		var on_spot := view._camera.unproject_position(spot)
		assert_almost_eq(view._camera.unproject_position(bag.global_position), on_spot, Vector2.ONE * 0.01,
			"the bag's centre on its spot at %s" % [camera])
		var pool: Sprite3D = bag.get_child(1)
		assert_almost_eq(pool.global_position, spot + Vector3(0.0, WorldView3D.BAG_GLOW_LIFT, 0.0),
			Vector3.ONE * 0.001, "its glow on the floor at its spot at %s" % [camera])


func test_enemies_loot_and_portals_are_outlined_like_players_when_outlines_are_on():
	state.apply_packet("LoadPacket", {
		"players": [WireHelper.player(2, "them", Vector2(100, 100))],
		"enemies": [WireHelper.enemy(10, 1, Vector2(140, 100))],
		"containers": [{"lootContainerId": 7, "tier": 0, "isChest": false, "items": [],
			"pos": {"x": 180.0, "y": 100.0}}],
		"portals": [WireHelper.portal(20, 1, Vector2(220, 100))]})
	var was := SpriteOutline.enabled
	for outlined in [true, false]:
		SpriteOutline.enabled = outlined
		var placed := view._place_entities(Vector2(160, 100))
		assert_eq(placed, 4, "a player, an enemy, a bag and a portal")
		for index in placed:
			var sprite: Sprite3D = view._entities[index]
			assert_eq(sprite.texture is ImageTexture, outlined,
				"billboard %d %s" % [index, "uses the outlined copy" if outlined else "is bare"])
	SpriteOutline.enabled = was


func test_a_lava_light_burns_at_the_lava_share_of_a_torch_and_flickers_from_it():
	const LAVA := 9001
	const TORCH := 9002
	content.library.tiles[LAVA] = {"tileId": LAVA, "data": {"liquid": "lava",
		"light": {"strength": 2.0, "color": "#ff6020", "style": "flicker"}}}
	content.library.tiles[TORCH] = {"tileId": TORCH, "data": {"light": {"strength": 2.0, "color": "#ffc080"}}}
	content._liquid_built = false
	content._light_emitters_built = false
	content._light_emitters.clear()
	state.tiles.layers[0] = {Vector2i(1, 1): LAVA, Vector2i(3, 1): TORCH}
	view._lava_energy = 0.7
	view._index_all_emitters()
	view._place_lights(Vector2(64, 48))
	var by_cell := {}
	for light in view._lights:
		if light.visible:
			by_cell[floori(light.position.x / 32.0)] = light
	assert_almost_eq(by_cell[3].light_energy, view._torch_energy, 0.001, "a torch keeps the full energy")
	assert_almost_eq(by_cell[1].light_energy, view._torch_energy * 0.7, 0.001, "lava burns at its share")
	# Its flicker swings about that share (at most 18% either way), not a torch's.
	state.settings.set_on("lighting", true)
	view._light_frames = 1
	view._update_lighting(0.37, Vector2(64, 48))
	assert_almost_eq(by_cell[1].light_energy, view._torch_energy * 0.7, view._torch_energy * 0.7 * 0.18)


func test_the_25d_lighting_sliders_scale_the_scene_and_the_tile_lights():
	const TORCH := 9002
	state.settings.set_on("lighting", true)
	view._update_lighting(0.0, Vector2(64, 48))
	var ambient := view._env.ambient_light_energy
	var sun := view._sun.light_energy
	state.settings.set_level("scene_brightness_25d", 1.5)
	state.settings.set_level("scene_brightness", 0.5)
	view._update_lighting(0.0, Vector2(64, 48))
	assert_almost_eq(view._env.ambient_light_energy, ambient * 1.5, 0.001, "its own slider, not the flat view's")
	assert_almost_eq(view._sun.light_energy, sun * 1.5, 0.001)
	content.library.tiles[TORCH] = {"tileId": TORCH, "data": {"light": {"strength": 2.0, "color": "#ffc080"}}}
	content._light_emitters_built = false
	content._light_emitters.clear()
	state.tiles.layers[0] = {Vector2i(3, 1): TORCH}
	view._index_all_emitters()
	state.settings.set_level("tile_glow_25d", 0.5)
	view._place_lights(Vector2(64, 48))
	assert_almost_eq(view._lights[0].light_energy, view._torch_energy * 0.5, 0.001)

## A fixed-facing prop at cell (2, 2), its card turned for the camera at `yaw`.
func _card_at_yaw(yaw: float) -> Sprite3D:
	content.library.tiles[9]["fixedFacing"] = true
	state.apply_packet("LoadMapPacket", {"realmId": 1,
		"tiles": [WireHelper.tile(9, GameConstants.COLLISION_LAYER, 2, 2)]})
	_settle(Vector2(64, 64))
	_aim_camera(Vector2(64, 64), yaw, WorldView3D.PITCH_DEFAULT, 0.0)
	view._turn_cards(1.0)
	assert_eq(view._cards.size(), 1)
	return view._cards[0]


## The ground direction a card's front faces, as a yaw (0 = south, the default camera).
static func _facing(card: Sprite3D) -> float:
	var front := card.global_transform.basis.z
	return atan2(front.x, front.z)


func test_a_fixed_facing_prop_is_a_card_facing_south_not_a_billboard():
	var card := _card_at_yaw(0.0)
	assert_eq(card.billboard, BaseMaterial3D.BILLBOARD_DISABLED)
	assert_almost_eq(_facing(card), 0.0, 0.001)
	assert_almost_eq(card.global_transform.basis.z, view._camera.global_transform.basis.z, Vector3.ONE * 0.001,
		"with no orbit it faces the camera, as the billboard did")


func test_a_card_keeps_still_while_the_orbit_stays_within_45_degrees():
	var card := _card_at_yaw(deg_to_rad(40.0))
	assert_almost_eq(_facing(card), 0.0, 0.001)
	_aim_camera(Vector2(64, 64), deg_to_rad(-40.0), WorldView3D.PITCH_DEFAULT, 0.0)
	view._turn_cards(1.0)
	assert_almost_eq(_facing(card), 0.0, 0.001)


func test_a_card_flips_a_quarter_turn_past_45_degrees_and_eases_into_it():
	var card := _card_at_yaw(0.0)
	_aim_camera(Vector2(64, 64), deg_to_rad(50.0), WorldView3D.PITCH_DEFAULT, 0.0)
	view._turn_cards(0.05)
	assert_almost_eq(_facing(card), WorldView3D.CARD_FLIP_SPEED * 0.05, 0.001, "part way round")
	view._turn_cards(1.0)
	assert_almost_eq(_facing(card), PI * 0.5, 0.001)
	_aim_camera(Vector2(64, 64), deg_to_rad(170.0), WorldView3D.PITCH_DEFAULT, 0.0)
	view._turn_cards(1.0)
	assert_almost_eq(absf(_facing(card)), PI, 0.001, "behind it, it faces north")


func test_a_cards_shadow_stays_flat_on_the_ground_as_it_flips():
	var card := _card_at_yaw(0.0)
	var shadow: Sprite3D = card.get_child(0)
	var before := shadow.global_transform
	_aim_camera(Vector2(64, 64), deg_to_rad(100.0), WorldView3D.PITCH_DEFAULT, 0.0)
	view._turn_cards(1.0)
	assert_almost_eq(shadow.global_transform.origin, before.origin, Vector3.ONE * 0.001)
	assert_almost_eq(shadow.global_transform.basis.z, Vector3.UP, Vector3.ONE * 0.001, "lying flat")


func test_an_unflagged_prop_is_still_a_billboard():
	state.apply_packet("LoadMapPacket", {"realmId": 1,
		"tiles": [WireHelper.tile(9, GameConstants.COLLISION_LAYER, 2, 2)]})
	_settle(Vector2(64, 64))
	assert_eq(view._cards.size(), 0)


func test_a_fixed_facing_chest_stands_as_a_card():
	content.library.loot_containers[-1]["fixedFacing"] = true
	_aim_camera(Vector2(100, 100), deg_to_rad(60.0), WorldView3D.PITCH_DEFAULT, 0.0)
	view._turn_cards(1.0)
	state.apply_packet("LoadPacket", {"containers": [{"lootContainerId": 7, "tier": -1, "isChest": true,
		"items": [], "pos": {"x": 100.0, "y": 100.0}}]})
	assert_eq(view._place_entities(Vector2(100, 100)), 1)
	var chest: Sprite3D = view._entities[0]
	assert_eq(chest.billboard, BaseMaterial3D.BILLBOARD_DISABLED)
	assert_almost_eq(_facing(chest), PI * 0.5, 0.001)
