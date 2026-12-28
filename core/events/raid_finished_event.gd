class_name RaidFinishedEvent
extends GxEvent
## 只在 FinishRaidCommand 首次完成结算时发送。
var success := false
var metrics: Dictionary = {}
