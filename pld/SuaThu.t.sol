// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {console2 as console} from "forge-std/console2.sol";
import {Test} from "forge-std/Test.sol";
import {IUniswapV2Pair} from "v2-core/interfaces/IUniswapV2Pair.sol";
import {TokenThu} from "../thuvien/TokenThu.sol";

// Phụ lục D: cùng một lệnh đổi trên pool v2 gốc và trên bản đã sửa phí trong phép kiểm K (3 -> 5 phần nghìn).
// Hai hợp đồng pool do pld/sua-thu.sh sinh từ code-uniswap/v2-core; chưa chạy script thì phép thử được bỏ qua.
contract SuaThuTest is Test {
    TokenThu t0;
    TokenThu t1;

    // Hợp đồng thử đóng vai nhà máy: pool gọi feeTo() của nhà máy trong _mintFee.
    function feeTo() external pure returns (address) {
        return address(0);
    }

    function _pool(string memory ten) internal returns (IUniswapV2Pair p) {
        if (!vm.exists("pld/v2-sua/PairSua.sol")) vm.skip(true);
        TokenThu x = new TokenThu("Token A", "A");
        TokenThu y = new TokenThu("Token B", "B");
        (t0, t1) = address(x) < address(y) ? (x, y) : (y, x);
        p = IUniswapV2Pair(deployCode(ten));
        p.initialize(address(t0), address(t1));
        t0.duc(address(p), 1000 ether);
        t1.duc(address(p), 1000 ether);
        p.mint(address(this));
    }

    // Công thức của UniswapV2Library.getAmountOut với phí tính bằng phần nghìn.
    function _luongRa(uint256 vao, uint256 rVao, uint256 rRa, uint256 phi) internal pure returns (uint256) {
        uint256 vaoSauPhi = vao * (1000 - phi);
        return (vaoSauPhi * rRa) / (rVao * 1000 + vaoSauPhi);
    }

    function _doi(IUniswapV2Pair p, uint256 ra) internal {
        t0.duc(address(p), 100 ether);
        p.swap(0, ra, address(this), "");
    }

    function test_BanGoc_BaoGiaCu() public {
        IUniswapV2Pair p = _pool("PairGoc.sol:UniswapV2PairGoc");
        uint256 ra = _luongRa(100 ether, 1000 ether, 1000 ether, 3);
        _doi(p, ra);
        console.log("BAN_GOC bao gia phi 3 phan nghin: luong ra", ra);
        assertEq(t1.balanceOf(address(this)), ra);
    }

    function test_BanSua_BaoGiaCu() public {
        IUniswapV2Pair p = _pool("PairSua.sol:UniswapV2PairSua");
        uint256 ra = _luongRa(100 ether, 1000 ether, 1000 ether, 3);
        t0.duc(address(p), 100 ether);
        vm.expectRevert(bytes("UniswapV2: K"));
        p.swap(0, ra, address(this), "");
        console.log("BAN_SUA bao gia phi 3 phan nghin: bi huy voi UniswapV2: K, luong ra da yeu cau", ra);
    }

    function test_BanSua_BaoGiaMoi() public {
        IUniswapV2Pair p = _pool("PairSua.sol:UniswapV2PairSua");
        uint256 ra = _luongRa(100 ether, 1000 ether, 1000 ether, 5);
        _doi(p, ra);
        console.log("BAN_SUA bao gia phi 5 phan nghin: luong ra", ra);
        assertEq(t1.balanceOf(address(this)), ra);
        // thêm 1 đơn vị nhỏ nhất thì phép kiểm K của bản sửa từ chối
        IUniswapV2Pair q = _pool("PairSua.sol:UniswapV2PairSua");
        t0.duc(address(q), 100 ether);
        vm.expectRevert(bytes("UniswapV2: K"));
        q.swap(0, ra + 1, address(this), "");
        console.log("BAN_SUA yeu cau them 1 don vi: bi huy voi UniswapV2: K");
    }
}
