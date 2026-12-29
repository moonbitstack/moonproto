// Emitting MoonBit code from a file descriptor. Each message becomes a struct
// whose fields are the protobuf fields, with typed accessors and a `Message`
// implementation that reads and writes them; each enum becomes a MoonBit enum
// with `code` and `of`. The generated file also registers its types and its own
// descriptor, so reflection, `Any` and the encoders work with no further setup.

///|
fn escape(text : String) -> String {
  let out = Buffer()
  for i in 0..<text.length() {
    let ch = text[i].to_int().to_char().unwrap_or('?')
    if ch == '\\' {
      out.write_string_utf8("\\\\")
    } else if ch == '"' {
      out.write_string_utf8("\\\"")
    } else if ch == '\n' {
      out.write_string_utf8("\\n")
    } else if ch == '\r' {
      out.write_string_utf8("\\r")
    } else if ch == '\t' {
      out.write_string_utf8("\\t")
    } else {
      out.write_string_utf8(ch.to_string())
    }
  }
  @utf8.decode(out.to_bytes()) catch {
    _ => ""
  }
}

///|
fn emit_features(f : @desc.Features) -> String {
  "@desc.Features::{ field_presence: " +
  f.field_presence.to_string() +
  ", enum_type: " +
  f.enum_type.to_string() +
  ", repeated_field_encoding: " +
  f.repeated_field_encoding.to_string() +
  ", message_encoding: " +
  f.message_encoding.to_string() +
  ", utf8_validation: " +
  f.utf8_validation.to_string() +
  ", json_format: " +
  f.json_format.to_string() +
  " }"
}

///|
fn emit_options(options : Array[(String, String)]) -> String {
  let out = Buffer()
  for pair in options {
    out.write_string_utf8(
      "(\"" + escape(pair.0) + "\", \"" + escape(pair.1) + "\"), ",
    )
  }
  "[" + utf8_of(out.to_bytes()) + "]"
}

///|
fn emit_field(
  field : @desc.FieldDescriptorProto,
  indentation : String,
) -> String {
  let type_name = match field.type_name {
    Some(name) => "Some(\"" + escape(name) + "\")"
    None => "None"
  }
  let json_name = match field.json_name {
    Some(name) => "Some(\"" + escape(name) + "\")"
    None => "None"
  }
  let default_value = match field.default_value {
    Some(value) => "Some(\"" + escape(value) + "\")"
    None => "None"
  }
  let oneof = match field.oneof_index {
    Some(index) => "Some(" + index.to_string() + ")"
    None => "None"
  }
  indentation +
  "@desc.FieldDescriptorProto::{ name: \"" +
  escape(field.name) +
  "\", number: " +
  field.number.to_string() +
  ", label: " +
  field.label.to_string() +
  ", type_code: " +
  field.type_code.to_string() +
  ", type_name: " +
  type_name +
  ", json_name: " +
  json_name +
  ", default_value: " +
  default_value +
  ", oneof_index: " +
  oneof +
  ", proto3_optional: " +
  (if field.proto3_optional { "true" } else { "false" }) +
  ", packed_off: " +
  (if field.packed_off { "true" } else { "false" }) +
  ", extendee: " +
  (match field.extendee {
    Some(name) => "Some(\"" + escape(name) + "\")"
    None => "None"
  }) +
  ", features: " +
  emit_features(field.features) +
  ", options: " +
  emit_options(field.options) +
  " }"
}

///|
fn emit_enum_proto(
  item : @desc.EnumDescriptorProto,
  indentation : String,
) -> String {
  let values = Buffer()
  for value in item.value {
    values.write_string_utf8(
      indentation +
      "  @desc.EnumValueDescriptorProto::{ name: \"" +
      escape(value.name) +
      "\", number: " +
      value.number.to_string() +
      " },\n",
    )
  }
  indentation +
  "@desc.EnumDescriptorProto::{\n" +
  indentation +
  "  name: \"" +
  escape(item.name) +
  "\",\n" +
  indentation +
  "  value: [\n" +
  utf8_of(values.to_bytes()) +
  indentation +
  "  ],\n" +
  indentation +
  "  features: " +
  emit_features(item.features) +
  ",\n" +
  indentation +
  "  options: " +
  emit_options(item.options) +
  ",\n" +
  indentation +
  "}"
}

///|
fn utf8_of(bytes : Bytes) -> String {
  @utf8.decode(bytes) catch {
    _ => ""
  }
}

