extends RefCounted

var draw := func(low: int, high: int) -> int: return randi_range(low, high)


func succeeds(chance_bp: int) -> bool:
	return draw.call(0, 9999) < chance_bp


func hits(accuracy: int, evasion: int) -> bool:
	return succeeds(clampi(9000 + 10 * (accuracy - evasion), 500, 9900))


func strike(stats: Dictionary, power: int, multiplier_bp: int, skill: Dictionary = {}, secondary_bp: int = 10000, can_crit: bool = true) -> Dictionary:
	var attack: int = stats.attack_low
	if attack != stats.attack_high:
		attack = draw.call(attack, stats.attack_high)
	var damage := (attack + power) * multiplier_bp / 10000
	damage = damage * secondary_bp / 10000
	var chance: int = 500 + 100 * skill.get("critical_grade", 0) + skill.get("crit_bonus_bp", 0)
	var critical := can_crit and succeeds(mini(9500, chance))
	if critical:
		damage = damage * (15000 + 50 * skill.get("mei_critical", 0)) / 10000
	return {"damage": damage, "critical": critical}


static func mitigate(damage: int, defense: int, gangqi: int = 0) -> int:
	var remaining := damage * 100 / (100 + defense)
	return remaining * 100 / (100 + gangqi)
