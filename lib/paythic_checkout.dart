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
  static Future<PaythicCheckoutResult> open(
    BuildContext context, {
    required String reference,
    required String checkoutUrl,
    String apiBase = 'https://checkout.paythic.com',
    Duration pollInterval = const Duration(seconds: 3),
  }) async {
    final result = await Navigator.of(context).push<PaythicCheckoutResult>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _PaythicCheckoutScreen(
          reference: reference,
          checkoutUrl: checkoutUrl,
          apiBase: apiBase,
          pollInterval: pollInterval,
        ),
      ),
    );
    return result ?? PaythicCheckoutResult(PaythicCheckoutStatus.cancelled, reference);
  }
}

class _PaythicCheckoutScreen extends StatefulWidget {
  final String reference;
  final String checkoutUrl;
  final String apiBase;
  final Duration pollInterval;
  const _PaythicCheckoutScreen({
    required this.reference,
    required this.checkoutUrl,
    required this.apiBase,
    required this.pollInterval,
  });
  @override
  State<_PaythicCheckoutScreen> createState() => _PaythicCheckoutScreenState();
}

class _PaythicCheckoutScreenState extends State<_PaythicCheckoutScreen> {
  late final WebViewController _controller;
  Timer? _timer;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..loadRequest(Uri.parse(widget.checkoutUrl));
    _timer = Timer.periodic(widget.pollInterval, (_) => _poll());
  }

  Future<void> _poll() async {
    if (_done) return;
    try {
      final res = await http.get(
        Uri.parse('${widget.apiBase}/api/v1/paythic/intents/${Uri.encodeComponent(widget.reference)}'),
        headers: const {'Accept': 'application/json'},
      );
      if (res.statusCode != 200) return;
      final body = jsonDecode(res.body);
      final status = body is Map<String, dynamic> ? body['status'] as String? : null;
      final mapped = _map(status);
      if (mapped != null) _finish(mapped);
    } catch (_) {
      // transient network error — keep polling
    }
  }

  PaythicCheckoutStatus? _map(String? s) {
    switch (s) {
      case 'PAID':
        return PaythicCheckoutStatus.paid;
      case 'EXPIRED':
        return PaythicCheckoutStatus.expired;
      case 'FAILED':
        return PaythicCheckoutStatus.failed;
      default:
        return null;
    }
  }

  void _finish(PaythicCheckoutStatus s) {
    if (_done || !mounted) return;
    _done = true;
    _timer?.cancel();
    Navigator.of(context).pop(PaythicCheckoutResult(s, widget.reference));
  }

  @override
  void dispose() {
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
          onPressed: () => Navigator.of(context)
              .pop(PaythicCheckoutResult(PaythicCheckoutStatus.cancelled, widget.reference)),
        ),
      ),
      body: WebViewWidget(controller: _controller),
    );
  }
}
