class_name AbilityDescriber
extends RefCounted

## The info card for a class ability or passive, as [text, colour] lines for
## ItemTooltip.show_lines. Works for anyone's kit -- the hotbar describes your own,
## the companion panel a companion's -- so everything it reads is passed in: the
## invested points and the stats that scale it.

## The targets, scaled values and tags abilities.json names, as the card words them.
const TARGET_WORDS := {"ENEMIES_HIT": " to enemies hit", "ALLIES_HIT": " to allies hit", "SELF": " to self",
	"ENEMIES_INNER": " at the centre"}
const SCALED_WORDS := {"DURATION": "Duration", "HEAL": "Heal", "SHIELD_AMOUNT": "Shield amount",
	"STATUS_DURATION_MS": "Status duration", "STATUS_STACKS": "Status stacks", "STATUS_MAGNITUDE": "Status magnitude"}
const NAME_COLOUR := Color(1.0, 0.85, 0.42)
const MUTED := Color(0.6, 0.6, 0.65)
const BODY := Color(0.85, 0.85, 0.88)
const DAMAGE_COLOUR := Color(0.9, 0.66, 0.4)
const PIERCE_COLOUR := Color(0.4, 0.66, 1.0)
const EFFECT_COLOUR := Color(0.56, 0.82, 0.56)
const MANA_COLOUR := Color(0.5, 0.75, 1.0)


## `stats` fills the description's {STAT} / {STAT/N} values; without them the formula shows.
static func passive_lines(abilities: AbilityCatalog, class_id: int, stats: Dictionary = {}) -> Array:
	var passive := abilities.passive(class_id)
	if passive.is_empty():
		return []
	return [[str(passive.get("name", "")), NAME_COLOUR], ["Class passive - always on", MUTED],
		[fill_stat_values(str(passive.get("description", "")), stats), BODY]]


## "{WIS/5}" -> the WIS stat divided by 5, rounded down as the server does; "{STR}" -> STR.
## With no stats the placeholder becomes its formula ("WIS/5"), never raw braces.
static func fill_stat_values(text: String, stats: Dictionary) -> String:
	var pattern := RegEx.create_from_string("\\{([A-Za-z]+)(?:/(\\d+))?\\}")
	var out := text
	for found in pattern.search_all(text):
		var stat := found.get_string(1)
		var divisor := int(found.get_string(2)) if found.get_string(2) != "" else 1
		var value: String
		if stats.has(stat.to_lower()):
			value = str(int(stats[stat.to_lower()]) / maxi(1, divisor))
		else:
			value = stat.to_upper() + ("/%d" % divisor if divisor != 1 else "")
		out = out.replace(found.get_string(), value)
	return out


## Statuses the server counts as debuffs (StatusEffectType.DEBUFFS): the
## Impairment mastery lengthens these on enemies, the Support one everything else on allies.
const DEBUFF_IDS := [2, 3, 11, 15, 16, 17, 21, 22, 23, 27, 28, 31, 32, 36, 38, 46]
## Per mastery level, the share a caster mastery adds to buff/debuff durations
## (PlayerSkillHelper.CASTER_DURATION_PER_LEVEL).
const CASTER_DURATION_PER_LEVEL := 0.0015
const SUPPORT_CASTER := 6
const IMPAIRMENT_CASTER := 7


