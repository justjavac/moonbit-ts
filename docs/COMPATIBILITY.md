# TypeScript 语法与擦除边界

`justjavac/ts` 解析单个 UTF-8 文件，并按语法擦除 TypeScript 表示。它不执行类型检查、跨文件绑定、模块解析或代码降级。JavaScript 语法以 ECMA-262 2025 为目标，扩展语法走显式配置。[JavaScript 语法矩阵](JS_CAPABILITIES.md)

| 范围 | 解析与打印 | 类型擦除 |
| --- | --- | --- |
| 变量、函数、箭头与类 | 类型标注、泛型、可选与 definite 标记、类的抽象及声明成员、重载 | 擦除标注、类型修饰符和签名，保留运行时声明 |
| 类型语法 | 联合、交叉、对象、元组、函数类型、索引访问、条件、infer、映射、模板字面量与 import 类型 | 随所属类型范围移除 |
| 类型声明与表达式 | type、interface、as、satisfies、非空、泛型实例化、非 TSX 的尖括号断言 | 移除类型节点并检查 ASI、分组和指令边界 |
| 模块 | 静态 import/export、显式 type-only 形式、混合 specifier、TypeScript 模块赋值 | 擦除显式类型项，保留普通导入和仍有执行意义的模块请求 |
| Ambient 与声明文件 | declare、全局及外部模块、声明文件目标 | 移除 ambient 声明与纯类型命名空间，声明文件输出保留 BOM、hashbang 和行终止符 |
| JSX 与 TSX | 元素、fragment、属性、文本及嵌入表达式，TSX 支持类型实参 | 擦除 TypeScript 部分，JSX 留给调用方后续处理 |
| 对象字面量方法 | JavaScript 方法与访问器可解析。对象方法和 setter 的 TypeScript 参数及返回值标注仍有缺口 | 已知不支持的组合返回语法诊断 |
| 需要运行时代码的 TypeScript | enum、const enum、运行时 namespace、构造器参数属性、import = 和 export = 有语法表示 | 普通实现文件遇到这些语法时返回诊断。ambient 区域按声明处理 |
| Decorator 与 auto-accessor | 当前存在未实现的语法 | 返回语法诊断 |

常规类型擦除成功后，运行时 AST 对照使 token 粘连、ASI 和分组变化能够被诊断。输入非法、超出预算或无法安全生成结果时，`output` 为 `None`，诊断区间使用原始输入字节坐标。[TypeScript AST 与示例](TYPESCRIPT_ANNOTATIONS.md) · [JSX 与 TSX](JSX.md) · [预算](JS_BUDGETS.md)

通过的回归测试只能说明所用语料的预期得到满足。支持率应同时注明语料、分母、源码目标、参考工具，以及测试的是接受结果、AST 还是擦除后的运行行为。全量 TypeScript 语法没有经过穷举验证。

## 外部语法抽样

从 TypeScript 5.9.3 的 conformance 目录中筛出 4,524 份单文件 `.ts` 和 `.tsx`，排除 1,367 份含 `@filename:` 的虚拟多文件用例。按路径排序均匀抽取 256 份，比较 moonbit-ts 与 TypeScript 7.0.2 Go parser 的接受结果，请求 Module 目标。Windows x64 与 WSL2 解包复验的逐文件判定一致。TS7 直接调用 `ParseSourceFile`，语料里的编译选项和诊断基线由 TypeScript 官方测试框架独立解释。

| TS7 解析结果 | moonbit-ts 接受 | moonbit-ts 拒绝 |
| --- | ---: | ---: |
| 238 份无解析诊断 | 193（81.1%） | 45 |
| 18 份有解析诊断 | 0 | 18 |

总体接受判定一致 211/256（82.4%）。差异包括尚未实现的装饰器和对象字面量方法类型标注、默认关闭的 `using`，以及重复绑定和严格模式等局部规则。TS7 的纯解析入口把一些局部诊断留给后续阶段，因此 45 份差异中同时包含语法缺口和诊断阶段差异。逐文件判定和诊断保存在源码仓库的 `bench/results/typescript-5.9.3-conformance.json`。[TypeScript 5.9.3 语料](https://github.com/microsoft/TypeScript/tree/v5.9.3/tests/cases/conformance)

在源码仓库内复验时，使用上游 `v5.9.3` 源码归档，SHA-256 为 `d371a2430d6305290d1bddaf195fdd629d1a8708cda08f4a72fc923b65d36c4a`。TS7 驱动的构建方式见源码仓库的 `bench/compare/README.md`。

```sh
moon run --target native tools/check_ts_parse_corpus.mbtx -- <cli> <compare-ts7> <typescript-5.9.3>/tests/cases/conformance <report.json> 256
```

## 回归验证

回归用例覆盖类型擦除、JavaScript 运行对照、CLI 进程及声明文件。声明文件测试检查导出签名在 `.d.ts` 中可解析和打印，在普通 `.ts` 中仍要求实现。[构建与验证](../README.md#验证与构建环境)
