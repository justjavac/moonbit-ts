# 普通函数与参数合同

P2-03.02 已验收，见 [原生证据](evidence/P2-03.02.md)；后续函数/arrow/async/generator 交叉状态以 PROGRESS.md 为准。

## 语法与表示

支持普通 function declaration 和 expression。声明要求名称，表达式允许匿名或具名；名称保存 Binding role 和原始 source byte span。参数为 BindingIdentifier、array/object binding pattern、plain `=` default 或最后一个 RestElement。普通参数允许尾逗号，rest 不允许 initializer、后续参数或尾逗号；rest 的参数可以是 identifier 或 binding pattern。Computed keys 和 default RHS 保持普通 expression，不能当作 BoundNames。

FunctionExpression 追加稳定 kind 63，schema 升至 9，原有 1–62 IDs 不变。与 FunctionDeclaration 共用八个 extras words：name?、parameter range、body、return type?、type-parameter range、reserved zero。公共投影和 traversal 的 child 顺序为 name、type parameters、parameters、return type、body；匿名名称不占 child。热记录保持四个 UInt32，新增生产路径不建立递归对象 AST。

## 函数边界和 early errors

在参数解析前进入普通函数上下文，允许 default RHS 中的 `new.target`。参数中的嵌套函数和函数体均不能访问调用者的 loop、switch 或 label jump target；退出后恢复 strict、function depth、loops、switches、label base 及共享 scratch 长度。Raised budget stop 丢弃整个 parser Context，入口仍返回 owning、可验证的结构化结果。

Sloppy、simple 参数列表允许重复名称；strict 或 non-simple 列表拒绝 canonical duplicate BoundNames，包括 Unicode escapes。严格函数名称及参数拒绝 eval、arguments 和严格保留字。仅遍历 parameter target slots 收集名字，computed key、default RHS 和其中的嵌套函数不参与外层重复检查。Body 的实际 directive prologue 决定 retroactive strict 检查；non-simple 参数与直接 `"use strict"` directive 的组合总是错误，即使外层已经 strict。Escaped/parenthesized strings 及普通 block 内的 strings 不激活函数 strict。

重复名称检查使用 source-local、可复用的整数槽，canonical bytes 只在需要时解码。Simple/default identifier 参数直接复用 scanner 已分类的 Token，pattern 内的 BoundNames 才从 target fields 收集，关闭 token table 也不需要保留整份 stream。散列碰撞必须比较实际名称，所有扫描/探测计入单调 work budget。一个函数的临时 token/slot 数据不暴露给 Tree，Tree/Builder 的只读 projection 继续共享同一实现。

当前普通函数的 await/yield 名称许可沿用 source goal 与 strict keyword 合同；async/generator、arrows、HomeObject/super 和完整 for-head/Annex B 交叉分别由 P2-03.03–.06 实施。跨作用域声明重复、hoisting 等由 P4 的 scopes 负责。

## Printer 与验收

声明和表达式共用函数 header/body printer，复杂参数保留语法和 source-backed Unicode/escape bytes。函数表达式支持 assignment、return、call/member/tagged/new 位置；statement prefix 在省略 paren nodes 时恢复必要分组。函数体按自身 directive prologue 输出，参数与 body 之间的注释按 source order 消费。

验收包含 native before/after probe、typed AST/nullable fields/child order/旧 kind IDs、strict/simple/non-simple/duplicate/context 矩阵、三 source goals × 两 parens × 四 optional tables、pretty/compact fixed points、UTF-8 byte/UTF-16 坐标、恢复/预算/old snapshots、现有固定与生成回归、全量 native debug/release、真实 generated-C ABI，以及成功 functions corpus 的两轮原生时间和六个独立 PID 内存证据。任何失败与测量指纹保留原样；本项完成不等于 G2 或完整 P0–P8 goal 完成。
