///|
fn encode_message(
  buf : Buffer,
  message : &@reflect.Message,
  opts : MarshalOptions,
  depth : Int32,
) -> Unit raise Refused {
  if depth > 10000 {
    raise Recursion(10000)
  }
  let desc = message.descriptor()
  let fields = sorted_fields(desc.fields)
  for field in fields {
    encode_one_of(buf, message, field, opts, depth)
  }
  // Extensions sit in the message's extension ranges and are keyed by number
  // like any other field, so they encode through the same path.
  let extensions : Array[@reflect.FieldDescriptor] = []
  message.range_extensions(fn(field, _value) {
    extensions.push(field)
    true
  })
  for field in sorted_fields(extensions) {
    encode_one_of(buf, message, field, opts, depth)
  }
  buf.write_bytesview(message.get_unknown().bytes())
}

///|
fn encode_one_of(
  buf : Buffer,
  message : &@reflect.Message,
  field : @reflect.FieldDescriptor,
  opts : MarshalOptions,
  depth : Int32,
) -> Unit raise Refused {
  if field.is_map {
    encode_map(buf, message, field, opts, depth)
  } else if field.is_list() {
    encode_list(buf, message, field, opts, depth)
  } else if @reflect.is_populated(message, field) {
    encode_singular(buf, message.get(field), field, opts, depth)
  }
}

///|
fn sorted_fields(
  fields : Array[@reflect.FieldDescriptor],
) -> Array[@reflect.FieldDescriptor] {
  let result = fields.copy()
  let mut i = 1
  while i < result.length() {
    let current = result[i]
    let mut j = i
    while j > 0 && result[j - 1].number > current.number {
      result[j] = result[j - 1]
      j = j - 1
    }
    result[j] = current
    i = i + 1
  }
  result
}

///|
fn encode_list(
  buf : Buffer,
  message : &@reflect.Message,
  field : @reflect.FieldDescriptor,
  opts : MarshalOptions,
  depth : Int32,
) -> Unit raise Refused {
  if !message.has(field) {
    return
  }
  let list = message.get(field).list()
  if list.length() == 0 {
    return
  }
  if field.packed && field.kind.is_numeric() {
    let body = Buffer()
    for i in 0..<list.length() {
      encode_scalar_body(body, field.kind, list.get(i))
    }
    let bytes = body.to_bytes()
    @wire.append_tag(buf, field.number, LengthDelimited)
    @wire.append_bytes(buf, bytes)
  } else {
    for i in 0..<list.length() {
      encode_singular(buf, list.get(i), field, opts, depth)
    }
  }
}

///|
fn encode_map(
  buf : Buffer,
  message : &@reflect.Message,
  field : @reflect.FieldDescriptor,
  opts : MarshalOptions,
  depth : Int32,
) -> Unit raise Refused {
  if !message.has(field) {
    return
  }
  let map = message.get(field).map()
  let entries : Array[(@reflect.MapKey, @reflect.Value)] = []
  map.range(fn(key, value) {
    entries.push((key, value))
    true
  })
  if opts.deterministic {
    sort_entries(entries)
  }
  match (field.map_key_field, field.map_value_field) {
    (Some(key_field), Some(value_field)) =>
      for entry in entries {
        let body = Buffer()
        encode_singular(body, entry.0.value(), key_field, opts, depth)
        encode_singular(body, entry.1, value_field, opts, depth)
        @wire.append_tag(buf, field.number, LengthDelimited)
        @wire.append_bytes(buf, body.to_bytes())
      }
    _ => ()
  }
}

///|
fn sort_entries(entries : Array[(@reflect.MapKey, @reflect.Value)]) -> Unit {
  let mut i = 1
  while i < entries.length() {
    let current = entries[i]
    let mut j = i
    while j > 0 && compare_map_key(entries[j - 1].0, current.0) > 0 {
      entries[j] = entries[j - 1]
      j = j - 1
    }
    entries[j] = current
    i = i + 1
  }
}

///|
fn compare_map_key(a : @reflect.MapKey, b : @reflect.MapKey) -> Int32 {
  match (a, b) {
    (Bool(x), Bool(y)) => if x == y { 0 } else if x { 1 } else { -1 }
    (Int32(x), Int32(y)) => compare_int(x.to_int64(), y.to_int64())
    (Int64(x), Int64(y)) => compare_int(x, y)
    (Uint32(x), Uint32(y)) => compare_int(x.to_int64(), y.to_int64())
    (Uint64(x), Uint64(y)) => if x == y { 0 } else if x < y { -1 } else { 1 }
    (String(x), String(y)) => if x == y { 0 } else if x < y { -1 } else { 1 }
    _ => 0
  }
}

