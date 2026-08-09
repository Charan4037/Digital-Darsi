import 'dart:async';

import 'package:razorpay_flutter/razorpay_flutter.dart';

/// Thin wrapper around [Razorpay] that exposes a future-based `pay()` call so
/// callers don't have to juggle three event listeners. One instance per
/// payment attempt — always call [dispose] after the future completes.
///
/// The public key and server-side order id are provided per-call, not baked
/// in, so the same binary can flip between test and live credentials just by
/// updating the backend config returned from `/api/shop/payment-gateway-config`.
class RazorpayService {
  /// Fallback key used only if the backend config endpoint is unreachable and
  /// the caller hasn't supplied one. Leave empty in production to force-fail
  /// fast and surface the misconfig instead of silently charging a test key.
  static const String fallbackTestKey = 'rzp_test_SfP2Wl7uZPJLNN';

  final Razorpay _razorpay = Razorpay();
  Completer<RazorpayResult>? _completer;

  RazorpayService() {
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, _onSuccess);
    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, _onError);
    _razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, _onExternalWallet);
  }

  /// Opens the Razorpay checkout and resolves when the user closes the sheet
  /// (via success, failure, or dismissal).
  ///
  /// - [keyId] is the **public** Razorpay key (rzp_test_* / rzp_live_*). This
  ///   comes from the backend `/api/shop/payment-gateway-config` response.
  /// - [razorpayOrderId] is the server-side Order id returned by the backend
  ///   `/api/shop/payment/razorpay/create-order` endpoint. Passing it enables
  ///   signature verification; omit only in dev fallback.
  /// - [amount] is in the account's base currency (rupees). Razorpay's SDK
  ///   expects paise, which we convert here. Ignored when [razorpayOrderId]
  ///   is set (the server-side order already carries the authoritative amount).
  Future<RazorpayResult> pay({
    required String keyId,
    required double amount,
    required String orderDescription,
    required String name,
    required String email,
    required String contact,
    String currency = 'INR',
    String? razorpayOrderId,
  }) {
    _completer = Completer<RazorpayResult>();
    final options = <String, dynamic>{
      'key': keyId,
      'amount': (amount * 100).round(),
      'currency': currency,
      'name': 'DarsiOnlineStore',
      'description': orderDescription,
      if (razorpayOrderId != null && razorpayOrderId.isNotEmpty)
        'order_id': razorpayOrderId,
      // Force-render every common method. Without this, Razorpay uses the
      // merchant account's defaults, which on un-KYC'd test accounts can hide
      // UPI (and a few others). This only *requests* the methods — if the
      // account has UPI disabled server-side the SDK will still suppress it.
      'method': const {
        'upi': true,
        'card': true,
        'netbanking': true,
        'wallet': true,
        'paylater': true,
        'emi': true,
      },
      'prefill': {
        'contact': contact,
        'email': email,
        'name': name,
      },
      'theme': {'color': '#1C63F2'},
    };
    try {
      _razorpay.open(options);
    } catch (e) {
      _completer!.complete(
        RazorpayResult.failure(message: 'Failed to open gateway: $e'),
      );
    }
    return _completer!.future;
  }

  void dispose() {
    _razorpay.clear();
  }

  void _onSuccess(PaymentSuccessResponse r) {
    _completer?.complete(
      RazorpayResult.success(
        paymentId: r.paymentId ?? '',
        orderId: r.orderId,
        signature: r.signature,
      ),
    );
    _completer = null;
  }

  void _onError(PaymentFailureResponse r) {
    _completer?.complete(
      RazorpayResult.failure(
        code: r.code,
        message: r.message ?? 'Payment failed',
      ),
    );
    _completer = null;
  }

  void _onExternalWallet(ExternalWalletResponse r) {
    _completer?.complete(
      RazorpayResult.failure(
        message: 'External wallet selected: ${r.walletName ?? 'unknown'}',
      ),
    );
    _completer = null;
  }
}

/// Outcome of a single Razorpay checkout attempt.
class RazorpayResult {
  final bool ok;
  final String? paymentId;
  final String? orderId;
  final String? signature;
  final int? code;
  final String? message;

  const RazorpayResult._({
    required this.ok,
    this.paymentId,
    this.orderId,
    this.signature,
    this.code,
    this.message,
  });

  factory RazorpayResult.success({
    required String paymentId,
    String? orderId,
    String? signature,
  }) =>
      RazorpayResult._(
        ok: true,
        paymentId: paymentId,
        orderId: orderId,
        signature: signature,
      );

  factory RazorpayResult.failure({int? code, required String message}) =>
      RazorpayResult._(ok: false, code: code, message: message);

  /// Razorpay's SDK reports user-initiated dismissal with this code. Use it
  /// to distinguish "cancelled" from "actually failed" in the UI.
  bool get isCancelled => code == Razorpay.PAYMENT_CANCELLED;
}
