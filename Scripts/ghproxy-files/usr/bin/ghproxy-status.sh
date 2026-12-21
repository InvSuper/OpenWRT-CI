#!/bin/sh
# 输出 GitHub 分流运行状态（JSON），供 LuCI 页面读取

. /lib/functions.sh
config_load ghproxy
config_get_bool enabled main enabled 1
config_get nas_host main nas_host '192.168.0.188'
config_get nas_port main nas_port '40001'
config_get lp main local_port '12345'
config_get lp6 main local_port6 '12346'
config_get autoproxy main autoproxy '1'

running=0
pgrep -f 'redsocks2 -c' >/dev/null 2>&1 && running=1

port4=0
netstat -tln 2>/dev/null | grep -q ":$lp " && port4=1
port6=0
netstat -tln 2>/dev/null | grep -q ":$lp6 " && port6=1

rule4=$(nft list chain inet fw4 ghproxy_dstnat 2>/dev/null | grep -c "redirect to :$lp")
rule6=$(nft list chain inet fw4 ghproxy_dstnat6 2>/dev/null | grep -c "redirect to :$lp6")

g4=$(nft list set inet fw4 gh4 2>/dev/null | tr ',' '\n' | grep -c -E '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+')
g6=$(nft list set inet fw4 gh6 2>/dev/null | tr ',' '\n' | grep -c -E '[0-9a-fA-F]+:[0-9a-fA-F:]+')

pkt4=$(nft list chain inet fw4 ghproxy_dstnat 2>/dev/null | sed -n 's/.*counter packets \([0-9]*\).*/\1/p' | head -1)
pkt6=$(nft list chain inet fw4 ghproxy_dstnat6 2>/dev/null | sed -n 's/.*counter packets \([0-9]*\).*/\1/p' | head -1)

degraded=0
[ -f /var/run/ghproxy.down ] && degraded=1

printf '{"enabled":%d,"running":%d,"port4":%d,"port6":%d,"rule4":%d,"rule6":%d,"g4":%d,"g6":%d,"pkt4":%s,"pkt6":%s,"degraded":%d,"autoproxy":%s,"nas":"%s:%s"}\n' \
	"$enabled" "$running" "$port4" "$port6" "$rule4" "$rule6" "$g4" "$g6" \
	"${pkt4:-0}" "${pkt6:-0}" "$degraded" "$autoproxy" "$nas_host" "$nas_port"
