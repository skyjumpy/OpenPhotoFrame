import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';

import 'photo_layout.dart';
import 'texts.dart';

/// Shows a photo as it will look on the frame, and lets the user move it.
class PhotoPreview extends StatelessWidget {
  const PhotoPreview({
    super.key,
    required this.screen,
    required this.picture,
    required this.layout,
    required this.choice,
    required this.onChanged,
  });

  final FrameScreen screen;
  final ImageProvider picture;
  final PhotoLayout layout;
  final PhotoChoice choice;
  final ValueChanged<PhotoChoice> onChanged;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: screen.size.aspectRatio,
      child: Container(
        foregroundDecoration: BoxDecoration(
          border: Border.all(color: const Color(0xFF2B2E33), width: 6),
          borderRadius: BorderRadius.circular(12),
        ),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.black,
          borderRadius: BorderRadius.circular(12),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (!layout.isInPair) return _buildPhoto(constraints.maxHeight);
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _buildPhoto(constraints.maxHeight)),
                const SizedBox(width: 2),
                Expanded(
                  child: ColoredBox(
                    color: const Color(0xFF15171A),
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          Texts.current.secondPhoto,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFFA9AFB8),
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildPhoto(double height) {
    final fit = choice.fit ?? layout.automaticFit;
    final hidden = layout.hiddenHeight(fit) * height;
    final photo = Stack(
      fit: StackFit.expand,
      children: [
        if (fit == PhotoFit.whole && screen.blurBorders)
          ClipRect(
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(
                sigmaX: 12,
                sigmaY: 12,
                tileMode: TileMode.mirror,
              ),
              child: Image(
                image: picture,
                fit: BoxFit.cover,
                gaplessPlayback: true,
              ),
            ),
          ),
        Image(
          image: picture,
          fit: fit == PhotoFit.fill ? BoxFit.cover : BoxFit.contain,
          alignment: fit == PhotoFit.fill
              ? Alignment(0, choice.position)
              : Alignment.center,
          gaplessPlayback: true,
        ),
        if (hidden > 0)
          const Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: EdgeInsets.all(12),
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: Colors.black54,
                  shape: StadiumBorder(),
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                  child: Icon(Icons.swap_vert, color: Colors.white),
                ),
              ),
            ),
          ),
      ],
    );
    if (hidden == 0) return photo;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: (details) => onChanged(
        PhotoChoice(
          fit: choice.fit,
          position: clampDouble(
            choice.position - 2 * details.delta.dy / hidden,
            -1,
            1,
          ),
        ),
      ),
      child: photo,
    );
  }
}

/// The preview together with the buttons and the comment that belong to it.
class PhotoEditor extends StatelessWidget {
  const PhotoEditor({
    super.key,
    required this.screen,
    required this.picture,
    required this.aspectRatio,
    required this.isVideo,
    required this.choice,
    required this.onChanged,
    required this.comment,
    this.below = const [],
  });

  final FrameScreen screen;

  /// Null if there is no preview.
  final ImageProvider? picture;
  final double aspectRatio;
  final bool isVideo;
  final PhotoChoice choice;
  final ValueChanged<PhotoChoice> onChanged;
  final TextEditingController comment;
  final List<Widget> below;

  static const maxCommentLength = 100;

  @override
  Widget build(BuildContext context) {
    final t = Texts.current;
    final layout = PhotoLayout(
      screen,
      aspectRatio: aspectRatio,
      isVideo: isVideo,
    );
    final fit = choice.fit ?? layout.automaticFit;
    final canMove = layout.hiddenHeight(fit) > 0;
    final picture = this.picture;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (picture == null)
          AspectRatio(
            aspectRatio: screen.size.aspectRatio,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFF15171A),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Center(
                child: Text(
                  t.noPreview,
                  style: const TextStyle(color: Color(0xFFA9AFB8)),
                ),
              ),
            ),
          )
        else ...[
          PhotoPreview(
            screen: screen,
            picture: picture,
            layout: layout,
            choice: choice,
            onChanged: onChanged,
          ),
          // Keeps its height, so that nothing jumps
          Visibility.maintain(
            visible: canMove,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(t.moveHint, textAlign: TextAlign.center),
            ),
          ),
          if (layout.canChooseFit)
            OutlinedButton.icon(
              icon: Icon(
                fit == PhotoFit.fill ? Icons.fit_screen : Icons.fullscreen,
              ),
              label: Text(fit == PhotoFit.fill ? t.showWhole : t.fill),
              onPressed: () {
                final other = fit == PhotoFit.fill
                    ? PhotoFit.whole
                    : PhotoFit.fill;
                onChanged(
                  PhotoChoice(
                    fit: other == layout.automaticFit ? null : other,
                    position: choice.position,
                  ),
                );
              },
            ),
        ],
        const SizedBox(height: 20),
        TextField(
          controller: comment,
          maxLength: maxCommentLength,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            labelText: t.comment,
            helperText: t.commentHint,
            border: const OutlineInputBorder(),
          ),
        ),
        ...below,
      ],
    );
  }
}

/// A message with a picture in the middle of the page.
class PageMessage extends StatelessWidget {
  const PageMessage({
    super.key,
    required this.icon,
    required this.text,
    this.action,
  });

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        children: [
          Icon(icon, size: 72, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 24),
          Text(
            text,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          if (action != null) ...[const SizedBox(height: 32), action!],
        ],
      ),
    ),
  );
}

/// Asks a question. Returns true if the user agrees.
Future<bool> confirm(
  BuildContext context, {
  String? title,
  required String text,
  required String yes,
  bool canCancel = true,
}) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: canCancel,
      builder: (context) => AlertDialog(
        title: title == null ? null : Text(title),
        content: SingleChildScrollView(child: Text(text)),
        actions: [
          if (canCancel)
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(Texts.current.cancel),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(yes),
          ),
        ],
      ),
    ) ??
    false;

void showNote(BuildContext context, String text) =>
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));

/// Width / height of a picture as it is shown. Throws if it can't be read.
Future<double> readAspectRatio(ImageProvider picture) {
  final result = Completer<double>();
  final stream = picture.resolve(ImageConfiguration.empty);
  late ImageStreamListener listener;
  listener = ImageStreamListener(
    (info, _) {
      if (!result.isCompleted) {
        result.complete(info.image.width / info.image.height);
      }
      info.dispose();
      stream.removeListener(listener);
    },
    onError: (error, stackTrace) {
      if (!result.isCompleted) result.completeError(error, stackTrace);
      stream.removeListener(listener);
    },
  );
  stream.addListener(listener);
  return result.future;
}
