///|
#derive(Debug, Eq)
pub suberror ExportError {
  Invalid(String)
}

///|
fn fields(value : Json) -> Map[String, Json] raise {
  guard value is Object(map) else {
    fail("expected internal Notebook report object")
  }
  map
}

///|
fn text(value : Json) -> String raise {
  guard value is String(s) else {
    fail("expected internal Notebook report string")
  }
  s
}

///|
fn array(value : Json) -> Array[Json] raise {
  guard value is Array(items) else {
    fail("expected internal Notebook report array")
  }
  items
}

///|
// Artifact URIs represent literal repository-relative paths. Do not reinterpret
// percent signs, backslashes, absolute paths or traversal as another artifact.
fn artifact_uri(path : String) -> String raise {
  guard !path.is_empty() &&
    !path.has_prefix("/") &&
    !path.contains("\\") &&
    !path.contains(":") else {
    fail(
      "SARIF requires literal repository-relative paths without drive/scheme/backslash",
    )
  }
  for segment in path.split("/") {
    guard segment != "" && segment != "." && segment != ".." else {
      fail("SARIF artifact path contains an empty or dot segment")
    }
  }
  let encoded = StringBuilder()
  let hex = "0123456789ABCDEF"
  for byte in @utf8.encode(path) {
    let n = byte.to_int()
    guard n >= 32 && n != 127 else {
      fail("SARIF artifact path contains a control character")
    }
    if (n >= 65 && n <= 90) ||
      (n >= 97 && n <= 122) ||
      (n >= 48 && n <= 57) ||
      n == 45 ||
      n == 46 ||
      n == 95 ||
      n == 126 ||
      n == 47 {
      encoded.write_char(n.unsafe_to_char())
    } else {
      encoded.write_char('%')
      encoded.write_char(hex[n >> 4].unsafe_to_char())
      encoded.write_char(hex[n & 15].unsafe_to_char())
    }
  }
  encoded.to_string()
}

///|
fn pair_uri(pair : Map[String, Json], old_side : Bool) -> String raise {
  let preferred = pair[if old_side { "old" } else { "new" }]
  let surviving = if preferred is Null {
    pair[if old_side { "new" } else { "old" }]
  } else {
    preferred
  }
  artifact_uri(text(surviving))
}

///|
fn location(uri : String, change : Map[String, Json]?) -> Json raise {
  let result : Map[String, Json] = {
    "physicalLocation": { "artifactLocation": { "uri": Json(uri) } },
  }
  if change is Some(change) {
    let cell = match change["cell_id"] {
      String(id) => "cell " + Json(id).stringify()
      Null => "notebook"
      _ => fail("invalid internal cell identity")
    }
    result["logicalLocations"] = Json([
      {
        "fullyQualifiedName": Json(cell + " " + text(change["path"])),
        "kind": "member",
      },
    ])
  }
  Json(result)
}

///|
fn rule_index(name : String, names : Array[String]) -> Int32 raise {
  for i, candidate in names {
    if candidate == name {
      return i
    }
  }
  fail("unknown internal Notebook category: " + name)
}

///|
fn append_result(results : Array[Json], result : Json) -> Unit raise {
  guard results.length() < 5000 else {
    fail("SARIF exceeds 5000 results; split the manifest or use complete JSON")
  }
  results.push(result)
}

///|
// Match the review library's deterministic sorted-key evidence encoding.
fn canonical(value : Json) -> String {
  match value {
    Object(map) => {
      let keys = map.keys().to_array()
      keys.sort()
      "{" +
      keys
      .map(key => Json(key).stringify() + ":" + canonical(map[key]))
      .join(",") +
      "}"
    }
    Array(items) => "[" + items.map(canonical).join(",") + "]"
    _ => value.stringify()
  }
}

