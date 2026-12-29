import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import 'main.dart';
import 'photo_layout.dart';
import 'platform.dart' hide Platform;
import 'sending_screen.dart';
import 'storage.dart';
import 'texts.dart';
import 'widgets.dart';

/// A shared photo that was not sent yet.
class _Draft {
  _Draft(this.source, this.file);

  final SharedFile source;
  final File file;
  final comment = TextEditingController();

  bool isLoaded = false;
  bool isUnreadable = false;
  bool hasLocation = false;
  ImageProvider? picture;
  double aspectRatio = 1;
  PhotoChoice choice = const PhotoChoice();

  bool get isMovie => isVideo(source.name);

  /// What the frame should know about the photo. Only what was really chosen,
  /// the rest follows the settings there.
  Map<String, String> details(FrameScreen screen) {
    final layout = PhotoLayout(
      screen,
      aspectRatio: aspectRatio,
      isVideo: isMovie,
    );
    final fit = choice.fit ?? layout.automaticFit;
    final isMoved =
        picture != null &&
        choice.position != 0 &&
        layout.hiddenHeight(fit) > 0;
    final text = comment.text.trim();
    return {
      if (source.modified != null) 'modified': '${source.modified}',
      // A position has no effect if the settings change to show whole photos
      if (picture != null && (choice.fit != null || isMoved)) 'fit': fit.name,
      if (isMoved) 'position': choice.position.toStringAsFixed(3),
      if (layout.isPortraitAlone) 'portraitAlone': 'true',
      if (text.isNotEmpty) 'comment': text,
    };
  }
}

/// Shows the shared photos as they will look on the frame. The user can adjust
/// them, or send them right away.
class ShareScreen extends StatefulWidget {
  const ShareScreen({super.key, required this.services, required this.files});

  final Services services;
  final List<SharedFile> files;

  @override
  State<ShareScreen> createState() => _ShareScreenState();
}

class _ShareScreenState extends State<ShareScreen> {
  static int _count = 0; // Makes the folder of each page different

  final Texts t = Texts.current;
  final _pages = PageController();
  late final List<Frame> _frames = widget.services.frames.load();
  late Frame _frame;
  late final Directory _folder;
  late final List<_Draft> _drafts;
  int _index = 0;
  bool _canSeeLocations = true;
  bool _isSent = false;

  FrameScreen get _screen =>
      FrameScreen.fromJson(widget.services.frames.descriptionOf(_frame));

  @override
  void initState() {
    super.initState();
    final lastUsed = widget.services.frames.lastUsed;
    _frame = _frames.firstWhere(
      (frame) => frame.id == lastUsed,
      orElse: () => _frames.first,
    );
    // Left over from an earlier time
    final all = widget.services.drafts;
    if (_count == 0 && all.existsSync()) all.deleteSync(recursive: true);
    _folder = Directory('${all.path}/${_count++}')..createSync(recursive: true);
    _drafts = [
      for (final (index, file) in widget.files.indexed)
        _Draft(file, File('${_folder.path}/$index')),
    ];
    _load();
    _askFrame();
  }

  @override
  void dispose() {
    _isSent = true; // Stops _load
    for (final draft in _drafts) {
      draft.comment.dispose();
    }
    _pages.dispose();
    if (_folder.existsSync()) _folder.deleteSync(recursive: true);
    super.dispose();
  }

  /// Copies the files, because the other app allows access only for a while.
  Future<void> _load() async {
    _canSeeLocations = await widget.services.platform.canSeeLocations();
    for (final draft in [..._drafts]) {
      if (!mounted || _isSent) return;
      if (!draft.isLoaded) await _loadDraft(draft);
      if (mounted) setState(() {});
    }
  }

  Future<void> _loadDraft(_Draft draft) async {
    final platform = widget.services.platform;
    final path = draft.file.path;
    try {
      draft.hasLocation = await platform.copy(draft.source, path);
    } catch (_) {
      draft
        ..isUnreadable = true
        ..isLoaded = true;
      return;
    }
    try {
      final name = draft.source.name;
      final ImageProvider picture = draft.isMovie || isHeic(name)
          ? MemoryImage(await platform.loadStill(path, isVideo: draft.isMovie))
          : ResizeImage(
              FileImage(draft.file),
              width: 1200,
              height: 1200,
              policy: ResizeImagePolicy.fit,
            );
      draft
        ..aspectRatio = await readAspectRatio(picture)
        ..picture = picture;
    } catch (_) {
      // Can still be sent, the frame may be able to show it
    }
    draft.isLoaded = true;
  }

  /// The settings of the frame may have changed since the last time.
  Future<void> _askFrame() async {
    final frame = _frame;
    try {
      (await widget.services.frames.connect(frame)).close();
      if (mounted) setState(() {});
    } catch (_) {
      // Not at home. What is known has to do.
    }
  }

