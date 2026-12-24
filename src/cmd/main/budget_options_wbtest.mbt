///|
test "both native frontend commands accept the five explicit resource budgets" {
  for mode in [Parse, Print, Strip] {
    let defaults = options(mode, ["input.js"])
    assert_eq(defaults.max_nodes, 1_000_000)
    assert_eq(defaults.max_extras, 4_000_000)
    assert_eq(defaults.max_scratch, 1_000_000)
    assert_eq(defaults.max_work, 10_000_000)
    assert_eq(defaults.max_depth, 128)
    let selected = options(mode, [
      "input.js", "--max-nodes", "7", "--max-extras", "13", "--max-scratch", "19",
      "--max-work", "31", "--max-depth", "255",
    ])
    assert_eq(selected.max_nodes, 7)
    assert_eq(selected.max_extras, 13)
    assert_eq(selected.max_scratch, 19)
    assert_eq(selected.max_work, 31)
    assert_eq(selected.max_depth, 255)
    let zero = options(mode, [
      "input.js", "--max-nodes", "0", "--max-extras", "0", "--max-scratch", "0",
      "--max-work", "0", "--max-depth", "0",
    ])
    assert_eq(
      zero.max_nodes +
      zero.max_extras +
      zero.max_scratch +
      zero.max_work +
      zero.max_depth,
      0,
    )
  }
  assert_true(usage().contains("--max-extras n --max-scratch n"))
  println("budget-cli commands=3 defaults-selected-zero=9")
}

///|
test "native budget flags reject missing malformed negative and unrepresentable values" {
  let mut checks = 0
  for
    option in [
      "--max-nodes", "--max-extras", "--max-scratch", "--max-work", "--max-depth",
    ] {
    for mode in [Parse, Print, Strip] {
      try options(mode, ["not-opened.js", option]) catch {
        Usage(message) => assert_eq(message, "Missing value for \{option}.")
      } noraise {
        _ => fail("missing budget accepted")
      }
      checks += 1
      for value in ["-1", "nan", "2.5", "2147483648", "0x10"] {
        try options(mode, ["not-opened.js", option, value]) catch {
          Usage(_) => ()
        } noraise {
          _ => fail("invalid budget accepted: \{option}=\{value}")
        }
        checks += 1
      }
    }
  }
  for
    (option, value) in [
      ("--max-nodes", "268435456"),
      ("--max-extras", "536870912"),
      ("--max-scratch", "268435456"),
    ] {
    try options(Parse, ["not-opened.js", option, value]) catch {
      Usage(_) => ()
    } noraise {
      _ => fail("native storage range overflow accepted")
    }
    checks += 1
  }
  assert_eq(checks, 93)
  println("budget-cli malformed-and-range-checks=\{checks}")
}
