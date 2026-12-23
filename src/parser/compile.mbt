// Cross-file `.proto` compilation: parse all sources, resolve type names
// across files, distinguish enums from messages, and build runtime descriptors.

///|
/// Compile one or more `(filename, source)` `.proto` files into runtime
/// `@reflect.FileDescriptor`s. Declaration order across files does not matter.
pub fn compile_files(
  sources : Array[(String, String)],
) -> Array[@reflect.FileDescriptor] raise Refused {
  let parsed : Array[@desc.FileDescriptorProto] = []
  for source in sources {
    parsed.push(parse(source.0, source.1))
  }
  let messages : Array[String] = []
  let enums : Array[String] = []
  for file in parsed {
    let (ms, es) = collect_type_symbols(file)
    for m in ms {
      messages.push(m)
    }
    for e in es {
      enums.push(e)
    }
  }
  let out : Array[@reflect.FileDescriptor] = []
  for file in parsed {
    let resolved = resolve_with_symbols(file, messages, enums)
    let built = @desc.build_file(resolved) catch {
      err => raise Syntax(err.to_string(), 0)
    }
    out.push(built)
  }
  out
}

///|
fn resolve_with_symbols(
  file : @desc.FileDescriptorProto,
  messages : Array[String],
  enums : Array[String],
) -> @desc.FileDescriptorProto {
  let fixed_msgs : Array[@desc.DescriptorProto] = []
  for m in file.message_type {
    fixed_msgs.push(resolve_msg_cross(m, file.package_name, messages, enums))
  }
  let fixed_svcs : Array[@desc.ServiceDescriptorProto] = []
  for svc in file.service {
    let fixed_methods : Array[@desc.MethodDescriptorProto] = []
    for method_ in svc.methods {
      let (in_ty, _) = resolve_name(
        method_.input_type,
        file.package_name,
        messages,
        enums,
      )
      let (out_ty, _) = resolve_name(
        method_.output_type,
        file.package_name,
        messages,
        enums,
      )
      fixed_methods.push({
        ..method_,
        input_type: if in_ty.length() > 0 && in_ty[0] == '.' {
          in_ty[1:].to_owned()
        } else {
          in_ty
        },
        output_type: if out_ty.length() > 0 && out_ty[0] == '.' {
          out_ty[1:].to_owned()
        } else {
          out_ty
        },
      })
    }
    fixed_svcs.push({ ..svc, methods: fixed_methods, })
  }
  { ..file, message_type: fixed_msgs, service: fixed_svcs, }
}

///|
fn resolve_msg_cross(
  message : @desc.DescriptorProto,
  scope : String,
  messages : Array[String],
  enums : Array[String],
) -> @desc.DescriptorProto {
  let full = if scope.length() == 0 {
    message.name
  } else {
    scope + "." + message.name
  }
  let oneofs = message.oneof_decl.copy()
  let fields : Array[@desc.FieldDescriptorProto] = []
  for f in message.field {
    let (type_code, type_name) = match f.type_name {
      Some(raw) => {
        let (resolved, is_enum) = resolve_name(raw, full, messages, enums)
        let code = if is_enum {
          14
        } else if f.type_code == 0 || f.type_code == 11 {
          11
        } else {
          f.type_code
        }
        let dotted = if resolved.length() > 0 && resolved[0] != '.' {
          "." + resolved
        } else {
          resolved
        }
        (code, Some(dotted))
      }
      None => (f.type_code, None)
    }
    let oneof_index = if f.proto3_optional && f.oneof_index is None {
      let idx = oneofs.length()
      oneofs.push({ name: "_" + f.name, })
      Some(idx)
    } else {
      f.oneof_index
    }
    fields.push({ ..f, type_code, type_name, oneof_index, })
  }
  let nested : Array[@desc.DescriptorProto] = []
  for item in message.nested_type {
    nested.push(resolve_msg_cross(item, full, messages, enums))
  }
  { ..message, field: fields, nested_type: nested, oneof_decl: oneofs, }
}
