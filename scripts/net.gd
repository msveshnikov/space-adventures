extends Node
## Autoload "Net": the shared galaxy (server/relay.js at wss://maxims.top/space-ws).
## Account = pilot name + secret device key (user://account.json); progress lives on the server; a room per star
## system; ship state 10 times a second, stamped with our simulation clock (NetTrack plays it back smoothly); PvP hits, the law (wanted pilots), shared prices and the leaderboard.
## Shared pirates: the game that spawned them simulates them and sends them to the room (npc), the others show copies
## and send their hits to the owner (npchit), pirates' hits on other pilots go to them (phit), the owner reports the
## kill with the killer and helpers (npcdie); a pirate attack sends an SOS to everybody online (distress).
## Another device of the same pilot signs in with a one-time code (request_link_code / start_with_code, 0.2.60).
## Without a server the game simply stays single-player.
## Overrides: desktop `-- --server=ws://127.0.0.1:8092`, web `?server=...`, `--offline`.

signal welcomed(first_time: bool)
signal name_error(code: String)
signal link_code(code: String, seconds: int)   # 0.2.60: our one-time code for another device
signal replaced                                # this pilot signed in on another device
signal roster(players: Array)
signal player_joined(p: Dictionary)
signal player_left(id: int)
signal player_state(id: int, m: Dictionary)
signal player_fire(id: int, m: Dictionary)
signal got_hit(from_id: int, dmg: float, from_name: String)
signal top_changed
signal where_changed
signal npc_state(owner: int, list: Array, ts: float)
signal npc_fire(owner: int, m: Dictionary)
signal npc_hit(from_id: int, n: int, dmg: float)
signal npc_died(owner: int, m: Dictionary)
signal pirate_hit(from_id: int, n: int, dmg: float)
signal base_hit(from_id: int, i: int, dmg: float)
signal said(id: int, phrase: String)           # 0.2.62: a ready-made phrase (Chat) from a pilot in our system

const SAY_MAX := 4
const SAY_MS := 10000
const DEFAULT_SERVER := "wss://maxims.top/space-ws"
var ACCOUNT := "user://account.json"

var server := DEFAULT_SERVER
var ws: WebSocketPeer
var online := false
var my_id := -1
var pilot := ""
var key := ""
var previous: Array = []    # pilots this device had before signing in with a code: [{name, key}]
var wanted_ids: Dictionary = {}
var names: Dictionary = {}  # net id -> pilot name in our system. Here, not in World: the server sends the names only when
                            # we enter a system, and a new World (title -> Play, a change of language) joins no room again
var top: Dictionary = {}
var pilots_total := 0
var players_online := 0
var where: Dictionary = {}  # galaxy map: system id -> names of the pilots flying there (not us)
var sos: Dictionary = {}    # the last SOS: {sys, name, ms}
var latest := ""            # newest released version (from the server); older builds offer an update
var _state := WebSocketPeer.STATE_CLOSED
var _retry := 0.0
var _backoff := 2.0
var _want := false
var _pending_name := ""
var _link := ""             # signing in with a code from another device: the code until the server answers
var _sys := -1
var _send_t := 0.0
var _fire_t := 0.0
var _npc_t := 0.0
var _first := false
var _said: Array = []       # when we spoke last (ms): at most SAY_MAX phrases in SAY_MS
var upload_local := false   # "new game": the fresh local state replaces the server profile


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--server="):
			server = a.substr(9)
		if a.begins_with("--pilot="):      # test: several pilots on one computer
			ACCOUNT = "user://account_%s.json" % a.substr(8).md5_text().substr(0, 8)
	if OS.has_feature("web"):
		var qs = JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('server') || ''", true)
		if qs is String and qs != "":
			server = qs


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var f := FileAccess.open(ACCOUNT, FileAccess.READ)
	if f:
		var d = JSON.parse_string(f.get_as_text())
		if d is Dictionary:
			pilot = str(d.get("name", ""))
			key = str(d.get("key", ""))
			if d.get("previous") is Array:
				previous = d["previous"]


func disabled() -> bool:
	return Game.has_arg("--offline") or Game.has_arg("--autotest") or Game.has_arg("--shots")


func has_account() -> bool:
	return key != ""


