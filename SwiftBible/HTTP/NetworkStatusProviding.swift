//
//  NetworkStatusProviding.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-11-19.
//

import Foundation

/// Consumed by NetworkMonitor
protocol NetworkStatusProviding: AnyObject {
    /// Are we online?
    var isOnline: Bool { get async }
    /// Is Low Data Mode enabled?
    var isInLowDataMode: Bool { get }
}
