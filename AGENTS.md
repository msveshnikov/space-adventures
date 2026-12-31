# AGENTS.md — Space Adventures (Космические приключения)

## Где что лежит

| Что | Где |
|---|---|
| Исходный диздок (спецификация) | Claude Docs «Космический симулятор — диздок»: https://claude.ai/artifact/3d9Srbt5t8c1rfb3nUhiX4 |
| Пайплайн, промпты, задачи | `Space Adventures — концепт-арт и задачи для Claude Code.md`, `task1.md`…`task5.md`, `report_task*.md` |
| Решения / проблемы | `decisions.md`, `issues.md` |
| Репозиторий | https://github.com/msveshnikov/space-adventures (публичный) |
| Веб-версия | https://maxims.top/space/ (сервер `ubuntu@severance.lol:/var/www/maxims/space/`) |
| APK | https://maxims.top/space/SpaceAdventures.apk |
| itch.io | https://extender777.itch.io/space-adventures (game id 5506892, правка: https://itch.io/game/edit/5506892); обложка `store/itch/cover_630x500.png` |
| Windows exe | https://github.com/msveshnikov/space-adventures/releases/latest/download/SpaceAdventures.exe |
| Портал | maxims.top (исходник `C:\My-progs\Godot\maxims\index.html`, карточка «Space Adventures») |
| Концепт-арт | `concept/` (ChatGPT, чат «Generate Space Art») |
| Мультиплеер | `server/relay.js` → `bash server/deploy.sh` (служба `space-relay`, `wss://maxims.top/space-ws`), клиент `scripts/net.gd`; статистика: `ssh ubuntu@severance.lol 'node ~/space-relay/stats.js 7'` |
| Сохранения | `user://save.json`, `user://account.json`, `user://settings.json` (Windows: `%APPDATA%\Godot\app_userdata\Space Adventures\`) |

## Инструменты

- Godot 4.7.2: `C:\My-progs\Godot\Godot_v4.7.2-stable_win64.exe`
- Blender 5.2: `C:\Program Files\Blender Foundation\Blender 5.2\blender.exe`
- Python 3.12 + numpy/scipy/Pillow (текстуры, планеты, небо, звук), ffmpeg (OGG)
- GitHub CLI: `C:\Program Files\GitHub CLI\gh.exe`
- Android SDK/JDK — из настроек редактора Godot; ключ: `%APPDATA%\Godot\keystores\debug.keystore`

## Сборка и выкладка

```
G="/c/My-progs/Godot/Godot_v4.7.2-stable_win64.exe"
"$G" --headless --path . --import
"$G" --path . -- --autotest --fresh                      # должно быть fails=0
"$G" --headless --path . --export-release "Windows Desktop" build/windows/SpaceAdventures.exe
"$G" --headless --path . --export-release "Web" build/web/index.html
powershell -File tools/prepare_android_tv.ps1            # Android TV: баннер и манифест в Gradle-шаблон android/build
GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$APPDATA/Godot/keystores/debug.keystore" GODOT_ANDROID_KEYSTORE_RELEASE_USER=androiddebugkey \
GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=android "$G" --headless --path . --export-release "Android" build/android/SpaceAdventures.apk
scp build/web/* build/android/SpaceAdventures.apk ubuntu@severance.lol:/var/www/maxims/space/
curl -sI https://maxims.top/space/index.pck
"/c/Program Files/GitHub CLI/gh.exe" release create vX.Y.Z build/windows/SpaceAdventures.exe build/android/SpaceAdventures.apk --notes-file notes.md
```

Веб-сборка принимает ключи из адреса: `index.html#args=--autotest,--fresh,--landtest,--hitches`. Замер фризов в Chrome
без окна: `chrome --headless=new --user-data-dir=<новая папка> --enable-gpu --ignore-gpu-blocklist --enable-logging=stderr
<url> 2> log.txt` (локально `python -m http.server` в build/web), строки `AUTOTEST HITCH` / `warm-up:` в логе.
Встроенный браузер для этого не годится: при свёрнутом окне Claude страница не рисуется.

Плавность чужих кораблей при плохой связи: `"$G" --headless --path . -s tools/net_smooth_check.gd` (модель сети) или
живьём: релей на 8092, `node tools/lag_proxy.js 8093 ws://127.0.0.1:8092 125 40 0.03` и два клиента
`-- --fresh --server=ws://127.0.0.1:8093 --pilot=A --mptest=FA` / `--pilot=B --mptest=FB`.
Вход по коду с другого устройства (0.2.60): `node tools/link_check.js` (сервер) и `bash tools/link_check.sh` (релей на 8096 и
три запуска клиента) — везде `fails=0`; окна — `--autotest --nettest [--touch]`.
Фразы пилотам (0.2.62): `--autotest --fresh --chattest [--touch]`; через релей — `--mptest=CA`, через 2 с `--mptest=CB` (`fails=0`).
Имена пилотов и возврат в систему после обрыва связи: релей на 8092 и `--mptest=NB`, через 2 с `--mptest=NA` (в конце `fails=0`).

Перед релизом поднимать `config/version` (project.godot) и `version/code`, `version/name` (Android в export_presets.cfg).
**После каждого релиза — карточка на портале:** строка `<span class="size">vX.Y.Z · ≈ N MB …</span>` у Space Adventures
в `C:\My-progs\Godot\maxims\index.html` должна показывать последнюю версию и размер APK. Ту же правку — в живом
`/var/www/maxims/index.html` (скачать, заменить только эту строку, залить обратно: порядок карточек на сервере может
отличаться от локального).
APK пока подписан отладочным ключом Godot (игры нет в Google Play); при публикации в Play — свой upload-ключ.

## Пересборка ассетов

См. README.md «Rebuild»: текстуры → планеты/небо → станции → пропсы → корабли/кабина → galaxy_gen → economy_gen →
populate → make_fx → make_audio. После новых файлов — `godot --headless --path . --import`.
Текстуры планет и неба импортируются как Basis Universal (RDO 2.0) с мипмапами — при пересоздании .import это
надо сохранить (иначе веб-сборка распухнет, а планеты будут мерцать).

## Google Play
«Space Adventures», пакет `com.maxsoft.spaceadventures`, Play Console app id 4973647970164912800 (dev 5957945224586801272).
Первый выпуск 6 (0.2.4) на 178 стран + страницы en-US/ru-RU отправлены на проверку 2026-12-02; 2026-12-07, не дождавшись
проверки, его заменил выпуск 46 (0.2.44) вместе с форм-фактором Android TV (одобрен, рабочая версия). 2026-12-17 на
проверку отправлен выпуск 59 (0.2.57), опубликован 2026-12-22; 2026-12-24 на проверку отправлен выпуск 60 (0.2.58),
2026-12-25, не дождавшись проверки, его заменил выпуск 61 (0.2.59), а 2026-12-29 — выпуск 62 (0.2.60, опубликован 2026-12-30). 2026-12-31 на проверку отправлен выпуск 64 (0.2.62)
вместе с новыми скриншотами и описанием (100 систем), внедрение 100 %. Категория «Симуляторы»,
аудитория 13+, IARC: PEGI 7, ESRB «Для всех»; рекламы нет; в безопасности данных — ID пользователя, примерное
местоположение (страна), действия в приложении, ID устройства (хеш адреса), всё необязательно (есть офлайн).
Промо-видео: https://youtu.be/IsX9w2upAhU (канал Manga TV). Политика: https://maxims.top/space/privacy.html (#delete).
- AAB: пресет «Android Play» (Gradle, target SDK 36, arm64) → `build/play/SpaceAdventures.aab`; шаблон в `android/`
  (в .gitignore, распакован из export_templates/4.7.2.stable/android_source.zip). Поднимать `version/code` в ОБОИХ Android-пресетах.
- Ключ загрузки: `C:/My-progs/Android/keys/spaceadventures-upload.jks` (alias `spaceadventures`, пароль в `spaceadventures-upload.txt`),
  Godot читает его из `.godot/export_credentials.cfg` (preset.3). Никогда не коммитить.
- Android TV (с 0.2.20): APK тоже собирается через Gradle (пресет «Android»), armeabi-v7a + arm64 (TV-приставки часто
  32-битные). Перед экспортом — `tools/prepare_android_tv.ps1` (оверлей `store/android_tv/`: баннер 320×180,
  touchscreen не обязателен; LEANBACK даёт сам Godot через show_in_android_tv). Для Play: «Расширенные настройки →
  Типы устройств → Android TV» (добавлен 2026-12-07), баннер `store/play/tv_banner_1280x720.png`, TV-скриншоты —
  те же en_*/ru_* 1920×1080 (выбираются чекбоксами в библиотеке объектов → «Добавить на страницу приложения»; у ru-RU
  по умолчанию подставляются en_*, их надо заменить). Узкая панель браузера обрезает библиотеку — `resize_window` 1800×1100.
  Загруженная пачка сама встаёт в раздел, но в случайном порядке: раздел очистить и добавить из библиотеки по одной.
- Графика: `--resolution 1920x1080 -- --storeshots --fresh --lang=en` (и ru) → `python tools/play_store.py` → `store/play/`. Тексты: `store/listing.md`.
- Загрузка из встроенного браузера: CORS-сервер на 127.0.0.1:8765; Play Console читает localhost (AAB — подмена
  `HTMLInputElement.prototype.click`), YouTube Studio — нет (куски по 1.4 МБ через hash → IndexedDB). Панель браузера
  должна быть видна: скрытая панель не рисует формы Play и стопорит публикацию на YouTube.

## itch.io
С 0.2.41 сборки идут через butler (официальный CLI itch; вход уже сохранён в `%USERPROFILE%\.config\itch\butler_creds`;
сам butler скачивается с https://broth.itch.zone/butler/windows-amd64/LATEST/archive/default):
`butler push --userversion X.Y.Z build/web extender777/space-adventures:html5` (так же `build/windows/SpaceAdventures.exe` →
`:windows`, `build/android/SpaceAdventures.apk` → `:android`); проверка — `butler status extender777/space-adventures`.
Загрузка через браузер (ниже) нужна только для правки страницы и флагов загрузок.
Страница https://extender777.itch.io/space-adventures: HTML (веб-сборка zip, встраивание 1280×720, мобильная, альбомная,
кнопка полноэкрана) + exe (Windows) + apk (Android), бесплатно без платежей, «В разработке», жанр «Симуляторы»,
10 тегов, ИИ-раскрытие (графика, звук, текст, код). Встроенный браузер не проходит Cloudflare на itch.io — работать
через Claude in Chrome (там пользователь залогинен). Загрузка больших файлов: расширение отдаёт ≤ 10 МБ за вызов
(сумма на весь batch), localhost и maxims.top из страницы itch не читаются (Local Network Access / нет CORS), поэтому
файлы режутся `split -b 9000000` на куски, каждый кусок — отдельным file_upload в свой input, в странице
собираются `new File([...parts])` и подсовываются в input itch через перехват `HTMLInputElement.prototype.click`.
