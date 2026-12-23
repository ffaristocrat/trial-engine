extends "../../trial/trial_segment.gd"
## A drive through the player's own thoughts. Cubes on the road fill in a question. Once it can be
## read, the road splits into gates, one for each answer.

const Roadside := preload("roadside.gd")
const WIDTH := 3.4  # metres the car can go to each side
const LIFT_TIME := .78
# Each digit is a lane, left to right. Mirror the sequence on replay.
const ROUTES := [
	"000212101222010212110",
	"222001220010201210020",
	"000202112010222020101"
]
var _pattern := ""
var _mirror := false
var _gaps: Array[float] = []
var _drag := 0.0
var _scraping := false
var lift_time := 0.0
const WAVES := Vector2(.019,.033)
var _phase := Vector2.ZERO
var _amplitude := Vector2.ZERO
const FAR := 90.0
const GATE_SECONDS := 5.36  # reading time at normal speed
const CAR := Vector2(0.85, 1.4)  # half its size, across and along
const MOUSE_STEER := 0.009
const STEER := 7.5  # metres per second
const SAFE_AFTER := 1.2  # seconds without another crash
const LANES := [-2.4, 0.0, 2.4]

var stage := 0
var biome := 0
var _from_biome := 0
var _crossing := 1.0
var signs: Array[Node3D] = []
const SIGN_SECONDS := 3.2
const CROSSING_TIME := 1.95
var checkpoints: Array = []
var history: Array[Dictionary] = []
var summary := false
var outcome := ""
var palette: Array
var _sets := [Node3D.new(), Node3D.new(), Node3D.new(), Node3D.new()]
var _sky := Environment.new()
var _fx := ShaderMaterial.new()
var _blur := 0.0
var _row := 0
var across := 0.0  # where the car is
var collected := 0
## Things on the road: { node, kind, at, x, half }. `kind` is "cube", "traffic" or "gate".
var things: Array[Dictionary] = []
var gates_open := false

var relative_steering := false
var _boost := 0.0
var _camera_x := 0.0
var _lean := 0.0
var _goal := 0.0
var _driven := 0.0
var _next_row := 0.0
var _safe := 0.0
var _world := Node3D.new()
var _car := preload("coupe.gd").new()
var dash := preload("dashboard.gd").new()
var road := ShaderMaterial.new()
var sunset := ShaderMaterial.new()
var speed := 0.0
var cruise := 0.0
var required_letters := 1
var routes: Array
var distance := 6.3
var _decision := 0.0
var _camera := Camera3D.new()
var _stripes: Array[Node3D] = []
var _order: Array = []  # places of the question's letters, in the order they are revealed
var _question := Look.label("", 30)



func wants_court() -> bool:
	return false


func start() -> void:
	_boost = clampf(ctx.setting("pickup_boost"),0,0.25)
	cruise = maxf(1,ctx.setting("road_speed"))
	required_letters = maxi(1,ctx.setting("letters"))
	_amplitude = Vector2(4.1,1.05) * clampf(ctx.setting("hills"),0,1.3) if not calm() else Vector2.ZERO
	distance = clampf(ctx.setting("camera_distance"),5.7,8.5)
	checkpoints = config.get("checkpoints", [])
	_build_world()
	if Look.graphics:
		var overlay := ColorRect.new()
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fx.shader = preload("rush.gdshader")
		_blur = clampf(ctx.setting("motion_blur"),0,2)
		_fx.set_shader_parameter("glow",clampf(ctx.setting("neon_glow"),0,2))
		overlay.material = _fx
		add_child(Look.fill(overlay))
		move_child(gauges,-1)
	_question.hide()
	add_child(_question)
	dash.setup(self)
	add_child(dash)
	_begin_leg()
	if ctx.setting("time_limit") > 0:
		time_left = ctx.setting("time_limit")
	relative_steering = ctx.setting("relative_steering")
	uses_mouse = true
	hold_mouse(true)
	tick(0.0)  # Stage the first view before the title suspends gameplay.


