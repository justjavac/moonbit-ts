# Native AST

本包提供81种节点、50个操作符位置、typed builder、字段访问和结构校验。Schema v19在静态import73～77后追加ExportNamedDeclaration78、ExportDefaultDeclaration79、ExportAllDeclaration80、ExportSpecifier81，已有IDs/flags保持稳定。Lang/SourceType由本公共包拥有，parser/root facade重导出同一类型；Program使用第三hot word保留目标，body仍为共享range。Class/member/static/function的直接ID与共享记录布局保持原合同；[P2-05.02](../../docs/evidence/P2-05.02.md)的三C单元确认Hot16/Span8/Range8/NodeData48，v19的实际C/时间/内存验收由[P2-05.03](../../docs/evidence/P2-05.03.md)记录，不能由设计推导动态零分配。

静态export使用`NodeSlot::Absent/Present(NodeId)`，合法child0与缺失边不同。Named节点共享六word declaration/specifier range/source/attribute range记录；star/namespace共享四word记录；default和specifier使用直接ID。Clause无source时local为Reference，有source时为Name/StringLiteral；exported始终Name/StringLiteral。ImportAttributes区分缺失和显式`with {}`。Coupled字段、角色、范围和postorder由builder/validate检查；上下文、导出引用绑定和模块resolve属于parser/P4/P7。

```mbt check
///|
test "export slots preserve source zero and explicit empty attributes" {
  let source = @source.SourceText(
    b"'m'",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(source)
  let span : @source.Span = { start: 0, end: 3, }
  let module_source = builder.string_literal(span)
  let empty = builder.list([])
  let declared = builder.export_all_declaration(
    module_source,
    span,
    attributes=Present(empty),
  )
  let tree = builder.finish(
    builder.program(builder.statement_list([declared]), span),
  )
  tree.validate()
  assert_eq(module_source.raw(), 0U)
  assert_true(
    tree.data(declared)
    is ExportAllDeclaration(Absent, source, Present(entries)) &&
    source == module_source &&
    entries.length() == 0,
  )
  assert_eq(tree.child_at(declared, 0), module_source)
}
```

`Builder::program(body, span, lang=JavaScript, source_type=Module)`可显式选择四种Lang与Script/Module/CommonJs。`NodeData::Program(body, lang, source_type)`和checked `Tree::lang()` / `Tree::source_type()`保留同一语言/goal；元数据保留位或未知goal值产生InvalidPayload。普通默认值保持零编码，错误/空根也可保留输入选择，附加metadata不产生AST child或独立cold record。外部ParseResult adoption和grammar上下文见parser包与[SOURCE_GOALS](../../docs/SOURCE_GOALS.md)。

`import_declaration(specifiers, source, span, attributes=Absent)`使用五word共享record，`ImportAttributes::Present(empty)`表示显式`with {}`。Default/namespace specifier的local必须为Binding；named specifier的imported必须为Name/StringLiteral，local为Binding；attribute的key为Name/StringLiteral、value为StringLiteral。缺失/非法内容仅在RECOVERED节点中允许Error child。声明检查specifier次序、列表和容量，失败不追加记录；child traversal按specifiers、source、attributes返回。标准grammar、canonical属性查重和顶层Module许可见[IMPORTS](../../docs/IMPORTS.md)。

```mbt check
///|
test "build native explicit empty import attributes with source child zero" {
  let source = @source.SourceText(
    b"'m'",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(source)
  let module_source = builder.string_literal({ start: 0, end: 3, })
  let empty = builder.list([])
  let declaration = builder.import_declaration(
    empty,
    module_source,
    { start: 0, end: 3, },
    attributes=Present(empty),
  )
  let tree = builder.finish(
    builder.program(builder.statement_list([declaration]), { start: 0, end: 3, }),
  )
  tree.validate()
  assert_true(
    tree.data(declaration) is ImportDeclaration(_, _, Present(entries)) &&
    entries.length() == 0,
  )
  assert_eq(tree.child_at(declaration, 0).raw(), 0U)
}
```

