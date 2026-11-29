# Source release 0.2.0

The project is complete for its documented source-review workflow: downstream code
can compare accepted notebooks, apply explicit policies/gates, review batches and
Git revisions, retain/recompute evidence and export human/CI reports. Native tools
can be installed from source and run outside the repository. A registry publication,
GitHub release/tag or production support guarantee is a separate event.

| Capability | Current boundary |
| --- | --- |
| Inputs | UTF-8 JSON, exactly nbformat 4.5, legal unique cell IDs; preservation checked |
| File/core review | Wasm, Wasm-GC, JS, native |
| Git adapter/commands | Wasm/native, Git on PATH, explicit literal paths and renames |
| Async storage | Runtime tested on Wasm/JS/native; Wasm-GC async tests are skipped |
| Evidence | Complete JSON and single/batch replay bundles, deterministic recomputation |
| Presentation | Bounded/focused Markdown and exhaustive source hunks, literal single HTML, batch JUnit/SARIF |
| Approvals | Exact single/batch witnesses bound to base, policy and explicit file identities |
| CI | Per-pair recovery, explicit category gate, artifacts retained on failure |
| Adoption | Separate consuming module/workspace and native installation execution |

Supported input limits and refusals are in README. No notebook execution, automatic
merge, legacy cell-ID guessing, pixel validation/diff, trusted signatures or browser
application is provided. Unknown/unsupported transformations are refused rather
than silently discarded. HTML is automatically checked for escaping/full evidence;
browser visual preview remains unverified. JUnit is tested through the reused
codec/parser, not live upload to every CI vendor.

## Reproduce the release preflight

```text
python -m pip install jsonschema==4.26.0
moon run --deny-warn scripts/verify-project.mbtx _build/final-review
```

Use the pinned MoonBit toolchain, Git, Node 22, Python 3 and a native C compiler.
On Windows, use an MSVC developer environment and install the validator with the
Python selected by `py -3`, or set `NBREVIEW_SCHEMA_PYTHON` to the desired executable.
The four stages execute code/CLI/Git checks, the real Notebook corpus, official
SARIF schema validation, and source-distribution verification. Each writes a log;
`run.json` starts incomplete and is marked complete only after all stages pass.
`requested_targets` records configuration; `verified_targets` is populated only
after every stage has passed for those targets. Failed/partial runs never claim
full target verification. Existing output directories are refused without edits.
The output must be a fresh literal subdirectory of `_build/`, keeping artifacts
out of source-package inputs. `--portable` and `--native` explicitly limit targets.
CI runs the complete workflow on Linux, Windows and macOS and uploads this directory.

The directory contains logs, actual target coverage, Notebook/SARIF evidence,
`source-distribution.json`, and the audited source ZIP. It records no registry
publication. The release stage also runs independently as
`moon run scripts/verify-release.mbtx [--portable|--native]`, requiring Python's
standard ZIP CLI but no schema validator. It reads the formatted module's name/version/license,
checks all four CLI versions against module metadata, runs `moon package --list`,
tests ZIP CRCs, extracts to a new temporary directory, and compares every listed
path and byte against the source. Licenses, generated interfaces, documentation,
real fixtures and consumer verification must be present; `.git`, build output and
dependency caches must be absent. It rejects nonregular entries and unexpected
file-list differences. This audits this project's locally produced archive, not
arbitrary untrusted ZIP inputs. It does not promise byte-reproducible ZIP timestamps.

From the extracted archive, it runs the separate public consumer and installation
checks, pointing Git-only tests to the original fixture repository. It generates
public API member Markdown, metadata and annotated source HTML with `moon doc`,
without starting a server. All temporary copies
and installs are removed afterward; the source package remains under
`_build/publish/cn-hww-moonnbreview-0.2.0.zip`. `--portable`/`--native` limit the
consumer execution targets explicitly. CI runs the full preflight on three OSes.

Derived fixtures are regenerated only in the disposable extracted copy and must
match the source bytes. A temporary version mismatch must make the metadata checker
refuse without rewriting generated files; the copied manifest is then restored and
checked again. The source checkout's Notebook fixtures are not regenerated.

`moon.mod` is the single version source. After an intentional version change run
`moon run scripts/sync-version.mbtx`; it updates `version.mbt` and `module-info.json`.
Every normal verification uses `--check` and refuses stale output. All four CLI
banners, the compiled `version()` API, SARIF driver version, consumer dependency
constraints and installation checks derive from this metadata. Versioned Notebook
report/bundle schemas remain independent of the module version.

## Publication is separate

Source preflight and workspace consumer tests establish source-distribution
readiness, not registry acceptance. Query the exact version with
`moon view cn-hww/moonnbreview@0.2.0 --json`; publication requires a Mooncakes
login owning the `cn-hww` namespace. A different logged-in user must not be used
to rename or publish this module under another account.

An owner wishing to publish should first review metadata, the exact commit's green
CI and licenses, log in as the intended owner, then run `moon publish --dry-run`.
Only after that succeeds should actual publication/tag/release proceed under the
owner's authorization. Verify the registry package/version after publication and
verify its independent registry consumer:

```text
moon run --deny-warn scripts/verify-consumer.mbtx --registry --portable
```

This resolves the exact dependency from Mooncakes without a workspace or source
override, then executes the public API and Git workflows. `--registry --native`
executes native library/Git tests, requiring a C compiler. It does not claim native
command installation from the registry. Do not replace an already published version.

Next work should follow adoption feedback: broader real notebook corpora and
diagnostic usability first; legacy-ID handling requires a separate ambiguity design.
Image rendering and notebook execution need their own isolated contracts and are
not prerequisites for this initial review milestone.
