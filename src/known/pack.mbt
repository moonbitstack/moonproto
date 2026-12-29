///|
/// Errors returned by WKT pack/unpack and `FieldMask` helpers.
pub(all) suberror PackError {
  TypeMismatch(expected~ : String, got~ : String)
  Proto(@proto.Refused)
  InvalidTime(String)
}

///|
pub impl Show for PackError with fn output(self, logger) {
  match self {
    TypeMismatch(expected~, got~) =>
      logger.write_string(
        "Any type mismatch: expected " + expected + ", got " + got,
      )
    Proto(err) => logger.write_string(err.to_string())
    InvalidTime(msg) => logger.write_string("invalid time: " + msg)
  }
}

///|
pub extend PackError with Show::{to_string, output}

///|
/// Extract the fully-qualified message name after the last `/` in a type URL.
pub fn type_url_name(type_url : String) -> String {
  let mut slash = -1
  for i = 0; i < type_url.length(); i = i + 1 {
    if type_url[i].unsafe_to_char() == '/' {
      slash = i
    }
  }
  if slash < 0 {
    type_url
  } else {
    type_url[slash + 1:].to_owned()
  }
}

///|
/// Pack any `@reflect.Message` into a `google.protobuf.Any`.
pub fn[M : @reflect.Message] any_pack(
  message : M,
  url_prefix~ : String = "type.googleapis.com/",
) -> @gp.Any raise PackError {
  let prefix = if url_prefix.has_suffix("/") {
    url_prefix
  } else {
    url_prefix + "/"
  }
  let full_name = message.descriptor().full_name
  let encoded = @proto.encode(message) catch { e => raise PackError::Proto(e) }
  let any = @gp.Any::new()
  any.set_type_url(prefix + full_name)
  any.set_value(encoded)
  any
}

///|
/// Return whether `any` encodes a message whose full name matches `target`.
pub fn[M : @reflect.Message] any_matches(any : @gp.Any, target : M) -> Bool {
  type_url_name(any.type_url) == target.descriptor().full_name
}

///|
/// Unpack a `google.protobuf.Any` into `target` if its type URL matches.
pub fn[M : @reflect.Message] any_unpack_into(
  any : @gp.Any,
  target : M,
) -> Unit raise PackError {
  let expected = target.descriptor().full_name
  let got = type_url_name(any.type_url)
  if got != expected {
    raise PackError::TypeMismatch(expected~, got~)
  }
  @proto.decode(any.value[:], target) catch {
    e => raise PackError::Proto(e)
  }
}

///|
/// Return whether `candidate` equals `prefix` or is nested beneath `prefix.`.
fn path_covered(prefix : String, candidate : String) -> Bool {
  candidate == prefix || candidate.has_prefix(prefix + ".")
}

///|
/// Normalize a list of field mask paths: trim empties, sort lexicographically,
/// deduplicate, and drop paths already covered by a parent prefix.
/// Idempotent: `normalize_paths(normalize_paths(p)) == normalize_paths(p)`.
pub fn normalize_paths(paths : Array[String]) -> Array[String] {
  let clean : Array[String] = []
  for p in paths {
    let trimmed = p.trim().to_owned()
    if trimmed.length() > 0 {
      clean.push(trimmed)
    }
  }
  clean.sort_by(fn(a, b) { a.lexical_compare(b) })
  let out : Array[String] = []
  for p in clean {
    let mut covered = false
    for existing in out {
      if path_covered(existing, p) {
        covered = true
        break
      }
    }
    if !covered {
      out.push(p)
    }
  }
  out
}

///|
/// Build a normalized `google.protobuf.FieldMask`.
pub fn mask_normalize(mask : @gp.FieldMask) -> @gp.FieldMask {
  let out = @gp.FieldMask::new()
  for p in normalize_paths(mask.paths) {
    out.paths.push(p)
  }
  out
}

///|
/// Set union of two `FieldMask`s, returned normalized.
pub fn mask_union(a : @gp.FieldMask, b : @gp.FieldMask) -> @gp.FieldMask {
  let combined : Array[String] = []
  for p in a.paths {
    combined.push(p)
  }
  for p in b.paths {
    combined.push(p)
  }
  let out = @gp.FieldMask::new()
  for p in normalize_paths(combined) {
    out.paths.push(p)
  }
  out
}

///|
/// Set intersection of two `FieldMask`s, returned normalized.
pub fn mask_intersect(a : @gp.FieldMask, b : @gp.FieldMask) -> @gp.FieldMask {
  let na = normalize_paths(a.paths)
  let nb = normalize_paths(b.paths)
  let common : Array[String] = []
  for pa in na {
    for pb in nb {
      if path_covered(pa, pb) {
        common.push(pb)
      } else if path_covered(pb, pa) {
        common.push(pa)
      }
    }
  }
  let out = @gp.FieldMask::new()
  for p in normalize_paths(common) {
    out.paths.push(p)
  }
  out
}

