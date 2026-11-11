//
//  Canonical.swift
//  Mirror of canonicalize() in Memora_backend/functions/src/contracts/revisions.ts
//  Emotions and Life Areas are always de-duplicated and kept in enum declaration order.
//

import Foundation

nonisolated extension Sequence where Element: CaseIterable & Equatable {
    /// De-duplicated, in `allCases` order. Use before sending emotions/lifeAreas to the backend.
    var canonical: [Element] {
        Element.allCases.filter { self.contains($0) }
    }
}
