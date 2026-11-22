///|
/// Preserve a failing byte input and any bounded automatic reduction in stdout.
fn failure_report(
  seed : UInt32,
  index : Int32,
  bytes : BytesView,
  failure : @lexcheck.Failure,
  raw~ : Bool,
  bulk~ : @lexer.BulkPolicy = Scalar,
) -> Unit {
  let reduced : Json = if raw {
    let result = @lexcheck.minimize(bytes, candidate => {
      @lexcheck.verify_raw(candidate, seed, bulk~) is Some(_)
    })
    {
      "source_hex": @lexcheck.hex(result.bytes),
      "attempts": result.attempts,
      "byte_deletion_one_minimal": result.one_minimal,
    }
  } else {
    @json.null
  }
  let report : Json = {
    "schema_version": 1,
    "backend": "native",
    "bulk_policy": if bulk == Scalar {
      "Scalar"
    } else {
      "Simd"
    },
    "failures": 1,
    "seed": seed.to_string(),
    "case": index,
    "failure": @json.to_json(failure),
    "source_hex": @lexcheck.hex(bytes),
    "reduced": reduced,
  }
  println(report.stringify())
  @env.exit(1)
}

///|
/// Execute fixed and generated independent oracles plus raw metamorphic fuzz.
fn suite(
  grammar_count : Int32,
  mutation_count : Int32,
  bulk : @lexer.BulkPolicy,
) -> Json {
  let fixed = @lexcheck.fixed_fixtures()
  let mut token_checks = 0
  for fixture in fixed {
    for peek in [false, true] {
      if @lexcheck.verify_fixture(fixture, peek~, bulk~) is Some(failure) {
        failure_report(0U, 0, fixture.bytes, failure, raw=false, bulk~)
      }
      token_checks += fixture.expected.length()
    }
  }
  let stamp = @bench.monotonic_clock_start()
  let runs : Array[Json] = []
  for seed in [1U, 0x5eed1234U, 0xdeadbeefU] {
    let mut grammar_tokens = 0
    let mut checksum = 14695981039346656037UL
    for index in 0..<grammar_count {
      let fixture = @lexcheck.generated_fixture(seed, index)
      if @lexcheck.verify_fixture(fixture, peek=index % 2 == 0, bulk~)
        is Some(failure) {
        failure_report(seed, index, fixture.bytes, failure, raw=false, bulk~)
      }
      grammar_tokens += fixture.expected.length()
      for byte in fixture.bytes {
        checksum = (checksum ^ byte.to_uint64()) * 1099511628211UL
      }
    }
    for index in 0..<mutation_count {
      let bytes = @lexcheck.mutated_bytes(seed, index)
      let lexical_seed = seed ^ index.reinterpret_as_uint()
      if @lexcheck.verify_raw(bytes, lexical_seed, bulk~) is Some(failure) {
        failure_report(lexical_seed, index, bytes, failure, raw=true, bulk~)
      }
      for byte in bytes {
        checksum = (checksum ^ byte.to_uint64()) * 1099511628211UL
      }
    }
    runs.push({
      "seed": seed.to_string(),
      "grammar_cases": grammar_count,
      "grammar_tokens": grammar_tokens,
      "mutation_cases": mutation_count,
      "input_fnv1a64": checksum.to_string(),
      "failures": 0,
    })
  }
  let elapsed = @bench.monotonic_clock_end(stamp)
  {
    "schema_version": 1,
    "backend": "native",
    "mode": "suite",
    "bulk_policy": if bulk == Scalar {
      "Scalar"
    } else {
      "Simd"
    },
    "fixed_cases": fixed.length(),
    "fixed_token_checks": token_checks,
    "fixed_traces": fixed.map(fixture => @lexcheck.fixture_json(fixture)),
    "runs": runs,
    "failures": 0,
    "elapsed_microseconds": elapsed,
    "boundary": "native correctness driver time includes fixture construction, value checks, fuzz and reductions; this is not lexer throughput",
    "oracle_boundary": "pinned independent Yuku token snapshots + ECMA/JSX lexical productions; no dynamic Yuku/TypeScript runtime comparison; raw mutations verify metamorphic properties",
  }
}

///|
fn main raise {
  guard @env.args()[1:] is [mode, first, second, .. options] else {
    abort(
      "lexcheck_main suite <grammar> <mutation> [simd] | replay <seed> <hex> [simd]",
    )
  }
  let bulk : @lexer.BulkPolicy = match options {
    [] => Scalar
    ["simd"] => Simd
    _ => abort("unknown bulk policy")
  }
  match mode {
    "suite" => {
      let grammar = @string.parse_int(first)
      let mutation = @string.parse_int(second)
      if grammar < 1 || grammar > 100_000 || mutation < 1 || mutation > 100_000 {
        abort("fuzz count out of range")
      }
      println(suite(grammar, mutation, bulk).stringify())
    }
    "replay" => {
      let seed = @string.parse_uint(first)
      let bytes = @lexcheck.unhex(second).unwrap()
      if @lexcheck.verify_raw(bytes, seed, bulk~) is Some(failure) {
        failure_report(seed, 0, bytes, failure, raw=true, bulk~)
      }
      let report : Json = {
        "schema_version": 1,
        "backend": "native",
        "seed": seed.to_string(),
        "source_hex": second,
        "bulk_policy": if bulk == Scalar {
          "Scalar"
        } else {
          "Simd"
        },
        "failures": 0,
      }
      println(report.stringify())
    }
    _ =>
      abort(
        "lexcheck_main suite <grammar-count> <mutation-count> | replay <lexical-seed> <hex>",
      )
  }
}