func _begin_leg() -> void:
	collected = 0
	gates_open = false
	_row = 0
	_notice_for = 0
	_decision = 0
	routes = options()
	var plain := question()
	_order = range(plain.length()).filter(func(i: int) -> bool: return plain[i] != " ")
	_order.shuffle()
	_show_question()
	# The last question is on the coast. Before it the road goes between the city and the desert.
	var destination := 2 if checkpoints and history.size() == checkpoints.size() else history.size() % 2
	_set_stage(destination)
	_plan_route()
	_next_row = _driven + _gaps[0]
	if history.size() > 0:
		for i in 4:
			var sign := Roadside.gantry(self,ctx.content.term("drive_next"),Color(Roadside.PALETTES[stage][0]))
			sign.visible = false
			sign.position.z = -cruise * (.74 + .73*i)
			_world.add_child(sign)
			signs.append(sign)
		_next_row += cruise * (CROSSING_TIME + SIGN_SECONDS)


func _set_stage(index: int) -> void:
	stage = index
	_enter_biome(index)


func _enter_biome(index: int) -> void:
	_from_biome = biome
	biome = index
	_crossing = 1.0 if biome == _from_biome else 0.0
	for i in _sets.size():
		_sets[i].visible = i == biome or i == _from_biome
	_blend_stage()


func _blend_stage() -> void:
	var mix_amount := smoothstep(.1,.92,_crossing)
	palette = []
	for i in Roadside.PALETTES[biome].size():
		var old := Color(Roadside.PALETTES[_from_biome][i])
		palette.append(old.lerp(Color(Roadside.PALETTES[biome][i]),mix_amount))
	_sky.background_color = palette[2]
	_sky.fog_light_color = palette[1].lerp(palette[3],.5)
	if Look.graphics:
		sunset.set_shader_parameter("sun",palette[4])
		sunset.set_shader_parameter("night",palette[3])
		sunset.set_shader_parameter("horizon",palette[2])
		sunset.set_shader_parameter("stage",biome)
		sunset.set_shader_parameter("previous",_from_biome)
		sunset.set_shader_parameter("blend",mix_amount)
		road.set_shader_parameter("rail",palette[0])
		road.set_shader_parameter("lamp",palette[1])
		road.set_shader_parameter("terrain",palette[5])


func question() -> String:
	if history.size() < checkpoints.size():
		return Markup.parse(checkpoints[history.size()].question).text
	return Markup.parse(config.drive).text


func hint() -> String:
	return "" if history.size() < checkpoints.size() else super.hint()


## The answers and decoys, in an order that does not give the answer away.
func options() -> Array:
	var out: Array = config.answers.keys() + config.get("decoys", [])
	if history.size() < checkpoints.size():
		var item: Dictionary = checkpoints[history.size()]
		out = [item.correct] + item.decoys
	out.sort_custom(func(a: String, b: String) -> bool: return hash(a) < hash(b))
	return out


func notice_height() -> float:
	return -size.y*.17


func calm() -> bool:
	return Options.now.calm or not Look.graphics or Look.response <= 0


func selected_lane() -> int:
	return clampi(floori((across/8.4+0.5)*routes.size()),0,routes.size()-1)


# The shader evaluates the same two waves on the subdivided road surface.
func _height(z: float) -> float:
	var angle := _phase - WAVES*z
	return _amplitude.dot(Vector2(sin(angle.x),sin(angle.y)))


func _pitch(z: float) -> float:
	return atan((_height(z-1.0)-_height(z+1.0))*.5)


