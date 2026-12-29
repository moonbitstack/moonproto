///|
fn parse_message_body(
  parser : Parser,
  scope : String,
  name : String,
  syntax : String,
  map_entry : Bool,
  inherited~ : @desc.Features = @desc.features_auto,
) -> @desc.DescriptorProto raise Refused {
  let full = if scope.length() == 0 { name } else { scope + "." + name }
  let fields : Array[@desc.FieldDescriptorProto] = []
  let nested : Array[@desc.DescriptorProto] = []
  let enums : Array[@desc.EnumDescriptorProto] = []
  let extensions : Array[@desc.FieldDescriptorProto] = []
  let oneofs : Array[@desc.OneofDescriptorProto] = []
  let reserved_ranges : Array[(Int32, Int32)] = []
  let reserved_names : Array[String] = []
  let extension_ranges : Array[(Int32, Int32)] = []
  let mut is_map_entry = map_entry
  let mut features = inherited
  let options : Array[(String, String)] = []
  parser.expect('{')
  while true {
    parser.skip()
    if parser.eof() {
      raise parser.error("unterminated message")
    }
    if parser.accept('}') {
      break
    }
    if parser.accept(';') {
      continue
    }
    let start = parser.pos
    let word = parser.read_ident()
    match word {
      "message" => {
        let item = parse_message(parser, full, syntax, inherited=features)
        nested.push(item)
      }
      "enum" => {
        let item = parse_enum(parser, inherited=features)
        enums.push(item)
      }
      "oneof" => {
        let oneof_name = parser.read_ident()
        let index = oneofs.length()
        oneofs.push({ name: oneof_name, })
        parser.expect('{')
        while true {
          parser.skip()
          if parser.accept('}') {
            break
          }
          if parser.accept(';') {
            continue
          }
          let (field, synthesized) = parse_field(
            parser,
            full,
            syntax,
            Some(index),
            inherited=features,
          )
          fields.push(field)
          for item in synthesized {
            nested.push(item)
          }
        }
      }
      "reserved" => {
        parser.pos = start
        let (ranges, names) = parse_reserved(parser)
        for range in ranges {
          reserved_ranges.push(range)
        }
        for item in names {
          reserved_names.push(item)
        }
      }
      "extensions" => {
        parser.pos = start
        let ranges = parse_extensions(parser)
        for range in ranges {
          extension_ranges.push(range)
        }
      }
      "option" => {
        parser.pos = start
        let _ = parser.read_ident()
        let name = parser.read_option_name()
        parser.expect('=')
        let value = parser.read_constant_text()
        if name == "map_entry" && value == "true" {
          is_map_entry = true
        } else if name_has_prefix(name, "features.") {
          features = features.set(name[9:name.length()].to_owned(), value)
        } else {
          options.push((name, value))
        }
        parser.expect(';')
      }
      "extend" => {
        parser.pos = start
        let _ = parser.read_ident()
        let extendee = parser.read_type_name()
        parser.expect('{')
        let items = parse_extend_body(parser, full, syntax, extendee)
        for item in items {
          extensions.push(item)
        }
      }
      _ => {
        parser.pos = start
        let (field, synthesized) = parse_field(
          parser,
          full,
          syntax,
          None,
          inherited=features,
        )
        fields.push(field)
        for item in synthesized {
          nested.push(item)
        }
      }
    }
  }
  {
    name,
    field: fields,
    nested_type: nested,
    enum_type: enums,
    extension: extensions,
    oneof_decl: oneofs,
    reserved_range: reserved_ranges,
    reserved_name: reserved_names,
    extension_range: extension_ranges,
    map_entry: is_map_entry,
    features,
    options,
  }
}

