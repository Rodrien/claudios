// Checks an update's signature the way an installed Claudios will: against the
// public key in the app's Info.plist (SUPublicEDKey).
//
// usage: swift scripts/verify-update.swift <archive> <public-key> <signature>
import CryptoKit
import Foundation

let args = CommandLine.arguments
guard args.count == 4,
      let archive = FileManager.default.contents(atPath: args[1]),
      let keyData = Data(base64Encoded: args[2]), keyData.count == 32,
      let signature = Data(base64Encoded: args[3]), !signature.isEmpty,
      let key = try? Curve25519.Signing.PublicKey(rawRepresentation: keyData)
else {
    FileHandle.standardError.write(Data("Missing archive, SUPublicEDKey or signature.\n".utf8))
    exit(1)
}
guard key.isValidSignature(signature, for: archive) else {
    FileHandle.standardError.write(Data("The signature doesn't match SUPublicEDKey in Info.plist.\n".utf8))
    exit(1)
}
print("Signature OK")
