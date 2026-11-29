# Локальная документация модулей Sage

Зачем это: в `map.ini` половина ошибок — «поле не того модуля» или
«ключ назван почти правильно». Официальной документации у движка нет, вики
неполная и часто устаревшая. Зато есть **OpenSAGE** — реверс-инжиниринг
движка, где каждый модуль описан классом C# с таблицей полей:

```csharp
// src/OpenSage.Game/Logic/Object/Behaviors/AutoHealBehavior.cs
{ "HealingAmount",      (parser, x) => x.HealingAmount = parser.ParseFloat() },
{ "HealingDelay",       (parser, x) => x.HealingDelay = parser.ParseTimeMillisecondsToLogicFrames() },
{ "HealOnlyOthers",     (parser, x) => x.HealOnlyOthers = parser.ParseBoolean() },
```

Это и есть точный ответ на вопрос «какие ключи принимает модуль и какого они
типа» — причём в терминах самого движка (`ParseTimeMillisecondsToLogicFrames`,
`ParseEnumBitArray`, `ParseAssetReference`).

## Что здесь лежит

- `INDEX.md` — список модулей с их полями (быстрый поиск по ключу);
- `<Модуль>.md` — полная таблица полей модуля + пример блока.

Покрыто 67 модулей, которые чаще всего правят через `map.ini`:
тела (`ActiveBody`, `StructureBody`, `HordeContain`), апдейты
(`AIUpdate`, `ProductionUpdate`, `DozerAIUpdate`), поведение
(`AutoHealBehavior`, `CastleBehavior`, `PhysicsBehavior`), оружие
(`WeaponTemplate`, `WeaponSet`), способности (`SpecialAbilityUpdate`),
отрисовка (`W3dModelDraw`, `W3dHordeModelDraw`), апгрейды и опыт.

## Как обновить / расширить

```bash
python tools/sage-docs/build.py --search heal          # что есть по теме
python tools/sage-docs/build.py --list AutoHealBehavior PhysicsBehavior
python tools/sage-docs/build.py --all                  # все ~500 модулей
```

Нужен `gh` (в песочнице) или обычный HTTPS с `GITHUB_TOKEN` (на ПК).

## Чем это не является

- это **не** документация RotWK 2.01: OpenSAGE описывает C&C Generals и
  BFME-подобные игры одной ветки движка. Имена модулей и полей совпадают,
  но часть полей появилась позже или отсутствует в BFME2/RotWK;
- значения по умолчанию не всегда совпадают — проверять в игре;
- для полей, которых нет в OpenSAGE, источник — распакованные INI мода
  (см. `tools/big`) и старые карты из `Документация\other`.

Практическое правило: **имя поля** отсюда можно брать почти всегда,
**значение** — проверять на своей сборке.
