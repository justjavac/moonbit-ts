///|
/// One immutable placeholder releases discarded diagnostic payloads on rescan.
let rescan_placeholder : @diagnostics.Diagnostic = @diagnostics.Diagnostic(
  UnexpectedToken,
  { start: 0, end: 0, },
)

///|
/// Mutable scalar scanner with full trivia and Unicode/escaped identifier rules.
///
/// It validates UTF-8 in every consumed region, including comments/strings.
/// Lexical goals and bounded checkpoint transactions are explicit.
#warnings("-pub_struct_all_private")
pub struct Scanner {
  priv source : @source.SourceText
  priv bytes : BytesView
  priv collect_comments : Bool
  priv collect_tokens : Bool
  priv simple_tokens : Bool
  priv html_comments : Bool
  priv diagnostics : Array[@diagnostics.Diagnostic]
  priv comments : Array[Comment]
  priv tokens : Array[Token]
  priv mut cursor : Int32
  priv mut emitted_eof : Bool
  priv mut eof_flags : UInt32
  priv mut line_start : Bool
  priv mut has_peek : Bool
  priv mut peek_position : Int32
  priv mut peek_token : Token
  priv mut last_diagnostics : Int32
  priv mut last_tokens : Int32
  priv mut last_goal : LexicalGoal
  priv mut last_start : Int32
  priv mut last_comments : Int32
  priv mut last_trivia_diagnostics : Int32
  priv mut last_line_start : Bool
  priv mut active_checkpoints : Array[CheckpointMark]?
  priv mut checkpoint_nonce : UInt64
  priv mut scanned_work : UInt64
  priv max_checkpoints : Int32
  priv bulk_policy : BulkPolicy
  priv mut simd_bytes : FixedArray[Byte]?
}

///|
/// Create an owning scanner; optional token retention is off by default.
///
/// html_comments enables script-only Annex B single-line HTML comments. The
/// parser passes this for Script/CommonJs source targets and disables it for
/// Module. Hashbang remains restricted to the beginning of the declared view,
/// with the explicitly supported leading UTF-8 BOM.
pub fn Scanner::Scanner(
  source : @source.SourceText,
  comments~ : CommentPolicy = Collect,
  tokens~ : Bool = false,
  html_comments~ : Bool = false,
  max_checkpoints~ : Int32 = 128,
  bulk~ : BulkPolicy = Scalar,
  token_capacity~ : Int32 = 0,
  comment_capacity~ : Int32 = 0,
) -> Scanner {
  {
    source,
    bytes: source.bytes(),
    collect_comments: comments == Collect,
    collect_tokens: tokens,
    simple_tokens: comments is Skip && bulk is Scalar && source.length() >= 1024,
    html_comments,
    diagnostics: [],
    comments: Array(
      capacity=if comments == Collect {
        Int32::max(0, comment_capacity)
      } else {
        0
      },
    ),
    tokens: Array(
      capacity=if tokens { Int32::max(0, token_capacity) } else { 0 },
    ),
    cursor: 0,
    emitted_eof: false,
    eof_flags: 0U,
    line_start: true,
    has_peek: false,
    peek_position: 0,
    peek_token: { kind: Eof, flags: 0U, span: { start: 0, end: 0, }, },
    last_diagnostics: 0,
    last_tokens: 0,
    last_goal: Div,
    last_start: 0,
    last_comments: 0,
    last_trivia_diagnostics: 0,
    last_line_start: true,
    active_checkpoints: None,
    checkpoint_nonce: 0UL,
    scanned_work: 0UL,
    max_checkpoints,
    bulk_policy: bulk,
    simd_bytes: None,
  }
}

///|
/// Read the current byte cursor, relative to the owning source view.
pub fn Scanner::position(self : Scanner) -> Int32 {
  if self.has_peek {
    self.peek_position
  } else {
    self.cursor
  }
}

///|
/// Return cumulative bytes consumed by actual scans, including trivia and rescans.
///
/// Cached peek/next and EOF reuse add zero. Checkpoint rewind restores the
/// logical cursor and tables while this monotonic work counter survives.
/// The UInt64 counter saturates at its maximum rather than wrapping.
pub fn Scanner::scanned_bytes(self : Scanner) -> UInt64 {
  self.scanned_work
}

