// Write one configurable dataset with OpenXLSX.

#include <OpenXLSX.hpp>
#include <iostream>
#include <string>

using namespace OpenXLSX;

constexpr uint8_t COLS = 10;

int main(int argc, char** argv) {
    if (argc != 3 && argc != 4) {
        std::cerr << "usage: write_openxlsx numbers|strings|dates FILE.xlsx [ROWS]\n";
        return 2;
    }
    std::string kind = argv[1];
    uint32_t rows = argc == 4 ? std::stoul(argv[3]) : 1000000;

    XLDocument document;
    document.create(argv[2], XLForceOverwrite);
    auto worksheet = document.workbook().worksheet("Sheet1");

    for (auto& row : worksheet.rows(rows)) {
        uint8_t col = 0;
        for (auto cell : row.cells(COLS)) {
            if (kind == "strings") {
                cell.value() = "value-" + std::to_string(row.rowNumber() - 1) +
                               "-" + std::to_string(col);
            } else {
                // Dates are serial numbers here: OpenXLSX exposes dates as
                // doubles and the benchmark compares raw writing throughput.
                cell.value() = 40000.0 + static_cast<double>(row.rowNumber() - 1) +
                               static_cast<double>(col) / COLS;
            }
            col++;
        }
    }

    document.save();
    document.close();
    return 0;
}
