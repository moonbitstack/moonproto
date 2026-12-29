///|
/// ignores case.
fn find_field(
  desc : @reflect.MessageDescriptor,
  name : String,
) -> @reflect.FieldDescriptor? {
  for field in desc.fields {
    if field.text_name == name {
      return Some(field)
    }
  }
  for field in desc.fields {
    if field.name == name {
      return Some(field)
    }
  }
  for field in desc.fields {
    if field.json_name == name {
      return Some(field)
    }
  }
  let wanted = lowercase_word(name)
  for field in desc.fields {
    if lowercase_word(field.text_name) == wanted ||
      lowercase_word(field.name) == wanted {
      return Some(field)
    }
  }
  None
}

///|
fn message_from_text(
  message : &@reflect.Message,
  parser : Parser,
  opts : UnmarshalOptions,
  depth : Int32,
) -> Unit raise Refused {
  if depth > opts.recursion_limit {
    raise Recursion(opts.recursion_limit)
  }
  while true {
    parser.skip()
    if parser.eof() || parser.peek() == Some('}') || parser.peek() == Some('>') {
      return
    }
    if parser.peek() == Some('[') {
      let key = parser.read_bracket()
      if parser.peek() == Some(':') {
        parser.expect(':')
      }
      if message.descriptor().full_name == "google.protobuf.Any" &&
        key.contains("/") {
        parse_any_text(message, key, parser, opts, depth)
      } else {
        match @reflect.global_types.find_extension_by_name(key) {
          Some(extension) => {
            let field = extension.descriptor()
            parse_field(message, field, parser, opts, depth)
          }
          None =>
            if !opts.discard_unknown {
              raise UnknownField(key)
            } else {
              skip_value(parser)
            }
        }
      }
    } else {
      let name = parser.read_ident()
      let desc = message.descriptor()
      match find_field(desc, name) {
        Some(field) => {
          // The colon is required before a scalar and optional before a
          // message, so accepting it when present covers both.
          if parser.peek() == Some(':') {
            parser.expect(':')
          }
          parse_field(message, field, parser, opts, depth)
        }
        None =>
          // A name the schema reserves is skipped the way an unknown field is:
          // the message has no field to put it in, and the case is data a reader is
          // allowed to drop.
          if opts.discard_unknown || is_reserved_name(desc, name) {
            if parser.peek() == Some(':') {
              parser.expect(':')
            }
            skip_value(parser)
          } else {
            raise UnknownField(name)
          }
      }
    }
    // One separator may follow a field; a second one leaves `;` or `,` where
    // the next field name belongs, which the next round refuses.
    match parser.peek() {
      Some(';') => parser.expect(';')
      Some(',') => parser.expect(',')
      _ => ()
    }
  }
}

///|
/// Read the expanded body of an `Any`: the payload becomes the type's own text,
/// and the type URL is restored from the bracket.
fn parse_any_text(
  message : &@reflect.Message,
  url : String,
  parser : Parser,
  opts : UnmarshalOptions,
  depth : Int32,
) -> Unit raise Refused {
  let desc = message.descriptor()
  let type_field = match desc.field_by_number(1) {
    Some(field) => field
    None => raise Syntax("Any has no type_url", parser.pos)
  }
  let value_field = match desc.field_by_number(2) {
    Some(field) => field
    None => raise Syntax("Any has no value", parser.pos)
  }
  let name = type_url_name(url)
  let message_type = match @reflect.global_types.find_message_by_name(name) {
    Some(found) => found
    None => raise NoType(name)
  }
  let nested = message_type.new_message()
  parse_message_value(nested, parser, opts, depth + 1)
  let body = @proto.encode(nested) catch { _ => raise BadValue("Any.value") }
  message.set(type_field, @reflect.String(url))
  message.set(value_field, @reflect.Bytes(body))
}

///|
fn parse_field(
  message : &@reflect.Message,
  field : @reflect.FieldDescriptor,
  parser : Parser,
  opts : UnmarshalOptions,
  depth : Int32,
) -> Unit raise Refused {
  if field.is_map {
    parse_map_field(message, field, parser, opts, depth)
    return
  }
  if parser.peek() == Some('[') && field.is_list() {
    parser.expect('[')
    if parser.take(']') {
      return
    }
    while true {
      let value = parse_value(field, parser, opts, depth)
      message.mutable(field).list().append(value)
      if parser.take(',') {
        if parser.peek() == Some(']') {
          raise Syntax("trailing comma in a list", parser.pos)
        }
      } else if parser.take(']') {
        return
      } else {
        raise Syntax("expected , or ]", parser.pos)
      }
    }
  }
  if field.is_list() {
    let value = parse_value(field, parser, opts, depth)
    message.mutable(field).list().append(value)
    return
  }
  if field.kind.is_message() {
    let target = message.mutable(field).message()
    parse_message_value(target, parser, opts, depth)
    return
  }
  message.set(field, parse_scalar(field, parser, opts, depth))
}

///|
fn parse_map_field(
  message : &@reflect.Message,
  field : @reflect.FieldDescriptor,
  parser : Parser,
  opts : UnmarshalOptions,
  depth : Int32,
) -> Unit raise Refused {
  let entry = message.mutable(field).map()
  let key_field = match field.map_key_field {
    Some(item) => item
    None => return
  }
  let value_field = match field.map_value_field {
    Some(item) => item
    None => return
  }
  parser.expect('{')
  let mut key : @reflect.Value = @reflect.default_for(key_field)
  let mut value : @reflect.Value = @reflect.new_field_value(value_field)
  while true {
    parser.skip()
    if parser.take('}') {
      break
    }
    let name = parser.read_ident()
    if parser.peek() == Some(':') {
      parser.expect(':')
    }
    if name == key_field.text_name || name == key_field.name {
      key = parse_scalar(key_field, parser, opts, depth)
    } else if name == value_field.text_name || name == value_field.name {
      value = parse_value(value_field, parser, opts, depth)
    } else if opts.discard_unknown {
      skip_value(parser)
    } else {
      raise UnknownField(name)
    }
    if parser.take(',') || parser.take(';') {
      ()
    }
  }
  match key.map_key() {
    Some(map_key) => entry.set(map_key, value)
    None => ()
  }
}
