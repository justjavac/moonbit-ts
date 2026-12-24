///|
fn line_source(bytes : BytesView) -> @source.SourceText {
  @source.SourceText(bytes, file_id=@source.FileId::from_index(0).unwrap())
}

///|
test "line prefixes and exact UTF16 coordinates account for CRLF and astral text" {
  let source = line_source(b"a\xf0\x9f\x98\x80\r\nb\xe2\x80\xa8c\rd\n")
  let map = @source.LineMap(source, invalid_utf8=Reject)
  assert_eq(map.line_count(), 5)
  for line, offset in [0, 7, 11, 13, 15] {
    assert_eq(map.line_start(line), Some(offset))
  }
  let positions : Array[(Int32, Int32, Int32, Int32)] = [
    (0, 0, 0, 0),
    (1, 1, 0, 1),
    (5, 3, 0, 3),
    (6, 4, 0, 4),
    (7, 5, 1, 0),
    (8, 6, 1, 1),
    (11, 7, 2, 0),
    (12, 8, 2, 1),
    (13, 9, 3, 0),
    (14, 10, 3, 1),
    (15, 11, 4, 0),
  ]
  for (byte_offset, utf16_offset, line, column) in positions {
    assert_eq(map.position(byte_offset), {
      byte_offset,
      utf16_offset,
      line,
      column,
    })
    assert_eq(map.byte_offset(line, column), byte_offset)
  }
}

///|
test "line mapping rejects split bytes surrogate units and noncanonical columns" {
  let map = @source.LineMap(line_source(b"a\xf0\x9f\x98\x80\r\nb\xe2\x80\xa8"))
  for offset in [2, 3, 4, 9, 10] {
    try map.position(offset) catch {
      @source.LineMapError::ByteOffsetInsideScalar(actual) =>
        assert_eq(actual, offset)
      _ => fail("wrong position failure")
    } noraise {
      _ => fail("expected scalar interior failure")
    }
  }
  for offset in [-2147483648, -1, 12, 2147483647] {
    try map.position(offset) catch {
      @source.LineMapError::InvalidByteOffset(actual) =>
        assert_eq(actual, offset)
      _ => fail("wrong offset failure")
    } noraise {
      _ => fail("expected offset bounds failure")
    }
  }
  try map.byte_offset(0, 2) catch {
    @source.LineMapError::ColumnInsideSurrogatePair(line~, column~) => {
      assert_eq(line, 0)
      assert_eq(column, 2)
    }
    _ => fail("wrong UTF16 failure")
  } noraise {
    _ => fail("expected split surrogate pair")
  }
  for (line, column) in [(0, -1), (0, 5), (1, 2), (2, 1)] {
    try map.byte_offset(line, column) catch {
      @source.LineMapError::InvalidColumn(
        line=actual_line,
        column=actual_column,
      ) => {
        assert_eq(actual_line, line)
        assert_eq(actual_column, column)
      }
      _ => fail("wrong column failure")
    } noraise {
      _ => fail("expected canonical column bounds")
    }
  }
  assert_true(map.line_start(-1) is None)
  assert_true(map.line_start(3) is None)
  try map.byte_offset(3, 0) catch {
    @source.LineMapError::InvalidLine(3) => ()
    _ => fail("wrong line failure")
  } noraise {
    _ => fail("expected line bounds")
  }
}

///|
test "malformed source replacement keeps byte boundaries and strict indexing rejects" {
  let source = line_source(b"A\xe2\x82\n\xffB")
  let map = @source.LineMap(source, invalid_utf8=Replace)
  assert_eq(map.line_count(), 2)
  assert_eq(map.line_start(1), Some(4))
  for offset in 0..<=source.length() {
    let position = map.position(offset)
    assert_eq(position.utf16_offset, offset)
    assert_eq(map.byte_offset(position.line, position.column), offset)
  }
  try @source.LineMap(source, invalid_utf8=Reject) catch {
    @source.LineMapError::InvalidUtf8(1) => ()
    _ => fail("wrong strict failure")
  } noraise {
    _ => fail("expected strict indexing failure")
  }
}