`class_declaration` / `class_expression` 接受nullable name、nullable heritage和required ClassBody。NULL_NODE与合法NodeId0不同，children按name/heritage/body读取；class本身没有extras record。ClassBody接受PropertyDefinition、MethodDefinition、StaticBlock与带RECOVERED的ErrorNode。`static_block`要求checked statement-list kinds，不额外保存Block节点。`property_definition`使用required key/nullable initializer；`method_definition`使用required key/anonymous function与Method/Get/Set/Constructor。Constructor不能computed/static，accessor/constructor不能有async/generator value，恢复节点可保存已诊断的函数标志；parser负责名称和arity，printer拒绝recovered与不一致的accessor参数。

```mbt check
///|
test "typed native static block stores a direct empty statement range" {
  let input = @source.SourceText(
    b"class C{static{}}",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(input)
  let name = builder.identifier({ start: 6, end: 7, }, role=Binding)
  let block = builder.static_block(builder.statement_list([]), {
    start: 8,
    end: 16,
  })
  let body = builder.class_body(builder.list([block]), { start: 7, end: 17, })
  let span : @source.Span = { start: 0, end: 17, }
  let declared = builder.class_declaration(Some(name), None, body, span)
  let tree = builder.finish(
    builder.program(builder.statement_list([declared]), span),
  )
  tree.validate()
  assert_eq(tree.kind(block), StaticBlock)
  assert_eq(tree.child_count(block), 0)
  assert_eq(tree.extras_count(), 2)
}

///|
test "native class stores name zero and its body without a class extras record" {
  let source = @source.SourceText(
    b"class C{}",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(source)
  let name = builder.identifier({ start: 6, end: 7, }, role=Binding)
  let body = builder.class_body(builder.list([]), { start: 7, end: 9, })
  let span : @source.Span = { start: 0, end: 9, }
  let declared = builder.class_declaration(Some(name), None, body, span)
  let tree = builder.finish(
    builder.program(builder.statement_list([declared]), span),
  )
  tree.validate()
  assert_eq(name.raw(), 0U)
  assert_eq(tree.data(declared), ClassDeclaration(Some(name), None, body))
  assert_eq(tree.child_at(declared, 0), name)
  assert_eq(tree.child_at(declared, 1), body)
  assert_eq(tree.extras_count(), 1)
}
```

对象方法复用 ObjectProperty34 与匿名 FunctionExpression63，SuperExpression22 是无 child 的热记录。Init/method=true 表示普通方法，Get/Set/method=false 表示访问器；ASYNC/GENERATOR 在 function flags 中。Builder/validate 检查存储和引用，grammar/arity/HomeObject 由 parser 校验，printer 拒绝不一致的访问器 payload。

```mbt check
///|
test "typed native getter uses existing property and anonymous function schema" {
  let source = @source.SourceText(
    b"x",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let span : @source.Span = { start: 0, end: 1, }
  let builder = @ast.Builder(source)
  let key = builder.identifier(span, role=Name)
  let empty = builder.list([])
  let body = builder.block(empty, span)
  let function = builder.function_expression(None, empty, body, span)
  let getter = builder.property(key, function, span, kind=Get)
  let object_node = builder.object_expression(builder.list([getter]), span)
  let statement = builder.expression_statement(object_node, span)
  let tree = builder.finish(
    builder.program(builder.statement_list([statement]), span),
  )
  tree.validate()
  assert_eq(
    tree.data(getter),
    ObjectProperty(key, function, Get, false, false, false),
  )
  assert_eq(tree.child_at(getter, 1), function)
}
```

