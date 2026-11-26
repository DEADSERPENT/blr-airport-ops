extends SceneTree

func _init() -> void:
	var s = load("res://scripts/sfx.gd").new()
	var out := OS.get_environment("AMB_OUT")
	for kind in ["rain", "wind"]:
		var w = s._noise_loop(kind, 4.0, 22050, 23 if kind == "rain" else 11)
		w.save_to_wav("%s/%s.wav" % [out, kind])
	var t = s._make_thunder()
	t.save_to_wav("%s/thunder.wav" % out)
	print("dumped")
	quit()