///|
fn Scanner::scan_raw(self : Scanner, goal : LexicalGoal) -> Token {
  let start = self.cursor
  let token = self.scan_token(goal)
  self.count_scanned(self.cursor - start)
  token
}

///|
#inline
fn Scanner::count_scanned(self : Scanner, bytes : Int32) -> Unit {
  let amount = bytes.to_uint64()
  if self.scanned_work > 0xffffffffffffffffUL - amount {
    self.scanned_work = 0xffffffffffffffffUL
  } else {
    self.scanned_work += amount
  }
}

///|
/// Read the owning source identity and byte view used by this scanner.
pub fn Scanner::source(self : Scanner) -> @source.SourceText {
  self.source
}

///|
/// Read the lexical goal used for the current token or pending lookahead.
///
/// The value is source-local context for grammar speculation; reading it does
/// not scan, consume a pending token or allocate a table.
pub fn Scanner::current_goal(self : Scanner) -> LexicalGoal {
  self.last_goal
}

///|
/// Read accumulated structural diagnostics; copying is required for a snapshot.
pub fn Scanner::diagnostics(
  self : Scanner,
) -> ArrayView[@diagnostics.Diagnostic] {
  self.diagnostics[:]
}

///|
/// Read collected source comment spans, without materializing their text.
pub fn Scanner::comments(self : Scanner) -> ArrayView[Comment] {
  self.comments[:]
}

///|
/// Read optional scanned tokens, including a pending peek; EOF is retained once.
pub fn Scanner::tokens(self : Scanner) -> ArrayView[Token] {
  self.tokens[:]
}

///|
/// Current retained-token capacity in elements, independent of the logical length.
///
/// token_capacity reserves only when tokens=true; negative hints mean zero.
/// Rewind restores lengths and keeps reusable capacity. Core/backend versions
/// can choose different growth policies, so capacity is observation, not schema.
pub fn Scanner::token_capacity(self : Scanner) -> Int32 {
  self.tokens.capacity()
}

///|
/// Current retained-comment capacity; Skip ignores any reservation hint.
pub fn Scanner::comment_capacity(self : Scanner) -> Int32 {
  self.comments.capacity()
}

///|
/// Current diagnostic capacity, including unused reusable slots after rewind.
pub fn Scanner::diagnostic_capacity(self : Scanner) -> Int32 {
  self.diagnostics.capacity()
}

///|
/// Append a structural error without formatting a message.
fn Scanner::error(
  self : Scanner,
  code : @diagnostics.Code,
  start : Int32,
  end : Int32,
) -> Unit {
  self.diagnostics.push(@diagnostics.Diagnostic(code, { start, end, }))
}

///|
/// Decode and validate the next non-ASCII character in any lexical region.
fn Scanner::rune(self : Scanner) -> @source.Rune {
  let rune = @source.decode_rune(self.bytes, self.cursor)
  if !rune.valid {
    self.error(InvalidUtf8, self.cursor, self.cursor + rune.width)
  }
  rune
}

///|
/// Retain one source comment only when requested.
fn Scanner::comment(self : Scanner, kind : CommentKind, start : Int32) -> Unit {
  if self.collect_comments {
    self.comments.push({ kind, span: { start, end: self.cursor, }, })
  }
}

