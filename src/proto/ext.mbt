///|
/// field and only its descriptor's origin differs.
pub fn[M : @reflect.Message] has_extension(
  message : M,
  extension : &@reflect.ExtensionType,
) -> Bool {
  let field = extension.descriptor()
  message.has(field)
}

///|
/// The value of `extension`, or `None` when the message does not carry one.
pub fn[M : @reflect.Message] get_extension(
  message : M,
  extension : &@reflect.ExtensionType,
) -> @reflect.Value? {
  let field = extension.descriptor()
  if message.has(field) {
    Some(message.get(field))
  } else {
    None
  }
}

///|
/// Give `extension` a value. The value must be of the extension's kind; the
/// encoder writes it where the extension's number says.
pub fn[M : @reflect.Message] set_extension(
  message : M,
  extension : &@reflect.ExtensionType,
  value : @reflect.Value,
) -> Unit {
  message.set(extension.descriptor(), value)
}

///|
/// Drop the value of `extension`, leaving the message as if it was never set.
pub fn[M : @reflect.Message] clear_extension(
  message : M,
  extension : &@reflect.ExtensionType,
) -> Unit {
  message.clear(extension.descriptor())
}

///|
/// Visit every extension the message carries, in the order they were first set.
/// Returning `false` stops the walk.
pub fn[M : @reflect.Message] range_extensions(
  message : M,
  f : (&@reflect.ExtensionType, @reflect.Value) -> Bool,
) -> Unit {
  let desc = message.descriptor()
  let mut keep_going = true
  message.range_extensions(fn(field, value) {
    if !field.is_extension {
      return true
    }
    match @reflect.global_types.find_extension_by_name(field.full_name) {
      Some(extension) => if !f(extension, value) { keep_going = false }
      None => ()
    }
    keep_going
  })
  let _ = desc
}
