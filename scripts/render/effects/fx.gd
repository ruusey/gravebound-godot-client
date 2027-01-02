class_name Fx
extends RefCounted

## The effect drawers by type, and what they share.
##
## Each type is one file with one `draw(canvas, fx, progress, colour,
## elapsed_ms)`, a port of the web client's case for it, registered below
## under its EffectType name (generated from the server's constants).
##
## A drawer is a pure function of its arguments and keeps nothing between
## frames: no member state, no static var, no node. An effect that changes
## over its life -- a throw that lands and becomes a ring, a trap that arms
## then snaps -- switches on `progress` or `elapsed_ms`; one that varies by
## caster or archetype reads `fx` (`tier`, `target`, `radius`, `owner`).
## Randomness comes from rng_for, never randf(). That is what lets a
## scripted render draw the same frame twice and a golden image hold. The web draws in
## screen space at twice world scale, so its pixel constants -- a 5px rim,
## a 2.2px mote -- are halved here (S), while anything derived from the
## effect's radius carries over as it is. Anything without a drawer gets
## FxGeneric, the native client's generic form in the type's own hue.

## The web client's SCALE, inverted: its pixels to our world units.
const S := 0.5


## Resolved drawer per effect type, cached. The mapping is static, but effect_renderer
## calls this for every active effect every frame, so the 60+ case match was pure
## per-frame waste under heavy effect load; memoize it to a dictionary lookup.
static var _type_cache := {}


static func for_type(kind: int) -> Callable:
	if _type_cache.has(kind):
		var hit: Callable = _type_cache[kind]
		return hit
	var drawer := _resolve_type(kind)
	_type_cache[kind] = drawer
	return drawer


