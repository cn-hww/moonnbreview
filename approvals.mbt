///|
/// Exact approvals captured from a recomputable review bundle, bound to its
/// complete base document and policy. This is review data, not a signature.
pub struct ApprovalSet {
  priv snapshot : Comparison
  priv selected : Array[Int32]
}

///|
/// Complete evidence and an independently computed approval/gate decision.
pub struct ApprovalReview {
  priv report : String
  priv code : Int32
}

///|
/// Capture all active changes by default, or selected zero-based active indices.
/// Suppressed witnesses cannot be approved. Indices are unique, sorted and copied.
pub fn ApprovalSet::capture(
  comparison : Comparison,
  indices~ : Array[Int32]? = None,
) -> ApprovalSet raise ReviewError {
  ignore(comparison.to_bundle())
  let active = comparison.items.filter(c => c.suppressed_by is None)
  let selected = match indices {
    Some(items) => items.copy()
    None => Array::makei(active.length(), i => i)
  }
  guard selected.length() <= active.length() else {
    raise Invalid("approval indices exceed active change count")
  }
  selected.sort()
  for i, index in selected {
    guard index >= 0 && index < active.length() else {
      raise Invalid("approval index out of range: " + index.to_string())
    }
    guard i == 0 || selected[i - 1] != index else {
      raise Invalid("duplicate approval index: " + index.to_string())
    }
  }
  { snapshot: comparison, selected, }
}

///|
pub fn ApprovalSet::to_json(self : ApprovalSet) -> String raise ReviewError {
  let comparison = @json.parse(
    self.snapshot.to_bundle(),
    max_nesting_depth=68,
    preserve_number_repr=true,
  ) catch {
    e => raise Invalid(e.to_string())
  }
  let text = canonical({
    "format": "moonnbreview/approvals-1",
    "comparison": comparison,
    "selected": Json(self.selected),
  })
  guard text.length() <= 8000000 else {
    raise Invalid("approvals exceed 8000000 UTF-16 units; reduce the review")
  }
  text
}

///|
/// Strict import; replay the retained inputs, never trust cached change lists.
/// Unknown fields, duplicate JSON keys, invalid indices and oversize data refuse.
pub fn ApprovalSet::from_json(text : String) -> ApprovalSet raise ReviewError {
  guard text.length() <= 8000000 else {
    raise Invalid("approvals exceed 8000000 UTF-16 units")
  }
  let raw = @json.parse(
    text,
    max_nesting_depth=72,
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  ) catch {
    e => raise Invalid(e.to_string())
  }
  validate_tree(raw, -8)
  let fields = object(raw)
  guard fields.length() == 3 &&
    fields.get("format") == Some(Json("moonnbreview/approvals-1")) &&
    fields.contains("comparison") &&
    fields.get("selected") is Some(Array(values)) &&
    values.length() <= 50000 else {
    raise Invalid(
      "expected approvals-1 fields format, comparison, selected only",
    )
  }
  let indices = approval_indices(values)
  ApprovalSet::capture(
    Comparison::from_bundle(canonical(fields["comparison"])),
    indices=Some(indices),
  )
}

///|
fn approval_indices(values : Array[Json]) -> Array[Int32] raise ReviewError {
  values.mapi((i, value) => {
    guard value is Number(n, ..) && n >= 0 && n <= 49999 && n.floor() == n else {
      raise Invalid(
        "/selected/" + i.to_string() + ": expected active change index 0..49999",
      )
    }
    n.to_int()
  })
}

///|
fn approval_base(comparison : Comparison) -> String raise ReviewError {
  match comparison.old {
    None => "null"
    Some(document) => document.to_string()
  }
}

///|
/// Re-evaluate against the exact same base and noise policy. Approval requires
/// identical category, cell ID, pointer, before/after presence and complete values.
/// New/modified witnesses remain pending; stale approvals are reported as unused.
/// Original report evidence and the comparison's normal gate behavior are intact.
pub fn ApprovalSet::evaluate(
  self : ApprovalSet,
  comparison : Comparison,
  gate~ : Gate = Gate::{
    kinds: [
      Structure,
      Order,
      Source,
      Output,
      Attachment,
      Metadata,
      ExecutionCount,
      Extension,
    ],
  },
) -> ApprovalReview raise ReviewError {
  guard approval_base(self.snapshot) == approval_base(comparison) else {
    raise Invalid(
      "approval base is stale; review and recapture against the current base",
    )
  }
  guard self.snapshot.policy.to_json() == comparison.policy.to_json() else {
    raise Invalid(
      "approval policy differs; review and recapture with the current policy",
    )
  }
  let original = @json.parse(
    comparison.to_json(),
    max_nesting_depth=72,
    preserve_number_repr=true,
  ) catch {
    e => raise Invalid(e.to_string())
  }
  let captured = self.snapshot.items.filter(c => c.suppressed_by is None)
  let lookup : Map[String, Int32] = Map([])
  for index in self.selected {
    lookup[canonical(captured[index].json())] = index
  }
  let used : Map[Int32, Bool] = Map([])
  let approved : Array[Json] = []
  let pending : Array[Json] = []
  let active = comparison.items.filter(c => c.suppressed_by is None)
  let mut blocked = false
  for i, change in active {
    match lookup.get(canonical(change.json())) {
      Some(index) => {
        used[index] = true
        approved.push({ "change_index": Json(i), "approval_index": Json(index) })
      }
      None => {
        let blocks = gate.kinds.contains(change.kind)
        blocked = blocked || blocks
        pending.push({ "change_index": Json(i), "blocks": Json(blocks) })
      }
    }
  }
  let unused = self.selected.filter(index => !used.contains(index))
  let code = if blocked { 1 } else { 0 }
  let report = canonical({
    "format": "moonnbreview/approval-review-1",
    "report": original,
    "gate": checked_json(gate.to_json()),
    "approved": Json(approved),
    "pending": Json(pending),
    "unused": Json(unused),
    "exit_code": Json(code),
  })
  guard report.length() <= 8000000 else {
    raise Invalid(
      "approval review exceeds 8000000 UTF-16 units; use a smaller review",
    )
  }
  { report, code, }
}

///|
pub fn ApprovalReview::to_json(self : ApprovalReview) -> String {
  self.report
}

///|
/// 0: no unapproved blocked changes; 1: new or modified blocked evidence remains.
pub fn ApprovalReview::exit_code(self : ApprovalReview) -> Int32 {
  self.code
}
