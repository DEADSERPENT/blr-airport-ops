class_name IconModels
extends RefCounted
## The one 3D model the game keeps: the BLR Airport Ops logo badge (gold hexagon, airliner, two runways).
## Rendered once by Render3D (`godot --path . -- --render-logo3d`) into assets/art3d/logo_game.png.

const GOLD := Color("ffb400")


static func mat(col: Color, metal: float = 0.0, rough: float = 0.5, emit: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metal
	m.roughness = rough
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emit
	return m


static func box(s: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = s
	return b


static func cyl(r: float, h: float, top: float = -1.0, seg: int = 40) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.bottom_radius = r
	c.top_radius = r if top < 0.0 else top
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c


static func caps(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 32
	c.rings = 8
	return c


static func part(parent: Node3D, mesh: Mesh, m: Material, pos: Vector3 = Vector3.ZERO, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation_degrees = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi


static func extrude(parent: Node3D, pts: PackedVector2Array, depth: float, m: Material, pos: Vector3 = Vector3.ZERO) -> CSGPolygon3D:
	var c := CSGPolygon3D.new()
	c.polygon = pts
	c.mode = CSGPolygon3D.MODE_DEPTH
	c.depth = depth
	c.material = m
	c.position = pos + Vector3(0, 0, depth * 0.5)
	parent.add_child(c)
	return c


static func logo() -> Node3D:
	# an upright gold hexagonal badge: the airliner climbs across two runways
	var n := Node3D.new()
	var badge := Node3D.new()
	badge.rotation_degrees = Vector3(90, 0, 0)
	n.add_child(badge)
	part(badge, cyl(1.3, 0.34, 1.3, 6), mat(GOLD, 0.95, 0.16), Vector3.ZERO)
	part(badge, cyl(1.12, 0.37, 1.12, 6), mat(Color("0b101c"), 0.4, 0.3), Vector3.ZERO)
	part(badge, cyl(1.0, 0.39, 1.0, 6), mat(Color("1a2540"), 0.55, 0.22), Vector3.ZERO)
	var face := Node3D.new()
	face.position = Vector3(0, 0, 0.2)
	n.add_child(face)
	var ang := 32.0
	var run := Node3D.new()
	run.rotation_degrees = Vector3(0, 0, ang)
	face.add_child(run)
	for sgn in [-1, 1]:
		part(run, box(Vector3(1.7, 0.2, 0.05)), mat(Color("3a4252"), 0.2, 0.6), Vector3(0, sgn * 0.62, 0))
		for i in 5:
			part(run, box(Vector3(0.16, 0.035, 0.06)), mat(Color("f1f4fa"), 0.1, 0.5), Vector3(-0.66 + i * 0.33, sgn * 0.62, 0.0))
	var pp := UIKit.plane_poly(0.95)
	var pts := PackedVector2Array()
	for p in pp:
		pts.append(p * 1.7)
	var jet := Node3D.new()
	jet.rotation_degrees = Vector3(0, 0, ang)
	jet.position = Vector3(0, 0, 0.1)
	face.add_child(jet)
	extrude(jet, pts, 0.14, mat(Color("f2f5fb"), 0.55, 0.2), Vector3(0, 0, -0.07))
	return n
