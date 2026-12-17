//
//  AlwaysOnlineNetworkStatus.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-11-20.
//

import Foundation

final class AlwaysOnlineNetworkStatus: NetworkStatusProviding {
    var isOnline: Bool { true }
    var isInLowDataMode: Bool { false }
}
