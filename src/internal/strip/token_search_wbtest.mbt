///|
test "token lookup matches a linear lower bound across offsets and view edges" {
  let source = @source.SourceText(
    b"",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let tree = @parser.parse(source, lang=TypeScript).tree
  for length in [0, 1, 31, 32, 33, 64, 257] {
    let backing : Array[@lexer.Token] = Array::makei(length + 2, index => {
      let start = index / 3 * 5
      { kind: Identifier, flags: 0U, span: { start, end: start + 1, }, }
    })
    let tokens = backing[1:length + 1]
    let planner : RangePlanner = {
      tree,
      tokens,
      token_hint: 0,
      ranges: [],
      runtime_error: None,
    }
    let extent = length * 2 + 5
    for phase in 0..<3 {
      for probe in 0..<extent {
        let offset = match phase {
          0 => probe - 1
          1 => extent - 1 - probe
          _ => probe * 97 % extent - 1
        }
        let expected = for index, token in tokens {
          if token.span.start >= offset {
            break index
          }
        } nobreak {
          length
        }
        assert_eq(planner.token_at_or_after(offset), expected)
      }
    }
  }
}
