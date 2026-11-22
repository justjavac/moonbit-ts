# G1 lexer 能力矩阵

登记范围为 ECMA-262 2025 词法规则、固定 TS 6.0.3 的词汇分类与 JSX/XHTML 词法支撑，Unicode 属性固定为 17.0.0；当前验收平台为 Windows x64 native。

| 能力 | 已实现行为 | 源码 / 主要测试 | 任务证据 |
| --- | --- | --- | --- |
| 词汇与标点 | 158 稳定 kind、85 words、59 标点、12 flags；完整拼写确认与最长匹配 | schema/lexer.tokens.tsv；lexer/registry_test、punctuator_test、punctuator_wbtest | P1-01、P1-07 |
| Unicode 名称 | 固定 ID_Start / ID_Continue / Zs，附加 ECMAScript `$ / _ / ZWNJ / ZWJ`；全位置差分 | lexer/unicode_tables_generated；registry_ucd_test | P1-01 |
| 原始 UTF-8 | owning byte view、不归一；逐 consumed region 检查；坏字节恢复及 byte span | source/utf8；utf8_test、lexer/bulk_test、trivia_test | P1-02、P1-12 |
| 坐标 | byte / UTF-16、BOM、astral、CRLF、四种行终止符；长行 sparse checkpoints | source/lines；lines_test | P1-02 |
| trivia | 全部 whitespace、hashbang、line/block comments、Script/CommonJs Annex B HTML；Collect/Skip | lexer/scanner；trivia_test | P1-03 |
| identifier/private | 原文、Unicode escapes、keyword 标记；按需 canonical owning UTF-8，private `#` 校验 | lexer/identifiers；identifier_test、value_contract_test | P1-04、P1-14 |
| 数字 | decimal/fraction/exponent、radix、separator、BigInt、legacy 标记、非法后缀与恢复；保留 raw | lexer/numbers；number_test | P1-05 |
| 字符串 | JS escapes、continuations、Annex B 标记、raw UTF-8 与 cooked UTF-16 / lone surrogate 分层 | lexer/strings、escapes、cooked；string_test | P1-06 |
| regexp 词法 | caller-selected body / class / escape / delimiter；d/g/i/m/s/u/v/y、重复与 u/v 冲突；owning parts | lexer/regexp；regexp_test | P1-07 |
| template | 四种 roles、嵌套续段由 caller 选 goal；source / TV / TRV、CR 归一与 tagged undefined | lexer/templates；template_test | P1-08 |
| JSX 词法 | tag / text / quoted attribute、Unicode/hyphen names、raw whitespace、边界与 encoding | lexer/jsx；jsx_test | P1-09 |
| JSX references | 253 固定 XHTML named entities、decimal / hexadecimal numeric references；unknown 保留 raw | lexer/jsx_entities；jsx_test、生成校验 | P1-09 |
| seven goals | Div、RegExp、TemplateTail、RegExpOrTemplateTail、JsxTag、JsxText、JsxAttribute | lexer/scanner；checkpoint_test、jsx_test、bench/lexer/fixture_test | P1-09～P1-13 |
| lookahead/rescan | inline pending Token、逻辑/物理 cursor、目标切换、EOF replay；不重复表与诊断 | lexer/scanner；scanner_test、checkpoint_test、jsx_test | P1-10、P1-11 |
| checkpoint | owning handle、lazy owner-free markers、single-use、nested / ABA / foreign / expired / latest；默认深度 128 | lexer/checkpoints；checkpoint_test、checkpoint_wbtest | P1-10 |
| 表与值生命周期 | optional token/comment tables、显式 capacity、rewind 保留容量；owning values 与 source-local cooked cache | lexer/scanner、cooked；capacity_test、value_contract_test、string/template/jsx tests | P1-06、P1-10、P1-13 |
| ASCII/SIMD | 十种安全 ASCII regions、全部 byte/lane/tail、owning copy 与 Unicode 回退；默认 Scalar，显式 Simd | lexer/ascii_bulk；ascii_bulk_wbtest、bulk_test | P1-12、P1-13、ADR-0003 |
| 正确性与 fuzz | 38 固定 traces、生成 grammar oracle、49,152 expanded raw mutations；有界 reducer 与已固定 EOF 回归 | internal/lexcheck；fixtures_test、fuzz_test；test/fixtures/lexer | P1-11～P1-13 |
| 原生性能与内存 | 普通 / decoded / cache / 全 goals 36,000 原始时间样本、27 retained/released processes、实际 C ABI | bench/lexer；docs/evidence/p1-13-* | P1-13 |
| 覆盖率 | 手写 lexer 与现有手写前端均达到 95%；生成表另外核对；缺失源、未知分类、源码 digest 变化失败 | tools/analyze_coverage、verify_coverage、verify_lexer_gate；所有脚本为 .mbtx | P1-14 |