## Start (or resume) the connection. `name` is only used to register a new pilot.
func start(name_: String = "") -> void:
	if disabled():
		return
	_pending_name = name_
	_want = true
	_retry = 0.0
	if ws == null or _state == WebSocketPeer.STATE_CLOSED:
		_connect()


## Sign in with the one-time code shown on the pilot's other device. This device's own account stays untouched until the
## server accepts the code (`welcomed`); a refusal or no connection comes as `name_error`.
func start_with_code(code: String) -> void:
	if disabled():
		return
	if ws:
		ws.close()
	online = false
	_sys = -1
	_want = false
	_link = code
	_connect()


func cancel_link() -> void:
	if _link != "":
		_link = ""
		stop()


## Ask for a code for another device; the answer comes as `link_code`. The progress goes first, so it is up to date there.
func request_link_code() -> void:
	if online:
		save_progress()
		_send({"t": "linkcode"})


func stop() -> void:
	_want = false
	if ws:
		ws.close()
	online = false


func _connect() -> void:
	ws = WebSocketPeer.new()
	ws.inbound_buffer_size = 1 << 20
	var err := ws.connect_to_url(server)
	if err != OK:
		push_warning("Net: cannot connect to %s (%s)" % [server, error_string(err)])
		_retry = _backoff
	_state = WebSocketPeer.STATE_CONNECTING


func _process(dt: float) -> void:
	if ws == null:
		return
	ws.poll()
	var st := ws.get_ready_state()
	if st != _state:
		_state = st
		if st == WebSocketPeer.STATE_OPEN:
			_backoff = 2.0
			var os := "web" if OS.has_feature("web") else OS.get_name()
			var ver := str(ProjectSettings.get_setting("application/config/version", ""))
			if _link != "":
				_send({"t": "link", "code": _link, "v": ver, "os": os})
			else:
				_send({"t": "hello", "name": _pending_name if _pending_name != "" else pilot, "key": key, "v": ver, "os": os})
		elif st == WebSocketPeer.STATE_CLOSED:
			if ws.get_close_code() == 4000:     # the same pilot signed in from another device
				_want = false
				Game.notify("Этот пилот вошёл в игру с другого устройства — здесь офлайн. Вернуться сюда: главное меню → «Играть»" if Game.lang() == "ru" else
					"This pilot signed in on another device - offline here. To come back: main menu, then Play", "warn")
				replaced.emit()
			elif online:
				Game.notify("Связь с галактикой потеряна — летаем в одиночку" if Game.lang() == "ru" else "Lost connection - flying solo", "warn")
			online = false        # _sys stays: `welcome` brings us back into the system's room
			player_left.emit(-1)
			if _link != "":
				_link = ""
				name_error.emit("link_offline")
			if _want:
				_retry = _backoff
				_backoff = minf(_backoff * 2.0, 30.0)
	if st == WebSocketPeer.STATE_OPEN:
		while ws.get_available_packet_count() > 0:
			var m = JSON.parse_string(ws.get_packet().get_string_from_utf8())
			if m is Dictionary:
				_on_message(m)
	elif st == WebSocketPeer.STATE_CLOSED and _want:
		_retry -= dt
		if _retry <= 0.0:
			_connect()
	_send_t -= dt
	_fire_t -= dt
	_npc_t -= dt


## The sender's clock in a message, -1 from builds before 0.2.58.
func ts_of(m: Dictionary) -> float:
	var t = m.get("ts")
	return float(t) if t is float or t is int else -1.0


func _send(m: Dictionary) -> void:
	if ws and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text(JSON.stringify(m))


func _save_account() -> void:
	var f := FileAccess.open(ACCOUNT, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"name": pilot, "key": key, "previous": previous}))


## Signing in with a code replaces this device's pilot and progress: both are kept in files, in case it was a mistake.
func _keep_previous() -> void:
	if key != "":
		previous.append({"name": pilot, "key": key})
	if Game.has_save():
		DirAccess.copy_absolute(ProjectSettings.globalize_path(Game.SAVE_PATH),
			ProjectSettings.globalize_path(Game.SAVE_PATH.replace(".json", "_before_code.json")))


