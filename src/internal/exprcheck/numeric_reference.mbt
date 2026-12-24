///|
/// Project a lexer-validated Number literal to the reference's numeric value.
fn reference_number(raw : String) -> Double raise {
  let spelling = if raw.contains("_") {
    let clean = StringBuilder()
    for character in raw.iter() {
      if character != '_' {
        clean.write_char(character)
      }
    }
    clean.to_string()
  } else {
    raw
  }
  let radix = if spelling.has_prefix("0b") || spelling.has_prefix("0B") {
    2
  } else if spelling.has_prefix("0o") || spelling.has_prefix("0O") {
    8
  } else if spelling.has_prefix("0x") || spelling.has_prefix("0X") {
    16
  } else if spelling.length() > 1 &&
    spelling.has_prefix("0") &&
    spelling.iter().all(c => c is ('0'..<='7')) {
    return @string.parse_bigint(spelling[:], radix=8).to_double()
  } else {
    return @string.parse_double(spelling)
  }
  @string.parse_bigint(spelling[2:], radix~).to_double()
}

///|
test "Number snapshot values preserve radix and correctly rounded integers" {
  assert_eq(reference_number("0B10_000"), 16.0)
  assert_eq(reference_number("0o12_3"), 83.0)
  assert_eq(reference_number("0x20_0000_0000_0001"), 9007199254740992.0)
  assert_eq(reference_number("0x1_0000_0000_0000_0000"), 18446744073709551616.0)
  assert_eq(reference_number("077"), 63.0)
  assert_eq(reference_number("078"), 78.0)
  assert_eq(reference_number("1_2.5_0e+1"), 125.0)
}
