#!/usr/bin/env bash
set -euo pipefail
  archive=haos_rk3528-r69max-19.0.dev0.img.xz
  card=/dev/sdd
  image="${archive%.xz}"

  test -b "$card"
  test "$(lsblk -dn -o TYPE "$card")" = disk
  lsblk -o PATH,SIZE,TYPE,MODEL,MOUNTPOINT "$card"
  if lsblk -nr -o MOUNTPOINT "$card" | grep -q '[^[:space:]]'; then
    echo "please umount the partitions firstly of your target disk" >&2
    exit 1
  fi

  xz -t "$archive"
  xz -dk -- "$archive"   # 同名 .img 已存在时停止，避免烧录旧文件
  bytes=$(stat -c %s "$image")
  test "$(sudo blockdev --getsize64 "$card")" -ge "$bytes"

  read -r -p "please enter your partition device(eg./dev/sxx):" confirm
  test "$confirm" = "$card"
  sudo dd if="$image" of="$card" bs=4M status=progress conv=fsync
  sudo blockdev --flushbufs "$card"
  sudo cmp -n "$bytes" "$image" "$card"
  echo "read and verification success!!"