# ------------------------------------------------------------------ incoming
func _on_message(m: Dictionary) -> void:
	match str(m.get("t", "")):
		"welcome":
			var linked := _link != ""
			if linked:
				_link = ""
				_want = true
				upload_local = false
				_keep_previous()
			_first = key == "" and not linked
			my_id = int(m["id"])
			pilot = str(m["name"])
			key = str(m["key"])
			_save_account()
			online = true
			latest = str(m.get("latest", ""))
			_set_top(m)
			var prof = m.get("profile")
			if prof is Dictionary and not (prof as Dictionary).is_empty() and not upload_local:
				Game.adopt_server_state(prof)
			else:
				if linked:
					Game.wipe_save()     # never this device's own progress under the other pilot's name
				save_progress()      # a new pilot (or a new game) carries the local progress to the server
			upload_local = false
			welcomed.emit(_first)
			if _sys >= 0:
				var s := _sys
				_sys = -1
				join(s, bool(Game.state.get("docked", true)))
		"err":
			var code := str(m.get("code", ""))
			if code in ["name_taken", "name_short"]:
				_want = false
				ws.close()
			elif code in ["link_bad", "link_limit"]:
				_link = ""
				stop()
			name_error.emit(code)
		"linkcode":
			link_code.emit(str(m.get("code", "")), int(m.get("left", 0)))
		"roster":
			wanted_ids.clear()
			names.clear()
			for p in m.get("players", []):
				names[int(p["id"])] = str(p.get("name", ""))
				if bool(p.get("wanted", false)):
					wanted_ids[int(p["id"])] = true
			_apply_prices(int(m.get("sys", -1)), m.get("prices", {}))
			roster.emit(m.get("players", []))
		"joined":
			names[int(m["id"])] = str(m.get("name", ""))
			player_joined.emit(m)
			Game.notify(("Пилот %s в системе" if Game.lang() == "ru" else "Pilot %s entered the system") % str(m.get("name", "")), "info")
		"left":
			names.erase(int(m["id"]))
			player_left.emit(int(m["id"]))
			if str(m.get("name", "")) != "":
				Game.notify(("Пилот %s покинул систему" if Game.lang() == "ru" else "Pilot %s left the system") % str(m["name"]), "info")
		"s":
			player_state.emit(int(m["id"]), m)
		"say":
			var words := Chat.text(str(m.get("p", "")))
			if words != "":      # a phrase of a newer version: we have no words for it
				said.emit(int(m["id"]), str(m["p"]))
				Sfx.play("pickup", -6.0)
				Game.notify("%s: %s" % [str(m.get("name", "")), words], "chat")
		"fire":
			player_fire.emit(int(m["id"]), m)
		"hit":
			got_hit.emit(int(m["from"]), float(m["dmg"]), str(m.get("fromName", "")))
		"wanted":
			wanted_ids[int(m["id"])] = true
			if int(m["id"]) == my_id:
				Game.state["wanted"] = true
				Game.notify("Вы напали на мирного пилота — вы в розыске! За вашу голову назначена награда." if Game.lang() == "ru" else
					"You attacked a lawful pilot - you are WANTED, with a bounty on your head.", "danger")
			else:
				Game.notify(("%s объявлен в розыск: награда %d кр" if Game.lang() == "ru" else "%s is wanted: bounty %d cr") % [str(m.get("name", "")), int(m.get("bounty", 0))], "warn")
		"clear":
			wanted_ids.erase(int(m["id"]))
			if int(m["id"]) == my_id:
				Game.state["wanted"] = false
		"reward":
			Game.add_cash(int(m.get("cr", 0)))
			Game.notify(("Награда за преступника %s: %d кр" if Game.lang() == "ru" else "Bounty for %s: %d cr") % [str(m.get("victim", "")), int(m.get("cr", 0))], "good")
		"killfeed":
			Game.notify(("%s сбил %s" if Game.lang() == "ru" else "%s shot down %s") % [str(m.get("killer", "")), str(m.get("victim", ""))], "info")
		"npc":
			npc_state.emit(int(m["id"]), m.get("l", []), ts_of(m))
		"npcfire":
			npc_fire.emit(int(m["id"]), m)
		"npchit":
			npc_hit.emit(int(m["from"]), int(m["n"]), float(m["dmg"]))
		"npcdie":
			npc_died.emit(int(m["id"]), m)
		"phit":
			pirate_hit.emit(int(m["from"]), int(m["n"]), float(m["dmg"]))
		"bhit":
			base_hit.emit(int(m.get("id", -1)), int(m.get("i", -1)), float(m.get("dmg", 0)))
		"where":
			where.clear()
			var ws = m.get("sys", {})
			if ws is Dictionary:
				for k in ws:
					where[int(k)] = ws[k]
			where_changed.emit()
		"distress":
			if int(m.get("id", -1)) != my_id:
				sos = {"sys": int(m.get("sys", -1)), "name": str(m.get("name", "")), "ms": Time.get_ticks_msec()}
				var here := int(m.get("sys", -1)) == _sys
				var who := str(m.get("name", ""))
				if Game.lang() == "ru":
					Game.notify(("SOS: на %s напали пираты — здесь, в этой системе!" % who) if here else
						("SOS: на %s напали пираты в системе %s — она отмечена на карте" % [who, Game.sys_name(int(m["sys"]))]), "warn")
				else:
					Game.notify(("SOS: %s is under pirate attack - here, in this system!" % who) if here else
						("SOS: %s is under pirate attack in %s - marked on the map" % [who, Game.sys_name(int(m["sys"]))]), "warn")
		"price":
			Game.market_offsets["%d:%s" % [int(m["sys"]), str(m["good"])]] = float(m["off"])
		"top":
			_set_top(m)
		"renamed":
			pilot = str(m["name"])
			_save_account()


