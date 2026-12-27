extends GutTest

## The Vampiric Gem's delayed damage: dark blood at the end of the health it will take,
## its outer end flashing when it is about to land.

var data: GameData
var state: RealmState


func before_each():
	data = GameData.new()
	await data.load_from(FileContentSource.new(ProjectSettings.globalize_path("res://tests/fixtures/datadir")))
	state = RealmState.new(data, func() -> int: return 0)


func _state_packet(id: int, health: int, banked: int, soon: int) -> void:
	state.apply_packet("PlayerStatePacket", {"playerId": id, "health": health, "mana": 0,
		"effectIds": [], "effectTimes": [], "effectStacks": [], "immuneEffectIds": [], "barrier": 0,
		"banked": banked, "bankedSoon": soon})


# --- the maths -------------------------------------------------------------

func test_banked_share_sits_inside_the_health():
	assert_almost_eq(EntityTag.banked_share(150, 50, 0.75), 0.25, 0.0001)


func test_banked_share_never_passes_the_health():
	assert_almost_eq(EntityTag.banked_share(40, 500, 0.2), 0.2, 0.0001, "the whole health is at risk")
	assert_eq(EntityTag.banked_share(100, 0, 0.5), 0.0)


func test_the_flash_swings_between_its_two_colours():
	assert_true(EntityTag.bank_flash(0).is_equal_approx(EntityTag.BANKED))
	var half := roundi(500.0 / EntityTag.FLASHES_PER_SEC)
	assert_gt(EntityTag.bank_flash(half).g, 0.75, "bright halfway through")


# --- the wire --------------------------------------------------------------

func test_the_state_packet_carries_the_delayed_damage():
	state.local.id = 1
	state.entities.upsert(state.entities.players, 2, GameConstants.ENTITY_PLAYER)
	_state_packet(1, 850, 150, 40)
	_state_packet(2, 500, 60, 0)
	assert_eq(state.local.banked, 150)
	assert_eq(state.local.banked_soon, 40)
	var other := state.entities.find(GameConstants.ENTITY_PLAYER, 2)
	assert_eq(int(other.get("banked", 0)), 60)
	assert_eq(int(other.get("banked_soon", -1)), 0)


# --- over the head ---------------------------------------------------------

func _show(tag: EntityTag, banked: int, soon: int) -> void:
	tag.show_player(Vector2.ZERO, 40.0, "Ruu", Color.WHITE, 100, 200, 0, 100, [], [], {},
		3, "", null, 0, banked, soon)


func test_the_overhead_bar_shows_the_health_at_risk():
	var tag := EntityTag.new()
	add_child_autofree(tag)
	_show(tag, 0, 0)
	assert_false(tag._banked.visible)
	var stars := tag._stars.position.y
	_show(tag, 50, 0)
	assert_true(tag._banked.visible)
	assert_false(tag._banked_soon.visible, "nothing is about to land")
	assert_almost_eq(tag._banked.position.x, 10.0, 0.01, "the last half of the health")
	assert_almost_eq(tag._banked.size.x, 10.0, 0.01)
	assert_almost_eq(tag._hp.size.x, 10.0, 0.01, "the green stops where it starts")
	assert_eq(tag._stars.position.y, stars, "no extra row under the bars")
	_show(tag, 50, 20)
	assert_true(tag._banked_soon.visible)
	assert_almost_eq(tag._banked_soon.position.x, 16.0, 0.01, "the outer end")
	assert_almost_eq(tag._banked_soon.size.x, 4.0, 0.01)
	_show(tag, 0, 0)
	assert_false(tag._banked.visible, "healed")
	assert_false(tag._banked_soon.visible)


func test_damage_past_the_health_fills_the_bar_and_no_more():
	var tag := EntityTag.new()
	add_child_autofree(tag)
	_show(tag, 300, 300)
	assert_almost_eq(tag._banked_soon.position.x, 0.0, 0.01)
	assert_almost_eq(tag._banked_soon.size.x, 20.0, 0.01)


# --- the HUD ---------------------------------------------------------------

func test_the_hud_shows_the_health_at_risk():
	var hud := PlayerHud.new()
	hud.setup(state, data)
	add_child_autofree(hud)
	state.local.id = 1
	state.apply_packet("UpdatePacket", {"playerId": 1, "playerName": "Ruu", "stats": {"hp": 1000, "mp": 100},
		"health": 1000, "mana": 100, "experience": 0, "inventory": [], "hpPotions": 0, "mpPotions": 0,
		"dyeId": 0, "maxedStats": 0})
	_state_packet(1, 850, 150, 0)
	hud._process(0.0)
	assert_true(hud._banked.visible)
	assert_false(hud._banked_soon.visible)
	assert_eq(hud._bars["hp"][1].text, "850/1000")
	assert_almost_eq(hud._banked.anchor_left, 0.70, 0.0001)
	assert_almost_eq(hud._banked.anchor_right, 0.85, 0.0001)
	assert_almost_eq(hud._bars["hp"][0].value, 0.70, 0.0001, "the health fill stops there")
	_state_packet(1, 850, 150, 50)
	hud._process(0.0)
	assert_true(hud._banked_soon.visible, "a change in the part about to land alone redraws it")
	assert_almost_eq(hud._banked_soon.anchor_left, 0.80, 0.0001)
	assert_gt(hud._banked_soon.get_index(), hud._banked.get_index(), "drawn over the rest")
	_state_packet(1, 850, 0, 0)
	hud._process(0.0)
	assert_false(hud._banked.visible)
	assert_false(hud._banked_soon.visible)


func test_delayed_damage_text_is_not_an_ordinary_hit():
	var colour := DamageText.colour_of(DamageText.DELAYED_DAMAGE_EFFECT)
	assert_ne(colour, DamageText.colour_of(0))
	assert_ne(colour, Color.WHITE, "a known effect id")
