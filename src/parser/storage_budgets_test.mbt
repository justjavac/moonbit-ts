///|
fn checked_storage_stop(
  result : @parser.ParseResult,
  code : @diagnostics.Code,
) -> Unit raise {
  assert_true(result.has_errors())
  assert_true(result.diagnostics().any(issue => issue.code == code))
  assert_false(result.diagnostics().any(issue => issue.code == InvalidAst))
  assert_eq(result.tree.node_count(), 1)
  assert_eq(result.tree.extras_count(), 0)
  assert_eq(result.tree.child_count(result.tree.root()), 0)
  assert_eq(result.tree.flags(result.tree.root()), @ast.RECOVERED)
  for issue in result.diagnostics() {
    assert_true(result.source().slice(issue.span) is Some(_))
  }
  result.tree.validate()
}

///|
test "actual JS child and payload words obey exact extras limits across all parser families" {
  let cases : Array[Bytes] = [
    b"a;", b"for(let a=1;a;a--){}", b"function f({a},b=1,...c){return a;}", b"function* f(a){yield* a;}",
    b"class C{#x=1;get x(){return this.#x;}static{let a=1;}}", b"import d,{x as y} from 'm' with {type:'json'};export{y};",
    b"const f=async(a=1)=>{return a;};", b"let [a,,...b]=x;({p:a=1,...b}=x);", b"let r=/[[a]--[b]]/v;tag`x${[a,b]}`;",
    b"try{throw x;}catch({a}){a;}finally{debugger;}",
  ]
  let mut checks = 0
  for bytes in cases {
    let source = input(bytes)
    for preserve_parens in [false, true] {
      for collect in [false, true] {
        let comments : @lexer.CommentPolicy = if collect {
          Collect
        } else {
          Skip
        }
        let complete = @parser.parse(
          source,
          lang=JavaScript,
          preserve_parens~,
          comments~,
          tokens=collect,
        )
        assert_false(
          complete.has_errors(),
          msg="\{Repr(bytes)} \{Repr(complete.diagnostics())}",
        )
        let nodes = complete.tree.node_count()
        let words = complete.tree.extras_count()
        assert_true(words > 0)
        let exact = @parser.parse(
          source,
          lang=JavaScript,
          preserve_parens~,
          comments~,
          tokens=collect,
          max_nodes=nodes,
          max_extras=words,
        )
        assert_false(
          exact.has_errors(),
          msg="\{Repr(bytes)} \{Repr(exact.diagnostics())}",
        )
        assert_eq(mode_signature(exact.tree), mode_signature(complete.tree))
        let low = @parser.parse(
          source,
          lang=JavaScript,
          preserve_parens~,
          comments~,
          tokens=collect,
          max_extras=words - 1,
        )
        checked_storage_stop(low, NodeBudgetExceeded)
        assert_eq(complete.source().bytes(), bytes[:])
        complete.tree.validate()
        checks += 1
      }
    }
  }
  assert_eq(checks, 40)
  println(
    "budget-extras full-families=10 exact-and-below=40 unchanged-old-trees=40",
  )
}

///|
test "the scratch limit includes nested arrays template quasis and scalar rejection slots" {
  let cases : Array[(Bytes, Int32)] = [
    (b"a;", 1),
    (b"f(a,[b,c]);", 3),
    (b"f(a,tag`x${[b,c]}`);", 4),
    (b"async(a=1);", 9),
  ]
  let mut checks = 0
  for (bytes, minimum) in cases {
    for preserve_parens in [false, true] {
      for collect in [false, true] {
        let source = input(bytes)
        let comments : @lexer.CommentPolicy = if collect {
          Collect
        } else {
          Skip
        }
        let limited = @parser.parse(
          source,
          lang=JavaScript,
          source_type=Script,
          preserve_parens~,
          comments~,
          tokens=collect,
          max_scratch=minimum - 1,
        )
        checked_storage_stop(limited, ScratchBudgetExceeded)
        let issue = limited
          .diagnostics()
          .filter(issue => issue.code == ScratchBudgetExceeded)[0]
        assert_eq(
          issue.parameters(),
          [@diagnostics.Parameter::Number(minimum - 1)][:],
        )
        let exact = @parser.parse(
          source,
          lang=JavaScript,
          source_type=Script,
          preserve_parens~,
          comments~,
          tokens=collect,
          max_scratch=minimum,
        )
        assert_false(
          exact.has_errors(),
          msg="\{Repr(bytes)} \{Repr(exact.diagnostics())}",
        )
        exact.tree.validate()
        checks += 1
      }
    }
  }
  assert_eq(checks, 16)
  println("budget-scratch nested-and-cache-cases=4 exact-and-below=16")
}