static func _resolve_type(kind: int) -> Callable:
	match kind:
		EffectType.HEAL_RADIUS: return FxHealRadius.draw
		EffectType.VAMPIRISM: return FxVampirism.draw
		EffectType.STASIS_FIELD: return FxStasisField.draw
		EffectType.CHAIN_LIGHTNING: return FxChainLightning.draw
		EffectType.CURSE_RADIUS: return FxCurseRadius.draw
		EffectType.POISON_SPLASH: return FxPoisonSplash.draw
		EffectType.TRAP_THROW: return FxTrapThrow.draw
		EffectType.TRAP_PLACED: return FxTrapPlaced.draw
		EffectType.TRAP_TRIGGER: return FxTrapTrigger.draw
		EffectType.SMOKE_POOF: return FxSmokePoof.draw
		EffectType.WIZARD_BURST: return FxWizardBurst.draw
		EffectType.KNIGHT_SHOCKWAVE: return FxKnightShockwave.draw
		EffectType.WARRIOR_BUFF: return FxWarriorBuff.draw
		EffectType.NINJA_DASH: return FxNinjaDash.draw
		EffectType.PALADIN_SEAL: return FxPaladinSeal.draw
		EffectType.WATER_FOUNTAIN: return FxWaterFountain.draw
		EffectType.SHIELD_DOME: return FxShieldDome.draw
		EffectType.TAUNT_ROAR: return FxTauntRoar.draw
		EffectType.BRACE_STANCE: return FxBraceStance.draw
		EffectType.FROST_NOVA: return FxFrostNova.draw
		EffectType.BLINK_GLYPH: return FxBlinkGlyph.draw
		EffectType.POISON_CLOUD: return FxPoisonCloud.draw
		EffectType.LIFE_DRAIN: return FxLifeDrain.draw
		EffectType.BONE_SPIKES: return FxBoneSpikes.draw
		EffectType.LIGHTNING_STRIKE: return FxLightningStrike.draw
		EffectType.MANA_BOLT: return FxManaBolt.draw
		EffectType.TIME_STOP: return FxTimeStop.draw
		EffectType.BEAST_CLAWS: return FxBeastClaws.draw
		EffectType.SMITE_FLASH: return FxSmiteFlash.draw
		EffectType.DEATH_BLOSSOM: return FxDeathBlossom.draw
		EffectType.INSPIRE_BLOOM: return FxInspireBloom.draw
		EffectType.RECKLESS_SLASH: return FxRecklessSlash.draw
		EffectType.STAR_SHURIKEN: return FxStarShuriken.draw
		EffectType.SNARE_GEAR: return FxSnareGear.draw
		EffectType.COMBUSTION_TRAP: return FxCombustionTrap.draw
		EffectType.WAR_CRY_WAVE: return FxWarCryWave.draw
		EffectType.CALTROPS: return FxCaltrops.draw
		EffectType.ARCANE_AURA: return FxArcaneAura.draw
		EffectType.HASTE_WIND: return FxHasteWind.draw
		EffectType.BANNER_RAISE: return FxBannerRaise.draw
		EffectType.RAMPAGE_AURA: return FxRampageAura.draw
		EffectType.STORM_AURA: return FxStormAura.draw
		EffectType.DEATH_PACT_AURA: return FxDeathPactAura.draw
		EffectType.BLADE_STORM: return FxBladeStorm.draw
		EffectType.SOUL_VORTEX: return FxSoulVortex.draw
		EffectType.BLADE_ORBIT: return FxBladeOrbit.draw
		EffectType.BLADE_BLENDER: return FxBladeBlender.draw
		EffectType.SANCTUARY_DOME: return FxSanctuaryDome.draw
		EffectType.VAMPIRIC_LATCH: return FxVampiricLatch.draw
		EffectType.RAPIER_STAB: return FxRapierStab.draw
		EffectType.LOW_SWING: return FxLowSwing.draw
		EffectType.DISARM_FLOURISH: return FxDisarmFlourish.draw
		EffectType.DIVINE_BEAM: return FxDivineBeam.draw
		EffectType.FORTIFY_AURA: return FxFortifyAura.draw
		EffectType.GROUND_POUND: return FxGroundPound.draw
		EffectType.DRUID_ROOTS: return FxDruidRoots.draw
		EffectType.DRUID_MOONLIGHT: return FxDruidMoonlight.draw
		EffectType.DRUID_WILD_SURGE: return FxDruidWildSurge.draw
		EffectType.MELEE_SWING: return FxMeleeSwing.draw
		EffectType.PURIFY_CIRCLE: return FxPurifyCircle.draw
		EffectType.BEAM_WARNING: return FxBeamWarning.draw
		EffectType.QUEST_COMPLETE: return FxQuestComplete.draw
		EffectType.COMPANION_SUMMON: return FxCompanionSummon.draw
		EffectType.CONE_WARNING: return FxConeWarning.draw
		EffectType.GROUND_CRACK: return FxGroundCrack.draw
		EffectType.ENRAGE_BURST: return FxEnrageBurst.draw
		EffectType.SUMMON_PORTAL: return FxSummonPortal.draw
		EffectType.FIRE_PILLAR: return FxFirePillar.draw
		EffectType.DUST_BURST: return FxDustBurst.draw
		EffectType.EMERGE: return FxEmerge.draw
		EffectType.CIRCLE_WARNING: return FxCircleWarning.draw
		EffectType.BARBARIAN_BUTCHER: return FxBarbarianButcher.draw
		EffectType.BARBARIAN_GROUND_POUND: return FxBarbarianGroundPound.draw
		EffectType.BARBARIAN_RAGE: return FxBarbarianRage.draw
		EffectType.ASSASSIN_THROWN_DAGGER: return FxAssassinThrownDagger.draw
		EffectType.ASSASSIN_BLADE_FURY: return FxAssassinBladeFury.draw
		EffectType.ASSASSIN_STEALTH: return FxAssassinStealth.draw
		EffectType.WIZARD_FIRE_BREATH: return FxWizardFireBreath.draw
		EffectType.WIZARD_FROST_SPIKE: return FxWizardFrostSpike.draw
		EffectType.WIZARD_SUPERNOVA: return FxWizardSupernova.draw
		EffectType.DUELIST_LUNGE: return FxDuelistLunge.draw
		EffectType.DUELIST_RIPOSTE: return FxDuelistRiposte.draw
		EffectType.DUELIST_DUEL: return FxDuelistDuel.draw
		EffectType.TRAPPER_BOLAS: return FxTrapperBolas.draw
		EffectType.TRAPPER_TAR_SHOT: return FxTrapperTarShot.draw
		EffectType.TRAPPER_SHOOTDOWN: return FxTrapperShootdown.draw
		EffectType.NECROMANCER_SOUL_DRAIN: return FxNecromancerSoulDrain.draw
		EffectType.NECROMANCER_WRETCH: return FxNecromancerWretch.draw
		EffectType.NECROMANCER_WITHER: return FxNecromancerWither.draw
		EffectType.PALADIN_DIVINE_BEAM: return FxPaladinDivineBeam.draw
		EffectType.PALADIN_FORTIFY: return FxPaladinFortify.draw
		EffectType.PALADIN_BLESS: return FxPaladinBless.draw
		EffectType.PRIEST_HEALING_WORD: return FxPriestHealingWord.draw
		EffectType.PRIEST_HEALING_TOUCH: return FxPriestHealingTouch.draw
		EffectType.PRIEST_ENLIGHTEN: return FxPriestEnlighten.draw
		EffectType.KNIGHT_SHIELD_BASH: return FxKnightShieldBash.draw
		EffectType.KNIGHT_HOLD_YOUR_GROUND: return FxKnightHoldYourGround.draw
		EffectType.KNIGHT_PARRY: return FxKnightParry.draw
		EffectType.NINJA_SHURIKEN: return FxNinjaShuriken.draw
		EffectType.NINJA_CALTROPS: return FxNinjaCaltrops.draw
		EffectType.NINJA_SMOKEBOMB: return FxNinjaSmokebomb.draw
		EffectType.CULTIST_FRENZY: return FxCultistFrenzy.draw
		EffectType.CULTIST_ENCHANT_WEAPON: return FxCultistEnchantWeapon.draw
		EffectType.CULTIST_BLOOD_DRINK: return FxCultistBloodDrink.draw
		EffectType.DUELIST_RIPOSTE_GUARD: return FxDuelistRiposteGuard.draw
		EffectType.DUELIST_DEFLECT: return FxDuelistDeflect.draw
		EffectType.CRIT_GASH: return FxCritGash.draw
		EffectType.HOLY_BEAM: return FxHolyBeam.draw
		EffectType.TRAPPER_BEAR_TRAP: return FxTrapperBearTrap.draw
		EffectType.HOLY_SHIELD_BLOCK: return FxHolyShieldBlock.draw
		EffectType.BLOOD_BURST: return FxBloodBurst.draw
		EffectType.BADGE_UNLOCK: return FxBadgeUnlock.draw
		EffectType.SUN_TETHER: return FxSunTether.draw
		EffectType.SUN_SIGIL: return FxSunSigil.draw
		EffectType.SUN_HEX: return FxSunHex.draw
		EffectType.SOLAR_FLARE: return FxSolarFlare.draw
		EffectType.ALTAR_SHATTER: return FxAltarShatter.draw
		EffectType.ICE_SHATTER: return FxIceShatter.draw
		EffectType.LUCKY_CRIT: return FxLuckyCrit.draw
		EffectType.CRUSHING_BLOW: return FxCrushingBlow.draw
		EffectType.STORM_ARC: return FxStormArc.draw
		EffectType.BLOOD_SIPHON: return FxBloodSiphon.draw
		EffectType.THORN_LASH: return FxThornLash.draw
		EffectType.CONFETTI_BURST: return FxConfettiBurst.draw
		EffectType.SPOTLIGHT: return FxSpotlight.draw
		EffectType.FIREWORK: return FxFirework.draw
		EffectType.PUPPET_STRINGS: return FxPuppetStrings.draw
		EffectType.PRISM_BEAM: return FxPrismBeam.draw
		EffectType.PRISM_SHATTER: return FxPrismShatter.draw
		EffectType.ATTUNE_PULSE: return FxAttunePulse.draw
		EffectType.KALEIDOSCOPE: return FxKaleidoscope.draw
	return Callable()


