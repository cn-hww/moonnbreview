# Notebook batch SARIF reports

```sh
moon run cmd/batch -- check fixtures/manifest.json --policy fixtures/policy.json --format sarif
moon run cmd/batch -- bundle fixtures/manifest.json --policy fixtures/policy.json > batch.json
moon run cmd/batch -- replay batch.json --format sarif
```

The file batch and Git batch CLIs support `--format sarif`; library callers import
`cn-hww/moonnbreview/sarif` and call `render(batch)`. It needs neither retained
inputs nor an executing Notebook kernel. Existing JSON, Markdown, JUnit, gates and
exit codes are unchanged: check/replay 0 passed, 1 blocked, 2 errors. Review keeps
its existing 0 valid / 2 errors convention. Bundle creation remains fixed JSON.
`--focus-changes` and `--source-hunks` still require Markdown.

The output is SARIF 2.1.0 with eight Notebook change rules and one input-error rule.
Every active witness becomes a review result: configured gate-blocking categories
have level `error`, permitted categories `note`. Suppressed witnesses remain
present at level `none`, with an accepted external suppression and its exact reason.
Pair failures use `input_error`, error level and the failing side's artifact path;
other pairs continue. Added/deleted notebooks use the surviving path.

The complete original batch report is embedded exactly as JSON under
`runs[0].properties.moonnbreviewReport`, including suppressed, unknown and rich
payloads. Each result's `properties.evidencePointer` points into that object.
Output is sorted deterministically. Fresh filesystem error messages can differ by
OS/backend; these messages are preserved rather than normalized into false evidence.
Replaying the same captured bundle recomputes the same report without filesystem IO.

Artifact paths must be literal repository-relative names. Absolute, drive/scheme,
backslash, empty or dot segments refuse; UTF-8 bytes and literal `%`, `#`, `?`,
spaces are percent-encoded without reinterpreting names. Locations identify the
Notebook artifact and logical cell ID/JSON Pointer. No physical JSON line or source
region is guessed. This is file-level review interchange, not security analysis or
a promise of GitHub pull-request line annotations, alert deduplication or support
for every SARIF consumer. See [GitHub's supported subset](https://docs.github.com/en/code-security/reference/code-scanning/sarif-files/sarif-support)
and your consumer's configuration. This project does not upload code-scanning alerts.

At most 5,000 results and 12M UTF-16 output units are supported. A refusal returns
an export diagnostic; the complete JSON/bundle is still available. No truncation
or success-shaped partial report is returned.

The existing Git artifact runner can additionally retain SARIF with an explicit
`--sarif` flag. Defaults are unchanged. Renderer refusal writes
`review.sarif.error.txt`, records the failure in `run.json`, retains JSON/bundle
evidence and exits 2; it never writes diagnostic text as a `.sarif` document.

For independent validation, install the development-only validator and run:

```sh
python -m pip install jsonschema==4.26.0
moon run --deny-warn scripts/verify-sarif.mbtx _build/my-sarif
```

On Windows the script defaults to `py -3`; install using that interpreter or set
`NBREVIEW_SCHEMA_PYTHON` to the desired Python executable. `--portable`/`--native`
limit execution explicitly. The pinned jsonschema release retains a deprecated
CLI; orchestration is entirely `.mbtx`, with no authored Python code. UTF-8 mode
is explicit. The [unmodified official schema and license](../third_party/sarif/README.md)
are local resources, so validation requires no schema network fetch.

The verifier captures successful, blocked and mixed-error real-fixture batches,
checks full JSON evidence and replay, validates every emitted SARIF file against
the official schema, and requires a deliberately invalid version to fail validation.
It writes actual target artifacts and a final completion marker. CI executes it
on all four backends and three operating systems, uploading the artifacts.
