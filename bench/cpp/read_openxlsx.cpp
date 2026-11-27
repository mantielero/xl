// Read every cell of a workbook with OpenXLSX and print a small checksum.

#include <OpenXLSX.hpp>
#include <iostream>
#include <string>

using namespace OpenXLSX;

int main(int argc, char** argv) {
    if (argc != 2) {
        std::cerr << "usage: read_openxlsx FILE.xlsx\n";
        return 2;
    }

    XLDocument document;
    document.open(argv[1]);
    auto worksheet = document.workbook().worksheet(1);

    uint64_t count = 0;
    uint64_t text_length = 0;
    double number_sum = 0.0;

    for (auto& row : worksheet.rows()) {
        for (auto cell : row.cells()) {
            XLCellValue value = cell.value();
            switch (value.type()) {
                case XLValueType::Empty:
                    break;
                case XLValueType::Float:
                    count++;
                    number_sum += value.get<double>();
                    break;
                case XLValueType::Integer:
                    count++;
                    number_sum += static_cast<double>(value.get<int64_t>());
                    break;
                case XLValueType::String: {
                    count++;
                    std::string text = value.get<std::string>();
                    text_length += text.size();
                    break;
                }
                default:
                    count++;
                    break;
            }
        }
    }

    std::cout << "count=" << count << " number_sum=" << number_sum
              << " text_length=" << text_length << "\n";
    document.close();
    return 0;
}