static func ring(canvas: CanvasItem, at: Vector2, radius: float, width_px: float, colour: Color,
		segments := 48) -> void:
	if radius > 0.0 and colour.a > 0.001:
		CircleStamp.ring(canvas, at, radius, width_px * S, colour, segments)


## `colour` at `alpha` of its own opacity, so a see-through custom colour stays see-through.
static func fade(colour: Color, alpha: float) -> Color:
	return Color(colour.r, colour.g, colour.b, colour.a * alpha)


static func dot(canvas: CanvasItem, at: Vector2, radius_px: float, colour: Color) -> void:
	if colour.a > 0.001:
		CircleStamp.disc(canvas, at, radius_px * S, colour)


static func line(canvas: CanvasItem, from: Vector2, to: Vector2, width_px: float, colour: Color) -> void:
	if colour.a > 0.001:
		canvas.draw_line(from, to, colour, width_px * S)


## A connected path as ONE draw command, for the drawers that trace a stroke
## segment by segment (a spiral arm, a lightning bolt, a swing edge). The same
## points drawn as N separate Fx.line calls are N draw commands and the frame's
## worst spikes under crowd combat; one draw_polyline is pixel-identical.
static func polyline(canvas: CanvasItem, points: PackedVector2Array, width_px: float, colour: Color) -> void:
	if colour.a > 0.001 and points.size() >= 2:
		canvas.draw_polyline(points, colour, width_px * S)


