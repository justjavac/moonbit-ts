///|
test "binding and assignment grammar matrices agree across goals parens and tables" {
  let valid : Array[Bytes] = [
    b"[a,b=1,...rest]=source;", b"({a,b:c=1,[key]:d,...rest}=source);", b"[,,[a],{b}]=source;",
    b"[target.x,...target.rest]=source;", b"var []=x;let {}=x;const [...rest]=x;",
    b"var [a=1,...{b}]=x;", b"let [,,]=x;", b"const {a,b:c,d=1,[k]:value,...r}=x;",
    b"const {'x':a,1:b,0n:c}=x;", b"[(a),...(obj.x)]=xs;", b"({a:(target.x)}=source);",
    b"({a:(b)=1}=src);", b"({__proto__:a,'__proto__':b}=x);", b"let {a=b in c}=d;",
    b"[a=({key:x}),b=(a in y)]=z;", b"for([a=b in c]=source;;);", b"let {\\u0061=b,k:\\u0063,...\\u0072}=d;",
    b"var {eval:x}=d;", b"[eval.x]=x;", b"[...[a=1,,...rest]]=source;", b"try{}catch([e,...r]){e;}try{}catch({message:msg}){msg;}",
    b"/* lead */let {a=1,/* gap */b:[c,...rest]}=input;\r\n",
  ]
  let invalid : Array[(Bytes, @diagnostics.Code)] = [
    (b"[...rest,]=x;", InvalidAssignmentTarget),
    (b"[...rest,a]=x;", InvalidAssignmentTarget),
    (b"[...rest=1]=x;", InvalidAssignmentTarget),
    (b"({...rest,}=x);", InvalidAssignmentTarget),
    (b"({...rest,a}=x);", InvalidAssignmentTarget),
    (b"({...[a]}=x);", InvalidAssignmentTarget),
    (b"let {...{a}}=x;", InvalidBindingIdentifier),
    (b"const {a:obj.x}=y;", InvalidBindingIdentifier),
    (b"let [(a)]=x;", InvalidBindingIdentifier),
    (b"let [([a])]=x;", InvalidBindingIdentifier),
    (b"let {a:([b])}=x;", InvalidBindingIdentifier),
    (b"([a])=x;", InvalidAssignmentTarget),
    (b"({a})=x;", InvalidAssignmentTarget),
    (b"[([a])]=x;", InvalidAssignmentTarget),
    (b"[(a=1)]=x;", InvalidAssignmentTarget),
    (b"[{a:(b+c)}]=x;", InvalidAssignmentTarget),
    (b"[a+b]=x;", InvalidAssignmentTarget),
    (b"[call()]=x;", InvalidAssignmentTarget),
    (b"[target?.x]=x;", InvalidAssignmentTarget),
    (b"({a:obj?.x}=x);", InvalidAssignmentTarget),
    (b"[a]+=x;", InvalidAssignmentTarget),
    (b"({a})+=x;", InvalidAssignmentTarget),
    (b"[a*=1]=x;", InvalidAssignmentTarget),
    (b"({a:b+=1}=x);", InvalidAssignmentTarget),
    (b"({a=1});", InvalidObjectProperty),
    (b"let [a];", MissingInitializer),
    (b"var {a};", MissingInitializer),
    (b"const {a};", MissingInitializer),
    (b"let {a:let}=x;", InvalidBindingIdentifier),
    (b"'use strict';[eval]=x;", InvalidAssignmentTarget),
    (b"'use strict';let {a:arguments}=x;", InvalidBindingIdentifier),
    (b"[a={b=1}]=x;", InvalidObjectProperty),
    (b"let [...rest=1]=x;", InvalidBindingIdentifier),
    (b"[1]=x;", InvalidAssignmentTarget),
  ]
  let goals : Array[@parser.SourceType] = [Script, Module, CommonJs]
  for goal in goals {
    for preserve in [false, true] {
      for collect in [false, true] {
        for tokens in [false, true] {
          for bytes in valid {
            let result = @parser.parse(
              input(bytes),
              lang=JavaScript,
              source_type=goal,
              preserve_parens=preserve,
              comments=if collect { Collect } else { Skip },
              tokens~,
            )
            assert_false(
              result.has_errors(),
              msg="\{Repr(bytes)} \{Repr(result.diagnostics())}",
            )
            result.tree.validate()
          }
          for (bytes, code) in invalid {
            let result = @parser.parse(
              input(bytes),
              lang=JavaScript,
              source_type=goal,
              preserve_parens=preserve,
              comments=if collect { Collect } else { Skip },
              tokens~,
            )
            assert_true(result.has_errors(), msg="\{Repr(bytes)}")
            assert_false(
              result.diagnostics().any(d => d.code == InvalidAst),
              msg="\{Repr(bytes)} \{Repr(result.diagnostics())}",
            )
            assert_true(
              result.diagnostics().any(d => d.code == code),
              msg="\{Repr(bytes)} \{Repr(code)} \{Repr(result.diagnostics())}",
            )
            result.tree.validate()
            for diagnostic in result.diagnostics() {
              assert_true(result.source().slice(diagnostic.span) is Some(_))
            }
          }
        }
      }
    }
  }
}

///|
test "group origins retain identical diagnostic coordinates in both paren policies" {
  for
    bytes in [
      b"let [(a)]=x;", b"let [((a))]=x;", b"[([a])]=x;", b"[(a=1)]=x;", b"let {a:(obj.x)}=x;",
      b"({a})=x;",
    ] {
    let kept = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_type=Script,
      preserve_parens=true,
    )
    let omitted = @parser.parse(
      input(bytes),
      lang=JavaScript,
      source_type=Script,
      preserve_parens=false,
    )
    assert_true(kept.has_errors())
    assert_eq(
      omitted.diagnostics().length(),
      kept.diagnostics().length(),
      msg="\{Repr(bytes)}",
    )
    for index in 0..<kept.diagnostics().length() {
      assert_eq(
        omitted.diagnostics()[index].code,
        kept.diagnostics()[index].code,
      )
      assert_eq(
        omitted.diagnostics()[index].span,
        kept.diagnostics()[index].span,
        msg="\{Repr(bytes)}",
      )
    }
  }
}
