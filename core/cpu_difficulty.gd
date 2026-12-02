class_name CpuDifficulty
extends RefCounted

const NAMES: Array[String] = ["简单","普通","困难","高手"]
const DESCRIPTIONS: Array[String] = [
	"反应较慢，进攻间隔长，留出更多练习机会。",
	"保持现有AI的反应、进攻和防守基准。",
	"更主动地选招反击，追击换弹，管理弹药与收招间距。",
	"更紧凑的枪刀衔接与防守反击，快速适应招式，仍需观察。"]

static func valid_level(value: Variant) -> int:
	return value if value is int and value >= 0 and value < NAMES.size() else 1

static func profile(value: Variant) -> Dictionary:
	# Normal retains the existing probabilities and RNG call order.
	var normal: Dictionary = {"reaction":CombatTuning.AI_REACTION,"bullet_reaction":CombatTuning.AI_BULLET_REACTION,
		"bullet_scan":CombatTuning.AI_BULLET_SCAN,"attack_min":CombatTuning.AI_ATTACK_MIN,"attack_max":CombatTuning.AI_ATTACK_MAX,
		"initial_wait":1.4,"guard_min":0.3,"guard_max":0.5,"defense_commit":CombatTuning.AI_DEFENSE_COMMIT,
		"step_chance":0.40,"defense_chance":0.90,"pressure_chance":0.40,"punish_margin":CombatTuning.AI_PUNISH_MARGIN,
		"gun_chance":0.12,"burst_early":0.80,"burst_late":0.30,"chase_reload":false}
	var changes: Array[Dictionary] = [
		{"reaction":0.35,"bullet_reaction":0.24,"bullet_scan":0.10,"attack_min":2.2,"attack_max":3.0,
		 "initial_wait":1.9,"guard_min":0.5,"guard_max":0.7,"defense_commit":0.15,"step_chance":0.25,
		 "defense_chance":0.55,"pressure_chance":0.25,"punish_margin":0.10,"gun_chance":0.08,"burst_early":0.5,"burst_late":0.15},
		{},
		{"reaction":0.15,"bullet_reaction":0.10,"bullet_scan":0.05,"attack_min":0.95,"attack_max":1.45,
		 "initial_wait":0.9,"guard_min":0.20,"guard_max":0.34,"defense_commit":0.27,"step_chance":0.28,
		 "defense_chance":0.96,"pressure_chance":0.65,"punish_margin":0.02,"burst_late":0.40,"chase_reload":true,
		 "advanced_tactics":true,"memory_decay":0.78},
		{"reaction":0.12,"bullet_reaction":0.08,"bullet_scan":1.0/30,"attack_min":0.68,"attack_max":1.05,
		 "initial_wait":0.7,"guard_min":0.15,"guard_max":0.26,"defense_commit":0.30,"step_chance":0.20,
		 "defense_chance":0.98,"pressure_chance":0.82,"punish_margin":0.01,"gun_chance":0.18,
		 "burst_early":0.90,"burst_late":0.48,"chase_reload":true,"advanced_tactics":true,"memory_decay":0.70}]
	normal.merge(changes[valid_level(value)],true)
	return normal
