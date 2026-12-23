// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {IUniswapV2Factory} from "v2-core/interfaces/IUniswapV2Factory.sol";
import {IUniswapV2Pair} from "v2-core/interfaces/IUniswapV2Pair.sol";
import {IUniswapV2Router02} from "v2-periphery/interfaces/IUniswapV2Router02.sol";
import {TokenThu} from "../TokenThu.sol";

// Dựng Uniswap v2 trên chuỗi thử của Foundry.
//
// Nhà máy (và pool do nhà máy tạo) nạp từ bản dựng chính thức của gói npm
// @uniswap/v2-core 1.0.1, lưu ở thuvien/v2/ban-dung/. Lý do: router tính địa chỉ pool
// bằng mã băm init code ghi cứng trong UniswapV2Library.pairFor, và chỉ bản dựng chính
// thức cho đúng mã băm đó (xem ch02/so_bytecode.py).
// Router và WETH9 biên dịch từ nguồn ở code-uniswap/v2-periphery.
abstract contract DungV2 is Test {
    IUniswapV2Factory internal nhaMay;
    IUniswapV2Router02 internal router;
    address internal weth;
    address internal constant NGUOI_DAT_PHI = address(0xFEE5);

    function _dungV2() internal {
        string memory json = vm.readFile("thuvien/v2/ban-dung/UniswapV2Factory.json");
        bytes memory ma = vm.parseBytes(string.concat("0x", vm.parseJsonString(json, ".evm.bytecode.object")));
        ma = abi.encodePacked(ma, abi.encode(NGUOI_DAT_PHI));
        address a;
        assembly {
            a := create(0, add(ma, 0x20), mload(ma))
        }
        require(a != address(0), "khong trien khai duoc nha may");
        nhaMay = IUniswapV2Factory(a);
        weth = deployCode("WETH9.sol:WETH9");
        router = IUniswapV2Router02(deployCode("UniswapV2Router02.sol:UniswapV2Router02", abi.encode(a, weth)));
    }

    /// Tạo hai token thử và pool của chúng. Trả về theo thứ tự token0 < token1 của pool.
    function _taoPool() internal returns (TokenThu t0, TokenThu t1, IUniswapV2Pair pool) {
        TokenThu x = new TokenThu("Token A", "A");
        TokenThu y = new TokenThu("Token B", "B");
        (t0, t1) = address(x) < address(y) ? (x, y) : (y, x);
        pool = IUniswapV2Pair(nhaMay.createPair(address(t0), address(t1)));
    }

    /// Nạp thanh khoản trực tiếp vào pool, không qua router: chuyển token rồi gọi mint.
    function _nap(IUniswapV2Pair pool, TokenThu t0, TokenThu t1, uint256 a0, uint256 a1, address nguoiNhan)
        internal
        returns (uint256 thanhKhoan)
    {
        t0.duc(address(pool), a0);
        t1.duc(address(pool), a1);
        thanhKhoan = pool.mint(nguoiNhan);
    }
}
