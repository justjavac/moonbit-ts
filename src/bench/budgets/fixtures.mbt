///|
#valtype
pub(all) struct Limits {
  nodes : Int32
  extras : Int32
  scratch : Int32
  work : Int32
  depth : Int32
}

///|
pub(all) struct Fixture {
  name : String
  scale : Int32
  source : @ts.SourceText
  limits : Limits
  code : @ts.Code
}

///|
/// Prepare valid hostile sources before any native parse measurement.
pub fn fixture(name : String, scale : Int32) -> Fixture raise {
  assert_true(scale > 0 && scale <= 256)
  let bytes = @buffer.Buffer()
  bytes.write_bytesview(b"/*native budget fixture*/\n")
  match name {
    "nodes" | "extras" | "admission" =>
      for _ in 0..<(scale * 128) {
        bytes.write_bytesview(b"var a=1;\n")
      }
    "scratch" => {
      bytes.write_bytesview(b"f(a,[")
      for _ in 0..<(scale * 64) {
        bytes.write_bytesview(b"b,")
      }
      bytes.write_bytesview(b"b]);")
    }
    "replay" => {
      bytes.write_bytesview(b"async(a=`")
      for _ in 0..<(scale * 1024) {
        bytes.write_bytesview(b"x")
      }
      bytes.write_bytesview(b"`);")
    }
    "depth" => {
      for _ in 0..<(scale * 128) {
        bytes.write_bytesview(b"(")
      }
      bytes.write_bytesview(b"a")
      for _ in 0..<(scale * 128) {
        bytes.write_bytesview(b")")
      }
      bytes.write_bytesview(b";")
    }
    "regexp" => {
      bytes.write_bytesview(b"f(a,/(?<n>x)")
      for _ in 0..<(scale * 64) {
        bytes.write_bytesview(b"(?:x)")
      }
      bytes.write_bytesview(b"/u);")
    }
    _ => abort("unknown native budget fixture")
  }
  let source = @ts.SourceText(
    bytes.to_bytes(),
    file_id=@ts.FileId::from_index(94).unwrap(),
  )
  let defaults : Limits = {
    nodes: 1_000_000,
    extras: 4_000_000,
    scratch: 1_000_000,
    work: 10_000_000,
    depth: 128,
  }
  let limits : Limits = match name {
    "nodes" => { ..defaults, nodes: 1, }
    "extras" => { ..defaults, extras: 0, }
    "scratch" => { ..defaults, scratch: 8, }
    "replay" => { ..defaults, work: source.length() + 64, }
    "admission" => { ..defaults, work: source.length(), }
    "depth" => { ..defaults, depth: 8, }
    _ => { ..defaults, scratch: 16, }
  }
  let code : @ts.Code = match name {
    "nodes" | "extras" => NodeBudgetExceeded
    "scratch" | "regexp" => ScratchBudgetExceeded
    _ => WorkBudgetExceeded
  }
  { name, scale, source, limits, code, }
}

///|
/// Run the actual native parser with the selected storage or work limit.
pub fn Fixture::parse(self : Fixture, tokens : Bool) -> @ts.ParseResult {
  @ts.parse(
    self.source,
    lang=JavaScript,
    source_type=Script,
    comments=if tokens { @ts.CommentPolicy::Collect } else { Skip },
    tokens~,
    max_nodes=self.limits.nodes,
    max_extras=self.limits.extras,
    max_scratch=self.limits.scratch,
    max_work=self.limits.work,
    max_depth=self.limits.depth,
  )
}

///|
/// Consume every actual failure table and parameter while checking its owning root.
pub fn Fixture::consume(self : Fixture, result : @ts.ParseResult) -> UInt64 {
  let root_flags = try! result.tree.flags(result.tree.root())
  if !result.has_errors() ||
    result.tree.node_count() != 1 ||
    result.tree.extras_count() != 0 ||
    result.diagnostics().length() != 1 ||
    result.diagnostics()[0].code != self.code ||
    root_flags != 2U {
    abort("unexpected native budget fixture result")
  }
  try! result.tree.validate()
  let mut hash = @frontend.bytes_checksum(result.source().bytes())
  for issue in result.diagnostics() {
    if result.source().slice(issue.span) is None {
      abort("resource diagnostic escaped its owning source")
    }
    hash = (hash ^ issue.code.id().to_uint64()) * 0x100000001b3UL
    hash = (hash ^ issue.span.start.to_uint64()) * 0x100000001b3UL
    hash = (hash ^ issue.span.end.to_uint64()) * 0x100000001b3UL
    for parameter in issue.parameters() {
      match parameter {
        Number(value) =>
          hash = (hash ^ value.reinterpret_as_uint().to_uint64()) *
            0x100000001b3UL
        Text(_) => abort("unexpected syntax parameter in a resource fixture")
      }
    }
  }
  for token in result.tokens() {
    hash = (hash ^ token.kind.id().to_uint64()) * 0x100000001b3UL
    hash = (hash ^ token.flags.to_uint64()) * 0x100000001b3UL
    hash = (hash ^ token.span.start.to_uint64()) * 0x100000001b3UL
    hash = (hash ^ token.span.end.to_uint64()) * 0x100000001b3UL
  }
  for comment in result.comments() {
    hash = (hash ^ comment.span.start.to_uint64()) * 0x100000001b3UL
    hash = (hash ^ comment.span.end.to_uint64()) * 0x100000001b3UL
  }
  hash
}
