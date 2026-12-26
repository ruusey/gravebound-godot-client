extends GutTest

## The Vampiric Gem's banked damage: grey at the end of the health it will take, a
## crimson blood bar of its own under the MP bar draining over the hold, the HUD
## counting seconds down, and a Thirst chip while anything is banked.

var data: GameData
var state: RealmState


func before_each():
	data = GameData.new()
	await data.load_from(FileContentSource.new(ProjectSettings.globalize_path("res://tests/fixtures/datadir")))
	state = RealmState.new(data, func() -> int: return 0)


func _state_packet(id: int, health: int, banked: int, banked_ms: int) -> void:
	state.apply_packet("PlayerStatePacket", {"playerId": id, "health": health, "mana": 0,
		"effectIds": [], "effectTimes": [], "effectStacks": [], "immuneEffectIds": [], "barrier": 0,
		"banked": banked, "bankedMs": banked_ms})


# --- the maths -------------------------------------------------------------

func test_banked_share_sits_inside_the_health():
	assert_almost_eq(EntityTag.banked_share(150, 50, 0.75), 0.25, 0.0001)


func test_banked_share_never_passes_the_health():
	assert_almost_eq(EntityTag.banked_share(40, 500, 0.2), 0.2, 0.0001, "the whole health is at risk")
	assert_eq(EntityTag.banked_share(100, 0, 0.5), 0.0)


func test_the_fuse_runs_from_full_to_empty_over_the_hold():
	var hold := GemCatalog.BANK_HOLD_MS
	assert_almost_eq(EntityTag.bank_left(hold, 0), 1.0, 0.0001)
	assert_almost_eq(EntityTag.bank_left(hold, hold * 3 / 4), 0.25, 0.0001)
	assert_eq(EntityTag.bank_left(hold, hold + 2000), 0.0, "past due reads empty")


func test_the_pulse_starts_solid_and_stays_visible():
	assert_almost_eq(EntityTag.bank_pulse(1.0), 1.0, 0.0001)
	for step in 21:
		var alpha := EntityTag.bank_pulse(step / 20.0)
		assert_between(alpha, 0.2, 1.0)


# --- the wire --------------------------------------------------------------

func test_the_state_packet_carries_the_bank_and_its_deadline():
	state.local.id = 1
	state.entities.upsert(state.entities.players, 2, GameConstants.ENTITY_PLAYER)
	_state_packet(1, 850, 150, 10000)
	_state_packet(2, 500, 60, 4000)
	assert_eq(state.local.banked, 150)
	assert_almost_eq(float(state.local.banked_until - Time.get_ticks_msec()), 10000.0, 100.0)
	var other := state.entities.find(GameConstants.ENTITY_PLAYER, 2)
	assert_eq(int(other.get("banked", 0)), 60)
	assert_almost_eq(float(int(other.get("banked_until", 0)) - Time.get_ticks_msec()), 4000.0, 100.0)


# --- over the head ---------------------------------------------------------

func test_the_overhead_bar_greys_the_end_of_the_health_and_shows_the_blood_bar():
	var tag := EntityTag.new()
	add_child_autofree(tag)
	tag.show_player(Vector2.ZERO, 40.0, "Ruu", Color.WHITE, 100, 200, 0, 100, [], [], {},
		3, "", null, 0, 50, Time.get_ticks_msec() + GemCatalog.BANK_HOLD_MS / 2)
	assert_true(tag._banked.visible)
	assert_almost_eq(tag._banked.position.x, 10.0, 0.01, "the last half of the health")
	assert_almost_eq(tag._banked.size.x, 10.0, 0.01)
	assert_almost_eq(tag._hp.size.x, 10.0, 0.01, "the green stops where the grey starts")
	assert_eq(tag._banked.color.a, EntityTag.BANKED.a, "opaque, so no green shows through")
	assert_true(tag._fuse_back.visible)
	assert_true(tag._fuse.visible)
	assert_almost_eq(tag._fuse.size.x, 20.0, 0.5, "half the hold left, half the bar")
	assert_eq(tag._fuse.size.y, EntityTag.BAR_HEIGHT, "a full bar, not a line")
	assert_gt(tag._fuse.position.y, tag._mp.position.y, "under the MP bar")
	assert_gt(tag._stars.position.y, tag._fuse.position.y + EntityTag.BAR_HEIGHT - 1.0, "above the stars")
	var stars_with_bank := tag._stars.position.y
	tag.show_player(Vector2.ZERO, 40.0, "Ruu", Color.WHITE, 100, 200, 0, 100, [], [], {},
		3, "", null, 0, 0, 0)
	assert_false(tag._banked.visible, "a siphoned bank clears")
	assert_false(tag._fuse_back.visible)
	assert_false(tag._fuse.visible)
	assert_lt(tag._stars.position.y, stars_with_bank, "and the stars move back up")


# --- the HUD ---------------------------------------------------------------

func test_the_hud_counts_the_bank_down():
	var hud := PlayerHud.new()
	hud.setup(state, data)
	add_child_autofree(hud)
	state.local.id = 1
	state.apply_packet("UpdatePacket", {"playerId": 1, "playerName": "Ruu", "stats": {"hp": 1000, "mp": 100},
		"health": 1000, "mana": 100, "experience": 0, "inventory": [], "hpPotions": 0, "mpPotions": 0,
		"dyeId": 0, "maxedStats": 0})
	_state_packet(1, 850, 150, 3000)
	hud._process(0.0)
	assert_true(hud._banked.visible)
	assert_true(hud._fuse.visible)
	assert_eq(hud._bars["hp"][1].text, "850/1000 -150 3s")
	assert_almost_eq(hud._banked.anchor_left, 0.70, 0.0001)
	assert_almost_eq(hud._banked.anchor_right, 0.85, 0.0001)
	assert_almost_eq(hud._bars["hp"][0].value, 0.70, 0.0001, "the health fill stops at the bank")
	_state_packet(1, 850, 0, 0)
	hud._process(0.0)
	assert_false(hud._banked.visible)
	assert_false(hud._fuse.visible)
	assert_eq(hud._bars["hp"][1].text, "850/1000")


func test_a_thirsting_player_wears_a_thirst_chip():
	var labels := []
	for chip in StatusChips.active([52], [1]):
		labels.append(chip[0])
	assert_has(labels, "Thirst")


func test_banked_text_reads_grey():
	var colour := DamageText.colour_of(DamageText.BANKED_EFFECT)
	assert_ne(colour, DamageText.colour_of(0), "not a red hit on health")
	assert_ne(colour, Color.WHITE, "a known effect id")
