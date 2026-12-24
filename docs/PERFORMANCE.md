# TypeScript 解析与类型擦除性能

0.1.0 的数据采集于 WSL2 Ubuntu 24.04 x86-64，Intel Core i7-13650HX，进程固定在来宾逻辑 CPU 6。MoonBit 驱动用 Moon `0.1.20261130`、moonc `v1.0.0-rc1+ee56f1f38-nightly` 和 GCC 13.3 构建 native release，使用 mimalloc。对照版本为 Yuku 0.28.1、Oxc Parser 0.160.0、SWC ECMA Parser 48.1.0、TypeScript Go 7.0.2、mizchi/ts 0.6.0 和 MoonBit Tree-sitter 0.1.0（TypeScript grammar 0.23.2）。

计时从已预载的源码开始，包含解析、原生树构建、语法错误检查和顶层计数。文件读取、输入解码、进程启动、类型擦除和类型检查在计时外。MoonBit Tree-sitter 每次从头解析，复用 parser 并重置状态。Oxc 同时测量每次新建 arena 和复用 arena 两种方式。各引擎使用自己的树结构、语法校验、内存回收和注释策略。

每个文件按正序和逆序各测一轮，每轮预热 20 批、采集 80 批。小于 1,024 B 时每批解析 16 次，小于 16,384 B 时每批 4 次，更大文件每批 1 次。所有成功的运行均核对输入字节数和 FNV-1a 指纹。主流驱动还核对同一文件的 AST 顶层语句数。MoonBit Tree-sitter 计 CST 的命名子节点，mizchi/ts 计模块中多个分类列表的元素，计数用于检查各自的结果稳定性。全局声明文件向支持源码目标配置的驱动请求 Script 模式。

