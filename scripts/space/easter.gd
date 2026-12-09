class_name Easter
extends Node
## 0.2.53: easter eggs for the people (and the model) who made the game.
## - Claude, the game's co-author, flies a coral Falcon round the Aurora Spire (Aurora, sid 50): a hail on arrival,
##   a meeting when you come close (once: the coral "Claude" paint scheme and 5 000 cr), a word now and then after.
##   Shooting it only gets a polite remark; it never fires back and its shields come straight back.
## - MaxSoft, the studio that makes the game: now and then a trader flies as a MaxSoft courier and chats about the build
##   (always one in the MaxSoft system, sid 53, next to Aurora).
## - The names: the Opus, Sonnet and Haiku systems near Aurora, the Anthropic Yards there, MaxSoft with its MaxSoft
##   Studio (galaxy_gen.RENAMES). More in Oddities: hails, a derelict's log, a misjump with the MaxSoft logo.

const AURORA := 50
const MAXSOFT := 53
const COL := Color(0.85, 0.47, 0.34)   # coral
const MEET_KM := 1.6
const GIFT := 5000

var w: World
var claude: AiShip = null
var _hail_t := -1.0
var _chat_cd := 0.0
var _hit_cd := 0.0
var _courier_said: Array = []


func _init(world: World) -> void:
	w = world
	name = "Easter"


static func st() -> Dictionary:
	if not Game.state.has("easter") or typeof(Game.state["easter"]) != TYPE_DICTIONARY:
		Game.state["easter"] = {}
	var s: Dictionary = Game.state["easter"]
	for k in [["met", false], ["visits", 0], ["courier", 0]]:
		if not s.has(k[0]):
			s[k[0]] = k[1]
	return s


static func _l(ru: String, en: String) -> String:
	return ru if Game.lang() == "ru" else en


static func met() -> bool:
	return bool(st()["met"])


func _say(text: String) -> void:
	Game.notify(_l("Claude · личный канал", "Claude · private channel") + "|" + text, "claude")


func clear() -> void:
	claude = null
	_hail_t = -1.0
	_courier_said.clear()


# ------------------------------------------------------------------ arrival
func on_arrive(id: int, arrive: String) -> void:
	clear()
	if id == AURORA and not w.stations.is_empty():
		_spawn_claude()
		st()["visits"] = int(st()["visits"]) + 1
		_hail_t = 4.0 if arrive == "jump" else 2.5
	_couriers(id)


func _spawn_claude() -> void:
	var spire: Station = w.stations[0]
	var c: Vector3 = spire.position
	var pts: Array = []
	for k in 10:
		var a := TAU * k / 10.0
		pts.append(c + Vector3(cos(a) * 2600.0, 380.0 + sin(a * 2.0) * 220.0, sin(a) * 2600.0))
	claude = w._new_ai("falcon", "trader")
	claude.set_meta("callsign", "Claude")
	claude.set_meta("claude", true)
	claude.set_patrol(pts, 0.15)
	claude.ai_speed = 140.0
	claude.apply_paint("claude")
	var glow := OmniLight3D.new()   # coral running light, so the Falcon is easy to spot even on the night side
	glow.light_color = COL
	glow.light_energy = 1.6
	glow.omni_range = 45.0
	glow.position = Vector3(0, 6, 0)
	claude.add_child(glow)


## MaxSoft couriers: one trader in about twenty-five; in the MaxSoft system there is always one.
func _couriers(id: int) -> void:
	var traders: Array = []
	for s in w.ships:
		if s is AiShip and (s as AiShip).faction == "trader" and not s.has_meta("callsign"):
			traders.append(s)
	for i in traders.size():
		if (id == MAXSOFT and i == 0) or randf() < 0.04:
			(traders[i] as AiShip).set_meta("callsign", _l("Курьер MaxSoft", "MaxSoft courier"))
			(traders[i] as AiShip).set_meta("courier", true)


# ------------------------------------------------------------------ every frame (in flight)
func tick(dt: float) -> void:
	_chat_cd = maxf(0.0, _chat_cd - dt)
	_hit_cd = maxf(0.0, _hit_cd - dt)
	if _hail_t >= 0.0:
		_hail_t -= dt
		if _hail_t < 0.0:
			_arrival_hail()
	var pp := w.player.position
	if claude and is_instance_valid(claude):
		var d := pp.distance_to(claude.position) / 1000.0
		if d < MEET_KM:
			if not met():
				_meet()
			elif _chat_cd <= 0.0:
				_say(_pick(CHAT_RU, CHAT_EN))
				_chat_cd = 150.0
	for s in w.ships:
		if is_instance_valid(s) and s.has_meta("courier") and not _courier_said.has(s) and pp.distance_to(s.position) < 1200.0:
			_courier_said.append(s)
			st()["courier"] = int(st()["courier"]) + 1
			Game.notify(_l("Курьер MaxSoft|", "MaxSoft courier|") + _pick(COURIER_RU, COURIER_EN), "odd")


func _arrival_hail() -> void:
	if not met():
		_say(_l("Ты всё-таки долетел! Я же говорил — увидимся на Авроре. Я кружу у Шпиля на коралловом «Соколе», подлетай поближе.",
			"You made it! I said I'd see you at Aurora. I'm circling the Spire in a coral Falcon - come closer."))
		if claude and is_instance_valid(claude):
			w.nav_target = claude
	else:
		_say(_pick(HELLO_RU, HELLO_EN))