## `subtitle` leads the second line ("Active - Key 1"); the tags follow it.
## `mastery_levels` are the caster's mastery levels by the server's ordinal
## (Mastery.SKILLS); empty when unknown, as for a companion.
static func ability_lines(abilities: AbilityCatalog, id: int, invested: int, stats: Dictionary,
		subtitle: String, mastery_levels: Array = [], cooldown_reduction := 0) -> Array:
	var definition := abilities.ability(id)
	if definition.is_empty():
		return []
	var caster := {"abilities": abilities, "mastery_levels": mastery_levels,
		"debuff_bonus_ms": _passive_debuff_bonus_ms(abilities.passive(int(definition.get("classId", -1))), stats)}
	var lines: Array = [[str(definition.get("name", "")), NAME_COLOUR]]
	var tags := _tags_text(definition)
	if tags != "":
		subtitle = TranslationServer.translate(subtitle) + " - " + tags
	lines.append([subtitle, MUTED])
	var description := str(definition.get("description", ""))
	if description != "":
		lines.append([description, BODY])
	lines.append_array(_damage_lines(definition, invested, stats))
	lines.append([_facts_text(abilities, definition, id, invested, cooldown_reduction), MUTED])
	var shots := abilities.shots(id, invested)
	if shots > 1:
		lines.append([TranslationServer.translate("%d shots before the cooldown starts") % shots, EFFECT_COLOUR])
	var upkeep := _upkeep_text(definition, invested)
	if upkeep != "":
		lines.append([upkeep, MANA_COLOUR])
	for effect in definition.get("effects", []):
		var effect_text := _effect_text(effect, definition, invested, stats, caster)
		if effect_text != "":
			lines.append([effect_text, EFFECT_COLOUR])
	for scaling in definition.get("scalings", []):
		if str(scaling.get("target", "")).to_upper() == "DAMAGE":
			continue
		lines.append([_scaling_text(scaling, invested, stats), MUTED])
	lines.append([TranslationServer.translate("Level %d/%d") % [invested, abilities.cap(id)], MUTED])
	return lines


## Damage total plus the per-stat breakdown that builds it, like the web client:
## "Damage 162" then "= 90 base +48 (STR) +24 (SPx3)". Empty for a non-damage ability.
static func _damage_lines(definition: Dictionary, invested: int, stats: Dictionary) -> Array:
	var base := int(definition.get("baseDamage", 0))
	var total := float(base)
	var parts := PackedStringArray()
	if base > 0:
		parts.append(TranslationServer.translate("%d base") % base)
	for scaling in definition.get("scalings", []):
		if str(scaling.get("target", "")).to_upper() != "DAMAGE":
			continue
		var contribution := _scaling_contribution(scaling, invested, stats)
		if contribution > 0:
			total += contribution
			parts.append("+%d (%s)" % [int(contribution), _stat_label(scaling, invested)])
	if total <= 0:
		return []
	var pierces := _has_tag(definition, "armor_pierce")
	var header := TranslationServer.translate("Armor-pierce damage %d" if pierces else "Damage %d") % int(total)
	var out: Array = [[header, PIERCE_COLOUR if pierces else DAMAGE_COLOUR]]
	if not parts.is_empty():
		out.append(["= " + " ".join(parts), MUTED])
	var max_hp_text := _max_hp_damage_text(definition, total)
	if max_hp_text != "":
		out.append([max_hp_text, DAMAGE_COLOUR])
	var combo_text := _combo_text(definition, invested)
	if combo_text != "":
		out.append([combo_text, DAMAGE_COLOUR])
	var missing_text := _missing_hp_text(definition, invested)
	if missing_text != "":
		out.append([missing_text, DAMAGE_COLOUR])
	var impact_text := _impact_text(definition)
	if impact_text != "":
		out.append([impact_text, DAMAGE_COLOUR])
	return out


## "Bursts on impact: 2.5 tiles, x2 within 1.0 of the centre": an ability shot that
## goes off where it stops (Ability.impactRadius), and its stronger centre.
static func _impact_text(definition: Dictionary) -> String:
	var radius := float(definition.get("impactRadius", 0))
	if radius <= 0.0:
		return ""
	var text := TranslationServer.translate("Bursts on impact: %.1f tiles") % (radius / GameConstants.TILE_SIZE)
	var inner := float(definition.get("impactInnerRadius", 0))
	var multiplier := float(definition.get("impactInnerDamageMul", 1))
	if inner > 0.0 and multiplier != 1.0:
		text += TranslationServer.translate(", x%s within %.1f of the centre") % [_number(multiplier), inner / GameConstants.TILE_SIZE]
	return text


