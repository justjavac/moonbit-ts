///|
fn relocate_utf16(
  value : Json,
  boundaries : ArrayView[Int32],
  units : Int32,
) -> Json raise {
  match value {
    Object(fields) => {
      let result : Map[String, Json] = Map([])
      for key, child in fields {
        result[key] = if key is ("start" | "end") {
          guard child is Number(number, ..) &&
            number.is_finite() &&
            number >= 0.0 &&
            number <= units.to_double() else {
            fail("invalid reference UTF16 position")
          }
          let offset = number.to_int()
          assert_eq(
            offset.to_double(),
            number,
            msg="reference position must be integral",
          )
          assert_true(
            boundaries[offset] >= 0,
            msg="reference position is inside a surrogate pair",
          )
          @json.to_json(boundaries[offset])
        } else {
          relocate_utf16(child, boundaries, units)
        }
      }
      @json.to_json(result)
    }
    Array(values) =>
      @json.to_json(
        values.map(value => relocate_utf16(value, boundaries, units)),
      )
    _ => value
  }
}

///|
/// Convert every original UTF16 syntax/table offset to checked source byte boundaries.
///
/// Preserve all other fields; rejecting interior surrogate offsets prevents an
/// ASCII-only approximation from accepting malformed or shifted expectations.
pub fn byte_snapshot(
  source : @source.SourceText,
  expected : Json,
) -> Json raise {
  source.validate_utf8()
  let boundaries = Array::make(source.length() + 1, -1)
  let mut offset = 0
  let mut units = 0
  boundaries[0] = 0
  for ;; {
    if offset == source.length() {
      break
    }
    let rune = @source.decode_rune(source.bytes(), offset)
    assert_true(rune.valid)
    units += rune.utf16_width()
    offset += rune.width
    boundaries[units] = offset
  }
  relocate_utf16(expected, boundaries, units)
}
