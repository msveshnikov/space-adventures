# Space Adventures (Космические приключения)

Космический симулятор с видом из кабины: торговля, гиперпрыжки между 20 процедурными звёздными системами,
бои с пиратами, прокачка корабля. Godot 4.7 + ассеты, сгенерированные Python-скриптами в Blender.

**Играть:** https://maxims.top/space/ · Android: https://maxims.top/space/SpaceAdventures.apk ·
Windows: https://github.com/msveshnikov/space-adventures/releases/latest/download/SpaceAdventures.exe

## Как играть

Старт — пристыкованным к «Вратам Гелиоса». Инструктор проведёт за 5 шагов: взлёт → маяк → учебная мишень →
гиперпрыжок в Кордит → продажа машин. Дальше — торговля (руду из добывающих систем — в промышленные, машины —
обратно), охота на пиратов (награды выплачивают на станциях), улучшения на верфи. Поражение — плен: выкуп 30% денег,
груз и корабль теряются, игрок получает новый «Воробей».

| Действие | ПК | Геймпад | Телефон |
|---|---|---|---|
| Поворот | мышь (виртуальный джойстик от центра) или стрелки | левый стик (тангаж/крен), правый стик X (рыскание) | джойстик слева (+ наклон телефона — доводка) |
| Крен | A / D | левый стик X | подмешивается к повороту |
| Газ | W / S | крестовина вверх/вниз | ползунок у правого края |
| Огонь | ЛКМ / Пробел | правый триггер | ОГОНЬ |
| Ракета (нужен захват) | ПКМ / R | правый бампер | РАКЕТА |
| Следующая цель | T | левый бампер | ЦЕЛЬ |
| Маршевый ускоритель | J | A | МАРШ |
| Гиперпрыжок | H (цель выбирается на карте) | Y | ПРЫЖОК |
| Карта галактики | M / Tab | Back | КАРТА |
| Стыковка (компьютер или диспетчер у шлюза) | F | X | СТЫКОВКА |
| Энергия в щиты / двигатели / оружие | 1 / 2 / 3 (4 — сброс) | крестовина влево / вправо, B | — |
| Пауза | Esc / P | Start | II |

Захват цели: держите цель в прицеле ~1 с (у «Перехватчика» 1.5 с) — рамка сожмётся и покраснеет. Кружок — точка
упреждения для лазера. Лазер перегревается. Стыковка вручную: влететь во вращающуюся щель вдоль оси (у шлюза
включается помощь по крену); в 3 км перед щелью кнопка «Стыковка» вызывает диспетчера; стыковочный компьютер
(верфь) ведёт корабль от 20 км.

## Мультиплеер (общая галактика)

При первом «Играть» игра спрашивает позывной пилота (или «Играть офлайн»; переключатель — в настройках).
Аккаунт = позывной + секретный ключ устройства (`user://account.json`), прогресс хранится на сервере и
подтягивается на любом устройстве с тем же ключом. Комната — звёздная система: другие пилоты видны с именами
(на радаре — голубые), их выстрелы видны, попадания по ним засчитываются у владельца корабля. Закон: напал на
мирного пилота в центре или на окраине — розыск (красная метка «[РОЗЫСК]», полиция атакует, за сбитие —
награда 2500 кр). Рынок общий: сделки одних пилотов двигают цены для всех, цены восстанавливаются (полураспад 15 мин).
Рейтинги (сбитые пираты, прибыль) — вкладка «Розыск» на станции.

Сервер: `server/relay.js` (Node 22+, `ws`, встроенный `node:sqlite`), выкладка `bash server/deploy.sh` —
служба `space-relay` на 127.0.0.1:8092, nginx `wss://severance.lol/space-ws`, данные в `~/space-relay/data`.
Отладка: `-- --server=ws://127.0.0.1:8092`, `--offline`; проверка двумя клиентами —
`godot --path . -- --fresh --pilot=ТестА --mptest=A` и через 4 с `... --pilot=ТестБ --mptest=B`
(B стреляет в A → у A падает щит, B в розыске; кадры `renders/game/mp_*.png`; потом удалить тестовые аккаунты).
Тестовые режимы (`--autotest`, `--shots`, `--pilot`) пишут сохранение в `user://save_test.json`.

