#!/bin/bash
# Chạy lại ví dụ của Phụ lục C (số cố định, mulDiv thu nhỏ). Dùng: cd code && ./plc/chay.sh
set -e
cd "$(dirname "$0")/.."
python plc/so_co_dinh.py > plc/ket-qua/so-co-dinh.txt
wc -l plc/ket-qua/so-co-dinh.txt
