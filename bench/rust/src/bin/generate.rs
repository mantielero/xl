//! Generate the three benchmark workbooks with a configurable row count.

use rust_xlsxwriter::{ExcelDateTime, Format, Workbook, XlsxError};
use std::env;
use std::path::Path;

const COLS: u16 = 10;

fn string_for(row: u32, col: u16) -> String {
    format!("value-{row:07}-{col}")
}

fn generate(output_dir: &Path, rows: u32, suffix: &str) -> Result<(), XlsxError> {
    let numbers = output_dir.join(format!("numbers_{suffix}.xlsx"));
    let mut workbook = Workbook::new();
    let worksheet = workbook.add_worksheet();
    for row in 0..rows {
        for col in 0..COLS {
            let value = (row as f64) * (COLS as f64) + (col as f64);
            worksheet.write(row, col, value)?;
        }
    }
    workbook.save(numbers)?;

    let strings = output_dir.join(format!("strings_{suffix}.xlsx"));
    let mut workbook = Workbook::new();
    let worksheet = workbook.add_worksheet();
    for row in 0..rows {
        for col in 0..COLS {
            worksheet.write(row, col, string_for(row, col))?;
        }
    }
    workbook.save(strings)?;

    let dates = output_dir.join(format!("dates_{suffix}.xlsx"));
    let mut workbook = Workbook::new();
    let worksheet = workbook.add_worksheet();
    let format = Format::new().set_num_format("yyyy-mm-dd hh:mm:ss");
    for row in 0..rows {
        for col in 0..COLS {
            let serial = 40000.0 + (row as f64) + (col as f64) / (COLS as f64);
            let datetime = ExcelDateTime::from_serial_datetime(serial)?;
            worksheet.write_with_format(row, col, &datetime, &format)?;
        }
    }
    workbook.save(dates)?;
    Ok(())
}

fn main() -> Result<(), XlsxError> {
    let mut args = env::args().skip(1);
    let output_dir = args
        .next()
        .expect("usage: generate OUTPUT_DIR [LEVEL] [ROWS]");
    let suffix = args.next().unwrap_or_else(|| "1m".to_string());
    let rows = args
        .next()
        .map(|value| value.parse::<u32>().expect("rows must be an integer"))
        .unwrap_or(1_000_000);
    std::fs::create_dir_all(&output_dir).expect("cannot create output directory");
    generate(Path::new(&output_dir), rows, &suffix)
}
