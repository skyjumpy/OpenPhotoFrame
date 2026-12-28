import 'dart:async';

import 'package:flutter/material.dart';

import '../../domain/models/photo_entry.dart';
import '../../l10n/app_localizations.dart';
import 'photo_slide.dart';
import 'settings_controls.dart';

/// Something that can be done with the current photo.
class PhotoAction {
  const PhotoAction({
    required this.icon,
    required this.label,
    required this.onSelected,
  });

  final IconData icon;
  final String label;

  /// Runs after the menu has closed.
  final FutureOr<void> Function() onSelected;
}

/// Closes a menu nobody uses, so an unattended frame always returns to the
/// slideshow.
const photoMenuIdleTimeout = Duration(seconds: 30);

/// How long the button that deletes a photo stays disabled, so that a quick
/// second tap on the menu cannot hit it.
const deleteButtonDelay = Duration(seconds: 1);

/// Lets the user pick one of [actions] and runs it. Completes when the action
/// is done, or when the menu was closed without choosing one.
Future<void> showPhotoActionsMenu(
  BuildContext context,
  List<PhotoAction> actions,
) async {
  final action = await _showBottomPanel<PhotoAction>(
    context,
    (_) => _ActionsPanel(actions: actions),
  );
  await action?.onSelected();
}

/// Asks whether to delete [photo]. Returns true only if the user confirms.
Future<bool> confirmPhotoDeletion(
  BuildContext context,
  PhotoEntry photo, {
  required Size screenSize,
}) async {
  final confirmed = await _showBottomPanel<bool>(
    context,
    (_) => _DeletePanel(photo: photo, screenSize: screenSize),
  );
  return confirmed ?? false;
}

Future<T?> _showBottomPanel<T>(BuildContext context, WidgetBuilder builder) {
  return showDialog<T>(
    context: context,
    barrierColor: Colors.black38,
    builder: (_) => _BottomPanel(child: Builder(builder: builder)),
  );
}

/// Panel at the bottom of the screen, so the photo stays visible above it.
class _BottomPanel extends StatefulWidget {
  const _BottomPanel({required this.child});

  final Widget child;

  @override
  State<_BottomPanel> createState() => _BottomPanelState();
}

class _BottomPanelState extends State<_BottomPanel> {
  Timer? _idleTimer;

  @override
  void initState() {
    super.initState();
    _restartIdleTimer();
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    super.dispose();
  }

  void _restartIdleTimer() {
    _idleTimer?.cancel();
    _idleTimer = Timer(photoMenuIdleTimeout, () {
      if (ModalRoute.of(context)?.isCurrent ?? false) {
        Navigator.of(context).pop();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = SettingsScale.factorFor(MediaQuery.sizeOf(context));
    return SettingsScale(
      scale: s,
      child: Theme(
        data: settingsTheme(),
        child: SafeArea(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: EdgeInsets.all(40 * s),
              child: Listener(
                onPointerDown: (_) => _restartIdleTimer(),
                child: Material(
                  color: SettingsColors.panel,
                  borderRadius: BorderRadius.circular(32 * s),
                  clipBehavior: Clip.antiAlias,
                  child: SingleChildScrollView(
                    padding: EdgeInsets.all(32 * s),
                    child: widget.child,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ActionsPanel extends StatelessWidget {
  const _ActionsPanel({required this.actions});

  final List<PhotoAction> actions;

  @override
  Widget build(BuildContext context) {
    final gap = 20 * SettingsScale.of(context);
    return Wrap(
      spacing: gap,
      runSpacing: gap,
      alignment: WrapAlignment.center,
      children: [
        for (final action in actions)
          _ActionTile(
            icon: action.icon,
            label: action.label,
            onPressed: () => Navigator.of(context).pop(action),
          ),
        _ActionTile(
          icon: Icons.close,
          label: AppLocalizations.of(context)!.cancel,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final s = SettingsScale.of(context);
    return SizedBox(
      width: 260 * s,
      height: 200 * s,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          backgroundColor: SettingsColors.control,
          foregroundColor: SettingsColors.text,
          padding: EdgeInsets.all(16 * s),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24 * s),
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 64 * s, color: SettingsColors.text),
            SizedBox(height: 12 * s),
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 26 * s, height: 1.2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DeletePanel extends StatefulWidget {
  const _DeletePanel({required this.photo, required this.screenSize});

  final PhotoEntry photo;
  final Size screenSize;

  @override
  State<_DeletePanel> createState() => _DeletePanelState();
}

class _DeletePanelState extends State<_DeletePanel> {
  static const _deleteColor = Color(0xFFC62828);

  late final Timer _delay;
  bool _canDelete = false;

  @override
  void initState() {
    super.initState();
    _delay = Timer(deleteButtonDelay, () => setState(() => _canDelete = true));
  }

  @override
  void dispose() {
    _delay.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final s = SettingsScale.of(context);
    final buttonSize = Size(240 * s, SettingsScale.touch(context, 88));
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16 * s),
    );
    final buttonText =
        Theme.of(context).textTheme.labelLarge?.copyWith(fontSize: 28 * s);

    return Wrap(
      spacing: 40 * s,
      runSpacing: 24 * s,
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        // Shows which photo is meant, even if the slides are just changing.
        // Already decoded at this size for the slideshow.
        ClipRRect(
          borderRadius: BorderRadius.circular(16 * s),
          child: Image(
            image: PhotoSlide.createOptimizedProvider(
              widget.photo.file,
              widget.screenSize,
            ),
            width: 320 * s,
            height: 260 * s,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 760 * s),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.deletePhotoTitle,
                style: TextStyle(fontSize: 36 * s, height: 1.2),
              ),
              SizedBox(height: 12 * s),
              SettingsHint(l10n.deletePhotoText),
              SizedBox(height: 28 * s),
              Wrap(
                spacing: 20 * s,
                runSpacing: 20 * s,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    style: TextButton.styleFrom(
                      backgroundColor: SettingsColors.control,
                      foregroundColor: SettingsColors.text,
                      minimumSize: buttonSize,
                      shape: buttonShape,
                      textStyle: buttonText,
                    ),
                    child: Text(l10n.cancel),
                  ),
                  TextButton(
                    onPressed: _canDelete
                        ? () => Navigator.of(context).pop(true)
                        : null,
                    style: TextButton.styleFrom(
                      backgroundColor: _deleteColor,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor:
                          _deleteColor.withValues(alpha: 0.35),
                      disabledForegroundColor: Colors.white38,
                      minimumSize: buttonSize,
                      shape: buttonShape,
                      textStyle: buttonText,
                    ),
                    child: Text(l10n.deletePhotoConfirm),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
