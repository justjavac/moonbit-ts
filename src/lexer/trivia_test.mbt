///|
fn trivia_input(bytes : BytesView) -> @source.SourceText {
  @source.SourceText(bytes, file_id=@source.FileId::from_index(0).unwrap())
}

///|
test "horizontal runs preserve CRLF and stop at the declared view end" {
  let owner = b"x\t\t   \x0b\x0b\x0c\x0c\r\n    y    z"
  let view = owner[1:owner.length() - 1]
  let scanner = @lexer.Scanner(trivia_input(view), tokens=true)
  let token = scanner.peek()
  assert_eq(scanner.position(), 0)
  assert_eq(token.kind, Identifier)
  assert_eq(token.span, { start: 15, end: 16, })
  assert_true(token.newline_before())
  assert_eq(scanner.next(), token)
  let eof = scanner.next()
  assert_eq(eof.kind, Eof)
  assert_eq(eof.span, { start: view.length(), end: view.length(), })
  assert_false(eof.newline_before())
  assert_eq(scanner.scanned_bytes(), view.length().to_uint64())
}

///|
test "peek caches token trivia diagnostics and EOF with an unread logical cursor" {
  let scanner = @lexer.Scanner(
    trivia_input(b"/* x */\r\n const x=1; // tail"),
    tokens=true,
  )
  let first = scanner.peek()
  assert_eq(first.kind, KwConst)
  assert_true(first.newline_before())
  assert_eq(first.span.start, 10)
  assert_eq(scanner.position(), 0)
  assert_eq(scanner.comments().length(), 1)
  assert_eq(scanner.tokens().length(), 1)
  for _ in 0..<8 {
    assert_eq(scanner.peek(), first)
  }
  assert_eq(scanner.comments().length(), 1)
  assert_eq(scanner.tokens().length(), 1)
  assert_eq(scanner.next(), first)
  assert_eq(scanner.position(), first.span.end)
  for ;; {
    let peek = scanner.peek()
    assert_eq(scanner.peek(), peek)
    assert_eq(scanner.next(), peek)
    if peek.kind == Eof {
      break
    }
  }
  assert_eq(scanner.comments().length(), 2)
  assert_eq(scanner.tokens().length(), 6)
  assert_eq(scanner.diagnostics().length(), 0)
  let eof = scanner.peek()
  for _ in 0..<8 {
    assert_eq(scanner.peek(), eof)
    assert_eq(scanner.next(), eof)
  }
  assert_eq(scanner.tokens().length(), 6)
  assert_eq(scanner.comments().length(), 2)
}

///|
test "malformed unterminated comments report once under collect skip and peek" {
  for policy in [@lexer.CommentPolicy::Collect, Skip] {
    let scanner = @lexer.Scanner(
      trivia_input(b"/* \xff"),
      comments=policy,
      tokens=true,
    )
    let eof = scanner.peek()
    assert_eq(eof.kind, Eof)
    assert_eq(scanner.diagnostics().length(), 2)
    assert_eq(
      scanner.comments().length(),
      if policy == Collect {
        1
      } else {
        0
      },
    )
    assert_eq(scanner.tokens().length(), 1)
    for _ in 0..<8 {
      assert_eq(scanner.peek(), eof)
    }
    assert_eq(scanner.diagnostics().length(), 2)
    assert_eq(scanner.next(), eof)
    assert_eq(scanner.position(), 4)
    assert_eq(scanner.next(), eof)
    assert_eq(scanner.diagnostics().length(), 2)
  }
}

///|
test "complete whitespace line terminators and exclusions preserve token boundaries" {
  let spaces = [
    9, 11, 12, 32, 160, 0x1680, 0x2000, 0x2001, 0x2002, 0x2003, 0x2004, 0x2005, 0x2006,
    0x2007, 0x2008, 0x2009, 0x200a, 0x202f, 0x205f, 0x3000, 0xfeff, 10, 13, 0x2028,
    0x2029,
  ]
  for code in spaces {
    let prefix = @utf8.encode(code.to_char().unwrap().to_string())
    let buffer = @buffer.Buffer()
    buffer.write_bytesview(prefix)
    buffer.write_bytesview(b"x")
    let scanner = @lexer.Scanner(trivia_input(buffer.to_bytes()), tokens=true)
    let token = scanner.peek()
    assert_eq(token.kind, Identifier)
    assert_eq(token.span.start, prefix.length())
    assert_eq(
      token.newline_before(),
      code == 10 || code == 13 || code == 0x2028 || code == 0x2029,
    )
    assert_eq(scanner.next(), token)
    assert_eq(scanner.next().kind, Eof)
    assert_eq(scanner.diagnostics().length(), 0)
    assert_eq(scanner.comments().length(), 0)
  }
  for code in [0x85, 0x180e, 0x200b] {
    let buffer = @buffer.Buffer()
    buffer.write_string_utf8(code.to_char().unwrap().to_string())
    buffer.write_bytesview(b"x")
    let scanner = @lexer.Scanner(trivia_input(buffer.to_bytes()))
    assert_eq(scanner.peek().kind, Unknown)
    assert_eq(scanner.next().kind, Unknown)
    assert_eq(scanner.next().kind, Identifier)
    assert_eq(scanner.diagnostics().length(), 1)
  }
}

