///|
fn Parser::new(text : String) -> Parser {
  { text, pos: 0, }
}

///|
fn is_digit(ch : Char) -> Bool {
  ch >= '0' && ch <= '9'
}

///|
fn is_hex_letter(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'f') || (ch >= 'A' && ch <= 'F')
}

///|
fn is_hex_letter_or_digit(ch : Char) -> Bool {
  is_digit(ch) || is_hex_letter(ch)
}

///|
fn is_ident_start(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || ch == '_'
}

///|
fn is_ident_char(ch : Char) -> Bool {
  is_ident_start(ch) || is_digit(ch)
}

///|
/// The whitespace the text format skips. Vertical tab and form feed are in the
/// list because the grammar treats them as space.
fn is_space_char(ch : Char) -> Bool {
  let code = ch.to_int()
  code == 32 || (code >= 9 && code <= 13)
}

///|
fn Parser::skip(self : Parser) -> Unit {
  while self.pos < self.text.length() {
    let ch = char_at(self.text, self.pos)
    if is_space_char(ch) {
      self.pos = self.pos + 1
    } else if ch == '#' {
      while self.pos < self.text.length() &&
            char_at(self.text, self.pos) != '\n' {
        self.pos = self.pos + 1
      }
    } else {
      break
    }
  }
}

///|
fn Parser::peek(self : Parser) -> Char? {
  self.skip()
  if self.pos < self.text.length() {
    Some(char_at(self.text, self.pos))
  } else {
    None
  }
}

///|
fn Parser::eof(self : Parser) -> Bool {
  self.skip()
  self.pos >= self.text.length()
}

///|
fn Parser::expect(self : Parser, ch : Char) -> Unit raise Refused {
  self.skip()
  if self.pos >= self.text.length() || char_at(self.text, self.pos) != ch {
    raise Syntax("expected " + ch.to_string(), self.pos)
  }
  self.pos = self.pos + 1
}

///|
fn Parser::take(self : Parser, ch : Char) -> Bool {
  self.skip()
  if self.pos < self.text.length() && char_at(self.text, self.pos) == ch {
    self.pos = self.pos + 1
    true
  } else {
    false
  }
}

///|
fn Parser::finish(self : Parser) -> Unit raise Refused {
  self.skip()
  if self.pos < self.text.length() {
    raise Syntax("trailing input", self.pos)
  }
}

///|
fn Parser::read_ident(self : Parser) -> String raise Refused {
  self.skip()
  let start = self.pos
  if self.pos >= self.text.length() ||
    !is_ident_start(char_at(self.text, self.pos)) {
    raise Syntax("expected a name", self.pos)
  }
  self.pos = self.pos + 1
  while self.pos < self.text.length() &&
        is_ident_char(char_at(self.text, self.pos)) {
    self.pos = self.pos + 1
  }
  self.text[start:self.pos].to_owned()
}

///|
/// Read one numeric token: an optional sign, then a decimal or hexadecimal
/// literal, optionally with a fraction, an exponent and a float suffix. The
/// token is returned verbatim because the field's type decides which forms are
/// legal: `012` is a valid integer token and an invalid float token, `0x1` the
/// other way round.
fn Parser::read_number_token(self : Parser) -> String raise Refused {
  self.skip()
  let start = self.pos
  if self.pos < self.text.length() {
    let ch = char_at(self.text, self.pos)
    if ch == '+' || ch == '-' {
      self.pos = self.pos + 1
    }
  }
  if self.pos + 1 < self.text.length() &&
    char_at(self.text, self.pos) == '0' &&
    (
      char_at(self.text, self.pos + 1) == 'x' ||
      char_at(self.text, self.pos + 1) == 'X'
    ) {
    self.pos = self.pos + 2
    let hex_start = self.pos
    while self.pos < self.text.length() &&
          (
            is_digit(char_at(self.text, self.pos)) ||
            is_hex_letter(char_at(self.text, self.pos))
          ) {
      self.pos = self.pos + 1
    }
    if self.pos == hex_start {
      raise Syntax("expected a digit after 0x", self.pos)
    }
    return self.text[start:self.pos].to_owned()
  }
  let mut whole_digits = 0
  while self.pos < self.text.length() && is_digit(char_at(self.text, self.pos)) {
    self.pos = self.pos + 1
    whole_digits = whole_digits + 1
  }
  let mut fraction_digits = 0
  if self.pos < self.text.length() && char_at(self.text, self.pos) == '.' {
    self.pos = self.pos + 1
    while self.pos < self.text.length() &&
          is_digit(char_at(self.text, self.pos)) {
      self.pos = self.pos + 1
      fraction_digits = fraction_digits + 1
    }
  }
  if whole_digits == 0 && fraction_digits == 0 {
    self.pos = start
    raise Syntax("expected a number", start)
  }
  if self.pos < self.text.length() &&
    (char_at(self.text, self.pos) == 'e' || char_at(self.text, self.pos) == 'E') {
    let mark = self.pos
    self.pos = self.pos + 1
    if self.pos < self.text.length() &&
      (
        char_at(self.text, self.pos) == '+' ||
        char_at(self.text, self.pos) == '-'
      ) {
      self.pos = self.pos + 1
    }
    let exponent_start = self.pos
    while self.pos < self.text.length() &&
          is_digit(char_at(self.text, self.pos)) {
      self.pos = self.pos + 1
    }
    if self.pos == exponent_start {
      // `1e` is not an exponent; leave the `e` for the caller to reject.
      self.pos = mark
    }
  }
  if self.pos < self.text.length() &&
    (char_at(self.text, self.pos) == 'f' || char_at(self.text, self.pos) == 'F') {
    self.pos = self.pos + 1
  }
  self.text[start:self.pos].to_owned()
}
