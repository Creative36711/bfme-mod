# bfme-mod

Модификация готовой карты для **The Battle for Middle-earth II: Rise of the
Witch-king** (карта `helms deep ai`) через `map.ini` и `map.str` — и мост,
который позволяет править её из песочницы на твоём ПК.

Мост — отдельная штука, он ничего не знает про BFME: [`bridge/README.md`](bridge/README.md).
BFME-часть живёт в `projects/bfme/` и подключается к мосту как расширение.

## Как это работает

```
   песочница (я)                 твой ПК                            git
┌──────────────────┐  Supabase ┌────────────────────────────┐
│ задачи, правки   │        │  │ bridge.ps1 (окно открыто)  │◄──────┐
│ map.ini          │ ──────►│  │  ├ ps / python / exec      │      │
└──────────────────┘ ◄──────┘  │  └ projects/bfme           │  maps/helms-deep/
                    результаты │      map_set, lint, build   │      │
                               └────────────────────────────┘
```

## Быстрый старт

```
setup.bat       один раз: спросит папку карты и токен, откроет мост
```

Больше ничего запускать не нужно, пока открыто окно моста. Закрыл окно
(`stop.bat`) — задачи не выполняются; само после перезагрузки ничего не
стартует. Открыть снова: `start.bat`. Состояние: `status.bat`.

Подробности: [`bridge/README.md`](bridge/README.md).

## Что внутри

| путь | что |
|---|---|
| `bridge/` | мост: `bridge.ps1`, `cmd/`, схема канала, документация |
| `projects/bfme/` | проект BFME: `project.ps1` (`map_set`, `map_token`, `map_read`, `lint`, `build`), очередь `cmd/` |
| `maps/helms-deep/` | манифесты карты: `map.manifest.json`, `str.manifest.json` |
| `tools/mapini/` | `sageini` (парсер/линтер Sage INI), `mapkit` CLI, `faction_patch.py` (правка `PlayerTemplate` по настоящему `playertemplate.ini` из `.big`), 25 тестов |
| `tools/big/` | чтение и распаковка `.big` без FinalBIG, поиск по INI прямо внутри архивов, 5 тестов |
| `tools/agent/` | `pscheck.py` (проверка синтаксиса PowerShell без Windows), `mapedit.py` |
| `docs/sage-modules/` | 67 модулей движка с точными полями (сгенерировано из OpenSAGE) |
| `docs/map-ini.md` | что можно/нельзя в `map.ini`, какие ошибки игра глотает молча |
| `db/channel.sql`, `db/schema.sql` | канал Supabase и схема журнала задач |

## Статус

| блок | состояние |
|---|---|
| мост: канал, шаги, проекты, сессия | готов |
| проект BFME: правки `map.ini`, линтер, запуск игры | готов, проверено на копии |
| парсер/линтер map.ini, map.str | готов |
| чтение `.big` (BIGF/BIG4) без распаковки | готово, 5 тестов |
| справочник модулей (67 шт.) | готов, `docs/sage-modules/INDEX.md` |
| запуск игры агентом с проверкой на вылет | готов (`build`: окно жизни процесса + хвосты логов) |
