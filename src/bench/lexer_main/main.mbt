///|
fn bulk(name : String) -> @native.BulkPolicy {
  match name {
    "scalar" => Scalar
    "simd" => Simd
    _ => abort("invalid bulk policy")
  }
}

///|
fn comments(name : String) -> @native.CommentPolicy {
  match name {
    "collect" => Collect
    "skip" => Skip
    _ => abort("invalid comment policy")
  }
}

///|
fn capacity(name : String) -> @lexer.Capacity {
  match name {
    "dynamic" => Dynamic
    "hint" => Hint
    "exact" => Exact
    _ => abort("invalid capacity policy")
  }
}

///|
fn access(name : String) -> @lexer.Access {
  match name {
    "next" => Next
    "peek" => Peek
    "rescan" => Rescan
    _ => abort("invalid token access")
  }
}

///|
async fn main {
  match @env.args()[1:] {
    [
      "scan",
      id,
      comment_policy,
      tokens,
      bulk_policy,
      capacity_policy,
      access_policy,
    ] => {
      let fixture = @lexer.Fixture::load(id)
      let comments = comments(comment_policy)
      let tokens = tokens == "on"
      let bulk = bulk(bulk_policy)
      let capacity = capacity(capacity_policy)
      let access = access(access_policy)
      let operation = () => {
        @lexer.run(fixture, comments~, tokens~, bulk~, capacity~, access~)
      }
      let baseline = operation()
      @lexer.verify(fixture, baseline, tokens, comments)
      let core = @support.measure(
        "complete-scan-core-retained",
        operation,
        output => {
          try! @lexer.verify(fixture, output, tokens, comments)
          output.checksum
        },
        samples=100,
      ).unwrap()
      let full = @support.measure(
        "complete-scan-consume-release",
        () => operation().checksum,
        value => { return value },
        samples=100,
      ).unwrap()
      let report : Json = {
        "schema_version": 1,
        "backend": "native",
        "mode": "scan",
        "id": id,
        "source_path": fixture.path,
        "source_sha256": fixture.sha256,
        "source_bytes": fixture.source.length(),
        "planned_tokens": fixture.goals.length(),
        "planned_comments": fixture.comments.length(),
        "comments": comment_policy,
        "tokens": tokens,
        "bulk": bulk_policy,
        "capacity": capacity_policy,
        "access": access_policy,
        "profile": @json.to_json(
          @lexer.profile(fixture, bulk, tokens, comments, capacity),
        ),
        "measurements": @json.to_json([core, full]),
        "boundary": "native complete source scan with supplied lexical goals, UTF-8 consumed validation, optional tables and token-result checksum; input loading/goal-plan construction outside timing. Core retains scanner, full includes release. Untimed capacity observations are not allocator counters.",
      }
      println(report.stringify())
    }
    ["values", id, bulk_policy] => {
      let fixture = @lexer.Fixture::load(id)
      let bulk = bulk(bulk_policy)
      let store = @native.CookedStore(fixture.source)
      let expected = @lexer.decode(fixture, store)
      let slots = store.token_count()
      let values = store.value_count()
      let cold = @support.measure(
        "requested-values-cold-store-release",
        () => {
          let store = @native.CookedStore(fixture.source)
          try! @lexer.decode(fixture, store)
        },
        value => { return value },
        samples=100,
      ).unwrap()
      let hit = @support.measure(
        "requested-values-cache-hit",
        () => try! @lexer.decode(fixture, store),
        value => { return value },
        samples=100,
      ).unwrap()
      let full = @support.measure(
        "scan-requested-values-consume-release",
        () => {
          let output = @lexer.run(fixture, tokens=true, bulk~)
          let store = @native.CookedStore(fixture.source)
          output.checksum ^ (try! @lexer.decode(fixture, store))
        },
        value => { return value },
        samples=100,
      ).unwrap()
      assert_eq(cold.checksum, expected)
      assert_eq(hit.checksum, expected)
      assert_eq(store.token_count(), slots)
      assert_eq(store.value_count(), values)
      let report : Json = {
        "schema_version": 1,
        "backend": "native",
        "mode": "values",
        "id": id,
        "source_sha256": fixture.sha256,
        "source_bytes": fixture.source.length(),
        "bulk": bulk_policy,
        "cache_slots": slots,
        "unique_values": values,
        "measurements": @json.to_json([cold, hit, full]),
        "boundary": "all actual string/template/JSX requests and escaped-name/regexp parts; cache-hit mode still includes uncached name/regexp validation and result reads; cold store includes decode/intern/release. Source/tokens preloaded except full scan mode.",
      }
      println(report.stringify())
    }
    _ =>
      abort(
        "lexer_main scan <id> <collect|skip> <on|off> <scalar|simd> <dynamic|hint|exact> <next|peek|rescan> | values <id> <scalar|simd>",
      )
  }
}
