// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// Token thu 1% phí mỗi lần chuyển (phí bị đốt). Chỉ dùng trên chuỗi thử, cho các ví dụ về token lệch chuẩn.
contract TokenPhi {
    string public constant name = "Token Phi";
    string public constant symbol = "PHI";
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
        uint256 phi = v / 100;
        balanceOf[from] -= v;
        balanceOf[to] += v - phi;
        totalSupply -= phi;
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
