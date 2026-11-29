# bfme-agent — пульт и руки

Мост между песочницей (там работаю я) и твоим ПК (там лежит BFME и его тулчейн).

```
        ┌──────────────┐   команда (.json в git)   ┌────────────────────┐
        │  песочница   │ ────────────────────────► │  bfme-agent.ps1    │
        │  (агент)     │ ◄──────────────────────── │  на твоём Windows  │
        └──────────────┘   результат (.json в git) └────────────────────┘
                                                          │
                                                          ▼
                                                   PowerShell / python / git
```

Транспорт — GitHub Contents API, потому что песочница имеет доступ к `api.github.com`
и умеет пушить в этот репозиторий. Supabase задумывался как альтернативный канал
(агент писал бы результат напрямую в БД), но пока он не авторизован.

## Режимы работы агента

| режим | флаг | что делает |
|---|---|---|
| dry-run (по умолчанию) | — | читает команды, помечает выполненными, ничего не запускает |
| execute | `-AllowExecution` | реально выполняет `ps`, `pwsh`, `python`, `download` |

Первый запуск всегда dry-run: проверяем, что транспорт жив и команды доходят.

## Установка (один раз)

1. Создай fine-grained токен: <https://github.com/settings/personal-access-tokens/new>
   - Repository access: **only** `Creative36711/bfme-mod`
   - Permissions: **Contents → Read and write**
   - Expiration: 7 дней
2. В обычном PowerShell (без админа):

```powershell
irm https://raw.githubusercontent.com/Creative36711/bfme-mod/arena/2c72f09e-bfme-mod/agent/bootstrap.ps1 -OutFile "$env:TEMP\bfme-bootstrap.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:TEMP\bfme-bootstrap.ps1"
```

Скрипт сам: проверит окружение (python, git, папка BFME2), спросит токен
(ввод скрыт, токен живёт только в сессии), скачает агент в
`%USERPROFILE%\bfme-agent` и прогонит self test — чтение репо + запись в ветку
`agent-results`.

## Запуск на постоянку

```powershell
$env:BFME_GITHUB_TOKEN = 'github_pat_...'    # или ввести заново через bootstrap
& "$env:USERPROFILE\bfme-agent\bfme-agent.ps1" -Repo Creative36711/bfme-mod
```

Агент опрашивает `agent/cmd/*.json` раз в 30+ секунд и пишет результаты в
`agent/results/<id>.result.json` ветки `agent-results`. Лог:
`%USERPROFILE%\bfme-agent\logs\agent.log`.

## Формат команды

```json
{
  "id": "probe-001",
  "note": "что делаем",
  "steps": [
    { "action": "ps", "code": "Get-ChildItem 'C:\\Games\\BFME2' | Select-Object Name" }
  ]
}
```

Поддерживаемые `action`:

| action | поля | назначение |
|---|---|---|
| `ps` | `code` | PowerShell 5.1 |
| `pwsh` | `code` | PowerShell 7 |
| `python` | `code` | временный .py, запуск `python` |
| `download` | `url`, `path` | скачать файл (тулчейн, ассеты) |

`-BridgeKey` + поле `"hmac"` в команде — подпись HMAC-SHA256 тела файла,
защита от подмены команды в публичном репозитории.

Поскольку репозиторий публичный, в `agent/cmd` не должно быть ничего
секретного: ни токенов, ни приватных ассетов, ни личных путей, которые ты не
хочешь светить. Секреты — только в переменных окружения на твоей машине.

## Roadmap

- [x] транспорт команд/результатов
- [x] self test (чтение репо, запись результата)
- [ ] инвентаризация тулчейна BFME на ПК (папки игры, компилятор, ассеты)
- [ ] первая тестовая карта: пустая плоскость, компиляция, запуск в игре
- [ ] пайплайн: `.map` в git → сборка на ПК → лог компиляции обратно
