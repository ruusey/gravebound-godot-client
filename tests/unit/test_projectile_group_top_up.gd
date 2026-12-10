extends GutTest

## A projectile group added on the server after the client started: the server moves and
## lands its shots, so the client has to fetch the group to draw them at all.

const FIXTURE := "res://tests/fixtures/datadir"
const NEW_GROUP := 900

## The fixture data dir, with some files replaced or added (a later publish).
class OverrideSource extends ContentSource:
	var base: ContentSource
	var files := {}

	func _init(inner: ContentSource) -> void:
		base = inner

	func read(name: String) -> Array:
		if files.has(name):
			return [OK, files[name]]
		return await base.read(name)


var source: OverrideSource
var data: GameData


func before_each():
	source = OverrideSource.new(FileContentSource.new(ProjectSettings.globalize_path(FIXTURE)))
	data = GameData.new()
	await data.load_from(source)


## Publishes projectile-groups.json with `group` added, on a sheet of its own.
func publish_group(group: Dictionary, sheet_key: String) -> void:
	var groups: Array = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE + "/data/projectile-groups.json"))
	source.files["projectile-groups.json"] = JSON.stringify(groups + [group]).to_utf8_buffer()
	var image := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	source.files[sheet_key] = image.save_png_to_buffer()


func new_group() -> Dictionary:
	return {"projectileGroupId": NEW_GROUP, "spriteKey": "new-shots.png", "row": 1, "col": 2, "spriteSize": 8,
		"light": {"color": "#b04cff", "strength": 1.0, "style": "steady"},
		"projectiles": [{"projectileId": NEW_GROUP, "angle": "0", "damage": 120, "size": 26, "magnitude": 3.0,
			"range": 600, "effects": [{"effectId": GameData.SLOWED_EFFECT, "duration": 1500}]}]}


func wire_bullet(group_id: int) -> Dictionary:
	return {"id": 7, "projectileId": group_id, "size": 26, "pos": {"x": 0.0, "y": 0.0}, "dX": 0.0, "dY": 0.0,
		"angle": 0.0, "magnitude": 3.0, "range": 600.0, "damage": 120, "flags": [], "invert": false,
		"timeStep": 0, "amplitude": 0, "frequency": 0, "createdTime": 0,
		"orbitCenterX": 0.0, "orbitCenterY": 0.0, "orbitRadius": 0.0, "orbitPhase": 0.0}


func test_an_unknown_group_draws_nothing_until_it_is_fetched():
	assert_null(data.projectile_texture(NEW_GROUP), "not known at start, so nothing to draw")
	publish_group(new_group(), "new-shots.png")
	data.note_projectile_group(NEW_GROUP)
	await wait_until(func() -> bool: return data.library.projectile_groups.has(NEW_GROUP) and not data._groups_topping_up, 2.0)
	var texture: AtlasTexture = data.projectile_texture(NEW_GROUP)
	assert_not_null(texture, "the empty look cached before the fetch is not reused")
	assert_eq(texture.region, Rect2(16, 8, 8, 8))
	assert_eq(data.slow_ms(NEW_GROUP), 1500, "its slow is known too")
	assert_false(data.projectile_light_resolved(NEW_GROUP).is_empty(), "and its glow")


func test_a_bullet_of_an_unknown_group_fetches_the_groups():
	publish_group(new_group(), "new-shots.png")
	var system := ProjectileSystem.new(LocalPlayer.new(), data, func() -> int: return 1000)
	system.apply_load({"bullets": [wire_bullet(NEW_GROUP)]})
	assert_true(data._groups_top_up_tried.has(NEW_GROUP), "the bullet's group is looked for")
	await wait_until(func() -> bool: return not data._groups_topping_up, 2.0)
	assert_not_null(data.projectile_texture(NEW_GROUP))


func test_known_and_scripted_groups_fetch_nothing():
	data.note_projectile_group(10)
	data.note_projectile_group(0)
	data.note_projectile_group(-3)
	assert_false(data._groups_topping_up)
	assert_true(data._groups_top_up_tried.is_empty())


func test_a_fetch_runs_once_per_unknown_group_and_not_too_often():
	data.note_projectile_group(901)
	await wait_until(func() -> bool: return not data._groups_topping_up, 2.0)
	data.note_projectile_group(902)
	assert_false(data._groups_top_up_tried.has(902), "too soon after the last fetch")
	data._groups_topped_up_at = -GameData.TOP_UP_GAP_MS
	data.note_projectile_group(901)
	assert_false(data._groups_topping_up, "group 901 was already looked for")
	data.note_projectile_group(902)
	assert_true(data._groups_top_up_tried.has(902), "a different unknown group is looked for")
	await wait_until(func() -> bool: return not data._groups_topping_up, 2.0)
