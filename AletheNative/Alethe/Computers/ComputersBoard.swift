import AletheDesign
import AletheRemote
import SwiftUI

struct ComputersBoard: View {
    let controller: LinkedComputersController

    var body: some View {
        ComputerDeskBoard(
            own: .init(id: "this", name: controller.desk?.identity.name ?? "", platform: ComputerIdentity.systemName,
                       status: .init(label: "")),
            linked: controller.computers.map { computer in
                let status = controller.statuses[computer.id]
                return .init(id: computer.id, name: computer.name, platform: ComputersText.platform(computer.platform),
                             status: .init(label: ComputersText.status(status), tone: ComputersText.tone(status),
                                           detail: status?.problem ?? "",
                                           hint: ComputersText.hint(status)))
            },
            labels: .init(here: .computerText("computers.thisComputer"), empty: .computerText("computers.noneLinked"),
                          remove: String(localized: "computers.remove"))
        ) { id in
            guard let computer = controller.computers.first(where: { $0.id == id }) else { return }
            Task { await controller.remove(computer) }
        }
    }
}
