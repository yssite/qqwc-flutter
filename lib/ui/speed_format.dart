class SpeedDisplay {
  const SpeedDisplay(this.text, this.unit);

  final String text;
  final String unit;

  String get label => '$text $unit';
}

/// Formats a speed stored in Mbps for display.
SpeedDisplay formatSpeed(double mbps, bool inMBps, {bool compactMbps = false}) {
  if (inMBps) return SpeedDisplay((mbps / 8).toStringAsFixed(1), 'MB/s');
  return SpeedDisplay(
    mbps.toStringAsFixed(compactMbps && mbps >= 1000 ? 0 : 1),
    'Mbps',
  );
}
