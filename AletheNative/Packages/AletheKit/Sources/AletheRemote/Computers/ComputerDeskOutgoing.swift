import Foundation

struct ComputerDeskOutgoing {
    let id: String
    let peer: NearbyComputer
    let agreement: ComputerLinkHandshake.Agreement
    let started: Date
}
