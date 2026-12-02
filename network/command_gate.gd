class_name CommandGate
extends RefCounted

var round_id: int = 1
var last_sequence: int = -1
var latest: Dictionary = {"move": 0.0, "stance": CombatState.Stance.MIDDLE, "aim":0.0,"slash":0.0,"knife": false, "gun": false,"crouch":false,"sidestep":false,"step":0.0,"step_relative":false}
var attack_stance: int = CombatState.Stance.MIDDLE
var attack_aim: float = 0.0
var attack_slash: float = 0.0
var evasion_slash: float = 0.0

func reset(next_round: int) -> void:
	round_id = next_round
	last_sequence = -1
	clear_inputs()

func clear_inputs() -> void:
	# Discard prepared commands without making old packet sequences valid again.
	evasion_slash = 0.0
	latest = {"move": 0.0, "stance": CombatState.Stance.MIDDLE,"aim":0.0,"slash":0.0,"knife": false, "gun": false,"crouch":false,"sidestep":false,"step":0.0,"step_relative":false}

func accept(input_round: int, sequence: int, command: Dictionary) -> bool:
	if input_round != round_id or sequence <= last_sequence: return false
	var axis: Variant = command.get("move", 0.0)
	var stance: Variant = command.get("stance", latest["stance"])
	var aim: Variant = command.get("aim",CombatState.legacy_aim(int(stance)) if command.has("stance") and stance is int else latest["aim"])
	var slash: Variant = command.get("slash",latest["slash"])
	if not (axis is float or axis is int) or not is_finite(float(axis)): return false
	if not stance is int or not int(stance) in [0, 1, 2]: return false
	if not (aim is int or aim is float) or not is_finite(float(aim)) or absf(float(aim)) > PI/2: return false
	if not (slash is int or slash is float) or not is_finite(float(slash)) or absf(float(slash)) > PI/2: return false
	if command.has("defense_hold") and not command["defense_hold"] is bool: return false
	if command.has("crouch") and not command["crouch"] is bool: return false
	if command.has("sidestep") and not command["sidestep"] is bool: return false
	if command.has("dodge") and not command["dodge"] is bool: return false
	if command.has("bullet_dodge") and not command["bullet_dodge"] is bool: return false
	if command.has("gun") and not command["gun"] is bool: return false
	if command.has("reload") and not command["reload"] is bool: return false
	if command.has("cancel_dodge") and not command["cancel_dodge"] is bool: return false
	var step: Variant = command.get("step",0.0)
	if not (step is float or step is int) or not float(step) in [-1.0,0.0,1.0]: return false
	if command.has("step_relative") and not command["step_relative"] is bool: return false
	last_sequence = sequence
	latest["defense_hold"] = bool(command.get("defense_hold",false))
	latest["crouch"] = bool(command.get("crouch",false))
	latest["sidestep"] = bool(command.get("sidestep",false))
	latest["move"] = clampf(float(axis), -1.0, 1.0)
	if float(step) != 0 and float(latest.get("step",0.0)) == 0:
		latest["step"] = float(step)
		latest["step_relative"] = bool(command.get("step_relative",false))
	latest["stance"] = int(stance)
	latest["aim"] = float(aim)
	latest["slash"] = float(slash)
	latest["knife_hold"] = bool(command.get("knife_hold",false))
	latest["dodge"] = bool(latest.get("dodge",false)) or bool(command.get("dodge",false))
	if bool(command.get("bullet_dodge",false)) and bool(command.get("dodge",false)) and not bool(latest.get("bullet_dodge",false)):
		latest["bullet_dodge"] = true
		evasion_slash = float(slash)
	latest["cancel_dodge"] = bool(latest.get("cancel_dodge",false)) or bool(command.get("cancel_dodge",false))
	latest["cancel_knife"] = bool(latest.get("cancel_knife",false)) or bool(command.get("cancel_knife",false))
	if bool(command.get("knife", false)) and not bool(latest["knife"]):
		attack_stance = int(stance)
		attack_aim = float(aim)
		attack_slash = float(slash)
		latest["knife"] = true
	latest["gun"] = bool(latest["gun"]) or bool(command.get("gun", false))
	latest["reload"] = bool(latest.get("reload",false)) or bool(command.get("reload",false))
	return true

func consume() -> Dictionary:
	var result: Dictionary = latest.duplicate()
	if bool(result["knife"]):
		result["stance"] = attack_stance
		result["aim"] = attack_aim
		result["slash"] = attack_slash
	if bool(result.get("bullet_dodge",false)): result["slash"] = evasion_slash
	latest["knife"] = false
	latest["gun"] = false
	latest["reload"] = false
	latest["cancel_knife"] = false
	latest["dodge"] = false
	latest["bullet_dodge"] = false
	latest["cancel_dodge"] = false
	latest["step"] = 0.0
	return result
