# SourceText、UTF-8 与源码位置

SourceText 拥有 BytesView 对应的底层缓冲区，Span 与所有 byte offset 都相对这个 view。构造不做 UTF-8 预扫描；lexer 在所有 consumed region 校验，显式 `validate_utf8` 可以另行检查完整输入。raw 字节保持原样，JS literal 的 escape / cooked UTF-16 解码在 lexer 的对应任务处理。

`decode_rune` 返回内联 Rune：code 是 Unicode scalar，width 是输入字节数，valid 表示严格 UTF-8 合法性。拒绝 overlong、surrogate、超 U+10FFFF、错误 continuation 和截断；坏输入返回 U+FFFD / width=1 / valid=false，EOF 或越界 offset 返回 width=0。`Rune::utf16_width` 用于源码坐标，astral 为 2，其他 scalar 或坏 recovery byte 为 1；没有把 raw input 转成 String。

LineMap 单独持有源快照，构建扫描一次，每行保存一个 byte / UTF-16 prefix 值记录，并按约 256 bytes 保存 scalar 边界检查点。`position` 二分选行和检查点，`byte_offset` 二分 UTF-16 检查点，两者最多扫描一个稀疏区间，长 minified 单行也不会逐次重扫整个前缀。索引不回写 SourceText，不产生拥有关系环，也不由 parse 自动触发。

```mbt check
///|
test "owning native line coordinates" {
  let source = @source.SourceText(
    b"a\xf0\x9f\x98\x80\r\nb",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  source.validate_utf8()
  let map = @source.LineMap(source, invalid_utf8=Reject)
  assert_eq(map.position(5).column, 3)
  assert_eq(map.position(7).line, 1)
  assert_eq(map.byte_offset(0, 3), 5)
  assert_eq(map.line_count(), 2)
}
```

Position 为 zero-based line / UTF-16 column，另包含 byte_offset 和全局 utf16_offset。BOM 保留并计一 UTF-16 unit；CRLF 是一个换行、两个 unit，CR 与 LF 之间仍属于前一行。LF、CR、U+2028、U+2029 在其字节之后开始下一行；末尾换行产生空的最后一行。源码 scalar 内的 byte offset、astral 的中间 surrogate column 和超过行尾的非规范坐标均返回 checked LineMapError。

invalid_utf8=Reject 在第一处坏字节失败；默认 Replace 为每个坏 recovery byte 计一 U+FFFD unit，便于错误文件诊断，同时保留 raw bytes。这种恢复几何不等同于 JS 字符串 cooked 值。max_lines 控制索引预算，达到预算返回 LineBudgetExceeded；runtime OOM 行为由工具链负责。

LineMap 始终使用自己的 source / generation；source.revise 后旧索引仍可访问旧快照，新快照单独建索引。行表不暴露可修改 alias，Position / Rune 是值记录；Byte / UTF-16 坐标只在诊断和映射需要时转换。
