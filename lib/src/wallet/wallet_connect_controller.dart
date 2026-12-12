import 'dart:typed_data';

import 'package:flare_flutter_sdk/src/exceptions/flare_exception.dart';
import 'package:flare_flutter_sdk/src/network/flare_network.dart';
import 'package:flare_flutter_sdk/src/network/hex_quantity.dart';
import 'package:flare_flutter_sdk/src/network/json_rpc_client.dart';
import 'package:flare_flutter_sdk/src/network/network_config.dart';
import 'package:flare_flutter_sdk/src/transactions/eip1559_transaction.dart';
import 'package:flare_flutter_sdk/src/wallet/flare_wallet.dart';
import 'package:flare_flutter_sdk/src/wallet/wallet_connect_transport.dart';

// ---- WalletConnectController ----

/// A [FlareWallet] backed by the user's external wallet app, reached through
/// WalletConnect (Reown).
///
/// No private key ever reaches this SDK: the wallet app holds the key and
/// asks the user to approve every signature.
///
/// A controller is bound to one [FlareNetwork]. Its sessions ask the wallet
/// for an account on that network's chain ID (`eip155:<chainId>`, for
/// example `eip155:114` on Coston2).
///
/// Example:
///
/// ```dart
/// final controller = WalletConnectController(
///   network: FlareNetwork.coston2,
///   transport: transport,
/// );
/// final pairing = await controller.connect();
/// print(pairing.uri); // show as a QR code or open as a deep link
/// await pairing.session; // completes when the user approves
/// print(await controller.getAddress());
/// ```
///
/// Official documentation:
/// https://docs.reown.com/advanced/api/sign/dapp-usage
class WalletConnectController implements FlareWallet {
  /// Creates a [WalletConnectController] bound to [network].
  ///
  /// The [transport] carries every WalletConnect message. An [rpcClient]
  /// can be supplied for testing; production code should leave it unset.
  /// It must target the same [network].
  ///
  /// Throws an [ArgumentError] if the [rpcClient] targets a different
  /// network.
  WalletConnectController({
    required FlareNetwork network,
    required WalletConnectTransport transport,
    JsonRpcClient? rpcClient,
  })  : _transport = transport,
        _rpc = rpcClient ?? JsonRpcClient(NetworkConfig.forNetwork(network)) {
    // An injected client for another network would silently read the wrong
    // balances, so it is rejected up front.
    if (rpcClient != null && rpcClient.config.network != network) {
      throw ArgumentError.value(
        rpcClient,
        'rpcClient',
        'targets ${rpcClient.config.network.name}, expected ${network.name}',
      );
    }
  }

  final WalletConnectTransport _transport;

  /// JSON-RPC client bound to this controller's network.
  final JsonRpcClient _rpc;

  /// Topic and account of the current session, or `null` when not connected.
  ({String topic, String address})? _connection;

  static final RegExp _addressPattern = RegExp(r'^0x[0-9a-fA-F]{40}$');

  /// The network configuration this controller works with.
  NetworkConfig get config => _rpc.config;

  /// Whether a wallet session is currently active.
  ///
  /// If the wallet ends the session from its side, this stays `true` until
  /// the next request fails; call [restoreSession] to resynchronize.
  bool get isConnected => _connection != null;

  /// The CAIP-2 identifier of this controller's chain, for example
  /// `eip155:114`.
  String get _chainId => 'eip155:${config.chainId}';

  /// Starts a connection with the user's wallet app.
  ///
  /// Show [WalletConnectPairing.uri] to the user as a QR code or open it as
  /// a deep link, then await [WalletConnectPairing.session]. When the user
  /// approves, the controller is connected and [getAddress] returns the
  /// approved account.
  ///
  /// The session future completes with a [FlareException] if the wallet
  /// approves without an account on this network.
  ///
  /// Example:
  /// ```dart
  /// final pairing = await controller.connect();
  /// await pairing.session;
  /// ```
  Future<WalletConnectPairing> connect() async {
    final pairing = await _transport.connect(chainId: _chainId);
    return WalletConnectPairing(
      uri: pairing.uri,
      session: pairing.session.then(_adopt),
    );
  }

  /// Reconnects to a session stored by the transport, for example after the
  /// app restarts.
  ///
  /// Returns `true` when a session with an account on this network was
  /// found, and `false` otherwise.
  Future<bool> restoreSession() async {
    final session = _transport.activeSession(chainId: _chainId);
    if (session == null) {
      _connection = null;
      return false;
    }
    try {
      _adopt(session);
      return true;
    } on FlareException {
      _connection = null;
      return false;
    }
  }

  /// Ends the current session. Does nothing when not connected.
  Future<void> disconnect() async {
    final connection = _connection;
    if (connection == null) {
      return;
    }
    // Cleared first, so the controller is consistent even if the relay fails.
    _connection = null;
    await _transport.disconnect(topic: connection.topic);
  }

