class_name FxWizardSupernova
extends RefCounted

## WIZARD_SUPERNOVA (83): an arcane star called down from the sky onto a
## circle of `radius`, drawn as pixel art. It plays in four beats:
##   sigil      -- a rune circle traces itself onto the ground;
##   descent    -- a white-hot star falls on a violet beam to the centre;
##   detonation -- it lands: a flash, a fireball, shockwaves racing to the
##                 rim, rays, and debris flung out and up;
##   desecration -- the ground is left void-scorched, split by glowing
##                 fissures, cursed flames licking up, the sigil burning out.

## Where each beat ends, as a fraction of the effect's life.
const SIGIL := 0.13
const DROP_START := 0.02
const IMPACT := 0.16
const BLAST := 0.40
## One flicker frame, in milliseconds.
const FRAME_MS := 50
const RUNES := 12
const RAYS := 16
const DEBRIS := 14
const FISSURES := 9
const FLAMES := 18
const EMBERS := 12

const VOID := Color("12061f")
const SCORCH := Color("2a0c3a")
const VIOLET := Color("8a48e8")
const MAGENTA := Color("ff4ab0")
const GOLD := Color("ffd27a")
const EMBER := Color("ff7a2a")
const CORE := Color("f4e8ff")
const WHITE := Color(1.0, 1.0, 1.0)


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = maxf(float(fx["radius"]), 48.0)
	var tick := elapsed_ms / FRAME_MS
	if progress >= IMPACT:
		_desecration(canvas, at, radius, (progress - IMPACT) / (1.0 - IMPACT), tick, elapsed_ms)
	_sigil(canvas, at, radius, progress, tick)
	if progress >= IMPACT and progress < BLAST:
		_detonation(canvas, at, radius, (progress - IMPACT) / (BLAST - IMPACT), tick)
	if progress >= DROP_START and progress < BLAST:
		_descent(canvas, at, radius, progress, tick)


