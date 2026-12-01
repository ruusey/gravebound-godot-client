class_name FxStanding
extends RefCounted

## Effects that stand up in the 2.5D view.
##
## The 2.5D view lays every effect on the floor, which suits rings, scorches
## and auras, but anything the flat view draws rising above the ground (a
## beam called down from the sky, a pillar of fire, a banner, a moon over the
## caster) then lies flat and all but vanishes from a low camera. Each type
## here splits its drawer in two: `ground` stays on the floor, and `raised`
## stands on a billboard at the effect's spot, facing the camera like the
## props, its canvas up being up and the effect's `pos` being the ground.
## `size` says how far the raised half reaches: (half its width, its height).
## The flat view still draws each one whole with its own draw().

const NONE := []


## [ground, raised, size] for an effect type that stands, or NONE.
static func parts(kind: int) -> Array:
	match kind:
		EffectType.HOLY_BEAM:
			return [FxHolyBeam.ground, FxHolyBeam.raised, FxHolyBeam.standing_size]
		EffectType.DRUID_MOONLIGHT:
			return [FxDruidMoonlight.ground, FxDruidMoonlight.raised, FxDruidMoonlight.standing_size]
		EffectType.DIVINE_BEAM:
			return [FxDivineBeam.ground, FxDivineBeam.raised, FxDivineBeam.standing_size]
		EffectType.PALADIN_DIVINE_BEAM:
			return [FxPaladinDivineBeam.ground, FxPaladinDivineBeam.raised, FxPaladinDivineBeam.standing_size]
		EffectType.FIRE_PILLAR:
			return [FxFirePillar.ground, FxFirePillar.raised, FxFirePillar.standing_size]
		EffectType.WIZARD_FROST_SPIKE:
			return [FxWizardFrostSpike.ground, FxWizardFrostSpike.raised, FxWizardFrostSpike.standing_size]
		EffectType.WIZARD_SUPERNOVA:
			return [FxWizardSupernova.ground, FxWizardSupernova.raised, FxWizardSupernova.standing_size]
		EffectType.BANNER_RAISE:
			return [FxBannerRaise.ground, FxBannerRaise.raised, FxBannerRaise.standing_size]
		EffectType.SMITE_FLASH:
			return [FxSmiteFlash.ground, FxSmiteFlash.raised, FxSmiteFlash.standing_size]
		EffectType.KNIGHT_HOLD_YOUR_GROUND:
			return [FxKnightHoldYourGround.ground, FxKnightHoldYourGround.raised, FxKnightHoldYourGround.standing_size]
	return NONE
