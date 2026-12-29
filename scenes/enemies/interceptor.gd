class_name Interceptor
extends Aircraft
## Перехватчик: охотится за всем, что летает, — героем на джетпаке, вертолётом,
## самолётом и летающим отрядом. Поднимается на высоту цели и пускает две ракеты
## с наведением. Они поворачивают медленно: спасает резкий поворот или посадка.

const SKY_RANGE: float = 140.0
const SQUAD_RANGE: float = 70.0
const LOW: float = 8.0
const HIGH: float = 96.0
const CLIMB: float = 9.0
const ROCKETS: int = 2
const MEMORY: float = 3.0

var _is_sky_prey: bool = false
## Последний замеченный летун и сколько его ещё помнит: сопла гаснут и загораются, а охота идёт.
var _seen: Player
var _seen_time: float = 0.0

@onready var _ground_range: float = attack_range


func _get_kit() -> String:
	return Mole.KIT


func _physics_process(delta: float) -> void:
	_seen_time -= delta
	if Network.is_host() and state != State.DEAD:
		var wish: float = _cruise
		if _is_sky_prey and is_instance_valid(_target):
			wish = clampf(_target.global_position.y + 1.5, LOW, HIGH)
		hover_height = move_toward(hover_height, wish, CLIMB * delta)
	super(delta)


func _choose_target() -> void:
	var best: PhysicsBody3D = null
	var best_distance: float = SKY_RANGE
	for hero: Player in get_tree().get_nodes_in_group("player"):
		if hero.team == team or not hero.health.is_alive() or hero.is_hidden or hero.is_inside:
			continue
		var is_up: bool = hero.jet.is_burning or hero.vehicle is Flyer and hero.global_position.y > 5.0
		if not is_up and (hero != _seen or _seen_time <= 0.0):
			continue
		var distance: float = hero.global_position.distance_to(global_position)
		if distance < best_distance:
			best = hero
			best_distance = distance
			_seen = hero
			_seen_time = MEMORY if is_up else _seen_time
	if best == null:
		best_distance = SQUAD_RANGE
		for ally: AllyUnit in get_tree().get_nodes_in_group("allies"):
			var distance: float = ally.global_position.distance_to(global_position)
			if ally.is_flying and ally.team != team and ally.health.is_alive() and distance < best_distance:
				best = ally
				best_distance = distance
	_is_sky_prey = best != null
	attack_range = _ground_range * 2.0 if best else _ground_range
	if best:
		_target = best
	else:
		super()


func _shoot() -> void:
	if not is_instance_valid(_target) or not (_target is Player or _target is AllyUnit):
		super()
		return
	_launch_pair.rpc(get_path_to(_target), damage)


@rpc("authority", "call_local", "reliable")
func _launch_pair(path: NodePath, power: int) -> void:
	var victim: Node3D = get_node_or_null(path) as Node3D
	if victim == null or state == State.DEAD:
		return
	$ShotSound.play()
	if victim is Player and victim.is_local:
		victim.feel_threat(global_position)
	for i in ROCKETS:
		var rocket := HomingRocket.new()
		rocket.is_real = Network.is_host()
		rocket.team = team
		rocket.hero_damage = power
		rocket.shooter_title = get_title()
		rocket.target = victim
		rocket.agility = 1.8
		rocket.top_speed = 27.0
		get_parent().add_child(rocket)
		var side: Vector3 = _visual.global_basis.x.normalized() * (1.5 if i else -1.5)
		rocket.launch(_visual.global_position + side - Vector3.UP * 0.3, (-_visual.global_basis.z.normalized() + side * 0.2).normalized(), i * 0.2)
