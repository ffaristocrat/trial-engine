extends Node3D
## Rear-engine coupe. Each body section describes the width and height at successive axles.
const Look := preload("../../ui/look.gd")
const GLASS := Color("162041")
const STEEL := Color("b2d8f4")
const RUBBER := Color("0a0c19")

func shell(sections: Array, paint: Color) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var previous: Array = []
	for s in sections:
		var z: float = s[0]
		var w: float = s[1]
		var low: float = s[2]
		var high: float = s[3]
		var ring := [Vector3(-w*0.93,low,z),Vector3(-w,low+0.08,z),Vector3(-w,high-0.09,z),
			Vector3(-w*0.85,high,z),Vector3(w*0.85,high,z),Vector3(w,high-0.09,z),
			Vector3(w,low+0.08,z),Vector3(w*0.93,low,z)]
		if previous.is_empty():
			for i in range(1,7):
				for j in [0,i+1,i]:
					surface.add_vertex(ring[j])
		else:
			for i in 8:
				var j := (i+1)%8
				for v in [previous[i],previous[j],ring[j],previous[i],ring[j],ring[i]]:
					surface.add_vertex(v)
		previous = ring
	for i in range(1,7):
		for j in [0,i,i+1]:
			surface.add_vertex(previous[j])
	surface.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = paint
	mat.metallic = 0.18
	mat.roughness = 0.32
	surface.set_material(mat)
	var body := MeshInstance3D.new()
	body.mesh = surface.commit()
	add_child(body)


func build(game: Control) -> void:
	var paint := Look.accent
	shell([[-1.68,0.78,0.2,0.49],[-1.12,0.9,0.18,0.66],[0,0.84,0.18,0.7],
		[1.05,0.93,0.18,0.76],[1.57,0.87,0.21,0.69]],paint)
	shell([[-0.94,0.72,0.59,0.78],[-0.32,0.66,0.66,1.15],[0.26,0.66,0.66,1.15],[1.03,0.76,0.57,0.76]],GLASS)
	add_child(game._box(Vector3(1.26,0.055,0.67),Vector3(0,1.15,-0.03),paint))
	for i in 5:
		add_child(game._box(Vector3(1.23+i*0.04,0.03,0.068),Vector3(0,1.12-i*0.07,0.38+i*0.14),RUBBER))
	add_child(game._box(Vector3(1.69,0.24,0.055),Vector3(0,0.505,1.58),RUBBER))
	add_child(game._box(Vector3(1.78,0.065,0.09),Vector3(0,0.34,1.59),STEEL))
	add_child(game._box(Vector3(1.85,0.05,0.19),Vector3(0,0.808,1.49),paint))
	add_child(game._lit(Vector3(0.33,0.115,0.022),Vector3(0,0.5,1.62),STEEL))
	var plate := Label3D.new()
	plate.text = "V • 08"
	plate.pixel_size = 0.002
	plate.font_size = 39
	plate.outline_size = 0
	plate.modulate = RUBBER
	plate.position = Vector3(0,0.5,1.64)
	add_child(plate)
	for side in [-1,1]:
		var post: MeshInstance3D = game._box(Vector3(0.092,0.08,0.88),Vector3(side*0.67,0.95,0.64),paint)
		post.rotation.x = 0.47
		add_child(post)
		add_child(game._box(Vector3(0.19,0.11,0.14),Vector3(side*0.91,0.83,-0.41),paint))
		add_child(game._box(Vector3(0.075,0.11,0.11),Vector3(side*0.62,0.75,1.48),RUBBER))
		for i in 3:
			var x: float = side*(0.33+i*0.18)
			add_child(game._lit(Vector3(0.148,0.155,0.03),Vector3(x,0.508,1.62),Color("ff164c")))
			add_child(game._lit(Vector3(0.13,0.04,0.03),Vector3(x,0.53,1.64),Color("ffb0a0")))
		for z in [-1.06,1.05]:
			for hub in [false,true]:
				var wheel := MeshInstance3D.new()
				var cylinder := CylinderMesh.new()
				cylinder.top_radius = 0.19 if hub else 0.31
				cylinder.bottom_radius = cylinder.top_radius
				cylinder.height = 0.27 if hub else 0.26
				var mat := StandardMaterial3D.new()
				mat.albedo_color = STEEL if hub else RUBBER
				cylinder.material = mat
				wheel.mesh = cylinder
				wheel.rotation.z = PI/2
				wheel.position = Vector3(side*0.78,0.31,z)
				add_child(wheel)
		add_child(game._lit(Vector3(0.18,0.054,0.06),Vector3(side*0.57,0.235,1.59),Look.focus))