///|
/// Skip trivia while validating all skipped Unicode and tracking line breaks.
fn Scanner::trivia(self : Scanner, script : Bool) -> Bool {
  let use_bulk = self.bulk_policy == Simd
  let mut newline = false
  let length = self.bytes.length()
  for ;; {
    if self.cursor >= length {
      break
    }
    let byte = self.bytes[self.cursor]
    if byte == b' ' || byte == b'\t' || byte == b'\x0b' || byte == b'\x0c' {
      self.cursor = if use_bulk {
        self.ascii_end(Whitespace, self.cursor + 1)
      } else {
        // Already classified this byte as horizontal whitespace.
        for cursor = self.cursor + 1; cursor < length &&
           self.bytes.unsafe_get(cursor) == byte; {
          continue cursor + 1
        } nobreak {
          cursor
        }
      }
      continue
    }
    if byte == b'\r' || byte == b'\n' {
      newline = true
      self.line_start = true
      self.cursor += 1
      continue
    }
    if byte >= b'\x80' {
      let rune = @source.decode_rune(self.bytes, self.cursor)
      if rune.valid && (whitespace(rune.code) || line_terminator(rune.code)) {
        if line_terminator(rune.code) {
          newline = true
          self.line_start = true
        }
        self.cursor += rune.width
        continue
      }
    }
    let hashbang = script &&
      byte == b'#' &&
      length - self.cursor >= 2 &&
      self.bytes[self.cursor + 1] == b'!' &&
      (
        self.cursor == 0 ||
        (self.cursor == 3 && self.bytes[:3] == b"\xef\xbb\xbf")
      )
    let line = byte == b'/' &&
      length - self.cursor >= 2 &&
      self.bytes[self.cursor + 1] == b'/'
    let block = byte == b'/' &&
      length - self.cursor >= 2 &&
      self.bytes[self.cursor + 1] == b'*'
    let html_open = script &&
      self.html_comments &&
      byte == b'<' &&
      length - self.cursor >= 4 &&
      self.bytes[self.cursor + 1] == b'!' &&
      self.bytes[self.cursor + 2] == b'-' &&
      self.bytes[self.cursor + 3] == b'-'
    let html_close = script &&
      self.html_comments &&
      self.line_start &&
      byte == b'-' &&
      length - self.cursor >= 3 &&
      self.bytes[self.cursor + 1] == b'-' &&
      self.bytes[self.cursor + 2] == b'>'
    if line || hashbang || html_open || html_close {
      let start = self.cursor
      self.cursor += if html_open { 4 } else if html_close { 3 } else { 2 }
      for ;; {
        if self.cursor >= length {
          break
        }
        let byte = self.bytes[self.cursor]
        if byte == b'\r' || byte == b'\n' {
          break
        }
        if byte >= b'\x80' {
          let rune = self.rune()
          if rune.valid && line_terminator(rune.code) {
            break
          }
          self.cursor += rune.width
        } else {
          self.cursor = if use_bulk {
            self.ascii_end(LineComment, self.cursor + 1)
          } else {
            comment_ascii_end(self.bytes, self.cursor + 1, block=false)
          }
        }
      }
      self.comment(if hashbang { Hashbang } else { Line }, start)
      continue
    }
    if block {
      let start = self.cursor
      self.cursor += 2
      let mut closed = false
      for ;; {
        if self.cursor >= length {
          break
        }
        let byte = self.bytes[self.cursor]
        if byte == b'*' &&
          length - self.cursor >= 2 &&
          self.bytes[self.cursor + 1] == b'/' {
          self.cursor += 2
          closed = true
          break
        }
        if byte == b'\r' || byte == b'\n' {
          newline = true
          self.line_start = true
        }
        if byte >= b'\x80' {
          let rune = self.rune()
          if rune.valid && line_terminator(rune.code) {
            newline = true
            self.line_start = true
          }
          self.cursor += rune.width
        } else {
          self.cursor = if byte == b'*' || byte == b'\r' || byte == b'\n' {
            self.cursor + 1
          } else if use_bulk {
            self.ascii_end(BlockComment, self.cursor + 1)
          } else {
            comment_ascii_end(self.bytes, self.cursor + 1, block=true)
          }
        }
      }
      if !closed {
        self.error(UnterminatedComment, start, self.cursor)
      }
      self.comment(Block, start)
      continue
    }
    break
  }
  newline
}

///|
/// ASCII identifier continuation, with no String allocation.
#inline
fn identifier_byte(byte : Byte) -> Bool {
  (byte >= b'a' && byte <= b'z') ||
  (byte >= b'A' && byte <= b'Z') ||
  (byte >= b'0' && byte <= b'9') ||
  byte == b'_' ||
  byte == b'$'
}

