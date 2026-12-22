//
//  TimeIntervalHelpers.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-21.
//

import Foundation

extension TimeInterval {
    static let minute: TimeInterval = 60
    static let hour: TimeInterval = 60 * .minute // 3600
    static let day: TimeInterval = 24 * .hour
    static let week: TimeInterval = 7 * .day
    static let year: TimeInterval = 365 * .day
}