func tick(delta: float) -> void:
	if summary:
		dash.scale = size/dash.size
		dash.queue_redraw()
		return
	if signs.is_empty():
		run_clock(delta)
	var push := Controls.stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y).x
	push += Input.get_axis("trial_left", "trial_right")
	_goal = clampf(_goal + clampf(push, -1.0, 1.0) * STEER * delta, -WIDTH, WIDTH)
	var before := across
	# Limit lateral travel on wide sweeps, then ease out close to the target.
	var target := lerpf(across, _goal, 1.0 - exp(-delta * 19.0))
	across = move_toward(across, target, 13.0 * delta)
	# A held rail caps speed until the driver steers away. Only the initial
	# contact triggers feedback, and a scrape never consumes trial health.
	var touching := absf(across) >= WIDTH - .055
	if touching and not _scraping:
		dash.impact = maxf(dash.impact,.55)
		speed = minf(speed,cruise*.68)
	_scraping = touching
	_drag = maxf(0,_drag-delta)
	var rush := dash.pulse * _boost if not gates_open else 0.0
	var pace := 1.0 + rush
	if _scraping:
		pace = .68
	if _drag > 0:
		pace = minf(pace,.48)
	speed = move_toward(speed, 0.0 if _over else cruise * pace, delta * cruise * 1.35)
	var previous := _driven
	_driven += speed * delta
	_phase = WAVES * _driven
	if _crossing < 1.0:
		_crossing = minf(1.0,_crossing + speed * delta / (cruise * CROSSING_TIME))
		_blend_stage()
		if _crossing >= 1.0:
			_sets[_from_biome].visible = false
	# Start the gantry run only once all Strip geometry has passed the camera.
	if _crossing >= 1.0 and not signs.is_empty():
		for sign in signs:
			sign.visible = true
			sign.position.z += speed * delta
			sign.position.y = _height(sign.position.z)
		if _driven >= _next_row - _gaps[0]:
			for sign in signs:
				sign.queue_free()
			signs.clear()
	_safe -= delta
	dash.scale = size/dash.size
	dash.pulse = maxf(0,dash.pulse-delta*2.2)
	dash.impact = maxf(0,dash.impact-delta*2.6)
	dash.queue_redraw()
	var steer := clampf((across-before)/maxf(delta,.001),-8,8)
	_lean = lerpf(_lean,steer,1.0-exp(-delta*17.0))
	_camera_x = across if calm() else lerpf(_camera_x,across,1.0-exp(-delta*12.0))
	_car.position = Vector3(across,_height(0),0)
	_car.rotation.x = _pitch(0)
	_car.rotation.y = -_lean*.022
	_car.rotation.z = 0 if calm() else _lean*.008
	_camera.position = Vector3(_camera_x*.69,2.32+_height(distance),distance)
	_camera.rotation.x = deg_to_rad(-6) + _pitch(0)*.78
	_camera.rotation.z = 0 if calm() else -_lean*.002+dash.impact*.02*sin(_driven)
	_camera.fov = 58 if calm() else 53+9*speed/cruise
	_decision = move_toward(_decision,1 if gates_open else 0,delta)
	if Look.graphics:
		_fx.set_shader_parameter("velocity",0.0 if calm() else _blur*speed/cruise)
		sunset.set_shader_parameter("decision",_decision)
		sunset.set_shader_parameter("sweep",0.0 if calm() else _driven*.016)
		road.set_shader_parameter("phase",_phase)
		road.set_shader_parameter("car_x",across)
		road.set_shader_parameter("distance_m",fmod(_driven,120))
		road.set_shader_parameter("impact",dash.impact)
		road.set_shader_parameter("pace",0.0 if calm() else speed/cruise)
		var lane := 8.4/routes.size()
		road.set_shader_parameter("exit_width",lane*.5 if gates_open else 0.0)
		road.set_shader_parameter("exit_x",(selected_lane()+.5)*lane-4.2)
	# Hold the seam at a fixed road coordinate as the scenery scrolls by.
	var span := maxf(FAR + 12.0, CROSSING_TIME * cruise)
	var boundary := 12.0 - (1.0 - _crossing) * span
	for stripe in _stripes:
		stripe.position.z = fposmod(stripe.get_meta("from") + _driven, FAR + 12.0) - FAR
		stripe.position.y = stripe.get_meta("base_y") + _height(stripe.position.z)
		if stripe.has_meta("biome"):
			stripe.visible = stripe.get_meta("biome") == (biome if stripe.position.z <= boundary else _from_biome)
	if not signs.is_empty():
		return
	if lift_time > 0:
		lift_time = maxf(0,lift_time-delta)
		if lift_time == 0:
			dash.bolts.clear()
		return
	for thing: Dictionary in things.duplicate():
		if not is_instance_valid(thing.node) or thing.node.is_queued_for_deletion():
			continue
		# Traffic advances at 44% of our speed. The row coordinate is the
		# overtaking point, so the other lane stays clear even after a boost.
		var remaining: float = thing.at - _driven - CAR.y
		if thing.kind == "traffic":
			thing.node.position.z = -2.9 - remaining*.56
			thing.node.rotation.x = _pitch(thing.node.position.z)
		else:
			thing.node.position.z = _driven - thing.at
		thing.node.position.y = _height(thing.node.position.z)
		if thing.kind == "cube":
			thing.node.scale = Vector3.ONE * (1.0 + .85*smoothstep(18,125,remaining))
			thing.node.position.y += 1.04 if calm() else 1.04+sin(_driven*.1+thing.at)*.13
			thing.node.rotation.y = .6 if calm() else _driven*.0325
			if stage == 2 and not calm():
				# Slide continuously, easing into the clear lane just before contact.
				var phase := asin(clampf(thing.x/2.4,-1,1))
				thing.node.position.x = 2.4*sin(phase+maxf(0,remaining-12)*.02575)
		if thing.kind == "gate":
			var active: bool = thing.answer == routes[selected_lane()]
			for part in thing.node.get_children():
				if part is MeshInstance3D:
					part.mesh.material.albedo_color = Look.accent if active else Look.focus
			if not _over and thing.node.position.z >= -CAR.y and active:
				_meet(thing)
				break
			continue
		# Judge the lane once at the front bumper. Leaving a pickup must never
		# score a second collision against a neighbouring vehicle in the same row.
		var crossed: bool = previous + CAR.y < thing.at and _driven + CAR.y >= thing.at
		var lane_x := clampf(roundf(across/2.4)*2.4,-2.4,2.4)
		if crossed and is_equal_approx(thing.x,lane_x) and not _over:
			_meet(thing)
			if gates_open:
				return
		elif thing.node.position.z > 8.0:
			_remove(thing)
	if _over:
		return
	while signs.is_empty() and not gates_open and _driven + maxf(cruise*5.0, FAR) > _next_row:
		_lay_row()
	if gates_open and things.is_empty():
		_open_gates()