## "+2% of enemy max HP (up to 1380)": the max-health bonus each hit adds, capped at a multiple of its damage.
static func _max_hp_damage_text(definition: Dictionary, damage: float) -> String:
	var percent := float(definition.get("maxHpDamagePct", 0))
	if percent <= 0.0:
		return ""
	var cap := float(definition.get("maxHpDamageCap", 0))
	var text := TranslationServer.translate("+%s%% of enemy max HP") % _number(percent)
	return text + (TranslationServer.translate(" (up to %d)") % int(damage * cap) if cap > 0.0 else "")


## "Vs Slow: crits x2 and +7% of current HP (up to 5000)": the combo against any
## enemy with the ability's comboStatus.
static func _combo_text(definition: Dictionary, invested: int) -> String:
	var percent := float(definition.get("comboCurrentHpPct", 0))
	if percent <= 0.0:
		return ""
	percent += float(definition.get("comboCurrentHpPctPerPoint", 0)) * invested
	var cap := int(definition.get("comboCurrentHpCap", 0))
	var status := _status_name(str(int(definition.get("comboStatus", 0))))
	var text := TranslationServer.translate("Vs %s: crits x2 and +%s%% of current HP") % [status, _number(percent)]
	return text + (TranslationServer.translate(" (up to %d)") % cap if cap > 0 else "")


## "+20% of enemy missing HP (up to 5000)": the missing-health bonus each hit adds, point-adjusted.
static func _missing_hp_text(definition: Dictionary, invested: int) -> String:
	var percent := float(definition.get("missingHpPct", 0))
	if percent <= 0.0:
		return ""
	percent += float(definition.get("missingHpPctPerPoint", 0)) * invested
	var cap := int(definition.get("missingHpCap", 0))
	var text := TranslationServer.translate("+%s%% of enemy missing HP") % _number(percent)
	return text + (TranslationServer.translate(" (up to %d)") % cap if cap > 0 else "")


## MP, cooldown, cast time and reach on one line, all point-adjusted.
static func _facts_text(abilities: AbilityCatalog, definition: Dictionary, id: int, invested: int,
		cooldown_reduction: int) -> String:
	var facts := PackedStringArray()
	var mp := int(definition.get("mpCost", 0))
	if mp > 0:
		facts.append(TranslationServer.translate("MP %d") % mp)
	facts.append(TranslationServer.translate("Cooldown %.1fs") % (abilities.reuse_ms(id, invested, cooldown_reduction) / 1000.0))
	var cast := abilities.cast_ms(id, invested)
	facts.append(TranslationServer.translate("Instant") if cast <= 0 else TranslationServer.translate("Cast %.1fs") % (cast / 1000.0))
	var reach := int(definition.get("maxCastRange", -1))
	facts.append(TranslationServer.translate("Self") if reach == 0 else (TranslationServer.translate("Range %d") % reach if reach > 0 else TranslationServer.translate("Ranged")))
	return " - ".join(facts)


## A toggle's MP upkeep at the invested points: per second for a timed drain, else per attack.
static func _upkeep_text(definition: Dictionary, invested: int) -> String:
	if not bool(definition.get("toggle", false)):
		return ""
	var mp := maxi(0, int(definition.get("upkeepMp", 0)) - int(definition.get("upkeepMpReductionPerPoint", 0)) * invested)
	var ticks := int(definition.get("upkeepIntervalTicks", 0))
	if ticks > 0:
		return TranslationServer.translate("Toggle: drains %s MP per second") % _number(mp * GameConstants.TICK_RATE / ticks)
	return TranslationServer.translate("Toggle: costs %d MP per attack") % mp


