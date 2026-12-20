extends RefCounted
## Scenery is recycled with the road. The meshes are built once per drive.
const Look := preload("../../ui/look.gd")
const STRIP := 3
const PALETTES := [
	["22eaff","fc34c6","190c48","030924","84f5ff","080e2f"],
	["ffbf38","ff602b","ffcf66","5324b8","fff99c","e47732"],
	["25ffde","ff4298","ffa478","641598","fff493","9c236f"],
	["ff42bd","ffc647","fe308f","200433","ffb3ea","43072a"]
]

static func cylinder(at: Vector3, height: float, top: float, bottom: float, tint: Color) -> MeshInstance3D:
	var result := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.radial_segments = 9
	mesh.height = height
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mesh.material = mat
	result.mesh = mesh
	result.position = at
	return result


static func desert(game: Control, i: int, side: float) -> Node3D:
	var group := Node3D.new()
	var h := 2.8 + fposmod(i*3.73+side,6.2)
	var x := side*(14+fposmod(i*7,13))
	if i%3 == 0:
		group.add_child(cylinder(Vector3(x,h*.31,0),h*.62,2.8,5.7,Color("b53943")))
		group.add_child(cylinder(Vector3(x,h*.8,0),h*.4,2.2,2.8,Color("e65733")))
		group.add_child(cylinder(Vector3(x,h,0),.14,2.3,2.3,Color("ffae49")))
		group.add_child(cylinder(Vector3(x+side*4,h*.31,0),h*.62,1.2,3.2,Color("982f51")))
	if i%2 == 0:
		var dark := Color("411c41")
		var trunk := cylinder(Vector3(side*(6.6+i%4),h*.16,0),h*.32,.13,.18,dark)
		for direction in [-1,1]:
			var arm: MeshInstance3D = game._box(Vector3(.55,.18,.18),Vector3(direction*.25,direction*.18,0),dark)
			arm.add_child(cylinder(Vector3(direction*.2,.31,0),.73,.09,.11,dark))
			trunk.add_child(arm)
		group.add_child(trunk)
	else:
		group.add_child(cylinder(Vector3(side*7,.21,0),.45,.37,.81,Color("9d3b3f")))
	return group


static func palm(i: int, side: float) -> Node3D:
	var h := 4.2+fposmod(i*3.17+side,3.6)
	var tree := cylinder(Vector3(side*(6.6+i%3),h*.5,0),h,.095,.24,Color("321444"))
	tree.rotation.z = side*.085
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in 14:
		var axis := Vector3.RIGHT.rotated(Vector3.UP,j*2.4)
		var tangent := axis.cross(Vector3.UP)
		var reach := 1.7+j%4*.42
		for k in 10:
			var u := k*.1
			var v := u+.1
			var lift := 2.4+j%3*.83
			var start := axis*reach*u+Vector3.UP*(lift*u-4.1*u*u)
			var end := axis*reach*v+Vector3.UP*(lift*v-4.1*v*v)
			for signum in [-1,1]:
				var tip: Vector3 = end + tangent*signum*.46*sin(PI*v)+axis*.17-Vector3.UP*.22
				for point in [start,tip,end,start,tip,tip-axis*.19]:
					leaves.add_vertex(point)
	var mat := StandardMaterial3D.new()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("170f36")
	leaves.set_material(mat)
	var crown := MeshInstance3D.new()
	crown.mesh = leaves.commit()
	crown.position.y = h*.5
	tree.add_child(crown)
	return tree


# Cross sections of a wedge coupe, from the front splitter to the rear bumper.
# Each quad has its own UV square so the shader draws no triangle diagonals.
static func traffic(tint: Color) -> Node3D:
	var hull := SurfaceTool.new()
	hull.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prev := PackedVector3Array()
	for section in [Vector3(-1.65,.33,.71),Vector3(-.86,.46,.82),Vector3(-.21,.85,.81),
			Vector3(.44,.87,.81),Vector3(1.17,.57,.84),Vector3(1.62,.53,.8)]:
		var z: float = section.x
		var h: float = section.y
		var w: float = section.z
		var roof := w - .08 - maxf(h-.5,0)*.42
		var ring := PackedVector3Array([
			Vector3(-w+.08,.11,z),Vector3(-w,.38,z),Vector3(-roof,h,z),
			Vector3(roof,h,z),Vector3(w,.38,z),Vector3(w-.08,.11,z)])
		if not prev.is_empty():
			for i in 6:
				_panel(hull,[prev[i-1],prev[i],ring[i],ring[i-1]])
		prev = ring
	_panel(hull,[prev[0],prev[1],prev[4],prev[5]])
	_panel(hull,[prev[1],prev[2],prev[3],prev[4]])
	var mat := ShaderMaterial.new()
	mat.shader = preload("wire.gdshader")
	mat.set_shader_parameter("neon",tint)
	hull.set_material(mat)
	var body := MeshInstance3D.new()
	body.mesh = hull.commit()
	return body