func _meet(thing: Dictionary) -> void:
	match thing.kind:
		"cube":
			dash.origin = _camera.unproject_position(thing.node.global_position+Vector3.UP*.9)/dash.scale
			dash.pulse = 1
			_remove(thing)
			collect()
		"traffic":
			_drag = .46
			speed = minf(speed,cruise*.48)
			dash.impact = 1
			_remove(thing)
			if _safe <= 0.0:
				_safe = SAFE_AFTER
				mistake(ctx.content.term("crashed"))
		"gate":
			var answer: String = thing.answer
			for other: Dictionary in things.duplicate():
				if other.kind == "gate":
					_remove(other)
			pass_gate(answer)


## Picks up a cube. With the last one, the whole question can be read and the gates come.
func collect() -> void:
	collected += 1
	sounds.effect("pick")
	_show_question()
	if history.is_empty() and checkpoints.size() < 2:
		# Spread any extra scenery across the opening question.
		var scenes := 3 - checkpoints.size()
		var next_stage := mini(scenes - 1, floori(float(scenes) * collected / required_letters))
		if next_stage != stage:
			_set_stage(next_stage)
	if collected >= required_letters:
		sounds.effect("hit")
		_enter_biome(Roadside.STRIP)
		gates_open = true
		_notice_for = 0
		lift_time = LIFT_TIME
		for thing in things.duplicate():
			var at: Vector3 = thing.node.global_position
			if thing.kind == "traffic":
				at.y += .45
			if not _camera.is_position_behind(at):
				var point := _camera.unproject_position(at) / dash.scale
				var width := clampf(115.0/maxf(1,distance-at.z),4,16)
				dash.bolts.append({point=point, width=width, color=palette[1 if thing.kind == "traffic" else 0]})
			_remove(thing)


