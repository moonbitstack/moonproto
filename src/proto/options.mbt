// Binary encode and decode, and the operations defined on a message rather than
// on a format.

///|
/// How a message is written as bytes.
pub(all) struct MarshalOptions {
  /// Skip the check that every required field is set. Off by default: a message
  /// that would not decode back is worth refusing at the point of writing.
  allow_partial : Bool
  /// Order map entries by key so one message always produces one byte string.
  /// Off by default, because ordering costs a copy of the entry list.
  deterministic : Bool
}

///|
pub let marshal_options : MarshalOptions = {
  allow_partial: false,
  deterministic: false,
}

///|
/// How a message is read from bytes.
pub(all) struct UnmarshalOptions {
  /// Keep what the destination already holds instead of clearing it first. A
  /// repeated field is appended to, and a nested message is merged into.
  merge : Bool
  /// Accept a message whose required fields are missing. Off by default.
  allow_partial : Bool
  /// Drop a field the schema does not declare instead of keeping its bytes for
  /// the next write. Off by default: unknown fields belong to whoever sent them.
  discard_unknown : Bool
  /// How deep a nested message may go before the reader refuses. Nesting is
  /// how a small input asks for unbounded memory, so the limit is a bound on
  /// what an untrusted message may cost.
  recursion_limit : Int32
}

///|
pub let unmarshal_options : UnmarshalOptions = {
  merge: false,
  allow_partial: false,
  discard_unknown: false,
  recursion_limit: 10000,
}

///|
/// A binary refusal. A refusal raised by a lower package travels as a payload
/// rather than as a string, so a caller can still see where the bytes stopped.
pub(all) suberror Refused {
  /// The bytes are not a valid encoding; the payload says where and why.
  Wire(@wire.Refused)
  /// A required field was unset; the payload is its dotted path.
  Required(String)
  /// A nested message's type is not registered under the name the field gives.
  NoType(String)
  /// Nesting passed the limit; the payload is the limit that was in force.
  Recursion(Int32)
  /// A tag carried a wire type the field's kind does not use; the payload is
  /// the field's qualified name.
  Mismatch(String)
}

///|
pub impl Show for Refused with fn output(self, logger) {
  match self {
    Wire(_) => logger.write_string("wire error")
    Required(name) => logger.write_string("required field missing: " + name)
    NoType(name) => logger.write_string("no type registered for " + name)
    Recursion(limit) =>
      logger.write_string("recursion limit " + limit.to_string())
    Mismatch(name) => logger.write_string("type mismatch on " + name)
  }
}

///|
pub extend Refused with Show::{to_string, output}

///|
/// The encoded bytes of `message`. Fields are written in field-number order, so
/// the output depends only on the values, and a field without presence that
/// holds its zero is left out.
pub fn[M : @reflect.Message] encode(
  message : M,
  marshal_options~ : MarshalOptions = marshal_options,
) -> Bytes raise Refused {
  if !marshal_options.allow_partial {
    check_initialized(message)
  }
  let buf = Buffer()
  encode_message(buf, message, marshal_options, 0)
  buf.to_bytes()
}

///|
/// Append the encoded bytes of `message` to `buf`, which is what a message
/// nested in another one is written through.
pub fn[M : @reflect.Message] encode_to(
  buf : Buffer,
  message : M,
  marshal_options~ : MarshalOptions = marshal_options,
) -> Unit raise Refused {
  if !marshal_options.allow_partial {
    check_initialized(message)
  }
  encode_message(buf, message, marshal_options, 0)
}

///|
/// The length `encode` would produce, without keeping the bytes. It is the same
/// walk, so it refuses nothing the encoder would not.
pub fn[M : @reflect.Message] size(message : M) -> Int32 {
  let buf = Buffer()
  encode_message(buf, message, marshal_options, 0) catch {
    _ => ()
  }
  buf.length()
}

///|
/// Read `bytes` into `message`. The destination is a struct with mutable fields,
/// so it is written in place and the caller's binding sees the result; it is
/// cleared first unless `merge` is set.
pub fn[M : @reflect.Message] decode(
  bytes : BytesView,
  message : M,
  unmarshal_options~ : UnmarshalOptions = unmarshal_options,
) -> Unit raise Refused {
  if !unmarshal_options.merge {
    reset(message)
  }
  decode_message(message, bytes, 0, bytes.length(), 0, unmarshal_options)
  if !unmarshal_options.allow_partial {
    check_initialized(message)
  }
}

///|
/// Clear every field and every unknown byte, leaving the message as `new`
/// built it.
pub fn[M : @reflect.Message] reset(message : M) -> Unit {
  let desc = message.descriptor()
  for field in desc.fields {
    message.clear(field)
  }
  message.set_unknown(@reflect.RawFields::from_bytes(b""))
}

///|
/// Merge `source` into `destination`: a repeated field is appended to, a map is
/// merged key by key, a nested message is merged recursively, and a scalar with
