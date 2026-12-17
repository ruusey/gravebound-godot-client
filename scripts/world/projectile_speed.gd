class_name ProjectileSpeed
extends RefCounted

## The SPEED_DECAY / SPEED_RAMP / BOOMERANG curve, mirroring Bullet.speedCurveMult.
##
## Both flags scale magnitude by an exponential over the projectile's
## lifetime: DECAY eases magnitude -> 0 so the shot stalls at the end of its
## life, RAMP eases 0 -> magnitude so it accelerates away. `frequency` doubles
## as the curve sharpness k, which is why a speed-curved bullet is never also
## parametric.
##
## BOOMERANG instead runs cos(pi * progress): full speed out, a stop at half
## its lifetime, then full speed back along the same line, so it lands on the
## spot it was fired from as its lifetime ends.
##
## This is wall-clock driven, not step-accumulated, so it stays correct
## regardless of frame rate -- and has to match the server exactly or the
## bullet drifts from where the server says it is.

## The server's fallback when a projectile carries no explicit lifetime.
const DEFAULT_LIFETIME_TICKS := 192
const DEFAULT_SHARPNESS := 4.0


static func multiplier(bullet: Projectile, now_ms: int) -> float:
	if not ProjectileKind.has_speed_curve(bullet):
		return 1.0

	var ticks := float(bullet.lifetime_ticks)
	if ticks <= 0.0:
		ticks = DEFAULT_LIFETIME_TICKS
	var life_ms := ticks * 1000.0 / GameConstants.TICK_RATE
	var progress := clampf((now_ms - bullet.created_ms) / life_ms, 0.0, 1.0)
	if ProjectileKind.has_flag(bullet, ProjectileKind.BOOMERANG):
		return cos(PI * progress)

	var sharpness := bullet.frequency
	if sharpness <= 0.0:
		sharpness = DEFAULT_SHARPNESS

	# The normalizers depend only on the (constant-per-bullet) sharpness, so they
	# are computed once and cached -- leaving a single exp() per tick, not three.
	var ramp: bool = ProjectileKind.has_flag(bullet, ProjectileKind.SPEED_RAMP)
	if not bullet.curve_ready:
		bullet.curve_ready = true
		if ramp:
			bullet.curve_end = 0.0
			bullet.curve_den = exp(sharpness) - 1.0
		else:
			bullet.curve_end = exp(-sharpness)
			bullet.curve_den = 1.0 - bullet.curve_end
	if ramp:
		return (exp(sharpness * progress) - 1.0) / bullet.curve_den
	return (exp(-sharpness * progress) - bullet.curve_end) / bullet.curve_den
