
import 'dart:convert';
import 'dart:io';

import 'package:appsflyer_sdk/appsflyer_sdk.dart' show AppsFlyerOptions, AppsflyerSdk;
import 'package:device_info_plus/device_info_plus.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodCall, MethodChannel, SystemUiOverlayStyle;
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:timezone/data/latest.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

// Если у вас нет этих экранов — удалите строку ниже или адаптируйте:
// import 'main.dart' show SpiritMafiaHarbor, SpiritCaptainHarbor, CaptainHarbor, CaptainDeck, captain_harbor;

// ============================================================================
// Бар-паттерны/инфраструктура (snake_case)
// ============================================================================

class bar_black_box {
  const bar_black_box();
  void bar_log(Object msg) => debugPrint('[BarBlackBox] $msg');
  void bar_warn(Object msg) => debugPrint('[BarBlackBox/WARN] $msg');
  void bar_err(Object msg) => debugPrint('[BarBlackBox/ERR] $msg');
}

class bar_rum_chest {
  static final bar_rum_chest _bar_single = bar_rum_chest._bar_ctor();
  bar_rum_chest._bar_ctor();
  factory bar_rum_chest() => _bar_single;

  final bar_black_box bar_box = const bar_black_box();
}

/// Утилиты маршрутов/почты (Bar Sextant)
class bar_sextant_kit {
  // Похоже ли на голый e-mail (без схемы)
  static bool bar_looks_like_bare_mail(Uri bar_uri) {
    final s = bar_uri.scheme;
    if (s.isNotEmpty) return false;
    final raw = bar_uri.toString();
    return raw.contains('@') && !raw.contains(' ');
  }

  // Превращает "bare" или обычный URL в mailto:
  static Uri bar_to_mailto(Uri bar_uri) {
    final full = bar_uri.toString();
    final bits = full.split('?');
    final who = bits.first;
    final qp = bits.length > 1 ? Uri.splitQueryString(bits[1]) : <String, String>{};
    return Uri(
      scheme: 'mailto',
      path: who,
      queryParameters: qp.isEmpty ? null : qp,
    );
  }

  // Делает Gmail compose-ссылку
  static Uri bar_gmailize(Uri bar_mailto) {
    final qp = bar_mailto.queryParameters;
    final params = <String, String>{
      'view': 'cm',
      'fs': '1',
      if (bar_mailto.path.isNotEmpty) 'to': bar_mailto.path,
      if ((qp['subject'] ?? '').isNotEmpty) 'su': qp['subject']!,
      if ((qp['body'] ?? '').isNotEmpty) 'body': qp['body']!,
      if ((qp['cc'] ?? '').isNotEmpty) 'cc': qp['cc']!,
      if ((qp['bcc'] ?? '').isNotEmpty) 'bcc': qp['bcc']!,
    };
    return Uri.https('mail.google.com', '/mail/', params);
  }

  static String bar_digits_only(String s) => s.replaceAll(RegExp(r'[^0-9+]'), '');
}

/// Сервис открытия внешних ссылок/протоколов (Bar Messenger)
class bar_parrot_signal {
  static Future<bool> bar_open(Uri bar_uri) async {
    try {
      if (await launchUrl(bar_uri, mode: LaunchMode.inAppBrowserView)) return true;
      return await launchUrl(bar_uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('BarParrotSignal error: $e; url=$bar_uri');
      try {
        return await launchUrl(bar_uri, mode: LaunchMode.externalApplication);
      } catch (_) {
        return false;
      }
    }
  }
}

// ============================================================================
// FCM Background Handler — бар-попугай
// ============================================================================
@pragma('vm:entry-point')
Future<void> bar_bg_parrot(RemoteMessage bar_bottle) async {
  debugPrint("Spirit Bottle ID: ${bar_bottle.messageId}");
  debugPrint("Spirit Bottle Data: ${bar_bottle.data}");
}

// ============================================================================
//
// Виджет: bar_captain_deckload — экран с InAppWebView и всей логикой
//
// ============================================================================
class bar_captain_deckload extends StatefulWidget with WidgetsBindingObserver {
  String bar_sea_route;
  bar_captain_deckload(this.bar_sea_route, {super.key});

  @override
  State<bar_captain_deckload> createState() => _bar_captain_deckload_state(bar_sea_route);
}

class _bar_captain_deckload_state extends State<bar_captain_deckload> with WidgetsBindingObserver {
  _bar_captain_deckload_state(this._bar_current_route);

  final bar_rum_chest _bar_rum = bar_rum_chest();

  late InAppWebViewController _bar_helm; // штурвал
  String? _bar_parrot_token; // FCM token
  String? _bar_ship_id; // device id
  String? _bar_ship_build; // os build
  String? _bar_ship_kind; // android/ios
  String? _bar_ship_lang; // locale/lang
  String? _bar_app_tz; // timezone
  bool _bar_push_enabled = true; // push enabled
  bool _bar_busy = false;
  bool _bar_gate_overlay = false;
  String _bar_current_route;
  DateTime? _bar_last_pause;

