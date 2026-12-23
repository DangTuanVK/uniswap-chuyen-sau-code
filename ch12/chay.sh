#!/bin/bash
# Chạy lại mọi ví dụ của chương 12 và ghi kết quả vào ch12/ket-qua/.
# Dùng: source ../uniswap-tools/env.sh (từ thư mục sách), sau đó  cd code && ./ch12/chay.sh
set -e
cd "$(dirname "$0")/.."
K=ch12/ket-qua
./tao-remapping.sh >/dev/null
forge build >/dev/null 2>&1
# Phần "sau khi sửa" và các minh họa chạy trên dự án chính
forge test --match-path 'ch12/KiemToan.t.sol' -vv | grep -v -E '^(Ran|Suite|Compiling|Solc|Compiler|No files changed)' | sed -E 's/ \((gas|runs): [^)]*\)//' > $K/kiem-toan.txt
forge test --match-path 'ch12/BatBien.t.sol' | grep -v -E '^(Compiling|Solc|Compiler|No files changed|Ran 1 test suite)' | grep -v -E '^[|╭╰+]' | sed -E 's/; finished in .*//; s/, reverts: [0-9]+//' > $K/bat-bien.txt   # số lần hủy và bảng lời gọi đổi nhẹ giữa các lần chạy nên không lưu
forge test --match-path 'ch12/BatBien.t.sol' --match-test test_ChiDoi -vv | grep -E 'CHI_DOI|so_lan|gia_tri' >> $K/bat-bien.txt
forge test --match-path 'ch12/Token.t.sol' -vv | grep -v -E '^(Ran|Suite|Compiling|Solc|Compiler|No files changed)' | sed -E 's/ \((gas|runs): [^)]*\)//' > $K/token.txt
forge test --match-path 'ch12/ThaoTung.t.sol' -vv | grep -v -E '^(Ran|Suite|Compiling|Solc|Compiler|No files changed)' | sed -E 's/ \((gas|runs): [^)]*\)//' > $K/thao-tung.txt
# Phần "trước khi sửa" chạy trên dự án mã cũ (hai git worktree, xem VERSIONS.md)
# hai bộ phép thử chạy lần lượt, để thứ tự trong tệp kết quả cố định
( cd ch12/cu && for t in KhopDoi TOB005; do forge test --match-path "test/$t.t.sol" -vv | grep -v -E '^(Ran|Suite|Compiling|Solc|Compiler|Warning|AST|No files changed)' | sed -E 's/ \((gas|runs): [^)]*\)//'; done ) > $K/truoc-khi-sua.txt
# Slither trên hợp đồng ví dụ có lỗi chủ ý (chạy forge clean; build lại main sau đó)
forge test --match-path 'ch12/slither/Reentrancy.t.sol' -vv | grep -v -E '^(Ran|Suite|Compiling|Solc|Compiler|No files changed)' | sed -E 's/ \((gas|runs): [^)]*\)//' > $K/reentrancy.txt
  slither ch12/slither/ViDuLoi.sol 2>&1 | grep -A3 '^Detector:' > $K/slither.txt || true
forge build >/dev/null 2>&1
python ch12/doi_chieu.py > $K/doi-chieu.txt
wc -l $K/*.txt
