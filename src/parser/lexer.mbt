// A parser for the protocol buffer language, producing the descriptor shape
// `desc` builds from. Covers proto2, proto3 and editions: messages, fields,
// maps, oneofs, groups, enums, services, reserved and extension ranges.
// https://protobuf.dev/programming-guides/proto3/

///|
pub(all) suberror Refused {
  Syntax(String, Int32)
}

///|
pub impl Show for Refused with fn output(self, logger) {
  match self {
    Syntax(message, at) =>
      logger.write_string("syntax at " + at.to_string() + ": " + message)
  }
}

///|
pub extend Refused with Show::{to_string, output}

///|
priv struct Parser {
  text : String
  mut pos : Int32
}

///|
fn char_at(text : String, index : Int32) -> Char {
  text[index].to_int().to_char().unwrap_or('?')
}

///|
fn[T] append(items : Array[T], item : T) -> Array[T] {
  let out = items.copy()
  out.push(item)
  out
}

///|
fn Parser::new(text : String) -> Parser {
  { text, pos: 0, }
}

///|
fn Parser::error(self : Parser, message : String) -> Refused {
  Syntax(message, self.pos)
}

///|
fn Parser::skip(self : Parser) -> Unit {
  while self.pos < self.text.length() {
    let ch = char_at(self.text, self.pos)
    if ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r' {
      self.pos = self.pos + 1
    } else if ch == '/' &&
      self.pos + 1 < self.text.length() &&
      char_at(self.text, self.pos + 1) == '/' {
      self.pos = self.pos + 2
      while self.pos < self.text.length() &&
            char_at(self.text, self.pos) != '\n' {
        self.pos = self.pos + 1
      }
    } else if ch == '/' &&
      self.pos + 1 < self.text.length() &&
      char_at(self.text, self.pos + 1) == '*' {
      self.pos = self.pos + 2
      while self.pos + 1 < self.text.length() &&
            !(char_at(self.text, self.pos) == '*' &&
            char_at(self.text, self.pos + 1) == '/') {
        self.pos = self.pos + 1
      }
      self.pos = self.pos + 2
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
    raise self.error("expected " + ch.to_string())
  }
  self.pos = self.pos + 1
}

///|
fn Parser::accept(self : Parser, ch : Char) -> Bool {
  self.skip()
  if self.pos < self.text.length() && char_at(self.text, self.pos) == ch {
    self.pos = self.pos + 1
    true
  } else {
    false
  }
}

///|
fn Parser::accept_word(self : Parser, word : String) -> Bool {
  let save = self.pos
  self.skip()
  let token = self.read_ident() catch {
    _ => {
      self.pos = save
      return false
    }
  }
  if token == word {
    true
  } else {
    self.pos = save
    false
  }
}

///|
fn is_ident_start(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || ch == '_'
}

///|
fn is_ident_char(ch : Char) -> Bool {
  is_ident_start(ch) || (ch >= '0' && ch <= '9')
}

///|
fn Parser::read_ident(self : Parser) -> String raise Refused {
  self.skip()
  let start = self.pos
  if self.pos >= self.text.length() ||
    !is_ident_start(char_at(self.text, self.pos)) {
    raise self.error("expected an identifier")
  }
  self.pos = self.pos + 1
  while self.pos < self.text.length() &&
        is_ident_char(char_at(self.text, self.pos)) {
    self.pos = self.pos + 1
  }
  self.text[start:self.pos].to_owned()
}

///|
fn Parser::read_dotted(self : Parser) -> String raise Refused {
  self.skip()
  let mut name = self.read_ident()
  while self.pos < self.text.length() && char_at(self.text, self.pos) == '.' {
    self.pos = self.pos + 1
    name = name + "." + self.read_ident()
  }
  name
}

///|
/// A type name, with an optional leading dot and dots between segments.
fn Parser::read_type_name(self : Parser) -> String raise Refused {
  self.skip()
  let mut name = ""
  if self.accept('.') {
    name = "."
  }
  name = name + self.read_ident()
  while self.pos < self.text.length() && char_at(self.text, self.pos) == '.' {
    self.pos = self.pos + 1
    name = name + "." + self.read_ident()
  }
  name
}

///|
fn Parser::read_string(self : Parser) -> String raise Refused {
  self.skip()
  if self.pos >= self.text.length() {
    raise self.error("expected a string")
  }
  let quote = char_at(self.text, self.pos)
  if quote != '"' && quote != '\'' {
    raise self.error("expected a string")
  }
  self.pos = self.pos + 1
  let out = Buffer()
  while true {
    if self.pos >= self.text.length() {
      raise self.error("unterminated string")
    }
    let ch = char_at(self.text, self.pos)
    if ch == quote {
      self.pos = self.pos + 1
      return @utf8.decode(out.to_bytes()) catch { _ => "" }
    }
    if ch == '\\' {
      self.pos = self.pos + 1
      if self.pos >= self.text.length() {
        raise self.error("unterminated escape")
      }
      let esc = char_at(self.text, self.pos)
      self.pos = self.pos + 1
      if esc == 'n' {
        out.write_byte(0x0A)
      } else if esc == 'r' {
        out.write_byte(0x0D)
      } else if esc == 't' {
        out.write_byte(0x09)
      } else if esc == 'b' {
        out.write_byte(0x08)
      } else if esc == 'f' {
        out.write_byte(0x0C)
      } else if esc == '\\' || esc == '"' || esc == '\'' {
        out.write_byte(esc.to_int().to_byte())
      } else if esc == 'x' || esc == 'X' {
        let high = self.read_hex()
        let low = self.read_hex()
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
      } else {
        out.write_byte(esc.to_int().to_byte())
      }
    } else {
      let bytes = @utf8.encode(ch.to_string())
      for i in 0..<bytes.length() {
        out.write_byte(bytes[i])
      }
      self.pos = self.pos + 1
    }
  }
  ""
}

