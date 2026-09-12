//
//  Identified.swift
//  A Firestore document = its ID + its decoded contract model.
//  (Contract structs in Contracts/ stay pure mirrors of the TypeScript types, so the ID lives here.)
//

import Foundation

nonisolated struct Identified<Value>: Identifiable {
    let id: String
    let value: Value
}

nonisolated extension Identified: Equatable where Value: Equatable {}
nonisolated extension Identified: Hashable where Value: Hashable {}
nonisolated extension Identified: Sendable where Value: Sendable {}