///|
/// Scan one non-trivia token using the parser's explicit lexical target.
fn Scanner::scan_at(
  self : Scanner,
  start : Int32,
  initial_flags : UInt32,
  goal : LexicalGoal,
) -> Token {
  let length = self.bytes.length()
  let mut flags = initial_flags
  let kind : TokenKind = if start == length {
    Eof
  } else {
    let byte = self.bytes[self.cursor]
    if goal == JsxText {
      let text = self.jsx_text()
      flags = flags | text.flags
      text.kind
    } else if goal == JsxTag || goal == JsxAttribute {
      if byte == b'\'' || byte == b'"' {
        let value = self.jsx_attribute()
        flags = flags | value.flags
        value.kind
      } else if byte >= b'\x80' || (ascii_flags(byte) & ASCII_ID_START) != 0U {
        self.jsx_identifier()
      } else {
        let single : TokenKind? = match byte {
          b'<' => Some(LessThan)
          b'>' => Some(GreaterThan)
          b'/' => Some(Slash)
          b'=' => Some(Equals)
          b'{' => Some(LeftBrace)
          b'}' => Some(RightBrace)
          b'.' => Some(Dot)
          b':' => Some(Colon)
          _ => None
        }
        if single is Some(kind) {
          self.cursor += 1
          kind
        } else if byte == b'\\' {
          self.cursor += 1
          self.error(InvalidIdentifierEscape, start, self.cursor)
          Unknown
        } else {
          let matched = punctuator(self.bytes, self.cursor)
          self.cursor += matched.length
          if matched.kind == Unknown {
            self.error(UnexpectedToken, start, self.cursor)
          }
          matched.kind
        }
      }
    } else {
      match byte {
        b'`' | b'}' if byte == b'`' ||
          goal is (TemplateTail | RegExpOrTemplateTail) => {
          let template = self.template(byte == b'}')
          flags = flags | template.flags
          if template.closed && template.invalid_utf8 < 0 {
            template.kind
          } else {
            Unknown
          }
        }
        b'/' if goal is (RegExp | RegExpOrTemplateTail) => {
          let regexp = self.regexp()
          flags = flags | regexp.flags
          if regexp.closed &&
            !regexp.invalid_body &&
            !regexp.invalid_flags &&
            regexp.invalid_utf8 < 0 {
            RegExpLiteral
          } else {
            Unknown
          }
        }
        b'0'..<=b'9' | b'.' if byte != b'.' ||
          (length - start >= 2 && self.bytes[start + 1] is (b'0'..<=b'9')) => {
          let number = self.number()
          flags = flags | number.flags
          number.kind
        }
        b'a'..<=b'z'
        | b'A'..<=b'Z'
        | b'_'
        | b'$'
        | b'\\'
        | b'#'
        | b'\x80'..<=b'\xff' => {
          let name = self.identifier(private=byte == b'#')
          flags = flags | name.flags
          name.kind
        }
        b'"' | b'\'' => {
          let string = self.string()
          flags = flags | string.flags
          string.kind
        }
        _ => {
          let matched = punctuator(self.bytes, start)
          self.cursor += matched.length
          if matched.kind is Unknown {
            self.error(UnsupportedSyntax, start, self.cursor)
          }
          matched.kind
        }
      }
    }
  }
  let token : Token = { kind, flags, span: { start, end: self.cursor, }, }
  if self.collect_tokens && (kind != Eof || !self.emitted_eof) {
    self.tokens.push(token)
  }
  if kind == Eof {
    self.emitted_eof = true
    self.eof_flags = flags
  } else {
    self.line_start = false
  }
  self.peek_token = token
  token
}

///|
/// Scan trivia once and save the current token's table bases for contextual rescan.
fn Scanner::scan_token(self : Scanner, goal : LexicalGoal) -> Token {
  if self.emitted_eof {
    let end = self.bytes.length()
    return { kind: Eof, flags: self.eof_flags, span: { start: end, end, }, }
  }
  if self.simple_tokens && goal is Div && self.try_simple_token() {
    if self.collect_tokens {
      self.last_tokens = self.tokens.length()
      self.tokens.push(self.peek_token)
    }
    return self.peek_token
  }
  self.last_start = self.cursor
  self.last_comments = self.comments.length()
  self.last_trivia_diagnostics = self.diagnostics.length()
  self.last_line_start = self.line_start
  let newline = if goal is JsxText {
    false
  } else {
    self.trivia(!(goal is (JsxTag | JsxAttribute)))
  }
  self.last_diagnostics = self.diagnostics.length()
  self.last_tokens = self.tokens.length()
  self.last_goal = goal
  self.scan_at(self.cursor, if newline { NEWLINE_BEFORE } else { 0U }, goal)
}

