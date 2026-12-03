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


func test_an_exploit_names_the_status_its_crit_and_its_current_health_share():
	# Shuriken vs SLOWED: x2 crit, 2% + 1% per point of current HP.
	var definition := {"effects": [{"type": "PROJECTILE_GROUP"}, {"type": "STATUS_APPLY"},
		{"type": "EXPLOIT_STATUS", "statusId": "21", "damageMul": 2, "baseMagnitude": 2}], "scalings": [
		{"stat": "SKILL_POINTS", "coeff": 1, "target": "STATUS_MAGNITUDE", "effectIndex": 2}]}
	assert_eq(AbilityDescriber._effect_text(definition["effects"][2], definition, 5, {}),
		"Vs Slow enemies: crits x2 and deals +7% of their current HP (armor-piercing)")
	assert_eq(AbilityDescriber._effect_text(definition["effects"][2], definition, 0, {}),
		"Vs Slow enemies: crits x2 and deals +2% of their current HP (armor-piercing)")


func test_a_ground_field_names_its_length_damage_and_status():
	# Caltrops: 30 + 1.5 x DEX + 20 per point per second, 3s + 0.6s per point, SLOWED inside.
	var definition := {"effects": [{"type": "GROUND_FIELD", "baseMagnitude": 30, "baseDurationMs": 3000,
		"statusId": "21"}], "scalings": [
		{"stat": "DEX", "coeff": 1.5, "target": "STATUS_MAGNITUDE", "effectIndex": 0},
		{"stat": "SKILL_POINTS", "coeff": 20, "target": "STATUS_MAGNITUDE", "effectIndex": 0},
		{"stat": "SKILL_POINTS", "coeff": 600, "target": "STATUS_DURATION_MS", "effectIndex": 0}]}
	assert_eq(AbilityDescriber._effect_text(definition["effects"][0], definition, 2, {"dex": 40}),
		"Field 4.2s: enemies inside take 130 damage per second and get Slow")
