#!/bin/bash
# Phụ lục D: các lệnh git và grep dùng để đọc kho mã, chạy trên code-uniswap/ (chỉ đọc).
# Dùng: cd code && ./pld/doc-kho.sh > pld/ket-qua/doc-kho.txt
cd "$(dirname "$0")/../../code-uniswap"
echo '$ grep -rn "function swap(" --include=*.sol v2-core/contracts v3-core/contracts v4-core/src | grep -v interfaces'
grep -rn "function swap(" --include=*.sol v2-core/contracts v3-core/contracts v4-core/src | grep -v interfaces
echo
echo '$ git -C v3-core log --format="%h %ad %s" --date=short -S"<= balance0(), 'IIA'" -- contracts/UniswapV3Pool.sol'
git -C v3-core log --format='%h %ad %s' --date=short -S"<= balance0(), 'IIA'" -- contracts/UniswapV3Pool.sol | cat
echo
echo '$ git -C v2-core blame -L 180,182 --date=short contracts/UniswapV2Pair.sol'
git -C v2-core blame -L 180,182 --date=short contracts/UniswapV2Pair.sol | sed -E 's/\([^0-9]*([0-9]{4}-[0-9]{2}-[0-9]{2}) +([0-9]+)\)/(\1 \2)/' | cut -c1-150
echo
echo '$ git -C v4-core diff --stat b619b671 v4.0.0 -- src | tail -1'
git -C v4-core diff --stat b619b671 v4.0.0 -- src | tail -1
echo
echo '$ cast sig "swap(uint256,uint256,address,bytes)"'
cast sig "swap(uint256,uint256,address,bytes)"
echo '$ cast sig-event "Swap(address,uint256,uint256,uint256,uint256,address)"'
cast sig-event "Swap(address,uint256,uint256,uint256,uint256,address)"
echo '$ cast sig "CurrencyNotSettled()"'
cast sig "CurrencyNotSettled()"
echo '$ cast --to-base 79228162514264337593543950336 16   # sqrtPriceX96 của giá 1'
cast --to-base 79228162514264337593543950336 16
echo
echo '$ (cd v4-core && FOUNDRY_FFI=false forge test --match-contract SyncTest)'
( cd v4-core && FOUNDRY_FFI=false forge test --match-contract SyncTest 2>&1 | grep -E '^(Ran|\[PASS\]|\[FAIL|Suite)' | sed -E 's/ \((gas|runs): [^)]*\)//; s/; finished.*//; s/ in [0-9.]+(ms|s|µs) \([^)]*\)//' ; git restore snapshots 2>/dev/null )
