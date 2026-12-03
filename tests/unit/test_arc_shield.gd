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
