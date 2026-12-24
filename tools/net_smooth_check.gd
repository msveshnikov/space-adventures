extends SceneTree
## How smooth another pilot's ship looks over a bad link: the same flight goes through a model of the network and is
## shown by the method of builds before 0.2.58 and by NetTrack.
##   godot --headless --path . -s tools/net_smooth_check.gd
## Per case: frames where the ship stands still (< 25 % of its real speed) or leaps (> 200 %), the worst change of the
## shown speed in one frame (m/s, the real flight has ~2), the worst turn in one frame (degrees), how far in the past
## the ship is shown on top of the ping (ms).

const Track := preload("res://scripts/space/net_track.gd")
const FPS := 60
const SECS := 90.0


class OldWay:   # RemoteShip before 0.2.58
	var from_p := Vector3.ZERO
	var to_p := Vector3.ZERO
	var from_q := Quaternion.IDENTITY
	var to_q := Quaternion.IDENTITY
	var v := Vector3.ZERO
	var t := 1.0
	var pos := Vector3.ZERO
	var rot := Quaternion.IDENTITY
	func push(p: Vector3, q: Quaternion, vel: Vector3) -> void:
		v = vel
		from_p = pos
		to_p = p + v * 0.2
		from_q = rot
		to_q = q
		t = 0.0
	func advance(dt: float) -> void:
		t = minf(1.0, t + dt / 0.2)
		pos = from_p.lerp(to_p, t) if t < 1.0 else to_p + v * (t - 1.0)
		rot = from_q.slerp(to_q, t)


var path_p: PackedVector3Array = []
var path_q: Array[Quaternion] = []
var path_v: PackedVector3Array = []


## A dogfight-like flight: the ship keeps turning, rolling and changing speed between 60 and 320 m/s.
func _fly(rng: RandomNumberGenerator) -> void:
	var b := Basis.IDENTITY
	var w := Vector3.ZERO
	var want := Vector3.ZERO
	var spd := 180.0
	var want_s := 180.0
	var p := Vector3.ZERO
	var v := Vector3.ZERO
	for i in int(SECS * FPS):
		if i % 50 == 0:
			want = Vector3(rng.randf_range(-0.9, 0.9), rng.randf_range(-0.6, 0.6), rng.randf_range(-1.4, 1.4))
			want_s = rng.randf_range(60.0, 320.0)
		var dt := 1.0 / FPS
		w = w.lerp(want, 1.0 - exp(-5.0 * dt))
		spd = move_toward(spd, want_s, 110.0 * dt)
		b = (b * Basis.from_euler(w * dt)).orthonormalized()
		v = v.lerp(-b.z * spd, 1.0 - exp(-3.0 * dt))
		p += v * dt
		path_p.append(p)
		path_q.append(b.get_rotation_quaternion())
		path_v.append(v)


## Send frames -> [arrival ms, frame]. TCP keeps the order; a lost packet costs a retransmission and holds the queue.
func _net(rng: RandomNumberGenerator, every: int, one_way: float, jitter: float, loss: float) -> Array:
	var out: Array = []
	var last := 0.0
	for f in range(0, path_p.size(), every):
		var sent := f * 1000.0 / FPS
		var at := sent + one_way + absf(rng.randfn(0.0, jitter))
		if rng.randf() < loss:
			at += one_way * 1.6 + 60.0
		last = maxf(last, at)
		out.append([last, f])
	return out


func _measure(name_: String, kind: String, arrivals: Array, one_way: float, stamped: bool) -> Dictionary:
	var old := OldWay.new()
	var tr = Track.new()
	var k := 0
	var still := 0
	var leap := 0
	var worst_dv := 0.0
	var worst_turn := 0.0
	var lag := 0.0
	var n := 0
	var pp := Vector3.ZERO
	var pq := Quaternion.IDENTITY
	var pv := Vector3.ZERO
	for i in path_p.size():
		var now := i * 1000.0 / FPS
		while k < arrivals.size() and float(arrivals[k][0]) <= now:
			var f: int = arrivals[k][1]
			if kind == "old":
				old.push(path_p[f], path_q[f], path_v[f])
			else:
				tr.push(now + 5e5, f * 1000.0 / FPS if stamped else -1.0, path_p[f], path_q[f], path_v[f])
			k += 1
		var p: Vector3
		var q: Quaternion
		if kind == "old":
			old.advance(1.0 / FPS)
			p = old.pos
			q = old.rot
		else:
			tr.advance(now + 5e5, 1.0 / FPS)
			p = tr.pos
			q = tr.rot
		var v := (p - pp) * FPS
		if i > 5 * FPS:
			var real := path_v[maxi(0, i - int(one_way * 0.06))].length()
			if v.length() < real * 0.25:
				still += 1
			if v.length() > real * 2.0:
				leap += 1
			worst_dv = maxf(worst_dv, (v - pv).length())
			worst_turn = maxf(worst_turn, rad_to_deg(pq.angle_to(q)))
			if stamped and kind == "new":
				lag += now + 5e5 - one_way - 5e5 - tr.play
			n += 1
		pp = p
		pq = q
		pv = v
	print("%-34s %s  still %5.1f%%  leaps %5.1f%%  speed jump %7.1f m/s  turn %5.1f deg  lag +%d ms" % [name_, kind,
		100.0 * still / n, 100.0 * leap / n, worst_dv, worst_turn, int(lag / n)])
	return {"still": still, "leap": leap, "dv": worst_dv, "turn": worst_turn}


func _init() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	_fly(rng)
	var real := 0.0
	var turn := 0.0
	for i in range(1, path_p.size() - 1):
		real = maxf(real, (path_v[i + 1] - path_v[i]).length())
		turn = maxf(turn, rad_to_deg(path_q[i].angle_to(path_q[i + 1])))
	print("the real flight: speed change per frame <= %.1f m/s, turn <= %.1f deg" % [real, turn])
	var bad := 0
	for c in [["Germany 20 ms", 20.0, 3.0, 0.0], ["150 ms, clean", 150.0, 10.0, 0.0], ["India/Brazil 250 ms", 250.0, 25.0, 0.02],
			["300 ms, mobile, 5% lost", 300.0, 60.0, 0.05], ["400 ms, awful, 10% lost", 400.0, 100.0, 0.1]]:
		rng.seed = 11
		var a_old := _net(rng, 12, c[1], c[2], c[3])
		rng.seed = 11
		var a_new := _net(rng, 6, c[1], c[2], c[3])
		_measure(c[0], "old", a_old, c[1], false)
		var r := _measure(c[0], "new", a_new, c[1], true)
		_measure(str(c[0]) + " <- 0.2.57", "new", a_old, c[1], false)
		if int(r["still"]) + int(r["leap"]) > 25 or float(r["dv"]) > 30.0:     # 25 frames of 5100: under 0.5 %
			bad += 1
	print("bad cases: %d" % bad)
	quit(1 if bad else 0)
