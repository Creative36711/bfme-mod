# map.manifest.json — формат и примеры

Манифест — это «что должно быть в `map.ini`», записанное декларативно.
`mapkit sync` применяет его к файлу, `mapkit import` снимает обратно.

Ключ верхнего уровня:

```json
{
  "map": "helms deep ai",
  "objects": [ ... ],
  "new_blocks": [ ... ]
}
```

## `objects[]` — правки существующих объектов

```json
{
  "name": "GondorFighter",
  "occurrence": 0,
  "set": {
    "BountyValue": "25"
  },
  "remove": ["VisionRange"],
  "modules": [
    {
      "type": "Behavior",
      "name": "Body",
      "tag": "ModuleTag_Body",
      "entries": { "MaxHealth": "520" }
    }
  ],
  "remove_modules": ["ModuleTag_LifetimeUpdate"],
  "append_lines": ["RemoveUpgrade = Upgrade_SomeUpgrade"]
}
```

| поле | смысл |
|---|---|
| `name` | имя объекта, который уже есть в игре |
| `occurrence` | какой по счёту дубль блока править (по умолчанию 0) |
| `set` | `Key = Value` на уровне объекта; нет ключа → добавится, есть → заменится |
| `remove` | удалить ключи на уровне объекта |
| `modules[]` | nested-блок `Behavior = Body ModuleTag_X`; `tag` обязателен и должен начинаться с `ModuleTag` |
| `remove_modules[]` | удалить nested-блок по `ModuleTag` |
| `append_lines[]` | вставить сырые строки в конец объекта (`RemoveModule ...`, `AddUpgrade ...`) |
| `create` | `true` — создать блок, если в файле его нет (для объектов, которые пишешь в map.ini сам) |

Правила, которые соблюдает `sync`:

- правит только **прямые** строки объекта, вложенные модули не задевает
  (поэтому `set.MaxHealth` не сломает `Body.MaxHealth` — для него есть `modules`);
- если ключ уже имеет нужное значение — пишет `noop`, файл не трогается;
- повторный запуск даёт тот же файл (идемпотентность);
- после записи прогоняется линтер; при ошибках файл откатывается из бэкапа.

## `new_blocks[]` — новые блоки

```json
{
  "type": "CommandSet",
  "name": "GondorFighterSet",
  "entries": { "1": "Command_AttackMove", "2": "Command_Stop" }
}
```

Допустимые `type`: `CommandSet`, `Weapon`, `Upgrade`, `SpecialPower`,
`CommandButton`, `FXList`, `OCL`, `ModifierList`, `Locomotor`, `Armor`,
`Science`, `Object` (только если объект уже существует в игре).

## Что map.ini не умеет

- новые модели/текстуры/анимации;
- новые `CommandButton` с картинками (в игре будет белая надпись `Weird`);
- новые `ExperienceLevel`;
- смену `Side` у уже размещённого на карте объекта.

## Импорт с диска

```powershell
python tools/mapini/cli.py import --map-dir "<папка карты>" --out maps/helms-deep/map.manifest.json
```

Дальше можно править манифест в репозитории, а `mapkit sync` применять к карте.
