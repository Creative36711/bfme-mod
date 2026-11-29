# ToggleDeploySpecialAbilityUpdate

`ToggleDeploySpecialAbilityUpdateModuleData` : `UpdateModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Update/SpecialAbilityUpdate/ToggleDeploySpecialAbilityUpdate.cs`

| поле | тип | пояснение |
|---|---|---|
| `SpecialPowerTemplate` | строка |  |
| `IgnoreFacingCheck` | да/нет |  |
| `SoundDeploy` | ссылка на ассет |  |
| `SoundUndeploy` | ссылка на ассет |  |

```ini
Behavior = ToggleDeploySpecialAbilityUpdate ModuleTag_Example
    SpecialPowerTemplate = ...
    IgnoreFacingCheck = No
    SoundDeploy = FX_Foo
    SoundUndeploy = FX_Foo
End
```
