# JavaScript 正则表达式

解析正则字面量时，词法器区分除法与正则、识别字面量边界及 flags。解析器将 pattern 交给原生正则语法验证器。

也可以独立调用 `validate_regexp`。用原始 `SourceText`、pattern 的半开 UTF-8 字节范围及 flags 构造 `RegExpInput`，范围省略两侧斜线和 flags。验证器支持 legacy、`u` 与 `v` 模式，并分别限制工作量、深度及捕获数量。

返回值区分有效、语法错误和资源限制，并报告原始输入位置。API 用于语法验证。[解析预算](JS_BUDGETS.md)