///|
/// Project an immutable Notebook batch into SARIF 2.1.0. Every active/suppressed
/// witness and pair error is represented; complete original evidence is embedded
/// once in run properties and referenced by JSON Pointer from each result.
/// Gate-blocked changes are errors, permitted changes notes, suppressed changes
/// externally suppressed results. Invalid pairs are errors at the failing side.
/// Paths must be literal repository-relative names; file-level physical locations
/// and logical cell/pointer locations are emitted, never invented JSON line numbers.
/// Refuses >5000 results or >12M UTF-16 units instead of clipping evidence.
pub fn render(batch : @review.BatchReview) -> String raise ExportError {
  try {
    let original = @json.parse(
      batch.to_json(),
      max_nesting_depth=80,
      preserve_number_repr=true,
    )
    let root = fields(original)
    let entries = array(root["results"])
    let blocked = array(fields(root["gate"])["blocked"])
    let names = [
      "structure", "order", "source", "output", "attachment", "metadata", "execution_count",
      "extension", "input_error",
    ]
    let rules : Array[Json] = names.map(name => {
      "id": Json("notebook/" + name),
      "shortDescription": {
        "text": Json("Notebook " + name + " requires review"),
      },
    })
    let results : Array[Json] = []
    for i, entry in entries {
      let pair = fields(entry)
      // Validate both paths, even if one side is not the primary SARIF location.
      for key in ["old", "new"] {
        if pair[key] is String(path) {
          ignore(artifact_uri(path))
        }
      }
      if pair["status"] == Json("error") {
        let diagnostic = fields(pair["diagnostic"])
        let phase = text(diagnostic["phase"])
        append_result(results, {
          "ruleId": "notebook/input_error",
          "ruleIndex": 8,
          "kind": "fail",
          "level": "error",
          "message": {
            "text": Json("Notebook review input failed during " + phase),
          },
          "locations": Json([
            location(
              pair_uri(pair, phase == "read_old" || phase == "parse_old"),
              None,
            ),
          ]),
          "properties": {
            "pair_id": pair["id"],
            "phase": Json(phase),
            "evidencePointer": Json("/results/" + i.to_string() + "/diagnostic"),
          },
        })
      } else {
        let report = fields(pair["report"])
        for group in ["changes", "suppressed"] {
          for j, value in array(report[group]) {
            let change = fields(value)
            let name = text(change["kind"])
            let suppressed = group == "suppressed"
            let index = rule_index(name, names)
            guard index < 8 else {
              fail("input_error cannot be a change category")
            }
            let result : Map[String, Json] = {
              "ruleId": Json("notebook/" + name),
              "ruleIndex": Json(index),
              "kind": "review",
              "level": Json(
                if suppressed {
                  "none"
                } else if blocked.contains(Json(name)) {
                  "error"
                } else {
                  "note"
                },
              ),
              "message": {
                "text": Json(
                  "Notebook " +
                  name +
                  " change at " +
                  Json(text(change["path"])).stringify(),
                ),
              },
              "locations": Json([location(pair_uri(pair, false), Some(change))]),
              "properties": {
                "pair_id": pair["id"],
                "cell_id": change["cell_id"],
                "path": change["path"],
                "evidencePointer": Json(
                  "/results/" +
                  i.to_string() +
                  "/report/" +
                  group +
                  "/" +
                  j.to_string(),
                ),
              },
            }
            if suppressed {
              let suppression : Json = {
                "kind": "external",
                "status": "accepted",
                "justification": change["suppressed_by"],
              }
              result["suppressions"] = Json([suppression])
            }
            append_result(results, Json(result))
          }
        }
      }
    }
    let invocation : Json = {
      "executionSuccessful": Json(batch.exit_code() != 2),
      "exitCode": Json(batch.exit_code()),
    }
    let run : Json = {
      "tool": {
        "driver": {
          "name": "MoonNBReview",
          "semanticVersion": Json(@review.version()),
          "rules": Json(rules),
        },
      },
      "automationDetails": { "id": "moonnbreview/notebooks/" },
      "invocations": Json([invocation]),
      "results": Json(results),
      "properties": { "moonnbreviewReport": original },
    }
    let output : Json = {
      "$schema": "https://docs.oasis-open.org/sarif/sarif/v2.1.0/errata01/os/schemas/sarif-schema-2.1.0.json",
      "version": "2.1.0",
      "runs": Json([run]),
    }
    let result = canonical(output)
    guard result.length() <= 12000000 else {
      fail(
        "SARIF exceeds 12000000 UTF-16 units; split the manifest or use complete JSON",
      )
    }
    result
  } catch {
    e =>
      raise Invalid(
        "SARIF export refused: \{Repr(e)}; complete JSON remains available",
      )
  }
}
