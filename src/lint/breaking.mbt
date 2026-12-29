///|
/// Compatibility policy level for `check_breaking`.
#derive(Eq, @debug.Debug)
pub(all) enum Policy {
  Wire
  WireJson
}

///|
/// Compare `against` (baseline) against `current` descriptors and report
/// wire/JSON breaking changes across 15 compatibility classes:
/// 1. `PACKAGE_NO_DELETE`
/// 2. `MESSAGE_NO_DELETE`
/// 3. `ENUM_NO_DELETE`
/// 4. `ENUM_VALUE_NO_DELETE`
/// 5. `FIELD_NO_DELETE_WITHOUT_RESERVE`
/// 6. `FIELD_NO_CHANGE_NUMBER`
/// 7. `FIELD_NO_CHANGE_WIRE_TYPE`
/// 8. `FIELD_NO_CHANGE_CARDINALITY`
/// 9. `FIELD_NO_CHANGE_JSON_NAME` (WireJson)
/// 10. `FIELD_NO_CHANGE_NAME` (WireJson)
/// 11. `FIELD_NO_CHANGE_MESSAGE_TYPE`
/// 12. `FIELD_NO_CHANGE_PACKED`
/// 13. `ONEOF_NO_MOVE_FIELD`
/// 14. `RESERVED_NUMBER_NO_DELETE`
/// 15. `SERVICE_NO_DELETE` / `RPC_NO_DELETE`
pub fn check_breaking(
  against~ : Array[@reflect.FileDescriptor],
  current~ : Array[@reflect.FileDescriptor],
  policy~ : Policy = Policy::WireJson,
) -> Array[Violation] {
  let out : Array[Violation] = []
  for old_file in against {
    let mut found_file : @reflect.FileDescriptor? = None
    for nf in current {
      if nf.path == old_file.path {
        found_file = Some(nf)
        break
      }
    }
    match found_file {
      None =>
        out.push({
          rule: "PACKAGE_NO_DELETE",
          file: old_file.path,
          symbol: old_file.path,
          message: "file removed compared to baseline",
        })
      Some(new_file) => {
        check_messages(
          old_file.path,
          old_file.messages,
          new_file.messages,
          policy,
          out,
        )
        check_enums(old_file.path, old_file.enums, new_file.enums, out)
        check_services(old_file.path, old_file.services, new_file.services, out)
      }
    }
  }
  out
}

///|
fn wire_class(kind : @reflect.Kind) -> Int32 {
  match kind {
    Bool | Int32 | Int64 | Uint32 | Uint64 | Sint32 | Sint64 | Enum => 0
    Fixed64 | Sfixed64 | Double => 1
    String | Bytes | Message => 2
    Group => 3
    Fixed32 | Sfixed32 | Float => 5
  }
}

///|
fn number_reserved(m : @reflect.MessageDescriptor, num : Int32) -> Bool {
  for r in m.reserved_ranges {
    if num >= r.0 && num <= r.1 {
      return true
    }
  }
  false
}

