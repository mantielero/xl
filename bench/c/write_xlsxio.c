/* Write one configurable dataset with xlsxio in streaming mode. */

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "xlsxio_write.h"

#define COLS 10

int main(int argc, char** argv) {
    if (argc != 3 && argc != 4) {
        fprintf(stderr,
                "usage: write_xlsxio numbers|strings|dates FILE.xlsx [ROWS]\n");
        return 2;
    }
    const char* kind = argv[1];
    uint32_t rows = argc == 4 ? (uint32_t)strtoul(argv[3], NULL, 10) : 1000000;
    xlsxiowriter handle = xlsxiowrite_open(argv[2], "Sheet1");
    if (handle == NULL) {
        fprintf(stderr, "cannot create workbook\n");
        return 1;
    }
    xlsxiowrite_set_detection_rows(handle, 0);

    char value[32];
    for (uint32_t row = 0; row < rows; row++) {
        for (uint8_t col = 0; col < COLS; col++) {
            if (strcmp(kind, "strings") == 0) {
                snprintf(value, sizeof(value), "value-%07u-%u", row, col);
                xlsxiowrite_add_cell_string(handle, value);
            } else if (strcmp(kind, "dates") == 0) {
                xlsxiowrite_add_cell_datetime(
                    handle,
                    (time_t)((40000.0 + (double)row + (double)col / COLS - 25569.0) * 86400.0));
            } else if (strcmp(kind, "numbers") == 0) {
                xlsxiowrite_add_cell_float(
                    handle, (double)row * COLS + col);
            } else {
                fprintf(stderr, "unknown dataset: %s\n", kind);
                xlsxiowrite_close(handle);
                return 2;
            }
        }
        xlsxiowrite_next_row(handle);
    }

    return xlsxiowrite_close(handle) == 0 ? 0 : 1;
}
