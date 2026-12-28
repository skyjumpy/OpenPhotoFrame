import '../models/photo_entry.dart';

abstract class PlaylistStrategy {
  /// Selects the next photo to display from the list of available photos.
  /// [availablePhotos] is the list of all photos on the device.
  /// [history] is a list of recently shown photos (optional context).
  PhotoEntry? nextPhoto(List<PhotoEntry> availablePhotos);
  
  /// Returns a unique identifier for this strategy (e.g. "weighted_freshness")
  String get id;
  
  /// Returns a human readable name (e.g. "Smart Shuffle")
  String get name;
}

/// A strategy that works through the photos and remembers how far it got,
/// also when the app is restarted.
abstract class OrderedPlaylistStrategy implements PlaylistStrategy {
  /// Called once with all photos before the first one is picked.
  Future<void> prepare(List<PhotoEntry> availablePhotos);

  /// Selects a second photo to show next to the one picked last: the one that
  /// would come soonest among those for which [isSuitable] is true. It does not
  /// come again at its normal turn. Returns null if there is none.
  PhotoEntry? nextPartner(
    List<PhotoEntry> availablePhotos,
    bool Function(PhotoEntry) isSuitable,
  );

  /// Counts [photo] as shown, although it was not picked by this strategy.
  void markShown(PhotoEntry photo);

  /// Starts from the beginning, because the photos are different ones.
  void reset();
}
