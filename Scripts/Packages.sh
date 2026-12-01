#!/bin/bash
# SPDX-License-Identifier: MIT
# Copyright (C) 2026 VIKINGYFY

#安装和更新软件包
UPDATE_PACKAGE() {
	local PKG_NAME=$1
	local PKG_REPO=$2
	local PKG_BRANCH=$3
	local PKG_SPECIAL=$4
	local PKG_LIST=("$PKG_NAME" $5)  # 第5个参数为自定义名称列表
	local REPO_NAME=${PKG_REPO#*/}
	local REPO_PATH="./package/$REPO_NAME"

	echo " "

	# 删除本地可能存在的不同名称的软件包
	for NAME in "${PKG_LIST[@]}"; do
		# 查找匹配的目录
		echo "Search directory: $NAME"
		local FOUND_DIRS=$(find ./feeds/luci/ ./feeds/packages/ -maxdepth 3 -type d -iname "*$NAME*" 2>/dev/null)

		# 删除找到的目录
		if [ -n "$FOUND_DIRS" ]; then
			while read -r DIR; do
				rm -rf "$DIR"
				echo "Delete directory: $DIR"
			done <<< "$FOUND_DIRS"
		else
			echo "Not fonud directory: $NAME"
		fi
	done

	# 克隆 GitHub 仓库
	git clone --depth=1 --single-branch --branch $PKG_BRANCH "https://github.com/$PKG_REPO.git" $REPO_PATH

	# 处理克隆的仓库
	if [[ "$PKG_SPECIAL" == "pkg" ]]; then
		find $REPO_PATH/*/ -maxdepth 3 -type d -iname "*$PKG_NAME*" -prune -exec cp -rf {} ./package \;
		rm -rf $REPO_PATH
	fi
}

#主题：仅保留Aurora
UPDATE_PACKAGE "aurora" "eamonxg/luci-theme-aurora" "master"
UPDATE_PACKAGE "aurora-config" "eamonxg/luci-app-aurora-config" "master"

#smartdns：用官方最新源码编译，避免被 ImmortalWrt feed 的旧版(48.4)覆盖
# 原理：feeds 安装后，直接改 feed 内 smartdns 的 Makefile 版本号与哈希，
#       指向 pymumu/smartdns 官方同名 Release tag；随后 make defconfig/download/编译即用新版。
#       仅改 PKG_VERSION/PKG_HASH，不改包名与打包逻辑，smartdns-ui / luci-app-smartdns 集成不受影响。
SMARTDNS_FEED_MK="./feeds/packages/net/smartdns/Makefile"
if [ -f "$SMARTDNS_FEED_MK" ]; then
	SMARTDNS_UP_MK="https://raw.githubusercontent.com/openwrt/packages/master/net/smartdns/Makefile"
	SMARTDNS_UP_VER="$(curl -fsSL --max-time 20 "$SMARTDNS_UP_MK" 2>/dev/null | sed -n 's/^PKG_VERSION:=//p' | head -1)"
	SMARTDNS_UP_HASH="$(curl -fsSL --max-time 20 "$SMARTDNS_UP_MK" 2>/dev/null | sed -n 's/^PKG_HASH:=//p' | head -1)"
	# 网络异常回退到已知稳定版本 48.5（官方 Release48.5）
	[ -z "$SMARTDNS_UP_VER" ] && SMARTDNS_UP_VER="48.5"
	[ -z "$SMARTDNS_UP_HASH" ] && SMARTDNS_UP_HASH="6ee3ad6fbf6da63d0fb160dfca649b81c107d93e0658e758495696f0cbaf2216"
	SMARTDNS_FEED_VER="$(sed -n 's/^PKG_VERSION:=//p' "$SMARTDNS_FEED_MK" | head -1)"
	echo "smartdns: feed=$SMARTDNS_FEED_VER => target=$SMARTDNS_UP_VER"
	if [ "$SMARTDNS_FEED_VER" != "$SMARTDNS_UP_VER" ]; then
		sed -i "s/^PKG_VERSION:=.*/PKG_VERSION:=$SMARTDNS_UP_VER/" "$SMARTDNS_FEED_MK"
		sed -i "s/^PKG_HASH:=.*/PKG_HASH:=$SMARTDNS_UP_HASH/" "$SMARTDNS_FEED_MK"
	fi
	echo "smartdns after override:"
	grep -E '^PKG_VERSION:=|^PKG_HASH:=|^PKG_SOURCE:=|^PKG_SOURCE_URL:=' "$SMARTDNS_FEED_MK"
else
	echo "WARN: smartdns feed Makefile not found at $SMARTDNS_FEED_MK (skip override)"
fi

#引入私有扩展脚本
if [ -f "$GITHUB_WORKSPACE/Scripts/PRIVATE.sh" ]; then
	source "$GITHUB_WORKSPACE/Scripts/PRIVATE.sh"
fi
