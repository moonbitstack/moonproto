///|
/// A single lint or breaking-change diagnostic.
#derive(Eq, @debug.Debug)
pub(all) struct Violation {
  rule : String
  file : String
  symbol : String
  message : String
}

///|
pub impl Show for Violation with fn output(self, logger) {
  logger.write_string(
    self.file + ": [" + self.rule + "] " + self.symbol + ": " + self.message,
  )
}

///|
pub extend Violation with Show::{to_string, output}

///|
/// Check whether `name` is valid `snake_case` (lowercase ASCII, digits, `_`).
fn is_snake_case(name : String) -> Bool {
  if name.length() == 0 {
    return false
  }
  for i = 0; i < name.length(); i = i + 1 {
    let ch = name[i].unsafe_to_char()
    let ok = (ch >= 'a' && ch <= 'z') || (ch >= '0' && ch <= '9') || ch == '_'
    if !ok {
      return false
    }
  }
  true
}

///|
/// Check whether `name` starts with an uppercase ASCII letter.
fn is_pascal_case(name : String) -> Bool {
  if name.length() == 0 {
    return false
  }
  let first = name[0].unsafe_to_char()
  first >= 'A' && first <= 'Z'
}

///|
/// Check whether `name` is valid `UPPER_SNAKE_CASE`.
fn is_upper_snake(name : String) -> Bool {
  if name.length() == 0 {
    return false
  }
  for i = 0; i < name.length(); i = i + 1 {
    let ch = name[i].unsafe_to_char()
    let ok = (ch >= 'A' && ch <= 'Z') || (ch >= '0' && ch <= '9') || ch == '_'
    if !ok {
      return false
    }
  }
  true
}

///|
/// Lint a set of compiled `FileDescriptor`s against standard protobuf style
/// conventions (`PACKAGE_LOWER_SNAKE`, `FIELD_LOWER_SNAKE_CASE`,
/// `MESSAGE_PASCAL_CASE`, `ENUM_ZERO_VALUE`, `ENUM_VALUE_UPPER_SNAKE_CASE`,
/// `SERVICE_PASCAL_CASE`).
pub fn lint_files(files : Array[@reflect.FileDescriptor]) -> Array[Violation] {
  let out : Array[Violation] = []
  for file in files {
    if file.package_name.length() > 0 {
      for part in file.package_name.split(".") {
        let seg = part.to_owned()
        if !is_snake_case(seg) {
          out.push({
            rule: "PACKAGE_LOWER_SNAKE",
            file: file.path,
            symbol: file.package_name,
            message: "package segment should be lower_snake_case",
          })
        }
      }
    }
    for e in file.enums {
      lint_enum(file.path, e, out)
    }
    for m in file.messages {
      lint_message(file.path, m, out)
    }
    for s in file.services {
      if !is_pascal_case(s.name) {
        out.push({
          rule: "SERVICE_PASCAL_CASE",
          file: file.path,
          symbol: s.full_name,
          message: "service name should be PascalCase",
        })
      }
    }
  }
  out
}

///|
fn lint_enum(
  path : String,
  e : @reflect.EnumDescriptor,
  out : Array[Violation],
) -> Unit {
  if !is_pascal_case(e.name) {
    out.push({
      rule: "ENUM_PASCAL_CASE",
      file: path,
      symbol: e.full_name,
      message: "enum name should be PascalCase",
    })
  }
  let mut has_zero = false
  for v in e.values {
    if v.number == 0 {
      has_zero = true
    }
    if !is_upper_snake(v.name) {
      out.push({
        rule: "ENUM_VALUE_UPPER_SNAKE_CASE",
        file: path,
        symbol: e.full_name + "." + v.name,
        message: "enum value should be UPPER_SNAKE_CASE",
      })
    }
  }
  if !has_zero {
    out.push({
      rule: "ENUM_ZERO_VALUE",
      file: path,
      symbol: e.full_name,
      message: "enum must define a value with number 0",
    })
  }
}

///|
fn lint_message(
  path : String,
  m : @reflect.MessageDescriptor,
  out : Array[Violation],
) -> Unit {
  if !is_pascal_case(m.name) {
    out.push({
      rule: "MESSAGE_PASCAL_CASE",
      file: path,
      symbol: m.full_name,
      message: "message name should be PascalCase",
    })
  }
  for f in m.fields {
    if !is_snake_case(f.name) {
      out.push({
        rule: "FIELD_LOWER_SNAKE_CASE",
        file: path,
        symbol: m.full_name + "." + f.name,
        message: "field name should be lower_snake_case",
      })
    }
  }
  for ne in m.nested_enums {
    lint_enum(path, ne, out)
  }
  for nm in m.nested_messages {
    lint_message(path, nm, out)
  }
}
