# AutoDepositUpdate

`AutoDepositUpdateModuleData` : `UpdateModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Update/AutoDepositUpdate.cs`

| поле | тип | пояснение |
|---|---|---|
| `DepositTiming` | время, мс | How often, in logic frames, to give money to the owning player. |
| `DepositAmount` | целое | Amount of cash to deposit after every . |
| `InitialCaptureBonus` | целое | One-time capture bonus. |
| `ActualMoney` | да/нет |  |
| `UpgradedBoost` |  |  |
| `Upgrade` | ссылка на ассет |  |
| `UpgradeBonusPercent` | процент |  |
| `UpgradeMustBePresent` |  |  |
| `GiveNoXP` | да/нет |  |
| `OnlyWhenGarrisoned` | да/нет |  |

```ini
Behavior = AutoDepositUpdate ModuleTag_Example
    DepositTiming = 1000
    DepositAmount = 1
    InitialCaptureBonus = 1
    ActualMoney = No
    UpgradedBoost = ...
    Upgrade = FX_Foo
End
```
