import 'package:flutter_test/flutter_test.dart';
import 'package:jobsinap/src/services/url_router.dart';

void main() {
  group('UrlRouter.isInternalHost', () {
    test('recognizes primary host and subdomains', () {
      expect(UrlRouter.isInternalHost(Uri.parse('https://jobsinap.com/')), isTrue);
      expect(
        UrlRouter.isInternalHost(Uri.parse('https://www.jobsinap.com/jobs')),
        isTrue,
      );
      expect(
        UrlRouter.isInternalHost(Uri.parse('https://app.jobsinap.com/login')),
        isTrue,
      );
    });

    test('rejects external and suffix-spoofed hosts', () {
      expect(
        UrlRouter.isInternalHost(Uri.parse('https://eviljobsinap.com/')),
        isFalse,
      );
      expect(
        UrlRouter.isInternalHost(Uri.parse('https://linkedin.com/company/x')),
        isFalse,
      );
    });
  });

  group('UrlRouter.classify', () {
    test('routes internal pages in-app', () {
      expect(
        UrlRouter.classify(Uri.parse('https://jobsinap.com/jobs')),
        UrlRouteAction.loadInApp,
      );
      expect(
        UrlRouter.classify(Uri.parse('about:blank')),
        UrlRouteAction.loadInApp,
      );
    });

    test('routes external schemes and domains externally', () {
      expect(
        UrlRouter.classify(Uri.parse('tel:+919341873532')),
        UrlRouteAction.openExternal,
      );
      expect(
        UrlRouter.classify(Uri.parse('mailto:info@jobsinap.com')),
        UrlRouteAction.openExternal,
      );
      expect(
        UrlRouter.classify(Uri.parse('https://wa.me/919341873532')),
        UrlRouteAction.openExternal,
      );
    });

    test('routes internal document downloads externally', () {
      expect(
        UrlRouter.classify(Uri.parse('https://jobsinap.com/uploads/cv.pdf')),
        UrlRouteAction.downloadExternal,
      );
      expect(
        UrlRouter.classify(Uri.parse('https://jobsinap.com/uploads/resume.docx')),
        UrlRouteAction.downloadExternal,
      );
    });
    test('detects internal http URLs for https upgrade', () {
      expect(
        UrlRouter.shouldUpgradeToHttps(Uri.parse('http://jobsinap.com/jobs')),
        isTrue,
      );
      expect(
        UrlRouter.shouldUpgradeToHttps(Uri.parse('https://jobsinap.com/jobs')),
        isFalse,
      );
      expect(
        UrlRouter.shouldUpgradeToHttps(Uri.parse('http://example.com/')),
        isFalse,
      );
    });
  });
}

