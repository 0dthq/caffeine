import Foundation
import Observation
import StoreKit
import CaffeineKit

/// Caffeine Pro: an auto-renewable subscription sold through the App Store with StoreKit 2. The coach service checks the signed
/// transactions itself, so the app keeps no account and sends no receipt of its own.
@MainActor
@Observable
final class ProStore {
    /// Product ids. Placeholders until the products exist in App Store Connect; they must match COACH_PRODUCTS on the service.
    static let productIDs = ["dev.apohor.caffeine.pro.monthly", "dev.apohor.caffeine.pro.yearly"]

    /// Everything is free for now (owner ruling Dec 12). While true no feature asks for Pro and the paywall, upgrade prompts and
    /// Pro labels stay hidden. The StoreKit code below is kept so Pro can return by flipping this and the coach's COACH_UNLIMITED.
    static let everythingFree = true

    /// " (Caffeine Pro)" after a feature's footer while Pro is on sale, nothing while everything is free.
    static var proLabel: String { everythingFree ? "" : " (Caffeine Pro)" }

    /// The About sentence about the launch check, which differs while everything is free.
    static var launchCheckText: String {
        everythingFree
            ? "When the app opens it asks Caffeine's coach service to check the app with Apple's signed proof and sends no shot data. Everything is free for now."
            : "When the app opens it asks Caffeine's coach service for your plan and allowance, with Apple's signed purchase proof and no shot data."
    }

    /// Whether Pro-only features are open to this user.
    var unlocked: Bool { Self.everythingFree || isPro }

    private(set) var products: [Product] = []
    private(set) var isPro = false
    private(set) var proUntil: Date?
    private(set) var purchasing = false
    private(set) var lastError: String?

    @ObservationIgnored private var currentJWS: String?
    @ObservationIgnored private var updates: Task<Void, Never>?

    func start() {
        guard updates == nil else { return }
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                if case let .verified(t) = result { await t.finish() }
                await self?.refresh()
            }
        }
        Task { await load(); await refresh() }
    }

    func load() async {
        do {
            products = try await Product.products(for: Self.productIDs).sorted { $0.price < $1.price }
        } catch {
            lastError = "Couldn't load Caffeine Pro from the App Store."
        }
    }

    /// Reads the current entitlement from StoreKit.
    func refresh() async {
        var jws: String?
        var until: Date?
        for await result in Transaction.currentEntitlements {
            guard case let .verified(t) = result, Self.productIDs.contains(t.productID), t.revocationDate == nil else { continue }
            if let exp = t.expirationDate, exp < Date() { continue }
            if until == nil || (t.expirationDate ?? .distantFuture) > (until ?? .distantPast) {
                until = t.expirationDate
                jws = result.jwsRepresentation
            }
        }
        currentJWS = jws
        isPro = jws != nil
        proUntil = until
    }

    func purchase(_ product: Product) async {
        purchasing = true
        lastError = nil
        defer { purchasing = false }
        do {
            switch try await product.purchase() {
            case let .success(result):
                if case let .verified(t) = result {
                    await t.finish()
                }
                await refresh()
            case .pending:
                lastError = "The purchase is waiting for approval."
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            lastError = "The purchase didn't go through."
        }
    }

    func restore() async {
        do {
            try await AppStore.sync()
        } catch {
            lastError = "Couldn't reach the App Store to restore purchases."
        }
        await refresh()
    }

    /// Apple-signed proof for the coach service: the app transaction always, the subscription when there is one.
    func proof() async throws -> CoachAPI.Proof {
        let app = try await AppTransaction.shared
        return CoachAPI.Proof(appTransaction: app.jwsRepresentation, transaction: currentJWS)
    }
}
