# JSX 与 TSX

用 `parse(source, lang=Jsx)` 解析 JavaScript 中的 JSX。Module、Script 和 CommonJS 的既有 JavaScript 规则继续适用。标签允许简单、点分和命名空间名称，支持片段、自闭合标签、布尔属性、原文带引号属性、表达式属性和展开属性。子项可以是标签、原文文本、带花括号的表达式或注释槽。

AST 保留开标签、按源码排列的属性和子项，以及闭标签。开标签的 `JSX_SELF_CLOSING` 标记表示自闭合。片段的开闭标签名称均为空。点分或命名空间名称使用 `JsxQualifiedName`，叶子名称保留原始 UTF-8 字节区间和 `Name` 角色。

`JsxText` 与 `JsxString` 的 `Tree::raw_text` 返回原文，包括空白、换行、引号和实体写法。需要实体值时可以用词法 API 的 JSX 解码接口。花括号内部使用普通 JavaScript 表达式语法，保留注释和 JavaScript 的正则、模板及运算符边界。

`print(tree, comments=parsed.comments())` 使用 AST 输出 JSX，保留原始文本内容及带引号属性的字节。嵌入表达式沿用 JavaScript 打印器，普通和紧凑模式可重新解析。关闭标签不匹配时，解析可把完整的关闭标签交还给外层元素；缺失花括号的恢复保留相邻关闭标签及后续 JavaScript 语句。[示例](../examples/jsx.jsx) · [解析器](../src/parser/jsx.mbt) · [打印器](../src/codegen/jsx.mbt) · [AST](../src/ast/jsx.mbt)

`parse(source, lang=Tsx)` 支持 JSX 内外的 TypeScript 语法。使用 `<T,>(x: T) => x`、带约束或默认值的泛型箭头来区分标签开头。表达式断言使用 `as` 或 `satisfies`。AST v34 的 `Tree::jsx_type_arguments` 读取开标签显式实参，子节点按名称、类型实参、属性的源码顺序遍历。

`strip_types(source, lang=Tsx)` 返回 `lang=Jsx` 的可重新解析源码。它擦除标签实参与表达式槽中的类型语法，保留原始 JSX 文本、属性引号、实体、换行和运行时表达式。语法或擦除失败时，通过原始字节位置返回诊断。[TSX 示例](../examples/tsx.tsx) · [擦除入口](../src/strip.mbt)
