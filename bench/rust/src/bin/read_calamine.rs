//! Read all cells of a workbook with calamine and print a small checksum.

use calamine::{open_workbook, Data, Reader, Xlsx};
use std::env;

fn main() {
    let path = env::args()
        .nth(1)
        .expect("usage: read_calamine FILE.xlsx");
    let mut workbook: Xlsx<_> = open_workbook(&path).expect("cannot open workbook");
    let mut count = 0u64;
    let mut number_sum = 0f64;
    let mut text_length = 0u64;
    let mut error_count = 0u64;

    for name in workbook.sheet_names() {
        let range = workbook
            .worksheet_range(&name)
            .unwrap_or_else(|error| panic!("cannot read sheet {name}: {error}"));
        for (_, _, data) in range.used_cells() {
            count += 1;
            match data {
                Data::Int(value) => number_sum += *value as f64,
                Data::Float(value) => number_sum += *value,
                Data::String(value) => text_length += value.len() as u64,
                Data::DateTime(value) => number_sum += value.as_f64(),
                Data::Error(_) => error_count += 1,
                Data::Bool(_) | Data::DateTimeIso(_) | Data::DurationIso(_) | Data::Empty => {}
            }
        }
    }

    println!("count={count} number_sum={number_sum:.6} text_length={text_length} errors={error_count}");
}
