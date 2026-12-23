// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {console2 as console} from "forge-std/console2.sol";
import {Test} from "forge-std/Test.sol";
import {IUniswapV2Pair} from "v2-core/interfaces/IUniswapV2Pair.sol";
import {IUniswapV2Factory} from "v2-core/interfaces/IUniswapV2Factory.sol";
import {TokenThu} from "../thuvien/TokenThu.sol";

// Token có transfer và transferFrom KHÔNG trả về giá trị nào, như USDT trên mainnet. Trái chuẩn ERC-20.
contract TokenImLang {
    uint8 public constant decimals = 18;
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;

    function duc(address to, uint256 v) external {
        totalSupply += v;
        balanceOf[to] += v;
    }

    function transfer(address to, uint256 v) external {
        balanceOf[msg.sender] -= v;
        balanceOf[to] += v;
    }
}

// Token thu 1% phí khi chuyển: người nhận nhận ít hơn lượng gửi. Dùng để kiểm cách pool đo bằng chênh
// lệch số dư thay vì lượng mà transfer báo.
contract TokenThuPhi {
    string public name = "Phi";
    string public symbol = "P";
    uint8 public constant decimals = 18;
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    function duc(address to, uint256 v) external {
        totalSupply += v;
        balanceOf[to] += v;
    }

    function approve(address s, uint256 v) external returns (bool) {
        allowance[msg.sender][s] = v;
        return true;
    }

    function _chuyen(address from, address to, uint256 v) internal {
        uint256 phi = v / 100; // thu 1%
        balanceOf[from] -= v;
        balanceOf[to] += v - phi;
        totalSupply -= phi; // phí bị đốt
    }

    function transfer(address to, uint256 v) external returns (bool) {
        _chuyen(msg.sender, to, v);
        return true;
    }

    function transferFrom(address from, address to, uint256 v) external returns (bool) {
        uint256 h = allowance[from][msg.sender];
        if (h != type(uint256).max) allowance[from][msg.sender] = h - v;
        _chuyen(from, to, v);
        return true;
    }
}

