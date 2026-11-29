# SlowDeathBehavior

`SlowDeathBehaviorModuleData` : `UpdateModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Behaviors/SlowDeathBehavior.cs`

| поле | тип | пояснение |
|---|---|---|
| `DeathFlags` | ParseEnumFlags |  |
| `ProbabilityModifier` | целое |  |
| `ModifierBonusPerOverkillPercent` | процент |  |
| `SinkRate` | ParseVelocityToLogicFrames |  |
| `SinkDelay` | время, мс |  |
| `SinkDelayVariance` | время, мс |  |
| `DestructionDelay` | время, мс |  |
| `DestructionDelayVariance` | время, мс |  |
| `FlingForce` | целое |  |
| `FlingForceVariance` | целое |  |
| `FlingPitch` | целое |  |
| `FlingPitchVariance` | целое |  |
| `OCL` | одно значение из списка |  |
| `FX` | одно значение из списка |  |
| `Weapon` | одно значение из списка |  |
| `FadeDelay` | целое |  |
| `FadeTime` | целое |  |
| `Sound` | строка |  |
| `DecayBeginTime` | целое |  |
| `ShadowWhenDead` | да/нет |  |
| `DoNotRandomizeMidpoint` | да/нет |  |

```ini
Behavior = SlowDeathBehavior ModuleTag_Example
    DeathFlags = ...
    ProbabilityModifier = 1
    ModifierBonusPerOverkillPercent = ...
    SinkRate = ...
    SinkDelay = 1000
    SinkDelayVariance = 1000
End
```