Tree 持有 SourceText 和三块主要缓冲区：16 B 的 HotNode、8 B 的 Span、UInt32 extras。字段通过 NodeData 读取；标识符和字面量返回源区间，函数使用八 word 负载，classic for 使用四 word 负载，共享子列表使用 IndexRange。NodeData 是临时值，不放进节点数组，不为每次 projection 建立 heap box；Windows x64 的实际 native C ABI 随各 schema 的证据记录，其它系统按跨系统门禁验证。下表是当前存储；ID 1～47 保留。

`Builder.statement_list` 在共享 extras 中保存已验证的 statement-list items：接受普通 statements、当前 declarations 和 ErrorNode，保留传入的子节点顺序。SwitchCase 和 CatchClause 是内部 clause，不能作为 statement-list item。空列表和 child ID 0 均有效，非法 child/kind、容量或已冻结 builder 会在写入前失败。`NodeKind.is_statement_list_item` 提供相同的结构分类；lexical declarations 的位置、Annex B 和 source-goal 合法性由 parser 负责。其它字段和 schema fragments 继续用通用 `list`。

Schema v6 的两份 Windows x64 release C 已编译断言 HotNode 16 B、Span/IndexRange 8 B、NodeData 48 B；frontend 的 Parsed/LabelFrame 为 16 B、StatementList 为 12 B、Arguments 为 40 B。该表示核对不等于没有诊断、decoder、数组增长或 RC 成本。

```mbt check
///|
test "build a checked native block statement list with child zero" {
  let source = @source.SourceText(
    b"{;a;}",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(source)
  let empty = builder.empty_statement({ start: 1, end: 2, })
  let name = builder.identifier({ start: 2, end: 3, })
  let statement = builder.expression_statement(name, { start: 2, end: 4, })
  let body = builder.statement_list([empty, statement])
  let block = builder.block(body, { start: 0, end: 5, })
  let root = builder.program(builder.statement_list([block]), {
    start: 0,
    end: 5,
  })
  let tree = builder.finish(root)
  assert_eq(tree.child_at(block, 0).raw(), 0U)
  assert_true(tree.kind(block).is_statement_list_item())
  tree.validate()
}
```

