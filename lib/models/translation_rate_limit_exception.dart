class TranslationRateLimitException implements Exception {
  const TranslationRateLimitException({
    required this.retryAfter,
    this.message = 'Translation rate limit reached',
  });

  final Duration retryAfter;
  final String message;

  @override
  String toString() => '$message. Retry after ${retryAfter.inSeconds}s.';
}
