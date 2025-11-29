import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform, HttpHeaders, HttpClient, ContentType, HttpRequest, HttpServer, InternetAddress, HttpStatus;

import 'package:appsflyer_sdk/appsflyer_sdk.dart' as af_core;
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:device_info_plus/device_info_plus.dart';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel, SystemChrome, SystemUiOverlayStyle, rootBundle, ByteData;
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' as r;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:logger/logger.dart';
import 'package:nbar/pushNNN.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'package:provider/provider.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:url_launcher/url_launcher.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz_zone;



// ============================================================================
// Бар-константы (не менять строки)
// ============================================================================
const String shadowConstLoadedOnceKey = "loaded_event_sent_once";
const String shadowConstStatEndpoint = "https://nbar.nclubsystem.bar/stat";
const String shadowConstCachedFcmKey = "cached_fcm_token";

// ============================================================================
// bar_barrel — барный контейнер сервисов
// ============================================================================
class bar_barrel {
  static final bar_barrel bar_singleton = bar_barrel._bar_ctor();
  bar_barrel._bar_ctor();

  factory bar_barrel() => bar_singleton;

  final FlutterSecureStorage bar_safe = const FlutterSecureStorage();
  final bar_tap_log bar_log = bar_tap_log();
  final Connectivity bar_net_sensor = Connectivity();
}

class bar_tap_log {
  final Logger bar_logger = Logger();
  void bar_info(Object bar_msg) => bar_logger.i(bar_msg);
  void bar_warn(Object bar_msg) => bar_logger.w(bar_msg);
  void bar_fail(Object bar_msg) => bar_logger.e(bar_msg);
}

// ============================================================================
// bar_wire — сеть
// ============================================================================
class bar_wire {
  final bar_barrel bar_box = bar_barrel();

  Future<bool> bar_is_online() async {
    final bar_conn = await bar_box.bar_net_sensor.checkConnectivity();
    return bar_conn != ConnectivityResult.none;
  }

  Future<void> bar_post_json(String bar_url, Map<String, dynamic> bar_body) async {
    try {
      await http.post(
        Uri.parse(bar_url),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode(bar_body),
      );
    } catch (e) {
      bar_box.bar_log.bar_fail("castBottleJson error: $e");
    }
  }
}

// ============================================================================
// bar_device — сведения об устройстве
// ============================================================================
class bar_device {
  String? bar_device_id;
  String? bar_session_id = "mafia-one-off";
  String? bar_platform;
  String? bar_os_version;
  String? bar_app_version;
  String? bar_language;
  String? bar_timezone;
  bool bar_push_enabled = true;

  Future<void> bar_collect() async {
    final bar_info = DeviceInfoPlugin();
    if (Platform.isAndroid) {
      final a = await bar_info.androidInfo;
      bar_device_id = a.id;
      bar_platform = "android";
      bar_os_version = a.version.release;
    } else if (Platform.isIOS) {
      final i = await bar_info.iosInfo;
      bar_device_id = i.identifierForVendor;
      bar_platform = "ios";
      bar_os_version = i.systemVersion;
    }
    final info = await PackageInfo.fromPlatform();
    bar_app_version = info.version;
    bar_language = Platform.localeName.split('_')[0];
    bar_timezone = tz_zone.local.name;
    bar_session_id = "voyage-${DateTime.now().millisecondsSinceEpoch}";
  }

  Map<String, dynamic> bar_as_map({String? bar_fcm}) => {
    "fcm_token": bar_fcm ?? 'missing_token',
    "device_id": bar_device_id ?? 'missing_id',
    "app_name": "nbar",
    "instance_id": bar_session_id ?? 'missing_session',
    "platform": bar_platform ?? 'missing_system',
    "os_version": bar_os_version ?? 'missing_build',
    "app_version": bar_app_version ?? 'missing_app',
    "language": bar_language ?? 'en',
    "timezone": bar_timezone ?? 'UTC',
    "push_enabled": bar_push_enabled,
  };
}

// ============================================================================
// bar_af — интеграция с AppsFlyer
// ============================================================================
class bar_af with ChangeNotifier {
  af_core.AppsFlyerOptions? bar_af_opts;
  af_core.AppsflyerSdk? bar_af_sdk;

  String bar_af_uid = "";
  String bar_af_payload = "";

  void bar_init(VoidCallback bar_nudge) {
    final bar_cfg = af_core.AppsFlyerOptions(
      afDevKey: "qsBLmy7dAXDQhowM8V3ca4",
      appId: "6755886751",
      showDebug: true,
      timeToWaitForATTUserAuthorization: 0,
    );
    bar_af_opts = bar_cfg;
    bar_af_sdk = af_core.AppsflyerSdk(bar_cfg);

    bar_af_sdk?.initSdk(
      registerConversionDataCallback: true,
      registerOnAppOpenAttributionCallback: true,
      registerOnDeepLinkingCallback: true,
    );
    bar_af_sdk?.startSDK(
      onSuccess: () => bar_barrel().bar_log.bar_info("Consigliere hoisted"),
      onError: (int bar_code, String bar_msg) =>
          bar_barrel().bar_log.bar_fail("Consigliere storm $bar_code: $bar_msg"),
    );
    bar_af_sdk?.onInstallConversionData((bar_loot) {
      bar_af_payload = bar_loot.toString();
      bar_nudge();
      notifyListeners();
    });
    bar_af_sdk?.getAppsFlyerUID().then((bar_val) {
      bar_af_uid = bar_val.toString();
      bar_nudge();
      notifyListeners();
    });
  }
}

// ============================================================================
// Барные провайдеры
// ============================================================================
final bar_device_provider = r.FutureProvider<bar_device>((bar_ref) async {
  final bar_dev = bar_device();
  await bar_dev.bar_collect();
  return bar_dev;
});

final bar_af_provider = p.ChangeNotifierProvider<bar_af>(
  create: (_) => bar_af(),
);

// ============================================================================
// FCM бэкграунд — барный попугай
// ============================================================================
@pragma('vm:entry-point')
Future<void> bar_bg_fcm(RemoteMessage bar_msg) async {
  bar_barrel().bar_log.bar_info("bg-parrot: ${bar_msg.messageId}");
  bar_barrel().bar_log.bar_info("bg-cargo: ${bar_msg.data}");
}

// ============================================================================
// bar_fcm_pipe — мост для FCM токена через нативный канал
// ============================================================================
class bar_fcm_pipe extends ChangeNotifier {
  final bar_barrel bar_box = bar_barrel();
  String? bar_token;
  final List<void Function(String)> bar_waiters = [];

  String? get bar_token_now => bar_token;

