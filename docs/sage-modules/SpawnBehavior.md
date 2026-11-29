# SpawnBehavior

`SpawnBehaviorModuleData` : `UpgradeModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Behaviors/SpawnBehavior.cs`

| поле | тип | пояснение |
|---|---|---|
| `SpawnNumber` | целое |  |
| `SpawnReplaceDelay` | ParseLong |  |
| `SpawnTemplateName` | ParseObjectReference |  |
| `OneShot` | да/нет |  |
| `CanReclaimOrphans` | да/нет |  |
| `SpawnedRequireSpawner` | да/нет |  |
| `ExitByBudding` | да/нет |  |
| `InitialBurst` | целое |  |
| `AggregateHealth` | да/нет |  |
| `SlavesHaveFreeWill` | да/нет |  |
| `RespectCommandLimit` | да/нет |  |
| `KillSpawnsBasedOnModelConditionState` | да/нет |  |
| `ShareUpgrades` | да/нет |  |
| `FadeInTime` | целое |  |
| `SpawnInsideBuilding` | да/нет |  |

```ini
Behavior = SpawnBehavior ModuleTag_Example
    SpawnNumber = 1
    SpawnReplaceDelay = ...
    SpawnTemplateName = ...
    OneShot = No
    CanReclaimOrphans = No
    SpawnedRequireSpawner = No
End
```