///|
/// Replace only the most recently scanned token, preserving its preceding trivia.
fn Scanner::rescan(self : Scanner, token : Token, goal : LexicalGoal) -> Bool {
  let old_tag = self.last_goal == JsxTag || self.last_goal == JsxAttribute
  let new_tag = goal == JsxTag || goal == JsxAttribute
  let replay = goal is JsxText ||
    self.last_goal is JsxText ||
    old_tag != new_tag
  if (token.kind == Eof && !(replay && self.last_start < self.bytes.length())) ||
    token != self.peek_token ||
    self.cursor != token.span.end {
    return false
  }
  let scanned_start = if replay { self.last_start } else { token.span.start }
  self.tokens.truncate(self.last_tokens)
  self.emitted_eof = false
  self.eof_flags = 0U
  self.invalidate_checkpoints(
    if replay {
      self.last_start
    } else {
      token.span.start
    },
    replay~,
  )
  let flags = if replay {
    self.comments.truncate(self.last_comments)
    self.diagnostics.truncate(self.last_trivia_diagnostics)
    self.cursor = self.last_start
    self.line_start = self.last_line_start
    let newline = if goal == JsxText { false } else { self.trivia(!new_tag) }
    self.last_diagnostics = self.diagnostics.length()
    if newline {
      NEWLINE_BEFORE
    } else {
      0U
    }
  } else {
    self.diagnostics.truncate(self.last_diagnostics)
    self.cursor = token.span.start
    token.flags & NEWLINE_BEFORE
  }
  self.diagnostics.release_unused(placeholder=rescan_placeholder)
  self.last_goal = goal
  ignore(self.scan_at(self.cursor, flags, goal))
  self.count_scanned(self.cursor - scanned_start)
  true
}

///|
/// Reinterpret the latest Slash/SlashEquals as regexp, or return None without mutation.
///
/// Lexical errors stay in diagnostics and produce Unknown. Both consumed and
/// pending-peek tokens are supported; the pending logical cursor is preserved.
/// The old token/its diagnostics are replaced once, with preceding comments kept.
pub fn Scanner::rescan_regexp(self : Scanner, token : Token) -> Token? {
  if token.kind != Slash && token.kind != SlashEquals {
    return None
  }
  if self.rescan(token, RegExp) {
    Some(self.peek_token)
  } else {
    None
  }
}

///|
/// Compare lexical goals directly without Eq trait dispatch.
#inline
fn same_goal(a : LexicalGoal, b : LexicalGoal) -> Bool {
  match a {
    Div => b is Div
    RegExp => b is RegExp
    TemplateTail => b is TemplateTail
    RegExpOrTemplateTail => b is RegExpOrTemplateTail
    JsxTag => b is JsxTag
    JsxText => b is JsxText
    JsxAttribute => b is JsxAttribute
  }
}

///|
/// Inspect the next token once while preserving the logical unread byte cursor.
///
/// The first peek performs lexical work and collects scanned trivia, diagnostics
/// and an optional token. Repeated peeks and the following next reuse that value,
/// so no table entry is duplicated. The physical cursor is private; position()
/// remains at its pre-peek value until next consumes the cached token.
/// Without a pending token Div is the default. An omitted goal reuses a pending
/// token's goal. Changing a pending peek goal replaces that token and its
/// diagnostics once. JSX text changes replay preceding raw trivia, including an
/// EOF peek over trailing whitespace or script-only HTML/hashbang trivia;
/// ordinary Div/RegExp rescans keep trivia.
pub fn Scanner::peek(self : Scanner, goal? : LexicalGoal) -> Token {
  let goal = match goal {
    Some(g) => g
    None => if self.has_peek { self.last_goal } else { Div }
  }
  if !self.has_peek {
    self.peek_position = self.cursor
    self.peek_token = self.scan_raw(goal)
    self.has_peek = true
  } else if !same_goal(self.last_goal, goal) {
    ignore(self.rescan(self.peek_token, goal))
  }
  self.peek_token
}

///|
/// Consume the next token, reusing a cached peek and retaining EOF only once.
/// An omitted goal consumes the cached peek; an explicit different goal rescans it.
pub fn Scanner::next(self : Scanner, goal? : LexicalGoal) -> Token {
  let goal = match goal {
    Some(g) => g
    None => if self.has_peek { self.last_goal } else { Div }
  }
  if self.has_peek {
    if !same_goal(self.last_goal, goal) {
      ignore(self.rescan(self.peek_token, goal))
    }
    self.has_peek = false
    self.peek_token
  } else {
    self.scan_raw(goal)
  }
}
