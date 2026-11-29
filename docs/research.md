# Scope review, 2026-11-23

Independent value: turn Jupyter notebook changes into complete, cell-addressed
semantic review evidence with explicit noise policies and CI checks.

Reviewed sources: Mooncakes live `moon search` / `moon view`, GitHub repositories
and generated interfaces, official MoonBit docs, and the official
[ecosystem list](https://github.com/moonbitlang/awesome-moonbit).

Search terms: notebook, ipynb, notebook diff, nbdime, semantic diff, Myers Patience;
sql lineage, column lineage, SQLGlot; ssrf, DNS rebinding, private address, safe fetch.
Search ranking and unpublished repositories limit discovery. No uniqueness claim.

| Existing MoonBit project | Checked boundary | Decision |
| --- | --- | --- |
| [moonrockz/notebooks 0.11.0](https://mooncakes.io/docs/moonrockz/notebooks) | Parsing, immutable models, traversal, metadata and format conversion | Reuse; no competing codec |
| [core/diff](https://github.com/moonbitlang/core/tree/main/diff) | Generic sequence edits and hunks | No generic diff API added |
| [moon-diff 0.2.3](https://github.com/yuzhiblue/moon-diff) | Text/JSON diff, patch and merge | Domain review is complementary; no generic patch engine |
| [markitdown](https://github.com/ZSeanYves/markitdown) | Notebook content extraction to Markdown | Does not define this comparison/policy workflow |
| [bobzhang/sqlglot](https://github.com/bobzhang/sqlglot.mbt/blob/main/src/lineage/pkg.generated.mbti) | lineage, lineage_all, Node traversal/HTML | Reject proposed SQL-lineage alternative due to overlap |
| [gaato/mttp](https://github.com/gaato/mttp/blob/main/SECURITY_CLASSES.md) | HTTP client; address policy/SSRF defense listed as planned gap | Defer safe-fetch alternative; integration and future-overlap risks |

Demand evidence queried on the review date via PyPI Stats `recent` API:

- [nbdime](https://pypistats.org/api/packages/nbdime/recent): last_month 223,670.
- [sqllineage](https://pypistats.org/api/packages/sqllineage/recent): 935,650.
- [safehttpx](https://pypistats.org/api/packages/safehttpx/recent): 4,929,958.

These are download events, including automated and transitive installs, not user
counts or evidence of MoonBit adoption. nbdime demonstrates an established
notebook-specific review problem; this project makes no originality or performance
claim and does not attempt full nbdime compatibility.

The 2026-11-24 CI export review found an existing generic
[junit_delta](https://mooncakes.io/docs/tc-adventureking/junit_delta) creation,
editing, merging and comparison API. The optional `moonnbreview/junit` adapter
reuses that library and its XML dependency. Its boundary is only a validated
Notebook `BatchReview` to testcase outcomes/configuration/evidence; no generic
JUnit model, parser, writer, editor or diff API is reimplemented or re-exported.
# Exact approvals extension (2026-11-29)

The approved/received workflow in [ApprovalTests.Python](https://github.com/approvals/ApprovalTests.Python)
is a reference for repeated review, not an implementation dependency. The new
boundary is exact Notebook change witnesses bound to the normalized base and
noise policy, followed by independent gate evaluation and retained full evidence.
Searches used `MoonBit notebook review approval baseline` and
`site:mooncakes.io MoonBit approval baseline snapshot`; results included metric
improvement and generic snapshot packages rather than this Notebook workflow.
Search coverage is incomplete; this is not a claim that no competing package
exists. No generic snapshot-testing framework or approval implementation was copied.

## SARIF interoperability extension (2026-11-29)

Search terms `site:mooncakes.io sarif MoonBit`, `MoonBit sarif library generic`
and the MoonBit community index found existing domain exporters including
[MoonSeal](https://github.com/liyun6666/moonseal), and published source for
[MoonHermetic](https://assets.mooncakes.io/assets/kobe108/moonhermetic%400.16.1/report.mbt.html)
and [RouteCheck](https://assets.mooncakes.io/assets/jiabin777on-hue/routecheck%400.2.0/report.mbt.html).
SARIF output is therefore not claimed as novel or ecosystem-unique. Those scopes
are supply-chain/environment/routes; this addition maps validated Notebook batch
gates, suppressions, side-specific errors, stable cell/pointer locations and full
retained evidence. It adds no generic SARIF model/import API and copies no exporter.
The OASIS schema independently checks the format. Search coverage remains incomplete.
