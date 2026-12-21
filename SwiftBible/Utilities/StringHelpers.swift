//
//  StringHelpers.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-20.
//

import Foundation

extension String {
    func capitalizingFirstLetter() -> String {
        guard let first = self.first else { return "" }
        return first.uppercased() + self.dropFirst()
    }

    mutating func capitalizeFirstLetter() {
        self = self.capitalizingFirstLetter()
    }
}
