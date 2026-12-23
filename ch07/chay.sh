#!/bin/bash
# Chạy lại mọi ví dụ của chương 7 và ghi kết quả vào ch07/ket-qua/.
# Dùng: source ../uniswap-tools/env.sh (từ thư mục sách), sau đó  cd code && ./ch07/chay.sh
set -e
cd "$(dirname "$0")/.."
K=ch07/ket-qua
forge build >/dev/null 2>&1
forge test --match-path 'ch07/PoolV4.t.sol' -vv | grep -v -E '^(Ran [0-9]+ test suite|Suite result)' \
  | sed -E 's/ \((gas|runs): [^)]*\)//' > $K/pool-v4.txt
forge test --match-path 'ch07/PoolV4.t.sol' --match-test test_GasV4 -vvvv \
  | sed -n '/^Traces:/,/^Suite result/p' | grep -v '^Suite result' > $K/lan-theo-swap-v4.txt
python ch07/doi_chieu.py > $K/doi-chieu.txt
wc -l $K/*.txt
