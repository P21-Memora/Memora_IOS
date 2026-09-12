//
//  CallableClient.swift
//  The only place the app calls Cloud Functions. Requests/responses are the contract types
//  in Contracts/Callables.swift; every failure surfaces as a MemoraError.
//

import Foundation
import FirebaseFunctions

protocol CallableClient {
    func call<Request: Encodable & Sendable, Response: Decodable & Sendable>(
        _ name: CallableName, _ request: Request, as response: Response.Type
    ) async throws -> Response
}

final class FirebaseCallableClient: CallableClient {
    private let functions: Functions

    init(functions: Functions) {
        self.functions = functions
    }

    func call<Request: Encodable & Sendable, Response: Decodable & Sendable>(
        _ name: CallableName, _ request: Request, as response: Response.Type
    ) async throws -> Response {
        let callable: Callable<Request, Response> = functions.httpsCallable(
            name.rawValue, requestAs: Request.self, responseAs: Response.self
        )
        do {
            return try await callable.call(request)
        } catch {
            #if DEBUG
            print("Callable \(name.rawValue) failed:", error)
            #endif
            throw MemoraError(callableError: error)
        }
    }
}

extension MemoraError {
    /// Maps a Functions SDK error to a MemoraError using `details` sent by the backend
    /// ({ code, retryable, field?, reason? } — see docs/contracts/03-callables.md).
    init(callableError error: Error) {
        if let known = error as? MemoraError {
            self = known
            return
        }
        let nsError = error as NSError
        guard nsError.domain == FunctionsErrorDomain else {
            // Decoding problems are not retryable; anything else (network) is.
            let isDecoding = error is DecodingError
            self.init(details: MemoraErrorDetails(
                code: .internal, retryable: !isDecoding, field: nil,
                reason: isDecoding ? "clientDecode" : "client:\(nsError.domain)#\(nsError.code)"))
            return
        }
        if let details = nsError.userInfo[FunctionsErrorDetailsKey] as? [String: Any],
           let raw = details["code"] as? String,
           let code = MemoraErrorCode(rawValue: raw) {
            self.init(details: MemoraErrorDetails(
                code: code,
                retryable: details["retryable"] as? Bool ?? false,
                field: details["field"] as? String,
                reason: details["reason"] as? String
            ))
            return
        }
        // No details: the function never ran (offline, timeout, signed out).
        switch FunctionsErrorCode(rawValue: nsError.code) {
        case .unauthenticated:
            self.init(details: MemoraErrorDetails(code: .unauthenticated, retryable: false, field: nil, reason: nil))
        case .unavailable, .deadlineExceeded:
            self.init(details: MemoraErrorDetails(code: .aiUnavailable, retryable: true, field: nil, reason: "network"))
        default:
            // The function never produced a Memora error: not deployed/loaded, crashed before
            // responding, or an unreadable response. The raw code helps tell which.
            self.init(details: MemoraErrorDetails(
                code: .internal, retryable: true, field: nil,
                reason: "functions#\(nsError.code): \(nsError.localizedDescription)"))
        }
    }
}
