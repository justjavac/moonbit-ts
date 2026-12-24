# TypeScript 类型标注

传入 `lang=TypeScript` 可在三种源码目标中解析变量类型标注。`var`、`let`、`const` 声明支持关键字、限定名、嵌套类型实参、数组、联合、交叉、字面量和显式括号。普通绑定、解构、模块导出及循环头共享标注入口。JavaScript 语句和表达式继续使用原有语法及节点。

```typescript
export const { name }: model.Profile = record;
let count: number = 0;
let fallback: model.default;
let pending: Queue<model.Profile | null> = input;
```

关键字类型包括 `any`、`unknown`、`never`、`void`、`undefined`、`null`、`boolean`、`number`、`bigint`、`string`、`symbol`、`object` 和 `this`。在 `number.Domain` 等限定名中，`number` 进入名称语法。关键字节点保留原文区间，限定名的首段采用 `Reference` 角色，右段采用 `Name` 角色，名称转义保留在原文。

## AST 与数据布局

AST schema v34 使用 16 B 热记录、8 B 字节区间和共享子列表。JavaScript 节点 ID 1～81 继续使用原分配。下表列出 ID 82～135，JSX 节点见 [JSX 与 TSX](JSX.md)。

| ID | 节点 | 热字段及子序 |
| --- | --- | --- |
| 82 | `TypedVariableDeclarator` | 绑定、类型、可选 initializer，每个字段一个字 |
| 83 | `KeywordType` | 稳定的关键字值 ID |
| 84 | `TypeReference` | 名称节点、共享类型实参范围起点、长度 |
| 85 | `QualifiedTypeName` | 左侧名称、右侧段 |
| 86–88 | `LiteralType`、`ParenthesizedType`、`ArrayType` | 单个子节点 |
| 89–90 | `UnionType`、`IntersectionType` | 共享子列表范围起点、长度 |
| 91 | `TypeOperator` | 操作数、`keyof`、`unique` 或 `readonly` 的稳定 ID |
| 92 | `TypeParameter` | 名字、可选约束、可选默认类型 |
| 93 | `TypedParameter` | 绑定、可选标注、可选默认值 |
| 94–95 | `TupleType`、`TupleElement` | 共享元素列表，或可选标签与元素类型 |
| 96–97 | `TypeLiteral`、`PropertySignature` | 共享成员列表，或成员键、可选标注和初始值 |
| 98–105 | 方法、函数、构造、调用、索引及 get/set 签名 | 可选成员键、四字 extras 范围记录、可选返回类型 |
| 106–107 | `TypeQuery`、`TypePredicate` | 值名称及实参，或谓词目标及可选类型 |
| 108–109 | `AsExpression`、`SatisfiesExpression` | 值表达式、类型 |
| 110 | `TypeAssertionExpression` | `data` 投影为值、类型。子节点按源码先类型后值遍历。 |
| 111 | `NonNullExpression` | 值表达式 |
| 112 | `InstantiationExpression` | 值表达式、共享类型实参范围 |
| 113 | `IndexedAccessType` | 基类型、索引类型 |
| 114 | `ConditionalType` | 四字 extras 记录，按检查类型、约束、真分支、假分支顺序存放 |
| 115 | `InferType` | `TypeParameter`，可携带约束 |
| 116 | `MappedType` | 键参数、冷记录的名称类型/值类型/成员范围，以及两个修饰符 |
| 117 | `TemplateLiteralType` | 与运行时模板相同的区间布局，子节点在原段与类型插值间交替 |
| 118 | `ImportType` | 类型参数、可选限定名，以及记录泛型实参和属性范围的冷记录 |
| 119 | `ImportTypeAttribute` | 标识符或字符串键，以及作为语法保留的值表达式 |
| 120 | `TypeAliasDeclaration` | 名称、类型参数范围、等号右侧类型 |
| 121 | `InterfaceDeclaration` | 名称、类型参数和 `extends` 列表、带大括号的成员列表 |
| 122 | `FunctionSignature` | 与函数共用八字记录，存储可选名称、类型参数、形参和可选返回类型 |
| 123 | `AmbientDeclaration` | `declare` 前缀包围的一个声明节点 |
| 124–125 | `TypedClassDeclaration`、`TypedClassExpression` | 可选名称、类型参数、运行时继承表达式、`implements` 列表和类体 |
| 126 | `TypedPropertyDefinition` | 字段名、可选标注和初始值，修饰符及 key 形式在 flags |
| 127 | `TypedMethodDefinition` | 键、真实方法或无体签名、方法种类和修饰符 |
| 128 | `ParameterProperty` | 构造器参数和显式修饰符 |
| 129 | `EnumDeclaration` | 绑定名称与成员列表，`CONST_ENUM` 表示显式 `const` |
| 130 | `EnumMember` | 名称或计算键及可选初始值，`COMPUTED_ENUM_MEMBER` 表示方括号 |
| 131 | `NamespaceDeclaration` | 名称、下一段或可选主体、`NamespaceForm` |
| 132 | `NamespaceBody` | 保留主体语句与局部导出的源顺序 |
| 133 | `ImportEqualsDeclaration` | 绑定名与限定名称或外部引用，可带 `TYPE_ONLY_MODULE` |
| 134 | `ExternalModuleReference` | `require(…)` 的原始字符串参数 |
| 135 | `ExportEqualsDeclaration` | 等号后的表达式 |

