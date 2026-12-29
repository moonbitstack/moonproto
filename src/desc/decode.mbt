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
