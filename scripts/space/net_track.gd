class_name NetTrack
extends RefCounted
## Smooth motion of something another pilot's game flies (RemoteShip, NetPirate), whatever the ping.
##
## States arrive about 10 times a second, each stamped with the sender's own clock ("ts"). On a long link they do not
## arrive evenly: a lost packet holds back everything behind it (WebSocket is TCP), then the queue comes in one burst.
## So arrival times are not used for the motion at all. We keep the states in a buffer and play them back a little in
## the past, on the sender's clock:
##  - the lag follows the connection: one interval plus the lateness that nine packets in ten of the last seconds kept
##    within, so there is almost always a next state to fly to. A steady 300 ms ping needs no more buffer than 20 ms;
##  - between two states the ship flies a cubic curve through both positions with both velocities (no corners);
##  - when the buffer still runs dry the ship flies on by its last velocity and turn rate, and eases to a stop only
##    after a second of silence;
##  - whatever has to be corrected afterwards (a late state, a changed lag) becomes an offset that fades out as a
##    critically damped spring, keeping position and velocity continuous: no jumps.
## Builds before 0.2.58 send no "ts": the time between two states is then worked out from the motion itself.

const KEEP_MS := 3000.0         # states kept behind the play head
const WINDOW := 80              # arrivals the lag is measured on (8 s)
const MAX_JITTER := 700.0       # ms of lateness we are ready to buffer
const COAST := 1.0              # s of flying on without news at full speed ...
const COAST_FADE := 1.0         # ... then easing to a stop over this time
const SPRING := 4.0             # 1/s: how fast a correction fades
const RESYNC_MS := 1500.0       # clocks further apart than this: start again

var pos := Vector3.ZERO         # what to show now
var rot := Quaternion.IDENTITY
var vel := Vector3.ZERO
var play := 0.0                 # the play head, ms on the sender's clock
var lag_ms := 0.0               # play head behind the newest possible state (for tests and the log)
var _shots: Array = []          # [ts, direction]: shots waiting for the play head
var _snaps: Array = []          # [ts, pos, quat, vel, turn rate (rad/s, axis * angle)], oldest first
var _offs: Array[float] = []    # arrival - ts of the last states
var _target_off := 0.0          # now - _target_off = where the play head should be
var _rate := 1.0                # playback speed
var _err := Vector3.ZERO        # shown - computed, fades out
var _err_v := Vector3.ZERO
var _err_r := Vector3.ZERO      # the same for the rotation (axis * angle)
var _arrived := 0.0
var _period := 200.0            # old builds: average time between states


## Milliseconds of our own simulation: positions advance with physics steps, so a hitch does not bend the path.
static func stamp() -> int:
	return int(Engine.get_physics_frames() * 1000 / Engine.physics_ticks_per_second)


func is_empty() -> bool:
	return _snaps.is_empty()


## A state arrived at `now` (ms, our clock). ts < 0: the sender does not stamp its states.
func push(now: float, ts: float, p: Vector3, q: Quaternion, v: Vector3) -> void:
	if _snaps.is_empty():
		_restart(now, ts if ts >= 0.0 else now, p, q, v)
		return
	var last: Array = _snaps[-1]
	if ts < 0.0:
		ts = _guess_ts(now, last, p, v)
	_arrived = now
	var dt := (ts - float(last[0])) * 0.001
	var off := now - ts
	if dt < -RESYNC_MS * 0.001 or dt > 10.0:
		_restart(now, ts, p, q, v)      # the sender's clock started again, or a very long silence
		return
	if dt < 0.001:
		return
	# farther than it could have flown: a respawn, a tow, a jump of the autopilot. Show it there at once
	var top := maxf(v.length(), (last[3] as Vector3).length())
	if p.distance_to(last[1]) > 400.0 + top * dt * 2.5:
		_restart(now, ts, p, q, v)
		return
	if off > _offs.max() + RESYNC_MS:
		_offs.clear()       # the sender's game stood still (a phone in the background) or the link did: measure anew
	_offs.append(off)
	if _offs.size() > WINDOW:
		_offs.pop_front()
	_measure()
	var before := _sample(play)
	_snaps.append([ts, p, q, v, _turn_rate(last[2], q, dt)])
	while _snaps.size() > 3 and float(_snaps[2][0]) < play - KEEP_MS:
		_snaps.pop_front()
	_absorb(before)


