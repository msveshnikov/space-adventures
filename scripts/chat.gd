class_name Chat
extends RefCounted
## Ready-made phrases for the pilots in our system (0.2.62). Only the phrase id goes over the net (Net.say), everybody
## reads it in the language of their own game. There is no free text, so nothing to moderate.
## New phrases can be added at any time: the relay passes on any id of 2-12 small letters, a game that does not know it
## shows nothing. Never change the meaning of an id that has been released.

const PHRASES := [
	["hello", "Привет!", "Hello!"], ["follow", "Лети за мной", "Follow me"], ["help", "Помоги!", "Help me!"],
	["yes", "Да", "Yes"], ["coming", "Лечу к тебе", "On my way"], ["attack", "Атакуем вместе", "Attack together"],
	["no", "Нет", "No"], ["wait", "Подожди меня", "Wait for me"], ["peace", "Не стреляй!", "Don't shoot!"],
	["thanks", "Спасибо!", "Thank you!"], ["great", "Отлично!", "Well done!"], ["bye", "Пока!", "Bye!"],
]


static func text(id: String) -> String:
	for p in PHRASES:
		if p[0] == id:
			return p[1] if Game.lang() == "ru" else p[2]
	return ""
