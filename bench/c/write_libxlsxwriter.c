/* Write one configurable dataset with libxlsxwriter. */

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include "xlsxwriter.h"

#define BENCH_COLS 10

int main(int argc, char** argv) {
    if (argc != 3 && argc != 4) {
        fprintf(stderr,
                "usage: write_libxlsxwriter numbers|strings|dates FILE.xlsx [ROWS]\n");
        return 2;
    }
    const char* kind = argv[1];
    uint32_t rows = argc == 4 ? (uint32_t)strtoul(argv[3], NULL, 10) : 1000000;
    lxw_workbook* workbook = workbook_new(argv[2]);
    lxw_worksheet* worksheet = workbook_add_worksheet(workbook, "Sheet1");

    if (strcmp(kind, "numbers") == 0) {
        for (uint32_t row = 0; row < rows; row++) {
            for (uint8_t col = 0; col < BENCH_COLS; col++) {
                worksheet_write_number(worksheet, row, col,
                                       (double)row * BENCH_COLS + col, NULL);
            }
        }
    } else if (strcmp(kind, "strings") == 0) {
        char value[32];
        for (uint32_t row = 0; row < rows; row++) {
            for (uint8_t col = 0; col < BENCH_COLS; col++) {
                snprintf(value, sizeof(value), "value-%07u-%u", row, col);
                worksheet_write_string(worksheet, row, col, value, NULL);
            }
        }
    } else if (strcmp(kind, "dates") == 0) {
        lxw_format* format = workbook_add_format(workbook);
        format_set_num_format(format, "yyyy-mm-dd hh:mm:ss");
        for (uint32_t row = 0; row < rows; row++) {
            for (uint8_t col = 0; col < BENCH_COLS; col++) {
                worksheet_write_number(worksheet, row, col,
                                       40000.0 + (double)row + (double)col / BENCH_COLS,
                                       format);
            }
        }
    } else {
        fprintf(stderr, "unknown dataset: %s\n", kind);
        workbook_close(workbook);
        return 2;
    }

    return workbook_close(workbook);
}