  void _choose(Frame frame) {
    setState(() => _frame = frame);
    _askFrame();
  }

  Future<void> _allowLocations() async {
    final isAllowed = await widget.services.platform.askForPermissions();
    if (!isAllowed || !mounted) return;
    setState(() {
      _canSeeLocations = true;
      for (final draft in _drafts) {
        draft.isLoaded = false;
      }
    });
    await _load();
  }

  void _leaveOut(_Draft draft) {
    if (_drafts.length == 1) return Navigator.pop(context);
    setState(() {
      _drafts.remove(draft);
      _index = _index.clamp(0, _drafts.length - 1);
    });
  }

  List<_Draft> get _sendable =>
      _drafts.where((draft) => !draft.isUnreadable).toList();

  Future<void> _send() async {
    _isSent = true;
    final Services(:outbox, :frames, :platform) = widget.services;
    outbox.removeFinished();
    frames.lastUsed = _frame.id;
    for (final draft in _sendable) {
      outbox.add(
        draft.file,
        frameId: _frame.id,
        name: draft.source.name,
        details: draft.details(_screen),
      );
    }
    unawaited(platform.startSending());
    await Navigator.pushReplacement(
      context,
      MaterialPageRoute<void>(
        builder: (_) => SendingScreen(services: widget.services),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final count = _drafts.length;
    final isLoading = _drafts.any((draft) => !draft.isLoaded);
    final hasPhotos = _drafts.any((draft) => !draft.isMovie);
    return Scaffold(
      appBar: AppBar(
        title: Text(count == 1 ? _frame.name : t.photoOf(_index + 1, count)),
        actions: [
          TextButton(
            onPressed: () => _leaveOut(_drafts[_index]),
            child: Text(t.leaveOut),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_frames.length > 1) _buildFrameChoice(),
            Expanded(
              child: PageView.builder(
                controller: _pages,
                itemCount: count,
                onPageChanged: (index) => setState(() => _index = index),
                itemBuilder: (_, index) => _buildDraft(_drafts[index]),
              ),
            ),
            if (count > 1) _buildStrip(),
            if (!_canSeeLocations && hasPhotos)
              Padding(
                padding: const EdgeInsets.only(left: 16, right: 8),
                child: Row(
                  children: [
                    Expanded(child: Text(t.locationMissing)),
                    TextButton(
                      onPressed: _allowLocations,
                      child: Text(t.allow),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  icon: isLoading
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send),
                  label: Text(isLoading ? t.loading : t.send(_sendable.length)),
                  onPressed: isLoading || _sendable.isEmpty ? null : _send,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFrameChoice() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(
      spacing: 8,
      children: [
        Text(t.to),
        for (final frame in _frames)
          ChoiceChip(
            label: Text(frame.name),
            selected: frame == _frame,
            onSelected: (_) => _choose(frame),
          ),
      ],
    ),
  );

  Widget _buildDraft(_Draft draft) {
    if (draft.isUnreadable) {
      return PageMessage(icon: Icons.broken_image_outlined, text: t.unreadable);
    }
    if (!draft.isLoaded) {
      return const Center(child: CircularProgressIndicator());
    }
    return PhotoEditor(
      key: ValueKey(draft),
      screen: _screen,
      picture: draft.picture,
      aspectRatio: draft.aspectRatio,
      isVideo: draft.isMovie,
      choice: draft.choice,
      onChanged: (choice) => setState(() => draft.choice = choice),
      comment: draft.comment,
      below: [
        if (draft.hasLocation)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                const Icon(Icons.place_outlined, size: 20),
                const SizedBox(width: 8),
                Text(t.hasLocation),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildStrip() => SizedBox(
    height: 64,
    child: ListView.builder(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      itemCount: _drafts.length,
      itemBuilder: (context, index) {
        final picture = _drafts[index].picture;
        return GestureDetector(
          onTap: () => _pages.animateToPage(
            index,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          ),
          child: Container(
            width: 56,
            margin: const EdgeInsets.all(4),
            clipBehavior: Clip.antiAlias,
            foregroundDecoration: index == _index
                ? BoxDecoration(
                    border: Border.all(
                      color: Theme.of(context).colorScheme.primary,
                      width: 3,
                    ),
                    borderRadius: BorderRadius.circular(8),
                  )
                : null,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
            child: picture == null
                ? null
                : Image(
                    // Many large pictures would need too much memory
                    image: ResizeImage(
                      picture is ResizeImage ? picture.imageProvider : picture,
                      width: 200,
                    ),
                    fit: BoxFit.cover,
                  ),
          ),
        );
      },
    ),
  );
}
