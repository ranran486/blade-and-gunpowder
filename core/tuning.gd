class_name CombatTuning
extends RefCounted

const FIGHTER_SCALE: float = 2.0
const GUARD_MARGIN: float = 2.0
const CLASH_MARGIN: float = 0.0
const BODY_GRAZE_MARGIN: float = 0.9
const WALK_SPEED: float = 128.0
const OPENING_DURATION: float = 1.0
const MOVE_ACCEL: float = 2000.0
const MOVE_BRAKE: float = 3200.0
const MOVE_REVERSE: float = 3200.0
const WALK_CYCLE_DISTANCE: float = 160.0*8.0/12.0
const AFTERMATH_TIME: float = 4.0
const STEP_DURATION: float = 0.22
const STEP_DISTANCE: float = 36.0
const BACKSTEP_DISTANCE: float = 40.0
const STEP_COOLDOWN: float = 0.48
const STEP_TAP_INTERVAL: float = 0.28
const STEP_TAP_HOLD: float = 0.18
const STEP_TAP_SLOP: float = 12.0
const STEP_TAP_RADIUS: float = 48.0
const EVASION_BUFFER: float = 0.22
# Cover the longest normal cut recovery (0.20) plus contact stop (0.05).
const KNIFE_RECOVERY_EVASION_BUFFER: float = 0.36
const CROUCH_ENTER: float = 0.10
const CROUCH_EXIT: float = 0.10
const DODGE_ATTACK_EXIT: float = 0.08
const EMPTY_DODGE_HOLD: float = 0.16
const AUTO_DODGE_HOLD: float = 0.30
const FOOT_CENTER := Vector2(96,296)
const FOOT_TRAVEL: float = 56.0
const FOOT_DEADZONE: float = 6.0
const FOOT_DOWN_TRAVEL: float = 36.0
const FOOT_CROUCH_ENTER: float = 14.0
const FOOT_DODGE_SLOPE: float = 0.85
const FOOT_CROUCH_EXIT: float = 10.0
const HEALTH: int = 2
const KNIFE_DAMAGE: int = 2
const GUN_DAMAGE: int = 1
const KNIFE_RANGE: float = 40.0
const KNIFE_STARTUP: float = 0.10
# Native slash sprites start at 0.2 frame/step (60Hz), independently of
# the arm's 0.1 frame/step. Recovery now varies by the released cut family.
const SLASH_FPS: float = 12.0
const KNIFE_ACTIVE: float = 3.0/SLASH_FPS
const KNIFE_SWEEP: float = 2.0/SLASH_FPS
const KNIFE_RECOVERY: float = 0.14
const COUNTER_STARTUP: float = 0.10
const COUNTER_WINDOW: float = 0.45
const BLOCK_RECOVERY: float = 0.10
const BLOCK_STUN: float = 0.24
const BLOCK_PUSH: float = 16.0
const CLASH_STUN: float = 0.12
const CLASH_PUSH: float = 8.0
const SWORD_HITSTOP: float = 0.05
const CLASH_RETURN: float = 0.08
const GUN_RANGE: float = 800.0 # Covers the entire 640x360 arena, including diagonal shots.
const GUN_STARTUP: float = 0.45
const GUN_RECOVERY: float = 0.75
const GUN_INTERVAL: float = 1.20
const GUN_REPEAT_INTERVAL: float = 0.42
const GUN_HOLSTER_START: float = 0.27
const GUN_DODGE_START: float = 0.38
const GUN_DODGE_AFTER_SHOT: float = 0.18
const GUN_DODGE_LIMIT: float = 0.60
const GUN_MOVE_FACTOR: float = 0.30
const RELOAD_DURATION: float = 2.40
const RELOAD_LOAD_TIME: float = 1.46
const RELOAD_MOVE_FACTOR: float = 0.30
const BULLET_CUT_MARGIN: float = 6.0
const BULLET_EVADE_CUT_MARGIN: float = 10.0
const BULLET_EVADE_LUNGE_RANGE: float = 120.0
const BULLET_EVADE_BEGIN: float = 0.03
const BULLET_EVADE_ACTIVE_END: float = KNIFE_ACTIVE
const BULLET_HEAD_LENGTH: float = 6.0
const BULLET_HEAD_WIDTH: float = 3.0
const BULLET_HEAD_COLOR := Color("f2cc66")
const BULLET_RETURN_COLOR := Color("55aaff")
const BULLET_PARRY_BEGIN: float = 0.05
const BULLET_PARRY_WINDOW: float = 4.0/60.0
const MIDDLE_CUT_HALF_ANGLE: float = 38.0*PI/180.0
const GUN_SPREAD_STEP_DEG: int = 4
const BULLET_SPEED: float = 220.0
const BLADE_TURN_RATE: float = PI * 6.0
const SWORD_RADIUS: float = 1.3
const SWORD_SWEEP_STEP: float = 0.5
const BULLET_RADIUS: float = 3.0
const AMMO: int = 6
const ROUND_TIME: float = 60.0
const AI_REACTION: float = 0.20
const AI_BULLET_REACTION: float = 0.12
const AI_BULLET_SCAN: float = 1.0/15.0
const AI_BULLET_LOOKAHEAD: float = 0.90
const AI_ATTACK_MIN: float = 1.55
const AI_ATTACK_MAX: float = 2.25
const AI_DEFENSE_COMMIT: float = 0.24
const AI_PUNISH_MARGIN: float = 0.04
const FLOOR_Y: float = 274.0
const BODY_GAP: float = 34.0
const AIM_MIN: float = -PI/2
const AIM_MAX: float = PI/2
const LEFT_LIMIT: float = 32.0
const RIGHT_LIMIT: float = 608.0
const BLADE_CENTER := Vector2(520, 219)
const BLADE_RADIUS: float = 38.0
const BLADE_TARGET_DISTANCE: float = 70.0
const BLADE_TARGET_RADIUS: float = 34.0
const BLADE_DEADZONE: float = 2.0
const BLADE_LIFT_DRIFT: float = 2.0
const TOUCH_CUT_BUFFER: float = 0.08
const BLADE_REARM_RADIUS: float = 26.0
const BLADE_DIRECTION_MARGIN: float = 4.0

const BLADE_DRAG_DISTANCE: float = 36.0

# Same live sweep/damage; different preparation and return commitments.
static func knife_startup_floor(slash: float) -> float:
	return [0.16,0.10,0.22][cut_family(slash)]

static func knife_recovery(slash: float) -> float:
	return [0.20,KNIFE_RECOVERY,0.09][cut_family(slash)]

static func cut_family(slash: float) -> int:
	return 0 if slash < -MIDDLE_CUT_HALF_ANGLE-0.000001 else (2 if slash > MIDDLE_CUT_HALF_ANGLE+0.000001 else 1)
