///|
/// Print the supported CLI commands.
fn usage() -> String {
  (
    #|moonbit-ts native
    #|Usage: mbts --help | --version
    #|       mbts parse <file> [--summary] [--tokens] [--comments collect|skip]
    #|       mbts print <file> [--compact] [--comments collect|skip]
    #|       mbts strip <file> [-o <file> | --output <file>] [--max-output n]
    #|Options: --lang js|ts|jsx|tsx --source-type module|script|commonjs
    #|         --resource-management off|tc39-v1
    #|         --source-phase off|tc39-v1|yuku-v1
    #|         --deferred-imports off|tc39-v1
    #|         --import-assertions off|legacy-2021
    #|         --max-nodes n --max-extras n --max-scratch n
    #|         --max-work n --max-depth n
    #|Strip writes source bytes to stdout by default and preserves JSX in TSX output.
    #|Budget values are nonnegative integers. Native depth is capped at 128.
    #|All extension profiles default to off.
    #|
  )
}

///|
async fn main {
  let arguments = @env.args()[1:]
  match arguments {
    ["--version"] => @stdio.stdout.write("moonbit-ts \{@ts.VERSION}\n")
    [] | ["--help"] | ["-h"] => @stdio.stdout.write(usage())
    ["parse", .. arguments] => run_frontend(Parse, arguments)
    ["print", .. arguments] => run_frontend(Print, arguments)
    ["strip", .. arguments] => run_frontend(Strip, arguments)
    _ => {
      @stdio.stderr.write("Unknown command. Use --help.\n")
      @env.exit(2)
    }
  }
}
