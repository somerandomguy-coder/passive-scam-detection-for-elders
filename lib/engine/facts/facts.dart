// Pure Dart: do not import package:flutter here. Owner: Builder B (nam).
//
// One place to build the Tier-2 fact checker. The app loads the asset text
// (rootBundle.loadString) and passes the strings in, so this file stays pure
// Dart and runs under `dart test` and tool/eval.dart.
//
//   final facts = buildFactChecker(
//     directoryJson: await rootBundle.loadString('assets/data/directory/entities.json'),
//     brandTokensJson: await rootBundle.loadString('assets/data/brands/brand_tokens.json'),
//     feedTexts: [for (final f in feedFiles) await rootBundle.loadString(f)],
//     httpClient: http.Client(),   // null = offline: no domain-age lookups
//   );
//   final engine = PausentryEngine(factChecker: facts);
import 'package:http/http.dart' as http;

import 'directory.dart';
import 'fact_checker.dart';
import 'fact_copy.dart';
import 'feeds.dart';
import 'lookalike.dart';
import 'phone.dart';
import 'rdap.dart';

export 'directory.dart';
export 'fact_checker.dart';
export 'fact_copy.dart';
export 'feeds.dart';
export 'lookalike.dart';
export 'phone.dart';
export 'rdap.dart';

/// Feed files bundled under assets/data/feeds/ (refresh with
/// `dart run tool/refresh_feeds.dart`).
const feedAssetPaths = [
  'assets/data/feeds/demo.txt',
  'assets/data/feeds/openphish.txt',
  'assets/data/feeds/urlhaus.txt',
];

CompositeFactChecker buildFactChecker({
  required String directoryJson,
  required String brandTokensJson,
  Iterable<String> feedTexts = const [],
  http.Client? httpClient,
  FactCopy copy = FactCopy.defaults,
}) {
  final directory = OfficialDirectory.fromJson(directoryJson);
  final brands = BrandTokens.fromJson(brandTokensJson);
  return CompositeFactChecker([
    LookalikeChecker(directory, brands, copy: copy),
    FeedChecker(FeedSet.fromTexts(feedTexts), directory: directory, copy: copy),
    PhoneChecker(directory, copy: copy),
    if (httpClient != null)
      RdapChecker(httpClient, directory: directory, copy: copy),
  ]);
}
