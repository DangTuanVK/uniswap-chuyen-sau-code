// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {console2 as console} from "forge-std/console2.sol";

// Giao diện của các hợp đồng thử trong v3-core/contracts/test (biên dịch bằng Solidity 0.7.6).
interface ITickMath {
    function getSqrtRatioAtTick(int24 tick) external pure returns (uint160);
    function getTickAtSqrtRatio(uint160 sqrtPriceX96) external pure returns (int24);
    function getGasCostOfGetSqrtRatioAtTick(int24 tick) external view returns (uint256);
    function getGasCostOfGetTickAtSqrtRatio(uint160 sqrtPriceX96) external view returns (uint256);
    function MIN_SQRT_RATIO() external pure returns (uint160);
    function MAX_SQRT_RATIO() external pure returns (uint160);
}

interface ISqrtPriceMath {
    function getNextSqrtPriceFromInput(uint160 sqrtP, uint128 liquidity, uint256 amountIn, bool zeroForOne)
        external
        pure
        returns (uint160);
    function getNextSqrtPriceFromOutput(uint160 sqrtP, uint128 liquidity, uint256 amountOut, bool zeroForOne)
        external
        pure
        returns (uint160);
    function getAmount0Delta(uint160 sqrtLower, uint160 sqrtUpper, uint128 liquidity, bool roundUp)
        external
        pure
        returns (uint256);
    function getAmount1Delta(uint160 sqrtLower, uint160 sqrtUpper, uint128 liquidity, bool roundUp)
        external
        pure
        returns (uint256);
}

interface IFullMath {
    function mulDiv(uint256 x, uint256 y, uint256 z) external pure returns (uint256);
    function mulDivRoundingUp(uint256 x, uint256 y, uint256 z) external pure returns (uint256);
}

interface ILiquidityMath {
    function addDelta(uint128 x, int128 y) external pure returns (uint128);
}

