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
