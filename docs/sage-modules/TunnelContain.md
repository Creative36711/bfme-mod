# TunnelContain

`TunnelContainModuleData` : `GarrisonContainModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Contain/TunnelContain.cs`

| поле | тип | пояснение |
|---|---|---|
| `TimeForFullHeal` | целое |  |
| `PassengerBonePrefix` |  |  |
| `EntryPosition` | ParseVector3 |  |
| `EntryOffset` | ParseVector3 |  |
| `ExitOffset` | ParseVector3 |  |
| `KillPassengersOnDeath` | да/нет |  |
| `ShowPips` | да/нет |  |
| `ExitDelay` | целое |  |
| `NumberOfExitPaths` | целое |  |
| `AllowOwnPlayerInsideOverride` | да/нет |  |

```ini
Behavior = TunnelContain ModuleTag_Example
    TimeForFullHeal = 1
    PassengerBonePrefix = ...
    EntryPosition = ...
    EntryOffset = ...
    ExitOffset = ...
    KillPassengersOnDeath = No
End
```
