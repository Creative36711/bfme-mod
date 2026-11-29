# GarrisonContain

`GarrisonContainModuleData` : `OpenContainModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Contain/GarrisonContain.cs`

| поле | тип | пояснение |
|---|---|---|
| `MobileGarrison` | да/нет |  |
| `InitialRoster` |  |  |
| `ImmuneToClearBuildingAttacks` | да/нет |  |
| `IsEnclosingContainer` | да/нет |  |
| `ObjectStatusOfContained` | набор флагов |  |
| `PassengerFilter` |  |  |

```ini
Behavior = GarrisonContain ModuleTag_Example
    MobileGarrison = No
    InitialRoster = ...
    ImmuneToClearBuildingAttacks = No
    IsEnclosingContainer = No
    ObjectStatusOfContained = ...
    PassengerFilter = ...
End
```
