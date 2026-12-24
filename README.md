# justjavac/ts

![Windows x64 手写核心行覆盖率](docs/windows-coverage.svg)

用 MoonBit 编写的单文件 TypeScript 类型擦除库与 CLI。输入是 UTF-8，输出保留运行时代码、原始换行和擦除范围以外的注释。TSX 擦除后保留 JSX。模块也提供原生解析、AST 和打印接口。[语法支持与限制](docs/COMPATIBILITY.md) · [性能对比](docs/PERFORMANCE.md)

## 在 MoonBit 中使用

发布后，在使用方模块目录运行 `moon add justjavac/ts@0.1.0`，然后在 `moon.pkg` 引入 `"justjavac/ts"`。构建时选择 `--target native`。

```moonbit
let source = @ts.SourceText(
  b"const answer: number = 42;",
  file_id=@ts.FileId::from_index(0).unwrap(),
)
let result = @ts.strip_types(source, lang=@ts.Lang::TypeScript)
match result.output {
  Some(bytes) => assert_eq(bytes, b"const answer         = 42;")
  None => fail("Type erasure failed: \{Repr(result.diagnostics())}")
}
```

`strip_types` 返回可持有的 `BytesView?` 和原输入坐标的结构化诊断。普通类型范围以空格覆盖，保留原始字节宽度。跨越 ASI、指令序言等边界时，擦除器可以插入消歧标点，并重解析校验保留的运行时结构。`max_output` 限制最终输出字节数，与解析的节点、工作量和深度预算独立。

使用 `parse(source, lang=…)` 读取 AST 或诊断。`print(tree)` 生成 AST 对应语言的源码，适用于格式化有效的树。需要保留源码布局时使用 `strip_types`。AST 范围相对 `SourceText` 的输入视图，使用半开 UTF-8 字节偏移。[解析 API](src/parser/README.mbt.md) · [AST API](src/ast/README.mbt.md) · [类型擦除细节](docs/TYPESCRIPT_ANNOTATIONS.md)

## 构建和运行 CLI

```sh
moon build --release --target native --deny-warn src/cmd/main
moon run --release --target native src/cmd/main -- strip examples/typed-functions.ts
moon run --release --target native src/cmd/main -- strip examples/tsx.tsx -o example.jsx
moon run --release --target native src/cmd/main -- parse examples/tsx.tsx --summary
```

也可直接使用构建命令报告路径中的可执行文件。`strip` 默认写 stdout，`-o` 将成功结果写入文件。退出码 0 表示成功，1 表示解析或擦除失败，2 表示用法或 I/O 错误。

CLI 通过文件扩展名选择语言和声明文件模式。`--lang js|ts|jsx|tsx` 可指定语言。`--source-type module|script|commonjs` 可指定源码目标，普通 `.ts` 默认 Module，`.cts` 默认 CommonJS。全局声明文件可以显式使用 `--source-type script`。内存入口为声明文件设置 `declaration_file=true`，并指定对应的 `source_type`。[源码目标](docs/SOURCE_GOALS.md) · [JSX 与 TSX](docs/JSX.md)

## 验证与构建环境

```sh
moon check --target native --deny-warn
moon test --release --target native --deny-warn
```

项目使用 MoonBit 标准库及官方 `moonbitlang/async`。词法器需要提供 `moonbitlang/core/simd` 的 MoonBit 工具链。发布验证所用的具体版本和平台见 [CHANGELOG](CHANGELOG.md)。

发布包包含库、CLI、示例、语法文档、源码测试所需数据及许可文件。原始测量样本和对照驱动可在源码仓库的 `bench` 目录查阅。解包后可运行 `moon run --release --target native src/examples/strip` 验证内存擦除入口。[更多示例](examples/README.md)

采用 MIT 许可。生成表保留 [Unicode License V3](third_party/unicode/17.0.0/LICENSE.txt) 与 [XHTML entity MIT notice](third_party/jsx_entities/LICENSE)。资源管理草案使用其 [BSD-3-Clause notice](third_party/resource_management/LICENSE)。