## The 2.5D view's halves of draw (FxStanding): the sigil, the blast and the
## desecrated ground lie on the floor...
static func ground(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = maxf(float(fx["radius"]), 48.0)
	var tick := elapsed_ms / FRAME_MS
	if progress >= IMPACT:
		_desecration(canvas, at, radius, (progress - IMPACT) / (1.0 - IMPACT), tick, elapsed_ms)
	_sigil(canvas, at, radius, progress, tick)
	if progress >= IMPACT and progress < BLAST:
		_detonation(canvas, at, radius, (progress - IMPACT) / (BLAST - IMPACT), tick)


## ...and the star falling on its beam stands.
static func raised(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	if progress >= DROP_START and progress < BLAST:
		_descent(canvas, fx["pos"], maxf(float(fx["radius"]), 48.0), progress, elapsed_ms / FRAME_MS)


## How far the standing half reaches: (half its width, its height).
static func standing_size(fx: Dictionary) -> Vector2:
	var radius: float = maxf(float(fx["radius"]), 48.0)
	return Vector2(maxf(beam_half_width(radius) * 3.0, radius * 0.3) + 16.0, height(radius) + 16.0)


## How far above the ground the star starts: off the top of the screen.
static func height(radius: float) -> float:
	return maxf(radius * 4.0, 240.0)


static func beam_half_width(radius: float) -> float:
	return clampf(radius * 0.14, 6.0, 28.0)


## The rune circle: traced round as the spell gathers, blazing at the impact,
## then burning out in broken dashes while the ground smoulders.
static func _sigil(canvas: CanvasItem, at: Vector2, radius: float, progress: float, tick: int) -> void:
	var drawn := clampf(progress / SIGIL, 0.0, 1.0)
	var fade := 1.0 if progress < BLAST else clampf(1.0 - (progress - BLAST) / (1.0 - BLAST), 0.0, 1.0)
	if fade <= 0.0:
		return
	var outer := radius * 0.92
	var spin := progress * 1.2
	var broken := progress >= BLAST
	var colour := Color(MAGENTA if tick % 2 == 0 else VIOLET, 0.9 * fade)
	if broken:
		# Burning out: the ring breaks into dashes that drop away one by one.
		for i in 24:
			if FxHolyBeam.noise(i, 11.0) < (progress - BLAST) / (1.0 - BLAST):
				continue
			var a := spin + i * TAU / 24.0
			Fx.arc(canvas, at, a, a + TAU / 48.0, outer, 2, 4.0, colour)
	else:
		Fx.arc(canvas, at, spin, spin + TAU * drawn, outer, maxi(2, int(48 * drawn)), 4.0, colour)
		Fx.arc(canvas, at, -spin, -spin - TAU * drawn, outer * 0.78, maxi(2, int(40 * drawn)), 2.0,
			Color(GOLD, 0.7 * fade))
	# Rune glyphs stamped between the rings, each as a little pixel cross-bar.
	var shown := int(RUNES * drawn)
	var glyph := maxf(2.0, radius * 0.035)
	for i in shown:
		if broken and FxHolyBeam.noise(i, 12.0) < (progress - BLAST) / (1.0 - BLAST) * 1.4:
			continue
		var point := Fx.polar(at, spin + (i + 0.5) * TAU / RUNES, outer * 0.85)
		var lit := Color(CORE if (tick + i) % 3 == 0 else MAGENTA, fade)
		canvas.draw_rect(Rect2(point.x - glyph, point.y - glyph * 0.25, glyph * 2.0, glyph * 0.5), lit)
		canvas.draw_rect(Rect2(point.x - glyph * 0.25, point.y - glyph, glyph * 0.5, glyph * 2.0), lit)


## The star falling on its beam: a thin violet thread reaches down first, the
## star rides it to the ground, and the beam flares at the landing then thins away.
static func _descent(canvas: CanvasItem, at: Vector2, radius: float, progress: float, tick: int) -> void:
	var top := at.y - height(radius)
	var fall := clampf((progress - DROP_START) / (IMPACT - DROP_START), 0.0, 1.0)
	var star_y := lerpf(top, at.y, fall * fall)
	var full := beam_half_width(radius)
	var half: float
	var foot: float
	if progress < IMPACT:
		half = full * (0.25 + 0.35 * fall)
		foot = star_y
	else:
		var after := (progress - IMPACT) / (BLAST - IMPACT)
		half = full * (1.0 + 0.6 * (1.0 - after)) * (1.0 - after)
		foot = at.y
	if half >= 0.5:
		var odd := tick % 2 == 1
		var wobble := 1.0 if odd else 0.0
		_bar(canvas, at.x, top, foot - top, half * 1.8, Color(VIOLET, 0.25))
		_bar(canvas, at.x + wobble, top, foot - top, half, Color(MAGENTA if odd else VIOLET, 0.9))
		_bar(canvas, at.x, top, foot - top, half * 0.6, CORE)
		_bar(canvas, at.x, top, foot - top, maxf(0.5, half * 0.2), WHITE)
	if progress >= IMPACT:
		return
	# The star: a white-hot core in a magenta corona with a trail of sparks above.
	var size := maxf(8.0, radius * 0.12) * (0.8 + 0.4 * fall)
	var star := Vector2(at.x, star_y)
	_pixel(canvas, star, size * 2.4, Color(MAGENTA, 0.45))
	_pixel(canvas, star, size * 1.6, VIOLET)
	_pixel(canvas, star, size * 1.1, CORE)
	_pixel(canvas, star, size * 0.6, WHITE)
	var points := size * 0.9 + (2.0 if tick % 2 == 0 else 0.0)
	_bar(canvas, star.x, star.y - points * 1.6, points * 3.2, 0.75, WHITE)
	canvas.draw_rect(Rect2(star.x - points * 1.6, star.y - 0.75, points * 3.2, 1.5), WHITE)
	for i in 6:
		var trail := Vector2(star.x + (FxHolyBeam.noise(i + tick, 13.0) - 0.5) * size * 2.0,
			star.y - size * (1.5 + i * 1.3))
		_pixel(canvas, trail, maxf(1.5, size * 0.4 * (1.0 - i / 6.0)), GOLD if i % 2 == 0 else MAGENTA)


## The landing: a blinding flash, a fireball in shrinking bands, shockwaves to
## the rim, long rays, and debris flung out in low arcs.
static func _detonation(canvas: CanvasItem, at: Vector2, radius: float, t: float, tick: int) -> void:
	var flash := clampf(1.0 - t * 3.0, 0.0, 1.0)
	if flash > 0.0:
		CircleStamp.disc(canvas, at, radius * (0.5 + 0.6 * t), Color(WHITE, 0.6 * flash))
	var fire := 1.0 - FxKit.ease_in(t)
	var swell := FxKit.ease_out(clampf(t * 2.5, 0.0, 1.0))
	var bands := [[1.0, EMBER, 0.35], [0.72, GOLD, 0.5], [0.45, MAGENTA, 0.6], [0.24, CORE, 0.85]]
	for band in bands:
		CircleStamp.disc(canvas, at, radius * 0.8 * swell * band[0], Color(band[1], band[2] * fire))
	for wave_index in 3:
		var wave := Fx.wave(t, wave_index * 0.14)
		if wave >= 0.0:
			var reach := FxKit.ease_out(wave)
			Fx.ring(canvas, at, radius * (0.2 + 0.85 * reach), 10.0 * (1.0 - wave) + 2.0,
				Color([WHITE, MAGENTA, GOLD][wave_index], 1.0 - wave))
	var ray_alpha := clampf(1.0 - t * 1.6, 0.0, 1.0)
	if ray_alpha > 0.0:
		for i in RAYS:
			var angle := i * TAU / RAYS + FxHolyBeam.noise(i, 14.0) * 0.25
			var length := radius * (0.7 + 0.5 * FxHolyBeam.noise(i, 15.0)) * swell
			FxKit.glow_line(canvas, Fx.polar(at, angle, radius * 0.1), Fx.polar(at, angle, length),
				6.0 if i % 2 == 0 else 3.0, GOLD if i % 2 == 0 else MAGENTA, ray_alpha)
	for i in DEBRIS:
		var angle := FxHolyBeam.noise(i, 16.0) * TAU
		var out := radius * (0.3 + 0.8 * FxHolyBeam.noise(i, 17.0)) * FxKit.ease_out(t)
		var up := sin(t * PI) * radius * (0.15 + 0.25 * FxHolyBeam.noise(i, 18.0))
		var chunk := Fx.polar(at, angle, out) - Vector2(0.0, up)
		var size := maxf(2.0, radius * 0.03) * (1.0 + float(i % 3 == 0))
		_pixel(canvas, chunk, size, Color([SCORCH, EMBER, GOLD][i % 3], 1.0 - t * 0.6))
		if (tick + i) % 2 == 0:
			_pixel(canvas, chunk + Vector2(0.0, size), size * 0.5, Color(EMBER, 0.8 * (1.0 - t)))


## What the blast leaves: void-scorched ground spreading to the rim, split by
## fissures that glow and pulse, cursed flames licking up across it, and embers
## drifting off as it all cools and fades.
static func _desecration(canvas: CanvasItem, at: Vector2, radius: float, t: float, tick: int,
		elapsed_ms: int) -> void:
	var spread := FxKit.ease_out(clampf(t * 3.0, 0.0, 1.0))
	var fade := clampf((1.0 - t) / 0.35, 0.0, 1.0)
	if spread <= 0.0 or fade <= 0.0:
		return
	CircleStamp.disc(canvas, at, radius * 0.96 * spread, Color(SCORCH, 0.42 * fade))
	CircleStamp.disc(canvas, at, radius * 0.7 * spread, Color(VOID, 0.38 * fade))
	CircleStamp.disc(canvas, at, radius * 0.3 * spread, Color(VOID, 0.3 * fade))
	var pulse := 0.65 + 0.35 * sin(elapsed_ms * 0.018)
	for i in FISSURES:
		var angle := i * TAU / FISSURES + FxHolyBeam.noise(i, 19.0) * 0.5
		var length := radius * (0.55 + 0.4 * FxHolyBeam.noise(i, 20.0)) * spread
		var crack := PackedVector2Array([at])
		var steps := 5
		for step in range(1, steps + 1):
			var along := length * step / steps
			var kink := (FxHolyBeam.noise(i * 7 + step, 21.0) - 0.5) * radius * 0.12
			crack.append(Fx.polar(at, angle, along) + Vector2(cos(angle + PI / 2.0), sin(angle + PI / 2.0)) * kink)
		Fx.polyline(canvas, crack, 7.0, Color(VIOLET, 0.5 * fade * pulse))
		Fx.polyline(canvas, crack, 3.0, Color(MAGENTA if i % 2 == 0 else EMBER, fade * pulse))
	for i in FLAMES:
		var point := Fx.polar(at, FxHolyBeam.noise(i, 22.0) * TAU, radius * 0.9 * sqrt(FxHolyBeam.noise(i, 23.0)) * spread)
		var tall := radius * (0.06 + 0.06 * float((tick + i) % 3)) * fade
		var thick := maxf(1.0, radius * 0.018)
		_bar(canvas, point.x, point.y - tall, tall, thick, Color(VIOLET if i % 2 == 0 else MAGENTA, 0.9 * fade))
		_pixel(canvas, Vector2(point.x, point.y - tall), thick * 2.0, Color(CORE, fade))
	for i in EMBERS:
		if (tick + i) % 4 == 0:
			continue
		var start := Fx.polar(at, FxHolyBeam.noise(i, 24.0) * TAU, radius * 0.8 * sqrt(FxHolyBeam.noise(i, 25.0)))
		var rise := t * radius * (0.35 + 0.35 * FxHolyBeam.noise(i, 26.0))
		_pixel(canvas, start - Vector2(0.0, rise), maxf(2.0, radius * 0.025),
			Color([EMBER, MAGENTA, GOLD][i % 3], fade))


## A vertical bar `half` either side of `x`, from `top` down `length`.
static func _bar(canvas: CanvasItem, x: float, top: float, length: float, half: float, colour: Color) -> void:
	if length > 0.0 and half > 0.0 and colour.a > 0.001:
		canvas.draw_rect(Rect2(x - half, top, half * 2.0, length), colour)


## A square pixel blob of `size` centred on `at`.
static func _pixel(canvas: CanvasItem, at: Vector2, size: float, colour: Color) -> void:
	if colour.a > 0.001:
		canvas.draw_rect(Rect2(at - Vector2(size, size) * 0.5, Vector2(size, size)), colour)
