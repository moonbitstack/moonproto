// The JSON mapping: names, the 64-bit integers as strings, enums by name,
// bytes as base64, maps as objects, and the well-known forms that are not a
// plain object.

///|
/// How a message is written as JSON.
pub(all) struct MarshalOptions {
  /// Break the object over several lines. Off by default: one line is what a
  /// log or a wire capture wants.
  multiline : Bool
  /// The string one level of nesting is indented with, used only when
  /// `multiline` is set.
  indent : String
  /// Skip the check that every required field is set. Off by default.
  allow_partial : Bool
  /// Use the names the schema declares rather than the lowerCamelCase names the
  /// JSON mapping prefers.
  use_proto_names : Bool
  /// Write an enum as its number rather than as the name of the value.
  use_enum_numbers : Bool
  /// Write every field the descriptor declares, including the ones that are not
  /// set. A field with presence that is unset becomes `null`; a field without
  /// presence becomes its zero.
  emit_unpopulated : Bool
  /// Write the fields that are not set with their zero value, leaving out the
  /// `null` a field with presence would produce.
  emit_default_values : Bool
}

///|
pub let marshal_options : MarshalOptions = {
  multiline: false,
  indent: "",
  allow_partial: false,
  use_proto_names: false,
  use_enum_numbers: false,
  emit_unpopulated: false,
  emit_default_values: false,
}

///|
/// How a message is read from JSON.
pub(all) struct UnmarshalOptions {
  /// Accept a message whose required fields are missing. Off by default.
  allow_partial : Bool
  /// Ignore a member the schema does not declare instead of refusing it.
  discard_unknown : Bool
  /// How deep a nested object may go before the reader refuses.
  recursion_limit : Int32
}

///|
pub let unmarshal_options : UnmarshalOptions = {
  allow_partial: false,
  discard_unknown: false,
  recursion_limit: 10000,
}

///|
/// A JSON refusal.
pub(all) suberror Refused {
  Syntax(String)
  UnknownField(String)
  BadValue(String)
  BadBase64(String)
  Recursion(Int32)
  NoType(String)
  Required(String)
}

///|
pub impl Show for Refused with fn output(self, logger) {
  match self {
    Syntax(message) => logger.write_string("syntax: " + message)
    UnknownField(name) => logger.write_string("unknown field " + name)
    BadValue(name) => logger.write_string("bad value for " + name)
    BadBase64(name) => logger.write_string("bad base64 for " + name)
    Recursion(limit) =>
      logger.write_string("recursion limit " + limit.to_string())
    NoType(name) => logger.write_string("no type registered for " + name)
    Required(name) =>
      logger.write_string("required field " + name + " is unset")
  }
}

///|
pub extend Refused with Show::{to_string, output}

///|
/// The JSON text of `message`: a field without presence that holds its zero is
/// absent, a 64-bit integer is a string, an enum is its name, bytes are base64,
/// and the well-known types use the forms the mapping fixes for them.
pub fn[M : @reflect.Message] encode(
  message : M,
  marshal_options~ : MarshalOptions = marshal_options,
) -> String raise Refused {
  if !marshal_options.allow_partial {
    match @reflect.missing_required(message as &@reflect.Message) {
      Some(path) => raise Required(path)
      None => ()
    }
  }
  let value = message_to_json(message as &@reflect.Message, marshal_options, 0)
  if marshal_options.multiline || marshal_options.indent.length() > 0 {
    let width = if marshal_options.indent.length() > 0 {
      marshal_options.indent.length()
    } else {
      2
    }
    @moonjson.dumps(value, indent=width)
  } else {
    @moonjson.dumps(value)
  }
}

///|
/// The same document as a core `Json` value, so a message composes with JSON a
/// program already holds. A generated message's `ToJson` implementation is this
/// call.
pub fn[M : @reflect.Message] to_json(
  message : M,
  marshal_options~ : MarshalOptions = marshal_options,
) -> @cjson.Json raise Refused {
  message_to_json(message as &@reflect.Message, marshal_options, 0)
}

///|
/// The flavor this mapping reads with: RFC 8259 and nothing relaxed, plus one
/// rule of its own. A JSON object with two members of the same name has no
/// single meaning — a reader that keeps the last one silently discards the
/// first — so the mapping refuses the document instead of choosing.
let reading_flavor : @moonjson.Flavor = {
  ..@moonjson.strict,
  duplicates: @moonjson.Reject,
}

///|
/// Read JSON text into `message`, replacing its contents. Numbers keep their
/// written form, which is how an integer too large for a double survives the
/// trip. A member the schema does not declare is refused unless
/// `discard_unknown` is set.
pub fn[M : @reflect.Message] decode(
  text : StringView,
  message : M,
  unmarshal_options~ : UnmarshalOptions = unmarshal_options,
) -> Unit raise Refused {
  let value = @moonjson.loads(text, flavor=reading_flavor) catch {
    refused => raise Syntax(refused.message())
  }
  from_json(message, value, unmarshal_options~)
}

///|
/// Read a core `Json` value into `message`. A generated message's `FromJson`
/// implementation is this call.
pub fn[M : @reflect.Message] from_json(
  message : M,
  value : @cjson.Json,
  unmarshal_options~ : UnmarshalOptions = unmarshal_options,
) -> Unit raise Refused {
  proto_reset(message)
  message_from_json(message as &@reflect.Message, value, unmarshal_options, 0)
  if !unmarshal_options.allow_partial {
    match @reflect.missing_required(message as &@reflect.Message) {
      Some(path) => raise Required(path)
      None => ()
    }
  }
}

///|
fn[M : @reflect.Message] proto_reset(message : M) -> Unit {
  let desc = message.descriptor()
  for field in desc.fields {
    message.clear(field)
  }
}
