///|
fn parse_value(
  field : @reflect.FieldDescriptor,
  parser : Parser,
  opts : UnmarshalOptions,
  depth : Int32,
) -> @reflect.Value raise Refused {
  if field.kind.is_message() {
    let nested = @reflect.new_field_value(field)
    parse_message_value(nested.message(), parser, opts, depth)
    nested
  } else {
    parse_scalar(field, parser, opts, depth)
  }
}

///|
fn parse_message_value(
  message : &@reflect.Message,
  parser : Parser,
  opts : UnmarshalOptions,
  depth : Int32,
) -> Unit raise Refused {
  parser.skip()
  match parser.peek() {
    Some('{') => {
      parser.expect('{')
      message_from_text(message, parser, opts, depth + 1)
      parser.expect('}')
    }
    Some('<') => {
      parser.expect('<')
      message_from_text(message, parser, opts, depth + 1)
      parser.expect('>')
    }
    _ => raise Syntax("expected a message body", parser.pos)
  }
}

///|
fn parse_scalar(
  field : @reflect.FieldDescriptor,
  parser : Parser,
  opts : UnmarshalOptions,
  depth : Int32,
) -> @reflect.Value raise Refused {
  let _ = opts
  let _ = depth
  match field.kind {
    @reflect.Bool =>
      match parser.peek() {
        Some(ch) =>
          if is_digit(ch) || ch == '-' || ch == '+' {
            let value = int_value(@reflect.Int32, parser.read_number_token())
            match value.int().to_int() {
              0 => @reflect.Bool(false)
              1 => @reflect.Bool(true)
              _ => raise BadValue(field.name)
            }
          } else {
            bool_word(field, parser.read_ident())
          }
        None => raise Syntax("expected a value", parser.pos)
      }
    @reflect.String => {
      let bytes = parser.read_string()
      @reflect.String(
        @utf8.decode(bytes) catch {
          _ => raise BadValue(field.name)
        },
      )
    }
    @reflect.Bytes => @reflect.Bytes(parser.read_string())
    @reflect.Int32
    | @reflect.Sint32
    | @reflect.Sfixed32
    | @reflect.Int64
    | @reflect.Sint64
    | @reflect.Sfixed64
    | @reflect.Uint32
    | @reflect.Fixed32
    | @reflect.Uint64
    | @reflect.Fixed64 => int_value(field.kind, parser.read_number_token())
    @reflect.Float =>
      @reflect.Float(
        @float.Float::from_double(double_value(read_float_token(parser))),
      )
    @reflect.Double => @reflect.Double(double_value(read_float_token(parser)))
    @reflect.Enum => parse_enum(field, parser)
    @reflect.Message | @reflect.Group => raise BadValue(field.name)
  }
}

///|
fn bool_word(
  field : @reflect.FieldDescriptor,
  word : String,
) -> @reflect.Value raise Refused {
  if word == "true" || word == "t" {
    @reflect.Bool(true)
  } else if word == "false" || word == "f" {
    @reflect.Bool(false)
  } else {
    raise BadValue(field.name)
  }
}

///|
/// An enum takes a value name or a number. A number has to name a value of a
/// closed enum; an open enum keeps it, because that is what open means.
fn parse_enum(
  field : @reflect.FieldDescriptor,
  parser : Parser,
) -> @reflect.Value raise Refused {
  let token = match parser.peek() {
    Some(ch) =>
      if is_digit(ch) || ch == '-' || ch == '+' {
        let value = int_value(@reflect.Int32, parser.read_number_token())
        let number = value.int().to_int()
        match enum_descriptor(field) {
          Some(item) =>
            match item.value_by_number(number) {
              None => if item.closed { raise BadValue(field.name) }
              Some(_) => ()
            }
          None => ()
        }
        return @reflect.Enum(number)
      } else {
        parser.read_ident()
      }
    None => raise Syntax("expected an enum value", parser.pos)
  }
  match enum_descriptor(field) {
    Some(item) =>
      match item.value_by_name(token) {
        Some(value) => @reflect.Enum(value.number)
        None => raise BadValue(field.name)
      }
    None => raise BadValue(field.name)
  }
}

///|
fn enum_descriptor(
  field : @reflect.FieldDescriptor,
) -> @reflect.EnumDescriptor? {
  match field.enum_type {
    Some(name) => @reflect.global_files.find_enum_by_name(name)
    None => None
  }
}

///|
fn skip_word(parser : Parser) -> Unit raise Refused {
  match parser.peek() {
    Some(ch) =>
      if is_ident_start(ch) {
        let _ = parser.read_ident()
      } else {
        let _ = parser.read_number_token()
      }
    None => ()
  }
}

///|
fn skip_value(parser : Parser) -> Unit raise Refused {
  parser.skip()
  match parser.peek() {
    Some('{') => {
      parser.expect('{')
      skip_balanced(parser, '}')
    }
    Some('<') => {
      parser.expect('<')
      skip_balanced(parser, '>')
    }
    Some('[') => {
      parser.expect('[')
      skip_balanced(parser, ']')
    }
    Some('"') => {
      let _ = parser.read_string()
    }
    Some('\'') => {
      let _ = parser.read_string()
    }
    Some(_) => skip_word(parser)
    None => ()
  }
}

///|
fn skip_balanced(parser : Parser, close : Char) -> Unit raise Refused {
  while true {
    parser.skip()
    match parser.peek() {
      None => raise Syntax("unterminated value", parser.pos)
      Some(ch) =>
        if ch == close {
          parser.expect(close)
          return
        } else if ch == '{' {
          parser.expect('{')
          skip_balanced(parser, '}')
        } else if ch == '<' {
          parser.expect('<')
          skip_balanced(parser, '>')
        } else if ch == '[' {
          parser.expect('[')
          skip_balanced(parser, ']')
        } else if ch == ',' || ch == ';' || ch == ':' {
          parser.expect(ch)
        } else if ch == '"' || ch == '\'' {
          let _ = parser.read_string()
        } else {
          skip_word(parser)
        }
    }
  }
}
