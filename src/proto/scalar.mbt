///|
fn decode_value(
  field : @reflect.FieldDescriptor,
  _wire_type : @wire.WireType,
  bytes : BytesView,
  at : Int32,
  end : Int32,
  depth : Int32,
  opts : UnmarshalOptions,
) -> (@reflect.Value, Int32) raise Refused {
  match field.kind {
    @reflect.String => {
      let (text, next) = @wire.consume_string(bytes, at~, limit=end) catch {
        err => raise Wire(err)
      }
      (String(text), next)
    }
    @reflect.Bytes => {
      let (body, next) = @wire.consume_bytes(bytes, at~, limit=end) catch {
        err => raise Wire(err)
      }
      (Bytes(body.to_owned()), next)
    }
    @reflect.Message | @reflect.Group => {
      let (body, next) = @wire.consume_bytes(bytes, at~, limit=end) catch {
        err => raise Wire(err)
      }
      let value = @reflect.new_element_value(field.kind, field.message_type)
      let target = value.message()
      decode_message(target, body, 0, body.length(), depth + 1, opts)
      (value, next)
    }
    _ => decode_scalar(field, bytes, at, end, depth, opts)
  }
}

///|
fn decode_scalar(
  field : @reflect.FieldDescriptor,
  bytes : BytesView,
  at : Int32,
  end : Int32,
  depth : Int32,
  opts : UnmarshalOptions,
) -> (@reflect.Value, Int32) raise Refused {
  let _ = depth
  let _ = opts
  match field.kind {
    @reflect.Bool => {
      let (v, next) = @wire.consume_varint(bytes, at~, limit=end) catch {
        err => raise Wire(err)
      }
      (Bool(@wire.decode_bool(v)), next)
    }
    @reflect.Int32 => {
      let (v, next) = @wire.consume_varint(bytes, at~, limit=end) catch {
        err => raise Wire(err)
      }
      (Int32(v.to_int()), next)
    }
    @reflect.Int64 => {
      let (v, next) = @wire.consume_varint(bytes, at~, limit=end) catch {
        err => raise Wire(err)
      }
      (Int64(v.reinterpret_as_int64()), next)
    }
    @reflect.Uint32 => {
      let (v, next) = @wire.consume_varint(bytes, at~, limit=end) catch {
        err => raise Wire(err)
      }
      (Uint32(v.to_uint()), next)
    }
    @reflect.Uint64 => {
      let (v, next) = @wire.consume_varint(bytes, at~, limit=end) catch {
        err => raise Wire(err)
      }
      (Uint64(v), next)
    }
    @reflect.Enum => {
      let (v, next) = @wire.consume_varint(bytes, at~, limit=end) catch {
        err => raise Wire(err)
      }
      (Enum(v.to_int()), next)
    }
    @reflect.Sint32 => {
      let (v, next) = @wire.consume_varint(bytes, at~, limit=end) catch {
        err => raise Wire(err)
      }
      (Int32(@wire.decode_zigzag(v & 0xFFFF_FFFFUL).to_int()), next)
    }
    @reflect.Sint64 => {
      let (v, next) = @wire.consume_varint(bytes, at~, limit=end) catch {
        err => raise Wire(err)
      }
      (Int64(@wire.decode_zigzag(v)), next)
    }
    @reflect.Fixed32 => {
      let (v, next) = @wire.consume_fixed32(bytes, at~, limit=end) catch {
        err => raise Wire(err)
      }
      (Uint32(v), next)
    }
    @reflect.Sfixed32 => {
      let (v, next) = @wire.consume_fixed32(bytes, at~, limit=end) catch {
        err => raise Wire(err)
      }
      (Int32(v.reinterpret_as_int()), next)
    }
    @reflect.Float => {
      let (v, next) = @wire.consume_fixed32(bytes, at~, limit=end) catch {
        err => raise Wire(err)
      }
      (Float(@float.Float::reinterpret_from_uint(v)), next)
    }
    @reflect.Fixed64 => {
      let (v, next) = @wire.consume_fixed64(bytes, at~, limit=end) catch {
        err => raise Wire(err)
      }
      (Uint64(v), next)
    }
    @reflect.Sfixed64 => {
      let (v, next) = @wire.consume_fixed64(bytes, at~, limit=end) catch {
        err => raise Wire(err)
      }
      (Int64(v.reinterpret_as_int64()), next)
    }
    @reflect.Double => {
      let (v, next) = @wire.consume_fixed64(bytes, at~, limit=end) catch {
        err => raise Wire(err)
      }
      (Double(v.reinterpret_as_double()), next)
    }
    _ => raise Mismatch(field.name)
  }
}

// -- extensions -------------------------------------------------------------

///|
/// Whether the message carries a value for `extension`. An extension is a field
/// with a flag, so it is read and written through the same path as a declared
