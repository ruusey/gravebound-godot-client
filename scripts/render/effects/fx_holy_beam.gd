class_name FxHolyBeam
extends RefCounted

## HOLY_BEAM (111): a beam of light called down from the sky onto a circle
## of `radius`, drawn as pixel art in a palette the tier byte picks (holy
## white and gold by default; crimson 10, verdant 11, azure 12, gold 13).
## It plays in four beats:
##   focus  -- a thin, bright beam drops from the sky to the ground;
##   blast  -- it swells to full width, a flash and a shockwave fill the
##             circle, and a splash bursts up round its foot;
##   hold   -- full power: width and edges flicker frame to frame, the foot
##             sprays droplets and flames lick up round the rim;
##   fade   -- it thins to a thread and goes, leaving a scorch ring, embers
##             drifting up and sparkles that twinkle out.

## Where each beat ends, as a fraction of the effect's life.
const FOCUS := 0.12
const BLAST := 0.22
const HOLD := 0.62
const GONE := 0.86
## One flicker frame, in milliseconds.
const FRAME_MS := 50
## The beam's width over a run of flicker frames, as a fraction of full.
const FLICKER := [1.0, 0.86, 1.07, 0.93]
const DROPLETS := 12
const RIM_FLAMES := 16
const EMBERS := 14
const SPARKLES := 8

## [core, edge, glow, spark, accent] per palette.
const PALETTES := {
	0: [Color("ffffff"), Color("ffd23c"), Color("fff4b0"), Color("ffa21e"), Color("9ff4ff")],
	10: [Color("fff0e8"), Color("ff4a2a"), Color("ffb08a"), Color("e0200c"), Color("ffd23c")],
	11: [Color("f2fff2"), Color("5cff7a"), Color("c8ffd0"), Color("1fbf48"), Color("fff4b0")],
	12: [Color("f2f9ff"), Color("4ab8ff"), Color("c0e8ff"), Color("2a5cff"), Color("e4b0ff")],
	13: [Color("fffbe8"), Color("ffc21e"), Color("ffe9a0"), Color("e08a10"), Color("ffffff")],
}


static func palette(tier: int) -> Array:
	return PALETTES.get(tier, PALETTES[0])


## The beam's palette: built from the server's colour, else picked by its tier.
static func colours_for(fx: Dictionary) -> Array:
	if not FxGeneric.custom(fx):
		return palette(int(fx.get("tier", 0)))
	var base := FxGeneric.colour_of(fx)
	return [FxGeneric.lighter(base, 0.9), base, FxGeneric.lighter(base, 0.6),
		Color(base.darkened(0.2), base.a), FxGeneric.lighter(base, 0.75)]


## How far above the ground the beam starts: off the top of the screen.
static func height(radius: float) -> float:
	return maxf(radius * 5.0, 200.0)


## The beam's half-width at full power: three tenths of the radius, 4 to 40.
static func full_half_width(radius: float) -> float:
	return clampf(radius * 0.3, 4.0, 40.0)


static func frame(elapsed_ms: int) -> int:
	return elapsed_ms / FRAME_MS


## The beam's width as a fraction of full: thin while it focuses, easing
## out through the blast, flickering while it holds, then thinning away.
static func width_scale(progress: float, elapsed_ms: int) -> float:
	if progress < FOCUS:
		return 0.18
	if progress < BLAST:
		var t := (progress - FOCUS) / (BLAST - FOCUS)
		return 0.18 + 0.82 * (1.0 - pow(1.0 - t, 3.0))
	if progress < HOLD:
		return FLICKER[frame(elapsed_ms) % FLICKER.size()]
	return maxf(0.0, 1.0 - (progress - HOLD) / (GONE - HOLD))


## How far down the beam has reached, 0 at the top to 1 at the ground.
static func reach(progress: float) -> float:
	return clampf(progress / (FOCUS * 0.7), 0.0, 1.0)


## A steady pseudo-random 0..1 per index, so the same frame draws the same.
static func noise(i: int, salt: float) -> float:
	var x := sin(i * 12.9898 + salt * 78.233) * 43758.5453
	return x - floor(x)


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = maxf(float(fx["radius"]), 12.0)
	var colours := colours_for(fx)
	if progress >= HOLD:
		_aftermath(canvas, at, radius, (progress - HOLD) / (1.0 - HOLD), elapsed_ms, colours)
	if progress >= FOCUS:
		_impact(canvas, at, radius, progress, elapsed_ms, colours)
	_beam(canvas, at, radius, progress, elapsed_ms, colours)
	if progress >= FOCUS and progress < GONE:
		_splash(canvas, at, radius, progress, elapsed_ms, colours)


