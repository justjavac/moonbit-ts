///|
/// Identity of a file within its owning compiler session.
///
/// File IDs are stored as unsigned 32-bit indices. Use from_index rather than
/// constructing unchecked IDs; different sessions may reuse the same number.
#derive(Debug, Eq, Hash)
pub struct FileId(UInt32)

///|
/// Construct a file ID from a nonnegative index.
pub fn FileId::from_index(index : Int32) -> FileId? {
  if index < 0 {
    None
  } else {
    Some(FileId(index.reinterpret_as_uint()))
  }
}

///|
/// Read the compact value used by file tables and serialized caches.
pub fn FileId::raw(self : FileId) -> UInt32 {
  self.0
}

///|
/// Revision of a file snapshot.
///
/// Replacing source bytes increments the revision. Keeping revisions distinct
/// prevents references from a prior snapshot being applied to its replacement.
#derive(Debug, Eq, Hash)
pub struct Generation(UInt64)

///|
/// Construct a revision from a cache or an explicitly assigned initial value.
pub fn Generation::from_raw(value : UInt64) -> Generation {
  Generation(value)
}

///|
/// Read the revision value for cache keys and external references.
pub fn Generation::raw(self : Generation) -> UInt64 {
  self.0
}

///|
/// Advance a revision without wrapping; None reports exhausted revision space.
pub fn Generation::next(self : Generation) -> Generation? {
  if self.0 == 0xffffffffffffffffUL {
    None
  } else {
    Some(Generation(self.0 + 1UL))
  }
}

///|
/// A half-open byte range relative to a source view.
///
/// Fields are inspectable and may be constructed by callers. A Span alone is
/// not proof that its bounds belong to any source; validate it with SourceText.
#derive(Debug, Eq, ToJson)
#valtype
pub(all) struct Span {
  start : Int32
  end : Int32
}

///|
/// Check ordering and nonnegative bounds without accessing a source buffer.
#inline
pub fn Span::is_valid(self : Span) -> Bool {
  self.start >= 0 && self.end >= self.start
}

///|
/// Return the byte length when ordering is valid, otherwise None.
pub fn Span::length(self : Span) -> Int32? {
  if self.is_valid() {
    Some(self.end - self.start)
  } else {
    None
  }
}

///|
/// An immutable, owning view of one file revision.
///
/// The view retains its backing Bytes. Offsets are relative to this view, even
/// when the caller supplies a subview of a larger byte buffer. Construction
/// does not validate UTF-8; the lexer validates every consumed region. Explicit
/// validate_utf8 and optional LineMap indexing are separate source operations.
pub struct SourceText {
  bytes : BytesView
  file_id : FileId
  generation : Generation
}

///|
/// Create a source snapshot with a caller-assigned session-local file identity.
pub fn SourceText::SourceText(
  bytes : BytesView,
  file_id~ : FileId,
  generation~ : Generation = Generation(0UL),
) -> SourceText {
  { bytes, file_id, generation, }
}

///|
/// Return the retained source view without copying its bytes.
#inline
pub fn SourceText::bytes(self : SourceText) -> BytesView {
  self.bytes
}

///|
/// Return the view length in bytes, not characters or UTF-16 units.
#inline
pub fn SourceText::length(self : SourceText) -> Int32 {
  self.bytes.length()
}

///|
/// Return the file identity assigned by the owning session.
pub fn SourceText::file_id(self : SourceText) -> FileId {
  self.file_id
}

///|
/// Return the immutable revision used to validate external references.
pub fn SourceText::generation(self : SourceText) -> Generation {
  self.generation
}

///|
/// Validate bounds against this source, including an empty span at EOF.
pub fn SourceText::span(self : SourceText, start : Int32, end : Int32) -> Span? {
  if start < 0 || end < start || end > self.length() {
    None
  } else {
    Some({ start, end, })
  }
}

///|
/// Borrow a validated source range; invalid or out-of-buffer bounds return None.
pub fn SourceText::slice(self : SourceText, span : Span) -> BytesView? {
  if !span.is_valid() || span.end > self.length() {
    None
  } else {
    self.bytes.get_view(start=span.start, end=span.end)
  }
}

///|
/// Replace the byte view while retaining the file ID and advancing its revision.
///
/// The old snapshot stays usable. None reports generation exhaustion and never
/// publishes a wrapped revision that might make an old reference appear valid.
pub fn SourceText::revise(self : SourceText, bytes : BytesView) -> SourceText? {
  match self.generation.next() {
    None => None
    Some(generation) => Some({ bytes, file_id: self.file_id, generation, })
  }
}
