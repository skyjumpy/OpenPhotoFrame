import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import 'frame_client.dart';
import 'main.dart';
import 'recent_screen.dart';
import 'sending_screen.dart';
import 'share_screen.dart';
import 'storage.dart';
import 'texts.dart';
import 'widgets.dart';

/// The start page. It also receives what other apps share, and opens the page
/// for it.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.services});

  final Services services;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  Services get _services => widget.services;
  final Texts t = Texts.current;
  List<Frame> _frames = [];
  int _waitingCount = 0;
  bool _isReady = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _services.platform.onNewIntent = _handleIntent;
    _refresh();
    if (_waitingCount > 0) unawaited(_services.platform.startSending());
    _handleIntent();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    setState(_refresh);
    // The frame may be reachable now
    if (_waitingCount > 0) unawaited(_services.platform.startSending());
  }

  void _refresh() {
    _frames = _services.frames.load();
    _waitingCount = _services.outbox
        .load()
        .where((item) => !(item.result?.hasArrived ?? false))
        .length;
  }

  Future<void> _handleIntent() async {
    final link = await _services.platform.takeLink();
    final files = await _services.platform.takeSharedFiles();
    if (!mounted) return;
    setState(() => _isReady = true);
    if (link != null) return _connect(link);
    if (files == null || files.isEmpty) return;
    if (_frames.isEmpty) {
      await confirm(context, text: t.notConnected, yes: t.next, canCancel: false);
      return;
    }
    // What was shared before and not sent is replaced
    Navigator.popUntil(context, (route) => route.isFirst);
    await _open(ShareScreen(services: _services, files: files));
  }

  Future<void> _open(Widget page) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => page),
    );
    if (mounted) setState(_refresh);
  }

  /// Connects with the frame whose upload page opened [link].
  Future<void> _connect(Uri link) async {
    final host = link.queryParameters['address'] ?? '';
    final port = int.tryParse(link.queryParameters['port'] ?? '');
    final key = link.queryParameters['key'] ?? '';
    final isAddress =
        InternetAddress.tryParse(host)?.type == InternetAddressType.IPv4;
    if (link.host != 'connect' || !isAddress || port == null || key.isEmpty) {
      return;
    }
    Navigator.popUntil(context, (route) => route.isFirst);

    final address = FrameAddress(host, port);
    final client = FrameClient(address, key);
    final Map<String, dynamic> description;
    try {
      description = await client.describe();
    } on FrameUnreachable {
      if (mounted) {
        await confirm(
          context,
          text: t.connectFailed,
          yes: t.next,
          canCancel: false,
        );
      }
      return;
    } finally {
      client.close();
    }
    if (!mounted) return;

    // The same frame may be here already, also with a key it no longer accepts
    final known = _frames.where((frame) {
      final last = _services.frames.addressOf(frame);
      return frame.key == key || (last?.host == host && last?.port == port);
    }).firstOrNull;
    final name =
        known?.name ?? await _askName(t.defaultFrameName) ?? t.defaultFrameName;
    final frame = Frame(id: known?.id ?? randomId(), name: name, key: key);
    _services.frames
      ..put(frame)
      ..remember(frame, address: address, description: description);
    if (!mounted) return;
    setState(_refresh);
    if (!await _services.platform.canSeeLocations() && mounted) {
      await confirm(
        context,
        title: t.permissionTitle,
        text: t.permissionText,
        yes: t.next,
        canCancel: false,
      );
      await _services.platform.askForPermissions();
    }
    if (mounted) showNote(context, '${t.connected}: $name');
  }

  Future<String?> _askName(String name) async {
    final controller = TextEditingController(text: name)
      ..selection = TextSelection(baseOffset: 0, extentOffset: name.length);
    final answer = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.nameQuestion),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 30,
          textCapitalization: TextCapitalization.sentences,
          onSubmitted: (value) => Navigator.pop(context, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: Text(t.save),
          ),
        ],
      ),
    );
    final clean = answer?.trim() ?? '';
    return clean.isEmpty ? null : clean;
  }

  Future<void> _rename(Frame frame) async {
    final name = await _askName(frame.name);
    if (name == null || !mounted) return;
    _services.frames.put(Frame(id: frame.id, name: name, key: frame.key));
    setState(_refresh);
  }

  Future<void> _disconnect(Frame frame) async {
    final isSure = await confirm(
      context,
      text: t.disconnectQuestion(frame.name),
      yes: t.disconnect,
    );
    if (!isSure || !mounted) return;
    _services.frames.remove(frame);
    setState(_refresh);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t.appName)),
      body: !_isReady
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_waitingCount > 0) _buildWaiting(),
                  for (final frame in _frames) _buildFrame(frame),
                  if (_frames.isEmpty)
                    _buildSteps(t.noFrameTitle, t.connectSteps)
                  else ...[
                    _buildSteps(t.howToSendTitle, t.sendSteps),
                    ExpansionTile(
                      title: Text(t.connectAnother),
                      shape: const Border(),
                      children: [_buildSteps(null, t.connectSteps)],
                    ),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _buildWaiting() => Card.filled(
    color: Theme.of(context).colorScheme.tertiaryContainer,
    child: ListTile(
      leading: const Icon(Icons.schedule),
      title: Text(t.waiting(_waitingCount)),
      trailing: TextButton(
        onPressed: () => _open(SendingScreen(services: _services)),
        child: Text(t.show),
      ),
    ),
  );

  Widget _buildFrame(Frame frame) => Card.filled(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.photo_size_select_actual_outlined),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  frame.name,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              PopupMenuButton<void Function()>(
                onSelected: (action) => action(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: () => _rename(frame),
                    child: Text(t.rename),
                  ),
                  PopupMenuItem(
                    value: () => _disconnect(frame),
                    child: Text(t.disconnect),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: OutlinedButton.icon(
              icon: const Icon(Icons.history),
              label: Text(t.recent),
              onPressed: () =>
                  _open(RecentScreen(services: _services, frame: frame)),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _buildSteps(String? title, List<String> steps) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 24, 8, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null) ...[
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
        ],
        for (final (index, step) in steps.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(radius: 16, child: Text('${index + 1}')),
                const SizedBox(width: 16),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(step),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}