func _set_top(m: Dictionary) -> void:
	top = {"kills": m.get("kills", []), "profit": m.get("profit", [])}
	pilots_total = int(m.get("pilots", pilots_total))
	players_online = int(m.get("online", players_online))
	top_changed.emit()


func _apply_prices(sys: int, offs) -> void:
	if not (offs is Dictionary):
		return
	for g in Game.goods_by_id:
		var k := "%d:%s" % [sys, g]
		Game.market_offsets[k] = float((offs as Dictionary).get(g, 0.0))


# ------------------------------------------------------------------ outgoing
func join(sys: int, docked: bool) -> void:
	if sys == _sys:
		return
	_sys = sys
	if online:
		_send({"t": "join", "sys": sys, "docked": docked})


func send_state(true_pos: Vector3, q: Quaternion, vel: Vector3, shield: float, hull: float, docked: bool, thr: float) -> void:
	if not online or _send_t > 0.0:
		return
	_send_t = 0.2 if docked else maxf(0.1 + _send_t, 0.05)
	_send({"t": "s", "ts": NetTrack.stamp(), "p": [snappedf(true_pos.x, 0.01), snappedf(true_pos.y, 0.01), snappedf(true_pos.z, 0.01)],
		"q": [snappedf(q.x, 0.0001), snappedf(q.y, 0.0001), snappedf(q.z, 0.0001), snappedf(q.w, 0.0001)],
		"v": [snappedf(vel.x, 0.1), snappedf(vel.y, 0.1), snappedf(vel.z, 0.1)], "sh": int(shield), "hu": int(hull), "dk": docked,
		"ship": Game.state.get("ship", "sparrow"), "th": snappedf(thr, 0.01), "pt": Game.paint()})


func send_fire(true_pos: Vector3, dir: Vector3) -> void:
	if not online or _fire_t > 0.0:
		return
	_fire_t = 0.15
	_send({"t": "fire", "ts": NetTrack.stamp(), "p": [snappedf(true_pos.x, 0.1), snappedf(true_pos.y, 0.1), snappedf(true_pos.z, 0.1)],
		"d": [snappedf(dir.x, 0.001), snappedf(dir.y, 0.001), snappedf(dir.z, 0.001)]})


## The other pilots in our system, docked ones too.
func others() -> int:
	return names.size() if online else 0


## A ready-made phrase (Chat.PHRASES) to everybody in our system; false if it was not sent.
func say(phrase: String) -> bool:
	if not online:
		return false
	var ru := Game.lang() == "ru"
	var now := Time.get_ticks_msec()
	_said = _said.filter(func(t): return now - int(t) < SAY_MS)
	if _said.size() >= SAY_MAX:
		Game.notify("Не так часто: подождите пару секунд" if ru else "Not so fast: wait a couple of seconds", "info")
		return false
	_said.append(now)
	_send({"t": "say", "p": phrase})
	Game.notify(("Вы: %s" if ru else "You: %s") % Chat.text(phrase), "chat")
	return true


