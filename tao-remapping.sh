#!/bin/bash
# Sinh remappings.txt với đường dẫn tuyệt đối tới ../code-uniswap, cho các kho v4-periphery, permit2, universal-router và UniswapX.
#
# Vì sao cần: remapping tương đối có ".." trong foundry.toml khiến tệp được nhập qua remapping mang một
# tên nguồn khác với chính tệp đó khi được nhập bằng đường dẫn tương đối từ tệp bên cạnh; trình biên
# dịch khi đó thấy hai bản của cùng một kiểu (lỗi 2449 ở IPoolManager). Foundry tự dò được một số tiền
# tố với đường dẫn tuyệt đối (vd. v4-core/), nhưng không dò đúng @uniswap/v4-core/ và permit2/.
# Hai bản Permit2: universal-router và v4-periphery được viết trên bản cc56ad0f (có IPermit2.sol), nên
# tiền tố permit2/ trỏ tới submodule lib/permit2 của universal-router. Hợp đồng Permit2 mà các phép thử
# triển khai lấy từ bản đã triển khai cc306b60, qua tiền tố permit2-goc/ (xem thuvien/permit2/NapPermit2.sol).
# Tệp sinh ra chứa đường dẫn của máy đang chạy nên không đưa vào kho mã.
#
# Dùng: cd code && ./tao-remapping.sh   (các tệp chNN/chay.sh từ chương 9 tự gọi)
set -e
cd "$(dirname "$0")"
U="$(cd ../code-uniswap && pwd)"
cat > remappings.txt <<EOF
@uniswap/v4-core/=$U/v4-core/
permit2/=$U/universal-router/lib/permit2/
permit2-goc/=$U/permit2/
$U/v4-periphery/:@openzeppelin/contracts/=$U/v4-core/lib/openzeppelin-contracts/contracts/
$U/permit2/:solmate/=$U/permit2/lib/solmate/src/
universal-router/=$U/universal-router/contracts/
$U/universal-router/:@uniswap/v4-periphery/=$U/v4-periphery/
$U/universal-router/:@uniswap/v3-periphery/=$U/universal-router/lib/v3-periphery/
$U/universal-router/:@uniswap/v3-core/=$U/v3-core/
$U/universal-router/:@uniswap/v2-core/=$U/v2-core/
$U/universal-router/:solmate/=$U/v4-core/lib/solmate/
$U/universal-router/lib/v3-periphery/:@openzeppelin/contracts/=$U/v4-core/lib/openzeppelin-contracts/contracts/
uniswapx/=$U/UniswapX/src/
$U/UniswapX/:openzeppelin-contracts/=$U/UniswapX/lib/openzeppelin-contracts/contracts/
EOF
# Dự án riêng của chương 12 cho mã trước khi sửa (hai git worktree, xem VERSIONS.md)
if [ -d "$U/v3-core-tob005" ] && [ -d "$U/UniswapX-v1.0.0" ]; then
cat > ch12/cu/remappings.txt <<EOF
forge-std/=$U/v4-core/lib/forge-std/src/
v3-tob005/=$U/v3-core-tob005/contracts/
uniswapx-v1/=$U/UniswapX-v1.0.0/src/
permit2/=$U/universal-router/lib/permit2/
solmate/=$U/v4-core/lib/solmate/
openzeppelin-contracts/=$U/UniswapX/lib/openzeppelin-contracts/contracts/
sach-thuvien/=$(pwd)/thuvien/
EOF
fi
echo "da ghi remappings.txt ($(wc -l < remappings.txt) dong)"
