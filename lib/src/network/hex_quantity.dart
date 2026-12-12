import 'package:flare_flutter_sdk/src/exceptions/flare_exception.dart';

// ---- HexQuantity ----

/// Conversions between [BigInt] and JSON-RPC hex quantities.
///
/// The Ethereum JSON-RPC spec encodes numbers as `0x`-prefixed hex strings
/// without leading zeros (`0x0` for zero).
abstract final class HexQuantity {
  /// Encodes [value] as a hex quantity such as `0x0` or `0xde0b6b3a7640000`.
  ///
  /// Throws an [ArgumentError] if [value] is negative.
  static String encode(BigInt value) {
    if (value.isNegative) {
      throw ArgumentError.value(value, 'value', 'must not be negative');
    }
    return '0x${value.toRadixString(16)}';
  }

  /// Parses a hex quantity such as `0x0` or `0xde0b6b3a7640000`.
  ///
  /// Throws a [FlareException] if [value] is not a valid hex quantity.
  static BigInt parse(String value) {
    final parsed = value.startsWith('0x')
        ? BigInt.tryParse(value.substring(2), radix: 16)
        : null;
    if (parsed == null || parsed.isNegative) {
      throw FlareException('Unexpected hex quantity: "$value"');
    }
    return parsed;
  }
}
