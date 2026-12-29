///|
/// presence replaces what was there.
pub fn[M : @reflect.Message] merge(
  destination : M,
  source : &@reflect.Message,
) -> Unit {
  source.range(fn(field, value) {
    merge_field(destination, field, value)
    true
  })
  // An extension is not in `desc.fields`, so it needs its own pass.
  source.range_extensions(fn(field, value) {
    merge_field(destination, field, value)
    true
  })
  let unknown = source.get_unknown().bytes()
  if unknown.length() > 0 {
    let joined = Buffer()
    joined.write_bytesview(destination.get_unknown().bytes())
    joined.write_bytesview(unknown)
    destination.set_unknown(@reflect.RawFields::from_bytes(joined.to_bytes()))
  }
}

///|
/// A deep copy of `message`. `Fresh` is what names the concrete type, so the copy
/// has the same type as its source rather than the trait object behind it.
pub fn[M : @reflect.Message + @reflect.Fresh] clone(message : M) -> M {
  let copy = @reflect.Fresh::fresh(message)
  merge(copy, message as &@reflect.Message)
  copy
}

///|
fn merge_field(
  destination : &@reflect.Message,
  field : @reflect.FieldDescriptor,
  value : @reflect.Value,
) -> Unit {
  if field.is_map {
    let target = destination.mutable(field).map()
    value
    .map()
    .range(fn(key, item) {
      target.set(key, item)
      true
    })
  } else if field.is_list() {
    let target = destination.mutable(field).list()
    let items = value.list()
    for i in 0..<items.length() {
      target.append(items.get(i))
    }
  } else if field.kind.is_message() {
    let target = destination.mutable(field).message()
    merge(target, value.message())
  } else {
    destination.set(field, value)
  }
}

///|
/// Whether two messages have the same fields and values. Presence is part of the
/// answer: a field set to its zero counts as absent when it has no presence, and
/// as a value when it has.
pub fn[M : @reflect.Message] equal(left : M, right : M) -> Bool {
  equal_messages(left as &@reflect.Message, right as &@reflect.Message)
}

///|
fn equal_messages(left : &@reflect.Message, right : &@reflect.Message) -> Bool {
  let desc = left.descriptor()
  for field in desc.fields {
    if !equal_field(left, right, field) {
      return false
    }
  }
  let left_ext = extension_fields(left)
  let right_ext = extension_fields(right)
  if left_ext.length() != right_ext.length() {
    return false
  }
  for field in left_ext {
    if !equal_field(left, right, field) {
      return false
    }
  }
  left.get_unknown().bytes() == right.get_unknown().bytes()
}

///|
fn extension_fields(
  message : &@reflect.Message,
) -> Array[@reflect.FieldDescriptor] {
  let out : Array[@reflect.FieldDescriptor] = []
  message.range_extensions(fn(field, _value) {
    out.push(field)
    true
  })
  out
}

///|
fn equal_field(
  left : &@reflect.Message,
  right : &@reflect.Message,
  field : @reflect.FieldDescriptor,
) -> Bool {
  let has_left = left.has(field)
  let has_right = right.has(field)
  if has_left != has_right {
    return false
  }
  if !has_left {
    return true
  }
  let a = left.get(field)
  let b = right.get(field)
  if field.is_map {
    let ma = a.map()
    let mb = b.map()
    if ma.length() != mb.length() {
      return false
    }
    let mut same = true
    ma.range(fn(key, value) {
      if !mb.has(key) {
        same = false
        false
      } else {
        let other = mb.get(key)
        if !equal_field_value(field, value, other) {
          same = false
          false
        } else {
          true
        }
      }
    })
    if !same {
      return false
    }
  } else if field.is_list() {
    let la = a.list()
    let lb = b.list()
    if la.length() != lb.length() {
      return false
    }
    for i in 0..<la.length() {
      if !equal_field_value(field, la.get(i), lb.get(i)) {
        return false
      }
    }
  } else if !equal_field_value(field, a, b) {
    return false
  }
  true
}

///|
fn equal_field_value(
  field : @reflect.FieldDescriptor,
  a : @reflect.Value,
  b : @reflect.Value,
) -> Bool {
  if field.kind.is_message() {
    equal_messages(a.message(), b.message())
  } else {
    a.equal(b)
  }
}

///|
/// Refuse a message with a required field unset. The refusal names the field by
/// its dotted path, so a nested omission says where it is.
pub fn[M : @reflect.Message] check_initialized(
  message : M,
) -> Unit raise Refused {
  match @reflect.missing_required(message as &@reflect.Message) {
    Some(path) => raise Required(path)
    None => ()
  }
}

// -- encoding ---------------------------------------------------------------
