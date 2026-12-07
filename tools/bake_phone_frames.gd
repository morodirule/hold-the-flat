extends SceneTree

const FOLDERS: Array = [
	["res://assets/animations/phone/frames", "phone_out"],
	["res://assets/animations/phone/frames.01", "phone_switch"],
]
const OUT_PATH := "res://assets/animations/phone/phone_frames.tres"
const FPS := 24.0

func _init() -> void:
	var frames := SpriteFrames.new()
	frames.remove_animation("default")
	var total := 0
	for entry in FOLDERS:
		var folder: String = entry[0]
		var anim_name: String = entry[1]
		var names := _frame_files(folder)
		if names.is_empty():
			push_warning("BakePhoneFrames: no PNG frames in %s" % folder)
			continue
		frames.add_animation(anim_name)
		frames.set_animation_speed(anim_name, FPS)
		frames.set_animation_loop(anim_name, false)
		for file_name in names:
			var tex := load(folder + "/" + file_name) as Texture2D
			if tex == null:
				push_error("BakePhoneFrames: cannot load %s/%s" % [folder, file_name])
				continue
			frames.add_frame(anim_name, tex)
		var count := frames.get_frame_count(anim_name)
		total += count
		print("BakePhoneFrames: %s -> %d frames" % [anim_name, count])
	var err := ResourceSaver.save(frames, OUT_PATH)
	if err != OK:
		push_error("BakePhoneFrames: save failed (%d) for %s" % [err, OUT_PATH])
	else:
		print("BakePhoneFrames: saved %d frames to %s" % [total, OUT_PATH])
	quit(0 if err == OK else 1)

func _frame_files(folder: String) -> PackedStringArray:
	var out: Array[String] = []
	var seen := {}
	for file_name in DirAccess.get_files_at(folder):
		var clean := file_name
		if clean.to_lower().ends_with(".import"):
			clean = clean.substr(0, clean.length() - 7)
		if not clean.to_lower().ends_with(".png"):
			continue
		if seen.has(clean):
			continue
		seen[clean] = true
		out.append(clean)
	out.sort()
	return PackedStringArray(out)
