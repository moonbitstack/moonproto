// A message backed by an association array keyed by field number.

///|
/// A message whose fields are known only at run time: it keeps the field number
/// and the value of everything that was set, and answers every `Message` method
/// against the descriptor it was built from.
///
/// It is the library's one implementation that is not generated, which makes it
/// what a program uses when the schema arrives as bytes, and what the group,
/// unknown-field and extension tests build their cases with.
pub struct Message {
  desc : @reflect.MessageDescriptor
  msg_type : &@reflect.MessageType
  fields : Array[(Int32, @reflect.Value)]
  mut unknown : Bytes
  /// Extension descriptors that have been written, in write order. An
  /// extension is not part of `desc.fields`, so the descriptor has to ride
  /// along with the value.
  ext_fields : Array[@reflect.FieldDescriptor]
}

///|
/// An empty message of the type `desc` describes.
pub fn Message::new(desc : @reflect.MessageDescriptor) -> Message {
  let mt = MessageType::new(desc)
  {
    desc,
    msg_type: mt as &@reflect.MessageType,
    fields: [],
    unknown: b"",
    ext_fields: [],
  }
}

///|
pub fn Message::new_with_type(
  desc : @reflect.MessageDescriptor,
  msg_type : &@reflect.MessageType,
) -> Message {
  { desc, msg_type, fields: [], unknown: b"", ext_fields: [], }
}

///|
fn Message::index_of(self : Message, number : Int32) -> Int32 {
  let mut found = -1
  let mut i = 0
  while i < self.fields.length() {
    if self.fields[i].0 == number {
      found = i
      break
    }
    i = i + 1
  }
  found
}

///|
fn Message::remove_field(self : Message, number : Int32) -> Unit {
  let index = self.index_of(number)
  if index >= 0 {
    let _ = self.fields.remove(index)
  }
}

///|
fn Message::put_field(
  self : Message,
  number : Int32,
  value : @reflect.Value,
) -> Unit {
  let index = self.index_of(number)
  if index >= 0 {
    self.fields[index] = (number, value)
  } else {
    self.fields.push((number, value))
  }
}

///|
pub impl @reflect.Message for Message with fn descriptor(self) -> @reflect.MessageDescriptor {
  self.desc
}

///|
pub impl @reflect.Message for Message with fn message_type(self) -> &@reflect.MessageType {
  self.msg_type
}

///|
pub impl @reflect.Message for Message with fn is_valid(_self) -> Bool {
  true
}

///|
pub impl @reflect.Message for Message with fn range(
  self,
  f : (@reflect.FieldDescriptor, @reflect.Value) -> Bool,
) -> Unit {
  let mut i = 0
  while i < self.fields.length() {
    let (number, value) = self.fields[i]
    match self.desc.field_by_number(number) {
      // `range` visits the fields `has` reports, so a stored zero of a field
      // without presence is not visited.
      Some(field) =>
        if @reflect.is_populated(self as &@reflect.Message, field) {
          if !f(field, value) {
            break
          }
        }
      None => ()
    }
    i = i + 1
  }
}

///|
pub impl @reflect.Message for Message with fn range_extensions(
  self,
  f : (@reflect.FieldDescriptor, @reflect.Value) -> Bool,
) -> Unit {
  let mut i = 0
  while i < self.ext_fields.length() {
    let field = self.ext_fields[i]
    let index = self.index_of(field.number)
    if index >= 0 {
      if !f(field, self.fields[index].1) {
        break
      }
    }
    i = i + 1
  }
}

///|
pub impl @reflect.Message for Message with fn has(
  self,
  field : @reflect.FieldDescriptor,
) -> Bool {
  let index = self.index_of(field.number)
  if index < 0 {
    return false
  }
  let value = self.fields[index].1
  if field.is_map {
    value.map().length() > 0
  } else if field.is_list() {
    value.list().length() > 0
  } else if field.kind.is_message() || field.has_presence || field.is_extension {
    true
  } else {
    // A field without presence is stored like any other, but a zero is
    // indistinguishable from an absent one, so a zero is not a value.
    !value.is_zero()
  }
}

///|
pub impl @reflect.Message for Message with fn clear(
  self,
  field : @reflect.FieldDescriptor,
) -> Unit {
  self.remove_field(field.number)
}

///|
pub impl @reflect.Message for Message with fn get(
  self,
  field : @reflect.FieldDescriptor,
) -> @reflect.Value {
  let index = self.index_of(field.number)
  if index >= 0 {
    self.fields[index].1
  } else {
    @reflect.default_for(field)
  }
}

///|
/// Remember the descriptor of an extension field that now holds a value, once.
fn Message::mark_extension(
  self : Message,
  field : @reflect.FieldDescriptor,
) -> Unit {
  for item in self.ext_fields {
    if item.number == field.number {
      return
    }
  }
  self.ext_fields.push(field)
}

///|
pub impl @reflect.Message for Message with fn set(
  self,
  field : @reflect.FieldDescriptor,
  value : @reflect.Value,
) -> Unit {
  if field.is_extension {
    self.mark_extension(field)
  } else {
    match field.oneof_index {
      Some(index) =>
        if index >= 0 && index < self.desc.oneofs.length() {
          for number in self.desc.oneofs[index].field_numbers {
            self.remove_field(number)
          }
        }
      None => ()
    }
  }
  self.put_field(field.number, value)
}

///|
pub impl @reflect.Message for Message with fn mutable(
  self,
  field : @reflect.FieldDescriptor,
) -> @reflect.Value {
  let index = self.index_of(field.number)
  if index >= 0 {
    return self.fields[index].1
  }
  // `mutable` is how a nested message is decoded. It has the same oneof
  // semantics as `set`: the last member on the wire wins, so earlier members
  // must go, otherwise both look present to the encoders.
  match field.oneof_index {
    Some(index) =>
      if index >= 0 && index < self.desc.oneofs.length() {
        for number in self.desc.oneofs[index].field_numbers {
          self.remove_field(number)
        }
      }
    None => ()
  }
  let value = @reflect.new_field_value(field)
  if field.is_extension {
    // `range_extensions` walks this list, so an extension reached through
    // `mutable` has to be recorded here or the value is invisible to every
    // encoder.
    self.mark_extension(field)
  }
  self.put_field(field.number, value)
  value
}

///|
pub impl @reflect.Message for Message with fn new_field(
  _self,
  field : @reflect.FieldDescriptor,
) -> @reflect.Value {
  @reflect.new_field_value(field)
}

///|
pub impl @reflect.Message for Message with fn which_oneof(
  self,
  oneof : @reflect.OneofDescriptor,
) -> Int32? {
  for number in oneof.field_numbers {
    if self.index_of(number) >= 0 {
      return Some(number)
    }
  }
  None
}

///|
pub impl @reflect.Message for Message with fn get_unknown(self) -> @reflect.RawFields {
  @reflect.RawFields::from_bytes(self.unknown)
}

///|
pub impl @reflect.Message for Message with fn set_unknown(
  self,
  raw : @reflect.RawFields,
) -> Unit {
  self.unknown = raw.bytes()
}

///|
pub impl @reflect.Fresh for Message with fn fresh(self) -> Message {
  Message::new_with_type(self.desc, self.msg_type)
}

///|
pub extend Message with @reflect.Message::{
  descriptor,
  message_type,
  is_valid,
  range,
  range_extensions,
  has,
  clear,
  get,
  set,
  mutable,
  new_field,
  which_oneof,
  get_unknown,
  set_unknown,
}

///|
pub extend Message with @reflect.Fresh::{fresh}

///|
/// The type of a dynamic message: the descriptor and a constructor, so a value
