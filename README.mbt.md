# justjavac/ts

单文件 TypeScript 类型擦除的 MoonBit native 库。`strip_types` 擦除类型标注、泛型、断言、声明和显式类型导入导出。TSX 擦除后保留 JSX。另提供解析、AST、结构化诊断和打印。[语法支持与限制](docs/COMPATIBILITY.md)

在 `moon.pkg` 导入 `"justjavac/ts"`，使用 `--target native` 构建。源码包附带可运行示例 `moon run --release --target native src/examples/strip`。

[CLI 与 API 用法](README.md) · [性能对比](docs/PERFORMANCE.md) · [版本记录](CHANGELOG.md)
