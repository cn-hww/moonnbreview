///|
fn approval_batch(
  ids : Array[String],
  sources : Map[String, String],
  base~ : String = "base",
  policy~ : @review.Policy = @review.Policy::new(),
) -> @review.BatchReview raise {
  let pairs = ids.map(id => @review.FilePair::{
    id,
    old_path: Some(id),
    new_path: Some(id),
  })
  @review.FileManifest::new(pairs).review_sides(
    _ => notebook([cell("cell", source=base)]),
    path => notebook([cell("cell", source=sources.get(path).unwrap_or(base))]),
    policy~,
    retain_inputs=true,
  )
}

///|
test "batch approvals bind pairs independently of order and retain original evidence" {
  let captured = approval_batch(["a", "b"], {
    "a": "reviewed A",
    "b": "reviewed B",
  })
  let baseline = @review.BatchApprovalSet::capture(captured)
  let current = approval_batch(["b", "a"], {
    "a": "reviewed A",
    "b": "reviewed B",
  })
  let original = current.to_json()
  let assessed = baseline.evaluate(current)
  assert_eq(assessed.exit_code(), 0)
  assert_eq(current.exit_code(), 1)
  guard @json.parse(assessed.to_json()) is Object(root) &&
    root["results"] is Array(results) &&
    results[0] is Object(first) else {
    fail("missing batch decisions")
  }
  assert_eq(first["id"], Json("b"))
  assert_eq(first["status"], Json("passed"))
  assert_eq(root["report"], @json.parse(original))
  assert_eq(
    @review.BatchApprovalSet::from_json(baseline.to_json())
    .evaluate(@review.BatchReview::from_bundle(current.to_bundle()))
    .to_json(),
    assessed.to_json(),
  )
  assert_eq(
    baseline.to_json(),
    @review.BatchApprovalSet::from_json(baseline.to_json()).to_json(),
  )
  assert_eq(current.to_json(), original)
}

///|
test "new pairs cannot borrow identical payload approvals and pending changes block" {
  let baseline = @review.BatchApprovalSet::capture(
    approval_batch(["a"], { "a": "reviewed" }),
  )
  let current = approval_batch(["a", "b"], { "a": "reviewed", "b": "reviewed" })
  assert_eq(baseline.evaluate(current).exit_code(), 1)
  assert_eq(
    baseline
    .evaluate(current, gate=Some(@review.Gate::new(blocked=[])))
    .exit_code(),
    0,
  )
  let changed = approval_batch(["a"], { "a": "reviewed plus new" })
  assert_eq(baseline.evaluate(changed).exit_code(), 1)
  let reverted = approval_batch(["a"], {})
  assert_eq(baseline.evaluate(reverted).exit_code(), 0)
}

///|
test "base policy and path mismatches are recoverable per-pair errors" {
  let baseline = @review.BatchApprovalSet::capture(
    approval_batch(["a", "b"], { "a": "A", "b": "B" }),
  )
  let stale = @review.FileManifest::new([
    { id: "a", old_path: Some("a"), new_path: Some("a"), },
    { id: "b", old_path: Some("b"), new_path: Some("b"), },
  ]).review_sides(
    path => {
      notebook([
        cell("cell", source=if path == "a" { "changed base" } else { "base" }),
      ])
    },
    path => notebook([cell("cell", source=if path == "a" { "A" } else { "B" })]),
    retain_inputs=true,
  )
  let review = baseline.evaluate(stale)
  assert_eq(review.exit_code(), 2)
  guard @json.parse(review.to_json()) is Object(root) &&
    root["results"] is Array(results) &&
    results[0] is Object(first) &&
    results[1] is Object(second) else {
    fail("missing continuation")
  }
  assert_eq(first["status"], Json("error"))
  assert_eq(second["status"], Json("passed"))
  let renamed = @review.FileManifest::new([
    { id: "a", old_path: Some("a"), new_path: Some("renamed"), },
  ]).review_sides(
    _ => notebook([cell("cell", source="base")]),
    _ => notebook([cell("cell", source="A")]),
    retain_inputs=true,
  )
  assert_eq(baseline.evaluate(renamed).exit_code(), 2)
  assert_eq(
    baseline
    .evaluate(
      approval_batch(
        ["a"],
        { "a": "A" },
        policy=@review.Policy::new(ignore_execution_counts=true),
      ),
    )
    .exit_code(),
    2,
  )
  assert_eq(
    baseline
    .evaluate(approval_batch(["a", "b"], { "a": "A", "b": "B" }))
    .exit_code(),
    0,
  )
}

///|
test "recorded input errors cannot be approved and do not hide later approved pairs" {
  let manifest = @review.FileManifest::new([
    { id: "bad", old_path: Some("bad"), new_path: Some("bad"), },
    { id: "good", old_path: Some("good"), new_path: Some("good"), },
  ])
  let batch = manifest.review_sides(
    path => {
      if path == "bad" {
        fail("simulated storage error")
      } else {
        notebook([cell("cell", source="base")])
      }
    },
    _ => notebook([cell("cell", source="reviewed")]),
    retain_inputs=true,
  )
  let approvals = @review.BatchApprovalSet::capture(batch)
  assert_eq(approvals.evaluate(batch).exit_code(), 2)
  guard @json.parse(approvals.evaluate(batch).to_json()) is Object(root) &&
    root["summary"] is Object(summary) else {
    fail("missing summary")
  }
  assert_eq(summary["failed"], Json(1))
  assert_eq(summary["passed"], Json(1))
  assert_true(
    try {
      ignore(
        @review.BatchApprovalSet::capture(
          batch,
          selections=Some([{ id: "bad", indices: [], }]),
        ),
      )
      false
    } catch {
      _ => true
    },
  )
  let recovered = approval_batch(["bad", "good"], {
    "bad": "reviewed",
    "good": "reviewed",
  })
  assert_eq(approvals.evaluate(recovered).exit_code(), 1)
}

