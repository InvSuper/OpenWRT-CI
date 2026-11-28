#!/bin/bash
# SPDX-License-Identifier: MIT

# 私有扩展包：仅对 IPQ60XX-WIFI-NO 固件生效
# 本文件在 Scripts/Packages.sh 末尾被 source，执行目录为源码根目录

if [[ "${WRT_CONFIG^^}" == "IPQ60XX-WIFI-NO" ]]; then
	echo " "
	echo "Installing private packages for $WRT_CONFIG"

	# WeChatPush（微信推送）
	rm -rf ./package/luci-app-wechatpush
	if ! git clone --depth=1 --single-branch --branch master https://github.com/tty228/luci-app-wechatpush.git ./package/luci-app-wechatpush; then
		echo "ERROR: failed to clone luci-app-wechatpush"
		exit 1
	fi

	# Tailscale LuCI 界面（社区版）
	rm -rf ./package/luci-app-tailscale-community /tmp/luci-app-tailscale-community
	if ! git clone --depth=1 --single-branch --branch master https://github.com/Tokisaki-Galaxy/luci-app-tailscale-community.git /tmp/luci-app-tailscale-community; then
		echo "ERROR: failed to clone luci-app-tailscale-community"
		exit 1
	fi
	cp -rf /tmp/luci-app-tailscale-community/luci-app-tailscale-community ./package/
	rm -rf /tmp/luci-app-tailscale-community

	# OpenAppFilter（应用过滤，luci-app-oaf）
	rm -rf ./feeds/luci/applications/luci-app-appfilter ./feeds/packages/net/open-app-filter ./package/OpenAppFilter
	if ! git clone --depth=1 https://github.com/destan19/OpenAppFilter.git ./package/OpenAppFilter; then
		echo "ERROR: failed to clone OpenAppFilter"
		exit 1
	fi

	echo "Private packages installed!"
fi
