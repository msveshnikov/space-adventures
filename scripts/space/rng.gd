class_name Mulberry
extends RefCounted
## mulberry32 PRNG - the same sequence as blender/scripts/galaxy_gen.py (Rng), so asteroid fields match Blender.

const M32 := 0xFFFFFFFF
var a: int


func _init(seed_: int) -> void:
	a = seed_ & M32


static func imul(x: int, y: int) -> int:
	return (x * y) & M32


func next() -> float:
	a = (a + 0x6D2B79F5) & M32
	var t := a
	t = imul(t ^ (t >> 15), t | 1)
	t = (t ^ ((t + imul(t ^ (t >> 7), t | 61)) & M32)) & M32
	return float((t ^ (t >> 14)) & M32) / 4294967296.0


func rng(lo: float, hi: float) -> float:
	return lo + (hi - lo) * next()


func pick(arr: Array):
	return arr[int(next() * arr.size()) % arr.size()]


func weighted(pairs: Array):
	var tot := 0.0
	for p in pairs:
		tot += float(p[1])
	var r := next() * tot
	for p in pairs:
		r -= float(p[1])
		if r <= 0.0:
			return p[0]
	return pairs[-1][0]
