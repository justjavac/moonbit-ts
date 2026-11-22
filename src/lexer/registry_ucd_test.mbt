///|
/// Oracle intervals are independent of the generated compressed bit tables.
fn ucd_ranges(
  source : String,
  property : String,
) -> Array[(Int32, Int32)] raise {
  let result : Array[(Int32, Int32)] = []
  for line in source.split("\n") {
    let columns = line.to_owned().split(";").to_array()
    if columns.length() < 2 {
      continue
    }
    let property_field = columns[1].to_owned().split("#").to_array()[0]
      .to_owned()
      .trim()
    if property_field != property {
      continue
    }
    let endpoints = columns[0]
      .to_owned()
      .trim()
      .to_owned()
      .split("..")
      .to_array()
    let first = @string.parse_int(endpoints[0], radix=16)
    let last = if endpoints.length() == 1 {
      first
    } else {
      @string.parse_int(endpoints[1], radix=16)
    }
    result.push((first, last))
  }
  result.sort_by((left, right) => left.0.compare(right.0))
  for index in 1..<result.length() {
    assert_true(result[index - 1].1 < result[index].0)
  }
  result
}

///|
async test "native tables match every Unicode 17 scalar position and registry row" {
  let source = @fs.read_file(
    "third_party/unicode/17.0.0/DerivedCoreProperties.txt",
  ).text()
  let start = ucd_ranges(source, "ID_Start")
  let continuation = ucd_ranges(source, "ID_Continue")
  let mut start_index = 0
  let mut continue_index = 0
  let mut start_count = 0
  let mut continue_count = 0
  for code in 0..<0x110000 {
    while start_index < start.length() && code > start[start_index].1 {
      start_index += 1
    }
    while continue_index < continuation.length() &&
          code > continuation[continue_index].1 {
      continue_index += 1
    }
    let expected_start = start_index < start.length() &&
      code >= start[start_index].0
    let expected_continue = continue_index < continuation.length() &&
      code >= continuation[continue_index].0
    let scalar = code.reinterpret_as_uint()
    assert_eq((code, @lexer.unicode_id_start(scalar)), (code, expected_start))
    assert_eq(
      (code, @lexer.unicode_id_continue(scalar)),
      (code, expected_continue),
    )
    assert_eq(
      (code, @lexer.identifier_start(scalar)),
      (code, expected_start || code == 36 || code == 95),
    )
    assert_eq(
      (code, @lexer.identifier_continue(scalar)),
      (
        code,
        expected_continue ||
        code == 36 ||
        code == 95 ||
        code == 0x200c ||
        code == 0x200d,
      ),
    )
    if expected_start {
      start_count += 1
    }
    if expected_continue {
      continue_count += 1
    }
  }
  assert_eq(start_count, 145916)
  assert_eq(continue_count, 149240)
  let data = @fs.read_file("third_party/unicode/17.0.0/UnicodeData.txt").text()
  let zs : Map[Int32, Unit] = Map([])
  for line in data.split("\n") {
    let fields = line.to_owned().split(";").to_array()
    if fields.length() > 2 && fields[2] == "Zs" {
      zs[@string.parse_int(fields[0], radix=16)] = ()
    }
  }
  for code in 0..<0x110000 {
    let expected = zs.contains(code) ||
      code == 9 ||
      code == 11 ||
      code == 12 ||
      code == 0xfeff
    assert_eq(
      (code, @lexer.whitespace(code.reinterpret_as_uint())),
      (code, expected),
    )
  }
  let registry = @fs.read_file("schema/lexer.tokens.tsv").text()
  let mut kinds = 0
  let mut keywords = 0
  for line in registry.split("\n") {
    let line = line.to_owned().trim().to_owned()
    if line == "" || line.has_prefix("#") {
      continue
    }
    let fields = line.split("\t").to_array()
    let id = @string.parse_int(fields[0])
    let kind = @lexer.TokenKind::from_id(id.reinterpret_as_uint()).unwrap()
    assert_eq(kind.id(), id.reinterpret_as_uint())
    let spelling = fields[2].to_owned()
    let expected = if spelling == "" {
      None
    } else {
      Some(@utf8.encode(spelling))
    }
    assert_eq(kind.spelling(), expected)
    assert_eq(kind.precedence(), @string.parse_int(fields[4]))
    assert_eq(kind.is_right_associative(), fields[5] == "1")
    if kind.is_keyword() {
      keywords += 1
      assert_eq(@lexer.keyword(@utf8.encode(spelling)), Some(kind))
      assert_true(@lexer.keyword(@utf8.encode(spelling + "x")) != Some(kind))
      assert_true(@lexer.keyword(@utf8.encode("x" + spelling)) != Some(kind))
      assert_true(
        @lexer.keyword(@utf8.encode(spelling.to_upper())) != Some(kind),
      )
    }
    kinds += 1
  }
  assert_eq(kinds, 158)
  assert_eq(keywords, 85)
  let report : Json = {
    "schema_version": 1,
    "backend": "native",
    "unicode_version": "17.0.0",
    "scalar_positions_checked": 0x110000,
    "unicode_and_ecma_comparisons": 4 * 0x110000,
    "whitespace_comparisons": 0x110000,
    "id_start_count": start_count,
    "id_continue_count": continue_count,
    "kinds_checked": kinds,
    "keywords_checked": keywords,
    "mismatches": 0,
    "oracle": "independent ordered interval cursor over exact UCD property fields; UnicodeData Zs membership; registry spelling and operator rows",
  }
  @fs.write_file(
    "_build/p1-01-registry-differential.json",
    report.stringify(indent=2),
  )
}
