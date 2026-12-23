#!/bin/bash
# Chạy lại mọi ví dụ của chương 4 và ghi kết quả vào ch04/ket-qua/.
# Dùng: source ../uniswap-tools/env.sh (từ thư mục sách), sau đó  cd code && ./ch04/chay.sh
set -e
cd "$(dirname "$0")/.."
K=ch04/ket-qua
forge build >/dev/null
forge test --match-path 'ch04/SwapV3.t.sol' -vv | grep -v -E '^(Ran [0-9]+ test suite|Suite result)' \
  | sed -E 's/ \((gas|runs): [^)]*\)//' > $K/swap-v3.txt
forge test --match-path 'ch04/SwapV3.t.sol' --match-test test_Doi100QuaRouter -vvvv \
  | sed -n '/^Traces:/,/^Suite result/p' | grep -v '^Suite result' > $K/lan-theo-swap.txt
forge test --match-path 'ch04/NgoaiViV3.t.sol' -vv | grep -v -E '^(Ran [0-9]+ test|Suite result|No files changed|Compiling|Solc|Compiler)' \
  | sed -E 's/ \((gas|runs): [^)]*\)//' > $K/ngoai-vi-v3.txt
python ch04/doi_chieu.py > $K/doi-chieu.txt
wc -l $K/*.txt
