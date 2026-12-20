extends Node3D
## One continuous vaulted gallery. All static trim shares one vertex-coloured mesh.
const INK := Color("0c1021")
const BRASS := Color("c38944")
const LIGHT := Color("ffdf91")
const BAY := 5.0
const STOP := 6.4
const TINT := [Color("44d5ef"),Color("ec68a8"),Color("ffac54")]

var camera := Camera3D.new()
var distance := 0.0
var _mesh := SurfaceTool.new()


func build(panels: Array[Texture2D]) -> void:
	var count := maxi(1,panels.size())
	var bays := 3 * (count-1) + 2
	var end := -BAY*bays
	distance = -end-STOP
	_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in bays:
		var zone := mini(i/3,count-1)
		var z := -i*BAY
		var tint: Color = TINT[zone%3]
		_bay(z,tint,panels[zone])
	_arch(end,TINT[(count-1)%3])
	_clock(end)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesh.set_material(material)
	_mesh.index()
	var shell := MeshInstance3D.new()
	shell.mesh = _mesh.commit()
	add_child(shell)
	_mesh.clear()
	camera.fov = 61
	add_child(camera)
	camera.make_current()
	travel(0)


func travel(progress: float) -> void:
	camera.position = Vector3(0,3.2,-distance*clampf(progress,0,1))


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_mesh.set_color(color)
	for point: Vector3 in [a,b,c,a,c,d]:
		_mesh.add_vertex(point)


func _box(center: Vector3, extent: Vector3, color: Color) -> void:
	var x := Vector3.RIGHT*extent.x/2
	var y := Vector3.UP*extent.y/2
	var z := Vector3.BACK*extent.z/2
	for sign_x: int in [-1,1]:
		var p := center+x*sign_x
		_quad(p-y-z,p+y-z,p+y+z,p-y+z,color.darkened(0.25))
		p = center+y*sign_x
		_quad(p-x-z,p+x-z,p+x+z,p-x+z,color.lightened(0.055))
		p = center+z*sign_x
		_quad(p-x-y,p+x-y,p+x+y,p-x+y,color)


func _bay(z: float, tint: Color, art: Texture2D) -> void:
	var mid := z-BAY/2
	_box(Vector3(0,7.55,mid),Vector3(10,0.1,BAY),INK)
	# Inlaid runner and alternating polished tiles.
	for row in 4:
		var at := z-(row+0.5)*BAY/4
		for col in 8:
			var tile := Color("272539") if (row+col)%2 else Color("434056")
			_box(Vector3((col-3.5)*1.25,-0.06,at),Vector3(1.25,0.1,1.25),tile)
	_box(Vector3(0,0,mid),Vector3(3.5,0.02,BAY),INK.lerp(tint,0.16))
	for side: int in [-1,1]:
		for x: float in [1.53,1.68,4.1]:
			_box(Vector3(x*side,0.022,mid),Vector3(0.046,0.02,BAY),BRASS)
		_box(Vector3(5.06*side,3.7,mid),Vector3(0.12,7.6,BAY),INK.lerp(tint,0.12))
		for y: float in [0.25,1.0,5.25,6.7]:
			_box(Vector3(4.92*side,y,mid),Vector3(0.18,0.085,BAY),BRASS)
		_box(Vector3(4.93*side,3.2,mid),Vector3(0.16,3.82,4.18),INK)
		for offset: float in [-2,2]:
			_box(Vector3(4.8*side,3.2,mid+offset),Vector3(0.08,3.75,0.075),tint)
		if art:
			var panel := Sprite3D.new()
			panel.texture = art
			panel.pixel_size = 3.6 / art.get_height()
			panel.region_enabled = true
			panel.region_rect = Rect2((art.get_width()-art.get_height())*0.5,0,art.get_height(),art.get_height())
			panel.position = Vector3(4.82*side,3.2,mid)
			panel.rotation.y = -side*PI/2
			panel.modulate = Color(0.72,0.72,0.82)
			add_child(panel)
		else:
			for stripe in 5:
				_box(Vector3(4.8*side,3.2,mid+(stripe-2)*0.74),Vector3(0.05,3.5,0.56),tint.darkened(0.35))
	_arch(z,tint)
	# Suspended brass lamps.
	_box(Vector3(0,6.96,mid),Vector3(0.045,1.1,0.045),BRASS)
	_box(Vector3(0,6.25,mid),Vector3(0.78,0.32,0.78),LIGHT)
	for h: float in [6.06,6.44]:
		_box(Vector3(0,h,mid),Vector3(1,0.09,1),BRASS)


func _arch(z: float, tint: Color) -> void:
	for side: int in [-1,1]:
		var x := 4.54*side
		_box(Vector3(x,2.35,z),Vector3(0.9,4.7,0.54),INK)
		_box(Vector3(x,2.35,z),Vector3(0.12,4.7,0.56),tint)
		for y: float in [0.18,0.49,4.18,4.52]:
			_box(Vector3(x,y,z),Vector3(1.15,0.14,0.86),BRASS)
	for i in 32:
		var a := Vector3(cos(i*PI/32),sin(i*PI/32)*0.65,0)
		var b := Vector3(cos((i+1)*PI/32),sin((i+1)*PI/32)*0.65,0)
		var p := Vector3(0,4.5,z)
		_quad(p+a*4,p+b*4,Vector3(b.x*5,7.5,z),Vector3(a.x*5,7.5,z),INK)
		p.z += 0.02
		_quad(p+a*4,p+b*4,p+b*4.13,p+a*4.13,BRASS)
		_quad(p+a*4.28,p+b*4.28,p+b*4.34,p+a*4.34,tint)


func _clock(z: float) -> void:
	_box(Vector3(0,3.75,z-0.3),Vector3(10,7.5,0.2),INK)
	var center := Vector3(0,3.4,z+0.04)
	for i in 120:
		var a := Vector3(sin(i*TAU/120),cos(i*TAU/120),0)
		var b := Vector3(sin((i+1)*TAU/120),cos((i+1)*TAU/120),0)
		_quad(center,center+a*2.95,center+b*2.95,center,Color("ffca77"))
		_quad(center+a*2.95,center+a*3.18,center+b*3.18,center+b*2.95,BRASS)
		if i%2 == 0:
			var inner := 2.29 if i%10 == 0 else 2.69
			var o := center+Vector3.BACK*0.035
			_quad(o+a*inner,o+b*inner,o+b*2.88,o+a*2.88,INK)
	_box(center+Vector3(0,1.07,0.1),Vector3(0.095,2.26,0.08),INK)
	_box(center+Vector3(-0.8,0,0.11),Vector3(1.8,0.15,0.08),INK)
	_box(center+Vector3(0,0,0.2),Vector3(0.3,0.3,0.1),BRASS)
