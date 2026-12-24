///|
/// How source-position indexing handles malformed UTF-8 source bytes.
///
/// Reject fails at the first bad byte. Replace assigns one UTF-16 U+FFFD unit to
/// each bad byte, matching lexer recovery while preserving the owning raw view.
#derive(Debug, Eq)
pub(all) enum InvalidUtf8Policy {
  Reject
  Replace
}

///|
/// An exact source boundary in bytes, UTF-16 units and zero-based line/column.
///
/// Columns include raw line terminators before the following line begins. BOM
/// counts as one UTF-16 unit and CRLF as two units but one line break. Positions
/// inside a UTF-8 scalar or between surrogate units have no exact byte mapping.
#valtype
#derive(Debug, Eq, ToJson)
pub(all) struct Position {
  byte_offset : Int32
  utf16_offset : Int32
  line : Int32
  column : Int32
}

///|
/// Checked construction/query failures for an owning source line index.
#derive(Debug, Eq)
pub(all) suberror LineMapError {
  InvalidUtf8(Int32)
  InvalidByteOffset(Int32)
  ByteOffsetInsideScalar(Int32)
  InvalidLine(Int32)
  InvalidColumn(line~ : Int32, column~ : Int32)
  ColumnInsideSurrogatePair(line~ : Int32, column~ : Int32)
  LineBudgetExceeded
}

///|
#valtype
priv struct LineStart {
  byte : Int32
  utf16 : Int32
}

///|
/// An immutable line index retaining one exact SourceText revision.
///
/// Each line stores an inline byte/UTF-16 prefix pair. Sparse scalar-boundary
/// checkpoints keep random queries on long/minified lines from rescanning the
/// entire prefix. Construction scans once; queries binary-search and scan at
/// most one 256-byte interval plus a scalar boundary. The index is independent of parse/AST
/// construction, and is never cached back into SourceText to form an owner cycle.
#warnings("-pub_struct_all_private")
pub struct LineMap {
  priv source : SourceText
  priv starts : Array[LineStart]
  priv checkpoints : Array[LineStart]
  priv total_units : Int32
}

///|
/// Build an owning index with explicit malformed-input and line-budget policies.
///
/// LF, CR, CRLF, U+2028 and U+2029 begin new lines after their source bytes. EOF
/// after a terminator has an empty final line. No whitespace normalization or
/// byte-to-String conversion occurs; raw spans remain byte based throughout.
pub fn LineMap::LineMap(
  source : SourceText,
  invalid_utf8~ : InvalidUtf8Policy = Replace,
  max_lines~ : Int32 = 1_000_000,
) -> LineMap raise LineMapError {
  if max_lines < 1 {
    raise LineBudgetExceeded
  }
  let starts : Array[LineStart] = [{ byte: 0, utf16: 0, }]
  let checkpoints : Array[LineStart] = [{ byte: 0, utf16: 0, }]
  let bytes = source.bytes
  let mut offset = 0
  let mut units = 0
  while offset < bytes.length() {
    let byte = bytes[offset]
    let newline = if byte == b'\r' {
      offset += 1
      units += 1
      if offset < bytes.length() && bytes[offset] == b'\n' {
        offset += 1
        units += 1
      }
      true
    } else if byte < b'\x80' {
      offset += 1
      units += 1
      byte == b'\n'
    } else {
      let rune = decode_rune(bytes, offset)
      if !rune.valid && invalid_utf8 == Reject {
        raise InvalidUtf8(offset)
      }
      offset += rune.width
      units += rune.utf16_width()
      rune.valid && (rune.code == 0x2028U || rune.code == 0x2029U)
    }
    if newline {
      if starts.length() >= max_lines {
        raise LineBudgetExceeded
      }
      starts.push({ byte: offset, utf16: units, })
    }
    if offset - checkpoints[checkpoints.length() - 1].byte >= 256 {
      checkpoints.push({ byte: offset, utf16: units, })
    }
  }
  { source, starts, checkpoints, total_units: units, }
}

///|
/// Read the retained snapshot, whose byte view and generation stay valid.
pub fn LineMap::source(self : LineMap) -> SourceText {
  self.source
}

///|
/// Number of lines, including the initial line and an empty line after final LF.
pub fn LineMap::line_count(self : LineMap) -> Int32 {
  self.starts.length()
}

