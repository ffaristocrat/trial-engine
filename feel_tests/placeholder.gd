extends RefCounted
## Stand-in shapes, characters and sounds, all made in code.

const FIGURE_HEIGHT := 1.7


static func box(parent: Node, size: Vector3, at: Vector3, color: Color, solid := false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = matte(color)
	node.position = at
	parent.add_child(node)
	if solid:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		(shape.shape as BoxShape3D).size = size
		body.add_child(shape)
		node.add_child(body)
	return node


static func matte(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	return material


## A one-metre checkerboard, so that speed can be judged by eye.
static func checker(a: Color, b: Color) -> StandardMaterial3D:
	var image := Image.create(2, 2, false, Image.FORMAT_RGB8)
	image.fill(a)
	image.set_pixel(0, 0, b)
	image.set_pixel(1, 1, b)
	var material := matte(Color.WHITE)
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE * 0.5
	return material


## A flat cut-out person, standing on its own origin.
static func figure(color: Color) -> Sprite3D:
	const W := 128
	const H := 272
	var image := Image.create(W, H, false, Image.FORMAT_RGBA8)
	var line := color.darkened(0.6)
	var skin := color.lerp(Color(1.0, 0.9, 0.8), 0.75)
	for y in H:
		for x in W:
			var p := Vector2(x + 0.5, y + 0.5)
			var head := p.distance_to(Vector2(64, 44)) - 38.0
			# Shoulders narrow to the feet.
			var half := lerpf(44.0, 26.0, clampf((y - 90.0) / 180.0, 0.0, 1.0))
			var corner := Vector2(absf(p.x - 64.0) - half + 18.0, 100.0 - p.y)
			var body := corner.x - 18.0
			if corner.y > 0.0:
				body = Vector2(maxf(corner.x, 0.0), corner.y).length() - 18.0
			if head < 0.0:
				var eyes := minf(p.distance_to(Vector2(50, 46)), p.distance_to(Vector2(78, 46)))
				var hair := p.y < 28.0
				image.set_pixel(x, y, line if head > -4.0 or eyes < 4.5 or hair else skin)
			elif body < 0.0:
				image.set_pixel(x, y, line if body > -4.0 else color)
	image.generate_mipmaps()
	var sprite := Sprite3D.new()
	sprite.texture = ImageTexture.create_from_image(image)
	sprite.pixel_size = FIGURE_HEIGHT / H
	sprite.offset = Vector2(0, H / 2.0)
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return sprite


static func light(parent: Node, at: Vector3, color: Color, energy: float, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = color
	lamp.light_energy = energy
	lamp.omni_range = reach
	parent.add_child(lamp)


static func surroundings(parent: Node, background: Color, ambient: float) -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = background
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.85, 0.88, 1.0)
	environment.ambient_light_energy = ambient
	var node := WorldEnvironment.new()
	node.environment = environment
	parent.add_child(node)


## A short sound that slides from one pitch to another. `noise` mixes in hiss, 0 to 1.
static func sound(parent: Node, from_hz: float, to_hz: float, seconds: float, noise := 0.0) -> AudioStreamPlayer:
	const RATE := 22050
	var count := int(RATE * seconds)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	for i in count:
		var t := float(i) / count
		phase += TAU * lerpf(from_hz, to_hz, t) / RATE
		var sample := lerpf(signf(sin(phase)) * 0.4 + sin(phase) * 0.6, randf_range(-1.0, 1.0), noise)
		data.encode_s16(i * 2, int(sample * pow(1.0 - t, 2.0) * 9000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = -6.0
	parent.add_child(player)
	return player
