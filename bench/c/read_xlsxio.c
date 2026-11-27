/* Read every cell of a workbook with xlsxio and print a small checksum. */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "xlsxio_read.h"

int main(int argc, char** argv) {
    if (argc != 2) {
        fprintf(stderr, "usage: read_xlsxio FILE.xlsx\n");
        return 2;
    }

    xlsxioreader reader = xlsxioread_open(argv[1]);
    if (reader == NULL) {
        fprintf(stderr, "cannot open workbook\n");
        return 1;
    }

    xlsxioreadersheet sheet = xlsxioread_sheet_open(
        reader, NULL, XLSXIOREAD_SKIP_ALL_EMPTY);
    if (sheet == NULL) {
        fprintf(stderr, "cannot open first sheet\n");
        xlsxioread_close(reader);
        return 1;
    }

    uint64_t count = 0;
    uint64_t text_length = 0;
    char* value = NULL;
    while (xlsxioread_sheet_next_row(sheet)) {
        while ((value = xlsxioread_sheet_next_cell(sheet)) != NULL) {
            count++;
            text_length += strlen(value);
            xlsxioread_free(value);
        }
    }

    printf("count=%llu text_length=%llu\n",
           (unsigned long long)count, (unsigned long long)text_length);
    xlsxioread_sheet_close(sheet);
    xlsxioread_close(reader);
    return 0;
}
