extends Node3D
## A shared three-way junction drives the masks, chain anchors and pointer picking.
const Portraits := preload("../../stage/portraits.gd")
const Options := preload("../../ui/options.gd")
const Courtroom := preload("../../trial/courtroom.gd")
const CENTERS := [Vector2(0.284, 0.517), Vector2(0.585, 0.239), Vector2(0.595, 0.692)]
# x/y are screen coordinates, z is the scale relative to the neutral shot.
const UPPER := [Vector3(0.15, 0.68, 0.57), Vector3(0.465, 0.348, 1.42), Vector3(0.56, 0.821, 0.73)]
const LOWER := [Vector3(0.15, 0.32, 0.57), Vector3(0.56, 0.164, 0.73), Vector3(0.465, 0.627, 1.42)]
const BADGES := [Vector2(0.055, 0.365), Vector2(0.535, 0.072), Vector2(0.535, 0.535)]

var _panels: Array[ShaderMaterial] = []
var _portraits: Portraits
var _ctx: SegmentContext
var _hud: Control
var _names := {}
var _cast := {}
var _faces := {}
var _flinch := Vector3.ZERO
var chains := preload("chains.gd").new()
var _shouts := {}
var _attention := Vector3.ZERO
var _impact := Vector3.ZERO
var _pressure := Vector2.ZERO
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _cut := 0.0
var _view := Vector2.ONE
var _rest := {}
var joint := Vector2.ZERO
var edges := Vector3.ZERO
var _age := 0.0


func setup(ctx: SegmentContext, hud: Control) -> void:
	_ctx = ctx
	_hud = hud
	hud.get_parent().add_child(chains)
	hud.get_parent().move_child(chains, hud.get_index())
	chains.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_portraits = Portraits.new(ctx.content)
	for lane in range(1, 4):
		var panel := MeshInstance3D.new()
		var quad := QuadMesh.new()
		var mat := ShaderMaterial.new()
		mat.shader = preload("crossfire.gdshader")
		mat.set_shader_parameter("lane", lane)
		quad.material = mat
		panel.mesh = quad
		panel.position.z = -6
		add_child(panel)
		_panels.append(mat)


# Keep the set resident across rounds so an impact never has to load a texture.
func prepare(who: String) -> void:
	if who == "" or _cast.has(who):
		return
	var home: String = _ctx.content.find("character", who, _ctx.content.root + "/game.toml")
	var slots: Dictionary = _ctx.content.data(home).get("crossfire", {})
	var textures := {}
	for slot: String in slots:
		var path: String = _ctx.content.asset(slots[slot], home)
		if path != "":
			var picture := load(path) as Texture2D
			if picture:
				textures[slot] = picture
	_cast[who] = textures


func expression(lane: int, slot: String) -> void:
	var face: Dictionary = _faces[lane]
	var art: Texture2D = face.poses.get(slot, face.base)
	var mat := _panels[lane - 1]
	mat.set_shader_parameter("face", art)
	mat.set_shader_parameter("aspect", float(art.get_width()) / art.get_height())


func begin() -> void:
	_faces.clear()
	_flinch = Vector3.ZERO
	_names.clear()
	_rest.clear()
	chains.reset()
	_shouts.clear()
	_attention = Vector3.ZERO
	_impact = Vector3.ZERO
	_age = 0
	_hud.badges.clear()
	for mat in _panels:
		mat.set_shader_parameter("silenced", false)
		mat.set_shader_parameter("live", false)
		mat.set_shader_parameter("shouting", false)


func show_lane(lane: int, who: String, pose: String, portrait: String, loud: bool, explicit_pose := false) -> void:
	var mat := _panels[lane - 1]
	var status: String = _ctx.state().data.status.get(who, "")
	var art := _portraits.picture(who, pose, status)
	if portrait != "":
		var bust := _portraits.picture(who, portrait, status)
		if bust != _portraits.picture(who, "default", status):
			art = bust
	_names[lane] = _ctx.content.get_named("character", who).get("name", who)
	var poses: Dictionary = _cast.get(who, {})
	if not explicit_pose:
		art = poses.get("shouting" if loud else "speaking", art)
	_faces[lane] = { poses = poses, base = art }
	expression(lane, "base")
	mat.set_shader_parameter("live", true)
	mat.set_shader_parameter("shouting", loud)
	if loud:
		_shouts[lane] = true
	chains.locked.clear()
	if not _shouts.is_empty():
		for other: int in _names:
			if not _shouts.has(other):
				chains.locked.append(other)
				expression(other, "blocked")
	_reframe()


func _reframe() -> void:
	_from = _pressure
	_cut = 0
	_to = Vector2(float(_shouts.has(2)), float(_shouts.has(3)))
	if _to == Vector2.ONE:
		_to *= 0.5
	_stage_frame(0)


func _stage_frame(delta: float) -> void:
	if _cut >= 1.0 and _pressure == _to:
		return
	_cut = minf(1.0, _cut + delta / 0.36)
	_pressure = _to if Options.now.calm or _cut == 1.0 else _from.lerp(_to, smoothstep(0.0, 1.0, _cut))
	# The three edges end on the left, left and right of the viewport.
	var push := _pressure.x + _pressure.y
	var tilt := _pressure.x - _pressure.y
	joint = Vector2(0.581 - 0.218 * push, 0.466 + 0.034 * push + 0.18 * tilt)
	edges = Vector3(0.06 + 0.14 * push + 0.18 * tilt, 0.96 - 0.16 * push + 0.18 * tilt, 0.383 + 0.117 * push + 0.12 * tilt)
	chains.frame(joint, edges)
	for mat in _panels:
		mat.set_shader_parameter("joint", joint)
		mat.set_shader_parameter("edges", edges)
		mat.set_shader_parameter("pressure", _pressure)


