extends GutTest

## A barrier (shield hit points taken before health) shown on the HP bars: a steel
## segment after the health, over the head and on the HUD, and the damage it soaks
## as steel-grey SHIELD text.

var data: GameData
var state: RealmState


func before_each():
	data = GameData.new()
	await data.load_from(FileContentSource.new(ProjectSettings.globalize_path("res://tests/fixtures/datadir")))
	state = RealmState.new(data, func() -> int: return 0)


func _state_packet(id: int, health: int, barrier: int) -> void:
	state.apply_packet("PlayerStatePacket", {"playerId": id, "health": health, "mana": 0,
		"effectIds": [], "effectTimes": [], "effectStacks": [], "immuneEffectIds": [], "barrier": barrier})


# --- the split -------------------------------------------------------------

func test_no_barrier_is_all_health():
	assert_eq(EntityTag.shield_split(150, 200, 0), Vector2(0.75, 0.0))


func test_a_barrier_that_fits_sits_after_the_health():
	assert_eq(EntityTag.shield_split(100, 200, 50), Vector2(0.5, 0.25))


func test_health_and_barrier_past_the_maximum_stretch_the_bar():
	var split := EntityTag.shield_split(200, 200, 100)
	assert_almost_eq(split.x, 200.0 / 300.0, 0.0001, "the bar holds 300: health is two thirds")
	assert_almost_eq(split.y, 100.0 / 300.0, 0.0001, "and the shield the last third")


func test_an_unknown_maximum_reads_full_with_no_shield():
	assert_eq(EntityTag.shield_split(10, 0, 40), Vector2(1.0, 0.0))


# --- the wire --------------------------------------------------------------

func test_the_state_packet_carries_the_barrier_for_us_and_for_others():
	state.local.id = 1
	state.entities.upsert(state.entities.players, 2, GameConstants.ENTITY_PLAYER)
	_state_packet(1, 90, 40)
	_state_packet(2, 70, 25)
	assert_eq(state.local.barrier, 40)
	assert_eq(int(state.entities.find(GameConstants.ENTITY_PLAYER, 2).get("barrier", 0)), 25)
	_state_packet(1, 90, 0)
	assert_eq(state.local.barrier, 0, "a broken shield clears")


# --- over the head ---------------------------------------------------------

func _tag(health: int, max_health: int, barrier: int) -> EntityTag:
	var tag := EntityTag.new()
	add_child_autofree(tag)
	tag.show_player(Vector2.ZERO, 40.0, "Ruu", Color.WHITE, health, max_health, 0, 100, [], [], {},
		0, "", null, barrier)
	return tag


func test_the_overhead_bar_draws_the_shield_after_the_health():
	var tag := _tag(100, 200, 50)
	assert_true(tag._shield.visible)
	assert_almost_eq(tag._hp.size.x, 20.0, 0.01, "half the bar is health")
	assert_almost_eq(tag._shield.position.x, 20.0, 0.01, "the shield starts where it ends")
	assert_almost_eq(tag._shield.size.x, 10.0, 0.01, "and covers a quarter")
	assert_eq(tag._shield.position.y, tag._hp.position.y, "on the same row")


func test_no_barrier_no_shield_and_it_clears_when_broken():
	var tag := _tag(100, 200, 0)
	assert_false(tag._shield.visible)
	tag.show_player(Vector2.ZERO, 40.0, "Ruu", Color.WHITE, 100, 200, 0, 100, [], [], {}, 0, "", null, 30)
	assert_true(tag._shield.visible, "a new barrier redraws the bar")
	tag.show_player(Vector2.ZERO, 40.0, "Ruu", Color.WHITE, 100, 200, 0, 100, [], [], {}, 0, "", null, 0)
	assert_false(tag._shield.visible, "and its end clears it")


func test_an_enemy_tag_never_shows_a_shield():
	var tag := _tag(100, 200, 50)
	tag.show_enemy(Vector2.ZERO, 40.0, 50, 100, [], [])
	assert_false(tag._shield.visible)


# --- the HUD ---------------------------------------------------------------

func test_the_hud_bar_shows_the_shield_and_its_size():
	var hud := PlayerHud.new()
	hud.setup(state, data)
	add_child_autofree(hud)
	state.local.id = 1
	state.apply_packet("UpdatePacket", {"playerId": 1, "playerName": "Ruu", "stats": {"hp": 200, "mp": 100},
		"health": 200, "mana": 100, "experience": 0, "inventory": [], "hpPotions": 0, "mpPotions": 0,
		"dyeId": 0, "maxedStats": 0})
	_state_packet(1, 200, 100)
	hud._process(0.0)
	assert_true(hud._shield.visible)
	assert_eq(hud._bars["hp"][1].text, "200/200 +100")
	assert_almost_eq(hud._bars["hp"][0].value, 200.0 / 300.0, 0.0001, "full health, the bar stretched")
	assert_almost_eq(hud._shield.anchor_left, 200.0 / 300.0, 0.0001)
	assert_almost_eq(hud._shield.anchor_right, 1.0, 0.0001)
	_state_packet(1, 200, 0)
	hud._process(0.0)
	assert_false(hud._shield.visible, "gone with the barrier")
	assert_eq(hud._bars["hp"][1].text, "200/200")


# --- the text --------------------------------------------------------------

func test_damage_a_shield_soaked_reads_steel_grey():
	var colour := DamageText.colour_of(DamageText.SHIELD_EFFECT)
	assert_eq(colour, Color(0.74, 0.78, 0.85))
	assert_ne(colour, DamageText.colour_of(0), "not a red hit on health")
