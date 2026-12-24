///|
/// Owns the original source and either an erased source view or diagnostics.
pub struct StripResult {
  source : SourceText
  lang : Lang
  source_type : SourceType
  output : BytesView?
  priv issues : ArrayView[Diagnostic]
}

///|
/// Diagnostics refer to byte spans in the original input view.
pub fn StripResult::diagnostics(self : StripResult) -> ArrayView[Diagnostic] {
  self.issues
}

///|
/// Strip the supported TypeScript annotations, generic lists, parameter
/// markers, expression assertions, type aliases and interfaces from one file.
///
/// Keep the requested Script, Module, or CommonJS goal. JavaScript inputs with
/// no errors reuse the original bytes. TSX inputs return JSX, keeping tag text,
/// entities, and quoted attribute bytes. Type syntax is covered by spaces with
/// original line endings preserved. A repair can insert punctuation or move
/// an arrow delimiter. On a syntax, budget, or erasure failure, `output` is
/// `None` and diagnostics keep their input coordinates. Parser budgets apply
/// to each parse, including the bounded checks of the erased candidate.
/// `max_output` caps the byte length of any result, including unchanged input
/// and added punctuation. A negative value rejects every output.
/// In TypeScript declaration-file mode, the file's declarations have no
/// runtime output. The result preserves the file's byte width and line endings.
///
/// ```mbt check
/// test {
///   let source = @ts.SourceText(
///     b"const x: number = 'text';",
///     file_id=@ts.FileId::from_index(0).unwrap(),
///   )
///   let result = @ts.strip_types(source, lang=TypeScript)
///   assert_eq(result.output.unwrap(), b"const x         = 'text';")
///   assert_eq(result.diagnostics().length(), 0)
/// }
/// ```
pub fn strip_types(
  source : SourceText,
  lang~ : Lang,
  source_type~ : SourceType = Module,
  declaration_file~ : Bool = false,
  resource_management~ : ResourceManagement = Disabled,
  source_phase~ : SourcePhaseImports = Disabled,
  deferred_imports~ : DeferredImports = Disabled,
  import_assertions~ : ImportAssertions = Disabled,
  max_nodes~ : Int32 = 1_000_000,
  max_extras~ : Int32 = 4_000_000,
  max_scratch~ : Int32 = 1_000_000,
  max_work~ : Int32 = 10_000_000,
  max_depth~ : Int32 = 128,
  max_output~ : Int32 = 0x7fffffff,
) -> StripResult {
  let parse_input = (source, lang, tokens) => {
    @parser.parse(
      source,
      lang~,
      source_type~,
      declaration_file~,
      resource_management~,
      source_phase~,
      deferred_imports~,
      import_assertions~,
      tokens~,
      comments=Skip,
      max_nodes~,
      max_extras~,
      max_scratch~,
      max_work~,
      max_depth~,
    )
  }
  // Declaration files are masked as a whole after syntax validation.
  let parsed = parse_input(
    source,
    lang,
    lang.is_typescript() && !declaration_file,
  )
  let output_lang : Lang = match lang {
    TypeScript => JavaScript
    Tsx => Jsx
    _ => lang
  }
  if parsed.has_errors() {
    return {
      source,
      lang: output_lang,
      source_type,
      output: None,
      issues: parsed.diagnostics(),
    }
  }
  try {
    let output = if declaration_file {
      @strip.erase_declaration_file(source.bytes(), max_output~)
    } else {
      @strip.erase_basic(
        parsed,
        view => parse_input(view, output_lang, false),
        max_output~,
      )
    }
    {
      source,
      lang: output_lang,
      source_type,
      output: Some(output),
      issues: parsed.diagnostics(),
    }
  } catch {
    @strip.RangeError::RuntimeSyntax(span, message) => {
      let issue = @diagnostics.Diagnostic(UnsupportedSyntax, span, parameters=[
        Text(message),
      ])
      { source, lang: output_lang, source_type, output: None, issues: [issue], }
    }
    @strip.RangeError::UnrecognizedBoundary(span) => {
      let issue = @diagnostics.Diagnostic(UnsupportedSyntax, span, parameters=[
        Text("type erasure at this boundary"),
      ])
      { source, lang: output_lang, source_type, output: None, issues: [issue], }
    }
    @strip.OutputError::OutputBudget(code, span) => {
      let issue = @diagnostics.Diagnostic(code, span)
      { source, lang: output_lang, source_type, output: None, issues: [issue], }
    }
    _ => {
      let issue = @diagnostics.Diagnostic(InvalidAst, { start: 0, end: 0, })
      { source, lang: output_lang, source_type, output: None, issues: [issue], }
    }
  }
}
