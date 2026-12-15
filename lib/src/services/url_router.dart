import '../config/app_config.dart';

/// Decisions for routing URLs encountered inside the JobsinAP WebView.
enum UrlRouteAction {
  /// Load directly inside the app's WebView.
  loadInApp,

  /// Open externally using the OS launcher (phone, email, WhatsApp, external sites).
  openExternal,

  /// Trigger an external download / file viewer.
  downloadExternal,
}

/// Pure URL classification helper so routing rules are deterministic and testable.
class UrlRouter {
  UrlRouter._();

  static const Set<String> _internalNonHttpSchemes = {
    'about',
    'blob',
    'data',
    'javascript',
  };

  static const Set<String> _externalSchemes = {
    'tel',
    'mailto',
    'sms',
    'whatsapp',
    'tg',
    'intent',
    'market',
    'itms-apps',
    'itms-appss',
    'geo',
  };

  static const Set<String> _downloadExtensions = {
    '.pdf',
    '.doc',
    '.docx',
    '.xls',
    '.xlsx',
    '.csv',
    '.zip',
    '.rar',
    '.apk',
  };

  /// Determines whether [uri] belongs to the jobsinap.com domain or subdomains.
  static bool isInternalHost(Uri uri) {
    final host = uri.host.toLowerCase();
    if (host.isEmpty) {
      return false;
    }
    return host == AppConfig.primaryHost ||
        host.endsWith('.${AppConfig.primaryHost}');
  }

  /// Determines whether [uri] points to a downloadable document rather than an HTML page.
  static bool isDownloadableFile(Uri uri) {
    final path = uri.path.toLowerCase();
    for (final ext in _downloadExtensions) {
      if (path.endsWith(ext)) {
        return true;
      }
    }
    return false;
  }

  /// Determines whether [uri] is an internal HTTP URL that should be upgraded to HTTPS.
  static bool shouldUpgradeToHttps(Uri uri) =>
      uri.scheme.toLowerCase() == 'http' && isInternalHost(uri);

  /// Classifies [uri] into in-app navigation, external launch, or file download.
  static UrlRouteAction classify(Uri uri) {
    final scheme = uri.scheme.toLowerCase();

    if (_internalNonHttpSchemes.contains(scheme)) {
      return UrlRouteAction.loadInApp;
    }

    if (_externalSchemes.contains(scheme)) {
      return UrlRouteAction.openExternal;
    }

    if (scheme == 'http' || scheme == 'https') {
      if (!isInternalHost(uri)) {
        return UrlRouteAction.openExternal;
      }
      if (isDownloadableFile(uri)) {
        return UrlRouteAction.downloadExternal;
      }
      return UrlRouteAction.loadInApp;
    }

    return UrlRouteAction.openExternal;
  }
}