///|
fn check_messages(
  path : String,
  old_msgs : Array[@reflect.MessageDescriptor],
  new_msgs : Array[@reflect.MessageDescriptor],
  policy : Policy,
  out : Array[Violation],
) -> Unit {
  for om in old_msgs {
    let mut found : @reflect.MessageDescriptor? = None
    for nm in new_msgs {
      if nm.full_name == om.full_name {
        found = Some(nm)
        break
      }
    }
    match found {
      None =>
        out.push({
          rule: "MESSAGE_NO_DELETE",
          file: path,
          symbol: om.full_name,
          message: "message removed",
        })
      Some(nm) => {
        // Check reserved ranges not shrunk
        for r in om.reserved_ranges {
          for n = r.0; n <= r.1; n = n + 1 {
            if !number_reserved(nm, n) {
              out.push({
                rule: "RESERVED_NUMBER_NO_DELETE",
                file: path,
                symbol: om.full_name,
                message: "reserved field number " + n.to_string() + " removed",
              })
              break
            }
          }
        }
        // Check fields
        for old_f in om.fields {
          let sym = om.full_name + "." + old_f.name
          let mut by_num : @reflect.FieldDescriptor? = None
          let mut by_name : @reflect.FieldDescriptor? = None
          for nf in nm.fields {
            if nf.number == old_f.number {
              by_num = Some(nf)
            }
            if nf.name == old_f.name {
              by_name = Some(nf)
            }
          }
          match by_num {
            None =>
              match by_name {
                Some(_) =>
                  out.push({
                    rule: "FIELD_NO_CHANGE_NUMBER",
                    file: path,
                    symbol: sym,
                    message: "field number changed from " +
                    old_f.number.to_string(),
                  })
                None =>
                  if !number_reserved(nm, old_f.number) {
                    out.push({
                      rule: "FIELD_NO_DELETE_WITHOUT_RESERVE",
                      file: path,
                      symbol: sym,
                      message: "deleted field number " +
                      old_f.number.to_string() +
                      " must be reserved",
                    })
                  }
              }
            Some(nf) => {
              if wire_class(old_f.kind) != wire_class(nf.kind) {
                out.push({
                  rule: "FIELD_NO_CHANGE_WIRE_TYPE",
                  file: path,
                  symbol: sym,
                  message: "field wire type changed",
                })
              }
              if old_f.cardinality != nf.cardinality {
                out.push({
                  rule: "FIELD_NO_CHANGE_CARDINALITY",
                  file: path,
                  symbol: sym,
                  message: "field cardinality changed",
                })
              }
              if old_f.packed != nf.packed {
                out.push({
                  rule: "FIELD_NO_CHANGE_PACKED",
                  file: path,
                  symbol: sym,
                  message: "field packed encoding changed",
                })
              }
              if old_f.kind == @reflect.Kind::Message &&
                nf.kind == @reflect.Kind::Message &&
                old_f.message_type != nf.message_type {
                out.push({
                  rule: "FIELD_NO_CHANGE_MESSAGE_TYPE",
                  file: path,
                  symbol: sym,
                  message: "message field target type changed",
                })
              }
              if old_f.oneof_index != nf.oneof_index {
                out.push({
                  rule: "ONEOF_NO_MOVE_FIELD",
                  file: path,
                  symbol: sym,
                  message: "field moved into or out of a oneof",
                })
              }
              if policy == Policy::WireJson {
                if old_f.name != nf.name {
                  out.push({
                    rule: "FIELD_NO_CHANGE_NAME",
                    file: path,
                    symbol: sym,
                    message: "field name changed to " + nf.name,
                  })
                }
                if old_f.json_name != nf.json_name {
                  out.push({
                    rule: "FIELD_NO_CHANGE_JSON_NAME",
                    file: path,
                    symbol: sym,
                    message: "field json_name changed",
                  })
                }
              }
            }
          }
        }
        check_messages(
          path,
          om.nested_messages,
          nm.nested_messages,
          policy,
          out,
        )
        check_enums(path, om.nested_enums, nm.nested_enums, out)
      }
    }
  }
}

///|
fn check_enums(
  path : String,
  old_enums : Array[@reflect.EnumDescriptor],
  new_enums : Array[@reflect.EnumDescriptor],
  out : Array[Violation],
) -> Unit {
  for oe in old_enums {
    let mut found : @reflect.EnumDescriptor? = None
    for ne in new_enums {
      if ne.full_name == oe.full_name {
        found = Some(ne)
        break
      }
    }
    match found {
      None =>
        out.push({
          rule: "ENUM_NO_DELETE",
          file: path,
          symbol: oe.full_name,
          message: "enum removed",
        })
      Some(ne) =>
        for ov in oe.values {
          let mut has_val = false
          for nv in ne.values {
            if nv.number == ov.number {
              has_val = true
              break
            }
          }
          if !has_val {
            out.push({
              rule: "ENUM_VALUE_NO_DELETE",
              file: path,
              symbol: oe.full_name + "." + ov.name,
              message: "enum value number " + ov.number.to_string() + " removed",
            })
          }
        }
    }
  }
}

///|
fn check_services(
  path : String,
  old_svcs : Array[@reflect.ServiceDescriptor],
  new_svcs : Array[@reflect.ServiceDescriptor],
  out : Array[Violation],
) -> Unit {
  for os in old_svcs {
    let mut found : @reflect.ServiceDescriptor? = None
    for ns in new_svcs {
      if ns.full_name == os.full_name {
        found = Some(ns)
        break
      }
    }
    match found {
      None =>
        out.push({
          rule: "SERVICE_NO_DELETE",
          file: path,
          symbol: os.full_name,
          message: "service removed",
        })
      Some(ns) =>
        for om in os.methods {
          let mut has_m = false
          for nm in ns.methods {
            if nm.name == om.name {
              has_m = true
              break
            }
          }
          if !has_m {
            out.push({
              rule: "RPC_NO_DELETE",
              file: path,
              symbol: os.full_name + "." + om.name,
              message: "rpc method removed",
            })
          }
        }
    }
  }
}
