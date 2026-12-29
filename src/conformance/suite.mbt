// The conformance harness: request descriptors, a rich test message, and the
// handler that reads one format and writes another.

///|
fn f(
  name : String,
  number : Int32,
  label : Int32,
  type_code : Int32,
  type_name : String?,
  oneof_index : Int32?,
) -> @desc.FieldDescriptorProto {
  {
    name,
    number,
    label,
    type_code,
    type_name,
    json_name: None,
    default_value: None,
    oneof_index,
    proto3_optional: false,
    packed_off: false,
    extendee: None,
    features: @desc.features_auto,
    options: [],
  }
}

///|
/// A field with presence. `conformance.proto` puts the payloads and the results
/// in oneofs, so each of them is a value whether or not it is empty; the harness
/// states the presence without the oneof, because it answers on two fields at
/// once and a oneof would drop the first.
fn f_optional(
  name : String,
  number : Int32,
  label : Int32,
  type_code : Int32,
  type_name : String?,
) -> @desc.FieldDescriptorProto {
  {
    ..f(name, number, label, type_code, type_name, None),
    proto3_optional: true,
  }
}

///|
fn m(
  name : String,
  fields : Array[@desc.FieldDescriptorProto],
  nested : Array[@desc.DescriptorProto],
  enums : Array[@desc.EnumDescriptorProto],
  oneofs : Array[@desc.OneofDescriptorProto],
  map_entry : Bool,
) -> @desc.DescriptorProto {
  {
    name,
    field: fields,
    nested_type: nested,
    enum_type: enums,
    extension: [],
    oneof_decl: oneofs,
    reserved_range: [],
    reserved_name: [],
    extension_range: [],
    map_entry,
    features: @desc.features_auto,
    options: [],
  }
}

///|
fn request_descriptor() -> @desc.FileDescriptorProto {
  let request = m(
    "ConformanceRequest",
    [
      f_optional("protobuf_payload", 1, 1, 12, None),
      f_optional("json_payload", 2, 1, 9, None),
      f(
        "requested_output_format",
        3,
        1,
        14,
        Some(".conformance.WireFormat"),
        None,
      ),
      f("message_type", 4, 1, 9, None, None),
      f("test_category", 5, 1, 14, Some(".conformance.TestCategory"), None),
      f_optional("jspb_payload", 7, 1, 9, None),
      f_optional("text_payload", 8, 1, 9, None),
      f("print_unknown_fields", 9, 1, 8, None, None),
    ],
    [],
    [],
    [],
    false,
  )
  let response = m(
    "ConformanceResponse",
    [
      f_optional("parse_error", 1, 1, 9, None),
      f_optional("runtime_error", 2, 1, 9, None),
      f_optional("protobuf_payload", 3, 1, 12, None),
      f_optional("json_payload", 4, 1, 9, None),
      f_optional("skipped", 5, 1, 9, None),
      f_optional("serialize_error", 6, 1, 9, None),
      f_optional("jspb_payload", 7, 1, 9, None),
      f_optional("text_payload", 8, 1, 9, None),
      f_optional("timeout_error", 9, 1, 9, None),
    ],
    [],
    [],
    [],
    false,
  )
  {
    name: "conformance.proto",
    package_name: "conformance",
    syntax: "proto3",
    message_type: [request, response],
    enum_type: [
      {
        name: "WireFormat",
        value: [
          { name: "UNSPECIFIED", number: 0, },
          { name: "PROTOBUF", number: 1, },
          { name: "JSON", number: 2, },
          { name: "JSPB", number: 3, },
          { name: "TEXT_FORMAT", number: 4, },
        ],
        features: @desc.features_auto,
        options: [],
      },
      {
        name: "TestCategory",
        value: [
          { name: "UNSPECIFIED_TEST", number: 0, },
          { name: "BINARY_TEST", number: 1, },
          { name: "JSON_TEST", number: 2, },
          { name: "JSON_IGNORE_UNKNOWN_PARSING_TEST", number: 3, },
          { name: "TEXT_FORMAT_TEST", number: 4, },
        ],
        features: @desc.features_auto,
        options: [],
      },
    ],
    service: [],
    extension: [],
    dependency: [],
    public_dependency: [],
    edition: None,
    features: @desc.features_auto,
    options: [],
  }
}

///|
/// A message that exercises every scalar kind, a packed repeat, a map, a
/// nested message, an enum and a oneof.
pub fn test_descriptor() -> @desc.FileDescriptorProto {
  let entry = m(
    "CountsEntry",
    [f("key", 1, 1, 9, None, None), f("value", 2, 1, 5, None, None)],
    [],
    [],
    [],
    true,
  )
  let nested = m("Nested", [f("value", 1, 1, 5, None, None)], [], [], [], false)
  let message = m(
    "TestAllTypes",
    [
      f("i32", 1, 1, 5, None, None),
      f("i64", 2, 1, 3, None, None),
      f("u32", 3, 1, 13, None, None),
      f("u64", 4, 1, 4, None, None),
      f("s32", 5, 1, 17, None, None),
      f("s64", 6, 1, 18, None, None),
      f("f32", 7, 1, 7, None, None),
      f("f64", 8, 1, 6, None, None),
      f("sf32", 9, 1, 15, None, None),
      f("sf64", 10, 1, 16, None, None),
      f("flt", 11, 1, 2, None, None),
      f("dbl", 12, 1, 1, None, None),
      f("flag", 13, 1, 8, None, None),
      f("text", 14, 1, 9, None, None),
      f("blob", 15, 1, 12, None, None),
      f("nums", 16, 3, 5, None, None),
      f("names", 17, 3, 9, None, None),
      f(
        "counts",
        18,
        3,
        11,
        Some(".conformance.TestAllTypes.CountsEntry"),
        None,
      ),
      f("child", 19, 1, 11, Some(".conformance.TestAllTypes.Nested"), None),
      f("color", 20, 1, 14, Some(".conformance.Color"), None),
      f("which_text", 21, 1, 9, None, Some(0)),
      f("which_i32", 22, 1, 5, None, Some(0)),
    ],
    [entry, nested],
    [],
    [{ name: "choice", }],
    false,
  )
  {
    name: "test_messages.proto",
    package_name: "conformance",
    syntax: "proto3",
    message_type: [message],
    enum_type: [
      {
        name: "Color",
        value: [{ name: "RED", number: 0, }, { name: "BLUE", number: 1, }],
        features: @desc.features_auto,
        options: [],
      },
    ],
    service: [],
    extension: [],
    dependency: [],
    public_dependency: [],
    edition: None,
    features: @desc.features_auto,
    options: [],
  }
}

///|
let conformance_types : @reflect.Types = build_types()

///|
fn build_types() -> @reflect.Types {
  let types = @reflect.Types::new()
  register(types, request_descriptor())
  return types
}

///|
fn register(types : @reflect.Types, file : @desc.FileDescriptorProto) -> Unit {
  let built = @desc.build_file(file) catch { _ => return }
  register_messages(types, built.messages)
}

///|
fn register_messages(
  types : @reflect.Types,
  messages : Array[@reflect.MessageDescriptor],
) -> Unit {
  for message in messages {
    let message_type = @dynamic.new_message_type(message)
    types.register_message(message_type) catch {
      _ => ()
    }
    register_messages(types, message.nested_messages)
  }
}

///|
