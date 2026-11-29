# Desktop Bridge

Мост между человеком (или ассистентом в чате) и этим компьютером. Мост ничего не
знает о конкретных программах — он умеет держать канал и выполнять шаги задач.
Программа подключается к нему как **проект-расширение**.

```
   ты / ассистент                этот ПК                      проект
┌────────────────┐  Supabase  ┌───────────────────┐      projects/<name>/
│ задачи, файлы  │  или GitHub│ bridge.ps1        │◄──── project.ps1
└────────────────┘ ─────────► │  ps python exec   │      подключает свои
        ▲                      │  download file    │      действия и настройки
        └── результаты ────────│  update + плагины │
                               └───────────────────┘
```

Мост в обратную сторону не смотрит: нет ни одного упоминания конкретной
программы. Проект знает про мост всё — он вызывает `Reply`, `Get-PluginDir`,
`Invoke-GitHub`, `Write-StepLog` и объявляет, какие действия обслуживает.

## Сессия, а не служба

Мост работает **только пока открыто его окно**. Закрыл окно или запустил
`stop.bat` — задачи больше не выполняются. Ничего не стартует само при входе в
Windows и после перезагрузки. Пока окно открыто, сторожевая задача планировщика
поднимает мост, если процесс упал; при закрытии она снимается.

```
setup.bat      один раз: конфиг, токены, проекты (и сразу открывает мост)
start.bat      открыть мост (обычный запуск)
status.bat     что настроено, открыта ли сессия, сколько процессов
stop.bat       остановить мост и снять сторожевую задачу
update.bat     обновить код из git
```

## Что умеет

| шаг | что делает |
|---|---|
| `ps` | выполнить PowerShell-код, вывод в UTF-8 (внутри доступны `$BridgeRoot`, `$RepoRoot`, `$BridgeHome` и любые `vars` из задачи) |
| `python` | выполнить Python-код, `sys_path` добавляет каталоги из рабочей копии |
| `exec` | запустить любую программу с аргументами, таймаутом и проверкой «жив ли процесс» |
| `download` | скачать файл |
| `file` | записать файл из репозитория |
| `pull` | выгрузить файл в репозиторий |
| `update` | обновить рабочую копию; мост сам перезапускается на новой версии |
| действия проекта | всё, что объявил `projects/<name>/project.ps1` |

## Как подключить свою программу

```
projects/myapp/project.ps1
```

```powershell
function Invoke-MyAppStep {
    param($Step)
    $exe = Join-Path (Get-PluginDir $script:MyApp) 'myapp.exe'
    # ... что-то сделать со $Step ...
    return (Reply 'ok' 'готово' @{ detail = 42 })
}

return @{
    name     = 'My app'
    actions  = @('myapp_run')          # эти шаги мост отдаёт проекту
    invoke   = ${function:Invoke-MyAppStep}
    settings = { param($s) $script:MyApp = @{ dir = $s.dir } }   # необязательно
    setup    = { param($s) @{ option = (Read-Host ' option') } } # необязательно
}
```

Настройки проекта живут в `%USERPROFILE%\desktop-bridge\config.json`:

```json
{
  "plugins": ["myapp"],
  "projects": { "myapp": { "dir": "C:\\path\\to\\app", "option": "value" } }
}
```

`plugins` — какие проекты грузить (`["*"]` или пусто = все каталоги `projects/`).
Приложение BFME — пример такого проекта: `projects/bfme/project.ps1` добавляет
`map_set`, `map_token`, `map_read`, `lint`, `build`.

Проверить, что видит мост:

```
powershell -ExecutionPolicy Bypass -File bridge\bridge.ps1 plugins
```

## Каналы

* **Supabase** (`config/supabase.public.json`, токен в `config/channel.token`):
  публичный ключ в репозитории ничего не читает; права даёт токен, в базе
  хранится только его sha256. Функции — `db/channel.sql`.
* **GitHub** (необязательно): задачи `bridge/cmd/*.json`, результаты
  `bridge/results/`. Нужен classic token со scope `repo`.

## Файлы

| путь | что |
|---|---|
| `bridge/bridge.ps1` | сам мост (одна зависимость — PowerShell 5.1) |
| `bridge/cmd/` | задачи, которые забирает GitHub-канал |
| `config/supabase.public.json` | публичный ключ канала |
| `config/channel.token` | общий токен канала (можно раздать, не секрет от владельца репозитория) |
| `config/bridge.example.json` | как выглядит локальный `config.json` |
| `db/channel.sql`, `db/schema.sql` | схема канала и способ её пересоздать |
