# PhysicsBehavior

`PhysicsBehaviorModuleData` : `UpdateModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Behaviors/PhysicsBehavior.cs`

| поле | тип | пояснение |
|---|---|---|
| `Mass` | число |  |
| `ShockResistance` | число |  |
| `ShockMaxYaw` | число |  |
| `ShockMaxPitch` | число |  |
| `ShockMaxRoll` | число |  |
| `ForwardFriction` | ParseFrictionPerSec |  |
| `LateralFriction` | ParseFrictionPerSec |  |
| `ZFriction` | ParseFrictionPerSec |  |
| `AerodynamicFriction` | ParseFrictionPerSec |  |
| `CenterOfMassOffset` | число |  |
| `AllowBouncing` | да/нет |  |
| `KillWhenRestingOnGround` | да/нет |  |
| `AllowCollideForce` | да/нет |  |
| `MinFallHeightForDamage` |  |  |
| `FallHeightDamageFactor` | число |  |
| `PitchRollYawFactor` | число |  |
| `GravityMult` | число |  |
| `ShockStandingTime` | целое |  |
| `ShockStunnedTimeLow` | целое |  |
| `ShockStunnedTimeHigh` | целое |  |
| `OrientToFlightPath` | да/нет |  |
| `FirstHeight` | целое |  |
| `SecondHeight` | целое |  |

```ini
Behavior = PhysicsBehavior ModuleTag_Example
    Mass = 1.0
    ShockResistance = 1.0
    ShockMaxYaw = 1.0
    ShockMaxPitch = 1.0
    ShockMaxRoll = 1.0
    ForwardFriction = ...
End
```
