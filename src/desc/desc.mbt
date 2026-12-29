///|
/// One field as a schema writes it, before presence, packing and the rest are
/// resolved into a `reflect.FieldDescriptor`. The shapes here follow
/// `descriptor.proto`, because that is also what a plugin request carries.
pub(all) struct FieldDescriptorProto {
  name : String
  number : Int32
  /// 1 optional, 2 required, 3 repeated.
  label : Int32
  /// 1..18, the `descriptor.proto` type numbers.
  type_code : Int32
  /// The referenced message or enum, dotted and possibly leading-dot.
  type_name : String?
  json_name : String?
  default_value : String?
  oneof_index : Int32?
  proto3_optional : Bool
  /// `[packed = false]` on a repeated numeric field.
  packed_off : Bool
  /// The message an `extend` block extends; present only on an extension.
  extendee : String?
  /// `features.*` written on the field, already merged with its parents.
  features : Features
  /// Options written on the field that are not features, as (name, value).
  options : Array[(String, String)]
}

///|
pub(all) struct OneofDescriptorProto {
  name : String
}

///|
pub(all) struct EnumValueDescriptorProto {
  name : String
  number : Int32
}

///|
pub(all) struct EnumDescriptorProto {
  name : String
  value : Array[EnumValueDescriptorProto]
  features : Features
  options : Array[(String, String)]
}

///|
/// One message as a schema writes it: its fields, nested declarations, oneofs,
/// reserved numbers and the ranges an extension may occupy.
pub(all) struct DescriptorProto {
  name : String
  field : Array[FieldDescriptorProto]
  nested_type : Array[DescriptorProto]
  enum_type : Array[EnumDescriptorProto]
  extension : Array[FieldDescriptorProto]
  oneof_decl : Array[OneofDescriptorProto]
  reserved_range : Array[(Int32, Int32)]
  reserved_name : Array[String]
  extension_range : Array[(Int32, Int32)]
  /// `options.map_entry`: this nested message is a map field's entry.
  map_entry : Bool
  features : Features
  options : Array[(String, String)]
}

///|
pub(all) struct MethodDescriptorProto {
  name : String
  input_type : String
  output_type : String
  client_streaming : Bool
  server_streaming : Bool
}

///|
pub(all) struct ServiceDescriptorProto {
  name : String
  methods : Array[MethodDescriptorProto]
}

///|
/// One file as a schema writes it: the declarations it holds, what it imports,
/// its syntax or edition, and the options written on it.
pub(all) struct FileDescriptorProto {
  name : String
  package_name : String
  /// "proto2", "proto3" or "editions".
  syntax : String
  message_type : Array[DescriptorProto]
  enum_type : Array[EnumDescriptorProto]
  service : Array[ServiceDescriptorProto]
  extension : Array[FieldDescriptorProto]
  dependency : Array[String]
  public_dependency : Array[Int32]
  /// `edition = "2023"` when the file declares one.
  edition : String?
  features : Features
  options : Array[(String, String)]
}

///|
/// A build refusal.
pub(all) suberror Refused {
  Name(String)
  Number(Int32)
  Type(String)
  Syntax(String)
}

///|
pub impl Show for Refused with fn output(self, logger) {
  match self {
    Name(name) => logger.write_string("bad name " + name)
    Number(number) => logger.write_string("bad number " + number.to_string())
    Type(name) => logger.write_string("unresolved type " + name)
    Syntax(text) => logger.write_string("bad syntax " + text)
  }
}

///|
pub extend Refused with Show::{to_string, output}

///|
/// Build a runtime file descriptor from the proto form. Type references are
/// resolved against the file's own declarations, an edition's features are
/// resolved from the innermost scope outward, and a name that does not resolve is
