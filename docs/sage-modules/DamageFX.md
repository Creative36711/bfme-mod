# DamageFX

`DamageFX` : `BaseAsset`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Damage/DamageFX.cs`

| поле | тип | пояснение |
|---|---|---|
| `ThrottleTime` | время, мс |  |
| `AmountForMajorFX` | число |  |
| `MajorFX` | ParseFXListReference |  |
| `MinorFX` | ParseFXListReference |  |
| `VeterancyMajorFX` | ParseFXListReference |  |
| `VeterancyMinorFX` | ParseFXListReference |  |

```ini
Behavior = DamageFX ModuleTag_Example
    ThrottleTime = 1000
    AmountForMajorFX = 1.0
    MajorFX = ...
    MinorFX = ...
    VeterancyMajorFX = ...
    VeterancyMinorFX = ...
End
```
