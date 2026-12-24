# Native 性能与工具链

解析器直接读取 UTF-8 字节，AST 热节点、源码范围和可变长载荷采用独立的连续表。类型擦除的常规路径解析输入，再解析擦除结果并比较运行时 AST。对照其他解析器的测试只测解析阶段。[性能对比](PERFORMANCE.md)

## CPU 与内存

在 WSL2 Ubuntu 24.04 x86-64、Intel Core i7-13650HX 上，Moon `0.1.20261130` 的 C 后端通过 GCC 13.3 构建 native release，并使用 mimalloc。来宾 CPU 6 上的 `perf task-clock:u` 采样显示，Cal.com TSX 与 DOM 声明的首要热点是词法扫描。Unicode 字符串擦除还花费较多时间比较运行时 AST 和读取导出载荷。

该配置默认使用引用计数。直接释放已发布 AST 在 `parse-lifetime` 中最多占解析耗时的 0.395%，`moonbit_drop_object` 自身在全程采样中占 2.37%–4.14%。DOM 声明的分配清零、释放和内存复制合计约占 12%。开启 `MOON_COLLECT_REF_CYCLE=1` 或复用解析临时数组的对照均未观察到跨语料的稳定收益。

语料的版本与校验值见源码仓库的 `bench/compare/README.md`。以下命令从源码仓库运行。

```sh
moon build --release --target native src/bench/frontend_main
DRIVER=./_build/native/release/build/bench/frontend_main/frontend_main.exe
/usr/bin/time -f '%M KiB' taskset -c 6 "$DRIVER" parse-lifetime _build/corpus/cal.com.tsx 8 40
taskset -c 6 perf stat -e task-clock,context-switches,cpu-migrations,minor-faults,major-faults \
  -- "$DRIVER" compare-parse _build/corpus/cal.com.tsx 1 220
taskset -c 6 perf record -F 499 -e task-clock:u --call-graph dwarf \
  -- "$DRIVER" strip-phases _build/corpus/unicode-literals.ts module 650
perf report --stdio --no-children -g none --sort symbol
```

采样时 WSL2 和 Windows 的进程均占用约一个逻辑核心。在该 WSL2 实例中，PMU 事件 `cycles`、`instructions`、`branch-misses` 和 `LLC-load-misses` 均返回 `<not supported>`。Windows 的 WPR CPU 跟踪因现有内核记录会话返回 `0xc5585011`，xperf 返回 `0xb7`。两端均未取得缓存命中率、分支误预测率或 IPC 数据。

## 0.1.0 候选热点优化

在保持公开接口（各包 `.mbti` 签名）不变的前提下，减少了热路径上的 `Option` 堆装箱和重复的 AST 投影：

- `payload_range` 直接做边界检查构造 `IndexRange`，不再调用 `IndexRange::checked`。后者返回的 `IndexRange?` 每次都会堆分配一个 `Some` 对象，`payload_range` 取出字段后马上释放。`NodeKind::from_id` 改查非可选 `FixedArray[NodeKind]` 表，避免 `NodeKind?` 槽位间的间接寻址。
- `plan_basic` 与 `runtime_difference` 的工作栈不再调用 `Array::pop`（返回 `T?`，每次弹出都会堆分配 `Some`），改为末位 `unsafe_get` 后 `truncate`；`RangePlanner::mark` 先检查范围再直接索引 `tokens`，避免 `ArrayView::get` 装箱。
- `plan_basic` 的通用子节点遍历改用包内 `push_children`：每个节点只做一次 `NodeData` 匹配，叶子、列表区间和固定 1/2 子节点形状走成组直接压栈，复杂字段布局仍回退到 `child_count_data`/`child_at_data`。白盒测试在 35 组 TS/TSX/JS/JSX 源码、4 种语言模式、两种 `tokens` 设置的全部节点上逐子节点对照了 `Tree::child_at_data` 顺序。
- `overload_item` 先用 `builder.kind` 排除非函数项，避免对 `export const` 等语句重复投影 `NodeData`；`class_overload_item` 复用调用方已算好的 `data`，去掉每个类成员一次重复的 `Builder::data` 投影。
- `Builder::check_room`、`Builder::check_child` 及若干 `SourceText`/`Span`/`NodeId` 小函数加 `#inline`，`flags == 0` 时跳过 `allowed_flags` 查询；`Scanner` 的 `LexicalGoal` 比较改用 `is` 模式和本地内联比较，减少泛型 `Eq` 函数调用。

