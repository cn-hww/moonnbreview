///|
fn read(path : String) -> String raise {
  @utf8.decode(@fs.read_file_to_bytes(path))
}

///|
// process.exit() can truncate large piped JSON/XML on Unix. Set the exit code
// and return normally, retaining all queued stdout writes.
#cfg(target="js")
extern "js" fn finish(code : Int32) -> Unit = "(code) => { process.exitCode = code; }"

///|
#cfg(not(target="js"))
fn finish(code : Int32) -> Unit {
  @env.exit(code)
}

///|
#cfg(target="js")
fn arguments() -> Array[String] {
  @env.args()[1:].to_owned()
}

///|
#cfg(not(target="js"))
fn arguments() -> Array[String] {
  @env.args()
}

///|
fn format(text : String) -> String raise {
  guard ["json", "junit", "markdown", "sarif"].contains(text) else {
    fail("--format must be json, junit, markdown or sarif")
  }
  text
}

///|
fn render(
  batch : @review.BatchReview,
  format : String,
  focus : Bool,
  hunks : Bool,
) -> String raise {
  if format == "junit" {
    @junit.render(batch)
  } else if format == "sarif" {
    @sarif.render(batch)
  } else if format == "markdown" {
    batch.to_markdown(focus_changes=focus, source_hunks=hunks)
  } else {
    batch.to_json()
  }
}

///|
fn main {
  try {
    let args = arguments()
    if args.length() == 2 && ["--help", "-h"].contains(args[1]) {
      println(
        "MoonNBReview " +
        @review.version() +
        " — notebook file batch\n" +
        (
          #|review|check|bundle MANIFEST [--policy FILE]
          #|approvals BATCH_BUNDLE; assess BATCH_BUNDLE APPROVALS [--gate FILE]
          #|replay BATCH_BUNDLE [--format json|junit|markdown|sarif]
          #|review/check/replay: --format json|junit|markdown|sarif
          #|check/bundle only: --gate FILE (blocking categories)
          #|--focus-changes requires Markdown and may occur once.
          #|--source-hunks requires Markdown and excludes --focus-changes.
          #|Bundles have fixed JSON format. Replay accepts no policy/gate override.
          #|Exit: check/replay 0 passed / 1 blocked / 2 errors; review/bundle 0 valid / 2 errors.
          #|Every pair is retained, including failures. See docs/cli.md.
        ),
      )
      return
    }
    if args.length() == 2 && args[1] == "--version" {
      println("moonnbreview-batch " + @review.version())
      return
    }
    if args.length() >= 2 && ["approvals", "assess"].contains(args[1]) {
      guard args.length() >= 3 else {
        fail("expected approvals BATCH_BUNDLE or assess BATCH_BUNDLE APPROVALS")
      }
      let batch = @review.BatchReview::from_bundle(read(args[2]))
      if args[1] == "approvals" {
        guard args.length() == 3 else { fail("usage: approvals BATCH_BUNDLE") }
        println(@review.BatchApprovalSet::capture(batch).to_json())
        if batch.exit_code() == 2 {
          finish(2)
        }
      } else {
        guard args.length() == 4 || (args.length() == 6 && args[4] == "--gate") else {
          fail("usage: assess BATCH_BUNDLE APPROVALS [--gate FILE]")
        }
        let gate = if args.length() == 6 {
          Some(@review.Gate::from_json(read(args[5])))
        } else {
          None
        }
        let assessed = @review.BatchApprovalSet::from_json(read(args[3])).evaluate(
          batch,
          gate~,
        )
        println(assessed.to_json())
        finish(assessed.exit_code())
      }
      return
    }
    guard args.length() >= 3 &&
      ["review", "check", "bundle", "replay"].contains(args[1]) else {
      fail(
        "usage: review|check MANIFEST.json [--format json|junit|markdown|sarif] [--focus-changes] [--policy FILE] [--gate FILE (check)] | bundle MANIFEST.json [--policy FILE] [--gate FILE] | replay BUNDLE.json [--format json|junit|markdown|sarif] [--focus-changes]",
      )
    }
    let mut policy_path : String? = None
    let mut gate_path : String? = None
    let mut output_format : String? = None
    let mut focus_changes = false
    let mut source_hunks = false
    let mut i = 3
    while i < args.length() {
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
      guard i + 1 < args.length() else { fail("option requires a file") }
      match args[i] {
        "--format" => {
          guard output_format is None && args[1] != "bundle" else {
            fail(
              "--format may occur once on review/check; bundles have a fixed JSON format",
            )
          }
          output_format = Some(format(args[i + 1]))
        }
        "--policy" => {
          guard args[1] != "replay" && policy_path is None else {
            fail(
              "--policy may occur once on review/check/bundle; replay uses its retained policy",
            )
          }
          policy_path = Some(args[i + 1])
        }
        "--gate" => {
          guard ["check", "bundle"].contains(args[1]) && gate_path is None else {
            fail("--gate may occur once, for check or bundle only")
          }
          gate_path = Some(args[i + 1])
        }
        _ => fail("unknown argument: " + args[i])
      }
      i += 2
    }
    guard !focus_changes || output_format == Some("markdown") else {
      fail("--focus-changes requires --format markdown on review/check/replay")
    }
    guard !source_hunks || (output_format == Some("markdown") && !focus_changes) else {
      fail("--source-hunks requires Markdown and excludes --focus-changes")
    }
    if args[1] == "replay" {
      let replay = @review.BatchReview::from_bundle(read(args[2]))
      println(
        render(
          replay,
          output_format.unwrap_or("json"),
          focus_changes,
          source_hunks,
        ),
      )
      finish(replay.exit_code())
      return
    }
    let policy = match policy_path {
      Some(path) => @review.Policy::from_json(read(path))
      None => @review.Policy::new()
    }
    let gate = match gate_path {
      Some(path) => @review.Gate::from_json(read(path))
      None => @review.Gate::new()
    }
    let report = @review.FileManifest::from_json(read(args[2])).review(
      read,
      policy~,
      gate~,
      retain_inputs=args[1] == "bundle",
    )
    println(
      if args[1] == "bundle" {
        report.to_bundle()
      } else {
        render(
          report,
          output_format.unwrap_or("json"),
          focus_changes,
          source_hunks,
        )
      },
    )
    let code = report.exit_code()
    if code == 2 || (args[1] == "check" && code != 0) {
      finish(code)
    }
  } catch {
    e => {
      println("\{Repr(e)}")
      finish(2)
    }
  }
}
