///|
async fn write_engine_case(
  rows : Array[Json],
  source : Bytes,
  label : String,
  profile : Int32,
  module_accepts : Bool,
  script_accepts : Bool,
  commonjs_accepts : Bool,
) -> Unit {
  let path = "_build/p2-05-05-engine-input-\{rows.length()}.js"
  if @fs.exists(path) {
    assert_eq(@fs.read_file(path).binary(), source)
  } else {
    @fs.write_file(path, source, create_mode=CreateNew)
  }
  rows.push({
    "path": path,
    "complete_source": @utf8.decode(source),
    "label": label,
    "profile": profile,
    "standard_reference": profile == 0,
    "module": module_accepts,
    "script": script_accepts,
    "commonjs": commonjs_accepts,
  })
}

///|
/// Export whole independently modeled inputs; VM compilation never runs them.
async fn export_engine_cases(path : String) -> Unit {
  assert_false(@fs.exists(path))
  let rows : Array[Json] = []
  let cases = @modulemodel.generate_mixed(5205UL)
  let mut standard = 0
  let mut proposals = 0
  for case in cases {
    if case.profile == 0 &&
      case.variant == (case.import_family + case.export_family) % 5 {
      write_engine_case(
        rows,
        case.source,
        "mixed-\{case.import_family}-\{case.export_family}-\{case.variant}",
        0,
        true,
        false,
        false,
      )
      standard += 1
    } else if case.profile != 0 &&
      case.import_family == 0 &&
      case.export_family == 0 {
      write_engine_case(
        rows,
        case.source,
        "proposal-\{case.profile}-\{case.variant}",
        case.profile,
        true,
        false,
        false,
      )
      proposals += 1
    }
  }
  assert_eq(standard, 9 * 14)
  assert_eq(proposals, 10)
  let islands : Array[(String, Bool, Bool, Bool)] = [
    (
      "function f(a=()=>import(new.target)){return ()=>import('m');}async function* g(){yield await import('m');}class C extends Base{field=import(new.target);static{import('s');}method(){return ()=>import(super.value);}}",
      true, true, true,
    ),
    (
      "const arrow=()=>import.meta;class C{field=import.meta;static{import.meta;}}",
      true, false, false,
    ),
    (
      "await import('m');for await(const x of import('n')){import('b');}", true,
      false, false,
    ),
    ("return import('m');new.target;", false, false, true),
    ("class C{field=()=>await import('m');}", false, false, false),
    (
      "async function f(a=import(await x)){}function* g(a=import(yield x)){}", false,
      false, false,
    ),
    (
      "function f(){import x from 'm';}class C{static{export * from 'm';}}", false,
      false, false,
    ),
    (
      "import data from 'm';export default function(){return ()=>import.meta;}import(...args);",
      false, false, false,
    ),
  ]
  for
    index, (source, module_accepts, script_accepts, commonjs_accepts) in islands {
    write_engine_case(
      rows,
      @utf8.encode(source),
      "complete-island-\{index}",
      0,
      module_accepts,
      script_accepts,
      commonjs_accepts,
    )
    standard += 1
  }
  for import_family in 0..<9 {
    let source = @utf8.decode(cases[import_family * 14 * 5 * 3].source) +
      "\nimport();\n"
    write_engine_case(
      rows,
      @utf8.encode(source),
      "mixed-negative-import-\{import_family}",
      0,
      false,
      false,
      false,
    )
    standard += 1
  }
  let report : Json = {
    "task": "P2-05.05",
    "backend": "native",
    "standard_complete_sources": standard,
    "proposal_complete_sources": proposals,
    "records": rows,
    "boundary": "126 whole independent family combinations, eight complete context inputs and nine whole mixed negative inputs. Ten proposal programs are separate support probes. Expectations are grammar-owned and not derived from native parser outputs; no source slicing or execution.",
  }
  @fs.write_file(path, report.stringify(indent=2), create_mode=CreateNew)
  println(
    "mixed-module-engine-inputs standard=\{standard} proposals=\{proposals} complete-files=\{rows.length()}",
  )
}