// Ví dụ của chương 3: gọi thẳng các thư viện số học của v3-core.
// Chạy: forge test --match-path 'ch03/ToanV3.t.sol' -vv
contract ToanV3Test is Test {
    uint256 constant Q96 = 1 << 96;
    uint256 constant E18 = 1e18;
    ITickMath tm;
    ISqrtPriceMath spm;
    IFullMath fm;
    ILiquidityMath lm;

    function setUp() public {
        tm = ITickMath(deployCode("TickMathTest.sol:TickMathTest"));
        spm = ISqrtPriceMath(deployCode("SqrtPriceMathTest.sol:SqrtPriceMathTest"));
        fm = IFullMath(deployCode("FullMathTest.sol:FullMathTest"));
        lm = ILiquidityMath(deployCode("LiquidityMathTest.sol:LiquidityMathTest"));
        vm.label(address(tm), "TickMathTest");
        vm.label(address(spm), "SqrtPriceMathTest");
        vm.label(address(fm), "FullMathTest");
    }

    function _cacTick() internal pure returns (int24[17] memory t) {
        t = [
            int24(-887272), -500000, -100000, -27726, -13864, -1, 0, 1, 2, 60, 13863, 13864, 27726, 27727,
            100000, 500000, 887272
        ];
    }

    // 3.7.1 Giá căn bậc hai tại một lưới tick. Mỗi dòng: TICK <tick> <sqrtPriceX96> <gas>
    function test_TickSangGia() public view {
        int24[17] memory t = _cacTick();
        console.log("TICK_SANG_GIA");
        for (uint256 i = 0; i < t.length; i++) {
            console.log(
                string.concat(
                    "TICK ",
                    vm.toString(t[i]),
                    " ",
                    vm.toString(uint256(tm.getSqrtRatioAtTick(t[i]))),
                    " ",
                    vm.toString(tm.getGasCostOfGetSqrtRatioAtTick(t[i]))
                )
            );
        }
        console.log("MIN_SQRT_RATIO", uint256(tm.MIN_SQRT_RATIO()));
        console.log("MAX_SQRT_RATIO", uint256(tm.MAX_SQRT_RATIO()));
    }

    // 3.7.1 Chiều ngược: giá đúng tại tick trả về tick; giá nhỏ hơn 1 đơn vị trả về tick - 1.
    function test_GiaSangTick() public {
        int24[17] memory t = _cacTick();
        console.log("GIA_SANG_TICK");
        for (uint256 i = 1; i + 1 < t.length; i++) {
            uint160 s = tm.getSqrtRatioAtTick(t[i]);
            int24 dung = tm.getTickAtSqrtRatio(s);
            int24 duoi = tm.getTickAtSqrtRatio(s - 1);
            console.log(
                string.concat(
                    "NGUOC ",
                    vm.toString(t[i]),
                    " ",
                    vm.toString(dung),
                    " ",
                    vm.toString(duoi),
                    " ",
                    vm.toString(tm.getGasCostOfGetTickAtSqrtRatio(s))
                )
            );
            assertEq(dung, t[i]);
            assertEq(duoi, t[i] - 1);
        }
        // giá 4 (căn bằng 2) không nằm đúng trên một tick
        console.log("tick_cua_can_gia_2", vm.toString(tm.getTickAtSqrtRatio(uint160(2 * Q96))));
        uint160 lonNhat = tm.MAX_SQRT_RATIO();
        vm.expectRevert(bytes("R"));
        tm.getTickAtSqrtRatio(lonNhat);
        vm.expectRevert(bytes("T"));
        tm.getSqrtRatioAtTick(887273);
    }

    // Tính chất, kiểm bằng fuzz: tick -> giá -> tick trả về chính tick đó.
    function testFuzz_KhuHoi(int24 tick) public view {
        tick = int24(_bound(int256(tick), -887272, 887271));
        uint160 s = tm.getSqrtRatioAtTick(tick);
        assertEq(tm.getTickAtSqrtRatio(s), tick);
        assertLt(s, tm.getSqrtRatioAtTick(tick + 1));
    }

    // 3.7.2 mulDiv: tích trung gian vượt 256 bit. Mỗi dòng: MULDIV <a> <b> <d> <xuống> <lên>
    function test_MulDiv() public {
        uint256 M = type(uint256).max;
        uint256[3][6] memory c = [
            [uint256(7), 5, 3],
            [uint256(1) << 200, 1 << 100, 1 << 60],
            [M, M, M],
            [M, 3, 7],
            [2000 * E18 << 96, 2 * Q96, (2000 * E18 << 96) + 100 * E18 * 2 * Q96],
            [(uint256(1) << 255) + 12345, (1 << 200) + 678, (1 << 201) + 9]
        ];
        console.log("MULDIV");
        for (uint256 i = 0; i < c.length; i++) {
            console.log(
                string.concat(
                    "MULDIV ",
                    vm.toString(c[i][0]),
                    " ",
                    vm.toString(c[i][1]),
                    " ",
                    vm.toString(c[i][2]),
                    " ",
                    vm.toString(fm.mulDiv(c[i][0], c[i][1], c[i][2])),
                    " ",
                    vm.toString(fm.mulDivRoundingUp(c[i][0], c[i][1], c[i][2]))
                )
            );
        }
        // kết quả không vừa 256 bit: hủy
        vm.expectRevert();
        fm.mulDiv(M, M, M - 1);
        vm.expectRevert();
        fm.mulDiv(1, 1, 0);
    }

    // 3.7.3 Ví dụ xuyên suốt: giá 4 (căn 2), L = 2000, khoảng giá [1, 16] (căn từ 1 tới 4).
    function test_ViThe() public view {
        uint160 sP = uint160(2 * Q96);
        uint160 sA = uint160(1 * Q96);
        uint160 sB = uint160(4 * Q96);
        uint128 L = uint128(2000 * E18);
        console.log("VI_THE");
        console.log("amount0_len", spm.getAmount0Delta(sP, sB, L, true));
        console.log("amount0_xuong", spm.getAmount0Delta(sP, sB, L, false));
        console.log("amount1_len", spm.getAmount1Delta(sA, sP, L, true));
        console.log("amount1_xuong", spm.getAmount1Delta(sA, sP, L, false));
        // cùng vị thế, mép khoảng đặt tại tick 0 và tick 27726
        uint160 tA = tm.getSqrtRatioAtTick(0);
        uint160 tB = tm.getSqrtRatioAtTick(27726);
        console.log("sqrt_tick_0", uint256(tA));
        console.log("sqrt_tick_27726", uint256(tB));
        console.log("amount0_tick_len", spm.getAmount0Delta(sP, tB, L, true));
        console.log("amount1_tick_len", spm.getAmount1Delta(tA, sP, L, true));
    }

    // 3.7.3 Đổi 100 token0 trong vị thế đó, chưa tính phí.
    function test_Doi100() public view {
        uint160 sP = uint160(2 * Q96);
        uint128 L = uint128(2000 * E18);
        uint160 sQ = spm.getNextSqrtPriceFromInput(sP, L, 100 * E18, true);
        console.log("DOI_100");
        console.log("sqrt_gia_moi", uint256(sQ));
        console.log("token1_ra_xuong", spm.getAmount1Delta(sQ, sP, L, false));
        console.log("token0_vao_len", spm.getAmount0Delta(sQ, sP, L, true));
        console.log("tick_moi", vm.toString(tm.getTickAtSqrtRatio(sQ)));
        // chiều ngược: muốn rút đúng 363 token1 thì giá phải tới đâu, và cần bao nhiêu token0
        uint160 sR = spm.getNextSqrtPriceFromOutput(sP, L, 363 * E18, true);
        console.log("sqrt_gia_khi_rut_363", uint256(sR));
        console.log("token0_can_len", spm.getAmount0Delta(sR, sP, L, true));
    }

    // 3.7.4 Làm tròn trên số nhỏ: L = 10^6, giữa tick 0 và tick 1.
    function test_LamTron() public view {
        uint160 a = tm.getSqrtRatioAtTick(0);
        uint160 b = tm.getSqrtRatioAtTick(1);
        console.log("LAM_TRON");
        for (uint256 L = 1000; L <= 1000000; L *= 10) {
            console.log(
                string.concat(
                    "TRON ",
                    vm.toString(L),
                    " ",
                    vm.toString(spm.getAmount0Delta(a, b, uint128(L), false)),
                    " ",
                    vm.toString(spm.getAmount0Delta(a, b, uint128(L), true)),
                    " ",
                    vm.toString(spm.getAmount1Delta(a, b, uint128(L), false)),
                    " ",
                    vm.toString(spm.getAmount1Delta(a, b, uint128(L), true))
                )
            );
        }
    }

    // LiquidityMath.addDelta hủy khi tràn hoặc âm.
    function test_ThanhKhoan() public {
        assertEq(lm.addDelta(5, -3), 2);
        vm.expectRevert(bytes("LS"));
        lm.addDelta(5, -6);
        vm.expectRevert(bytes("LA"));
        lm.addDelta(type(uint128).max, 1);
    }
}
