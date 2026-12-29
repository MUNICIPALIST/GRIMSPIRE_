class_name Gunship
extends WarMachine
## Боевой вертолёт: кружит над героем, бьёт парами зарядов и даёт залп ракет.

var _rotor: Node3D
var _tail_rotor: Node3D
var _rotor_rest: Basis
var _spin: float = 0.0
var _roll: float = 0.0


func _add_parts(shown: Node3D) -> void:
	_rotor = shown.find_child("RotorJoint")
	_rotor_rest = _rotor.basis
	_tail_rotor = shown.find_child("TailRotorJoint")


func _move_parts(delta: float, speed: float, turned: float) -> void:
	_spin += delta
	# Крен: в повороте и когда машину несёт боком. Плюс лёгкая качка в висении, у каждого своя.
	var side: float = velocity.dot(_visual.global_basis.x.normalized())
	var lean: float = clampf(-turned / maxf(delta, 0.001) * 0.3 - side * 0.035, -0.5, 0.5)
	_roll = lerpf(_roll, lean, 1.0 - exp(-3.5 * delta))
	var calm: float = 1.0 - clampf(absf(speed) / 8.0, 0.0, 1.0)
	_model.rotation.z = _roll + sin(_age * 1.3) * 0.045 * calm
	_model.position.x = sin(_age * 0.8) * 0.18 * calm
	# Диск винта клонится туда, куда тянет, чуть раньше корпуса.
	_rotor.basis = _rotor_rest * Basis(Vector3.RIGHT, clampf(-speed * 0.012, -0.14, 0.14)) * Basis(Vector3.BACK, clampf(lean * 0.35, -0.14, 0.14)) * Basis(Vector3.UP, _spin * 24.0)
	_tail_rotor.rotate_x(38.0 * delta)
