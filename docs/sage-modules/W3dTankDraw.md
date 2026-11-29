# W3dTankDraw

`W3dTankDrawModuleData` : `W3dModelDrawModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Draw/W3dTankDraw.cs`

| поле | тип | пояснение |
|---|---|---|
| `TreadDebrisLeft` | ParseFXParticleSystemTemplateReference |  |
| `TreadDebrisRight` | ParseFXParticleSystemTemplateReference |  |
| `TreadAnimationRate` | число | How fast to move the tread texture, in texture units per second. |
| `TreadDriveSpeedFraction` | число |  |
| `TreadPivotSpeedFraction` | число |  |

```ini
Behavior = W3dTankDraw ModuleTag_Example
    TreadDebrisLeft = ...
    TreadDebrisRight = ...
    TreadAnimationRate = 1.0
    TreadDriveSpeedFraction = 1.0
    TreadPivotSpeedFraction = 1.0
End
```
