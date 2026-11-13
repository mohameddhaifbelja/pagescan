import 'page_size.dart';

/// A document's output page size: the flattened page's own proportions, or a fixed physical size.
sealed class PageSizeChoice {
  const PageSizeChoice();

  factory PageSizeChoice.fromJson(Map<String, Object?> json) =>
      switch (json['kind']) {
        'auto' => const AutoPageSize(),
        'a4' => const FixedPageSize(A4()),
        'letter' => const FixedPageSize(Letter()),
        'custom' => FixedPageSize(
          CustomPageSize(
            (json['widthMm'] as num).toDouble(),
            (json['heightMm'] as num).toDouble(),
          ),
        ),
        final kind => throw FormatException('unknown page size kind', kind),
      };

  Map<String, Object?> toJson();
}

/// Keeps the flattened page's own proportions.
final class AutoPageSize extends PageSizeChoice {
  const AutoPageSize();

  @override
  Map<String, Object?> toJson() => {'kind': 'auto'};

  @override
  bool operator ==(Object other) => other is AutoPageSize;

  @override
  int get hashCode => (AutoPageSize).hashCode;
}

/// Fits every page to [size].
final class FixedPageSize extends PageSizeChoice {
  const FixedPageSize(this.size);

  final PageSize size;

  @override
  Map<String, Object?> toJson() => switch (size) {
    A4() => {'kind': 'a4'},
    Letter() => {'kind': 'letter'},
    CustomPageSize(:final widthMm, :final heightMm) => {
      'kind': 'custom',
      'widthMm': widthMm,
      'heightMm': heightMm,
    },
  };

  @override
  bool operator ==(Object other) =>
      other is FixedPageSize && other.size == size;

  @override
  int get hashCode => size.hashCode;
}
