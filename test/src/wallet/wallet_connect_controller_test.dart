import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flare_flutter_sdk/flare_flutter_sdk.dart';
import 'package:flare_flutter_sdk/src/network/json_rpc_client.dart';
import 'package:flare_flutter_sdk/walletconnect.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _address = '0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266';
const _otherAddress = '0x70997970C51812dc3A010C7d01b50e0d17dc79C8';
const _topic = 'session-topic-1';
const _session = WalletConnectSession(
  topic: _topic,
  accounts: ['eip155:114:$_address'],
);
final _hash = '0x${'ab' * 32}';

/// A transport that records every call and never touches the network.
class _FakeTransport implements WalletConnectTransport {
  _FakeTransport({
    this.stored,
    this.response,
    this.requestError,
    this.disconnectError,
  });

  static final Uri pairingUri = Uri.parse(
    'wc:abc123@2?relay-protocol=irn&symKey=0011',
  );

  /// Completes the pending pairing, as the wallet would on approval.
  final Completer<WalletConnectSession> approval =
      Completer<WalletConnectSession>();

  WalletConnectSession? stored;
  Object? response;
  Exception? requestError;
  Exception? disconnectError;

  final List<String> connectChainIds = [];
  final List<_Request> requests = [];
  final List<String> disconnectedTopics = [];

  @override
  Future<WalletConnectPairing> connect({required String chainId}) async {
    connectChainIds.add(chainId);
    return WalletConnectPairing(uri: pairingUri, session: approval.future);
  }

  @override
  WalletConnectSession? activeSession({required String chainId}) => stored;

  @override
  Future<Object?> request({
    required String topic,
    required String chainId,
    required String method,
    required Object params,
  }) async {
    requests.add(
      _Request(topic: topic, chainId: chainId, method: method, params: params),
    );
    final error = requestError;
    if (error != null) {
      throw error;
    }
    return response;
  }

  @override
  Future<void> disconnect({required String topic}) async {
    disconnectedTopics.add(topic);
    final error = disconnectError;
    if (error != null) {
      throw error;
    }
  }
}

class _Request {
  _Request({
    required this.topic,
    required this.chainId,
    required this.method,
    required this.params,
  });

  final String topic;
  final String chainId;
  final String method;
  final Object params;
}

WalletConnectController _controller(_FakeTransport transport) =>
    WalletConnectController(
      network: FlareNetwork.coston2,
      transport: transport,
    );

/// Runs the pairing flow and approves it with [_session].
Future<void> _connect(
  WalletConnectController controller,
  _FakeTransport transport,
) async {
  final pairing = await controller.connect();
  transport.approval.complete(_session);
  await pairing.session;
}

Eip1559Transaction _transaction({Uint8List? data}) => Eip1559Transaction(
      nonce: 5,
      maxPriorityFeePerGas: BigInt.from(2000000000),
      maxFeePerGas: BigInt.from(1000000000000),
      gasLimit: 21000,
      to: _otherAddress,
      value: BigInt.from(10).pow(18),
      data: data,
    );

/// The wallet request expected for [_transaction] on Coston2 (chain 114).
Map<String, String> _expectedParams({String data = '0x'}) => {
      'type': '0x2',
      'chainId': '0x72',
      'from': _address,
      'to': _otherAddress,
      'nonce': '0x5',
      'gas': '0x5208',
      'maxPriorityFeePerGas': '0x77359400',
      'maxFeePerGas': '0xe8d4a51000',
      'value': '0xde0b6b3a7640000',
      'data': data,
    };

