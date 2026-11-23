# P2-04.03 methods / constructors 预备设计

P2-04.02 验收期间准备的实施输入；现P2-04.03已完成，实际合同与源码/native/C/性能/指纹证据见CLASS_METHODS.md和evidence/P2-04.03.md。

1. 追加 MethodDefinition71/schema15，保留 1～70 IDs。三个 hot 槽为 key、anonymous FunctionExpression、kind/computed/static bits。独立 MethodKind 区分普通 Method/Get/Set/Constructor；params/body 复用已存在的八-word function extras，验证实际 NodeData48/Hot16/Span8 ABI。
2. ClassBody 接受 fields、methods 和 RECOVERED ErrorNodes。解析 member prefix 时处理 unescaped static、async（无换行）、get/set、generator star；ordinary `static()`、`async()`、`get()`、`set()` 与普通字段名继续有效。计算键保留 caller Await/Yield/new.target/super/parameter frame，method formals/body 使用自己的 frame。
3. `class_body` 接收 derived 标量并传递给 member parser，不为每个类或方法分配 Context。Method frame 为 strict、new.target=true、super_property=true、独立 Await/Yield、unique formals、isolated loops/switches/labels、field_initializer=false。仅 derived Constructor 开放 super_call，箭头继承这些 lexical permissions，普通 nested function 重建自己的许可。
4. 非计算、非 static、public 名字的 canonical `constructor` 识别为 Constructor，包括 string/escaped 等价名字。computed constructor 是普通 Method；static constructor 是普通静态方法。Constructor 禁止 async/generator/get/set；getter 零参数，setter 一个非 rest 参数；private #constructor 与 static public prototype 的 name rules 复用并按 member 类别输出准确诊断。完整 private 重名与 getter/setter 配对仍归 .04，跨作用域绑定归 P4。
5. method AST 记录从 member prefix 到 body 的范围，FunctionExpression 记录从 formals 开括号到 body 的范围。Builder/Tree 校验 key/value/member bits、required function form、flags/children/postorder。Printer 统一 class member dispatch，复用参数/函数体与 raw/computed key 输出，保留 Constructor 与 static/async/generator/accessor 语义。
6. ordinary cover 转 arrow parameters 时，除 heritage/field computed keys，也检查 MethodDefinition 的 computed keys；跳过方法参数和 body 自身边界。checkpoint/cache 继续保存完整 scalar frames，预算停止恢复 caller 与临时列表。
7. 把 .01/.02 中曾因未实现 methods 而拒绝的源迁入合法矩阵，历史原始失败记录保留。新增 independent AST/key/FunctionExpression/roles/spans、base/derived/super/default/arrow/accessor/strict/ASI 矩阵；pretty/compact 逐字段 semantic round trips；错误范围、anchors、budgets、事务变异与 owning 生命周期。
8. 完整 Yuku sources 与 snapshots 不截取；本项可关闭 method 依赖，但 third_party/yuku_functions 中三个完整 deferred class sources 的统一验收仍归 .05。class-field-yield 的原始 accepted snapshot 与目标 strict rejection 差异保留并按规范登记，export-dependent source 继续 P2-05.05。
9. 完成真实 before/after、native debug/release、旧 fixed/generated oracle、双实际 C ABI/完整 definitions、成功 method/constructor 语料的 6,000 raw samples/六独立 memory PID、冻结指纹复验与机器审核后才 DONE。完整 class/private/static/JS/TS、P8 性能与跨系统验收仍按总 goal 推进。
