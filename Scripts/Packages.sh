#!/bin/bash
# SPDX-License-Identifier: MIT
# Copyright (C) 2026 VIKINGYFY

# 移除 rust-bindgen：上游镜像已下架其 vendor 包（403/404），
# 现场用 cargo 重新生成的文件哈希与 Makefile 记录不一致，导致 world 构建初期即中断。
# 本固件没有任何包需要它，直接剔除；若将来有包依赖，会在 defconfig 阶段明确报出包名。
rm -rf ./feeds/packages/devel/rust-bindgen
rm -rf ./package/feeds/packages/rust-bindgen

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

#AdGuard Home：从官方 GitHub 动态拉最新稳定版编译，避免被 feed 旧版(1.0.0/1.0.1)覆盖
# 原理：从 GitHub API 获取最新 release tag → 动态计算主 tarball SHA256 →
#       下载 frontend 资源并算 SHA256 → 改 feed Makefile 的版本号与所有哈希。
#       1.0.2 修复了 panic 安全漏洞 GHSA-8xv2-p3c9-j63f
AGH_FEED_MK="./feeds/packages/net/adguardhome/Makefile"
if [ -f "$AGH_FEED_MK" ]; then
	# 1. 从 GitHub API 获取最新稳定版 tag（去掉 v 前缀）
	AGH_UP_VER="$(curl -fsSL --max-time 20 "https://api.github.com/repos/AdguardTeam/AdGuardHome/releases/latest" 2>/dev/null | sed -n 's/.*"tag_name": *"v\([^"]*\)".*/\1/p' | head -1)"
	[ -z "$AGH_UP_VER" ] && AGH_UP_VER="1.0.2"
	# 2. 动态计算主 tarball 的 SHA256
	AGH_UP_HASH="$(curl -fsSL --max-time 60 "https://codeload.github.com/AdguardTeam/AdGuardHome/tar.gz/v${AGH_UP_VER}" 2>/dev/null | sha256sum | sed -n 's/ .*//p')"
	# 3. 动态获取 frontend 资源下载 URL 并计算 SHA256
	AGH_FRONTEND_URL="$(curl -fsSL --max-time 20 "https://api.github.com/repos/AdguardTeam/AdGuardHome/releases/tags/v${AGH_UP_VER}" 2>/dev/null | grep -o '"browser_download_url": *"[^"]*AdGuardHome_frontend.tar.gz"' | sed 's/.*"browser_download_url": *"//;s/"$//')"
	if [ -n "$AGH_FRONTEND_URL" ]; then
		AGH_FRONTEND_HASH="$(curl -fsSL --max-time 60 "$AGH_FRONTEND_URL" 2>/dev/null | sha256sum | sed -n 's/ .*//p')"
	else
		AGH_FRONTEND_HASH=""
	fi
	# 回退占位（网络异常时）
	[ -z "$AGH_UP_HASH" ] && AGH_UP_HASH="PLACEHOLDER_AGH_MAIN"
	[ -z "$AGH_FRONTEND_HASH" ] && AGH_FRONTEND_HASH="PLACEHOLDER_AGH_FRONTEND"
	AGH_FEED_VER="$(sed -n 's/^PKG_VERSION:=//p' "$AGH_FEED_MK" | head -1)"
	echo "adguardhome: feed=$AGH_FEED_VER => target=$AGH_UP_VER"
	if [ "$AGH_FEED_VER" != "$AGH_UP_VER" ]; then
		sed -i "s/^PKG_VERSION:=.*/PKG_VERSION:=$AGH_UP_VER/" "$AGH_FEED_MK"
		sed -i "s|^PKG_SOURCE_URL:=.*|PKG_SOURCE_URL:=https://codeload.github.com/AdguardTeam/AdGuardHome/tar.gz/v${AGH_UP_VER}?|" "$AGH_FEED_MK"
		sed -i "s/^PKG_HASH:=.*/PKG_HASH:=$AGH_UP_HASH/" "$AGH_FEED_MK"
		# frontend 全部动态更新
		sed -i "s/^FRONTEND_DEST:=.*/FRONTEND_DEST:=AdGuardHome-frontend-${AGH_UP_VER}.tar.gz/" "$AGH_FEED_MK"
		sed -i "s|^FRONTEND_URL:=.*|FRONTEND_URL:=https://github.com/AdguardTeam/AdGuardHome/releases/download/v${AGH_UP_VER}/|" "$AGH_FEED_MK"
		sed -i "s/^FRONTEND_HASH:=.*/FRONTEND_HASH:=$AGH_FRONTEND_HASH/" "$AGH_FEED_MK"
	fi
	echo "adguardhome after override:"
	grep -E '^PKG_VERSION:=|^PKG_HASH:=|^PKG_SOURCE_URL:=|^FRONTEND_DEST:=|^FRONTEND_URL:=|^FRONTEND_HASH:=' "$AGH_FEED_MK"
