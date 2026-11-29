# bfme-mod

Модификация готовой карты для **The Battle for Middle-earth II: Rise of the Witch-king**
(карта `helms deep ai`) через `map.ini` и `map.str` — плюс мост, который позволяет
править её из песочницы на твоём ПК.

## Как это работает

```
   песочница (я)                        твой ПК                     git
┌──────────────────┐   agent/cmd/*.json   ┌──────────────────┐
│ manifest.json    │ ───────────────────► │ bfme-agent.ps1   │◄──────┐
│ (источник истины)│                      │   └ mapkit sync  │       │
└──────────────────┘ ◄─────────────────── │ map.ini/map.str  │  maps/helms-deep/
                        agent/results     └──────────────────┘
```

Источник истины — **манифест в git**, а `map.ini` на диске это артефакт,
который приводится к манифесту командой `sync`. Идемпотентно, с бэкапами и
линтером.

## Быстрый старт

```
install.bat     ← один раз: спросит папку карты и токен GitHub
run.bat         ← агент в фоне
sync.bat        ← применить правки из git к карте
```

Подробности: [`agent/README.md`](agent/README.md).

## Что внутри

| путь | что |
|---|---|
| `agent/` | агент для ПК, установщик, `run.bat` / `sync.bat` |
| `agent/cmd/` | очередь команд для агента |
| `maps/helms-deep/` | манифесты карты: `map.manifest.json`, `str.manifest.json` |
| `tools/mapini/` | `sageini` (парсер/линтер Sage INI) + `mapkit` CLI (`sync/import/lint/search/get/catalogue/batch`), 17 тестов |
| `tools/big/` | чтение и распаковка `.big` без FinalBIG, поиск по INI прямо внутри архивов, 5 тестов |
| `docs/sage-modules/` | 67 модулей движка с точными полями (сгенерировано из OpenSAGE) |
| `docs/map-ini.md` | что можно/нельзя в `map.ini`, какие ошибки игра глотает молча |
| `db/schema.sql` | схема Supabase для журнала задач и артефактов сборки |

## Статус

| блок | состояние |
|---|---|
| транспорт команд/результатов (GitHub) | готов |
| агент + установщик в один клик | готов (ждёт прогона на ПК) |
| парсер/линтер map.ini, map.str | готов, 17 тестов |
| манифест → map.ini (идемпотентно, с бэкапами) | готов, проверено на копии |
| Supabase `bfme-bridge` (eu-central-1) | схема готова, heartbeat агента поддерживается; ключ кладётся в `config/supabase.json` (см. `config/supabase.example.json`) |
| инвентаризация ПК (папка игры, `.big`) | команда `agent/cmd/001-inventory.json` в очереди |
| чтение `.big` (BIGF/BIG4) без распаковки | готово, 5 тестов |
| справочник модулей (67 шт.) | готов, `docs/sage-modules/INDEX.md` |
| каталог объектов и мода Ennorath | ждёт запуска `run.bat` на ПК (команда `004-discover-mod`) |
| первые правки карты | ждут твоих приоритетов |
