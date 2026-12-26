/// 更新检查结果的持久化快照。
class UpdateSnapshot {
  const UpdateSnapshot({
    required this.status,
    required this.checkedAtMs,
    this.latestVersion,
    this.notes,
    this.downloadUrl,
    this.digest,
    this.digestAlgorithm,
    this.sizeBytes,
    this.publishedAt,
    this.error,
    this.sourceLabel,
  });

  static const String statusAvailable = 'available';
  static const String statusUpToDate = 'upToDate';
  static const String statusError = 'error';

  final String status;
  final int checkedAtMs;
  final String? latestVersion;
  final String? notes;
  final String? downloadUrl;
  final String? digest;
  final String? digestAlgorithm;
  final int? sizeBytes;
  final String? publishedAt;
  final String? error;
  final String? sourceLabel;

  bool get isAvailable => status == statusAvailable;
  bool get isUpToDate => status == statusUpToDate;
  bool get isError => status == statusError;

  factory UpdateSnapshot.available({
    required int checkedAtMs,
    required String? latestVersion,
    required String downloadUrl,
    required String digest,
    required String digestAlgorithm,
    int? sizeBytes,
    String? notes,
    String? publishedAt,
    String? sourceLabel,
  }) {
    return UpdateSnapshot(
      status: statusAvailable,
      checkedAtMs: checkedAtMs,
      latestVersion: latestVersion,
      notes: notes,
      downloadUrl: downloadUrl,
      digest: digest,
      digestAlgorithm: digestAlgorithm,
      sizeBytes: sizeBytes,
      publishedAt: publishedAt,
      sourceLabel: sourceLabel,
    );
  }

  factory UpdateSnapshot.upToDate({
    required int checkedAtMs,
    String? latestVersion,
    String? sourceLabel,
  }) {
    return UpdateSnapshot(
      status: statusUpToDate,
      checkedAtMs: checkedAtMs,
      latestVersion: latestVersion,
      sourceLabel: sourceLabel,
    );
  }

  factory UpdateSnapshot.error({required int checkedAtMs, required String error}) {
    return UpdateSnapshot(
      status: statusError,
      checkedAtMs: checkedAtMs,
      error: error,
    );
  }

  factory UpdateSnapshot.fromJson(Map<String, dynamic> json) {
    return UpdateSnapshot(
      status: json['status'] as String? ?? statusError,
      checkedAtMs: (json['checked_at_ms'] as num?)?.toInt() ?? 0,
      latestVersion: json['latest_version'] as String?,
      notes: json['notes'] as String?,
      downloadUrl: json['download_url'] as String?,
      digest: json['digest'] as String?,
      digestAlgorithm: json['digest_algorithm'] as String?,
      sizeBytes: (json['size_bytes'] as num?)?.toInt(),
      publishedAt: json['published_at'] as String?,
      error: json['error'] as String?,
      sourceLabel: json['source_label'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'status': status,
      'checked_at_ms': checkedAtMs,
      if (latestVersion != null) 'latest_version': latestVersion,
      if (notes != null) 'notes': notes,
      if (downloadUrl != null) 'download_url': downloadUrl,
      if (digest != null) 'digest': digest,
      if (digestAlgorithm != null) 'digest_algorithm': digestAlgorithm,
      if (sizeBytes != null) 'size_bytes': sizeBytes,
      if (publishedAt != null) 'published_at': publishedAt,
      if (error != null) 'error': error,
      if (sourceLabel != null) 'source_label': sourceLabel,
    };
  }
}