## A shot of this ship: it is shown when the play head gets there, so it leaves the gun of the ship we see.
func push_shot(ts: float, dir: Vector3) -> void:
	if _snaps.is_empty():
		return
	_shots.append([ts if ts >= 0.0 else float(_snaps[-1][0]), dir])
	if _shots.size() > 30:
		_shots.pop_front()


## Directions of the shots that are due now.
func due_shots() -> Array:
	var out: Array = []
	while not _shots.is_empty() and float(_shots[0][0]) <= play:
		out.append(_shots.pop_front()[1])
	return out


func advance(now: float, dt: float) -> void:
	if _snaps.is_empty():
		return
	var ms := dt * 1000.0
	var diff := (now - _target_off) - (play + ms)
	if absf(diff) > 600.0:
		var before := _sample(play + ms)
		play += ms + diff
		_absorb(before)
	else:
		# a slightly faster or slower playback brings the head to its place unseen
		_rate = lerpf(_rate, 1.0 + clampf(diff / 600.0, -0.15, 0.15), 1.0 - exp(-4.0 * dt))
		play += ms * _rate
	lag_ms = now - _offs.min() - play
	# the correction fades: exact step of a critically damped spring
	var k := exp(-SPRING * dt)
	var tmp := (_err_v + _err * SPRING) * dt
	_err = (_err + tmp) * k
	_err_v = (_err_v - tmp * SPRING) * k
	_err_r *= k
	_show()


func _show() -> void:
	var s := _sample(play)
	pos = (s[0] as Vector3) + _err
	vel = s[2]
	rot = (_quat(_err_r) * (s[1] as Quaternion)).normalized()


## The computed state changed under the play head: keep showing what we showed and let the difference fade.
func _absorb(before: Array) -> void:
	var after := _sample(play)
	_err += (before[0] as Vector3) - (after[0] as Vector3)
	_err_v += (before[2] as Vector3) - (after[2] as Vector3)
	_err_r = _vec(_quat(_err_r) * (before[1] as Quaternion) * (after[1] as Quaternion).inverse())


func _restart(now: float, ts: float, p: Vector3, q: Quaternion, v: Vector3) -> void:
	_snaps = [[ts, p, q, v, Vector3.ZERO]]
	_offs = [now - ts]
	_arrived = now
	_err = Vector3.ZERO
	_err_v = Vector3.ZERO
	_err_r = Vector3.ZERO
	_rate = 1.0
	_shots.clear()
	_measure()
	play = now - _target_off
	_show()


## Where the play head belongs: later than nine arrivals in ten, plus one interval.
func _measure() -> void:
	var s := _offs.duplicate()
	s.sort()
	var late: float = s[mini(s.size() - 1, int(s.size() * 0.9))]
	var gap := 100.0
	if _snaps.size() > 1:
		gap = clampf((float(_snaps[-1][0]) - float(_snaps[0][0])) / (_snaps.size() - 1), 50.0, 300.0)
	_target_off = s[0] + minf(late - s[0], MAX_JITTER) + gap + 20.0


