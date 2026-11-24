///|
fn name_test_engine() -> Engine raise {
  let source = @source.SourceText(
    b"x",
    file_id=@source.FileId::from_index(0).unwrap(),
  )
  let input = RegExpInput(source, { start: 0, end: 1, })
  let mut budget = @regexpbudget.Budget::new(100000, 1000, 1000)
  for _ in 0..<32 {
    budget = budget.capture()
  }
  {
    input,
    raw: input.raw(),
    budget,
    cursor: 0,
    pending: -1,
    pending_start: 0,
    has_names: true,
    peak: 0,
    names: None,
    current_path: 0,
    next_owner: 1,
  }
}

///|
test "canonical scalar buckets compare full names under forced hash collision" {
  let engine = name_test_engine()
  let store = NameStore::new()
  store.scalars.push(97U)
  let first = store.intern(engine, 0, 1UL)
  store.scalars.push(98U)
  let second = store.intern(engine, 1, 1UL)
  assert_true(first != second)
  store.scalars.push(97U)
  assert_eq(store.intern(engine, 2, 1UL), first)
  assert_eq(store.scalars.length(), 2)
  store.scalars.push(101U)
  store.scalars.push(769U)
  let decomposed = store.intern(engine, 2, 1UL)
  store.scalars.push(233U)
  let composed = store.intern(engine, 4, 1UL)
  assert_true(decomposed != composed)
  assert_eq(store.entries.length(), 4)
  println(
    "regexp-captures forced-hash-collision names=4 full-scalar-check=1 NFC-distinct=1 duplicate-pool-truncate=1",
  )
}

///|
fn model_might_both(
  left : ArrayView[(Int32, Int32)],
  right : ArrayView[(Int32, Int32)],
) -> Bool {
  for (left_owner, left_branch) in left {
    for (right_owner, right_branch) in right {
      if left_owner == right_owner && left_branch != right_branch {
        return false
      }
    }
  }
  true
}

///|
test "partition index matches an independent pairwise alternative model" {
  let mut comparisons = 0
  let mut registrations = 0
  for rotation in 0..<16 {
    for reverse in [false, true] {
      let engine = name_test_engine()
      let store = NameStore::new()
      let mut owner = 1
      let models : Map[Int32, Array[(Int32, Int32)]] = Map([])
      models.set(0, [(0, 0)])
      let root_second = store.alternative(engine, 0, -1, 1)
      models.set(root_second, [(0, 1)])
      let mut leaves = [0, root_second]
      for _ in 1..<4 {
        let next : Array[Int32] = []
        for parent in leaves {
          let group = owner
          owner += 1
          for branch in [0, 1] {
            let id = store.alternative(engine, group, parent, branch)
            let path = models.get(parent).unwrap().copy()
            path.push((group, branch))
            models.set(id, path)
            next.push(id)
          }
        }
        leaves = next
      }
      assert_eq(leaves.length(), 16)
      store.scalars.push(120U)
      let name = store.intern(engine, 0, 1UL)
      let accepted : Array[Int32] = []
      for index in 0..<leaves.length() {
        let position = (rotation + (if reverse { 15 - index } else { index })) %
          16
        let leaf = leaves[position]
        for previous in accepted {
          assert_false(
            model_might_both(
              models.get(previous).unwrap()[:],
              models.get(leaf).unwrap()[:],
            ),
          )
          comparisons += 1
        }
        store.register_capture(engine, name, { start: 0, end: 1, }, leaf)
        accepted.push(leaf)
        registrations += 1
      }
      assert_true(store.partitions.length() <= 31)
      let duplicate = leaves[0]
      assert_true(
        model_might_both(
          models.get(duplicate).unwrap()[:],
          models.get(duplicate).unwrap()[:],
        ),
      )
      try
        store.register_capture(engine, name, { start: 0, end: 1, }, duplicate)
      catch {
        Stop(Invalid, DuplicateName, span) =>
          assert_eq(span, { start: 0, end: 1, })
        _ => fail("wrong duplicate model failure")
      } noraise {
        _ => fail("coexisting duplicate path accepted")
      }
    }
  }
  assert_eq(registrations, 512)
  assert_eq(comparisons, 3840)
  println(
    "regexp-captures independent-path-model permutations=32 registrations=512 pair-comparisons=3840 duplicate-rejections=32 linear-node-bound=31",
  )
}
