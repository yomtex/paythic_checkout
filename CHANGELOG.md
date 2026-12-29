## 0.1.0

- Initial release.
- `PaythicCheckout.open(...)` opens the Paythic hosted checkout page in a WebView and returns the result
  (`paid` / `failed` / `expired` / `cancelled`) by polling the public intent status.