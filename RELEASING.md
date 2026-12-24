# 发版验证

确认 `moon.mod`、`src/ts.mbt` 和 CHANGELOG 中的版本一致。将 `moon.mod` 的 `repository` 设置为正式源码地址，记录实际使用的 MoonBit 工具链，并在仓库根目录执行以下命令。

```sh
moon version --all
moon fmt --check
moon info
moon check --target native --deny-warn
moon test --release --target native --deny-warn
moon package --list
moon package
```

确认源码包包含库、CLI、示例、用户文档、测试所需数据和许可文件。性能对照的构建、语料及采集命令见 [复验指南](bench/compare/README.md)。

将 `_build/publish/justjavac-ts-0.1.0.zip` 解包到独立目录，运行以下命令。`parse` 应成功解析擦除后的 JSX。

```sh
moon test --release --target native --deny-warn
moon run --release --target native src/examples/strip
moon run --release --target native src/cmd/main -- strip examples/tsx.tsx -o erased.jsx
moon run --release --target native src/cmd/main -- parse erased.jsx --summary
```

随候选包记录 SHA-256。发布前由发布者使用 `moon publish --dry-run` 验证注册表权限。
