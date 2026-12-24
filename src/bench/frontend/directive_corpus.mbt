///|
/// Generate Script strict/escaped/grouped prologues and sloppy Annex B positions.
///
/// Each block has 71 nodes with parentheses preserved, 70 with them omitted.
/// Program adds one. Source construction happens before any measured operation.
pub fn directive_corpus(groups : Int32) -> Bytes? {
  if groups < 1 || groups > 1024 {
    return None
  }
  let buffer = @buffer.Buffer(capacity=groups * 480)
  buffer.write_bytesview(
    b"// moonbit-ts P2-02.05 native Script directive corpus v1\n",
  )
  for _ in 0..<groups {
    buffer.write_bytesview(
      b"/* directives */{function strict(a,b){'first';'use strict';var value=a+b;eval(value);return value;}function sloppy(a,a){'\\1';'use\\x20strict';with(obj)debugger;}function grouped(a,a){('use strict');with(obj)debugger;}if(ready)function branch(){}else function other(){}L:function labelled(){}for(var item=0 in obj)debugger;{'use strict';with(obj)debugger;}}\n",
    )
  }
  Some(buffer.to_bytes())
}
