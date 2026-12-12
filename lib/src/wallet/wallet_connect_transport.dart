// ---- WalletConnectTransport ----

/// Describes this app to the wallet, shown when the user approves the
/// connection request.
class WalletConnectMetadata {
  /// Creates a [WalletConnectMetadata].
  const WalletConnectMetadata({
    required this.name,
    required this.description,
    this.url = '',
    this.icons = const <String>[],
  });

  /// App name shown in the wallet.
  final String name;

  /// Short app description shown in the wallet.
  final String description;

  /// App website URL.
  final String url;

  /// URLs of app icons shown in the wallet.
  final List<String> icons;
}

/// A session approved by the user's wallet.
class WalletConnectSession {
  /// Creates a [WalletConnectSession].
  const WalletConnectSession({required this.topic, required this.accounts});

  /// Session identifier used for every later request.
  final String topic;

  /// Accounts the wallet approved, in CAIP-10 format, for example
  /// `eip155:114:0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266`.
  final List<String> accounts;
}

/// A pending connection: show [uri] to the user, then wait for [session].
class WalletConnectPairing {
  /// Creates a [WalletConnectPairing].
  const WalletConnectPairing({required this.uri, required this.session});

  /// Pairing URI, to show as a QR code or open as a deep link.
  final Uri uri;

  /// Completes when the wallet approves, and completes with an error if the
  /// wallet rejects the request or it expires.
  final Future<WalletConnectSession> session;
}

/// The only part of the WalletConnect stack that the wallet controller
/// talks to.
///
/// The real implementation wraps Reown's sign client. Tests supply a fake,
/// so no test ever opens a network connection.
abstract interface class WalletConnectTransport {
  /// Starts a pairing that asks the wallet for an account on the CAIP-2
  /// [chainId] (for example `eip155:114`).
  Future<WalletConnectPairing> connect({required String chainId});

  /// Returns a stored session that has an account on [chainId], or `null`
  /// when there is none.
  WalletConnectSession? activeSession({required String chainId});

  /// Sends a JSON-RPC [method] with [params] to the wallet of the session
  /// identified by [topic], on the CAIP-2 [chainId], and returns the
  /// wallet's result.
  Future<Object?> request({
    required String topic,
    required String chainId,
    required String method,
    required Object params,
  });

  /// Ends the session identified by [topic].
  Future<void> disconnect({required String topic});
}
