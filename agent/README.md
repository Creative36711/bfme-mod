# Мост: песочница ↔ твой ПК

Агент живёт на твоём ПК, забирает команды из этого репозитория и складывает
результаты обратно. Прямого доступа к машине у меня нет — только этот канал.

```
GitHub (Creative36711/bfme-mod)             твой ПК
agent/cmd/*.json  ─── команда ───────────►  build-agent.ps1 run
                                            │ правка map.ini / map.str
agent/results/*.json (ветка agent-results) ◄┘
```

## Что запускать

| файл | что делает |
|---|---|
| `install.bat` | один раз: скачать репозиторий в `%USERPROFILE%\bfme-mod` и запустить setup |
| `setup.bat` | спросит **токен GitHub** и **папку карты**, сохранит `config.json`, сделает self test |
| `run.bat` | агент: каждые 30 с проверяет новые команды |
| `sync.bat` | локальная проверка `map.ini` + `map.str` (нужен python) |

Токен спрашивается **один раз**, ввод не отображается. Лежит в
`%USERPROFILE%\bfme-agent\config.json` (скрытый, права только у твоего
пользователя). В git и в песочницу он не попадает.

Больше ничего вводить не нужно: после setup запускается `run.bat`, и дальше
правки приезжают сами.

## Почему один .ps1 и почему с BOM

PowerShell 5.1 читает `.ps1` **без BOM** в системной ANSI-кодировке, и любая
кириллица в строке ломает парсер (`Missing closing '}'`, `The string is missing
the terminator`). Поэтому:

- весь код агента — один файл `agent/build-agent.ps1`, лежит в git с **UTF-8 BOM**
  и CRLF, `.gitattributes` запрещает git трогать эти байты;
- в CI стоит `tools/agent/pscheck.py` — tree-sitter проверяет синтаксис PowerShell
  и наличие BOM без Windows.

## Действия агента

| действие | смысл |
|---|---|
| `map_set` | поставить `Key = Value` в блоке (`Object`, `PlayerTemplate`, …) |
| `map_token` | убрать слова из значения (`BuildableHeroesMP` → убрать одного героя) |
| `map_read` | показать блок / grep / список объектов |
| `lint` | баланс блоков, счётчики |
| `file` / `pull` | положить файл из репозитория / выгрузить файл с диска |
| `ps` / `python` | разовые команды (инвентаризация, `.big`) |

Пример (`agent/cmd/004-test-isengard-money-no-saruman.json`):

```json
{"id": "004-test-isengard-money-no-saruman", "steps": [
  {"action": "map_token", "ops": [{"type": "PlayerTemplate", "object": "FactionIsengard",
    "key": "BuildableHeroesMP", "remove": ["IsengardSaruman"]}]},
  {"action": "map_set", "ops": [{"type": "PlayerTemplate", "object": "FactionIsengard",
    "key": "StartMoney", "value": "4000", "create": true}]}
]}
```

## Безопасность

- правка файлов карты **всегда** пишет `.bak` рядом;
- после правки проверяется баланс блоков: если сломано — файл восстанавливается,
  в результат уходит `rejected`;
- правятся только строки «своего уровня»: `map_set` не залезает внутрь
  `Behavior = Body ModuleTag_X`, для модулей есть отдельные операции;
- пробный прогон: `run.bat -DryRun` — читает команды, но ничего не меняет.

Логи: `%USERPROFILE%\bfme-agent\logs\agent.log`.
