# EmotionTrackerUpdate

`EmotionTrackerUpdateModuleData` : `UpdateModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Update/EmotionTrackerUpdate.cs`

| поле | тип | пояснение |
|---|---|---|
| `TauntAndPointDistance` | целое |  |
| `TauntAndPointUpdateDelay` | целое |  |
| `TauntAndPointExcluded` |  |  |
| `AfraidOf` |  |  |
| `AlwaysAfraidOf` |  |  |
| `PointAt` |  |  |
| `FearScanDistance` | целое |  |
| `AddEmotion` |  |  |
| `HeroScanDistance` | целое |  |
| `QuarrelProbability` | процент |  |
| `IgnoreVeterancy` | да/нет |  |
| `ImmuneToFearLevel` | целое |  |
| `AttributeModifier` | ссылка на ассет |  |
| `Duration` | целое |  |
| `AILockDuration` | целое |  |

```ini
Behavior = EmotionTrackerUpdate ModuleTag_Example
    TauntAndPointDistance = 1
    TauntAndPointUpdateDelay = 1
    TauntAndPointExcluded = ...
    AfraidOf = ...
    AlwaysAfraidOf = ...
    PointAt = ...
End
```