  bar_fcm_pipe() {
    const MethodChannel('com.example.fcm/token').setMethodCallHandler((bar_call) async {
      if (bar_call.method == 'setToken') {
        final String bar_val = bar_call.arguments as String;
        if (bar_val.isNotEmpty) {
          bar_set_token(bar_val);
        }
      }
    });
    bar_restore_cached();
  }

  Future<void> bar_restore_cached() async {
    try {
      final bar_prefs = await SharedPreferences.getInstance();
      final bar_cached = bar_prefs.getString(shadowConstCachedFcmKey);
      if (bar_cached != null && bar_cached.isNotEmpty) {
        bar_set_token(bar_cached, bar_notify_native: false);
      } else {
        final bar_sec = await bar_box.bar_safe.read(key: shadowConstCachedFcmKey);
        if (bar_sec != null && bar_sec.isNotEmpty) {
          bar_set_token(bar_sec, bar_notify_native: false);
        }
      }
    } catch (_) {}
  }

  void bar_set_token(String bar_new, {bool bar_notify_native = true}) async {
    bar_token = bar_new;
    try {
      final bar_prefs = await SharedPreferences.getInstance();
      await bar_prefs.setString(shadowConstCachedFcmKey, bar_new);
      await bar_box.bar_safe.write(key: shadowConstCachedFcmKey, value: bar_new);
    } catch (_) {}
    for (final bar_cb in List.of(bar_waiters)) {
      try {
        bar_cb(bar_new);
      } catch (e) {
        bar_box.bar_log.bar_warn("parrot-waiter error: $e");
      }
    }
    bar_waiters.clear();
    notifyListeners();
  }

  Future<void> bar_wait_token(Function(String bar_t) bar_on_token) async {
    try {
      await FirebaseMessaging.instance.requestPermission(alert: true, badge: true, sound: true);
      if (bar_token != null && bar_token!.isNotEmpty) {
        bar_on_token(bar_token!);
        return;
      }
      bar_waiters.add(bar_on_token);
    } catch (e) {
      bar_box.bar_log.bar_fail("ParrotBridge awaitFeather: $e");
    }
  }
}

// ============================================================================
// bar_loader — пульсирующая красная буква N на фоне 0xFF1A1A22
// ============================================================================
class bar_loader extends StatefulWidget {
  const bar_loader({super.key});

  @override
  State<bar_loader> createState() => _bar_loader_state();
}

class _bar_loader_state extends State<bar_loader> with SingleTickerProviderStateMixin {
  late final AnimationController bar_anim;
  late final Animation<double> bar_scale;

  @override
  void initState() {
    super.initState();
    bar_anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
      lowerBound: 0.0,
      upperBound: 1.0,
    );
    bar_scale = Tween<double>(begin: 0.92, end: 1.08).animate(
      CurvedAnimation(parent: bar_anim, curve: Curves.easeInOut),
    );
    bar_anim.repeat(reverse: true);
  }

  @override
  void dispose() {
    bar_anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF1A1A22),
      width: double.infinity,
      height: double.infinity,
      alignment: Alignment.center,
      child: ScaleTransition(
        scale: bar_scale,
        child: const Text(
          'N',
          style: TextStyle(
            color: Colors.red,
            fontSize: 96,
            fontWeight: FontWeight.w900,
            letterSpacing: 2,
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// bar_splash — старт с пульсирующей N
// ============================================================================
class bar_splash extends StatefulWidget {
  const bar_splash({Key? key}) : super(key: key);

  @override
  State<bar_splash> createState() => bar_splash_state();
}

class bar_splash_state extends State<bar_splash> {
  final bar_fcm_pipe bar_pipe = bar_fcm_pipe();
  bool bar_once = false;
  Timer? bar_fallback;
  bool bar_cover_mute = false;

  @override
  void initState() {
    super.initState();

    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.black,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
    ));

    bar_pipe.bar_wait_token((bar_sig) => bar_go(bar_sig));
    bar_fallback = Timer(const Duration(seconds: 8), () => bar_go(''));

    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => bar_cover_mute = true);
    });
  }

  void bar_go(String bar_sig) {
    if (bar_once) return;
    bar_once = true;
    bar_fallback?.cancel();
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => bar_harbor(bar_signal: bar_sig)),
    );
  }

  @override
  void dispose() {
    bar_fallback?.cancel();
    bar_pipe.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: const Stack(
        children: [
          Center(child: bar_loader()),
        ],
      ),
    );
  }
}

// ============================================================================
// bar_bosun + bar_courier — MVVM бар-прослойка
// ============================================================================
class bar_bosun with ChangeNotifier {
  final bar_device bar_dev;
  final bar_af bar_ads;

  bar_bosun({required this.bar_dev, required this.bar_ads});

  Map<String, dynamic> bar_device_payload(String? bar_token) => bar_dev.bar_as_map(bar_fcm: bar_token);

  Map<String, dynamic> bar_af_payload(String? bar_token) => {
    "content": {
      "af_data": bar_ads.bar_af_payload,
      "af_id": bar_ads.bar_af_uid,
      "fb_app_name": "nbar",
      "app_name": "nbar",
      "deep": null,
      "bundle_identifier": "com.nabr.barnabr",
      "app_version": "1.0.0",
      "apple_id": "6755886751",
      "fcm_token": bar_token ?? "no_token",
      "device_id": bar_dev.bar_device_id ?? "no_device",
      "instance_id": bar_dev.bar_session_id ?? "no_instance",
      "platform": bar_dev.bar_platform ?? "no_type",
      "os_version": bar_dev.bar_os_version ?? "no_os",
      "app_version": bar_dev.bar_app_version ?? "no_app",
      "language": bar_dev.bar_language ?? "en",
      "timezone": bar_dev.bar_timezone ?? "UTC",
      "push_enabled": bar_dev.bar_push_enabled,
      "useruid": bar_ads.bar_af_uid,
    },
  };
}

class bar_courier {
  final bar_bosun bar_model;
  final InAppWebViewController Function() bar_get_web;

  bar_courier({required this.bar_model, required this.bar_get_web});

  Future<void> bar_save_device_to_ls(String? bar_token) async {
    final bar_map = bar_model.bar_device_payload(bar_token);
    await bar_get_web().evaluateJavascript(source: '''
localStorage.setItem('app_data', JSON.stringify(${jsonEncode(bar_map)}));
''');
  }

  Future<void> bar_send_raw_to_web(String? bar_token) async {
    final bar_payload = bar_model.bar_af_payload(bar_token);
    final bar_json = jsonEncode(bar_payload);
    bar_barrel().bar_log.bar_info("SendRawData: $bar_json");
    await bar_get_web().evaluateJavascript(source: "sendRawData(${jsonEncode(bar_json)});");
  }
}

