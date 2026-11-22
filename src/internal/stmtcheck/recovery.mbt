///|
/// Verify fixed specification/local-diagnostic failures retain a later anchor.
pub fn fixed_recovery() -> Int32 raise {
  let cases : Array[(String, @ts.Code)] = [
    ("}debugger;", UnexpectedToken),
    ("{a b;debugger;", ExpectedToken),
    ("const x;debugger;", MissingInitializer),
    ("var ,x;debugger;", InvalidBindingIdentifier),
    ("for(const x;;);debugger;", MissingInitializer),
    ("for(var x=0 of xs);debugger;", InvalidForHead),
    ("for(var x,y in xs);debugger;", InvalidForHead),
    ("for(x of a,b);debugger;", ExpectedToken),
    ("if(x)else debugger;", ExpectedToken),
    ("while(x)const y=0;debugger;", UnexpectedToken),
    ("switch(x){default:;default:;}debugger;", DuplicateDefault),
    ("switch(x){case 0:if(x)case 1:;}debugger;", ExpectedToken),
    ("try{}debugger;", InvalidTry),
    ("try{}catch(e)finally{}debugger;", ExpectedToken),
    ("try{}finally{}catch(e){}debugger;", InvalidTry),
    ("try{}catch(){}debugger;", InvalidBindingIdentifier),
    ("throw\nx;debugger;", LineTerminatorAfterThrow),
    ("break;debugger;", InvalidJumpTarget),
    ("continue;debugger;", InvalidJumpTarget),
    ("L:{continue L;}debugger;", InvalidJumpTarget),
    ("L:L:;debugger;", DuplicateLabel),
    ("'use strict';with(x);debugger;", StrictWith),
    ("'use strict';var eval;debugger;", InvalidBindingIdentifier),
    ("function f(a,a){'use strict';}debugger;", DuplicateParameter),
    ("'\\1';'use strict';debugger;", InvalidStringEscape),
    ("'use strict';if(x)function f(){}debugger;", UnexpectedToken),
    ("function f(){for await(x of xs);}debugger;", InvalidForHead),
    ("using r=x;debugger;", ExpectedToken),
    ("throw;debugger;", ExpectedExpression),
    ("try{}catch(e,other){}debugger;", ExpectedToken),
    ("for(;);debugger;", ExpectedToken),
    ("if(x)let y;debugger;", UnexpectedToken),
  ]
  let goals : Array[@ts.SourceType] = [Script, Module, CommonJs]
  let mut checked = 0
  for (text, code) in cases {
    let source = @ts.SourceText(
      @utf8.encode(text),
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    for goal in goals {
      for preserve in [false, true] {
        for collect in [false, true] {
          for tokens in [false, true] {
            let result = @ts.parse(
              source,
              lang=JavaScript,
              source_type=goal,
              preserve_parens=preserve,
              comments=if collect { Collect } else { Skip },
              tokens~,
            )
            assert_true(result.has_errors(), msg=text)
            assert_true(
              result.diagnostics().any(diagnostic => diagnostic.code == code),
              msg="\{text} expected \{Repr(code)} got \{Repr(result.diagnostics())}",
            )
            assert_false(
              result
              .diagnostics()
              .any(diagnostic => diagnostic.code == InvalidAst),
              msg=text,
            )
            result.tree.validate()
            let mut anchor = false
            for index in 0..<result.tree.node_count() {
              if result.tree.kind(@ts.NodeId::from_index(index).unwrap()) ==
                DebuggerStatement {
                anchor = true
              }
            }
            assert_true(anchor, msg="recovery lost debugger anchor: " + text)
            for diagnostic in result.diagnostics() {
              assert_true(source.slice(diagnostic.span) is Some(_))
            }
            assert_eq(result.source().bytes(), source.bytes())
            checked += 1
          }
        }
      }
    }
  }
  checked
}
