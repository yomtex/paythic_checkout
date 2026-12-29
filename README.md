# Paythic Checkout SDK

Open the Paythic hosted checkout page from your app and get the result back. The customer approves and enters
their PIN **only in their own Paythic app** — never in your app or on the page. Your server webhook is the source
of truth; the SDK result is a UX convenience so your app can react immediately.

## How the flow works
1. **Your server** creates an intent (authenticated with your secret key `sk_...`):
   `POST /api/v1/paythic/intents`  →  returns `reference`, `short_code`, `checkout_url`, (optional) you can send `return_url`.
   Only businesses Paythic has approved for the integration can create a (live) intent — the widget inherits that gate.
2. **Your app** opens the checkout for that `reference` + `checkout_url`.
3. The customer scans the QR / enters the code in their Paythic app and approves with their PIN.
4. The SDK detects completion and returns; your webhook also fires. Reconcile on the webhook.

## Flutter
```yaml
# pubspec.yaml
dependencies:
  paythic_checkout:
    path: ../paythic_checkout   # or your hosted/git ref
```
```dart
import 'package:paythic_checkout/paythic_checkout.dart';

final result = await PaythicCheckout.open(
  context,
  reference: intent.reference,     // from your server's create-intent response
  checkoutUrl: intent.checkoutUrl, // https://checkout.paythic.com/c/<reference>
);
if (result.isPaid) {
  // refresh the order — but confirm against your webhook before releasing goods
}
```
Validate the package with `flutter pub get && flutter analyze` in your project (it depends on
`webview_flutter` and `http`).

## Web / other frameworks (JavaScript)
```js
const { openPaythicCheckout } = require('./paythic-checkout.js');

const { status } = await openPaythicCheckout({
  checkoutUrl: intent.checkout_url,
  reference: intent.reference,
});
// status: 'paid' | 'expired' | 'failed' | 'timeout'
```

## Security notes
- The SDK never handles a password or PIN. Approval + PIN happen in the Paythic app.
- Treat `status: 'paid'` as provisional UX; **release goods only after your signed webhook** confirms payment.
- `return_url` (if you set one at intent creation) is honored only when it is https and on your business's own
  registered website host.
