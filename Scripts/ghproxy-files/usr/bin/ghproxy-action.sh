#!/bin/sh
# LuCI 页面调用的动作脚本：test / enable / disable / refresh

case "$1" in
test)
	if curl -s -o /dev/null --max-time 10 --socks5-hostname 192.168.0.188:40001 https://api.github.com/zen; then
		echo "NAS 代理可用：SOCKS5 192.168.0.188:40001 正常"
	else
		echo "NAS 代理不可用：请检查 NAS 上的 WARP/SOCKS 服务"
		exit 1
	fi
	;;
enable)
	rm -f /etc/ghproxy.disabled /var/run/ghproxy.down /var/run/ghproxy.fails
	nft flush chain inet fw4 ghproxy_dstnat 2>/dev/null
	nft add rule inet fw4 ghproxy_dstnat ip saddr 192.168.0.188 return 2>/dev/null
	nft add rule inet fw4 ghproxy_dstnat ip daddr @gh4 tcp dport { 80, 443 } counter redirect to :12345
	nft flush chain inet fw4 ghproxy_dstnat6 2>/dev/null
	nft add rule inet fw4 ghproxy_dstnat6 ip6 daddr @gh6 tcp dport { 80, 443 } counter redirect to :12346
	echo "已启用 GitHub 分流（IPv4 + IPv6）"
	;;
disable)
	touch /etc/ghproxy.disabled
	nft flush chain inet fw4 ghproxy_dstnat 2>/dev/null
	nft flush chain inet fw4 ghproxy_dstnat6 2>/dev/null
	echo "已关闭 GitHub 分流，流量恢复直连"
	;;
refresh)
	/usr/bin/ghproxy-refresh
	echo "地址集已刷新"
	;;
*)
	echo "未知动作: $1"
	exit 1
	;;
esac
