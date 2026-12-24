///|
/// Cover erased UTF-8 bytes while retaining JavaScript line terminators.
fn write_mask(output : @buffer.Buffer, bytes : BytesView) -> Unit {
  for index = 0; index < bytes.length(); {
    let byte = bytes[index]
    if byte is (b'\r' | b'\n') {
      output.write_byte(byte)
      continue index + 1
    }
    if byte >= b'\x80' {
      let rune = @source.decode_rune(bytes, index)
      let next = index + rune.width
      if @lexer.line_terminator(rune.code) {
        output.write_bytesview(bytes[index:next])
      } else {
        for _ in index..<next {
          output.write_byte(b' ')
        }
      }
      continue next
    }
    output.write_byte(b' ')
    continue index + 1
  }
}

///|
/// Borrow the backing bytes and allocate a separate, fully initialized result.
#borrow(input)
extern "c" fn mask_declaration_native(
  input : Bytes,
  offset : Int32,
  length : Int32,
  prefix : Int32,
) -> Bytes = "moonbit_ts_mask_declaration"

///|
/// Mask the entire declaration file while preserving its physical line breaks.
pub fn erase_declaration_file(
  input : BytesView,
  max_output~ : Int32,
) -> BytesView raise OutputError {
  if input.length() > max_output {
    raise OutputBudget(OutputBudgetExceeded, { start: 0, end: 0, })
  }
  let mut start = 0
  if input.has_prefix(b"\xef\xbb\xbf") {
    start = 3
  }
  if input[start:].has_prefix(b"#!") {
    while start < input.length() {
      let rune = @source.decode_rune(input, start)
      if @lexer.line_terminator(rune.code) {
        break
      }
      start += rune.width
    }
  }
  mask_declaration_native(
    input.data(),
    input.start_offset(),
    input.length(),
    start,
  )[:]
}

///|
/// Render the initial position-preserving candidate for boundary validation.
pub fn mask_basic(parsed : @parser.ParseResult) -> BytesView raise {
  render_mask(parsed.source().bytes(), plan_basic(parsed))
}

///|
fn render_mask(input : BytesView, ranges : ArrayView[Erasure]) -> BytesView {
  if ranges.is_empty() {
    return input
  }
  let output = @buffer.Buffer(capacity=input.length())
  let mut cursor = 0
  for range in ranges {
    let { start, end, } = range.span
    output.write_bytesview(input[cursor:start])
    write_mask(output, input[start:end])
    cursor = end
  }
  output.write_bytesview(input[cursor:])
  output.to_bytes()[:]
}
