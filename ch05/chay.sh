#!/bin/bash
# Chạy lại mọi ví dụ của chương 5 và ghi kết quả vào ch05/ket-qua/.
# Dùng: source ../uniswap-tools/env.sh (từ thư mục sách), sau đó  cd code && ./ch05/chay.sh
set -e
cd "$(dirname "$0")/.."
K=ch05/ket-qua
forge build >/dev/null 2>&1
forge test --match-path 'ch05/ViTheV3.t.sol' -vv | grep -v -E '^(Ran [0-9]+ test suite|Suite result)' \
  | sed -E 's/ \((gas|runs): [^)]*\)//' > $K/vi-the-v3.txt
forge test --match-path 'ch05/ViTheV3.t.sol' --match-test test_LanTheoMint -vvvv \
  | sed -n '/^Traces:/,/^Suite result/p' | grep -v '^Suite result' > $K/lan-theo-mint.txt
forge test --match-path 'ch05/KhoiTao.t.sol' -vv | grep -v -E '^(Ran [0-9]+ test|Suite result|No files changed|Compiling|Solc|Compiler)' \
  | sed -E 's/ \((gas|runs): [^)]*\)//' > $K/khoi-tao.txt
python ch05/doi_chieu.py > $K/doi-chieu.txt
wc -l $K/*.txt
