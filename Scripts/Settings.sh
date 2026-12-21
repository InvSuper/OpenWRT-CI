#!/bin/bash
# SPDX-License-Identifier: MIT
# Copyright (C) 2026 VIKINGYFY

#移除luci-app-attendedsysupgrade
find ./feeds/luci/collections/ -type f -name "Makefile" -exec sed -i "/attendedsysupgrade/d" {} +
#修改默认主题为Aurora
find ./feeds/luci/collections/ -type f -name "Makefile" -exec sed -i "s/luci-theme-bootstrap/luci-theme-aurora/g" {} +
#修改immortalwrt.lan关联IP
find ./feeds/luci/modules/luci-mod-system/ -type f -name "flash.js" -exec sed -i "s/192\.168\.[0-9]*\.[0-9]*/$WRT_IP/g" {} +
#添加编译日期标识
find ./feeds/luci/modules/luci-mod-status/ -type f -name "10_system.js" -exec sed -i "s/(\(luciversion || ''\))/(\1) + (' \/ $WRT_MARK-$WRT_DATE')/g" {} +

#修改默认WIFI账号密码
WIFI_UC="./package/network/config/wifi-scripts/files/lib/wifi/mac80211.uc"
ROUTER_TOOL="./package/emortal/luci-app-router-tool/root/etc/config/router-tool"
for file in "$ROUTER_TOOL" "$WIFI_UC"; do
	[ -f "$file" ] && sed -i "s/ssid '.*'/ssid '$WRT_SSID'/g; s/key '.*'/key '$WRT_WORD'/g" "$file"
done

CFG_FILE="./package/base-files/files/bin/config_generate"
#修改默认IP地址
sed -i "s/192\.168\.[0-9]*\.[0-9]*/$WRT_IP/g" $CFG_FILE
#修改默认主机名
sed -i "s/hostname='.*'/hostname='$WRT_NAME'/g" $CFG_FILE

#配置文件修改
echo "CONFIG_PACKAGE_luci=y" >> ./.config
echo "CONFIG_LUCI_LANG_zh_Hans=y" >> ./.config
echo "CONFIG_PACKAGE_luci-theme-aurora=y" >> ./.config
echo "CONFIG_PACKAGE_luci-app-aurora-config=y" >> ./.config

#内置Aurora主题作者的APK软件源（公钥+源地址），与OpenWrt-APK仓库保持一致
AURORA_KEY="$GITHUB_WORKSPACE/Scripts/aurora-feed/eamonxg.pem"
if [ -f "$AURORA_KEY" ]; then
	mkdir -p ./files/etc/apk/keys ./files/etc/apk/repositories.d
	cp -f "$AURORA_KEY" ./files/etc/apk/keys/eamonxg.pem
	chmod 644 ./files/etc/apk/keys/eamonxg.pem
	echo "https://openwrt.eamonxg.fun/snapshots/apk/packages.adb" > ./files/etc/apk/repositories.d/customfeeds.list
fi

#GitHub 分流：内置 nft 重定向规则、redsocks2 配置与看门狗脚本
GH_PROXY_FILES="$GITHUB_WORKSPACE/Scripts/ghproxy-files"
if [ -d "$GH_PROXY_FILES" ]; then
	mkdir -p ./files
	cp -rf "$GH_PROXY_FILES/." ./files/
	chmod 755 ./files/usr/bin/ghproxy-guard ./files/usr/bin/ghproxy-refresh \
		./files/usr/bin/ghproxy-status.sh ./files/usr/bin/ghproxy-action.sh \
		./files/etc/init.d/redsocks2 ./files/etc/init.d/ghproxy \
		./files/etc/uci-defaults/90-ghproxy-ipset
	echo "ghproxy files applied successfully!"
fi

#引入私有扩展配置
if [ -f "$GITHUB_WORKSPACE/Config/PRIVATE.txt" ]; then
	echo "Applying private configurations from PRIVATE.txt..."
	cat $GITHUB_WORKSPACE/Config/PRIVATE.txt >> ./.config
fi

#手动调整的插件
if [ -n "$WRT_PACKAGE" ]; then
	echo -e "$WRT_PACKAGE" >> ./.config
fi

#高通平台调整
DTS_PATH="./target/linux/qualcommax/dts/"
if [[ "${WRT_TARGET^^}" == *"QUALCOMMAX"* ]]; then
	#无WIFI配置调整Q6大小
	if [[ "$WRT_WIFI" == "WIFI-NO" ]]; then
		find $DTS_PATH -type f ! -iname '*nowifi*' -exec sed -i 's/ipq\(6018\|8074\).dtsi/ipq\1-nowifi.dtsi/g' {} +
		echo "qualcommax set up nowifi successfully!"
	fi
fi

#IPQ60XX无WIFI固件私有调整（插件、USB存储及其他配置，最后追加以覆盖GENERAL.txt）
if [[ "${WRT_CONFIG^^}" == "IPQ60XX-WIFI-NO" && -f "$GITHUB_WORKSPACE/Config/IPQ60XX-WIFI-NO-EXTRA.txt" ]]; then
	cat "$GITHUB_WORKSPACE/Config/IPQ60XX-WIFI-NO-EXTRA.txt" >> ./.config
	echo "IPQ60XX-WIFI-NO extra config applied successfully!"
fi
