///|
/// Read a bracketed name. Whitespace and comments are dropped, which is how a
/// type URL spread over several lines is read, and a `%` has to introduce two
/// hex digits so a broken percent escape is refused here rather than silently
/// kept.
fn Parser::read_bracket(self : Parser) -> String raise Refused {
  self.skip()
  let start = self.pos
  self.expect('[')
  let name = Buffer()
  while true {
    if self.pos >= self.text.length() {
      raise Syntax("unterminated name", start)
    }
    let ch = char_at(self.text, self.pos)
    if ch == ']' {
      self.pos = self.pos + 1
      break
    }
    if is_space_char(ch) {
      self.pos = self.pos + 1
    } else if ch == '#' {
      while self.pos < self.text.length() &&
            char_at(self.text, self.pos) != '\n' {
        self.pos = self.pos + 1
      }
    } else if ch == '%' {
      if self.pos + 2 >= self.text.length() ||
        !is_hex_letter_or_digit(char_at(self.text, self.pos + 1)) ||
        !is_hex_letter_or_digit(char_at(self.text, self.pos + 2)) {
        raise Syntax("bad percent escape", self.pos)
      }
      for offset in 0..<3 {
        name.write_string_utf8(
          char_at(self.text, self.pos + offset).to_string(),
        )
      }
      self.pos = self.pos + 3
    } else {
      name.write_string_utf8(ch.to_string())
      self.pos = self.pos + 1
    }
  }
  let text = name.to_bytes()
  let name = @utf8.decode(text) catch { _ => raise Syntax("bad name", start) }
  if name.length() == 0 {
    raise Syntax("empty name", start)
  }
  name
}

///|
fn Parser::read_hex_digit(self : Parser) -> Int32 raise Refused {
  if self.pos >= self.text.length() {
    raise Syntax("expected a hex digit", self.pos)
  }
  let ch = char_at(self.text, self.pos)
  self.pos = self.pos + 1
  if is_digit(ch) {
    ch.to_int() - '0'.to_int()
  } else if ch >= 'a' && ch <= 'f' {
    ch.to_int() - 'a'.to_int() + 10
  } else if ch >= 'A' && ch <= 'F' {
    ch.to_int() - 'A'.to_int() + 10
  } else {
    raise Syntax("expected a hex digit", self.pos)
  }
}

///|
fn write_utf8(out : Buffer, code : Int32) -> Unit {
  if code < 0x80 {
    out.write_byte(code.to_byte())
  } else if code < 0x800 {
    out.write_byte((0xC0 | (code >> 6)).to_byte())
    out.write_byte((0x80 | (code & 0x3F)).to_byte())
  } else if code < 0x10000 {
    out.write_byte((0xE0 | (code >> 12)).to_byte())
    out.write_byte((0x80 | ((code >> 6) & 0x3F)).to_byte())
    out.write_byte((0x80 | (code & 0x3F)).to_byte())
  } else {
    out.write_byte((0xF0 | (code >> 18)).to_byte())
    out.write_byte((0x80 | ((code >> 12) & 0x3F)).to_byte())
    out.write_byte((0x80 | ((code >> 6) & 0x3F)).to_byte())
    out.write_byte((0x80 | (code & 0x3F)).to_byte())
  }
}

///|
fn Parser::read_string_literal(self : Parser) -> Bytes raise Refused {
  self.skip()
  let start = self.pos
  let quote = if self.pos < self.text.length() {
    char_at(self.text, self.pos)
  } else {
    raise Syntax("expected a string", self.pos)
  }
  if quote != '"' && quote != '\'' {
    raise Syntax("expected a string", self.pos)
  }
  self.pos = self.pos + 1
  let out = Buffer()
  while true {
    if self.pos >= self.text.length() {
      raise Syntax("unterminated string", start)
    }
    let ch = char_at(self.text, self.pos)
    if ch == quote {
      self.pos = self.pos + 1
      return out.to_bytes()
    }
    if ch == '\n' {
      raise Syntax("a string literal cannot span lines", self.pos)
    }
    if ch == '\\' {
      self.pos = self.pos + 1
      if self.pos >= self.text.length() {
        raise Syntax("unterminated escape", self.pos)
      }
      let esc = char_at(self.text, self.pos)
      self.pos = self.pos + 1
      if esc == 'n' {
        out.write_byte(0x0A)
      } else if esc == 'r' {
        out.write_byte(0x0D)
      } else if esc == 't' {
        out.write_byte(0x09)
      } else if esc == 'a' {
        out.write_byte(0x07)
      } else if esc == 'b' {
        out.write_byte(0x08)
      } else if esc == 'f' {
        out.write_byte(0x0C)
      } else if esc == 'v' {
        out.write_byte(0x0B)
      } else if esc == '?' || esc == '\\' || esc == '\'' || esc == '"' {
        out.write_byte(esc.to_int().to_byte())
      } else if esc == 'x' || esc == 'X' {
        let high = self.read_hex_digit()
        let low = self.read_hex_digit()
        out.write_byte(((high << 4) | low).to_byte())
      } else if esc >= '0' && esc <= '7' {
        let mut value = esc.to_int() - '0'.to_int()
        let mut count = 1
        while count < 3 &&
              self.pos < self.text.length() &&
              char_at(self.text, self.pos) >= '0' &&
              char_at(self.text, self.pos) <= '7' {
          value = value * 8 +
            (char_at(self.text, self.pos).to_int() - '0'.to_int())
          self.pos = self.pos + 1
          count = count + 1
        }
        out.write_byte(value.to_byte())
      } else if esc == 'u' || esc == 'U' {
        let count = if esc == 'u' { 4 } else { 8 }
        let mut code = 0
        for _ in 0..<count {
          code = code * 16 + self.read_hex_digit()
        }
        if code > 0x10FFFF || (code >= 0xD800 && code <= 0xDFFF) {
          raise Syntax("invalid code point in escape", self.pos)
        }
        write_utf8(out, code)
      } else {
        raise Syntax("unknown escape", self.pos)
      }
    } else {
      let bytes = @utf8.encode(ch.to_string())
      for i in 0..<bytes.length() {
        out.write_byte(bytes[i])
      }
      self.pos = self.pos + 1
    }
  }
  out.to_bytes()
}

///|
/// One string value, which may be several adjacent literals: they are joined,
/// so `'first' "second"` is one value.
fn Parser::read_string(self : Parser) -> Bytes raise Refused {
  let out = Buffer()
  let mut seen = false
  while true {
    match self.peek() {
      Some(ch) =>
        if ch == '"' || ch == '\'' {
          let piece = self.read_string_literal()
          for i in 0..<piece.length() {
            out.write_byte(piece[i])
          }
          seen = true
        } else {
          break
        }
      None => break
    }
  }
  if !seen {
    raise Syntax("expected a string", self.pos)
  }
  out.to_bytes()
}

// -- numbers ----------------------------------------------------------------

///|
/// Split an integer token into sign, base and digits. A leading `0x` selects
/// base 16 and any other leading zero selects base 8, which is what makes