func pass_gate(answer: String) -> void:
	var to: Variant = config.answers.get(answer)
	if history.size() < checkpoints.size():
		to = "continue" if answer == checkpoints[history.size()].correct else null
	if to is Dictionary:
		to = to.outcome if ctx.is_open(to) else null
	if to == null:
		_notice.offset_top = -size.y*.17
		mistake(ctx.content.term("wrong_gate"))
		return
	sounds.effect("win")
	history.append({question=question(),answer=answer,stage=stage})
	if history.size() <= checkpoints.size():
		_begin_leg()
		return
	outcome = to
	summary = true
	gauges.hide()
	_notice_for = 0
	hold_mouse(false)
	if Look.graphics:
		_fx.set_shader_parameter("velocity",0.0)


func _show_question() -> void:
	var plain := question()
	var seen := floori(_order.size() * clampf(float(collected) / required_letters, 0.0, 1.0))
	var shown := ""
	for i in plain.length():
		shown += plain[i] if plain[i] == " " or i in _order.slice(0, seen) else "_"
	_question.text = shown


func _lane(index: int) -> int:
	var digit := int(_pattern[index % _pattern.length()])
	return 2 - digit if _mirror else digit


func _plan_route() -> void:
	_pattern = ROUTES[stage]
	_mirror = randf() < .5
	_gaps.clear()
	# Reserve reaction and steering time first. Distribute the rest of the
	# requested duration over the route, independent of the question text.
	var minimum := 0.0
	for i in required_letters:
		var lanes := absi(_lane(i) - _lane(i-1)) if i > 0 else 0
		var seconds := 1.55 if i == 0 else .36 + lanes*.27
		_gaps.append(seconds)
		minimum += seconds
	var spare := maxf(0,ctx.setting("collection_seconds") - minimum) / required_letters
	for i in required_letters:
		_gaps[i] = cruise * (_gaps[i] + spare)


func _lay_row() -> void:
	var lane := _lane(_row)
	var ahead := _next_row-_driven
	var token := _box(Vector3.ONE*.84,Vector3.UP,Color.WHITE)
	var glass := ShaderMaterial.new()
	glass.shader = preload("cube.gdshader")
	glass.set_shader_parameter("tint",Color("46fff5") if stage!=2 else Color("ff77ed"))
	token.mesh.material = glass
	token.rotation = Vector3(.52,.6,.34)
	_put(token,"cube",LANES[lane],.42,ahead)
	# Challenge late switches by sometimes putting a car in the lane just left.
	var prior := _lane(_row-1) if _row > 0 else lane
	var other := (lane + randi_range(1,2)) % 3
	if prior != lane and randf() < .6:
		other = prior
	if randf() < float(ctx.setting("obstacles")):
		_put(_traffic(),"traffic",LANES[other],.81,ahead)
	_row += 1
	_next_row += _gaps[_row % required_letters]



func _traffic() -> Node3D:
	var tint := Color("ff288f") if _row%4 == 0 else Color("987aff")
	var car := Roadside.traffic(tint)
	for side in [-1,1]:
		car.add_child(_lit(Vector3(.52,.07,.04),Vector3(side*.46,.45,1.64),Color("ff3154")))
		car.add_child(_lit(Vector3(.36,.025,.05),Vector3(side*.46,.45,1.65),Color("ffe2ae")))
		for z in [-.94,.94]:
			var wheel := Roadside.cylinder(Vector3(side*.75,.21,z),.19,.21,.21,Color("090b14"))
			wheel.rotation.z = PI/2
			car.add_child(wheel)
	return car


