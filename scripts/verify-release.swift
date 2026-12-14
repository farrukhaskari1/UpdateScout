import CryptoKit
import Foundation

let args = CommandLine.arguments
guard args.count == 4, let key = Data(base64Encoded: args[2]),
      let signature = Data(base64Encoded: args[3]),
      try Curve25519.Signing.PublicKey(rawRepresentation: key)
          .isValidSignature(signature, for: Data(contentsOf: URL(fileURLWithPath: args[1]))) else {
    fatalError("Release signature does not match the embedded Sparkle public key")
}
