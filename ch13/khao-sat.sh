#!/bin/bash
# Khảo sát các kho ở ĐẦU NHÁNH CHÍNH (repos/) cho chương 13: tính năng sau mốc của sách.
# Ghi commit, ngày, và danh sách tệp/hằng số mới. Số liệu trong chương 13 lấy từ đây, kèm ngày chạy.
# Dùng: cd code && ./ch13/khao-sat.sh   (repos/ là đầu nhánh chính, KHÁC code-uniswap/ là mốc của sách)
cd "$(dirname "$0")/../.."
R=repos
K=code/ch13/ket-qua
{
echo "Khảo sát repos/ (đầu nhánh chính). Ngày chạy: $(date +%Y-%m-%d)"
echo
echo "## Commit đầu nhánh chính của mỗi kho"
for r in v4-core v4-periphery universal-router UniswapX permit2 unichain-contracts; do
  printf "%-22s %s %s\n" "$r" "$(git -C $R/$r rev-parse --short HEAD)" "$(git -C $R/$r log -1 --format=%ad --date=short)"
done
echo
echo "## v4-periphery: tệp .sol MỚI so với mốc 4d85e047 (chỉ src/, lọc nhóm tính năng)"
git -C $R/v4-periphery diff --name-status 4d85e047 HEAD -- 'src/*.sol' 2>/dev/null | awk '$1=="A"{print $2}' | sed 's#src/##' | sort
echo
echo "## v4-periphery: hằng số hành động MỚI (Actions.sol và MarginActions.sol)"
grep -hoE 'constant [A-Z_0-9]+ = 0x[0-9a-fA-F]+' $R/v4-periphery/src/libraries/Actions.sol $R/v4-periphery/src/libraries/MarginActions.sol | sort -t= -k2
echo
echo "## universal-router: lệnh MỚI so với mốc (Commands.sol ở repos/ so với code-uniswap/)"
diff <(grep -oE 'constant [A-Z_0-9]+ = 0x[0-9a-fA-F]+' code-uniswap/universal-router/contracts/libraries/Commands.sol) \
     <(grep -oE 'constant [A-Z_0-9]+ = 0x[0-9a-fA-F]+' $R/universal-router/contracts/libraries/Commands.sol) | grep '^>' | sed 's/^> //'
echo
echo "## UniswapX: reactor MỚI so với mốc v2.1.0"
diff <(ls code-uniswap/UniswapX/src/reactors) <(ls $R/UniswapX/src/reactors) | grep '^>' | sed 's/^> //'
echo
echo "## universal-router: thẻ phiên bản 2.x"
git -C $R/universal-router tag | grep -E '^2\.' | sort -V
} > $K/khao-sat.txt
wc -l $K/khao-sat.txt
