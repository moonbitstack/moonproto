///|
/// Unified Protocol Buffers codec limits resolved via `@moonknob`'s
/// three-layer `Preset < Options < Flat` precedence model.
#derive(Eq, @debug.Debug)
pub(all) struct Limits {
  max_depth : Int32
  max_size : Int32
  discard_unknown : Bool
}

///|
/// Default protobuf limits matching `@wire.limits` (depth 10000, no practical
/// size cap, preserve unknown fields).
pub fn Limits::default() -> Limits {
  { max_depth: 10000, max_size: 0x7FFF_FFFF, discard_unknown: false, }
}

///|
/// Strict defensive limits suitable for untrusted edge inputs (depth 64,
/// 4 MiB frame cap, discard unknown fields).
pub fn Limits::strict() -> Limits {
  { max_depth: 64, max_size: 4 * 1024 * 1024, discard_unknown: true, }
}

///|
/// Permissive limits preserving unknown fields with high nesting headroom.
pub fn Limits::permissive() -> Limits {
  { max_depth: 10000, max_size: 0x7FFF_FFFF, discard_unknown: false, }
}

///|
/// Resolve a `Limits` value across `Preset < Options < Flat` layers using
/// `@moonknob.Merge`.
#callsite(autofill(loc))
pub fn Limits::resolve(
  preset? : Limits,
  options? : Limits,
  max_depth? : Int32,
  max_size? : Int32,
  discard_unknown? : Bool,
  wins~ : @moonknob.Wins = @moonknob.Wins::Extra,
  clash~ : @moonknob.OnClash[Limits] = @moonknob.OnClash::Ignore,
  loc~ : SourceLoc,
) -> Limits {
  let merge = @moonknob.Merge::new(wins)
  let base = preset.unwrap_or(Limits::default())
  let after_options = match options {
    None => base
    Some(opt) =>
      {
        max_depth: merge.pick("max_depth", base.max_depth, Some(opt.max_depth)),
        max_size: merge.pick("max_size", base.max_size, Some(opt.max_size)),
        discard_unknown: merge.pick(
          "discard_unknown",
          base.discard_unknown,
          Some(opt.discard_unknown),
        ),
      }
  }
  let resolved : Limits = {
    max_depth: merge.pick("max_depth", after_options.max_depth, max_depth),
    max_size: merge.pick("max_size", after_options.max_size, max_size),
    discard_unknown: merge.pick(
      "discard_unknown",
      after_options.discard_unknown,
      discard_unknown,
    ),
  }
  ignore(
    clash.settle(
      after_options,
      resolved,
      ["max_depth", "max_size", "discard_unknown"],
      "moonproto.Limits",
      loc~,
    ),
  )
  resolved
}

///|
/// Convert unified `Limits` into `@wire.Limits`.
pub fn Limits::to_wire(self : Limits) -> @wire.Limits {
  { depth: self.max_depth, size: self.max_size, }
}

///|
/// Convert unified `Limits` into `@proto.UnmarshalOptions`.
pub fn Limits::to_unmarshal_options(self : Limits) -> @proto.UnmarshalOptions {
  {
    ..@proto.unmarshal_options,
    recursion_limit: self.max_depth,
    discard_unknown: self.discard_unknown,
  }
}

///|
/// Exhaustive error classification for limit violations and malformed inputs.
#derive(Eq, @debug.Debug)
pub(all) suberror LimitsError {
  DepthExceeded(depth~ : Int32, limit~ : Int32)
  SizeExceeded(size~ : Int32, limit~ : Int32)
  Malformed(String)
}

///|
pub impl Show for LimitsError with fn output(self, logger) {
  match self {
    DepthExceeded(depth~, limit~) =>
      logger.write_string(
        "protobuf depth " +
        depth.to_string() +
        " exceeds limit " +
        limit.to_string(),
      )
    SizeExceeded(size~, limit~) =>
      logger.write_string(
        "protobuf size " +
        size.to_string() +
        " exceeds limit " +
        limit.to_string(),
      )
    Malformed(msg) => logger.write_string("malformed protobuf: " + msg)
  }
}

///|
pub extend LimitsError with Show::{to_string, output}

///|
/// Self-contained classification for protobuf limit and wire errors (keeps L1
/// `moonproto` free of upward L2 dependencies).
#derive(Eq, @debug.Debug)
pub(all) enum LimitsErrorClass {
  Exceeded
  Refused
}

///|
/// Map limit violations to `Exceeded` and malformed wire bytes to `Refused`.
pub fn LimitsError::error_class(self : LimitsError) -> LimitsErrorClass {
  match self {
    DepthExceeded(..) | SizeExceeded(..) => Exceeded
    Malformed(_) => Refused
  }
}

///|
/// Check recursion depth before descending or allocating nested messages.
pub fn Limits::check_depth(
  self : Limits,
  depth : Int32,
) -> Unit raise LimitsError {
  if depth > self.max_depth {
    raise DepthExceeded(depth~, limit=self.max_depth)
  }
}

///|
/// Check frame byte length before allocating decode buffers.
pub fn Limits::check_size(
  self : Limits,
  size : Int32,
) -> Unit raise LimitsError {
  if size < 0 {
    raise Malformed("negative message size")
  }
  if size > self.max_size {
    raise SizeExceeded(size~, limit=self.max_size)
  }
}
