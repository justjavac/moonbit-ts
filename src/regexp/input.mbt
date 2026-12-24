///|
/// The character-value model selected by a validated d/g/i/m/s/u/v/y mask.
///
/// Legacy syntax reads UTF-16 code units, while Unicode and UnicodeSets read
/// code points. All input spans and diagnostics retain UTF-8 byte coordinates.
/// This selection does not validate pattern grammar or execute a pattern.
#derive(Debug, Eq)
pub(all) enum RegExpMode {
  Legacy
  Unicode
  UnicodeSets
}

///|
/// Checked native input-contract failures, distinct from invalid pattern syntax.
///
/// InvalidSpan identifies a range outside the owning source view. InvalidFlags
/// reports an unknown mask bit or the mutually exclusive u/v combination.
/// InvalidLimits reports negative work/depth/capture/scratch or unrepresentable
/// native scratch configuration.
#derive(Debug, Eq)
pub(all) suberror RegExpInputError {
  InvalidSpan(@source.Span)
  InvalidFlags(UInt32)
  InvalidLimits
}

///|
/// Select a mode from the scanner's stable mask, rejecting unknown bits and u/v.
///
/// The eight valid bits are d=1, g=2, i=4, m=8, s=16, u=32, v=64 and y=128.
/// The other six bits do not affect the character-value mode. A mask cannot
/// represent repeated raw flag letters; the literal scanner checks those.
///
/// ```mbt check
/// test {
///   assert_eq(@regexp.RegExpMode::from_flags(0U), @regexp.RegExpMode::Legacy)
///   assert_eq(@regexp.RegExpMode::from_flags(32U), @regexp.RegExpMode::Unicode)
///   assert_eq(
///     @regexp.RegExpMode::from_flags(64U),
///     @regexp.RegExpMode::UnicodeSets,
///   )
/// }
/// ```
pub fn RegExpMode::from_flags(
  flags : UInt32,
) -> RegExpMode raise RegExpInputError {
  if (flags & 0xffffff00U) != 0U ||
    (flags & (@lexer.REGEXP_UNICODE | @lexer.REGEXP_UNICODE_SETS)) ==
    (@lexer.REGEXP_UNICODE | @lexer.REGEXP_UNICODE_SETS) {
    raise InvalidFlags(flags)
  }
  if (flags & @lexer.REGEXP_UNICODE_SETS) != 0U {
    UnicodeSets
  } else if (flags & @lexer.REGEXP_UNICODE) != 0U {
    Unicode
  } else {
    Legacy
  }
}

///|
/// Owning immutable native pattern input; construction checks range and flags.
///
/// The span excludes literal delimiters and flag spelling. It is relative to
/// SourceText's view, including when that view begins inside a larger Bytes.
/// Empty patterns are permitted for constructor-style grammar validation.
/// The original source buffer is retained; no complete pattern String is made.
/// Input construction alone does not certify grammar or raw UTF-8 validity.
#valtype
#warnings("-pub_struct_all_private")
pub struct RegExpInput {
  priv origin : @source.SourceText
  priv extent : @source.Span
  priv mask : UInt32
  priv character_mode : RegExpMode
}

///|
/// Retain a checked pattern range and the exact valid mask.
///
/// Range failures take priority over flag failures. The caller may retain this
/// input across a later source revision or reuse of another validator workspace;
/// source identity, bytes, span and mode remain those supplied here.
///
/// ```mbt check
/// test {
///   let source = @source.SourceText(
///     b"/a+/u",
///     file_id=@source.FileId::from_index(0).unwrap(),
///   )
///   let input = @regexp.RegExpInput(source, { start: 1, end: 3, }, flags=32U)
///   assert_eq(input.raw(), b"a+"[:])
///   assert_eq(input.mode(), @regexp.RegExpMode::Unicode)
/// }
/// ```
pub fn RegExpInput::RegExpInput(
  origin : @source.SourceText,
  extent : @source.Span,
  flags~ : UInt32 = 0U,
) -> RegExpInput raise RegExpInputError {
  if origin.slice(extent) is None {
    raise InvalidSpan(extent)
  }
  let character_mode = RegExpMode::from_flags(flags)
  { origin, extent, mask: flags, character_mode, }
}

///|
/// Return the original owning source, including its file and generation identity.
pub fn RegExpInput::source(self : RegExpInput) -> @source.SourceText {
  self.origin
}

///|
/// Return the checked half-open UTF-8 byte range, excluding delimiters and flags.
pub fn RegExpInput::span(self : RegExpInput) -> @source.Span {
  self.extent
}

///|
/// Return the original validated mask without dropping non-mode flag bits.
pub fn RegExpInput::flags(self : RegExpInput) -> UInt32 {
  self.mask
}

///|
/// Return Legacy, Unicode or UnicodeSets according to the validated u/v bits.
pub fn RegExpInput::mode(self : RegExpInput) -> RegExpMode {
  self.character_mode
}

///|
/// Return the original owning byte view without decoding or normalizing names.
pub fn RegExpInput::raw(self : RegExpInput) -> BytesView {
  self.origin.slice(self.extent).unwrap()
}
