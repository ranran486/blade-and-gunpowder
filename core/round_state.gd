class_name RoundState
extends RefCounted

var round_id: int = 1
var scores: Array[int] = [0, 0]
var time_left: float = CombatTuning.ROUND_TIME
var round_ended: bool = false
var match_ended: bool = false
var intermission: float = 0.0
var message: String = ""
var opening_left: float = 0.0

func begin_opening() -> void:
	opening_left = CombatTuning.OPENING_DURATION

func tick(delta: float, health: Array[int], training: bool = false, pending_projectiles: bool = false) -> bool:
	if opening_left > 0: return false
	if round_ended:
		intermission = maxf(0,intermission-delta)
		if intermission <= 0 and not match_ended:
			round_id += 1
			time_left = CombatTuning.ROUND_TIME
			round_ended = false
			message = ""
			return true
		return false
	if pending_projectiles and (health[0] <= 0 or health[1] <= 0):
		message = "飞行中的子弹结算中"
		return false
	if training:
		if health[0] <= 0 or health[1] <= 0:
			round_ended = true
			intermission = CombatTuning.AFTERMATH_TIME
			message = "目标倒下 · 可继续斩击 · 稍后重置"
		return false
	time_left = maxf(0, time_left - delta)
	if health[0] > 0 and health[1] > 0 and time_left > 0:
		return false
	round_ended = true
	intermission = CombatTuning.AFTERMATH_TIME
	var winner: int = -1
	if health[0] > health[1]:
		winner = 0
	elif health[1] > health[0]:
		winner = 1
	if winner >= 0:
		scores[winner] += 1
		message = "左方拿下一局" if winner == 0 else "右方拿下一局"
		if scores[winner] >= 2:
			match_ended = true
			message = "左方获胜 · 点击重开" if winner == 0 else "右方获胜 · 点击重开"
	else:
		message = "平局 · 即将重开"
	return false

func snapshot() -> Dictionary:
	return {"round": round_id, "scores": scores.duplicate(), "time": time_left, "round_ended": round_ended, "match_ended": match_ended, "intermission":intermission,"message": message,"opening_left":opening_left}

func apply_snapshot(data: Dictionary) -> void:
	opening_left = clampf(float(data.get("opening_left",0)),0,CombatTuning.OPENING_DURATION)
	round_id = int(data["round"])
	scores.assign(data["scores"])
	time_left = float(data["time"])
	round_ended = bool(data["round_ended"])
	match_ended = bool(data["match_ended"])
	message = str(data["message"])
	intermission = float(data.get("intermission",0))

func can_continue(health: Array[int]) -> bool:
	return round_ended and intermission > 0 and (health[0] <= 0 or health[1] <= 0)
