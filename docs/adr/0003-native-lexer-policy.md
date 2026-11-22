# ADR-0003：以完整 native 语料决定 lexer 默认策略

状态：Accepted。日期：2026-11-21。决策与自检：Codex，按已授权实施 goal；依据 P1-12 压力基准与 P1-13 固定普通语料。后续平台重新验收，不从 Windows 推定其他系统成绩。

## 背景

P1-12 在 source-dominant ASCII run 上验证了 bulk / SIMD 的收益，实际计时含输入适配、tables 与释放。P1-13 又固定了真实 JS / TS source 与 controlled JS / UTF-8 / literals / JSX，逐项核对词法目标，并比较全部 token / comment 开关、预留容量及值请求成本。

所有 native 输入没有 JS / NAPI 传输层。当前 v128_load 的 FixedArray 适配仍是原生内部的一次实际复制，需按 owning source 计入时间和内存。长连续 run 的结果不能决定普通短 token 的默认策略。

## 决定

默认保留 BulkPolicy::Scalar；caller 可以显式使用 Simd。Simd 在足够长安全前缀出现后才复制当前 source view，cache 不跨 generation。默认 token / comment capacity hint 为 0，允许 caller 明确预留；关闭表时忽略其 hint。原型 parser 继续采用这些默认值。

默认 scanner 不构建 cooked store；需要 decoded 值的用户显式建立 source-local CookedStore，沿用 [ADR-0002](0002-cooked-utf16.md) 的 owning UTF-16、role/flavor 与 immutable value 契约。

内部 lexical-goal 重读在原地更新 token 后返回 Bool，省去仅供内部 peek / next 使用的临时 Some(Token)。公开 rescan_regexp / rescan_template 保持 Option[Token] 契约，source / tables / checkpoint 语义不变。

## 依据与取舍

| 方案 | 实际依据 | 取舍 |
| --- | --- | --- |
| 自动统一 Simd | 两轮普通 real-js-encode 的 median 常慢于 Scalar，small / mixed workloads 结果不普遍稳定；长 run 则稳定受益 | 保留显式 Simd，不把压力比值泛化为默认加速 |
| 按 source bytes 自动预留所有 token 表 | 同样 byte 长度的长 literal、comments 与 dense declarations 有不同 token 数；bytes/8 hint 在部分输入扩容或过量预留 | 默认 0，提供已验证的 explicit hint / exact 对照，避免无依据的全局内存预算 |
| 隐含填 cooked 值 | cold decode / intern / release 是实际额外工作，cache hit仍有请求与部分 uncached readers | 扫描保持 raw，按需请求，成本单列 |
| 内部 Option token 重读结果 | peek / next 只需成功标记和已有 peek_token，C 中原 Some(Token) 有直接分配点 | 返回 Bool，保留公开 Option API；C 与完整 native fuzz / timing 复验 |

固定 corpus 并非所有真实项目的总体分布；当前 source loading / supplied goal construction 不在 lexer timer，capacity copy 数是注明 ABI 的模型，动态 allocator event count 未测。WorkingSet / private / peak 另由 acknowledged native processes 测量，释放后 allocator 可保留页面。

## 后续

跨系统与 toolchain 升级重跑固定正确性、C / ABI 与普通语料；未来若 SIMD API 支持 owning BytesView 直接 load，或新的代表性项目证据支持自动策略，用新 ADR 替代本决定。[ADR-0001](0001-native-ast-layout.md) 的 AST 布局与 ADR-0002 的值存储不变。

证据：[P1-12](../evidence/P1-12.md)、[P1-13 初始普通基准](../evidence/p1-13-baseline-summary.md)。P1-13 最终复验与内存结果在任务证据中保存。
