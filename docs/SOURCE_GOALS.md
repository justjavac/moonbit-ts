# 源码目标

`Lang` 选择 JavaScript、TypeScript、JSX 或 TSX 语法。`SourceType` 决定源码何时采用严格模式，以及顶层 `await`、`return` 和 `new.target` 的合法性。内存入口 `parse` 和 `strip_types` 默认使用 `Module`，也接受显式的 `Script` 或 `CommonJs`。

| 源码目标 | 顶层语义 |
| --- | --- |
| `Module` | 严格模式，允许静态模块声明和顶层 `await` |
| `Script` | 由指令序言决定是否启用严格模式。顶层 `return` 与 `new.target` 非法 |
| `CommonJs` | 按 CommonJS 包装函数解析，允许顶层 `return` 与 `new.target`。顶层 `await` 按 Script 处理 |

函数、箭头、类字段、方法和静态块使用各自的语法上下文。CommonJS 源码目标可以由原生解析器独立处理。

## CLI 推断

文件扩展名决定默认语言。`.mjs` 和 `.mts` 使用 `Module`，`.cjs` 和 `.cts` 使用 `CommonJs`，普通 `.js`、`.ts`、`.jsx` 和 `.tsx` 默认使用 `Module`。`--lang js|ts|jsx|tsx` 和 `--source-type module|script|commonjs` 分别覆盖语言与源码目标。

声明文件模式独立于源码目标。CLI 从 `.d.ts`、`.d.mts` 和 `.d.cts` 推断声明文件模式。全局声明文件可显式使用 `--source-type script`。内存入口用 `declaration_file=true` 指定声明文件模式，并单独传入所需的 `source_type`。

## AST 与诊断

`Program`、`Tree` 和 `ParseResult` 保留请求的语言与源码目标。语法错误和预算停止仍返回拥有原始源码的解析结果。用已有树构造 `ParseResult` 时，显式传入的语言或源码目标与树不一致会返回 `AstError`。[解析 API](../src/parser/README.mbt.md)
