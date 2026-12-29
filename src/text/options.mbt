// The text format encoder and decoder.

///|
/// How a message is written in the text format.
pub(all) struct MarshalOptions {
  /// Put one field per line. On by default: the text format is read by people,
  /// and a single line of nested braces is not.
  multiline : Bool
  /// The string one level of nesting is indented with.
  indent : String
  /// Escape every non-ASCII character rather than writing it as itself, for a
  /// reader downstream that only takes ASCII. Off by default.
  emit_ascii : Bool
  /// Skip the check that every required field is set. Off by default.
  allow_partial : Bool
}

///|
pub let marshal_options : MarshalOptions = {
  multiline: true,
  indent: "  ",
  emit_ascii: false,
  allow_partial: false,
}

///|
/// How a message is read from the text format.
pub(all) struct UnmarshalOptions {
  /// Accept a message whose required fields are missing. Off by default.
  allow_partial : Bool
  /// Ignore a field the schema does not declare, including a name it reserves,
  /// instead of refusing it.
  discard_unknown : Bool
  /// How deep a nested message may go before the reader refuses.
  recursion_limit : Int32
}

///|
pub let unmarshal_options : UnmarshalOptions = {
  allow_partial: false,
  discard_unknown: false,
  recursion_limit: 10000,
}

///|
/// A text-format refusal. The offset is the position in the input reached when
/// the text stopped making sense.
pub(all) suberror Refused {
  /// The text is not a valid sequence of fields; the payload is the reason and
  /// the offset.
  Syntax(String, Int32)
  UnknownField(String)
  BadValue(String)
  NoType(String)
  Required(String)
  Recursion(Int32)
}

///|
pub impl Show for Refused with fn output(self, logger) {
  match self {
    Syntax(message, at) =>
      logger.write_string("syntax at " + at.to_string() + ": " + message)
    UnknownField(name) => logger.write_string("unknown field " + name)
    BadValue(name) => logger.write_string("bad value for " + name)
    NoType(name) => logger.write_string("no message type " + name)
    Required(name) =>
      logger.write_string("required field " + name + " is unset")
    Recursion(limit) =>
      logger.write_string("recursion limit " + limit.to_string())
  }
}

///|
pub extend Refused with Show::{to_string, output}

///|
fn char_at(text : String, index : Int32) -> Char {
  text[index].to_int().to_char().unwrap_or('?')
}

///|
/// The text of `message`.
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
  let buf = Buffer()
  encode_message(buf, message as &@reflect.Message, marshal_options, 0)
  @utf8.decode(buf.to_bytes()) catch {
    _ => raise Syntax("utf8", 0)
  }
}

///|
/// Read text into `message`, replacing its contents.
pub fn[M : @reflect.Message] decode(
  text : StringView,
  message : M,
  unmarshal_options~ : UnmarshalOptions = unmarshal_options,
) -> Unit raise Refused {
  let desc = message.descriptor()
  for field in desc.fields {
    message.clear(field)
  }
  let parser = Parser::new(text.to_owned())
  message_from_text(message as &@reflect.Message, parser, unmarshal_options, 0)
  parser.finish()
  if !unmarshal_options.allow_partial {
    match @reflect.missing_required(message as &@reflect.Message) {
      Some(path) => raise Required(path)
      None => ()
    }
  }
}

// -- encoding ---------------------------------------------------------------
