class MediaSegment {
  const MediaSegment({required this.id, required this.start, required this.end, required this.original, this.translated = ''});
  final String id;
  final double start;
  final double end;
  final String original;
  final String translated;

  factory MediaSegment.fromJson(Map<String, dynamic> json) => MediaSegment(
        id: (json['id'] ?? '').toString(),
        start: _number(json['start']),
        end: _number(json['end']),
        original: (json['original'] ?? json['text'] ?? '').toString(),
        translated: (json['translated'] ?? '').toString(),
      );

  static double _number(dynamic value) => value is num ? value.toDouble() : double.tryParse('$value') ?? 0;

  Map<String, dynamic> toJson() => {'id': id, 'start': start, 'end': end, 'original': original, 'translated': translated};

  MediaSegment copyWith({String? translated}) => MediaSegment(
        id: id, start: start, end: end, original: original, translated: translated ?? this.translated);
}