///|
/// Set difference `a \ b` of two `FieldMask`s, returned normalized.
pub fn mask_subtract(a : @gp.FieldMask, b : @gp.FieldMask) -> @gp.FieldMask {
  let na = normalize_paths(a.paths)
  let nb = normalize_paths(b.paths)
  let kept : Array[String] = []
  for pa in na {
    let mut removed = false
    for pb in nb {
      if path_covered(pb, pa) {
        removed = true
        break
      }
    }
    if !removed {
      kept.push(pa)
    }
  }
  let out = @gp.FieldMask::new()
  for p in normalize_paths(kept) {
    out.paths.push(p)
  }
  out
}

///|
/// Split a dotted path into its first segment and optional remainder.
fn split_path_head(path : String) -> (String, String?) {
  for i = 0; i < path.length(); i = i + 1 {
    if path[i].unsafe_to_char() == '.' {
      return (path[:i].to_owned(), Some(path[i + 1:].to_owned()))
    }
  }
  (path, None)
}

///|
/// Merge only the fields selected by `mask` from `src` into `dst`, leaving
/// unselected sibling fields untouched.
pub fn[M : @reflect.Message] mask_merge(
  mask : @gp.FieldMask,
  dst : M,
  src : M,
) -> Unit {
  let norm = normalize_paths(mask.paths)
  merge_masked_paths(norm, dst, src)
}

///|
fn merge_masked_paths(
  paths : Array[String],
  dst : &@reflect.Message,
  src : &@reflect.Message,
) -> Unit {
  let desc = dst.descriptor()
  for path in paths {
    let (head, rest) = split_path_head(path)
    let mut matched : @reflect.FieldDescriptor? = None
    for f in desc.fields {
      if f.name == head {
        matched = Some(f)
        break
      }
    }
    match matched {
      None => ()
      Some(field) =>
        match rest {
          None =>
            if src.has(field) {
              dst.set(field, src.get(field))
            } else {
              dst.clear(field)
            }
          Some(sub_path) =>
            if field.kind.is_message() && !field.is_list() && !field.is_map {
              if src.has(field) {
                let dst_sub = dst.mutable(field).message()
                let src_sub = src.get(field).message()
                merge_masked_paths([sub_path], dst_sub, src_sub)
              }
            }
        }
    }
  }
}

///|
/// Clear every field in `msg` that is not selected by `mask`.
pub fn[M : @reflect.Message] mask_prune(mask : @gp.FieldMask, msg : M) -> Unit {
  let norm = normalize_paths(mask.paths)
  prune_masked_paths(norm, msg)
}

///|
fn prune_masked_paths(paths : Array[String], msg : &@reflect.Message) -> Unit {
  let desc = msg.descriptor()
  for field in desc.fields {
    let mut full_keep = false
    let sub_paths : Array[String] = []
    for p in paths {
      let (head, rest) = split_path_head(p)
      if head == field.name {
        match rest {
          None => full_keep = true
          Some(r) => sub_paths.push(r)
        }
      }
    }
    if full_keep {
      continue
    }
    if sub_paths.length() > 0 &&
      field.kind.is_message() &&
      !field.is_list() &&
      !field.is_map &&
      msg.has(field) {
      prune_masked_paths(sub_paths, msg.mutable(field).message())
    } else if msg.has(field) {
      msg.clear(field)
    }
  }
}

///|
/// Build a `google.protobuf.Timestamp` from Unix epoch nanoseconds.
pub fn timestamp_from_nanos(nanos : Int64) -> @gp.Timestamp {
  let mut secs = nanos / 1_000_000_000L
  let mut rem = (nanos % 1_000_000_000L).to_int()
  if rem < 0 {
    secs -= 1L
    rem += 1_000_000_000
  }
  let ts = @gp.Timestamp::new()
  ts.set_seconds(secs)
  ts.set_nanos(rem)
  ts
}

///|
/// Convert a `google.protobuf.Timestamp` to Unix epoch nanoseconds.
pub fn timestamp_to_nanos(ts : @gp.Timestamp) -> Int64 {
  ts.seconds * 1_000_000_000L + ts.nanos.to_int64()
}

///|
/// Build a `google.protobuf.Duration` from nanoseconds.
pub fn duration_from_nanos(nanos : Int64) -> @gp.Duration {
  let secs = nanos / 1_000_000_000L
  let rem = (nanos % 1_000_000_000L).to_int()
  let d = @gp.Duration::new()
  d.set_seconds(secs)
  d.set_nanos(rem)
  d
}

///|
/// Convert a `google.protobuf.Duration` to nanoseconds.
pub fn duration_to_nanos(d : @gp.Duration) -> Int64 {
  d.seconds * 1_000_000_000L + d.nanos.to_int64()
}
