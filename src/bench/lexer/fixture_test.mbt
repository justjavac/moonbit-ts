///|
async test "locked real and controlled lexer sources consume all explicit lexical goals" {
  for
    id in [
      "short-js", "mixed-js", "unicode-js", "mixed-literals", "jsx", "real-js-decode",
      "real-js-encode", "real-ts-declarations", "combined-literals",
    ] {
    let fixture = @lexer.Fixture::load(id)
    for bulk in [@native.BulkPolicy::Scalar, Simd] {
      for tokens in [false, true] {
        for comments in [@native.CommentPolicy::Collect, Skip] {
          let output = @lexer.run(fixture, bulk~, tokens~, comments~)
          @lexer.verify(fixture, output, tokens, comments)
        }
      }
    }
    for access in [@lexer.Access::Peek, Rescan] {
      let output = @lexer.run(fixture, tokens=true, access~)
      @lexer.verify(fixture, output, true, Collect)
    }
    let store = @native.CookedStore(fixture.source)
    let decoded = @lexer.decode(fixture, store)
    assert_eq(@lexer.decode(fixture, store), decoded)
  }
}