///|
fn Parser::read_hex(self : Parser) -> Int32 raise Refused {
  if self.pos >= self.text.length() {
    raise self.error("expected a hex digit")
  }
  let ch = char_at(self.text, self.pos)
  self.pos = self.pos + 1
  if ch >= '0' && ch <= '9' {
    ch.to_int() - '0'.to_int()
  } else if ch >= 'a' && ch <= 'f' {
    ch.to_int() - 'a'.to_int() + 10
  } else if ch >= 'A' && ch <= 'F' {
    ch.to_int() - 'A'.to_int() + 10
  } else {
    raise self.error("expected a hex digit")
  }
}

///|
fn hex_value(ch : Char) -> Int64 {
  if ch >= '0' && ch <= '9' {
    (ch.to_int() - '0'.to_int()).to_int64()
  } else if ch >= 'a' && ch <= 'f' {
    (ch.to_int() - 'a'.to_int() + 10).to_int64()
  } else {
    (ch.to_int() - 'A'.to_int() + 10).to_int64()
  }
}

///|
fn Parser::read_int(self : Parser) -> Int32 raise Refused {
  self.skip()
  let negative = self.accept('-')
  self.skip()
  let start = self.pos
  let mut value = 0L
  if self.pos + 1 < self.text.length() &&
    char_at(self.text, self.pos) == '0' &&
    (
      char_at(self.text, self.pos + 1) == 'x' ||
      char_at(self.text, self.pos + 1) == 'X'
    ) {
    self.pos = self.pos + 2
    while self.pos < self.text.length() {
      let ch = char_at(self.text, self.pos)
      if (ch >= '0' && ch <= '9') ||
        (ch >= 'a' && ch <= 'f') ||
        (ch >= 'A' && ch <= 'F') {
        value = value * 16L + hex_value(ch)
        self.pos = self.pos + 1
      } else {
        break
      }
    }
  } else {
    while self.pos < self.text.length() &&
          char_at(self.text, self.pos) >= '0' &&
          char_at(self.text, self.pos) <= '9' {
      value = value * 10L +
        (char_at(self.text, self.pos).to_int() - '0'.to_int()).to_int64()
      self.pos = self.pos + 1
    }
  }
  if self.pos == start {
    raise self.error("expected a number")
  }
  let signed = if negative { -value } else { value }
  signed.to_int()
}

///|
/// Read a balanced `{ ... }` value, skipping over quoted strings so a brace
/// inside one does not close it.
fn Parser::read_aggregate(self : Parser) -> String raise Refused {
  let start = self.pos
  let mut depth = 0
  while self.pos < self.text.length() {
    let ch = char_at(self.text, self.pos)
    if ch == '"' || ch == '\'' {
      let quote = ch
      self.pos = self.pos + 1
      while self.pos < self.text.length() {
        let inner = char_at(self.text, self.pos)
        if inner == '\\' {
          self.pos = self.pos + 2
        } else if inner == quote {
          self.pos = self.pos + 1
          break
        } else {
          self.pos = self.pos + 1
        }
      }
    } else if ch == '{' {
      depth = depth + 1
      self.pos = self.pos + 1
    } else if ch == '}' {
      depth = depth - 1
      self.pos = self.pos + 1
      if depth == 0 {
        return self.text[start:self.pos].to_owned()
      }
    } else {
      self.pos = self.pos + 1
    }
  }
  raise self.error("unterminated option value")
}

///|
fn Parser::read_constant_text(self : Parser) -> String raise Refused {
  self.skip()
  match self.peek() {
    Some('"') | Some('\'') => self.read_string()
    // An aggregate option value, `{ key: value ... }`, is kept as written.
    Some('{') => self.read_aggregate()
    Some(_) => {
      let start = self.pos
      while self.pos < self.text.length() {
        let ch = char_at(self.text, self.pos)
        if (ch >= '0' && ch <= '9') ||
          (ch >= 'a' && ch <= 'z') ||
          (ch >= 'A' && ch <= 'Z') ||
          ch == '-' ||
          ch == '+' ||
          ch == '.' ||
          ch == '_' {
          self.pos = self.pos + 1
        } else {
          break
        }
      }
      self.text[start:self.pos].to_owned()
    }
    None => raise self.error("expected a value")
  }
}
