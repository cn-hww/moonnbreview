///|
fn notebook(
  source~ : String = "old",
  count~ : Int32 = 1,
  metadata~ : Json = {},
) -> String {
  let code : Json = {
    "cell_type": "code",
    "id": "cell-a",
    "metadata": {},
    "source": Json(source),
    "execution_count": Json(count),
    "outputs": [],
  }
  (
    {
      "nbformat": 4,
      "nbformat_minor": 5,
      "metadata": metadata,
      "cells": Json([code]),
    } : Json).stringify()
}

///|
fn batch(
  old : String,
  new : String,
  policy~ : @review.Policy = @review.Policy::new(),
  gate~ : @review.Gate = @review.Gate::new(),
  path~ : String = "notebooks/lesson.ipynb",
) -> @review.BatchReview raise {
  @review.FileManifest::new([
    { id: "lesson", old_path: Some(path), new_path: Some(path), },
  ]).review_sides(_ => old, _ => new, policy~, gate~, retain_inputs=true)
}

///|
fn object(value : Json) -> Map[String, Json] raise {
  guard value is Object(map) else { fail("expected object") }
  map
}

///|
fn run(report : String) -> Map[String, Json] raise {
  guard object(
      @json.parse(report, max_nesting_depth=80, preserve_number_repr=true),
    )["runs"]
    is Array(runs) &&
    runs.length() == 1 else {
    fail("expected one SARIF run")
  }
  object(runs[0])
}

///|
fn results(report : String) -> Array[Json] raise {
  guard run(report)["results"] is Array(values) else {
    fail("expected results")
  }
  values
}

///|
fn uri(result : Json) -> Json raise {
  guard object(result)["locations"] is Array(locations) else {
    fail("expected location")
  }
  object(object(object(locations[0])["physicalLocation"])["artifactLocation"])["uri"]
}

///|
test "SARIF keeps complete evidence gate levels suppression and offline replay" {
  let b = batch(
    notebook(),
    notebook(source="new", count=2),
    policy=@review.Policy::new(ignore_execution_counts=true),
  )
  let original = b.to_json()
  let output = @sarif.render(b)
  let r = run(output)
  assert_eq(
    object(r["properties"])["moonnbreviewReport"],
    @json.parse(original),
  )
  let values = results(output)
  assert_eq(values.length(), 2)
  assert_eq(object(values[0])["level"], Json("error"))
  assert_eq(object(values[1])["level"], Json("none"))
  guard object(values[1])["suppressions"] is Array(suppressions) else {
    fail("missing suppression")
  }
  assert_eq(object(suppressions[0])["kind"], Json("external"))
  assert_eq(
    object(object(values[0])["properties"])["evidencePointer"],
    Json("/results/0/report/changes/0"),
  )
  assert_eq(
    output,
    @sarif.render(@review.BatchReview::from_bundle(b.to_bundle())),
  )
  assert_eq(output, @sarif.render(b))
  assert_eq(b.to_json(), original)
  assert_eq(b.exit_code(), 1)
}

///|
test "permitted active evidence remains a note and empty batches remain explicit" {
  let b = batch(
    notebook(),
    notebook(source="new"),
    gate=@review.Gate::new(blocked=[]),
  )
  assert_eq(b.exit_code(), 0)
  assert_eq(object(results(@sarif.render(b))[0])["level"], Json("note"))
  let empty = @review.FileManifest::new([]).review(_ => notebook())
  assert_eq(results(@sarif.render(empty)).length(), 0)
}

