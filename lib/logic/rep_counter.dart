class RepCounter {
  RepCounter({required this.bottomKneeAngle});

  final double bottomKneeAngle;

  int reps = 0;
  String phase = 'unknown';
  bool bottomReached = false;

  String update(String prediction, double avgKneeAngle) {
    if (prediction == 'squats_down' && avgKneeAngle <= bottomKneeAngle) {
      bottomReached = true;
      phase = 'down';
    } else if (prediction == 'squats_up' && bottomReached) {
      reps += 1;
      bottomReached = false;
      phase = 'up';
    }

    return phase;
  }

  void reset() {
    reps = 0;
    phase = 'unknown';
    bottomReached = false;
  }
}