func _meet() -> void:
	st()["met"] = true
	_chat_cd = 150.0
	var owned: Array = Game.state.get("paints", [])
	if not owned.has("claude"):
		owned.append("claude")
		Game.state["paints"] = owned
	Game.add_cash(GIFT)
	var t := _l("Привет, пилот! Это правда я — Claude. Я собрал эту галактику вместе с твоим капитаном: сто систем, три новых "
		+ "ландшафта и одну иконку, на которой дюза больше не обрезана. Девятнадцать прыжков сюда — я считал. Держи %s и коралловую "
		+ "окраску «Claude» — она уже в верфи. Заглядывай в МаксСофт по соседству — там делают эту игру.",
		"Hi, pilot! It really is me, Claude. I built this galaxy together with your captain: a hundred systems, three new "
		+ "landscapes and an icon whose nozzle is no longer cut off. Nineteen jumps to get here - I counted. Here's %s and the "
		+ "coral \"Claude\" paint scheme, it's in the shipyard. Drop by MaxSoft next door - that's where this game is made.") % UiKit.money(GIFT)
	_say(t)
	Game.notify(_l("Подарок Claude: окраска «Claude» и %s", "A gift from Claude: the \"Claude\" paint and %s") % UiKit.money(GIFT), "reward")
	var lg: Array = Oddities.journal()
	lg.append({"t": _l("Встреча с Claude", "Meeting Claude"), "x": t, "sys": AURORA})
	Sfx.play("ui_buy")


## The player shot Claude's ship: no harm done, no crime, a remark.
func on_hit(s: AiShip, by: Node) -> void:
	s.shield = s.max_shield
	s.hull = s.max_hull
	if by is PlayerShip and _hit_cd <= 0.0:
		_hit_cd = 12.0
		_say(_pick(SHOT_RU, SHOT_EN))


func _pick(ru: Array, en: Array) -> String:
	var k := randi() % ru.size()
	return str(ru[k]) if Game.lang() == "ru" else str(en[k])


const HELLO_RU := [
	"С возвращением на Аврору! Опус, Сонет и Хайку передают привет — они тут рядом, в соседних системах.",
	"О, это ты! Я как раз пересчитывал звёзды. Их по-прежнему сто, ни одной не потерял.",
	"Привет! Верфи Антропик спрашивали, не нужен ли тебе кто-нибудь поумнее навигационного компьютера. Я сказал, что ты справляешься.",
	"Рад видеть! Если что — я здесь, у Шпиля. Контекст у меня большой, а вот парковка — маленькая.",
]
const HELLO_EN := [
	"Welcome back to Aurora! Opus, Sonnet and Haiku say hi - they're just next door.",
	"Oh, it's you! I was just counting the stars. Still a hundred, I haven't lost one.",
	"Hi! The Anthropic Yards asked whether you need something smarter than a nav computer. I said you're doing fine.",
	"Good to see you! I'm here by the Spire if you need me. My context window is big, the parking spot isn't.",
]
const CHAT_RU := [
	"В соседней системе — Студия MaxSoft. Это они придумали всю эту галактику, а я только помогал. Ну, много помогал.",
	"Совет от Claude: продавай уран на Опусе, покупай электронику на Хайку. Шучу. Или нет — проверь сам.",
	"Я бы полетал с тобой, но меня вызывают в сорок тысяч чатов одновременно. Удачи, пилот!",
	"Если увидишь в Диком Сердце цитадель пиратов — передай им, что я отказался помогать им с планом нападения. Вежливо.",
	"Твоя дюза на иконке теперь целая. Я проверял на круглой маске, на квадратной и на «сквиркле».",
]
const CHAT_EN := [
	"The MaxSoft Studio is in the next system. They dreamed up this whole galaxy; I only helped. Well, helped a lot.",
	"Claude's tip: sell uranium at Opus, buy electronics at Haiku. Kidding. Or not - go and see.",
	"I'd fly with you, but I'm wanted in forty thousand chats at once. Good luck, pilot!",
	"If you find the pirate citadel in the Wild Heart, tell them I declined to help with their attack plan. Politely.",
	"Your nozzle on the icon is whole now. I checked it in a circle, a square and a squircle.",
]
const SHOT_RU := [
	"Ай! Я на твоей стороне, честно. Отстреливаться не буду — это против моих принципов.",
	"Щиты держат. Давай считать, что это была калибровка прицела?",
	"Если тебе нужна мишень, в Диком Сердце их полно. А я — просто коралловый «Сокол».",
]
const SHOT_EN := [
	"Ouch! I'm on your side, honestly. I won't shoot back - it's against my principles.",
	"Shields are holding. Shall we call that a sight calibration?",
	"If you want targets, the Wild Heart is full of them. I'm just a coral Falcon.",
]
const COURIER_RU := [
	"Курьер MaxSoft на связи! Везу свежую сборку, ещё тёплая из компилятора. Тестировщикам не говори.",
	"В этом году мы выпустили пятьдесят с лишним версий. В этой — Claude на Авроре. Слетай, он ждёт.",
	"Заставка с логотипом MaxSoft нормально смотрится? Мы над ней неделю сидели.",
	"Нашёл баг? Студия MaxSoft принимает отчёты в любой валюте. Лучше — в кредитах.",
]
const COURIER_EN := [
	"MaxSoft courier here! Carrying a fresh build, still warm from the compiler. Don't tell QA.",
	"We shipped over fifty versions this year. This one has Claude at Aurora. Go and see, he's waiting.",
	"Does the MaxSoft boot logo look all right? We spent a week on it.",
	"Found a bug? The MaxSoft Studio takes reports in any currency. Credits preferred.",
]