Yuku 取本项目参考的提交 `f215d1f25322751162ec46219dfde5c7314396c4`，用 Zig 0.17.1 构建 x86-64 baseline、ReleaseFast 目标。驱动直接调用 Zig parser，每次创建和释放 AST，关闭注释收集与 token 保留，按扩展名选择 TS、TSX 或声明文件模式。[Yuku parser 入口](https://github.com/yuku-toolchain/yuku/blob/f215d1f25322751162ec46219dfde5c7314396c4/src/parser/parser.zig#L594)

## 与主流解析器对比

表中耗时单位为 ms/文件，范围来自两轮各自的中位数。三列倍率均按同一轮计算。「对常规入口最快」比较各解析器的常规入口，「对全部模式最快」再计入 Oxc 的 arena 复用。

| 语料 | 字节 | moonbit-ts | Yuku | Oxc 新建 | Oxc 复用 | SWC | TS7 | 本库 ÷ Yuku | 对常规入口最快 | 对全部模式最快 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| TSX 示例 | 317 | 0.00605–0.00630 | 0.00219–0.00228 | 0.00148 | 0.00137 | 0.00440–0.00450 | 0.00996–0.0103 | 2.76× | 4.08–4.27× | 4.40–4.60× |
| 类型表达式示例 | 524 | 0.00899–0.00904 | 0.00242–0.00246 | 0.00193–0.00201 | 0.00186 | 0.00657–0.00658 | 0.0156–0.0163 | 3.65–3.73× | 4.48–4.68× | 4.84–4.85× |
| Vue `errors.ts` | 8,428 | 0.0312–0.0340 | 0.00957–0.0101 | 0.00957–0.0101 | 0.00919–0.0126 | 0.0428–0.0429 | 0.0685–0.0705 | 3.26–3.38× | 3.26–3.38× | 3.38–3.40× |
| 合成泛型 64 组 | 40,502 | 0.667–0.683 | 0.239–0.241 | 0.163–0.169 | 0.160–0.163 | 0.674–0.688 | 1.58–1.63 | 2.77–2.86× | 4.04–4.10× | 4.18× |
| 真实 TS 声明语料 | 45,048 | 0.268–0.284 | 0.0955–0.108 | 0.129–0.136 | 0.0860–0.0863 | 0.319–0.326 | 0.646–0.695 | 2.63–2.80× | 2.63–2.80× | 3.11–3.29× |
| 合成泛型 256 组 | 162,194 | 2.82–2.88 | 0.999–1.05 | 1.06–1.07 | 0.647–0.694 | 2.79–2.89 | 6.18–6.35 | 2.68–2.88× | 2.68–2.88× | 4.06–4.45× |
| Unicode 字符串 | 188,000 | 1.78–1.81 | 0.495–0.507 | 1.11–1.16 | 0.555–0.603 | 1.95–2.02 | 3.62–4.09 | 3.58–3.59× | 3.58–3.59× | 3.58–3.59× |
| Oxc `binder.ts` | 193,077 | 1.34–1.37 | 0.388–0.396 | 0.555–0.571 | 0.401–0.408 | 1.39–1.48 | 2.69–2.77 | 3.38–3.54× | 3.38–3.54× | 3.38–3.54× |
| `lib.es5.d.ts` | 218,947 | 0.684–0.722 | 0.248–0.253 | 0.296 | 0.206–0.210 | 0.762–0.768 | 1.59–1.64 | 2.76–2.85× | 2.76–2.85× | 3.31–3.44× |
| SWC `cal.com.tsx` | 1,056,294 | 11.1–11.2 | 4.12–4.17 | 6.17–6.42 | 4.34–4.39 | 13.0–13.8 | 32.6–32.9 | 2.65–2.71× | 2.65–2.71× | 2.65–2.71× |
| `dom.generated.d.ts` | 1,307,793 | 5.83–6.59 | 3.60–3.99 | 3.51–3.69 | 2.13–2.20 | 7.09–7.49 | 13.8–15.0 | 1.62–1.65× | 1.66–1.79× | 2.74–2.99× |

Yuku 完成全部 11 份语料。moonbit-ts 在 22 组同轮配对中的耗时为 Yuku 的 **1.62–3.73 倍**。计入 Oxc 的 arena 复用后，Yuku 仍在 Unicode 字符串、`binder.ts` 和 `cal.com.tsx` 的两轮中均最快，共领先 6/22 组。其余 16 组由 Oxc 领先。moonbit-ts 对同轮最快模式的耗时为 **2.65–4.85 倍**，在 17/22 组中耗时低于 SWC，在 22/22 组中耗时低于 TS7。

Oxc 的公开基准覆盖 TypeScript 编译器源码、TSX 和多类 AST 节点，复用 arena。SWC 的公开基准分别测 lexer 和 module parser，语料包含 Cal.com TSX。TS7 在计时循环前预载输入，直接调用 `ParseSourceFile`，绑定另有基准。[Oxc 基准](https://github.com/oxc-project/oxc/blob/791327e1dca766ceb57d507183134952296ea9e2/tasks/benchmark/benches/parser.rs) · [SWC 基准](https://github.com/swc-project/swc/blob/2c6c0ed19cccc8163ed82129ed91d14fdabc0171/crates/swc_ecma_parser/benches/parser.rs) · [TS7 基准](https://github.com/microsoft/typescript-go/blob/2bd066d87f5bafd315be9f40889d0a60b9e58e0b/internal/parser/parser_test.go)

## 与 MoonBit 生态解析器对比

mizchi/ts 的解析器服务于 TypeScript 声明到 MoonBit 的桥接生成。出现解析异常或 `grammar_misuses` 时，该轮无耗时。纯 MoonBit 的 Tree-sitter 生成可增量更新的 CST，本表测量完整解析。出现 `ERROR` 或 `MISSING` 节点时，该轮无耗时。[mizchi/ts](https://mooncakes.io/docs/mizchi/ts) · [MoonBit Tree-sitter](https://mooncakes.io/docs/moonbit-community/treesitter) · [TypeScript grammar](https://mooncakes.io/docs/moonbit-community/tree-sitter-typescript)

时间单位为 ms/文件。倍率为对照解析器在同轮的耗时除以 moonbit-ts 的耗时。

| 语料 | mizchi/ts | MoonBit Tree-sitter | mizchi ÷ 本库 | Tree-sitter ÷ 本库 |
| --- | ---: | ---: | ---: | ---: |
| TSX 示例 | 语法限制 | 0.0494–0.0501 | — | 7.83–8.28× |
| 类型表达式示例 | 解析异常 | 0.103–0.105 | — | 11.44–11.66× |
| Vue `errors.ts` | 语法限制 | 0.567–0.585 | — | 17.18–18.16× |
| 合成泛型 64 组 | 解析异常 | 12.1–13.8 | — | 18.20–20.22× |
| 真实 TS 声明语料 | 语法限制 | 错误节点 | — | — |
| 合成泛型 256 组 | 解析异常 | 54.0–54.7 | — | 18.77–19.40× |
| Unicode 字符串 | 语法限制 | 28.9–29.7 | — | 15.95–16.71× |
| Oxc `binder.ts` | 语法限制 | 18.1–18.2 | — | 13.16–13.59× |
| `lib.es5.d.ts` | 语法限制 | 11.7 | — | 16.20–17.09× |
| SWC `cal.com.tsx` | 解析异常 | 错误节点 | — | — |
| `dom.generated.d.ts` | 18.8–19.0 | 104–105 | 2.85–3.25× | 15.83–17.94× |

MoonBit Tree-sitter 完成 9/11 份，成功配对的耗时为 moonbit-ts 的 **7.83–20.22 倍**。mizchi/ts 完成 1/11 份。

源码仓库的 `bench/compare/README.md` 记录构建命令、语料版本和校验值，`bench/results/typescript-parse-wsl2.json` 保留两轮的 12,160 个原始样本与失败输出。

### sennenki/tsparser

在相同 WSL2 环境与工具链下，使用 `sennenki/tsparser@0.1.2` 的 Mooncakes 源码包，更新 manifest 和旧版 MoonBit 循环、trait 调用语法。驱动用预解码的字符串创建解析器，计时包含词法分析、AST 构建及顶层语句计数。每轮对两库核对原始输入指纹和顶层语句数。[sennenki/tsparser](https://mooncakes.io/docs/sennenki/tsparser)

原有 11 份语料中，moonbit-ts 解析全部文件，sennenki 完成 **1 份**。该版本支持 `.ts` 和 `.d.ts`，两份 TSX 未进入解析。其余八份返回语法诊断，包括两个合成泛型文件、Vue 源码、TypeScript 的 `binder.ts` 和两份标准库声明。两份标准库声明均在第一个无显式 `declare` 的接口处报错。

下表列出两库均完成的 Unicode 语料和三份补充语料。耗时为两轮中位数的范围，倍率按同轮计算。

| 语料 | 字节 | moonbit-ts（ms/文件） | sennenki（ms/文件） | sennenki ÷ 本库 |
| --- | ---: | ---: | ---: | ---: |
| 类型声明示例 | 237 | 0.00343–0.00403 | 0.00865–0.00883 | 2.15–2.57× |
| Ambient 与重载示例 | 248 | 0.00431–0.00458 | 0.00889–0.00922 | 2.01–2.06× |
| Unicode 字符串 | 188,000 | 1.76–1.85 | 244–247 | 134–139× |
| ASCII 字符串 | 188,000 | 1.65–1.72 | 291–300 | 174–176× |

两份 188 KB 合成语料均包含 4,000 条同形导出变量声明，字符串字面量分别使用 Unicode 和 ASCII。原始样本与诊断在源码仓库的 `bench/results/sennenki-parse-wsl2.json` 和 `bench/results/sennenki-supplemental-wsl2.json`。

## 类型擦除对比：unmbt/ts-strip

前面的表比较 AST 解析，本节比较类型擦除本身。对照库为 `unmbt/ts-strip` 0.1.0（GitHub 提交 `8853c96f3e05eba474060d1e1265f9ecd9da50c3`，Apache-2.0）。该版本未上架 Mooncakes，基准从 GitHub 源码归档解包并核对归档 SHA-256（`48d50446ff112b6c035e8d01fe74f8116f97cc066ee648246626f4ec9c9f664d`），上游库源码不做修改，仅在独立目录加入基准入口。[unmbt/ts-strip](https://github.com/unmbt/ts-strip) · [提交 8853c96](https://github.com/unmbt/ts-strip/tree/8853c96f3e05eba474060d1e1265f9ecd9da50c3)

两个库都把可擦除 TypeScript 语法覆盖为空格并保留行列，都拒绝需要运行时生成代码的语法（如 `enum`、参数属性、`import =`），但入口与验证策略不同：

- 本库使用 `strip_types`（默认 `declaration_file=false`，`.ts` 为 `TypeScript`，`.tsx` 为 `Tsx`）。输入解析时保留 token 流用于精确范围规划，随后遮盖类型区间，并**再次解析擦除结果、比较两边的运行时 AST**；只有校验一致才返回 `output`，否则进入消歧修补或返回诊断。普通纯 JS 输入在无可擦除范围时直接复用输入字节。
- `unmbt/ts-strip` 使用 `strip_utf8`（`Bytes` 入口，不含字符串编解码往返），单遍扫描解析、收集固定宽度编辑区间后一次性重写输出，不分配 AST、不重解析输出。`strip_utf8` 没有 `source_type` 和 `declaration_file` 参数。

测量环境同本文开头（WSL2 Ubuntu 24.04 x86-64、Moon `0.1.20261130`、GCC 13.3 native release、mimalloc，进程用 `taskset -c 6` 固定在逻辑 CPU 6）。计时从预载字节开始，每个进程预热 20 次。每个文件按“本库后 unmbt”和“unmbt 后本库”顺序各测一轮（共两轮），表中耗时为两轮各自中位数的范围（ms/文件），倍率按同轮计算（`unmbt 耗时 ÷ 本库耗时`，大于 1 表示本库更快）。核心边界只计擦除调用并保活结果到停表后；含消费边界把输出 FNV-1a 指纹计算和结果释放也包入计时（本库对应 `strip-bench` 的 `parse-strip-core` 与 `parse-strip-consume-release`）。除 `dom.generated.d.ts` 用 20 样本外，其余用 80 样本。

### 支持范围（19 份语料）

语料包括上面 11 份解析语料、两份示例（`type-declarations.ts`、`ambient-overloads.ts`）、`ascii.ts`、`unicode-identifiers.ts`（后两个由同一语料生成器写出），以及按 `unmbt/ts-strip` 官方基准 `strip_bench_wbtest` 原样生成的 4 份夹具（`small`、`medium`、`large` 与纯 JS 夹具）。[官方夹具源码](https://github.com/unmbt/ts-strip/blob/8853c96f3e05eba474060d1e1265f9ecd9da50c3/src/strip_bench_wbtest.mbt)

本库完成 **16/19**（拒绝的 3 份都含 `enum`），`unmbt/ts-strip` 完成 **12/19**，且 `unmbt` 完成的 12 份本库全部完成。`lib.es5.d.ts` 与 `dom.generated.d.ts` 为本库请求了 Script 目标，`unmbt` 始终按自己的默认方式处理同一输入。

| 语料 | 字节 | 本库（`strip_types`） | `unmbt/ts-strip`（`strip_utf8`） |
| --- | ---: | --- | --- |
| `type-declarations.ts` | 237 | 完成 | 完成 |
| `ambient-overloads.ts` | 248 | 完成 | 完成 |
| `tsx.tsx` | 317 | 完成 | 不支持 JSX/TSX（在 JSX 标签处报 `<T>` 断言不支持） |
| `type-expressions.ts` | 524 | 完成 | 不支持 `<T>expr` 尖括号断言 |
| `unmbt` 夹具 small | 1,174 | 完成 | 完成 |
| `vue-errors.ts` | 8,428 | `enum` 需运行时生成 | `enum` 不支持 |
| `micro-64.ts` | 40,502 | 完成 | 不支持 `<T>expr` 尖括号断言 |
| `unmbt` 纯 JS 夹具 | 44,000 | 完成 | 完成 |
| `real-ts-declarations.ts` | 45,048 | 完成 | 完成 |
| `unmbt` 夹具 medium | 58,700 | 完成 | 完成 |
| `micro-256.ts` | 162,194 | 完成 | 不支持 `<T>expr` 尖括号断言 |
| ASCII 字符串 | 188,000 | 完成 | 完成 |
| Unicode 标识符 | 188,000 | 完成 | 完成 |
| Unicode 字符串 | 188,000 | 完成 | 完成 |
| `binder.ts` | 193,077 | `enum` 需运行时生成 | `const enum` 不支持 |
| `lib.es5.d.ts`（Script） | 218,947 | 完成 | 完成 |
| `unmbt` 夹具 large | 587,000 | 完成 | 完成 |
| `cal.com.tsx` | 1,056,294 | `enum` 需运行时生成 | 不支持 JSX/TSX（在 JSX 标签处报 `<T>` 断言不支持） |
| `dom.generated.d.ts`（Script） | 1,307,793 | 完成 | 完成 |

两份 `.tsx` 上 `unmbt` 报出的首个错误位于 JSX 开标签（`tsx.tsx` 偏移 69 的 `<UI.Row<T>`、`cal.com.tsx` 偏移 924 的 `<StorybookTrpcProvider>`），因其 TS 词法路径不支持 JSX 而把 `<...` 判成尖括号断言。`type-expressions.ts` 与 `micro-64`/`micro-256` 则是源码里真实的 `<string>` / `<T>` 尖括号断言，本库支持擦除，该版本的 `unmbt` 选择不支持（要求改用 `as`）。

### 双方均完成语料的耗时

下表列出 12 份两库均完成的默认模式语料，按字节数升序排列。

| 语料 | 字节 | 本库核心 (ms) | unmbt 核心 (ms) | 核心倍率 unmbt÷本库 | 本库含消费 (ms) | unmbt 含消费 (ms) | 含消费倍率 unmbt÷本库 | 两库输出关系 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| `type-declarations.ts` | 237 | 0.00735–0.00820 | 0.00161–0.00163 | 0.20–0.22× | 0.00794–0.00801 | 0.00178–0.00183 | 0.22–0.23× | 逐字节相同 |
| `ambient-overloads.ts` | 248 | 0.00994–0.01033 | 0.00195 | 0.19–0.20× | 0.0102–0.0109 | 0.00216 | 0.20–0.21× | 逐字节相同 |
| `unmbt` 夹具 small | 1,174 | 0.0402–0.0440 | 0.0105 | 0.24–0.26× | 0.0396–0.0507 | 0.0115–0.0116 | 0.23–0.29× | 仅 ASI 分号 |
| `unmbt` 纯 JS 夹具 | 44,000 | 1.10–1.11 | 0.342–0.369 | 0.31–0.33× | 1.09–1.17 | 0.409–0.412 | 0.35–0.38× | 逐字节相同 |
| `real-ts-declarations.ts` | 45,048 | 0.456–0.458 | 0.221–0.226 | 0.48–0.49× | 0.497–0.506 | 0.267–0.268 | 0.53–0.54× | 逐字节相同 |
| `unmbt` 夹具 medium | 58,700 | 2.21–2.28 | 0.553–0.565 | 0.25× | 2.26–2.35 | 0.598–0.636 | 0.25–0.28× | 仅 ASI 分号 |
| ASCII 字符串 | 188,000 | 6.29–6.68 | 1.09–1.16 | 0.16–0.19× | 6.48–6.96 | 1.25–1.26 | 0.18–0.20× | 逐字节相同 |
| Unicode 标识符 | 188,000 | 6.69–6.95 | 1.22–1.23 | 0.18× | 7.15–7.16 | 1.42 | 0.20× | 逐字节相同 |
| Unicode 字符串 | 188,000 | 6.77–6.90 | 1.22–1.23 | 0.18× | 6.77–7.12 | 1.24–1.41 | 0.17–0.21× | 逐字节相同 |
| `lib.es5.d.ts`（Script） | 218,947 | 1.14–1.20 | 1.24–1.26 | 1.04–1.09× | 1.39–1.44 | 1.44–1.45 | 1.01–1.04× | 逐字节相同 |
| `unmbt` 夹具 large | 587,000 | 23.3–23.6 | 5.90–6.13 | 0.25–0.26× | 23.4–24.2 | 6.52–6.59 | 0.27–0.28× | 仅 ASI 分号 |
| `dom.generated.d.ts`（Script） | 1,307,793 | 8.79–8.87 | 258.7–259.0 | 29.16–29.47× | 9.99–10.15 | 258.8 | 25.51–25.91× | 逐字节相同 |

要点与解释：

- **输出正确性交叉验证**：12 份共同完成语料中有 **9 份两库输出逐字节完全一致**，包括 `lib.es5.d.ts`、`dom.generated.d.ts`、两份字符串/标识符合成语料和 `real-ts-declarations.ts`。其余 3 份 `unmbt` 官方夹具保持完全相同的字节长度，差异只有 1、99、999 个字节，且全部位于被擦除类型声明末尾的空格/`;` 处：`unmbt` 在这些位置写入一个 `;` 保护语句边界（等宽替换），本库判断后继是声明语句不存在 ASI 歧义故保留空格。把两份输出分别用本库解析器按 JavaScript 解析均 **0 诊断**，AST 节点差恰好等于这些空语句的数量。
- **本库明显更快的大声明场景**：`dom.generated.d.ts` 默认模式下本库核心耗时 8.79–8.87 ms，`unmbt` 为 258.7–259.0 ms（本库快约 **29.2–29.5 倍**）。用 `perf record -e task-clock:u` 对 `unmbt` 在该文件上的基准循环采样时，**97.15% 的样本落在 `compute_line_col` 内**。原因是它用异常做文法投机回溯：例如区分括号类型 `(T)` 与函数类型 `(P) => R` 时先 `try` 调 `skip_type_param_list()`、失败后 `catch` 回退（[type_skip.mbt L921-L929](https://github.com/unmbt/ts-strip/blob/8853c96f3e05eba474060d1e1265f9ecd9da50c3/src/type_skip.mbt#L921-L929)），泛型实参 `<` 判断同样 `catch` 回退（[parser_expr.mbt L640-L645](https://github.com/unmbt/ts-strip/blob/8853c96f3e05eba474060d1e1265f9ecd9da50c3/src/parser_expr.mbt#L640-L645)）；而每次构造 `StripError` 都会调用 `compute_line_col`（[error.mbt L37](https://github.com/unmbt/ts-strip/blob/8853c96f3e05eba474060d1e1265f9ecd9da50c3/src/error.mbt#L37)、[L85](https://github.com/unmbt/ts-strip/blob/8853c96f3e05eba474060d1e1265f9ecd9da50c3/src/error.mbt#L85)、[L102](https://github.com/unmbt/ts-strip/blob/8853c96f3e05eba474060d1e1265f9ecd9da50c3/src/error.mbt#L102)）从字节 0 扫到当前偏移计算 `(line, col)`，在括号类型密集的 1.3 MB 文件上退化为 O(N²)。`lib.es5.d.ts` 上两库接近，本库核心略快（1.04–1.09×），输出同样逐字节一致。
- **本库较慢的场景与原因**：在小型示例、纯 JS 输入、字符串字面量密集语料和 `unmbt` 官方泛型类夹具上，`unmbt` 的单遍 AST-free 重写更快（本库耗时约为其 2–6 倍，`unmbt ÷ 本库` 为 0.16–0.49）。本库默认入口为这份速度差付出了额外的验证成本：完整 TS AST 与 token 表构建、全树擦除规划、第二次完整 JS 解析以及两棵树的运行时 AST 对比，用以保证“发布结果必与输入运行时结构一致”。此外 `unmbt` 覆盖面更广（支持 `js`/`wasm`/`native` 多后端，但不支持 TSX 输出、`<T>expr` 和 Script/CommonJS 目标配置），本库为 native 专用但支持 TSX 保留 JSX、`Script`/`Module`/`CommonJs` 目标与 `declaration_file` 模式。

### 声明文件整文件遮盖模式补充

本库 CLI 对 `.d.ts` 默认使用 `declaration_file=true`（在语法与声明项校验后把整文件遮盖为空格并保留字节宽度与换行），`unmbt` 没有对应参数。对 `dom.generated.d.ts` 以 20 样本测得该模式（`script` 目标）下本库核心 **6.22–7.23 ms**、`unmbt` **256.1–261.4 ms**（`unmbt ÷ 本库` **35.41–42.03×**）；含消费本库 **7.62–8.38 ms**、`unmbt` **260.8–267.7 ms**（**31.96–34.22×**）。该模式输出整文件空白而 `unmbt` 保留非声明布局，所以两者 `same_output=false` 属于模式语义差异；纯同口径比较见上表 `decl=false` 行。

复验命令、驱动源码和语料生成器见源码仓库 `bench/compare/README.md` 与 `tools/compare_ts_strip.mbtx`、`tools/generate_ts_strip_fixture.mbtx`。全部原始样本、两轮顺序、错误文本及 `same_output` 标记保存在 `bench/results/ts-strip-parse-wsl2.json`（常规语料，80 样本）和 `bench/results/ts-strip-dom-wsl2.json`（`dom` 两种模式，20 样本）。

## 扫描实现

词法器直接扫描 UTF-8 字节视图。默认扫描路径包含 SWAR 快路径，显式 SIMD 路径使用 MoonBit 官方 `core/simd`。独立 UTF-8 验证通过 64 位 SWAR 定位首个非 ASCII 字节，声明文件遮盖在 x86 上使用 SSE2，并提供可移植路径。

原生热点、内存回收测量及工具链复现见 [Native 性能与内存管理](NATIVE_PERFORMANCE.md)。
