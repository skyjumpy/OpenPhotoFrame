/// What the slideshow can show, judged by the file name.
///
/// Videos and HEIC pictures need Android to read them, Flutter can't.
library;

const _pictureExtensions = {'jpg', 'jpeg', 'png', 'webp'};
const _heicExtensions = {'heic', 'heif'};
const _videoExtensions = {'mp4', 'm4v', 'mov', '3gp', 'mkv', 'webm'};

String _extension(String path) => path.split('.').last.toLowerCase();

bool isHeicFile(String path) => _heicExtensions.contains(_extension(path));

bool isVideoFile(String path) => _videoExtensions.contains(_extension(path));

/// True for everything the slideshow shows: pictures and videos.
bool isSlideshowFile(String path) =>
    _pictureExtensions.contains(_extension(path)) ||
    isHeicFile(path) ||
    isVideoFile(path);
