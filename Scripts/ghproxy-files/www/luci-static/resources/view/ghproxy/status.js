'use strict';
'require view';
'require fs';
'require ui';

function loadStatus() {
	return L.resolveDefault(fs.exec_direct('/usr/bin/ghproxy-status.sh', [], 'json'), {});
}

function mark(ok) {
	return ok
		? E('span', { 'style': 'color:#2e7d32;font-weight:bold' }, '正常')
		: E('span', { 'style': 'color:#c62828;font-weight:bold' }, '异常');
}

function row(name, value) {
	return E('tr', { 'class': 'tr' }, [
		E('td', { 'class': 'td left', 'width': '35%' }, name),
		E('td', { 'class': 'td left' }, value)
	]);
}

return view.extend({
	load: function() {
		return loadStatus();
	},

	render: function(st) {
		var self = this;

		function act(action) {
			return fs.exec('/usr/bin/ghproxy-action.sh', [ action ]).then(function(res) {
				ui.addNotification(null, E('p', {}, (res.stdout || res.stderr || '操作完成').trim()), 'info');
				window.setTimeout(function() { window.location.reload(); }, 800);
			}).catch(function(err) {
				ui.addNotification(null, E('p', {}, '操作失败: ' + err), 'error');
			});
		}

		var listen = [
			st.port4 ? '12345 (IPv4)' : '',
			st.port6 ? '12346 (IPv6)' : ''
		].filter(function(v) { return v !== ''; }).join('、') || '无监听';

		var switchState;
		if (st.disabled)
			switchState = E('span', { 'style': 'color:#ef6c00;font-weight:bold' }, '已关闭（直连）');
		else if (st.rule4 || st.rule6)
			switchState = E('span', { 'style': 'color:#2e7d32;font-weight:bold' }, '已启用');
		else
			switchState = E('span', { 'style': 'color:#c62828;font-weight:bold' }, '规则缺失');

		var table = E('table', { 'class': 'table' }, [
			row('redsocks2 进程', mark(st.running)),
			row('本地监听', listen),
			row('分流开关', switchState),
			row('地址集元素', 'IPv4 ' + (st.g4 || 0) + ' 条 / IPv6 ' + (st.g6 || 0) + ' 条'),
			row('命中包数', 'IPv4 ' + (st.pkt4 || 0) + ' / IPv6 ' + (st.pkt6 || 0)),
			row('看门狗', st.degraded
				? E('span', { 'style': 'color:#ef6c00;font-weight:bold' }, '已降级（临时放行直连）')
				: mark(true))
		]);

		return E('div', {}, [
			E('h2', {}, 'GitHub 分流'),
			E('div', { 'class': 'cbi-map-descr' }, '局域网访问 GitHub 的流量经 nftables 重定向到本机 redsocks2：直连优先，8 秒内连不上才转发到 NAS(192.168.0.188) 的 WARP。'),
			E('div', { 'class': 'cbi-section' }, table),
			E('div', { 'class': 'cbi-page-actions' }, [
				E('button', { 'class': 'btn cbi-button cbi-button-action', 'click': ui.createHandlerFn(this, function() { return act('test'); }) }, '测试代理'),
				E('button', { 'class': 'btn cbi-button cbi-button-apply', 'click': ui.createHandlerFn(this, function() { return act('enable'); }) }, '启用分流'),
				E('button', { 'class': 'btn cbi-button cbi-button-reset', 'click': ui.createHandlerFn(this, function() { return act('disable'); }) }, '关闭分流'),
				E('button', { 'class': 'btn cbi-button', 'click': ui.createHandlerFn(this, function() { return act('refresh'); }) }, '刷新地址集')
			])
		]);
	},

	handleSave: null,
	handleSaveApply: null,
	handleReset: null
});
