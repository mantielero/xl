//! Generate a workbook with several numeric worksheets for the parallel read
//! benchmark. Usage: generate_multisheet OUTPUT.xlsx [SHEETS] [ROWS].

use rust_xlsxwriter::{Workbook, XlsxError};
use std::env;

const COLS: u16 = 10;

fn main() -> Result<(), XlsxError> {
    let mut args = env::args().skip(1);
    let output = args
        .next()
        .expect("usage: generate_multisheet OUTPUT.xlsx [SHEETS] [ROWS]");
    let sheets: u16 = args
        .next()
        .unwrap_or_else(|| "4".to_string())
        .parse()
        .expect("sheets must be an integer");
    let rows: u32 = args
        .next()
        .unwrap_or_else(|| "50000".to_string())
        .parse()
        .expect("rows must be an integer");

    let mut workbook = Workbook::new();
    for sheet in 0..sheets {
        let worksheet = workbook.add_worksheet();
        worksheet.set_name(format!("Sheet{sheet}"))?;
        for row in 0..rows {
            for col in 0..COLS {
                worksheet.write(
                    row,
                    col,
                    (sheet as f64) * 1_000_000.0 + (row as f64) * (COLS as f64) + (col as f64),
                )?;
            }
        }
    }
    workbook.save(output)
}
