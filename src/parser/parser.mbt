///|
fn scalar_code(name : String) -> Int32? {
  match name {
    "double" => Some(1)
    "float" => Some(2)
    "int64" => Some(3)
    "uint64" => Some(4)
    "int32" => Some(5)
    "fixed64" => Some(6)
    "fixed32" => Some(7)
    "bool" => Some(8)
    "string" => Some(9)
    "bytes" => Some(12)
    "uint32" => Some(13)
    "sfixed32" => Some(15)
    "sfixed64" => Some(16)
    "sint32" => Some(17)
    "sint64" => Some(18)
    _ => None
  }
}

///|
fn label_code(word : String) -> Int32? {
  match word {
    "optional" => Some(1)
    "required" => Some(2)
    "repeated" => Some(3)
    _ => None
  }
}

///|
fn capitalize(name : String) -> String {
  if name.length() == 0 {
    name
  } else {
    let first = char_at(name, 0)
    let upper = if first >= 'a' && first <= 'z' {
      (first.to_int() - 32).to_char().unwrap_or(first)
    } else {
      first
    }
    upper.to_string() + name[1:].to_owned()
  }
}

///|
fn lower_first(name : String) -> String {
  if name.length() == 0 {
    name
  } else {
    let first = char_at(name, 0)
    let lower = if first >= 'A' && first <= 'Z' {
      (first.to_int() + 32).to_char().unwrap_or(first)
    } else {
      first
    }
    lower.to_string() + name[1:].to_owned()
  }
}

///|
fn entry_name(field_name : String) -> String {
  // The descriptor rule: CamelCase of the field name, then "Entry".
  let out = Buffer()
  let mut upper = true
  for i in 0..<field_name.length() {
    let ch = char_at(field_name, i)
    if ch == '_' {
      upper = true
    } else if upper {
      out.write_string_utf8(capitalize(ch.to_string()))
      upper = false
    } else {
      out.write_string_utf8(ch.to_string())
    }
  }
  out.write_string_utf8("Entry")
  @utf8.decode(out.to_bytes()) catch {
    _ => ""
  }
}

///|
fn make_field(
  name : String,
  number : Int32,
  label : Int32,
  type_code : Int32,
  type_name : String?,
  json_name : String?,
  default_value : String?,
  oneof_index : Int32?,
  proto3_optional : Bool,
  packed_off : Bool,
  extendee? : String,
  features~ : @desc.Features = @desc.features_auto,
  options~ : Array[(String, String)] = [],
) -> @desc.FieldDescriptorProto {
  {
    name,
    number,
    label,
    type_code,
    type_name,
    json_name,
    default_value,
    oneof_index,
    proto3_optional,
    packed_off,
    extendee,
    features,
    options,
  }
}

///|
/// Parse one `.proto` file.
pub fn parse(
  file_name : String,
  text : String,
) -> @desc.FileDescriptorProto raise Refused {
  let parser = Parser::new(text)
  let mut result : @desc.FileDescriptorProto = {
    name: file_name,
    package_name: "",
    syntax: "proto2",
    message_type: [],
    enum_type: [],
    service: [],
    extension: [],
    dependency: [],
    public_dependency: [],
    edition: None,
    features: @desc.features_auto,
    options: [],
  }
  while !parser.eof() {
    let word = parser.read_ident()
    match word {
      "syntax" => {
        parser.expect('=')
        result = { ..result, syntax: parser.read_string(), }
        parser.expect(';')
      }
      "edition" => {
        parser.expect('=')
        let edition = parser.read_string()
        result = { ..result, syntax: "editions", edition: Some(edition), }
        parser.expect(';')
      }
      "package" => {
        result = { ..result, package_name: parser.read_dotted(), }
        parser.expect(';')
      }
      "import" => {
        let mut public = false
        if parser.peek() == Some('p') {
          let word = parser.read_ident()
          public = word == "public"
        } else if parser.peek() == Some('w') {
          let _ = parser.read_ident()
        }
        let path = parser.read_string()
        parser.expect(';')
        let index = result.dependency.length()
        result = { ..result, dependency: append(result.dependency, path), }
        if public {
          result = {
            ..result,
            public_dependency: append(result.public_dependency, index),
            edition: None,
            features: @desc.features_auto,
            options: [],
          }
        }
      }
      "option" => {
        let name = parser.read_option_name()
        parser.expect('=')
        let value = parser.read_constant_text()
        if name_has_prefix(name, "features.") {
          result = {
            ..result,
            features: result.features.set(
              name[9:name.length()].to_owned(),
              value,
            ),
          }
        } else {
          result = { ..result, options: append(result.options, (name, value)), }
        }
        parser.expect(';')
      }
      "message" => {
        let message = parse_message(
          parser,
          result.package_name,
          result.syntax,
          inherited=result.features,
        )
        result = {
          ..result,
          message_type: append(result.message_type, message),
        }
      }
      "enum" => {
        let item = parse_enum(parser, inherited=result.features)
        result = { ..result, enum_type: append(result.enum_type, item), }
      }
      "service" => {
        let item = parse_service(parser)
        result = { ..result, service: append(result.service, item), }
      }
      "extend" => {
        let extendee = parser.read_type_name()
        parser.expect('{')
        let fields = parse_extend_body(
          parser,
          result.package_name,
          result.syntax,
          extendee,
        )
        for field in fields {
          result = { ..result, extension: append(result.extension, field), }
        }
      }
      ";" => ()
      _ => raise parser.error("unexpected " + word)
    }
  }
  result = resolve_types(result)
  result
}

///|
fn Parser::read_option_name(self : Parser) -> String raise Refused {
  self.skip()
  if self.accept('(') {
    let mut name = "(" + self.read_dotted()
    if self.accept(')') {
      name = name + ")"
    }
    name
  } else {
    self.read_dotted()
  }
}

///|
fn parse_message(
  parser : Parser,
  scope : String,
  syntax : String,
  inherited~ : @desc.Features = @desc.features_auto,
) -> @desc.DescriptorProto raise Refused {
  let name = parser.read_ident()
  parse_message_body(parser, scope, name, syntax, false, inherited~)
}