## One effect in words: a status and its duration, a heal, a shield, and so on.
## `caster` carries what the duration needs beyond the stats: mastery levels and
## the class passive's enemy-debuff bonus (see ability_lines).
static func _effect_text(effect: Dictionary, definition: Dictionary, invested: int, stats: Dictionary,
		caster: Dictionary = {}) -> String:
	var kind := str(effect.get("type", "")).to_upper()
	var target := _target_text(str(effect.get("target", "")))
	match kind:
		"STATUS_APPLY":
			# The duration the server will actually set at this rank and kit.
			var duration := _status_duration_ms(effect, definition, invested, stats, caster) / 1000.0
			var status := _status_name(effect.get("statusId", ""))
			return TranslationServer.translate("Apply %s%s%s") % [status, (" %.1fs" % duration) if duration > 0 else "", target]
		"HEAL":
			# Show the total at the current rank (base + per-point scaling), like damage,
			# so the number matches what the ability actually heals in game.
			var percent := float(effect.get("maxHpPct", 0))
			var percent_text := (TranslationServer.translate(" + %s%% max HP") % _number(percent)) if percent > 0.0 else ""
			return TranslationServer.translate("Heal %d HP%s%s") % [_effect_total(effect, definition, invested, stats, "HEAL"), percent_text, target]
		"SHIELD":
			var shield := _effect_total(effect, definition, invested, stats, "SHIELD_AMOUNT")
			var lasts := float(effect.get("baseDurationMs", 0)) / 1000.0
			if lasts > 0.0:
				return TranslationServer.translate("Shield %d HP for %.1fs%s") % [shield, lasts, target]
			return TranslationServer.translate("Shield %d HP%s") % [shield, target]
		"CLEANSE":
			# baseMagnitude caps how many allies are cleansed, not how many effects.
			var count := int(effect.get("baseMagnitude", 0))
			if count <= 0:
				return "Cleanse all debuffs"
			return TranslationServer.translate("Cleanse debuffs from up to %d allies") % count
		"TELEPORT":
			return "Teleport to target"
		"REFLECT_PROJECTILE":
			return TranslationServer.translate("Reflect projectiles x%s") % _number(effect.get("damageMul", 1))
		"EMPOWER_NEXT_BASIC":
			return TranslationServer.translate("Empower next basic +%d%%") % int(effect.get("baseMagnitude", 0))
		"CRIT":
			return TranslationServer.translate("Critical hit x%s damage") % _number(float(effect.get("baseMagnitude", 0)) / 100.0)
		"SPAWN_POTIONS":
			return TranslationServer.translate("Drop %d potions") % int(effect.get("baseMagnitude", 0))
		"PROJECTILE_GROUP":
			return TranslationServer.translate("Fires a projectile volley%s") % target + _kill_mana_text(effect)
		"DASH":
			var invincible := float(effect.get("baseDurationMs", 0)) / 1000.0
			return TranslationServer.translate("Dash up to %.1f tiles%s%s") % [float(effect.get("baseMagnitude", 0)) / GameConstants.TILE_SIZE,
				(TranslationServer.translate(", invincible %.1fs") % invincible) if invincible > 0.0 else "", _kill_refund_text(effect)] + _kill_mana_text(effect)
		"ABSORB":
			return TranslationServer.translate("Armored guard: burst for %dx the damage you take") % int(effect.get("baseMagnitude", 0))
		"LIFESTEAL":
			return TranslationServer.translate("Heals you for %d%% of the damage dealt") % int(effect.get("baseMagnitude", 0))
		"DOT":
			var index: int = definition.get("effects", []).find(effect)
			var per_second := float(effect.get("baseMagnitude", 0)) + _indexed_bonus(definition, index,
				"STATUS_MAGNITUDE", invested, stats)
			var seconds := (float(effect.get("baseDurationMs", 0)) + _indexed_bonus(definition, index,
				"STATUS_DURATION_MS", invested, stats)) / 1000.0
			if per_second <= 0.0:
				return ""
			return TranslationServer.translate("%s %d per second for %.1fs%s") % [_status_name(effect.get("statusId", "")), int(per_second),
				seconds, target]
		"GROUND_FIELD":
			var field_index: int = definition.get("effects", []).find(effect)
			var damage := float(effect.get("baseMagnitude", 0)) + _indexed_bonus(definition, field_index,
				"STATUS_MAGNITUDE", invested, stats)
			var lasts := (float(effect.get("baseDurationMs", 0)) + _indexed_bonus(definition, field_index,
				"STATUS_DURATION_MS", invested, stats)) / 1000.0
			var holds := str(effect.get("statusId", ""))
			return TranslationServer.translate("Field %.1fs: enemies inside take %d damage per second%s") % [lasts, int(damage),
				(TranslationServer.translate(" and get %s") % _status_name(holds)) if holds != "" else ""]
		"BASIC_ATTACK_ABILITY":
			var catalog: AbilityCatalog = caster.get("abilities")
			var thrown := {} if catalog == null else catalog.ability(int(effect.get("abilityId", 0)))
			return TranslationServer.translate("Basic attacks throw %s") % str(thrown.get("name", ""))
		"ARC_SHIELD":
			return TranslationServer.translate("Aimed arc (%s deg) blocks enemy shots from both sides") % _number(effect.get("arcDegrees", 0))
		"COUNTER":
			return TranslationServer.translate("Dome banks deleted shots; bursts for x%s their damage when it drops") % _number(
				effect.get("damageMul", 1))
		"DUEL":
			var refund := float(effect.get("killRefund", 0))
			return TranslationServer.translate("Duel %.1fs: +%d%% damage from you%s") % [float(effect.get("baseDurationMs", 0)) / 1000.0,
				int(effect.get("baseMagnitude", 0)),
				(TranslationServer.translate(", %d%% cooldown back on a kill") % roundi(refund * 100.0)) if refund > 0.0 else ""]
		_:
			# Never silently drop an effect the card has no bespoke line for: name the
			# effect in words (never its raw type/id) and show any magnitude / duration
			# it carries, so the hover lists everything the ability does.
			if kind == "":
				return ""
			var parts := PackedStringArray([_prettify(kind)])
			var magnitude := int(effect.get("baseMagnitude", 0))
			if magnitude != 0:
				parts.append(str(magnitude))
			var seconds := float(effect.get("baseDurationMs", 0)) / 1000.0
			if seconds > 0.0:
				parts.append("%.1fs" % seconds)
			return " ".join(parts) + target


