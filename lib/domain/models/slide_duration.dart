/// The slide durations offered in the settings, in seconds.
///
/// Finer steps below one minute, then one step per minute up to 15 minutes.
const List<int> slideDurationSteps = [
  5, 10, 15, 20, 30, 45, //
  60, 120, 180, 240, 300, 360, 420, 480, 540, 600, 660, 720, 780, 840, 900,
];

/// Shortest supported slide duration.
const int minSlideDurationSeconds = 5;

/// Index of the step closest to [seconds]. On a tie the shorter step wins.
int nearestSlideDurationIndex(int seconds) {
  var best = 0;
  for (var i = 1; i < slideDurationSteps.length; i++) {
    if ((slideDurationSteps[i] - seconds).abs() <
        (slideDurationSteps[best] - seconds).abs()) {
      best = i;
    }
  }
  return best;
}
