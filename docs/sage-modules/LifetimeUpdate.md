# LifetimeUpdate

`LifetimeUpdateModuleData` : `UpdateModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Update/LifetimeUpdate.cs`

| поле | тип | пояснение |
|---|---|---|
| `MinLifetime` | время, мс |  |
| `MaxLifetime` | время, мс |  |
| `WaitForWakeUp` | да/нет |  |
| `DeathType` | одно значение из списка |  |

```ini
Behavior = LifetimeUpdate ModuleTag_Example
    MinLifetime = 1000
    MaxLifetime = 1000
    WaitForWakeUp = No
    DeathType = ...
End
```
