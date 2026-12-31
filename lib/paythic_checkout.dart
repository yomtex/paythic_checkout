import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:webview_flutter/webview_flutter.dart';

/// Outcome of a Paythic checkout. The merchant's own webhook remains the source of truth;
/// this result is a UX convenience so the app can react immediately.
enum PaythicCheckoutStatus { paid, failed, expired, cancelled }

class PaythicCheckoutResult {
  final PaythicCheckoutStatus status;
  final String reference;
  const PaythicCheckoutResult(this.status, this.reference);
  bool get isPaid => status == PaythicCheckoutStatus.paid;
}

/// Opens the Paythic hosted checkout page for one payment intent and resolves when it reaches a final state.
///
/// Usage (after your server created the intent and returned its reference + checkout_url):
/// ```dart
/// final r = await PaythicCheckout.open(
///   context,
///   reference: intent.reference,
///   checkoutUrl: intent.checkoutUrl,
/// );
/// if (r.isPaid) { /* refresh order */ }
/// ```
class PaythicCheckout {
  /// [checkoutUrl] must be the `checkout_url` returned with [reference]; an [ArgumentError] is thrown if they
  /// belong to different payments. The status is read from the public `<checkoutUrl>/status`, which needs no key:
  /// never put your secret key in an app.
  static Future<PaythicCheckoutResult> open(
    BuildContext context, {
    required String reference,
    required String checkoutUrl,
    @Deprecated('Ignored. The status address comes from checkoutUrl.') String? apiBase,
    Duration pollInterval = const Duration(seconds: 3),
  }) async {
    final checkoutUri = Uri.parse(checkoutUrl);
    final statusUri = _statusUri(checkoutUri, reference);
    final result = await Navigator.of(context).push<PaythicCheckoutResult>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _PaythicCheckoutScreen(
          reference: reference,
          checkoutUri: checkoutUri,
          statusUri: statusUri,
          pollInterval: pollInterval,
        ),
      ),
    );
    if (result != null) return result;
    // Closed by the customer (close button, back button or swipe). They may have approved the payment seconds
    // ago, so ask once more before calling it cancelled.
    final last = await _fetchStatus(statusUri, const Duration(seconds: 4));
    return PaythicCheckoutResult(last ?? PaythicCheckoutStatus.cancelled, reference);
  }
}

/// `https://checkout.paythic.com/c/{reference}` -> `https://checkout.paythic.com/c/{reference}/status`
Uri _statusUri(Uri checkout, String reference) {
  final segments = checkout.pathSegments.where((s) => s.isNotEmpty).toList();
  if (!checkout.hasScheme || checkout.host.isEmpty || segments.isEmpty || segments.last != reference) {
    throw ArgumentError.value(checkout.toString(), 'checkoutUrl', 'is not the checkout_url of payment $reference');
  }
  return Uri(
    scheme: checkout.scheme,
    host: checkout.host,
    port: checkout.hasPort ? checkout.port : null,
    pathSegments: [...segments, 'status'],
  );
}

/// The final state of the payment, or null while it is still open or when the status could not be read.
Future<PaythicCheckoutStatus?> _fetchStatus(Uri uri, Duration timeout) async {
  try {
    final res = await http.get(uri, headers: const {'Accept': 'application/json'}).timeout(timeout);
    if (res.statusCode != 200) return null;
    final body = jsonDecode(res.body);
    switch (body is Map<String, dynamic> ? body['status'] : null) {
      case 'PAID':
        return PaythicCheckoutStatus.paid;
      case 'EXPIRED':
        return PaythicCheckoutStatus.expired;
      case 'FAILED':
        return PaythicCheckoutStatus.failed;
      default:
        return null;
    }
  } catch (_) {
    return null; // transient network error: the caller asks again
  }
}

class _PaythicCheckoutScreen extends StatefulWidget {
  final String reference;
  final Uri checkoutUri;
  final Uri statusUri;
  final Duration pollInterval;
  const _PaythicCheckoutScreen({
    required this.reference,
    required this.checkoutUri,
    required this.statusUri,
    required this.pollInterval,
  });
  @override
  State<_PaythicCheckoutScreen> createState() => _PaythicCheckoutScreenState();
}

class _PaythicCheckoutScreenState extends State<_PaythicCheckoutScreen> with WidgetsBindingObserver {
  late final WebViewController _controller;
  Timer? _timer;
  bool _polling = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..loadRequest(widget.checkoutUri);
    _timer = Timer.periodic(widget.pollInterval, (_) => _poll());
  }

  /// The customer leaves for the Paythic app to approve; check as soon as they come back.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _poll();
  }

  Future<void> _poll() async {
    if (_polling) return; // one request at a time on a slow network
    _polling = true;
    final status = await _fetchStatus(widget.statusUri, const Duration(seconds: 10));
    _polling = false;
    if (status != null) _finish(status);
  }

  void _finish(PaythicCheckoutStatus status) {
    if (!mounted) return;
    // While the screen is already closing, popping again would close the merchant's own screen.
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
    _timer?.cancel();
    Navigator.of(context).pop(PaythicCheckoutResult(status, widget.reference));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pay with Paythic'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: WebViewWidget(controller: _controller),
    );
  }
}
