#!/bin/bash
# Chạy lại mọi ví dụ của chương 2 và ghi kết quả vào ch02/ket-qua/.
# Dùng: source ../uniswap-tools/env.sh (từ thư mục sách), sau đó  cd code && ./ch02/chay.sh
set -e
cd "$(dirname "$0")/.."
K=ch02/ket-qua
forge build >/dev/null
# bỏ dòng thời gian chạy để kết quả giống nhau giữa các lần
forge test --match-path 'ch02/PoolV2.t.sol' -vv | grep -v -E '^(Ran [0-9]+ test suite|Suite result)' \
  | sed -E 's/ \(gas: [0-9]+\)//' > $K/pool-v2.txt
forge test --match-path 'ch02/NgoaiViV2.t.sol' -vv | grep -v -E '^(Ran [0-9]+ test|Suite result|No files changed|Compiling|Solc|Compiler)' \
  | sed -E 's/ \(gas: [0-9]+\)//' > $K/ngoai-vi-v2.txt
forge test --match-path 'ch02/PoolV2.t.sol' --match-test test_SwapQuaRouter -vvvv \
  | sed -n '/^Traces:/,/^Suite result/p' | grep -v '^Suite result' > $K/lan-theo-swap.txt
python ch02/so_bytecode.py > $K/so-bytecode.txt
python ch02/duong_cong.py > $K/duong-cong.txt
wc -l $K/*.txt
