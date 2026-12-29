import '../models/photo_entry.dart';

abstract class PhotoRepository {
  /// The current list of available photos.
  List<PhotoEntry> get photos;

  /// Stream that emits an event whenever the photo list changes.
  Stream<void> get onPhotosChanged;

  /// Initializes the repository (e.g. starts scanning/watching).
  Future<void> initialize();
  
  /// Reinitializes the repository (e.g. when photo directory changes).
  /// Clears current state and rescans from the new directory.
  Future<void> reinitialize();

  /// Looks for new and missing photos now, and completes when [photos] is up to
  /// date.
  Future<void> refresh();

  /// Deletes the file of [photo] and removes it from [photos].
  /// Returns false if the photo is still there. A photo that is already gone
  /// counts as deleted.
  Future<bool> deletePhoto(PhotoEntry photo);

  /// Cleans up resources (e.g. file watchers).
  void dispose();
}