| ID | NodeKind | p0 / p1 / p2 |
| ---: | --- | --- |
| 1 | Program | body start / len / goal低2bits + Lang接着2bits；其余reserved zero |
| 2 | Identifier | raw start / end / IdentifierRole.id |
| 3 | NumericLiteral | raw start / end / 0 |
| 4 | StringLiteral | raw start / end / 0 |
| 5 | BinaryExpression | left / right / Operator.id |
| 6 | AssignmentExpression | left / right / Operator.id；默认 Assign |
| 7 | ParenthesizedExpression | expression / 0 / 0 |
| 8 | VariableDeclarator | binding / initializer 或 NULL_NODE / 0 |
| 9 | VariableStatement | declarations start / len / VariableKind.id |
| 10 | ExpressionStatement | expression / 0 / 0 |
| 11 | Block | body start / len / 0 |
| 12 | FunctionDeclaration | extras record start / 0 / 0 |
| 13 | ReturnStatement | argument 或 NULL_NODE / 0 / 0 |
| 14 | EmptyStatement | 0 / 0 / 0 |
| 15 | ErrorNode | 0 / 0 / 0，RECOVERED |
| 16 | CallExpression | callee / arguments start / len |
| 17 | BooleanLiteral | value 0/1 / 0 / 0 |
| 18 | NullLiteral | 0 / 0 / 0 |
| 19 | BigIntLiteral | raw start / end / 0 |
| 20 | RegExpLiteral | pattern start / end / 八位 regexp mask |
| 21 | ThisExpression | 0 / 0 / 0 |
| 22 | SuperExpression | 0 / 0 / 0 |
| 23 | UnaryExpression | argument / unary Operator.id / 0 |
| 24 | UpdateExpression | argument / update Operator.id / prefix 0/1 |
| 25 | LogicalExpression | left / right / logical Operator.id |
| 26 | ConditionalExpression | test / consequent / alternate |
| 27 | SequenceExpression | expressions start / len / 0；至少两项 |
| 28 | MemberExpression | object / property / computed bit 0、optional bit 1 |
| 29 | NewExpression | callee / arguments start / len |
| 30 | ChainExpression | expression / 0 / 0 |
| 31 | ArrayExpression | elements start / len / 0 |
| 32 | ArrayHole | 0 / 0 / 0；SYNTHETIC、允许 zero-width span |
| 33 | ObjectExpression | properties start / len / 0 |
| 34 | ObjectProperty | key / value / PropertyKind + method/shorthand/computed bits |
| 35 | SpreadElement | argument / 0 / 0 |
| 36 | TemplateLiteral | 四词 extras record start / 0 / 0 |
| 37 | TemplateElement | raw content start / end / TemplateRole + invalid-escape bit |
| 38 | TaggedTemplateExpression | tag / TemplateLiteral child / 0 |
| 39 | ImportExpression | source / options 或 NULL_NODE / 0 |
| 40 | MetaProperty | meta Identifier / property Identifier / 0 |
| 41 | PrivateIdentifier | 含 # 的 raw start / end / 0 |
| 42 | IfStatement | condition / consequent / alternate 或 NULL_NODE |
| 43 | WhileStatement | condition / body / 0 |
| 44 | DoWhileStatement | body / condition / 0 |
| 45 | ForStatement | 四词 extras record start / 0 / 0 |
| 46 | ForInStatement | left / right / body |
| 47 | ForOfStatement | left / right / body；FOR_AWAIT bit |
| 48 | SwitchStatement | discriminant / cases start / len |
| 49 | SwitchCase | condition 或 NULL_NODE / consequent start / len |
| 50 | TryStatement | Block / CatchClause 或 NULL_NODE / finalizer Block 或 NULL_NODE |
| 51 | CatchClause | parameter 或 NULL_NODE / Block / 0 |
| 52 | WithStatement | object / body / 0 |
| 53 | ThrowStatement | argument / 0 / 0 |
| 54 | BreakStatement | label Identifier 或 NULL_NODE / 0 / 0 |
| 55 | ContinueStatement | label Identifier 或 NULL_NODE / 0 / 0 |
| 56 | LabeledStatement | label Identifier / body / 0 |
| 57 | DebuggerStatement | 0 / 0 / 0 |
| 58 | ArrayPattern | elements start / len / 0 |
| 59 | ObjectPattern | properties start / len / 0 |
| 60 | RestElement | argument / 0 / 0 |
| 61 | AssignmentPattern | target / initializer / 0 |
| 62 | PatternProperty | key / value / shorthand bit 0、computed bit 1 |
| 63 | FunctionExpression | 与 FunctionDeclaration 共用八词 extras record start / 0 / 0 |
| 64 | ArrowFunctionExpression | 八词 extras record start / 0 / 0；name 固定 NULL_NODE、ARROW_EXPRESSION_BODY bit |
| 65 | AwaitExpression | 必需 argument / 0 / 0 |
| 66 | YieldExpression | argument 或 NULL_NODE / delegate Bool / 0 |
| 67 | ClassDeclaration | name 或 NULL_NODE / heritage 或 NULL_NODE / ClassBody |
| 68 | ClassExpression | name 或 NULL_NODE / heritage 或 NULL_NODE / ClassBody |
| 69 | ClassBody | members start / len / 0 |
| 70 | PropertyDefinition | key / value 或 NULL_NODE / computed bit 0、static bit 1 |
| 71 | MethodDefinition | key / anonymous FunctionExpression / kind bits 0～1、computed bit 2、static bit 3 |
| 72 | StaticBlock | statements start / len / reserved zero |
| 73 | ImportDeclaration | fiveword extras record start / attributes presence 0/1 / reserved zero |
| 74 | ImportDefaultSpecifier | BindingIdentifier / 0 / 0 |
| 75 | ImportNamespaceSpecifier | BindingIdentifier / 0 / 0 |
| 76 | ImportSpecifier | IdentifierName or StringLiteral / BindingIdentifier / 0 |
| 77 | ImportAttribute | IdentifierName or StringLiteral key / StringLiteral value / 0 |
| 78 | ExportNamedDeclaration | sixword extras record start / attributes presence 0/1 / reserved zero |
| 79 | ExportDefaultDeclaration | declaration or expression child / 0 / 0 |
| 80 | ExportAllDeclaration | fourword extras record start / attributes presence 0/1 / reserved zero |
| 81 | ExportSpecifier | local Reference/Name/StringLiteral ID / exported Name/StringLiteral ID / 0 |