static func _panel(surface: SurfaceTool, points: Array) -> void:
	var uv := [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]
	for i in [0,1,2,0,2,3]:
		surface.set_uv(uv[i])
		surface.add_vertex(points[i])


static func gantry(game: Control, text: String, tint: Color) -> Node3D:
	var frame := Node3D.new()
	var ink := Look.back
	frame.add_child(game._lit(Vector3(9.4,1.65,.14),Vector3(0,4.7,0),ink))
	for side in [-1,1]:
		frame.add_child(game._lit(Vector3(.11,5.55,.15),Vector3(side*4.62,2.77,0),tint))
		frame.add_child(game._lit(Vector3(9.26,.055,.04),Vector3(0,4.7+side*.76,.09),tint))
		for j in 3:
			for arm in [-1,1]:
				var slash: Node3D = game._lit(Vector3(.13,.54,.05),Vector3(side*(3.4+j*.4),4.7+arm*.19,.1),tint)
				slash.rotation.z = -side*arm*.76
				frame.add_child(slash)
	var label := Label3D.new()
	label.text = text
	label.font = Look.title_font if Look.title_font else ThemeDB.fallback_font
	label.font_size = 96
	label.pixel_size = minf(.011,6.1/maxf(1,label.font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,96).x))
	label.outline_size = 0
	label.position = Vector3(0,4.7,.12)
	frame.add_child(label)
	return frame


static func strip(game: Control, i: int, side: float) -> Node3D:
	var block := Node3D.new()
	# Neon in the house inks: despair pink, verdict yellow and noise magenta.
	var pink := Look.health
	var gold := Look.accent
	var trim: Color = [pink,gold,Look.noise][i%3]
	var h := 6.5 + fposmod(i*4.7+side,9.0)
	var facade := ShaderMaterial.new()
	facade.shader = preload("strip.gdshader")
	facade.set_shader_parameter("trim",trim)
	var tower: MeshInstance3D = game._box(Vector3(6,h,5.85),Vector3(side*11,h*.5,0),pink)
	tower.mesh.material = facade
	block.add_child(tower)
	for k in 3:
		block.add_child(game._lit(Vector3(6.1-k,.14,6.0-k),Vector3(side*11,h+k*.38,0),trim))
	# Rounded theatre canopies alternate with freestanding neon pylons.
	if i%2 == 0:
		for k in 4:
			var ring := cylinder(Vector3(side*8,2.2+k*.19,0),.15,2.85,2.85,pink if k%2 == 0 else gold)
			ring.mesh.material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			block.add_child(ring)
	else:
		for k in 3:
			block.add_child(game._lit(Vector3(.15,4+k*.85,.16),Vector3(side*(5.5+k*.36),2+k*.425,0),trim if k == 1 else pink))
	if i%3 == 0:
		var sign: MeshInstance3D = game._box(Vector3(5.4,2.1,.24),Vector3(side*7.6,4.55,0),pink)
		sign.rotation.y = -side*.42
		sign.rotation.z = side*.09
		sign.mesh.material = facade.duplicate()
		sign.mesh.material.set_shader_parameter("marquee",true)
		var title := Label3D.new()
		title.text = ["777","HOTEL","ROYAL","LUCKY","ACES","CLUB"][floori(i/3.0)]
		title.font = Look.title_font if Look.title_font else ThemeDB.fallback_font
		title.font_size = 96
		title.pixel_size = .013
		title.outline_size = 14
		title.position.z = .14
		sign.add_child(title)
		block.add_child(sign)
		for k in 4:
			var ray: MeshInstance3D = game._lit(Vector3(.105,1.85,.1),Vector3(side*6.6,6.52,0),gold if k%2 == 0 else pink)
			ray.rotation.z = k*PI/4
			block.add_child(ray)
	return block
