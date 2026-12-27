import StoreKit
import UIKit

@_cdecl("sky_store_start")
public func startSkyStore() {
    Task { @MainActor in SkyStore.shared.start() }
}

/// The app and Godot share a main-thread process mailbox, never a purchase file.
/// Only a verified StoreKit transaction can set the in-memory entitlement.
@MainActor
private final class SkyStore: NSObject {
    static let shared = SkyStore()
    private let productID = "com.nebesnyihorizont.game.full_version"
    private var product: Product?
    private var entitlementRevision = 0
    private var state = Snapshot()

    private struct Command: Decodable {
        let session: String
        let serial: Int
        let action: String
        let product: String
    }

    private struct Snapshot: Encodable {
        var session = ""
        var serial = 0
        var full = false
        var busy = false
        var price = ""
        var status = ""
    }

    func start() {
        NotificationCenter.default.addObserver(self, selector: #selector(resume(_:)),
            name: UIApplication.didBecomeActiveNotification, object: nil)
        let timer = Timer(timeInterval: 0.25, target: self, selector: #selector(poll(_:)),
                          userInfo: nil, repeats: true)
        timer.tolerance = 0.05
        RunLoop.main.add(timer, forMode: .common)
        Task {
            for await result in Transaction.updates {
                guard case .verified(let transaction) = result, matches(transaction) else { continue }
                await deliver(transaction)
            }
        }
    }

    @objc private func resume(_ notification: Notification) {
        guard !state.session.isEmpty else { return }
        Task {
            await reconcile()
            if !state.busy && !state.full { await loadProduct() }
        }
    }

    @objc private func poll(_ timer: Timer) {
        guard let raw = getenv("SKY_STORE_REQUEST"),
              let cmd = try? JSONDecoder().decode(Command.self, from: Data(String(cString: raw).utf8)),
              cmd.product == productID, !cmd.session.isEmpty,
              cmd.session != state.session || cmd.serial > state.serial else { return }
        // A session must begin with a read. No purchases on launch or foreground.
        if cmd.session != state.session && cmd.action != "refresh" { return }
        guard !state.busy else { return }
        unsetenv("SKY_STORE_REQUEST")
        state.session = cmd.session
        state.serial = cmd.serial
        state.busy = true
        state.status = cmd.action
        publish()
        Task { await perform(cmd.action) }
    }

    private func publish() {
        guard !state.session.isEmpty, let data = try? JSONEncoder().encode(state) else { return }
        setenv("SKY_STORE_SNAPSHOT", String(decoding: data, as: UTF8.self), 1)
    }

    private func matches(_ transaction: Transaction) -> Bool {
        transaction.productID == productID && transaction.productType == .nonConsumable
    }

    private func reconcile() async {
        entitlementRevision += 1
        let revision = entitlementRevision
        var active = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result, matches(transaction),
               transaction.revocationDate == nil {
                active = true
                break
            }
        }
        guard revision == entitlementRevision else { return }
        if state.full && !active { state.status = "revoked" }
        if active && !state.full { state.status = "" }
        state.full = active
        publish()
    }

    private func deliver(_ transaction: Transaction) async {
        entitlementRevision += 1
        state.full = transaction.revocationDate == nil
        state.status = state.full ? "" : "revoked"
        publish()
        await transaction.finish()
    }

    private func loadProduct() async {
        do {
            let products = try await Product.products(for: [productID])
            product = products.first { $0.id == productID && $0.type == .nonConsumable }
            state.price = product?.displayPrice ?? ""
            if product == nil && !state.full { state.status = "unavailable" }
            if product != nil && ["unavailable", "offline", "refresh"].contains(state.status) {
                state.status = ""
            }
        } catch {
            if !state.full { state.status = "offline" }
        }
        publish()
    }

    private func perform(_ action: String) async {
        defer {
            state.busy = false
            publish()
        }
        do {
            switch action {
            case "refresh":
                await reconcile()
                state.status = ""
                if !state.full { await loadProduct() }
            case "restore":
                try await AppStore.sync()
                await reconcile()
                state.status = state.full ? "restored" : "empty"
            case "buy":
                await reconcile()
                guard !state.full else { state.status = ""; return }
                guard let product else { state.status = "unavailable"; return }
                switch try await product.purchase() {
                case .success(.verified(let transaction)) where matches(transaction):
                    await deliver(transaction)
                case .success:
                    state.status = "error"
                case .pending:
                    state.status = "pending"
                case .userCancelled:
                    state.status = "cancelled"
                @unknown default:
                    state.status = "error"
                }
            default:
                state.status = "error"
            }
        } catch StoreKitError.userCancelled {
            state.status = "cancelled"
        } catch StoreKitError.networkError(_) {
            state.status = "offline"
        } catch {
            state.status = "error"
        }
    }
}
