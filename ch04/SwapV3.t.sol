// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;
pragma abicoder v2;

import {console2 as console} from "forge-std/console2.sol";
import {IUniswapV3Pool} from "v3-core/interfaces/IUniswapV3Pool.sol";
import {ISwapRouter} from "v3-periphery/interfaces/ISwapRouter.sol";
import {DungV3} from "../thuvien/v3/DungV3.sol";
import {TokenThu} from "../thuvien/TokenThu.sol";

interface ISwapMath {
    function computeSwapStep(uint160 sqrtP, uint160 sqrtPTarget, uint128 liquidity, int256 amountRemaining, uint24 feePips)
        external
        pure
        returns (uint160 sqrtQ, uint256 amountIn, uint256 amountOut, uint256 feeAmount);
}

interface ITickBitmap {
    function flipTick(int24 tick) external;
    function nextInitializedTickWithinOneWord(int24 tick, bool lte) external view returns (int24 next, bool initialized);
}

interface ITickMath {
    function getSqrtRatioAtTick(int24 tick) external pure returns (uint160);
}

// Ví dụ của chương 4: một pool v3 mức phí 0,3% với ba vị thế, và một lệnh đổi 100 A đi qua hai tick.
// Chạy: forge test --match-path 'ch04/SwapV3.t.sol' -vv
contract SwapV3Test is DungV3 {
    uint256 constant E18 = 1e18;
    uint24 constant PHI = 3000;
    TokenThu t0;
    TokenThu t1;
    IUniswapV3Pool pool;
    ISwapRouter router;
    ISwapMath sm;
    ITickMath tm;
    address alice = address(0xA11CE);
    address bob = address(0xB0B);
    address carol = address(0xCA401);
    address dave = address(0xDA7E);
    bool khongTra; // dùng cho test_KhongTra

    function setUp() public {
        _dungV3();
        (t0, t1, pool) = _taoPoolV3(PHI, 2 * Q96); // giá 4 token B cho 1 token A
        router = ISwapRouter(deployCode("SwapRouter.sol:SwapRouter", abi.encode(address(nhaMayV3), wethV3)));
        sm = ISwapMath(deployCode("SwapMathTest.sol:SwapMathTest"));
        tm = ITickMath(deployCode("TickMathTest.sol:TickMathTest"));
        // ba vị thế
        _napV3(pool, alice, 0, 27720, uint128(2000 * E18)); // rộng: giá từ 1 tới gần 16
        _napV3(pool, bob, 13800, 13920, uint128(10000 * E18)); // hẹp, chứa giá hiện tại
        _napV3(pool, carol, 13200, 13800, uint128(3000 * E18)); // ngay dưới vị thế của Bob
        vm.label(address(pool), "PoolV3");
        vm.label(address(router), "SwapRouter");
        vm.label(address(t0), "TokenA");
        vm.label(address(t1), "TokenB");
        vm.label(dave, "Dave");
        t0.duc(dave, 1000 * E18);
        vm.prank(dave);
        t0.approve(address(router), type(uint256).max);
    }

    function _inSlot0(string memory nhan) internal view {
        (uint160 s, int24 tick,,,,,) = pool.slot0();
        console.log(string.concat(nhan, " sqrtPriceX96 ", vm.toString(uint256(s)), " tick ", vm.toString(tick)));
        console.log(string.concat(nhan, " liquidity ", vm.toString(uint256(pool.liquidity()))));
    }

    // 4.9.1 Trạng thái sau khi nạp ba vị thế.
    function test_TrangThai() public view {
        console.log("TRANG_THAI");
        _inSlot0("ban_dau");
        int24[5] memory ts = [int24(0), 13200, 13800, 13920, 27720];
        for (uint256 i = 0; i < ts.length; i++) {
            (uint128 gross, int128 net,,,,,, bool init) = pool.ticks(ts[i]);
            console.log(
                string.concat(
                    "TICK ", vm.toString(ts[i]), " gross ", vm.toString(uint256(gross)), " net ", vm.toString(int256(net)),
                    " init ", init ? "1" : "0"
                )
            );
        }
        console.log("bitmap_tu_0", vm.toString(bytes32(pool.tickBitmap(0))));
        console.log("bitmap_tu_1", vm.toString(bytes32(pool.tickBitmap(1))));
        console.log("so_du_pool_A", t0.balanceOf(address(pool)));
        console.log("so_du_pool_B", t1.balanceOf(address(pool)));
        console.log("tickSpacing", vm.toString(pool.tickSpacing()));
    }

    function _doi(uint256 vao, uint160 gioiHan) internal returns (uint256 ra) {
        vm.prank(dave);
        ra = router.exactInputSingle(
            ISwapRouter.ExactInputSingleParams({
                tokenIn: address(t0),
                tokenOut: address(t1),
                fee: PHI,
                recipient: dave,
                deadline: block.timestamp,
                amountIn: vao,
                amountOutMinimum: 0,
                sqrtPriceLimitX96: gioiHan
            })
        );
    }

    // 4.9.2 Dave đổi 100 A lấy B qua SwapRouter. Lệnh đổi đi qua tick 13800 và tick 13200.
    function test_Doi100QuaRouter() public {
        uint256 ra = _doi(100 * E18, 0);
        console.log("DOI_100");
        console.log("token_B_nhan", ra);
        console.log("token_A_tra", 1000 * E18 - t0.balanceOf(dave));
        _inSlot0("sau");
        console.log("feeGrowthGlobal0X128", pool.feeGrowthGlobal0X128());
        console.log("feeGrowthGlobal1X128", pool.feeGrowthGlobal1X128());
        assertEq(uint256(pool.liquidity()), 2000 * E18);
    }

    // 4.9.2 Cùng lệnh đổi, tính từng bước bằng SwapMath.computeSwapStep của v3-core.
    // Đích và thanh khoản của mỗi bước lấy từ ba vị thế đã biết: 12000 tới tick 13800, 5000 tới tick 13200, 2000 tới tick 0.
    function test_TungBuoc() public {
        int24[3] memory dich = [int24(13800), 13200, 0];
        uint128[3] memory L = [uint128(12000 * E18), uint128(5000 * E18), uint128(2000 * E18)];
        uint160 s = 2 * Q96;
        int256 conLai = int256(100 * E18);
        uint256 tongRa;
        console.log("TUNG_BUOC");
        for (uint256 i = 0; i < 3 && conLai != 0; i++) {
            uint160 sDich = tm.getSqrtRatioAtTick(dich[i]);
            (uint160 sMoi, uint256 vao, uint256 ra, uint256 phi) = sm.computeSwapStep(s, sDich, L[i], conLai, PHI);
            console.log(
                string.concat(
                    "BUOC ", vm.toString(i + 1), " dich ", vm.toString(dich[i]), " sqrt_dich ", vm.toString(uint256(sDich)),
                    " sqrt_moi ", vm.toString(uint256(sMoi))
                )
            );
            console.log(
                string.concat("     vao ", vm.toString(vao), " phi ", vm.toString(phi), " ra ", vm.toString(ra), " cham_dich ", sMoi == sDich ? "1" : "0")
            );
            conLai -= int256(vao + phi);
            tongRa += ra;
            s = sMoi;
        }
        console.log("tong_ra", tongRa);
        console.log("sqrt_cuoi", uint256(s));
        uint256 raPool = _doi(100 * E18, 0);
        (uint160 sPool,,,,,,) = pool.slot0();
        assertEq(tongRa, raPool);
        assertEq(uint256(s), uint256(sPool));
    }

    // 4.9.3 Giới hạn giá: lệnh đổi dừng tại tick 13800 và chỉ dùng một phần lượng vào.
    function test_GioiHanGia() public {
        uint160 gioiHan = tm.getSqrtRatioAtTick(13800);
        uint256 ra = _doi(100 * E18, gioiHan);
        console.log("GIOI_HAN_GIA");
        console.log("token_A_da_dung", 1000 * E18 - t0.balanceOf(dave));
        console.log("token_B_nhan", ra);
        _inSlot0("sau");
    }

    // 4.9.3 Lượng ra cố định: rút đúng 50 B.
    function test_LuongRaCoDinh() public {
        vm.prank(dave);
        uint256 vao = router.exactOutputSingle(
            ISwapRouter.ExactOutputSingleParams({
                tokenIn: address(t0),
                tokenOut: address(t1),
                fee: PHI,
                recipient: dave,
                deadline: block.timestamp,
                amountOut: 50 * E18,
                amountInMaximum: type(uint256).max,
                sqrtPriceLimitX96: 0
            })
        );
        console.log("LUONG_RA_CO_DINH");
        console.log("token_A_tra", vao);
        console.log("token_B_nhan", t1.balanceOf(dave));
        _inSlot0("sau");
    }

    // 4.9.3 Gọi thẳng pool.swap: pool chuyển token ra, gọi ngược uniswapV3SwapCallback, và kiểm số dư.
    function uniswapV3SwapCallback(int256 d0, int256 d1, bytes calldata) external {
        require(msg.sender == address(pool));
        console.log("callback_amount0", vm.toString(d0));
        console.log("callback_amount1", vm.toString(d1));
        console.log("so_du_B_cua_nguoi_goi_trong_callback", t1.balanceOf(address(this)));
        if (!khongTra) t0.duc(address(pool), uint256(d0));
    }

    function test_GoiThangPool() public {
        console.log("GOI_THANG_POOL");
        (int256 a0, int256 a1) = pool.swap(address(this), true, int256(10 * E18), 4295128740, "");
        console.log("amount0", vm.toString(a0));
        console.log("amount1", vm.toString(a1));
        khongTra = true;
        vm.expectRevert(bytes("IIA"));
        pool.swap(address(this), true, int256(10 * E18), 4295128740, "");
        // giới hạn giá ở sai phía bị từ chối
        vm.expectRevert(bytes("SPL"));
        pool.swap(address(this), true, int256(10 * E18), 3 * Q96, "");
    }

    // 4.9.3 Lệnh đổi lớn hơn toàn bộ thanh khoản phía dưới: pool dùng một phần lượng vào và đi tới giới hạn giá.
    function test_VuotThanhKhoan() public {
        t0.duc(dave, 5000 * E18);
        uint256 truoc = t0.balanceOf(dave);
        uint256 gasTruoc = gasleft();
        uint256 ra = _doi(5000 * E18, 0);
        uint256 gasDung = gasTruoc - gasleft();
        console.log("VUOT_THANH_KHOAN");
        console.log("token_A_da_dung", truoc - t0.balanceOf(dave));
        console.log("token_B_nhan", ra);
        _inSlot0("sau");
        console.log("so_du_pool_B", t1.balanceOf(address(pool)));
        console.log("gas_xap_xi", gasDung);
    }

    // 4.9.4 Bitmap: dựng lại các tick của pool trong hợp đồng thử TickBitmapTest (khoảng cách tick 1).
    function test_Bitmap() public {
        ITickBitmap bm = ITickBitmap(deployCode("TickBitmapTest.sol:TickBitmapTest"));
        int24[5] memory nen = [int24(0), 220, 230, 232, 462]; // tick chia cho 60
        for (uint256 i = 0; i < nen.length; i++) bm.flipTick(nen[i]);
        int24[6] memory tu = [int24(231), 229, 219, -1, 232, 255];
        bool[6] memory lte = [true, true, true, true, false, false];
        console.log("BITMAP");
        for (uint256 i = 0; i < tu.length; i++) {
            (int24 ke, bool init) = bm.nextInitializedTickWithinOneWord(tu[i], lte[i]);
            console.log(
                string.concat("TIM ", vm.toString(tu[i]), lte[i] ? " xuong " : " len ", vm.toString(ke), " init ", init ? "1" : "0")
            );
        }
    }
}
