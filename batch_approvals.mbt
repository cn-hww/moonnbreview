///|
/// Zero-based active witness indices within a pair identified by its manifest ID.
pub(all) struct ApprovalSelection {
  id : String
  indices : Array[Int32]
}

///|
/// Portable batch approvals retain a recomputable snapshot, never a trusted verdict.
pub struct BatchApprovalSet {
  priv snapshot : BatchReview
  priv selected : Array[ApprovalSelection]
}

///|
/// Full original batch evidence plus independently assessed per-pair decisions.
pub struct BatchApprovalReview {
  priv report : String
  priv code : Int32
}

///|
fn approval_batch_root(
  batch : BatchReview,
) -> Map[String, Json] raise ReviewError {
  object(
    @json.parse(
      batch.to_bundle(),
      max_nesting_depth=74,
      preserve_number_repr=true,
    ) catch {
      e => raise Invalid(e.to_string())
    },
  )
}

///|
fn approval_entry_identity(entry : Map[String, Json]) -> String {
  canonical({ "id": entry["id"], "old": entry["old"], "new": entry["new"] })
}

///|
/// Requires retained inputs. Default captures all active changes of successful
/// pairs; recorded failures remain in the snapshot and can never be approved.
/// Explicit selections must name successful pairs and valid unique indices.
pub fn BatchApprovalSet::capture(
  batch : BatchReview,
  selections~ : Array[ApprovalSelection]? = None,
) -> BatchApprovalSet raise ReviewError {
  let snapshot = BatchReview::from_bundle(batch.to_bundle())
  let root = approval_batch_root(snapshot)
  guard root["entries"] is Array(entries) else {
    raise Invalid("missing retained entries")
  }
  let pairs : Map[String, Map[String, Json]] = Map([])
  let defaults = []
  for entry in entries {
    let fields = object(entry)
    guard fields["id"] is String(id) else {
      raise Invalid("invalid retained pair ID")
    }
    pairs[id] = fields
    if fields.get("comparison") is Some(value) {
      let c = Comparison::from_bundle(canonical(value))
      defaults.push(ApprovalSelection::{
        id,
        indices: Array::makei(c.changes().length(), i => i),
      })
    }
  }
  let selected = match selections {
    None => defaults
    Some(items) =>
      items.map(item => ApprovalSelection::{
        id: item.id,
        indices: item.indices.copy(),
      })
  }
  guard selected.length() <= 64 else {
    raise Invalid("batch approvals permit at most 64 selections")
  }
  selected.sort_by((a, b) => a.id.compare(b.id))
  for i, selection in selected {
    guard i == 0 || selected[i - 1].id != selection.id else {
      raise Invalid(
        "duplicate approval pair ID: " + Json(selection.id).stringify(),
      )
    }
    guard pairs.get(selection.id) is Some(pair) else {
      raise Invalid(
        "unknown approval pair ID: " + Json(selection.id).stringify(),
      )
    }
    guard pair.get("comparison") is Some(value) else {
      raise Invalid(
        "cannot approve a failed pair: " + Json(selection.id).stringify(),
      )
    }
    let approval = ApprovalSet::capture(
      Comparison::from_bundle(canonical(value)),
      indices=Some(selection.indices),
    )
    selected[i] = { id: selection.id, indices: approval.selected.copy(), }
  }
  { snapshot, selected, }
}

///|
pub fn BatchApprovalSet::to_json(
  self : BatchApprovalSet,
) -> String raise ReviewError {
  let selected : Array[Json] = self.selected.map(item => {
    "id": Json(item.id),
    "indices": Json(item.indices),
  })
  let text = canonical({
    "format": "moonnbreview/batch-approvals-1",
    "batch": Json(approval_batch_root(self.snapshot)),
    "selected": Json(selected),
  })
  guard text.length() <= 8000000 else {
    raise Invalid("batch approvals exceed 8000000 UTF-16 units")
  }
  text
}

///|
/// Strictly import and recompute all retained comparisons and recorded failures.
pub fn BatchApprovalSet::from_json(
  text : String,
) -> BatchApprovalSet raise ReviewError {
  guard text.length() <= 8000000 else {
    raise Invalid("batch approvals exceed 8000000 UTF-16 units")
  }
  let raw = @json.parse(
    text,
    max_nesting_depth=78,
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  ) catch {
    e => raise Invalid(e.to_string())
  }
  validate_tree(raw, -14)
  let root = object(raw)
  guard root.length() == 3 &&
    root.get("format") == Some(Json("moonnbreview/batch-approvals-1")) &&
    root.contains("batch") &&
    root.get("selected") is Some(Array(items)) &&
    items.length() <= 64 else {
    raise Invalid(
      "expected batch-approvals-1 fields format, batch, selected only",
    )
  }
  let selections = items.map(item => {
    let fields = object(item)
    guard fields.length() == 2 &&
      fields.get("id") is Some(String(id)) &&
      fields.get("indices") is Some(Array(indices)) &&
      indices.length() <= 50000 else {
      raise Invalid("expected selection fields id and indices only")
    }
    ApprovalSelection::{ id, indices: approval_indices(indices), }
  })
  BatchApprovalSet::capture(
    BatchReview::from_bundle(canonical(root["batch"])),
    selections=Some(selections),
  )
}