上表源码路径相对 src，任务证据在 docs/evidence。API、encoding、rollback 和费用边界见 [LEXER.md](LEXER.md)，独立 oracle 与 metamorphic 的区别见 [LEXER_TESTING.md](LEXER_TESTING.md)。

## 后续阶段负责的规则

| 规则 | 关闭阶段 |
| --- | --- |
| division/regexp、template/brace 的 grammar goal 选择，赋值/ASI/strict/await/yield、untagged invalid escape | P2 |
| regexp pattern 的完整语法与 early errors | P2-06 |
| TS closing-angle splitting、generic/TSX 歧义、JSX element/fragment/member grammar | P3 |
| lexical binding / private name 作用域与跨节点 early errors | P4 |
| JSX child whitespace 与最终 lowering | P5 |
| 类型检查、项目编译、生产性能与跨系统/架构 | P6～P8 |

source/defer 等词汇只保留 proposal 分类。原生源码的 UTF-8 合法性、词法合法性、parser 上下文和语义规则分别有明确责任；G1 的完成声明以本表的已登记词法能力为范围。

## 覆盖率口径

使用独立的 _build/coverage-native 目录清理旧 runtime counters，仅执行 native 插桩测试。MoonBit coveralls-format 报告提供 compiler-tracked source lines：null 行不计入分母，正计数表示该行关联的插桩点被执行；这不是 branch coverage，也不能证明每条语义规则都覆盖。关键分支仍由上表功能矩阵、固定 oracle 和专项测试验收。

手写 lexer 包含 src/lexer 全部手写 .mbt；手写前端包含 lexer、source、ast、diagnostics、parser、codegen、cmd 与根 facade。只排除测试、benchmark/example/fuzz harness，以及明确登记的五份 generated 表；新生成文件必须先登记，当前核心源码缺失时检查失败。报告保留所有分组和未覆盖行，generated 的覆盖率不并入手写成绩。

当前 clean native 结果为 lexer **794 / 805 = 98.63%**，手写前端 **1,762 / 1,847 = 95.40%**；五份生成源码的 tracked lines 为 1,182 / 1,192，并另有完整数据 / registry / entity 校验。测试数量以最终 P1-14 原始验证日志为准，coverage / debug 构建没有参加 P1-13 release 成绩。

```powershell
moon run --release --target native --deny-warn tools/verify_coverage.mbtx --report _build/new-coverage
moon run --release --target native --deny-warn tools/verify_lexer_gate.mbtx _build/new-coverage-summary.json _build/new-lexer-gate.json
moon test --target native --deny-warn tools/analyze_coverage.mbtx
```

维护脚本锁定 async 0.22.4；结果使用新路径，避免覆盖历史。gate 工具将当前 source 的 MD5 与实际 coverage source_digest 核对，并保存 SHA256；同时核对 P1-13 七份登记热点 lexer source 的 SHA256。P1-13 原始样本的构建、语料与计时边界仍以各原始报告为准。
