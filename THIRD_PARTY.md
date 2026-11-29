# Sources and licenses

The optional SARIF projection is authored here. It follows the
[OASIS SARIF 2.1.0 standard](https://docs.oasis-open.org/sarif/sarif/v2.1.0/os/sarif-v2.1.0-os.html)
and [GitHub's consumer documentation](https://docs.github.com/en/code-security/reference/code-scanning/sarif-files/sarif-support),
without copying their implementation, examples or tests. The unmodified official
schema used by development checks is separately licensed under upstream OASIS
License Terms/IPR policies; exact source, revision, hash and complete upstream
license are retained in [third_party/sarif](third_party/sarif/README.md).
The external development validator `jsonschema==4.26.0` is MIT; its CLI is invoked
without copying or bundling Python implementation. It is not a runtime dependency.

The project's implementation, tests and `.mbtx` automation are authored for this
repository under MIT. No upstream implementation or tests were copied.

Runtime dependencies:

| Dependency | License | Use |
| --- | --- | --- |
| [moonrockz/notebooks 0.11.0](https://github.com/moonrockz/moon-lander/tree/main/pkgs/notebooks) | Apache-2.0 | Notebook model, codec and immutable accessors |
| [moonbitlang/core](https://github.com/moonbitlang/core) | Apache-2.0 | Standard library, JSON, UTF-8, environment |
| [moonbitlang/x 0.5.5](https://github.com/moonbitlang/x) | Apache-2.0 | CLI filesystem adapter |
| [tc-adventureking/junit_delta 0.4.0](https://github.com/tc-adventureking/moon-junit-delta) | MIT AND Apache-2.0 | Optional Notebook-batch to JUnit projection; reuses generic construction, statistics and XML serialization |
| [Milky2018/xml 0.6.1](https://github.com/moonbit-community/xml-mbt) | Apache-2.0 | Transitive JUnit XML codec and parser |

The notebook module transitively uses moonrockz/ion 0.6.0, moonrockz/expect 0.6.1,
moonbit-community/toml 0.5.0 (Apache-2.0), bobzhang/lexer 0.3.0 (Apache-2.0),
and moonbit-community/yaml 0.0.8 (MIT). The CLI
and development scripts resolve additional transitive packages through the module
graph; `moon tree` shows the exact graph. Their license files remain in dependency
archives. `moonbitlang/async 0.22.4` (Apache-2.0) is used by development automation
and the optional Git snapshot/batch library/CLI; async source tests exercise its
runtime on Wasm, JS and native (the current runner skips async tests on Wasm-GC).
Git is an external process prerequisite,
not bundled source; command behavior references are linked in [Git workflow](docs/git.md).
Notebook discovery follows Git's documented `diff --name-status -z` framing,
with rename/external/text conversion disabled; no Git implementation was copied.
Dependencies are fetched by Moon and are not vendored into this repository.

Source hunk rendering reuses `moonbitlang/core/diff` (Apache-2.0) Myers and hunk
grouping APIs. Notebook-specific locations, budgets and presentation are authored
here; no generic diff implementation or upstream test was copied.

External fixture: Jupyter nbformat's `tests/test4.ipynb`, BSD-3-Clause, pinned to
`2b47b4bd5ed70799a2ea8fcf390fa680ee120910`. Full license and modification notes:
[fixtures/README.md](fixtures/README.md). Synthetic unit-test inputs are authored
here, not extracted from another test suite.

The extended [public corpus](fixtures/corpus/README.md) adds ten unchanged
nbformat test notebooks from the same pinned revision and two official Notebook
examples from `jupyter/notebook@5bc2024fa0453ef28039749e8ea036e0dcbb734f`,
all BSD-3-Clause. Full licenses, original links, exact file hashes and five
explicit preparation transformations are recorded there. No upstream test code
was copied. Acceptance source revisions are labeled simulations, not upstream
changes or executed Notebook results.

Design references: [nbdime](https://github.com/jupyter/nbdime) (BSD-3-Clause),
[Jupyter format specification](https://nbformat.readthedocs.io/en/latest/format_description.html),
and [RFC 6901](https://www.rfc-editor.org/rfc/rfc6901) JSON Pointer escaping.
These inform behavior and naming; no implementation or fixture was taken from
nbdime. GitHub Actions used by CI retain their own upstream licenses.

Exact approval workflows are informed by the approved/received review pattern in
[ApprovalTests.Python](https://github.com/approvals/ApprovalTests.Python) (Apache-2.0).
No implementation or tests were copied. This project binds Notebook witnesses to
their recomputed base/policy; it is not a port of a general snapshot test framework.

JUnit projection design references: [GitLab unit test reports](https://docs.gitlab.com/ci/testing/unit_test_reports/)
and [XML 1.0 character rules](https://www.w3.org/TR/xml/#charsets). No documentation,
implementation, schema or external test fixture from these references was copied.
The generic JUnit/XML code remains in the licensed dependency packages; this
repository adds only Notebook outcome/evidence mapping and its own integration tests.

Release verification invokes Python 3's existing
[standard-library ZIP CLI](https://docs.python.org/3/library/zipfile.html#command-line-interface)
as an external development tool for CRC testing and extraction. Python is under
the [PSF License Version 2](https://docs.python.org/3/license.html), with incorporated
component licenses documented by its distributors. No Python source, documentation
examples or tests were copied or bundled; all orchestration here remains `.mbtx`.
