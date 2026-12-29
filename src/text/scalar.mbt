///|
/// `017777777777` the largest int32.
fn integer_parts(token : String) -> (Bool, Int32, String) raise Refused {
  let mut i = 0
  let mut negative = false
  if token.length() > 0 {
    let ch = char_at(token, 0)
    if ch == '-' {
      negative = true
      i = 1
    } else if ch == '+' {
      i = 1
    }
  }
  let mut base = 10
  if token.length() > i + 1 && char_at(token, i) == '0' {
    let next = char_at(token, i + 1)
    if next == 'x' || next == 'X' {
      base = 16
      i = i + 2
    } else {
      base = 8
    }
  }
  if i >= token.length() {
    raise BadValue(token)
  }
  (negative, base, token[i:].to_owned())
}

///|
fn digits_value(digits : String, base : Int32) -> UInt64 raise Refused {
  let limit = 0xFFFF_FFFF_FFFF_FFFFUL
  let radix = base.to_uint64()
  let mut value = 0UL
  for i in 0..<digits.length() {
    let ch = char_at(digits, i)
    let digit = if is_digit(ch) {
      (ch.to_int() - '0'.to_int()).to_uint64()
    } else if ch >= 'a' && ch <= 'f' {
      (ch.to_int() - 'a'.to_int() + 10).to_uint64()
    } else if ch >= 'A' && ch <= 'F' {
      (ch.to_int() - 'A'.to_int() + 10).to_uint64()
    } else {
      raise BadValue(digits)
    }
    if digit >= radix {
      raise BadValue(digits)
    }
    if value > (limit - digit) / radix {
      raise BadValue(digits)
    }
    value = value * radix + digit
  }
  value
}

///|
/// An integer for a field of `kind`, refusing a value the type cannot hold. The
/// limit is checked on the magnitude, so the minimum of a signed type (which
/// has no positive counterpart) is accepted.
fn int_value(
  kind : @reflect.Kind,
  token : String,
) -> @reflect.Value raise Refused {
  let (negative, base, digits) = integer_parts(token)
  let magnitude = digits_value(digits, base)
  match kind {
    @reflect.Int32 | @reflect.Sint32 | @reflect.Sfixed32 => {
      let limit = if negative { 0x8000_0000UL } else { 0x7FFF_FFFFUL }
      if magnitude > limit {
        raise BadValue(token)
      }
      let signed = if negative {
        0L - magnitude.reinterpret_as_int64()
      } else {
        magnitude.reinterpret_as_int64()
      }
      @reflect.Int32(signed.to_int())
    }
    @reflect.Int64 | @reflect.Sint64 | @reflect.Sfixed64 => {
      let limit = if negative {
        0x8000_0000_0000_0000UL
      } else {
        0x7FFF_FFFF_FFFF_FFFFUL
      }
      if magnitude > limit {
        raise BadValue(token)
      }
      let signed = if negative {
        0L - magnitude.reinterpret_as_int64()
      } else {
        magnitude.reinterpret_as_int64()
      }
      @reflect.Int64(signed)
    }
    @reflect.Uint32 | @reflect.Fixed32 => {
      if (negative && magnitude != 0UL) || magnitude > 0xFFFF_FFFFUL {
        raise BadValue(token)
      }
      @reflect.Uint32(
        magnitude.reinterpret_as_int64().to_int().reinterpret_as_uint(),
      )
    }
    @reflect.Uint64 | @reflect.Fixed64 => {
      if negative && magnitude != 0UL {
        raise BadValue(token)
      }
      @reflect.Uint64(magnitude)
    }
    _ => raise BadValue(token)
  }
}

///|
fn lowercase_word(text : String) -> String {
  let buf = Buffer()
  for i in 0..<text.length() {
    let ch = char_at(text, i)
    if ch >= 'A' && ch <= 'Z' {
      let code = ch.to_int() - 'A'.to_int() + 'a'.to_int()
      buf.write_string_utf8(code.to_char().unwrap_or('a').to_string())
    } else {
      buf.write_string_utf8(ch.to_string())
    }
  }
  let bytes = buf.to_bytes()
  @utf8.decode(bytes) catch {
    _ => text
  }
}

///|
/// The exponent a literal carries, or zero. Used only to decide which way an
/// overflowing literal goes.
fn literal_exponent_is_negative(body : String) -> Bool {
  for i in 0..<body.length() {
    let ch = char_at(body, i)
    if ch == 'e' || ch == 'E' {
      return i + 1 < body.length() && char_at(body, i + 1) == '-'
    }
  }
  false
}

///|
/// A floating point literal. `inf` and `nan` are case-insensitive and take a
/// sign; hex and octal forms are not float literals; a magnitude that does not
/// fit becomes an infinity or a signed zero, as the format specifies.
fn double_value(token : String) -> Double raise Refused {
  let mut i = 0
  let mut negative = false
  if token.length() > 0 {
    let ch = char_at(token, 0)
    if ch == '-' {
      negative = true
      i = 1
    } else if ch == '+' {
      i = 1
    }
  }
  let mut body = token[i:].to_owned()
  if body.length() > 0 {
    let last = char_at(body, body.length() - 1)
    if last == 'f' || last == 'F' {
      body = body[0:body.length() - 1].to_owned()
    }
  }
  let word = lowercase_word(body)
  if word == "inf" || word == "infinity" {
    return if negative { @double.neg_infinity } else { @double.infinity }
  }
  if word == "nan" {
    return @double.not_a_number
  }
  if body.length() == 0 {
    raise BadValue(token)
  }
  for k in 0..<body.length() {
    let ch = char_at(body, k)
    if ch == 'x' || ch == 'X' {
      raise BadValue(token)
    }
  }
  // A leading zero with no fraction and no exponent is an octal integer, which
  // is not a float literal.
  let mut has_marker = false
  for k in 0..<body.length() {
    let ch = char_at(body, k)
    if ch == '.' || ch == 'e' || ch == 'E' {
      has_marker = true
    }
  }
  if !has_marker && body.length() > 1 && char_at(body, 0) == '0' {
    raise BadValue(token)
  }
  let signed = if negative { "-" + body } else { body }
  @string.parse_double(signed) catch {
    _ =>
      // Only a magnitude problem reaches here: the literal is well formed, so
      // the sign of the exponent says which side the value overflowed towards.
      if literal_exponent_is_negative(body) {
        if negative {
          -0.0
        } else {
          0.0
        }
      } else if negative {
        @double.neg_infinity
      } else {
        @double.infinity
      }
  }
}

// -- fields -----------------------------------------------------------------

///|
/// A float literal is either a number or one of the special words, which are
/// identifiers rather than numeric tokens.
fn read_float_token(parser : Parser) -> String raise Refused {
  parser.skip()
  let start = parser.pos
  let mut sign = ""
  match parser.peek() {
    Some('-') => {
      parser.expect('-')
      sign = "-"
    }
    Some('+') => {
      parser.expect('+')
      sign = "+"
    }
    _ => ()
  }
  match parser.peek() {
    Some(ch) =>
      if is_ident_start(ch) {
        sign + parser.read_ident()
      } else {
        parser.pos = start
        parser.read_number_token()
      }
    None => raise Syntax("expected a number", parser.pos)
  }
}

///|
fn is_reserved_name(desc : @reflect.MessageDescriptor, name : String) -> Bool {
  for item in desc.reserved_names {
    if item == name {
      return true
    }
  }
  false
}

///|
/// The field a text name selects. A group field is written with the group's
/// type name or its own field name, in either case, so the last comparison
