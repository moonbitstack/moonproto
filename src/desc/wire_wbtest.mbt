// Round-trip tests for FileDescriptorProto / FileDescriptorSet wire encoding.

///|
test "FileDescriptor wire round-trip preserves messages, enums, maps, services, proto3_optional" {
  let entry : DescriptorProto = {
    name: "ExtrasEntry",
    field: [
      {
        name: "key",
        number: 1,
        label: 1,
        type_code: 9,
        type_name: None,
        json_name: None,
        default_value: None,
        oneof_index: None,
        proto3_optional: false,
        packed_off: false,
        extendee: None,
        features: features_auto,
        options: [],
      },
      {
        name: "value",
        number: 2,
        label: 1,
        type_code: 3,
        type_name: None,
        json_name: None,
        default_value: None,
        oneof_index: None,
        proto3_optional: false,
        packed_off: false,
        extendee: None,
        features: features_auto,
        options: [],
      },
    ],
    nested_type: [],
    enum_type: [],
    extension: [],
    oneof_decl: [],
    reserved_range: [],
    reserved_name: [],
    extension_range: [],
    map_entry: true,
    features: features_auto,
    options: [],
  }
  let file_proto : FileDescriptorProto = {
    name: "greet.proto",
    package_name: "greet",
    syntax: "proto3",
    message_type: [
      {
        name: "Hello",
        field: [
          {
            name: "name",
            number: 1,
            label: 1,
            type_code: 9,
            type_name: None,
            json_name: None,
            default_value: None,
            oneof_index: None,
            proto3_optional: false,
            packed_off: false,
            extendee: None,
            features: features_auto,
            options: [],
          },
          {
            name: "nickname",
            number: 2,
            label: 1,
            type_code: 9,
            type_name: None,
            json_name: None,
            default_value: None,
            oneof_index: Some(0),
            proto3_optional: true,
            packed_off: false,
            extendee: None,
            features: features_auto,
            options: [],
          },
          {
            name: "extras",
            number: 3,
            label: 3,
            type_code: 11,
            type_name: Some(".greet.Hello.ExtrasEntry"),
            json_name: None,
            default_value: None,
            oneof_index: None,
            proto3_optional: false,
            packed_off: false,
            extendee: None,
            features: features_auto,
            options: [],
          },
        ],
        nested_type: [entry],
        enum_type: [],
        extension: [],
        oneof_decl: [{ name: "_nickname", }],
        reserved_range: [],
        reserved_name: [],
        extension_range: [],
        map_entry: false,
        features: features_auto,
        options: [],
      },
    ],
    enum_type: [
      {
        name: "Mood",
        value: [
          { name: "MOOD_CALM", number: 0, },
          { name: "MOOD_GLAD", number: 1, },
        ],
        features: features_auto,
        options: [],
      },
    ],
    service: [
      {
        name: "Greeter",
        methods: [
          {
            name: "Say",
            input_type: ".greet.Hello",
            output_type: ".greet.Hello",
            client_streaming: false,
            server_streaming: true,
          },
        ],
      },
    ],
    extension: [],
    dependency: ["google/protobuf/empty.proto"],
    public_dependency: [],
    edition: None,
    features: features_auto,
    options: [],
  }
  let file = build_file(file_proto)
  assert_eq(file.service_names(), ["greet.Greeter"])
  assert_true(file.symbols().contains("greet.Hello"))
  assert_true(file.symbols().contains("greet.Mood"))
  assert_true(file.symbols().contains("greet.Greeter.Say"))

  let set_bytes = encode_file_set([file])
  let back = decode_file_set(set_bytes[:])
  assert_eq(back.length(), 1)
  assert_eq(back[0].path, "greet.proto")
  assert_eq(back[0].package_name, "greet")
  assert_eq(back[0].dependencies, ["google/protobuf/empty.proto"])
  assert_eq(back[0].messages[0].fields[1].has_presence, true)
  assert_eq(back[0].messages[0].oneofs[0].synthetic, true)
  assert_eq(back[0].messages[0].fields[2].is_map, true)
  assert_eq(back[0].services[0].methods[0].streaming_server, true)

  let src = file_source(back[0])
  assert_true(src.contains("syntax = \"proto3\";"))
  assert_true(src.contains("package greet;"))
  assert_true(src.contains("import \"google/protobuf/empty.proto\";"))
  assert_true(src.contains("optional string nickname = 2;"))
  assert_true(src.contains("map<string, int64> extras = 3;"))
  assert_true(
    src.contains("rpc Say(.greet.Hello) returns (stream .greet.Hello);"),
  )
}