`array_pattern` / `object_pattern` 接受共享 extras range，`rest_element` / `assignment_pattern` / `pattern_property` 使用直接 child IDs。Target lists 保留 explicit ArrayHole、final rest 和 source-order；structural validation 检查 property/list/target kinds 与 reserved metadata，具体 binding/assignment/strict grammar 由 parser 检查。Computed key 和 default RHS 保持普通表达式角色。

Builder 的 `data` / `kind` / `flags` / `span` / `list_at` 使用同一 typed projection 读取已追加记录，不发布 Tree。`reinterpret_pattern` 仅接受 array/object/spread/plain-assignment/init-property covers，保持 NodeId/span，compound defaults/methods/accessors 在写入前拒绝；`set_identifier_role` 调整标识符角色，`recover_node` 用 ErrorNode 替换已诊断的非法目标。全部修改在 finish 之前进行，已冻结 builder 的所有别名都拒绝编辑，已发布 Tree 保持不可变。实际 grammar、测试和 native 表示见 [pattern 合同](../../docs/PATTERNS.md) 与 [函数合同](../../docs/FUNCTIONS.md)。

FunctionExpression 的可空 name 不占 child；两个函数 kinds 的 traversal 均按 name、type parameters、parameters、return type、body 返回。Parameters 使用普通 shared range，binding/default/rest grammar 由 parser 校验；TS reserved fields 与 ASYNC/GENERATOR flags 也可以由 builder 构造，具体语法能力以对应阶段验收为准。

```mbt check
///|
test "build an anonymous native function with body child zero" {
  let source = @source.SourceText(
    b"function(){}",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(source)
  let parameters = builder.list([])
  let body = builder.block(builder.statement_list([]), { start: 10, end: 12, })
  let function = builder.function_expression(None, parameters, body, {
    start: 0,
    end: 12,
  })
  assert_eq(builder.flags(function), 0U)
  let statement = builder.expression_statement(function, { start: 0, end: 12, })
  let tree = builder.finish(
    builder.program(builder.statement_list([statement]), { start: 0, end: 12, }),
  )
  tree.validate()
  assert_eq(tree.kind(function), @ast.NodeKind::FunctionExpression)
  assert_eq(tree.child_count(function), 1)
  assert_eq(tree.child_at(function, 0).raw(), 0U)
  assert_eq(builder.data(function), tree.data(function))
}
```

ArrowFunctionExpression 的 projection 是 type parameters、parameters、return type?、body、expression-body Bool，traversal 跳过缺省 return type，按相同 source order 返回。`Builder.arrow_function` 要求显式 `expression_body`：false 必须为 Block、true 必须为非 Block，构造器设置 ARROW_EXPRESSION_BODY=8192；Arrow 允许 ASYNC，拒绝 GENERATOR。具体 grammar、事务与 native 验收见 [ARROWS](../../docs/ARROWS.md)。

