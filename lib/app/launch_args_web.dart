/// Launch options on the web: the page's query parameters
/// (?scene=..., ?date=2026-11-29, ?seed=123&rule=pairs, ?sheet=1).
Map<String, String> launchArgs() => Uri.base.queryParameters;
