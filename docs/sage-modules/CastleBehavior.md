# CastleBehavior

`CastleBehaviorModuleData` : `FoundationAIUpdateModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Behaviors/CastleBehavior.cs`

| поле | тип | пояснение |
|---|---|---|
| `SidesAllowed` |  |  |
| `UseTheNewCastleSystemInsteadOfTheClunkyBuildList` | да/нет |  |
| `FilterValidOwnedEntries` |  |  |
| `UseSecondaryBuildList` | да/нет |  |
| `CastleToUnpackForFaction` |  |  |
| `MaxCastleRadius` | число |  |
| `FadeTime` | число |  |
| `ScanDistance` | целое |  |
| `PreBuiltList` |  |  |
| `PreBuiltPlyr` | строка |  |
| `FilterCrew` |  |  |
| `CrewReleaseFX` | ссылка на ассет |  |
| `CrewPrepareFX` | ссылка на ассет |  |
| `CrewPrepareInterval` | целое |  |
| `DisableStructureRotation` | да/нет |  |
| `FactionDecal` |  |  |
| `InstantUnpack` | да/нет |  |
| `KeepDeathKillsEverything` | да/нет |  |
| `EvaEnemyCastleSightedEvent` | ссылка на ассет |  |
| `UnpackDelayTime` | число |  |
| `Summoned` | да/нет |  |

```ini
Behavior = CastleBehavior ModuleTag_Example
    SidesAllowed = ...
    UseTheNewCastleSystemInsteadOfTheClunkyBuildList = No
    FilterValidOwnedEntries = ...
    UseSecondaryBuildList = No
    CastleToUnpackForFaction = ...
    MaxCastleRadius = 1.0
End
```