`Tree::data` 返回带标注声明的三个字段，`Tree::child_at` 按源码顺序遍历。缺失标注或缺失名称段保留可验证的恢复节点和结构化诊断，外层声明继续处理 initializer、分隔符或下一条语句。字节区间使用 UTF-8 半开偏移。

`TYPE_ARGUMENTS_PRESENT` 区分显式空列表和省略实参列表。嵌套的 `>` 各有一个 1 B token。数组后缀紧于前缀运算符，交叉类型紧于联合类型。显式类型括号始终保留。

函数声明、函数表达式、普通箭头和 async 泛型箭头支持类型参数、参数标注和返回类型。函数沿用原有的类型参数列表与返回类型槽，类型参数先于普通参数遍历。普通参数保留可选和 rest 标志。[函数示例](../examples/typed-functions.ts)

类型标注可包含标签、可选项和 rest 元组，带属性、方法和索引签名的对象类型，以及函数与构造类型。`typeof` 读取限定值名及可选类型实参。函数签名保留显式 `this`、类型谓词及 `asserts`。[结构类型示例](../examples/structural-types.ts)

## 类型别名与接口

处于语句列表时，后跟同行名称的 `type` 和 `interface` 引入纯类型声明。名称节点使用 `Binding` 角色，两种声明均复用类型参数语法。接口的 `extends` 支持一个或多个限定类型引用，属性、方法和索引签名复用对象类型成员。Module 支持 `export type Name = …`、`export interface` 和 `export default interface`。

擦除覆盖整条声明及其显式导出前缀，保留换行和相邻运行时代码。声明移除会触及 ASI 或字符串指令时，擦除器在所在的运行时边界补入必要标点。[示例](../examples/type-declarations.ts)

## 显式类型导入导出

整条静态导入、命名导出、星号导出和单个命名 specifier 使用 `TYPE_ONLY_MODULE` 保留各自的显式 `type` 修饰符。普通 `import type from "pkg"` 的 `type` 是默认导入名称，`{ type as name }` 中的 `type` 是普通名称。

整条 type-only 语句擦除后移除模块请求。混合列表只擦除有标记的 specifier 及必要的逗号，保留值项、模块源字符串、导入属性和原换行。混合列表全部擦除时保留空大括号，模块仍会加载。源码仓库的 `test/fixtures/typescript/runtime-modules` 包含独立运行对照。

Module 与 CommonJS 顶层支持解析并打印 `import =` 和 `export =`。命名空间直接子项可包含限定名称的导入别名，ambient 外部模块可包含外部引用和导出赋值。普通实现文件中，擦除在赋值的 `=` 处返回结构化诊断。声明文件及 ambient 外部模块中的同类声明随外层声明擦除。

## Ambient 声明、声明文件与重载

枚举保留成员名称、计算键和初始值。命名空间保留点分名称各段、前缀和主体，涵盖 `namespace A.B`、`module A`、`declare module "pkg"` 和 `declare global`。名称和成员区间使用原文件 UTF-8 字节偏移。

擦除器整段移除 ambient 枚举和命名空间，也移除仅由显式类型声明、ambient 声明或纯类型子命名空间组成的普通命名空间。普通 `enum`、`const enum` 和包含运行时成员的命名空间产生 `UnsupportedSyntax`，区间为 `enum`、`const enum`、`namespace` 或 `module` 前缀。[示例](../examples/ambient-namespaces.ts)

`declare` 和后继声明在同一行时识别为声明前缀。函数签名与实现体分别使用 `FunctionSignature` 和 `FunctionDeclaration`。普通 TypeScript 文件的重载签名须连续出现，后接同名且导出形式匹配的实现。擦除移除签名并保留实现。

