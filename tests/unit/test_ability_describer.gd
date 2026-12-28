extends GutTest

## The ability card's wording for effects with their own line.


func _line(effect: Dictionary) -> String:
	return AbilityDescriber._effect_text(effect, {}, 0, {})


func test_a_dash_reads_in_tiles():
	assert_eq(_line({"type": "DASH", "baseMagnitude": 96}), "Dash up to 3.0 tiles")


func test_a_dash_names_its_kill_refund():
	assert_eq(_line({"type": "DASH", "baseMagnitude": 96, "killRefund": 1.0}),
		"Dash up to 3.0 tiles, a kill resets the cooldown")
	assert_eq(_line({"type": "DASH", "baseMagnitude": 96, "killRefund": 0.5}),
		"Dash up to 3.0 tiles, 50% cooldown back on a kill")


func test_a_kill_can_return_mana():
	assert_eq(_line({"type": "DASH", "baseMagnitude": 96, "killRefund": 1.0, "killManaRefund": 0.5}),
		"Dash up to 3.0 tiles, a kill resets the cooldown, 50% of the mana cost back on a kill")
	assert_eq(_line({"type": "PROJECTILE_GROUP", "killManaRefund": 0.5}),
		"Fires a projectile volley, 50% of the mana cost back on a kill")


func test_an_absorb_names_its_burst_multiplier():
	assert_eq(_line({"type": "ABSORB", "baseMagnitude": 10}), "Armored guard: burst for 10x the damage you take")


func test_a_duel_names_its_length_bonus_and_refund():
	assert_eq(_line({"type": "DUEL", "baseDurationMs": 6000, "baseMagnitude": 25, "killRefund": 0.5}),
		"Duel 6.0s: +25% damage from you, 50% cooldown back on a kill")


func test_damage_grows_with_the_coefficient_per_skill_point():
	# Enchant Weapon: WIS x (1.0 + 0.2 per point), so 43 WIS at level 3 is 43 x 1.6.
	var definition := {"scalings": [{"stat": "WIS", "coeff": 1, "coeffPerSkillPoint": 0.2, "target": "DAMAGE"}]}
	var lines := AbilityDescriber._damage_lines(definition, 3, {"wis": 43})
	assert_eq(lines[0][0], "Damage 68")
	assert_eq(lines[1][0], "= +68 (WIS)")
	assert_eq(AbilityDescriber._damage_lines(definition, 0, {"wis": 43})[0][0], "Damage 43")


func test_a_toggle_names_its_mp_upkeep_at_the_invested_points():
	var frenzy := {"toggle": true, "upkeepMp": 10, "upkeepMpReductionPerPoint": 1, "upkeepIntervalTicks": 64}
	assert_eq(AbilityDescriber._upkeep_text(frenzy, 3), "Toggle: drains 7 MP per second")
	var quarter := {"toggle": true, "upkeepMp": 5, "upkeepIntervalTicks": 16}
	assert_eq(AbilityDescriber._upkeep_text(quarter, 0), "Toggle: drains 20 MP per second")
	var enchant := {"toggle": true, "upkeepMp": 10, "upkeepMpReductionPerPoint": 1, "upkeepIntervalTicks": 0}
	assert_eq(AbilityDescriber._upkeep_text(enchant, 3), "Toggle: costs 7 MP per attack")
	assert_eq(AbilityDescriber._upkeep_text({"mpCost": 40}, 3), "", "not a toggle")


func test_combo_status_enemies_take_a_crit_and_a_capped_current_health_share():
	# 2% + 1% per point of current HP, at most 5000 a hit, against the combo status.
	var definition := {"comboStatus": 21, "comboCurrentHpPct": 2, "comboCurrentHpPctPerPoint": 1, "comboCurrentHpCap": 5000}
	assert_eq(AbilityDescriber._combo_text(definition, 5), "Vs Slow: crits x2 and +7% of current HP (up to 5000)")
	assert_eq(AbilityDescriber._combo_text(definition, 0), "Vs Slow: crits x2 and +2% of current HP (up to 5000)")
	definition["comboStatus"] = 2
	assert_eq(AbilityDescriber._combo_text(definition, 0), "Vs Para: crits x2 and +2% of current HP (up to 5000)")
	assert_eq(AbilityDescriber._combo_text({}, 5), "", "off without the field")


