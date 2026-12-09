import 'dart:async';

import 'package:razorpay_flutter/razorpay_flutter.dart';
import 'package:sat_core/sat_core.dart';

class PaymentResult {
  final bool success;
  final String? paymentId;
  final String? orderId;
  final String? signature;
  final String? error;

  PaymentResult.ok(this.paymentId, this.orderId, this.signature)
      : success = true,
        error = null;
  PaymentResult.failed(this.error)
      : success = false,
        paymentId = null,
        orderId = null,
        signature = null;
}

/// Friendly text for a failed Razorpay payment. The raw Razorpay message is
/// technical (sometimes JSON), so it only goes to the logs.
String paymentFailureMessage(int? code) {
  switch (code) {
    case Razorpay.PAYMENT_CANCELLED:
      return 'Payment cancelled. Your cart is still saved.';
    case Razorpay.NETWORK_ERROR:
      return offlineMessage;
    default:
      return 'Payment was not completed. Please try again or choose another payment method.';
  }
}

/// Opens Razorpay Checkout (UPI, cards, netbanking, wallets) and waits for the result.
class PaymentService {
  static Future<PaymentResult> pay({
    required Map<String, dynamic> razorpay,
    required String storeName,
    required String description,
  }) {
    final completer = Completer<PaymentResult>();
    final rzp = Razorpay();

    void finish(PaymentResult r) {
      if (!completer.isCompleted) completer.complete(r);
      rzp.clear();
    }

    rzp.on(Razorpay.EVENT_PAYMENT_SUCCESS, (PaymentSuccessResponse r) {
      finish(PaymentResult.ok(r.paymentId, r.orderId, r.signature));
    });
    rzp.on(Razorpay.EVENT_PAYMENT_ERROR, (PaymentFailureResponse r) {
      // Razorpay's message can carry card or bank text: only the code.
      logError(PaymentFailed(r.code), null, 'PaymentService.pay');
      finish(PaymentResult.failed(paymentFailureMessage(r.code)));
    });
    rzp.on(Razorpay.EVENT_EXTERNAL_WALLET, (ExternalWalletResponse r) {
      finish(PaymentResult.failed(
          'This wallet is not supported. Please pay with UPI or card.'));
    });

    final prefill =
        Map<String, dynamic>.from(razorpay['prefill'] as Map? ?? {});
    rzp.open({
      'key': razorpay['key_id'],
      'amount': razorpay['amount'],
      'currency': razorpay['currency'] ?? 'INR',
      'order_id': razorpay['order_id'],
      'name': storeName,
      'description': description,
      'prefill': prefill,
      'theme': {'color': '#064E3B'},
    });
    return completer.future;
  }
}

/// A payment Razorpay reports as failed or cancelled, by its code only.
class PaymentFailed implements Exception {
  const PaymentFailed(this.code);
  final int? code;
  @override
  String toString() => 'Razorpay payment error code=$code';
}
