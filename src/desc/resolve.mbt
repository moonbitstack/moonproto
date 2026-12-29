///|
fn resolve_type(
  name : String,
  scope : String,
  symbols : Array[String],
) -> String? {
  if name.length() == 0 {
    return None
  }
  if char_at(name, 0) == '.' {
    return Some(name[1:].to_owned())
  }
  // Try the innermost scope outward, which is how proto resolves a relative name.
  let mut prefix = scope
  while true {
    let candidate = if prefix.length() == 0 {
      name
    } else {
      prefix + "." + name
    }
    if symbols.contains(candidate) {
      return Some(candidate)
    }
    if !prefix.contains(".") {
      break
    }
    prefix = @reflect.parent_name(prefix)
  }
  if symbols.contains(name) {
    return Some(name)
  }
  if name.contains(".") {
    Some(name)
  } else if scope.length() == 0 {
    Some(name)
  } else {
    Some(scope + "." + name)
  }
}

///|
fn collect_symbols(proto : FileDescriptorProto) -> Array[String] {
  let out : Array[String] = []
  for message in proto.message_type {
    collect_message_symbols(message, proto.package_name, out)
  }
  for item in proto.enum_type {
    out.push(@reflect.qualify(proto.package_name, item.name))
  }
  out
}

///|
fn collect_message_symbols(
  message : DescriptorProto,
  scope : String,
  out : Array[String],
) -> Unit {
  let full = @reflect.qualify(scope, message.name)
  out.push(full)
  for nested in message.nested_type {
    collect_message_symbols(nested, full, out)
  }
  for item in message.enum_type {
    out.push(full + "." + item.name)
  }
}

///|
fn find_nested(
  siblings : Array[@reflect.MessageDescriptor]?,
  name : String,
) -> @reflect.MessageDescriptor? {
  match siblings {
    Some(items) => {
      for item in items {
        if item.full_name == name || item.name == name {
          return Some(item)
        }
      }
      None
    }
    None => None
  }
}

///|
fn parse_default(
  kind : @reflect.Kind,
  text : String?,
  resolved : String?,
) -> @reflect.Value {
  let _ = resolved
  match text {
    Some(value) =>
      match kind {
        @reflect.Bool => @reflect.Bool(value == "true")
        @reflect.Int32 | @reflect.Sint32 | @reflect.Sfixed32 =>
          @reflect.Int32(parse_int_text(value).to_int())
        @reflect.Int64 | @reflect.Sint64 | @reflect.Sfixed64 =>
          @reflect.Int64(parse_int_text(value))
        @reflect.Uint32 | @reflect.Fixed32 =>
          @reflect.Uint32(parse_int_text(value).to_int().reinterpret_as_uint())
        @reflect.Uint64 | @reflect.Fixed64 =>
          @reflect.Uint64(parse_int_text(value).reinterpret_as_uint64())
        @reflect.Float =>
          @reflect.Float(@float.Float::from_double(parse_double_text(value)))
        @reflect.Double => @reflect.Double(parse_double_text(value))
        @reflect.String => @reflect.String(value)
        @reflect.Bytes => @reflect.Bytes(@utf8.encode(value))
        _ => @reflect.Invalid
      }
    None => @reflect.zero_value(kind)
  }
}

///|
fn build_enum(
  proto : EnumDescriptorProto,
  scope : String,
  file_path : String,
  closed_by_default : Bool,
) -> @reflect.EnumDescriptor {
  let full_name = @reflect.qualify(scope, proto.name)
  let values : Array[@reflect.EnumValueDescriptor] = []
  for value in proto.value {
    values.push({
      name: value.name,
      number: value.number,
      full_name: @reflect.qualify(scope, value.name),
    })
  }
  let closed = if proto.features.enum_type == 0 {
    closed_by_default
  } else {
    proto.features.enum_type == 2
  }
  { name: proto.name, full_name, values, closed, file_path, }
}

///|
fn build_service(
  proto : ServiceDescriptorProto,
  scope : String,
  file_path : String,
) -> @reflect.ServiceDescriptor {
  let full_name = @reflect.qualify(scope, proto.name)
  let methods : Array[@reflect.MethodDescriptor] = []
  for m in proto.methods {
    methods.push({
      name: m.name,
      full_name: full_name + "." + m.name,
      input_type: m.input_type,
      output_type: m.output_type,
      streaming_client: m.client_streaming,
      streaming_server: m.server_streaming,
    })
  }
  { name: proto.name, full_name, methods, file_path, }
}

///|
/// `foo_bar` becomes `fooBar`, the JSON name default.
pub fn to_json_name(name : String) -> String {
  let out = Buffer()
  let mut upper = false
  for i in 0..<name.length() {
    let ch = char_at(name, i)
    if ch == '_' {
      upper = true
    } else if upper {
      out.write_string_utf8(upper_char(ch).to_string())
      upper = false
    } else {
      out.write_string_utf8(ch.to_string())
    }
  }
  @utf8.decode(out.to_bytes()) catch {
    _ => name
  }
}

///|
fn char_at(text : String, index : Int32) -> Char {
  text[index].to_int().to_char().unwrap_or('?')
}

///|
fn parse_int_text(text : String) -> Int64 {
  let mut i = 0
  let negative = text.length() > 0 && char_at(text, 0) == '-'
  if negative || (text.length() > 0 && char_at(text, 0) == '+') {
    i = 1
  }
  let mut value = 0L
  while i < text.length() {
    let ch = char_at(text, i)
    if ch < '0' || ch > '9' {
      return 0L
    }
    value = value * 10L + (ch.to_int() - '0'.to_int()).to_int64()
    i = i + 1
  }
  if negative {
    -value
  } else {
    value
  }
}

