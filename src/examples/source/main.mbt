///|
fn main raise {
  let file_id = match @ts.FileId::from_index(0) {
    Some(file) => file
    None => abort("valid file ID rejected")
  }
  let text = @ts.SourceText(b"__answer__"[2:8], file_id~)
  let span = match text.span(0, 6) {
    Some(span) => span
    None => abort("valid span rejected")
  }
  let view = match text.slice(span) {
    Some(view) => view
    None => abort("valid source view rejected")
  }
  println(@utf8.decode(view))
}