func test_a_missing_health_bonus_grows_per_point_up_to_its_cap():
	var definition := {"missingHpPct": 10, "missingHpPctPerPoint": 2, "missingHpCap": 5000}
	assert_eq(AbilityDescriber._missing_hp_text(definition, 5), "+20% of enemy missing HP (up to 5000)")
	assert_eq(AbilityDescriber._missing_hp_text(definition, 0), "+10% of enemy missing HP (up to 5000)")
	assert_eq(AbilityDescriber._missing_hp_text({}, 5), "", "off without the field")


func test_a_ground_field_names_its_length_damage_and_status():
	# Caltrops: 30 + 1.5 x DEX + 20 per point per second, 3s + 0.6s per point, SLOWED inside.
	var definition := {"effects": [{"type": "GROUND_FIELD", "baseMagnitude": 30, "baseDurationMs": 3000,
		"statusId": "21"}], "scalings": [
		{"stat": "DEX", "coeff": 1.5, "target": "STATUS_MAGNITUDE", "effectIndex": 0},
		{"stat": "SKILL_POINTS", "coeff": 20, "target": "STATUS_MAGNITUDE", "effectIndex": 0},
		{"stat": "SKILL_POINTS", "coeff": 600, "target": "STATUS_DURATION_MS", "effectIndex": 0}]}
	assert_eq(AbilityDescriber._effect_text(definition["effects"][0], definition, 2, {"dex": 40}),
		"Field 4.2s: enemies inside take 130 damage per second and get Slow")


func test_an_ally_buff_lasts_its_base_plus_every_duration_scaling():
	# Paladin Fortify: 1s + 20 ms per WIS + 1s per point, on the party.
	var definition := {"effects": [{"type": "STATUS_APPLY", "statusId": "1", "target": "ALLIES_HIT",
		"baseDurationMs": 1000}], "scalings": [
		{"stat": "WIS", "coeff": 20, "target": "DURATION"},
		{"stat": "SKILL_POINTS", "coeff": 1000, "target": "DURATION"}]}
	assert_string_contains(AbilityDescriber._effect_text(definition["effects"][0], definition, 5, {"wis": 75}),
		" 7.5s")


func test_support_mastery_lengthens_ally_buffs_but_not_self_ones():
	var definition := {"effects": [
		{"type": "STATUS_APPLY", "statusId": "30", "target": "ALLIES_HIT", "baseDurationMs": 10000},
		{"type": "STATUS_APPLY", "statusId": "18", "target": "SELF", "baseDurationMs": 10000}], "scalings": []}
	var levels := [0, 0, 0, 0, 0, 0, 40, 0, 0]
	assert_eq(AbilityDescriber._status_duration_ms(definition["effects"][0], definition, 0, {},
		{"mastery_levels": levels}), 10600.0, "+0.15% a level")
	assert_eq(AbilityDescriber._status_duration_ms(definition["effects"][1], definition, 0, {},
		{"mastery_levels": levels}), 10000.0)


func test_an_aoe_debuff_takes_the_passive_bonus_and_impairment_mastery():
	var definition := {"tags": ["aoe_targeted"], "effects": [
		{"type": "STATUS_APPLY", "statusId": "21", "target": "ENEMIES_HIT", "baseDurationMs": 2000}],
		"scalings": [{"stat": "SKILL_POINTS", "coeff": 200, "target": "DURATION"}]}
	var caster := {"mastery_levels": [0, 0, 0, 0, 0, 0, 0, 20, 0], "debuff_bonus_ms": 1000}
	# (2000 + 3 x 200 + 1000) x 1.03
	assert_eq(AbilityDescriber._status_duration_ms(definition["effects"][0], definition, 3, {}, caster), 3708.0)


