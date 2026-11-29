# W3dTreeDraw

`W3dTreeDrawModuleData` : `DrawModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Draw/W3dTreeDraw.cs`

| поле | тип | пояснение |
|---|---|---|
| `ModelName` | ParseModelReference |  |
| `TextureName` | ParseTextureReference |  |
| `DoTopple` | да/нет |  |
| `DoShadow` | да/нет |  |
| `ToppleFX` | ParseFXListReference |  |
| `BounceFX` | ParseFXListReference |  |
| `KillWhenFinishedToppling` | да/нет |  |
| `SinkDistance` | целое |  |
| `SinkTime` | целое |  |
| `MoveOutwardTime` | целое |  |
| `MoveInwardTime` | целое |  |
| `MoveOutwardDistanceFactor` | число |  |
| `DarkeningFactor` | число |  |
| `MorphTime` | целое |  |
| `TaintedTree` | да/нет |  |
| `FadeDistance` | целое |  |
| `FadeTarget` | целое |  |
| `MorphFX` | ParseFXListReference |  |
| `MorphTree` | ParseIdentifier |  |

```ini
Behavior = W3dTreeDraw ModuleTag_Example
    ModelName = ...
    TextureName = ...
    DoTopple = No
    DoShadow = No
    ToppleFX = ...
    BounceFX = ...
End
```
