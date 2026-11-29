# ProductionUpdate

`ProductionUpdateModuleData` : `UpdateModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Update/ProductionUpdate.cs`

| поле | тип | пояснение |
|---|---|---|
| `NumDoorAnimations` | целое | Specifies how many doors to use when unit training is complete. Valid values are between 0 and 4 inclusive. |
| `DoorOpeningTime` | время, мс | How long doors should be opening for. |
| `DoorWaitOpenTime` | время, мс | Time the door stays open so units can exit. |
| `DoorCloseTime` | время, мс | How long doors should be closing for. |
| `ConstructionCompleteDuration` | время, мс | Wait time between units. |
| `MaxQueueEntries` | целое |  |
| `QuantityModifier` | ссылка на ассет |  |
| `DisabledTypesToProcess` | набор флагов |  |
| `VeteranUnitsFromVeteranFactory` | да/нет |  |
| `SetBonusModelConditionOnSpeedBonus` | да/нет |  |
| `BonusForType` | строка |  |
| `SpeedBonusAudioLoop` | ссылка на ассет |  |
| `UnitInvulnerableTime` | целое |  |
| `GiveNoXP` | да/нет |  |
| `SpecialPrepModelconditionTime` | целое |  |
| `ProductionModifier` |  |  |
| `RequiredUpgrade` | ссылка на ассет |  |
| `CostMultiplier` | число |  |
| `TimeMultiplier` | число |  |
| `ModifierFilter` |  |  |
| `HeroPurchase` | да/нет |  |
| `HeroRevive` | да/нет |  |

```ini
Behavior = ProductionUpdate ModuleTag_Example
    NumDoorAnimations = 1
    DoorOpeningTime = 1000
    DoorWaitOpenTime = 1000
    DoorCloseTime = 1000
    ConstructionCompleteDuration = 1000
    MaxQueueEntries = 1
End
```
