# Space Adventures (Космические приключения) — концепт-арт и задачи для Claude Code

Источник: диздок «Космический симулятор — диздок» (Claude Docs,
https://claude.ai/artifact/3d9Srbt5t8c1rfb3nUhiX4). Этот файл пересказывает его на языке пайплайна:
питч, рамки прогонов, стилевой блок, промпты для ChatGPT и порядок задач task1–task5.
Решения, принятые сверх диздока, записываются в `decisions.md`.

## 1. Питч

Космический симулятор с видом только из кабины: торговля, гиперпрыжки между звёздными системами,
бои с пиратами, прокачка корабля. Дух классических «торговых» космосимов, но с красивой современной
графикой. Игрок начинает на слабом корабле с одной лазерной пушкой.

Цикл на минуту: взлететь со станции, выбрать на карте систему с выгодной ценой, прыгнуть, долететь от
точки выхода до станции (по пути пираты и астероиды), сесть, продать, купить, улучшить корабль.

Бой полностью в 3D, не аркада и не симуляция: инерция, перераспределение энергии
(щиты / двигатели / оружие), перегрев лазера, захват цели перед выстрелом, самонаводящиеся ракеты.
Поражение — не смерть, а плен: выкуп из банковского счёта, потеря груза и корабля, страховка смягчает удар.

Галактика — 20 систем, генерируются процедурно по номеру (seed), чтобы потом расширять почти бесплатно.
Тип системы (добывающая / промышленная / аграрная) задаёт цены и виден на карте.
Позже — общая галактика по сети, до ~100 игроков: общая экономика, глобальные рейтинги, закон и PvP.

Платформы: Windows (мышь + клавиатура), Web, Android (экранный джойстик, кнопки, ползунок газа,
гироскоп-доводка), телевизор с геймпадом. Деплой: `maxims.top/space`.

## 2. Прогоны (что делаем в каком порядке)

**Прогон 1 — вертикальный срез: «космос, торговля, бой»** (одиночная игра, полностью играбельная).
- Генератор галактики: 20 систем по seed (звезда, 1–4 планеты, станции, пояс астероидов, тип экономики,
  уровень безопасности: центр — мирно, окраины — дикий космос).
- Детально прорабатываются две системы: стартовая **Гелиос** (промышленная, мирная, жёлто-белая звезда,
  планета с материками, кольцевая станция) и соседняя **Кордит** (добывающая, окраина, красный карлик,
  газовый гигант с добывающей станцией, плотный пояс астероидов, пираты).
- Кабина, полёт с инерцией, распределение энергии, лазер с перегревом, захват цели, ракеты, объёмный радар.
- Стыковка со станцией и взлёт; на станции: рынок, верфь улучшений, банк, ремонт/заправка.
- Гиперпрыжок через галактическую карту, дальность прыжка, топливо.
- Пираты трёх классов (старое корыто / рейдер / современный перехватчик), обломки, лут в трюм, награда.
- Поражение = плен: выкуп, потеря груза и корабля, новый стартовый корабль.
- Обучение (5 шагов), локальные сохранения, рейтинги боевой/торговый (локально).
- Управление на всех трёх платформах.

**Прогон 2 — «планеты и люди»**: посадка на твёрдые планеты с космопортом (маяк, вход в атмосферу,
тряска и нагрев, автопосадка как покупка), космопорты с лучшими ценами, квесты 5 типов с диалогами
и портретами персонажей, покупка новых кораблей, страховка, полиция и контрабанда, вывод двигателей
из строя и буксировка трофея, все 20 систем доведены до красоты.

**Прогон 3 — «общая галактика»**: свой сервер-релей (как у Smash Atlas, `wss://severance.lol/...`),
аккаунт без регистрации (имя + секретный ключ устройства, уникальные имена), прогресс на сервере,
общие цены, глобальные рейтинги, игроки видят друг друга, полёты вместе, закон и PvP.

## 3. Стилевой блок

Общий абзац `STYLE` + один из хвостов `SCENE` / `SHEET` / `PORTRAIT` / `UI`.

```
STYLE:
Cinematic sci-fi game concept art for a modern space flight and trading simulator: semi-realistic
painterly rendering with crisp detail, chunky functional "used future" spaceship and station design
with panel lines, greebles, hazard stripes and glowing engines, believable huge scale, no cartoon,
no anime, no photo collage. Deep space backdrop with rich colourful nebulae and dense star fields.
Consistent palette: deep space navy and violet, warm star-gold light, teal-cyan holographic UI and
engine glow, off-white and gunmetal hull, signal-orange accents, pirate red. One strong key light
from the local star with deep shadows and rim light, readable silhouettes, epic but clean and
uncluttered composition.

SCENE: wide cinematic 16:9, no text, no logos, no UI.

SHEET: game-ready 3D model reference sheet: top view, side view, front view and a three-quarter
hero view of the same object, orthographic-like, whole object in frame, neutral dark grey
background, soft studio light, no text, no logos.

PORTRAIT: head-and-shoulders character portrait for a dialogue window, square 1:1, looking slightly
toward the viewer, softly blurred background of <place>, no text.

UI: game UI screen design, 16:9, sleek holographic sci-fi interface: dark translucent glass panels
with thin teal-cyan lines, signal-orange highlights, clean condensed sans-serif headings, readable,
consistent icon style.
```

Последовательность: самая удачная первая картинка (ключевой арт «Гелиос») прикладывается ко всем
следующим запросам с фразой `Keep exactly the same art style as the reference image.`

## 4. Настроения (типы звёзд и тревога)

- **yellow_star**: `Lit by a warm yellow-white sun-like star, golden highlights, calm and inviting.`
- **red_dwarf**: `Lit by a dim swollen red dwarf star, deep crimson and orange light, long dark shadows, gloomy frontier mood.`
- **blue_giant**: `Lit by a blinding blue-white giant star, harsh cold light, sharp shadows, icy cyan highlights.`
- **nebula_outskirts**: `Wild outskirts inside a violet and magenta nebula, haze and dust lanes, dangerous lawless mood.`
- **alarm** (кабина): `Combat alert: red warning lights pulse in the cockpit, sparks, cracked glass corner, tension.`

## 5. Промпты

Каждый промпт = `STYLE` + хвост + текст ниже. В ChatGPT пишем `Generate an image:` в начале.

### 5.1 Сцены (concept/locations/)

1. `helios_key_art` (SCENE + yellow_star) — ключевой арт, генерируется первым:
   `A small battered starter spaceship (wedge-shaped, off-white hull with orange stripes, two glowing
   cyan engines) flies toward a huge rotating ring space station orbiting an Earth-like blue planet
   with green and ochre continents, white cloud swirls and a thin glowing atmosphere. A rectangular
   docking slot with guiding lights is visible in the station hub. Freighters queue to dock, small
   patrol craft circle. The star glares at the edge of frame.`
2. `kordit_asteroid_combat` (SCENE + red_dwarf) — бой в поясе:
   `Dogfight inside a dense asteroid belt around a banded orange gas giant: the player's ship banks
   hard between big cratered asteroids lit from one side, red laser beams cross, a missile trails
   smoke toward a rusty red pirate raider, small debris and ice chunks drift, one asteroid explodes
   into glowing fragments.`
3. `gas_giant_mining_station` (SCENE + red_dwarf) — `A huge banded gas giant with wide icy rings; an
   industrial mining station with long fuel-skimming arms, cranes and cargo containers hangs in orbit,
   ore haulers dock and leave.`
4. `hyperjump` (SCENE + blue_giant) — `A spaceship exits hyperspace: a collapsing tunnel of stretched
   blue-white light behind it, shock ring of particles, a new star system appears ahead with a blue
   giant star and an ice planet.`
5. `cockpit_flight` (SCENE, интерьер) — главная картинка для кабины и HUD:
   `First-person view from inside a compact spaceship cockpit: angled canopy frames, a dashboard with
   a round holographic 3D radar ellipse in the centre showing contacts above and below the plane,
   bars for shield, energy split (shields / engines / weapons), laser heat, speed and missiles; a
   targeting reticle and a lock bracket on a distant enemy ship outside; a planet and station beyond
   the glass. Diegetic cyan holographic displays, worn metal panels, small physical switches.`
   Вариант `cockpit_alarm` = то же + alarm.
6. `station_docking` (SCENE + yellow_star) — `View from the cockpit approaching the rotating docking
   slot of a big space station: the slot glows with green and red guide lights, the station surface
   rotates around, traffic lights blink, scale is huge.`
7. `spaceport_landing` (SCENE + yellow_star, прогон 2) — `A spaceship descends over a rocky planet
   surface toward a spaceport: landing pads with a pulsing beacon tower, a compact sci-fi city of
   domes and towers, mountains and a sea on the horizon, other ships taking off.`
8. `atmosphere_entry` (SCENE, прогон 2) — `A spaceship enters a planet atmosphere too fast: the nose
   and hull glow orange-white with plasma, flame trails, shaking, clouds below, the curve of the
   planet.`
9. `nebula_outskirts_system` (SCENE + nebula_outskirts) — `A lawless frontier system: a dim star seen
   through violet nebula, a ramshackle pirate outpost built from old hulls, wrecks drifting, a few
   predatory ships with red lights.`

### 5.2 Объекты для моделей (concept/empty/ — «пустые», без кораблей и людей)

- `planet_types` (SHEET-вариант, `a sheet of 8 planets side by side on black space`): `Earth-like
  with continents and oceans, desert ochre world, ice world with cracks, volcanic world with glowing
  lava rivers, ocean world with archipelagos, toxic green-yellow cloud world, banded orange gas giant
  with rings, blue-teal gas giant with storms. Each different in colour and surface.`
- `station_ring` (SHEET) — `A big rotating ring space station: central hub with a rectangular
  docking slot, four spokes, habitat ring with windows, solar panels, antennas, hazard stripes.`
- `station_mining` (SHEET) — `An industrial mining and refinery station with long arms, ore
  containers, cranes, flare stack, docking slot.`
- `asteroids_set` (SHEET-вариант, `a sheet of 12 different asteroids and debris chunks on black`):
  `rocky cratered, metallic veined, icy with frost, dark carbon, reddish iron; irregular potato
  shapes, deep craters, lit from one side; plus wreck debris pieces.`

### 5.3 Корабли (concept/characters/, SHEET)

- `ship_sparrow` — стартовый корабль игрока «Воробей»: `small wedge-shaped starter ship, off-white
  hull with signal-orange stripes, cockpit canopy at the front, two cyan engines, one small laser
  under the nose, slightly battered.`
- `pirate_class3_hulk` — `old rusty pirate ship made from a converted hauler: patched plates, mismatched
  parts, red paint, smoking engine, crude twin guns.`
- `pirate_class4_raider` — `aggressive pirate raider: angular dark gunmetal hull with red markings,
  forward-swept wings, four guns, missile pods.`
- `pirate_class5_interceptor` — `modern sleek pirate interceptor: matte black, sharp blade shape, red
  glowing lines, powerful engines.`
- `trader_freighter` — `bulky civilian freighter: long spine with cargo containers, cabin at the
  front, big engines, yellow and white livery.`
- `police_patrol` — `Confederation police patrol ship: blue and white livery, light bar, sturdy
  medium fighter, emblem shape without text.`
- (прогон 2) `ship_cobra_trader`, `ship_falcon_fighter`, `ship_atlas_heavy` — покупные корабли:
  средний торговец, быстрый истребитель, тяжёлый грузовой.

### 5.4 Персонажи для диалогов (concept/characters/, PORTRAIT)

- `npc_instructor` — `seasoned female flight instructor in her 50s, short grey hair, scar on cheek,
  orange flight jacket; background: station hangar.`
- `npc_trader` — `cheerful station commodity trader, middle-aged man with a tablet and headset;
  background: bustling market hall with holographic price boards.`
- `npc_pirate_captain` — `menacing pirate captain, red bandana, cybernetic eye, scarred armour;
  background: dark pirate ship bridge.` (экран плена)
- `npc_police` — `Confederation police officer in blue-white armoured uniform, helmet visor up,
  stern; background: patrol ship cockpit.`
- (прогон 2) `npc_bar_owner`, `npc_smuggler`, `npc_scientist`, `npc_merchant_captain`.

### 5.5 Интерфейс (concept/ui/, UI)

- `title_screen` — `title screen with the big glowing title "SPACE ADVENTURES", menu items "PLAY",
  "SETTINGS", "EXIT", the key art ship and planet in the background.`
- `galaxy_map` — `galaxy map with 20 star systems as glowing dots connected by jump lanes, coloured
  icons for mining / industrial / agricultural economy, a jump range circle around the current
  system, a side panel with system info and last known prices.`
- `market` — `station commodity market: table of goods (iron, uranium, titanium, electronics,
  machinery, medicine) with buy/sell price, trend arrows, quantity slider, cargo hold bar, credits.`
- `shipyard` — `ship upgrades screen: hologram of the ship in the centre, upgrade cards around it
  (engine, hyperdrive range, shields, laser, homing missiles, cargo hold), prices and level pips.`
- `dialogue` — `dialogue window: character portrait on the left, speech text, 3 answer choices,
  quest reward card.`
- `captured` — `defeat screen: "CAPTURED BY PIRATES", ransom amount, lost cargo and ship list,
  insurance payout, button "Continue".`
- `bounties` (0.2.43) — вкладка «Награды»: к промпту приложены концепт верфи (стиль) и скриншот старой вкладки;
  шапка с офицером полиции и суммой к получению, два ранга, шесть плиток статистики, карточки «Wanted» с пиратскими
  кораблями и ценой по зонам, рейтинг галактики.
- `bank` и `services` (0.2.44) — вкладки «Банк» и «Ремонт и топливо»: к промпту приложены концепт «Наград» (стиль)
  и скриншоты старых вкладок; банк — шапка с сотрудницей банка и дверью хранилища, карточки «наличные на борту» /
  «на счёте», итог с полосой и риск выкупа, панели «положить» / «снять» с чипами сумм; док — шапка с механиком,
  карточка «обслужить всё» с чек-листом готовности, карточки корпуса, топлива и ракет, полоса сводки цен. Отдельным
  кадром — два квадратных портрета (`bank_services_portraits.png`) для игры.

## 6. Задачи

Порядок пайплайна, адаптированный к космосу (уровни = звёздные системы, собираются в Godot из JSON):

| Файл | Что делает |
|---|---|
| `task1.md` | Окружение: станции (кольцевая, добывающая), стыковочный шлюз, набор астероидов и обломков, маяки, контейнеры, текстуры планет (numpy) и шейдер-заготовки, скайбоксы туманностей |
| `task2.md` | Корабли: «Воробей» + 3 класса пиратов + торговец + полиция, кабина изнутри (приборная панель, стойки фонаря), анимации шасси/створок, точки двигателей и орудий |
| `task3.md` | Пустые системы: генератор галактики по seed (20 систем) → `galaxy.json` + `system_<id>.json` (звезда, планеты, станции, пояса, точки выхода из прыжка, маяки, зоны безопасности), рендеры Гелиоса и Кордита |
| `task4.md` | Населённость: трафик торговцев, патрули, пиратские засады по уровню опасности, поля обломков, экономика систем (базовые цены по типу) → `population` в тех же JSON |
| `task5.md` | Игра в Godot: полёт и бой, кабина и HUD, станция (рынок, верфь, банк), гиперпрыжок, пираты-ИИ, плен, обучение, сохранения, управление на всех платформах, звук и музыка, автотест, сборки и деплой |

Тексты задач — в отдельных файлах `task1.md`–`task5.md`.
