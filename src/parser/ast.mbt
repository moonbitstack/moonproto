///|
/// 1-based source location span within a `.proto` file.
#derive(Eq, @debug.Debug)
pub(all) struct SourceSpan {
  start_line : Int32
  start_col : Int32
  end_line : Int32
  end_col : Int32
}

///|
/// A captured leading or trailing comment attached to a `.proto` source line.
#derive(Eq, @debug.Debug)
pub(all) struct Comment {
  span : SourceSpan
  text : String
  trailing : Bool
}

///|
/// Scan a `.proto` source text and return every line (`//...`) and block
/// (`/*...*/`) comment with its exact 1-based line/column span.
pub fn scan_comments(source : StringView) -> Array[Comment] {
  let out : Array[Comment] = []
  let len = source.length()
  let mut i = 0
  let mut line = 1
  let mut col = 1
  let mut seen_code_on_line = false
  let mut in_str = false
  let mut str_quote = '"'
  while i < len {
    let ch = source[i].unsafe_to_char()
    if in_str {
      if ch == '\\' && i + 1 < len {
        i += 2
        col += 2
        continue
      }
      if ch == str_quote {
        in_str = false
      }
      if ch == '\n' {
        line += 1
        col = 1
        seen_code_on_line = false
      } else {
        col += 1
      }
      i += 1
      continue
    }
    if ch == '"' || ch == '\'' {
      in_str = true
      str_quote = ch
      seen_code_on_line = true
      i += 1
      col += 1
      continue
    }
    if ch == '/' && i + 1 < len && source[i + 1].unsafe_to_char() == '/' {
      let sl = line
      let sc = col
      let start = i
      while i < len && source[i].unsafe_to_char() != '\n' {
        i += 1
        col += 1
      }
      out.push({
        span: { start_line: sl, start_col: sc, end_line: sl, end_col: col, },
        text: source[start:i].to_owned(),
        trailing: seen_code_on_line,
      })
      continue
    }
    if ch == '/' && i + 1 < len && source[i + 1].unsafe_to_char() == '*' {
      let sl = line
      let sc = col
      let start = i
      i += 2
      col += 2
      while i + 1 < len &&
            !(source[i].unsafe_to_char() == '*' &&
            source[i + 1].unsafe_to_char() == '/') {
        if source[i].unsafe_to_char() == '\n' {
          line += 1
          col = 1
        } else {
          col += 1
        }
        i += 1
      }
      if i + 1 < len {
        i += 2
        col += 2
      }
      out.push({
        span: { start_line: sl, start_col: sc, end_line: line, end_col: col, },
        text: source[start:i].to_owned(),
        trailing: seen_code_on_line,
      })
      continue
    }
    if ch == '\n' {
      line += 1
      col = 1
      seen_code_on_line = false
    } else {
      if ch != ' ' && ch != '\t' && ch != '\r' {
        seen_code_on_line = true
      }
      col += 1
    }
    i += 1
  }
  out
}
