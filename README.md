# bfme-mod

Карта для **The Battle for Middle-earth II**: ассеты, скрипты сборки и мост,
который позволяет удалённо управлять сборкой на Windows-ПК из песочницы.

## Как это устроено

```
 GitHub (этот репозиторий)
   ```
   agent/cmd/*.json      ← команды, которые пишет агент в песочнице
   agent/results/*.json  ← вывод с ПК (ветка agent-results)
   ```
          ▲                         │
          │                    bfme-agent.ps1  (твой ПК)
          │                         │
    агент в песочнице          PowerShell / python / git
```

Песочница не имеет прямого доступа к твоему ПК, поэтому:

1. **GitHub** — транспорт команд и результатов (`agent/`).
2. **Supabase** — задумывался как второй канал и хранилище метаданных карты
   (`db/schema.sql`). Коннектор сейчас отдаёт 401 — нужно переавторизовать.
3. **Windows UI Automation** — резервный путь для приложений, у которых нет CLI
   (например, WorldBuilder), когда дойдём до правки карты в редакторе.

## Быстрый старт

```powershell
# 1. токен: fine-grained, только этот репозиторий, Contents: read/write
#    https://github.com/settings/personal-access-tokens/new
# 2. одна команда на ПК:
irm https://raw.githubusercontent.com/Creative36711/bfme-mod/arena/2c72f09e-bfme-mod/agent/bootstrap.ps1 -OutFile "$env:TEMP\bfme-bootstrap.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:TEMP\bfme-bootstrap.ps1"
```

Подробности — `agent/README.md`.

## Статус

| блок | состояние |
|---|---|
| транспорт GitHub (агент ↔ песочница) | готов, ждёт запуска на ПК |
| self test (запись в `agent-results`) | готов |
| инвентаризация тулчейна BFME | команда в очереди (`agent/cmd/001`) |
| Supabase-коннектор | **401 — нужна переавторизация** |
| схема БД моста | `db/schema.sql`, не применена |
| первая карта | не начата |
