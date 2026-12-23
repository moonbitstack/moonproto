///|
#derive(Eq)
#proto.enum
pub enum Role {
  Guest = 0
  Admin = 2
}

///|
#proto.message(name="User.Badge")
pub struct Badge {
  mut label : String
}

///|
#proto.message(pkg="demo")
pub struct User {
  mut id : Int64
  mut name : String
  #proto.field(number="4")
  mut nickname : String?
  mut role : Role
  mut badge : Badge?
  mut bare : Badge
  tags : Array[String]
  extras : Map[String, Int64]
  #proto.skip
  cached : Bool
}

///|
fn main raise {
  let u : User = {
    id: 42L,
    name: "Leo",
    nickname: Some("hb"),
    role: Admin,
    badge: Some({ label: "staff", }),
    bare: { label: "core", },
    tags: ["a", "b"],
    extras: { "score": 100L },
    cached: true,
  }
  let wire = u.encode_proto()
  let back = User::decode_proto(wire[:])
  if back.name != "Leo" || back.id != 42L || back.nickname != Some("hb") {
    abort("round-trip mismatch")
  }
  if back.role != Admin || back.extras.get("score") != Some(100L) {
    abort("enum/map mismatch")
  }
  let j = @json.encode(u)
  println("round-trip OK: \{wire.length()} bytes, json=\{j}")
}
