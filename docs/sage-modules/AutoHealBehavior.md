# AutoHealBehavior

`AutoHealBehaviorModuleData` : `UpdateModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Behaviors/AutoHealBehavior.cs`

| поле | тип | пояснение |
|---|---|---|
| `HealingAmount` | число | Amount to heal with each . |
| `HealingDelay` | время, мс | Time to wait between successive applications. |
| `AffectsWholePlayer` | да/нет | Whether healing should affect the entire player (e.g. true for TechHospital). |
| `KindOf` | набор флагов | Object kinds which should be healed by this unit. |
| `ForbiddenKindOf` | набор флагов | Object kinds which should not be healed by this unit. |
| `StartHealingDelay` | время, мс | Time to wait after taking damage before beginning healing. |
| `Radius` | число | Radius around gameobject where units should be healed. |
| `SingleBurst` | да/нет | Whether healing should be applied all at once (e.g. true for Emergency Repair Special Power). |
| `SkipSelfForHealing` | да/нет |  |
| `HealOnlyIfNotInCombat` | да/нет |  |
| `ButtonTriggered` | да/нет |  |
| `HealOnlyOthers` | да/нет |  |
| `UnitHealPulseFX` | ссылка на ассет |  |
| `AffectsContained` | да/нет |  |
| `NonStackable` | да/нет |  |
| `RespawnNearbyHordeMembers` | да/нет |  |
| `RespawnFXList` | ссылка на ассет |  |
| `RespawnMinimumDelay` | целое |  |
| `HealOnlyIfNotUnderAttack` | да/нет |  |

```ini
Behavior = AutoHealBehavior ModuleTag_Example
    HealingAmount = 1.0
    HealingDelay = 1000
    AffectsWholePlayer = No
    KindOf = ...
    ForbiddenKindOf = ...
    StartHealingDelay = 1000
End
```
