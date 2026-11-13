import 'page_outline.dart';
import 'scan_filter.dart';

/// One page of a document: its photo, its outline on that photo, and the flattened colour image.
class DocPage {
  DocPage({
    required this.id,
    required this.originalPath,
    required this.flatPath,
    required this.outline,
    this.filter = ScanFilter.original,
    this.quarterTurns = 0,
  }) {
    RangeError.checkValueInInterval(quarterTurns, 0, 3, 'quarterTurns');
  }

  factory DocPage.fromJson(Map<String, Object?> json) => DocPage(
    id: json['id'] as String,
    originalPath: json['originalPath'] as String?,
    flatPath: json['flatPath'] as String,
    outline: PageOutline.fromJson(json['outline'] as Map<String, Object?>),
    filter: ScanFilter.values.byName(json['filter'] as String),
    quarterTurns: json['quarterTurns'] as int,
  );

  final String id;

  /// The captured photo; null once the document is finished.
  final String? originalPath;
  final String flatPath;
  final PageOutline outline;
  final ScanFilter filter;

  /// Clockwise quarter turns applied at render and export.
  final int quarterTurns;

  bool get canRedoCorners => originalPath != null;

  /// Pass [clearOriginal] to drop [originalPath].
  DocPage copyWith({
    String? originalPath,
    String? flatPath,
    PageOutline? outline,
    ScanFilter? filter,
    int? quarterTurns,
    bool clearOriginal = false,
  }) => DocPage(
    id: id,
    originalPath: clearOriginal ? null : originalPath ?? this.originalPath,
    flatPath: flatPath ?? this.flatPath,
    outline: outline ?? this.outline,
    filter: filter ?? this.filter,
    quarterTurns: quarterTurns ?? this.quarterTurns,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'originalPath': originalPath,
    'flatPath': flatPath,
    'outline': outline.toJson(),
    'filter': filter.name,
    'quarterTurns': quarterTurns,
  };

  @override
  bool operator ==(Object other) =>
      other is DocPage &&
      other.id == id &&
      other.originalPath == originalPath &&
      other.flatPath == flatPath &&
      other.outline == outline &&
      other.filter == filter &&
      other.quarterTurns == quarterTurns;

  @override
  int get hashCode =>
      Object.hash(id, originalPath, flatPath, outline, filter, quarterTurns);
}
