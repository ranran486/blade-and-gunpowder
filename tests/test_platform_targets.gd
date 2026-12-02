extends GutTest

func test_android_is_the_only_supported_export_target() -> void:
	var config := ConfigFile.new()
	assert_eq(config.load("res://export_presets.cfg"),OK)
	assert_eq(config.get_value("preset.0","platform",""),"Android")
	assert_eq(config.get_value("preset.0.options","screen/immersive_mode",false),true)
	for section in config.get_sections():
		if section.begins_with("preset.") and not section.ends_with(".options"):
			assert_eq(config.get_value(section,"platform",""),"Android")
	assert_false(ProjectSettings.has_setting("display/window/handheld/orientation.ios"))

func test_retired_ios_build_entry_points_are_absent() -> void:
	for path in ["res://tools/build_ios.sh","res://tools/prepare_ios.py","res://tools/test_prepare_ios.py"]:
		assert_false(FileAccess.file_exists(path),"retired platform build must not remain active: "+path)
