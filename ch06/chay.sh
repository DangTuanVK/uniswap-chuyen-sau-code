#!/bin/bash
# Chạy lại mọi ví dụ của chương 6 và ghi kết quả vào ch06/ket-qua/.
# Dùng: source ../uniswap-tools/env.sh (từ thư mục sách), sau đó  cd code && ./ch06/chay.sh
# Tệp so-bytecode.txt cần mạng (đọc mã của PoolManager trên mainnet), chạy riêng:
#     python ch06/so_bytecode.py > ch06/ket-qua/so-bytecode.txt
set -e
cd "$(dirname "$0")/.."
K=ch06/ket-qua
forge build >/dev/null 2>&1
forge test --match-path 'ch06/KeToanV4.t.sol' -vv | grep -v -E '^(Ran [0-9]+ test suite|Suite result)' \
  | sed -E 's/ \((gas|runs): [^)]*\)//' > $K/ke-toan-v4.txt
forge test --match-path 'ch06/KeToanV4.t.sol' --match-test test_LanTheo -vvvv \
  | sed -n '/^Traces:/,/^Suite result/p' | grep -v '^Suite result' > $K/lan-theo-unlock.txt
python ch06/doi_chieu.py > $K/doi-chieu.txt
wc -l $K/*.txt