///|
fn emit_message_proto(
  message : @desc.DescriptorProto,
  indentation : String,
) -> String {
  let inner = indentation + "  "
  let fields = Buffer()
  for field in message.field {
    fields.write_string_utf8(emit_field(field, inner + "  ") + ",\n")
  }
  let nested = Buffer()
  for item in message.nested_type {
    nested.write_string_utf8(emit_message_proto(item, inner + "  ") + ",\n")
  }
  let enums = Buffer()
  for item in message.enum_type {
    enums.write_string_utf8(emit_enum_proto(item, inner + "  ") + ",\n")
  }
  let extensions = Buffer()
  for field in message.extension {
    extensions.write_string_utf8(emit_field(field, inner + "  ") + ",\n")
  }
  let oneofs = Buffer()
  for oneof in message.oneof_decl {
    oneofs.write_string_utf8(
      inner +
      "  @desc.OneofDescriptorProto::{ name: \"" +
      escape(oneof.name) +
      "\" },\n",
    )
  }
  let reserved_ranges = Buffer()
  for range in message.reserved_range {
    reserved_ranges.write_string_utf8(
      "(" + range.0.to_string() + ", " + range.1.to_string() + "), ",
    )
  }
  let reserved_names = Buffer()
  for name in message.reserved_name {
    reserved_names.write_string_utf8("\"" + escape(name) + "\", ")
  }
  let extension_ranges = Buffer()
  for range in message.extension_range {
    extension_ranges.write_string_utf8(
      "(" + range.0.to_string() + ", " + range.1.to_string() + "), ",
    )
  }
  indentation +
  "@desc.DescriptorProto::{\n" +
  inner +
  "name: \"" +
  escape(message.name) +
  "\",\n" +
  inner +
  "field: [\n" +
  utf8_of(fields.to_bytes()) +
  inner +
  "],\n" +
  inner +
  "nested_type: [\n" +
  utf8_of(nested.to_bytes()) +
  inner +
  "],\n" +
  inner +
  "enum_type: [\n" +
  utf8_of(enums.to_bytes()) +
  inner +
  "],\n" +
  inner +
  "extension: [\n" +
  utf8_of(extensions.to_bytes()) +
  inner +
  "],\n" +
  inner +
  "oneof_decl: [\n" +
  utf8_of(oneofs.to_bytes()) +
  inner +
  "],\n" +
  inner +
  "reserved_range: [" +
  utf8_of(reserved_ranges.to_bytes()) +
  "],\n" +
  inner +
  "reserved_name: [" +
  utf8_of(reserved_names.to_bytes()) +
  "],\n" +
  inner +
  "extension_range: [" +
  utf8_of(extension_ranges.to_bytes()) +
  "],\n" +
  inner +
  "map_entry: " +
  (if message.map_entry { "true" } else { "false" }) +
  ",\n" +
  inner +
  "features: " +
  emit_features(message.features) +
  ",\n" +
  inner +
  "options: " +
  emit_options(message.options) +
  ",\n" +
  indentation +
  "}"
}

///|
fn emit_service_proto(
  service : @desc.ServiceDescriptorProto,
  indentation : String,
) -> String {
  let inner = indentation + "  "
  let methods = Buffer()
  for m in service.methods {
    methods.write_string_utf8(
      inner +
      "  @desc.MethodDescriptorProto::{ name: \"" +
      escape(m.name) +
      "\", input_type: \"" +
      escape(m.input_type) +
      "\", output_type: \"" +
      escape(m.output_type) +
      "\", client_streaming: " +
      (if m.client_streaming { "true" } else { "false" }) +
      ", server_streaming: " +
      (if m.server_streaming { "true" } else { "false" }) +
      " },\n",
    )
  }
  indentation +
  "@desc.ServiceDescriptorProto::{\n" +
  inner +
  "name: \"" +
  escape(service.name) +
  "\",\n" +
  inner +
  "methods: [\n" +
  utf8_of(methods.to_bytes()) +
  inner +
  "],\n" +
  indentation +
  "}"
}

///|
fn emit_file_proto(file : @desc.FileDescriptorProto) -> String {
  let messages = Buffer()
  for message in file.message_type {
    messages.write_string_utf8(emit_message_proto(message, "    ") + ",\n")
  }
  let enums = Buffer()
  for item in file.enum_type {
    enums.write_string_utf8(emit_enum_proto(item, "    ") + ",\n")
  }
  let services = Buffer()
  for item in file.service {
    services.write_string_utf8(emit_service_proto(item, "    ") + ",\n")
  }
  let extensions = Buffer()
  for field in file.extension {
    extensions.write_string_utf8(emit_field(field, "    ") + ",\n")
  }
  let dependencies = Buffer()
  for dependency in file.dependency {
    dependencies.write_string_utf8("\"" + escape(dependency) + "\", ")
  }
  "@desc.FileDescriptorProto::{\n" +
  "  name: \"" +
  escape(file.name) +
  "\",\n" +
  "  package_name: \"" +
  escape(file.package_name) +
  "\",\n" +
  "  syntax: \"" +
  escape(file.syntax) +
  "\",\n" +
  "  message_type: [\n" +
  utf8_of(messages.to_bytes()) +
  "  ],\n" +
  "  enum_type: [\n" +
  utf8_of(enums.to_bytes()) +
  "  ],\n" +
  "  service: [\n" +
  utf8_of(services.to_bytes()) +
  "  ],\n" +
  "  extension: [\n" +
  utf8_of(extensions.to_bytes()) +
  "  ],\n" +
  "  dependency: [" +
  utf8_of(dependencies.to_bytes()) +
  "],\n" +
  "  public_dependency: [],\n" +
  "  edition: " +
  (match file.edition {
    Some(text) => "Some(\"" + escape(text) + "\")"
    None => "None"
  }) +
  ",\n" +
  "  features: " +
  emit_features(file.features) +
  ",\n" +
  "  options: " +
  emit_options(file.options) +
  ",\n" +
  "}"
}

///|
/// A generated enum: the variants, `code` and `of`. An open enum carries numbers
/// it does not declare, so every generated enum keeps a variant that can hold
