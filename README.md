# Mã ví dụ của sách "Uniswap chuyên sâu"

Mỗi chương có một thư mục `chNN/`; kết quả chạy lưu ở `chNN/ket-qua/`. Số liệu in trong sách lấy từ các tệp kết quả đó.

| Thư mục | Nội dung |
|---|---|
| `ch01/` đến `ch13/` | Chương trình ví dụ của từng chương (test Foundry và script Python) |
| `thuvien/` | Phần dùng chung: hợp đồng mẫu, token thử, hàm dựng pool |
| `phuluc/` | Script kiểm mã trích và sinh bảng tra (`nguonma.py`, `kiemtrich.py`, ...) |
| `VERSIONS.md` | Phiên bản các kho Uniswap mà sách dùng |

Trạng thái: đã có ví dụ của chương 1 đến 13 (`ch01/` đến `ch13/`) và của các phụ lục B, C, D, F (`plb/` đến `plf/`).

Hợp đồng do sách viết được biên dịch không kèm mã băm metadata (`bytecode_hash = "none"` trong `foundry.toml`), để địa chỉ CREATE2 và lượng gas của ví dụ không phụ thuộc máy biên dịch. Các cấu hình riêng cho mã Uniswap giữ đúng thiết lập của từng kho.

## Chạy lại

Cần Foundry 1.7.1 và Python 3.11. Các kho Uniswap được clone và checkout theo `VERSIONS.md` vào thư mục `../code-uniswap/` (cạnh thư mục này).

```bash
export FOUNDRY_FFI=false
./tao-remapping.sh     # một lần trên mỗi máy: sinh remappings.txt (đường dẫn tuyệt đối tới ../code-uniswap), cần cho chương 9 trở đi
./ch02/chay.sh        # chạy lại mọi ví dụ của chương 2, ghi vào ch02/ket-qua/ (gồm các hàm còn lại của router và hai thư viện ngoại vi)
./ch03/chay.sh        # chương 3: thư viện số học của v3-core và phép đối chiếu bằng Python
./ch04/chay.sh        # chương 4: lệnh đổi trên pool v3 và router thật, vết lời gọi, bản Python của vòng lặp; Quoter, multicall, TickLens
./ch05/chay.sh        # chương 5: phí của từng vị thế, oracle, flash, nhà máy, vị thế NFT; đối chiếu bằng Python; createAndInitializePoolIfNecessary
./ch06/chay.sh        # chương 6: PoolManager của v4, sổ nợ tạm, thanh toán, ERC-6909; so sánh với v3
./ch07/chay.sh        # chương 7: cùng một pool trên v3 và v4; phí giao thức, phí động, donate
./ch08/chay.sh        # chương 8: bảy hook của sách (chưa kiểm toán), tìm salt CREATE2, lỗi bọc ERC-7751
./ch09/chay.sh        # chương 9: PositionManager, V4Quoter, StateView thật và router tối thiểu của sách; tự mã hóa chuỗi hành động; permit của NFT, initializePool, điểm địa chỉ
./ch10/chay.sh        # chương 10: Permit2 và UniversalRouter thật; chữ ký EIP-712 tính tay, giao dịch qua v2, v3, v4, di chuyển vị thế
./ch11/chay.sh        # chương 11: năm reactor của UniswapX; ký và khớp lệnh Dutch, hợp đồng khớp mẫu qua pool v2
./ch12/chay.sh        # chương 12: tái hiện TOB-UNI-005 và lỗi UniswapX v1.0 (chỉ chuỗi cục bộ), invariant, TWAP, sandwich, Slither
./ch13/khao-sat.sh     # chương 13: commit đầu nhánh chính của các kho ở ../repos và phần mới so với mốc (chỉ đọc git)
./plb/chay.sh         # phụ lục B: mười phép thử về cú pháp Solidity
./plc/chay.sh         # phụ lục C: số dấu phẩy tĩnh, mulDiv với từ 8 bit
./pld/sua-thu.sh      # phụ lục D: sinh hai bản sao pool v2 vào pld/v2-sua/ (không đưa vào kho) và so sánh
./pld/doc-kho.sh > pld/ket-qua/doc-kho.txt   # phụ lục D: grep, git, cast trên ../code-uniswap
python plf/dia_chi.py # phụ lục F: địa chỉ triển khai từ ../repos, kiểm trên mainnet (cần mạng)
python ch01/doc_mainnet.py 26653900   # đọc mainnet qua RPC công khai (cần mạng); kết quả của sách ở ch01/ket-qua/mainnet.txt
```

`thuvien/v2/ban-dung/` chứa bản dựng chính thức của gói npm `@uniswap/v2-core` 1.0.1 (giấy phép GPL-3.0-or-later của kho gốc). Lý do dùng bản dựng thay vì tự biên dịch: xem `ch02/so_bytecode.py`.

Giấy phép: MIT (xem `LICENSE`). Mã trích từ các kho Uniswap giữ giấy phép gốc của từng kho.
