///|
/// Build a constant-size owning Program for explicit resource/language failures.
fn empty_tree(
  source : @source.SourceText,
  lang : Lang,
  source_type : SourceType,
  declaration_file~ : Bool = false,
) -> @ast.Tree {
  let builder = try! @ast.Builder(
    source,
    node_capacity=1,
    extras_capacity=0,
    max_nodes=1,
    max_extras=0,
  )
  let root = try! builder.program(
    try! builder.list([]),
    { start: 0, end: source.length(), },
    flags=@ast.RECOVERED |
      (if declaration_file && lang == TypeScript {
        @ast.DECLARATION_FILE
      } else {
        0U
      }),
    lang~,
    source_type~,
  )
  try! builder.finish(root)
}

///|
/// Parse the current native JS subset with owning source, diagnostics and budgets.
///
/// Supports var/let/const, numbers/BigInt, Boolean/null/this, raw strings, regexp
/// complete Legacy/u/v pattern grammar and flags, binary/logical/unary/update operators, all assignments,
/// conditional/sequence expressions,
/// parentheses, members, private-name roles, calls/spread, new, optional chains,
/// arrays/objects/templates, import/meta, blocks, ordinary functions/returns, comments,
/// if/else, while, do/while, classic for, for-in/of, switch, try/catch/finally,
/// with, throw, debugger, labels/break/continue and ASI. Loop owners validate
/// NoIn, declaration heads and simple targets. Nested binding/assignment
/// patterns, elisions, default/rest and computed fields are supported in
/// declarations/catch, assignment expressions and complete for/in/of heads.
/// For-await-of requires the current Await frame and accepts only of.
/// Ordinary declarations and named/anonymous
/// function expressions accept binding patterns/defaults/final rest parameters;
/// their frames isolate targets before the header, including parameter new.target.
/// Strict or non-simple lists reject canonical duplicates; actual use-strict
/// directives reject non-simple lists. Strict directives and sloppy Annex B
/// statement positions are supported. Ordinary/async arrows accept identifier
/// and parenthesized binding/default/rest heads, expression/block bodies, NoIn,
/// strict/duplicate rules and lexical new.target. Ordinary covers parse once;
/// async-call ambiguity uses owning synchronized checkpoints and a bounded
/// scalar rejection cache. Effective native max_depth is capped at 128 even
/// for larger requests; stops return owning structured results.
/// Resource management is disabled by default. Explicit Tc39V1 parses using and
/// await-using declarations and for-of resources, with independent iteration and
/// resource async hints. Names are identifier-only, unique and initialized outside
/// iteration heads; Script requires a block, case, loop or function scope.
/// Raw using names and ordinary await expressions retain their normal grammar.
/// Single direct lexical/resource bindings skip the shared name buffers.
/// Disposal lowering and type protocols belong to later compiler stages.
/// Async/generator/async-generator functions use distinct outer declaration-name
/// and own expression-name/parameter/body Await/Yield permissions. Async prefix
/// forbids intervening line terminators. Await is unary; Yield is assignment-level
/// with nullable/delegated operands and newline/NoIn rules. Async/generator lists
/// reject canonical duplicates when strict or non-simple, and parameter expression islands reject
/// Await/Yield while nested function/arrow boundaries keep their own obligations.
/// Object methods/get/set use unique parameters, distinct async/generator frames
/// and lexical HomeObject: super properties are allowed, direct super calls are
/// forbidden. Ordinary nested functions clear super; arrows inherit it. Computed
/// keys use caller permissions and require grouping for comma expressions.
/// Class declarations/expressions accept nullable name/heritage and empty or
/// semicolon-only bodies. Classes are strict; heritage is a caller-parameterized
/// LeftHandSideExpression, including grouped +In and suspension/meta/super
/// permissions. Frames and shared temporary frontiers are restored on completion
/// or work stops. Arrow parameter covers check class heritage suspension islands.
/// Public/private/computed/static class fields retain nullable initializers and
/// ASI; initializer frames isolate arguments, suspension, targets and control.
/// Methods/constructors/getters/setters share function parameters and preserve
/// async/generator flags. Derived constructors permit super calls, arrows inherit
/// lexical HomeObject/targets, and ordinary nested functions rebuild permissions.
/// Static blocks publish direct statement lists in isolated strict control and
/// Await/return/arguments frames. Canonical private declarations use a reusable
/// value table; one getter/setter pair with the same staticness is allowed.
/// The parser applies local syntax rules. Class scope and cross-declaration
/// reference resolution require a separate semantic pass.
/// Regexp literals validate complete patterns in source coordinates and share
/// parser work/depth limits. Invalid patterns retain RECOVERED nodes; resource
/// stops preserve the pattern reason/span in an owning empty Program.
/// Decorators/auto-accessor proposals need
/// a separately pinned profile and are currently diagnosed.
/// Syntax failures are diagnostics;
/// work-budget failures return an empty Program with a structural error.
/// Source/deferred imports and legacy assert are independently disabled unless
/// an explicit version is selected; immutable profiles survive every frame and
/// budget failure. Source Tc39V1 and YukuV1 differ in options/attributes syntax.
/// max_extras bounds actual shared child/payload words, including the root list.
/// max_scratch bounds the total logical live records in grammar scratch, parser
/// checkpoint marks and rejection slots; it is not an allocator or RSS byte cap.
/// Regexp validation shares the remaining limit for active frames, canonical
/// names, alternatives, partitions, map entries and scalar/name-reference pools.
/// Failed speculation preserves work/nonces and discards uncommitted frontiers.
/// A bounded lexical scan may finish before excess work is charged; source
/// admission pays for one full scan, and the scanner counts actual repeated bytes.
/// Pass `declaration_file=true` with TypeScript for ambient declaration-file
/// grammar. `source_type` still determines Script, Module, or CommonJS syntax.
pub fn parse(
  source : @source.SourceText,
  lang~ : Lang,
  source_type~ : SourceType = Module,
  declaration_file~ : Bool = false,
  resource_management~ : ResourceManagement = Disabled,
  source_phase~ : SourcePhaseImports = Disabled,
  deferred_imports~ : DeferredImports = Disabled,
  import_assertions~ : ImportAssertions = Disabled,
  comments~ : @lexer.CommentPolicy = Collect,
  tokens~ : Bool = false,
  preserve_parens~ : Bool = true,
  max_nodes~ : Int32 = 1_000_000,
  max_extras~ : Int32 = 4_000_000,
  max_scratch~ : Int32 = 1_000_000,
  max_work~ : Int32 = 10_000_000,
  max_depth~ : Int32 = 128,
) -> ParseResult {
  if declaration_file && lang != TypeScript {
    return try! ParseResult::from_tree(
      empty_tree(source, lang, source_type, declaration_file~),
      lang~,
      source_type~,
      resource_management~,
      source_phase~,
      deferred_imports~,
      import_assertions~,
      diagnostics=[
        @diagnostics.Diagnostic(UnsupportedLanguage, { start: 0, end: 0, }),
      ],
    )
  }
  if max_nodes < 1 ||
    max_nodes > 0x0fffffff ||
    max_extras < 0 ||
    max_extras > 0x1fffffff {
    return try! ParseResult::from_tree(
      empty_tree(source, lang, source_type, declaration_file~),
      lang~,
      source_type~,
      resource_management~,
      source_phase~,
      deferred_imports~,
      import_assertions~,
      diagnostics=[
        @diagnostics.Diagnostic(NodeBudgetExceeded, { start: 0, end: 0, }),
      ],
    )
  }
  if max_scratch < 0 || max_scratch > 0x0fffffff {
    return try! ParseResult::from_tree(
      empty_tree(source, lang, source_type, declaration_file~),
      lang~,
      source_type~,
      resource_management~,
      source_phase~,
      deferred_imports~,
      import_assertions~,
      diagnostics=[
        @diagnostics.Diagnostic(ScratchBudgetExceeded, { start: 0, end: 0, }, parameters=[
          Number(max_scratch),
        ]),
      ],
    )
  }
  if max_work <= source.length() || max_depth < 1 {
    return try! ParseResult::from_tree(
      empty_tree(source, lang, source_type, declaration_file~),
      lang~,
      source_type~,
      resource_management~,
      source_phase~,
      deferred_imports~,
      import_assertions~,
      diagnostics=[
        @diagnostics.Diagnostic(WorkBudgetExceeded, { start: 0, end: 0, }),
      ],
    )
  }
  // Native C frames use the host stack. A caller's larger work allowance
  // cannot raise the verified physical recursion ceiling.
  let max_depth = max_depth.min(128)
  let scanner = @lexer.Scanner(
    source,
    comments~,
    tokens~,
    html_comments=source_type != Module,
    max_checkpoints=max_depth,
  )
  let diagnostics : Array[@diagnostics.Diagnostic] = []
  let tree = try {
    let builder = @ast.Builder(
      source,
      max_nodes~,
      max_extras~,
      max_checkpoints=max_depth,
    )
    let context : Context = {
      scanner,
      builder,
      diagnostics,
      scratch: [],
      quasi_scratch: [],
      labels: [],
      legacy_directives: [],
      parameter_scratch: [],
      parameter_slots: [],
      class_private_slots: [],
      groups: [],
      rest_commas: [],
      cover_errors: [],
      lang,
      source_type,
      resource_management,
      source_phase,
      deferred_imports,
      import_assertions,
      preserve_parens,
      max_depth,
      max_steps: max_work - source.length(),
      max_scratch,
      depth: 0,
      steps: 0,
      functions: 0,
      new_target: source_type == CommonJs,
      super_property: false,
      super_call: false,
      await_context: source_type == Module,
      yield_context: false,
      in_parameters: false,
      class_initializer: None,
      in_namespace: false,
      checkpoint_nonce: 0UL,
      lexical_accounted: 0UL,
      active_checkpoints: None,
      rejected_arrows: None,
      arrow_rejection_count: 0,
      strict: source_type == Module,
      loops: 0,
      switches: 0,
      label_base: 0,
      current: scanner.next(),
    }
    let items = context.statement_list(
      in_block=false,
      0,
      directives=true,
      modules=source_type == Module,
      declaration_file~,
    )
    context.flush_cover_errors()
    let root = builder.program(
      items.body,
      { start: 0, end: source.length(), },
      flags=(if declaration_file { @ast.DECLARATION_FILE } else { 0U }) |
        (if diagnostics.any(issue => issue.severity == Error) ||
          scanner.diagnostics().any(issue => issue.severity == Error) {
          @ast.RECOVERED
        } else {
          0U
        }),
      lang~,
      source_type~,
    )
    builder.finish(root)
  } catch {
    ParseStop::ScratchLimit => {
      diagnostics.push(
        @diagnostics.Diagnostic(
          ScratchBudgetExceeded,
          { start: scanner.position(), end: scanner.position(), },
          parameters=[Number(max_scratch)],
        ),
      )
      empty_tree(source, lang, source_type, declaration_file~)
    }
    ParseStop::RegExpLimit(issue) => {
      let scratch = issue.code == @regexp.RegExpCode::ScratchLimit
      let parameters : Array[@diagnostics.Parameter] = if scratch {
        [Number(max_scratch), Number(issue.code.id().reinterpret_as_int())]
      } else {
        [Number(issue.code.id().reinterpret_as_int())]
      }
      diagnostics.push(
        @diagnostics.Diagnostic(
          if scratch {
            ScratchBudgetExceeded
          } else {
            WorkBudgetExceeded
          },
          issue.span,
          parameters~,
        ),
      )
      empty_tree(source, lang, source_type, declaration_file~)
    }
    ParseStop::WorkLimit => {
      diagnostics.push(
        @diagnostics.Diagnostic(WorkBudgetExceeded, {
          start: scanner.position(),
          end: scanner.position(),
        }),
      )
      empty_tree(source, lang, source_type, declaration_file~)
    }
    @ast.AstError::CapacityLimit => {
      diagnostics.push(
        @diagnostics.Diagnostic(NodeBudgetExceeded, {
          start: scanner.position(),
          end: scanner.position(),
        }),
      )
      empty_tree(source, lang, source_type, declaration_file~)
    }
    _ => {
      diagnostics.push(
        @diagnostics.Diagnostic(InvalidAst, {
          start: scanner.position(),
          end: scanner.position(),
        }),
      )
      empty_tree(source, lang, source_type, declaration_file~)
    }
  }
  diagnostics.append(scanner.diagnostics())
  diagnostics.sort_by(diagnostic_order)
  {
    tree,
    lang,
    source_type,
    resource_management,
    source_phase,
    deferred_imports,
    import_assertions,
    diagnostics,
    tokens: scanner.tokens().to_owned(),
    comments: scanner.comments().to_owned(),
  }
}
