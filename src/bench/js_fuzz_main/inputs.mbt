///|
const PROFILE_COUNT : Int32 = 288

///|
priv struct ParseOptions {
  goal : @ts.SourceType
  resource_management : @ts.ResourceManagement
  source_phase : @ts.SourcePhaseImports
  deferred_imports : @ts.DeferredImports
  import_assertions : @ts.ImportAssertions
  retain : Bool
  preserve_parens : Bool
}

///|
fn options(index : Int32) -> ParseOptions {
  let profile = index % PROFILE_COUNT
  {
    goal: match profile % 3 {
      0 => Script
      1 => Module
      _ => CommonJs
    },
    resource_management: if profile / 3 % 2 == 0 {
      Disabled
    } else {
      Tc39V1
    },
    source_phase: match profile / 6 % 3 {
      0 => Disabled
      1 => Tc39V1
      _ => YukuV1
    },
    deferred_imports: if profile / 18 % 2 == 0 {
      Disabled
    } else {
      Tc39V1
    },
    import_assertions: if profile / 36 % 2 == 0 {
      Disabled
    } else {
      Legacy2021
    },
    retain: profile / 72 % 2 == 1,
    preserve_parens: profile / 144 == 1,
  }
}

///|
fn grammar_input(
  index : Int32,
  options : ParseOptions,
) -> (Bytes, @ts.NodeKind) {
  let family = index / PROFILE_COUNT % 14
  let n = index % 997
  let (subject, kind) : (String, @ts.NodeKind) = match family {
    0 => ("const [a,,...rest]=[\{n},1,2];", VariableStatement)
    1 =>
      ("function f({a=\{n}}={},...xs){return xs?.[0]??a;}", FunctionDeclaration)
    2 =>
      (
        "async function* f(it){for await(const x of it){yield await x;}}",
        FunctionDeclaration,
      )
    3 =>
      ("const f=async(a=/[a-z]/u)=>{return a.test('x');};", VariableStatement)
    4 =>
      (
        "class C extends Base{#x=\{n};constructor(){super();}get x(){return this.#x;}static{this.x=1;}}",
        ClassDeclaration,
      )
    5 =>
      ("const π={['x'](v){return super.x??v;},...other};", VariableStatement)
    6 =>
      (
        "const text=tag`π${/x/g.test('x')}${`😀${\{n}}`}`;",
        VariableStatement,
      )
    7 =>
      (
        "label: for(let i=0;i<\{n};i++){if(i===1)continue label;else break;}",
        LabeledStatement,
      )
    8 =>
      (
        "try{throw \{n};}catch({a}){switch(a){case 1:break;default:debugger;}}finally{}",
        TryStatement,
      )
    9 if options.goal == Module =>
      (
        "export { name as default } from 'mod' with {type:'json'};",
        ExportNamedDeclaration,
      )
    10 if options.goal == Module && options.source_phase != Disabled =>
      ("import source wasm from 'module';", ImportDeclaration)
    11 if options.goal == Module && options.deferred_imports != Disabled =>
      ("import defer * as deferredNs from 'module';", ImportDeclaration)
    12 if options.goal == Module && options.import_assertions != Disabled =>
      ("import data from 'file' assert {type:'json'};", ImportDeclaration)
    13 if options.resource_management != Disabled =>
      ("{using held=retain(\{n});}", Block)
    _ => ("const value=(\{n} + base) ** 2;", VariableStatement)
  }
  (@utf8.encode("/*π 😀*/\{subject}\nlet after=17;"), kind)
}

