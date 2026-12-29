///|
/// Encode a `CodeGeneratorResponse`.
pub fn encode_response(
  files : Array[(String, String)],
  error : String?,
) -> Bytes raise Refused {
  let message_type = find_type(
    plugin_types, "google.protobuf.compiler.CodeGeneratorResponse",
  )
  let message = message_type.new_message()
  let file_type = find_type(
    plugin_types, "google.protobuf.compiler.CodeGeneratorResponse.File",
  )
  match error {
    Some(text) =>
      match message.descriptor().field_by_number(1) {
        Some(field) => message.set(field, @reflect.String(text))
        None => ()
      }
    None => ()
  }
  // protobuf refuses to send an editions file to a plugin that does not
  // advertise editions support. Claim proto3 optional and every edition from
  // proto2 through 2024; the feature set itself is carried by `syntax` and by
  // the per-declaration defaults in `desc`.
  match message.descriptor().field_by_number(2) {
    Some(field) => message.set(field, @reflect.Uint64(3UL))
    None => ()
  }
  match message.descriptor().field_by_number(3) {
    Some(field) => message.set(field, @reflect.Int32(998))
    None => ()
  }
  match message.descriptor().field_by_number(4) {
    Some(field) => message.set(field, @reflect.Int32(1001))
    None => ()
  }
  let file_field = match message.descriptor().field_by_number(15) {
    Some(field) => field
    None => raise Protocol("no file field")
  }
  let list = message.mutable(file_field).list()
  for pair in files {
    let entry = file_type.new_message()
    match entry.descriptor().field_by_number(1) {
      Some(field) => entry.set(field, @reflect.String(pair.0))
      None => ()
    }
    match entry.descriptor().field_by_number(15) {
      Some(field) => entry.set(field, @reflect.String(pair.1))
      None => ()
    }
    list.append(@reflect.Message(entry))
  }
  @proto.encode(message) catch {
    err => raise Proto(err)
  }
}

// -- the inverse direction, used by tests and by a request-file mode ----------

///|
fn new_message(name : String) -> &@reflect.Message raise Refused {
  find_type(plugin_types, name).new_message()
}

///|
fn set_string(
  message : &@reflect.Message,
  number : Int32,
  text : String,
) -> Unit {
  match message.descriptor().field_by_number(number) {
    Some(field) => message.set(field, @reflect.String(text))
    None => ()
  }
}

///|
fn set_int(message : &@reflect.Message, number : Int32, value : Int32) -> Unit {
  match message.descriptor().field_by_number(number) {
    Some(field) => message.set(field, @reflect.Int32(value))
    None => ()
  }
}

///|
fn set_enum(message : &@reflect.Message, number : Int32, value : Int32) -> Unit {
  match message.descriptor().field_by_number(number) {
    Some(field) => message.set(field, @reflect.Enum(value))
    None => ()
  }
}

///|
fn set_bool(message : &@reflect.Message, number : Int32, value : Bool) -> Unit {
  match message.descriptor().field_by_number(number) {
    Some(field) => message.set(field, @reflect.Bool(value))
    None => ()
  }
}

///|
fn set_child(
  message : &@reflect.Message,
  number : Int32,
  child : &@reflect.Message,
) -> Unit {
  match message.descriptor().field_by_number(number) {
    Some(field) => message.set(field, @reflect.Message(child))
    None => ()
  }
}

///|
fn add_message(
  message : &@reflect.Message,
  number : Int32,
  child : &@reflect.Message,
) -> Unit {
  match message.descriptor().field_by_number(number) {
    Some(field) => message.mutable(field).list().append(@reflect.Message(child))
    None => ()
  }
}

///|
/// The request encoder is the inverse of `decode_request`: it writes the same
/// unresolved feature sets protoc sends, so a round trip exercises inheritance.
fn add_features(
  owner : &@reflect.Message,
  options_field : Int32,
  options_name : String,
  features_field : Int32,
  features : @desc.Features,
) -> Unit raise Refused {
  let options = new_message(options_name)
  let set = new_message("google.protobuf.FeatureSet")
  if features.field_presence != 0 {
    set_int(set, 1, features.field_presence)
  }
  if features.enum_type != 0 {
    set_int(set, 2, features.enum_type)
  }
  if features.repeated_field_encoding != 0 {
    set_int(set, 3, features.repeated_field_encoding)
  }
  if features.utf8_validation != 0 {
    set_int(set, 4, features.utf8_validation)
  }
  if features.message_encoding != 0 {
    set_int(set, 5, features.message_encoding)
  }
  if features.json_format != 0 {
    set_int(set, 6, features.json_format)
  }
  set_child(options, features_field, set)
  set_child(owner, options_field, options)
}

///|
fn edition_code(edition : String?) -> Int32 {
  match edition {
    Some("proto2") => 998
    Some("proto3") => 999
    Some("2023") => 1000
    Some("2024") => 1001
    Some("2026") => 1002
    Some("UNSTABLE") => 9999
    _ => 0
  }
}

///|
fn add_string(
  message : &@reflect.Message,
  number : Int32,
  text : String,
) -> Unit {
  match message.descriptor().field_by_number(number) {
    Some(field) => message.mutable(field).list().append(@reflect.String(text))
    None => ()
  }
}

