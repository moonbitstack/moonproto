///|
fn format_duration(seconds : Int64, nanos : Int32) -> String {
  let sign = if seconds < 0L || nanos < 0 { "-" } else { "" }
  let abs_seconds = if seconds < 0L { -seconds } else { seconds }
  let abs_nanos = if nanos < 0 { -nanos } else { nanos }
  if abs_nanos == 0 {
    sign + abs_seconds.to_string() + "s"
  } else {
    sign + abs_seconds.to_string() + "." + pad9(abs_nanos) + "s"
  }
}

///|
fn digit_value(text : StringView, at : Int32) -> Int32? {
  if at < 0 || at >= text.length() {
    return None
  }
  let c = text[at]
  if c < '0' || c > '9' {
    return None
  }
  Some(c.to_int() - 48)
}

///|
fn fixed_number(
  text : StringView,
  at : Int32,
  count : Int32,
) -> Int32 raise Refused {
  let mut value = 0
  for i in 0..<count {
    match digit_value(text, at + i) {
      Some(digit) => value = value * 10 + digit
      None => raise Syntax("bad numeric field")
    }
  }
  value
}

///|
/// Scan a run of decimal digits, returning its end offset.
fn digit_run_end(text : StringView, at : Int32) -> Int32 {
  let mut end = at
  let mut scanning = true
  while end < text.length() && scanning {
    match digit_value(text, end) {
      Some(_) => end = end + 1
      None => scanning = false
    }
  }
  end
}

///|
/// Fractional digits are nanoseconds; anything past the ninth is ignored.
fn fraction_nanos(
  text : StringView,
  at : Int32,
) -> (Int32, Int32) raise Refused {
  let end = digit_run_end(text, at)
  if end == at {
    raise Syntax("bad fraction")
  }
  let mut nanos = 0
  let mut digits = 0
  let mut i = at
  while i < end && digits < 9 {
    match digit_value(text, i) {
      Some(digit) => nanos = nanos * 10 + digit
      None => ()
    }
    digits = digits + 1
    i = i + 1
  }
  while digits < 9 {
    nanos = nanos * 10
    digits = digits + 1
  }
  (nanos, end)
}

///|
fn parse_timestamp(text : String) -> (Int64, Int32) raise Refused {
  // YYYY-MM-DDTHH:MM:SS[.digits](Z | +HH:MM | -HH:MM)
  if text.length() < 20 {
    raise Syntax("bad timestamp")
  }
  if text[4] != '-' ||
    text[7] != '-' ||
    text[10] != 'T' ||
    text[13] != ':' ||
    text[16] != ':' {
    raise Syntax("bad timestamp")
  }
  let year = fixed_number(text, 0, 4)
  let month = fixed_number(text, 5, 2)
  let day = fixed_number(text, 8, 2)
  let hour = fixed_number(text, 11, 2)
  let minute = fixed_number(text, 14, 2)
  let second = fixed_number(text, 17, 2)
  if year < 1 ||
    year > 9999 ||
    month < 1 ||
    month > 12 ||
    day < 1 ||
    day > 31 ||
    hour > 23 ||
    minute > 59 ||
    second > 59 {
    raise Syntax("bad timestamp")
  }
  let mut at = 19
  let mut nanos = 0
  if at < text.length() && text[at] == '.' {
    let (fraction, end) = fraction_nanos(text, at + 1)
    nanos = fraction
    at = end
  }
  let mut offset = 0
  if at < text.length() && text[at] == 'Z' {
    at = at + 1
  } else if at < text.length() && (text[at] == '+' || text[at] == '-') {
    let sign = if text[at] == '+' { 1 } else { 0 - 1 }
    at = at + 1
    if at + 5 != text.length() || text[at + 2] != ':' {
      raise Syntax("bad timestamp")
    }
    let offset_hour = fixed_number(text, at, 2)
    let offset_minute = fixed_number(text, at + 3, 2)
    if offset_hour > 23 || offset_minute > 59 {
      raise Syntax("bad timestamp")
    }
    offset = sign * (offset_hour * 3600 + offset_minute * 60)
    at = at + 5
  } else {
    raise Syntax("bad timestamp")
  }
  if at != text.length() {
    raise Syntax("bad timestamp")
  }
  let days = days_from_civil(year.to_int64(), month, day)
  let seconds = days * 86400L +
    (hour * 3600 + minute * 60 + second).to_int64() -
    offset.to_int64()
  if seconds < 0L - 62135596800L || seconds > 253402300799L {
    raise Syntax("bad timestamp")
  }
  (seconds, nanos)
}

///|
fn parse_duration(text : String) -> (Int64, Int32) raise Refused {
  // [-]seconds[.digits]s, with |seconds| <= 315576000000.
  if text.length() < 2 {
    raise Syntax("bad duration")
  }
  let negative = text[0] == '-'
  let mut at = if negative { 1 } else { 0 }
  let end = digit_run_end(text, at)
  if end == at {
    raise Syntax("bad duration")
  }
  let mut seconds = 0L
  for i in at..<end {
    match digit_value(text, i) {
      Some(digit) => seconds = seconds * 10L + digit.to_int64()
      None => ()
    }
  }
  if seconds > 315576000000L {
    raise Syntax("bad duration")
  }
  at = end
  let mut nanos = 0
  if at < text.length() && text[at] == '.' {
    let (fraction, after) = fraction_nanos(text, at + 1)
    nanos = fraction
    at = after
  }
  if at + 1 != text.length() || text[at] != 's' {
    raise Syntax("bad duration")
  }
  if negative {
    (0L - seconds, 0 - nanos)
  } else {
    (seconds, nanos)
  }
}

///|
fn days_from_civil(year : Int64, month : Int32, day : Int32) -> Int64 {
  let y = if month <= 2 { year - 1L } else { year }
  let era = if y >= 0L { y / 400L } else { (y - 399L) / 400L }
  let yoe = y - era * 400L
  let m = month.to_int64()
  let d = day.to_int64()
  let mp = if m > 2L { m - 3L } else { m + 9L }
  let doy = (153L * mp + 2L) / 5L + d - 1L
  let doe = yoe * 365L + yoe / 4L - yoe / 100L + doy
  era * 146097L + doe - 719468L
}