// Mục 12.7: token không chuẩn trên Uniswap v2. Pool đo lượng vào bằng chênh lệch số dư thực tế, nên chạy
// đúng với token thu phí khi chuyển; lượng người nhận nhận là lượng sau phí.
// Chạy từ thư mục code: forge test --match-path 'ch12/Token.t.sol' -vv
contract TokenTest is Test {
    uint256 constant E18 = 1e18;
    IUniswapV2Factory nhaMay;

    function setUp() public {
        string memory json = vm.readFile("thuvien/v2/ban-dung/UniswapV2Factory.json");
        bytes memory ma = abi.encodePacked(vm.parseBytes(string.concat("0x", vm.parseJsonString(json, ".evm.bytecode.object"))), abi.encode(address(0)));
        address a;
        assembly {
            a := create(0, add(ma, 0x20), mload(ma))
        }
        nhaMay = IUniswapV2Factory(a);
    }

    // đổi vào token0, nhận token1; trả thẳng token vào pool rồi gọi swap
    function _doi0(IUniswapV2Pair pair, uint256 luongGui, address nguoiNhan) internal returns (uint256 ra) {
        (uint112 r0, uint112 r1,) = pair.getReserves();
        // lượng pool THỰC NHẬN có thể nhỏ hơn luongGui nếu token thu phí
        uint256 truoc = _soDu(pair.token0(), address(pair));
        _chuyenToi(pair.token0(), address(pair), luongGui);
        uint256 vaoThuc = _soDu(pair.token0(), address(pair)) - truoc;
        ra = (vaoThuc * 997 * r1) / (uint256(r0) * 1000 + vaoThuc * 997);
        pair.swap(0, ra, nguoiNhan, "");
    }

    function _soDu(address token, address ai) internal view returns (uint256) {
        (, bytes memory d) = token.staticcall(abi.encodeWithSignature("balanceOf(address)", ai));
        return abi.decode(d, (uint256));
    }

    function _chuyenToi(address token, address to, uint256 v) internal {
        (bool ok,) = token.call(abi.encodeWithSignature("transfer(address,uint256)", to, v));
        require(ok, "chuyen that bai");
    }

    function test_TokenThuPhi() public {
        TokenThuPhi p = new TokenThuPhi();
        TokenThu b = new TokenThu("B", "B");
        (address t0, address t1) = address(p) < address(b) ? (address(p), address(b)) : (address(b), address(p));
        IUniswapV2Pair pair = IUniswapV2Pair(nhaMay.createPair(t0, t1));
        // nạp: gửi 1000 token phí qua transfer (mất 1% phí) và 1000 token B, rồi mint
        p.duc(address(this), 1000 * E18);
        p.transfer(address(pair), 1000 * E18); // pool chỉ nhận 990
        b.duc(address(pair), 1000 * E18);
        pair.mint(address(this));
        (uint112 r0, uint112 r1,) = pair.getReserves();
        console.log("TOKEN_THU_PHI");
        console.log("du_tru_token_phi_sau_nap", address(p) == t0 ? uint256(r0) : uint256(r1)); // 990
        // đổi: nếu token phí là token vào
        p.duc(address(this), 100 * E18);
        bool phiLa0 = address(p) == t0;
        uint256 truocP = _soDu(address(p), address(pair));
        uint256 raB;
        if (phiLa0) {
            raB = _doi0(pair, 100 * E18, address(this));
        } else {
            // đối xứng: đổi token1 (phí) vào
            (uint112 x0, uint112 x1,) = pair.getReserves();
            uint256 truoc = _soDu(address(p), address(pair));
            p.transfer(address(pair), 100 * E18);
            uint256 vaoThuc = _soDu(address(p), address(pair)) - truoc;
            raB = (vaoThuc * 997 * x0) / (uint256(x1) * 1000 + vaoThuc * 997);
            pair.swap(raB, 0, address(this), "");
        }
        // token phí là token vào nên lệnh đổi không rút nó khỏi pool: chênh lệch số dư là lượng pool thực nhận
        console.log("gui_100_token_phi_pool_nhan_sau_phi", _soDu(address(p), address(pair)) - truocP);
        console.log("nhan_token_B", raB);
        // bất biến K vẫn giữ sau lệnh đổi
        (uint112 s0, uint112 s1,) = pair.getReserves();
        console.log("k_sau", uint256(s0) * s1 >= uint256(r0) * r1);
    }

    // token không trả về giá trị khi transfer (như USDT): _safeTransfer của pool chấp nhận dữ liệu trả về rỗng
    function test_TokenKhongTraVe() public {
        TokenImLang x = new TokenImLang();
        TokenImLang y = new TokenImLang();
        (address t0, address t1) = address(x) < address(y) ? (address(x), address(y)) : (address(y), address(x));
        IUniswapV2Pair pair = IUniswapV2Pair(nhaMay.createPair(t0, t1));
        TokenImLang(t0).duc(address(pair), 1000 * E18);
        TokenImLang(t1).duc(address(pair), 1000 * E18);
        pair.mint(address(this));
        // độ dài dữ liệu mà transfer của token này trả về
        TokenImLang(t0).duc(address(this), 1);
        (bool ok, bytes memory d) = t0.call(abi.encodeWithSignature("transfer(address,uint256)", address(1), 1));
        // đổi 100 token0: đúc thẳng vào pool, pool chuyển token1 ra bằng _safeTransfer
        TokenImLang(t0).duc(address(pair), 100 * E18);
        uint256 ra = (100 * E18 * 997 * 1000 * E18) / (1000 * E18 * 1000 + 100 * E18 * 997);
        pair.swap(0, ra, address(this), "");
        console.log("TOKEN_KHONG_TRA_VE");
        console.log("transfer_thanh_cong", ok);
        console.log("do_dai_du_lieu_tra_ve", d.length);
        console.log("nhan", _soDu(t1, address(this)));
        assertEq(d.length, 0);
        assertEq(_soDu(t1, address(this)), ra);
    }
}
