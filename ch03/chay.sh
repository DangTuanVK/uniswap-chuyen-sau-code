#!/bin/bash
# Chạy lại mọi ví dụ của chương 3 và ghi kết quả vào ch03/ket-qua/.
# Dùng: source ../uniswap-tools/env.sh (từ thư mục sách), sau đó  cd code && ./ch03/chay.sh
set -e
cd "$(dirname "$0")/.."
K=ch03/ket-qua
forge build >/dev/null
forge test --match-path 'ch03/ToanV3.t.sol' -vv | grep -v -E '^(Ran [0-9]+ test suite|Suite result)' \
  | sed -E 's/ \((gas|runs): [^)]*\)//' > $K/toan-v3.txt
forge test --match-path 'ch03/ToanV3.t.sol' --match-test test_Doi100 -vvvv \
  | sed -n '/^Traces:/,/^Suite result/p' | grep -v '^Suite result' > $K/lan-theo-doi100.txt
python ch03/doi_chieu.py > $K/doi-chieu.txt
wc -l $K/*.txt
