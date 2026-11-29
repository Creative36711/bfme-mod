# AIUpdate

`AIUpdateModuleData` : `UpdateModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Update/AIUpdate/AIUpdate.cs`

| поле | тип | пояснение |
|---|---|---|
| `Turret` |  | Allows the use of TurretMoveStart and TurretMoveLoop within the UnitSpecificSounds section of the object. |
| `AltTurret` |  |  |
| `TurretsLinked` | да/нет |  |
| `AutoAcquireEnemiesWhenIdle` | набор флагов |  |
| `MoodAttackCheckRate` | целое |  |
| `ForbidPlayerCommands` | да/нет |  |
| `AILuaEventsList` | строка |  |
| `HoldGroundCloseRangeDistance` | целое |  |
| `MinCowerTime` | целое |  |
| `MaxCowerTime` | целое |  |
| `CanAttackWhileContained` | да/нет |  |
| `RampageTime` | целое |  |
| `TimeToEjectPassengersOnRampage` | целое |  |
| `AttackPriority` | строка |  |
| `SpecialContactPoints` | набор флагов |  |
| `FadeOnPortals` | да/нет |  |
| `StopChaseDistance` | целое |  |
| `RampageRequiresAflame` | да/нет |  |
| `MoveForNoOne` | да/нет |  |
| `StandGround` | да/нет |  |
| `BurningDeathTime` | целое |  |

```ini
Behavior = AIUpdate ModuleTag_Example
    Turret = ...
    AltTurret = ...
    TurretsLinked = No
    AutoAcquireEnemiesWhenIdle = ...
    MoodAttackCheckRate = 1
    ForbidPlayerCommands = No
End
```