///|
/// Match by exact manifest ID and both literal paths, independently of pair
/// order. Each selected pair also requires its exact normalized base and policy.
/// Current recorded errors and stale selected contexts are per-pair errors;
/// later pairs still run. New/unselected pairs receive no approvals. Requires
/// retained inputs. Gate defaults to the current bundle's gate, with explicit
/// overrides allowed. Errors (2) take precedence over pending blocked changes (1).
pub fn BatchApprovalSet::evaluate(
  self : BatchApprovalSet,
  current : BatchReview,
  gate~ : Gate? = None,
) -> BatchApprovalReview raise ReviewError {
  let root = approval_batch_root(current)
  let original = @json.parse(
    current.to_json(),
    max_nesting_depth=80,
    preserve_number_repr=true,
  ) catch {
    e => raise Invalid(e.to_string())
  }
  let assessed_gate = match gate {
    Some(gate) => gate
    None => Gate::from_json(canonical(root["gate"]))
  }
  guard root["entries"] is Array(entries) &&
    approval_batch_root(self.snapshot)["entries"] is Array(captured) else {
    raise Invalid("missing retained entries")
  }
  let baseline : Map[String, Map[String, Json]] = Map([])
  for value in captured {
    let entry = object(value)
    guard entry["id"] is String(id) else { raise Invalid("invalid pair ID") }
    baseline[id] = entry
  }
  let selected : Map[String, Array[Int32]] = Map([])
  for item in self.selected {
    selected[item.id] = item.indices
  }
  let seen : Map[String, Bool] = Map([])
  let results : Array[Json] = []
  let mut passed = 0
  let mut blocked = 0
  let mut failed = 0
  for i, value in entries {
    let entry = object(value)
    guard entry["id"] is String(id) else { raise Invalid("invalid pair ID") }
    seen[id] = true
    let row : Map[String, Json] = {
      "id": entry["id"],
      "old": entry["old"],
      "new": entry["new"],
      "evidencePointer": Json("/report/results/" + i.to_string()),
    }
    if entry.get("diagnostic") is Some(diagnostic) {
      row["status"] = Json("error")
      row["diagnostic"] = diagnostic
      failed += 1
    } else {
      try {
        let comparison = Comparison::from_bundle(canonical(entry["comparison"]))
        let approval = match selected.get(id) {
          Some(indices) => {
            let saved = baseline[id]
            guard approval_entry_identity(saved) ==
              approval_entry_identity(entry) else {
              raise Invalid(
                "approved pair paths changed; recapture the explicit file context",
              )
            }
            ApprovalSet::capture(
              Comparison::from_bundle(canonical(saved["comparison"])),
              indices=Some(indices),
            )
          }
          None => ApprovalSet::capture(comparison, indices=Some([]))
        }
        let assessed = approval.evaluate(comparison, gate=assessed_gate)
        let detail = object(
          @json.parse(
            assessed.to_json(),
            max_nesting_depth=74,
            preserve_number_repr=true,
          ) catch {
            e => raise Invalid(e.to_string())
          },
        )
        // The complete report is already retained once in the outer envelope.
        ignore(detail.remove("report"))
        row["assessment"] = Json(detail)
        if assessed.exit_code() == 0 {
          row["status"] = Json("passed")
          passed += 1
        } else {
          row["status"] = Json("blocked")
          blocked += 1
        }
      } catch {
        e => {
          row["status"] = Json("error")
          row["diagnostic"] = {
            "phase": "approval",
            "message": Json("\{Repr(e)}"),
          }
          failed += 1
        }
      }
    }
    results.push(Json(row))
  }
  let unused = self.selected
    .filter(item => !seen.contains(item.id))
    .map(item => item.id)
  let code = if failed > 0 { 2 } else if blocked > 0 { 1 } else { 0 }
  let report = canonical({
    "format": "moonnbreview/batch-approval-review-1",
    "report": original,
    "gate": checked_json(assessed_gate.to_json()),
    "results": Json(results),
    "unused_pairs": Json(unused),
    "summary": {
      "total": Json(results.length()),
      "passed": Json(passed),
      "blocked": Json(blocked),
      "failed": Json(failed),
    },
    "exit_code": Json(code),
  })
  guard report.length() <= 8000000 else {
    raise Invalid("batch approval review exceeds 8000000 UTF-16 units")
  }
  { report, code, }
}

///|
pub fn BatchApprovalReview::to_json(self : BatchApprovalReview) -> String {
  self.report
}

///|
pub fn BatchApprovalReview::exit_code(self : BatchApprovalReview) -> Int32 {
  self.code
}
