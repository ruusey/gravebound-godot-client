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