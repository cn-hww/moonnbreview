# Exact change approvals

A rerun may contain reviewed output changes while later edits still need a gate.
Category-wide suppression is too broad for that job. An approval records exact
active witnesses from a complete replay bundle and binds them to the complete
base notebook and noise policy. Later new or changed witnesses remain pending.

```sh
moon run cmd/main -- bundle fixtures/before.ipynb fixtures/after.ipynb --policy fixtures/policy.json > review.json
# Inspect the complete review before explicitly capturing approvals.
moon run cmd/main -- replay review.json --format markdown --source-hunks
moon run cmd/main -- approvals review.json > approvals.json
moon run cmd/main -- assess review.json approvals.json
```

`approvals BUNDLE --changes 0,2` selects zero-based indices in the active `changes`
array. Omission explicitly captures all active changes. Suppressed witnesses are
not selectable. `assess BUNDLE APPROVALS [--gate FILE]` returns JSON and exit 0
when no unapproved blocked change remains, 1 for pending blocked changes, or 2
for invalid input/stale base/changed noise policy. Existing `check`, `review`,
renderers and bundle replay retain their original behavior and exit semantics.

Library callers use `ApprovalSet::capture(comparison, indices=Some([0, 2]))`,
`to_json`, `from_json`, and `evaluate(current, gate=...)`. `ApprovalReview` exposes
`to_json` and `exit_code`. The versioned `approval-review-1` report embeds the
complete unchanged comparison report, the gate, approved/pending active indices,
unused captured indices and the recomputed exit code. No evidence is suppressed
or removed by approval. Nonblocking pending changes and unused approvals remain
visible; reverted changes do not require approval.

Matching includes category, stable cell ID, JSON Pointer, absent versus null,
and complete before/after payloads. Only the exact same normalized base and policy
may be evaluated. A new target notebook is allowed so that incremental changes
can be reviewed. Whole-file additions/deletions preserve explicit absence.
No fuzzy matching, numeric rounding, prefix approval or implicit ID repair occurs.

`approvals-1` retains a recomputable comparison bundle plus selected indices.
Import refuses unknown fields, duplicate keys, unsupported versions, duplicate /
invalid indices, invalid notebooks or inputs over 8M UTF-16 units. It never trusts
a saved verdict. Reports also refuse above 8M rather than clip payloads.

Approval files are review data, **not authentication or signatures**. Protect their
changes with your normal code review policy; do not treat an approval file from
an untrusted branch as independent reviewer authorization. This initial workflow
assesses one comparison bundle at a time, including bundles captured from Git.

`scripts/verify-approvals.mbtx TARGET` executes the real Jupyter fixture workflow,
selective/all approvals, new evidence, stale bases, changed policies, gate 0/1/2,
offline replay and recovery on each supported backend. Unit tests additionally
cover complete witness binding, absent-file distinctions and strict import.
