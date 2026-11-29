# TransportContain

`TransportContainModuleData` : `OpenContainModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Contain/TransportContain.cs`

| поле | тип | пояснение |
|---|---|---|
| `PassengersAllowedToFire` | да/нет |  |
| `Slots` | целое |  |
| `HealthRegen%PerSec` | целое |  |
| `BurnedDeathToUnits` | да/нет |  |
| `ExitDelay` | целое | Delay between successive exits |
| `GoAggressiveOnExit` | да/нет |  |
| `DoorOpenTime` | целое | it seems like there's some default value for DoorOpenTime because 1) I was able to pause after starting an evac of a humvee and before anybody left 2) the inis have comments about how setting DoorOpenTime to 0 stops the DOOR_1_OPENING/CLOSING flags from being set |
| `ScatterNearbyOnExit` | да/нет |  |
| `OrientLikeContainerOnExit` | да/нет |  |
| `KeepContainerVelocityOnExit` | да/нет |  |
| `ExitPitchRate` | целое |  |
| `ExitBone` | ParseBoneName |  |
| `DestroyRidersWhoAreNotFreeToExit` | да/нет |  |
| `InitialPayload` |  |  |
| `NumberOfExitPaths` | целое | Defaults to 1. Set 0 to not use ExitStart/ExitEnd, set higher than 1 to use ExitStart01-nn/ExitEnd01-nn |
| `ArmedRidersUpgradeMyWeaponSet` | да/нет |  |
| `WeaponBonusPassedToPassengers` | да/нет |  |
| `DelayExitInAir` | да/нет |  |
| `ObjectStatusOfContained` | набор флагов |  |
| `PassengerFilter` |  |  |
| `ShowPips` | да/нет |  |
| `TypeOneForWeaponSet` | одно значение из списка |  |
| `TypeTwoForWeaponSet` | одно значение из списка |  |
| `TypeOneForWeaponState` | одно значение из списка |  |
| `TypeTwoForWeaponState` | одно значение из списка |  |
| `PassengerBonePrefix` |  |  |
| `KillPassengersOnDeath` | да/нет |  |
| `ManualPickUpFilter` |  |  |
| `EjectPassengersOnDeath` | да/нет |  |
| `CanGrabStructure` | да/нет |  |
| `GrabWeapon` | ParseIdentifier |  |
| `FireGrabWeaponOnVictim` | да/нет |  |
| `ReleaseSnappyness` | число |  |
| `ForceOrientationContainer` | да/нет |  |
| `CollidePickup` | да/нет |  |
| `AllowOwnPlayerInsideOverride` | да/нет |  |
| `BoneSpecificConditionState` |  |  |
| `FadeFilter` |  |  |
| `UpgradeCreationTrigger` |  |  |
| `FadePassengerOnEnter` | да/нет |  |
| `EnterFadeTime` | целое |  |
| `FadePassengerOnExit` | да/нет |  |
| `ExitFadeTime` | целое |  |
| `ConditionForEntry` | ParseAttributeEnum |  |

```ini
Behavior = TransportContain ModuleTag_Example
    PassengersAllowedToFire = No
    Slots = 1
    HealthRegen%PerSec = 1
    BurnedDeathToUnits = No
    ExitDelay = 1
    GoAggressiveOnExit = No
End
```
