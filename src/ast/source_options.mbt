///|
/// Source grammar language retained by every Program, including empty error trees.
#derive(Debug, Eq)
pub(all) enum Lang {
  JavaScript
  Jsx
  TypeScript
  Tsx
}

///|
/// Whether this grammar admits TypeScript annotations and declarations.
pub fn Lang::is_typescript(self : Lang) -> Bool {
  self is (TypeScript | Tsx)
}

///|
/// Explicit root grammar goal; CommonJs supplies its own wrapper permissions.
#derive(Debug, Eq)
pub(all) enum SourceType {
  Module
  Script
  CommonJs
}

///|
fn program_metadata(lang : Lang, source_type : SourceType) -> UInt32 {
  let language = match lang {
    JavaScript => 0U
    Jsx => 1U
    TypeScript => 2U
    Tsx => 3U
  }
  let goal = match source_type {
    Module => 0U
    Script => 1U
    CommonJs => 2U
  }
  (language << 2) | goal
}

///|
fn checked_program_metadata(word : UInt32) -> UInt32 raise AstError {
  if word > 15U || (word & 3U) == 3U {
    raise InvalidPayload
  }
  word
}

///|
fn program_goal(word : UInt32) -> SourceType {
  match word & 3U {
    0U => Module
    1U => Script
    _ => CommonJs
  }
}

///|
fn program_lang(word : UInt32) -> Lang {
  match word >> 2 {
    0U => JavaScript
    1U => Jsx
    2U => TypeScript
    _ => Tsx
  }
}
