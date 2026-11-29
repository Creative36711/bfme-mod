# WeaponBonusUpdate

`WeaponBonusUpdateModuleData` : `UpdateModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Update/WeaponBonusUpdate.cs`

| поле | тип | пояснение |
|---|---|---|
| `RequiredAffectKindOf` | одно значение из списка |  |
| `ForbiddenAffectKindOf` | одно значение из списка |  |
| `BonusDuration` | целое |  |
| `BonusDelay` | целое |  |
| `BonusRange` | целое |  |
| `BonusConditionType` | одно значение из списка |  |

```ini
Behavior = WeaponBonusUpdate ModuleTag_Example
    RequiredAffectKindOf = ...
    ForbiddenAffectKindOf = ...
    BonusDuration = 1
    BonusDelay = 1
    BonusRange = 1
    BonusConditionType = ...
End
```
