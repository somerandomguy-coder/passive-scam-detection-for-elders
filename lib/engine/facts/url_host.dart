// Pure Dart: do not import package:flutter here. Owner: Builder B (nam).
import '../models.dart';

/// The real host a URL points to, lowercased, without a trailing dot.
/// Uses Uri parsing so `https://commbank.com.au@evil.help/` gives `evil.help`.
/// Falls back to the extractor's registered domain if parsing fails.
String hostOf(UrlIndicator u) {
  var raw = u.url.trim();
  // Undo common defanging: hxxp://, [.]
  raw = raw
      .replaceFirst(RegExp(r'^hxxp', caseSensitive: false), 'http')
      .replaceAll('[.]', '.');
  if (!raw.contains('://')) raw = 'http://$raw';
  final uri = Uri.tryParse(raw);
  final host = (uri != null && uri.host.isNotEmpty)
      ? uri.host
      : u.registeredDomain;
  return host.toLowerCase().replaceAll(RegExp(r'\.$'), '');
}

/// True for hosts that are a bare IP address (v4 or bracketed v6).
bool isIpHost(String host) =>
    RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(host) || host.contains(':');
