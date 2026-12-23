#!/bin/bash
# Chạy lại mọi ví dụ của chương 10 và ghi kết quả vào ch10/ket-qua/.
# Dùng: source ../uniswap-tools/env.sh (từ thư mục sách), sau đó  cd code && ./ch10/chay.sh
set -e
cd "$(dirname "$0")/.."
K=ch10/ket-qua
./tao-remapping.sh >/dev/null
forge build >/dev/null 2>&1
forge test --match-path 'ch10/UniversalRouter.t.sol' -vv | grep -v -E '^(Ran [0-9]+ test suite|Suite result)' \
  | sed -E 's/ \((gas|runs): [^)]*\)//' > $K/universal-router.txt
forge test --match-path 'ch10/UniversalRouter.t.sol' --match-test test_LanTheo -vvvv \
  | sed -n '/^Traces:/,/^Suite result/p' | grep -v '^Suite result' > $K/lan-theo-ba-chang.txt
python ch10/doi_chieu.py > $K/doi-chieu.txt
wc -l $K/*.txt