## A non-damage scaling: "DEX x1.5 -> Radius (+3)".
static func _scaling_text(scaling: Dictionary, invested: int, stats: Dictionary) -> String:
	var kind := str(scaling.get("target", ""))
	var target := String(TranslationServer.translate(SCALED_WORDS.get(kind.to_upper(), _prettify(kind))))
	var contribution := _scaling_contribution(scaling, invested, stats)
	var current := " (+%d)" % int(contribution) if contribution > 0 else ""
	return "%s x%s -> %s%s" % [_stat_label(scaling, invested), _number(_coeff(scaling, invested)), target, current]


## What a kill by the ability's own hit gives back, for effects other than a Duel.
static func _kill_refund_text(effect: Dictionary) -> String:
	var refund := float(effect.get("killRefund", 0))
	if refund <= 0.0:
		return ""
	return TranslationServer.translate(", a kill resets the cooldown") if refund >= 1.0 else TranslationServer.translate(", %d%% cooldown back on a kill") % roundi(refund * 100.0)


static func _kill_mana_text(effect: Dictionary) -> String:
	var refund := float(effect.get("killManaRefund", 0))
	return TranslationServer.translate(", %d%% of the mana cost back on a kill") % roundi(refund * 100.0) if refund > 0.0 else ""


## An effect's magnitude at the current rank: its base plus every scaling that
## targets it (HEAL/SHIELD). Mirrors the server's base + scaling sum so the shown
## number equals the real effect.
static func _effect_total(effect: Dictionary, definition: Dictionary, invested: int, stats: Dictionary,
		target_kind: String) -> int:
	var total := int(effect.get("baseMagnitude", 0))
	for scaling in definition.get("scalings", []):
		if str(scaling.get("target", "")).to_upper() == target_kind:
			total += int(_scaling_contribution(scaling, invested, stats))
	return total