`Builder.checkpoint` 保存 owning handle 和 hot/span/extras/undo frontiers，不复制 syntax buffers。外层 checkpoint 前的 committed prefix 禁止编辑；嵌套候选对较早 outer records 的编辑保存在 inline undo journal，包括可选恢复 span。`preflight_checkpoint` 只读校验 owner/nonce/frontiers，`latest=true` 使用 commit 规则。Commit 消费最新 handle，rewind 消费该 handle 与更年轻 handles，先恢复 edits 再 truncate；finish 拒绝未关闭事务。默认最多128个 active checkpoints，0 禁用；active undo entries 受 max_nodes 约束。回滚后须丢弃 provisional NodeIds，index 可被后续 append 重用，nonce 则不复用。

```mbt check
///|
test "transactionally build a native expression arrow" {
  let source = @source.SourceText(
    b"x=>x",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(source)
  let checkpoint = builder.checkpoint()
  let parameter = builder.identifier({ start: 0, end: 1, }, role=Binding)
  let nested = builder.checkpoint()
  builder.recover_node(parameter, span={ start: 0, end: 4, })
  builder.rewind(nested)
  assert_eq(builder.span(parameter), { start: 0, end: 1, })
  let reference = builder.identifier({ start: 3, end: 4, })
  let arrow = builder.arrow_function(
    builder.list([parameter]),
    reference,
    { start: 0, end: 4, },
    expression_body=true,
  )
  builder.preflight_checkpoint(checkpoint, latest=true)
  builder.commit(checkpoint)
  let statement = builder.expression_statement(arrow, { start: 0, end: 4, })
  let tree = builder.finish(
    builder.program(builder.statement_list([statement]), { start: 0, end: 4, }),
  )
  assert_eq(tree.flags(arrow), @ast.ARROW_EXPRESSION_BODY)
  tree.validate()
}
```

AwaitExpression 的 projection 为必需 argument，YieldExpression 为 argument? / delegate Bool。`Builder.await_expression(argument, span)` 保存一个 child；`Builder.yield_expression(argument?, span, delegate=false)` 区分 bare yield 和 yield*，delegate=true 必须有 argument。NodeId0 仍合法，缺省参数用 NULL_NODE；两个构造器不增加 extras，写入前检查 flags/child/span/capacity，validate 拒绝 delegate/nullable 不一致和 reserved payload。Unary/assignment 绑定力、换行和函数/参数许可由 parser 检查，详见 [ASYNC_GENERATORS](../../docs/ASYNC_GENERATORS.md)。

```mbt check
///|
test "native suspension projections preserve child zero and an absent yield operand" {
  let source = @source.SourceText(
    b"yield await x;yield;",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(source)
  let value = builder.identifier({ start: 12, end: 13, })
  let awaited = builder.await_expression(value, { start: 6, end: 13, })
  let yielded = builder.yield_expression(Some(awaited), { start: 0, end: 13, })
  let bare = builder.yield_expression(None, { start: 14, end: 19, })
  let tree = builder.finish(
    builder.program(builder.list([yielded, bare]), { start: 0, end: 20, }),
  )
  tree.validate()
  assert_eq(value.raw(), 0U)
  assert_eq(tree.data(awaited), AwaitExpression(value))
  assert_eq(tree.data(bare), YieldExpression(None, false))
  assert_eq(tree.child_at(yielded, 0), awaited)
  assert_eq(tree.child_count(bare), 0)
  assert_eq(tree.extras_count(), 2)
}
```

kind / flags 合并在热记录第一个 UInt32；kind 是低 16 位、flags 是高 16 位。SYNTHETIC / RECOVERED 是通用 flags，ASYNC 用于函数与 arrow，GENERATOR 用于 FunctionDeclaration/FunctionExpression。未知 kind、flags、非法区间和必需列表中的空节点都拒绝。

