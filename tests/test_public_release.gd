extends GutTest

var had_public_setting: bool = false
var previous_public_setting: Variant

func before_each() -> void:
	had_public_setting = ProjectSettings.has_setting("distribution/original_costumes_only")
	previous_public_setting = ProjectSettings.get_setting("distribution/original_costumes_only",false)

func after_each() -> void:
	if had_public_setting: ProjectSettings.set_setting("distribution/original_costumes_only",previous_public_setting)
	elif ProjectSettings.has_setting("distribution/original_costumes_only"): ProjectSettings.clear("distribution/original_costumes_only")
	ReferenceArt.textures.erase("__publication_missing_image")
	WardrobeArt.looks.clear()

func test_missing_reference_texture_is_cached() -> void:
	assert_null(ReferenceArt.texture("__publication_missing_image"))
	assert_true(ReferenceArt.textures.has("__publication_missing_image"),"avoid repeated filesystem queries for absent optional art")
	assert_null(ReferenceArt.texture("__publication_missing_image"))

func test_missing_costume_texture_is_cached_and_invalid_paths_stay_rejected() -> void:
	var id: String = WardrobeArt.ORIGINAL_IDS[0]
	var relative: String = id+"/__publication_missing_image.png"
	assert_null(WardrobeArt.resource(relative,id))
	assert_true(WardrobeArt.cache_for(id).has(relative))
	assert_null(WardrobeArt.resource(id+"/../../bad.png",id))
	assert_false(WardrobeArt.cache_for(id).has(id+"/../../bad.png"))

func test_public_costumes_are_exactly_current_and_five_original_themes() -> void:
	ProjectSettings.set_setting("distribution/original_costumes_only",true)
	var script: Script = load("res://fighter/wardrobe_art.gd")
	assert_true(script.has_method("selectable_ids"))
	if not script.has_method("selectable_ids"): return
	var ids: Array = script.call("selectable_ids")
	assert_eq(ids.size(),6); assert_eq(ids[0],"current")
	for id in WardrobeArt.ORIGINAL_IDS: assert_true(ids.has(id))
	assert_eq(WardrobeArt.valid_id("fc_4_1_1"),"current")

func test_public_wardrobe_hides_native_mixing_and_restores_old_preferences() -> void:
	ProjectSettings.set_setting("distribution/original_costumes_only",true)
	var panel := WardrobePanel.new(); panel.preferences_path = "res://builds/checks/public-ui-unused.cfg"; add_child_autofree(panel)
	assert_eq(panel.original_picker.item_count,6)
	assert_false(panel.head_picker.visible); assert_false(panel.sleeve_picker.visible); assert_false(panel.pants_picker.visible)
	panel.set_appearance(0,"fc_2_0_1"); assert_eq(panel.appearance_ids[0],"current")
	panel.original_picker.select(1); panel.original_picker.item_selected.emit(1)
	assert_eq(panel.appearance_ids[0],WardrobeArt.ORIGINAL_IDS[0])
	DirAccess.remove_absolute(panel.preferences_path)

func test_default_brown_can_be_chosen_by_public_randomization() -> void:
	ProjectSettings.set_setting("distribution/original_costumes_only",true)
	var presentation := RoundPresentation.new(); presentation.pending = true
	var selected: Dictionary = presentation.consume(0,"orig_cyber",["current","fc_1_0_0"],true)
	assert_eq(selected.get("look",""),"current")
