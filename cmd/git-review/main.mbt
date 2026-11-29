///|
async fn main {
  try {
    let args = @env.args()
    if args.length() == 2 && ["--help", "-h"].contains(args[1]) {
      println(
        "MoonNBReview " +
        @review.version() +
        " — committed notebook review (Wasm/native)\n" +
        (
          #|review|check|bundle REPO OLD_REF NEW_REF OLD_PATH [--new-path NEW_PATH]
          #|--policy FILE; check only: --gate FILE
          #|review/check: --format json|markdown|html
          #|--focus-changes requires Markdown; --group-mime requires HTML (each once).
          #|--source-hunks requires Markdown and excludes --focus-changes.
          #|Bundles have fixed JSON format; replay them with the file command.
          #|Paths are literal and repository-root-relative. No rename inference or checkout.
          #|Exit: check 0 passed / 1 blocked / 2 invalid; review/bundle 0 valid / 2 invalid.
          #|Git must be on PATH. See docs/cli.md.
        ),
      )
      return
    }
    if args.length() == 2 && args[1] == "--version" {
      println("moonnbreview-git " + @review.version())
      return
    }
    guard args.length() >= 6 && ["review", "check", "bundle"].contains(args[1]) else {
      fail(
        "usage: review|check|bundle REPO OLD_REF NEW_REF PATH [--new-path PATH] [--policy FILE] [--format json|markdown|html]; check also accepts --gate FILE",
      )
    }
    let mut policy_path : String? = None
    let mut format : String? = None
    let mut focus_changes = false
    let mut source_hunks = false
    let mut group_mime = false
    let mut gate_path : String? = None
    let mut new_path : String? = None
    let mut i = 6
    while i < args.length() {
      if args[i] == "--group-mime" {
        guard !group_mime else { fail("--group-mime may occur once") }
        group_mime = true
        i += 1
        continue
      }
      if args[i] == "--source-hunks" {
        guard !source_hunks else { fail("--source-hunks may occur once") }
        source_hunks = true
        i += 1
        continue
      }
      if args[i] == "--focus-changes" {
        guard !focus_changes else { fail("--focus-changes may occur once") }
        focus_changes = true
        i += 1
        continue
      }
      guard i + 1 < args.length() else { fail("option requires a value") }
      match args[i] {
        "--new-path" => {
          guard new_path is None else { fail("--new-path may occur once") }
          new_path = Some(args[i + 1])
        }
        "--gate" => {
          guard args[1] == "check" && gate_path is None else {
            fail("--gate may occur once and is only valid for check")
          }
          gate_path = Some(args[i + 1])
        }
        "--policy" => {
          guard policy_path is None else { fail("--policy may occur once") }
          policy_path = Some(args[i + 1])
        }
        "--format" => {
          guard format is None &&
            ["json", "markdown", "html"].contains(args[i + 1]) else {
            fail("--format requires json, markdown or html and may occur once")
          }
          format = Some(args[i + 1])
        }
        _ => fail("unknown argument: " + args[i])
      }
      i += 2
    }
    guard args[1] != "bundle" || format is None else {
      fail("bundle has a fixed JSON format; omit --format")
    }
    guard !focus_changes || (format == Some("markdown") && args[1] != "bundle") else {
      fail("--focus-changes requires --format markdown on review or check")
    }
    let policy = match policy_path {
      Some(path) => @review.Policy::from_json(@fs.read_file(path).text())
      None => @review.Policy::new()
    }
    guard !source_hunks ||
      (format == Some("markdown") && args[1] != "bundle" && !focus_changes) else {
      fail(
        "--source-hunks requires Markdown review/check and excludes --focus-changes",
      )
    }
    guard !group_mime || (format == Some("html") && args[1] != "bundle") else {
      fail("--group-mime requires --format html on review or check")
    }
    let gate = match gate_path {
      Some(path) => @review.Gate::from_json(@fs.read_file(path).text())
      None => @review.Gate::new()
    }
    let old = @snapshots.Snapshot::load(args[2], args[3], args[5])
    let new = @snapshots.Snapshot::load(
      args[2],
      args[4],
      new_path.unwrap_or(args[5]),
    )
    let comparison = @review.compare(old.document(), new.document(), policy~)
    let text = if args[1] == "bundle" {
      comparison.to_bundle()
    } else if format == Some("markdown") {
      comparison.to_markdown(focus_changes~, source_hunks~)
    } else if format == Some("html") {
      comparison.to_html(group_mime~)
    } else {
      comparison.to_json()
    }
    println(text)
    if args[1] == "check" && !comparison.passes(blocked=gate.blocked()) {
      @env.exit(1)
    }
  } catch {
    e => {
      println("\{Repr(e)}")
      @env.exit(2)
    }
  }
}
