class_name BattleReadout
extends Control

var health: Array[int] = [2,2]
var ammo: Array[int] = [6,6]
var reloading: Array[bool] = [false,false]
var local_player: int = 0
var extent := Vector2(640,360)
const FADE_TIME: float = .18
var fills: Array[PackedFloat32Array] = [PackedFloat32Array([1,1,1,1,1,1]),PackedFloat32Array([1,1,1,1,1,1])]
var last_round: int = -1
var last_mode: String = ""
var left_label := Label.new()
var right_label := Label.new()
var clock_label := Label.new()
var mode_label := Label.new()
var score_label := Label.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for label in [left_label,right_label,clock_label,mode_label,score_label]:
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_color_override("font_color",GameUiTheme.PAPER)
		label.add_theme_font_override("font",SystemFont.new())
		label.add_theme_font_size_override("font_size",11)
		label.add_theme_color_override("font_shadow_color",Color(0.02,0.025,0.025,.9))
		label.add_theme_constant_override("shadow_offset_x",1)
		label.add_theme_constant_override("shadow_offset_y",1)
		add_child(label)
	clock_label.add_theme_font_size_override("font_size",17)
	score_label.add_theme_font_size_override("font_size",11)
	mode_label.add_theme_font_size_override("font_size",9)
	left_label.hide(); right_label.hide(); mode_label.hide()
	fit(extent)

func card_rects() -> Array[Rect2]:
	# Occupied content bounds only; no background panels are drawn.
	return [Rect2(12,7,110,35),Rect2(extent.x-174,7,110,35)]

func fit(value: Vector2) -> void:
	extent = value; size = value
	left_label.position = Vector2(14,6); left_label.size = Vector2(110,17)
	right_label.position = Vector2(value.x-174,6); right_label.size = Vector2(110,17)
	right_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	clock_label.position = Vector2(value.x/2-30,3); clock_label.size = Vector2(60,23)
	score_label.position = Vector2(value.x/2-40,26); score_label.size = Vector2(80,17)
	mode_label.position = Vector2(value.x/2-100,43); mode_label.size = Vector2(200,15)
	for label in [clock_label,score_label,mode_label]: label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	queue_redraw()

func update_fighters(actors: Array[Fighter],rounds: RoundState,mode: String,local: int) -> void:
	var reset: bool = last_round != rounds.round_id or last_mode != mode or local_player != local
	local_player = local
	for index in 2:
		health[index] = clampi(actors[index].combat.health,0,2)
		var count: int = clampi(actors[index].combat.ammo,0,6)
		for cartridge in 6:
			if reset or count > ammo[index]: fills[index][cartridge] = 1.0 if cartridge < count else 0.0
			elif count < ammo[index] and cartridge >= count and cartridge < ammo[index]: fills[index][cartridge] = 1.0
		ammo[index] = count
		reloading[index] = actors[index].combat.phase == "reload"
		var identity: String = "你" if local == index else ("AI" if mode in ["cpu","training"] else "对手")
		var state: String = ["倒下","受伤","完好"][health[index]]
		var label: Label = left_label if index == 0 else right_label
		label.text = identity+"  /  "+state+("  ·  装填" if reloading[index] else "")
	clock_label.text = "∞" if mode == "training" else "%02d"%maxi(0,ceili(rounds.time_left))
	score_label.text = "" if mode == "training" else "%d  :  %d"%[rounds.scores[0],rounds.scores[1]]
	last_round = rounds.round_id; last_mode = mode
	queue_redraw()

func cartridge_opacity(player: int,index: int) -> float:
	return fills[player][index]

func advance_ammo(delta: float) -> void:
	var changed: bool = false
	for player in 2:
		for index in range(ammo[player],6):
			if fills[player][index] > 0:
				fills[player][index] = maxf(0,fills[player][index]-maxf(0,delta)/FADE_TIME)
				changed = true
	if changed: queue_redraw()

func _process(delta: float) -> void:
	if is_visible_in_tree(): advance_ammo(delta)

func _draw() -> void:
	for index in 2:
		var x: float = 14 if index == 0 else extent.x-120
		UiSymbols.draw_icon(self,"wardrobe",Rect2(x,3,18,20))
		if health[index] < 2: UiSymbols.draw_icon(self,"wound" if health[index] == 1 else "dead",Rect2(x+22,4,18,18))
		if reloading[index]: UiSymbols.draw_icon(self,"reload",Rect2(x+44,4,18,18))
		for bullet in 6:
			var point := Vector2(14+bullet*10 if index == 0 else extent.x-120+bullet*10,26)
			draw_cartridge(point,fills[index][bullet])

func draw_cartridge(point: Vector2,opacity: float) -> void:
	var outline := PackedVector2Array([Vector2(3,0),Vector2(5,3),Vector2(6,5),Vector2(6,14),Vector2(0,14),Vector2(0,5),Vector2(1,3),Vector2(3,0)])
	for index in outline.size(): outline[index] += point
	draw_polyline(outline,Color("151a17"),1)
	if opacity <= 0: return
	draw_rect(Rect2(point+Vector2(1,5),Vector2(4,8)),Color(.89,.66,.22,opacity))
	draw_colored_polygon(PackedVector2Array([point+Vector2(3,1),point+Vector2(5,4),point+Vector2(1,4)]),Color(1,.84,.39,opacity))
	draw_line(point+Vector2(2,5),point+Vector2(2,12),Color(1,.92,.62,opacity),1)
	draw_line(point+Vector2(5,5),point+Vector2(5,13),Color(.57,.36,.10,opacity),1)
	draw_line(point+Vector2(1,13),point+Vector2(5,13),Color(.97,.76,.32,opacity),1)
