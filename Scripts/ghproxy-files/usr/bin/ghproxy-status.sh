#!/bin/sh
# 输出 GitHub 分流运行状态（JSON），供 LuCI 页面读取

running=0
pgrep -f 'redsocks2 -c' >/dev/null 2>&1 && running=1

port4=0
netstat -tln 2>/dev/null | grep -q ':12345' && port4=1
port6=0
netstat -tln 2>/dev/null | grep -q ':12346' && port6=1

rule4=$(nft list chain inet fw4 ghproxy_dstnat 2>/dev/null | grep -c 'redirect to :12345')
rule6=$(nft list chain inet fw4 ghproxy_dstnat6 2>/dev/null | grep -c 'redirect to :12346')

g4=$(nft list set inet fw4 gh4 2>/dev/null | tr ',' '\n' | grep -c -E '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+')
g6=$(nft list set inet fw4 gh6 2>/dev/null | tr ',' '\n' | grep -c -E '[0-9a-fA-F]+:[0-9a-fA-F:]+')

pkt4=$(nft list chain inet fw4 ghproxy_dstnat 2>/dev/null | sed -n 's/.*counter packets \([0-9]*\).*/\1/p' | head -1)
pkt6=$(nft list chain inet fw4 ghproxy_dstnat6 2>/dev/null | sed -n 's/.*counter packets \([0-9]*\).*/\1/p' | head -1)

disabled=0
[ -f /etc/ghproxy.disabled ] && disabled=1
degraded=0
[ -f /var/run/ghproxy.down ] && degraded=1

printf '{"running":%d,"port4":%d,"port6":%d,"rule4":%d,"rule6":%d,"g4":%d,"g6":%d,"pkt4":%s,"pkt6":%s,"disabled":%d,"degraded":%d}\n' \
	"$running" "$port4" "$port6" "$rule4" "$rule6" "$g4" "$g6" "${pkt4:-0}" "${pkt6:-0}" "$disabled" "$degraded"