///|
test "empty BOM view ownership revisions and line budgets have explicit behavior" {
  let empty = @source.LineMap(line_source(b""), max_lines=1)
  assert_eq(empty.line_count(), 1)
  assert_eq(empty.position(0), {
    byte_offset: 0,
    utf16_offset: 0,
    line: 0,
    column: 0,
  })
  assert_eq(empty.byte_offset(0, 0), 0)
  let backing = b"\xff\xef\xbb\xbfX\r\n\xff"
  let source = line_source(backing[1:7])
  let map = @source.LineMap(source, invalid_utf8=Reject)
  assert_eq(map.position(3).utf16_offset, 1)
  assert_eq(map.position(4).column, 2)
  assert_eq(map.line_start(1), Some(6))
  let revised = source.revise(b"Y").unwrap()
  let new_map = @source.LineMap(revised)
  assert_eq(map.source().generation().raw(), 0UL)
  assert_eq(new_map.source().generation().raw(), 1UL)
  assert_eq(map.source().bytes(), b"\xef\xbb\xbfX\r\n")
  assert_eq(new_map.position(1).utf16_offset, 1)
  for budget in [0, 1] {
    try @source.LineMap(line_source(b"\n"), max_lines=budget) catch {
      @source.LineMapError::LineBudgetExceeded => ()
      _ => fail("wrong line budget failure")
    } noraise {
      _ => fail("expected line budget failure")
    }
  }
}

///|
test "deterministic mixed text round trips every byte boundary against UTF16 oracle" {
  let fragments : Array[Bytes] = [
    b"A", b"\xc2\xa0", b"\xe4\xb8\xad", b"\xf0\x9f\x98\x80", b"\r", b"\n", b"\r\n",
    b"\xe2\x80\xa8", b"\xe2\x80\xa9", b"\xef\xbb\xbf", b"\xcc\x81",
  ]
  let buffer = @buffer.Buffer()
  let mut random = 0x12345678U
  for _ in 0..<512 {
    random = random * 1664525U + 1013904223U
    buffer.write_bytesview(
      fragments[(random % fragments.length().reinterpret_as_uint()).reinterpret_as_int()],
    )
  }
  let bytes = buffer.to_bytes()
  let map = @source.LineMap(line_source(bytes), invalid_utf8=Reject)
  for offset in 0..<=bytes.length() {
    try map.position(offset) catch {
      @source.LineMapError::ByteOffsetInsideScalar(_) =>
        assert_true(bytes[offset] >= b'\x80' && bytes[offset] <= b'\xbf')
      _ => fail("unexpected byte-boundary failure")
    } noraise {
      position => {
        assert_eq(map.byte_offset(position.line, position.column), offset)
        assert_eq(
          position.utf16_offset,
          @utf8.decode(bytes[:offset], ignore_bom=false).length(),
        )
      }
    }
  }
}

///|
test "long minified lines query sparse scalar boundaries in both directions" {
  let buffer = @buffer.Buffer()
  for _ in 0..<4096 {
    buffer.write_bytesview(b"abc\xf0\x9f\x98\x80\xe4\xb8\xad")
  }
  let bytes = buffer.to_bytes()
  let map = @source.LineMap(line_source(bytes), invalid_utf8=Reject)
  assert_eq(map.line_count(), 1)
  for group in [0, 1, 25, 26, 51, 52, 1023, 2048, 4095] {
    for
      (local_byte, local_unit) in [
        (0, 0),
        (1, 1),
        (2, 2),
        (3, 3),
        (7, 5),
        (10, 6),
      ] {
      let byte = group * 10 + local_byte
      let unit = group * 6 + local_unit
      let position = map.position(byte)
      assert_eq(position.line, 0)
      assert_eq(position.column, unit)
      assert_eq(position.utf16_offset, unit)
      assert_eq(map.byte_offset(0, unit), byte)
    }
    try map.byte_offset(0, group * 6 + 4) catch {
      @source.LineMapError::ColumnInsideSurrogatePair(..) => ()
      _ => fail("wrong long-line split failure")
    } noraise {
      _ => fail("expected long-line split failure")
    }
  }
  try map.byte_offset(0, 2147483647) catch {
    @source.LineMapError::InvalidColumn(..) => ()
    _ => fail("wrong oversized column failure")
  } noraise {
    _ => fail("expected oversized column failure")
  }
}
