///|
async fn main {
  @cli.run(@codegen.ProtoGenerator::new(), @env.args()[1:])
}
