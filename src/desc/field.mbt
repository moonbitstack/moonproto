///|
fn build_field(
  proto : FieldDescriptorProto,
  containing : String,
  scope : String,
  file_path : String,
  syntax : @reflect.Syntax,
  symbols : Array[String],
  siblings : Array[@reflect.MessageDescriptor]?,
) -> @reflect.FieldDescriptor raise Refused {
  let _ = file_path
  let mut kind = match @reflect.Kind::of(proto.type_code) {
    Some(kind) => kind
    None => raise Type(proto.name)
  }
  // `features.message_encoding = DELIMITED` is the editions spelling of a
  // group: the same start/end tags, a different declaration.
  if proto.features.message_encoding == 2 && kind == @reflect.Message {
    kind = @reflect.Group
  }
  let cardinality = match proto.label {
    2 => @reflect.Required
    3 => @reflect.Repeated
    _ => @reflect.Optional
  }
  let resolved = match proto.type_name {
    Some(name) => resolve_type(name, scope, symbols)
    None => None
  }
  let is_extension = proto.extendee is Some(_)
  let mut is_map = false
  let mut map_key_field = None
  let mut map_value_field = None
  if cardinality == @reflect.Repeated && kind == @reflect.Message {
    match resolved {
      Some(entry_name) =>
        match find_nested(siblings, entry_name) {
          Some(entry) =>
            if entry.is_map_entry {
              is_map = true
              map_key_field = entry.map_key
              map_value_field = entry.map_value
            }
          None => ()
        }
      None => ()
    }
  }
  let json_name = match proto.json_name {
    Some(name) =>
      if name.length() > 0 {
        name
      } else {
        to_json_name(proto.name)
      }
    None => to_json_name(proto.name)
  }
  let text_name = if kind == @reflect.Group {
    @reflect.short_name(
      match resolved {
        Some(name) => name
        None => proto.name
      },
    )
  } else {
    proto.name
  }
  let packed = if cardinality == @reflect.Repeated && kind.is_numeric() {
    match proto.features.repeated_field_encoding {
      1 => true
      2 => false
      _ =>
        match syntax {
          @reflect.Proto3 | @reflect.Editions => !proto.packed_off
          @reflect.Proto2 => false
        }
    }
  } else {
    false
  }
  let mut has_default = false
  if syntax == @reflect.Proto2 {
    match proto.default_value {
      Some(_) => has_default = true
      None => ()
    }
  }
  let default_value = if has_default {
    parse_default(kind, proto.default_value, resolved)
  } else {
    @reflect.zero_value(kind)
  }
  let has_presence = match proto.features.field_presence {
    1 | 3 => true
    2 => false
    _ =>
      syntax == @reflect.Proto2 ||
      // Editions default to explicit presence, unlike proto3.
      syntax == @reflect.Editions ||
      cardinality == @reflect.Required ||
      proto.oneof_index is Some(_) ||
      proto.proto3_optional ||
      kind.is_message()
  }
  let containing_name = match proto.extendee {
    Some(name) =>
      match resolve_type(name, scope, symbols) {
        Some(full) => full
        None => containing
      }
    None => containing
  }
  let full_name = if is_extension {
    @reflect.qualify(scope, proto.name)
  } else {
    containing + "." + proto.name
  }
  {
    name: proto.name,
    full_name,
    number: proto.number,
    kind,
    cardinality,
    json_name,
    text_name,
    has_presence,
    is_extension,
    is_map,
    packed,
    oneof_index: proto.oneof_index,
    message_type: if kind.is_message() {
      resolved
    } else {
      None
    },
    enum_type: if kind == @reflect.Enum {
      resolved
    } else {
      None
    },
    has_default,
    default_value,
    default_enum_name: proto.default_value,
    containing_message: containing_name,
    map_key_field,
    map_value_field,
  }
}
