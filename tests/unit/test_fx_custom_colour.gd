extends GutTest

## Effects the server sends with a colour of its own (a script's Color.* or
## rgba(), or a data cue's color): the packet carries it as ARGB, and the
## telegraph drawers build their palettes from it, opacity included.

var state: RealmState
var renderer: WorldRenderer


func before_each():
	state = RealmState.new(null, func() -> int: return 500)
	renderer = WorldRenderer.new()
	renderer.setup(state, GameData.new())
	add_child_autofree(renderer)
	var camera := Camera2D.new()
	add_child_autofree(camera)
	camera.make_current()


## ARGB as the server's int: alpha in the top byte, so 0x4C780000 is rgba(120, 0, 0, 0.3).
func _argb(red: int, green: int, blue: int, alpha: int) -> int:
	var value := (alpha << 24) | (red << 16) | (green << 8) | blue
	# Java ints are signed: an opaque colour arrives negative.
	return value - 0x100000000 if value >= 0x80000000 else value


func _cast(kind: int, colour: int, tier := 10) -> void:
	state.apply_packet("CreateEffectPacket", {"effectType": kind, "posX": 0.0, "posY": 0.0,
		"radius": 64.0, "duration": 1000, "targetPosX": 80.0, "targetPosY": 0.0,
		"tier": tier, "ownerId": 0, "color": colour})


func _near(actual: Color, expected: Color, what: String) -> void:
	for c in 4:
		assert_almost_eq(actual[c], expected[c], 0.003, "%s channel %d" % [what, c])


func test_the_effect_keeps_the_colour_it_was_sent():
	_cast(EffectType.CIRCLE_WARNING, _argb(120, 0, 0, 77))
	assert_eq(int(state.abilities.effects[-1]["color"]), _argb(120, 0, 0, 77))


func test_argb_decodes_to_the_same_colour_and_opacity():
	_near(FxGeneric.colour_of({"color": _argb(120, 0, 0, 77)}), Color8(120, 0, 0, 77), "see-through dark red")
	_near(FxGeneric.colour_of({"color": _argb(40, 230, 255, 255)}), Color8(40, 230, 255, 255), "opaque cyan")


func test_no_colour_keeps_the_boss_palettes():
	assert_false(FxGeneric.custom({"tier": 11}))
	assert_eq(FxGeneric.tones({"tier": 11}), FxGeneric.BOSS[11], "green tier")
	assert_eq(FxGeneric.tones({"tier": 10}), FxGeneric.BOSS_RED, "red tier")
	assert_eq(FxHolyBeam.colours_for({"tier": 12}), FxHolyBeam.palette(12), "azure beam")
	assert_eq(FxPoisonSplash.throw_colours({"tier": 13}), FxPoisonSplash.THROW_COLOURS[FxPoisonSplash.GOLD])


func test_a_colour_builds_every_palette_and_keeps_its_opacity():
	var fx := {"tier": 10, "color": _argb(120, 0, 0, 77)}
	var tones := FxGeneric.tones(fx)
	_near(tones[0], Color8(120, 0, 0, 77), "fill is the colour")
	assert_gt(tones[2].g, tones[1].g, "the second edge is lighter than the first")
	for tone in tones + FxHolyBeam.colours_for(fx) + FxPoisonSplash.throw_colours(fx):
		assert_almost_eq((tone as Color).a, 77.0 / 255.0, 0.003, "every tone is as see-through as the colour")


func test_fade_scales_the_colours_own_opacity():
	_near(Fx.fade(Color(1, 0, 0, 0.5), 0.5), Color(1, 0, 0, 0.25), "half of half")
	_near(Fx.fade(Color(0, 1, 0), 0.4), Color(0, 1, 0, 0.4), "an opaque colour fades as before")


func test_coloured_telegraphs_draw():
	for kind in [EffectType.CIRCLE_WARNING, EffectType.CONE_WARNING, EffectType.BEAM_WARNING,
			EffectType.CURSE_RADIUS, EffectType.HOLY_BEAM, EffectType.POISON_SPLASH]:
		_cast(kind, _argb(170, 60, 255, 153))
	await wait_process_frames(2)
	assert_eq(state.abilities.effects.size(), 6, "all six coloured effects are live")