## Godot (task5)

```
godot --path .                                   # игра
godot --path . -- --autotest --fresh             # автотест всего цикла -> renders/game/at_*.png, autotest.log
godot --path . --resolution 1600x720 --rendering-method gl_compatibility --rendering-driver opengl3 -- --autotest --fresh --touch --lang=en
godot --path . -- --shots --system=1             # кадры системы (станция, планета, точка прыжка, пояс)
godot --path . -- --autotest --docktest          # трасса автопилота стыковки
```

Флаги: `--fresh` (без сохранения), `--system=N`, `--touch`, `--lang=en|ru`. Сборки и выкладка — AGENTS.md.
Код: `scripts/game.gd` (данные, состояние, рынок, сохранения, управление, строки), `scripts/space/*` (мир, станции,
планеты, пояса, корабли, ИИ, снаряды, эффекты), `scripts/ui/*` (HUD, станция, карта, экраны, экранное управление),
`shaders/*` (планета, облака, атмосфера, кольца, выхлоп), `scripts/autotest.gd`.

- Исходный диздок: «Космический симулятор — диздок» (Claude Docs) — https://claude.ai/artifact/3d9Srbt5t8c1rfb3nUhiX4
- Пайплайн и промпты: [Space Adventures — концепт-арт и задачи для Claude Code.md](Space%20Adventures%20—%20концепт-арт%20и%20задачи%20для%20Claude%20Code.md)
- Задачи прогона 1 (вертикальный срез «космос, торговля, бой»): task1.md … task5.md — выполнять по порядку,
  каждую в отдельной сессии Claude Code («сделай task1.md»).
- Решения: decisions.md · проблемы: issues.md · отчёты: report_taskN.md

## Инструменты

- Blender 5.2: `C:\Program Files\Blender Foundation\Blender 5.2\blender.exe`
- Godot 4.7.2: `C:\Users\msves\OneDrive\Рабочий стол\Godot_v4.7.2-stable_win64.exe`

## Папки

```
concept/      концепт-арт из ChatGPT (locations, empty, characters, ui) — .gdignore
concept_art/  дополнительные референсы — .gdignore
blender/scripts/  генераторы ассетов
assets/       glTF, текстуры, JSON систем и экономики, звук
renders/      превью и контактные листы — .gdignore
build/        сборки — .gdignore
```

## Rebuild

Порядок: текстуры → планеты/небо → станции → пропсы → проверка стиля. Blender = `"C:\Program Files\Blender Foundation\Blender 5.2\blender.exe"`.

```
python blender/scripts/make_textures.py            # обшивка, полосы, окна, солнечные панели, породы, спрайты солнца (~15 с)
python blender/scripts/make_planets.py             # 8 типов x 2 варианта, 4 карты облаков, 2 кольца (~4 мин, 6 процессов)
python blender/scripts/preview_planets.py          # renders/previews/planets_sheet.jpg
python blender/scripts/make_sky.py                 # 4 панорамы неба 4096x2048 (~1 мин)
blender -b --factory-startup -P blender/scripts/build_stations.py -- [--only ring,mining] [--no-render]
blender -b --factory-startup -P blender/scripts/build_props.py -- [--only asteroids,chips,wrecks,small] [--no-render]
blender -b --factory-startup -P blender/scripts/style_check.py   # renders/style_check_*.png (нужны stations.blend и props.blend)
```

Корабли и кабина (task2):

```
python blender/scripts/make_textures.py --only damage   # маска повреждений + подпалины
blender -b --factory-startup -P blender/scripts/build_ships.py -- [--only sparrow,police,pirate_hulk,pirate_raider,pirate_interceptor,trader] [--no-render]
blender -b --factory-startup -P blender/scripts/build_cockpit.py -- [--no-render]
python blender/scripts/ship_sheets.py                   # ship_<id>_sheet.jpg (4 вида + концепт), ships_lineup.jpg
```

Галактика и системы (task3):