void main() {
  group('connect', () {
    const chainIds = {
      FlareNetwork.flare: 'eip155:14',
      FlareNetwork.songbird: 'eip155:19',
      FlareNetwork.coston2: 'eip155:114',
      FlareNetwork.coston: 'eip155:16',
    };
    for (final entry in chainIds.entries) {
      test('asks the wallet for ${entry.value} on ${entry.key.name}', () async {
        final transport = _FakeTransport();
        final controller = WalletConnectController(
          network: entry.key,
          transport: transport,
        );

        await controller.connect();

        expect(transport.connectChainIds, [entry.value]);
      });
    }

    test('returns the pairing uri from the transport', () async {
      final controller = _controller(_FakeTransport());

      final pairing = await controller.connect();

      expect(pairing.uri, _FakeTransport.pairingUri);
    });

    test('is connected only after the wallet approves', () async {
      final transport = _FakeTransport();
      final controller = _controller(transport);

      final pairing = await controller.connect();
      expect(controller.isConnected, isFalse);

      transport.approval.complete(_session);
      await pairing.session;

      expect(controller.isConnected, isTrue);
      expect(await controller.getAddress(), _address);
    });

    test('fails when the wallet approves a different chain', () async {
      final transport = _FakeTransport();
      final controller = _controller(transport);
      final pairing = await controller.connect();

      final expectation = expectLater(
        pairing.session,
        throwsA(isA<FlareException>()),
      );
      transport.approval.complete(
        const WalletConnectSession(
          topic: _topic,
          accounts: ['eip155:1:$_address'],
        ),
      );
      await expectation;

      expect(controller.isConnected, isFalse);
    });

    test('fails when the approved address is malformed', () async {
      final transport = _FakeTransport();
      final controller = _controller(transport);
      final pairing = await controller.connect();

      final expectation = expectLater(
        pairing.session,
        throwsA(isA<FlareException>()),
      );
      transport.approval.complete(
        const WalletConnectSession(
          topic: _topic,
          accounts: ['eip155:114:0x1234'],
        ),
      );
      await expectation;

      expect(controller.isConnected, isFalse);
    });

    test('uses the account that matches the chain', () async {
      final transport = _FakeTransport();
      final controller = _controller(transport);
      final pairing = await controller.connect();

      transport.approval.complete(
        const WalletConnectSession(
          topic: _topic,
          accounts: ['eip155:1:$_otherAddress', 'eip155:114:$_address'],
        ),
      );
      await pairing.session;

      expect(await controller.getAddress(), _address);
    });
  });

  group('restoreSession', () {
    test('returns false when no session is stored', () async {
      final controller = _controller(_FakeTransport());

      expect(await controller.restoreSession(), isFalse);
      expect(controller.isConnected, isFalse);
    });

    test('restores a stored session without contacting the wallet', () async {
      final transport = _FakeTransport(stored: _session);
      final controller = _controller(transport);

      expect(await controller.restoreSession(), isTrue);
      expect(controller.isConnected, isTrue);
      expect(await controller.getAddress(), _address);
      expect(transport.requests, isEmpty);
    });

    test('returns false when the session has no account on the chain',
        () async {
      final transport = _FakeTransport(
        stored: const WalletConnectSession(
          topic: _topic,
          accounts: ['eip155:1:$_address'],
        ),
      );
      final controller = _controller(transport);

      expect(await controller.restoreSession(), isFalse);
      expect(controller.isConnected, isFalse);
    });

    test('drops a connection the transport no longer has', () async {
      final transport = _FakeTransport();
      final controller = _controller(transport);
      await _connect(controller, transport);

      transport.stored = null;

      expect(await controller.restoreSession(), isFalse);
      expect(controller.isConnected, isFalse);
    });
  });

  group('disconnect', () {
    test('ends the session', () async {
      final transport = _FakeTransport();
      final controller = _controller(transport);
      await _connect(controller, transport);

      await controller.disconnect();

      expect(transport.disconnectedTopics, [_topic]);
      expect(controller.isConnected, isFalse);
    });

    test('does nothing when there is no session', () async {
      final transport = _FakeTransport();
      final controller = _controller(transport);

      await controller.disconnect();

      expect(transport.disconnectedTopics, isEmpty);
    });

    test('clears the connection even if the transport fails', () async {
      final transport = _FakeTransport(
        disconnectError: Exception('relay unreachable'),
      );
      final controller = _controller(transport);
      await _connect(controller, transport);

      await expectLater(controller.disconnect(), throwsA(isA<Exception>()));

      expect(controller.isConnected, isFalse);
    });
  });

  group('without a session', () {
    test('every request fails with a FlareException', () async {
      final controller = _controller(_FakeTransport());

      expect(controller.isConnected, isFalse);
      await expectLater(
        controller.getAddress(),
        throwsA(isA<FlareException>()),
      );
      await expectLater(
        controller.getBalance(),
        throwsA(isA<FlareException>()),
      );
      await expectLater(
        controller.signTransaction(_transaction()),
        throwsA(isA<FlareException>()),
      );
      await expectLater(
        controller.sendTransaction(_transaction()),
        throwsA(isA<FlareException>()),
      );
    });
  });

  group('getBalance', () {
    JsonRpcClient clientReturning(
      String result, {
      void Function(Map<String, dynamic> body)? onRequest,
    }) {
      return JsonRpcClient(
        NetworkConfig.forNetwork(FlareNetwork.coston2),
        httpClient: MockClient((request) async {
          onRequest?.call(jsonDecode(request.body) as Map<String, dynamic>);
          return http.Response(
            jsonEncode({'jsonrpc': '2.0', 'id': 1, 'result': result}),
            200,
          );
        }),
      );
    }

    test('reads the approved account balance from the node', () async {
      late Map<String, dynamic> sent;
      final transport = _FakeTransport();
      final controller = WalletConnectController(
        network: FlareNetwork.coston2,
        transport: transport,
        rpcClient: clientReturning(
          '0xde0b6b3a7640000',
          onRequest: (body) => sent = body,
        ),
      );
      await _connect(controller, transport);

      expect(await controller.getBalance(), BigInt.from(10).pow(18));
      expect(sent['method'], 'eth_getBalance');
      expect(sent['params'], [_address, 'latest']);
    });

    test('rejects an invalid value from the node', () async {
      final transport = _FakeTransport();
      final controller = WalletConnectController(
        network: FlareNetwork.coston2,
        transport: transport,
        rpcClient: clientReturning('not-hex'),
      );
      await _connect(controller, transport);

      await expectLater(
        controller.getBalance(),
        throwsA(isA<FlareException>()),
      );
    });
  });

  group('constructor', () {
    test('rejects an rpc client for another network', () {
      final client = JsonRpcClient(
        NetworkConfig.forNetwork(FlareNetwork.coston),
      );

      expect(
        () => WalletConnectController(
          network: FlareNetwork.coston2,
          transport: _FakeTransport(),
          rpcClient: client,
        ),
        throwsArgumentError,
      );
    });
  });

  group('signTransaction', () {
    test('asks the wallet to sign with eth_signTransaction', () async {
      final transport = _FakeTransport(response: '0x02abcdef');
      final controller = _controller(transport);
      await _connect(controller, transport);

      final raw = await controller.signTransaction(_transaction());

      expect(raw, '0x02abcdef');
      final request = transport.requests.single;
      expect(request.topic, _topic);
      expect(request.chainId, 'eip155:114');
      expect(request.method, 'eth_signTransaction');
      expect(request.params, [_expectedParams()]);
    });

    test('sends the call data as hex', () async {
      final transport = _FakeTransport(response: '0x02abcdef');
      final controller = _controller(transport);
      await _connect(controller, transport);

      await controller.signTransaction(
        _transaction(data: Uint8List.fromList([0xde, 0xad])),
      );

      expect(transport.requests.single.params, [
        _expectedParams(data: '0xdead'),
      ]);
    });

    test('accepts a signed transaction wrapped in a raw field', () async {
      final transport = _FakeTransport(response: {'raw': '0x02abcdef'});
      final controller = _controller(transport);
      await _connect(controller, transport);

      expect(await controller.signTransaction(_transaction()), '0x02abcdef');
    });

    test('rejects an unexpected wallet response', () async {
      final transport = _FakeTransport(response: 42);
      final controller = _controller(transport);
      await _connect(controller, transport);

      await expectLater(
        controller.signTransaction(_transaction()),
        throwsA(isA<FlareException>()),
      );
    });

    test('rejects a transaction that is not an Eip1559Transaction', () async {
      final transport = _FakeTransport();
      final controller = _controller(transport);
      await _connect(controller, transport);

      await expectLater(
        controller.signTransaction('not a transaction'),
        throwsArgumentError,
      );
      expect(transport.requests, isEmpty);
    });

    test('lets a wallet error reach the caller', () async {
      final transport = _FakeTransport(
        requestError: Exception('user rejected the request'),
      );
      final controller = _controller(transport);
      await _connect(controller, transport);

      await expectLater(
        controller.signTransaction(_transaction()),
        throwsA(isA<Exception>()),
      );
    });
  });

  group('sendTransaction', () {
    test('asks the wallet to send and returns the hash', () async {
      final transport = _FakeTransport(response: _hash);
      final controller = _controller(transport);
      await _connect(controller, transport);

      final hash = await controller.sendTransaction(_transaction());

      expect(hash, _hash);
      final request = transport.requests.single;
      expect(request.method, 'eth_sendTransaction');
      expect(request.params, [_expectedParams()]);
    });

    test('rejects a response that is not a transaction hash', () async {
      final transport = _FakeTransport(response: '0x1234');
      final controller = _controller(transport);
      await _connect(controller, transport);

      await expectLater(
        controller.sendTransaction(_transaction()),
        throwsA(isA<FlareException>()),
      );
    });
  });
}
