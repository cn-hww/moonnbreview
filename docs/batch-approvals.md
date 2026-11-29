# Exact approvals across Notebook batches

```sh
moon run cmd/batch -- bundle fixtures/manifest.json --policy fixtures/policy.json > batch.json
# Inspect the complete evidence before explicitly approving it.
moon run cmd/batch -- replay batch.json --format markdown --source-hunks
moon run cmd/batch -- approvals batch.json > batch-approvals.json
moon run cmd/batch -- assess batch.json batch-approvals.json
```

The same workflow accepts a batch bundle captured by `cmd/git-batch`. Assessment
is offline: it does not read working files, contact a server or trust saved verdicts.
`approvals` captures active witnesses of every successful pair; failed pairs remain
recorded errors and are never approved. Capture exits 0 for a valid error-free
snapshot, or 2 if it retains recorded input errors. `assess` exits 0 passed,
1 pending blocked changes, or 2 for any pair error. `--gate FILE` explicitly
overrides assessment categories without changing the original report or noise policy.

Library users call `BatchApprovalSet::capture(batch)` or select exact zero-based
active indices with `selections=Some([ApprovalSelection::{id:"lesson", indices:[0]}])`.
Both capture and evaluation require retained inputs (`retain_inputs=true`).
`BatchApprovalSet::from_json` replays the snapshot and validates selections.
`evaluate(current)` returns `BatchApprovalReview` with `to_json` and `exit_code`.
Selections and index arrays are defensively copied, sorted and unique.

An approval matches the exact manifest ID and both literal paths, then the exact
normalized base document, noise policy and complete change witness. Pair order may
change. New/unselected pairs receive no approvals. Selected path/base/policy
mismatches produce per-pair `approval` errors; later pairs continue. Recorded
read/parse errors always remain errors. Errors take precedence over blocked changes.
Unused selected pairs are reported, including when the current batch is empty.

Use stable explicit IDs and retain the captured manifest. Automatic Git discovery
uses ordinal IDs that can change when the selected file set changes; an approval
is deliberately not guessed across such changed contexts. Renames/new base commits
require a fresh review. This prevents an identical cell payload in another file
from borrowing an approval. Explicit additions/deletions retain absent-side semantics.

The `batch-approval-review-1` envelope embeds the complete unchanged batch report,
separate assessed results, the effective gate, summary and unused pair IDs. Each
row references its original evidence through `evidencePointer`; payloads are
retained once. The ordinary `BatchReview` gate and report remain unchanged.
Only the outer assessment's exit code represents approval-aware decisions.

`batch-approvals-1` contains the full retained snapshot and explicit selections.
Unknown fields, duplicate keys/IDs, invalid indices, approval of failed pairs,
unsupported versions, more than 64 pairs/selections and outputs above 8M UTF-16
units refuse. No partial success document or trimmed evidence is returned.
Approval files are review data, not authentication/signatures; protect them using
the repository's normal review policy. Existing report formats, SARIF/JUnit
projections and default gate behavior remain independent of this opt-in workflow.