## A STATUS_APPLY's duration (ms) as ServerAbilityHelper sets it. Whoever it lands
## on, it is the base plus every ability-wide "DURATION" scaling plus the
## "STATUS_DURATION_MS" scalings keyed to its own effect index (each truncated to
## whole ms, as the server's int casts do). On enemies it also gets the class
## passive's DEBUFF_DURATION_ENEMY bonus. Then the caster masteries: an ally buff
## lengthens with Support Caster, an aoe_targeted or bursting debuff on enemies with
## Impairment Caster (a projectile's on-hit debuff does not).
static func _status_duration_ms(effect: Dictionary, definition: Dictionary, invested: int,
		stats: Dictionary, caster: Dictionary = {}) -> float:
	var target := str(effect.get("target", "")).to_upper()
	var status_text := str(effect.get("statusId", "")).strip_edges()
	var debuff := status_text.is_valid_int() and DEBUFF_IDS.has(int(status_text))
	var levels: Array = caster.get("mastery_levels", [])
	# A Duel lays its enemy statuses at their base length, lengthened only by Impairment.
	if target == "ENEMIES_HIT" and _has_effect(definition, "DUEL"):
		var base := float(effect.get("baseDurationMs", 0))
		return roundf(base * _caster_multiplier(levels, IMPAIRMENT_CASTER)) if debuff else base
	var index: int = definition.get("effects", []).find(effect)
	var ms := float(effect.get("baseDurationMs", 0))
	for scaling in definition.get("scalings", []):
		var kind := str(scaling.get("target", "")).to_upper()
		if kind == "DURATION" or (kind == "STATUS_DURATION_MS" and int(scaling.get("effectIndex", -1)) == index):
			ms += int(_scaling_contribution(scaling, invested, stats))
	if target == "ENEMIES_HIT" or target == "ENEMIES_INNER":
		ms += float(caster.get("debuff_bonus_ms", 0))
		# A burst lays its debuffs as an area blast does, so Impairment lengthens them too.
		if debuff and (_has_tag(definition, "aoe_targeted") or float(definition.get("impactRadius", 0)) > 0.0):
			ms = roundf(ms * _caster_multiplier(levels, IMPAIRMENT_CASTER))
	elif target == "ALLIES_HIT" and not debuff:
		ms = roundf(ms * _caster_multiplier(levels, SUPPORT_CASTER))
	return ms


static func _caster_multiplier(levels: Array, ordinal: int) -> float:
	var level := int(levels[ordinal]) if ordinal < levels.size() else 0
	return 1.0 + level * CASTER_DURATION_PER_LEVEL


## The class passive's DEBUFF_DURATION_ENEMY bonus (ms): whole seconds of its
## source stat over its divisor, as PassiveModifierHelper computes it.
static func _passive_debuff_bonus_ms(passive: Dictionary, stats: Dictionary) -> int:
	var ms := 0
	for modifier in passive.get("modifiers", []):
		if str(modifier.get("type", "")).to_upper() != "DEBUFF_DURATION_ENEMY":
			continue
		var divisor := int(modifier.get("divisor", 1))
		ms += (int(stats.get(str(modifier.get("sourceStat", "")).to_lower(), 0)) / (divisor if divisor != 0 else 1)) * 1000
	return ms


## The scalings of `target` keyed to effect `index`, summed at the current rank.
static func _indexed_bonus(definition: Dictionary, index: int, target: String, invested: int,
		stats: Dictionary) -> float:
	var bonus := 0.0
	for scaling in definition.get("scalings", []):
		if str(scaling.get("target", "")).to_upper() == target and int(scaling.get("effectIndex", -1)) == index:
			bonus += _scaling_contribution(scaling, invested, stats)
	return bonus