func send_hit(to: int, dmg: float) -> void:
	if online:
		_send({"t": "hit", "to": to, "dmg": dmg})


func send_died(by: int) -> void:
	if online:
		_send({"t": "died", "by": by})


## The law let us go (a fine, Marta, a pirate base): the relay drops our PvP wanted flag too.
func send_pardon() -> void:
	if online:
		_send({"t": "pardon"})


## Our pirates near us, 10 times a second (a big gang 5 times): [[n, ship, ace, px, py, pz, qx, qy, qz, qw, vx, vy, vz, sh, hu, msh, mhu], ...]
func send_npcs(l: Array) -> void:
	if not online or _npc_t > 0.0:
		return
	_npc_t = 0.1 if l.size() <= 6 else 0.2
	_send({"t": "npc", "ts": NetTrack.stamp(), "l": l})


func send_npc_fire(n: int, true_pos: Vector3, dir: Vector3) -> void:
	if online:
		_send({"t": "npcfire", "ts": NetTrack.stamp(), "n": n, "p": [snappedf(true_pos.x, 0.1), snappedf(true_pos.y, 0.1), snappedf(true_pos.z, 0.1)],
			"d": [snappedf(dir.x, 0.001), snappedf(dir.y, 0.001), snappedf(dir.z, 0.001)]})


## We hit pirate `n` of pilot `owner`; the owner applies the damage.
func send_npc_hit(owner: int, n: int, dmg: float) -> void:
	if online:
		_send({"t": "npchit", "to": owner, "n": n, "dmg": snappedf(dmg, 0.1)})


## Our pirate `n` hit pilot `to`.
func send_pirate_hit(to: int, n: int, dmg: float) -> void:
	if online:
		_send({"t": "phit", "to": to, "n": n, "dmg": snappedf(dmg, 0.1)})


## Our hit on part `i` of the pirate base (co-op: the others apply it to their copy).
func send_base_hit(i: int, dmg: float) -> void:
	if online:
		_send({"t": "bhit", "i": i, "dmg": snappedf(dmg, 0.1)})


func send_npc_die(n: int, by: int, assist: Array, bounty: int, ace: String) -> void:
	if online:
		_send({"t": "npcdie", "n": n, "by": by, "assist": assist, "bounty": bounty, "ace": ace})


func request_where() -> void:
	if online:
		_send({"t": "where"})


## The last SOS if it is fresh (5 minutes), else {}.
func recent_sos() -> Dictionary:
	if sos.is_empty() or Time.get_ticks_msec() - int(sos["ms"]) > 300000:
		return {}
	return sos


func send_distress(sys: int) -> void:
	if online:
		_send({"t": "distress", "sys": sys})


func trade(sys: int, good: String, q: int, sell: bool, stock: int) -> void:
	if online:
		_send({"t": "trade", "sys": sys, "good": good, "q": q, "sell": sell, "stock": stock})


func save_progress() -> void:
	if online:
		var st := Game.state.duplicate(true)
		st["time"] = Game.play_time
		_send({"t": "save", "state": st, "kills": int(Game.state.get("kills", 0)), "profit": maxi(int(Game.state.get("trade_profit", 0)), 0)})


func request_top() -> void:
	if online:
		_send({"t": "top"})


## A newer version is out than this build (APK and exe don't update themselves; a web page may be cached).
func update_available() -> bool:
	if latest == "":
		return false
	var a := latest.split(".")
	var b := str(ProjectSettings.get_setting("application/config/version", "")).split(".")
	for i in maxi(a.size(), b.size()):
		var x := int(a[i]) if i < a.size() else 0
		var y := int(b[i]) if i < b.size() else 0
		if x != y:
			return x > y
	return false


## Where to get it: the APK on Android, the exe on Windows; the web build just reloads the page.
func open_update() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.location.reload()")
	elif OS.get_name() == "Android":
		OS.shell_open("https://maxims.top/space/SpaceAdventures.apk")
	elif OS.get_name() == "Windows":
		OS.shell_open("https://github.com/msveshnikov/space-adventures/releases/latest/download/SpaceAdventures.exe")
	else:
		OS.shell_open("https://github.com/msveshnikov/space-adventures/releases/latest")


func is_wanted(id: int) -> bool:
	return wanted_ids.has(id)
