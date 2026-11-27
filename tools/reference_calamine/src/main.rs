//! Dump cell values from an XLSX file with calamine for differential tests.
//!
//! The JSON output is consumed by `tools/generate_reference.py`. Only cell
//! values are emitted: formatting and formula attributes are out of scope for
//! this Phase 0 task.

use calamine::{open_workbook, Data, Reader, Xlsx};
use serde_json::{json, Map, Value};

fn cell_name(row: usize, col: usize) -> String {
    let mut name = String::new();
    let mut remaining = col + 1;
    while remaining > 0 {
        remaining -= 1;
        name.insert(0, (b'A' + (remaining % 26) as u8) as char);
        remaining /= 26;
    }
    name.push_str(&(row + 1).to_string());
    name
}

fn datetime_text(datetime: &calamine::ExcelDateTime) -> String {
    let (year, month, day, hour, minute, second, milli) =
        datetime.to_ymd_hms_milli();
    if milli == 0 {
        format!(
            "{year:04}-{month:02}-{day:02}T{hour:02}:{minute:02}:{second:02}"
        )
    } else {
        format!(
            "{year:04}-{month:02}-{day:02}T{hour:02}:{minute:02}:{second:02}.{milli:03}"
        )
    }
}

fn normalize(data: &Data) -> Value {
    match data {
        Data::Int(value) => json!({
            "kind": "number",
            "text": value.to_string(),
            "number": *value as f64
        }),
        Data::Float(value) => json!({
            "kind": "number",
            "text": value.to_string(),
            "number": value
        }),
        Data::String(value) => json!({"kind": "string", "text": value}),
        Data::Bool(value) => json!({
            "kind": "boolean",
            "text": if *value { "TRUE" } else { "FALSE" }
        }),
        Data::DateTime(value) => json!({
            "kind": "date",
            "text": datetime_text(value),
            "number": value.as_f64()
        }),
        Data::DateTimeIso(value) => json!({"kind": "dateIso", "text": value}),
        Data::DurationIso(value) => json!({"kind": "durationIso", "text": value}),
        Data::Error(value) => json!({"kind": "error", "text": value.to_string()}),
        Data::Empty => json!({"kind": "empty", "text": ""}),
    }
}

fn dump(path: &str) -> Value {
    let mut workbook: Xlsx<_> = match open_workbook(path) {
        Ok(workbook) => workbook,
        Err(error) => {
            return json!({
                "tool": {"name": "calamine", "version": "0.38.0"},
                "error": error.to_string(),
                "sheets": []
            })
        }
    };

    let mut sheets = Vec::new();
    for name in workbook.sheet_names() {
        let range = match workbook.worksheet_range(&name) {
            Ok(range) => range,
            Err(error) => {
                sheets.push(json!({"name": name, "error": error.to_string()}));
                continue;
            }
        };

        let mut cells = Map::new();
        let (start_row, start_col) = range.start().unwrap_or((0, 0));
        for (row, col, data) in range.used_cells() {
            let value = normalize(data);
            if value["kind"] == "empty" {
                continue;
            }
            let cell = cell_name(start_row as usize + row, start_col as usize + col);
            cells.insert(cell, value);
        }

        sheets.push(json!({
            "name": name,
            "cells": cells,
            "start": range.start(),
            "end": range.end()
        }));
    }

    json!({
        "tool": {"name": "calamine", "version": "0.38.0"},
        "sheets": sheets
    })
}

fn main() {
    let path = std::env::args().nth(1).expect("usage: reference-calamine FILE.xlsx");
    println!("{}", dump(&path));
}