///|
test "zero storage permits a real empty program and invalid limits stop before lexical work" {
  for collect in [false, true] {
    let empty = @parser.parse(
      input(b""),
      lang=JavaScript,
      max_nodes=1,
      max_extras=0,
      max_scratch=0,
      max_work=1,
      max_depth=1,
      tokens=collect,
    )
    assert_false(empty.has_errors())
    assert_eq(empty.tree.node_count(), 1)
    assert_eq(empty.tree.extras_count(), 0)
    assert_eq(empty.tree.flags(empty.tree.root()), 0U)
    empty.tree.validate()
  }
  let source = input(b"/*\xff")
  for value in [-1, 0x10000000, 0x7fffffff] {
    let scratch = @parser.parse(
      source,
      lang=JavaScript,
      max_scratch=value,
      tokens=true,
    )
    checked_storage_stop(scratch, ScratchBudgetExceeded)
    assert_eq(scratch.diagnostics().length(), 1)
    assert_eq(scratch.tokens().length(), 0)
    assert_eq(scratch.comments().length(), 0)
  }
  for value in [-1, 0x20000000, 0x7fffffff] {
    let extras = @parser.parse(
      source,
      lang=JavaScript,
      max_extras=value,
      tokens=true,
    )
    checked_storage_stop(extras, NodeBudgetExceeded)
    assert_eq(extras.diagnostics().length(), 1)
    assert_eq(extras.tokens().length(), 0)
    assert_eq(extras.comments().length(), 0)
  }
  let nodes = @parser.parse(
    source,
    lang=JavaScript,
    max_nodes=0x10000000,
    tokens=true,
  )
  checked_storage_stop(nodes, NodeBudgetExceeded)
  assert_eq(nodes.tokens().length(), 0)
  println("budget-admission empty-zero=2 invalid-limits-before-scan=7")
}

///|
test "every storage and work stop preserves prior trees tables decoded text and source references" {
  let source = input(
    @utf8.encode(
      "/*π😀*/function f(\\u0061=1){return a;}let r=/(?<n>a)\\k<n>/u;",
    ),
  )
  let old = @parser.parse(source, lang=JavaScript, tokens=true)
  assert_false(old.has_errors())
  let signature = mode_signature(old.tree)
  let tokens = old.tokens().to_owned()
  let comments = old.comments().to_owned()
  let escaped = tokens.filter(token => {
      token.kind == Identifier && (token.flags & @lexer.HAS_ESCAPE) != 0U
    })[0]
  let decoded = escaped.identifier_text(source)
  assert_eq(decoded, b"a"[:])
  let id = @ast.NodeId::from_index(1).unwrap()
  let reference = @ast.NodeRef(source, id)
  assert_eq(old.tree.resolve(reference), Some(id))
  let failures : Array[(@parser.ParseResult, @diagnostics.Code)] = [
    (
      @parser.parse(source, lang=JavaScript, max_nodes=0, tokens=true),
      NodeBudgetExceeded,
    ),
    (
      @parser.parse(source, lang=JavaScript, max_nodes=3, tokens=true),
      NodeBudgetExceeded,
    ),
    (
      @parser.parse(source, lang=JavaScript, max_extras=0, tokens=true),
      NodeBudgetExceeded,
    ),
    (
      @parser.parse(source, lang=JavaScript, max_scratch=0, tokens=true),
      ScratchBudgetExceeded,
    ),
    (
      @parser.parse(
        source,
        lang=JavaScript,
        max_work=source.length(),
        tokens=true,
      ),
      WorkBudgetExceeded,
    ),
    (
      @parser.parse(source, lang=JavaScript, max_depth=1, tokens=true),
      WorkBudgetExceeded,
    ),
  ]
  for (failure, code) in failures {
    checked_storage_stop(failure, code)
    assert_eq(failure.source().bytes(), source.bytes())
    assert_eq(old.tokens(), tokens[:])
    assert_eq(old.comments(), comments[:])
    assert_eq(mode_signature(old.tree), signature)
    assert_eq(old.tree.resolve(reference), Some(id))
    assert_eq(failure.tree.resolve(reference), None)
    assert_eq(decoded, b"a"[:])
    let revised = source.revise(b"let newer=2;").unwrap()
    let current = @parser.parse(revised, lang=JavaScript)
    assert_false(current.has_errors())
    assert_eq(current.tree.resolve(reference), None)
    assert_eq(decoded, b"a"[:])
    old.tree.validate()
  }
  println(
    "budget-owning stops=6 old-tree-token-comment-text-reference-checks=6 revised-generations=6",
  )
}