测量时宿主机有其他后台负载，跨进程墙钟会随睿频和缓存争用漂移。因此开发验收在同一进程内双链接一份未改动的基线源码快照与候选实现（独立包路径），以 `CLOCK_THREAD_CPUTIME_ID` 逐样本交替计时，并逐样本断言两版擦除输出的 FNV-1a 完全一致。下表为各轮配对比值（候选 ÷ 基线）的中位数，小于 1 表示更快；来自 50–60 轮、每轮 4 个样本的交错运行。

| 语料与边界 | 候选 ÷ 基线 |
| --- | ---: |
| `unicode-literals.ts` 擦除核心 / 含消费 | 0.920 / 0.924 |
| `ascii.ts` 擦除核心 / 含消费 | 0.919 / 0.927 |
| `unmbt-medium.ts`（58.7 KB）擦除核心 / 含消费 | 0.926 / 0.924 |
| `unmbt-large.ts`（587 KB）擦除核心 / 含消费 | 0.940 / 0.942 |
| `micro-64.ts` / `micro-256.ts` 擦除核心 | 0.953 / 0.957 |
| `type-declarations.ts` / `type-expressions.ts` 擦除核心 | 0.948 / 0.949 |
| `unicode-literals.ts` 解析（tokens=on / tokens=off） | 0.908 / 0.913 |
| `unmbt-medium.ts` 解析（tokens=on / tokens=off） | 0.946 / 0.940 |

## C 后端编译选项

Moon `0.1.20261130` 在测试用 WSL2 环境使用 GCC `-O2`，并传入 `-fwrapv -fno-strict-aliasing -ffp-contract=off`。Windows x64 的默认构建命令使用 MSVC 14.44 的 `/O2 /MT`。在 WSL2 的同机对照中，`-O3 -march=native` 使 Unicode 解析的配对中位耗时减少 7.5%–13.2%，162 KB 泛型擦除核心减少 3.5%–5.7%。发布包采用工具链默认参数。仅面向当前 ISA 的 Linux 可执行文件可在入口包的 `moon.pkg` 内指定本机参数。

```moonbit
options(
  "link": { "native": { "cc-flags": "-O3 -march=native" } },
)
```

使用 `moon build --release --target native --dry-run --target-dir _build/host-opt src/cmd/main` 检查实际编译命令。测试环境里 `MOON_CC=clang` 还会把分配器从 mimalloc 改为 system。比较编译器时应记录分配器，或保留同一份运行时与 C stub 库。

## LLVM 后端的嵌套值结构

在 moonc `v1.0.0-rc1+ee56f1f38-nightly` 中，以下程序能用 C 后端构建。LLVM 后端在 `moonc link-core` 报出 `nested value types are not supported yet`。本项目的 Token 内嵌 Span，直接比较两个后端的性能需要 LLVM 后端支持该布局。

在独立的 MoonBit 可执行包中保存以下 `main.mbt`。分别运行 `moon build --release --target native` 和 `moon build --release --target llvm`。

```moonbit
#valtype
struct Span {
  start : Int
  end : Int
}

#valtype
struct Token {
  span : Span
  kind : Int
}

#inline(never)
fn token(start : Int, end : Int) -> Token {
  { span: { start, end, }, kind: 1 }
}

#inline(never)
fn measure(token : Token) -> Int {
  token.span.end - token.span.start + token.kind
}

fn main {
  println(measure(token(1, 3)))
}
```