///|
test "hashbang accepts only the declared source start and preserves raw spans" {
  for prefix in [b"", b"\xef\xbb\xbf"] {
    let buffer = @buffer.Buffer()
    buffer.write_bytesview(prefix)
    buffer.write_bytesview(b"#!\xe4\xb8\xad\r\nx")
    let scanner = @lexer.Scanner(trivia_input(buffer.to_bytes()))
    let token = scanner.next()
    assert_eq(token.kind, Identifier)
    assert_true(token.newline_before())
    assert_eq(scanner.comments().length(), 1)
    let comment = scanner.comments()[0]
    assert_eq(comment.kind, Hashbang)
    assert_eq(comment.span.start, prefix.length())
    assert_eq(comment.span.end, prefix.length() + 5)
  }
  for bytes in [b" #!x", b"\n#!x", b"x#!y"] {
    let scanner = @lexer.Scanner(trivia_input(bytes))
    for ;; {
      if scanner.next().kind == Eof {
        break
      }
    }
    assert_eq(scanner.comments().length(), 0)
    assert_true(scanner.diagnostics().length() > 0)
  }
  let only = @lexer.Scanner(trivia_input(b"#!"))
  assert_eq(only.peek().kind, Eof)
  assert_eq(only.comments().length(), 1)
  assert_eq(only.comments()[0].span, { start: 0, end: 2, })
}

///|
test "Annex B HTML comments are explicit and close only after a line boundary" {
  let cases : Array[(Bytes, Int32)] = [
    (b"<!-- \xe4\xb8\xad\nconst x=1;", 1),
    (b"\n--> comment\nconst x=1;", 1),
    (b"/*\n*/ --> comment\nconst x=1;", 2),
  ]
  for (bytes, count) in cases {
    let script = @lexer.Scanner(trivia_input(bytes), html_comments=true)
    let token = script.peek()
    assert_eq(token.kind, KwConst)
    assert_true(token.newline_before())
    assert_eq(script.comments().length(), count)
    assert_eq(script.next(), token)
    assert_eq(script.comments().length(), count)
    assert_eq(script.diagnostics().length(), 0)
    let module_scanner = @lexer.Scanner(
      trivia_input(bytes),
      html_comments=false,
    )
    assert_eq(
      module_scanner.next().kind,
      if bytes[0] == b'<' {
        LessThan
      } else {
        MinusMinus
      },
    )
    for ;; {
      if module_scanner.next().kind == Eof {
        break
      }
    }
    assert_eq(module_scanner.diagnostics().length(), 0)
    assert_eq(
      module_scanner.comments().length(),
      if count == 2 {
        1
      } else {
        0
      },
    )
  }
  let misplaced = @lexer.Scanner(
    trivia_input(b"x --> text"),
    html_comments=true,
  )
  for ;; {
    if misplaced.next().kind == Eof {
      break
    }
  }
  assert_eq(misplaced.comments().length(), 0)
  assert_eq(misplaced.diagnostics().length(), 0)
  let string = @lexer.Scanner(trivia_input(b"'<!-- -->'"), html_comments=true)
  assert_eq(string.next().kind, StringLiteral)
  assert_eq(string.comments().length(), 0)
}

///|
test "trivia prefixes stop at the source view boundary" {
  let cases : Array[(BytesView, @lexer.TokenKind)] = [
    (b"x//"[1:2], Slash),
    (b"x/*"[1:2], Slash),
    (b"x/="[1:3], SlashEquals),
    (b"x<!--"[1:4], LessThan),
    (b"x-->"[1:3], MinusMinus),
    (b"x#!"[1:2], Unknown),
  ]
  for (bytes, kind) in cases {
    let scanner = @lexer.Scanner(trivia_input(bytes), html_comments=true)
    assert_eq(scanner.next().kind, kind)
    assert_true(scanner.comments().is_empty())
  }
}

///|
test "all payload bytes in skipped block comments are validated and consumed once" {
  for value in 0..<256 {
    let buffer = @buffer.Buffer()
    buffer.write_bytesview(b"/* ")
    buffer.write_byte(value.to_byte())
    buffer.write_bytesview(b" */x")
    let scanner = @lexer.Scanner(
      trivia_input(buffer.to_bytes()),
      comments=Skip,
      tokens=true,
    )
    let token = scanner.peek()
    assert_eq(token.kind, Identifier)
    assert_eq(token.span.start, 7)
    assert_eq(scanner.next(), token)
    assert_eq(scanner.comments().length(), 0)
    assert_eq(scanner.diagnostics().length(), if value < 128 { 0 } else { 1 })
    assert_eq(scanner.next().kind, Eof)
    assert_eq(scanner.tokens().length(), 2)
  }
}
