import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:spellbee/core/constants/app_version.dart';
import 'package:spellbee/core/services/event_logger.dart';

// The public privacy page, the iOS privacy manifest and the release build must
// say the same thing about the anonymous usage counts. The first draft of the
// page said 1.6.0 sends them (it does not) and left out the region.
void main() {
  final page = File('docs/privacy.html').readAsStringSync();
  final manifest = File('ios/Runner/PrivacyInfo.xcprivacy').readAsStringSync();
  final builds = File('codemagic.yaml').readAsStringSync();

  test('every release workflow carries the counter address', () {
    final workflows = 'flutter: 3.41.1'.allMatches(builds).length;
    final urls = RegExp(
      r'^\s+EVENTS_URL: "https://[^"]+/studioEventsIngest"\s*$',
      multiLine: true,
    ).allMatches(builds).length;
    expect(workflows, 3);
    expect(urls, workflows);
  });

  test('the page says when counting starts, and this build is not older', () {
    final from = RegExp(
      r'From version (\d+)\.(\d+)\.(\d+), the app also sends anonymous usage',
    ).firstMatch(page)!;
    final start = [for (var i = 1; i <= 3; i++) int.parse(from.group(i)!)];
    final mine = kAppVersion.split('.').map(int.parse).toList();
    var cmp = 0;
    for (var i = 0; i < 3 && cmp == 0; i++) {
      cmp = mine[i].compareTo(start[i]);
    }
    expect(cmp, greaterThanOrEqualTo(0), reason: 'page: $start, app: $mine');
  });

  test('the page names every kind of value a count carries', () {
    final body = EventLogger(
      endpoint: Uri.parse('https://events.example.test/x'),
      platform: 'ios',
      locale: 'en-US',
    ).payload(FunnelEvent.paywallView, {'source': 'results'})!;
    expect(body.keys.toSet(), {
      'app',
      'event',
      'props',
      'app_version',
      'platform',
      'locale',
    });
    expect(body['locale'], 'en-US', reason: 'language and region');
    expect(
      page,
      contains(
        'the app version, platform, language and region setting, and a short '
        'label',
      ),
    );
  });

  test('the iOS manifest declares what the App Store label declares', () {
    for (final type in [
      'DeviceID',
      'ProductInteraction',
      'OtherUserContent',
      'OtherDiagnosticData',
    ]) {
      expect(
        manifest,
        contains('<string>NSPrivacyCollectedDataType$type</string>'),
      );
    }
    expect(
      RegExp(
        r'NSPrivacyCollectedDataTypeTracking</key>\s*<true/>',
      ).hasMatch(manifest),
      isFalse,
    );
    expect(
      RegExp(r'NSPrivacyTracking</key>\s*<false/>').hasMatch(manifest),
      isTrue,
    );
  });
}
