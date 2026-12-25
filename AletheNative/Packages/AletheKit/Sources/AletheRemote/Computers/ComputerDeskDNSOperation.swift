import Dispatch
import dnssd
import Foundation
import Synchronization

final class ComputerDeskDNSOperation: @unchecked Sendable {
    let reference: DNSServiceRef
    let context: AnyObject?
    private let access = NSLock()
    private let source: any DispatchSourceRead
    private let failure = Mutex<DNSServiceErrorType>(DNSServiceErrorType(kDNSServiceErr_NoError))

    init(_ reference: DNSServiceRef, context: AnyObject? = nil) throws {
        let descriptor = DNSServiceRefSockFD(reference)
        guard descriptor >= 0 else {
            DNSServiceRefDeallocate(reference)
            throw ComputerLinkError(.unreachable, "the network could not be searched")
        }
        self.reference = reference
        self.context = context
        source = DispatchSource.makeReadSource(fileDescriptor: descriptor, queue: .global())
        source.setEventHandler { [weak self] in self?.process() }
        source.resume()
    }

    deinit {
        source.cancel()
        DNSServiceRefDeallocate(reference)
    }

    func withReference<Value>(_ body: (DNSServiceRef) throws -> Value) rethrows -> Value {
        try access.withLock { try body(reference) }
    }

    func check() throws {
        guard failure.withLock({ $0 }) == kDNSServiceErr_NoError else {
            throw ComputerLinkError(.unreachable, "the network could not be searched")
        }
    }

    private func process() {
        let error = withReference { DNSServiceProcessResult($0) }
        guard error == kDNSServiceErr_NoError else {
            failure.withLock { $0 = error }
            source.cancel()
            return
        }
    }
}
