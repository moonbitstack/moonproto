///|
fn get_string(message : &@reflect.Message, number : Int32) -> String {
  match message.descriptor().field_by_number(number) {
    Some(field) =>
      if message.has(field) {
        message.get(field).string()
      } else {
        ""
      }
    None => ""
  }
}

///|
fn get_int(message : &@reflect.Message, number : Int32) -> Int32 {
  match message.descriptor().field_by_number(number) {
    Some(field) =>
      if message.has(field) {
        match message.get(field) {
          @reflect.Enum(value) => value
          value => value.int().to_int()
        }
      } else {
        0
      }
    None => 0
  }
}

///|
fn get_bool(message : &@reflect.Message, number : Int32) -> Bool {
  match message.descriptor().field_by_number(number) {
    Some(field) =>
      if message.has(field) {
        message.get(field).bool()
      } else {
        false
      }
    None => false
  }
}

///|
fn get_strings(message : &@reflect.Message, number : Int32) -> Array[String] {
  let out : Array[String] = []
  match message.descriptor().field_by_number(number) {
    Some(field) =>
      if message.has(field) {
        match message.get(field) {
          @reflect.ListView(list) =>
            for i in 0..<list.length() {
              out.push(list.get(i).string())
            }
          _ => ()
        }
      }
    None => ()
  }
  out
}

///|
/// A singular message field, absent when unset.
fn get_message(
  message : &@reflect.Message,
  number : Int32,
) -> &@reflect.Message? {
  match message.descriptor().field_by_number(number) {
    Some(field) =>
      if message.has(field) {
        Some(message.get(field).message())
      } else {
        None
      }
    None => None
  }
}

///|
fn get_messages(
  message : &@reflect.Message,
  number : Int32,
) -> Array[&@reflect.Message] {
  let out : Array[&@reflect.Message] = []
  match message.descriptor().field_by_number(number) {
    Some(field) =>
      if message.has(field) {
        match message.get(field) {
          @reflect.ListView(list) =>
            for i in 0..<list.length() {
              out.push(list.get(i).message())
            }
          _ => ()
        }
      }
    None => ()
  }
  out
}

///|
/// protoc sends feature overrides unresolved: a declaration carries only the
/// features written on it, and children inherit the rest from their parent.
/// Collect the six that change the generated shape.
fn read_features(
  owner : &@reflect.Message,
  options_field : Int32,
  features_field : Int32,
) -> @desc.Features {
  match get_message(owner, options_field) {
    Some(options) =>
      match get_message(options, features_field) {
        Some(set) =>
          {
            field_presence: get_int(set, 1),
            enum_type: get_int(set, 2),
            repeated_field_encoding: get_int(set, 3),
            utf8_validation: get_int(set, 4),
            message_encoding: get_int(set, 5),
            json_format: get_int(set, 6),
          }
        None => @desc.features_auto
      }
    None => @desc.features_auto
  }
}

///|
/// `Edition` is an enum on the wire; keep the spelling the descriptor records
/// use so generated files read the same way as parsed `.proto` sources.
fn edition_name(code : Int32) -> String? {
  match code {
    998 => Some("proto2")
    999 => Some("proto3")
    1000 => Some("2023")
    1001 => Some("2024")
    1002 => Some("2026")
    9999 => Some("UNSTABLE")
    _ => None
  }
}

///|
/// Decode a `CodeGeneratorRequest`.
pub fn decode_request(bytes : Bytes) -> Request raise Refused {
  let message_type = find_type(
    plugin_types, "google.protobuf.compiler.CodeGeneratorRequest",
  )
  let message = message_type.new_message()
  @proto.decode(bytes, message) catch {
    err => raise Proto(err)
  }
  let files : Array[@desc.FileDescriptorProto] = []
  for item in get_messages(message, 15) {
    files.push(to_file_proto(item))
  }
  {
    files_to_generate: get_strings(message, 1),
    parameter: get_string(message, 2),
    proto_file: files,
  }
}

///|
fn to_file_proto(message : &@reflect.Message) -> @desc.FileDescriptorProto {
  let features = @desc.Features::merge(
    @desc.features_auto,
    read_features(message, 8, 50),
  )
  let messages : Array[@desc.DescriptorProto] = []
  for item in get_messages(message, 4) {
    messages.push(to_message_proto(item, features))
  }
  let enums : Array[@desc.EnumDescriptorProto] = []
  for item in get_messages(message, 5) {
    enums.push(to_enum_proto(item, features))
  }
  let services : Array[@desc.ServiceDescriptorProto] = []
  for item in get_messages(message, 6) {
    services.push(to_service_proto(item))
  }
  let extensions : Array[@desc.FieldDescriptorProto] = []
  for item in get_messages(message, 7) {
    extensions.push(to_field_proto(item, features))
  }
  {
    name: get_string(message, 1),
    package_name: get_string(message, 2),
    syntax: get_string(message, 12),
    message_type: messages,
    enum_type: enums,
    service: services,
    extension: extensions,
    dependency: get_strings(message, 3),
    public_dependency: [],
    edition: edition_name(get_int(message, 14)),
    features,
    options: [],
  }
}

