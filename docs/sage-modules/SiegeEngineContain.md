# SiegeEngineContain

`SiegeEngineContainModuleData` : `BehaviorModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Contain/SiegeEngineContain.cs`

| поле | тип | пояснение |
|---|---|---|
| `ObjectStatusOfCrew` | набор флагов |  |
| `Slots` | целое |  |
| `DamagePercentToUnits` | процент |  |
| `PassengerFilter` |  |  |
| `KillPassengersOnDeath` | да/нет |  |
| `AllowAlliesInside` | да/нет |  |
| `AllowEnemiesInside` | да/нет |  |
| `AllowNeutralInside` | да/нет |  |
| `CrewFilter` |  |  |
| `CrewMax` | целое |  |
| `InitialCrew` |  |  |
| `ExitDelay` | целое |  |
| `NumberOfExitPaths` | целое |  |
| `GoAggressiveOnExit` | да/нет |  |
| `TypeOneForWeaponSet` | одно значение из списка |  |
| `EjectPassengersOnDeath` | да/нет |  |
| `PassengerBonePrefix` |  |  |
| `BoneSpecificConditionState` |  |  |
| `ObjectStatusOfContained` | набор флагов |  |
| `ShowPips` | да/нет |  |
| `SpeedPercentPerCrew` | процент |  |

```ini
Behavior = SiegeEngineContain ModuleTag_Example
    ObjectStatusOfCrew = ...
    Slots = 1
    DamagePercentToUnits = ...
    PassengerFilter = ...
    KillPassengersOnDeath = No
    AllowAlliesInside = No
End
```