```
python blender/scripts/galaxy_gen.py [--seed 1977] [--count 20]   # assets/levels/galaxy.json + system_<id>.json
python blender/scripts/galaxy_map.py                               # renders/galaxy_map.png (схема для экрана карты)
blender -b --factory-startup -P blender/scripts/build_system.py -- --id 0 --id 1   # renders/system_<id>_*.png
```

Экономика, население, эффекты (task4) — строго после galaxy_gen.py (каждый шаг дописывает system_<id>.json):

```
python blender/scripts/economy_gen.py     # economy.json, economy.md, блок market в системах
python blender/scripts/populate.py        # блок population в системах, ai.json, tutorial.json
python blender/scripts/make_fx.py         # текстуры эффектов (assets/textures/fx), описание — fx.md
blender -b --factory-startup -P blender/scripts/populate_render.py   # renders/populated_*.png
```

Внимание: `build_stations.py --only X` перезаписывает `blender/stations.blend` только станцией X — для style_check собирать обе.

### Ассеты task1

| Файл | Что | Треугольники LOD0/1/2 |
|---|---|---|
| assets/architecture/station_ring.gltf | кольцевая станция Ø ~1 км, шлюз 90×40×200 м | 22.5k / 7.3k / 0.6k |
| assets/architecture/station_mining.gltf | добывающая станция ~900 м | 13.2k / 5.6k / 1.0k |
| assets/props/asteroids.gltf | 16 астероидов (радиус ~10 м, масштаб задаёт система) | 2.9k / 0.9k / 0.2k |
| assets/props/rock_chips.gltf | 8 мелких осколков (радиус 1 м) | ~100 |
| assets/props/wreck_*.gltf | обломки: panel, engine, truss, wing | |
| assets/props/cargo_container, nav_beacon, pirate_beacon, jump_buoy, training_drone | мелкие объекты | |
| assets/textures/*_{albedo,normal,orm,emit}.png | тайлящиеся наборы | |
| assets/textures/planets/ | `<тип>_<v>_albedo.png`, `_data.png` (R высота, G шероховатость, B свечение), `clouds_0..3`, `ring_0..1` | |
| assets/textures/sky/sky_{yellow,red,blue,nebula}.png | панорамы неба (equirect) | |
| assets/textures/fx/ | sun_glow, sun_rays, flare_ring, flare_hex, soft_dot | |

### Ассеты task2

| Файл | Корабль | Треугольники LOD0/1/2 |
|---|---|---|
| assets/ships/sparrow.gltf | «Воробей», 14 м | 1.9k / 0.8k / 0.24k |
| assets/ships/police.gltf | патруль Конфедерации, 20 м | 1.9k / 0.8k / 0.24k |
| assets/ships/pirate_hulk.gltf | «Корыто», класс 3, 22 м | 2.3k / 0.9k / 0.28k |
| assets/ships/pirate_raider.gltf | «Рейдер», класс 4, 18 м | 2.0k / 0.8k / 0.24k |
| assets/ships/pirate_interceptor.gltf | «Перехватчик», класс 5, 16 м | 1.5k / 0.6k / 0.18k |
| assets/ships/trader.gltf | грузовик, 60 м | 4.9k / 2.1k / 0.64k |
| assets/ships/cockpit_sparrow.gltf | кабина изнутри, экраны `SCREEN_*` | 0.7k |

Характеристики кораблей — ships_list.md. Узлы и правила — decisions.md («Решения task2»).

Узлы станций: `DOCK_slot` (центр устья шлюза, −Z Godot смотрит наружу), `DOCK_pad` (точка стоянки внутри),
`LIGHT_dock_0..2`, `*-colonly` (боксы коллизии, щель шлюза открыта). Материалы `hull` и `livery` Godot перекрашивает
по данным системы; `EMIT_*` светятся всегда, `EMITANIM_*` мигают кодом (огни шлюза, маяки).

## Формат данных систем (assets/levels)

Оси внутри системы = Godot: метры, +Y вверх, звезда в начале координат. Ориентация узла — `forward` (его −Z:
куда смотрит устье шлюза / куда смотрит корабль на метке) и `up` → `Basis.looking_at(forward, up)`.
Карта галактики — световые годы, x вправо, y вниз (как экран).

`galaxy.json`: `seed`, `start_system`, `start_station`, `systems[]` (id, name_en, name_ru, map_pos, star, economy,
economy_ru, security 0/1/2 + security_id core/frontier/wild, planets, stations, belt, file), `lanes[]` ([a, b, ly] для
пар ≤ 12 св. лет; прыжок «Воробья» 10).

`system_<id>.json`:
- `lighting`: star (yellow/red/blue/white), sky (панорама), light_color/energy, ambient_color/energy, sky_energy,
  star_radius (видимый радиус, м), glow.
- `planets[]`: id, name_en/ru, type (terran, desert, ice, volcanic, ocean, toxic, gas_orange, gas_blue), texture
  (`planets/<type>_<v>` → `_albedo.png` + `_data.png`), hue_shift, clouds (−1 = нет, иначе clouds_N), ring (−1/0/1),
  radius, position, axial_tilt, rotation_period (с), atmosphere, solid, spaceport (+ spaceport_latlon — прогон 2).
- `stations[]`: id, name_en/ru, kind (ring/mining), model, planet, position, forward/up (ось вращения = forward,
  щель шлюза смотрит по forward), spin_deg_s, hull_tint, livery, services (market, shipyard, repair, bank, bounty,
  price_digest, black_market).
- `asteroid_fields[]`: kind belt, center, normal (толщина вдоль normal), radius, thickness, count, seed, size
  [мин, макс диаметр, м], mix (доли пород stone/iron/carbon/metal/ice). Астероиды расставляются тем же PRNG
  (mulberry32 из galaxy_gen.py) по seed поля — см. `field()` в build_system.py.
- `markers[]`: kind + id + position (+ forward): `jump_in`, `station_approach_<n>` (5 км перед шлюзом, смотрит на
  станцию), `nav_beacon_<n>`, `pirate_ambush_<n>`, `tutorial_*` (только Гелиос: undock, beacon, target, jump).
- `trade_lanes[]` (точки jump_in → середина → подлёт), `patrol_routes[]` (кольцо из 6 точек у станции, loop).
- `security`, `pvp_allowed`, `police_level`, `pirate_level` (0..1), `tutorial` (Гелиос: шаги и цель прыжка).

### Экономика и население (task4)

- `economy.json`: `goods[]` (id, name_en/ru, base, category, legal), `factors` (множитель цены по типу экономики),
  `rules` (колебание, влияние сделок, возврат к норме, запасы, границы, спред — формулы текстом), `services`
  (топливо cr/св. год, ремонт, ракета, сводка цен, страховка), `bounty` (по классу пиратов × безопасность),
  `start` (стартовые деньги и груз), `defeat` (выкуп и потери при плене), `upgrades[]` (уровни и цены).
  Таблицы и лучшие рейсы — economy.md.
- В `system_<id>.json` → `market`: `goods.{id}` = price (база системы), buy (станция продаёт), sell (станция
  покупает), stock, illegal (оружие запрещено в центре), phase (фаза колебания); `fuel_cr_per_ly`, `black_market`.
- `population`: `traffic[]` (грузовики: lane, station, start_t 0..1 — где на пути, speed, dock_wait_s, livery),
  `police[]` (route, start_t, group), `pirates` (on_arrival_chance, per_minute_chance, in_belt_bonus, max_groups,
  cooldown_s, spawn_markers, spawn_distance_km, groups[] {id, ships[], weight}, bounty_mult, police_response_s),
  `set_dressing[]` (model, position, rotation_deg, spin_deg_s — обломки у засад, маяки, буи у точки выхода),
  `fx[]` (огни шлюза, факел, пыль пояса, космическая пыль).
- `ai.json`: поведение по типу корабля (style, engage_km, flee_hull, aim_skill, uses_missiles), лут (контейнеры
  по классам, тонн в контейнере, веса товаров), группы пиратов с весами по безопасности.
- `tutorial.json`: 5 шагов (undock, beacon, target, jump, sell) с текстами инструктора ru/en, условиями завершения,
  маркерами, подсказками управления; пираты выключены до конца обучения; награда 1000 cr.
