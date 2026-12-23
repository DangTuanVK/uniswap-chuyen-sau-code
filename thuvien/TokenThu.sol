// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// Token ERC-20 tối giản cho các ví dụ của sách. Ai cũng đúc được: chỉ dùng trên chuỗi thử.
contract TokenThu {
    string public name;
    string public symbol;
    uint8 public constant decimals = 18;
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    constructor(string memory ten, string memory kyHieu) {
        name = ten;
        symbol = kyHieu;
    }

    function duc(address to, uint256 value) external {
        totalSupply += value;
        balanceOf[to] += value;
        emit Transfer(address(0), to, value);
    }

    function approve(address spender, uint256 value) external returns (bool) {
        allowance[msg.sender][spender] = value;
        emit Approval(msg.sender, spender, value);
        return true;
    }

    function transfer(address to, uint256 value) external returns (bool) {
        _chuyen(msg.sender, to, value);
        return true;
    }

    function transferFrom(address from, address to, uint256 value) external returns (bool) {
        uint256 hanMuc = allowance[from][msg.sender];
        if (hanMuc != type(uint256).max) allowance[from][msg.sender] = hanMuc - value;
        _chuyen(from, to, value);
        return true;
    }

    function _chuyen(address from, address to, uint256 value) private {
        balanceOf[from] -= value;
        balanceOf[to] += value;
        emit Transfer(from, to, value);
    }
}