///|
fn parse_field(
  parser : Parser,
  scope : String,
  syntax : String,
  oneof_index : Int32?,
  inherited~ : @desc.Features = @desc.features_auto,
) -> (@desc.FieldDescriptorProto, Array[@desc.DescriptorProto]) raise Refused {
  parser.skip()
  let start = parser.pos
  let first = parser.read_ident()
  let label = match label_code(first) {
    Some(code) => code
    None => {
      parser.pos = start
      let type_name = parser.read_type_name()
      if type_name == "map" && parser.peek() == Some('<') {
        return parse_map_field(parser, scope, syntax, 1, oneof_index)
      }
      return (
        parse_field_tail(
          parser,
          scope,
          syntax,
          1,
          type_name,
          oneof_index,
          false,
          inherited~,
        ),
        [],
      )
    }
  }
  // Only the `optional` keyword asks for presence in proto3; a field written
  // without a label has none, which is why label 1 alone cannot decide it.
  let explicit_optional = first == "optional"
  let word = parser.read_ident()
  if word == "group" {
    return parse_group(parser, scope, syntax, label, oneof_index)
  }
  if word == "map" && parser.peek() == Some('<') {
    return parse_map_field(parser, scope, syntax, label, oneof_index)
  }
  let type_name = if word == "map" {
    "map"
  } else if parser.pos > 0 && word.length() > 0 {
    // A dotted type may continue after the first segment.
    let mut name = word
    while parser.peek() == Some('.') {
      parser.expect('.')
      name = name + "." + parser.read_ident()
    }
    name
  } else {
    word
  }
  (
    parse_field_tail(
      parser,
      scope,
      syntax,
      label,
      type_name,
      oneof_index,
      false,
      explicit_optional~,
      inherited~,
    ),
    [],
  )
}

///|
fn parse_field_tail(
  parser : Parser,
  scope : String,
  syntax : String,
  label : Int32,
  type_word : String,
  oneof_index : Int32?,
  is_group : Bool,
  explicit_optional~ : Bool = false,
  inherited~ : @desc.Features = @desc.features_auto,
) -> @desc.FieldDescriptorProto raise Refused {
  let name = parser.read_ident()
  parser.expect('=')
  let number = parser.read_int()
  let (json_name, default_value, packed_off, features, options) = parse_field_options(
    parser,
  )
  parser.expect(';')
  let scalar = scalar_code(type_word)
  let (type_code, type_name) = match scalar {
    Some(code) => (code, None)
    None => (if is_group { 10 } else { 0 }, Some(type_word))
  }
  let proto3_optional = syntax == "proto3" &&
    explicit_optional &&
    label == 1 &&
    oneof_index is None
  let _ = scope
  make_field(
    lower_first_if_group(name, is_group),
    number,
    label,
    type_code,
    type_name,
    json_name,
    default_value,
    oneof_index,
    proto3_optional,
    packed_off,
    features=@desc.Features::merge(inherited, features),
    options~,
  )
}

///|
fn lower_first_if_group(name : String, is_group : Bool) -> String {
  if is_group {
    lower_first(name)
  } else {
    name
  }
}

///|
fn name_has_prefix(name : String, prefix : String) -> Bool {
  if name.length() < prefix.length() {
    return false
  }
  name[:prefix.length()] == prefix
}

///|
fn parse_field_options(
  parser : Parser,
) -> (String?, String?, Bool, @desc.Features, Array[(String, String)]) raise Refused {
  let mut json_name : String? = None
  let mut default_value : String? = None
  let mut packed_off = false
  let mut features = @desc.features_auto
  let options : Array[(String, String)] = []
  if parser.accept('[') {
    while true {
      let key = parser.read_option_name()
      parser.expect('=')
      let value = parser.read_constant_text()
      if key == "json_name" {
        json_name = Some(value)
      } else if key == "default" {
        default_value = Some(value)
      } else if key == "packed" {
        // The legacy spelling of the editions feature. `true` becomes the
        // feature, which leaves one place deciding how a repeated field is
        // written; `false` turns packing off where the syntax would default it
        // on, which is what `packed_off` records.
        if value == "true" {
          features = features.set("repeated_field_encoding", "PACKED")
        } else {
          packed_off = true
        }
      } else if name_has_prefix(key, "features.") {
        features = features.set(key[9:key.length()].to_owned(), value)
      } else {
        options.push((key, value))
      }
      if !parser.accept(',') {
        break
      }
    }
    parser.expect(']')
  }
  (json_name, default_value, packed_off, features, options)
}
