extends SceneTree
func _init() -> void:
	var s = load("res://scripts/sfx.gd").new()
	var t0 := Time.get_ticks_msec()
	var m = s._make_music()
	print("music build ms: ", Time.get_ticks_msec() - t0)
	m.save_to_wav(OS.get_environment("AMB_OUT") + "/music.wav")
	for nm in ["roar", "touchdown"]:
		var w = s._make_roar() if nm == "roar" else s._make_touchdown()
		w.save_to_wav(OS.get_environment("AMB_OUT") + "/" + nm + ".wav")
	quit()