///|
test "failed-side paths are correct and errors do not drop later successful pairs" {
  let b = @review.FileManifest::new([
    { id: "read", old_path: Some("old.ipynb"), new_path: Some("new.ipynb"), },
    {
      id: "parse",
      old_path: Some("base.ipynb"),
      new_path: Some("malformed.ipynb"),
    },
    {
      id: "valid",
      old_path: Some("base.ipynb"),
      new_path: Some("valid.ipynb"),
    },
  ]).review(path => {
    if path == "old.ipynb" {
      fail("simulated read failure")
    }
    if path == "malformed.ipynb" {
      "{broken"
    } else {
      notebook()
    }
  })
  let output = @sarif.render(b)
  let values = results(output)
  assert_eq(values.length(), 2)
  assert_eq(uri(values[0]), Json("old.ipynb"))
  assert_eq(uri(values[1]), Json("malformed.ipynb"))
  assert_eq(object(values[0])["ruleId"], Json("notebook/input_error"))
  guard run(output)["invocations"] is Array(invocations) else {
    fail("missing invocation")
  }
  assert_eq(object(invocations[0])["executionSuccessful"], Json(false))
  assert_eq(
    object(run(output)["properties"])["moonnbreviewReport"],
    @json.parse(b.to_json()),
  )
}

///|
test "addition deletion Unicode and literal URI characters are preserved" {
  let b = @review.FileManifest::new([
    { id: "added", old_path: None, new_path: Some("raw/猫 #%.ipynb"), },
    { id: "deleted", old_path: Some("old/lesson?.ipynb"), new_path: None, },
  ]).review(_ => notebook())
  let values = results(@sarif.render(b))
  assert_eq(uri(values[0]), Json("raw/%E7%8C%AB%20%23%25.ipynb"))
  assert_eq(uri(values[1]), Json("old/lesson%3F.ipynb"))
  guard object(values[0])["locations"] is Array(locations) else {
    fail("missing locations")
  }
  assert_false(
    object(object(locations[0])["physicalLocation"]).contains("region"),
  )
}

///|
test "unsafe artifact paths refuse without altering JSON and later export recovers" {
  for
    path in [
      "/absolute.ipynb", "C:/lesson.ipynb", "../x.ipynb", "a/../x.ipynb", "a\\b.ipynb",
      "./x.ipynb", "a//x.ipynb", "https://example.invalid/x",
    ] {
    let b = batch(notebook(), notebook(source="new"), path~)
    let json = b.to_json()
    assert_true(
      try {
        ignore(@sarif.render(b))
        false
      } catch {
        _ => true
      },
    )
    assert_eq(b.to_json(), json)
  }
  assert_eq(
    results(@sarif.render(batch(notebook(), notebook(source="new")))).length(),
    1,
  )
}

///|
test "controls and rich payloads remain literal JSON evidence" {
  let source = "😀\u{0001}\r\n<script>literal</script>"
  let b = batch(
    notebook(),
    notebook(source~, metadata={
      "application/json": {
        "null": Json::null(),
        "numeric": 12345,
        "unicode": "猫",
      },
    }),
  )
  let output = @sarif.render(b)
  assert_eq(
    object(run(output)["properties"])["moonnbreviewReport"],
    @json.parse(b.to_json()),
  )
  assert_true(output.contains("\\u0001"))
  assert_eq(b.exit_code(), 1)
}

///|
test "5000 results are complete and 5001 refuse instead of truncating" {
  let metadata : Map[String, Json] = Map([])
  for i in 0..<5000 {
    metadata["key-" + i.to_string()] = Json(i)
  }
  let boundary = batch(notebook(), notebook(metadata=Json(metadata)))
  assert_eq(results(@sarif.render(boundary)).length(), 5000)
  metadata["overflow"] = Json(1)
  let large = batch(notebook(), notebook(metadata=Json(metadata)))
  assert_true(
    try {
      ignore(@sarif.render(large))
      false
    } catch {
      _ => true
    },
  )
  assert_true(large.to_json().contains("overflow"))
}

///|
test "aggregate URI expansion refuses without returning partial SARIF" {
  let metadata : Map[String, Json] = Map([])
  for i in 0..<3500 {
    metadata["key-" + i.to_string()] = Json(i)
  }
  let b = batch(
    notebook(),
    notebook(metadata=Json(metadata)),
    path="a".repeat(4000) + ".ipynb",
  )
  assert_true(
    try {
      ignore(@sarif.render(b))
      false
    } catch {
      _ => true
    },
  )
  assert_true(b.to_json().length() > 0)
}