内存入口 `parse` 和 `strip_types` 接受 `declaration_file=true`，调用方另外指定 `source_type`。`Program` 保留声明文件标记，打印器据此保留 ambient 声明写法。声明文件擦除保留字节宽度、BOM、hashbang 和原始行终止符。[原生示例](../examples/ambient-overloads.ts)

## 索引访问、条件类型与 infer

`T[K]` 与 `T[]` 共用后缀优先级，可以在同一行连写。遇到换行后的 `[` 时，类型解析在此停止。条件类型在联合类型之后读取并右结合。直接的 `extends` 约束禁用本层条件，括号、索引和类型实参内仍可出现条件类型。

`infer U extends V` 使用现有类型参数节点。在 `infer U extends V ? X : Y` 的位置，解析器检查 `?` 后回滚推测，让 `extends` 归属外层条件。`T extends infer U extends V ? X : Y` 的第二个 `extends` 归属 `infer`。这两个位置均可从 AST 区分。[示例](../examples/complex-types.ts)

## 映射类型

`{ [K in Keys as Name<K>]?: Value<K> }` 保留键绑定和 `in` 约束、可选的重命名、值类型及后续类型成员。`MappedModifier` 区分省略、裸 `readonly` 或 `?`、显式 `+` 和显式 `-`，两种修饰符独立。`Tree::child_at` 先返回键参数，再依次返回存在的名称类型、值类型和成员。解析器按括号内的 `in` 区分映射键和普通索引签名。擦除范围覆盖整个类型，保留赋值、调用实参及其他运行时代码。[示例](../examples/mapped-types.ts)

## 模板字面量类型和 import 类型

模板字面量类型保留每段 raw UTF-8 内容和转义，`${…}` 读取类型，可以嵌套模板、条件和映射。无插值形式使用同一节点，包含一个原段和一个空插值列表。运行时模板的 AST 和 Lexical Goal 延续原规则。

`import('pkg').Name<T>` 和 `typeof import('pkg', { with: { 'resolution-mode': 'import' } }).Name` 保留参数类型、属性条目、限定名和实参。`TYPEOF_IMPORT_TYPE` 记录值查询形式。属性保存 `with` 或 `assert` 的显式写法，属性值按表达式语法读取。类型擦除覆盖整个类型导入，因此擦除结果不包含这些模块请求或属性值表达式。[示例](../examples/template-import-types.ts)

## 表达式断言与泛型

`as` 和 `satisfies` 使用关系运算符的优先级。尖括号断言参与一元语法，后缀 `!` 参与 member/call 语法并保留连续可选链。括号内的断言可以保留其合法赋值目标。换行、复合尖括号以及关系和移位运算的解释由 parser 结合后继 token 判定。

调用、可选调用、构造与标签模板沿用各自的节点 kind。`Tree::expression_type_arguments` 在这些节点和独立实例化上读取显式类型列表，显式空列表返回 `Some`。子节点按被调用表达式、类型实参、值实参或模板遍历。带类型的调用、构造和标签模板使用三字冷记录，普通调用继续使用热槽。[表达式示例](../examples/type-expressions.ts)

```powershell
moon run --jobs 1 --release --target native src/cmd/main -- parse examples/type-annotations.ts --summary
moon run --jobs 1 --release --target native src/cmd/main -- print examples/type-annotations.ts
```

`print` 保留 TypeScript 语法并恢复影响解析的分组和 token 间隔。

## 内存擦除

`strip_types(source, lang=TypeScript)` 返回独立可持有的 JavaScript 字节视图，输出沿用原 `source_type`。无编辑时复用输入。普通类型范围以等宽空格覆盖，保留所有原换行和区间外注释。若 JavaScript 重解析改变运行时结构，至多尝试一次针对分组、ASI 或箭头标点的修补。重解析按 AST 字段与子节点核对，包括运算符、字面量原文、指令标识和可选链范围。错误诊断指向原 TypeScript 源码，失败时无输出。

`catch (error: unknown)` 和带标注的解构捕获绑定按同一规则擦除。解析树在 `CatchClause` 的绑定位置使用 `TypedParameter` 表示标注，擦除保留原来的绑定形状。`max_output` 在分配输出缓冲区前检查原始宽度和必要的标点修补。超限时返回 `OutputBudgetExceeded`（MBTS2004），位置仍相对输入。[字节与位置测试](../src/strip_golden_test.mbt) · [预算测试](../src/strip_robustness_test.mbt)

当前语法和擦除支持范围见[兼容性矩阵](COMPATIBILITY.md)。其中包含类型声明、类类型成员、type-only 模块与 TSX。
