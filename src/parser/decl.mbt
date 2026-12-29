///|
fn parse_map_field(
  parser : Parser,
  scope : String,
  _syntax : String,
  _label : Int32,
  oneof_index : Int32?,
) -> (@desc.FieldDescriptorProto, Array[@desc.DescriptorProto]) raise Refused {
  let _ = oneof_index
  parser.expect('<')
  let key_type = parser.read_type_name()
  parser.expect(',')
  let value_type = parser.read_type_name()
  parser.expect('>')
  let name = parser.read_ident()
  parser.expect('=')
  let number = parser.read_int()
  let (json_name, default_value, packed_off, _features, _options) = parse_field_options(
    parser,
  )
  parser.expect(';')
  let entry = entry_name(name)
  let entry_full = if scope.length() == 0 { entry } else { scope + "." + entry }
  let key_field = make_field(
    "key",
    1,
    1,
    match scalar_code(key_type) {
      Some(code) => code
      None => 0
    },
    match scalar_code(key_type) {
      Some(_) => None
      None => Some(key_type)
    },
    None,
    None,
    None,
    false,
    false,
  )
  let value_field = make_field(
    "value",
    2,
    1,
    match scalar_code(value_type) {
      Some(code) => code
      None => 0
    },
    match scalar_code(value_type) {
      Some(_) => None
      None => Some(value_type)
    },
    None,
    None,
    None,
    false,
    false,
  )
  let entry_message : @desc.DescriptorProto = {
    name: entry,
    field: [key_field, value_field],
    nested_type: [],
    enum_type: [],
    extension: [],
    oneof_decl: [],
    reserved_range: [],
    reserved_name: [],
    extension_range: [],
    map_entry: true,
    features: @desc.features_auto,
    options: [],
  }
  let field = make_field(
    name,
    number,
    3,
    11,
    Some(entry_full),
    json_name,
    default_value,
    None,
    false,
    packed_off,
  )
  (field, [entry_message])
}

///|
fn parse_group(
  parser : Parser,
  scope : String,
  syntax : String,
  label : Int32,
  oneof_index : Int32?,
) -> (@desc.FieldDescriptorProto, Array[@desc.DescriptorProto]) raise Refused {
  let group_name = parser.read_ident()
  parser.expect('=')
  let number = parser.read_int()
  let (json_name, default_value, packed_off, _features, _options) = parse_field_options(
    parser,
  )
  let body = parse_message_body(parser, scope, group_name, syntax, false)
  (
    make_field(
      lower_first(group_name),
      number,
      label,
      10,
      Some(group_name),
      json_name,
      default_value,
      oneof_index,
      false,
      packed_off,
    ),
    [body],
  )
}

///|
fn parse_enums_value(
  parser : Parser,
) -> @desc.EnumValueDescriptorProto raise Refused {
  let name = parser.read_ident()
  parser.expect('=')
  let number = parser.read_int()
  let _ = parse_field_options(parser)
  parser.expect(';')
  { name, number, }
}

///|
fn parse_enum(
  parser : Parser,
  inherited~ : @desc.Features = @desc.features_auto,
) -> @desc.EnumDescriptorProto raise Refused {
  let name = parser.read_ident()
  let values : Array[@desc.EnumValueDescriptorProto] = []
  parser.expect('{')
  let mut features = inherited
  let options : Array[(String, String)] = []
  while true {
    parser.skip()
    if parser.eof() {
      raise parser.error("unterminated enum")
    }
    if parser.accept('}') {
      break
    }
    if parser.accept(';') {
      continue
    }
    let start = parser.pos
    let word = parser.read_ident()
    if word == "option" {
      parser.pos = start
      let _ = parser.read_ident()
      let name = parser.read_option_name()
      parser.expect('=')
      let value = parser.read_constant_text()
      if name_has_prefix(name, "features.") {
        features = features.set(name[9:name.length()].to_owned(), value)
      } else {
        options.push((name, value))
      }
      parser.expect(';')
    } else if word == "reserved" {
      parser.pos = start
      let (_, names) = parse_reserved_names_only(parser)
      let _ = names
    } else {
      parser.pos = start
      values.push(parse_enums_value(parser))
    }
  }
  { name, value: values, features, options, }
}

