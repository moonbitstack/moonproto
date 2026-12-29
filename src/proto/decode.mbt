///|
fn decode_message(
  message : &@reflect.Message,
  bytes : BytesView,
  start : Int32,
  end : Int32,
  depth : Int32,
  opts : UnmarshalOptions,
) -> Unit raise Refused {
  if depth > opts.recursion_limit {
    raise Recursion(opts.recursion_limit)
  }
  let desc = message.descriptor()
  let mut at = start
  let unknown = Buffer()
  let mut has_unknown = false
  while at < end {
    let (number, wire_type, next) = @wire.consume_tag(bytes, at~, limit=end) catch {
      err => raise Wire(err)
    }
    if wire_type == @wire.EndGroup {
      raise Wire(@wire.Malformed(at, number, 0))
    }
    match field_lookup(message, desc, number) {
      None => {
        let after = @wire.skip_field(bytes, at~, limit=end) catch {
          err => raise Wire(err)
        }
        if !opts.discard_unknown {
          unknown.write_bytesview(bytes.exact_view(start=at, end=after))
          has_unknown = true
        }
        at = after
      }
      Some(field) =>
        at = decode_field(
          message, field, bytes, wire_type, next, end, depth, opts,
        )
    }
  }
  if has_unknown {
    let existing = message.get_unknown().bytes()
    let joined = Buffer()
    joined.write_bytesview(existing)
    joined.write_bytesview(unknown.to_bytes())
    message.set_unknown(@reflect.RawFields::from_bytes(joined.to_bytes()))
  }
}

///|
/// The declared field, or the registered extension declared for this message
/// with that number. An extension's descriptor is not in `desc.fields`.
fn field_lookup(
  message : &@reflect.Message,
  desc : @reflect.MessageDescriptor,
  number : Int32,
) -> @reflect.FieldDescriptor? {
  match desc.field_by_number(number) {
    Some(field) => Some(field)
    None =>
      match
        @reflect.global_types.find_extension_by_number(desc.full_name, number) {
        Some(extension) => {
          let field = extension.descriptor()
          // An extension is registered for the message it extends, but a
          // message may also be a group's body, whose name differs.
          if field.is_extension {
            Some(field)
          } else {
            let _ = message
            None
          }
        }
        None => None
      }
  }
}

///|
fn decode_field(
  message : &@reflect.Message,
  field : @reflect.FieldDescriptor,
  bytes : BytesView,
  wire_type : @wire.WireType,
  at : Int32,
  end : Int32,
  depth : Int32,
  opts : UnmarshalOptions,
) -> Int32 raise Refused {
  if field.is_map {
    check_wire(field, wire_type, @wire.LengthDelimited)
    let (body, next) = @wire.consume_bytes(bytes, at~, limit=end) catch {
      err => raise Wire(err)
    }
    decode_map_entry(message, field, body, depth, opts)
    return next
  }
  // A numeric field accepts a packed payload whether or not its schema says
  // `packed`: proto2 senders may still choose the shorter encoding.
  let packed_shape = field.kind.is_numeric() &&
    wire_type == @wire.LengthDelimited
  if field.is_list() {
    if packed_shape {
      let (body, next) = @wire.consume_bytes(bytes, at~, limit=end) catch {
        err => raise Wire(err)
      }
      let list = message.mutable(field).list()
      let mut inner = 0
      while inner < body.length() {
        let (value, after) = decode_scalar(
          field,
          body,
          inner,
          body.length(),
          depth,
          opts,
        )
        list.append(value)
        inner = after
      }
      return next
    }
    check_wire(field, wire_type, expected_wire(field))
    if field.kind.is_message() {
      let list = message.mutable(field).list()
      let item = list.new_element()
      let (body, next) = if wire_type == @wire.StartGroup {
        @wire.consume_group(bytes, field.number, at~, limit=end) catch {
          err => raise Wire(err)
        }
      } else {
        @wire.consume_bytes(bytes, at~, limit=end) catch {
          err => raise Wire(err)
        }
      }
      decode_message(item.message(), body, 0, body.length(), depth + 1, opts)
      list.append(item)
      return next
    }
    let (value, next) = decode_value(
      field, wire_type, bytes, at, end, depth, opts,
    )
    message.mutable(field).list().append(value)
    return next
  }
  // A singular numeric field with a packed payload takes the last element,
  // which is what every implementation does for a repeated occurrence.
  if packed_shape {
    let (body, next) = @wire.consume_bytes(bytes, at~, limit=end) catch {
      err => raise Wire(err)
    }
    let mut inner = 0
    let mut last : @reflect.Value? = None
    while inner < body.length() {
      let (value, after) = decode_scalar(
        field,
        body,
        inner,
        body.length(),
        depth,
        opts,
      )
      last = Some(value)
      inner = after
    }
    match last {
      Some(value) => message.set(field, value)
      None => ()
    }
    return next
  }
  check_wire(field, wire_type, expected_wire(field))
  if field.kind.is_message() {
    if wire_type == @wire.StartGroup {
      let (body, next) = @wire.consume_group(
        bytes,
        field.number,
        at~,
        limit=end,
      ) catch {
        err => raise Wire(err)
      }
      let target = message.mutable(field).message()
      decode_message(target, body, 0, body.length(), depth + 1, opts)
      return next
    }
    let (body, next) = @wire.consume_bytes(bytes, at~, limit=end) catch {
      err => raise Wire(err)
    }
    let target = message.mutable(field).message()
    decode_message(target, body, 0, body.length(), depth + 1, opts)
    return next
  }
  let (value, next) = decode_value(
    field, wire_type, bytes, at, end, depth, opts,
  )
  message.set(field, value)
  next
}

