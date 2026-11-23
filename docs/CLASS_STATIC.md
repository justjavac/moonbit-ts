# Class static blocks 与 private 局部声明

P2-04.04 已完成：671 native debug/release、16个完整命令、100完整C定义、6000raw samples/六PID/388冻结期unchanged指纹与最终机器审核通过；证据见 [P2-04.04](evidence/P2-04.04.md)。Parser、AST、printer 与产品基准均为纯 MoonBit native，完整goal按 [PROGRESS](../PROGRESS.md) 继续。

## 语法与上下文

未转义的 `static` 后接 `{` 进入 static block，允许换行。`static()` 是普通方法名，`static = value` 是字段；转义拼写不引入 static modifier。一个 class 可有多个 static blocks，与 fields/methods 保持源码顺序。

Static block 是独立 strict 范围，重建 functions、loops、switches、labels、parameters、Await/Yield 权限。允许 `this`、`new.target` 和 `super.property`，禁止 `super()`、直接 return、直接 await、for-await 和 await-using。CommonJS 的顶层 return 许可也在此中断。其字符串语句不是 function/script directive prologue。

Static body 使用 `+Await` 预留 await 名称与外层 arrow formals，再诊断直接 suspension。普通 arrow body 重建 Await/Yield，因此 Script/CommonJS 中 `static { () => await; }` 合法，`static { (await) => 1; }` 非法；Module 中 await 名称继续受模块规则约束。Async arrow 自身可以 await。普通 function/method 和 nested field initializer 重建自己的许可；class name、heritage 与 computed key 保留 caller 权限。

`arguments` 的 lexical 限制使用 None/Field/Static 标量。Arrow 继承限制，普通 function/method 清除；nested class computed key 保留 caller 限制。Field 与 static body 使用不同诊断。正常/错误退出恢复 caller frame，work/node/depth 预算继续约束嵌套解析。

## Private 声明

一个 owning ClassBody 的 private 声明按 canonical UTF-8 名称比较，支持普通 Unicode、`\uXXXX` 和 `\u{...}` 转义。同名 getter/setter 配对要求 staticness 相同；重复 getter/setter、field/method 冲突、static/instance 冲突及配对后再次声明均拒绝。Public 重名方法保持合法，`#constructor` 与 static public `prototype` 沿用已实现的规则。

声明计数在既有 member pass 中收集。只有至少两个 private 声明才扩展一个可复用的平坦 ClassPrivateSlot 数组；FNV-1a 摘要用于索引，摘要相同后仍比较完整 canonical bytes。普通名称直接使用 source view，只有 escaped spelling 需要解码。没有每类 Map、解码 String 表或 owning Class 对象。

校验在完整 member range 解析后进行，只读取该 class 的直接声明。Nested class、computed key、initializer 和 method body 不污染外层表。Scratch 在正常/错误校验出口及 parser/checkpoint frontier 均为空，因此不增加 ParserState frontier；容量复用，槽只保存数字 ID/摘要/位。Private references、brand resolution 与 declaration binding conflicts 由 P4 完成。

## AST 与打印

Schema v16 追加 StaticBlock72，保留原 1～71 IDs 与 flags。HotNode 保存 body start/body length/reserved zero，直接引用共享 statement list，不增加 Block wrapper 或额外 cold record。ClassBody 接受 PropertyDefinition、MethodDefinition、StaticBlock 和 recovered ErrorNode。Builder/Tree 检查 list item kinds、reserved bits、flags、ranges、spans 与 postorder edges。

Printer 输出实际 statement list、comments 与成员顺序，不重新激活 directive prologue；拒绝 recovered static/private 树和输出/depth 预算溢出。逐字段 semantic comparator 包含 StaticBlock、所有子列表、roles、flags 与 nullable payload。

## 参考与性能边界

固定 Yuku commit `f215d1f25322751162ec46219dfde5c7314396c4` 的完整 `class-static-block-await-context.js`、原 snapshot 和 MIT LICENSE 已保存。该 snapshot 接受 static body await；目标用 InvalidStaticAwait1058 拒绝，Node 的非执行 `--check` 同样拒绝。Native comparator 保留整个 AST 与原诊断表，另显式核对目标差异，该源不计为成功 round trip。

72 个 Node 语法记录中，68 个当前适用的 static/private 上下文检查与 native CLI 一致。其余四个是两种 lexical/var 冲突在两个 source goals 下的检查，完整保留并登记 P4。Node 仅用于独立测试，不成为产品依赖或包装。

成功语料包含 static control flow、nested classes、ordinary/async/generator functions、private Unicode/escape accessor pairs 和每类 64 个 private declarations 的 dense table。原生驱动保存全部时间 samples、独立 memory processes、实际 C ABI 与冻结指纹。不同语料不能推导历史速度比；CPU/RC/allocator profile、完整 class gate 和跨系统验收继续后续任务。
