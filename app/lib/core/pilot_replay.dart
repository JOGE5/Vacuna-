class PilotReplay {
  const PilotReplay({
    required this.testStart,
    required this.auditCutoff,
    required this.inputSha256,
    required this.series,
  });

  final String testStart;
  final String auditCutoff;
  final String inputSha256;
  final List<PilotReplaySeries> series;

  DateTime dayAt(int index) =>
      DateTime.parse('${testStart}T00:00:00Z').add(Duration(days: index));
}

class PilotReplaySeries {
  const PilotReplaySeries({
    required this.siteId,
    required this.vaccineId,
    required this.observed,
    required this.forecasts,
  });

  final String siteId;
  final String vaccineId;
  final List<int?> observed;
  final Map<int, List<int?>> forecasts;

  PilotReplayScore score(int horizon) {
    final predicted = forecasts[horizon];
    var observedCount = 0;
    var comparable = 0;
    var absoluteError = 0;
    for (var i = 0; i < observed.length; i++) {
      final actual = observed[i];
      if (actual == null) continue;
      observedCount++;
      final forecast = predicted?[i];
      if (forecast == null) continue;
      comparable++;
      absoluteError += (actual - forecast).abs();
    }
    return PilotReplayScore(
      observed: observedCount,
      comparable: comparable,
      mae: comparable == 0 ? null : absoluteError / comparable,
    );
  }
}

class PilotReplayScore {
  const PilotReplayScore({
    required this.observed,
    required this.comparable,
    required this.mae,
  });

  final int observed;
  final int comparable;
  final double? mae;
}
