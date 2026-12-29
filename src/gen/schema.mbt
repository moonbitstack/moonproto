// The plugin protocol's descriptors and the mapping to and from `desc` records.

///|
pub(all) suberror Refused {
  Protocol(String)
  Proto(@proto.Refused)
  Desc(@desc.Refused)
  /// A field refers to a type no file in the request declares, so the
  /// generated source could not name it.
  Unknown(String)
}

///|
pub impl Show for Refused with fn output(self, logger) {
  match self {
    Protocol(message) => logger.write_string("protocol: " + message)
    Proto(_) => logger.write_string("message could not be decoded")
    Desc(_) => logger.write_string("descriptor could not be built")
    Unknown(name) => logger.write_string("no generated type for " + name)
  }
}

///|
pub extend Refused with Show::{to_string, output}

///|
/// One request to generate code.
pub(all) struct Request {
  files_to_generate : Array[String]
  parameter : String
  proto_file : Array[@desc.FileDescriptorProto]
}

///|
fn f(
  name : String,
  number : Int32,
  label : Int32,
  type_code : Int32,
  type_name : String?,
) -> @desc.FieldDescriptorProto {
  {
    name,
    number,
    label,
    type_code,
    type_name,
    json_name: None,
    default_value: None,
    oneof_index: None,
    proto3_optional: false,
    packed_off: false,
    extendee: None,
    features: @desc.features_auto,
    options: [],
  }
}

///|
fn m(
  name : String,
  fields : Array[@desc.FieldDescriptorProto],
  nested : Array[@desc.DescriptorProto],
) -> @desc.DescriptorProto {
  {
    name,
    field: fields,
    nested_type: nested,
    enum_type: [],
    extension: [],
    oneof_decl: [],
    reserved_range: [],
    reserved_name: [],
    extension_range: [],
    map_entry: false,
    features: @desc.features_auto,
    options: [],
  }
}