///|
/// Byte offset of a zero-based line start, or None for an invalid line number.
pub fn LineMap::line_start(self : LineMap, line : Int32) -> Int32? {
  if line < 0 || line >= self.starts.length() {
    None
  } else {
    Some(self.starts[line].byte)
  }
}

///|
fn LineMap::find_line(self : LineMap, offset : Int32) -> Int32 {
  for low = 0, high = self.starts.length(); low < high; {
    let middle = low + (high - low) / 2
    if self.starts[middle].byte <= offset {
      continue middle + 1, high
    } else {
      continue low, middle
    }
  } nobreak {
    low - 1
  }
}

///|
fn LineMap::find_checkpoint(
  self : LineMap,
  offset : Int32,
  utf16~ : Bool,
) -> LineStart {
  for low = 0, high = self.checkpoints.length(); low < high; {
    let middle = low + (high - low) / 2
    let point = self.checkpoints[middle]
    let key = if utf16 { point.utf16 } else { point.byte }
    if key <= offset {
      continue middle + 1, high
    } else {
      continue low, middle
    }
  } nobreak {
    self.checkpoints[low - 1]
  }
}

///|
/// Convert an exact byte boundary to zero-based UTF-16 line/column and offset.
///
/// EOF is accepted. A boundary inside a valid multibyte scalar is rejected;
/// replacement-policy malformed bytes retain individual boundaries. A boundary
/// between CR and LF belongs to the prior line and counts the CR unit.
pub fn LineMap::position(
  self : LineMap,
  offset : Int32,
) -> Position raise LineMapError {
  if offset < 0 || offset > self.source.length() {
    raise InvalidByteOffset(offset)
  }
  let line = self.find_line(offset)
  let start = self.starts[line]
  let checkpoint = self.find_checkpoint(offset, utf16=false)
  let base = if checkpoint.byte > start.byte { checkpoint } else { start }
  let bytes = self.source.bytes
  let mut cursor = base.byte
  let mut units = base.utf16
  while cursor < offset {
    if bytes[cursor] < b'\x80' {
      cursor += 1
      units += 1
      continue
    }
    let rune = decode_rune(bytes, cursor)
    if cursor + rune.width > offset {
      raise ByteOffsetInsideScalar(offset)
    }
    cursor += rune.width
    units += rune.utf16_width()
  }
  {
    byte_offset: offset,
    utf16_offset: units,
    line,
    column: units - start.utf16,
  }
}

///|
/// Convert a zero-based UTF-16 line/column to its unique exact byte boundary.
///
/// Splitting an astral surrogate pair is an error. Columns at the following
/// line start must use that line with column zero; raw CR/LF interior boundaries
/// are allowed so every position() result round-trips. Last-line EOF is valid.
pub fn LineMap::byte_offset(
  self : LineMap,
  line : Int32,
  column : Int32,
) -> Int32 raise LineMapError {
  if line < 0 || line >= self.starts.length() {
    raise InvalidLine(line)
  }
  if column < 0 {
    raise InvalidColumn(line~, column~)
  }
  let start = self.starts[line]
  let unit_end = if line + 1 < self.starts.length() {
    self.starts[line + 1].utf16
  } else {
    self.total_units
  }
  if column > unit_end - start.utf16 ||
    (line + 1 < self.starts.length() && column == unit_end - start.utf16) {
    raise InvalidColumn(line~, column~)
  }
  let target = start.utf16 + column
  let checkpoint = self.find_checkpoint(target, utf16=true)
  let base = if checkpoint.byte > start.byte { checkpoint } else { start }
  let bytes = self.source.bytes
  let end = if line + 1 < self.starts.length() {
    self.starts[line + 1].byte
  } else {
    bytes.length()
  }
  let mut cursor = base.byte
  let mut units = base.utf16
  while units < target {
    if cursor >= end {
      raise InvalidColumn(line~, column~)
    }
    let rune = decode_rune(bytes, cursor)
    let width = rune.utf16_width()
    if units + width > target {
      raise ColumnInsideSurrogatePair(line~, column~)
    }
    cursor += rune.width
    units += width
  }
  if cursor == end && line + 1 < self.starts.length() {
    raise InvalidColumn(line~, column~)
  }
  cursor
}
