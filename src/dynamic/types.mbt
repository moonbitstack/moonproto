///|
/// reached through reflection can build a nested message of the same type.
pub struct MessageType {
  desc : @reflect.MessageDescriptor
}

///|
pub fn MessageType::new(desc : @reflect.MessageDescriptor) -> MessageType {
  { desc, }
}

///|
pub impl @reflect.MessageType for MessageType with fn new_message(self) -> &@reflect.Message {
  Message::new_with_type(self.desc, self as &@reflect.MessageType)
  as &@reflect.Message
}

///|
pub impl @reflect.MessageType for MessageType with fn zero(self) -> &@reflect.Message {
  Message::new_with_type(self.desc, self as &@reflect.MessageType)
  as &@reflect.Message
}

///|
pub impl @reflect.MessageType for MessageType with fn descriptor(self) -> @reflect.MessageDescriptor {
  self.desc
}

///|
pub fn new_message_type(
  desc : @reflect.MessageDescriptor,
) -> &@reflect.MessageType {
  MessageType::new(desc) as &@reflect.MessageType
}

///|
pub extend MessageType with @reflect.MessageType::{
  new_message,
  zero,
  descriptor,
}

///|
/// An enum value carrying its descriptor and number. A schema read at run time
/// has no MoonBit enum to point at, so the number is the value.
pub struct EnumValue {
  desc : @reflect.EnumDescriptor
  enum_type : &@reflect.EnumType
  number_value : Int32
}

///|
pub impl @reflect.Enum for EnumValue with fn descriptor(self) -> @reflect.EnumDescriptor {
  self.desc
}

///|
pub impl @reflect.Enum for EnumValue with fn enum_type(self) -> &@reflect.EnumType {
  self.enum_type
}

///|
pub impl @reflect.Enum for EnumValue with fn number(self) -> Int32 {
  self.number_value
}

///|
pub extend EnumValue with @reflect.Enum::{descriptor, enum_type, number}

///|
/// An enum's type at run time: the descriptor, and a constructor from a number.
pub struct EnumType {
  desc : @reflect.EnumDescriptor
}

///|
pub fn EnumType::new(desc : @reflect.EnumDescriptor) -> EnumType {
  { desc, }
}

///|
pub impl @reflect.EnumType for EnumType with fn new_enum(self, number : Int32) -> &@reflect.Enum {
  {
    desc: self.desc,
    enum_type: self as &@reflect.EnumType,
    number_value: number,
  }
  as &@reflect.Enum
}

///|
pub impl @reflect.EnumType for EnumType with fn descriptor(self) -> @reflect.EnumDescriptor {
  self.desc
}

///|
pub extend EnumType with @reflect.EnumType::{new_enum, descriptor}

///|
pub fn new_enum_type(desc : @reflect.EnumDescriptor) -> &@reflect.EnumType {
  EnumType::new(desc) as &@reflect.EnumType
}

///|
/// An extension type backed by its descriptor: it can make a value of the
/// extension's kind, and it accepts any value because the descriptor already
/// says which kind is legal.
pub struct ExtensionType {
  desc : @reflect.FieldDescriptor
}

///|
pub extend ExtensionType with @reflect.ExtensionType::{
  new_value,
  zero,
  descriptor,
  is_valid_value,
}

///|
pub impl @reflect.ExtensionType for ExtensionType with fn new_value(self) -> @reflect.Value {
  @reflect.new_field_value(self.desc)
}

///|
pub impl @reflect.ExtensionType for ExtensionType with fn zero(self) -> @reflect.Value {
  @reflect.zero_value(self.desc.kind)
}

///|
pub impl @reflect.ExtensionType for ExtensionType with fn descriptor(self) -> @reflect.FieldDescriptor {
  self.desc
}

///|
pub impl @reflect.ExtensionType for ExtensionType with fn is_valid_value(
  _self,
  value : @reflect.Value,
) -> Bool {
  value.is_valid()
}

///|
pub fn new_extension_type(
  desc : @reflect.FieldDescriptor,
) -> &@reflect.ExtensionType {
  let value : ExtensionType = { desc, }
  value as &@reflect.ExtensionType
}
