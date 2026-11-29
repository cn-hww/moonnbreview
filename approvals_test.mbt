///|
test "exact approvals retain evidence and recompute gate outcomes" {
  let old = notebook([cell("a")])
  let current = notebook([
    cell("a", source="reviewed", output={
      "output_type": "stream",
      "name": "stdout",
      "text": "reviewed output",
    }),
  ])
  let c = compare(old, current)
  let original = c.to_json()
  let bundle = c.to_bundle()
  let approvals = @review.ApprovalSet::capture(c)
  let review = approvals.evaluate(c)
  assert_eq(review.exit_code(), 0)
  assert_false(c.passes())
  assert_eq(c.to_json(), original)
  assert_eq(c.to_bundle(), bundle)
  guard @json.parse(review.to_json()) is Object(root) else {
    fail("expected approval report")
  }
  assert_eq(root["report"], @json.parse(original))
  assert_eq(root["pending"], Json::array([]))
  assert_eq(root["unused"], Json::array([]))
  assert_eq(
    @review.ApprovalSet::from_json(approvals.to_json())
    .evaluate(@review.Comparison::from_bundle(bundle))
    .to_json(),
    review.to_json(),
  )
}

///|
test "new and changed payloads cannot inherit an earlier approval" {
  let old = notebook([cell("a"), cell("b")])
  let baseline = compare(
    old,
    notebook([cell("a", source="approved"), cell("b")]),
  )
  let approvals = @review.ApprovalSet::capture(baseline)
  let extra = compare(
    old,
    notebook([cell("a", source="approved"), cell("b", source="new change")]),
  )
  let review = approvals.evaluate(extra)
  assert_eq(review.exit_code(), 1)
  guard @json.parse(review.to_json()) is Object(root) &&
    root["approved"] is Array(approved) &&
    root["pending"] is Array(pending) else {
    fail("missing decisions")
  }
  assert_eq(approved.length(), 1)
  assert_eq(pending.length(), 1)
  let changed = compare(
    old,
    notebook([cell("a", source="approved plus unreviewed"), cell("b")]),
  )
  assert_eq(approvals.evaluate(changed).exit_code(), 1)
  guard @json.parse(approvals.evaluate(changed).to_json())
    is Object(changed_root) else {
    fail("missing report")
  }
  assert_eq(changed_root["unused"], Json([0]))
  assert_eq(approvals.evaluate(compare(old, old)).exit_code(), 0)
  assert_eq(
    approvals
    .evaluate(extra, gate=@review.Gate::new(blocked=[@review.Output]))
    .exit_code(),
    0,
  )
}

///|
test "selection is copied sorted unique and restricted to active witnesses" {
  let c = compare(
    notebook([cell("a")]),
    notebook([cell("a", source="new", count=2)]),
    policy=@review.Policy::new(ignore_execution_counts=true),
  )
  let indices = [0]
  let approvals = @review.ApprovalSet::capture(c, indices=Some(indices))
  indices[0] = 100
  assert_eq(approvals.evaluate(c).exit_code(), 0)
  assert_eq(
    @review.ApprovalSet::capture(c, indices=Some([])).evaluate(c).exit_code(),
    1,
  )
  for invalid in [[-1], [1], [0, 0]] {
    assert_true(
      try {
        ignore(@review.ApprovalSet::capture(c, indices=Some(invalid)))
        false
      } catch {
        _ => true
      },
    )
  }
  let empty = compare(notebook([]), notebook([]))
  assert_eq(@review.ApprovalSet::capture(empty).evaluate(empty).exit_code(), 0)
  assert_eq(c.suppressed().length(), 1)
}

///|
test "base and noise policy are exact even when selected witnesses match" {
  let old = notebook([cell("a")])
  let c = compare(old, notebook([cell("a", source="reviewed")]))
  let approvals = @review.ApprovalSet::capture(c)
  let stale = compare(
    notebook([cell("a")], metadata={ "new base": true }),
    notebook([cell("a", source="reviewed")], metadata={ "new base": true }),
  )
  assert_true(
    try {
      ignore(approvals.evaluate(stale))
      false
    } catch {
      _ => true
    },
  )
  let changed_policy = compare(
    old,
    notebook([cell("a", source="reviewed")]),
    policy=@review.Policy::new(ignore_execution_counts=true),
  )
  assert_true(
    try {
      ignore(approvals.evaluate(changed_policy))
      false
    } catch {
      _ => true
    },
  )
  assert_eq(approvals.evaluate(c).exit_code(), 0)
}

///|
test "whole-file approvals never substitute absence with an empty notebook" {
  let document = @review.Document::parse(notebook([]))
  let added = @review.compare_files(None, Some(document))
  let approvals = @review.ApprovalSet::capture(added)
  assert_eq(
    @review.ApprovalSet::from_json(approvals.to_json())
    .evaluate(added)
    .exit_code(),
    0,
  )
  let other = @review.compare_files(
    None,
    Some(@review.Document::parse(notebook([cell("a")]))),
  )
  assert_eq(approvals.evaluate(other).exit_code(), 1)
  let deleted = @review.compare_files(Some(document), None)
  assert_true(
    try {
      ignore(approvals.evaluate(deleted))
      false
    } catch {
      _ => true
    },
  )
}

///|
test "strict import rejects tampering and never trusts a cached verdict" {
  let c = compare(notebook([cell("a")]), notebook([cell("a", source="new")]))
  let text = @review.ApprovalSet::capture(c).to_json()
  let mutations = [
    text.replace(old="\"selected\":[0]", new="\"selected\":[1]"),
    text.replace(old="\"selected\":[0]", new="\"selected\":[0,0]"),
    text.replace(old="\"selected\":[0]", new="\"selected\":[null]"),
    text.replace(old="\"selected\":[0]", new="\"selected\":[0.5]"),
    text.replace(
      old="\"selected\":[0]",
      new="\"selected\":[0],\"verdict\":true",
    ),
    text.replace(
      old="\"selected\":[0]",
      new="\"selected\":[0],\"\\u0073elected\":[]",
    ),
    text.replace(
      old="moonnbreview/approvals-1",
      new="moonnbreview/approvals-99",
    ),
    "{broken",
    " ".repeat(8000001),
  ]
  for invalid in mutations {
    assert_true(invalid != text)
    assert_true(
      try {
        ignore(@review.ApprovalSet::from_json(invalid))
        false
      } catch {
        _ => true
      },
    )
  }
  assert_eq(@review.ApprovalSet::from_json(text).to_json(), text)
}
