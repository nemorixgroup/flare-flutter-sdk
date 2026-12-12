
[![pub package](https://img.shields.io/pub/v/flare_flutter_sdk.svg)](https://pub.dev/packages/flare_flutter_sdk)
[![license: Apache 2.0](https://img.shields.io/badge/license-Apache%202.0-blue.svg)](LICENSE)
[![style: very good analysis](https://img.shields.io/badge/style-very_good_analysis-B22C89.svg)](https://pub.dev/packages/very_good_analysis)

**English** | [Español](README.es.md)   

# flare_flutter_sdk
 
**The first native Flutter/Dart SDK for the Flare Network.**

> **Status: Early Development** - API is not stable.  
> M1 (Foundation & Wallet) in progress. See
> [CHANGELOG.md](CHANGELOG.md) for details.
 
---
 
## Why flare_flutter_sdk
 
Flare's official developer tooling covers TypeScript (the official
[flare-tx-sdk](https://dev.flare.network/network/flare-tx-sdk)), plus
language guides for Python, Go, and Rust. Dart, the language behind Flutter,
has no coverage today. `flare_flutter_sdk` closes that gap with a pure Dart
implementation, no platform channels, for iOS, Android, macOS, Windows,
Linux, and Web.
 
## Planned Features (v1.0.0)
 
- **Network foundation**: multi-network support (Flare, Songbird, Coston2,
  Coston) via the `FlareContractRegistry` directory pattern  
- **Wallet abstraction**: WalletConnect/EIP-1193 and local key wallets, with
  C-Chain and P-Chain address derivation  
- **Core transactions**: native and ERC-20 transfers, contract calls  
- **FTSO**: live price feed consumption via FTSOv2 (`getFeedById`,
  `getFeedsById`), with a feed ID helper so you never hand-encode a feed ID  
- **FAssets**: end-to-end FXRP mint and redeem flow, backed by the FDC
  attestation types the flow requires (AddressValidity, Payment,
  EVMTransaction)  

## Documentation & Knowledge Base
 
This SDK is built on top of the [Flare Knowledge Base](https://github.com/nemorixgroup/Flare-Knowledge-Base), an in-depth guide to the Flare Network covering consensus,
architecture, flare data connector, development ecosystem, use cases, etc. Recommended
reading before diving into the SDK internals.

Every implementation decision behind this SDK - library choices,
encoding standards, verification against official specs - is
documented in [docs-sdk/](https://github.com/nemorixgroup/Flare-Knowledge-Base/blob/main/docs-sdk/README.md).

## Installation

```yaml
# pubspec.yaml
dependencies:
  flare_flutter_sdk: ^0.0.7-dev
```

```bash
flutter pub get
```

## Quick Start  
 
```dart
import 'package:flare_flutter_sdk/flare_flutter_sdk.dart';

Future<void> main() async {
  // Resolve network configuration (works today)
  final config = NetworkConfig.forNetwork(FlareNetwork.coston2);
  print('Connected to chain ID ${config.chainId} via ${config.rpcUrl}');

  // Resolve an official contract address via the Contract Registry
  // (works today, makes a real RPC call)
  final registry = ContractRegistryClient(config);
  final wNatAddress = await registry.getContractAddress('WNat');
  print('WNat address on Coston2: $wNatAddress');

  // Derive a local wallet, its C-Chain and P-Chain addresses, and read its
  // balance (works today).
  // WARNING: this is a public test mnemonic; never use a real one in code.
  final wallet = await LocalWallet.fromMnemonic(
    'test test test test test test test test test test test junk',
    network: FlareNetwork.coston2,
  );
  print('C-Chain address: ${await wallet.getAddress()}');
  print('P-Chain address: ${await wallet.getPChainAddress()}');
  print('Balance: ${await wallet.getBalance()} wei');
}
```
```dart
  // Derive a local wallet, its C-Chain and P-Chain addresses, read its
  // balance and sign a transfer (works today).
  // WARNING: this is a public test mnemonic; never use a real one in code.
  final wallet = await LocalWallet.fromMnemonic(
    'test test test test test test test test test test test junk',
    network: FlareNetwork.coston2,
  );
  print('C-Chain address: ${await wallet.getAddress()}');
  print('P-Chain address: ${await wallet.getPChainAddress()}');
  print('Balance: ${await wallet.getBalance()} wei');

  // Signing happens on the device; nothing is sent to the network.
  final rawTx = await wallet.signTransaction(
    Eip1559Transaction(
      nonce: 5,
      maxPriorityFeePerGas: BigInt.from(2000000000),
      maxFeePerGas: BigInt.from(1000000000000),
      gasLimit: 21000,
      to: '0x70997970C51812dc3A010C7d01b50e0d17dc79C8',
      value: BigInt.from(10).pow(18), // 1 FLR
    ),
  );
  print('Signed transaction: $rawTx');
  ```

### WalletConnect (optional)

Let the user approve with their own wallet app instead of holding a key in
your app. This needs a Flutter app and a free project ID from
https://dashboard.reown.com. It lives in its own entry point:

```dart
import 'package:flare_flutter_sdk/flare_flutter_sdk.dart';
import 'package:flare_flutter_sdk/walletconnect.dart';

final transport = await ReownWalletConnectTransport.create(
  projectId: 'YOUR_REOWN_PROJECT_ID',
  metadata: const WalletConnectMetadata(
    name: 'My app',
    description: 'Uses Flare Network',
  ),
);
final controller = WalletConnectController(
  network: FlareNetwork.coston2,
  transport: transport,
);

final pairing = await controller.connect();
print(pairing.uri); // show as a QR code or open as a deep link
await pairing.session; // completes when the user approves
print(await controller.getAddress());
```

> The example above runs today against Coston2. Sending transactions,
> WalletConnect, FTSO, and FAssets are still in progress.
 
## Roadmap
 
| Milestone | Scope | Status |
|---|---|---|
| M1 | Network foundation, Contract Registry, wallet abstraction | 🔄 In Progress |
| M2 | Core transactions (native + ERC-20, contract calls) | ⏳ Planned |
| M3 | FTSO price feed client | ⏳ Planned |
| M4 | FAssets (FXRP) mint/redeem + minimum FDC support | ⏳ Planned |
| M5 | Tests, docs, examples, v1.0.0 release on pub.dev | ⏳ Planned |
 
 
## Contributing
 
Contributions are welcome once the core architecture from M4 lands. See
[CONTRIBUTING.md](CONTRIBUTING.md) for development setup, branch strategy,
and code standards.
 
## License
 
Licensed under the [Apache License 2.0](LICENSE).

## For LATAM developers

This SDK is being developed with native support for the region in mind:

- Bilingual documentation (English / Spanish) from the very first module.
- Part of Nemorix Group's SDK ecosystem for financial infrastructure
  in LATAM (Hedera, Avalanche, XRPL, Flare).
- Developed by [Nemorix Group](https://nemorixpay.com), Ohio, USA.

Follow us for updates: **sdks@nemorixpay.com**

## Links
 
- Package: [pub.dev/packages/flare_flutter_sdk](https://pub.dev/packages/flare_flutter_sdk)
- Flare Developer Hub: [dev.flare.network](https://dev.flare.network)
- Nemorix Group: [nemorixpay.com](https://nemorixpay.com)
- Contact: sdks@nemorixpay.com

## Support This Project

If this SDK is useful to you or your team, consider supporting its
development. Every contribution helps cover infrastructure,
documentation, and the time invested in building and maintaining this
open source tool for the Flare Network and Flutter community. Thank you!

[![Buy Me a Coffee](https://img.shields.io/badge/Buy%20Me%20A%20Coffee-Support-FFDD00?logo=buy-me-a-coffee&logoColor=black)](https://buymeacoffee.com/nemorixgroupllc)
[![Sponsor](https://img.shields.io/badge/Sponsor-GitHub-EA4AAA?logo=github-sponsors&logoColor=white)](https://github.com/sponsors/nemorixgroup)
[![Ko-fi](https://img.shields.io/badge/Ko--fi-Support-FF5F5B?logo=ko-fi&logoColor=white)](https://ko-fi.com/nemorixgroupllc)

---

Built by [Nemorix Group](https://nemorixpay.com) · Apache 2.0
