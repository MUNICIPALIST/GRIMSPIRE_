class_name HeroCrouch
extends SkeletonModifier3D
## Приседание и положение лёжа. Готовой анимации у модели нет, поэтому опускаем таз
## и сгибаем колени так, чтобы ступни остались там, где их поставил шаг.
## Стоит после HeroStride и до HeroAim: рука целится уже из приседа.

const LEGS: Array[Array] = [["thigh.L", "shin.L", "foot.L"], ["thigh.R", "shin.R", "foot.R"]]
## На сколько опускается таз, в единицах скелета (одна — это 0.8 метра).
const DROP: float = 0.5
## Наклон корпуса вперёд, в радианах.
const LEAN: float = 0.35
## Сильнее этого нога не складывается: доля от её полной длины.
const FOLD: float = 0.74
## Лёжа: высота таза над полом и на сколько он позади, в единицах скелета.
const PRONE_HEIGHT: float = 0.2
const PRONE_BACK: float = 0.55
## Грудь приподнята на локтях, а голова смотрит вперёд.
const PRONE_CHEST: float = 0.45
const PRONE_NECK: float = 0.95

## Шаг вприсядку свой: ноги из бега под опущенным тазом выбрасывало назад.
## Полшага при медленном и быстром ходе, высота подъёма стопы, в единицах скелета.
const STEP_SLOW: float = 0.16
const STEP_FAST: float = 0.27
const STEP_LIFT: float = 0.17
## В покое одна нога чуть впереди, другая позади.
const STANCE: Array[float] = [0.27, 0.05]

## Скорость героя относительно модели, в единицах скелета в секунду. Задаёт HeroAnimation.
var walk: Vector3 = Vector3.ZERO
## 0 — стоит, 1 — полностью присел.
var amount: float = 0.0
## 0 — на ногах, 1 — лежит на животе.
var prone: float = 0.0

var _legs: Array[PackedInt32Array] = []
var _phase: float = 0.0
var _way: Vector3 = Vector3.BACK
var _gait: float = 0.0

@onready var _skeleton: Skeleton3D = get_skeleton()
@onready var _hips: int = _skeleton.find_bone("hips")
@onready var _spine: int = _skeleton.find_bone("spine1")
@onready var _neck: int = _skeleton.find_bone("neck.001")


func _ready() -> void:
	for leg: Array in LEGS:
		var bones := PackedInt32Array()
		for bone: String in leg:
			bones.append(_skeleton.find_bone(bone))
		_legs.append(bones)


func _process_modification_with_delta(delta: float) -> void:
	if amount > 0.001:
		_step(delta)
		_crouch()
	if prone > 0.001:
		_lie_down()


## Кладёт тело на живот: таз поворачивается вперёд и опускается к полу,
## ноги тянутся назад, грудь приподнята.
func _lie_down() -> void:
	var hips: Transform3D = _skeleton.get_bone_global_pose(_hips)
	hips.basis = Basis(Vector3.RIGHT, PI / 2.0 * prone) * hips.basis
	hips.origin = hips.origin.lerp(Vector3(hips.origin.x, PRONE_HEIGHT, -PRONE_BACK), prone)
	_skeleton.set_bone_global_pose(_hips, hips)
	for i in _legs.size():
		var side: float = 1.0 if i == 0 else -1.0
		_point(_legs[i][0], _legs[i][1], Vector3(side * 0.28, -0.02, -1.0))
		_point(_legs[i][1], _legs[i][2], Vector3(side * 0.12, -0.06, -1.0))
	_turn(_spine, Quaternion(Vector3.RIGHT, -PRONE_CHEST * prone))
	_turn(_neck, Quaternion(Vector3.RIGHT, -PRONE_NECK * prone))


## Вытягивает кость в эту сторону, но оставляет немного движения из шага:
## тогда видно, что герой ползёт.
func _point(bone: int, next: int, direction: Vector3) -> void:
	var now: Vector3 = _skeleton.get_bone_global_pose(next).origin - _skeleton.get_bone_global_pose(bone).origin
	_turn(bone, Quaternion.IDENTITY.slerp(Quaternion(now.normalized(), direction.normalized()), prone * 0.8))


