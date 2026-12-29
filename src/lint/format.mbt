///|
/// Idempotent `.proto` source formatter preserving comments and blank-line
/// separation between declarations.
pub fn format_proto(source : StringView) -> String {
  let normalized = source.to_owned().replace(old="\r\n", new="\n")
  let lines = normalized.split("\n").collect()
  let out : Array[String] = []
  let mut indent = 0
  let mut prev_blank = true
  for raw in lines {
    let line = raw.trim().to_owned()
    if line.length() == 0 {
      if !prev_blank && out.length() > 0 {
        out.push("")
      }
      prev_blank = true
      continue
    }
    prev_blank = false
    let is_closing = line.has_prefix("}")
    let line_indent = if is_closing && indent > 0 { indent - 1 } else { indent }
    let pad = "  ".repeat(line_indent)
    out.push(pad + line)
    let (opens, closes) = count_braces(line)
    indent = indent + opens - closes
    if indent < 0 {
      indent = 0
    }
  }
  while out.length() > 0 && out[out.length() - 1] == "" {
    ignore(out.pop())
  }
  if out.length() == 0 {
    ""
  } else {
    out.join("\n") + "\n"
  }
}

///|
/// Count `{` and `}` outside string literals and line comments.
fn count_braces(line : String) -> (Int32, Int32) {
  let mut opens = 0
  let mut closes = 0
  let mut in_str = false
  let mut quote = '"'
  let len = line.length()
  let mut i = 0
  while i < len {
    let ch = line[i].unsafe_to_char()
    if in_str {
      if ch == '\\' && i + 1 < len {
        i += 2
        continue
      }
      if ch == quote {
        in_str = false
      }
      i += 1
      continue
    }
    if ch == '/' && i + 1 < len && line[i + 1].unsafe_to_char() == '/' {
      break
    }
    if ch == '"' || ch == '\'' {
      in_str = true
      quote = ch
    } else if ch == '{' {
      opens += 1
    } else if ch == '}' {
      closes += 1
    }
    i += 1
  }
  (opens, closes)
}
