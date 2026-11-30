# Space Adventures (Космические приключения)

Космический симулятор с видом из кабины: торговля, гиперпрыжки между 20 процедурными звёздными системами,
бои с пиратами, прокачка корабля. Godot 4.7 + ассеты, сгенерированные Python-скриптами в Blender.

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

Заполняется задачами 1–5.