// ============================================================================
// Барные переходы/статистика
// ============================================================================
Future<String> bar_trace_final_url(String bar_start, {int bar_hops = 10}) async {
  final bar_client = HttpClient();

  try {
    var bar_curr = Uri.parse(bar_start);
    for (int bar_i = 0; bar_i < bar_hops; bar_i++) {
      final bar_req = await bar_client.getUrl(bar_curr);
      bar_req.followRedirects = false;
      final bar_res = await bar_req.close();
      if (bar_res.isRedirect) {
        final bar_loc = bar_res.headers.value(HttpHeaders.locationHeader);
        if (bar_loc == null || bar_loc.isEmpty) break;
        final bar_next = Uri.parse(bar_loc);
        bar_curr = bar_next.hasScheme ? bar_next : bar_curr.resolveUri(bar_next);
        continue;
      }
      return bar_curr.toString();
    }
    return bar_curr.toString();
  } catch (e) {
    debugPrint("chartFinalUrl error: $e");
    return bar_start;
  } finally {
    bar_client.close(force: true);
  }
}

Future<void> bar_post_stat({
  required String bar_event,
  required int bar_t_start,
  required String bar_url,
  required int bar_t_finish,
  required String bar_sid,
  int? bar_first_ts,
}) async {
  try {
    final bar_final = await bar_trace_final_url(bar_url);
    final bar_payload = {
      "event": bar_event,
      "timestart": bar_t_start,
      "timefinsh": bar_t_finish,
      "url": bar_final,
      "appleID": "6755886751",
      "open_count": "$bar_sid/$bar_t_start",
    };

    print("loadingstatinsic $bar_payload");
    final bar_res = await http.post(
      Uri.parse("$shadowConstStatEndpoint/$bar_sid"),
      headers: {"Content-Type": "application/json"},
      body: jsonEncode(bar_payload),
    );
    print(" ur _loaded$shadowConstStatEndpoint/$bar_sid");
    debugPrint("_postStat status=${bar_res.statusCode} body=${bar_res.body}");
  } catch (e) {
    debugPrint("_postStat error: $e");
  }
}

// ============================================================================
// bar_harbor — главный WebView
// ============================================================================
class bar_harbor extends StatefulWidget {
  final String? bar_signal;
  const bar_harbor({super.key, required this.bar_signal});

  @override
  State<bar_harbor> createState() => bar_harbor_state();
}

class bar_harbor_state extends State<bar_harbor> with WidgetsBindingObserver {
  late InAppWebViewController bar_web;
  bool bar_busy = false;
  final String bar_home = "https://nbar.nclubsystem.bar/";
  final bar_device bar_dev = bar_device();
  final bar_af bar_ads = bar_af();

  int bar_hatch = 0;
  DateTime? bar_nap_at;
  bool bar_veil = false;
  double bar_progress = 0.0;
  late Timer bar_progress_timer;
  final int bar_warm_secs = 6;
  bool bar_cover = true;

  bool bar_loaded_once_sent = false;
  int? bar_first_page_ts;

  bar_courier? bar_mail;
  bar_bosun? bar_vm;

  String bar_current_url = "";
  var bar_start_ts = 0;

  final Set<String> bar_proto = {
    'tg', 'telegram',
    'whatsapp',
    'viber',
    'skype',
    'fb-messenger',
    'sgnl',
    'tel',
    'mailto',
    'bnl',
    'fb', 'instagram', 'twitter', 'x',
  };

