# W3dModelDraw

`W3dModelDrawModuleData` : `DrawModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Draw/W3dModelDraw.cs`

| поле | тип | пояснение |
|---|---|---|
| `DefaultConditionState` |  |  |
| `ConditionState` |  |  |
| `DefaultModelConditionState` |  |  |
| `ModelConditionState` |  |  |
| `IgnoreConditionStates` | набор флагов |  |
| `AliasConditionState` |  |  |
| `TransitionState` |  |  |
| `OkToChangeModelColor` | да/нет |  |
| `ReceivesDynamicLights` | да/нет |  |
| `ProjectileBoneFeedbackEnabledSlots` | набор флагов |  |
| `AnimationsRequirePower` | да/нет |  |
| `ParticlesAttachedToAnimatedBones` | да/нет |  |
| `MinLODRequired` | одно значение из списка | Minimum level of detail required before this object appears in the game. |
| `ExtraPublicBone` | ParseBoneName |  |
| `AttachToBoneInAnotherModule` | ParseBoneName |  |
| `TrackMarks` | ParseTextureReference |  |
| `TrackMarksLeftBone` | ссылка на ассет |  |
| `TrackMarksRightBone` | ссылка на ассет |  |
| `InitialRecoilSpeed` | число |  |
| `MaxRecoilDistance` | число |  |
| `RecoilSettleSpeed` | число |  |
| `IdleAnimationState` |  |  |
| `AnimationState` |  |  |

```ini
Behavior = W3dModelDraw ModuleTag_Example
    DefaultConditionState = ...
    ConditionState = ...
    DefaultModelConditionState = ...
    ModelConditionState = ...
    IgnoreConditionStates = ...
    AliasConditionState = ...
End
```
