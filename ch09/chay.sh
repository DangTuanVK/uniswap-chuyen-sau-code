#!/bin/bash
# Chạy lại mọi ví dụ của chương 9 và ghi kết quả vào ch09/ket-qua/.
# Dùng: source ../uniswap-tools/env.sh (từ thư mục sách), sau đó  cd code && ./ch09/chay.sh
set -e
cd "$(dirname "$0")/.."
K=ch09/ket-qua
./tao-remapping.sh >/dev/null
forge build >/dev/null 2>&1
forge test --match-path 'ch09/PeripheryV4.t.sol' -vv | grep -v -E '^(Ran [0-9]+ test suite|Suite result)' \
  | sed -E 's/ \((gas|runs): [^)]*\)//' > $K/periphery-v4.txt
forge test --match-path 'ch09/PeripheryV4.t.sol' --match-test test_LanTheo -vvvv \
  | sed -n '/^Traces:/,/^Suite result/p' | grep -v '^Suite result' > $K/lan-theo-mint-v4.txt
forge test --match-path 'ch09/NgoaiViV4.t.sol' -vv | grep -v -E '^(Ran [0-9]+ test|Suite result|No files changed|Compiling|Solc|Compiler)' \
  | sed -E 's/ \((gas|runs): [^)]*\)//' > $K/ngoai-vi-v4.txt
python ch09/doi_chieu.py > $K/doi-chieu.txt
wc -l $K/*.txt
