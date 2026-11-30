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