Schema v3 的 NumericLiteral 另允许 LEGACY_OCTAL_NUMBER / LEGACY_NON_OCTAL_NUMBER（16/32），StringLiteral 另允许 LEGACY_OCTAL_STRING_ESCAPE / LEGACY_NON_OCTAL_STRING_ESCAPE（64/128）。这些是 AST 的语法事实，数值位与 lexer flags 分开翻译，不能把任意 token.flags 直接复制到节点。其它 kind 不允许这些 bits；即使关闭 token 表，后续 strict/parameter 检查仍可读取原始 literal 义务。该扩展不增加 HotNode、Span 或 NodeData 的字段大小。

Schema v4 的 CallExpression 另允许 OPTIONAL_CALL（256），NewExpression 另允许 NEW_WITH_ARGUMENTS（512）。typed projection 为 CallExpression(callee, arguments, optional) / NewExpression(callee, arguments, has_arguments)，bool 来自 flags。Builder.call 的 optional 默认 false；Builder.new_expression 的 has_arguments 默认 true，无括号的 new 必须使用空列表。连续 optional links 由 ChainExpression 包围；显式分组后的链可成为新的 member/call base。Stable IDs 和三个 payload words 不变，schema version 标记 projection 的新增 bool 字段。

Schema v5 的 ForStatement 四词 record 顺序为 initializer、condition、update、body；前三项可为 NULL_NODE，body 必需。NodeData 分别返回三个可空 NodeId 和 body，child_at 跳过缺省项并按 source order 返回；空 clause 不创建占位节点。IfStatement 的 alternate 同样可空；DoWhileStatement 的 body 在 condition 前。ForIn/ForOf 的 left 可为声明或 expression，语法中的单 declarator、initializer 和 target 限制由 parser 检查。ForOfStatement 另允许 FOR_AWAIT（1024），typed projection 保留 await bool；构造该 bit 不代表当前 parser 已支持 for-await，最终 context/grammar 接入归 P2-03.06。

Schema v6 的十种新增记录都直接使用三个热 payload words；switch cases/consequents 复用共享列表。Default 用 SwitchCase 的空 condition，optional catch binding 用空 parameter，jump 的空 label 仍不与真实 NodeId 0 混用。Try 的正常记录必须包含 catch 或 finally；RECOVERED 允许已诊断的缺失 clause。Builder 与 validate 核对 switch/case、try/block/catch/finalizer、jump/label 的结构 kinds，完整 parameter grammar、重复 default、label/loop targets 和 strict with 由 parser 负责。Label 与 jump 的 Identifier 使用 Name 角色，catch parameter 使用 Binding。

```mbt check
///|
test "build native try finally while retaining block child zero" {
  let source = @source.SourceText(
    b"try{}finally{}",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(source)
  let body = builder.block(builder.statement_list([]), { start: 3, end: 5, })
  let finalizer = builder.block(builder.statement_list([]), {
    start: 12,
    end: 14,
  })
  let tried = builder.try_statement(body, None, Some(finalizer), {
    start: 0,
    end: 14,
  })
  let tree = builder.finish(
    builder.program(builder.statement_list([tried]), { start: 0, end: 14, }),
  )
  assert_eq(tree.data(tried), TryStatement(body, None, Some(finalizer)))
  assert_eq(tree.child_at(tried, 0).raw(), 0U)
  assert_eq(tree.child_at(tried, 1), finalizer)
  tree.validate()
}
```

函数 record 顺序是 name、parameters start/len、body、return type、type parameters start/len、reserved zero。child_at 按 name、type parameters、parameters、return type、body 的语法顺序返回，不按物理 record 顺序返回。

TemplateLiteral 的四词 record 为 quasis start/len、expressions start/len，要求 quasis.len = expressions.len + 1，验证 NoSubstitution 或 Head/Middle/Tail 的位置。child_at 交错返回 quasi、expression、quasi，空 template 仍有一个 quasi。MemberExpression 的非 computed property 必须是 Identifier 或 PrivateIdentifier；RECOVERED member 可使用缺失 ErrorNode property。Meta 的两端必须是 Identifier。ObjectProperty 的 form/method/shorthand/computed 是独立 metadata，语法合法性和作用域由 parser/binder 判定。

