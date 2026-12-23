// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {IUniswapV3Factory} from "v3-core/interfaces/IUniswapV3Factory.sol";
import {IUniswapV3Pool} from "v3-core/interfaces/IUniswapV3Pool.sol";
import {TokenThu} from "../TokenThu.sol";

// Dựng Uniswap v3 trên chuỗi thử của Foundry.
//
// Nhà máy và pool biên dịch từ code-uniswap/v3-core với thiết lập của kho (Solidity 0.7.6, tối ưu
// 800 lượt, không gắn mã băm metadata). Với thiết lập đó, mã khởi tạo của pool có đúng mã băm
// POOL_INIT_CODE_HASH ghi cứng trong v3-periphery, nên SwapRouter tính đúng địa chỉ pool.
abstract contract DungV3 is Test {
    uint160 internal constant Q96 = 2 ** 96;
    IUniswapV3Factory internal nhaMayV3;
    address internal wethV3;

    function _dungV3() internal {
        nhaMayV3 = IUniswapV3Factory(deployCode("UniswapV3Factory.sol:UniswapV3Factory"));
        wethV3 = deployCode("WETH9.sol:WETH9");
    }

    // Tạo hai token thử và pool của chúng ở mức phí cho trước, khởi tạo tại căn giá sqrtPriceX96.
    function _taoPoolV3(uint24 phi, uint160 sqrtPriceX96)
        internal
        returns (TokenThu t0, TokenThu t1, IUniswapV3Pool pool)
    {
        TokenThu x = new TokenThu("Token A", "A");
        TokenThu y = new TokenThu("Token B", "B");
        (t0, t1) = address(x) < address(y) ? (x, y) : (y, x);
        pool = IUniswapV3Pool(nhaMayV3.createPool(address(t0), address(t1), phi));
        pool.initialize(sqrtPriceX96);
    }

    // Nạp thanh khoản thẳng vào pool. Pool gọi ngược uniswapV3MintCallback của hợp đồng này để đòi token.
    function _napV3(IUniswapV3Pool pool, address chu, int24 tickDuoi, int24 tickTren, uint128 L)
        internal
        returns (uint256 a0, uint256 a1)
    {
        (a0, a1) = pool.mint(chu, tickDuoi, tickTren, L, abi.encode(pool.token0(), pool.token1()));
    }

    function uniswapV3MintCallback(uint256 no0, uint256 no1, bytes calldata data) external {
        (address t0, address t1) = abi.decode(data, (address, address));
        if (no0 > 0) TokenThu(t0).duc(msg.sender, no0);
        if (no1 > 0) TokenThu(t1).duc(msg.sender, no1);
    }
}