## The 2.5D view's halves of draw (FxStanding): the scorch, flash and
## shockwaves lie on the ground...
static func ground(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = maxf(float(fx["radius"]), 12.0)
	var colours := colours_for(fx)
	if progress >= HOLD:
		_aftermath(canvas, at, radius, (progress - HOLD) / (1.0 - HOLD), elapsed_ms, colours)
	if progress >= FOCUS:
		_impact(canvas, at, radius, progress, elapsed_ms, colours)


## ...and the beam and the splash round its foot stand up.
static func raised(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = maxf(float(fx["radius"]), 12.0)
	var colours := colours_for(fx)
	_beam(canvas, at, radius, progress, elapsed_ms, colours)
	if progress >= FOCUS and progress < GONE:
		_splash(canvas, at, radius, progress, elapsed_ms, colours)


## How far the standing half reaches: (half its width, its height).
static func standing_size(fx: Dictionary) -> Vector2:
	var radius: float = maxf(float(fx["radius"]), 12.0)
	return Vector2(radius * 1.2 + 8.0, height(radius) + 8.0)


## The column: a glow, two edge stripes and a core, from the sky to its foot.
static func _beam(canvas: CanvasItem, at: Vector2, radius: float, progress: float, elapsed_ms: int,
		colours: Array) -> void:
	var half := full_half_width(radius) * width_scale(progress, elapsed_ms)
	if half < 0.5:
		return
	var top := at.y - height(radius)
	var foot := lerpf(top, at.y, reach(progress))
	var length := foot - top
	var odd := frame(elapsed_ms) % 2 == 1
	var stripe := maxf(1.0, half * 0.22)
	var gap := maxf(1.0, half * 0.12)
	var outside := half + gap + stripe
	_bar(canvas, at.x, top, length, outside + maxf(2.0, half * 0.35), Fx.fade(colours[2], 0.22))
	var edge: Color = colours[2] if odd and progress >= BLAST else colours[1]
	var wobble := 1.0 if odd else 0.0
	for side in [-1.0, 1.0]:
		_bar(canvas, at.x + side * (outside - stripe * 0.5 + wobble), top, length, stripe * 0.5, edge)
		_bar(canvas, at.x + side * (outside + 0.5 + wobble), top, length, 0.5, colours[3])
	# The core shades toward its edges, so it reads as a round shaft, not a slab.
	_bar(canvas, at.x, top, length, half, colours[2])
	_bar(canvas, at.x, top, length, half * 0.78, colours[0])
	_bar(canvas, at.x, top, length, maxf(0.5, half * 0.2), Fx.fade(colours[4], 0.35))
	if progress < FOCUS:
		_pixel(canvas, Vector2(at.x, foot), 3.0 + 2.0 * float(odd), colours[3])


## The flash and shockwave at the blast, then the burning rim while it holds.
static func _impact(canvas: CanvasItem, at: Vector2, radius: float, progress: float, elapsed_ms: int,
		colours: Array) -> void:
	var since := (progress - FOCUS) / (1.0 - FOCUS)
	var flash := clampf(1.0 - since * 4.0, 0.0, 1.0)
	if flash > 0.0:
		var grow := 1.0 - pow(1.0 - clampf(since * 6.0, 0.0, 1.0), 2.0)
		CircleStamp.disc(canvas, at, radius * grow, Fx.fade(colours[2], 0.55 * flash))
		CircleStamp.disc(canvas, at, radius * grow * 0.55, Fx.fade(colours[0], 0.85 * flash))
	for wave_index in 2:
		var wave := Fx.wave(since, wave_index * 0.12)
		if wave >= 0.0 and wave < 0.6:
			var t := wave / 0.6
			Fx.ring(canvas, at, radius * (0.4 + 0.8 * t), 6.0 * (1.0 - t) + 2.0,
				Fx.fade(colours[1 + wave_index], 1.0 - t))
	if progress >= HOLD:
		return
	var burning := 1.0 if progress >= BLAST else (progress - FOCUS) / (BLAST - FOCUS)
	# A pool of light in pixel-art bands, brightest round the beam.
	for band in 3:
		var share := 1.0 - band / 3.0
		CircleStamp.disc(canvas, at, radius * share, Fx.fade(colours[1 + band % 2], (0.06 + 0.05 * band) * burning))
	Fx.ring(canvas, at, radius, 3.0, Fx.fade(colours[1], 0.9 * burning))
	var tick := frame(elapsed_ms)
	for i in RIM_FLAMES:
		var angle := i * TAU / RIM_FLAMES + noise(i, 1.0) * 0.3
		var base := Fx.polar(at, angle, radius)
		var tall := radius * 0.2 * burning * (0.5 + 0.5 * float((tick + i) % 3) / 2.0)
		var thick := maxf(1.0, radius * 0.025)
		_bar(canvas, base.x, base.y - tall, tall, thick, colours[1] if i % 2 == 0 else colours[4])
		_pixel(canvas, Vector2(base.x, base.y - tall), thick * 2.0 + 1.0, colours[0])


## The splash round the beam's foot: a bright mound and droplets flung out
## and up in low arcs, two colours alternating.
static func _splash(canvas: CanvasItem, at: Vector2, radius: float, progress: float, elapsed_ms: int,
		colours: Array) -> void:
	var half := full_half_width(radius) * width_scale(progress, elapsed_ms)
	var mound := half * 2.6
	if mound >= 1.0:
		_mound(canvas, at, mound, colours)
	if progress >= HOLD:
		return
	var spray := 1.0 if progress >= BLAST else (progress - FOCUS) / (BLAST - FOCUS)
	for i in DROPLETS:
		var side := -1.0 if i % 2 == 0 else 1.0
		var t := fmod(elapsed_ms / 650.0 + noise(i, 2.0), 1.0)
		var out := half * 1.1 + t * radius * (0.35 + 0.3 * noise(i, 3.0)) * spray
		var up := sin(t * PI) * radius * (0.3 + 0.25 * noise(i, 4.0)) * spray
		var drop := Vector2(at.x + side * out, at.y - up)
		var size := maxf(2.0, radius * 0.045) + float(i % 3 == 0)
		var colour: Color = [colours[1], colours[0], colours[4]][i % 3]
		_pixel(canvas, drop, size, colour)


## A half-dome of light sitting on the ground: wide, rounded on top, flat
## at the bottom, with an edge-coloured rim, in stacked pixel rows.
static func _mound(canvas: CanvasItem, at: Vector2, half_width: float, colours: Array) -> void:
	var rows := maxi(2, int(half_width * 0.6))
	var row_height := half_width * 0.6 / rows
	for r in rows:
		var t := float(r) / rows
		var across := half_width * sqrt(1.0 - t * t)
		var y := at.y - (r + 1) * row_height
		canvas.draw_rect(Rect2(at.x - across - 1.0, y - 1.0, across * 2.0 + 2.0, row_height + 1.0), colours[1])
		canvas.draw_rect(Rect2(at.x - across, y, across * 2.0, row_height), colours[0])


## What is left once the beam lifts: a scorch ring cooling from the edge
## colour, embers drifting up and blinking, and sparkles twinkling out.
static func _aftermath(canvas: CanvasItem, at: Vector2, radius: float, t: float, elapsed_ms: int,
		colours: Array) -> void:
	var fade := 1.0 - t
	Fx.ring(canvas, at, radius, 4.0, Fx.fade(colours[3], 0.8 * fade))
	Fx.ring(canvas, at, radius * 0.92, 2.0, Fx.fade(colours[1], 0.5 * fade))
	var tick := frame(elapsed_ms)
	for i in EMBERS:
		if (tick + i) % 4 == 0:
			continue
		var start := Fx.polar(at, noise(i, 5.0) * TAU, radius * sqrt(noise(i, 6.0)))
		var rise := t * radius * (0.4 + 0.4 * noise(i, 7.0))
		var colour: Color = [colours[1], colours[4], colours[2]][i % 3]
		_pixel(canvas, start - Vector2(0.0, rise), maxf(2.0, radius * 0.035), Color(colour, fade))
	for i in SPARKLES:
		var twinkle := sin(elapsed_ms * 0.012 + i * 1.7)
		if twinkle < 0.2:
			continue
		var point := Fx.polar(at, noise(i, 8.0) * TAU, radius * (0.3 + 0.7 * noise(i, 9.0)))
		var arm := (1.0 + 2.0 * twinkle * fade) * maxf(1.0, radius / 48.0)
		var colour: Color = Fx.fade(colours[0] if i % 2 == 0 else colours[4], fade)
		canvas.draw_rect(Rect2(point.x - arm, point.y - 0.5, arm * 2.0, 1.0), colour)
		canvas.draw_rect(Rect2(point.x - 0.5, point.y - arm, 1.0, arm * 2.0), colour)


## A vertical bar `half` either side of `x`, from `top` down `length`.
static func _bar(canvas: CanvasItem, x: float, top: float, length: float, half: float, colour: Color) -> void:
	if length > 0.0 and half > 0.0 and colour.a > 0.001:
		canvas.draw_rect(Rect2(x - half, top, half * 2.0, length), colour)


## A square pixel blob of `size` centred on `at`.
static func _pixel(canvas: CanvasItem, at: Vector2, size: float, colour: Color) -> void:
	if colour.a > 0.001:
		canvas.draw_rect(Rect2(at - Vector2(size, size) * 0.5, Vector2(size, size)), colour)
