///|
/// Print the supported CLI commands.
fn usage() -> String {
  "moonbit-ts native prototype\nUsage: mbts --help | --version\n       mbts parse <file> [--summary] [--tokens] [--comments collect|skip]\n       mbts print <file> [--compact] [--comments collect|skip]\nOptions: --lang js|ts|jsx|tsx --source-type module|script|commonjs\n         --resource-management off|tc39-v1\n         --source-phase off|tc39-v1|yuku-v1\n         --deferred-imports off|tc39-v1\n         --import-assertions off|legacy-2021\nAll extension profiles default to off.\nThe current grammar is the documented JavaScript subset.\n"
}

///|
async fn main {
  let arguments = @env.args()[1:]
  match arguments {
    ["--version"] => @stdio.stdout.write("moonbit-ts \{@ts.VERSION}\n")
    [] | ["--help"] | ["-h"] => @stdio.stdout.write(usage())
    ["parse", .. arguments] => run_frontend(false, arguments)
    ["print", .. arguments] => run_frontend(true, arguments)
    _ => {
      @stdio.stderr.write("Unknown command. Use --help.\n")
      @env.exit(2)
    }
  }
}