///|
fn parse_service(parser : Parser) -> @desc.ServiceDescriptorProto raise Refused {
  let name = parser.read_ident()
  let methods : Array[@desc.MethodDescriptorProto] = []
  parser.expect('{')
  while true {
    parser.skip()
    if parser.eof() {
      raise parser.error("unterminated service")
    }
    if parser.accept('}') {
      break
    }
    if parser.accept(';') {
      continue
    }
    let start = parser.pos
    let word = parser.read_ident()
    if word == "option" {
      parser.pos = start
      let _ = parser.read_ident()
      let _ = parser.read_option_name()
      parser.expect('=')
      let _ = parser.read_constant_text()
      parser.expect(';')
    } else if word == "rpc" {
      let method_name = parser.read_ident()
      parser.expect('(')
      let client_streaming = parser.accept_word("stream")
      let input_type = parser.read_type_name()
      parser.expect(')')
      let returns = parser.read_ident()
      if returns != "returns" {
        raise parser.error("expected returns")
      }
      parser.expect('(')
      let server_streaming = parser.accept_word("stream")
      let output_type = parser.read_type_name()
      parser.expect(')')
      if parser.accept('{') {
        let mut depth = 1
        while depth > 0 {
          parser.skip()
          if parser.eof() {
            raise parser.error("unterminated rpc")
          }
          if parser.accept('{') {
            depth = depth + 1
          } else if parser.accept('}') {
            depth = depth - 1
          } else {
            parser.pos = parser.pos + 1
          }
        }
      } else {
        parser.expect(';')
      }
      methods.push({
        name: method_name,
        input_type,
        output_type,
        client_streaming,
        server_streaming,
      })
    } else {
      raise parser.error("unexpected " + word)
    }
  }
  { name, methods, }
}

///|
fn parse_ranges(parser : Parser) -> Array[(Int32, Int32)] raise Refused {
  let out : Array[(Int32, Int32)] = []
  while true {
    let start = parser.read_int()
    let mut end = start + 1
    if parser.peek() == Some('t') {
      let word = parser.read_ident()
      if word == "to" {
        if parser.peek() == Some('m') {
          let max = parser.read_ident()
          if max == "max" {
            end = 536870912
          }
        } else {
          end = parser.read_int() + 1
        }
      }
    }
    out.push((start, end))
    if !parser.accept(',') {
      break
    }
  }
  parser.expect(';')
  out
}

///|
fn parse_extensions(parser : Parser) -> Array[(Int32, Int32)] raise Refused {
  let word = parser.read_ident()
  if word != "extensions" {
    raise parser.error("expected extensions")
  }
  parse_ranges(parser)
}

///|
fn parse_reserved(
  parser : Parser,
) -> (Array[(Int32, Int32)], Array[String]) raise Refused {
  let word = parser.read_ident()
  if word != "reserved" {
    raise parser.error("expected reserved")
  }
  let ranges : Array[(Int32, Int32)] = []
  let names : Array[String] = []
  if parser.peek() == Some('"') || parser.peek() == Some('\'') {
    while true {
      names.push(parser.read_string())
      if !parser.accept(',') {
        break
      }
    }
    parser.expect(';')
  } else {
    while true {
      let start = parser.read_int()
      let mut end = start + 1
      if parser.peek() == Some('t') {
        let word = parser.read_ident()
        if word == "to" {
          if parser.peek() == Some('m') {
            let max = parser.read_ident()
            if max == "max" {
              end = 536870912
            }
          } else {
            end = parser.read_int() + 1
          }
        }
      }
      ranges.push((start, end))
      if !parser.accept(',') {
        break
      }
    }
    parser.expect(';')
  }
  (ranges, names)
}

///|
fn parse_reserved_names_only(
  parser : Parser,
) -> (Array[(Int32, Int32)], Array[String]) {
  let word = parser.read_ident() catch { _ => return ([], []) }
  if word != "reserved" {
    return ([], [])
  }
  let ranges : Array[(Int32, Int32)] = []
  let names : Array[String] = []
  if parser.peek() == Some('"') || parser.peek() == Some('\'') {
    while true {
      names.push(parser.read_string() catch { _ => break })
      if !parser.accept(',') {
        break
      }
    }
    parser.expect(';') catch {
      _ => ()
    }
  } else {
    while true {
      let start = parser.read_int() catch { _ => 0 }
      ranges.push((start, start + 1))
      if !parser.accept(',') {
        break
      }
    }
    parser.expect(';') catch {
      _ => ()
    }
  }
  (ranges, names)
}

///|
fn parse_extend_body(
  parser : Parser,
  scope : String,
  syntax : String,
  extendee : String,
) -> Array[@desc.FieldDescriptorProto] raise Refused {
  let fields : Array[@desc.FieldDescriptorProto] = []
  while true {
    parser.skip()
    if parser.accept('}') {
      break
    }
    if parser.accept(';') {
      continue
    }
    let (field, _) = parse_field(parser, scope, syntax, None)
    fields.push({ ..field, extendee: Some(extendee), })
  }
  fields
}

// -- type resolution --------------------------------------------------------
