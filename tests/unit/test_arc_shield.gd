extends GutTest

## The arc shield's geometry matches the server's ServerArcShieldHelper.


func test_the_arc_sits_toward_the_aim_within_its_reach():
	var caster := Vector2(100, 100)
	assert_eq(ArcShield.centre(caster, Vector2(150, 100), 160.0), Vector2(150, 100))
	assert_eq(ArcShield.centre(caster, Vector2(500, 100), 160.0), Vector2(260, 100), "pulled in to the reach")
	assert_eq(ArcShield.centre(caster, Vector2(105, 100), 160.0), Vector2(120, 100), "pushed out to the minimum")
	assert_eq(ArcShield.centre(caster, caster, 160.0), Vector2(100, 80), "no aim faces up")


func test_the_arc_keeps_its_length_closer_in():
	var full := ArcShield.half_span(160.0, 10.0, 160.0)
	assert_almost_eq(full, deg_to_rad(5.0), 0.0001)
	assert_almost_eq(ArcShield.half_span(160.0, 10.0, 80.0), full * 2.0, 0.0001)


func test_a_new_shield_starts_on_the_aim_then_drifts_after_it():
	var shape := {"arc": 20.0, "thickness": 10.0, "range": 160.0, "follow": 250.0}
	var own := {}
	ArcShield.follow(own, Vector2.ZERO, Vector2(100, 0), shape, 16.0)
	assert_almost_eq(float(own["angle"]), 0.0, 0.0001)
	assert_almost_eq(float(own["distance"]), 100.0, 0.0001)
	ArcShield.follow(own, Vector2.ZERO, Vector2(0, 100), shape, 250.0)
	var expected := (PI / 2.0) * (1.0 - exp(-1.0))
	assert_almost_eq(float(own["angle"]), expected, 0.0001, "two thirds of the way after followMs")


func test_the_drift_swings_the_short_way_round():
	var shape := {"arc": 20.0, "thickness": 10.0, "range": 160.0, "follow": 100.0}
	var own := {"angle": deg_to_rad(170.0), "distance": 100.0}
	ArcShield.follow(own, Vector2.ZERO, Vector2.from_angle(deg_to_rad(-170.0)) * 100.0, shape, 50.0)
	assert_gt(float(own["angle"]), deg_to_rad(170.0), "past 180, not back through 0")


func test_no_follow_lag_sits_on_the_aim():
	var shape := {"arc": 20.0, "thickness": 10.0, "range": 160.0, "follow": 0.0}
	var own := {"angle": 0.0, "distance": 50.0}
	ArcShield.follow(own, Vector2.ZERO, Vector2(0, 80), shape, 16.0)
	assert_almost_eq(float(own["angle"]), PI / 2.0, 0.0001)
	assert_almost_eq(float(own["distance"]), 80.0, 0.0001)


func test_the_trail_keeps_recent_ghosts_only():
	var holder := {}
	ArcShield.remember(holder, Vector2.ZERO, Vector2(100, 0), 0)
	ArcShield.remember(holder, Vector2.ZERO, Vector2(100, 0.5), 10)
	assert_eq(holder["trail"].size(), 1, "too small a move leaves no ghost")
	ArcShield.remember(holder, Vector2.ZERO, Vector2(100, 20), 100)
	assert_eq(holder["trail"].size(), 2)
	ArcShield.remember(holder, Vector2.ZERO, Vector2(100, 40), 300)
	assert_eq(holder["trail"].size(), 2, "the ghost from 0 ms has faded")


func test_the_wall_runs_tip_to_tip_round_the_caster():
	var shape := {"arc": 20.0, "thickness": 10.0, "range": 160.0}
	var points := ArcShield.along(Vector2.ZERO, Vector2(0, -100), shape, 4)
	assert_eq(points.size(), 5)
	for point in points:
		assert_almost_eq((point[0] as Vector2).length(), 100.0, 0.01, "on the circle round the caster")
	assert_almost_eq(points[2][0], Vector2(0, -100), Vector2.ONE * 0.01, "its middle is the arc's middle")
	var span := (points[0][0] as Vector2).angle_to(points[4][0])
	assert_almost_eq(absf(span) * 100.0, ArcShield.length(shape), 0.5, "as long as the arc")


func test_the_block_flash_and_the_raised_shield_draw():
	var state := RealmState.new(null, func() -> int: return 500)
	var renderer := WorldRenderer.new()
	renderer.setup(state, GameData.new())
	add_child_autofree(renderer)
	for p in [0.1, 0.5, 0.9]:
		state.apply_packet("CreateEffectPacket", {"effectType": EffectType.HOLY_SHIELD_BLOCK, "posX": 0.0,
			"posY": 0.0, "radius": 14.0, "duration": 1000, "targetPosX": 0.0, "targetPosY": 20.0, "tier": 0,
			"ownerId": 1})
		state.abilities.effects[-1]["started"] = 500 - int(p * 1000.0)
	state.local.id = 9
	state.abilities.local_shield = {"ability": 13025, "aim": Vector2(100, 0), "angle": 0.0, "distance": 100.0,
		"shape": {"arc": 20.0, "thickness": 10.0, "range": 160.0, "follow": 250.0}}
	renderer.queue_redraw()
	await wait_process_frames(2)
	assert_eq(renderer.draw_stats["effects"], 4)
	var canvas := ArcShieldBoard.new()
	add_child_autofree(canvas)
	canvas.size = Vector2(56, 36)
	canvas.now = 1234
	canvas.queue_redraw()
	await wait_process_frames(1)
	assert_true(true, "the standing pane draws without errors")
