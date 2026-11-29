# WeaponFireSpecialAbilityUpdate

`WeaponFireSpecialAbilityUpdateModuleData` : `SpecialAbilityUpdateModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Update/SpecialAbilityUpdate/WeaponFireSpecialAbilityUpdate.cs`

| поле | тип | пояснение |
|---|---|---|
| `WhichSpecialWeapon` | целое |  |
| `SkipContinue` | да/нет |  |
| `MustFinishAbility` | да/нет |  |
| `SpecialWeapon` | ссылка на ассет |  |
| `BusyForDuration` | целое |  |
| `PlayWeaponPreFireFX` | да/нет |  |
| `ApproachUntilMembersInRange` | да/нет |  |
| `ChainedButton` | ссылка на ассет |  |
| `NeedLivingTargets` | да/нет |  |

```ini
Behavior = WeaponFireSpecialAbilityUpdate ModuleTag_Example
    WhichSpecialWeapon = 1
    SkipContinue = No
    MustFinishAbility = No
    SpecialWeapon = FX_Foo
    BusyForDuration = 1
    PlayWeaponPreFireFX = No
End
```
