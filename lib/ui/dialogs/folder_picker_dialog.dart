import 'dart:io';

import 'package:flutter/material.dart';
import 'package:logging/logging.dart';

import '../../domain/models/media_type.dart';
import '../../l10n/app_localizations.dart';
import '../widgets/settings_controls.dart';

final _log = Logger('FolderPickerDialog');

/// Lets the user browse to a folder below one of [roots], starting with
/// [initialPath]. Returns null if none was picked.
///
/// Replaces the folder picker of Android, which many photo frames lack.
Future<String?> pickFolder(
  BuildContext context, {
  required List<String> roots,
  required String initialPath,
}) {
  return showDialog<String>(
    context: context,
    builder: (context) {
      final s = SettingsScale.factorFor(MediaQuery.sizeOf(context));
      return SettingsScale(
        scale: s,
        child: Theme(
          data: settingsTheme(),
          child: Dialog(
            insetPadding: EdgeInsets.all(40 * s),
            backgroundColor: SettingsColors.panel,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(32 * s),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 1200 * s),
              child: _FolderPicker(roots: roots, initialPath: initialPath),
            ),
          ),
        ),
      );
    },
  );
}

class _FolderPicker extends StatefulWidget {
  const _FolderPicker({required this.roots, required this.initialPath});

  final List<String> roots;
  final String initialPath;

  @override
  State<_FolderPicker> createState() => _FolderPickerState();
}

class _FolderPickerState extends State<_FolderPicker> {
  /// The open folder, or null for the list of storages.
  String? _path;
  List<String> _folders = const [];
  int _photoCount = 0;
  bool _isLoading = true;
  bool _isUnreadable = false;

  @override
  void initState() {
    super.initState();
    _openInitial();
  }

  String? _rootOf(String path) => widget.roots
      .where((root) => path == root || path.startsWith('$root/'))
      .firstOrNull;

  /// The chosen folder may be gone, so this goes up until one exists.
  Future<void> _openInitial() async {
    var path = widget.initialPath;
    if (_rootOf(path) == null) path = widget.roots.first;
    while (!widget.roots.contains(path) && !await Directory(path).exists()) {
      path = _parentOf(path);
    }
    if (mounted) await _open(path);
  }

  String _parentOf(String path) => path.substring(0, path.lastIndexOf('/'));

  String _nameOf(String path) => path.substring(path.lastIndexOf('/') + 1);

  Future<void> _open(String? path) async {
    setState(() {
      _path = path;
      _folders = path == null ? widget.roots : const [];
      _photoCount = 0;
      _isLoading = path != null;
      _isUnreadable = false;
    });
    if (path == null) return;

    final folders = <String>[];
    var photoCount = 0;
    var isUnreadable = false;
    try {
      await for (final entity in Directory(path).list(followLinks: false)) {
        // Hidden folders hold no photos to show, such as .stversions
        if (_nameOf(entity.path).startsWith('.')) continue;
        if (entity is Directory) {
          folders.add(entity.path);
        } else if (isSlideshowFile(entity.path)) {
          photoCount++;
        }
      }
    } on FileSystemException catch (e) {
      _log.warning('Cannot read $path', e);
      isUnreadable = true;
    }
    folders.sort(
      (a, b) => _nameOf(a).toLowerCase().compareTo(_nameOf(b).toLowerCase()),
    );
    // Another folder may have been opened in the meantime
    if (!mounted || _path != path) return;
    setState(() {
      _folders = folders;
      _photoCount = photoCount;
      _isLoading = false;
      _isUnreadable = isUnreadable;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final s = SettingsScale.of(context);
    final path = _path;
    final atRoot = path != null && widget.roots.contains(path);
    final canGoUp = path != null && (!atRoot || widget.roots.length > 1);
    final iconSize = 36 * s;

    return Padding(
      padding: EdgeInsets.all(32 * s),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16 * s,
        children: [
          Text(
            l10n.selectPhotoFolder,
            style: TextStyle(fontSize: 36 * s, height: 1.2),
          ),
          if (path != null)
            Text(
              path,
              style: TextStyle(fontSize: 26 * s, color: SettingsColors.accent),
            ),
          if (path != null && !_isLoading)
            SettingsHint(
              _isUnreadable
                  ? l10n.folderUnreadable
                  : l10n.folderPhotoCount(_photoCount),
            ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : Material(
                    color: SettingsColors.background,
                    borderRadius: BorderRadius.circular(24 * s),
                    clipBehavior: Clip.antiAlias,
                    child: ListView(
                      // Starts at the top again in every folder
                      key: ValueKey(path),
                      children: [
                        if (canGoUp)
                          SettingsRow(
                            title: l10n.folderUp,
                            onTap: () => _open(atRoot ? null : _parentOf(path)),
                            control: Icon(Icons.arrow_upward, size: iconSize),
                          ),
                        for (final folder in _folders)
                          SettingsRow(
                            title: path == null ? folder : _nameOf(folder),
                            onTap: () => _open(folder),
                            control: Icon(Icons.chevron_right, size: iconSize),
                          ),
                      ],
                    ),
                  ),
          ),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 16 * s,
            runSpacing: 16 * s,
            children: [
              SettingsButton(
                label: l10n.cancel,
                onPressed: () => Navigator.of(context).pop(),
              ),
              SettingsButton(
                label: l10n.folderUse,
                selected: true,
                onPressed: path == null || _isLoading || _isUnreadable
                    ? null
                    : () => Navigator.of(context).pop(path),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
