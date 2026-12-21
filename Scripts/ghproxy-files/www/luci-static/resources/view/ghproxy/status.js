'use strict';
'require view';
'require form';
'require fs';
'require uci';
'require ui';
'require poll';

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

function buildTable(st) {
	var switchState;
	if (!st.enabled)
		switchState = E('span', { 'style': 'color:#ef6c00;font-weight:bold' }, '已关闭（直连）');
	else if (st.rule4 || st.rule6)
		switchState = E('span', { 'style': 'color:#2e7d32;font-weight:bold' }, '已启用');
	else
		switchState = E('span', { 'style': 'color:#c62828;font-weight:bold' }, '规则缺失');

	var modeMap = {
		direct:  [ '直连（直连可用，未经过代理）', '#2e7d32' ],
		proxy:   [ '经 NAS 代理（WARP）', '#1565c0' ],
		offline: [ '直连与代理均不可用', '#c62828' ],
		off:     [ '分流已关闭，全部直连', '#616161' ]
	};
	var mo = modeMap[st.mode] || [ '未知', '#616161' ];

	var listen = (st.port4 || st.port6)
		? (st.port4 ? 'IPv4 已监听' : '') + (st.port4 && st.port6 ? '、' : '') + (st.port6 ? 'IPv6 已监听' : '')
		: '无监听';

	return E('table', { 'class': 'table' }, [
		row('redsocks2 进程', mark(st.running)),
		row('本地监听', listen),
		row('分流开关', switchState),
		row('当前路径', E('span', { 'style': 'color:' + mo[1] + ';font-weight:bold' }, mo[0])),
		row('NAS 代理', (st.nas || '-') + (st.autoproxy == 1 ? '（直连优先）' : '（全部走代理）')),
		row('地址集元素', 'IPv4 ' + (st.g4 || 0) + ' 条 / IPv6 ' + (st.g6 || 0) + ' 条'),
		row('命中包数', 'IPv4 ' + (st.pkt4 || 0) + ' / IPv6 ' + (st.pkt6 || 0)),
		row('看门狗', st.degraded
			? E('span', { 'style': 'color:#ef6c00;font-weight:bold' }, '已降级（临时放行直连）')
			: mark(true))
	]);
}

return view.extend({
	load: function() {
		return Promise.all([ loadStatus(), uci.load('ghproxy') ]);
	},

	render: function(data) {
		var st = data[0];
		var self = this;

		function act(action) {
			return fs.exec('/usr/bin/ghproxy-action.sh', [ action ]).then(function(res) {
				ui.addNotification(null, E('p', {}, (res.stdout || res.stderr || '操作完成').trim()), 'info');
				window.setTimeout(function() { window.location.reload(); }, 900);
			}).catch(function(err) {
				ui.addNotification(null, E('p', {}, '操作失败: ' + err), 'error');
			});
		}

		var tableNode = buildTable(st);

		var statusBox = E('div', { 'class': 'cbi-section' }, [
			E('h3', {}, '运行状态（每 5 秒自动刷新）'),
			tableNode,
			E('div', { 'class': 'cbi-page-actions' }, [
				E('button', { 'class': 'btn cbi-button cbi-button-action', 'click': ui.createHandlerFn(this, function() { return act('test'); }) }, '测试代理'),
				E('button', { 'class': 'btn cbi-button cbi-button-apply', 'click': ui.createHandlerFn(this, function() { return act('enable'); }) }, '启用分流'),
				E('button', { 'class': 'btn cbi-button cbi-button-reset', 'click': ui.createHandlerFn(this, function() { return act('disable'); }) }, '关闭分流'),
				E('button', { 'class': 'btn cbi-button', 'click': ui.createHandlerFn(this, function() { return act('refresh'); }) }, '刷新地址集')
			])
		]);

		poll.add(function() {
			return loadStatus().then(function(ns) {
				var nt = buildTable(ns);
				if (tableNode.parentNode)
					tableNode.parentNode.replaceChild(nt, tableNode);
				tableNode = nt;
			});
		}, 5);

		var m = new form.Map('ghproxy', 'GitHub 分流设置',
			'局域网访问 GitHub 的流量经 nftables 重定向到本机 redsocks2：直连优先，连不上再转发到 NAS 上的 WARP。修改后请点「保存并应用」，服务会自动重启。');
		this.map = m;

		var s = m.section(form.NamedSection, 'main', 'ghproxy');
		s.anonymous = true;

		var o = s.option(form.Flag, 'enabled', '启用分流');
		o.default = '1';
		o.rmempty = false;

		o = s.option(form.Value, 'nas_host', 'NAS 地址',
			'运行 WARP 并开放 SOCKS5 的设备 IP，换一台机器只需要改这里');
		o.datatype = 'host';
		o.placeholder = '192.168.0.188';
		o.rmempty = false;

		o = s.option(form.Value, 'nas_port', 'NAS SOCKS5 端口');
		o.datatype = 'port';
		o.default = '40001';
		o.placeholder = '40001';

		o = s.option(form.Value, 'local_port', 'IPv4 本地监听端口');
		o.datatype = 'port';
		o.default = '12345';

		o = s.option(form.Value, 'local_port6', 'IPv6 本地监听端口');
		o.datatype = 'port';
		o.default = '12346';

		o = s.option(form.ListValue, 'autoproxy', '代理策略');
		o.value('1', '直连优先：能直连就直连，超时才转代理');
		o.value('0', '代理优先（推荐）：全部走代理，代理不可用时自动回退直连');
		o.default = '0';
		o.rmempty = false;

		o = s.option(form.Value, 'connect_timeout', '直连判定超时（秒）',
			'在这段时间内没连上目标才改走代理');
		o.datatype = 'uinteger';
		o.default = '8';
		o.depends('autoproxy', '1');

		o = s.option(form.Value, 'fail_threshold', '代理异常判定次数（次）',
			'看门狗每 2 分钟探测一次，连续失败达到该次数即自动回退直连；恢复后自动接回代理');
		o.datatype = 'uinteger';
		o.default = '2';

		o = s.option(form.DynamicList, 'domain', '需要分流的域名',
			'按域名后缀匹配，其解析出的 IPv4/IPv6 都会进对应地址集');
		o.datatype = 'hostname';
		o.placeholder = 'github.com';

		return Promise.resolve(m.render()).then(function(formNode) {
			return E('div', {}, [
				E('h2', {}, 'GitHub 分流'),
				statusBox,
				formNode
			]);
		});
	},

	handleSave: function(ev) {
		return this.map.save(null, true);
	},

	handleSaveApply: function(ev, mode) {
		var self = this;
		return this.map.save(null, true).then(function() {
			return ui.changes.apply(mode == '0');
		}).then(function() {
			return self.applyServices();
		});
	},

	applyServices: function() {
		return fs.exec('/usr/bin/ghproxy-action.sh', [ 'reload' ]).then(function(res) {
			ui.addNotification(null, E('p', {}, (res.stdout || '配置已应用').trim()), 'info');
		});
	},

	handleReset: null
});
