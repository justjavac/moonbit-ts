# Native 示例

在模块根目录运行这些 MoonBit 示例。

| 示例 | 演示内容 |
| --- | --- |
| `moon run --release --target native src/examples/strip` | 调用 `strip_types`，输出 `const answer         = 42;` |
| `moon run --release --target native src/examples/source` | 从 UTF-8 缓冲区借用子视图 |
| `moon run --release --target native src/examples/ast` | 构造、校验 AST 并读取原文 |
| `moon run --release --target native src/examples/parse` | 解析和打印 JavaScript 声明 |
| `moon run --release --target native src/examples/limits` | 验证解析与正则共享的暂存预算 |

CLI 可直接读取 [TypeScript 函数](typed-functions.ts) 和 [TSX](tsx.tsx)。以下两个命令分别把输出写到标准输出和文件。

```sh
moon run --release --target native src/cmd/main -- strip examples/typed-functions.ts
moon run --release --target native src/cmd/main -- strip examples/tsx.tsx -o example.jsx
```