///|
fn parse_double_text(text : String) -> Double {
  // Only the forms a proto default takes: an optional sign, digits, a decimal
  // point, and an optional exponent.
  let mut i = 0
  let negative = text.length() > 0 && char_at(text, 0) == '-'
  if negative || (text.length() > 0 && char_at(text, 0) == '+') {
    i = 1
  }
  let mut value = 0.0
  while i < text.length() && char_at(text, i) >= '0' && char_at(text, i) <= '9' {
    value = value * 10.0 +
      (char_at(text, i).to_int() - '0'.to_int()).to_double()
    i = i + 1
  }
  if i < text.length() && char_at(text, i) == '.' {
    i = i + 1
    let mut scale = 0.1
    while i < text.length() &&
          char_at(text, i) >= '0' &&
          char_at(text, i) <= '9' {
      value = value +
        (char_at(text, i).to_int() - '0'.to_int()).to_double() * scale
      scale = scale * 0.1
      i = i + 1
    }
  }
  if negative {
    -value
  } else {
    value
  }
}

///|
fn upper_char(ch : Char) -> Char {
  if ch >= 'a' && ch <= 'z' {
    (ch.to_int() - 32).to_char().unwrap_or(ch)
  } else {
    ch
  }
}

///|
/// The proto form of a runtime file descriptor, for a caller that has to hand a
/// file to something that speaks the descriptor shape.
pub fn to_file_descriptor_proto(
  file : @reflect.FileDescriptor,
) -> FileDescriptorProto {
  let messages : Array[DescriptorProto] = []
  for message in file.messages {
    messages.push(to_message_proto(message))
  }
  let enums : Array[EnumDescriptorProto] = []
  for item in file.enums {
    enums.push(to_enum_proto(item))
  }
  let services : Array[ServiceDescriptorProto] = []
  for service in file.services {
    let methods : Array[MethodDescriptorProto] = []
    for m in service.methods {
      methods.push({
        name: m.name,
        input_type: dotted(m.input_type),
        output_type: dotted(m.output_type),
        client_streaming: m.streaming_client,
        server_streaming: m.streaming_server,
      })
    }
    services.push({ name: service.name, methods, })
  }
  {
    name: file.path,
    package_name: file.package_name,
    syntax: match file.syntax {
      @reflect.Proto2 => "proto2"
      @reflect.Proto3 => "proto3"
      @reflect.Editions => "editions"
    },
    message_type: messages,
    enum_type: enums,
    service: services,
    extension: [],
    dependency: file.dependencies,
    public_dependency: [],
    edition: file.edition,
    features: features_auto,
    options: [],
  }
}

///|
fn dotted(name : String) -> String {
  if name.length() == 0 || name[0] == '.' {
    name
  } else {
    "." + name
  }
}

///|
fn to_message_proto(message : @reflect.MessageDescriptor) -> DescriptorProto {
  let fields : Array[FieldDescriptorProto] = []
  for field in message.fields {
    let is_proto3_opt = match field.oneof_index {
      Some(idx) =>
        idx >= 0 &&
        idx < message.oneofs.length() &&
        message.oneofs[idx].synthetic
      None => false
    }
    fields.push(to_field_proto(field, is_proto3_opt, message.syntax))
  }
  let nested : Array[DescriptorProto] = []
  for item in message.nested_messages {
    nested.push(to_message_proto(item))
  }
  let enums : Array[EnumDescriptorProto] = []
  for item in message.nested_enums {
    enums.push(to_enum_proto(item))
  }
  let oneofs : Array[OneofDescriptorProto] = []
  for oneof in message.oneofs {
    oneofs.push({ name: oneof.name, })
  }
  {
    name: message.name,
    field: fields,
    nested_type: nested,
    enum_type: enums,
    extension: [],
    oneof_decl: oneofs,
    reserved_range: message.reserved_ranges,
    reserved_name: message.reserved_names,
    extension_range: message.extension_ranges,
    map_entry: message.is_map_entry,
    features: features_auto,
    options: [],
  }
}

///|
fn to_field_proto(
  field : @reflect.FieldDescriptor,
  proto3_optional : Bool,
  syntax : @reflect.Syntax,
) -> FieldDescriptorProto {
  let packed_off = syntax != @reflect.Proto2 &&
    field.cardinality == @reflect.Repeated &&
    field.kind.is_numeric() &&
    !field.packed
  {
    name: field.name,
    number: field.number,
    label: field.cardinality.code(),
    type_code: field.kind.code(),
    type_name: match field.kind {
      @reflect.Message | @reflect.Group =>
        match field.message_type {
          Some(name) => Some(dotted(name))
          None => None
        }
      @reflect.Enum =>
        match field.enum_type {
          Some(name) => Some(dotted(name))
          None => None
        }
      _ => None
    },
    json_name: Some(field.json_name),
    default_value: None,
    oneof_index: field.oneof_index,
    proto3_optional,
    packed_off,
    extendee: None,
    features: features_auto,
    options: [],
  }
}

///|
fn to_enum_proto(item : @reflect.EnumDescriptor) -> EnumDescriptorProto {
  let values : Array[EnumValueDescriptorProto] = []
  for value in item.values {
    values.push({ name: value.name, number: value.number, })
  }
  { name: item.name, value: values, features: features_auto, options: [], }
}
