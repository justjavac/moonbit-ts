///|
fn source(bytes : Bytes, index : Int32) -> @ts.SourceText {
  let padded = b"prefix:" + bytes + b":suffix"
  @ts.SourceText(
    padded[7:7 + bytes.length()],
    file_id=@ts.FileId::from_index(index).unwrap(),
    generation=@ts.Generation::from_raw(71UL),
  )
}

///|
fn replay_raw(bytes : Bytes, index : Int32) -> Unit raise {
  let profile = options(index)
  let text = source(bytes, index)
  let first = profile.parse(text, profile.retain)
  let second = profile.parse(text, !profile.retain)
  check_result(first, text, profile, profile.retain)
  check_result(second, text, profile, !profile.retain)
  assert_same_parse(first, second)
  let limited = profile.parse(
    text,
    profile.retain,
    max_work=text.length() + index / PROFILE_COUNT % 40,
  )
  check_result(limited, text, profile, profile.retain)
  check_revision(first, text, profile)
  assert_same_parse(first, second)
}

///|
fn failure_key(error : Error) -> String {
  match error {
    Failure(message) => message.split(" FAILED:").to_array()[0].to_owned()
    _ => "\{Repr(error)}"
  }
}

///|
fn shrink_raw(bytes : Bytes, index : Int32, error : Error) -> Json {
  let key = failure_key(error)
  let reduced = @lexcheck.minimize(
    bytes,
    candidate => {
      try replay_raw(candidate.to_owned(), index) catch {
        failure => failure_key(failure) == key
      } noraise {
        _ => false
      }
    },
    max_attempts=256,
  )
  {
    "source_hex": @lexcheck.hex(reduced.bytes),
    "attempts": reduced.attempts,
    "byte_deletion_one_minimal": reduced.one_minimal,
    "failure_key": key,
  }
}

///|
priv enum Expectation {
  Grammar(@ts.NodeKind)
  Recover(@ts.Code)
  DepthStop
  Raw
}

///|
fn run_case(suite : String, index : Int32) -> UInt64 raise {
  let profile = options(index)
  let (bytes, expected) = match suite {
    "grammar" => {
      let (bytes, kind) = grammar_input(index, profile)
      (bytes, Grammar(kind))
    }
    "recovery" => {
      let (bytes, code) = recovery_input(index, profile)
      (bytes, Recover(code))
    }
    "depth" => (depth_input(index), DepthStop)
    "raw" => (raw_input(index), Raw)
    _ => fail("unknown JS fuzz suite")
  }
  try {
    match expected {
      Grammar(kind) => {
        let text = source(bytes, index)
        let first = profile.parse(text, profile.retain)
        check_result(first, text, profile, profile.retain)
        check_grammar(first, kind)
        let printed = @ts.print(
          first.tree,
          comments=first.comments(),
          compact=true,
        )
        let second = profile.parse(source(printed, index), profile.retain)
        assert_false(second.has_errors(), msg="\{Repr(second.diagnostics())}")
        assert_eq(second.tree.child_count(second.tree.root()), 2)
        assert_eq(
          second.tree.kind(second.tree.child_at(second.tree.root(), 0)),
          kind,
        )
        assert_eq(
          @ts.print(second.tree, comments=second.comments(), compact=true),
          printed,
        )
      }
      Recover(code) => {
        let text = source(bytes, index)
        let first = profile.parse(text, profile.retain)
        check_result(first, text, profile, profile.retain)
        assert_true(
          first.diagnostics().any(issue => issue.code == code),
          msg="expected \{Repr(code)}, got \{Repr(first.diagnostics())}",
        )
        check_tail(first)
        check_revision(first, text, profile)
      }
      DepthStop => {
        let text = source(bytes, index)
        let first = profile.parse(text, profile.retain)
        check_result(first, text, profile, profile.retain)
        assert_eq(first.diagnostics().length(), 1)
        assert_eq(first.diagnostics()[0].code, WorkBudgetExceeded)
        assert_eq(first.tree.node_count(), 1)
        check_revision(first, text, profile)
      }
      Raw => replay_raw(bytes, index)
    }
  } catch {
    error => {
      let reduced = if suite == "raw" {
        shrink_raw(bytes, index, error)
      } else {
        @json.null
      }
      fail(
        (
          {
            "suite": suite,
            "index": index,
            "profile": index % PROFILE_COUNT,
            "source_hex": @lexcheck.hex(bytes),
            "reduced": reduced,
            "failure": "\{Repr(error)}",
          } : Json).stringify(),
      )
    }
  }
  @frontend.bytes_checksum(bytes)
}

///|
fn run_range(suite : String, start : Int32, count : Int32) -> Json raise {
  assert_true(start >= 0 && count >= 1 && start <= 1_000_000 - count)
  let mut checksum = 0xcbf29ce484222325UL
  for index in start..<(start + count) {
    checksum = (checksum ^ run_case(suite, index)) * 0x100000001b3UL
  }
  {
    "backend": "native",
    "suite": suite,
    "start": start,
    "count": count,
    "input_checksum": checksum.to_string(),
  }
}

///|
async fn main {
  match @env.args()[1:] {
    ["suite", suite, start, count] =>
      println(
        run_range(suite, @string.parse_int(start), @string.parse_int(count)).stringify(),
      )
    ["replay-raw", path, index] => {
      replay_raw(@fs.read_file(path).binary(), @string.parse_int(index))
      println("Passed raw replay")
    }
    ["measure", suite, index, policy] =>
      println(
        measure_abnormal(
          abnormal_fixture(suite, @string.parse_int(index), policy),
        ).stringify(),
      )
    ["memory", suite, index, policy] =>
      measure_retained(
        abnormal_fixture(suite, @string.parse_int(index), policy),
      )
    _ =>
      abort(
        "js_fuzz_main suite <grammar|recovery|depth|raw> <start> <count> | replay-raw <path> <index> | <measure|memory> <recovery|depth|raw> <index> <off|on>",
      )
  }
}

///|
test "native JS fuzz inputs are deterministic at profile and family boundaries" {
  for
    index in [
      0,
      PROFILE_COUNT - 1,
      PROFILE_COUNT,
      4 * PROFILE_COUNT,
      13 * PROFILE_COUNT + 10,
    ] {
    assert_eq(raw_input(index), raw_input(index))
    ignore(run_case("grammar", index))
    ignore(run_case("recovery", index))
    ignore(run_case("depth", index))
    ignore(run_case("raw", index))
  }
}

///|
test "resource-stop checks accept retained prefixes and earlier lexical diagnostics" {
  ignore(run_case("depth", 72))
  replay_raw(b"\xcf=", 288)
}