else
	echo "WARN: adguardhome feed Makefile not found at $AGH_FEED_MK (skip override)"
fi

#Tailscale：从官方 GitHub 动态拉最新稳定版编译，避免被 feed 旧版覆盖
# 原理：从 GitHub API 获取最新 release tag → 动态计算 tarball SHA256 → 改 feed Makefile
TS_FEED_MK="./feeds/packages/net/tailscale/Makefile"
if [ -f "$TS_FEED_MK" ]; then
	TS_UP_VER="$(curl -fsSL --max-time 20 "https://api.github.com/repos/tailscale/tailscale/releases/latest" 2>/dev/null | sed -n 's/.*"tag_name": *"v\([^"]*\)".*/\1/p' | head -1)"
	[ -z "$TS_UP_VER" ] && TS_UP_VER="1.106.4"
	TS_UP_HASH="$(curl -fsSL --max-time 60 "https://codeload.github.com/tailscale/tailscale/tar.gz/v${TS_UP_VER}" 2>/dev/null | sha256sum | sed -n 's/ .*//p')"
	[ -z "$TS_UP_HASH" ] && TS_UP_HASH="PLACEHOLDER_TS"
	TS_FEED_VER="$(sed -n 's/^PKG_VERSION:=//p' "$TS_FEED_MK" | head -1)"
	echo "tailscale: feed=$TS_FEED_VER => target=$TS_UP_VER"
	if [ "$TS_FEED_VER" != "$TS_UP_VER" ]; then
		sed -i "s/^PKG_VERSION:=.*/PKG_VERSION:=$TS_UP_VER/" "$TS_FEED_MK"
		sed -i "s|^PKG_SOURCE_URL:=.*|PKG_SOURCE_URL:=https://codeload.github.com/tailscale/tailscale/tar.gz/v${TS_UP_VER}?|" "$TS_FEED_MK"
		sed -i "s/^PKG_HASH:=.*/PKG_HASH:=$TS_UP_HASH/" "$TS_FEED_MK"
	fi
	echo "tailscale after override:"
	grep -E '^PKG_VERSION:=|^PKG_HASH:=|^PKG_SOURCE_URL:=' "$TS_FEED_MK"
else
	echo "WARN: tailscale feed Makefile not found at $TS_FEED_MK (skip override)"
fi

#WeChatPush：从官方 GitHub 仓库拉取编译（LuCI 插件，非 feed 包）
UPDATE_PACKAGE "wechatpush" "tty228/luci-app-wechatpush" "master"

#GitHub 分流：从独立仓库拉取路由器插件源码，按包编译（不再烘焙进固件）
#  仓库：https://github.com/InvSuper/warp-github-split
#  源目录 openwrt-package/ 已是 ASCII，直接复制，不需要改名
#  版本默认取最新正式版（releases/latest，预发布版不会被选中）；
#  需要固定版本时，在 workflow 里 export GH_PROXY_TAG=vX.Y.Z 即可，不用改本脚本
GH_PROXY_REPO="InvSuper/warp-github-split"
GH_PROXY_SRC="/tmp/warp-github-split"

if [ -z "${GH_PROXY_TAG:-}" ]; then
	GH_PROXY_TAG=$(curl -fsSL --max-time 20 \
		"https://api.github.com/repos/$GH_PROXY_REPO/releases/latest" \
		| sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n1)
fi
[ -n "${GH_PROXY_TAG:-}" ] || GH_PROXY_TAG="v1.2.7"
echo "GitHub 分流插件版本：$GH_PROXY_TAG"

rm -rf "$GH_PROXY_SRC"
if git clone --depth=1 --single-branch --branch "$GH_PROXY_TAG" \
	"https://github.com/$GH_PROXY_REPO.git" "$GH_PROXY_SRC"; then
	if [ -f "$GH_PROXY_SRC/openwrt-package/Makefile" ]; then
		mkdir -p ./package
		rm -rf ./package/luci-app-warp-split
		cp -rf "$GH_PROXY_SRC/openwrt-package" ./package/luci-app-warp-split
		echo "GitHub 分流插件源码已就位：package/luci-app-warp-split（$GH_PROXY_TAG）"
	else
		echo "ERROR: 仓库里没有 openwrt-package/Makefile，请确认该 tag 是否包含插件源码"
		exit 1
	fi
else
	echo "ERROR: 拉取 $GH_PROXY_REPO ($GH_PROXY_TAG) 失败"
	exit 1
fi


#引入私有扩展脚本
if [ -f "$GITHUB_WORKSPACE/Scripts/PRIVATE.sh" ]; then
	source "$GITHUB_WORKSPACE/Scripts/PRIVATE.sh"
fi
