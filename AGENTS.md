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
| Windows exe | https://github.com/msveshnikov/space-adventures/releases/latest/download/SpaceAdventures.exe |
| Портал | maxims.top (исходник `C:\My-progs\Godot\maxims\index.html`, карточка «Space Adventures») |
| Концепт-арт | `concept/` (ChatGPT, чат «Generate Space Art») |
| Мультиплеер | `server/relay.js` → `bash server/deploy.sh` (служба `space-relay`, `wss://severance.lol/space-ws`), клиент `scripts/net.gd`; статистика: `ssh ubuntu@severance.lol 'node ~/space-relay/stats.js 7'` |
| Сохранения | `user://save.json`, `user://account.json`, `user://settings.json` (Windows: `%APPDATA%\Godot\app_userdata\Space Adventures\`) |

## Инструменты

- Godot 4.7.2: `C:\Users\msves\OneDrive\Рабочий стол\Godot_v4.7.2-stable_win64.exe`
- Blender 5.2: `C:\Program Files\Blender Foundation\Blender 5.2\blender.exe`
- Python 3.12 + numpy/scipy/Pillow (текстуры, планеты, небо, звук), ffmpeg (OGG)
- GitHub CLI: `C:\Program Files\GitHub CLI\gh.exe`
- Android SDK/JDK — из настроек редактора Godot; ключ: `%APPDATA%\Godot\keystores\debug.keystore`

## Сборка и выкладка

```
G="/c/Users/msves/OneDrive/Рабочий стол/Godot_v4.7.2-stable_win64.exe"
"$G" --headless --path . --import
"$G" --path . -- --autotest --fresh                      # должно быть fails=0
"$G" --headless --path . --export-release "Windows Desktop" build/windows/SpaceAdventures.exe
"$G" --headless --path . --export-release "Web" build/web/index.html
GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$APPDATA/Godot/keystores/debug.keystore" GODOT_ANDROID_KEYSTORE_RELEASE_USER=androiddebugkey \
GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=android "$G" --headless --path . --export-release "Android" build/android/SpaceAdventures.apk
scp build/web/* build/android/SpaceAdventures.apk ubuntu@severance.lol:/var/www/maxims/space/
curl -sI https://maxims.top/space/index.pck
"/c/Program Files/GitHub CLI/gh.exe" release create vX.Y.Z build/windows/SpaceAdventures.exe build/android/SpaceAdventures.apk --notes-file notes.md
```

Перед релизом поднимать `config/version` (project.godot) и `version/code`, `version/name` (Android в export_presets.cfg).
APK пока подписан отладочным ключом Godot (игры нет в Google Play); при публикации в Play — свой upload-ключ.

## Пересборка ассетов

См. README.md «Rebuild»: текстуры → планеты/небо → станции → пропсы → корабли/кабина → galaxy_gen → economy_gen →
populate → make_fx → make_audio. После новых файлов — `godot --headless --path . --import`.
Текстуры планет и неба импортируются как Basis Universal (RDO 2.0) с мипмапами — при пересоздании .import это
надо сохранить (иначе веб-сборка распухнет, а планеты будут мерцать).
