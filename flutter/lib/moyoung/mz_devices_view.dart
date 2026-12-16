import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../common.dart' show connect, showToast;
import '../models/peer_model.dart';
import '../models/platform_model.dart';
import 'mz_directory.dart';
import 'mz_native.dart';
import 'mz_theme.dart';

class MzDevicesView extends StatefulWidget {
  final String account;
  const MzDevicesView({super.key, required this.account});
  @override
  State<MzDevicesView> createState() => _DevicesState();
}

class _DevicesState extends State<MzDevicesView> {
  late final String storageKey;
  Map<String, DeskEntry> saved = {};
  bool unavailable = false, saving = false, refreshing = false;
  String query = '';
  String? group;
  int filter = 0;
  final search = TextEditingController();

  @override
  void initState() {
    super.initState();
    try {
      final server = bind.mainGetOptionSync(key: 'custom-rendezvous-server');
      storageKey = 'mz-book-${base64Url.encode(utf8.encode(jsonEncode([
            server,
            widget.account
          ])))}';
      saved = DeskEntry.decode(bind.mainGetLocalOption(key: storageKey));
    } catch (_) {
      unavailable = true;
    }
    MzNative.loadRecent();
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    setState(() => refreshing = true);
    await MzNative.loadRecent();
    if (MzNative.cloudSignedIn) await MzNative.syncCloud();
    if (mounted) setState(() => refreshing = false);
  }

  Future<void> save(DeskEntry entry,
      {bool remove = false, bool reveal = false}) async {
    if (unavailable || saving) return;
    final next = {...saved, entry.id: entry};
    if (remove) next.remove(entry.id);
    setState(() => saving = true);
    try {
      final value = jsonEncode(next.values.toList());
      await bind.mainSetLocalOption(key: storageKey, value: value);
      if (bind.mainGetLocalOption(key: storageKey) != value)
        throw StateError('save failed');
      if (!mounted) return;
      setState(() {
        saved = next;
        if (reveal || !saved.values.any((e) => e.group == group)) group = null;
        if (reveal) {
          search.clear();
          query = '';
          filter = 1;
        }
      });
    } catch (_) {
      showToast('未能保存本机设备簿，请重试');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> edit([DeskEntry? entry]) async {
    final form = GlobalKey<FormState>();
    var id = entry?.id ?? '',
        name = entry?.name ?? '',
        tag = entry?.group ?? '';
    final result = await showDialog<DeskEntry>(
        context: context,
        builder: (ctx) {
          void submit() {
            if (!form.currentState!.validate()) return;
            form.currentState!.save();
            Navigator.pop(
                ctx,
                DeskEntry(id,
                    name: name,
                    group: tag,
                    favorite: entry?.favorite ?? false));
          }

          return AlertDialog(
              title: Text(entry == null ? '添加到本机设备簿' : '编辑本机备注'),
              content: SizedBox(
                  width: 360,
                  child: Form(
                      key: form,
                      child: SingleChildScrollView(
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                        TextFormField(
                            initialValue: id,
                            readOnly: entry != null,
                            autofocus: entry == null,
                            decoration:
                                const InputDecoration(labelText: '设备 ID'),
                            validator: (v) {
                              if (entry != null) return null;
                              final key = v!.replaceAll(' ', '');
                              if (!RegExp(r'^[a-zA-Z0-9_-]{1,64}$')
                                  .hasMatch(key)) return '请输入设备 ID，不含地址或密码';
                              if (saved.containsKey(key))
                                return '设备已保存，请在列表中编辑';
                              if (key == MzNative.id.text.replaceAll(' ', ''))
                                return '请填写其他设备的 ID';
                              return null;
                            },
                            onSaved: (v) => id = v!.replaceAll(' ', '')),
                        const SizedBox(height: 16),
                        TextFormField(
                            initialValue: name,
                            autofocus: entry != null,
                            maxLength: 48,
                            decoration: const InputDecoration(
                                labelText: '备注名', hintText: '例如 设计部工作站'),
                            onSaved: (v) => name = v!.trim()),
                        TextFormField(
                            initialValue: tag,
                            maxLength: 24,
                            decoration: const InputDecoration(
                                labelText: '分组', hintText: '输入相同名称即可归入同一组'),
                            onSaved: (v) => tag = v!.trim(),
                            onFieldSubmitted: (_) => submit()),
                        const Text('仅保存在此电脑，不修改云端设备或访问权限。'),
                      ])))),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('取消')),
                FilledButton(onPressed: submit, child: const Text('保存'))
              ]);
        });
    if (mounted && result != null) await save(result, reveal: true);
  }

  Future<void> remove(DeskEntry e) async {
    final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('移除本机备注和收藏？'),
                content: Text('设备 ${e.id} 的分组也会被移除。最近连接和云端记录将保留。'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('取消')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('移除'))
                ]));
    if (mounted && yes == true) await save(e, remove: true);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
        listenable:
            Listenable.merge([MzNative.recentNotifier, MzNative.cloudNotifier]),
        builder: (_, __) => MzNative.cloudSignedIn
            ? Obx(() => directory(MzNative.cloudPeers))
            : directory(const []));
  }

  Widget directory(List<Peer> cloud) {
    final p = MzPalette.of(context);
    final recent = MzNative.recentPeers;
    final peers = {
      for (final peer in [...recent, ...cloud]) peer.id: peer
    };
    final groups = saved.values
        .map((e) => e.group)
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    final sources = [
      <String>{...saved.keys, ...peers.keys},
      saved.keys,
      saved.values.where((e) => e.favorite).map((e) => e.id),
      recent.map((e) => e.id),
      cloud.map((e) => e.id)
    ];
    final ids = sources[filter].where((id) {
      final e = saved[id] ?? DeskEntry(id);
      final peer = peers[id];
      return (group == null || e.group == group) &&
          e.matches(query,
              '${peer?.alias ?? ''} ${peer?.hostname ?? ''} ${peer?.platform ?? ''}');
    }).toList();
    final labels = ['全部', '已保存', '星标', '最近连接', '云端'];
    return Padding(
        padding: const EdgeInsets.all(22),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text('设备中心', style: MzType.h1(context))),
            IconButton(
                tooltip: '刷新设备',
                onPressed: refreshing ? null : refresh,
                icon: refreshing
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.refresh_rounded)),
            const SizedBox(width: 8),
            FilledButton.icon(
                onPressed: unavailable || saving ? null : () => edit(),
                icon: const Icon(Icons.add_rounded),
                label: const Text('添加设备'))
          ]),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
                child: TextField(
                    controller: search,
                    onChanged: (s) => setState(() => query = s),
                    decoration: InputDecoration(
                        hintText: '搜索 ID、备注、主机名或分组',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: query.isEmpty
                            ? null
                            : IconButton(
                                tooltip: '清除搜索',
                                icon: const Icon(Icons.close),
                                onPressed: () {
                                  search.clear();
                                  setState(() => query = '');
                                })))),
            if (groups.isNotEmpty) ...[
              const SizedBox(width: 12),
              SizedBox(
                  width: 146,
                  child: DropdownButton<String>(
                      isExpanded: true,
                      value: group ?? '',
                      items: [
                        for (final g in ['', ...groups])
                          DropdownMenuItem(
                              value: g,
                              child: Text(g.isEmpty ? '所有分组' : g,
                                  overflow: TextOverflow.ellipsis))
                      ],
                      onChanged: (g) =>
                          setState(() => group = g == '' ? null : g)))
            ]
          ]),
          const SizedBox(height: 12),
          SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (var i = 0; i < labels.length; i++)
                  Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                          showCheckmark: false,
                          label: Text('${labels[i]}  ${sources[i].length}'),
                          selected: filter == i,
                          onSelected: (_) => setState(() {
                                filter = i;
                                group = null;
                              })))
              ])),
          const SizedBox(height: 12),
          if (unavailable)
            Text('无法读取本机设备簿，已暂停编辑以保护原有数据。', style: TextStyle(color: p.danger)),
          Expanded(
              child: Material(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  child: ids.isEmpty
                      ? Center(
                          child: Text(
                              filter == 4 && !MzNative.cloudSignedIn
                                  ? '登录账号后可查看云端设备'
                                  : query.isNotEmpty || group != null
                                      ? '没有匹配的设备，请调整搜索或分组'
                                      : [
                                          '添加设备，或在远控页发起首次连接',
                                          '点击添加设备，保存常用 ID',
                                          '点击设备旁的星形图标即可收藏',
                                          '连接过的设备将出现在这里',
                                          '当前地址簿中没有设备'
                                        ][filter],
                              style: MzType.body(context)))
                      : ListView.separated(
                          itemCount: ids.length,
                          separatorBuilder: (_, __) =>
                              Divider(height: 1, color: p.stroke, indent: 54),
                          itemBuilder: (_, i) => row(
                              saved[ids[i]] ?? DeskEntry(ids[i]),
                              peers[ids[i]])))),
          const SizedBox(height: 10),
          Text('显示 ${ids.length} 台设备   ·   星标、备注和分组仅保存在本机',
              style: MzType.small(context)),
        ]));
  }

  Widget row(DeskEntry e, Peer? peer) {
    final p = MzPalette.of(context);
    final title = [e.name, peer?.alias ?? '', peer?.hostname ?? '', e.id]
        .firstWhere((s) => s.isNotEmpty);
    final detail = [if (title != e.id) e.id, peer?.platform ?? '', e.group]
        .where((s) => s.isNotEmpty)
        .join('   ·   ');
    return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Row(children: [
          IconButton(
              tooltip: e.favorite ? '取消星标' : '保存并星标',
              onPressed: saving || unavailable ? null : () => save(e.toggle()),
              icon: Icon(
                  e.favorite ? Icons.star_rounded : Icons.star_outline_rounded,
                  color: e.favorite ? p.warn : p.muted)),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(title,
                    style: MzType.h2(context), overflow: TextOverflow.ellipsis),
                if (detail.isNotEmpty)
                  Text(detail,
                      style: MzType.small(context),
                      overflow: TextOverflow.ellipsis)
              ])),
          TextButton(
              onPressed: () => connect(context, e.id), child: const Text('远控')),
          IconButton(
              tooltip: '文件传输',
              onPressed: () => connect(context, e.id, isFileTransfer: true),
              icon: const Icon(Icons.folder_open_rounded)),
          PopupMenuButton<String>(
              tooltip: '设备操作',
              onSelected: (action) async {
                if (action == 'copy') {
                  await Clipboard.setData(ClipboardData(text: e.id));
                  showToast('已复制设备 ID');
                }
                if (action == 'edit') await edit(e);
                if (action == 'remove') await remove(e);
              },
              itemBuilder: (_) => [
                    const PopupMenuItem(value: 'copy', child: Text('复制 ID')),
                    if (!unavailable && !saving)
                      PopupMenuItem(
                          value: 'edit',
                          child: Text(
                              saved.containsKey(e.id) ? '编辑备注与分组' : '保存到本机')),
                    if (saved.containsKey(e.id) && !saving)
                      const PopupMenuItem(
                          value: 'remove', child: Text('从本机设备簿移除'))
                  ]),
        ]));
  }
}