///|
/// A field's declared wire type. A tag carrying a different one is malformed
/// rather than an invitation to reinterpret the bytes.
fn expected_wire(field : @reflect.FieldDescriptor) -> @wire.WireType {
  match field.kind {
    @reflect.String | @reflect.Bytes | @reflect.Message => @wire.LengthDelimited
    @reflect.Group => @wire.StartGroup
    @reflect.Double | @reflect.Fixed64 | @reflect.Sfixed64 => @wire.Fixed64
    @reflect.Float | @reflect.Fixed32 | @reflect.Sfixed32 => @wire.Fixed32
    _ => @wire.Varint
  }
}

///|
fn check_wire(
  field : @reflect.FieldDescriptor,
  got : @wire.WireType,
  want : @wire.WireType,
) -> Unit raise Refused {
  if got != want {
    raise Mismatch(field.full_name)
  }
}

///|
fn decode_map_entry(
  message : &@reflect.Message,
  field : @reflect.FieldDescriptor,
  body : BytesView,
  depth : Int32,
  opts : UnmarshalOptions,
) -> Unit raise Refused {
  let key_field = match field.map_key_field {
    Some(key) => key
    None => return
  }
  let value_field = match field.map_value_field {
    Some(value) => value
    None => return
  }
  let map = message.mutable(field).map()
  let mut key : @reflect.Value = @reflect.default_for(key_field)
  let mut value : @reflect.Value = map.new_value()
  let mut at = 0
  while at < body.length() {
    let (number, wire_type, next) = @wire.consume_tag(
      body,
      at~,
      limit=body.length(),
    ) catch {
      err => raise Wire(err)
    }
    if number == key_field.number {
      let (parsed, after) = decode_value(
        key_field,
        wire_type,
        body,
        next,
        body.length(),
        depth,
        opts,
      )
      key = parsed
      at = after
    } else if number == value_field.number {
      if value_field.kind.is_message() && value_field.kind != @reflect.Group {
        let (inner, after) = @wire.consume_bytes(
          body,
          at=next,
          limit=body.length(),
        ) catch {
          err => raise Wire(err)
        }
        let target = value.message()
        decode_message(target, inner, 0, inner.length(), depth + 1, opts)
        at = after
      } else {
        let (parsed, after) = decode_value(
          value_field,
          wire_type,
          body,
          next,
          body.length(),
          depth,
          opts,
        )
        value = parsed
        at = after
      }
    } else {
      at = @wire.skip_field(body, at~, limit=body.length()) catch {
        err => raise Wire(err)
      }
    }
  }
  match key.map_key() {
    Some(map_key) => map.set(map_key, value)
    None => ()
  }
}
