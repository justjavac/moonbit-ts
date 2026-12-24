# 复验 TypeScript 解析对比

从源码仓库运行以下命令。结果和口径见 [性能报告](../../docs/PERFORMANCE.md)、CI 原始样本（`bench/results/*-ci.json`）与 [WSL2 原始样本](../results/typescript-parse-wsl2.json)。

## 使用 GitHub Actions CI 复现与更新报告

仓库提供两个工作流：

- `CI`（`.github/workflows/ci.yml`）：`push` 到 `main` 或 PR 时，在 `ubuntu-latest` 与 `windows-latest` 上安装 `latest` MoonBit 工具链并运行 `moon test --release --target native`。
- `Benchmarks`（`.github/workflows/benchmark.yml`）：手动触发（`workflow_dispatch`），在一台 `ubuntu-latest` runner 上并行构建全部对照驱动、校验所有外部归档和语料的 SHA-256、先跑 native release 测试，再串行并绑定单个逻辑 CPU（`taskset -c 2`）采集解析、`sennenki/tsparser` 和 `unmbt/ts-strip` 样本。

`Benchmarks` 的 `measure` job 上传原始产物 `benchmark-raw`，`report` job 用 `tools/render_ci_benchmarks.mbtx` 从原始样本计算全部表格、倍率和计数并生成 `PERFORMANCE.md` 与 `*-ci.json`，打包为产物 `benchmark-report`。

用 `gh` 触发、等待并下载报告（下载前确认当前 GitHub 账号为仓库所属账号）：

```sh
gh workflow run Benchmarks
gh run list --workflow=benchmarks.yml --limit 1
gh run watch <run-id> --exit-status
gh run download <run-id> --name benchmark-report --dir _build/ci-report
```

将下载产物中的 `_build/ci-report/PERFORMANCE.md` 复制为 `docs/PERFORMANCE.md`，将 `_build/ci-report/results/*.json` 复制到 `bench/results/` 后提交推送。CI 的 CPU 型号和工具链版本与本机可能不同，因此报告以 CI 同一次运行内的配对数据统一刷新各对比表，不与本机 WSL2 数据混排比率。

## 构建驱动

```sh
moon build --release --target native src/bench/frontend_main
cargo build --locked --release --manifest-path bench/compare/rust/Cargo.toml
```

