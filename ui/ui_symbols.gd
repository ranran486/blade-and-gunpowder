class_name UiSymbols
extends RefCounted

static var motion_enabled: bool = true
static var cache: Dictionary = {}
const PATH := "res://assets/ui/symbols/"

static func texture(id: String) -> Texture2D:
	if not cache.has(id):
		var path: String = PATH+id+".svg"
		if id in ["head","torso","legs"] and ResourceLoader.exists("res://assets/local_first_cut/ui_avatar.png"):
			var atlas := AtlasTexture.new(); atlas.atlas = texture("wardrobe")
			atlas.region = {"head":Rect2(9,3,16,14),"torso":Rect2(8,16,18,14),"legs":Rect2(8,29,18,16)}[id]
			cache[id] = atlas; return atlas
		if id == "wardrobe": path = "res://assets/local_first_cut/ui_avatar.png"
		elif id == "sword": path = "res://assets/local_first_cut/blade_spr_pmid.png"
		elif id == "gun":
			cache[id] = FirearmIcon.texture(); return cache[id]
		if not ResourceLoader.exists(path): path = PATH+("practice" if id == "sword" else "controls")+".svg"
		cache[id] = load(path) if ResourceLoader.exists(path) else null
	return cache[id] as Texture2D

static func draw_icon(canvas: CanvasItem,id: String,box: Rect2,tint: Color = Color.WHITE) -> void:
	var image: Texture2D = texture(id)
	if image == null: return
	var fitted: Vector2 = image.get_size()*minf(box.size.x/image.get_width(),box.size.y/image.get_height())
	canvas.draw_texture_rect(image,Rect2(box.get_center()-fitted/2,fitted),false,tint)

static func for_caption(value: String) -> String:
	if value.contains("倒下") or value.contains("阵亡"): return "dead"
	if value.contains("受伤"): return "wound"
	if value.contains("准备"): return "clock"
	if value.contains("恢复") or value.contains("重新"): return "restart"
	if value.contains("返回") or value.contains("关闭"): return "back"
	if value.contains("保存") or value == "加入": return "check"
	if value.contains("取消"): return "close"
	if value.contains("外观") or value.contains("装束") or value.contains("默认角色"): return "wardrobe"
	if value.contains("地图") or value.contains("画面") or value.contains("概念"): return "picture"
	if value.contains("难度"): return "difficulty"
	if value.contains("电脑") or value.contains("对战") or value.contains("刀区"): return "sword"
	if value.contains("训练") or value.contains("练习") or value.contains("陪练"): return "practice"
	if value.contains("移动") or value.contains("左屏"): return "walk"
	if value.contains("房间") or value.contains("局域"): return "lan"
	if value.contains("署名") or value.contains("说明") or value.contains("关于"): return "info"
	if value.contains("操作"): return "controls"
	if value.contains("选项") or value.contains("设置"): return "gear"
	return "play"
