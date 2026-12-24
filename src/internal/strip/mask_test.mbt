///|
test "initial mask preserves exact line endings and outside bytes" {
  let bytes = b"let x:/*\r\n\r \n\xe2\x80\xa8\xe2\x80\xa9*/\xce\xa9 = 'x';\r\n"
  let source = strip_source(bytes)
  let parsed = @parser.parse(source, lang=TypeScript, tokens=true)
  let output = @strip.mask_basic(parsed)
  assert_eq(output, b"let x   \r\n\r \n\xe2\x80\xa8\xe2\x80\xa9     = 'x';\r\n")
  assert_eq(output.length(), bytes.length())
  assert_false(
    @parser.parse(strip_source(output), lang=JavaScript).has_errors(),
  )
}

///|
test "hashbang, bom, unicode source and comments outside an edit retain raw bytes" {
  let source = strip_source(
    b"\xef\xbb\xbf#!/usr/bin/env node\r\nlet \xce\xa9 /* : */ :U = '\xce\xa9';",
  )
  let parsed = @parser.parse(source, lang=TypeScript, tokens=true)
  let output = @strip.mask_basic(parsed)
  assert_eq(
    output, b"\xef\xbb\xbf#!/usr/bin/env node\r\nlet \xce\xa9 /* : */    = '\xce\xa9';",
  )
}

///|
test "initial mask result survives the parsed input and respects view offsets" {
  let build = () => {
    let bytes = b"preconst x: T = 1;post"
    let source = strip_source(bytes[3:bytes.length() - 4])
    @strip.mask_basic(@parser.parse(source, lang=TypeScript, tokens=true))
  }
  assert_eq(build(), b"const x    = 1;")
  let plain = b"prelet x = 1;post"
  let view = plain[3:plain.length() - 4]
  assert_eq(
    @strip.mask_basic(@parser.parse(strip_source(view), lang=JavaScript)),
    view,
  )
}