TS7 使用 TypeScript 7.0.2 对应的 TypeScript Go 源码归档。归档 SHA-256 为 `5ccb47dbb3f68cd0da58b71e6f445eee36a50bd3e9f9f330cc23a97b88500119`。将 `bench/compare/ts7/*.go` 复制到解包源码的 `cmd/moonbitcompare/`，并在该源码根目录运行 `go build -trimpath ./cmd/moonbitcompare`。[TypeScript Go 源码归档](https://codeload.github.com/microsoft/typescript-go/tar.gz/2bd066d87f5bafd315be9f40889d0a60b9e58e0b)

Yuku 驱动直接调用 Zig parser。将 Yuku 0.28.1 的指定提交解包到 `_build/yuku-compare/yuku`，使 `build.zig`、`build.zig.zon` 和 `src/` 位于该目录。源码归档 SHA-256 为 `a82cdd06d9f7b450c968e1bc7368009cd46d6d0f07cde682d1f51440b61ddbba`。已有 checkout 时可用 `git archive` 导出同一提交。[Yuku 源码归档](https://codeload.github.com/yuku-toolchain/yuku/tar.gz/f215d1f25322751162ec46219dfde5c7314396c4)

在仓库根目录用 Zig 0.17.1 构建 WSL2 x86-64 驱动。以下命令也可以在 Windows 交叉编译同一个 Linux 目标。

```sh
zig build --build-file bench/compare/yuku/build.zig \
  --cache-dir "$PWD/_build/yuku-compare/cache" --prefix "$PWD/_build/yuku-compare/linux" \
  -Dtarget=x86_64-linux-gnu -Dcpu=baseline
```

MoonBit 对照驱动是独立模块。在 WSL2 或 Linux 下，从仓库根目录执行以下命令。补丁仅处理锁定的两个 Tree-sitter 包在发布验证工具链下的字节字面量与 trait 调用。依赖中的 regexp 版本固定到 0.3.7，以使用当前工具链可读的 manifest。

```sh
cd bench/compare/moonbit
moon check --target native --dry-run
patch --batch -d .mooncakes -p1 < treesitter-compat.patch
moon build --release --target native
cd ../../..
```

`sennenki/tsparser` 的独立驱动使用 Mooncakes `0.1.2` 源码包。兼容补丁更新无限循环和 trait 方法调用的 MoonBit 写法。下列命令准备独立模块并只构建基准入口。上游测试文件仍包含旧版 MoonBit 语法。[sennenki/tsparser](https://mooncakes.io/docs/sennenki/tsparser)

```sh
SENNENKI="$PWD/_build/sennenki-compare"
mkdir -p "$SENNENKI"
curl -fsSL https://download.mooncakes.io/user/sennenki/tsparser/0.1.2.zip -o "$SENNENKI/0.1.2.zip"
printf '%s  %s\n' 3a479ea0b022898ba7713fa2ef33251757046aef6bc8a95b827cb4c9285b3a7e \
  "$SENNENKI/0.1.2.zip" | sha256sum -c -
unzip -q "$SENNENKI/0.1.2.zip" -x moon.mod.json moon.pkg.json -d "$SENNENKI"
cp bench/compare/sennenki/moon.mod.in "$SENNENKI/moon.mod"
touch "$SENNENKI/moon.pkg"
patch --batch -d "$SENNENKI" -p1 < bench/compare/sennenki/moonbit-compat.patch
cp -R bench/compare/sennenki/driver "$SENNENKI/"
(cd "$SENNENKI" && moon build --release --target native driver)
```

## 准备语料

将外部文件按表中名称保存到 `_build/corpus`，并核对 SHA-256。

| 文件 | SHA-256 | 来源 |
| --- | --- | --- |
| `vue-errors.ts` | `24d05de85f9a4efbf5862f135fa4db8ea7d71f8b0aeb49fe89ef1cd7efd88742` | [Vue v3.5.24](https://raw.githubusercontent.com/vuejs/core/v3.5.24/packages/compiler-core/src/errors.ts) |
| `binder.ts` | `91bb31d3cd2a26e87a4890efbd2b39263ee314e2ba6a63a42d4825ae695bf90c` | [TypeScript v5.3.3](https://raw.githubusercontent.com/microsoft/TypeScript/v5.3.3/src/compiler/binder.ts) |
| `cal.com.tsx` | `9e5766aecbce9b71b6e0f1536386c40638e0c754c7e99ad157eb3f96a7e976b7` | [SWC parser benchmark](https://raw.githubusercontent.com/swc-project/swc/2c6c0ed19cccc8163ed82129ed91d14fdabc0171/crates/swc_ecma_parser/benches/files/cal.com.tsx) |
| `lib.es5.d.ts` | `6388847232654d7fcbed7fe89ea511a65ad1f5104b41e905c43f90910e1408b6` | [TypeScript Go 7.0.2 bundled lib](https://raw.githubusercontent.com/microsoft/typescript-go/2bd066d87f5bafd315be9f40889d0a60b9e58e0b/internal/bundled/libs/lib.es5.d.ts) |
| `dom.generated.d.ts` | `bb136daacb3fc6b457b6555f4491ec22e715d4e7f17f666e5d78b70ea59506fa` | [TypeScript v5.3.3](https://raw.githubusercontent.com/microsoft/TypeScript/v5.3.3/src/lib/dom.generated.d.ts) |

```sh
moon run --release --target native tools/generate_ts_base_fixture.mbtx -- 64 _build/corpus/micro-64.ts
moon run --release --target native tools/generate_ts_base_fixture.mbtx -- 256 _build/corpus/micro-256.ts
moon run --release --target native tools/generate_unicode_perf_fixture.mbtx -- _build/corpus
```

## 采集

`TS7_DRIVER` 设为上一步生成的可执行文件绝对路径，`CORPUS` 设为语料目录。Linux 上可在 `moon run` 前添加 `taskset -c` 绑定 CPU。

```sh
CORPUS="$PWD/_build/corpus"
moon run --release --target native tools/compare_ts_parsers.mbtx -- \
  --yuku "$PWD/_build/yuku-compare/linux/bin/yuku-compare" \
  --moonbit-peers "$PWD/bench/compare/moonbit/_build/native/release/build/parse-comparison.exe" \
  "$PWD/_build/native/release/build/bench/frontend_main/frontend_main.exe" \
  "$PWD/bench/compare/rust/target/release/compare-ts-rust" \
  "$TS7_DRIVER" _build/typescript-parse.json 80 \
  examples/tsx.tsx examples/type-expressions.ts "$CORPUS/vue-errors.ts" \
  "$CORPUS/micro-64.ts" bench/fixtures/lexer/real-ts-declarations.ts "$CORPUS/micro-256.ts" \
  "$CORPUS/unicode-literals.ts" "$CORPUS/binder.ts" "script=$CORPUS/lib.es5.d.ts" \
  "$CORPUS/cal.com.tsx" "script=$CORPUS/dom.generated.d.ts"
```

报告路径需尚未存在。`--yuku` 和 `--moonbit-peers` 各自可省略，同时使用时按示例顺序传入。每个文件的 `runs` 记录退出状态、诊断和每批的时间。发布样本中的驱动路径和外部语料目录用相对名称记录。

单独采集 `sennenki/tsparser` 与本库的配对样本。运行时按扩展名选择 TS 或声明文件，并将两份全局声明传入 Script 目标。

```sh
CORPUS="$PWD/_build/corpus"
taskset -c 6 moon run --release --target native tools/compare_ts_parsers.mbtx -- \
  --sennenki "$PWD/_build/native/release/build/bench/frontend_main/frontend_main.exe" \
  "$PWD/_build/sennenki-compare/_build/native/release/build/driver/driver.exe" \
  _build/sennenki-parse-wsl2.json 80 \
  examples/tsx.tsx examples/type-expressions.ts "$CORPUS/vue-errors.ts" \
  "$CORPUS/micro-64.ts" bench/fixtures/lexer/real-ts-declarations.ts "$CORPUS/micro-256.ts" \
  "$CORPUS/unicode-literals.ts" "$CORPUS/binder.ts" "script=$CORPUS/lib.es5.d.ts" \
  "$CORPUS/cal.com.tsx" "script=$CORPUS/dom.generated.d.ts"
```

补充语料沿用上面的两个驱动，将报告路径及文件参数换为 `_build/sennenki-supplemental-wsl2.json 80 examples/type-declarations.ts examples/ambient-overloads.ts "$CORPUS/ascii.ts"`。ASCII 文件由准备语料时的同一生成器写出。[原有语料样本](../results/sennenki-parse-wsl2.json) · [补充语料样本](../results/sennenki-supplemental-wsl2.json)

## unmbt/ts-strip 类型擦除对比

`unmbt/ts-strip` 与本库的类型擦除功能直接对标（都把类型语法覆盖为空格并保留行列），使用其 `strip_utf8` 字节入口与本库 `strip_types`（默认 `declaration_file=false`）比较。[unmbt/ts-strip](https://github.com/unmbt/ts-strip)

### 构建对照驱动

对照源码固定为 GitHub 提交 `8853c96f3e05eba474060d1e1265f9ecd9da50c3`（版本 `0.1.0`，Apache-2.0 许可）。上游库源码不做任何修改；只在上游目录内加入基准入口 `src/driver`，并用 `moon.mod.in` 为驱动读文件引入 `moonbitlang/async/fs`。[上游提交](https://github.com/unmbt/ts-strip/tree/8853c96f3e05eba474060d1e1265f9ecd9da50c3) · [官方基准夹具来源](https://github.com/unmbt/ts-strip/blob/8853c96f3e05eba474060d1e1265f9ecd9da50c3/src/strip_bench_wbtest.mbt)

```sh
TS_STRIP_DIR="$PWD/_build/ts-strip-compare"
mkdir -p "$TS_STRIP_DIR/pkg"
curl -fsSL https://codeload.github.com/unmbt/ts-strip/tar.gz/8853c96f3e05eba474060d1e1265f9ecd9da50c3 \
  -o "$TS_STRIP_DIR/upstream.tar.gz"
printf '%s  %s\n' 48d50446ff112b6c035e8d01fe74f8116f97cc066ee648246626f4ec9c9f664d \
  "$TS_STRIP_DIR/upstream.tar.gz" | sha256sum -c -
tar -xzf "$TS_STRIP_DIR/upstream.tar.gz" --strip-components=1 -C "$TS_STRIP_DIR/pkg"
cp bench/compare/ts-strip/moon.mod.in "$TS_STRIP_DIR/pkg/moon.mod"
mkdir -p "$TS_STRIP_DIR/pkg/src/driver"
cp bench/compare/ts-strip/driver/moon.pkg bench/compare/ts-strip/driver/main.mbt \
  "$TS_STRIP_DIR/pkg/src/driver/"
(cd "$TS_STRIP_DIR/pkg" && moon build --release --target native src/driver)
```

### 语料与口径

除前面已固定的语料外，另需准备本节的补充语料。`unicode-literals.ts` 和 `ascii.ts` 已由 `generate_unicode_perf_fixture.mbtx` 写入 `$CORPUS`；再生成与 `unmbt/ts-strip` 官方 `strip_bench_wbtest` 一致的 4 份夹具：

```sh
moon run --release --target native tools/generate_ts_strip_fixture.mbtx -- "$CORPUS"
```

生成的 `unmbt-small.ts`、`unmbt-medium.ts`、`unmbt-large.ts`、`unmbt-purejs.ts` 分别为 1,174、58,700、587,000 和 44,000 字节，与官方夹具逐字节一致。

两边都接受 `strip-bench <file> <goal> <samples>` 调用形式。本库驱动为 `src/bench/frontend_main` 的 `strip-bench`；`unmbt` 驱动的库入口固定为 `strip_utf8`（`strip_utf8` 本身没有 `source_type` 和 `declaration_file` 参数，命令行中的这两个值只在结果中原样回显并记录于 JSON）。两个引擎都在预载字节上计时，预热 20 次，报告两个测量边界：

1. 核心构造（`strip-utf8-core` / `parse-strip-core`）：计时只包住擦除调用，结果保活到停表后再计算 FNV-1a 指纹。
2. 含消费释放（`strip-utf8-consume-release` / `parse-strip-consume-release`）：计时包含擦除、输出 FNV-1a 指纹计算及结果释放。

`unmbt` 抛出 `StripError` 时驱动输出 `ok=false` 及错误文本并以 0 退出；本库擦除失败时进程非零退出并输出诊断。采集脚本不强制两库输出逐字节一致（允许消歧标点等差异），但记录 `same_output` 布尔值，并核对双方报告的输入字节数和 FNV-1a 指纹都与原始文件一致。

### 采集

`compare_ts_strip.mbtx` 对每个语料按“本库后 unmbt”和“unmbt 后本库”各跑一轮（共两轮，每轮各自统计中位数），新报告路径必须不存在。文件参数支持 `script=`、`module=`、`decl=` 前缀（可叠加，如 `decl=script=...`）。小于 1 MiB 的语料用 80 样本采集：

```sh
OURS="$PWD/_build/native/release/build/bench/frontend_main/frontend_main.exe"
UNMBT="$TS_STRIP_DIR/pkg/_build/native/release/build/driver/driver.exe"
taskset -c 6 moon run --release --target native tools/compare_ts_strip.mbtx -- \
  "$OURS" "$UNMBT" _build/ts-strip-wsl2.json 80 \
  examples/type-declarations.ts examples/ambient-overloads.ts examples/tsx.tsx \
  examples/type-expressions.ts "$CORPUS/vue-errors.ts" "$CORPUS/micro-64.ts" \
  bench/fixtures/lexer/real-ts-declarations.ts "$CORPUS/micro-256.ts" \
  "$CORPUS/unicode-literals.ts" "$CORPUS/ascii.ts" "$CORPUS/binder.ts" \
  "$CORPUS/unmbt-small.ts" "$CORPUS/unmbt-medium.ts" "$CORPUS/unmbt-large.ts" \
  "$CORPUS/unmbt-purejs.ts" script="$CORPUS/lib.es5.d.ts" \
  "$CORPUS/cal.com.tsx"
```

`dom.generated.d.ts`（1.3 MB）上 `unmbt` 单次擦除耗时约 0.3–0.4 s，单独以 20 样本采集默认模式（`script`）和本库 CLI 声明文件模式（`decl`）：

```sh
taskset -c 6 moon run --release --target native tools/compare_ts_strip.mbtx -- \
  "$OURS" "$UNMBT" _build/ts-strip-dom-wsl2.json 20 \
  script="$CORPUS/dom.generated.d.ts" decl=script="$CORPUS/dom.generated.d.ts"
```

发布报告中的原始样本分别保存为 `bench/results/ts-strip-parse-wsl2.json` 和 `bench/results/ts-strip-dom-wsl2.json`，其中外部语料路径以 `_build/corpus/...` 相对名称记录（同上文）。[常规语料样本](../results/ts-strip-parse-wsl2.json) · [DOM 声明语料样本](../results/ts-strip-dom-wsl2.json)
