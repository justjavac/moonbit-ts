///|
/// Core emit result keeps both actual AST and byte output alive after timing.
#valtype
priv struct Emitted {
  result : @ts.ParseResult
  output : Bytes
}

///|
#derive(ToJson)
struct Report {
  schema_version : Int32
  backend : String
  workload : String
  source_type : String
  resource_management : String
  source_phase : String
  deferred_imports : String
  import_assertions : String
  groups : Int32
  source_bytes : Int32
  nodes : Int32
  extras : Int32
  comments : String
  tokens : Bool
  node_reserved_payload_bytes : UInt64
  input_checksum : UInt64
  output_bytes : Int32
  measurements : Array[@support.Measurement]
}

///|
fn main raise {
  let args = @env.args()[1:]
  let (mode, args) = match args {
    ["primary", .. args] => ("primary", args)
    ["operators", .. args] => ("operators", args)
    ["postfix", .. args] => ("postfix", args)
    ["collections", .. args] => ("collections", args)
    ["templates", .. args] => ("templates", args)
    ["assignments", .. args] => ("assignments", args)
    ["expressions", .. args] => ("expressions", args)
    ["statements", .. args] => ("statements", args)
    ["declarations", .. args] => ("declarations", args)
    ["controls", .. args] => ("controls", args)
    ["clauses", .. args] => ("clauses", args)
    ["directives", .. args] => ("directives", args)
    ["local-parameters", .. args] => ("local-parameters", args)
    ["all-statements", .. args] => ("all-statements", args)
    ["patterns", .. args] => ("patterns", args)
    ["functions", .. args] => ("functions", args)
    ["arrows", .. args] => ("arrows", args)
    ["suspension", .. args] => ("suspension", args)
    ["methods", .. args] => ("methods", args)
    ["heads", .. args] => ("heads", args)
    ["all-functions", .. args] => ("all-functions", args)
    ["class-headers", .. args] => ("class-headers", args)
    ["class-fields", .. args] => ("class-fields", args)
    ["class-methods", .. args] => ("class-methods", args)
    ["class-static", .. args] => ("class-static", args)
    ["all-classes", .. args] => ("all-classes", args)
    ["root-goals", .. args] => ("root-goals", args)
    ["imports", .. args] => ("imports", args)
    ["exports", .. args] => ("exports", args)
    ["module-expressions", .. args] => ("module-expressions", args)
    ["modules", .. args] => ("modules", args)
    ["module-proposals", .. args] => ("module-proposals", args)
    _ => ("p0", args)
  }
  if args is ["fixture", count] {
    let groups = @string.parse_int(count)
    let bytes = match mode {
      "primary" => @frontend.primary_corpus(groups).unwrap()
      "operators" => @frontend.operator_corpus(groups).unwrap()
      "postfix" => @frontend.postfix_corpus(groups).unwrap()
      "collections" => @frontend.collection_corpus(groups).unwrap()
      "templates" => @frontend.template_corpus(groups).unwrap()
      "assignments" => @frontend.assignment_corpus(groups).unwrap()
      "expressions" => @frontend.expression_corpus(groups).unwrap()
      "statements" => @frontend.statement_corpus(groups).unwrap()
      "declarations" => @frontend.declaration_corpus(groups).unwrap()
      "controls" => @frontend.control_corpus(groups).unwrap()
      "clauses" => @frontend.clause_corpus(groups).unwrap()
      "directives" => @frontend.directive_corpus(groups).unwrap()
      "local-parameters" => @frontend.local_parameter_corpus(groups).unwrap()
      "all-statements" => @frontend.statement_all_corpus(groups).unwrap()
      "patterns" => @frontend.pattern_corpus(groups).unwrap()
      "functions" => @frontend.function_corpus(groups).unwrap()
      "arrows" => @frontend.arrow_corpus(groups).unwrap()
      "suspension" => @frontend.suspension_corpus(groups).unwrap()
      "methods" => @frontend.object_method_corpus(groups).unwrap()
      "heads" => @frontend.head_resource_corpus(groups).unwrap()
      "all-functions" => @frontend.function_all_corpus(groups).unwrap()
      "class-headers" => @frontend.class_header_corpus(groups).unwrap()
      "class-fields" => @frontend.class_field_corpus(groups).unwrap()
      "class-methods" => @frontend.class_method_corpus(groups).unwrap()
      "class-static" => @frontend.class_static_corpus(groups).unwrap()
      "all-classes" | "root-goals" => @frontend.class_corpus(groups).unwrap()
      "imports" => @frontend.import_corpus(groups).unwrap()
      "exports" => @frontend.export_corpus(groups).unwrap()
      "module-expressions" =>
        @frontend.module_expression_corpus(groups).unwrap()
      "modules" => @frontend.module_mixed_corpus(groups).unwrap()
      "module-proposals" =>
        @frontend.module_mixed_corpus(groups, proposals=true).unwrap()
      _ => @frontend.corpus(groups).unwrap()
    }
    let source = @ts.SourceText(
      bytes,
      file_id=@ts.FileId::from_index(0).unwrap(),
    )
    let source_type : @ts.SourceType = if mode
      is ("directives" | "all-statements" | "local-parameters") {
      Script
    } else {
      Module
    }
    let resource_management : @ts.ResourceManagement = if mode
      is ("heads" | "all-functions") {
      Tc39V1
    } else {
      Disabled
    }
    let parsed = @ts.parse(
      source,
      lang=JavaScript,
      source_type~,
      resource_management~,
      source_phase=if mode == "module-proposals" {
        Tc39V1
      } else if mode == "module-expressions" {
        YukuV1
      } else {
        Disabled
      },
      deferred_imports=if mode is ("module-expressions" | "module-proposals") {
        Tc39V1
      } else {
        Disabled
      },
      import_assertions=if mode is ("module-expressions" | "module-proposals") {
        Legacy2021
      } else {
        Disabled
      },
    )
    assert_false(parsed.has_errors())
    parsed.tree.validate()
    let fixture : Json = {
      "groups": groups,
      "nodes": parsed.tree.node_count(),
      "source": @utf8.decode(bytes),
      "input_checksum": @frontend.bytes_checksum(bytes).to_string(),
    }
    println(fixture.stringify())
    return
  }
  guard args is [groups, comments, tokens, samples] else {
    abort(
      "usage: frontend_main [primary|operators|postfix|collections|templates|assignments|expressions|statements|declarations|controls|clauses|directives|local-parameters|all-statements|patterns|functions|arrows|suspension|methods|heads] <groups> <collect|skip> <on|off> <samples>",
    )
  }
  let groups = @string.parse_int(groups)
  let samples = @string.parse_int(samples)
  if groups < 1 || groups > 16384 || samples < 1 || samples > 10000 {
    abort("invalid benchmark size")
  }
  let policy : @ts.CommentPolicy = match comments {
    "collect" => Collect
    "skip" => Skip
    _ => abort("invalid comments option")
  }
  let tokens = match tokens {
    "on" => true
    "off" => false
    _ => abort("invalid tokens option")
  }
  let bytes = match mode {
    "primary" => @frontend.primary_corpus(groups).unwrap()
    "operators" => @frontend.operator_corpus(groups).unwrap()
    "postfix" => @frontend.postfix_corpus(groups).unwrap()
    "collections" => @frontend.collection_corpus(groups).unwrap()
    "templates" => @frontend.template_corpus(groups).unwrap()
    "assignments" => @frontend.assignment_corpus(groups).unwrap()
    "expressions" => @frontend.expression_corpus(groups).unwrap()
    "statements" => @frontend.statement_corpus(groups).unwrap()
    "declarations" => @frontend.declaration_corpus(groups).unwrap()
    "controls" => @frontend.control_corpus(groups).unwrap()
    "clauses" => @frontend.clause_corpus(groups).unwrap()
    "directives" => @frontend.directive_corpus(groups).unwrap()
    "local-parameters" => @frontend.local_parameter_corpus(groups).unwrap()
    "all-statements" => @frontend.statement_all_corpus(groups).unwrap()
    "patterns" => @frontend.pattern_corpus(groups).unwrap()
    "functions" => @frontend.function_corpus(groups).unwrap()
    "arrows" => @frontend.arrow_corpus(groups).unwrap()
    "suspension" => @frontend.suspension_corpus(groups).unwrap()
    "methods" => @frontend.object_method_corpus(groups).unwrap()
    "heads" => @frontend.head_resource_corpus(groups).unwrap()
    "all-functions" => @frontend.function_all_corpus(groups).unwrap()
    "class-headers" => @frontend.class_header_corpus(groups).unwrap()
    "class-fields" => @frontend.class_field_corpus(groups).unwrap()
    "class-methods" => @frontend.class_method_corpus(groups).unwrap()
    "class-static" => @frontend.class_static_corpus(groups).unwrap()
    "all-classes" | "root-goals" => @frontend.class_corpus(groups).unwrap()
    "imports" => @frontend.import_corpus(groups).unwrap()
    "exports" => @frontend.export_corpus(groups).unwrap()
    "module-expressions" => @frontend.module_expression_corpus(groups).unwrap()
    "modules" => @frontend.module_mixed_corpus(groups).unwrap()
    "module-proposals" =>
      @frontend.module_mixed_corpus(groups, proposals=true).unwrap()
    _ => @frontend.corpus(groups).unwrap()
  }
  let source = @ts.SourceText(bytes, file_id=@ts.FileId::from_index(0).unwrap())
  let source_type : @ts.SourceType = if mode
    is ("directives" | "all-statements" | "local-parameters") {
    Script
  } else {
    Module
  }
  let parse = () => {
    @ts.parse(
      source,
      lang=JavaScript,
      source_type~,
      comments=policy,
      tokens~,
      source_phase=if mode == "module-proposals" {
        Tc39V1
      } else if mode == "module-expressions" {
        YukuV1
      } else {
        Disabled
      },
      deferred_imports=if mode is ("module-expressions" | "module-proposals") {
        Tc39V1
      } else {
        Disabled
      },
      import_assertions=if mode is ("module-expressions" | "module-proposals") {
        Legacy2021
      } else {
        Disabled
      },
      resource_management=if mode is ("heads" | "all-functions") {
        Tc39V1
      } else {
        Disabled
      },
    )
  }
  let baseline = parse()
  assert_false(baseline.has_errors())
  baseline.tree.validate()
  let nodes_per_group = match mode {
    "primary" => 33
    "operators" => 167
    "postfix" => 95
    "collections" => 84
    "templates" => 68
    "assignments" => 297
    "expressions" => 744
    "statements" => 24
    "declarations" => 49
    "controls" => 53
    "clauses" => 60
    "directives" => 71
    "local-parameters" => 239
    "all-statements" => 258
    "patterns" => 87
    "functions" => 320
    "arrows" => 393
    "suspension" => 483
    "methods" => 574
    "heads" => 483
    "all-functions" => 2347
    "class-headers" => 291
    "class-fields" => 587
    "class-methods" => 773
    "class-static" => 735
    "all-classes" | "root-goals" => 2401
    "imports" => 121
    "exports" => 143
    "module-expressions" => 93
    "modules" => 119
    "module-proposals" => 154
    _ => 23
  }
  let fixed_nodes = if mode == "exports" {
    12
  } else if mode == "module-expressions" {
    13
  } else if mode is ("modules" | "module-proposals") {
    7
  } else {
    1
  }
  assert_eq(baseline.tree.node_count(), groups * nodes_per_group + fixed_nodes)
  let baseline_output = @ts.print(baseline.tree, comments=baseline.comments())
  let core = @support.measure("parse-core", parse, @frontend.checksum, samples~).unwrap()
  let full = @support.measure(
    "parse-consume-release",
    () => @frontend.checksum(parse()),
    value => value,
    samples~,
  ).unwrap()
  let emit = @support.measure(
    "parse-print-core",
    () => {
      let result = parse()
      let output = try! @ts.print(result.tree, comments=result.comments())
      Emitted::{ result, output, }
    },
    emitted => {
      @frontend.checksum(emitted.result) ^
      @frontend.bytes_checksum(emitted.output)
    },
    samples~,
  ).unwrap()
  let emitted_full = @support.measure(
    "parse-print-consume-release",
    () => {
      let result = parse()
      let output = try! @ts.print(result.tree, comments=result.comments())
      @frontend.bytes_checksum(output)
    },
    value => value,
    samples~,
  ).unwrap()
  let batch = @support.measure(
    "batch10-parse-consume-release",
    () => {
      let mut sum = 0UL
      for _ in 0..<10 {
        sum += @frontend.checksum(parse())
      }
      sum
    },
    value => value,
    samples~,
  ).unwrap()
  let report : Report = {
    schema_version: 1,
    backend: "native",
    workload: match mode {
      "primary" =>
        "p2-01-03-native-ordinary-primary-parser-and-printer-not-full-js"
      "operators" => "p2-01-04-native-operator-parser-and-printer-not-full-js"
      "postfix" => "p2-01-05-native-postfix-parser-and-printer-not-full-js"
      "collections" =>
        "p2-01-06-native-collection-parser-and-printer-not-full-js"
      "templates" => "p2-01-07-native-template-parser-and-printer-not-full-js"
      "assignments" =>
        "p2-01-08-native-assignment-parser-and-printer-not-full-js"
      "statements" =>
        "p2-02-01-native-statement-framework-parser-and-printer-not-full-js"
      "declarations" =>
        "p2-02-02-native-declaration-parser-and-printer-not-full-js"
      "controls" =>
        "p2-02-03-native-control-statement-parser-and-printer-not-full-js"
      "clauses" => "p2-02-04-native-clause-jump-parser-and-printer-not-full-js"
      "directives" =>
        "p2-02-05-native-Script-directive-parser-and-printer-not-full-js"
      "local-parameters" =>
        "p2-07-01-native-Script-local-parameter-parser-and-printer"
      "all-statements" =>
        "p2-02-06-native-combined-Script-statement-parser-and-printer-not-full-js"
      "patterns" =>
        "p2-03-01-native-binding-assignment-pattern-parser-and-printer-not-full-js"
      "functions" =>
        "p2-03-02-native-ordinary-function-parser-and-printer-not-full-js"
      "arrows" => "p2-03-03-native-arrow-cover-parser-and-printer-not-full-js"
      "suspension" =>
        "p2-03-04-native-async-generator-parser-and-printer-not-full-js"
      "methods" =>
        "p2-03-05-native-object-method-parser-and-printer-not-full-js"
      "heads" => "p2-03-06-native-head-resource-parser-and-printer-not-full-js"
      "all-functions" =>
        "p2-03-07-native-combined-function-stage-parser-and-printer-not-full-js"
      "class-headers" =>
        "p2-04-01-native-class-header-parser-and-printer-not-full-js"
      "class-fields" =>
        "p2-04-02-native-class-field-parser-and-printer-not-full-js"
      "class-methods" =>
        "p2-04-03-native-class-method-parser-and-printer-not-full-js"
      "class-static" =>
        "p2-04-04-native-class-static-private-parser-and-printer-not-full-js"
      "all-classes" =>
        "p2-04-05-native-combined-class-parser-and-printer-not-full-js"
      "root-goals" =>
        "p2-05-01-native-program-root-metadata-parser-and-printer-not-full-js"
      "imports" =>
        "p2-05-02-native-static-import-attributes-parser-and-printer-not-full-js"
      "exports" =>
        "p2-05-03-native-static-export-attributes-parser-and-printer-not-full-js"
      "module-expressions" =>
        "p2-05-04-native-module-expression-and-extension-parser-and-printer-not-full-js"
      "modules" => "p2-05-05-native-mixed-module-core-parser-and-printer"
      "module-proposals" =>
        "p2-05-05-native-mixed-module-proposal-parser-and-printer"
      "expressions" =>
        "p2-01-10-native-ordinary-expression-parser-and-printer-not-full-js"
      _ => "actual-p0-js-parser-and-byte-printer-not-full-language"
    },
    source_type: if source_type == Script {
      "script"
    } else {
      "module"
    },
    resource_management: if mode is ("heads" | "all-functions") {
      "tc39-v1"
    } else {
      "off"
    },
    groups,
    source_phase: if mode == "module-proposals" {
      "tc39-v1"
    } else if mode == "module-expressions" {
      "yuku-v1"
    } else {
      "off"
    },
    deferred_imports: if mode is ("module-expressions" | "module-proposals") {
      "tc39-v1"
    } else {
      "off"
    },
    import_assertions: if mode is ("module-expressions" | "module-proposals") {
      "legacy-2021"
    } else {
      "off"
    },
    source_bytes: source.length(),
    nodes: baseline.tree.node_count(),
    extras: baseline.tree.extras_count(),
    comments,
    tokens,
    node_reserved_payload_bytes: baseline.tree.reserved_payload_bytes(),
    input_checksum: @frontend.bytes_checksum(bytes),
    output_bytes: baseline_output.length(),
    measurements: [core, full, emit, emitted_full, batch],
  }
  println(@json.to_json(report).stringify())
}
