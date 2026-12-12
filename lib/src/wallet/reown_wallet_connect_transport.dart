// coverage:ignore-file
// This adapter only forwards calls to Reown's sign client, which opens real
// network connections and needs a wallet app to answer, so it cannot run in
// unit tests. It is verified by hand with a real wallet.

import 'package:flare_flutter_sdk/src/exceptions/flare_exception.dart';
import 'package:flare_flutter_sdk/src/wallet/wallet_connect_transport.dart';
import 'package:reown_core/pairing/utils/pairing_models.dart'
    show PairingMetadata;
import 'package:reown_sign/reown_sign.dart'
    show
        ReownSignClient,
        ReownSignError,
        RequiredNamespace,
        SessionData,
        SessionRequestParams;

// ---- ReownWalletConnectTransport ----

/// [WalletConnectTransport] backed by Reown's sign client, the dApp side of
/// WalletConnect.
///
/// Requires a Flutter app: Reown depends on Flutter plugins, which is why
/// this class lives in `package:flare_flutter_sdk/walletconnect.dart` and
/// not in the main library.
///
/// Example:
///
/// ```dart
/// final transport = await ReownWalletConnectTransport.create(
///   projectId: 'YOUR_REOWN_PROJECT_ID',
///   metadata: const WalletConnectMetadata(
///     name: 'My app',
///     description: 'Uses Flare Network',
///   ),
/// );
/// final controller = WalletConnectController(
///   network: FlareNetwork.coston2,
///   transport: transport,
/// );
/// ```
///
/// A project ID is created for free in the Reown dashboard:
/// https://dashboard.reown.com
class ReownWalletConnectTransport implements WalletConnectTransport {
  /// Creates a transport around an existing Reown sign [_client].
  ///
  /// Most callers should use [ReownWalletConnectTransport.create] instead.
  ReownWalletConnectTransport(this._client);

  final ReownSignClient _client;

  /// The WalletConnect namespace of EVM chains, which includes Flare.
  static const String _namespace = 'eip155';

  /// Requestable JSON-RPC methods.
  static const List<String> _methods = [
    'eth_signTransaction',
    'eth_sendTransaction',
  ];

  /// Events the app listens to.
  static const List<String> _events = ['chainChanged', 'accountsChanged'];

  /// Creates and initializes a Reown sign client, then wraps it.
  ///
  /// The [projectId] comes from the Reown dashboard. By default the client
  /// stores sessions on the device, so [WalletConnectController
  /// .restoreSession] can recover them after a restart; set [memoryStore]
  /// to keep them in memory only.
  ///
  /// Throws an [ArgumentError] if [projectId] is empty.
  static Future<ReownWalletConnectTransport> create({
    required String projectId,
    required WalletConnectMetadata metadata,
    bool memoryStore = false,
  }) async {
    if (projectId.trim().isEmpty) {
      throw ArgumentError.value(projectId, 'projectId', 'must not be empty');
    }
    final client = await ReownSignClient.createInstance(
      projectId: projectId,
      metadata: PairingMetadata(
        name: metadata.name,
        description: metadata.description,
        url: metadata.url,
        icons: metadata.icons,
      ),
      memoryStore: memoryStore,
    );
    return ReownWalletConnectTransport(client);
  }

  @override
  Future<WalletConnectPairing> connect({required String chainId}) {
    return _guard(() async {
      // requiredNamespaces is deprecated in Reown's client, so the chain is
      // requested through optionalNamespaces.
      final response = await _client.connect(
        optionalNamespaces: {
          _namespace: RequiredNamespace(
            chains: [chainId],
            methods: _methods,
            events: _events,
          ),
        },
      );
      final uri = response.uri;
      if (uri == null) {
        throw FlareException('WalletConnect did not return a pairing URI.');
      }
      return WalletConnectPairing(
        uri: uri,
        session: _guard(() => response.session.future.then(_toSession)),
      );
    });
  }

  @override
  WalletConnectSession? activeSession({required String chainId}) {
    final prefix = '$chainId:';
    for (final data in _client.getActiveSessions().values) {
      final session = _toSession(data);
      if (session.accounts.any((account) => account.startsWith(prefix))) {
        return session;
      }
    }
    return null;
  }

  @override
  Future<Object?> request({
    required String topic,
    required String chainId,
    required String method,
    required Object params,
  }) {
    return _guard<Object?>(
      () => _client.request(
        topic: topic,
        chainId: chainId,
        request: SessionRequestParams(method: method, params: params),
      ),
    );
  }

  @override
  Future<void> disconnect({required String topic}) {
    return _guard<void>(
      () => _client.disconnect(
        topic: topic,
        // Code 6000 is WalletConnect's "User disconnected." reason.
        reason: const ReownSignError(code: 6000, message: 'User disconnected.'),
      ),
    );
  }

  // ---- Helpers ----

  WalletConnectSession _toSession(SessionData data) => WalletConnectSession(
        topic: data.topic,
        accounts: data.namespaces[_namespace]?.accounts ?? const <String>[],
      );

  /// Runs [action] and reports any Reown failure as a [FlareException].
  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on FlareException {
      rethrow;
    } on Object catch (error, stackTrace) {
      Error.throwWithStackTrace(
        FlareException('WalletConnect error: $error'),
        stackTrace,
      );
    }
  }
}
