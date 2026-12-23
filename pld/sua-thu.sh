#!/bin/bash
# Phụ lục D: sửa thử một quy tắc của Uniswap v2 và quan sát hệ quả.
# Tạo hai bản sao của UniswapV2Pair.sol vào pld/v2-sua/ (thư mục này không đưa vào kho mã của sách,
# vì là mã của Uniswap theo giấy phép GPL-3.0):
#   PairGoc.sol  chỉ đổi tên hợp đồng và đường dẫn import
#   PairSua.sol  thêm một thay đổi: phí trong phép kiểm K đổi từ 3 phần nghìn thành 5 phần nghìn
# Dùng: cd code && ./pld/sua-thu.sh
set -e
cd "$(dirname "$0")/.."
G=../code-uniswap/v2-core/contracts/UniswapV2Pair.sol
D=pld/v2-sua
K=pld/ket-qua
mkdir -p $D
sed -e "s#'\./#'v2-core/#" -e 's/contract UniswapV2Pair is/contract UniswapV2PairGoc is/' $G > $D/PairGoc.sol
sed -e 's/UniswapV2PairGoc/UniswapV2PairSua/' -e 's/amount0In\.mul(3)/amount0In.mul(5)/' -e 's/amount1In\.mul(3)/amount1In.mul(5)/' $D/PairGoc.sol > $D/PairSua.sol
diff $D/PairGoc.sol $D/PairSua.sol > $K/ban-va.txt || true
./tao-remapping.sh >/dev/null
forge build >/dev/null 2>&1   # biên dịch cả hai bản sao (không tệp nào import chúng)
forge test --match-path 'pld/SuaThu.t.sol' -vv | grep -v -E '^(Ran|Suite|Compiling|Solc|Compiler|No files changed)' | sed -E 's/ \((gas|runs): [^)]*\)//' > $K/sua-thu.txt
forge test --match-path 'pld/SuaThu.t.sol' --match-test test_BanSua_BaoGiaCu -vvvv | sed -n '/^Traces:/,/^Suite result/p' | sed -E 's/\[[0-9]+\] //; s/; finished in .*//' > $K/vet.txt
forge inspect UniswapV2PairGoc storage-layout 2>/dev/null | awk -F'|' 'NF>6 && $2 !~ /Name/ {gsub(/ +/," ",$0); printf "%-22s o %-3s vi tri %-3s %2s byte  %s\n", $2, $4, $5, $6, $3}' | sed 's/ *$//' > $K/bo-tri-storage.txt
wc -l $K/*.txt
