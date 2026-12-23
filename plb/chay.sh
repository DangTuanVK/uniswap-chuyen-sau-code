#!/bin/bash
# Chạy lại ví dụ của Phụ lục B (Solidity đủ dùng). Dùng: cd code && ./plb/chay.sh
set -e
cd "$(dirname "$0")/.."
forge test --match-path 'plb/CoBan.t.sol' -vv | grep -v -E '^(Ran|Suite|Compiling|Solc|Compiler|No files changed)' | sed -E 's/ \((gas|runs): [^)]*\)//' > plb/ket-qua/co-ban.txt
wc -l plb/ket-qua/co-ban.txt