## Old builds: a moving ship tells the time between two states by the way it flew; a slow one keeps the average pace.
func _guess_ts(now: float, last: Array, p: Vector3, v: Vector3) -> float:
	var gap := now - _arrived
	if gap < 1000.0:
		_period = lerpf(_period, gap, 0.04)
	var step := clampf(_period, 180.0, 400.0)
	var avg := (v + (last[3] as Vector3)) * 0.5
	if avg.length() > 20.0:
		var by_path := (p - (last[1] as Vector3)).dot(avg) / avg.length_squared() * 1000.0
		if by_path > 120.0 and by_path < 1000.0:
			step = by_path
	var ts := float(last[0]) + step
	if absf(now - _offs[-1] - ts) > RESYNC_MS:
		ts = maxf(now - _offs[-1], float(last[0]) + 1.0)     # it was silent for a while (a pause)
	return ts


## [position, rotation, velocity] at time t on the sender's clock.
func _sample(t: float) -> Array:
	var n := _snaps.size()
	var i := n - 1
	while i > 0 and float(_snaps[i][0]) > t:
		i -= 1
	var a: Array = _snaps[i]
	if i == n - 1 or t <= float(a[0]):
		return _coast(a, (t - float(a[0])) * 0.001)
	var b: Array = _snaps[i + 1]
	var h := (float(b[0]) - float(a[0])) * 0.001
	var u := (t - float(a[0])) * 0.001 / h
	# position: cubic Hermite; velocities that do not fit the distance flown (an autopilot, a bump) are reined in
	var avg := ((b[1] as Vector3) - (a[1] as Vector3)) / h
	var room := avg.length() * 2.0 + 10.0
	var va := avg + ((a[3] as Vector3) - avg).limit_length(room)
	var vb := avg + ((b[3] as Vector3) - avg).limit_length(room)
	var c0 := (va - avg) * h
	var c1 := (avg - vb) * h
	var p: Vector3 = (a[1] as Vector3).lerp(b[1], u) + (c0 * (1.0 - u) + c1 * u) * u * (1.0 - u)
	var v: Vector3 = avg + (c0 * (1.0 - u) + c1 * u) * (1.0 - 2.0 * u) / h + (c1 - c0) * u * (1.0 - u) / h
	# rotation: the same curve in the space of turns from a; turn rates at the ends are averages of the neighbours
	var d := _vec((b[2] as Quaternion) * (a[2] as Quaternion).inverse())
	var w := d / h
	var wa := w if i == 0 else ((a[4] as Vector3) + w) * 0.5
	var wb := w if i + 2 >= n else (w + (_snaps[i + 2][4] as Vector3)) * 0.5
	var r := d * u + ((wa - w) * h * (1.0 - u) + (w - wb) * h * u) * u * (1.0 - u)
	return [p, (_quat(r) * (a[2] as Quaternion)).normalized(), v]


## Past the newest state (or before the oldest one): fly on, then ease to a stop.
func _coast(a: Array, s: float) -> Array:
	var far := clampf(s, -0.5, COAST)
	var v: Vector3 = a[3]
	if s > COAST:
		var f := minf(s - COAST, COAST_FADE)
		far += f - f * f / (2.0 * COAST_FADE)
		v *= 1.0 - f / COAST_FADE
	var turn := clampf(s, 0.0, 1.0)
	turn = 0.35 * (1.0 - exp(-turn / 0.35))      # a turn is not continued for long
	return [(a[1] as Vector3) + (a[3] as Vector3) * far, (_quat((a[4] as Vector3) * turn) * (a[2] as Quaternion)).normalized(), v]


static func _turn_rate(a: Quaternion, b: Quaternion, dt: float) -> Vector3:
	return (_vec(b * a.inverse()) / dt).limit_length(6.0)


static func _vec(q: Quaternion) -> Vector3:
	if q.w < 0.0:
		q = -q
	var s := Vector3(q.x, q.y, q.z)
	var l := s.length()
	return s * 2.0 if l < 1e-5 else s / l * 2.0 * atan2(l, q.w)


static func _quat(r: Vector3) -> Quaternion:
	var l := r.length()
	return Quaternion.IDENTITY if l < 1e-6 else Quaternion(r / l, l)