///|
fn descriptor_file() -> @desc.FileDescriptorProto {
  // `FeatureSet` members are enums on the wire but plain varints, so declaring
  // them as int32 lets us read the values without importing every feature enum.
  let feature_set = m(
    "FeatureSet",
    [
      f("field_presence", 1, 1, 5, None),
      f("enum_type", 2, 1, 5, None),
      f("repeated_field_encoding", 3, 1, 5, None),
      f("utf8_validation", 4, 1, 5, None),
      f("message_encoding", 5, 1, 5, None),
      f("json_format", 6, 1, 5, None),
    ],
    [],
  )
  let feature_ref = Some(".google.protobuf.FeatureSet")
  let options = m(
    "MessageOptions",
    [f("map_entry", 7, 1, 8, None), f("features", 12, 1, 11, feature_ref)],
    [],
  )
  let field_options = m(
    "FieldOptions",
    [f("packed", 2, 1, 8, None), f("features", 21, 1, 11, feature_ref)],
    [],
  )
  let file_options = m("FileOptions", [f("features", 50, 1, 11, feature_ref)], [])
  let enum_options = m("EnumOptions", [f("features", 7, 1, 11, feature_ref)], [])
  let extension_range = m(
    "ExtensionRange",
    [f("start", 1, 1, 5, None), f("end", 2, 1, 5, None)],
    [],
  )
  let reserved_range = m(
    "ReservedRange",
    [f("start", 1, 1, 5, None), f("end", 2, 1, 5, None)],
    [],
  )
  let enum_value = m(
    "EnumValueDescriptorProto",
    [f("name", 1, 1, 9, None), f("number", 2, 1, 5, None)],
    [],
  )
  let enum_descriptor = m(
    "EnumDescriptorProto",
    [
      f("name", 1, 1, 9, None),
      f("value", 2, 3, 11, Some(".google.protobuf.EnumValueDescriptorProto")),
      f("options", 3, 1, 11, Some(".google.protobuf.EnumOptions")),
    ],
    [enum_value],
  )
  let oneof_descriptor = m("OneofDescriptorProto", [f("name", 1, 1, 9, None)], [])
  let field_descriptor = m(
    "FieldDescriptorProto",
    [
      f("name", 1, 1, 9, None),
      f("number", 3, 1, 5, None),
      f("label", 4, 1, 14, Some(".google.protobuf.FieldDescriptorProto.Label")),
      f("type", 5, 1, 14, Some(".google.protobuf.FieldDescriptorProto.Type")),
      f("type_name", 6, 1, 9, None),
      f("default_value", 7, 1, 9, None),
      f("options", 8, 1, 11, Some(".google.protobuf.FieldOptions")),
      f("oneof_index", 9, 1, 5, None),
      f("json_name", 10, 1, 9, None),
      f("proto3_optional", 17, 1, 8, None),
    ],
    [],
  )
  let message_descriptor = m(
    "DescriptorProto",
    [
      f("name", 1, 1, 9, None),
      f("field", 2, 3, 11, Some(".google.protobuf.FieldDescriptorProto")),
      f("nested_type", 3, 3, 11, Some(".google.protobuf.DescriptorProto")),
      f("enum_type", 4, 3, 11, Some(".google.protobuf.EnumDescriptorProto")),
      f(
        "extension_range",
        5,
        3,
        11,
        Some(".google.protobuf.DescriptorProto.ExtensionRange"),
      ),
      f("extension", 6, 3, 11, Some(".google.protobuf.FieldDescriptorProto")),
      f("options", 7, 1, 11, Some(".google.protobuf.MessageOptions")),
      f("oneof_decl", 8, 3, 11, Some(".google.protobuf.OneofDescriptorProto")),
      f(
        "reserved_range",
        9,
        3,
        11,
        Some(".google.protobuf.DescriptorProto.ReservedRange"),
      ),
      f("reserved_name", 10, 3, 9, None),
    ],
    [extension_range, reserved_range],
  )
  let method_descriptor = m(
    "MethodDescriptorProto",
    [
      f("name", 1, 1, 9, None),
      f("input_type", 2, 1, 9, None),
      f("output_type", 3, 1, 9, None),
      f("client_streaming", 5, 1, 8, None),
      f("server_streaming", 6, 1, 8, None),
    ],
    [],
  )
  let service_descriptor = m(
    "ServiceDescriptorProto",
    [
      f("name", 1, 1, 9, None),
      f("method", 2, 3, 11, Some(".google.protobuf.MethodDescriptorProto")),
    ],
    [],
  )
  let file_descriptor = m(
    "FileDescriptorProto",
    [
      f("name", 1, 1, 9, None),
      f("package", 2, 1, 9, None),
      f("dependency", 3, 3, 9, None),
      f("message_type", 4, 3, 11, Some(".google.protobuf.DescriptorProto")),
      f("enum_type", 5, 3, 11, Some(".google.protobuf.EnumDescriptorProto")),
      f("service", 6, 3, 11, Some(".google.protobuf.ServiceDescriptorProto")),
      f("extension", 7, 3, 11, Some(".google.protobuf.FieldDescriptorProto")),
      f("options", 8, 1, 11, Some(".google.protobuf.FileOptions")),
      f("syntax", 12, 1, 9, None),
      f("edition", 14, 1, 5, None),
    ],
    [],
  )
  let enums : Array[@desc.EnumDescriptorProto] = [
    {
      name: "Type",
      value: [
        { name: "TYPE_DOUBLE", number: 1, },
        { name: "TYPE_FLOAT", number: 2, },
        { name: "TYPE_INT64", number: 3, },
        { name: "TYPE_UINT64", number: 4, },
        { name: "TYPE_INT32", number: 5, },
        { name: "TYPE_FIXED64", number: 6, },
        { name: "TYPE_FIXED32", number: 7, },
        { name: "TYPE_BOOL", number: 8, },
        { name: "TYPE_STRING", number: 9, },
        { name: "TYPE_GROUP", number: 10, },
        { name: "TYPE_MESSAGE", number: 11, },
        { name: "TYPE_BYTES", number: 12, },
        { name: "TYPE_UINT32", number: 13, },
        { name: "TYPE_ENUM", number: 14, },
        { name: "TYPE_SFIXED32", number: 15, },
        { name: "TYPE_SFIXED64", number: 16, },
        { name: "TYPE_SINT32", number: 17, },
        { name: "TYPE_SINT64", number: 18, },
      ],
      features: @desc.features_auto,
      options: [],
    },
    {
      name: "Label",
      value: [
        { name: "LABEL_OPTIONAL", number: 1, },
        { name: "LABEL_REQUIRED", number: 2, },
        { name: "LABEL_REPEATED", number: 3, },
      ],
      features: @desc.features_auto,
      options: [],
    },
  ]
  {
    name: "google/protobuf/descriptor.proto",
    package_name: "google.protobuf",
    syntax: "proto3",
    message_type: [
      file_descriptor, message_descriptor, field_descriptor, oneof_descriptor, enum_descriptor,
      enum_value, service_descriptor, method_descriptor, extension_range, reserved_range,
      options, field_options, file_options, enum_options, feature_set,
    ],
    enum_type: enums,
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
fn plugin_file() -> @desc.FileDescriptorProto {
  let response_file = m(
    "File",
    [
      f("name", 1, 1, 9, None),
      f("insertion_point", 2, 1, 9, None),
      f("content", 15, 1, 9, None),
    ],
    [],
  )
  let request = m(
    "CodeGeneratorRequest",
    [
      f("file_to_generate", 1, 3, 9, None),
      f("parameter", 2, 1, 9, None),
      f("proto_file", 15, 3, 11, Some(".google.protobuf.FileDescriptorProto")),
    ],
    [],
  )
  let response = m(
    "CodeGeneratorResponse",
    [
      f("error", 1, 1, 9, None),
      f("supported_features", 2, 1, 4, None),
      f("minimum_edition", 3, 1, 5, None),
      f("maximum_edition", 4, 1, 5, None),
      f(
        "file",
        15,
        3,
        11,
        Some(".google.protobuf.compiler.CodeGeneratorResponse.File"),
      ),
    ],
    [response_file],
  )
  {
    name: "google/protobuf/plugin.proto",
    package_name: "google.protobuf.compiler",
    syntax: "proto3",
    message_type: [request, response],
    enum_type: [],
    service: [],
    extension: [],
    dependency: ["google/protobuf/descriptor.proto"],
    public_dependency: [],
    edition: None,
    features: @desc.features_auto,
    options: [],
  }
}

///|
/// The two files the protocol needs, built once.
pub fn types() -> @reflect.Types {
  let types = @reflect.Types::new()
  let files : Array[@desc.FileDescriptorProto] = [
    descriptor_file(),
    plugin_file(),
  ]
  for file in files {
    let built = @desc.build_file(file) catch { _ => continue }
    register_messages(types, built.messages)
  }
  types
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
    // Nested messages are built through the global registry, so the protocol
    // types have to be visible there too.
    @reflect.global_types.register_message(message_type) catch {
      _ => ()
    }
    register_messages(types, message.nested_messages)
  }
}

///|
pub let plugin_types : @reflect.Types = types()

///|
fn find_type(
  types : @reflect.Types,
  name : String,
) -> &@reflect.MessageType raise Refused {
  match types.find_message_by_name(name) {
    Some(found) => found
    None => raise Protocol("no type " + name)
  }
}
