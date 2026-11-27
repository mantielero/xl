//! Write one configurable dataset with rust_xlsxwriter.

use rust_xlsxwriter::{ExcelDateTime, Format, Workbook, XlsxError};
use std::env;

const COLS: u16 = 10;

fn main() -> Result<(), XlsxError> {
    let mut args = env::args().skip(1);
    let kind = args
        .next()
        .expect("usage: write_rust_xlsxwriter numbers|strings|dates FILE.xlsx [ROWS]");
    let path = args.next().expect("missing output path");
    let rows: u32 = args
        .next()
        .map(|value| value.parse().expect("rows must be an integer"))
        .unwrap_or(1_000_000);

    let mut workbook = Workbook::new();
    let worksheet = workbook.add_worksheet();

    match kind.as_str() {
        "numbers" => {
            for row in 0..rows {
                for col in 0..COLS {
                    worksheet.write(row, col, (row as f64) * (COLS as f64) + (col as f64))?;
                }
            }
        }
        "strings" => {
            for row in 0..rows {
                for col in 0..COLS {
                    worksheet.write(row, col, format!("value-{row:07}-{col}"))?;
                }
            }
        }
        "dates" => {
            let format = Format::new().set_num_format("yyyy-mm-dd hh:mm:ss");
            for row in 0..rows {
                for col in 0..COLS {
                    let serial = 40000.0 + (row as f64) + (col as f64) / (COLS as f64);
                    let datetime = ExcelDateTime::from_serial_datetime(serial)?;
                    worksheet.write_with_format(row, col, &datetime, &format)?;
                }
            }
        }
        other => panic!("unknown dataset: {other}"),
    }

    workbook.save(path)
}
