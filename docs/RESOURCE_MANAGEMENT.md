# 显式资源管理语法

默认配置关闭 `using` 和 `await using` 声明扩展。通过 `resource_management=Tc39V1` 或 CLI 的 `--resource-management tc39-v1` 启用。

启用后，解析器接受符合上下文的资源声明和循环绑定。普通声明要求初始化表达式。`await using` 需要允许 await 的上下文。打印保持资源声明形式，TypeScript 擦除保留其运行时语义。

[源码目标](SOURCE_GOALS.md) · [草案许可](../third_party/resource_management/LICENSE)
