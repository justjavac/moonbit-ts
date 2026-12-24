///|
/// Generate actual assignment/conditional/comma syntax before starting the clock.
pub fn assignment_corpus(groups : Int32) -> Bytes? {
  if groups < 1 || groups > 2048 {
    return None
  }
  let output = @buffer.Buffer(capacity=groups * 640)
  output.write_bytesview(b"// moonbit-ts P2 assignment corpus v2\n")
  for _ in 0..<groups {
    output.write_bytesview(b"/*group*/{")
    for
      operator in [
        b"=", b"+=", b"-=", b"*=", b"/=", b"%=", b"**=", b"|=", b"^=", b"&=", b"<<=",
        b">>=", b">>>=", b"||=", b"&&=", b"??=",
      ] {
      output.write_bytesview(b"slot")
      output.write_bytesview(operator)
      output.write_bytesview(b"a?b=c:d+=e;")
    }
    output.write_bytesview(b"const x=a,y=(b,c=d),z=e?f:g;")
    output.write_bytesview(
      b"f(a,b?c:d,(e,f),g=h,...(i,j));[a,b?c:d,(e,f),g=h];",
    )
    output.write_bytesview(b"({[(a,b)]:(c,d),x:e?f:g,...(h,i)});")
    output.write_bytesview(b"tag`h${a,b=c?d:e}t`;(root?.value).x??=f?g:h;")
    output.write_bytesview(
      b"slot/=/x/.test(s)? .1 : .2;const \xe5\x8f\x82\xe9\x87\x8f=a?b:c;}\n",
    )
  }
  Some(output.to_bytes())
}
