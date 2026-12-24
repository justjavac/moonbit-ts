///|
test "native declaration masking matches the scalar mask at every vector lane" {
  for width in 0..<52 {
    for pattern in [b"\r\nxyz", b"\r\n\x80\xe2yz"] {
      for lane in 0..<width {
        let backing = Array::make(width + 8, b'x')
        for i in 0..<width {
          backing[i + 3] = pattern[i % pattern.length()]
        }
        for i in 0..<3 {
          // Keep bytes beyond the view so a truncated sequence still looks complete.
          backing[3 + lane + i] = match i {
            0 => b'\xe2'
            1 => b'\x80'
            _ => if lane % 2 == 0 { b'\xa8' } else { b'\xa9' }
          }
        }
        let view = Bytes::from_array(backing[:])[3:3 + width]
        let reference = @buffer.Buffer(capacity=width)
        write_mask(reference, view)
        assert_eq(
          erase_declaration_file(view, max_output=width),
          reference.to_bytes()[:],
        )
      }
    }
  }
}

///|
test "native declaration masking retains a BOM and hashbang before a Unicode line break" {
  let input = b"xx\xef\xbb\xbf#!/usr/bin/env node\xe2\x80\xa8type T = string;\r\nzz"
  let view = input[2:input.length() - 2]
  assert_eq(
    erase_declaration_file(view, max_output=view.length()),
    b"\xef\xbb\xbf#!/usr/bin/env node\xe2\x80\xa8                \r\n"[:],
  )
  assert_eq(erase_declaration_file(input[2:2], max_output=0), b""[:])
}