///|
fn compare_int(a : Int64, b : Int64) -> Int32 {
  if a == b {
    0
  } else if a < b {
    -1
  } else {
    1
  }
}

///|
fn encode_singular(
  buf : Buffer,
  value : @reflect.Value,
  field : @reflect.FieldDescriptor,
  opts : MarshalOptions,
  depth : Int32,
) -> Unit raise Refused {
  match field.kind {
    @reflect.Message =>
      encode_nested(
        buf,
        value.message(),
        field.number,
        LengthDelimited,
        opts,
        depth,
      )
    @reflect.Group => {
      @wire.append_tag(buf, field.number, StartGroup)
      encode_message(buf, value.message(), opts, depth + 1)
      @wire.append_tag(buf, field.number, EndGroup)
    }
    @reflect.String => {
      @wire.append_tag(buf, field.number, LengthDelimited)
      @wire.append_string(buf, value.string())
    }
    @reflect.Bytes => {
      @wire.append_tag(buf, field.number, LengthDelimited)
      @wire.append_bytes(buf, value.bytes())
    }
    _ => {
      let (wire_type, _) = wire_type_of(field.kind)
      @wire.append_tag(buf, field.number, wire_type)
      encode_scalar_body(buf, field.kind, value)
    }
  }
}

///|
fn encode_nested(
  buf : Buffer,
  message : &@reflect.Message,
  number : Int32,
  wire_type : @wire.WireType,
  opts : MarshalOptions,
  depth : Int32,
) -> Unit raise Refused {
  let body = Buffer()
  encode_message(body, message, opts, depth + 1)
  @wire.append_tag(buf, number, wire_type)
  @wire.append_bytes(buf, body.to_bytes())
}

///|
fn wire_type_of(kind : @reflect.Kind) -> (@wire.WireType, Bool) {
  match kind {
    @reflect.Double | @reflect.Fixed64 | @reflect.Sfixed64 => (Fixed64, true)
    @reflect.Float | @reflect.Fixed32 | @reflect.Sfixed32 => (Fixed32, true)
    @reflect.String | @reflect.Bytes | @reflect.Message | @reflect.Group =>
      (LengthDelimited, false)
    _ => (Varint, true)
  }
}

///|
fn encode_scalar_body(
  buf : Buffer,
  kind : @reflect.Kind,
  value : @reflect.Value,
) -> Unit {
  match kind {
    @reflect.Bool => @wire.append_varint(buf, @wire.encode_bool(value.bool()))
    @reflect.Int32 =>
      @wire.append_varint(buf, value.int().reinterpret_as_uint64())
    @reflect.Int64 =>
      @wire.append_varint(buf, value.int().reinterpret_as_uint64())
    @reflect.Uint32 => @wire.append_varint(buf, value.uint())
    @reflect.Uint64 => @wire.append_varint(buf, value.uint())
    @reflect.Enum =>
      @wire.append_varint(
        buf,
        value.enum_number().to_int64().reinterpret_as_uint64(),
      )
    @reflect.Sint32 =>
      @wire.append_varint(buf, @wire.encode_zigzag(value.int()))
    @reflect.Sint64 =>
      @wire.append_varint(buf, @wire.encode_zigzag(value.int()))
    @reflect.Fixed32 => @wire.append_fixed32(buf, value.uint().to_uint())
    @reflect.Sfixed32 =>
      @wire.append_fixed32(buf, value.int().to_int().reinterpret_as_uint())
    @reflect.Fixed64 => @wire.append_fixed64(buf, value.uint())
    @reflect.Sfixed64 =>
      @wire.append_fixed64(buf, value.int().reinterpret_as_uint64())
    @reflect.Float =>
      match value {
        @reflect.Float(f) => @wire.append_fixed32(buf, f.reinterpret_as_uint())
        _ => ()
      }
    @reflect.Double =>
      @wire.append_fixed64(buf, value.float().reinterpret_as_uint64())
    _ => ()
  }
}

// -- decoding ---------------------------------------------------------------