///|
fn recovery_input(index : Int32, options : ParseOptions) -> (Bytes, @ts.Code) {
  let family = index / PROFILE_COUNT % 8
  let (subject, expected) : (String, @ts.Code) = match family {
    0 => ("let item=;", ExpectedExpression)
    1 => ("class C { field = arguments; }", InvalidFieldArguments)
    2 => ("class C { static { return 1; } }", InvalidStaticReturn)
    3 => ("outer: for(;;){continue missing;break outer;}", InvalidJumpTarget)
    4 if options.goal == Module && options.source_phase == Disabled =>
      ("import source deferredModule from 'mod';", UnsupportedModuleExtension)
    5 if options.goal == Module && options.deferred_imports == Disabled =>
      (
        "import defer * as deferredModule from 'mod';",
        UnsupportedModuleExtension,
      )
    6 if options.goal == Module && options.import_assertions == Disabled =>
      (
        "import data from 'file' assert {type:'json'};",
        UnsupportedModuleExtension,
      )
    7 if options.resource_management != Disabled =>
      ("{ using held; }", MissingInitializer)
    _ => ("const r=/(?<name>a)\\k<missing>/u;", InvalidRegExpPattern)
  }
  (@utf8.encode("/*π 😀*/\{subject}\nlet after=17;"), expected)
}

///|
fn depth_input(index : Int32) -> Bytes {
  let scale = [160, 512, 2048][index / PROFILE_COUNT / 4 % 3]
  let subject = match index / PROFILE_COUNT % 4 {
    0 => "{".repeat(scale) + "debugger;" + "}".repeat(scale)
    1 => "let x=" + "[".repeat(scale) + "0" + "]".repeat(scale) + ";"
    2 => "let x=" + "(".repeat(scale) + "0" + ")".repeat(scale) + ";"
    _ => "let x=/" + "(?:".repeat(scale) + "a" + ")".repeat(scale) + "/u;"
  }
  @utf8.encode(subject)
}

///|
let mutation_seeds : ReadOnlyArray[String] = [
  "/*π😀*/function f(a,{b},...rest){return a+b+rest.length;} let after=17;", "async(a=/[a-z]/u,b=tag`x${1}`); let after=17;",
  "class C extends Base{#x=0;constructor(){super();}static{this.x=2;}get x(){return this.#x;}}",
  "export {x as default} from 'mod' with {type:'json'}; let after=17;", "import source x from 'm'; import defer * as ns from 'n'; import data from 'f' assert {type:'json'};",
  "async function* g(){for await(await using r of list){yield await r;}}", "try{throw [1,2]}catch([a,b]){switch(a){case 1:break;default:b++}}",
  "#!/bin/js\n<!-- html\nconst value = /(?<name>a)\\k<name>/u; let after=17;", "const π=0x12_34n; const s='\\uD800'; let after=17;",
  "const f = ({x = (a in b)}, ...ys) => tag`outer${`inner${ys[0]}`}`;",
]

///|
fn random_next(state : UInt64) -> UInt64 {
  let mixed = state ^ (state << 13)
  let mixed = mixed ^ (mixed >> 7)
  mixed ^ (mixed << 17)
}

///|
fn random_index(state : UInt64, limit : Int32) -> Int32 {
  (state % limit.to_uint64()).to_int()
}

///|
fn raw_input(index : Int32) -> Bytes {
  let mut state = random_next((index.to_uint64() + 1UL) * 0x9e3779b97f4a7c15UL)
  if index / PROFILE_COUNT % 4 == 0 {
    let output = @buffer.Buffer()
    for _ in 0..<random_index(state, 129) {
      state = random_next(state)
      output.write_byte(state.to_byte())
    }
    return output.to_bytes()
  }
  let mut input = @utf8.encode(
    mutation_seeds[random_index(state, mutation_seeds.length())],
  )
  for _ in 0..<(1 + random_index(state >> 8, 5)) {
    state = random_next(state)
    let offset = random_index(state, input.length() + 1)
    let width = 1 + random_index(state >> 16, 6)
    let end = (offset + width).min(input.length())
    let output = @buffer.Buffer()
    output.write_bytesview(input[:offset])
    match random_index(state >> 32, 5) {
      0 => output.write_bytesview(input[end:])
      1 => {
        output.write_byte((state >> 24).to_byte())
        output.write_bytesview(input[(offset + 1).min(input.length()):])
      }
      2 => {
        output.write_byte((state >> 24).to_byte())
        output.write_bytesview(input[offset:])
      }
      3 => {
        output.write_bytesview(input[offset:end])
        output.write_bytesview(input[offset:])
      }
      _ => ()
    }
    input = output.to_bytes()
  }
  input
}
