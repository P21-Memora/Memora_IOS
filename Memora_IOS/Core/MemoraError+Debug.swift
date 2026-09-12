//
//  MemoraError+Debug.swift
//  In DEBUG builds, user-facing error text also shows the backend code/reason, so setup
//  problems (wrong backend, placeholder function, validation) are visible immediately.
//

import Foundation

nonisolated extension MemoraError {
    /// userMessage, plus "[code: reason]" in DEBUG.
    var displayText: String {
        #if DEBUG
        let extra = [details.reason, details.field].compactMap { $0 }.joined(separator: ", ")
        return "\(userMessage) [\(code.rawValue)\(extra.isEmpty ? "" : ": \(extra)")]"
        #else
        return userMessage
        #endif
    }
}

/// Display text for any thrown error.
nonisolated func errorText(_ error: Error, fallback: String = "Something went wrong. Please try again.") -> String {
    if let e = error as? MemoraError { return e.displayText }
    #if DEBUG
    return "\(fallback) [\(error.localizedDescription)]"
    #else
    return fallback
    #endif
}
