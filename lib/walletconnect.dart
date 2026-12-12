/// Opt-in WalletConnect support for the Flare Network SDK.
///
/// This entry point depends on Flutter (through Reown), so it is kept out of
/// the main `flare_flutter_sdk.dart` library, which stays pure Dart and can
/// run with `dart run`.
library;

export 'src/wallet/reown_wallet_connect_transport.dart';
export 'src/wallet/wallet_connect_controller.dart';
export 'src/wallet/wallet_connect_transport.dart';
