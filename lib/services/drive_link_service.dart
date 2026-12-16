/// Parsing and URL construction for Drive links and gdplayer embed URLs.
class DriveLinkService {
  static final RegExp _fileIdPattern = RegExp(r'^[A-Za-z0-9_-]{10,200}$');

  static const Set<String> _allowedHosts = {
    'drive.google.com',
    'www.drive.google.com',
    'docs.google.com',
    'drive.usercontent.google.com',
    'gdplayer.to', // Support gdplayer embed URLs
  };

  /// Parses Drive links and gdplayer embed URLs.
  /// Supports raw file IDs, /file/d/{id}/view, /open?id={id}, and gdplayer URLs.
  static ParsedDriveLink? parseDriveLink(String rawLink) {
    final input = rawLink.trim();
    if (input.isEmpty) return null;

    // If it's a gdplayer URL, validate it before trusting it verbatim.
    final embedUri = Uri.tryParse(input);
    if (embedUri != null &&
        embedUri.scheme.toLowerCase() == 'https' &&
        embedUri.userInfo.isEmpty &&
        (embedUri.host.toLowerCase() == 'gdplayer.to' ||
            embedUri.host.toLowerCase().endsWith('.gdplayer.to')) &&
        embedUri.path.startsWith('/embed')) {
      return ParsedDriveLink(fileId: input, isEmbedUrl: true);
    }

    if (_fileIdPattern.hasMatch(input)) {
      return ParsedDriveLink(fileId: input);
    }

    final uri = Uri.tryParse(input);
    if (uri == null ||
        uri.scheme.toLowerCase() != 'https' ||
        !_allowedHosts.contains(uri.host.toLowerCase()) ||
        uri.userInfo.isNotEmpty) {
      return null;
    }

    final query = <String, String>{};
    for (final entry in uri.queryParameters.entries) {
      query[entry.key.toLowerCase()] = entry.value;
    }

    String? fileId = query['id'];
    if (fileId == null || fileId.isEmpty) {
      final segments = uri.pathSegments;
      final dIndex = segments.indexOf('d');
      if (dIndex >= 0 && dIndex + 1 < segments.length) {
        fileId = segments[dIndex + 1];
      }
    }

    if (fileId == null || !_fileIdPattern.hasMatch(fileId)) {
      return null;
    }

    final resourceKey = query['resourcekey']?.trim();
    return ParsedDriveLink(
      fileId: fileId,
      resourceKey: resourceKey == null || resourceKey.isEmpty
          ? null
          : resourceKey,
    );
  }

  /// Builds the canonical Google Drive "view" link for [link].
  /// This is the link the app stores in the catalog and sends to gdplayer.
  static String buildDriveViewUrl(ParsedDriveLink link) {
    if (link.isEmbedUrl) return link.fileId;

    final queryParameters = link.resourceKey == null
        ? null
        : <String, String>{'resourcekey': link.resourceKey!};

    return Uri.https(
      'drive.google.com',
      '/file/d/${link.fileId}/view',
      queryParameters,
    ).toString();
  }

  static bool isValidDriveLink(String rawLink) =>
      parseDriveLink(rawLink) != null;
}

class ParsedDriveLink {
  const ParsedDriveLink({
    required this.fileId,
    this.resourceKey,
    this.isEmbedUrl = false,
  });

  final String fileId;
  final String? resourceKey;
  final bool isEmbedUrl;

  @override
  String toString() =>
      'ParsedDriveLink(fileId: $fileId, resourceKey: ${resourceKey == null ? 'none' : 'present'}, embedUrl: $isEmbedUrl)';
}
