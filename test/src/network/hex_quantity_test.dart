import 'package:flare_flutter_sdk/flare_flutter_sdk.dart';
import 'package:flare_flutter_sdk/src/network/hex_quantity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('HexQuantity.encode', () {
    test('encodes zero as 0x0', () {
      expect(HexQuantity.encode(BigInt.zero), '0x0');
    });

    test('encodes without leading zeros', () {
      expect(HexQuantity.encode(BigInt.from(255)), '0xff');
    });

    test('encodes 1 FLR in wei', () {
      expect(
        HexQuantity.encode(BigInt.from(10).pow(18)),
        '0xde0b6b3a7640000',
      );
    });

    test('rejects a negative value', () {
      expect(
        () => HexQuantity.encode(BigInt.from(-1)),
        throwsArgumentError,
      );
    });
  });

  group('HexQuantity.parse', () {
    test('parses zero', () {
      expect(HexQuantity.parse('0x0'), BigInt.zero);
    });

    test('parses 1 FLR in wei', () {
      expect(
        HexQuantity.parse('0xde0b6b3a7640000'),
        BigInt.from(10).pow(18),
      );
    });

    test('parses uppercase digits', () {
      expect(HexQuantity.parse('0xFF'), BigInt.from(255));
    });

    test('rejects a value without the 0x prefix', () {
      expect(() => HexQuantity.parse('ff'), throwsA(isA<FlareException>()));
    });

    test('rejects a prefix with no digits', () {
      expect(() => HexQuantity.parse('0x'), throwsA(isA<FlareException>()));
    });

    test('rejects non-hex characters', () {
      expect(() => HexQuantity.parse('0xzz'), throwsA(isA<FlareException>()));
    });

    test('rejects a negative value', () {
      expect(() => HexQuantity.parse('0x-1'), throwsA(isA<FlareException>()));
    });
  });
}
