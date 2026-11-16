//
//  Item.swift
//  Tvali
//
//  Created by Lasha Gogsadze on 11/15/26.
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