func _open_gates() -> void:
	var answers := routes
	var each := (WIDTH * 2.0 + 1.6) / answers.size()
	for i in answers.size():
		var gate := Node3D.new()
		var color := Look.focus
		for side: float in [-1.0, 1.0]:
			gate.add_child(_lit(Vector3(0.14, 3.0, 0.14), Vector3(side * (each / 2.0 - 0.08), 1.5, 0), color))
		gate.add_child(_lit(Vector3(each - 0.1, 0.14, 0.14), Vector3(0, 3.0, 0), color))
		var label := Label3D.new()
		label.text = answers[i]
		label.modulate = Color.WHITE
		label.font_size = 96
		# As large as fits between the posts.
		var wide := ThemeDB.fallback_font.get_string_size(answers[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 96).x
		label.pixel_size = minf(0.0075, (each - 0.45) / maxf(wide, 1.0))
		label.outline_size = 24
		label.position.y = 2.1
		gate.add_child(label)
		var x := (i + 0.5) * each - (WIDTH + 0.8)
		# The middle of the car decides, so that no one is in two gates at once.
		_put(gate, "gate", x, each / 2.0 - CAR.x, minf(cruise,56.0)*GATE_SECONDS)
		things[-1].answer = answers[i]


func _put(node: Node3D, kind: String, x: float, half: float, ahead := FAR) -> void:
	_world.add_child(node)
	node.position.x = x
	node.position.z = -ahead
	things.append({ node = node, kind = kind, at = _driven + ahead, x = x, half = half })


func _remove(thing: Dictionary) -> void:
	things.erase(thing)
	thing.node.queue_free()


func _build_world() -> void:
	add_child(_world)
	for group in _sets:
		_world.add_child(group)
	var environment := _sky
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.09, 0.07, 0.17)
	if Look.graphics:
		var sky := Sky.new()
		sunset.shader = preload("sunset.gdshader")
		sunset.set_shader_parameter("sun", Look.accent)
		sunset.set_shader_parameter("horizon", Look.health)
		sunset.set_shader_parameter("night", Look.back)
		sky.sky_material = sunset
		environment.sky = sky
		environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.8, 0.78, 1.0)
	environment.ambient_light_energy = 1.18
	environment.fog_enabled = true
	environment.fog_light_color = environment.background_color
	if Look.graphics:
		environment.fog_light_color = Look.health.lerp(Look.back, 0.45)
		environment.fog_sky_affect = 0
	environment.fog_density = 0.008
	var air := WorldEnvironment.new()
	air.environment = environment
	_world.add_child(air)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.light_energy = 0.7
	_world.add_child(sun)
	if Look.graphics:
		var deck := MeshInstance3D.new()
		var surface := PlaneMesh.new()
		surface.size = Vector2(320,340)
		surface.subdivide_depth = 169
		road.shader = preload("highway.gdshader")
		road.set_shader_parameter("waves",WAVES)
		road.set_shader_parameter("amplitude",_amplitude)
		surface.material = road
		deck.mesh = surface
		deck.position.z = -150
		deck.extra_cull_margin = 8
		_world.add_child(deck)
	else:
		_world.add_child(_box(Vector3(9.2,.1,120),Vector3(0,-.05,-40),Color("242642")))
	for i in 17:
		for x: float in ([] if Look.graphics else [-1.2,1.2]):
			_stripe(_box(Vector3(0.12, 0.02, 2.2), Vector3(x, 0.01, 0), Color(0.6, 0.58, 0.8)), i * 6.0)
		for side: float in [-1.0, 1.0]:
			if Look.graphics:
				_stripe(_lit(Vector3(13,0.02,0.055),Vector3(side*11.1,-0.1,0), Look.health.darkened(0.25)), i * 6.0,0)
			if Look.graphics and not calm():
				var marker := _box(Vector3(.13,.64,.13),Vector3(side*4.43,.32,0),Look.back)
				marker.add_child(_lit(Vector3(.16,.15,.17),Vector3(0,.24,0),Look.focus))
				marker.add_child(_lit(Vector3(.09,.045,2.5),Vector3(0,.24,-1.25),Look.focus.darkened(.42)))
				_stripe(marker,i*6.0+2.0)
			if Look.graphics and i%2 == 0:
				var pole := _box(Vector3(.09,5.6,.09),Vector3(side*4.71,2.8,0),Look.back)
				pole.add_child(_lit(Vector3(1.8,.09,.14),Vector3(-side*.86,2.76,0),Look.focus))
				pole.add_child(_lit(Vector3(.12,.44,.12),Vector3(0,-2.25,0),Look.accent))
				_stripe(pole,i*6.0,0)
			var height := 2.0 + absi(hash([i, side])) % 60 / 10.0
			var x := side * (7.0 + absi(hash([side, i])) % 40 / 10.0)
			var tower := _box(Vector3(2.4, height, 2.4), Vector3(x, height/2, 0), Look.back)
			if Look.graphics:
				var tint := Look.focus if i % 3 else Look.health
				var facade := ShaderMaterial.new()
				facade.shader = preload("skyline.gdshader")
				facade.set_shader_parameter("neon",tint)
				facade.set_shader_parameter("wall",Look.back)
				tower.mesh.material = facade
				for row in int(height / 0.8):
					tower.add_child(_lit(Vector3(1.7,0.09,0.04), Vector3(0, height/2 - 0.5 - row*0.8, 1.21), tint.darkened(0.55)))
				tower.add_child(_lit(Vector3(0.06,height,0.06), Vector3(-side*1.2,0,1.2), tint))
			_stripe(tower, i * 6.0 + 3.0,0)
			if Look.graphics:
				_stripe(Roadside.strip(self,i,side),i*6.0,Roadside.STRIP)
			_stripe(Roadside.desert(self,i,side),i*6.0,1)
			if i%2 == 0:
				_stripe(Roadside.palm(i,side),i*6.0+side*2,2)
	_car.build(self)
	_world.add_child(_car)
	_camera.fov = 62
	_camera.rotation_degrees.x = -6
	_world.add_child(_camera)
	_camera.make_current()


