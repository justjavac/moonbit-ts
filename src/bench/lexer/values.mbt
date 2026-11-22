///|
fn units_hash(sum : UInt64, units : ArrayView[UInt16]) -> UInt64 {
  for unit in units; result = sum {
    continue result * 16777619UL + unit.to_uint64()
  } nobreak {
    result
  }
}

///|
fn bytes_hash(sum : UInt64, bytes : BytesView) -> UInt64 {
  for byte in bytes; result = sum {
    continue result * 16777619UL + byte.to_uint64()
  } nobreak {
    result
  }
}

///|
/// Request every literal value and escaped name through the real owning native APIs.
pub fn decode(fixture : Fixture, store : @native.CookedStore) -> UInt64 raise {
  let mut sum = 0UL
  for token in fixture.tokens {
    match token.kind {
      StringLiteral => {
        let text = if (token.flags & @native.JSX_ATTRIBUTE) != 0U {
          store.jsx_attribute_text(token)
        } else {
          store.string_text(token)
        }
        sum = units_hash(sum, text.units())
      }
      NoSubstitutionTemplate | TemplateHead | TemplateMiddle | TemplateTail => {
        if store.template_text(token) is Some(text) {
          sum = units_hash(sum, text.units())
        }
        sum = units_hash(sum, store.template_raw_text(token).units())
      }
      JsxText => sum = units_hash(sum, store.jsx_text(token).units())
      JsxIdentifier => sum = bytes_hash(sum, token.jsx_name(fixture.source))
      RegExpLiteral => {
        let parts = token.regexp_parts(fixture.source)
        sum = bytes_hash(sum, parts.pattern)
        sum = bytes_hash(sum, parts.flags) ^ parts.mask.to_uint64()
      }
      _ =>
        if (token.flags & @native.HAS_ESCAPE) != 0U &&
          token.kind.is_identifier_name() {
          sum = bytes_hash(sum, token.identifier_text(fixture.source))
        }
    }
  }
  sum
}