func lane_at(point: Vector2) -> int:
	if point.x < joint.x:
		var u := point.x / joint.x
		if point.y < lerpf(edges.x, joint.y, u):
			return 2
		return 1 if point.y < lerpf(edges.y, joint.y, u) else 3
	return 2 if point.y < lerpf(joint.y, edges.z, (point.x - joint.x) / (1.0 - joint.x)) else 3


func _position(text: Node3D, i: int) -> void:
	var neutral := Vector3(CENTERS[i].x, CENTERS[i].y, 1)
	var pose: Vector3 = neutral + (UPPER[i] - neutral) * _pressure.x + (LOWER[i] - neutral) * _pressure.y
	text.home.origin = Vector3((pose.x - 0.5) * _view.x, (0.5 - pose.y) * _view.y, -Courtroom.TEXT_DISTANCE)
	text.home.basis = _rest[i].scaled(Vector3.ONE * pose.z)


func impact(lane: int, final := false) -> void:
	_flinch[lane - 1] = 0.0 if final else 0.36
	expression(lane, "stunned" if final else "flinch")
	if not Options.now.calm:
		_impact[lane - 1] = 1.0


func silence(lane: int) -> void:
	_names.erase(lane)
	_shouts.erase(lane)
	if _shouts.is_empty():
		for other in chains.locked:
			expression(other, "base")
		chains.release()
	_reframe()
	impact(lane, true)
	_panels[lane - 1].set_shader_parameter("silenced", true)
	_panels[lane - 1].set_shader_parameter("live", false)
	_panels[lane - 1].set_shader_parameter("shouting", false)


func place(text: Node3D, lane: int, loud: bool, area: Vector2, motion: Variant) -> void:
	var height := 2.0 * Courtroom.TEXT_DISTANCE * tan(deg_to_rad(Courtroom.FOV * 0.5))
	var width := height * area.x / maxf(area.y, 1)
	_view = Vector2(width, height)
	var center: Vector2 = CENTERS[lane - 1]
	text.home.origin = Vector3((center.x - 0.5) * width, (0.5 - center.y) * height, -Courtroom.TEXT_DISTANCE)
	text.wrap_width = 630 if lane == 1 else 805
	text.max_width = width * (0.296 if lane == 1 else 0.35)
	text.max_height = height * (0.26 if lane == 1 else 0.16)
	if loud:
		text.wrap_width = 490
		text.max_width = width * 0.32
		text.max_height = height * 0.215
	if motion == null:
		text.motion.merge({ enter = "fade" if Options.now.calm else "spring" if loud else "zoom",
				travel = "drift", drift = 0.0 if Options.now.calm else 0.014,
				angle = 0.0 if Options.now.calm else (7 if loud else [-4, -3, 4][lane - 1]) }, true)


func stage(delta: float, flying: Array) -> void:
	_stage_frame(delta)
	for s in flying:
		if not s.text.broken:
			var i: int = s.lane - 1
			if not _rest.has(i):
				_rest[i] = s.text.home.basis
			_position(s.text, i)


func advance(delta: float, point: Vector2, flying: Array, sounds: Node, slow: bool) -> void:
	_age += delta
	var hover := lane_at(point)
	if not _shouts.is_empty() and not _shouts.has(hover):
		hover = _shouts.keys()[0]
	_hud.witness = _names.get(hover, "")
	_hud.handoff = 0.0
	if not Options.now.calm:
		for line in flying:
			if not line.text.broken:
				_hud.handoff = clampf((line.text.lifetime - line.text.age) / 1.2, 0.0, 1.0)
				break
	_hud.badges.clear()
	for i in 3:
		var mat := _panels[i]
		mat.set_shader_parameter("age", 1.0 if Options.now.calm else _age)
		if _flinch[i] > 0.0:
			_flinch[i] = maxf(0.0, _flinch[i] - delta)
			if _flinch[i] == 0.0:
				expression(i + 1, "base")
		_impact[i] = maxf(0.0, _impact[i] - delta * 4.5)
		mat.set_shader_parameter("impact", _impact[i])
		var selected: bool = hover == i + 1 and _names.has(i + 1)
		_attention[i] = move_toward(_attention[i], 1.0 if selected else 0.0, delta * 4.0)
		mat.set_shader_parameter("attention", 0.0 if Options.now.calm else smoothstep(0.0, 1.0, _attention[i]))
		mat.set_shader_parameter("selected", selected)
		mat.set_shader_parameter("focus", slow)
	for s in flying:
		if s.text.broken:
			continue
		var gain := -12.0 if slow else -7.0
		if hover == s.lane or s.loud:
			gain = -1.5
		sounds.mix_lane(s.channel, gain, delta)
		if s.loud:
			_hud.badges.append({ at = BADGES[s.lane - 1].lerp(Vector2(0.405, 0.12 if s.lane == 2 else 0.425), _pressure[s.lane - 2]), hits = s.hits })
	_hud.queue_redraw()
