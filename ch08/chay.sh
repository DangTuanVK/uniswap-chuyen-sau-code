#!/bin/bash
# Chạy lại mọi ví dụ của chương 8 và ghi kết quả vào ch08/ket-qua/.
# Dùng: source ../uniswap-tools/env.sh (từ thư mục sách), sau đó  cd code && ./ch08/chay.sh
set -e
cd "$(dirname "$0")/.."
K=ch08/ket-qua
forge build >/dev/null 2>&1
forge test --match-path 'ch08/Hooks.t.sol' -vv | grep -v -E '^(Ran [0-9]+ test suite|Suite result)' \
  | sed -E 's/ \((gas|runs): [^)]*\)//' > $K/hooks.txt
forge test --match-path 'ch08/Hooks.t.sol' --match-test test_LanTheo -vvvv \
  | sed -n '/^Traces:/,/^Suite result/p' | grep -v '^Suite result' > $K/lan-theo-hook.txt
python ch08/doi_chieu.py > $K/doi-chieu.txt
wc -l $K/*.txt