///|
fn to_message_proto(
  message : &@reflect.Message,
  parent : @desc.Features,
) -> @desc.DescriptorProto {
  let features = @desc.Features::merge(parent, read_features(message, 7, 12))
  let fields : Array[@desc.FieldDescriptorProto] = []
  for item in get_messages(message, 2) {
    fields.push(to_field_proto(item, features))
  }
  let nested : Array[@desc.DescriptorProto] = []
  for item in get_messages(message, 3) {
    nested.push(to_message_proto(item, features))
  }
  let enums : Array[@desc.EnumDescriptorProto] = []
  for item in get_messages(message, 4) {
    enums.push(to_enum_proto(item, features))
  }
  let extension_ranges : Array[(Int32, Int32)] = []
  for item in get_messages(message, 5) {
    extension_ranges.push((get_int(item, 1), get_int(item, 2)))
  }
  let extensions : Array[@desc.FieldDescriptorProto] = []
  for item in get_messages(message, 6) {
    extensions.push(to_field_proto(item, features))
  }
  let oneofs : Array[@desc.OneofDescriptorProto] = []
  for item in get_messages(message, 8) {
    oneofs.push({ name: get_string(item, 1), })
  }
  let reserved_ranges : Array[(Int32, Int32)] = []
  for item in get_messages(message, 9) {
    reserved_ranges.push((get_int(item, 1), get_int(item, 2)))
  }
  let map_entry = match get_message(message, 7) {
    Some(options) => get_bool(options, 7)
    None => false
  }
  {
    name: get_string(message, 1),
    field: fields,
    nested_type: nested,
    enum_type: enums,
    extension: extensions,
    oneof_decl: oneofs,
    reserved_range: reserved_ranges,
    reserved_name: get_strings(message, 10),
    extension_range: extension_ranges,
    map_entry,
    features,
    options: [],
  }
}

///|
fn to_field_proto(
  message : &@reflect.Message,
  parent : @desc.Features,
) -> @desc.FieldDescriptorProto {
  let features = @desc.Features::merge(parent, read_features(message, 8, 21))
  // Only an explicit `[packed = false]` turns packing off. An options message
  // that exists solely to carry `features` must not be read as that request.
  let packed_off = match get_message(message, 8) {
    Some(options) =>
      match options.descriptor().field_by_number(2) {
        Some(field) => options.has(field) && !get_bool(options, 2)
        None => false
      }
    None => false
  }
  {
    name: get_string(message, 1),
    number: get_int(message, 3),
    label: get_int(message, 4),
    type_code: get_int(message, 5),
    type_name: match get_string(message, 6) {
      "" => None
      text => Some(text)
    },
    json_name: match get_string(message, 10) {
      "" => None
      text => Some(text)
    },
    default_value: match get_string(message, 7) {
      "" => None
      text => Some(text)
    },
    oneof_index: match message.descriptor().field_by_number(9) {
      Some(field) =>
        if message.has(field) {
          Some(get_int(message, 9))
        } else {
          None
        }
      None => None
    },
    proto3_optional: get_bool(message, 17),
    packed_off,
    extendee: match get_string(message, 2) {
      "" => None
      text => Some(text)
    },
    features,
    options: [],
  }
}

///|
fn to_enum_proto(
  message : &@reflect.Message,
  parent : @desc.Features,
) -> @desc.EnumDescriptorProto {
  let features = @desc.Features::merge(parent, read_features(message, 3, 7))
  let values : Array[@desc.EnumValueDescriptorProto] = []
  for item in get_messages(message, 2) {
    values.push({ name: get_string(item, 1), number: get_int(item, 2), })
  }
  { name: get_string(message, 1), value: values, features, options: [], }
}

///|
fn to_service_proto(
  message : &@reflect.Message,
) -> @desc.ServiceDescriptorProto {
  let methods : Array[@desc.MethodDescriptorProto] = []
  for item in get_messages(message, 2) {
    methods.push({
      name: get_string(item, 1),
      input_type: get_string(item, 2),
      output_type: get_string(item, 3),
      client_streaming: get_bool(item, 5),
      server_streaming: get_bool(item, 6),
    })
  }
  { name: get_string(message, 1), methods, }
}

///|
