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

///|
fn check_wire(
  got : @wire.WireType,
  want : @wire.WireType,
  at : Int32,
) -> Unit raise Refused {
  if got != want {
    raise Syntax("wire mismatch at " + at.to_string())
  }
}

///|
fn map_wire(err : @wire.Refused) -> Refused {
  Syntax(err.to_string())
}

///|
fn decode_enum_value_proto(
  bytes : BytesView,
) -> EnumValueDescriptorProto raise Refused {
  let mut name = ""
  let mut number : Int32 = 0
  let mut pos = 0
  let end = bytes.length()
  while pos < end {
    let (field, wtype, next) = @wire.consume_tag(bytes, at=pos, limit=end) catch {
      e => raise map_wire(e)
    }
    pos = next
    match field {
      1 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_string(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        name = v
        pos = n
      }
      2 => {
        check_wire(wtype, Varint, pos)
        let (v, n) = @wire.consume_varint(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        number = v.to_int()
        pos = n
      }
      _ =>
        pos = @wire.skip_field(bytes, at=pos, limit=end, limits=@wire.limits) catch {
          e => raise map_wire(e)
        }
    }
  }
  { name, number, }
}

///|
fn decode_enum_proto(bytes : BytesView) -> EnumDescriptorProto raise Refused {
  let mut name = ""
  let values : Array[EnumValueDescriptorProto] = []
  let mut pos = 0
  let end = bytes.length()
  while pos < end {
    let (field, wtype, next) = @wire.consume_tag(bytes, at=pos, limit=end) catch {
      e => raise map_wire(e)
    }
    pos = next
    match field {
      1 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_string(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        name = v
        pos = n
      }
      2 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_bytes(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        values.push(decode_enum_value_proto(v))
        pos = n
      }
      _ =>
        pos = @wire.skip_field(bytes, at=pos, limit=end, limits=@wire.limits) catch {
          e => raise map_wire(e)
        }
    }
  }
  { name, value: values, features: features_auto, options: [], }
}

///|
fn decode_field_options_packed_off(bytes : BytesView) -> Bool raise Refused {
  let mut packed_off = false
  let mut pos = 0
  let end = bytes.length()
  while pos < end {
    let (field, wtype, next) = @wire.consume_tag(bytes, at=pos, limit=end) catch {
      e => raise map_wire(e)
    }
    pos = next
    match field {
      2 => {
        check_wire(wtype, Varint, pos)
        let (v, n) = @wire.consume_varint(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        if v == 0UL {
          packed_off = true
        }
        pos = n
      }
      _ =>
        pos = @wire.skip_field(bytes, at=pos, limit=end, limits=@wire.limits) catch {
          e => raise map_wire(e)
        }
    }
  }
  packed_off
}

///|
fn decode_message_options_map_entry(bytes : BytesView) -> Bool raise Refused {
  let mut map_entry = false
  let mut pos = 0
  let end = bytes.length()
  while pos < end {
    let (field, wtype, next) = @wire.consume_tag(bytes, at=pos, limit=end) catch {
      e => raise map_wire(e)
    }
    pos = next
    match field {
      7 => {
        check_wire(wtype, Varint, pos)
        let (v, n) = @wire.consume_varint(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        map_entry = v != 0UL
        pos = n
      }
      _ =>
        pos = @wire.skip_field(bytes, at=pos, limit=end, limits=@wire.limits) catch {
          e => raise map_wire(e)
        }
    }
  }
  map_entry
}

///|
fn decode_range(bytes : BytesView) -> (Int32, Int32) raise Refused {
  let mut start : Int32 = 0
  let mut finish : Int32 = 0
  let mut pos = 0
  let end = bytes.length()
  while pos < end {
    let (field, wtype, next) = @wire.consume_tag(bytes, at=pos, limit=end) catch {
      e => raise map_wire(e)
    }
    pos = next
    match field {
      1 => {
        check_wire(wtype, Varint, pos)
        let (v, n) = @wire.consume_varint(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        start = v.to_int()
        pos = n
      }
      2 => {
        check_wire(wtype, Varint, pos)
        let (v, n) = @wire.consume_varint(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        finish = v.to_int()
        pos = n
      }
      _ =>
        pos = @wire.skip_field(bytes, at=pos, limit=end, limits=@wire.limits) catch {
          e => raise map_wire(e)
        }
    }
  }
  (start, finish)
}

///|
fn decode_oneof_proto(bytes : BytesView) -> OneofDescriptorProto raise Refused {
  let mut name = ""
  let mut pos = 0
  let end = bytes.length()
  while pos < end {
    let (field, wtype, next) = @wire.consume_tag(bytes, at=pos, limit=end) catch {
      e => raise map_wire(e)
    }
    pos = next
    match field {
      1 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_string(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        name = v
        pos = n
      }
      _ =>
        pos = @wire.skip_field(bytes, at=pos, limit=end, limits=@wire.limits) catch {
          e => raise map_wire(e)
        }
    }
  }
  { name, }
}

///|
fn decode_field_proto(bytes : BytesView) -> FieldDescriptorProto raise Refused {
  let mut name = ""
  let mut extendee : String? = None
  let mut number : Int32 = 0
  let mut label : Int32 = 1
  let mut type_code : Int32 = 0
  let mut type_name : String? = None
  let mut default_value : String? = None
  let mut packed_off = false
  let mut oneof_index : Int32? = None
  let mut json_name : String? = None
  let mut proto3_optional = false
  let mut pos = 0
  let end = bytes.length()
  while pos < end {
    let (field, wtype, next) = @wire.consume_tag(bytes, at=pos, limit=end) catch {
      e => raise map_wire(e)
    }
    pos = next
    match field {
      1 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_string(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        name = v
        pos = n
      }
      2 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_string(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        extendee = Some(v)
        pos = n
      }
      3 => {
        check_wire(wtype, Varint, pos)
        let (v, n) = @wire.consume_varint(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        number = v.to_int()
        pos = n
      }
      4 => {
        check_wire(wtype, Varint, pos)
        let (v, n) = @wire.consume_varint(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        label = v.to_int()
        pos = n
      }
      5 => {
        check_wire(wtype, Varint, pos)
        let (v, n) = @wire.consume_varint(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        type_code = v.to_int()
        pos = n
      }
      6 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_string(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        type_name = if v.length() > 0 { Some(v) } else { None }
        pos = n
      }
      7 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_string(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        default_value = Some(v)
        pos = n
      }
      8 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_bytes(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        packed_off = decode_field_options_packed_off(v)
        pos = n
      }
      9 => {
        check_wire(wtype, Varint, pos)
        let (v, n) = @wire.consume_varint(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        oneof_index = Some(v.to_int())
        pos = n
      }
      10 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_string(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        json_name = if v.length() > 0 { Some(v) } else { None }
        pos = n
      }
      17 => {
        check_wire(wtype, Varint, pos)
        let (v, n) = @wire.consume_varint(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        proto3_optional = v != 0UL
        pos = n
      }
      _ =>
        pos = @wire.skip_field(bytes, at=pos, limit=end, limits=@wire.limits) catch {
          e => raise map_wire(e)
        }
    }
  }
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
    features: features_auto,
    options: [],
  }
}

///|
fn decode_message_proto(bytes : BytesView) -> DescriptorProto raise Refused {
  let mut name = ""
  let fields : Array[FieldDescriptorProto] = []
  let nested_type : Array[DescriptorProto] = []
  let enum_type : Array[EnumDescriptorProto] = []
  let extension_range : Array[(Int32, Int32)] = []
  let extension : Array[FieldDescriptorProto] = []
  let mut map_entry = false
  let oneof_decl : Array[OneofDescriptorProto] = []
  let reserved_range : Array[(Int32, Int32)] = []
  let reserved_name : Array[String] = []
  let mut pos = 0
  let end = bytes.length()
  while pos < end {
    let (field, wtype, next) = @wire.consume_tag(bytes, at=pos, limit=end) catch {
      e => raise map_wire(e)
    }
    pos = next
    match field {
      1 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_string(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        name = v
        pos = n
      }
      2 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_bytes(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        fields.push(decode_field_proto(v))
        pos = n
      }
      3 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_bytes(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        nested_type.push(decode_message_proto(v))
        pos = n
      }
      4 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_bytes(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        enum_type.push(decode_enum_proto(v))
        pos = n
      }
      5 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_bytes(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        extension_range.push(decode_range(v))
        pos = n
      }
      6 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_bytes(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        extension.push(decode_field_proto(v))
        pos = n
      }
      7 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_bytes(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        map_entry = decode_message_options_map_entry(v)
        pos = n
      }
      8 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_bytes(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        oneof_decl.push(decode_oneof_proto(v))
        pos = n
      }
      9 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_bytes(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        reserved_range.push(decode_range(v))
        pos = n
      }
      10 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_string(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        reserved_name.push(v)
        pos = n
      }
      _ =>
        pos = @wire.skip_field(bytes, at=pos, limit=end, limits=@wire.limits) catch {
          e => raise map_wire(e)
        }
    }
  }
  {
    name,
    field: fields,
    nested_type,
    enum_type,
    extension,
    oneof_decl,
    reserved_range,
    reserved_name,
    extension_range,
    map_entry,
    features: features_auto,
    options: [],
  }
}

///|
fn decode_method_proto(
  bytes : BytesView,
) -> MethodDescriptorProto raise Refused {
  let mut name = ""
  let mut input_type = ""
  let mut output_type = ""
  let mut client_streaming = false
  let mut server_streaming = false
  let mut pos = 0
  let end = bytes.length()
  while pos < end {
    let (field, wtype, next) = @wire.consume_tag(bytes, at=pos, limit=end) catch {
      e => raise map_wire(e)
    }
    pos = next
    match field {
      1 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_string(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        name = v
        pos = n
      }
      2 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_string(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        input_type = v
        pos = n
      }
      3 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_string(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        output_type = v
        pos = n
      }
      5 => {
        check_wire(wtype, Varint, pos)
        let (v, n) = @wire.consume_varint(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        client_streaming = v != 0UL
        pos = n
      }
      6 => {
        check_wire(wtype, Varint, pos)
        let (v, n) = @wire.consume_varint(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        server_streaming = v != 0UL
        pos = n
      }
      _ =>
        pos = @wire.skip_field(bytes, at=pos, limit=end, limits=@wire.limits) catch {
          e => raise map_wire(e)
        }
    }
  }
  { name, input_type, output_type, client_streaming, server_streaming, }
}

///|
fn decode_service_proto(
  bytes : BytesView,
) -> ServiceDescriptorProto raise Refused {
  let mut name = ""
  let methods : Array[MethodDescriptorProto] = []
  let mut pos = 0
  let end = bytes.length()
  while pos < end {
    let (field, wtype, next) = @wire.consume_tag(bytes, at=pos, limit=end) catch {
      e => raise map_wire(e)
    }
    pos = next
    match field {
      1 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_string(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        name = v
        pos = n
      }
      2 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_bytes(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        methods.push(decode_method_proto(v))
        pos = n
      }
      _ =>
        pos = @wire.skip_field(bytes, at=pos, limit=end, limits=@wire.limits) catch {
          e => raise map_wire(e)
        }
    }
  }
  { name, methods, }
}

///|
/// Decode a `FileDescriptorProto` from protobuf wire bytes.
pub fn decode_file_proto(
  bytes : BytesView,
) -> FileDescriptorProto raise Refused {
  let mut name = ""
  let mut package_name = ""
  let dependency : Array[String] = []
  let message_type : Array[DescriptorProto] = []
  let enum_type : Array[EnumDescriptorProto] = []
  let service : Array[ServiceDescriptorProto] = []
  let extension : Array[FieldDescriptorProto] = []
  let public_dependency : Array[Int32] = []
  let mut syntax = "proto2"
  let mut pos = 0
  let end = bytes.length()
  while pos < end {
    let (field, wtype, next) = @wire.consume_tag(bytes, at=pos, limit=end) catch {
      e => raise map_wire(e)
    }
    pos = next
    match field {
      1 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_string(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        name = v
        pos = n
      }
      2 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_string(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        package_name = v
        pos = n
      }
      3 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_string(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        dependency.push(v)
        pos = n
      }
      4 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_bytes(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        message_type.push(decode_message_proto(v))
        pos = n
      }
      5 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_bytes(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        enum_type.push(decode_enum_proto(v))
        pos = n
      }
      6 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_bytes(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        service.push(decode_service_proto(v))
        pos = n
      }
      7 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_bytes(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        extension.push(decode_field_proto(v))
        pos = n
      }
      10 => {
        check_wire(wtype, Varint, pos)
        let (v, n) = @wire.consume_varint(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        public_dependency.push(v.to_int())
        pos = n
      }
      12 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_string(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        if v.length() > 0 {
          syntax = v
        }
        pos = n
      }
      _ =>
        pos = @wire.skip_field(bytes, at=pos, limit=end, limits=@wire.limits) catch {
          e => raise map_wire(e)
        }
    }
  }
  {
    name,
    package_name,
    syntax,
    message_type,
    enum_type,
    service,
    extension,
    dependency,
    public_dependency,
    edition: None,
    features: features_auto,
    options: [],
  }
}

///|
/// Decode a `FileDescriptorSet` into runtime `FileDescriptor`s.
pub fn decode_file_set(
  bytes : BytesView,
) -> Array[@reflect.FileDescriptor] raise Refused {
  let out : Array[@reflect.FileDescriptor] = []
  let mut pos = 0
  let end = bytes.length()
  while pos < end {
    let (field, wtype, next) = @wire.consume_tag(bytes, at=pos, limit=end) catch {
      e => raise map_wire(e)
    }
    pos = next
    match field {
      1 => {
        check_wire(wtype, LengthDelimited, pos)
        let (v, n) = @wire.consume_bytes(bytes, at=pos, limit=end) catch {
          e => raise map_wire(e)
        }
        out.push(build_file(decode_file_proto(v)))
        pos = n
      }
      _ =>
        pos = @wire.skip_field(bytes, at=pos, limit=end, limits=@wire.limits) catch {
          e => raise map_wire(e)
        }
    }
  }
  out
}
