// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {console2 as console} from "forge-std/console2.sol";
import {Test} from "forge-std/Test.sol";
import {ERC20} from "solmate/src/tokens/ERC20.sol";
import {OrderInfo, InputToken, OutputToken, ResolvedOrder, SignedOrder} from "uniswapx/base/ReactorStructs.sol";
import {LimitOrder, LimitOrderLib} from "uniswapx/lib/LimitOrderLib.sol";
import {IValidationCallback} from "uniswapx/interfaces/IValidationCallback.sol";
import {IReactor} from "uniswapx/interfaces/IReactor.sol";
import {TokenThu} from "../thuvien/TokenThu.sol";

interface IPermit2Toi {
    function DOMAIN_SEPARATOR() external view returns (bytes32);
}

interface IReactorMoi {
    function executeWithCallback(SignedOrder calldata order, bytes calldata callbackData) external payable;
}

// Hợp đồng khớp trên reactor v2.1.0 làm lại đúng ý đồ của phát hiện ở UniswapX v1.0: trong lời gọi ngược
// của lệnh thứ nhất, khớp một lệnh thứ hai cùng cặp token trên reactor khác, mong dùng một nguồn B cho cả
// hai. Ở v2.1.0 reactor tự transferFrom từng đầu ra nên ý đồ này cần đủ B cho mọi lệnh.
contract KhopMotTraHaiMoi {
    function tanCong(address r1, SignedOrder calldata l1, address r2, SignedOrder calldata l2) external {
        IReactorMoi(r1).executeWithCallback(l1, abi.encode(r2, l2));
    }

    function reactorCallback(ResolvedOrder[] memory ds, bytes memory duLieu) external {
        if (duLieu.length > 0) {
            (address r2, SignedOrder memory l2) = abi.decode(duLieu, (address, SignedOrder));
            IReactorMoi(r2).executeWithCallback(l2, "");
        }
        TokenThu(ds[0].outputs[0].token).approve(msg.sender, type(uint256).max);
    }
}

// Phần "sau khi sửa" của chương 12: reactor UniswapX thẻ v2.1.0 (bản dựng của dự án chính) chặn ý đồ mà
// phát hiện ở v1.0 khai thác, nhờ chuyển về mô hình approve/transferFrom với msg.sender là hợp đồng khớp.
// Chạy từ thư mục code: forge test --match-path 'ch12/KiemToan.t.sol' -vv
contract KiemToanTest is Test {
    using LimitOrderLib for LimitOrder;

    uint256 constant E18 = 1e18;
    uint256 constant KHOA_ALICE = 0xA11CE;
    bytes32 constant TOKEN_PERMISSIONS_TYPEHASH = keccak256("TokenPermissions(address token,uint256 amount)");
    string constant PHAN_DAU = "PermitWitnessTransferFrom(TokenPermissions permitted,address spender,uint256 nonce,uint256 deadline,";

    address permit2;
    TokenThu tA;
    TokenThu tB;
    address alice;

    function setUp() public {
        vm.warp(1_800_000_000);
        alice = vm.addr(KHOA_ALICE);
        permit2 = deployCode("Permit2.sol:Permit2");
        tA = new TokenThu("A", "A");
        tB = new TokenThu("B", "B");
        tA.duc(alice, 1000 * E18);
        vm.prank(alice);
        tA.approve(permit2, type(uint256).max);
        vm.label(alice, "Alice");
    }

    function _lenh(address reactor, uint256 soNgauNhien) internal view returns (SignedOrder memory) {
        OutputToken[] memory ra = new OutputToken[](1);
        ra[0] = OutputToken(address(tB), 19 * E18, alice);
        LimitOrder memory l = LimitOrder(
            OrderInfo(IReactor(reactor), alice, soNgauNhien, block.timestamp + 100, IValidationCallback(address(0)), bytes("")),
            InputToken(ERC20(address(tA)), 10 * E18, 10 * E18),
            ra
        );
        bytes32 kieu = keccak256(abi.encodePacked(PHAN_DAU, LimitOrderLib.PERMIT2_ORDER_TYPE));
        bytes32 bam = keccak256(
            abi.encode(kieu, keccak256(abi.encode(TOKEN_PERMISSIONS_TYPEHASH, address(tA), 10 * E18)), reactor, soNgauNhien, block.timestamp + 100, l.hash())
        );
        (uint8 v, bytes32 r, bytes32 s) =
            vm.sign(KHOA_ALICE, keccak256(abi.encodePacked("\x19\x01", IPermit2Toi(permit2).DOMAIN_SEPARATOR(), bam)));
        return SignedOrder(abi.encode(l), abi.encodePacked(r, s, v));
    }

    function _hai() internal returns (address r1, address r2) {
        bytes memory ts = abi.encode(permit2, address(this));
        r1 = deployCode("LimitOrderReactor.sol:LimitOrderReactor", ts);
        r2 = deployCode("LimitOrderReactor.sol:LimitOrderReactor", ts);
    }

    function test_SauKhiSua() public {
        (address r1, address r2) = _hai();
        KhopMotTraHaiMoi k = new KhopMotTraHaiMoi();
        console.log("SAU_KHI_SUA");
        SignedOrder memory l1 = _lenh(r1, 1);
        SignedOrder memory l2 = _lenh(r2, 2);
        // chỉ có 19 B: reactor thứ hai transferFrom thất bại, cả giao dịch bị hủy
        tB.duc(address(k), 19 * E18);
        vm.expectRevert(bytes("TRANSFER_FROM_FAILED"));
        k.tanCong(r1, l1, r2, l2);
        console.log("co_19_B TRANSFER_FROM_FAILED");
        console.log("alice_con_A", tA.balanceOf(alice));
        // đủ 38 B cho hai lệnh: cả hai được trả đủ, không có lối tắt
        tB.duc(address(k), 19 * E18);
        k.tanCong(r1, l1, r2, l2);
        console.log("co_38_B_alice_nhan_B", tB.balanceOf(alice));
        console.log("nguoi_khop_con_B", tB.balanceOf(address(k)));
    }
}