  /// Returns the account the wallet approved, as the wallet reported it.
  ///
  /// Throws a [FlareException] if there is no active session.
  @override
  Future<String> getAddress() async => _requireConnection().address;

  /// Returns the native balance of the approved account, in wei (18
  /// decimals), read from the network's public RPC endpoint.
  ///
  /// Throws a [FlareException] if there is no active session, the RPC call
  /// fails, or the node returns an invalid value.
  @override
  Future<BigInt> getBalance() async {
    final address = _requireConnection().address;
    final result = await _rpc.call('eth_getBalance', [address, 'latest']);
    return HexQuantity.parse(result);
  }

  /// Asks the wallet to sign [unsignedTx] (`eth_signTransaction`) and
  /// returns the signed transaction as a `0x`-prefixed hex string. Nothing
  /// is sent to the network.
  ///
  /// Only [Eip1559Transaction] is supported. The user must approve the
  /// signature in the wallet, and not every wallet supports this method.
  ///
  /// Throws an [ArgumentError] if [unsignedTx] is not an
  /// [Eip1559Transaction], and a [FlareException] if there is no active
  /// session or the wallet answers with an unexpected value.
  @override
  Future<String> signTransaction(Object unsignedTx) async {
    final transaction = _requireEip1559(unsignedTx);
    final result = await _request('eth_signTransaction', transaction);
    // Some implementations wrap the signed transaction in a "raw" field.
    final raw = result is Map ? result['raw'] : result;
    if (raw is String && raw.startsWith('0x')) {
      return raw;
    }
    throw FlareException('Unexpected eth_signTransaction response: $result');
  }

  /// Asks the wallet to sign and send [transaction]
  /// (`eth_sendTransaction`) and returns the transaction hash.
  ///
  /// The wallet broadcasts the transaction, so the user must approve it in
  /// the wallet.
  ///
  /// Throws a [FlareException] if there is no active session or the wallet
  /// answers with an unexpected value.
  Future<String> sendTransaction(Eip1559Transaction transaction) async {
    final result = await _request('eth_sendTransaction', transaction);
    if (result is String && _hashPattern.hasMatch(result)) {
      return result;
    }
    throw FlareException('Unexpected eth_sendTransaction response: $result');
  }

  // ---- Helpers ----

  static final RegExp _hashPattern = RegExp(r'^0x[0-9a-fA-F]{64}$');

  /// Validates [session] and stores it as the current connection.
  WalletConnectSession _adopt(WalletConnectSession session) {
    final prefix = '$_chainId:';
    for (final account in session.accounts) {
      if (!account.startsWith(prefix)) {
        continue;
      }
      final address = account.substring(prefix.length);
      if (_addressPattern.hasMatch(address)) {
        _connection = (topic: session.topic, address: address);
        return session;
      }
    }
    throw FlareException('The wallet did not approve an account on $_chainId.');
  }

  ({String topic, String address}) _requireConnection() {
    final connection = _connection;
    if (connection == null) {
      throw FlareException(
        'No active WalletConnect session. '
        'Call connect() or restoreSession() first.',
      );
    }
    return connection;
  }

  static Eip1559Transaction _requireEip1559(Object unsignedTx) {
    if (unsignedTx is! Eip1559Transaction) {
      throw ArgumentError.value(
        unsignedTx.runtimeType,
        'unsignedTx',
        'must be an Eip1559Transaction',
      );
    }
    return unsignedTx;
  }

  Future<Object?> _request(String method, Eip1559Transaction transaction) {
    final connection = _requireConnection();
    return _transport.request(
      topic: connection.topic,
      chainId: _chainId,
      method: method,
      params: [_transactionParams(transaction, from: connection.address)],
    );
  }

  /// Builds the JSON-RPC transaction object, with every number as a hex
  /// quantity.
  Map<String, String> _transactionParams(
    Eip1559Transaction transaction, {
    required String from,
  }) {
    return {
      'type': '0x2',
      'chainId': HexQuantity.encode(BigInt.from(config.chainId)),
      'from': from,
      'to': transaction.to,
      'nonce': HexQuantity.encode(BigInt.from(transaction.nonce)),
      'gas': HexQuantity.encode(BigInt.from(transaction.gasLimit)),
      'maxPriorityFeePerGas': HexQuantity.encode(
        transaction.maxPriorityFeePerGas,
      ),
      'maxFeePerGas': HexQuantity.encode(transaction.maxFeePerGas),
      'value': HexQuantity.encode(transaction.value),
      'data': _dataHex(transaction.data),
    };
  }

  static String _dataHex(Uint8List? data) {
    if (data == null || data.isEmpty) {
      return '0x';
    }
    final hex = data.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '0x$hex';
  }
}