///|
test "selection copies indices and rejects duplicate unknown failed or invalid entries" {
  let b = approval_batch(["a", "b"], { "a": "A", "b": "B" })
  let indices = [0]
  let items = [@review.ApprovalSelection::{ id: "a", indices, }]
  let captured = @review.BatchApprovalSet::capture(b, selections=Some(items))
  let encoded = captured.to_json()
  indices[0] = 99
  items.clear()
  assert_eq(captured.to_json(), encoded)
  assert_eq(captured.evaluate(b).exit_code(), 1)
  for
    invalid in [
      [@review.ApprovalSelection::{ id: "unknown", indices: [], }],
      [{ id: "a", indices: [1], }],
      [{ id: "a", indices: [0], }, { id: "a", indices: [0], }],
    ] {
    assert_true(
      try {
        ignore(@review.BatchApprovalSet::capture(b, selections=Some(invalid)))
        false
      } catch {
        _ => true
      },
    )
  }
}

///|
test "file presence empty batches and unused selected pairs remain explicit" {
  let b = @review.FileManifest::new([
    { id: "add", old_path: None, new_path: Some("new"), },
    { id: "delete", old_path: Some("old"), new_path: None, },
  ]).review(_ => notebook([]), retain_inputs=true)
  let baseline = @review.BatchApprovalSet::capture(b)
  assert_eq(
    @review.BatchApprovalSet::from_json(baseline.to_json())
    .evaluate(b)
    .exit_code(),
    0,
  )
  let empty = @review.FileManifest::new([]).review(
    _ => notebook([]),
    retain_inputs=true,
  )
  let assessed = baseline.evaluate(empty)
  assert_eq(assessed.exit_code(), 0)
  guard @json.parse(assessed.to_json()) is Object(root) else {
    fail("missing empty report")
  }
  assert_eq(root["unused_pairs"], Json(["add", "delete"]))
  assert_eq(
    @review.BatchApprovalSet::capture(empty).evaluate(empty).exit_code(),
    0,
  )
}

///|
test "strict batch approval import and missing retention refuse without cached verdicts" {
  let batch = approval_batch(["a"], { "a": "A" })
  let text = @review.BatchApprovalSet::capture(batch).to_json()
  for
    bad in [
      text.replace(
        old="moonnbreview/batch-approvals-1",
        new="moonnbreview/batch-approvals-99",
      ),
      text.replace(old="\"indices\":[0]", new="\"indices\":[0,0]"),
      text.replace(old="\"indices\":[0]", new="\"indices\":[0.5]"),
      text.replace(
        old="\"indices\":[0]",
        new="\"indices\":[0],\"verdict\":true",
      ),
      text.replace(
        old="\"indices\":[0]",
        new="\"indices\":[0],\"\\u0069ndices\":[]",
      ),
      "{broken",
      " ".repeat(8000001),
    ] {
    assert_true(bad != text)
    assert_true(
      try {
        ignore(@review.BatchApprovalSet::from_json(bad))
        false
      } catch {
        _ => true
      },
    )
  }
  let unretained = @review.FileManifest::new([]).review(_ => notebook([]))
  assert_true(
    try {
      ignore(@review.BatchApprovalSet::capture(unretained))
      false
    } catch {
      _ => true
    },
  )
  assert_true(
    try {
      ignore(@review.BatchApprovalSet::from_json(text).evaluate(unretained))
      false
    } catch {
      _ => true
    },
  )
  assert_eq(
    @review.BatchApprovalSet::from_json(text).evaluate(batch).exit_code(),
    0,
  )
}

///|
test "64 pair boundary remains complete and errors outrank pending decisions" {
  let ids = Array::makei(64, i => "pair-" + i.to_string())
  let sources : Map[String, String] = Map([])
  for id in ids {
    sources[id] = "reviewed"
  }
  let batch = approval_batch(ids, sources)
  let approvals = @review.BatchApprovalSet::capture(batch)
  assert_eq(approvals.evaluate(batch).exit_code(), 0)
  let too_many = Array::makei(65, i => @review.ApprovalSelection::{
    id: "pair-" + i.to_string(),
    indices: [],
  })
  assert_true(
    try {
      ignore(
        @review.BatchApprovalSet::capture(batch, selections=Some(too_many)),
      )
      false
    } catch {
      _ => true
    },
  )
  let changed = @review.FileManifest::new([
    { id: "pair-0", old_path: Some("pair-0"), new_path: Some("renamed"), },
    { id: "fresh", old_path: Some("fresh"), new_path: Some("fresh"), },
  ]).review_sides(
    _ => notebook([cell("cell", source="base")]),
    _ => notebook([cell("cell", source="pending")]),
    retain_inputs=true,
  )
  let review = approvals.evaluate(changed)
  assert_eq(review.exit_code(), 2)
  guard @json.parse(review.to_json()) is Object(root) &&
    root["summary"] is Object(summary) else {
    fail("missing priority summary")
  }
  assert_eq(summary["failed"], Json(1))
  assert_eq(summary["blocked"], Json(1))
}