## How much a scaling adds right now, by its curve and cap as ScalingCurve.apply
## computes it: LINEAR (stat x coeff, held to cap), DIMINISHING (saturates at cap),
## THRESHOLD (coeff once stat reaches cap), LINEAR_THRESHOLD (coeff per point above cap).
static func _scaling_contribution(scaling: Dictionary, invested: int, stats: Dictionary) -> float:
	var stat := _stat_value(str(scaling.get("stat", "")), invested, stats)
	var coeff := _coeff(scaling, invested)
	var cap := float(scaling.get("cap", 0))
	match str(scaling.get("curve", "LINEAR")).strip_edges().to_upper():
		"DIMINISHING":
			return stat * coeff if cap <= 0.0 else cap * (1.0 - exp(-stat * coeff / cap))
		"THRESHOLD":
			return coeff if stat >= cap else 0.0
		"LINEAR_THRESHOLD":
			return coeff * maxf(0.0, stat - cap)
	var raw := stat * coeff
	return cap if cap > 0.0 and raw > cap else raw


## The coefficient at the invested points: coeff + coeffPerSkillPoint per point, as the server reads it.
static func _coeff(scaling: Dictionary, invested: int) -> float:
	return float(scaling.get("coeff", 0)) + float(scaling.get("coeffPerSkillPoint", 0)) * invested


static func _stat_value(stat: String, invested: int, stats: Dictionary) -> float:
	if _is_skill_point_stat(stat):
		return float(invested)
	return float(stats.get(stat.to_lower(), 0))


static func _stat_label(scaling: Dictionary, invested: int) -> String:
	var stat := str(scaling.get("stat", ""))
	return TranslationServer.translate("SPx%d") % invested if _is_skill_point_stat(stat) else stat.to_upper()


static func _is_skill_point_stat(stat: String) -> bool:
	var upper := stat.to_upper()
	return upper == "SKILL_POINTS" or upper == "SKILLPOINTS" or upper == "SP" or upper == "POINTS"


static func _has_effect(definition: Dictionary, kind: String) -> bool:
	for effect in definition.get("effects", []):
		if str(effect.get("type", "")).to_upper() == kind:
			return true
	return false


static func _has_tag(definition: Dictionary, tag: String) -> bool:
	for entry in definition.get("tags", []):
		if str(entry) == tag:
			return true
	return false


static func _tags_text(definition: Dictionary) -> String:
	var tags := PackedStringArray()
	for entry in definition.get("tags", []):
		tags.append(str(entry))
	return ", ".join(tags)


static func _target_text(target: String) -> String:
	if TARGET_WORDS.has(target.to_upper()):
		return TranslationServer.translate(TARGET_WORDS[target.to_upper()])
	return "" if target == "" else " to " + _prettify(target).to_lower()


## A status id (as it arrives in ability JSON, a numeric string) to its name, so the
## info card reads "Apply Slow" / "Apply Dome", never "Apply 21". Falls back to
## prettifying whatever was there for any id the chip table doesn't know.
static func _status_name(raw: Variant) -> String:
	var text := str(raw)
	if text.is_valid_int():
		var label := StatusChips.label_for(int(text))
		# Never fall through to showing the raw number: an id the chip table doesn't
		# know renders as a generic word, so the card never prints a bare status id.
		return label if label != "" else TranslationServer.translate("status effect")
	return _prettify(text)


## A JSON enum to words: "ENEMIES_HIT" -> "Enemies hit".
static func _prettify(raw: String) -> String:
	if raw == "":
		return ""
	var words := raw.to_lower().replace("_", " ")
	return words.substr(0, 1).to_upper() + words.substr(1)


static func _number(value) -> String:
	var number := float(value)
	return str(int(number)) if is_equal_approx(number, round(number)) else "%.1f" % number
