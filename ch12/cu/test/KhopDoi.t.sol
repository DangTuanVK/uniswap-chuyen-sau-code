// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {console2 as console} from "forge-std/console2.sol";
import {Test} from "forge-std/Test.sol";
import {ERC20} from "solmate/src/tokens/ERC20.sol";
import {OrderInfo, InputToken, OutputToken, ResolvedOrder, SignedOrder} from "uniswapx-v1/base/ReactorStructs.sol";
import {LimitOrder, LimitOrderLib} from "uniswapx-v1/lib/LimitOrderLib.sol";
import {IValidationCallback} from "uniswapx-v1/interfaces/IValidationCallback.sol";
import {IReactor} from "uniswapx-v1/interfaces/IReactor.sol";
import {TokenThu} from "sach-thuvien/TokenThu.sol";

interface IPermit2Toi {
    function DOMAIN_SEPARATOR() external view returns (bytes32);
}

interface IReactorCu {
    function execute(SignedOrder calldata order, address fillContract, bytes calldata fillData) external payable;
}


// Hợp đồng khớp trên reactor v1.0.0: trong lời gọi ngược của lệnh thứ nhất, khớp lệnh thứ hai trên một
// reactor khác và chỉ trả một lần.
contract KhopMotTraHai {
    function tanCong(address r1, SignedOrder calldata l1, address r2, SignedOrder calldata l2) external {
        IReactorCu(r1).execute(l1, address(this), abi.encode(r2, l2));
    }

    function khopThuong(address r, SignedOrder calldata l) external {
        IReactorCu(r).execute(l, address(this), "");
    }

    // chữ ký của v1.0.0: (lệnh đã tính, người khớp, dữ liệu)
    function reactorCallback(ResolvedOrder[] memory ds, address, bytes memory duLieu) external {
        if (duLieu.length > 0) {
            (address r2, SignedOrder memory l2) = abi.decode(duLieu, (address, SignedOrder));
            IReactorCu(r2).execute(l2, address(this), "");
            return; // không trả gì cho lệnh thứ nhất
        }
        for (uint256 i = 0; i < ds.length; i++) {
            for (uint256 j = 0; j < ds[i].outputs.length; j++) {
                TokenThu(ds[i].outputs[j].token).transfer(ds[i].outputs[j].recipient, ds[i].outputs[j].amount);
            }
        }
    }
}


// Tái hiện lỗi của UniswapX v1.0 (nêu trong README của kho và trong commit sửa cf53fc7d) trên chuỗi cục bộ.
// Reactor "cũ": thẻ v1.0.0, kiểm kết quả bằng số dư của người nhận. Reactor "mới": thẻ v2.1.0 (bản dựng của dự án chính).
// Chạy từ thư mục code/ch12/cu: forge test --match-path 'test/KhopDoi.t.sol' -vv
contract KhopDoiTest is Test {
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
        permit2 = deployCode("../../out/Permit2.sol/Permit2.json");
        tA = new TokenThu("A", "A");
        tB = new TokenThu("B", "B");
        tA.duc(alice, 1000 * E18);
        vm.prank(alice);
        tA.approve(permit2, type(uint256).max);
        vm.label(alice, "Alice");
    }

    // lệnh giới hạn: Alice bán 10 A lấy 19 B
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

    function _hai(string memory artifact) internal returns (address r1, address r2) {
        r1 = deployCode(artifact, abi.encode(permit2, address(this)));
        r2 = deployCode(artifact, abi.encode(permit2, address(this)));
    }

    function test_V1_KhopThuong() public {
        (address r1, address r2) = _hai("LimitOrderReactor.sol:LimitOrderReactor");
        KhopMotTraHai k = new KhopMotTraHai();
        tB.duc(address(k), 100 * E18);
        k.khopThuong(r1, _lenh(r1, 1));
        k.khopThuong(r2, _lenh(r2, 2));
        console.log("V1_KHOP_THUONG");
        console.log("alice_tra_A", 1000 * E18 - tA.balanceOf(alice));
        console.log("alice_nhan_B", tB.balanceOf(alice));
        console.log("nguoi_khop_tra_B", 100 * E18 - tB.balanceOf(address(k)));
    }

    function test_V1_TanCong() public {
        (address r1, address r2) = _hai("LimitOrderReactor.sol:LimitOrderReactor");
        KhopMotTraHai k = new KhopMotTraHai();
        tB.duc(address(k), 100 * E18);
        k.tanCong(r1, _lenh(r1, 1), r2, _lenh(r2, 2));
        console.log("V1_TAN_CONG");
        console.log("alice_tra_A", 1000 * E18 - tA.balanceOf(alice));
        console.log("alice_nhan_B", tB.balanceOf(alice));
        console.log("nguoi_khop_nhan_A", tA.balanceOf(address(k)));
        console.log("nguoi_khop_tra_B", 100 * E18 - tB.balanceOf(address(k)));
    }

}