///|
fn encode_field(
  field : @desc.FieldDescriptorProto,
) -> &@reflect.Message raise Refused {
  let message = new_message("google.protobuf.FieldDescriptorProto")
  set_string(message, 1, field.name)
  set_int(message, 3, field.number)
  match field.extendee {
    Some(name) => set_string(message, 2, name)
    None => ()
  }
  set_enum(message, 4, field.label)
  set_enum(message, 5, field.type_code)
  match field.type_name {
    Some(name) => set_string(message, 6, name)
    None => ()
  }
  match field.json_name {
    Some(name) => set_string(message, 10, name)
    None => ()
  }
  match field.default_value {
    Some(value) => set_string(message, 7, value)
    None => ()
  }
  match field.oneof_index {
    Some(index) => set_int(message, 9, index)
    None => ()
  }
  if field.proto3_optional {
    set_bool(message, 17, true)
  }
  add_features(message, 8, "google.protobuf.FieldOptions", 21, field.features)
  message
}

///|
fn encode_enum(
  item : @desc.EnumDescriptorProto,
) -> &@reflect.Message raise Refused {
  let message = new_message("google.protobuf.EnumDescriptorProto")
  set_string(message, 1, item.name)
  for value in item.value {
    let value_message = new_message("google.protobuf.EnumValueDescriptorProto")
    set_string(value_message, 1, value.name)
    set_int(value_message, 2, value.number)
    add_message(message, 2, value_message)
  }
  add_features(message, 3, "google.protobuf.EnumOptions", 7, item.features)
  message
}

///|
fn encode_message(
  item : @desc.DescriptorProto,
) -> &@reflect.Message raise Refused {
  let message = new_message("google.protobuf.DescriptorProto")
  set_string(message, 1, item.name)
  for field in item.field {
    add_message(message, 2, encode_field(field))
  }
  for nested in item.nested_type {
    add_message(message, 3, encode_message(nested))
  }
  for enum_item in item.enum_type {
    add_message(message, 4, encode_enum(enum_item))
  }
  for field in item.extension {
    add_message(message, 6, encode_field(field))
  }
  for oneof in item.oneof_decl {
    let oneof_message = new_message("google.protobuf.OneofDescriptorProto")
    set_string(oneof_message, 1, oneof.name)
    add_message(message, 8, oneof_message)
  }
  for name in item.reserved_name {
    add_string(message, 10, name)
  }
  add_features(message, 7, "google.protobuf.MessageOptions", 12, item.features)
  message
}

///|
fn encode_service(
  item : @desc.ServiceDescriptorProto,
) -> &@reflect.Message raise Refused {
  let message = new_message("google.protobuf.ServiceDescriptorProto")
  set_string(message, 1, item.name)
  for m in item.methods {
    let method_message = new_message("google.protobuf.MethodDescriptorProto")
    set_string(method_message, 1, m.name)
    set_string(method_message, 2, m.input_type)
    set_string(method_message, 3, m.output_type)
    if m.client_streaming {
      set_bool(method_message, 5, true)
    }
    if m.server_streaming {
      set_bool(method_message, 6, true)
    }
    add_message(message, 2, method_message)
  }
  message
}

///|
fn encode_file(
  file : @desc.FileDescriptorProto,
) -> &@reflect.Message raise Refused {
  let message = new_message("google.protobuf.FileDescriptorProto")
  set_string(message, 1, file.name)
  set_string(message, 2, file.package_name)
  set_string(message, 12, file.syntax)
  for dependency in file.dependency {
    add_string(message, 3, dependency)
  }
  for item in file.message_type {
    add_message(message, 4, encode_message(item))
  }
  for item in file.enum_type {
    add_message(message, 5, encode_enum(item))
  }
  for item in file.service {
    add_message(message, 6, encode_service(item))
  }
  for item in file.extension {
    add_message(message, 7, encode_field(item))
  }
  let edition = edition_code(file.edition)
  if edition != 0 {
    set_int(message, 14, edition)
  }
  add_features(message, 8, "google.protobuf.FileOptions", 50, file.features)
  message
}

///|
/// Encode a request, the inverse of `decode_request`.
pub fn encode_request(request : Request) -> Bytes raise Refused {
  let message = new_message("google.protobuf.compiler.CodeGeneratorRequest")
  for name in request.files_to_generate {
    add_string(message, 1, name)
  }
  if request.parameter.length() > 0 {
    set_string(message, 2, request.parameter)
  }
  for file in request.proto_file {
    add_message(message, 15, encode_file(file))
  }
  @proto.encode(message) catch {
    err => raise Proto(err)
  }
}

///|
/// Decode a response: the generated files and the error, if any.
pub fn decode_response(
  bytes : Bytes,
) -> (Array[(String, String)], String?) raise Refused {
  let message = new_message("google.protobuf.compiler.CodeGeneratorResponse")
  @proto.decode(bytes, message) catch {
    err => raise Proto(err)
  }
  let files : Array[(String, String)] = []
  for item in get_messages(message, 15) {
    files.push((get_string(item, 1), get_string(item, 15)))
  }
  let error = match get_string(message, 1) {
    "" => None
    text => Some(text)
  }
  (files, error)
}
