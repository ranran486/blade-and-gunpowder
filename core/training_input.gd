class_name TrainingInput
extends RefCounted

const NAMES: Array[String] = ["静止木桩","固定上斩","固定中斩","固定下斩","单发射击","连续射击","换弹追击"]
const DESCRIPTIONS: Array[String] = [
	"对手原地站立，可自由练习刀法与枪械。",
	"对手靠近后只出上斩，可练侧闪与格挡。",
	"对手靠近后只出中斩，可练下蹲与格挡。",
	"对手靠近后只出下斩，可练侧闪与格挡。",
	"每次拔枪只射一发，六发用尽后正常换弹。",
	"对手连续射击，六发用尽后正常换弹。",
	"对手观察到你换弹后逼近出刀，练习距离选择。"]

var pattern: int = 0
var wait_left: float = 0.8
var repeat_action: int = -1
var repeat_shot: int = -1
var reload_action: int = -1
var reload_seen: float = 0.0
var geometry := CpuInput.new()

static func valid_pattern(value: Variant) -> int:
	return value if value is int and value >= 0 and value < NAMES.size() else 0

func set_pattern(value: int) -> void:
	pattern = valid_pattern(value)
	reset_round()

func reset_round() -> void:
	wait_left = 0.8
	repeat_action = -1; repeat_shot = -1
	reload_action = -1; reload_seen = 0.0

func command(delta: float, actor: Fighter, target: Fighter) -> Dictionary:
	wait_left = maxf(0,wait_left-delta)
	if pattern == 0 or actor.combat.health <= 0 or target.combat.health <= 0: return {}
	if pattern in [4,5]: return shooting(actor)
	if pattern == 6:
		# Observe an actual animation, never a pending reload input.
		if target.combat.phase != "reload":
			reload_action = -1; reload_seen = 0.0
			return {}
		if reload_action != target.combat.action_id:
			reload_action = target.combat.action_id; reload_seen = 0.0
		reload_seen += delta
		if reload_seen < 0.20: return {}
		return approach_cut(actor,target,0.0,true)
	return approach_cut(actor,target,[-PI/2,0.0,PI/2][pattern-1])

func approach_cut(actor: Fighter,target: Fighter,slash: float,choose: bool = false) -> Dictionary:
	var direction: float = signf(target.position.x-actor.position.x)
	var result: Dictionary = {"move":0.0,"aim":slash,"slash":slash}
	if not actor.combat.can_release_knife(): return result
	if choose:
		var selected: float = geometry.open_cut(actor,target)
		if is_finite(selected): slash = selected
	result["aim"] = slash; result["slash"] = slash
	if geometry.cut_can_reach(actor,target,slash):
		if wait_left <= 0:
			result["knife"] = true; wait_left = 1.2
	else: result["move"] = direction
	return result

func shooting(actor: Fighter) -> Dictionary:
	var state: CombatState = actor.combat
	if pattern == 5 and state.can_repeat_gun():
		if repeat_action != state.action_id or repeat_shot != state.gun_shots:
			repeat_action = state.action_id; repeat_shot = state.gun_shots
			return {"gun":true}
	if wait_left > 0: return {}
	if state.ammo == 0 and state.can_reload():
		wait_left = CombatTuning.RELOAD_DURATION+0.8
		return {"reload":true}
	if state.phase == "idle" and state.can_release_knife() and state.ammo > 0:
		wait_left = 1.6
		return {"gun":true}
	return {}