## A stroked arc of `segments` straight pieces, as draw_arc draws one but without
## its per-call vertex buffer (15-30us on the GL compat renderer, where a polyline
## is ~2us): the arc's points fed to draw_polyline. Same look, a fraction of the
## cost, and the melee swings that stack three layered arcs a frame feel it.
static func arc(canvas: CanvasItem, at: Vector2, start_angle: float, end_angle: float,
		radius: float, segments: int, width_px: float, colour: Color) -> void:
	if colour.a <= 0.001 or radius <= 0.0 or segments < 1:
		return
	var points := PackedVector2Array()
	points.resize(segments + 1)
	for i in segments + 1:
		var a := start_angle + (end_angle - start_angle) * float(i) / float(segments)
		points[i] = at + Vector2(cos(a), sin(a)) * radius
	canvas.draw_polyline(points, colour, width_px * S)


## A filled polygon. Drawn from its own triangles: the canvas's triangulator
## works in world coordinates, and far from the origin they are too coarse for
## a shape a few pixels across, so it drew nothing and logged an error.
static func polygon(canvas: CanvasItem, points: Array, colour: Color) -> void:
	if colour.a <= 0.001 or points.size() < 3:
		return
	var corners := PackedVector2Array(points)
	var indices := triangles(corners)
	if not indices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), indices, corners,
			PackedColorArray([colour]))


## The triangles that fill an outline, worked out from its own first corner so
## that where it stands makes no difference. Empty when it cannot be filled.
static func triangles(corners: PackedVector2Array) -> PackedInt32Array:
	return Geometry2D.triangulate_polygon(Transform2D(0.0, -corners[0]) * corners)


## Where a wave that starts `delay` of the way in has got to, 0..1, or -1
## before it starts and after it is gone: the web's staggered ripples.
static func wave(progress: float, delay: float) -> float:
	var t := maxf(0.0, progress - delay) / maxf(0.001, 1.0 - delay)
	return t if t > 0.0 and t < 1.0 else -1.0


static func polar(at: Vector2, angle: float, distance: float) -> Vector2:
	return at + Vector2(cos(angle), sin(angle)) * distance


## The heading a strike came in on: from where the caster stood (`origin`,
## stamped on the effect when it lands) to where it struck (`pos`). +X when
## the two coincide -- a self-cast, or an owner we never saw -- so a radial
## effect still has a stable axis to lean on.
static func facing(fx: Dictionary) -> Vector2:
	var from: Vector2 = fx.get("origin", fx["pos"])
	var span: Vector2 = fx["pos"] - from
	return span.normalized() if span.length() > 4.0 else Vector2.RIGHT


## The web client rolls Math.random() every frame for its jitter, so a
## bolt shivers. Seeded from the effect and a coarse tick of its age, so
## it shivers here too but a scripted render draws the same shape twice.
## One shared generator reseeded per call, not a fresh object each time: a
## drawer uses its rolls immediately and in order, so a crowd of shivering
## bolts no longer allocates a RandomNumberGenerator per effect per frame.
static var _rng := RandomNumberGenerator.new()


static func rng_for(fx: Dictionary, elapsed_ms: int, ticks_per_second := 25) -> RandomNumberGenerator:
	_rng.seed = hash([int(fx.get("started", 0)), fx.get("pos", Vector2.ZERO), elapsed_ms * ticks_per_second / 1000])
	return _rng
