"""So bytecode của UniswapV2Pair giữa ba nguồn:

1. bản dựng chính thức trong gói npm @uniswap/v2-core 1.0.1 (thuvien/v2/ban-dung/);
2. bản do Foundry biên dịch từ code-uniswap/v2-core ở thẻ v1.0.1 (out/);
3. mã băm init code ghi cứng trong UniswapV2Library.pairFor.

Chạy từ thư mục code/ sau `forge build`:  python ch02/so_bytecode.py
"""
import json, re, subprocess

def keccak(hexstr):
    return subprocess.run(["cast", "keccak", "0x" + hexstr], capture_output=True, text=True, check=True).stdout.strip()

chinh_thuc = json.load(open("thuvien/v2/ban-dung/UniswapV2Pair.json"))["evm"]["bytecode"]["object"]
tu_dung = json.load(open("out/UniswapV2Pair.sol/UniswapV2Pair.json"))["bytecode"]["object"][2:]
thu_vien = open("../code-uniswap/v2-periphery/contracts/libraries/UniswapV2Library.sol").read()
ghi_cung = re.search(r"hex'([0-9a-f]{64})' // init code hash", thu_vien).group(1)

print("do_dai_chinh_thuc_byte", len(chinh_thuc) // 2)
print("do_dai_tu_dung_byte", len(tu_dung) // 2)
print("bam_chinh_thuc", keccak(chinh_thuc))
print("bam_tu_dung   ", keccak(tu_dung))
print("bam_ghi_cung  ", "0x" + ghi_cung)
print("chinh_thuc_khop_ghi_cung", keccak(chinh_thuc) == "0x" + ghi_cung)

# Solidity 0.5.16 gắn vào cuối mã chạy một khối metadata CBOR: a265627a7a72315820 <32 byte băm> 64736f6c6343 <phiên bản> 0032
mau = re.compile(r"a265627a7a72315820[0-9a-f]{64}64736f6c6343[0-9a-f]{6}0032")
print("so_khoi_metadata", len(mau.findall(chinh_thuc)), len(mau.findall(tu_dung)))
bo = lambda s: mau.sub("", s)
khac = [i // 2 for i in range(0, min(len(chinh_thuc), len(tu_dung)), 2) if chinh_thuc[i:i + 2] != tu_dung[i:i + 2]]
print("so_byte_khac_nhau", len(khac))
print("vi_tri_byte_khac_dau_cuoi", khac[0] if khac else None, khac[-1] if khac else None)
print("giong_nhau_sau_khi_bo_metadata", bo(chinh_thuc) == bo(tu_dung))
