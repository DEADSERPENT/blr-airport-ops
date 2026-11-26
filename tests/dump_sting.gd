extends SceneTree
func _init() -> void:
	var s = load("res://scripts/sfx.gd").new()
	var w = s._make_sting()
	w.save_to_wav(OS.get_environment("AMB_OUT") + "/sting.wav")
	print("dumped")
	quit()
