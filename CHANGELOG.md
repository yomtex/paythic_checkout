## 0.1.1

- Fixed: the result never arrived. The widget read the status from the merchant API, which needs a secret key, so
  every check was refused. It now reads the public `<checkout_url>/status`.
- Fixed: closing the screen just after paying could return `cancelled`. The status is checked once more on close.
- Fixed: a check that finished while the screen was closing could also close the screen underneath.
- The status is checked as soon as the customer returns from the Paythic app, one request at a time, with a timeout.
- `open` throws an `ArgumentError` when `checkoutUrl` does not belong to `reference`.
- `apiBase` is deprecated and ignored: the status address comes from `checkoutUrl`.

## 0.1.0

- Initial release.
- `PaythicCheckout.open(...)` opens the Paythic hosted checkout page in a WebView and returns the result
  (`paid` / `failed` / `expired` / `cancelled`) by polling the public intent status.