  // Внешние гавани (tg/wa/bnl)
  final Set<String> _bar_harbor_hosts = {
    't.me', 'telegram.me', 'telegram.dog',
    'wa.me', 'api.whatsapp.com', 'chat.whatsapp.com',
    'bnl.com', 'www.bnl.com',
  };
  final Set<String> _bar_harbor_schemes = {'tg', 'telegram', 'whatsapp', 'bnl'};

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);
    FirebaseMessaging.onBackgroundMessage(bar_bg_parrot);

    _bar_setup_fcm();
    _bar_collect_device_info();
    _bar_bind_fcm_foreground();
    _bar_bind_notification_channel();

    Future.delayed(const Duration(seconds: 2), () {});
    Future.delayed(const Duration(seconds: 6), () {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState bar_state) {
    if (bar_state == AppLifecycleState.paused) {
      _bar_last_pause = DateTime.now();
    }
    if (bar_state == AppLifecycleState.resumed) {
      if (Platform.isIOS && _bar_last_pause != null) {
        final now = DateTime.now();
        final drift = now.difference(_bar_last_pause!);
        if (drift > const Duration(minutes: 25)) {
          _bar_hard_reload_to_harbor();
        }
      }
      _bar_last_pause = null;
    }
  }

  void _bar_hard_reload_to_harbor() {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Замените на ваш нужный маршрут/экран:
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => bar_captain_deckload(_bar_current_route)),
            (route) => false,
      );
    });
  }

  // --------------------------------------------------------------------------
  // Каналы связи: FCM и нативный канал
  // --------------------------------------------------------------------------
  void _bar_bind_fcm_foreground() {
    FirebaseMessaging.onMessage.listen((RemoteMessage bar_bottle) {
      if (bar_bottle.data['uri'] != null) {
        _bar_sail_to(bar_bottle.data['uri'].toString());
      } else {
        _bar_back_home();
      }
    });

    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage bar_bottle) {
      if (bar_bottle.data['uri'] != null) {
        _bar_sail_to(bar_bottle.data['uri'].toString());
      } else {
        _bar_back_home();
      }
    });
  }

  void _bar_sail_to(String bar_new_lane) async {
    await _bar_helm.loadUrl(urlRequest: URLRequest(url: WebUri(bar_new_lane)));
  }

  void _bar_back_home() async {
    Future.delayed(const Duration(seconds: 3), () {
      _bar_helm.loadUrl(urlRequest: URLRequest(url: WebUri(_bar_current_route)));
    });
  }

  Future<void> _bar_setup_fcm() async {
    FirebaseMessaging bar_deck = FirebaseMessaging.instance;
    await bar_deck.requestPermission(alert: true, badge: true, sound: true);
    _bar_parrot_token = await bar_deck.getToken();
  }

  // --------------------------------------------------------------------------
  // Сбор инфо об устройстве
  // --------------------------------------------------------------------------
  Future<void> _bar_collect_device_info() async {
    try {
      final detective = DeviceInfoPlugin();
      if (Platform.isAndroid) {
        final a = await detective.androidInfo;
        _bar_ship_id = a.id;
        _bar_ship_kind = "android";
        _bar_ship_build = a.version.release;
      } else if (Platform.isIOS) {
        final i = await detective.iosInfo;
        _bar_ship_id = i.identifierForVendor;
        _bar_ship_kind = "ios";
        _bar_ship_build = i.systemVersion;
      }
      final pkg = await PackageInfo.fromPlatform();
      _bar_ship_lang = Platform.localeName.split('_')[0];
      _bar_app_tz = timezone.local.name;
      // pkg.version можно использовать при необходимости
    } catch (e) {
      debugPrint("Bar Device Info Error: $e");
    }
  }

  void _bar_bind_notification_channel() {
    MethodChannel('com.example.fcm/notification').setMethodCallHandler((MethodCall call) async {
      if (call.method == "onNotificationTap") {
        final Map<String, dynamic> payload = Map<String, dynamic>.from(call.arguments);
        if (payload["uri"] != null && !payload["uri"].contains("Нет URI")) {
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (context) => bar_captain_deckload(payload["uri"].toString())),
                (route) => false,
          );
        }
      }
    });
  }

  // --------------------------------------------------------------------------
  // UI
  // --------------------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    _bar_bind_notification_channel(); // повторная привязка

    final is_dark = MediaQuery.of(context).platformBrightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: is_dark ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            InAppWebView(
              initialSettings: InAppWebViewSettings(
                javaScriptEnabled: true,
                disableDefaultErrorPage: true,
                mediaPlaybackRequiresUserGesture: false,
                allowsInlineMediaPlayback: true,
                allowsPictureInPictureMediaPlayback: true,
                useOnDownloadStart: true,
                javaScriptCanOpenWindowsAutomatically: true,
                useShouldOverrideUrlLoading: true,
                supportMultipleWindows: true,
              ),
              initialUrlRequest: URLRequest(url: WebUri(_bar_current_route)),
              onWebViewCreated: (controller) {
                _bar_helm = controller;

                _bar_helm.addJavaScriptHandler(
                  handlerName: 'onServerResponse',
                  callback: (bar_args) {
                    _bar_rum.bar_box.bar_log("JS Args: $bar_args");
                    try {
                      return bar_args.reduce((v, e) => v + e);
                    } catch (_) {
                      return bar_args.toString();
                    }
                  },
                );
              },
              onLoadStart: (controller, uri) async {
                if (uri != null) {
                  if (bar_sextant_kit.bar_looks_like_bare_mail(uri)) {
                    try {
                      await controller.stopLoading();
                    } catch (_) {}
                    final mailto = bar_sextant_kit.bar_to_mailto(uri);
                    await bar_parrot_signal.bar_open(bar_sextant_kit.bar_gmailize(mailto));
                    return;
                  }
                  final s = uri.scheme.toLowerCase();
                  if (s != 'http' && s != 'https') {
                    try {
                      await controller.stopLoading();
                    } catch (_) {}
                  }
                }
              },
              onLoadStop: (controller, uri) async {
                await controller.evaluateJavascript(source: "console.log('Ahoy from JS!');");
              },
              shouldOverrideUrlLoading: (controller, nav) async {
                final uri = nav.request.url;
                if (uri == null) return NavigationActionPolicy.ALLOW;

                if (bar_sextant_kit.bar_looks_like_bare_mail(uri)) {
                  final mailto = bar_sextant_kit.bar_to_mailto(uri);
                  await bar_parrot_signal.bar_open(bar_sextant_kit.bar_gmailize(mailto));
                  return NavigationActionPolicy.CANCEL;
                }

                final sch = uri.scheme.toLowerCase();
                if (sch == 'mailto') {
                  await bar_parrot_signal.bar_open(bar_sextant_kit.bar_gmailize(uri));
                  return NavigationActionPolicy.CANCEL;
                }

                if (_bar_is_outer_harbor(uri)) {
                  await bar_parrot_signal.bar_open(_bar_map_outer_to_http(uri));
                  return NavigationActionPolicy.CANCEL;
                }

                if (sch != 'http' && sch != 'https') {
                  return NavigationActionPolicy.CANCEL;
                }
                return NavigationActionPolicy.ALLOW;
              },
              onCreateWindow: (controller, req) async {
                final u = req.request.url;
                if (u == null) return false;

                if (bar_sextant_kit.bar_looks_like_bare_mail(u)) {
                  final m = bar_sextant_kit.bar_to_mailto(u);
                  await bar_parrot_signal.bar_open(bar_sextant_kit.bar_gmailize(m));
                  return false;
                }

                final sch = u.scheme.toLowerCase();
                if (sch == 'mailto') {
                  await bar_parrot_signal.bar_open(bar_sextant_kit.bar_gmailize(u));
                  return false;
                }

                if (_bar_is_outer_harbor(u)) {
                  await bar_parrot_signal.bar_open(_bar_map_outer_to_http(u));
                  return false;
                }

                if (sch == 'http' || sch == 'https') {
                  controller.loadUrl(urlRequest: URLRequest(url: u));
                }
                return false;
              },
            ),

            if (_bar_busy)
              Positioned.fill(
                child: Container(
                  color: Colors.black87,
                  child: Center(
                    child: CircularProgressIndicator(
                      backgroundColor: Colors.grey.shade800,
                      valueColor: const AlwaysStoppedAnimation<Color>(Colors.amber),
                      strokeWidth: 6,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ========================================================================
  // Бар-утилиты маршрутов (протоколы/внешние гавани)
  // ========================================================================
  bool _bar_is_outer_harbor(Uri bar_uri) {
    final sch = bar_uri.scheme.toLowerCase();
    if (_bar_harbor_schemes.contains(sch)) return true;

    if (sch == 'http' || sch == 'https') {
      final h = bar_uri.host.toLowerCase();
      if (_bar_harbor_hosts.contains(h)) return true;
    }
    return false;
  }

  Uri _bar_map_outer_to_http(Uri bar_uri) {
    final sch = bar_uri.scheme.toLowerCase();

    if (sch == 'tg' || sch == 'telegram') {
      final qp = bar_uri.queryParameters;
      final domain = qp['domain'];
      if (domain != null && domain.isNotEmpty) {
        return Uri.https('t.me', '/$domain', {
          if (qp['start'] != null) 'start': qp['start']!,
        });
      }
      final path = bar_uri.path.isNotEmpty ? bar_uri.path : '';
      return Uri.https('t.me', '/$path', qp.isEmpty ? null : qp);
    }

    if (sch == 'whatsapp') {
      final qp = bar_uri.queryParameters;
      final phone = qp['phone'];
      final text = qp['text'];
      if (phone != null && phone.isNotEmpty) {
        return Uri.https('wa.me', '/${bar_sextant_kit.bar_digits_only(phone)}', {
          if (text != null && text.isNotEmpty) 'text': text,
        });
      }
      return Uri.https('wa.me', '/', {if (text != null && text.isNotEmpty) 'text': text});
    }

    if (sch == 'bnl') {
      final new_path = bar_uri.path.isNotEmpty ? bar_uri.path : '';
      return Uri.https('bnl.com', '/$new_path', bar_uri.queryParameters.isEmpty ? null : bar_uri.queryParameters);
    }

    return bar_uri;
  }
}