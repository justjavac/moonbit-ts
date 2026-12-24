# 版本记录

## 0.1.0（首次发布）

- 提供单文件 UTF-8 TypeScript/TSX 类型擦除的 MoonBit native API 和 CLI。普通擦除保持源码布局，并重解析输出以核对运行时 AST。
- 提供 JavaScript、TypeScript、JSX、TSX 的解析、AST、结构化诊断和打印接口。支持 Module、Script 和 CommonJS 源码目标。
- 支持显式类型导入导出、ambient 声明和声明文件模式。TSX 结果保留 JSX。需要生成运行时代码的 TypeScript 构造会返回诊断。[支持范围](docs/COMPATIBILITY.md)
- 使用 UTF-8 字节视图、SWAR 和 SIMD 加速扫描。[性能数据](docs/PERFORMANCE.md)
- 优化类型擦除范围规划、运行时结构比较、重载项检查与解析热路径，减少临时 `Option` 堆分配和重复 AST 投影；公开接口保持不变，新增与 `unmbt/ts-strip` 的类型擦除对比。[类型擦除对比](docs/PERFORMANCE.md)

本地验证覆盖 Windows x64（Moon `0.1.20261223`、moonc `v1.0.0-rc3+db98f2bb1-nightly`）与 WSL2 Ubuntu x86-64（Moon `0.1.20261130`、moonc `v1.0.0-rc1+ee56f1f38-nightly`）。GitHub Actions CI 在 `ubuntu-latest` 与 `windows-latest` 运行 native release 测试，Benchmarks 工作流的实测工具链版本与 CPU 环境记录在性能报告中。[验证命令](README.md#验证与构建环境)