///|
test "empty package nested message and map entry build and round-trip cleanly" {
  let entry : DescriptorProto = {
    name: "KvEntry",
    field: [
      {
        name: "key",
        number: 1,
        label: 1,
        type_code: 9,
        type_name: None,
        json_name: None,
        default_value: None,
        oneof_index: None,
        proto3_optional: false,
        packed_off: false,
        extendee: None,
        features: features_auto,
        options: [],
      },
      {
        name: "value",
        number: 2,
        label: 1,
        type_code: 5,
        type_name: None,
        json_name: None,
        default_value: None,
        oneof_index: None,
        proto3_optional: false,
        packed_off: false,
        extendee: None,
        features: features_auto,
        options: [],
      },
    ],
    nested_type: [],
    enum_type: [],
    extension: [],
    oneof_decl: [],
    reserved_range: [],
    reserved_name: [],
    extension_range: [],
    map_entry: true,
    features: features_auto,
    options: [],
  }
  let inner : DescriptorProto = {
    name: "Inner",
    field: [
      {
        name: "v",
        number: 1,
        label: 1,
        type_code: 5,
        type_name: None,
        json_name: None,
        default_value: None,
        oneof_index: None,
        proto3_optional: false,
        packed_off: false,
        extendee: None,
        features: features_auto,
        options: [],
      },
    ],
    nested_type: [],
    enum_type: [],
    extension: [],
    oneof_decl: [],
    reserved_range: [],
    reserved_name: [],
    extension_range: [],
    map_entry: false,
    features: features_auto,
    options: [],
  }
  let file_proto : FileDescriptorProto = {
    name: "nopkg.proto",
    package_name: "",
    syntax: "proto3",
    message_type: [
      {
        name: "Outer",
        field: [
          {
            name: "inner",
            number: 1,
            label: 1,
            type_code: 11,
            type_name: Some(".Outer.Inner"),
            json_name: None,
            default_value: None,
            oneof_index: None,
            proto3_optional: false,
            packed_off: false,
            extendee: None,
            features: features_auto,
            options: [],
          },
          {
            name: "kv",
            number: 2,
            label: 3,
            type_code: 11,
            type_name: Some(".Outer.KvEntry"),
            json_name: None,
            default_value: None,
            oneof_index: None,
            proto3_optional: false,
            packed_off: false,
            extendee: None,
            features: features_auto,
            options: [],
          },
        ],
        nested_type: [inner, entry],
        enum_type: [],
        extension: [],
        oneof_decl: [],
        reserved_range: [],
        reserved_name: [],
        extension_range: [],
        map_entry: false,
        features: features_auto,
        options: [],
      },
    ],
    enum_type: [],
    service: [],
    extension: [],
    dependency: [],
    public_dependency: [],
    edition: None,
    features: features_auto,
    options: [],
  }
  let file = build_file(file_proto)
  assert_eq(file.messages[0].nested_messages[0].full_name, "Outer.Inner")
  assert_eq(file.messages[0].fields[1].is_map, true)
  let raw = encode_file_set([file])
  let back = decode_file_set(raw[:])
  assert_eq(back[0].messages[0].nested_messages[0].full_name, "Outer.Inner")
  assert_eq(back[0].messages[0].fields[1].is_map, true)
}
