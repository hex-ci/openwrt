#!/bin/bash

set -e
set -o pipefail

mkdir -p files/etc/openclash/core

CORE_VER_URL="https://raw.githubusercontent.com/vernesong/OpenClash/core/master/core_version"
CLASH_SMART_URL="https://raw.githubusercontent.com/vernesong/OpenClash/core/master/smart/clash-linux-amd64.tar.gz"
GEOIP_URL="https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geoip.dat"
GEOSITE_URL="https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geosite.dat"

# 单次网络抖动不应让整个 run 白跑几小时：下载失败重试 3 次后再原子替换目标文件
download() {
  local url="$1" dest="$2" i rc
  for i in 1 2 3; do
    rc=0
    wget -qO "$dest.tmp" --timeout=90 --tries=2 "$url" || rc=$?
    if [ "$rc" -eq 0 ] && [ -s "$dest.tmp" ]; then
      mv "$dest.tmp" "$dest"
      return 0
    fi
    rm -f "$dest.tmp"
    echo "下载失败（第 $i/3 次，wget 退出码 $rc），重试: $url" >&2
    sleep 5
  done
  echo "下载失败: $url" >&2
  return 1
}

smart_ver=""
for i in 1 2 3; do
  smart_ver=$(wget -qO- --timeout=20 "$CORE_VER_URL" 2>/dev/null | sed -n '2p' | tr -d '\r\n') || smart_ver=""
  [ -n "$smart_ver" ] && break
  echo "获取 smart 内核版本失败，重试 $i/3"
  sleep 2
done

# 每次无条件下载 + 校验压缩包完整后原子替换，避免截断文件或旧内核残留
smart_ok=false
for i in 1 2 3; do
  rc=0
  wget -qO files/etc/openclash/core/clash_meta.tar.gz --timeout=90 --tries=2 "$CLASH_SMART_URL" || rc=$?
  if [ "$rc" -eq 0 ] \
    && tar tzf files/etc/openclash/core/clash_meta.tar.gz >/dev/null 2>&1 \
    && tar xOzf files/etc/openclash/core/clash_meta.tar.gz > files/etc/openclash/core/clash_meta.new \
    && [ -s files/etc/openclash/core/clash_meta.new ]; then
    smart_ok=true
    break
  fi
  echo "smart 内核下载/校验失败（第 $i/3 次，wget 退出码 $rc），重试" >&2
  rm -f files/etc/openclash/core/clash_meta.tar.gz files/etc/openclash/core/clash_meta.new
  sleep 5
done

if [ "$smart_ok" = true ]; then
  rm -f files/etc/openclash/core/clash_meta.tar.gz
  mv files/etc/openclash/core/clash_meta.new files/etc/openclash/core/clash_meta
  chmod +x files/etc/openclash/core/clash_meta
  echo "smart 内核已更新: ${smart_ver:-未知版本}"
else
  rm -f files/etc/openclash/core/clash_meta.tar.gz files/etc/openclash/core/clash_meta.new
  echo "smart 内核下载失败" >&2
  exit 1
fi

download "$GEOIP_URL" files/etc/openclash/GeoIP.dat
download "$GEOSITE_URL" files/etc/openclash/GeoSite.dat