Operator 元数据来自 schema/ast.operators.tsv，区分 22 binary、3 logical、16 assignment、7 unary、2 update。Operator::precedence、is_right_associative、is_word、bytes 与 lexer adapters 使用同一生成来源。Builder::binary、logical、unary、update、assignment 拒绝操作符位置混用；不会因为提供这些方法就自动启用对应 parser production。

## 构造与读取

传入的字节范围相对 SourceText.bytes()。NodeId 0 合法，NULL_NODE 不与它混用。下面例子构造 const 声明和加法表达式，不调用 parser。

```mbt check
///|
test "construct and retain a native AST" {
  let source = @source.SourceText(
    b"const answer = 1 + 2;",
    file_id=@source.FileId::from_index(7).unwrap(),
  )
  let builder = @ast.Builder(source)
  let name = builder.identifier({ start: 6, end: 12, })
  let one = builder.number({ start: 15, end: 16, })
  let two = builder.number({ start: 19, end: 20, })
  let expression = builder.binary(one, two, Add, { start: 15, end: 20, })
  let declaration = builder.declarator(name, Some(expression), {
    start: 6,
    end: 20,
  })
  let statements = builder.variables(Const, builder.list([declaration]), {
    start: 0,
    end: 21,
  })
  let root = builder.program(builder.list([statements]), { start: 0, end: 21, })
  let tree = builder.finish(root)
  tree.validate()
  assert_eq(tree.raw_text(name).to_owned(), b"answer")
  assert_eq(tree.kind(expression), BinaryExpression)
  assert_eq(tree.child_at(expression, 0), one)
}
```

finish 发布同一缓冲区并冻结 builder；保留的 builder 别名不能追加、重置或再次 finish。读取 tree 不复制源码或子列表。NodeRef 应在所属 compiler session 内使用，包含 FileId / Generation / NodeId；旧 source.revise 的引用不能解析到新 Tree。

下面直接构造可选成员链，保留连续 chain 的边界与 IdentifierName 角色：

```mbt check
///|
test "construct a typed optional member chain" {
  let source = @source.SourceText(
    b"a?.x;",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let builder = @ast.Builder(source)
  let object_node = builder.identifier({ start: 0, end: 1, })
  let property = builder.identifier({ start: 3, end: 4, }, role=Name)
  let link = builder.member_access(
    object_node,
    property,
    { start: 0, end: 4, },
    optional=true,
  )
  let chain = builder.chain(link, { start: 0, end: 4, })
  let statement = builder.expression_statement(chain, { start: 0, end: 5, })
  let root = builder.program(builder.list([statement]), { start: 0, end: 5, })
  let tree = builder.finish(root)
  tree.validate()
  assert_eq(
    tree.data(link),
    MemberExpression(object_node, property, false, true),
  )
  assert_eq(tree.child_at(chain, 0), link)
  assert_eq(tree.identifier_role(property), Name)
}
```

## 错误与资源

构造器和访问器使用 checked AstError；非法访问不依赖整数溢出或越界 panic。默认 max_nodes 为 1,000,000、max_extras 为 4,000,000；这是可配置工作预算，实际 OOM 遵循 native runtime。初始容量估计有上限，Array 在必要时增长，finish 不自动复制 shrink。

validate 核对字节 / 表范围、operator 位置、scalar/packed bits、保留 word、required/optional children、template 角色和 postorder 无前向边；完整 grammar 角色、作用域与修改失效在相应 P2/P4 子项扩展。Raw source 的 UTF-8 合法性由 lexer 校验。raw_text 对 regexp 返回含 delimiters/flags 的 cold span，对 TemplateElement 返回 content span；boolean/null 也保留 raw cold span。reserved_payload_bytes 只报告容量 payload，不能用它替代实际 RSS。
