import Foundation
import OSLog
import StoreKit

enum TipProductID {
    static let tier1 = "com.watstudio.LightMeter.tip.tier1"
    static let tier2 = "com.watstudio.LightMeter.tip.tier2"
    static let tier3 = "com.watstudio.LightMeter.tip.tier3"

    static let all: [String] = [tier1, tier2, tier3]

    static func tierIndex(for productID: String) -> Int? {
        all.firstIndex(of: productID)
    }
}

enum TipLoadState: Equatable {
    case idle
    case loading
    case ready
    case failed
}

enum TipPurchasePhase: Equatable {
    case idle
    case purchasing
    case thanks
}

@MainActor
final class TipStore: ObservableObject {
    @Published private(set) var products: [Product] = []
    @Published private(set) var loadState: TipLoadState = .idle
    @Published private(set) var purchasePhase: TipPurchasePhase = .idle
    @Published var selectedProductID: String = TipProductID.tier2
    @Published var errorMessage: String?

    private var updatesTask: Task<Void, Never>?
    private let log = Logger(subsystem: "com.watstudio.LightMeter", category: "TipStore")

    init() {
        updatesTask = Task { await listenForTransactions() }
    }

    deinit {
        updatesTask?.cancel()
    }

    var selectedProduct: Product? {
        products.first { $0.id == selectedProductID }
    }

    var canConfirm: Bool {
        loadState == .ready
            && selectedProduct != nil
            && purchasePhase == .idle
    }

    func loadProducts() async {
        loadState = .loading
        errorMessage = nil

        do {
            var ordered = try await fetchOrderedProducts()
            // StoreKit can briefly return [] on a cold start before the local
            // Configuration.storekit / sandbox catalog is ready.
            if ordered.isEmpty {
                try await Task.sleep(nanoseconds: 600_000_000)
                ordered = try await fetchOrderedProducts()
            }

            products = ordered
            if ordered.isEmpty {
                let missing = TipProductID.all
                log.error("Tip products unavailable. Missing IDs: \(missing.joined(separator: ", "), privacy: .public). Check ASC Paid Apps + consumable IAPs, or enable Configuration.storekit on the Run scheme.")
                loadState = .failed
            } else {
                let missing = TipProductID.all.filter { id in
                    !ordered.contains(where: { $0.id == id })
                }
                if !missing.isEmpty {
                    log.warning("Partial tip catalog. Missing IDs: \(missing.joined(separator: ", "), privacy: .public)")
                }
                reconcileSelection(with: ordered)
                loadState = .ready
            }
        } catch is CancellationError {
            // Sheet dismissed mid-load; leave state as-is.
        } catch {
            products = []
            loadState = .failed
            log.error("Tip product load threw: \(error.localizedDescription, privacy: .public)")
        }
    }

    func select(_ productID: String) {
        guard purchasePhase == .idle else { return }
        selectedProductID = productID
    }

    func purchaseSelected() async {
        guard let product = selectedProduct, canConfirm else { return }
        purchasePhase = .purchasing
        errorMessage = nil
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                let transaction = try checkVerified(verification)
                await transaction.finish()
                purchasePhase = .thanks
            case .userCancelled:
                purchasePhase = .idle
            case .pending:
                purchasePhase = .idle
            @unknown default:
                purchasePhase = .idle
            }
        } catch {
            purchasePhase = .idle
            errorMessage = String(localized: "tip.error.purchase")
            log.error("Tip purchase failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func resetAfterThanks() {
        purchasePhase = .idle
        selectedProductID = TipProductID.tier2
    }

    private func fetchOrderedProducts() async throws -> [Product] {
        let fetched = try await Product.products(for: TipProductID.all)
        return TipProductID.all.compactMap { id in
            fetched.first { $0.id == id }
        }
    }

    private func reconcileSelection(with ordered: [Product]) {
        if ordered.contains(where: { $0.id == selectedProductID }) {
            return
        }
        if ordered.contains(where: { $0.id == TipProductID.tier2 }) {
            selectedProductID = TipProductID.tier2
        } else {
            selectedProductID = ordered[min(1, ordered.count - 1)].id
        }
    }

    private func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .unverified:
            throw StoreError.failedVerification
        case .verified(let safe):
            return safe
        }
    }

    private func listenForTransactions() async {
        for await update in Transaction.updates {
            if case .verified(let transaction) = update {
                await transaction.finish()
            }
        }
    }

    private enum StoreError: Error {
        case failedVerification
    }
}
