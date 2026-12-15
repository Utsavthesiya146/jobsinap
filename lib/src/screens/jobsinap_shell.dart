import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import '../config/app_config.dart';
import '../services/auth_session_service.dart';
import '../services/url_router.dart';
import '../widgets/offline_view.dart';

/// Full-screen, footerless application shell hosting the live JobsinAP WebView
/// with persistent encrypted login restoration, file upload support, and
/// offline recovery.
class JobsinApShell extends StatefulWidget {
  const JobsinApShell({super.key});

  @override
  State<JobsinApShell> createState() => _JobsinApShellState();
}

class _JobsinApShellState extends State<JobsinApShell>
    with WidgetsBindingObserver {
  final AuthSessionService _authService = AuthSessionService();
  late final WebViewController _controller;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;

  double _progress = 0;
  bool _initialLoadDone = false;
  bool _hasError = false;
  String? _errorMessage;
  DateTime? _lastBackPress;
  DateTime? _pausedAt;

  bool _authLoaded = false;
  bool _autoLoginAttempted = false;
  bool _autoLoginInProgress = false;
  bool _userLoggedOut = false;
  bool _earlyInjectedForLoad = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initSessionAndWebView();
    _listenConnectivity();
  }

  Future<void> _initSessionAndWebView() async {
    _initWebView();
    await _authService.load();
    _authLoaded = true;
    await _controller.loadRequest(Uri.parse(AppConfig.baseUrl));
  }

  void _initWebView() {
    late final PlatformWebViewControllerCreationParams params;
    if (WebViewPlatform.instance is WebKitWebViewPlatform) {
      params = WebKitWebViewControllerCreationParams(
        allowsInlineMediaPlayback: true,
        mediaTypesRequiringUserAction: const <PlaybackMediaTypes>{},
      );
    } else {
      params = const PlatformWebViewControllerCreationParams();
    }

    final controller = WebViewController.fromPlatformCreationParams(params);
    controller
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(AppConfig.obsidian)
      ..addJavaScriptChannel(
        'JapAuthBridge',
        onMessageReceived: _handleJsBridgeMessage,
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (progress) {
            if (!mounted) return;
            if (progress >= 75 && !_earlyInjectedForLoad) {
              _earlyInjectedForLoad = true;
              _injectPageEnhancements(controller, reportState: false);
            }
            setState(() {
              _progress = progress / 100.0;
            });
          },
          onPageStarted: (url) {
            _earlyInjectedForLoad = false;
            if (!mounted) return;
            setState(() {
              _hasError = false;
              _errorMessage = null;
            });
          },
          onPageFinished: (url) async {
            await _injectPageEnhancements(controller);
            if (!mounted) return;
            if (!_autoLoginInProgress) {
              setState(() {
                _initialLoadDone = true;
                _progress = 1.0;
              });
            }
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame != true) return;
            final desc = error.description.toLowerCase();
            if (error.errorCode == -999 || desc.contains('err_aborted')) return;
            if (!mounted) return;
            setState(() {
              _initialLoadDone = true;
              _hasError = true;
              _errorMessage =
                  error.description.isNotEmpty ? error.description : null;
            });
          },
          onNavigationRequest: (request) async {
            final uri = Uri.tryParse(request.url);
            if (uri == null) {
              return NavigationDecision.navigate;
            }
            if (UrlRouter.shouldUpgradeToHttps(uri)) {
              await _controller.loadRequest(uri.replace(scheme: 'https'));
              return NavigationDecision.prevent;
            }
            if (UrlRouter.isInternalHost(uri) &&
                uri.path.toLowerCase().contains('logout')) {
              _userLoggedOut = true;
              _autoLoginAttempted = false;
              await _authService.clear();
            }
            switch (UrlRouter.classify(uri)) {
              case UrlRouteAction.loadInApp:
                return NavigationDecision.navigate;
              case UrlRouteAction.downloadExternal:
              case UrlRouteAction.openExternal:
                await _launchExternal(uri);
                return NavigationDecision.prevent;
            }
          },
        ),
      );

    final platform = controller.platform;
    if (platform is AndroidWebViewController) {
      AndroidWebViewController.enableDebugging(kDebugMode);
      platform.setMediaPlaybackRequiresUserGesture(false);
      platform.setOnShowFileSelector(_handleAndroidFileSelector);
      AndroidWebViewCookieManager(
        const PlatformWebViewCookieManagerCreationParams(),
      ).setAcceptThirdPartyCookies(platform, true);
    } else if (platform is WebKitWebViewController) {
      platform.setAllowsBackForwardNavigationGestures(true);
    }

    _controller = controller;
  }

  /// Injects footer-removal CSS, internal `_blank` handling, and login/logout
  /// detection hooks into the loaded page.
  Future<void> _injectPageEnhancements(
    WebViewController controller, {
    bool reportState = true,
  }) async {
    const script = r'''
      (function() {
        var shouldReportState = !!window.__japReportState;
        // 1. Position the 5-button glass tabbar cleanly above the bottom edge,
        //    keep only the copyright notice from the website footer, and enforce
        //    title capitalization on job headings.
        if (!document.getElementById('jap-app-style')) {
          var style = document.createElement('style');
          style.id = 'jap-app-style';
          style.textContent =
            '.preloader, #preloader { ' +
              'display: none !important; ' +
              'opacity: 0 !important; ' +
              'visibility: hidden !important; ' +
              'pointer-events: none !important; ' +
            '} ' +
            '.jap-mobile-glass-dock { ' +
              'left: 12px !important; ' +
              'right: 12px !important; ' +
              'bottom: 10px !important; ' +
              'border-radius: 999px !important; ' +
            '} ' +
            'footer.jap-footer { ' +
              'padding: 20px 0 104px !important; ' +
            '} ' +
            'footer.jap-footer .row, ' +
            'footer.jap-footer .pt-4.small > div:last-child:not(:first-child) { ' +
              'display: none !important; ' +
            '} ' +
            'footer.jap-footer .pt-4.small { ' +
              'padding-top: 0 !important; ' +
              'justify-content: center !important; ' +
              'text-align: center !important; ' +
            '} ' +
            '.jap-ledger-title, .jap-ledger-title a, ' +
            '.jap-job-title, .jap-job-title a, ' +
            '.jap-cat-title, .jap-emp-title, ' +
            '.jap-breadcrumb span:last-child { ' +
              'text-transform: capitalize !important; ' +
            '}';
          (document.head || document.documentElement).appendChild(style);
        }

        // 1b. Title-case lowercase job titles while preserving uppercase acronyms.
        function toSmartTitleCase(text) {
          return text.replace(/\b([a-z])([a-z0-9]*)/g, function(_, first, rest) {
            return first.toUpperCase() + rest;
          });
        }
        var titleNodes = document.querySelectorAll('.jap-ledger-title a, .jap-job-title a, .jap-surface-card h1, .jap-breadcrumb span:last-child');
        for (var t = 0; t < titleNodes.length; t++) {
          var tn = titleNodes[t];
          if (tn.childNodes.length === 1 && tn.childNodes[0].nodeType === 3) {
            var orig = tn.textContent;
            if (orig && orig.trim().length > 0) {
              tn.textContent = toSmartTitleCase(orig);
            }
          }
        }

        // 1c. Repair relative/broken asset paths & http:// links (fixes post-login unstyled dashboard).
        var ORIGIN = 'https://jobsinap.com/';
        function normalizeAssetUrl(raw) {
          if (!raw) return raw;
          var trimmed = raw.trim();
          if (trimmed.indexOf('http://jobsinap.com/') === 0 || trimmed.indexOf('http://www.jobsinap.com/') === 0) {
            trimmed = trimmed.replace(/^http:\/\/(www\.)?jobsinap\.com\//i, ORIGIN);
          }
          var assetIdx = trimmed.indexOf('assets/');
          if (assetIdx !== -1 && trimmed.indexOf(ORIGIN + 'assets/') !== 0) {
            return ORIGIN + trimmed.substring(assetIdx);
          }
          if (/^(?:\.\.\/)*images\//i.test(trimmed)) {
            return ORIGIN + trimmed.replace(/^(?:\.\.\/)+/, '');
          }
          return trimmed;
        }

        var links = document.querySelectorAll('link[rel="stylesheet"]');
        var hasWorkingStylesheet = false;
        var hasBrokenLegacyStylesheet = false;
        var hasPremiumCss = false;
        for (var l = 0; l < links.length; l++) {
          var lk = links[l];
          var rawHref = lk.getAttribute('href') || '';
          if (rawHref.indexOf('jobsinap-premium.css') !== -1) {
            hasPremiumCss = true;
          }
          var fixedHref = normalizeAssetUrl(rawHref);
          if (fixedHref && fixedHref !== rawHref) {
            var clone = lk.cloneNode(true);
            clone.href = fixedHref;
            lk.parentNode.replaceChild(clone, lk);
            hasWorkingStylesheet = true;
          } else if (lk.href && lk.href.indexOf('/stylesheets/') !== -1) {
            hasBrokenLegacyStylesheet = true;
          } else if (lk.sheet) {
            hasWorkingStylesheet = true;
          }
        }

        if (!hasPremiumCss && (hasBrokenLegacyStylesheet || !hasWorkingStylesheet) && !document.getElementById('jap-fallback-css')) {
          var fallbackMarker = document.createElement('meta');
          fallbackMarker.id = 'jap-fallback-css';
          document.head.appendChild(fallbackMarker);
          var coreCss = [
            ORIGIN + 'assets/css/bootstrap.min.css',
            ORIGIN + 'assets/css/meanmenu.min.css',
            ORIGIN + 'assets/fonts/remixicon.css',
            ORIGIN + 'assets/css/style.css',
            ORIGIN + 'assets/css/responsive.css'
          ];
          for (var c = 0; c < coreCss.length; c++) {
            if (!document.querySelector('link[href="' + coreCss[c] + '"]')) {
              var cssEl = document.createElement('link');
              cssEl.rel = 'stylesheet';
              cssEl.href = coreCss[c];
              document.head.appendChild(cssEl);
            }
          }
        }

        var imgs = document.querySelectorAll('img');
        for (var im = 0; im < imgs.length; im++) {
          var img = imgs[im];
          var rawSrc = img.getAttribute('src') || '';
          var fixedSrc = normalizeAssetUrl(rawSrc);
          if (fixedSrc && fixedSrc !== rawSrc) {
            img.src = fixedSrc;
          }
          if (!img.dataset.japImgHooked) {
            img.dataset.japImgHooked = '1';
            img.addEventListener('error', function() {
              var altText = (this.getAttribute('alt') || '').toLowerCase();
              var curSrc = (this.getAttribute('src') || '').toLowerCase();
              if ((altText.indexOf('logo') !== -1 || curSrc.indexOf('logo') !== -1) && curSrc.indexOf('logo2.png') === -1) {
                this.src = ORIGIN + 'assets/images/logo2.png';
              }
            });
          }
          if (img.complete && img.naturalWidth === 0) {
            var altL = (img.getAttribute('alt') || '').toLowerCase();
            var srcL = (img.getAttribute('src') || '').toLowerCase();
            if ((altL.indexOf('logo') !== -1 || srcL.indexOf('logo') !== -1) && srcL.indexOf('logo2.png') === -1) {
              img.src = ORIGIN + 'assets/images/logo2.png';
            }
          }
        }

        // Upgrade http:// internal links & forms to https:// so cleartext traffic never blocks navigation.
        var anchors = document.querySelectorAll('a[href^="http://jobsinap.com"], a[href^="http://www.jobsinap.com"]');
        for (var a = 0; a < anchors.length; a++) {
          anchors[a].href = anchors[a].href.replace(/^http:\/\//i, 'https://');
        }
        var httpForms = document.querySelectorAll('form[action^="http://jobsinap.com"], form[action^="http://www.jobsinap.com"]');
        for (var hf = 0; hf < httpForms.length; hf++) {
          httpForms[hf].action = httpForms[hf].action.replace(/^http:\/\//i, 'https://');
        }

        // Ensure Zoben light dashboard pages never inherit dark WebView canvas on transparent body.
        var bodyBg = window.getComputedStyle(document.body).backgroundColor;
        if (!hasPremiumCss && (!bodyBg || bodyBg === 'rgba(0, 0, 0, 0)' || bodyBg === 'transparent')) {
          document.body.style.backgroundColor = '#ffffff';
          document.body.style.color = '#1e293b';
        }

        // Fix relative/nested script paths (e.g. assets/js/custom.js on /register/candidate or /user/*).
        var scripts = document.querySelectorAll('script[src]');
        for (var sc = 0; sc < scripts.length; sc++) {
          var sEl = scripts[sc];
          var rawScriptSrc = sEl.getAttribute('src') || '';
          var fixedScriptSrc = normalizeAssetUrl(rawScriptSrc);
          if (fixedScriptSrc && fixedScriptSrc !== rawScriptSrc && !sEl.dataset.japScriptFixed) {
            var newScript = document.createElement('script');
            newScript.src = fixedScriptSrc;
            newScript.async = false;
            newScript.dataset.japScriptFixed = '1';
            document.body.appendChild(newScript);
            sEl.dataset.japScriptFixed = '1';
          }
        }

        // Ensure copyright year in footer displays 2026.
        var copyRow = document.querySelector('footer.jap-footer .pt-4.small');
        if (copyRow && copyRow.innerHTML.indexOf('2025') !== -1) {
          copyRow.innerHTML = copyRow.innerHTML.replace(/2025/g, '2026');
        }

        // 2. Route target="_blank" and window.open() smoothly inside the app.
        if (!window.__japHooked) {
          window.__japHooked = true;
          window.open = function(url) {
            if (url) { window.location.href = url; }
            return null;
          };
          document.addEventListener('click', function(e) {
            var el = e.target && e.target.closest ? e.target.closest('a[target="_blank"]') : null;
            if (el && el.href) {
              e.preventDefault();
              window.location.href = el.href;
            }
            var logoutEl = e.target && e.target.closest ? e.target.closest('a[href*="logout" i]') : null;
            if (logoutEl && window.JapAuthBridge) {
              window.JapAuthBridge.postMessage(JSON.stringify({ type: 'logout' }));
            }
          }, true);
        }

        // 3. Hook candidate and recruiter login forms to persist permanent login.
        var forms = document.querySelectorAll('form');
        for (var i = 0; i < forms.length; i++) {
          var form = forms[i];
          if (form.dataset.japAuthHooked) continue;
          var rawAction = (form.getAttribute('action') || '').toLowerCase();
          if (rawAction.indexOf('login') === -1) continue;
          var phoneInput = form.querySelector('input[name="phone"], input[name="company_phone"]');
          var passInput = form.querySelector('input[name="password"]');
          if (phoneInput && passInput) {
            form.dataset.japAuthHooked = '1';
            var rememberCb = form.querySelector('#chb1, input[type="checkbox"]');
            if (rememberCb && !rememberCb.checked) {
              rememberCb.checked = true;
            }
            form.addEventListener('submit', function() {
              var pEl = this.querySelector('input[name="phone"], input[name="company_phone"]');
              var pwEl = this.querySelector('input[name="password"]');
              var btnEl = this.querySelector('button[type="submit"], input[type="submit"]');
              if (!pEl || !pwEl || !pEl.value || !pwEl.value) return;
              var phoneField = pEl.getAttribute('name') || 'phone';
              var role = phoneField === 'company_phone' ? 'recruiter' : 'candidate';
              var submitField = (btnEl && btnEl.getAttribute('name')) ? btnEl.getAttribute('name') : (role === 'recruiter' ? 'e_login' : 'login');
              var actionUrl = new URL(this.getAttribute('action') || window.location.href, window.location.href).href;
              if (window.JapAuthBridge) {
                window.JapAuthBridge.postMessage(JSON.stringify({
                  type: 'login_submit',
                  role: role,
                  actionUrl: actionUrl,
                  phoneField: phoneField,
                  phone: pEl.value.trim(),
                  password: pwEl.value,
                  submitField: submitField
                }));
              }
            }, true);
          }
        }

        // 4. Report current auth state to Flutter.
        if (shouldReportState && window.JapAuthBridge) {
          var hasLogout = !!document.querySelector('a[href*="logout" i]');
          var hasLoginBtn = !!document.querySelector('.jap-mobile-glass-dock a[href$="/login"], a.btn-jap-glass[href$="/login"]');
          window.JapAuthBridge.postMessage(JSON.stringify({
            type: 'page_state',
            path: (window.location.pathname || '/').toLowerCase(),
            hasLogout: hasLogout,
            hasLoginBtn: hasLoginBtn
          }));
        }
      })();
    ''';
    try {
      await controller.runJavaScript(
        'window.__japReportState = ${reportState ? 'true' : 'false'};\n$script',
      );
    } catch (_) {
      // Ignore transient execution errors during rapid redirects.
    }
  }

  Future<void> _handleJsBridgeMessage(JavaScriptMessage message) async {
    try {
      final decoded = jsonDecode(message.message);
      if (decoded is! Map<String, dynamic>) return;
      final type = decoded['type'] as String?;

      switch (type) {
        case 'login_submit':
          _userLoggedOut = false;
          _autoLoginAttempted = false;
          final profile = SavedAuthProfile(
            role: (decoded['role'] as String?) ?? 'candidate',
            actionUrl: (decoded['actionUrl'] as String?) ?? '',
            phoneField: (decoded['phoneField'] as String?) ?? 'phone',
            phone: (decoded['phone'] as String?) ?? '',
            password: (decoded['password'] as String?) ?? '',
            submitField: (decoded['submitField'] as String?) ?? 'login',
            verified: false,
          );
          await _authService.savePending(profile);
          break;

        case 'logout':
          _userLoggedOut = true;
          _autoLoginAttempted = false;
          await _authService.clear();
          break;

        case 'page_state':
          await _handlePageState(decoded);
          break;

        case 'auto_login_result':
          await _handleAutoLoginResult(decoded);
          break;
      }
    } catch (_) {
      // Ignore malformed bridge payloads.
    }
  }

  Future<void> _handlePageState(Map<String, dynamic> state) async {
    if (!_authLoaded) {
      await _authService.load();
      _authLoaded = true;
    }

    final path = (state['path'] as String?) ?? '/';
    final hasLogout = state['hasLogout'] as bool? ?? false;
    final hasLoginBtn = state['hasLoginBtn'] as bool? ?? false;
    final isLoginPage =
        path.contains('/login') || path.contains('recruiter_login');
    final isPublicAuthFlow = isLoginPage ||
        path.contains('register') ||
        path.contains('forgot_password');
    final isLoggedIn = hasLogout || (!hasLoginBtn && !isPublicAuthFlow);

    final saved = _authService.current;
    if (saved != null && !saved.verified) {
      if (isLoggedIn) {
        await _authService.markVerified();
      } else if (isLoginPage) {
        await _authService.clear();
      }
      return;
    }

    if (!isLoggedIn &&
        saved != null &&
        saved.verified &&
        !_autoLoginAttempted &&
        !_autoLoginInProgress &&
        !_userLoggedOut &&
        !path.contains('register') &&
        !path.contains('forgot_password')) {
      _autoLoginAttempted = true;
      await _performSilentAutoLogin(saved, isLoginPage: isLoginPage);
    }
  }

  Future<void> _performSilentAutoLogin(
    SavedAuthProfile profile, {
    required bool isLoginPage,
  }) async {
    if (!mounted) return;
    setState(() {
      _autoLoginInProgress = true;
    });

    final payloadJson = jsonEncode(<String, dynamic>{
      'actionUrl': profile.actionUrl,
      'phoneField': profile.phoneField,
      'phone': profile.phone,
      'password': profile.password,
      'submitField': profile.submitField,
      'redirectHome': isLoginPage,
    });

    final script = '''
      (async function() {
        try {
          var cfg = $payloadJson;
          var fd = new FormData();
          fd.append(cfg.phoneField, cfg.phone);
          fd.append('password', cfg.password);
          fd.append(cfg.submitField, cfg.submitField);
          var res = await fetch(cfg.actionUrl, {
            method: 'POST',
            credentials: 'include',
            body: fd
          });
          var finalUrl = (res && res.url) ? res.url : '';
          var lower = finalUrl.toLowerCase();
          var stillOnLogin = lower.includes('/login') || lower.includes('recruiter_login');
          window.JapAuthBridge.postMessage(JSON.stringify({
            type: 'auto_login_result',
            success: !!(res && res.ok && !stillOnLogin),
            redirectHome: cfg.redirectHome
          }));
        } catch (e) {
          window.JapAuthBridge.postMessage(JSON.stringify({
            type: 'auto_login_result',
            success: false,
            redirectHome: false
          }));
        }
      })();
    ''';

    try {
      await _controller.runJavaScript(script);
    } catch (_) {
      if (mounted) {
        setState(() {
          _autoLoginInProgress = false;
          _initialLoadDone = true;
        });
      }
    }
  }

  Future<void> _handleAutoLoginResult(Map<String, dynamic> result) async {
    final success = result['success'] as bool? ?? false;
    final redirectHome = result['redirectHome'] as bool? ?? false;

    if (success) {
      if (redirectHome) {
        await _controller.loadRequest(Uri.parse(AppConfig.baseUrl));
      } else {
        await _controller.reload();
      }
    } else {
      await _authService.clear();
    }

    if (mounted) {
      setState(() {
        _autoLoginInProgress = false;
        _initialLoadDone = true;
      });
    }
  }

  Future<List<String>> _handleAndroidFileSelector(
    FileSelectorParams params,
  ) async {
    try {
      if (params.mode == FileSelectorMode.openMultiple) {
        final files = await FilePicker.pickFiles(type: FileType.any);
        return files
            .where((f) => f.path != null)
            .map((f) => Uri.file(f.path!).toString())
            .toList();
      }
      final file = await FilePicker.pickFile(type: FileType.any);
      if (file?.path != null) {
        return [Uri.file(file!.path!).toString()];
      }
    } catch (_) {
      // Return empty list if user cancelled or picker failed.
    }
    return const <String>[];
  }

  void _listenConnectivity() {
    _connectivitySub = Connectivity().onConnectivityChanged.listen((results) {
      final hasNetwork =
          results.any((result) => result != ConnectivityResult.none);
      if (hasNetwork && _hasError && mounted) {
        _reloadPage();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed && _pausedAt != null) {
      final elapsed = DateTime.now().difference(_pausedAt!);
      _pausedAt = null;
      // Keep the 2-hour server session alive after extended background time.
      if (elapsed >= const Duration(minutes: 15) &&
          _authService.current?.verified == true &&
          !_userLoggedOut) {
        _autoLoginAttempted = false;
        _injectPageEnhancements(_controller);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _connectivitySub?.cancel();
    super.dispose();
  }

  Future<void> _reloadPage() async {
    if (_hasError) {
      setState(() {
        _hasError = false;
        _errorMessage = null;
      });
    }
    final current = await _controller.currentUrl();
    if (current == null || current.isEmpty || current == 'about:blank') {
      await _controller.loadRequest(Uri.parse(AppConfig.baseUrl));
    } else {
      await _controller.reload();
    }
  }

  Future<void> _launchExternal(Uri uri) async {
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        _showToast('Unable to open link externally.');
      }
    } catch (_) {
      if (mounted) {
        _showToast('No app available to handle this link.');
      }
    }
  }

  void _showToast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppConfig.obsidianSurface,
        ),
      );
  }

  Future<void> _handleSystemBack() async {
    if (await _controller.canGoBack()) {
      await _controller.goBack();
      return;
    }

    final now = DateTime.now();
    if (_lastBackPress == null ||
        now.difference(_lastBackPress!) > const Duration(seconds: 2)) {
      _lastBackPress = now;
      if (mounted) {
        _showToast('Press back again to exit JobsinAP');
      }
      return;
    }

    await SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _handleSystemBack();
        }
      },
      child: Scaffold(
        backgroundColor: AppConfig.obsidian,
        body: SafeArea(
          top: true,
          bottom: true,
          child: Stack(
            children: [
              WebViewWidget(controller: _controller),
              if (_progress > 0 && _progress < 1.0 && !_hasError)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: LinearProgressIndicator(
                    value: _progress,
                    minHeight: 2.5,
                    backgroundColor: Colors.transparent,
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      AppConfig.brandCrimson,
                    ),
                  ),
                ),
              if (_hasError)
                OfflineView(
                  onRetry: _reloadPage,
                  errorMessage: _errorMessage,
                ),
              IgnorePointer(
                ignoring: _initialLoadDone,
                child: AnimatedOpacity(
                  opacity: _initialLoadDone ? 0.0 : 1.0,
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOut,
                  child: const _InitialBrandSplash(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InitialBrandSplash extends StatelessWidget {
  const _InitialBrandSplash();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppConfig.pearl,
      width: double.infinity,
      height: double.infinity,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              'assets/images/splash_logo.png',
              width: 220,
              fit: BoxFit.contain,
            ),
            const SizedBox(height: 24),
            const SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.8,
                valueColor: AlwaysStoppedAnimation<Color>(
                  AppConfig.brandCrimson,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