func _lit(dimensions: Vector3, at: Vector3, tint: Color) -> MeshInstance3D:
	var lamp := _box(dimensions, at, tint)
	lamp.mesh.material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return lamp


func _stripe(node: Node3D, from: float, group_index := -1) -> void:
	node.set_meta("from", from)
	node.set_meta("base_y",node.position.y)
	_stripes.append(node)
	if group_index < 0:
		_world.add_child(node)
	else:
		node.set_meta("biome",group_index)
		_sets[group_index].add_child(node)


func _box(of: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = of
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	return node


func hold_mouse(held: bool) -> void:
	held = held and not summary
	if relative_steering:
		super.hold_mouse(held)
	elif uses_mouse:
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN if held else Input.MOUSE_MODE_VISIBLE


func _unhandled_input(event: InputEvent) -> void:
	if _over:
		return
	if summary:
		if event.is_action_pressed("ui_accept") or event.is_action_pressed("trial_fire") or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
			finish(outcome)
		return
	if relative_steering:
		if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_goal = clampf(_goal + event.relative.x * MOUSE_STEER, -WIDTH, WIDTH)
		elif event is InputEventMouseButton and event.pressed:
			hold_mouse(true)
	elif event is InputEventMouseMotion or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		var point: Vector2 = make_input_local(event).position
		if not Rect2(Vector2.ZERO,size).has_point(point):
			return
		# Match the answer sign boundaries and soften small movements near a lane center.
		var offset := point.x / size.x - 0.5
		if gates_open:
			_goal = clampf(offset * 8.4 * 1280.0 / 1080.0, -WIDTH, WIDTH)
		else:
			var desired := clampf(offset * 9.6, -WIDTH, WIDTH)
			var center := clampf(roundf(desired / 2.4) * 2.4, -2.4, 2.4)
			_goal = lerpf(center,desired,smoothstep(.08,.78,absf(desired-center)))
