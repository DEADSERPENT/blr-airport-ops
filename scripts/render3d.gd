class_name Render3D
extends Node
## Renders a 3D model to a transparent image with studio lighting and an auto-framing camera.
## Only used to build the logo (`godot --path . -- --render-logo3d`).


func render(model: Node3D, px: int, view: Dictionary = {}) -> Image:
	var vp := SubViewport.new()
	vp.size = Vector2i(px, px)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.55, 0.68, 0.9)
	sky_mat.sky_horizon_color = Color(0.92, 0.94, 1.0)
	sky_mat.ground_horizon_color = Color(0.7, 0.72, 0.78)
	sky_mat.ground_bottom_color = Color(0.22, 0.24, 0.3)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.75
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.95
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-48, -38, 0)
	key.light_energy = 1.9
	key.light_color = Color(1.0, 0.96, 0.9)
	key.shadow_enabled = true
	vp.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-18, 140, 0)
	fill.light_energy = 0.7
	fill.light_color = Color(0.7, 0.8, 1.0)
	vp.add_child(fill)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-24, 205, 0)
	rim.light_energy = 1.2
	rim.light_color = Color(1.0, 0.88, 0.7)
	vp.add_child(rim)
	vp.add_child(model)
	var cam := Camera3D.new()
	cam.fov = view.get("fov", 28.0)
	vp.add_child(cam)
	var b := _bounds(model)
	var centre: Vector3 = b.get_center()
	var dirv: Vector3 = view.get("dir", Vector3(0.62, 0.5, 0.82)).normalized()
	var radius: float = maxf(b.size.length() * 0.5, 0.5) * float(view.get("tight", 0.86))
	var dist: float = radius / sin(deg_to_rad(cam.fov * 0.5))
	cam.look_at_from_position(centre + dirv * dist, centre + Vector3(0, float(view.get("lift", 0.0)), 0))
	cam.current = true
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	return img


func _bounds(model: Node3D) -> AABB:
	var out := {"box": AABB(), "has": false}
	_collect(model, Transform3D.IDENTITY, out)
	return out.box if out.has else AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))


func _collect(node: Node, xf: Transform3D, out: Dictionary) -> void:
	var here := xf
	if node is Node3D:
		here = xf * (node as Node3D).transform
	var local := AABB()
	var got := false
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		local = (node as MeshInstance3D).mesh.get_aabb()
		got = true
	elif node is CSGPolygon3D:
		var pts: PackedVector2Array = (node as CSGPolygon3D).polygon
		if pts.size() > 0:
			var lo := pts[0]
			var hi := pts[0]
			for p in pts:
				lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
				hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
			var dp: float = (node as CSGPolygon3D).depth
			local = AABB(Vector3(lo.x, lo.y, -dp * 0.5), Vector3(hi.x - lo.x, hi.y - lo.y, dp))
			got = true
	if got:
		var wb: AABB = here * local
		if out.has:
			out.box = out.box.merge(wb)
		else:
			out.box = wb
			out.has = true
	for c in node.get_children():
		_collect(c, here, out)
