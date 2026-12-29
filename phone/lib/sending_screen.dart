import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'frame_client.dart';
import 'main.dart';
import 'outbox.dart';
import 'texts.dart';
import 'widgets.dart';

/// Shows what happens to the photos in the outbox. They are sent in the
/// background, so this page can be left at any time.
class SendingScreen extends StatefulWidget {
  const SendingScreen({super.key, required this.services});

  final Services services;

  @override
  State<SendingScreen> createState() => _SendingScreenState();
}

class _SendingScreenState extends State<SendingScreen> {
  final Texts t = Texts.current;
  late final Timer _timer;
  List<OutboxItem> _items = [];
  late SenderState _state;

  Outbox get _outbox => widget.services.outbox;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => setState(_refresh),
    );
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  void _refresh() {
    _items = _outbox.load();
    _state = _outbox.state;
  }

  void _retry() {
    for (final item in _items) {
      final result = item.result;
      if (result != null && !result.hasArrived) _outbox.retry(item);
    }
    widget.services.platform.startSending();
    setState(_refresh);
  }

  Future<void> _discard(List<OutboxItem> items) async {
    final isSure = await confirm(
      context,
      text: t.discardQuestion(items.length),
      yes: t.discard,
    );
    if (!isSure || !mounted) return;
    items.forEach(_outbox.remove);
    setState(_refresh);
    if (_items.isEmpty) Navigator.pop(context);
  }

  Future<void> _close() async {
    // Problems stay until the user has decided what to do about them
    if (_items.every((item) => item.result?.hasArrived ?? false)) {
      _outbox.removeFinished();
    }
    Navigator.popUntil(context, (route) => route.isFirst);
    await SystemNavigator.pop(); // Back to the gallery
  }

  @override
  Widget build(BuildContext context) {
    final waiting = _items.where((item) => item.result == null).toList();
    final arrived = _items
        .where((item) => item.result?.hasArrived ?? false)
        .length;
    final hasProblems = arrived + waiting.length < _items.length;
    final isSending = waiting.isNotEmpty && !_isUnreachable;
    final headline = isSending
        ? t.sending(_items.length - waiting.length + 1, _items.length)
        : arrived == _items.length
        ? t.allArrived(arrived)
        : t.someArrived(arrived, _items.length);
    final notArrived = _items
        .where((item) => !(item.result?.hasArrived ?? false))
        .toList();

    return Scaffold(
      appBar: AppBar(title: Text(t.appName)),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Icon(
                    isSending
                        ? Icons.cloud_upload_outlined
                        : arrived == _items.length
                        ? Icons.check_circle
                        : Icons.schedule,
                    size: 72,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    headline,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 16),
                  if (isSending) LinearProgressIndicator(value: _progress),
                  if (waiting.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        _isUnreachable ? t.frameNotFound : t.mayLeave,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  for (final item in _items) _buildItem(item),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  if (notArrived.isNotEmpty && !isSending) ...[
                    OutlinedButton(
                      onPressed: _retry,
                      child: Text(t.tryAgain),
                    ),
                    OutlinedButton(
                      onPressed: () => _discard(notArrived),
                      child: Text(t.discard),
                    ),
                  ],
                  FilledButton(
                    onPressed: _close,
                    child: Text(hasProblems || waiting.isEmpty ? t.done : t.closeApp),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// True while nothing is being sent because the frame did not answer.
  bool get _isUnreachable => _state.itemId == null && _state.hasNotFound;

  double get _progress {
    final total = _items.fold(0, (sum, item) => sum + item.size);
    final sent = _items
        .where((item) => item.result != null)
        .fold(0, (sum, item) => sum + item.size);
    final current = _items.any(
      (item) => item.id == _state.itemId && item.result == null,
    );
    return total == 0
        ? 0
        : ((sent + (current ? _state.sentBytes : 0)) / total).clamp(0, 1);
  }

  Widget _buildItem(OutboxItem item) {
    final result = item.result;
    final colors = Theme.of(context).colorScheme;
    final (icon, text) = switch (result) {
      null => (Icons.schedule, t.statusWaiting),
      SendResult.saved => (Icons.check, t.statusSaved),
      SendResult.duplicate => (Icons.check, t.statusDuplicate),
      SendResult.unsupported => (Icons.error_outline, t.statusUnsupported),
      SendResult.tooLarge => (Icons.error_outline, t.statusTooLarge),
      SendResult.noSpace => (Icons.error_outline, t.statusNoSpace),
      SendResult.failed => (Icons.error_outline, t.statusFailed),
    };
    final isProblem = result != null && !result.hasArrived;
    return ListTile(
      dense: true,
      leading: Icon(icon, color: isProblem ? colors.error : colors.primary),
      title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(text),
    );
  }
}