func test_a_passive_debuff_bonus_is_whole_seconds_of_its_stat():
	var passive := {"modifiers": [{"type": "DEBUFF_DURATION_ENEMY", "sourceStat": "WIS", "divisor": 25}]}
	assert_eq(AbilityDescriber._passive_debuff_bonus_ms(passive, {"wis": 74}), 2000)


func test_a_capped_scaling_stops_at_its_cap():
	assert_eq(AbilityDescriber._scaling_contribution({"stat": "WIS", "coeff": 50, "cap": 2000}, 0, {"wis": 60}), 2000.0)
	assert_eq(AbilityDescriber._scaling_contribution({"stat": "WIS", "coeff": 5, "cap": 50, "curve": "THRESHOLD"},
		0, {"wis": 60}), 5.0)


func test_a_burst_names_its_radius_and_its_stronger_centre():
	var definition := {"impactRadius": 80, "impactInnerRadius": 32, "impactInnerDamageMul": 2}
	assert_eq(AbilityDescriber._impact_text(definition), "Bursts on impact: 2.5 tiles, x2 within 1.0 of the centre")
	assert_eq(AbilityDescriber._impact_text({}), "", "off without the field")


func test_a_centre_only_debuff_reads_as_the_centre_and_gets_impairment():
	var definition := {"impactRadius": 80, "effects": [
		{"type": "STATUS_APPLY", "statusId": "22", "target": "ENEMIES_INNER", "baseDurationMs": 2000}], "scalings": []}
	var effect: Dictionary = definition["effects"][0]
	assert_string_ends_with(AbilityDescriber._effect_text(effect, definition, 0, {}), " at the centre")
	var caster := {"mastery_levels": [0, 0, 0, 0, 0, 0, 0, 20, 0], "debuff_bonus_ms": 1000}
	# (2000 + 1000) x 1.03
	assert_eq(AbilityDescriber._status_duration_ms(effect, definition, 0, {}, caster), 3090.0)


func test_a_dash_names_its_invincibility():
	assert_eq(_line({"type": "DASH", "baseMagnitude": 128, "baseDurationMs": 200}),
		"Dash up to 4.0 tiles, invincible 0.2s")


func test_a_cleanse_clears_debuffs_and_its_magnitude_caps_allies():
	assert_eq(_line({"type": "CLEANSE"}), "Cleanse all debuffs")
	assert_eq(_line({"type": "CLEANSE", "baseMagnitude": 2}), "Cleanse debuffs from up to 2 allies")


func test_a_shield_names_how_long_it_lasts():
	assert_eq(_line({"type": "SHIELD", "baseMagnitude": 250, "baseDurationMs": 15000, "target": "ALLIES_HIT"}),
		"Shield 250 HP for 15.0s to allies hit")


func test_a_duel_lays_enemy_debuffs_at_base_length_without_duration_scalings():
	# Duel's +0.5s per point only lengthens the duelist's own buffs.
	var definition := {"effects": [{"type": "DUEL", "baseDurationMs": 6000},
		{"type": "STATUS_APPLY", "statusId": "22", "target": "ENEMIES_HIT", "baseDurationMs": 6000}],
		"scalings": [{"stat": "SKILL_POINTS", "coeff": 500, "target": "DURATION"}]}
	var caster := {"mastery_levels": [0, 0, 0, 0, 0, 0, 0, 0], "debuff_bonus_ms": 2000}
	assert_eq(AbilityDescriber._status_duration_ms(definition["effects"][1], definition, 3, {}, caster), 6000.0)


func test_a_passive_fills_its_stat_values_rounding_down_like_the_server():
	var text := "Gain {WIS/5} STR, {DEX/10} pierce, regen from STR {STR}."
	assert_eq(AbilityDescriber.fill_stat_values(text, {"wis": 64, "dex": 59, "str": 70}),
		"Gain 12 STR, 5 pierce, regen from STR 70.")


func test_a_passive_without_stats_shows_the_formula_not_braces():
	assert_eq(AbilityDescriber.fill_stat_values("{WIS/50} seconds, STR {STR}", {}), "WIS/50 seconds, STR STR")
