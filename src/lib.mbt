///|
pub using @wire {
  type FieldNumber,
  type WireType,
  type ViewReader,
  type SourceReader,
  type Reader,
  type Writer,
}

///|
pub using @reflect {
  trait Message,
  trait MessageType,
  trait Enum,
  trait EnumType,
  trait ExtensionType,
  trait ListField,
  trait MapField,
  trait Fresh,
  type RawFields,
  type Files,
  type Types,
  type FileDescriptor,
  type MessageDescriptor,
  type FieldDescriptor,
  type EnumDescriptor,
  type Syntax,
}

///|
pub using @proto {
  encode,
  encode_to,
  decode,
  size,
  merge,
  equal,
  clone,
  reset,
  check_initialized,
  type MarshalOptions,
  type UnmarshalOptions,
}

///|
pub using @delim {type BytesReader, type BytesWriter}

///|
pub using @desc {build_file, file_source}

///|
pub using @known {register_all}

///|
pub using @lint {format_proto, lint_files, check_breaking, type Violation}

///|
pub type DynamicMessage = @dynamic.Message

///|
pub type JsonMarshalOptions = @json.MarshalOptions

///|
pub type JsonUnmarshalOptions = @json.UnmarshalOptions

///|
pub type TextMarshalOptions = @text.MarshalOptions

///|
pub type TextUnmarshalOptions = @text.UnmarshalOptions
