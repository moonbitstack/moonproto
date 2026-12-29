// Binary wire encoding and decoding for `google.protobuf.FileDescriptorProto`
// and `google.protobuf.FileDescriptorSet` per descriptor.proto.

///|
fn write_submsg(buf : @buffer.Buffer, field : Int32, payload : Bytes) -> Unit {
  @wire.append_tag(buf, field, @wire.WireType::LengthDelimited)
  @wire.append_bytes(buf, payload[:])
}

///|
fn write_str(buf : @buffer.Buffer, field : Int32, value : String) -> Unit {
  if value.length() > 0 {
    @wire.append_tag(buf, field, @wire.WireType::LengthDelimited)
    @wire.append_string(buf, value)
  }
}

///|
fn write_int(buf : @buffer.Buffer, field : Int32, value : Int32) -> Unit {
  if value != 0 {
    @wire.append_tag(buf, field, @wire.WireType::Varint)
    @wire.append_varint(buf, value.to_int64().reinterpret_as_uint64())
  }
}

///|
fn write_bool(buf : @buffer.Buffer, field : Int32, value : Bool) -> Unit {
  if value {
    @wire.append_tag(buf, field, @wire.WireType::Varint)
    @wire.append_varint(buf, 1UL)
  }
}

///|
fn encode_enum_value_proto(value : EnumValueDescriptorProto) -> Bytes {
  let buf = @buffer.Buffer()
  write_str(buf, 1, value.name)
  // Always write enum value number (field 2), matching protoc behavior.
  @wire.append_tag(buf, 2, @wire.WireType::Varint)
  @wire.append_varint(buf, value.number.to_int64().reinterpret_as_uint64())
  buf.to_bytes()
}

///|
fn encode_enum_proto(item : EnumDescriptorProto) -> Bytes {
  let buf = @buffer.Buffer()
  write_str(buf, 1, item.name)
  for value in item.value {
    write_submsg(buf, 2, encode_enum_value_proto(value))
  }
  buf.to_bytes()
}

///|
fn encode_field_proto(field : FieldDescriptorProto) -> Bytes {
  let buf = @buffer.Buffer()
  write_str(buf, 1, field.name)
  match field.extendee {
    Some(name) => write_str(buf, 2, name)
    None => ()
  }
  write_int(buf, 3, field.number)
  write_int(buf, 4, field.label)
  write_int(buf, 5, field.type_code)
  match field.type_name {
    Some(name) => write_str(buf, 6, name)
    None => ()
  }
  match field.default_value {
    Some(value) => write_str(buf, 7, value)
    None => ()
  }
  if field.packed_off {
    let opts = @buffer.Buffer()
    @wire.append_tag(opts, 2, @wire.WireType::Varint)
    @wire.append_varint(opts, 0UL)
    write_submsg(buf, 8, opts.to_bytes())
  }
  match field.oneof_index {
    Some(index) => {
      @wire.append_tag(buf, 9, @wire.WireType::Varint)
      @wire.append_varint(buf, index.to_int64().reinterpret_as_uint64())
    }
    None => ()
  }
  match field.json_name {
    Some(name) => write_str(buf, 10, name)
    None => ()
  }
  write_bool(buf, 17, field.proto3_optional)
  buf.to_bytes()
}

///|
fn encode_range(
  buf : @buffer.Buffer,
  field : Int32,
  range : (Int32, Int32),
) -> Unit {
  let inner = @buffer.Buffer()
  write_int(inner, 1, range.0)
  write_int(inner, 2, range.1)
  write_submsg(buf, field, inner.to_bytes())
}

///|
fn encode_message_proto(message : DescriptorProto) -> Bytes {
  let buf = @buffer.Buffer()
  write_str(buf, 1, message.name)
  for field in message.field {
    write_submsg(buf, 2, encode_field_proto(field))
  }
  for nested in message.nested_type {
    write_submsg(buf, 3, encode_message_proto(nested))
  }
  for item in message.enum_type {
    write_submsg(buf, 4, encode_enum_proto(item))
  }
  for range in message.extension_range {
    encode_range(buf, 5, range)
  }
  for ext in message.extension {
    write_submsg(buf, 6, encode_field_proto(ext))
  }
  if message.map_entry {
    let opts = @buffer.Buffer()
    write_bool(opts, 7, true)
    write_submsg(buf, 7, opts.to_bytes())
  }
  for oneof in message.oneof_decl {
    let obuf = @buffer.Buffer()
    write_str(obuf, 1, oneof.name)
    write_submsg(buf, 8, obuf.to_bytes())
  }
  for range in message.reserved_range {
    encode_range(buf, 9, range)
  }
  for name in message.reserved_name {
    write_str(buf, 10, name)
  }
  buf.to_bytes()
}

///|
fn encode_method_proto(m : MethodDescriptorProto) -> Bytes {
  let buf = @buffer.Buffer()
  write_str(buf, 1, m.name)
  write_str(buf, 2, m.input_type)
  write_str(buf, 3, m.output_type)
  write_bool(buf, 5, m.client_streaming)
  write_bool(buf, 6, m.server_streaming)
  buf.to_bytes()
}

///|
fn encode_service_proto(service : ServiceDescriptorProto) -> Bytes {
  let buf = @buffer.Buffer()
  write_str(buf, 1, service.name)
  for m in service.methods {
    write_submsg(buf, 2, encode_method_proto(m))
  }
  buf.to_bytes()
}

///|
/// Encode a `FileDescriptorProto` to protobuf wire bytes.
pub fn encode_file_proto(file : FileDescriptorProto) -> Bytes {
  let buf = @buffer.Buffer()
  write_str(buf, 1, file.name)
  write_str(buf, 2, file.package_name)
  for dep in file.dependency {
    write_str(buf, 3, dep)
  }
  for message in file.message_type {
    write_submsg(buf, 4, encode_message_proto(message))
  }
  for item in file.enum_type {
    write_submsg(buf, 5, encode_enum_proto(item))
  }
  for service in file.service {
    write_submsg(buf, 6, encode_service_proto(service))
  }
  for ext in file.extension {
    write_submsg(buf, 7, encode_field_proto(ext))
  }
  for pub_dep in file.public_dependency {
    @wire.append_tag(buf, 10, @wire.WireType::Varint)
    @wire.append_varint(buf, pub_dep.to_int64().reinterpret_as_uint64())
  }
  write_str(buf, 12, file.syntax)
  buf.to_bytes()
}

///|
/// Encode a runtime `FileDescriptor` as a serialized `FileDescriptorProto`.
pub fn encode_file(file : @reflect.FileDescriptor) -> Bytes {
  encode_file_proto(to_file_descriptor_proto(file))
}

///|
/// Encode multiple runtime `FileDescriptor`s as a `FileDescriptorSet`.
pub fn encode_file_set(files : Array[@reflect.FileDescriptor]) -> Bytes {
  let buf = @buffer.Buffer()
  for file in files {
    write_submsg(buf, 1, encode_file(file))
  }
  buf.to_bytes()
}

// -- decoding ---------------------------------------------------------------
