import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'frame_client.dart';
import 'main.dart';
import 'photo_layout.dart';
import 'platform.dart' show isVideo;
import 'storage.dart';
import 'texts.dart';
import 'widgets.dart';

class _Photo {
  _Photo(this.data);

  RecentPhoto data;
  Uint8List? preview;
  bool isLoaded = false;
}

/// The photos that arrived last on the frame. Tapping one changes how it is
/// shown.
class RecentScreen extends StatefulWidget {
  const RecentScreen({super.key, required this.services, required this.frame});

  final Services services;
  final Frame frame;

  @override
  State<RecentScreen> createState() => _RecentScreenState();
}

class _RecentScreenState extends State<RecentScreen> {
  final Texts t = Texts.current;
  FrameClient? _client;
  List<_Photo>? _photos;
  bool _isUnreachable = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _client?.close();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isUnreachable = false;
      _photos = null;
    });
    try {
      _client?.close();
      final client = _client = await widget.services.frames.connect(widget.frame);
      if (!mounted) return client.close();
      final photos = [
        for (final photo in await client.recentPhotos()) _Photo(photo),
      ];
      if (!mounted) return;
      setState(() => _photos = photos);
      // One after the other, to go easy on the frame
      for (final photo in photos) {
        photo.preview = await client.loadPreview(photo.data.id);
        photo.isLoaded = true;
        if (!mounted || _photos != photos) return;
        setState(() {});
      }
    } on FrameUnreachable {
      if (mounted) setState(() => _isUnreachable = true);
    }
  }

  Future<void> _open(_Photo photo) async {
    final client = _client;
    if (client == null || !photo.isLoaded) return;
    final hasChanged = await Navigator.push(
      context,
      MaterialPageRoute<bool>(
        builder: (_) => _AdjustScreen(
          client: client,
          photo: photo,
          screen: FrameScreen.fromJson(
            widget.services.frames.descriptionOf(widget.frame),
          ),
        ),
      ),
    );
    if (hasChanged != true || !mounted) return;
    showNote(context, t.saved);
    try {
      final latest = {
        for (final data in await client.recentPhotos()) data.id: data,
      };
      photo.data = latest[photo.data.id] ?? photo.data;
    } on FrameUnreachable {
      return;
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final photos = _photos;
    return Scaffold(
      appBar: AppBar(title: Text(t.recent)),
      body: SafeArea(
        child: _isUnreachable
            ? PageMessage(
                icon: Icons.wifi_off,
                text: t.recentNotFound,
                action: OutlinedButton(
                  onPressed: _load,
                  child: Text(t.tryAgain),
                ),
              )
            : photos == null
            ? const Center(child: CircularProgressIndicator())
            : photos.isEmpty
            ? PageMessage(icon: Icons.photo_outlined, text: t.recentEmpty)
            : RefreshIndicator(
                onRefresh: _load,
                child: GridView.extent(
                  maxCrossAxisExtent: 240,
                  padding: const EdgeInsets.all(12),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  children: [for (final photo in photos) _buildPhoto(photo)],
                ),
              ),
      ),
    );
  }

  Widget _buildPhoto(_Photo photo) {
    final preview = photo.preview;
    final comment = photo.data.comment;
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _open(photo),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (preview != null)
              Ink.image(
                image: ResizeImage(MemoryImage(preview), width: 600),
                fit: BoxFit.cover,
              )
            else
              Center(
                child: photo.isLoaded
                    ? const Icon(Icons.broken_image_outlined)
                    : const CircularProgressIndicator(),
              ),
            if (isVideo(photo.data.name))
              const Center(
                child: Icon(
                  Icons.play_circle_outline,
                  size: 48,
                  color: Colors.white,
                ),
              ),
            if (comment.isNotEmpty)
              Align(
                alignment: Alignment.bottomCenter,
                child: Container(
                  width: double.infinity,
                  color: Colors.black54,
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    comment,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Changes one photo. Returns true if something was saved.
class _AdjustScreen extends StatefulWidget {
  const _AdjustScreen({
    required this.client,
    required this.photo,
    required this.screen,
  });

  final FrameClient client;
  final _Photo photo;
  final FrameScreen screen;

  @override
  State<_AdjustScreen> createState() => _AdjustScreenState();
}

class _AdjustScreenState extends State<_AdjustScreen> {
  final Texts t = Texts.current;
  late final RecentPhoto _data = widget.photo.data;
  late final _comment = TextEditingController(text: _data.comment);
  late final bool _isVideo = isVideo(_data.name);
  late final ImageProvider? _picture = widget.photo.preview == null
      ? null
      : MemoryImage(widget.photo.preview!);

  double? _aspectRatio; // Null until it is known
  bool _isPortraitAlone = false;
  PhotoChoice _choice = const PhotoChoice();
  bool _isAdjusted = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  Future<void> _prepare() async {
    final picture = _picture;
    final aspectRatio = picture == null ? 1.0 : await readAspectRatio(picture);
    if (!mounted) return;
    setState(() {
      _aspectRatio = aspectRatio;
      _isPortraitAlone = PhotoLayout(
        widget.screen,
        aspectRatio: aspectRatio,
        isVideo: _isVideo,
      ).isPortraitAlone;
      _choice = PhotoChoice(
        fit: PhotoFit.values
            .asNameMap()[_isPortraitAlone ? _data.fitAlone : _data.fit],
        position: _isPortraitAlone ? _data.positionAlone : _data.position,
      );
    });
  }

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _isSaving = true);
    try {
      final isThere = await widget.client.changePhoto(_data.id, {
        'comment': _comment.text.trim(),
        if (_isAdjusted) ...{
          'fit': _choice.fit?.name ?? 'auto',
          'position': _choice.position.toStringAsFixed(3),
          'portraitAlone': '$_isPortraitAlone',
        },
      });
      if (!mounted) return;
      if (isThere) return Navigator.pop(context, true);
      showNote(context, t.photoGone);
    } on FrameUnreachable {
      if (mounted) showNote(context, t.saveFailed);
    }
    if (mounted) setState(() => _isSaving = false);
  }

  @override
  Widget build(BuildContext context) {
    final aspectRatio = _aspectRatio;
    return Scaffold(
      appBar: AppBar(title: Text(_data.name)),
      body: SafeArea(
        child: aspectRatio == null
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  Expanded(
                    child: PhotoEditor(
                      screen: widget.screen,
                      picture: _picture,
                      aspectRatio: aspectRatio,
                      isVideo: _isVideo,
                      choice: _choice,
                      onChanged: (choice) => setState(() {
                        _choice = choice;
                        _isAdjusted = true;
                      }),
                      comment: _comment,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _isSaving ? null : _save,
                        child: Text(t.save),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
