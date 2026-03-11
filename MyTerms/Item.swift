//
//  Item.swift
//  MyTerms
//
//  Created by Christian Boullard on 2026-03-11.
//

import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    
    init(timestamp: Date) {
        self.timestamp = timestamp
    }
}
