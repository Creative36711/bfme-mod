# LocomotorTemplate

`LocomotorTemplate` : `BaseAsset`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/LocomotorTemplate.cs`

| поле | тип | пояснение |
|---|---|---|
| `Surfaces` | ParseEnumFlags | Flags indicating the kinds of surfaces we can use. |
| `Speed` | ParseVelocityToLogicFrames | Max speed. |
| `SpeedDamaged` | ParseVelocityToLogicFrames | Max speed when "damaged". |
| `MinSpeed` | ParseVelocityToLogicFrames | We should never brake past this. |
| `TurnRate` | ParseAngularVelocityToLogicFrames | Max rate at which we can turn, in radians per logic frame. |
| `TurnRateDamaged` | ParseAngularVelocityToLogicFrames | Max turn rate when "damaged", in radians per logic frame. |
| `Acceleration` | ParseAccelerationToLogicFrames | Max acceleration. |
| `AccelerationDamaged` | ParseAccelerationToLogicFrames | Max acceleration when damaged. |
| `Lift` | ParseAccelerationToLogicFrames | Max lifting acceleration (flying objects only). |
| `LiftDamaged` | ParseAccelerationToLogicFrames | Max lift when damaged. |
| `Braking` | ParseAccelerationToLogicFrames | Max braking (deceleration). |
| `MinTurnSpeed` | ParseVelocityToLogicFrames | We must be doing >= this speed in order to turn. |
| `TurnPivotOffset` | число | Should we pivot around non-center? (-1.0 = rear, 0.0 = center, 1.0 = front) |
| `AllowAirborneMotiveForce` | да/нет | Can we apply motive force when airborne? |
| `PreferredHeight` | число | Our preferred height (if flying). |
| `PreferredHeightDamping` | число | How aggressively to adjust to preferred height. 1.0 = very much, 0.1 = gradually, etc. |
| `SpeedLimitZ` | ParseVelocityToLogicFrames | Try to avoid going up or down at more than this speed, if possible. |
| `ZAxisBehavior` | одно значение из списка | Z-axis behavior. |
| `Appearance` | одно значение из списка | How we should diddle the Drawable to imitate this motion. |
| `StickToGround` | да/нет | If true, can't leave ground. |
| `GroupMovementPriority` | одно значение из списка | Where to move - front, middle, back. |
| `DownhillOnly` | да/нет | Pinewood derby, moves only by gravity pulling downhill. |
| `MaxThrustAngle` | угол | locomotors only: how much we deflect our thrust angle. |
| `ThrustRoll` | число | Thrust roll around X axis. |
| `ThrustWobbleRate` | число | How fast thrust things "wobble". |
| `ThrustMinWobble` | число | How much thrust things "wobble". |
| `ThrustMaxWobble` | число | How much thrust things "wobble". |
| `CloseEnoughDist` | число | How close we have to approach the end of a path before stopping. |
| `CloseEnoughDist3D` | да/нет | Is 3D, for very rare cases that need to move straight down? |
| `WanderWidthFactor` | число |  |
| `WanderLengthFactor` | число |  |
| `WanderAboutPointRadius` | число |  |
| `AccelerationPitchLimit` | угол | Maximum amount we will pitch up under acceleration (including recoil). |
| `DecelerationPitchLimit` | угол |  |
| `BounceAmount` | ParseAngularVelocityToLogicFrames | How much simulating rough terrain "bounces" a wheel up. |
| `PitchInDirectionOfZVelFactor` | число | How much we pitch to response to z-speed. |
| `PitchStiffness` | число | How stiff the springs are forward and back. |
| `RollStiffness` | число | How stiff the springs are side to side. |
| `PitchDamping` | число | How good the shock absorbers are. |
| `RollDamping` | число | How good the shock absorbers are. |
| `UniformAxialDamping` | число | For attenuating the pitch and roll rates. |
| `ForwardAccelerationPitchFactor` | число | How much we pitch in response to acceleration. |
| `LateralAccelerationRollFactor` | число | How much we roll in response to acceleration. |
| `ForwardVelocityPitchFactor` | число | How much we pitch in response to speed. |
| `LateralVelocityRollFactor` | число | How much we roll in response to speed. |
| `Apply2DFrictionWhenAirborne` | да/нет | Apply "2D friction" even when airborne... useful for realistic-looking movement. |
| `Extra2DFriction` | ParseFrictionPerSec | Extra 2D friction to apply (via physics). |
| `AirborneTargetingHeight` | целое | The height transition at which I should mark myself as an AA target. |
| `LocomotorWorksWhenDead` | да/нет | Should locomotor continue working even when object is dead? |
| `CirclingRadius` | число | For flying things, the radius at which they circle their "maintain" destination. Positive = clockwise, negative = counterclockwise, 0 = smallest possible. |
| `HasSuspension` | да/нет | If true, calculate 4 wheel independent suspension values. |
| `CanMoveBackwards` | да/нет | If true, can move backwards. |
| `MaximumWheelExtension` | число | Maximum distance wheels can move down (negative value). |
| `MaximumWheelCompression` | число | Maximum distance wheels can move up (positive value). |
| `FrontWheelTurnAngle` | угол | How far the front wheels can turn. |
| `SlideIntoPlaceTime` | ParseTimeMillisecondsToLogicFramesFloat | How much we can fudge turning when ultra-accurate. |
| `RudderCorrectionDegree` | число |  |
| `RudderCorrectionRate` | число |  |
| `ElevatorCorrectionDegree` | число |  |
| `ElevatorCorrectionRate` | число |  |
| `TurnTime` | целое | Max rate at which we can turn, in radians per logic frame. |
| `TurnTimeDamaged` | целое | Max turn rate when "damaged", in radians per logic frame. |
| `SlowTurnRadius` | число |  |
| `FastTurnRadius` | число |  |
| `NonDirtyTransform` | да/нет |  |
| `PreferredAttackHeight` | целое |  |
| `AeleronCorrectionDegree` | число |  |
| `AeleronCorrectionRate` | число |  |
| `SwoopStandoffRadius` | число |  |
| `SwoopStandoffHeight` | число |  |
| `SwoopTerminalVelocity` | число |  |
| `SwoopAccelerationRate` | число |  |
| `SwoopSpeedTuningFactor` | число |  |
| `FormationPriority` | одно значение из списка |  |
| `BackingUpSpeed` | процент |  |
| `ChargeAvailable` | да/нет |  |
| `ChargeSpeed` | процент |  |
| `TurnThreshold` | число |  |
| `TurnThresholdHS` | целое |  |
| `EnableHighSpeedTurnModelconditions` | да/нет |  |
| `UseTerrainSmoothing` | да/нет |  |
| `WaitForFormation` | да/нет |  |
| `MaxTurnWithoutReform` | целое |  |
| `AccDecTrigger` | число |  |
| `WalkDistance` | целое |  |
| `MaxOverlappedHeight` | целое |  |
| `CrewPowered` | да/нет |  |
| `BackingUpStopWhenTurning` | да/нет |  |
| `BackingUpDistanceMin` | целое |  |
| `BackingUpDistanceMax` | целое |  |
| `BackingUpAngle` | число |  |
| `LookAheadMult` | число |  |
| `ScalesWalls` | да/нет |  |
| `ChargeIgnoresCondition` | да/нет |  |
| `BurningDeathRadius` | целое |  |
| `BurningDeathIsCavalry` | да/нет |  |
| `TurnWhileMoving` | да/нет |  |
| `RiverModifier` | процент |  |

```ini
Behavior = LocomotorTemplate ModuleTag_Example
    Surfaces = ...
    Speed = ...
    SpeedDamaged = ...
    MinSpeed = ...
    TurnRate = ...
    TurnRateDamaged = ...
End
```
