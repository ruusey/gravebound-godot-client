extends GutTest

## Fx.polygon's triangles must not depend on where on the map a shape stands:
## a 340-tile dungeon puts effects nearly 11,000 px from the origin.

const FAR := 10800.0


func test_a_tiny_star_fills_anywhere_on_the_map():
	for size: float in [1.0, 2.2, 3.3, 6.0]:
		for i in 100:
			var at := Vector2(FAR + i * 0.37, FAR)
			var star := PackedVector2Array(FxBladeShapes.star(at, i * 0.03, size))
			assert_eq(Fx.triangles(star).size(), 18, "size %.1f, turn %d" % [size, i])
