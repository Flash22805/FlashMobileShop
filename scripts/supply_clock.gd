class_name SupplyClock
extends RefCounted

const QUANTUM_MS: int = 100

var _last_sample_ms: int = -1
var _subquantum_ms: int = 0

func reset(now_msec: int = -1) -> void:
 _last_sample_ms = now_msec
 _subquantum_ms = 0

func set_baseline(now_msec: int) -> void:
 _last_sample_ms = now_msec

func sample(now_msec: int, active: bool) -> int:
 if _last_sample_ms < 0:
  _last_sample_ms = now_msec
  return 0
 var elapsed: int = now_msec - _last_sample_ms
 _last_sample_ms = now_msec
 if elapsed <= 0 or not active:
  return 0
 _subquantum_ms += elapsed
 var quantized: int = (_subquantum_ms / QUANTUM_MS) * QUANTUM_MS
 _subquantum_ms -= quantized
 return quantized
