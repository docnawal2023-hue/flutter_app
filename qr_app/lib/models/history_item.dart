class HistoryItem {
  final String data;
  final String source; // 'generated' or 'scanned'
  final DateTime time;

  HistoryItem({
    required this.data,
    required this.source,
    required this.time,
  });

  Map<String, dynamic> toJson() => {
        'data': data,
        'source': source,
        'time': time.toIso8601String(),
      };

  factory HistoryItem.fromJson(Map<String, dynamic> json) => HistoryItem(
        data: json['data'] as String,
        source: json['source'] as String,
        time: DateTime.parse(json['time'] as String),
      );
}