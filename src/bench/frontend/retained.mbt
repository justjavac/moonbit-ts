///|
/// Isolated memory-probe owner for actual native parser results.
#warnings("-pub_struct_all_private")
pub struct Retained {
  priv source : @ts.SourceText
  priv lang : @ts.Lang
  priv source_type : @ts.SourceType
  priv resource_management : @ts.ResourceManagement
  priv source_phase : @ts.SourcePhaseImports
  priv deferred_imports : @ts.DeferredImports
  priv import_assertions : @ts.ImportAssertions
  priv comments : @ts.CommentPolicy
  priv tokens : Bool
  priv mut result : @ts.ParseResult?
}

///|
/// Prepare input before the parent records its process memory baseline.
pub fn Retained::Retained(
  source : @ts.SourceText,
  lang~ : @ts.Lang = JavaScript,
  source_type~ : @ts.SourceType = Module,
  resource_management~ : @ts.ResourceManagement = Disabled,
  source_phase~ : @ts.SourcePhaseImports = Disabled,
  deferred_imports~ : @ts.DeferredImports = Disabled,
  import_assertions~ : @ts.ImportAssertions = Disabled,
  comments~ : @ts.CommentPolicy = Collect,
  tokens~ : Bool = false,
) -> Retained {
  {
    source,
    lang,
    source_type,
    resource_management,
    source_phase,
    deferred_imports,
    import_assertions,
    comments,
    tokens,
    result: None,
  }
}

///|
/// Construct and retain the actual parser snapshot.
pub fn Retained::load(self : Retained) -> Unit {
  self.result = Some(
    @ts.parse(
      self.source,
      lang=self.lang,
      source_type=self.source_type,
      resource_management=self.resource_management,
      source_phase=self.source_phase,
      deferred_imports=self.deferred_imports,
      import_assertions=self.import_assertions,
      comments=self.comments,
      tokens=self.tokens,
    ),
  )
}

///|
/// Inspect all stored result fields and touch their live pages.
pub fn Retained::checksum(self : Retained) -> UInt64? {
  match self.result {
    Some(result) => Some(checksum(result))
    None => None
  }
}

///|
/// Release the AST/optional tables while keeping the original input baseline.
pub fn Retained::release(self : Retained) -> Unit {
  self.result = None
}
