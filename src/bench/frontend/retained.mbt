///|
/// Isolated memory-probe owner for actual native parser results.
pub struct Retained {
  priv source : @ts.SourceText
  priv source_type : @ts.SourceType
  priv resource_management : @ts.ResourceManagement
  priv comments : @ts.CommentPolicy
  priv tokens : Bool
  priv mut result : @ts.ParseResult?
}

///|
/// Prepare input before the parent records its process memory baseline.
pub fn Retained::Retained(
  source : @ts.SourceText,
  source_type~ : @ts.SourceType = Module,
  resource_management~ : @ts.ResourceManagement = Disabled,
  comments~ : @ts.CommentPolicy = Collect,
  tokens~ : Bool = false,
) -> Retained {
  { source, source_type, resource_management, comments, tokens, result: None, }
}

///|
/// Construct and retain the actual parser snapshot.
pub fn Retained::load(self : Retained) -> Unit {
  self.result = Some(
    @ts.parse(
      self.source,
      lang=JavaScript,
      source_type=self.source_type,
      resource_management=self.resource_management,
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
