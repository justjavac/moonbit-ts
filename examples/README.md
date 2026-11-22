# Native examples

源码位于 src/examples，保持项目 source = src 约定。

运行源码视图示例：

```powershell
moon run --release --target native src/examples/source
```

该示例使用根包公开的 FileId、SourceText 和 Span，从大缓冲区借用子视图并打印 answer。

运行 AST 构造、校验与原文读取示例：

```powershell
moon run --release --target native src/examples/ast
```

实际输出 {"nodes":7,"root_kind_id":1,"binding":"answer"}；该示例构造初版 AST。

运行实际 JS 解析和打印示例：

```powershell
moon run --release --target native src/examples/parse
```

此示例通过公开 parse / print API 输出带注释和正确运算分组的 const 声明。原型支持集见 src/parser/README.mbt.md。

