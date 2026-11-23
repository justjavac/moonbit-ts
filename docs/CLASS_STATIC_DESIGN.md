# P2-04.04 static blocks / private names 预备输入

P2-04.03 测量期间准备的下一项设计；不是实现或验收证据，只有 .03 完整验收后才能认领。

1. 追加 StaticBlock72/schema16，使用 hot range start/length/reserved zero，直接保存 source-ordered StatementList，不额外包装 Block。ClassBody 接受 fields/methods/StaticBlock/recovered ErrorNode，children/span/flags/builder/validation/printer 与 native ABI 一起验收。
2. unescaped static 后跟 `{` 进入 static block。保持 strict，重建 Return/Await/Yield/loops/switches/labels/parameters frame；new.target 与 super property 合法，super call 禁止。StatementList 不启用 function/script directive prologue，resource-management 按显式 profile 检查。
3. static block 与 field initializer 都限制 lexical arguments，普通 function/method 重建边界，arrow 继承。先设计可区分 None/Field/Static 的标量表示及对应诊断，核对 save/restore/checkpoint/arrow rejection key 全部状态；以真实 C 尺寸为准，不预先声明 enum/Bool ABI 相同。
4. 本地 private declarations canonical 比较，包含 escaped/UTF8 名称。一个 getter/setter 同名配对须为相同 staticness；重复 getter/setter、field/method 冲突及 static/instance 冲突拒绝。#constructor 和 static public prototype 沿用已接入的局部规则，public 重名方法仍合法。
5. 私有名表按 class owner 隔离；nested class、computed key、initializer、method body 不得污染外层声明表。设计可复用的平坦 source-span/hash scratch，避免每个 class/property 创建解码 String/Map；仅实际 private 成员触发存储。跨作用域 private references/binding/brand resolution 仍由 P4 完成。
6. .01/.02/.03 中 static-block unsupported 源迁入当前接受矩阵与完整语义/范围检查，历史记录保留。新增 static/per-name rules、nested/arrow/function boundaries、strict/ASI/resource/context、round trips、恢复 anchors、预算与 owning 生命周期、完整 checkpoint 变异。
7. 固定源与原 snapshots 保留整源。class-static-block-await-context、semantic/super-in-class-field-key 与原 function/class manifests 的 deferred 源按实际依赖登记；上游与目标规范差异明确报告，不能通过切片或丢字段关闭验收。
8. 完成真实 before/after、native debug/release、旧 fixed/generated oracle、完整 C ABI/definitions、成功综合语料时间/六进程内存、冻结指纹和机器审核才 DONE。完整 class gate 仍由 .05 收口，P8 性能与跨系统 goal 继续。
