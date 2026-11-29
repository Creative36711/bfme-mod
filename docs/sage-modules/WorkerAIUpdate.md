# WorkerAIUpdate

`WorkerAIUpdateModuleData` : `SupplyAIUpdateModuleData`  
источник: OpenSAGE `src/OpenSage.Game/Logic/Object/Update/AIUpdate/WorkerAIUpdate.cs`

| поле | тип | пояснение |
|---|---|---|
| `RepairHealthPercentPerSecond` | процент |  |
| `BoredTime` | время, мс |  |
| `BoredRange` | целое |  |
| `UpgradedSupplyBoost` | целое |  |
| `HarvestTrees` | да/нет |  |
| `HarvestActivationRange` | целое |  |
| `HarvestPreparationTime` | время, мс |  |
| `HarvestActionTime` | время, мс |  |

```ini
Behavior = WorkerAIUpdate ModuleTag_Example
    RepairHealthPercentPerSecond = ...
    BoredTime = 1000
    BoredRange = 1
    UpgradedSupplyBoost = 1
    HarvestTrees = No
    HarvestActivationRange = 1
End
```