func _crouch() -> void:
	# Запоминаем, где стояли ступни, пока таз ещё не опустился.
	var feet: Array[Transform3D] = []
	for i in _legs.size():
		var foot: Transform3D = _skeleton.get_bone_global_pose(_legs[i][2])
		feet.append(foot.interpolate_with(_get_step(i), amount))
	var hips: Transform3D = _skeleton.get_bone_global_pose(_hips)
	# Высота таза — от длины ног, а не от бега под ним: глубже, чем нога складывается,
	# не садимся (иначе колени ложатся на землю), и таз не скачет вместе с шагом бега.
	var hip: Vector3 = _skeleton.get_bone_global_pose(_legs[0][0]).origin
	var knee: Vector3 = _skeleton.get_bone_global_pose(_legs[0][1]).origin
	var length: float = hip.distance_to(knee) + knee.distance_to(_skeleton.get_bone_global_pose(_legs[0][2]).origin)
	var floor_y: float = _skeleton.get_bone_global_rest(_legs[0][2]).origin.y
	var seat: float = floor_y + sqrt(maxf((length * FOLD) ** 2 - STEP_FAST ** 2, 0.0)) + sin(_phase * 2.0) * 0.015 * _gait
	var drop: float = clampf(hip.y - seat, 0.0, DROP)
	hips.origin.y -= drop * amount
	_skeleton.set_bone_global_pose(_hips, hips)
	for i in _legs.size():
		_bend_leg(_legs[i], feet[i])
	_turn(_spine, Quaternion(Vector3.RIGHT, LEAN * amount))
	_turn(_neck, Quaternion(Vector3.RIGHT, -LEAN * amount))


## Ведёт счёт шагов: чем быстрее идём, тем длиннее шаг и чаще ноги.
func _step(delta: float) -> void:
	var speed: float = walk.length()
	_gait = move_toward(_gait, clampf(speed / 0.6, 0.0, 1.0), delta * 6.0)
	if speed > 0.2:
		_way = _way.slerp(walk / speed, minf(delta * 12.0, 1.0)).normalized()
	_phase = fmod(_phase + PI * speed / (2.0 * _get_half(speed)) * delta, TAU)


func _get_half(speed: float) -> float:
	return clampf(STEP_SLOW + speed * 0.04, STEP_SLOW, STEP_FAST)


## Где сейчас должна быть ступня: полкруга она стоит на земле и уезжает назад,
## полкруга летит вперёд по дуге.
func _get_step(index: int) -> Transform3D:
	var foot: Transform3D = _skeleton.get_bone_global_rest(_legs[index][2])
	# Ступни держим под тазом: в беге он уходит вперёд, и ноги оставались позади.
	var shift: Vector3 = (_skeleton.get_bone_global_pose(_hips).origin - _skeleton.get_bone_global_rest(_hips).origin) * Vector3(1, 0, 1)
	foot.origin += shift
	var rest: Vector3 = foot.origin + Vector3.BACK * STANCE[index]
	var phase: float = fmod(_phase + PI * index, TAU)
	var half: float = _get_half(walk.length())
	var along: float
	var lift: float = 0.0
	if phase < PI:
		along = -half * cos(phase)
		lift = sin(phase) * STEP_LIFT
	else:
		along = half * (1.0 - 2.0 * (phase - PI) / PI)
	foot.origin = rest.lerp(foot.origin + _way * along + Vector3.UP * lift, _gait)
	return foot


## Ставит ступню на прежнее место. Где при этом окажется колено, подсказывает
## треугольник: длины бедра и голени известны, колено всегда впереди.
func _bend_leg(leg: PackedInt32Array, foot: Transform3D) -> void:
	var hip: Vector3 = _skeleton.get_bone_global_pose(leg[0]).origin
	var knee: Vector3 = _skeleton.get_bone_global_pose(leg[1]).origin
	var thigh_length: float = hip.distance_to(knee)
	var shin_length: float = knee.distance_to(_skeleton.get_bone_global_pose(leg[2]).origin)
	var reach: Vector3 = foot.origin - hip
	var distance: float = clampf(reach.length(), absf(thigh_length - shin_length) + 0.01, thigh_length + shin_length - 0.001)
	var down: Vector3 = reach.normalized()
	var forward: Vector3 = Vector3.BACK.slide(down).normalized()
	var along: float = (thigh_length ** 2 - shin_length ** 2 + distance ** 2) / (2.0 * distance)
	var side: float = sqrt(maxf(thigh_length ** 2 - along ** 2, 0.0))
	var new_knee: Vector3 = hip + down * along + forward * side

	_turn(leg[0], Quaternion((knee - hip).normalized(), (new_knee - hip).normalized()))
	knee = _skeleton.get_bone_global_pose(leg[1]).origin
	var shin: Vector3 = _skeleton.get_bone_global_pose(leg[2]).origin - knee
	_turn(leg[1], Quaternion(shin.normalized(), (foot.origin - knee).normalized()))
	# Ступня остаётся ровно стоять на полу.
	foot.origin = _skeleton.get_bone_global_pose(leg[2]).origin
	_skeleton.set_bone_global_pose(leg[2], foot)


func _turn(bone: int, turn: Quaternion) -> void:
	var pose: Transform3D = _skeleton.get_bone_global_pose(bone)
	pose.basis = Basis(turn) * pose.basis
	_skeleton.set_bone_global_pose(bone, pose)
