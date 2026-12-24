///|
/// A budget stop while rendering or checking output, reported in input coordinates.
#derive(Debug)
pub suberror OutputError {
  OutputBudget(@diagnostics.Code, @source.Span)
}

///|
fn validate_output(
  parsed : @parser.ParseResult,
  output : BytesView,
  parse_output : (@source.SourceText) -> @parser.ParseResult,
  anchor : @source.Span,
) -> @source.Span? raise {
  let source = @source.SourceText(output, file_id=parsed.source().file_id())
  let candidate = parse_output(source)
  if candidate.has_errors() {
    for diagnostic in candidate.diagnostics() {
      if diagnostic.code
        is (NodeBudgetExceeded | ScratchBudgetExceeded | WorkBudgetExceeded) {
        raise OutputBudget(diagnostic.code, anchor)
      }
    }
    return Some(anchor)
  }
  runtime_difference(parsed.tree, candidate.tree)
}

///|
/// Publish a candidate only when parsing preserves the input's runtime tree.
pub fn erase_basic(
  parsed : @parser.ParseResult,
  parse_output : (@source.SourceText) -> @parser.ParseResult,
  max_output~ : Int32,
) -> BytesView raise {
  let ranges = plan_basic(parsed)
  let bytes = parsed.source().bytes()
  let anchor : @source.Span = if ranges.is_empty() {
    { start: 0, end: 0, }
  } else {
    ranges[0].span
  }
  if bytes.length() > max_output {
    raise OutputBudget(OutputBudgetExceeded, anchor)
  }
  if ranges.is_empty() {
    return bytes
  }
  let candidate = render_mask(bytes, ranges)
  let difference = validate_output(parsed, candidate, parse_output, anchor)
  if difference is None {
    return candidate
  }
  let patches = collect_patches(parsed, ranges)
  if patches.is_empty() {
    raise UnrecognizedBoundary(difference.unwrap())
  }
  let candidate = render_patched(bytes, ranges, patches, max_output)
  if validate_output(parsed, candidate, parse_output, anchor)
    is Some(difference) {
    raise UnrecognizedBoundary(difference)
  }
  candidate
}
