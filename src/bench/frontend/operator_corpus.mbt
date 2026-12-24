///|
/// Exercise all 25 infix, seven unary and four update forms in real JS blocks.
///
/// Extra productions cover grouped power/nullish, association and +/- boundaries.
/// Generation precedes timing; each block contributes 167 actual nodes.
pub fn operator_corpus(groups : Int32) -> Bytes? {
  if groups < 1 || groups > 4096 {
    return None
  }
  let output = @buffer.Buffer(capacity=groups * 512)
  output.write_bytesview(b"// moonbit-ts P2 operator corpus v1\n")
  for _ in 0..<groups {
    output.write_bytesview(
      b"/*group*/{a+b;a-b;a*b;a/b;a%b;a**b;a==b;a!=b;a===b;a!==b;a<b;a<=b;a>b;a>=b;a|b;a^b;a&b;a<<b;a>>b;a>>>b;a in b;a instanceof b;a&&b;a||b;a??b;",
    )
    output.write_bytesview(
      b"+a;-a;!a;~a;typeof a;void a;delete f();++a;--a;a++;a--;",
    )
    output.write_bytesview(b"(-a)**b;(a??b)||c;a??(b&&c);a**b**c;a++ + +b;}\n")
  }
  Some(output.to_bytes())
}
