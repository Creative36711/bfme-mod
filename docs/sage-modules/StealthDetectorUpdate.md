# StealthDetectorUpdate

`StealthDetectorUpdateModuleData` : `UpdateModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Update/StealthDetectorUpdate.cs`

| поле | тип | пояснение |
|---|---|---|
| `DetectionRate` | время, мс | How often, in milliseconds, to scan for stealthed objects in sight range. |
| `InitiallyDisabled` | да/нет |  |
| `DetectionRange` | целое |  |
| `CanDetectWhileGarrisoned` | да/нет |  |
| `CanDetectWhileContained` | да/нет |  |
| `ExtraRequiredKindOf` | одно значение из списка |  |
| `PingSound` | ParseAudioEventReference |  |
| `LoudPingSound` | ParseAudioEventReference |  |
| `IRParticleSysName` | ParseFXParticleSystemTemplateReference |  |
| `IRBrightParticleSysName` | ParseFXParticleSystemTemplateReference |  |
| `IRGridParticleSysName` | ParseFXParticleSystemTemplateReference |  |
| `IRBeaconParticleSysName` | ParseFXParticleSystemTemplateReference |  |
| `IRParticleSysBone` | ParseBoneName |  |
| `CancelOneRingEffect` | да/нет |  |
| `RequiredUpgrade` | ссылка на ассет |  |

```ini
Behavior = StealthDetectorUpdate ModuleTag_Example
    DetectionRate = 1000
    InitiallyDisabled = No
    DetectionRange = 1
    CanDetectWhileGarrisoned = No
    CanDetectWhileContained = No
    ExtraRequiredKindOf = ...
End
```
