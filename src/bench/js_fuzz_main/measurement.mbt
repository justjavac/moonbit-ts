///|
priv struct AbnormalFixture {
  suite : String
  index : Int32
  profile : ParseOptions
  text : @ts.SourceText
  code : @ts.Code
  retain : Bool
}

///|
fn abnormal_fixture(
  suite : String,
  index : Int32,
  policy : String,
) -> AbnormalFixture raise {
  assert_true(index >= 0 && index < 1_000_000)
  assert_true(policy is ("off" | "on"))
  let profile = options(index)
  let (bytes, code) : (Bytes, @ts.Code) = match suite {
    "recovery" => recovery_input(index, profile)
    "raw" => (raw_input(index), InvalidUtf8)
    "depth" => (depth_input(index), WorkBudgetExceeded)
    _ => fail("unknown abnormal measurement suite")
  }
  {
    suite,
    index,
    profile,
    text: source(bytes, index),
    code,
    retain: policy == "on",
  }
}

///|
fn AbnormalFixture::parse(self : AbnormalFixture) -> @ts.ParseResult {
  self.profile.parse(self.text, self.retain)
}

///|
fn AbnormalFixture::validate(
  self : AbnormalFixture,
  result : @ts.ParseResult,
) -> Unit raise {
  check_result(result, self.text, self.profile, self.retain)
  assert_true(result.diagnostics().any(issue => issue.code == self.code))
  match self.suite {
    "recovery" => check_tail(result)
    "depth" => {
      assert_eq(result.tree.node_count(), 1)
      assert_eq(result.diagnostics().length(), 1)
    }
    _ => ()
  }
}

///|
fn mix(hash : UInt64, value : UInt64) -> UInt64 {
  (hash ^ value) * 0x100000001b3UL
}

///|
fn span_checksum(hash : UInt64, span : @ts.Span) -> UInt64 {
  mix(mix(hash, span.start.to_uint64()), span.end.to_uint64())
}

///|
/// Observe the owning result through public accessors after parsing.
fn observed_checksum(result : @ts.ParseResult) -> UInt64 {
  let tree = result.tree
  let mut hash = @frontend.bytes_checksum(result.source().bytes())
  hash = mix(hash, tree.node_count().to_uint64())
  hash = mix(hash, tree.extras_count().to_uint64())
  for index in 0..<tree.node_count() {
    let id = @ts.NodeId::from_index(index).unwrap()
    hash = mix(hash, (try! tree.kind(id)).id().to_uint64())
    hash = span_checksum(hash, try! tree.span(id))
    hash = mix(hash, (try! tree.flags(id)).to_uint64())
    let count = try! tree.child_count(id)
    hash = mix(hash, count.to_uint64())
    for child in 0..<count {
      hash = mix(hash, (try! tree.child_at(id, child)).raw().to_uint64())
    }
  }
  hash = mix(hash, result.diagnostics().length().to_uint64())
  for issue in result.diagnostics() {
    hash = mix(hash, issue.code.id().to_uint64())
    hash = span_checksum(hash, issue.span)
    hash = mix(hash, if issue.severity == Error { 1UL } else { 0UL })
    hash = mix(hash, issue.parameters().length().to_uint64())
    for parameter in issue.parameters() {
      hash = match parameter {
        Number(value) =>
          mix(mix(hash, 0UL), value.reinterpret_as_uint().to_uint64())
        Text(value) =>
          mix(mix(hash, 1UL), @frontend.bytes_checksum(@utf8.encode(value)))
      }
    }
  }
  hash = mix(hash, result.tokens().length().to_uint64())
  for token in result.tokens() {
    hash = mix(hash, token.kind.id().to_uint64())
    hash = mix(hash, token.flags.to_uint64())
    hash = span_checksum(hash, token.span)
  }
  hash = mix(hash, result.comments().length().to_uint64())
  for comment in result.comments() {
    let kind = match comment.kind {
      Line => 0UL
      Block => 1UL
      Hashbang => 2UL
    }
    hash = span_checksum(mix(hash, kind), comment.span)
  }
  hash
}

///|
fn measure_abnormal(fixture : AbnormalFixture) -> Json raise {
  let calibration = fixture.parse()
  fixture.validate(calibration)
  let checksum = observed_checksum(calibration)
  let core = @support.measure(
    "parse-core",
    () => fixture.parse(),
    observed_checksum,
    samples=200,
  ).unwrap()
  let complete = @support.measure(
    "parse-consume-release",
    () => observed_checksum(fixture.parse()),
    value => value,
    samples=200,
  ).unwrap()
  assert_eq(core.checksum, checksum)
  assert_eq(complete.checksum, checksum)
  {
    "backend": "native",
    "suite": fixture.suite,
    "index": fixture.index,
    "source_type": match fixture.profile.goal {
      Script => "script"
      Module => "module"
      CommonJs => "commonjs"
    },
    "policy": if fixture.retain {
      "on"
    } else {
      "off"
    },
    "source_bytes": fixture.text.length(),
    "source_hex": @lexcheck.hex(fixture.text.bytes()),
    "input_checksum": @frontend.bytes_checksum(fixture.text.bytes()).to_string(),
    "result_checksum": checksum.to_string(),
    "nodes": calibration.tree.node_count(),
    "diagnostics": calibration.diagnostics(),
    "retained_tokens": calibration.tokens().length(),
    "retained_comments": calibration.comments().length(),
    "measurements": [core, complete],
  }
}

///|
const RETAINED_RESULTS : Int32 = 1024

///|
async fn read_signal(expected : Byte) -> Unit {
  assert_eq(@stdio.stdin.read_exactly(1)[0], expected)
}

///|
async fn measure_retained(fixture : AbnormalFixture) -> Unit {
  let input = @frontend.bytes_checksum(fixture.text.bytes())
  @stdio.stdout.write("ready \{input}\n")
  read_signal(b'b')
  let mut results : Array[@ts.ParseResult] = Array::makei(RETAINED_RESULTS, _ => {
    fixture.parse()
  })
  fixture.validate(results[0])
  let checksum = observed_checksum(results[0])
  @stdio.stdout.write("built \{checksum} \{RETAINED_RESULTS}\n")
  read_signal(b'r')
  for result in results {
    assert_eq(observed_checksum(result), checksum)
  }
  results = []
  assert_true(results.is_empty())
  @stdio.stdout.write("released \{input}\n")
  read_signal(b'q')
  assert_eq(@frontend.bytes_checksum(fixture.text.bytes()), input)
}