  final Set<String> bar_outer_hosts = {
    't.me', 'telegram.me', 'telegram.dog',
    'wa.me', 'api.whatsapp.com', 'chat.whatsapp.com',
    'm.me',
    'signal.me',
    'bnl.com', 'www.bnl.com',
    'x.com', 'www.x.com',
    'twitter.com', 'www.twitter.com',
    'facebook.com', 'www.facebook.com', 'm.facebook.com',
    'instagram.com', 'www.instagram.com',
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    bar_first_page_ts = DateTime.now().millisecondsSinceEpoch;

    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => bar_cover = false);
    });
    Future.delayed(const Duration(seconds: 3), () {
      if (!mounted) return;
    });
    Future.delayed(const Duration(seconds: 7), () {
      if (!mounted) return;
      setState(() => bar_veil = true);
    });

    bar_boot();
  }

  Future<void> bar_load_once_flag() async {
    final bar_prefs = await SharedPreferences.getInstance();
    bar_loaded_once_sent = bar_prefs.getBool(shadowConstLoadedOnceKey) ?? false;
  }

  Future<void> bar_save_once_flag() async {
    final bar_prefs = await SharedPreferences.getInstance();
    await bar_prefs.setBool(shadowConstLoadedOnceKey, true);
    bar_loaded_once_sent = true;
  }

  Future<void> bar_send_loaded_once({required String bar_url, required int bar_start}) async {
    if (bar_loaded_once_sent) {
      print("Loaded already sent, skipping");
      return;
    }
    final bar_now = DateTime.now().millisecondsSinceEpoch;
    await bar_post_stat(
      bar_event: "Loaded",
      bar_t_start: bar_start,
      bar_t_finish: bar_now,
      bar_url: bar_url,
      bar_sid: bar_ads.bar_af_uid,
      bar_first_ts: bar_first_page_ts,
    );
    await bar_save_once_flag();
  }

  void bar_boot() {
    bar_warm_progress();
    bar_bind_fcm();
    bar_ads.bar_init(() => setState(() {}));
    bar_bind_notify_channel();
    bar_prep_device();

    Future.delayed(const Duration(seconds: 6), () async {
      await bar_push_device();
      await bar_push_af();
    });
  }

  void bar_bind_fcm() {
    FirebaseMessaging.onMessage.listen((bar_msg) {
      final bar_link = bar_msg.data['uri'];
      if (bar_link != null) {
        bar_go_to(bar_link.toString());
      } else {
        bar_reset_home();
      }
    });
    FirebaseMessaging.onMessageOpenedApp.listen((bar_msg) {
      final bar_link = bar_msg.data['uri'];
      if (bar_link != null) {
        bar_go_to(bar_link.toString());
      } else {
        bar_reset_home();
      }
    });
  }

  void bar_bind_notify_channel() {
    MethodChannel('com.example.fcm/notification').setMethodCallHandler((bar_call) async {
      if (bar_call.method == "onNotificationTap") {
        final Map<String, dynamic> bar_payload = Map<String, dynamic>.from(bar_call.arguments);
        if (bar_payload["uri"] != null && !bar_payload["uri"].contains("Нет URI")) {
         Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (context) => bar_captain_deckload(bar_payload["uri"].toString())),
                (route) => false,
          );
        }
      }
    });
  }

  Future<void> bar_prep_device() async {
    try {
      await bar_dev.bar_collect();
      await bar_req_push_perms();
      bar_vm = bar_bosun(bar_dev: bar_dev, bar_ads: bar_ads);
      bar_mail = bar_courier(bar_model: bar_vm!, bar_get_web: () => bar_web);
      await bar_load_once_flag();
    } catch (e) {
      bar_barrel().bar_log.bar_fail("prepare-quartermaster fail: $e");
    }
  }

  Future<void> bar_req_push_perms() async {
    FirebaseMessaging bar_fm = FirebaseMessaging.instance;
    await bar_fm.requestPermission(alert: true, badge: true, sound: true);
  }

  void bar_go_to(String bar_link) async {
    if (mounted) {
      await bar_web.loadUrl(urlRequest: URLRequest(url: WebUri(bar_link)));
    }
  }

  void bar_reset_home() async {
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) {
        bar_web.loadUrl(urlRequest: URLRequest(url: WebUri(bar_home)));
      }
    });
  }

  Future<void> bar_push_device() async {
    bar_barrel().bar_log.bar_info("TOKEN ship ${widget.bar_signal}");
    if (!mounted) return;
    setState(() => bar_busy = true);
    try {
      await bar_mail?.bar_save_device_to_ls(widget.bar_signal);
    } finally {
      if (mounted) setState(() => bar_busy = false);
    }
  }

  Future<void> bar_push_af() async {
    await bar_mail?.bar_send_raw_to_web(widget.bar_signal);
  }

  void bar_warm_progress() {
    int bar_t = 0;
    bar_progress = 0.0;
    bar_progress_timer = Timer.periodic(const Duration(milliseconds: 100), (bar_timer) {
      if (!mounted) return;
      setState(() {
        bar_t++;
        bar_progress = bar_t / (bar_warm_secs * 10);
        if (bar_progress >= 1.0) {
          bar_progress = 1.0;
          bar_progress_timer.cancel();
        }
      });
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState bar_state) {
    if (bar_state == AppLifecycleState.paused) {
      bar_nap_at = DateTime.now();
    }
    if (bar_state == AppLifecycleState.resumed) {
      if (Platform.isIOS && bar_nap_at != null) {
        final bar_now = DateTime.now();
        final bar_drift = bar_now.difference(bar_nap_at!);
        if (bar_drift > const Duration(minutes: 25)) {
          bar_reboard();
        }
      }
      bar_nap_at = null;
    }
  }

  void bar_reboard() {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => bar_harbor(bar_signal: widget.bar_signal)),
            (route) => false,
      );
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    bar_progress_timer.cancel();
    super.dispose();
  }

  bool bar_looks_like_bare_mail(Uri bar_uri) {
    final bar_scheme = bar_uri.scheme;
    if (bar_scheme.isNotEmpty) return false;
    final bar_raw = bar_uri.toString();
    return bar_raw.contains('@') && !bar_raw.contains(' ');
  }

  Uri bar_make_mailto(Uri bar_uri) {
    final bar_full = bar_uri.toString();
    final bar_parts = bar_full.split('?');
    final bar_email = bar_parts.first;
    final bar_q = bar_parts.length > 1 ? Uri.splitQueryString(bar_parts[1]) : <String, String>{};
    return Uri(scheme: 'mailto', path: bar_email, queryParameters: bar_q.isEmpty ? null : bar_q);
  }

  bool bar_is_platformish(Uri bar_u) {
    final bar_s = bar_u.scheme.toLowerCase();
    if (bar_proto.contains(bar_s)) return true;

    if (bar_s == 'http' || bar_s == 'https') {
      final bar_h = bar_u.host.toLowerCase();
      if (bar_outer_hosts.contains(bar_h)) return true;
      if (bar_h.endsWith('t.me')) return true;
      if (bar_h.endsWith('wa.me')) return true;
      if (bar_h.endsWith('m.me')) return true;
      if (bar_h.endsWith('signal.me')) return true;
      if (bar_h.endsWith('x.com')) return true;
      if (bar_h.endsWith('twitter.com')) return true;
      if (bar_h.endsWith('facebook.com')) return true;
      if (bar_h.endsWith('instagram.com')) return true;
    }
    return false;
  }

  Uri bar_norm_to_http(Uri bar_u) {
    final bar_s = bar_u.scheme.toLowerCase();

    if (bar_s == 'tg' || bar_s == 'telegram') {
      final bar_q = bar_u.queryParameters;
      final bar_domain = bar_q['domain'];
      if (bar_domain != null && bar_domain.isNotEmpty) {
        return Uri.https('t.me', '/$bar_domain', {if (bar_q['start'] != null) 'start': bar_q['start']!});
      }
      final bar_path = bar_u.path.isNotEmpty ? bar_u.path : '';
      return Uri.https('t.me', '/$bar_path', bar_u.queryParameters.isEmpty ? null : bar_u.queryParameters);
    }

    if ((bar_s == 'http' || bar_s == 'https') && bar_u.host.toLowerCase().endsWith('t.me')) {
      return bar_u;
    }

    if (bar_s == 'viber') return bar_u;

    if (bar_s == 'whatsapp') {
      final bar_q = bar_u.queryParameters;
      final bar_phone = bar_q['phone'];
      final bar_text = bar_q['text'];
      if (bar_phone != null && bar_phone.isNotEmpty) {
        return Uri.https('wa.me', '/${bar_digits_only(bar_phone)}', {if (bar_text != null && bar_text.isNotEmpty) 'text': bar_text});
      }
      return Uri.https('wa.me', '/', {if (bar_text != null && bar_text.isNotEmpty) 'text': bar_text});
    }

    if ((bar_s == 'http' || bar_s == 'https') &&
        (bar_u.host.toLowerCase().endsWith('wa.me') || bar_u.host.toLowerCase().endsWith('whatsapp.com'))) {
      return bar_u;
    }

    if (bar_s == 'skype') return bar_u;

    if (bar_s == 'fb-messenger') {
      final bar_path = bar_u.pathSegments.isNotEmpty ? bar_u.pathSegments.join('/') : '';
      final bar_q = bar_u.queryParameters;
      final bar_id = bar_q['id'] ?? bar_q['user'] ?? bar_path;
      if (bar_id.isNotEmpty) {
        return Uri.https('m.me', '/$bar_id', bar_u.queryParameters.isEmpty ? null : bar_u.queryParameters);
      }
      return Uri.https('m.me', '/', bar_u.queryParameters.isEmpty ? null : bar_u.queryParameters);
    }

    if (bar_s == 'sgnl') {
      final bar_q = bar_u.queryParameters;
      final bar_phone = bar_q['phone'];
      final bar_user = bar_u.queryParameters['username'];
      if (bar_phone != null && bar_phone.isNotEmpty) return Uri.https('signal.me', '/#p/${bar_digits_only(bar_phone)}');
      if (bar_user != null && bar_user.isNotEmpty) return Uri.https('signal.me', '/#u/$bar_user');
      final bar_path = bar_u.pathSegments.join('/');
      if (bar_path.isNotEmpty) return Uri.https('signal.me', '/$bar_path', bar_u.queryParameters.isEmpty ? null : bar_u.queryParameters);
      return bar_u;
    }

    if (bar_s == 'tel') {
      return Uri.parse('tel:${bar_digits_only(bar_u.path)}');
    }

    if (bar_s == 'mailto') return bar_u;

    if (bar_s == 'bnl') {
      final bar_new = bar_u.path.isNotEmpty ? bar_u.path : '';
      return Uri.https('bnl.com', '/$bar_new', bar_u.queryParameters.isEmpty ? null : bar_u.queryParameters);
    }

    if ((bar_s == 'http' || bar_s == 'https')) {
      final bar_host = bar_u.host.toLowerCase();
      if (bar_host.endsWith('x.com') ||
          bar_host.endsWith('twitter.com') ||
          bar_host.endsWith('facebook.com') ||
          bar_host.startsWith('m.facebook.com') ||
          bar_host.endsWith('instagram.com')) {
        return bar_u;
      }
    }

    if (bar_s == 'fb' || bar_s == 'instagram' || bar_s == 'twitter' || bar_s == 'x') {
      return bar_u;
    }

    return bar_u;
  }

  Future<bool> bar_open_mail(Uri bar_mailto) async {
    final bar_gmail = bar_gmailize(bar_mailto);
    return await bar_open_web(bar_gmail);
  }

  Uri bar_gmailize(Uri bar_m) {
    final bar_q = bar_m.queryParameters;
    final Map<String, String> bar_params = <String, String>{
      'view': 'cm',
      'fs': '1',
      if (bar_m.path.isNotEmpty) 'to': bar_m.path,
      if ((bar_q['subject'] ?? '').isNotEmpty) 'su': bar_q['subject']!,
      if ((bar_q['body'] ?? '').isNotEmpty) 'body': bar_q['body']!,
      if ((bar_q['cc'] ?? '').isNotEmpty) 'cc': bar_q['cc']!,
      if ((bar_q['bcc'] ?? '').isNotEmpty) 'bcc': bar_q['bcc']!,
    };
    return Uri.https('mail.google.com', '/mail/', bar_params);
  }

  Future<bool> bar_open_web(Uri bar_u) async {
    try {
      if (await launchUrl(bar_u, mode: LaunchMode.inAppBrowserView)) return true;
      return await launchUrl(bar_u, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('openInAppBrowser error: $e; url=$bar_u');
      try {
        return await launchUrl(bar_u, mode: LaunchMode.externalApplication);
      } catch (_) {
        return false;
      }
    }
  }

  String bar_digits_only(String bar_s) => bar_s.replaceAll(RegExp(r'[^0-9+]'), '');

  @override
  Widget build(BuildContext context) {
    bar_bind_notify_channel(); // повторная привязка на всякий случай

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFF1A1A22),
        body: Stack(
          children: [
            if (bar_cover)
              const bar_loader()
            else
              Container(
                color: Colors.black,
                child: Stack(
                  children: [
                    InAppWebView(
                      key: ValueKey(bar_hatch),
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
                        transparentBackground: true,
                      ),
                      initialUrlRequest: URLRequest(url: WebUri(bar_home)),
                      onWebViewCreated: (bar_c) {
                        bar_web = bar_c;

                        bar_vm ??= bar_bosun(bar_dev: bar_dev, bar_ads: bar_ads);
                        bar_mail ??= bar_courier(bar_model: bar_vm!, bar_get_web: () => bar_web);

                        bar_web.addJavaScriptHandler(
                          handlerName: 'onServerResponse',
                          callback: (bar_args) async {


                            try {
                              final bar_saved = bar_args.isNotEmpty &&
                                  bar_args[0] is Map &&
                                  bar_args[0]['savedata'].toString() == "false";

                              print("Load True " + bar_args[0].toString());
                              if (bar_saved)  {

                              }
                            } catch (_) {}
                            if (bar_args.isEmpty) return null;
                            try {
                              return bar_args.reduce((bar_curr, bar_next) => bar_curr + bar_next);
                            } catch (_) {
                              return bar_args.first;
                            }
                          },
                        );
                      },
                      onLoadStart: (bar_c, bar_u) async {
                        setState(() {
                          bar_start_ts = DateTime.now().millisecondsSinceEpoch;
                        });
                        setState(() => bar_busy = true);
                        final bar_v = bar_u;
                        if (bar_v != null) {
                          if (bar_looks_like_bare_mail(bar_v)) {
                            try {
                              await bar_c.stopLoading();
                            } catch (_) {}
                            final bar_mailto = bar_make_mailto(bar_v);
                            await bar_open_mail(bar_mailto);
                            return;
                          }
                          final bar_scheme = bar_v.scheme.toLowerCase();
                          if (bar_scheme != 'http' && bar_scheme != 'https') {
                            try {
                              await bar_c.stopLoading();
                            } catch (_) {}
                          }
                        }
                      },
                      onLoadError: (bar_ctrl, bar_url, bar_code, bar_msg) async {
                        final bar_now = DateTime.now().millisecondsSinceEpoch;
                        final bar_ev = "InAppWebViewError(code=$bar_code, message=$bar_msg)";
                        await bar_post_stat(
                          bar_event: bar_ev,
                          bar_t_start: bar_now,
                          bar_t_finish: bar_now,
                          bar_url: bar_url?.toString() ?? '',
                          bar_sid: bar_ads.bar_af_uid,
                          bar_first_ts: bar_first_page_ts,
                        );
                        if (mounted) setState(() => bar_busy = false);
                      },
                      onReceivedHttpError: (bar_ctrl, bar_req, bar_err_resp) async {
                        final bar_now = DateTime.now().millisecondsSinceEpoch;
                        final bar_ev = "HTTPError(status=${bar_err_resp.statusCode}, reason=${bar_err_resp.reasonPhrase})";
                        await bar_post_stat(
                          bar_event: bar_ev,
                          bar_t_start: bar_now,
                          bar_t_finish: bar_now,
                          bar_url: bar_req.url?.toString() ?? '',
                          bar_sid: bar_ads.bar_af_uid,
                          bar_first_ts: bar_first_page_ts,
                        );
                      },
                      onReceivedError: (bar_ctrl, bar_req, bar_err) async {
                        final bar_now = DateTime.now().millisecondsSinceEpoch;
                        final bar_desc = (bar_err.description ?? '').toString();
                        final bar_ev = "WebResourceError(code=${bar_err}, message=$bar_desc)";
                        await bar_post_stat(
                          bar_event: bar_ev,
                          bar_t_start: bar_now,
                          bar_t_finish: bar_now,
                          bar_url: bar_req.url?.toString() ?? '',
                          bar_sid: bar_ads.bar_af_uid,
                          bar_first_ts: bar_first_page_ts,
                        );
                      },
                      onLoadStop: (bar_c, bar_u) async {
                        await bar_c.evaluateJavascript(source: "console.log('Harbor up!');");
                        await bar_push_device();
                        await bar_push_af();

                        setState(() => bar_current_url = bar_u.toString());

                        Future.delayed(const Duration(seconds: 20), () {
                          bar_send_loaded_once(bar_url: bar_current_url.toString(), bar_start: bar_start_ts);
                        });

                        if (mounted) setState(() => bar_busy = false);
                      },
                      shouldOverrideUrlLoading: (bar_c, bar_action) async {
                        final bar_uri = bar_action.request.url;
                        if (bar_uri == null) return NavigationActionPolicy.ALLOW;

                        if (bar_looks_like_bare_mail(bar_uri)) {
                          final bar_mailto = bar_make_mailto(bar_uri);
                          await bar_open_mail(bar_mailto);
                          return NavigationActionPolicy.CANCEL;
                        }

                        final bar_scheme = bar_uri.scheme.toLowerCase();

                        if (bar_scheme == 'mailto') {
                          await bar_open_mail(bar_uri);
                          return NavigationActionPolicy.CANCEL;
                        }

                        if (bar_scheme == 'tel') {
                          await launchUrl(bar_uri, mode: LaunchMode.externalApplication);
                          return NavigationActionPolicy.CANCEL;
                        }

                        if (bar_is_platformish(bar_uri)) {
                          final bar_web_u = bar_norm_to_http(bar_uri);

                          final bar_host = (bar_web_u.host.isNotEmpty ? bar_web_u.host : bar_uri.host).toLowerCase();
                          final bar_is_social =
                              bar_host.endsWith('x.com') ||
                                  bar_host.endsWith('twitter.com') ||
                                  bar_host.endsWith('facebook.com') ||
                                  bar_host.startsWith('m.facebook.com') ||
                                  bar_host.endsWith('instagram.com') ||
                                  bar_host.endsWith('t.me') ||
                                  bar_host.endsWith('telegram.me') ||
                                  bar_host.endsWith('telegram.dog');

                          if (bar_is_social) {
                            await bar_open_web(bar_web_u.scheme == 'http' || bar_web_u.scheme == 'https' ? bar_web_u : bar_uri);
                            return NavigationActionPolicy.CANCEL;
                          }

                          if (bar_web_u.scheme == 'http' || bar_web_u == bar_uri) {
                            await bar_open_web(bar_web_u);
                          } else {
                            try {
                              if (await canLaunchUrl(bar_uri)) {
                                await launchUrl(bar_uri, mode: LaunchMode.externalApplication);
                              } else if (bar_web_u != bar_uri && (bar_web_u.scheme == 'http' || bar_web_u.scheme == 'https')) {
                                await bar_open_web(bar_web_u);
                              }
                            } catch (_) {}
                          }
                          return NavigationActionPolicy.CANCEL;
                        }

                        if (bar_scheme != 'http' && bar_scheme != 'https') {
                          return NavigationActionPolicy.CANCEL;
                        }

                        return NavigationActionPolicy.ALLOW;
                      },
                      onCreateWindow: (bar_c, bar_req) async {
                        final bar_uri = bar_req.request.url;
                        if (bar_uri == null) return false;

                        if (bar_looks_like_bare_mail(bar_uri)) {
                          final bar_mailto = bar_make_mailto(bar_uri);
                          await bar_open_mail(bar_mailto);
                          return false;
                        }

                        final bar_scheme = bar_uri.scheme.toLowerCase();

                        if (bar_scheme == 'mailto') {
                          await bar_open_mail(bar_uri);
                          return false;
                        }

                        if (bar_scheme == 'tel') {
                          await launchUrl(bar_uri, mode: LaunchMode.externalApplication);
                          return false;
                        }

                        if (bar_is_platformish(bar_uri)) {
                          final bar_web_u = bar_norm_to_http(bar_uri);

                          final bar_host = (bar_web_u.host.isNotEmpty ? bar_web_u.host : bar_uri.host).toLowerCase();
                          final bar_is_social =
                              bar_host.endsWith('x.com') ||
                                  bar_host.endsWith('twitter.com') ||
                                  bar_host.endsWith('facebook.com') ||
                                  bar_host.startsWith('m.facebook.com') ||
                                  bar_host.endsWith('instagram.com') ||
                                  bar_host.endsWith('t.me') ||
                                  bar_host.endsWith('telegram.me') ||
                                  bar_host.endsWith('telegram.dog');

                          if (bar_is_social) {
                            await bar_open_web(bar_web_u.scheme == 'http' || bar_web_u.scheme == 'https' ? bar_web_u : bar_uri);
                            return false;
                          }

                          if (bar_web_u.scheme == 'http' || bar_web_u.scheme == 'https') {
                            await bar_open_web(bar_web_u);
                          } else {
                            try {
                              if (await canLaunchUrl(bar_uri)) {
                                await launchUrl(bar_uri, mode: LaunchMode.externalApplication);
                              } else if (bar_web_u != bar_uri && (bar_web_u.scheme == 'http' || bar_web_u.scheme == 'https')) {
                                await bar_open_web(bar_web_u);
                              }
                            } catch (_) {}
                          }
                          return false;
                        }

                        if (bar_scheme == 'http' || bar_scheme == 'https') {
                          bar_c.loadUrl(urlRequest: URLRequest(url: bar_uri));
                        }
                        return false;
                      },
                      onDownloadStartRequest: (bar_c, bar_req) async {
                        await bar_open_web(bar_req.url);
                      },
                    ),
                    Visibility(
                      visible: !bar_veil,
                      child: const bar_loader(),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// bar_outer_deck — отдельный WebView для внешней ссылки (из нотификаций)
// ============================================================================
class bar_outer_deck extends StatefulWidget with WidgetsBindingObserver {
  final String bar_url;
  const bar_outer_deck(this.bar_url, {super.key});

  @override
  State<bar_outer_deck> createState() => bar_outer_deck_state();
}

class bar_outer_deck_state extends State<bar_outer_deck> with WidgetsBindingObserver {
  late InAppWebViewController bar_deck;

  final Set<String> bar_proto = {
    'tg', 'telegram',
    'whatsapp',
    'viber',
    'skype',
    'fb-messenger',
    'sgnl',
    'tel',
    'mailto',
    'bnl',
    'fb', 'instagram', 'twitter', 'x',
  };

  final Set<String> bar_outer_hosts = {
    't.me', 'telegram.me', 'telegram.dog',
    'wa.me', 'api.whatsapp.com', 'chat.whatsapp.com',
    'm.me',
    'signal.me',
    'bnl.com', 'www.bnl.com',
    'x.com', 'www.x.com',
    'twitter.com', 'www.twitter.com',
    'facebook.com', 'www.facebook.com', 'm.facebook.com',
    'instagram.com', 'www.instagram.com',
  };

  bool bar_looks_like_bare_mail(Uri bar_u) {
    final bar_s = bar_u.scheme;
    if (bar_s.isNotEmpty) return false;
    final bar_raw = bar_u.toString();
    return bar_raw.contains('@') && !bar_raw.contains(' ');
  }

  Uri bar_make_mailto(Uri bar_u) {
    final bar_full = bar_u.toString();
    final bar_parts = bar_full.split('?');
    final bar_email = bar_parts.first;
    final bar_q = bar_parts.length > 1 ? Uri.splitQueryString(bar_parts[1]) : <String, String>{};
    return Uri(scheme: 'mailto', path: bar_email, queryParameters: bar_q.isEmpty ? null : bar_q);
  }

  bool bar_is_platformish(Uri bar_u) {
    final bar_s = bar_u.scheme.toLowerCase();
    if (bar_proto.contains(bar_s)) return true;

    if (bar_s == 'http' || bar_s == 'https') {
      final bar_h = bar_u.host.toLowerCase();
      if (bar_outer_hosts.contains(bar_h)) return true;
      if (bar_h.endsWith('t.me')) return true;
      if (bar_h.endsWith('wa.me')) return true;
      if (bar_h.endsWith('m.me')) return true;
      if (bar_h.endsWith('signal.me')) return true;
      if (bar_h.endsWith('x.com')) return true;
      if (bar_h.endsWith('twitter.com')) return true;
      if (bar_h.endsWith('facebook.com')) return true;
      if (bar_h.endsWith('instagram.com')) return true;
    }
    return false;
  }

  Uri bar_norm_to_http(Uri bar_u) {
    final bar_s = bar_u.scheme.toLowerCase();

    if (bar_s == 'tg' || bar_s == 'telegram') {
      final bar_q = bar_u.queryParameters;
      final bar_domain = bar_q['domain'];
      if (bar_domain != null && bar_domain.isNotEmpty) {
        return Uri.https('t.me', '/$bar_domain', {if (bar_q['start'] != null) 'start': bar_q['start']!});
      }
      final bar_path = bar_u.path.isNotEmpty ? bar_u.path : '';
      return Uri.https('t.me', '/$bar_path', bar_u.queryParameters.isEmpty ? null : bar_u.queryParameters);
    }

    if ((bar_s == 'http' || bar_s == 'https') && bar_u.host.toLowerCase().endsWith('t.me')) {
      return bar_u;
    }

    if (bar_s == 'viber') return bar_u;

    if (bar_s == 'whatsapp') {
      final bar_q = bar_u.queryParameters;
      final bar_phone = bar_q['phone'];
      final bar_text = bar_q['text'];
      if (bar_phone != null && bar_phone.isNotEmpty) {
        return Uri.https('wa.me', '/${bar_digits_only(bar_phone)}', {if (bar_text != null && bar_text.isNotEmpty) 'text': bar_text});
      }
      return Uri.https('wa.me', '/', {if (bar_text != null && bar_text.isNotEmpty) 'text': bar_text});
    }

    if ((bar_s == 'http' || bar_s == 'https') &&
        (bar_u.host.toLowerCase().endsWith('wa.me') || bar_u.host.toLowerCase().endsWith('whatsapp.com'))) {
      return bar_u;
    }

    if (bar_s == 'skype') return bar_u;

    if (bar_s == 'fb-messenger') {
      final bar_path = bar_u.pathSegments.isNotEmpty ? bar_u.pathSegments.join('/') : '';
      final bar_q = bar_u.queryParameters;
      final bar_id = bar_q['id'] ?? bar_q['user'] ?? bar_path;
      if (bar_id.isNotEmpty) {
        return Uri.https('m.me', '/$bar_id', bar_u.queryParameters.isEmpty ? null : bar_u.queryParameters);
      }
      return Uri.https('m.me', '/', bar_u.queryParameters.isEmpty ? null : bar_u.queryParameters);
    }

    if (bar_s == 'sgnl') {
      final bar_q = bar_u.queryParameters;
      final bar_ph = bar_q['phone'];
      final bar_un = bar_u.queryParameters['username'];
      if (bar_ph != null && bar_ph.isNotEmpty) return Uri.https('signal.me', '/#p/${bar_digits_only(bar_ph)}');
      if (bar_un != null && bar_un.isNotEmpty) return Uri.https('signal.me', '/#u/$bar_un');
      final bar_path = bar_u.pathSegments.join('/');
      if (bar_path.isNotEmpty) return Uri.https('signal.me', '/$bar_path', bar_u.queryParameters.isEmpty ? null : bar_u.queryParameters);
      return bar_u;
    }

    if (bar_s == 'tel') {
      return Uri.parse('tel:${bar_digits_only(bar_u.path)}');
    }

    if (bar_s == 'mailto') return bar_u;

    if (bar_s == 'bnl') {
      final bar_new_path = bar_u.path.isNotEmpty ? bar_u.path : '';
      return Uri.https('bnl.com', '/$bar_new_path', bar_u.queryParameters.isEmpty ? null : bar_u.queryParameters);
    }

    if ((bar_s == 'http' || bar_s == 'https')) {
      final bar_host = bar_u.host.toLowerCase();
      if (bar_host.endsWith('x.com') ||
          bar_host.endsWith('twitter.com') ||
          bar_host.endsWith('facebook.com') ||
          bar_host.startsWith('m.facebook.com') ||
          bar_host.endsWith('instagram.com')) {
        return bar_u;
      }
    }

    if (bar_s == 'fb' || bar_s == 'instagram' || bar_s == 'twitter' || bar_s == 'x') {
      return bar_u;
    }

    return bar_u;
  }

  Future<bool> bar_open_mail(Uri bar_mailto) async {
    final bar_gmail = bar_gmailize(bar_mailto);
    return await bar_open_web(bar_gmail);
  }

  Uri bar_gmailize(Uri bar_m) {
    final bar_q = bar_m.queryParameters;
    final Map<String, String> bar_params = <String, String>{
      'view': 'cm',
      'fs': '1',
      if (bar_m.path.isNotEmpty) 'to': bar_m.path,
      if ((bar_q['subject'] ?? '').isNotEmpty) 'su': bar_q['subject']!,
      if ((bar_q['body'] ?? '').isNotEmpty) 'body': bar_q['body']!,
      if ((bar_q['cc'] ?? '').isNotEmpty) 'cc': bar_q['cc']!,
      if ((bar_q['bcc'] ?? '').isNotEmpty) 'bcc': bar_q['bcc']!,
    };
    return Uri.https('mail.google.com', '/mail/', bar_params);
  }

  Future<bool> bar_open_web(Uri bar_u) async {
    try {
      if (await launchUrl(bar_u, mode: LaunchMode.inAppBrowserView)) return true;
      return await launchUrl(bar_u, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('openInAppBrowser error: $e; url=$bar_u');
      try {
        return await launchUrl(bar_u, mode: LaunchMode.externalApplication);
      } catch (_) {
        return false;
      }
    }
  }

  String bar_digits_only(String bar_s) => bar_s.replaceAll(RegExp(r'[^0-9+]'), '');

  @override
  Widget build(BuildContext context) {
    final bar_dark = MediaQuery.of(context).platformBrightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: bar_dark ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: InAppWebView(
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
          initialUrlRequest: URLRequest(url: WebUri(widget.bar_url)),
          onWebViewCreated: (bar_c) => bar_deck = bar_c,
          shouldOverrideUrlLoading: (bar_c, bar_action) async {
            final bar_uri = bar_action.request.url;
            if (bar_uri == null) return NavigationActionPolicy.ALLOW;

            if (bar_looks_like_bare_mail(bar_uri)) {
              final bar_mailto = bar_make_mailto(bar_uri);
              await bar_open_mail(bar_mailto);
              return NavigationActionPolicy.CANCEL;
            }

            final bar_scheme = bar_uri.scheme.toLowerCase();

            if (bar_scheme == 'mailto') {
              await bar_open_mail(bar_uri);
              return NavigationActionPolicy.CANCEL;
            }

            if (bar_scheme == 'tel') {
              await launchUrl(bar_uri, mode: LaunchMode.externalApplication);
              return NavigationActionPolicy.CANCEL;
            }

            if (bar_is_platformish(bar_uri)) {
              final bar_web_u = bar_norm_to_http(bar_uri);

              final bar_host = (bar_web_u.host.isNotEmpty ? bar_web_u.host : bar_uri.host).toLowerCase();
              final bar_is_social =
                  bar_host.endsWith('x.com') ||
                      bar_host.endsWith('twitter.com') ||
                      bar_host.endsWith('facebook.com') ||
                      bar_host.startsWith('m.facebook.com') ||
                      bar_host.endsWith('instagram.com') ||
                      bar_host.endsWith('t.me') ||
                      bar_host.endsWith('telegram.me') ||
                      bar_host.endsWith('telegram.dog');

              if (bar_is_social) {
                await bar_open_web(bar_web_u.scheme == 'http' || bar_web_u.scheme == 'https' ? bar_web_u : bar_uri);
                return NavigationActionPolicy.CANCEL;
              }

              if (bar_web_u.scheme == 'http' || bar_web_u == bar_uri) {
                await bar_open_web(bar_web_u);
              } else {
                try {
                  if (await canLaunchUrl(bar_uri)) {
                    await launchUrl(bar_uri, mode: LaunchMode.externalApplication);
                  } else if (bar_web_u != bar_uri && (bar_web_u.scheme == 'http' || bar_web_u.scheme == 'https')) {
                    await bar_open_web(bar_web_u);
                  }
                } catch (_) {}
              }
              return NavigationActionPolicy.CANCEL;
            }

            if (bar_scheme != 'http' && bar_scheme != 'https') {
              return NavigationActionPolicy.CANCEL;
            }

            return NavigationActionPolicy.ALLOW;
          },
          onCreateWindow: (bar_c, bar_req) async {
            final bar_uri = bar_req.request.url;
            if (bar_uri == null) return false;

            if (bar_looks_like_bare_mail(bar_uri)) {
              final bar_mailto = bar_make_mailto(bar_uri);
              await bar_open_mail(bar_mailto);
              return false;
            }

            final bar_scheme = bar_uri.scheme.toLowerCase();

            if (bar_scheme == 'mailto') {
              await bar_open_mail(bar_uri);
              return false;
            }

            if (bar_scheme == 'tel') {
              await launchUrl(bar_uri, mode: LaunchMode.externalApplication);
              return false;
            }

            if (bar_is_platformish(bar_uri)) {
              final bar_web_u = bar_norm_to_http(bar_uri);

              final bar_host = (bar_web_u.host.isNotEmpty ? bar_web_u.host : bar_uri.host).toLowerCase();
              final bar_is_social =
                  bar_host.endsWith('x.com') ||
                      bar_host.endsWith('twitter.com') ||
                      bar_host.endsWith('facebook.com') ||
                      bar_host.startsWith('m.facebook.com') ||
                      bar_host.endsWith('instagram.com') ||
                      bar_host.endsWith('t.me') ||
                      bar_host.endsWith('telegram.me') ||
                      bar_host.endsWith('telegram.dog');

              if (bar_is_social) {
                await bar_open_web(bar_web_u.scheme == 'http' || bar_web_u.scheme == 'https' ? bar_web_u : bar_uri);
                return false;
              }

              if (bar_web_u.scheme == 'http' || bar_web_u.scheme == 'https') {
                await bar_open_web(bar_web_u);
              } else {
                try {
                  if (await canLaunchUrl(bar_uri)) {
                    await launchUrl(bar_uri, mode: LaunchMode.externalApplication);
                  } else if (bar_web_u != bar_uri && (bar_web_u.scheme == 'http' || bar_web_u.scheme == 'https')) {
                    await bar_open_web(bar_web_u);
                  }
                } catch (_) {}
              }
              return false;
            }

            if (bar_scheme == 'http' || bar_scheme == 'https') {
              bar_c.loadUrl(urlRequest: URLRequest(url: bar_uri));
            }
            return false;
          },
          onDownloadStartRequest: (bar_c, bar_req) async {
            await bar_open_web(bar_req.url);
          },
        ),
      ),
    );
  }
}

// ============================================================================
// main()
// ============================================================================
void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp();
  FirebaseMessaging.onBackgroundMessage(bar_bg_fcm);

  if (Platform.isAndroid) {
    await InAppWebViewController.setWebContentsDebuggingEnabled(true);
  }
  tz_data.initializeTimeZones();

  runApp(
    p.MultiProvider(
      providers: [
        bar_af_provider,
      ],
      child: r.ProviderScope(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          home: const bar_splash(),
        ),
      ),
    ),
  );
}

